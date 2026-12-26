import Foundation

// The app's navigation state (design 3.5): the selected place for the
// TabView, one stack of pushed screens per place that pushes any, and
// the Pair and Sign in covers. The views read it through TabView
// selection and NavigationStack paths, so the tab bar, the titles,
// the back button and the swipe back are the system's own. Chat has no
// stack: its root is one conversation, which the records keep
// (`Kept.lastWith`), and the crew list opens over it as a side panel. The
// Lines stack pushes a route map per line, a card per bead and a depot's
// line, which design 3.5 first left out. The Pages stack has the
// selected yard's pages list for its root and pushes a page over it.

/// The four places of the tab bar.
enum Place: Hashable, Sendable {
    case chat
    case decide
    case lines
    case pages
}

/// A conversation, as Chat shows it: with `with` of the yard named
/// `yard`, its notices where `with` is `yardRow`.
struct ConversationRoute: Hashable, Sendable {
    var yard: String
    var with: String
}

/// A decision pushed onto the decide stack: the ask `ask` on `bead`
/// of the yard named `yard`.
struct DecisionRoute: Hashable, Sendable {
    var yard: String
    var bead: String
    var ask: Int64
}

/// A line pushed onto the lines stack as its route map: the flow `flow`
/// of the depot `depot` of the yard named `yard`.
struct LineRoute: Hashable, Sendable {
    var yard: String
    var depot: String
    var flow: String
}

/// A bead pushed onto the lines stack as its card: the bead `bead` of
/// the yard named `yard`.
struct BeadRoute: Hashable, Sendable {
    var yard: String
    var bead: String
}

/// A published page in one paired yard, and the version of it that an
/// address named (`/v/<n>/`): nil for the current one, as a row or a chip
/// opens it.
struct PageRoute: Hashable, Sendable {
    var yard: String
    var bead: String
    var version: Int? = nil
}

/// A depot pushed onto the lines stack as its line: the depot
/// `depot` of the yard named `yard`, read whole with `Line`.
struct DepotRoute: Hashable, Sendable {
    var yard: String
    var depot: String
}

extension BeadRoute: Identifiable {
    /// The yard and the bead, told apart where an address holds a colon.
    var id: String { "\(yard)\u{1F}\(bead)" }
}

/// What the lines stack holds: a line as its route map, a bead as its
/// card, or a depot as its line, pushed from the overview, from a
/// route map, or from a route map's line.
enum LinesRoute: Hashable, Sendable {
    case line(LineRoute)
    case bead(BeadRoute)
    case depot(DepotRoute)

    /// The yard named at the edge whose line, bead or depot this is.
    var yard: String {
        switch self {
        case .line(let line): line.yard
        case .bead(let bead): bead.yard
        case .depot(let depot): depot.yard
        }
    }
}

/// What the pages stack holds over its list: a page, pushed from a row of
/// the list or opened from a conversation's chip.
enum PagesRoute: Hashable, Sendable {
    case page(PageRoute)

    /// The yard named at the edge whose page this is.
    var yard: String {
        switch self {
        case .page(let page): page.yard
        }
    }
}

/// A Sign in cover, over the Pair screen or the tabs; `again` when the
/// session ran out or was revoked, and only the password is asked.
struct SignInRequest: Hashable, Sendable {
    var again: Bool
}

