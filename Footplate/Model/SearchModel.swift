import Foundation

// The search of the selected yard, which the magnifier in the header of
// Decide, Lines and Pages opens over the tabs (after Android's
// `SearchModel.kt`, after footplate's `search.rs`). Each sheet has a model of
// its own, so a search opens anew, with no rows and no words. It asks the yard
// 300 ms after the words last changed, for titles and names alone, and the rows
// that stand stay until the new ones are there; an answer to older words than
// those typed is dropped. Looking further is asked for by the last row, and the
// next words typed are quick again. A yard that is away keeps the words and the
// rows and is asked once more when it is back; one that knows no `Search` is
// asked no more. The words are held here in memory and nowhere else.

/// How long the words stand still before the yard is asked.
let searchPause: Duration = .milliseconds(300)

/// How often a yard's follower that is not there yet is looked for.
let searchFollowerPause: Duration = .milliseconds(100)

/// The desktop's words (`src/window/search.rs`); change them with it.
let searchAway = "The yard is away. It is asked again when it is back."
let searchTooOld = "This yard's yardr is too old to search."
let searchSlow = "The yard did not answer in time."

/// How far a search looks, each step further than the one before: titles and
/// names alone, the texts of the open beads and those closed lately too, and
/// every bead's.
enum SearchDepth: Equatable, Sendable {
    case quick, inside, every

    var full: Bool { self != .quick }
    var all: Bool { self == .every }

    /// What the last row offers under rows that looked this far, and the depth
    /// it asks with; nil where no search looks further.
    var further: (next: SearchDepth, words: String)? {
        switch self {
        case .quick: (.inside, "Search inside beads")
        case .inside: (.every, "Search inside older closed beads too")
        case .every: nil
        }
    }
}

@MainActor
@Observable
final class SearchModel {
    /// The field's text, as typed.
    var query = "" {
        didSet { typed() }
    }
    /// The rows: the yard's newest answer, which stands until the next one.
    private(set) var found: Found? = nil
    /// How far `found` looked, which the last row follows.
    private(set) var depth = SearchDepth.quick
    /// A found bead's card, in a sheet over the results.
    var sheetShown: BeadRoute? = nil

    /// A refusal in the yard's words, or that it cannot search.
    private var said: String? = nil
    /// The follow is down, as last seen, or the last call found the yard away:
    /// either is why the line says it is.
    private var down = false
    private var failedAway = false

    /// The one quiet line over the rows, nil for none.
    var quietLine: String? { down || failedAway ? searchAway : said }

    /// The yard searched: the one selected when the search opened.
    private let yard: String
    private let followers: @MainActor () -> [String: any Followed]
    private let nav: Nav
    private let line: LineModel
    private let clock: any Clock

    /// The newest search: its words, trimmed, and how far it looks.
    @ObservationIgnored private var asked = ""
    @ObservationIgnored private var asking = SearchDepth.quick
    /// The newest search has its answer, or is with the yard.
    @ObservationIgnored private var answered = false
    @ObservationIgnored private var out = false
    @ObservationIgnored private var tooOld = false
    /// The pause and the call of the newest search; an older one is cancelled
    /// and drops what it brings.
    @ObservationIgnored private var underway: Task<Void, Never>? = nil
    @ObservationIgnored private var watching: Task<Void, Never>? = nil
    @ObservationIgnored private var observed: (followed: any Followed, id: UUID)? = nil
    /// The follow's status and last seq as last heard.
    @ObservationIgnored private var heardStatus: FollowStatus? = nil
    @ObservationIgnored private var heardSeq: Int64 = 0

    init(
        yard: String,
        followers: @escaping @MainActor () -> [String: any Followed],
        nav: Nav,
        line: LineModel,
        clock: any Clock = SystemClock()
    ) {
        self.yard = yard
        self.followers = followers
        self.nav = nav
        self.line = line
        self.clock = clock
    }

    /// The search is on the screen: its yard's follow is watched, so that a
    /// yard that comes back is asked again.
    func shown() {
        watching?.cancel()
        watching = Task { @MainActor [weak self] in
            guard let followed = await self?.follower(), !Task.isCancelled else { return }
            self?.watch(followed)
        }
    }

    /// The search is gone: what was underway is given up.
    func hidden() {
        watching?.cancel()
        underway?.cancel()
        if let observed {
            observed.followed.removeObserver(observed.id)
            self.observed = nil
        }
    }

    /// The keyboard's Search: asked at once, where these words have no answer
    /// and none is on its way.
    func search() {
        guard !answered, !out else { return }
        ask(after: .zero)
    }

    /// The last row: the same words looked for further, asked at once.
    func further() {
        guard let next = depth.further?.next else { return }
        // Pressed again while the first press is with the yard.
        if out, asking == next { return }
        asking = next
        answered = false
        said = tooOld ? searchTooOld : nil
        ask(after: .zero)
    }

