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

/// What stands above the Sign-ins for one account of the yard's, or for a row
/// of limits that no account claims. No login is in it: one that is a digest or
/// `unknown:` is never drawn.
struct UsageSection: Equatable, Sendable, Identifiable {
    /// Its place among the sections.
    var id: Int = 0
    /// `label · name` of an account; the provider alone of a row none claims.
    var title: String = ""
    var plan: String = ""
    /// When the yard last told of the windows, empty where it has not.
    var at: String = ""
    /// The groups and crew that run on the account.
    var runs: String = ""
    /// The account's sign-in is lost and no Sign-ins row says so.
    var lost: Bool = false
    var windows: [UsageWindow] = []
    /// The yard's reasons why there are no windows.
    var reasons: [String] = []
}

extension UsageSection {
    /// What the limits rows say. Their time is the oldest, so that none of the
    /// windows is older than it says.
    init(rows: [ProviderLimits]) {
        windows = rows.flatMap(\.windows)
        plan = rows.first { !$0.plan.isEmpty }?.plan ?? ""
        at = rows.compactMap { row in parseInstant(row.at).map { (row.at, $0) } }
            .min { $0.1 < $1.1 }?.0 ?? ""
        if windows.isEmpty {
            reasons = rows.map(\.unknown).filter { !$0.isEmpty }
        }
    }
}

struct ProvidersState: Equatable, Sendable {
    /// Each account of the yard's, then each limits row none of them claims.
    var usage: [UsageSection] = []
    var usageReading: Bool = false
    var usageError: String? = nil
    /// The Sign-ins rows, and whether they are still read, or refused.
    var rows: [ProviderRow]? = nil
    var reading: Bool = false
    var error: String? = nil
}

private struct HeldProviderCard: Equatable {
    var bead: String
    var ask: Int64
    var seen: Bool = false
}

/// Where one of the two reads stands.
private enum Read<Value> {
    case out
    case answered(Value)
    case refused(ApiError)

    var value: Value? {
        if case .answered(let value) = self { value } else { nil }
    }

    var isOut: Bool {
        if case .out = self { true } else { false }
    }

    /// The yard's words for a refusal; none for a yard that has no such call.
    func refusal(of method: String) -> String? {
        guard case .refused(let error) = self, !error.isNoSuchMethod(method) else { return nil }
        return words(error)
    }
}

