import Foundation

enum ProviderWord: Equatable, Sendable {
    case signedIn
    case lost
    case notSignedIn
    case notInstalled
}

enum ProviderAction: Equatable, Sendable {
    case signIn
    case signInAgain
    case inDecide
}

struct ProviderRow: Equatable, Sendable, Identifiable {
    var id: String { kind }
    var kind: String
    var label: String
    var word: ProviderWord? = nil
    var action: ProviderAction? = nil
    var refusal: String? = nil
    var busy: Bool = false
}

struct ProvidersState: Equatable, Sendable {
    var rows: [ProviderRow]? = nil
    var reading: Bool = false
    var error: String? = nil
}

private struct HeldProviderCard: Equatable {
    var bead: String
    var ask: Int64
    var seen: Bool = false
}

/// The operator's providers: kinds and sign-in ways, paired with the yard's
/// lost-sign-in status. A sign-in step holds (bead, ask) by kind and opens
/// the card; the hold drops when that ask leaves the open queue.
@MainActor
@Observable
final class ProvidersModel {
    private(set) var state = ProvidersState()

    private var followers: @MainActor () -> [String: any Followed]
    private let records: Records
    private let mailroom: Mailroom
    private let nav: Nav

    private var yard: String? = nil
    private var boardObserver: UUID? = nil
    private var readTask: Task<Void, Never>? = nil
    private var stepTask: Task<Void, Never>? = nil
    private var kinds: [ProviderKind]? = nil
    private var lost: Set<String> = []
    private var held: [String: HeldProviderCard] = [:]
    private var refusals: [String: String] = [:]
    private var busyKind: String? = nil
    private var readGeneration = 0

    init(
        followers: @escaping @MainActor () -> [String: any Followed],
        records: Records,
        mailroom: Mailroom,
        nav: Nav
    ) {
        self.followers = followers
        self.records = records
        self.mailroom = mailroom
        self.nav = nav
    }

    func setFollowers(_ followers: @escaping @MainActor () -> [String: any Followed]) {
        self.followers = followers
    }

    func open() {
        guard let selected = records.kept.selected else { return }
        if yard == selected, boardObserver != nil { return }
        if yard != selected {
            leave()
            yard = selected
            held = [:]
        }
        state = ProvidersState(reading: true)
        boardObserver = mailroom.observeBoards { [weak self] in
            self?.reconcile()
        }
        reconcile()
        read()
    }

    func leave() {
        readTask?.cancel()
        readTask = nil
        stepTask?.cancel()
        stepTask = nil
        if let boardObserver { mailroom.removeBoardsObserver(boardObserver) }
        boardObserver = nil
        kinds = nil
        lost = []
        refusals = [:]
        busyKind = nil
        readGeneration += 1
        state = ProvidersState()
    }

    func refresh() async {
        read()
        await readTask?.value
    }

    func signIn(_ row: ProviderRow) {
        guard let yard,
              let followed = followers()[yard],
              row.action != nil,
              busyKind == nil
        else { return }
        if row.action == .inDecide, let card = held[row.kind] {
            show(card, in: yard)
            return
        }

        refusals.removeValue(forKey: row.kind)
        busyKind = row.kind
        publish()
        stepTask = Task { [weak self, weak followed] in
            guard let self, let followed else { return }
            do {
                let result = try await followed.providerStep(kind: row.kind, step: "sign_in")
                guard !Task.isCancelled else { return }
                if !result.bead.isEmpty, result.ask > 0 {
                    held[row.kind] = HeldProviderCard(bead: result.bead, ask: result.ask)
                    publish()
                    reconcile()
                    show(HeldProviderCard(bead: result.bead, ask: result.ask), in: yard)
                }
            } catch let error as ApiError {
                guard !Task.isCancelled else { return }
                refusals[row.kind] = words(error)
            } catch {
                refusals[row.kind] = words(.down(why: "an unexpected error"))
            }
            busyKind = nil
            publish()
        }
    }

    private func read() {
        guard let yard,
              let followed = followers()[yard]
        else {
            state = ProvidersState()
            return
        }
        readTask?.cancel()
        kinds = nil
        lost = []
        let generation = readGeneration &+ 1
        readGeneration = generation
        state = ProvidersState(reading: true, error: nil)

        readTask = Task { [weak self] in
            guard let self else { return }
            var kindsRead: ProvidersBoard? = nil
            var statusRead: ProviderStatusBoard? = nil
            var kindsError: ApiError? = nil
            var statusError: ApiError? = nil

            do {
                kindsRead = try await followed.providers()
            } catch let error as ApiError {
                kindsError = error
            } catch {
                kindsError = .down(why: "an unexpected error")
            }

            do {
                statusRead = try await followed.providerStatus()
            } catch let error as ApiError {
                statusError = error
            } catch {
                statusError = .down(why: "an unexpected error")
            }

            guard !Task.isCancelled, readGeneration == generation, self.yard == yard else { return }
            kinds = kindsRead?.kinds
            lost = Set(statusRead?.signedOut.compactMap(\.kind) ?? [])

            if kindsError != nil, let kindsError {
                if kindsError.isNoSuchMethod("Providers") {
                    kinds = nil
                    state = ProvidersState(rows: nil, reading: false)
                } else {
                    state = ProvidersState(rows: nil, reading: false, error: words(kindsError))
                }
            } else {
                state = ProvidersState(rows: rows(), reading: false)
            }
            let statusMessage = statusError.map(words)
            if kindsRead != nil, statusMessage != nil, state.error == nil {
                state = ProvidersState(rows: rows(), reading: false, error: statusMessage)
            }
        }
    }

    private func show(_ card: HeldProviderCard, in yard: String) {
        nav.providersShown = false
        nav.showDecision(yard: yard, bead: card.bead, ask: card.ask)
    }

    private func reconcile() {
        guard let yard,
              let board = mailroom.boards[yard]
        else { return }
        let open = Set(board.open.map { DecisionRouteKey(bead: $0.bead, ask: $0.ask) })
        let decided = Set(board.decided.map { DecisionRouteKey(bead: $0.bead, ask: $0.ask) })
        for (kind, card) in held {
            let key = DecisionRouteKey(bead: card.bead, ask: card.ask)
            if open.contains(key) {
                held[kind]?.seen = true
            } else if card.seen || decided.contains(key) {
                held.removeValue(forKey: kind)
            }
        }
        publish()
    }

    private func publish() {
        state = ProvidersState(rows: rows(), reading: state.reading, error: state.error)
    }

    private func rows() -> [ProviderRow]? {
        guard let kinds else { return nil }
        return kinds.map { kind in
            let lost = lost.contains(kind.kind)
            let signedIn = !kind.signedIn.isEmpty
            let word: ProviderWord?
            if kind.installed == false {
                word = .notInstalled
            } else if lost {
                word = .lost
            } else if signedIn {
                word = .signedIn
            } else {
                word = .notSignedIn
            }

            let can = kind.installed == true && !kind.ways.isEmpty
            let action: ProviderAction?
            if !can {
                action = nil
            } else if held[kind.kind] != nil {
                action = .inDecide
            } else if !signedIn && !lost {
                action = .signIn
            } else {
                action = .signInAgain
            }

            return ProviderRow(
                kind: kind.kind,
                label: kind.label.isEmpty ? kind.kind : kind.label,
                word: word,
                action: action,
                refusal: refusals[kind.kind],
                busy: busyKind == kind.kind
            )
        }
    }
}

private struct DecisionRouteKey: Hashable {
    var bead: String
    var ask: Int64
}