/// Which place is shown and what is pushed or covered over it.
@MainActor
@Observable
final class Nav {
    /// The selected tab.
    var place: Place {
        didSet {
            guard place != oldValue else { return }
            for observer in placeObservers.values { observer(place) }
        }
    }
    /// Told of each change of `place`, as the mailroom tells of its boards: a
    /// model that keeps something only while its place is in front hears it go,
    /// whether or not the place's screen is drawn.
    @ObservationIgnored private var placeObservers: [UUID: @MainActor (Place) -> Void] = [:]
    /// The decisions pushed onto the decide stack.
    var decidePath: [DecisionRoute]
    /// The lines and beads pushed onto the lines stack.
    var linesPath: [LinesRoute]
    /// The pages pushed onto the pages stack, over the selected yard's list.
    var pagesPath: [PagesRoute]
    /// Pair another yard, over the tabs. The Pair root, shown while no
    /// yard is paired, is the records', not this.
    var pairing: Bool
    /// The yard drawer, a `SidePanel` over the tabs: opened by a place's
    /// burger and by a wake with no usable target.
    var yardListShown: Bool
    /// The crew sheet, a `SidePanel` from the trailing edge: opened by Chat's
    /// crew button. Only one of the two panels stands at a time.
    var crewShown: Bool
    /// The operator's Providers sheet.
    var providersShown: Bool
    /// The search of the selected yard, a sheet over the tabs: opened by the
    /// magnifier in the header of Decide, Lines and Pages, and shut by every
    /// method here that takes the person elsewhere.
    var searchShown: Bool
    /// Forget this yard's confirmation, asked after the drawer shuts.
    var confirmingForget: Bool
    /// Rename this yard's prompt, asked after the drawer shuts.
    var renaming: Bool
    /// Sign in, over the Pair screen or the tabs.
    var signIn: SignInRequest?
    /// What the person is told after a yard left on its own, over the
    /// places and the Pair screen until they dismiss it or move on: the
    /// one sentence of a membership its owner removed.
    var notice: String?

    /// The records that keep Chat's conversation (`Kept.lastWith`); none in a
    /// test that asks nothing of them.
    private let records: Records?

    init(place: Place = .chat, records: Records? = nil) {
        self.place = place
        self.records = records
        self.decidePath = []
        self.linesPath = []
        self.pagesPath = []
        self.pairing = false
        self.yardListShown = false
        self.crewShown = false
        self.providersShown = false
        self.searchShown = false
        self.confirmingForget = false
        self.renaming = false
        self.signIn = nil
        self.notice = nil
    }

    func observePlace(_ observer: @escaping @MainActor (Place) -> Void) -> UUID {
        let id = UUID()
        placeObservers[id] = observer
        return id
    }

    /// Opens Chat on the conversation: the yard is selected where it is not,
    /// the conversation is the one Chat opens on there from now on (kept with
    /// the records, so a launch finds it), the Chat tab is selected, and a
    /// panel over the tabs shuts, the crew sheet's row among them. The
    /// conversation is the root of the tab, in place of a screen pushed over a
    /// list, so there is no back arrow: the way back is another tab.
    func openConversation(yard: String, with: String) {
        if let records {
            if records.kept.selected != yard { records.select(yard) }
            records.rememberConversation(yard: yard, with: with)
        }
        place = .chat
        yardListShown = false
        crewShown = false
        searchShown = false
    }

    /// Opens the yard drawer, over a crew sheet that stands.
    func showYards() {
        crewShown = false
        yardListShown = true
    }

    /// Opens the crew sheet, over a yard drawer that stands.
    func showCrew() {
        yardListShown = false
        crewShown = true
    }

    /// Pushes the decision, unless it is the one pushed already.
    func openDecision(yard: String, bead: String, ask: Int64) {
        let route = DecisionRoute(yard: yard, bead: bead, ask: ask)
        guard decidePath.last != route else { return }
        decidePath.append(route)
    }

    /// Opens the decision's card from wherever the person stands: the tab
    /// switches to Decide's list, then the card is pushed there. A
    /// conversation left this way stays Chat's, for the way back to the tab.
    func showDecision(yard: String, bead: String, ask: Int64) {
        yardListShown = false
        crewShown = false
        searchShown = false
        place = .decide
        decidePath = []
        openDecision(yard: yard, bead: bead, ask: ask)
    }