    /// A found bead: its card in a sheet over the results.
    func openBead(_ id: String) {
        line.open(yard: yard)
        line.peekBead(id)
        sheetShown = BeadRoute(yard: yard, bead: id)
    }

    /// A found depot: its line on the Lines place, over the overview.
    func openDepot(_ name: String) {
        goToLines()
        line.openFound(depot: name, flow: nil)
    }

    /// A found line: its route map, or the depot's line where the depot holds
    /// none or several of that name.
    func openLine(_ found: FoundLine) {
        goToLines()
        line.openFound(depot: found.depot, flow: found.name)
    }

    /// A found crew member: their conversation, on Chat.
    func openCrew(_ name: String) {
        nav.openConversation(yard: yard, with: name)
    }

    /// The bead sheet's Open on the line, and a chip in its card: the search
    /// shuts and the card is pushed on the Lines place, as from Chat.
    func openOnLine(_ bead: BeadRoute) {
        sheetShown = nil
        nav.searchShown = false
        line.openBead(bead.bead)
        nav.place = .lines
    }

    /// The bead sheet's Open card: the ask in Decide.
    func openAsk(bead: String, ask: Int64) {
        sheetShown = nil
        nav.showDecision(yard: yard, bead: bead, ask: ask)
    }

    /// The bead is a page: it opens on the Pages place.
    func openPage(_ page: PageRoute) {
        sheetShown = nil
        nav.showPage(yard: page.yard, bead: page.bead)
    }

    private func goToLines() {
        nav.searchShown = false
        nav.linesPath = []
        line.open(yard: yard)
        nav.place = .lines
    }

    private func typed() {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard words != asked else { return }
        asked = words
        asking = .quick
        answered = false
        if words.isEmpty {
            failedAway = false
            found = nil
            depth = .quick
        }
        said = tooOld ? searchTooOld : nil
        ask(after: searchPause)
    }

    /// Asks the newest search after `pause`, unless there are no words or the
    /// yard knows no search. The one underway is given up.
    private func ask(after pause: Duration) {
        underway?.cancel()
        out = false
        guard !asked.isEmpty, !tooOld else { return }
        let words = asked
        let depth = asking
        underway = Task { @MainActor [weak self, clock] in
            do { try await clock.sleep(pause) } catch { return }
            // The selected yard's follower may still be on its way: the words
            // wait for it rather than being dropped before a call is made.
            guard let followed = await self?.follower(), !Task.isCancelled else { return }
            await self?.send(words, depth, to: followed)
        }
    }

    /// The yard's follower, waited for where it is not there yet; nil where the
    /// task is cancelled while it waits.
    private func follower() async -> (any Followed)? {
        while !Task.isCancelled {
            if let followed = followers()[yard] { return followed }
            do { try await clock.sleep(searchFollowerPause) } catch { break }
        }
        return nil
    }

    private func send(_ words: String, _ depth: SearchDepth, to followed: any Followed) async {
        // A yard that is away is asked when it is back.
        if case .down = followed.state.status {
            down = true
            return
        }
        out = true
        do {
            let brought = try await followed.search(words: words, full: depth.full, all: depth.all)
            guard !Task.isCancelled else { return }
            out = false
            answered = true
            failedAway = false
            found = brought
            self.depth = depth
            said = nil
        } catch {
            guard !Task.isCancelled else { return }
            out = false
            failed(error as? ApiError ?? .down(why: "an unexpected error"))
        }
    }

    private func failed(_ error: ApiError) {
        if error.isNoSuchMethod("Search") {
            tooOld = true
            failedAway = false
            found = nil
            depth = .quick
            said = searchTooOld
            return
        }
        switch error {
        case .away, .down, .edgeDown, .notReady:
            failedAway = true
            said = nil
        default:
            failedAway = false
            said = error == .slow ? searchSlow : words(error)
        }
    }

    private func watch(_ followed: any Followed) {
        // What changed while it was not watched counts: the state is heard
        // afresh, though it reads as it did when last watched.
        heardStatus = nil
        observed = (followed, followed.observe { [weak self] state in self?.heard(state) })
        heard(followed.state)
    }

    /// Takes what the follow says of the yard, and asks once more when it is
    /// back: reached again, or heard from while it is up.
    private func heard(_ state: YardState) {
        guard state.status != heardStatus || state.lastSeq != heardSeq else { return }
        heardStatus = state.status
        heardSeq = state.lastSeq
        let back = state.status == .up && (down || failedAway)
        if case .down = state.status { down = true } else { down = false }
        if back {
            failedAway = false
            if !out { ask(after: .zero) }
        }
    }
}
