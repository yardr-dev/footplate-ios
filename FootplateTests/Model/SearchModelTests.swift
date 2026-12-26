@testable import Footplate
import Foundation
import XCTest

// The search of one yard over a fake-followed yard: one call for letters typed
// quickly, a late answer to older words dropped, each step further asked by the
// last row alone, a yard that has no `Search` asked once, one that is away
// asked again when it is back, words typed before the follower is there asked
// once it is, and what each kind of row opens. The pause runs on a clock of the
// test's own. (Android's `SearchModelTest`; which of a line's route and a
// depot's line opens is `LineModelTests`'.)

@MainActor
final class SearchModelTests: XCTestCase {
    private var laptop: FakeFollowed!
    private var followers: [String: any Followed] = [:]
    private var records: Records!
    private var nav: Nav!
    private var line: LineModel!
    private var model: SearchModel!
    private var clock: TestClock!

    override func setUp() async throws {
        try await super.setUp()
        laptop = FakeFollowed()
        laptop.up(Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "laptop"), head: 151, settings: Settings(),
            user: User(name: "jo"), crew: [], users: [], inbox: Inbox(), notifications: Notifications(),
            asks: OpenQueue()
        ))
        laptop.board = board()
        laptop.found = ["notes": Found(beads: [FoundBead(id: "yd-notes", title: "Publish the notes")])]
        followers = ["laptop": laptop]
        records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: "https://edge.example")
        records.keepSession(account: "jo@example.com", handle: "jo", session: "ory_st_search")
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        nav = Nav(place: .decide, records: records)
        let mailroom = Mailroom()
        mailroom.setFollowers(["laptop": laptop])
        line = LineModel(
            followers: { [unowned self] in followers }, records: records,
            pairer: Pairer(edge: try FakeYard().edge(), records: records), nav: nav,
            conversation: ConversationModel(mailroom: mailroom), origins: { _ in "https://edge.example" }
        )
        clock = TestClock()
        model = opened()
    }

    override func tearDown() async throws {
        model.hidden()
        line.leave()
        model = nil
        line = nil
        nav = nil
        records = nil
        laptop = nil
        followers = [:]
        try await super.tearDown()
    }

    /// The search opened as the header's magnifier opens it, and on screen.
    private func opened() -> SearchModel {
        let model = SearchModel(
            yard: "laptop", followers: { [unowned self] in followers }, nav: nav, line: line, clock: clock
        )
        model.shown()
        return model
    }

    /// The words typed, and the pause after them past.
    private func typed(_ words: String) async throws {
        model.query = words
        _ = try await waitPending(clock)
        clock.advance(searchPause)
    }

    private func waitFor(_ what: String, line: UInt = #line, _ match: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !match() {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what); searches=\(laptop.searches)", line: line)
                throw TestTimeout(what: what)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private func waitSearches(_ count: Int, line: UInt = #line) async throws {
        try await waitFor("\(count) searches", line: line) { self.laptop.searches.count == count }
    }

    func testFiveLettersTypedQuicklyMakeOneCallAndTheKeyboardAsksAtOnce() async throws {
        for words in ["n", "no", "not", "note", "notes"] {
            model.query = words
            _ = try await waitPending(clock)
            clock.advance(.milliseconds(100))
        }
        XCTAssertEqual(laptop.searches, [])
        clock.advance(searchPause)
        try await waitFor("the rows") { self.model.found != nil }
        XCTAssertEqual(model.found?.beads.map(\.id), ["yd-notes"])
        XCTAssertEqual(laptop.searches, ["notes false false"])

        // A trailing space asks nothing; no words have no rows and no call.
        model.query = "notes "
        model.query = ""
        XCTAssertNil(model.found)
        XCTAssertEqual(clock.pending(), [])

        // The keyboard's Search asks at once, and not again while the yard has
        // it: a second ask would drop the first's answer.
        laptop.holdNextSearch = true
        model.query = "notes"
        model.search()
        try await waitSearches(2)
        model.search()
        laptop.releaseSearch()
        try await waitFor("the answer") { self.model.found != nil }
        XCTAssertEqual(laptop.searches, ["notes false false", "notes false false"])
    }

    func testALateAnswerToOlderWordsIsDropped() async throws {
        laptop.found = ["rail": Found(more: 1), "rails": Found(more: 2)]
        laptop.holdNextSearch = true
        try await typed("rail")
        try await waitSearches(1)
        try await typed("rails")
        try await waitFor("the newer answer") { self.model.found?.more == 2 }
        laptop.releaseSearch()
        try await waitFor("the older answer") { self.laptop.searchesAnswered == 2 }
        XCTAssertEqual(model.found?.more, 2)
    }

    func testTheLastRowLooksFurtherAndTheNextWordsAreQuickAgain() async throws {
        try await typed("notes")
        try await waitFor("the rows") { self.model.found != nil }
        XCTAssertEqual(model.depth, .quick)
        XCTAssertEqual(model.depth.further?.words, "Search inside beads")
        laptop.holdNextSearch = true
        model.further()
        try await waitSearches(2)
        // Pressed again while the first press is with the yard.
        model.further()
        laptop.releaseSearch()
        try await waitFor("inside the beads") { self.model.depth == .inside }
        XCTAssertEqual(laptop.searches.count, 2)
        XCTAssertEqual(model.depth.further?.words, "Search inside older closed beads too")
        model.further()
        try await waitFor("inside every bead") { self.model.depth == .every }
        XCTAssertNil(model.depth.further)
        try await typed("note")
        try await waitFor("quick again") { self.model.depth == .quick }
        XCTAssertEqual(
            laptop.searches,
            ["notes false false", "notes true false", "notes true true", "note false false"]
        )
    }

    func testAYardWithNoSearchIsAskedOnce() async throws {
        laptop.searchRefuse = .refused(code: "error", message: "no such method Search")
        try await typed("notes")
        try await waitFor("too old") { self.model.quietLine == searchTooOld }
        XCTAssertNil(model.found)
        model.query = "rails"
        model.search()
        model.query = ""
        model.query = "notes"
        XCTAssertEqual(clock.pending(), [])
        XCTAssertEqual(model.quietLine, searchTooOld)
        XCTAssertEqual(laptop.searches.count, 1)

        // Opened anew from the header, the yard is asked again.
        model.hidden()
        model = opened()
        try await typed("notes")
        try await waitFor("too old") { self.model.quietLine == searchTooOld }
        XCTAssertEqual(laptop.searches.count, 2)
    }

    func testARefusalStandsOverTheRowsAndTheKeyboardAsksAgain() async throws {
        try await typed("notes")
        try await waitFor("the rows") { self.model.found != nil }
        laptop.searchRefuse = .refused(code: "error", message: "search: the yard is closing")
        model.further()
        try await waitFor("the refusal") { self.model.quietLine != nil }
        XCTAssertEqual(model.quietLine, "search: the yard is closing")
        XCTAssertEqual(model.depth, .quick)
        XCTAssertNotNil(model.found)
        laptop.searchRefuse = .slow
        model.search()
        try await waitFor("the slow yard") { self.model.quietLine == searchSlow }
        laptop.searchRefuse = nil
        model.search()
        try await waitFor("the answer") { self.model.depth == .inside }
        XCTAssertNil(model.quietLine)
    }

    func testAYardThatComesBackIsAskedAgainWithTheWordsKept() async throws {
        try await typed("notes")
        try await waitFor("the rows") { self.model.found != nil }
        let rows = model.found
        // The call finds it away: the words and rows stay, and it is asked
        // again when it is heard from.
        laptop.searchRefuse = .away
        model.further()
        try await waitFor("away") { self.model.quietLine == searchAway }
        XCTAssertEqual(model.found, rows)
        XCTAssertEqual(model.query, "notes")
        laptop.searchRefuse = nil
        laptop.event(Event(seq: 152, kind: "noted"))
        try await waitFor("the answer") { self.model.depth == .inside }
        XCTAssertNil(model.quietLine)

        // A follow that is down is not asked at all: the words wait for it to
        // be up. Off screen, so that the call's side alone says it is down.
        model.hidden()
        laptop.state.status = .down(words: "The yard is away", short: "away")
        try await typed("rails")
        try await waitFor("away") { self.model.quietLine == searchAway }
        XCTAssertEqual(laptop.searches.count, 3)
        model.shown()
        laptop.state.status = .up
        try await waitSearches(4)
        XCTAssertEqual(laptop.searches.last, "rails false false")
        try await waitFor("back") { self.model.quietLine == nil }
    }

    func testWordsTypedBeforeTheFollowerIsThereAreAskedOnceItIs() async throws {
        model.hidden()
        followers = [:]
        model = opened()
        model.query = "notes"
        // The watch waits for the follower, the search for its pause, and then
        // both wait for the follower.
        _ = try await waitPending(clock, count: 2)
        clock.advance(searchPause)
        _ = try await waitPending(clock, count: 2)
        XCTAssertEqual(laptop.searches, [])
        followers = ["laptop": laptop]
        clock.advance(searchFollowerPause)
        try await waitFor("the rows") { self.model.found != nil }
        XCTAssertEqual(laptop.searches, ["notes false false"])
    }

    /// Each kind sets the route it should, over an older card left on the
    /// lines stack; a bead opens in its sheet, over what is shown.
    func testEachKindOfRowOpensWhatItNames() async throws {
        let older = LinesRoute.bead(BeadRoute(yard: "laptop", bead: "yd-old"))
        nav.searchShown = true
        nav.linesPath = [older]
        model.openBead("yd-train")
        XCTAssertEqual(model.sheetShown, BeadRoute(yard: "laptop", bead: "yd-train"))
        XCTAssertTrue(nav.searchShown)
        XCTAssertEqual(nav.place, .decide)
        XCTAssertEqual(nav.linesPath, [older])
        try await waitFor("the card") { self.line.card(for: BeadRoute(yard: "laptop", bead: "yd-train")) != nil }

        model.openDepot("yard")
        XCTAssertFalse(nav.searchShown)
        XCTAssertEqual(nav.place, .lines)
        XCTAssertEqual(nav.linesPath, [.depot(DepotRoute(yard: "laptop", depot: "yard"))])

        nav.searchShown = true
        nav.place = .pages
        model.openLine(FoundLine(name: "default", depot: "yard"))
        XCTAssertFalse(nav.searchShown)
        XCTAssertEqual(nav.place, .lines)
        try await waitFor("the route") {
            self.nav.linesPath == [.line(LineRoute(yard: "laptop", depot: "yard", flow: "default"))]
        }

        nav.searchShown = true
        model.openCrew("signalman")
        XCTAssertFalse(nav.searchShown)
        XCTAssertEqual(nav.place, .chat)
        XCTAssertEqual(records.kept.lastWith, ["laptop": "signalman"])
    }

    /// The bead sheet's buttons shut the search, then do what they do from
    /// Chat.
    func testTheBeadSheetsButtonsShutTheSearchAndGoWhereTheyGoFromChat() {
        model.openBead("yd-train")
        nav.searchShown = true
        model.openOnLine(BeadRoute(yard: "laptop", bead: "yd-gate"))
        XCTAssertNil(model.sheetShown)
        XCTAssertFalse(nav.searchShown)
        XCTAssertEqual(nav.place, .lines)
        XCTAssertEqual(nav.linesPath, [.bead(BeadRoute(yard: "laptop", bead: "yd-gate"))])

        model.openBead("yd-train")
        nav.searchShown = true
        model.openAsk(bead: "yd-train", ask: 4)
        XCTAssertNil(model.sheetShown)
        XCTAssertFalse(nav.searchShown)
        XCTAssertEqual(nav.place, .decide)
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-train", ask: 4)])

        model.openBead("yd-weekend")
        nav.searchShown = true
        model.openPage(PageRoute(yard: "laptop", bead: "yd-weekend"))
        XCTAssertNil(model.sheetShown)
        XCTAssertFalse(nav.searchShown)
        XCTAssertEqual(nav.place, .pages)
        XCTAssertEqual(nav.pagesPath, [.page(PageRoute(yard: "laptop", bead: "yd-weekend"))])
    }

    private func board() -> Flows {
        Flows(
            travelling: 2,
            depots: [
                FlowDepot(
                    name: "yard",
                    flows: [
                        DepotFlow(
                            name: "default",
                            stages: [
                                FlowStage(
                                    stage: "new", group: "builders",
                                    beads: [
                                        FlowBead(bead: "yd-train", title: "Release train"),
                                        FlowBead(bead: "yd-gate", title: "Mend the gate"),
                                    ]
                                ),
                            ]
                        ),
                    ]
                ),
            ]
        )
    }
}