    /// Pushes the line's route map, unless it is the one pushed already.
    func openLine(yard: String, depot: String, flow: String) {
        let route = LinesRoute.line(LineRoute(yard: yard, depot: depot, flow: flow))
        guard linesPath.last != route else { return }
        linesPath.append(route)
    }

    /// Pushes the bead's card, unless it is the one pushed already.
    func openBead(yard: String, bead: String) {
        let route = LinesRoute.bead(BeadRoute(yard: yard, bead: bead))
        guard linesPath.last != route else { return }
        linesPath.append(route)
    }

    /// Pushes the page, unless it is the one pushed already. `version` is the
    /// one a kept page's address named; nil for the current one.
    func openPage(yard: String, bead: String, version: Int? = nil) {
        let route = PagesRoute.page(PageRoute(yard: yard, bead: bead, version: version))
        guard pagesPath.last != route else { return }
        pagesPath.append(route)
    }

    /// Selects the Pages tab at its list: the selected yard's pages.
    func showPages() {
        searchShown = false
        place = .pages
        pagesPath = []
    }

    /// Opens the page from wherever the person stands: the tab switches to
    /// Pages, then the page is pushed over its list. A conversation left
    /// this way stays Chat's, for the way back to the tab.
    func showPage(yard: String, bead: String, version: Int? = nil) {
        showPages()
        openPage(yard: yard, bead: bead, version: version)
    }

    /// Pushes the depot's line, unless it is the one pushed already.
    func openDepotLine(yard: String, depot: String) {
        let route = LinesRoute.depot(DepotRoute(yard: yard, depot: depot))
        guard linesPath.last != route else { return }
        linesPath.append(route)
    }

    /// Pops the pushed lines and beads for which `gone` holds: a yard
    /// switched away from, or a flow or a bead the board no longer
    /// holds, leaves for what is under it.
    func closeLines(where gone: (LinesRoute) -> Bool) {
        guard linesPath.contains(where: gone) else { return }
        linesPath.removeAll(where: gone)
    }

    /// Pops the pushed pages for which `gone` holds: a yard switched away
    /// from leaves the stack for its list.
    func closePages(where gone: (PagesRoute) -> Bool) {
        guard pagesPath.contains(where: gone) else { return }
        pagesPath.removeAll(where: gone)
    }

    /// Pops the decision where it is the one pushed: an answered card
    /// leaves for the list.
    func closeDecision(yard: String, bead: String, ask: Int64) {
        if decidePath.last == DecisionRoute(yard: yard, bead: bead, ask: ask) {
            decidePath.removeLast()
        }
    }

    /// Pair another yard, over the tabs.
    func showPair() {
        pairing = true
    }

    /// Sign in, over the Pair screen or the tabs.
    func showSignIn(again: Bool) {
        searchShown = false
        signIn = SignInRequest(again: again)
    }

    /// A wake without a usable target opens the yard drawer over Chat.
    func showYardList() {
        searchShown = false
        place = .chat
        showYards()
    }

    /// The sign-in finished: its cover shuts.
    func didSignIn() {
        signIn = nil
    }

    /// The pairing finished: the Pair cover shuts and Chat opens.
    func didPair() {
        pairing = false
        place = .chat
        notice = nil
    }

    /// Removes pushed screens for a yard that is no longer paired. Chat has
    /// none: the records dropped what they kept for the yard.
    func didForgetYard(_ name: String) {
        if decidePath.contains(where: { $0.yard == name }) {
            decidePath = []
        }
        if linesPath.contains(where: { $0.yard == name }) {
            linesPath = []
        }
        if pagesPath.contains(where: { $0.yard == name }) {
            pagesPath = []
        }
    }

    /// Every yard forgotten: the stacks are cleared for the Pair root.
    func didForgetAll() {
        pairing = false
        yardListShown = false
        crewShown = false
        providersShown = false
        searchShown = false
        confirmingForget = false
        renaming = false
        signIn = nil
        place = .chat
        decidePath = []
        linesPath = []
        pagesPath = []
    }
}