/// The operator's providers: what each account of the yard's has used of its
/// allowance, from `ProviderStatus`, and the harness kinds with their sign-in
/// ways, from `Providers`. A sign-in step holds (bead, ask) by kind and opens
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
    private var readTasks: [Task<Void, Never>] = []
    private var stepTask: Task<Void, Never>? = nil
    private var kindsRead: Read<ProvidersBoard> = .out
    private var statusRead: Read<ProviderStatusBoard> = .out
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
        boardObserver = mailroom.observeBoards { [weak self] in
            self?.reconcile()
        }
        read()
        reconcile()
    }

    func leave() {
        readTasks.forEach { $0.cancel() }
        readTasks = []
        stepTask?.cancel()
        stepTask = nil
        if let boardObserver { mailroom.removeBoardsObserver(boardObserver) }
        boardObserver = nil
        kindsRead = .out
        statusRead = .out
        refusals = [:]
        busyKind = nil
        readGeneration += 1
        state = ProvidersState()
    }

    func refresh() async {
        read()
        for task in readTasks { await task.value }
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

    /// Asks `Providers` and `ProviderStatus` side by side, each part drawn as
    /// its answer comes: the usage does not wait for the list of kinds, which a
    /// yard from before `skip_models` takes its time over.
    private func read() {
        guard let yard,
              let followed = followers()[yard]
        else {
            state = ProvidersState()
            return
        }
        readTasks.forEach { $0.cancel() }
        kindsRead = .out
        statusRead = .out
        readGeneration &+= 1
        let generation = readGeneration
        publish()

        readTasks = [
            Task { [weak self] in
                guard let self else { return }
                let answer = await asked { try await followed.providers() }
                guard !Task.isCancelled, readGeneration == generation else { return }
                kindsRead = answer
                publish()
            },
            Task { [weak self] in
                guard let self else { return }
                let answer = await asked { try await followed.providerStatus() }
                guard !Task.isCancelled, readGeneration == generation else { return }
                statusRead = answer
                publish()
            },
        ]
    }

    private func asked<Value>(_ call: () async throws -> Value) async -> Read<Value> {
        do {
            return .answered(try await call())
        } catch let error as ApiError {
            return .refused(error)
        } catch {
            return .refused(.down(why: "an unexpected error"))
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
        var dropped = false
        for (kind, card) in held {
            let key = DecisionRouteKey(bead: card.bead, ask: card.ask)
            if open.contains(key) {
                held[kind]?.seen = true
            } else if card.seen || decided.contains(key) {
                held.removeValue(forKey: kind)
                dropped = true
            }
        }
        if dropped { publish() }
    }

    private func publish() {
        let rows = rows()
        state = ProvidersState(
            usage: usage(under: rows),
            usageReading: statusRead.isOut,
            usageError: statusRead.refusal(of: "ProviderStatus"),
            rows: rows,
            // A yard that tells no accounts words its rows by `ProviderStatus`,
            // so they wait for it rather than say a word it takes back.
            reading: kindsRead.isOut || (kindsRead.value != nil && rows == nil),
            error: kindsRead.refusal(of: "Providers")
        )
    }

    private func usage(under rows: [ProviderRow]?) -> [UsageSection] {
        let accounts = kindsRead.value?.accounts ?? []
        return usageSections(accounts: accounts, limits: statusRead.value?.limits ?? []) { account in
            // The row of its kind says a lost sign-in it speaks for.
            guard account.signedIn == "lost" else { return false }
            let said = rows?.first { $0.kind == account.kind }?.word == .lost
            return !(said && speakingFor(account.kind, accounts).contains(account))
        }
    }

    private func rows() -> [ProviderRow]? {
        guard let board = kindsRead.value else { return nil }
        let accounts = board.accounts
        if accounts == nil, statusRead.isOut { return nil }
        let signedOut = Set(statusRead.value?.signedOut.map(\.kind) ?? [])
        return board.kinds.map { kind in
            let lost: Bool
            let signedIn: Bool
            if let accounts {
                let speaking = speakingFor(kind.kind, accounts)
                lost = speaking.contains { $0.signedIn == "lost" }
                signedIn = speaking.contains { $0.signedIn == "yes" }
            } else {
                lost = signedOut.contains(kind.kind)
                signedIn = !kind.signedIn.isEmpty
            }
            let word: ProviderWord?
            if kind.installed == false {
                word = .notInstalled
            } else if lost {
                word = .lost
            } else if signedIn {
                word = .signedIn
            } else {
                word = accounts == nil ? .notSignedIn : nil
            }

            let can = kind.installed == true && !kind.ways.isEmpty
            let action: ProviderAction?
            if !can {
                action = nil
            } else if held[kind.kind] != nil {
                action = .inDecide
            } else if !signedIn && kind.signedIn.isEmpty && !lost {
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

/// The accounts whose sign-in the Sign-ins row of `kind` speaks for: those on
/// the harness's own login, else those on the yard's key file.
private func speakingFor(_ kind: String, _ accounts: [ProviderAccount]) -> [ProviderAccount] {
    let mine = accounts.filter { $0.kind == kind }
    let program = mine.filter { $0.way == "program" }
    return program.isEmpty ? mine.filter { $0.way == "key" } : program
}

/// A section for each account, in the yard's order, and after them one for
/// each row of `limits` that no account claims, titled by its provider alone.
/// An account's rows are those of its sources whose provider and login are its
/// own; two accounts may hold one. `saysLost` says which accounts say their
/// sign-in is lost.
func usageSections(accounts: [ProviderAccount], limits: [ProviderLimits], saysLost: (ProviderAccount) -> Bool) -> [UsageSection] {
    var claimed = Set<Int>()
    var sections = accounts.map { account in
        let mine = limits.indices.filter { index in
            let row = limits[index]
            return account.sources.contains(row.source) && row.provider == account.provider && row.login == account.login
        }
        claimed.formUnion(mine)
        var section = UsageSection(rows: mine.map { limits[$0] })
        section.title = [account.label, account.name].filter { !$0.isEmpty }.joined(separator: " · ")
        section.runs = runsOn(account)
        section.lost = saysLost(account)
        return section
    }
    for (index, row) in limits.enumerated() where !claimed.contains(index) {
        var section = UsageSection(rows: [row])
        section.title = row.provider
        sections.append(section)
    }
    for index in sections.indices { sections[index].id = index }
    return sections
}

/// `groups builders, joiners · crew yardmaster`; nothing where nobody runs.
private func runsOn(_ account: ProviderAccount) -> String {
    [(account.groups, "group", "groups"), (account.crew, "crew", "crew")]
        .filter { !$0.0.isEmpty }
        .map { names, one, many in "\(names.count == 1 ? one : many) \(names.joined(separator: ", "))" }
        .joined(separator: " · ")
}

private struct DecisionRouteKey: Hashable {
    var bead: String
    var ask: Int64
}
