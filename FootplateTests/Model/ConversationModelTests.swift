@testable import Footplate
import Observation
import UIKit
import XCTest
import os

// A long-press on a letter offers its whole text to copy, the
// person's own and the yard's alike; a letter with no text (an
// image alone) offers nothing. A known full id chips in mail, and an
// unknown one is asked about once: the yard confirming it chips it,
// refusing it leaves it plain, and answering nothing for want of a
// link asks again when mail next comes into view. A chip's tap
// presents the bead as a sheet over the conversation, leaving the
// tab alone. An open ask a letter names stands under it as a preview,
// by footplate's rules: a number alone where one bead carries it, the
// bead's own with `on`, once each, in the order named, and gone with
// the board that decides it; one the yard will take the default of says what
// the yard will do in place of that it waits. A letter's pictures stand in rows keyed by
// their place, so one picture carried twice is two rows under two keys.
// The composer's microphone (footplate-ios-tedd) is held over a fake
// recognizer: the gate read as the composer appears, the first tap's line
// and prompts, the words written after the draft, a stop that keeps them, a
// cross that puts the draft back, a send that ends the recording first,
// what a call, the background or a typed edit does to it, silence and
// failure, and the engine opened once per tap and shut once per recording.
// A letter's files are rows with a Save (footplate-ios-6frj): the file is
// fetched, checked against its hash and written for the Files dialog under
// its hash, and the row says why a save did not come to a file.
@MainActor
final class ConversationModelTests: XCTestCase {
    private var home: FakeFollowed!
    private var mailroom: Mailroom!
    private var model: ConversationModel!
    private var dictation: FakeDictation!
    private var timers: FakeTimers!
    private var unlock: FakeUnlock!
    /// A directory of the test's own, with the model's saved files in its
    /// `saves`: a model that saved into the app's temporary directory would
    /// leave files there.
    private var base: URL!
    private var saves: URL { base.appendingPathComponent("saves") }

    override func setUp() async throws {
        try await super.setUp()
        home = FakeFollowed()
        mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        dictation = FakeDictation()
        unlock = FakeUnlock()
        let timers = FakeTimers()
        self.timers = timers
        base = FileManager.default.temporaryDirectory.appendingPathComponent("conversation-\(UUID().uuidString)")
        model = makeModel(saves: base.appendingPathComponent("saves"))
    }

    /// A model whose two bounds, the stop's wait for the final words and the
    /// quiet time, are waits the test lets go: none ends by itself.
    private func makeModel(saves: URL) -> ConversationModel {
        let now = parseInstant("2026-10-08T10:11:00Z")!
        let timers = self.timers!
        return ConversationModel(
            mailroom: mailroom, saves: saves, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! },
            unlock: unlock, title: { _ in "south" },
            dictation: dictation, finalWait: .seconds(3), quietWait: .seconds(60),
            wait: { try await timers.wait($0) }
        )
    }

    override func tearDown() async throws {
        model.leave()
        model = nil
        try? FileManager.default.removeItem(at: base)
        base = nil
        mailroom = nil
        home = nil
        dictation = nil
        timers = nil
        unlock = nil
        try await super.tearDown()
    }

    func testCopyMessageOffersTheLettersWholeText() {
        let rows: [(text: String, copy: String?)] = [
            ("Meet at the shed.", "Meet at the shed."),
            ("Read https://x.example/a then.", "Read https://x.example/a then."),
            ("", nil),
        ]
        for (text, copy) in rows {
            let theirs = Shown(seq: 1, mine: false, text: text, time: "09:30")
            XCTAssertEqual(copyableMessage(theirs), copy, text)
            let mine = Shown(seq: 2, mine: true, text: text, time: "09:31")
            XCTAssertEqual(copyableMessage(mine), copy, "own: \(text)")
        }
    }

    /// The same bytes picked twice reach the conversation as two files of
    /// one hash. Their rows are keyed by place, in the order drawn: keyed by
    /// the hash they would share one id, which SwiftUI warns of, and may
    /// reuse one row's view for both.
    func testALetterCarryingOnePictureTwiceKeysItsRowsByPlace() {
        let first = ShownImage(hash: "aa", name: "photo 1.jpg", bytes: Data([1]))
        let again = ShownImage(hash: "aa", name: "photo 2.jpg", bytes: Data([1]))
        let other = ShownImage(hash: "bb", name: "photo 3.jpg", missed: true)
        XCTAssertEqual(first.hash, again.hash)
        let letter = Shown(seq: 1, mine: true, text: "", time: "09:30", images: [first, again, other])
        XCTAssertEqual(placedImages(letter), [
            PlacedImage(id: 0, image: first),
            PlacedImage(id: 1, image: again),
            PlacedImage(id: 2, image: other),
        ])
        // A letter of words alone has no row.
        XCTAssertEqual(placedImages(Shown(seq: 2, mine: false, text: "Hello.", time: "09:31")), [])
    }

    /// A known full id chips, and a closed bead chips once the yard
    /// confirms it; the yard is asked once per id the mail names, never
    /// for one the app knows or a bare suffix.
    func testKnownIdsChipAndTheYardConfirmsTheRestOnceEach() async throws {
        home.up(loaded(open: [OpenAsk(bead: "yd-links", ask: 3, question: "Move the links?", asker: "signalman")]))
        home.pages["yardmaster|0"] = Page(letters: [
            Letter(seq: 1, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "Landed yd-old; yd-links moves next, past bay w311."),
        ], more: false)
        home.holdBeadReads("yd-old", count: 1)
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the letters") { [model] in model?.state.letters.count == 1 }
        try await waitFor("the question") { [home] in home?.beadAsked == ["yd-old"] }
        XCTAssertEqual(model.state.knownBeads, ["yd-links"])
        home.releaseBeadRead("yd-old")
        try await waitFor("the confirmation") { [model] in model?.state.knownBeads == ["yd-links", "yd-old"] }
        XCTAssertEqual(home.beadAsked, ["yd-old"], "the known id and the bare suffix are no question")
    }

    /// An id the yard refuses stays plain, and is asked once: a refusal
    /// answers the question.
    func testAnIdTheYardRefusesStaysPlainAndIsAskedOnce() async throws {
        home.beadRefuse = ApiError.refused(code: "no_bead", message: "no bead yd-old")
        home.up(loaded())
        home.pages["yardmaster|0"] = Page(letters: [
            Letter(seq: 1, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "Landed yd-old."),
        ], more: false)
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the letters") { [model] in model?.state.letters.count == 1 }
        try await waitFor("the question") { [home] in home?.beadAsked == ["yd-old"] }
        XCTAssertTrue(model.state.knownBeads.isEmpty)
        // Mail coming into view again asks nothing more.
        model.leave()
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the letters again") { [model] in model?.state.letters.count == 1 }
        try await waitFor("the second page read") { [home] in home?.completedPageCalls.count == 2 }
        XCTAssertEqual(home.beadAsked, ["yd-old"])
    }

    /// An id the yard did not answer for want of a link is asked again
    /// when mail next comes into view.
    func testAnIdUnansweredForWantOfALinkIsAskedAgain() async throws {
        home.beadRefuse = ApiError.away
        home.up(loaded())
        home.pages["yardmaster|0"] = Page(letters: [
            Letter(seq: 1, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "Landed yd-old."),
        ], more: false)
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the letters") { [model] in model?.state.letters.count == 1 }
        try await waitFor("the first question") { [home] in home?.beadAsked == ["yd-old"] }
        try await waitFor("the first answer") { [home] in home?.beadCompleted == ["yd-old"] }
        XCTAssertTrue(model.state.knownBeads.isEmpty)
        home.beadRefuse = nil
        model.leave()
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the second question") { [home] in home?.beadAsked == ["yd-old", "yd-old"] }
        try await waitFor("the confirmation") { [model] in model?.state.knownBeads == ["yd-old"] }
    }

    /// The yard's notices name beads too: a known id chips, and an
    /// unknown one is asked once.
    func testTheYardsNoticesNameBeadsToo() async throws {
        home.up(loaded(
            open: [OpenAsk(bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster")],
            notices: [Notification(seq: 11, at: "2026-10-08T09:31:00Z", kind: "noted", bead: "yd-shed", text: "yd-shed noted; see yd-links (ask 3)")]
        ))
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: yardRow)
        try await waitFor("the notices") { [model] in model?.state.letters.count == 1 }
        try await waitFor("the confirmation") { [model] in model?.state.knownBeads == ["yd-links", "yd-shed"] }
        XCTAssertEqual(home.beadAsked, ["yd-shed"])
        XCTAssertEqual(model.state.letters.map(\.asks), [[]], "a notice names an ask, and no preview stands under it: mail alone has them, as the desktop's")
    }

    /// Reading the state of a long conversation stays cheap
    /// (footplate-ios-g0jx): a stamp per letter once made a fresh
    /// formatter per letter, so one reading of three hundred letters
    /// cost about 67 ms on the simulator and the screen paid it once
    /// per bubble. Fifty readings that took about 3.3 s there must
    /// stay well under this bound; it is a simulator bound, not a
    /// phone's, and set loose for a slower Mac.
    func testReadingALongConversationStateStaysCheap() async throws {
        var all: [Letter] = []
        for seq in 1...300 {
            let mine = seq % 2 == 0
            all.append(Letter(
                seq: Int64(seq), at: "2026-10-08T09:30:00Z",
                from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo",
                text: seq % 10 == 0 ? "Is ask 3 on yd-links yours?" : "All quiet through the night watch.", read: true
            ))
        }
        home.up(Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"),
            head: 300,
            settings: Settings(),
            user: User(name: "jo"),
            crew: [CrewMember(name: "yardmaster", enabled: true, state: "running", status: "working")],
            users: [User(name: "jo")],
            inbox: Inbox(mail: all, unread: 0, last: 0, from: []),
            notifications: Notifications(),
            // An open ask thirty letters name: each reading finds it in all
            // of them and draws it under the first.
            asks: OpenQueue(open: [OpenAsk(bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster", since: "2026-10-08T09:00:00Z")])
        ))
        func page(before: Int64) -> Page {
            let older = before > 0 ? all.filter { $0.seq < before } : all
            let slice = Array(older.suffix(30))
            return Page(letters: slice, more: older.count > slice.count)
        }
        home.pages["yardmaster|0"] = page(before: 0)
        var before: Int64 = 271
        while before > 1 {
            home.pages["yardmaster|\(before)"] = page(before: before)
            before -= 30
        }
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the first page") { [model] in model?.state.letters.count == 30 }
        try await settle()
        XCTAssertEqual(home.beadAsked, ["yd-links"], "an opening reads the open ask's bead")
        var loads = 0
        while model.state.more, loads < 20 {
            loads += 1
            await model.older()
        }
        XCTAssertEqual(model.state.letters.count, 300)
        XCTAssertEqual(model.state.letters.filter { !$0.asks.isEmpty }.map(\.seq), [10])
        XCTAssertTrue(model.state.put.isEmpty)
        // One reading to warm the formatters, then fifty against the clock.
        _ = model.state
        let start = ContinuousClock.now
        for _ in 0..<50 { _ = model.state.letters.count }
        let elapsed = start.duration(to: .now)
        print("plain: fifty readings took \(elapsed)")
        XCTAssertLessThan(elapsed, .milliseconds(1500), "fifty readings of a 300 letter state took \(elapsed)")

        // The thread a card-heavy demo yard holds (footplate-ios-v8xe).
        try await openCardHeavyConversation()
        // What one opening reads: the two ids its letters name that the
        // queue does not, the beads of the four open asks it draws and of
        // the six more whose decided asks its letters name, and the three
        // open ones again once the history lands. None for the hundred
        // decided asks no letter names.
        XCTAssertEqual(home.beadAsked.sorted(), [
            "yd-4k2m", "yd-7h9q", "yd-9w1x", "yd-n0", "yd-n0", "yd-n1", "yd-n2", "yd-n3", "yd-n3",
            "yd-n4", "yd-n5", "yd-n6", "yd-n6", "yd-n7", "yd-n8",
        ])
        loads = 0
        while model.state.more, loads < 20 {
            loads += 1
            await model.older()
        }
        XCTAssertEqual(model.state.letters.count, 294)
        XCTAssertEqual(model.state.asks.count, 132)
        _ = model.state
        let again = ContinuousClock.now
        for _ in 0..<50 { _ = model.state.letters.count }
        let cards = again.duration(to: .now)
        print("card-heavy: fifty readings took \(cards)")
        XCTAssertLessThan(cards, .milliseconds(1500), "fifty readings of a card-heavy state took \(cards)")

        // The screen draws the letters and cards from `thread`, and nothing
        // a keystroke writes is read for it: typing redraws none of them.
        let redrawn = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = model.thread
        } onChange: {
            redrawn.withLock { $0 = true }
        }
        let asked = unlock.gateReads
        model.draft("On my way")
        XCTAssertFalse(redrawn.withLock { $0 }, "a keystroke changed what the letters and cards are drawn from")
        _ = model.composing
        XCTAssertEqual(unlock.gateReads, asked, "the composer asks the phone nothing")
        // The phone's gate is asked once a reading, however many cards need
        // it: it is a call to a system service on the main actor.
        _ = model.thread
        XCTAssertEqual(unlock.gateReads, asked + 1)
        XCTAssertEqual(model.composing.draft, "On my way")
        XCTAssertEqual(model.state.draft, "On my way")
        // A pick on a card does.
        model.chooseInline(bead: "yd-n0", ask: 101, option: 2)
        XCTAssertTrue(redrawn.withLock { $0 })

        // Typing on a card does not: its view alone reads its words and the
        // number typed back.
        redrawn.withLock { $0 = false }
        withObservationTracking {
            _ = model.thread
        } onChange: {
            redrawn.withLock { $0 = true }
        }
        let told = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = model.wordsShown(bead: "yd-n0", ask: 101)
        } onChange: {
            told.withLock { $0 = true }
        }
        model.wordsInline(bead: "yd-n0", ask: 101, "Only at night")
        model.typedInline(bead: "yd-n0", ask: 101, "10")
        XCTAssertFalse(redrawn.withLock { $0 }, "a keystroke on a card changed what the letters and cards are drawn from")
        XCTAssertTrue(told.withLock { $0 }, "the card's own view was not told of its words")
        XCTAssertEqual(model.typedShown(bead: "yd-n0", ask: 101), "10")
        XCTAssertEqual(card("yd-n0", 101)?.words, "Only at night")
        XCTAssertEqual(card("yd-n0", 101)?.typed, "10")
    }

    /// The yardmaster's thread of the demo yard with `DEMO_ASKS=many`, opened
    /// as a follower loads it: the open asks alone, the decided history read
    /// once the letters name an ask the queue does not hold, and the beads of
    /// the cards read one by one. Puts `home`, `mailroom` and `model` of its
    /// own in the test's.
    private func openCardHeavyConversation() async throws {
        let now = parseInstant("2026-10-08T10:11:00Z")!
        let yard = DemoYard(now: { now }, demoAsks: "many")
        model.leave()
        home = FakeFollowed()
        mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        model = makeModel(saves: saves)
        home.up(Loaded(
            me: yard.me, head: yard.head, settings: yard.settings, user: yard.user(DemoYard.user),
            crew: yard.crew, users: yard.users, inbox: yard.inbox(limit: 0),
            notifications: yard.notifications, asks: OpenQueue(open: yard.asks.open)
        ))
        home.asksAgain = yard.asks
        var before: Int64 = 0
        repeat {
            let page = yard.conversation(a: DemoYard.user, b: DemoYard.coordinator, limit: conversationPage, before: before)
            home.pages["yardmaster|\(before)"] = page
            before = page.more ? page.letters.first?.seq ?? 0 : 0
        } while before > 0
        for id in Set(yard.asks.open.map(\.bead) + yard.asks.decided.map(\.bead)) {
            home.beads[id] = yard.bead(id)
        }
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the first page") { [model] in model?.state.letters.count == 30 }
        try await waitFor("the history") { [mailroom] in mailroom?.boards[""]?.decided.isEmpty == false }
        try await settle()
    }

    /// Lets what the model has under way end: the bead reads it began.
    private func settle() async throws {
        var seen = -1
        while home.beadAsked.count != seen || home.beadCompleted.count != home.beadAsked.count {
            seen = home.beadAsked.count
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    /// A chip's tap presents the bead as a sheet over the conversation
    /// and leaves the tab on Chat: nothing is pushed, nowhere
    /// switched. The sheet shuts, and never follows to another
    /// conversation.
    func testAChipsTapPresentsTheSheetAndLeavesTheTabAlone() {
        let nav = Nav()
        model.open(yard: "", with: "yardmaster")
        XCTAssertNil(model.state.sheet)
        model.openBead("yd-old")
        XCTAssertEqual(model.state.sheet, BeadRoute(yard: "", bead: "yd-old"))
        XCTAssertEqual(nav.place, .chat)
        model.closeBeadSheet()
        XCTAssertNil(model.state.sheet)
        model.openBead("yd-old")
        model.open(yard: "", with: "signalman")
        XCTAssertNil(model.state.sheet, "the sheet never follows to another conversation")
    }

    // MARK: - The asks a letter names

    /// An open ask of the queue from the yardmaster, 7 minutes old at the
    /// model's 10:11.
    private func openAsk(_ bead: String, _ ask: Int64, _ question: String = "Move the links?") -> OpenAsk {
        OpenAsk(bead: bead, ask: ask, question: question, asker: "yardmaster", since: "2026-10-08T10:04:00Z")
    }

    private func decidedAsk(_ bead: String, _ ask: Int64) -> DecidedAsk {
        DecidedAsk(bead: bead, ask: ask, question: "Move the links?", asker: "yardmaster", state: "answered")
    }

    private func mail(_ seq: Int64, _ text: String, mine: Bool = false) -> Letter {
        Letter(seq: seq, at: "2026-10-08T09:3\(seq):00Z", from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo", text: text)
    }

    /// Opens the conversation with the yardmaster over `letters` and a
    /// board holding `open` and `decided`.
    private func openConversation(_ letters: [Letter], open: [OpenAsk] = [], decided: [DecidedAsk] = []) async throws {
        home.up(loaded(open: open, decided: decided))
        home.pages["yardmaster|0"] = Page(letters: letters, more: false)
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the letters") { [model] in model?.state.letters.count == letters.count }
    }

    /// An open ask a letter names, the person's own or another's, stands
    /// under the first that does, as a preview while its bead is not read: its
    /// kind and number, how long it waits and the question's first line. A
    /// re-ask and a letter that names none have none, and a later letter that
    /// names it again has no second card.
    func testAnOpenAskALetterNamesStandsUnderIt() async throws {
        try await openConversation([
            mail(1, "I put the grant to you as a card (ask 3)."),
            mail(2, "The turn (yd-zulu) waits, and re-ask 4 stands plain."),
            mail(3, "First.\n\n- See ask 3 again.", mine: true),
        ], open: [openAsk("yardr-n8ta", 3, "Grant yardmaster replace on google-docs?\nIt reads the documents.")])
        let preview = AskPreview(bead: "yardr-n8ta", ask: 3, kind: "ask", question: "Grant yardmaster replace on google-docs?", waits: "7m")
        XCTAssertEqual(model.state.letters.map(\.asks), [[.preview(preview)], [], []])
        XCTAssertTrue(model.state.put.isEmpty, "a card a letter names stands under it alone")
        XCTAssertEqual(preview.head, "Waiting on you · ask 3 · asked 7m")
    }

    /// Several asks a letter names stand in the order its words name them,
    /// not the queue's, and one named twice stands once, however it is named
    /// and in however many letters.
    /// A decided ask listed by the yard also stands in place with its state.
    func testSeveralAsksStandInTheOrderNamedEachOnce() async throws {
        try await openConversation([
            mail(1, "ask 5 first, ask 3 on yd-b, ask 5 again, ask 3 and ask 2."),
            mail(2, "ask 3, then ask 5 on yd-a."),
        ], open: [openAsk("yd-a", 5), openAsk("yd-b", 3)], decided: [decidedAsk("yd-c", 2)])
        XCTAssertEqual(model.state.letters.map { $0.asks.map(\.id) }, [["yd-a 5", "yd-b 3", "yd-c 2"], []])
    }

    /// A number two beads share and one the yard does not list stay plain
    /// words; with its bead a shared number is one ask again, a uniquely
    /// listed decided ask shows its state, and an ask on a bead that does not
    /// carry it stays plain.
    func testASharedOrUnknownAskStaysPlainAndADecidedOneShowsItsState() async throws {
        try await openConversation([
            mail(1, "ask 3, ask 99 and ask 2."),
            mail(2, "ask 3 on yardr-n8ta is yours."),
            mail(3, "ask 4 is open on one bead and decided on another."),
            mail(4, "ask 3 on yardr-9zzz and ask 2 on yardr-n8ta."),
        ], open: [openAsk("yardr-n8ta", 3), openAsk("yardr-3msx", 3), openAsk("yardr-4aaa", 4)],
        decided: [decidedAsk("yardr-n8ta", 2), decidedAsk("yardr-4bbb", 4)])
        XCTAssertEqual(model.state.letters.map { $0.asks.map(\.id) }, [["yardr-n8ta 2"], ["yardr-n8ta 3"], [], []])
        XCTAssertEqual(model.state.letters[0].asks.first?.cardState?.done, "answered")
    }

    /// A secret ask shows the first line of its question with its kind in
    /// the head, and no value: the queue holds none. A run ask says its
    /// kind. The first line is the first that says something, in plain words.
    func testASecretAndARunAskKeepTheirKindAndTheirFirstLine() async throws {
        let secret = OpenAsk(
            bead: "yd-s", ask: 9, question: "\n  Give yardmaster the GitHub token\r\nand where it goes\u{2028}and more",
            asker: "yardmaster", since: "2026-10-08T10:11:00Z", secret: Secret(source: "github", env: ["TOKEN"], line: "The GitHub token")
        )
        let run = OpenAsk(
            bead: "yd-r", ask: 10, question: "Ring\u{7} the\tbell?",
            asker: "yardmaster", since: "2026-10-06T10:11:00Z", run: Run(command: "yardr doctor")
        )
        try await openConversation([mail(1, "ask 9 and ask 10")], open: [secret, run])
        let asks = model.state.letters[0].asks.compactMap(\.preview)
        XCTAssertEqual(asks, [
            AskPreview(bead: "yd-s", ask: 9, kind: "secret ask", question: "Give yardmaster the GitHub token", waits: "now"),
            AskPreview(bead: "yd-r", ask: 10, kind: "run ask", question: "Ring the\tbell?", waits: "2d"),
        ])
        XCTAssertEqual(asks.map(\.head), ["Waiting on you · secret ask 9 · asked now", "Waiting on you · run ask 10 · asked 2d"])
        let now = parseInstant("2026-10-08T10:11:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        for ask in [secret, run, openAsk("yd-plain", 11)] {
            let beadAsk = BeadAsk(
                ask: ask.ask, since: ask.since, question: ask.question,
                secret: ask.secret, run: ask.run
            )
            XCTAssertEqual(askPreview(of: beadAsk, bead: ask.bead, now: now, zone: zone),
                           askPreview(of: ask, now: now, zone: zone))
        }
        // A part the yard gave no word for leaves the head.
        XCTAssertEqual(AskPreview(bead: "yd-s", ask: 25527, kind: "ask", question: "", waits: "").head, "Waiting on you · ask 25527")
    }

    /// An ask the yard will take the default of is no wait, and its preview
    /// says what the yard will do in place of that it waits
    /// (footplate-ios-hndz): its head without "Waiting on you", and under the
    /// head the line the card says of it, with the numbers of the picks alone,
    /// the board carrying no option's label. The pair is `waitsOnPerson`'s
    /// rule: a default with no time, or a time with no default, is a plain
    /// wait and reads as before.
    func testAnAskTheYardWillTakeTheDefaultOfSaysWhatTheYardWillDoAndNotThatItWaits() async throws {
        func ask(_ number: Int64, default picks: [Int64], at: String) -> OpenAsk {
            OpenAsk(
                bead: "yd-ring", ask: number, question: "Which ring colour?", asker: "yardmaster",
                since: "2026-10-08T10:04:00Z", default: picks, defaultAt: at
            )
        }
        try await openConversation([
            mail(1, "ask 12, ask 13, ask 14, ask 15, ask 16 and ask 17 are on yd-ring."),
        ], open: [
            ask(12, default: [2], at: "2026-10-08T13:00:00Z"),
            ask(13, default: [1, 3], at: "2026-10-09T09:15:00Z"),
            ask(14, default: [2], at: ""),
            ask(15, default: [], at: "2026-10-08T13:00:00Z"),
            ask(16, default: [2], at: "not a time"),
            openAsk("yd-ring", 17),
        ])
        let asks = model.state.letters[0].asks.compactMap(\.preview)
        XCTAssertEqual(asks.map(\.ask), [12, 13, 14, 15, 16, 17])
        XCTAssertEqual(asks.map(\.head), [
            "ask 12 · asked 7m",
            "ask 13 · asked 7m",
            "Waiting on you · ask 14 · asked 7m",
            "Waiting on you · ask 15 · asked 7m",
            // The yard's time cannot be read, so the card has no line to say
            // and the preview none; the head is as it was.
            "Waiting on you · ask 16 · asked 7m",
            "Waiting on you · ask 17 · asked 7m",
        ])
        XCTAssertEqual(asks.map(\.defaultLine), [
            "No answer by 13:00: takes 2",
            "No answer by Fri 9 Oct 09:15: takes 1, 3",
            "", "", "", "",
        ])
        XCTAssertEqual(asks[0].question, "Which ring colour?", "the question stands under the line, as it did under the head")
        let now = parseInstant("2026-10-08T10:11:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        for (number, at) in [(Int64(12), "2026-10-08T13:00:00Z"), (14, ""), (16, "not a time")] {
            let open = ask(number, default: [2], at: at)
            var beadAsk = BeadAsk(ask: number, since: open.since, question: open.question, default: [2], defaultAt: at)
            XCTAssertEqual(askPreview(of: beadAsk, bead: open.bead, now: now, zone: zone),
                           askPreview(of: open, now: now, zone: zone))
            beadAsk.options = [AskOption(label: "Today"), AskOption(label: "After Friday")]
            XCTAssertEqual(askPreview(of: beadAsk, bead: open.bead, now: now, zone: zone).defaultLine,
                           defaultLine(beadAsk, now: now, zone: zone) ?? "")
        }
        // A head without the words of a wait says no more than it has.
        XCTAssertEqual(
            AskPreview(bead: "yd-ring", ask: 12, kind: "run ask", question: "", waits: "", defaultLine: "No answer by 13:00: takes 2").head,
            "run ask 12"
        )
    }

    /// The next board that decides an ask replaces its live card with its
    /// decided state inline, with nothing told to the conversation, and brings
    /// it back open when the board has it open again. If the board changes
    /// during the bead read, its older options are not left tappable.
    func testTheNextBoardMovesAnInlineAskToItsDecidedStateAndBack() async throws {
        let oldOpen = OpenAsk(
            bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster",
            since: "2026-10-08T10:04:00Z", options: [AskOption(label: "Old option")]
        )
        let newOpen = OpenAsk(
            bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster",
            since: "2026-10-08T10:04:00Z", options: [AskOption(label: "Current option")]
        )
        home.beads["yd-links"] = Bead(id: "yd-links", title: "Links", asks: [BeadAsk(
            ask: 3, question: "Move the links?", options: oldOpen.options, state: "open"
        )])
        home.holdBeadReads("yd-links", count: 1)
        try await openConversation([mail(1, "Shall I land it (ask 3 on yd-links)?")], open: [oldOpen])
        try await waitFor("the held bead read") { [home] in home?.pendingBeadReadCount("yd-links") == 1 }
        XCTAssertEqual(model.state.letters[0].asks.map(\.id), ["yd-links 3"])
        XCTAssertEqual(model.state.letters[0].asks[0].cardState?.options.map(\.label), ["Old option"])

        home.beads["yd-links"] = Bead(id: "yd-links", title: "Links", asks: [BeadAsk(
            ask: 3, question: "Move the links?", options: newOpen.options, state: "open"
        )])
        var changed = loaded(open: [newOpen])
        changed.head = 11
        home.up(changed)
        XCTAssertEqual(model.state.letters[0].asks[0].cardState?.options.map(\.label), ["Current option"])
        home.releaseBeadRead("yd-links")
        try await waitFor("the refreshed bead read") { [home] in
            home?.beadAsked.count == 2 && home?.beadCompleted.count == 2
        }
        XCTAssertEqual(model.state.letters[0].asks[0].cardState?.options.map(\.label), ["Current option"])

        var decided = loaded(open: [], decided: [DecidedAsk(
            bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster",
            state: "answered", option: 1, optionLabel: "Current option"
        )])
        decided.head = 12
        home.up(decided)
        XCTAssertEqual(model.state.letters[0].asks.map(\.id), ["yd-links 3"])
        XCTAssertEqual(model.state.letters[0].asks[0].cardState?.done, "answered: Current option")
        var reopened = loaded(open: [newOpen])
        reopened.head = 13
        home.up(reopened)
        XCTAssertEqual(model.state.letters[0].asks.map(\.id), ["yd-links 3"])
        XCTAssertNil(model.state.letters[0].asks[0].cardState?.done)
    }

    /// A plain open ask named in a letter draws Decide's options inline, and
    /// picking there sends Decide's answer call once and moves both Decide
    /// and the inline card to answered.
    func testAPlainOpenAskDrawsInlineAndPickingAnswersItOnceForDecideToo() async throws {
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: "https://edge.example")
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "tok"))
        let nav = Nav(place: .decide)
        let decisions = DecisionsModel(
            records: records, mailroom: mailroom, nav: nav,
            now: { parseInstant("2026-10-08T10:11:00Z")! }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        let beadAsk = BeadAsk(
            ask: 3, to: "jo", asker: "yardmaster", since: "2026-10-08T10:04:00Z",
            question: "Land the departures cache today?",
            options: [
                AskOption(label: "Land it today", consequence: "reaches main tonight"),
                AskOption(label: "After Friday", consequence: "waits for release"),
                AskOption(label: "You decide"),
            ],
            recommend: 1, why: "review is clean", state: "open"
        )
        home.beads["yd-links"] = Bead(id: "yd-links", title: "Departures cache", asks: [beadAsk])
        try await openConversation(
            [mail(1, "Please weigh in on ask 3 on yd-links.")],
            open: [openAsk("yd-links", 3, "Land the departures cache today?")]
        )
        try await waitFor("the inline card") { [model] in
            model?.state.letters.first?.asks.first?.cardState?.options.count == 3
        }
        let card = try XCTUnwrap(model.state.letters[0].asks[0].cardState)
        XCTAssertEqual(card.askLine, "yd-links · ask 3 · yardmaster · asked 7m")
        XCTAssertEqual(card.options.map(\.label), ["Land it today", "After Friday", "You decide"])
        XCTAssertEqual(card.options[0].recommended, true)
        XCTAssertEqual(card.options[0].why, "review is clean")
        XCTAssertEqual(card.chosen, 0)
        XCTAssertEqual(decisions.state.open.map(\.bead), ["yd-links"])

        // Picking with nothing chosen sends nothing.
        await model.pickInline(bead: "yd-links", ask: 3)
        XCTAssertTrue(home.answers.isEmpty)

        // Choose option 1 and pick: sends Decide's exact answer call once.
        model.chooseInline(bead: "yd-links", ask: 3, option: 1)
        XCTAssertEqual(model.state.letters[0].asks[0].cardState?.chosen, 1)
        home.asksAgain = Asks(
            open: [],
            decided: [DecidedAsk(
                bead: "yd-links", ask: 3, question: "Land the departures cache today?",
                asker: "yardmaster", since: "2026-10-08T10:04:00Z",
                state: "answered", option: 1, optionLabel: "Land it today"
            )]
        )
        var answeredBead = beadAsk
        answeredBead.state = "answered"
        answeredBead.option = 1
        home.beads["yd-links"] = Bead(id: "yd-links", title: "Departures cache", asks: [answeredBead])
        await model.pickInline(bead: "yd-links", ask: 3)

        XCTAssertEqual(home.answers.count, 1)
        XCTAssertEqual(home.answers[0].0, "yd-links")
        XCTAssertEqual(home.answers[0].1, 3)
        XCTAssertEqual(home.answers[0].2, 1)
        XCTAssertEqual(home.answers[0].3, "")
        XCTAssertEqual(home.answers[0].4, false)
        XCTAssertEqual(home.answersShown, [0])
        XCTAssertEqual(home.answersPicks, [[]])

        // Both Decide and the inline card now show it answered, and a second pick does nothing.
        XCTAssertTrue(decisions.state.open.isEmpty)
        XCTAssertEqual(decisions.state.decided.map(\.what), ["answered: Land it today"])
        let after = try XCTUnwrap(model.state.letters[0].asks[0].cardState)
        XCTAssertEqual(after.done, "answered: Land it today")
        model.chooseInline(bead: "yd-links", ask: 3, option: 2)
        await model.pickInline(bead: "yd-links", ask: 3)
        XCTAssertEqual(home.answers.count, 1, "an answered ask takes no pick")
    }

    /// Several-pick boxes, picture tiles, text files and the default line
    /// build through Decide's shared builder and draw with the same layout
    /// and ticks as Decide.
    func testSeveralPickPictureTilesTextFilesAndDefaultLineDrawAsInDecide() async throws {
        let pngFormat = UIGraphicsImageRendererFormat()
        pngFormat.scale = 1
        let pngA = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24), format: pngFormat).pngData { ctx in
            UIColor.systemRed.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        }
        let pngB = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24), format: pngFormat).pngData { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        }
        let hashA = sha256Hex(pngA)
        let hashB = sha256Hex(pngB)
        let textBytes = Data("Draft one: keep it brief.".utf8)
        let textHash = sha256Hex(textBytes)
        home.blobs[hashA] = pngA
        home.blobs[hashB] = pngB
        home.blobs[textHash] = textBytes

        let severalAsk = BeadAsk(
            ask: 11, to: "jo", asker: "yardmaster", since: "2026-10-08T10:04:00Z",
            question: "Which findings go first?",
            options: [
                AskOption(label: "The race"),
                AskOption(label: "The layout"),
                AskOption(label: "The slow test"),
                AskOption(label: "You decide"),
            ],
            recommend: 1, several: true, recommended: [1, 3], state: "open",
            default: [1, 3], defaultAt: "2026-10-08T13:00:00Z"
        )
        let pictureAsk = BeadAsk(
            ask: 12, to: "jo", asker: "yardmaster", since: "2026-10-08T10:04:00Z",
            question: "Which icon?",
            options: [
                AskOption(label: "Warm", file: BlobRef(hash: hashA, kind: "image/png", bytes: Int64(pngA.count), name: "warm.png")),
                AskOption(label: "Cool", file: BlobRef(hash: hashB, kind: "image/png", bytes: Int64(pngB.count), name: "cool.png")),
                AskOption(label: "You decide"),
            ],
            state: "open"
        )
        let textAsk = BeadAsk(
            ask: 13, to: "jo", asker: "yardmaster", since: "2026-10-08T10:04:00Z",
            question: "Which wording?",
            options: [
                AskOption(label: "Short", file: BlobRef(hash: textHash, kind: "text/plain; charset=utf-8", bytes: Int64(textBytes.count), name: "short.txt")),
                AskOption(label: "Keep current"),
            ],
            state: "open"
        )
        home.beads["yd-sev"] = Bead(id: "yd-sev", title: "Findings", asks: [severalAsk])
        home.beads["yd-pic"] = Bead(id: "yd-pic", title: "Icons", asks: [pictureAsk])
        home.beads["yd-txt"] = Bead(id: "yd-txt", title: "Wording", asks: [textAsk])

        try await openConversation([
            mail(1, "ask 11 on yd-sev, ask 12 on yd-pic, ask 13 on yd-txt."),
        ], open: [
            OpenAsk(bead: "yd-sev", ask: 11, question: severalAsk.question, asker: "yardmaster", since: severalAsk.since, default: [1, 3], defaultAt: "2026-10-08T13:00:00Z"),
            OpenAsk(bead: "yd-pic", ask: 12, question: pictureAsk.question, asker: "yardmaster", since: pictureAsk.since),
            OpenAsk(bead: "yd-txt", ask: 13, question: textAsk.question, asker: "yardmaster", since: textAsk.since),
        ])
        try await waitFor("all three inline cards and their files") { [model] in
            let cards = model?.state.letters.first?.asks.compactMap(\.cardState) ?? []
            guard cards.count == 3 else { return false }
            let picReady = cards[1].options.first?.file?.picture?.bytes == pngA
            let txtReady = cards[2].options.first?.file?.text == "Draft one: keep it brief."
            return picReady && txtReady
        }
        let cards = model.state.letters[0].asks.compactMap(\.cardState)
        // Several-pick card: recommended [1, 3] pre-ticked, default line with labels.
        XCTAssertTrue(cards[0].several)
        XCTAssertEqual(cards[0].ticked, [1, 3])
        XCTAssertEqual(cards[0].defaultLine, "No answer by 13:00: takes 1, 3 · The race; The slow test")
        XCTAssertEqual(cards[0].options.filter(\.defaulted).map(\.number), [1, 3])
        // Ticking option 2 adds it; sending sends picks [1, 2, 3] with option 0.
        model.chooseInline(bead: "yd-sev", ask: 11, option: 2)
        XCTAssertEqual(model.state.letters[0].asks[0].cardState?.ticked, [1, 2, 3])
        await model.pickInline(bead: "yd-sev", ask: 11)
        XCTAssertEqual(home.answers.last?.2, 0)
        XCTAssertEqual(home.answersPicks.last, [1, 2, 3])

        // Picture ask: tile layout, picture tap opens full screen without picking.
        XCTAssertEqual(cards[1].optionsLayout, .tiles)
        XCTAssertEqual(cards[1].options[0].file?.kind, .picture)
        model.openPicture(hashA)
        XCTAssertEqual(model.state.full?.hash, hashA)
        XCTAssertEqual(model.state.letters[0].asks[1].cardState?.chosen, 0)
        model.closePicture()

        // Text ask: text layout with decoded UTF-8 content.
        XCTAssertEqual(cards[2].optionsLayout, .texts)
        XCTAssertEqual(cards[2].options[0].file?.text, "Draft one: keep it brief.")
    }

    /// A secret, a sign-in code, an identity and a mapping ask keep the preview
    /// with Open card, whatever their bead says, and no call answers them
    /// here. The kinds beside them that were previews (a run, a depot push,
    /// follow-ons, a weight, words alone) are cards once their bead is read,
    /// and not from the queue's row before it.
    func testTheFourKindsAnsweredInDecideKeepThePreviewAndTheOthersAreCards() async throws {
        func row(_ bead: String, _ ask: Int64, _ change: (inout OpenAsk) -> Void) -> OpenAsk {
            var open = openAsk(bead, ask, "Shall it go?")
            change(&open)
            return open
        }
        let kept = [
            row("yd-sec", 21) { $0.secret = Secret(source: "gh", env: ["TOKEN"], line: "GitHub token") },
            row("yd-code", 24) { $0.showsCode = true },
            row("yd-who", 23) { $0.identity = Identity(source: "talk", sender: "T1") },
            row("yd-map", 29) {
                $0.identity = Identity(source: "slack", sender: "U024BE7LH", channel: "C1")
                $0.weight = [AskWeight(kind: "as-user", line: "writes who a sender is")]
            },
        ]
        let drawn = [
            row("yd-run", 20) { $0.run = Run(command: "yardr doctor") },
            row("yd-push", 22) { $0.depotPush = DepotPush(depot: "footplate", does: ["enable push"]) },
            row("yd-fol", 25) { $0.follows = [Follow(ask: 26, option: 1, command: "yardr doctor")] },
            row("yd-wgt", 27) { $0.weight = [AskWeight(kind: "trust", line: "grants access")] },
            row("yd-wrd", 28) { _ in },
        ]
        for open in kept + drawn {
            var ask = beadAsk(from: open)
            if ![20, 28].contains(open.ask) { ask.options = [AskOption(label: "Yes"), AskOption(label: "No")] }
            home.beads[open.bead] = Bead(id: open.bead, title: "Card", asks: [ask])
        }
        home.holdBeadReads("yd-run", count: 1)
        home.holdBeadReads("yd-wgt", count: 1)
        try await openConversation([
            mail(1, "ask 21, ask 24, ask 23 and ask 29."),
            mail(2, "ask 20, ask 22, ask 25, ask 27 and ask 28."),
        ], open: kept + drawn)
        try await waitFor("the held reads") { [home] in
            home?.pendingBeadReadCount("yd-run") == 1 && home?.pendingBeadReadCount("yd-wgt") == 1
        }
        XCTAssertNotNil(shown("yd-run", 20)?.preview, "a command is approved only as its bead has it")
        XCTAssertNotNil(shown("yd-wgt", 27)?.preview, "a weighty card is answered only as its bead has it")
        home.releaseBeadRead("yd-run")
        home.releaseBeadRead("yd-wgt")
        try await waitFor("the cards") { [model] in
            model?.state.letters[1].asks.compactMap(\.cardState).count == drawn.count
        }
        XCTAssertEqual(model.state.letters[0].asks.compactMap(\.preview).map(\.ask), [21, 24, 23, 29])
        for item in kept {
            model.chooseInline(bead: item.bead, ask: item.ask, option: 1)
            model.wordsInline(bead: item.bead, ask: item.ask, "a secret")
            await model.pickInline(bead: item.bead, ask: item.ask)
            await model.approveInline(bead: item.bead, ask: item.ask)
        }
        XCTAssertTrue(home.answers.isEmpty)
        XCTAssertTrue(home.approvals.isEmpty)
        XCTAssertTrue(home.gives.isEmpty)
        XCTAssertTrue(unlock.reasons.isEmpty)

        // Words alone answer as they do in Decide: option 0, and not empty.
        await model.pickInline(bead: "yd-wrd", ask: 28)
        XCTAssertTrue(home.answers.isEmpty)
        model.wordsInline(bead: "yd-wrd", ask: 28, " Make it short ")
        XCTAssertEqual(card("yd-wrd", 28)?.words, " Make it short ")
        XCTAssertEqual(model.state.draft, "", "a card's words are not the letter's draft")
        await model.pickInline(bead: "yd-wrd", ask: 28)
        XCTAssertEqual(home.answers.map(\.3), ["Make it short"])
        XCTAssertEqual(home.answers.map(\.2), [0])
    }

    /// The bead's own ask decides where the queue's row says nothing of its
    /// kind: a secret known only once the bead is read is still a preview.
    func testAKindOnlyTheBeadTellsKeepsThePreview() async throws {
        var secret = beadAsk(from: openAsk("yd-late", 31))
        secret.secret = Secret(source: "gh", env: ["TOKEN"], line: "GitHub token")
        home.beads["yd-late"] = Bead(id: "yd-late", title: "Late", asks: [secret])
        var open = openAsk("yd-late", 31)
        open.options = [AskOption(label: "Yes")]
        try await openConversation([], open: [open])
        try await waitFor("the bead") { [model] in model?.state.put.first?.ask.preview != nil }
        await model.pickInline(bead: "yd-late", ask: 31)
        XCTAssertTrue(home.answers.isEmpty)
    }

    /// The card a conversation draws for an ask, wherever it stands.
    private func shown(_ bead: String, _ ask: Int64) -> LetterAsk? {
        model.state.asks.first { $0.bead == bead && $0.ask == ask }
    }

    private func card(_ bead: String, _ ask: Int64) -> DecisionState? {
        shown(bead, ask)?.cardState
    }

    /// Opens the yardmaster's conversation on one put card, `open`, whose bead
    /// carries `ask`.
    private func openCard(_ ask: BeadAsk, open: OpenAsk) async throws {
        home.beads[open.bead] = Bead(id: open.bead, title: "Card", asks: [ask])
        try await openConversation([mail(1, "Morning.")], open: [open])
        try await waitFor("the card") { [weak self] in self?.card(open.bead, open.ask) != nil }
    }

    /// A card no letter names stands by itself in its asker's conversation,
    /// between the letters at the time it was asked, decided or open. Another's
    /// is not there, and one a letter names stands under that letter alone.
    func testACardNoLetterNamesStandsAtItsTimeInItsAskersConversation() async throws {
        func asked(_ bead: String, _ ask: Int64, _ since: String, by asker: String = "yardmaster") -> OpenAsk {
            OpenAsk(bead: bead, ask: ask, question: "Shall it go?", asker: asker, since: since, options: [AskOption(label: "Yes")])
        }
        try await openConversation([
            mail(1, "Morning."), mail(3, "See ask 7."), mail(5, "Evening."),
        ], open: [
            asked("yd-late", 9, "2026-10-08T10:00:00Z"),
            asked("yd-mid", 4, "2026-10-08T09:32:00.250Z"),
            asked("yd-named", 7, "2026-10-08T09:31:30Z"),
            asked("yd-other", 5, "2026-10-08T09:32:00Z", by: "signalman"),
            asked("yd-odd", 6, "no time"),
        ], decided: [DecidedAsk(
            bead: "yd-first", ask: 2, question: "Paint it?", asker: "yardmaster",
            since: "2026-10-08T09:00:00Z", state: "answered", option: 1, optionLabel: "Yes"
        )])
        XCTAssertEqual(model.state.rows.map(\.id), [
            .ask("yd-first 2"), .letter(1), .ask("yd-mid 4"), .letter(3), .letter(5), .ask("yd-late 9"), .ask("yd-odd 6"),
        ])
        XCTAssertEqual(model.state.letters.map { $0.asks.map(\.id) }, [[], ["yd-named 7"], []])
        XCTAssertEqual(card("yd-first", 2)?.done, "answered: Yes")
        try await waitFor("the open cards' beads") { [home] in home?.beadAsked.count == 4 }
        XCTAssertFalse(home.beadAsked.contains("yd-first"), "a decided card no letter names is drawn from its row")

        // The signalman's conversation has the signalman's.
        home.pages["signalman|0"] = Page(letters: [], more: false)
        model.open(yard: "", with: "signalman")
        try await waitFor("the other's card") { [model] in model?.state.rows.map(\.id) == [.ask("yd-other 5")] }
        // The yard's notices have none.
        model.open(yard: "", with: yardRow)
        XCTAssertTrue(model.state.rows.isEmpty)
    }

    /// While older letters wait, a card asked before the oldest letter here
    /// waits with them, and comes with its page; nothing is put before the
    /// first page is read.
    func testACardOlderThanTheLettersHereWaitsForItsPage() async throws {
        let old = OpenAsk(
            bead: "yd-old", ask: 4, question: "Shall it go?", asker: "yardmaster",
            since: "2026-10-08T09:32:30Z", options: [AskOption(label: "Yes")]
        )
        home.up(loaded(open: [old]))
        home.pages["yardmaster|0"] = Page(letters: [mail(5, "Newest.")], more: true)
        home.pages["yardmaster|5"] = Page(letters: [mail(1, "Oldest."), mail(3, "Later.")], more: false)
        home.holdPageCalls([1])
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the page asked for") { [home] in home?.asked.count == 1 }
        XCTAssertTrue(model.state.rows.isEmpty)
        home.releasePageCall(1)
        try await waitFor("the first page") { [model] in model?.state.letters.count == 1 }
        XCTAssertEqual(model.state.rows.map(\.id), [.letter(5)])
        await model.older()
        XCTAssertEqual(model.state.rows.map(\.id), [.letter(1), .ask("yd-old 4"), .letter(3), .letter(5)])
    }

    /// A put run card is approved here after its confirm alone: a cancelled
    /// unlock, one passed after the person left, and one passed on a card that
    /// changed meanwhile send nothing.
    func testARunCardIsApprovedHereOnlyAfterItsConfirm() async throws {
        var command = "yardr source add ledger.yaml"
        var open = openAsk("yd-run", 20, "Add the ledger?")
        open.run = Run(command: command)
        open.weight = [AskWeight(kind: "code", line: "runs a source's code")]
        open.follows = [Follow(ask: 21, command: "yardr source test ledger"), Follow(ask: 22, command: "yardr doctor")]
        var ask = beadAsk(from: open)
        ask.context = ["The ledger is read-only."]
        ask.run?.files = [RunFile(name: "ledger.yaml", text: "name: ledger\n")]
        try await openCard(ask, open: open)
        let drawn = try XCTUnwrap(card("yd-run", 20))
        XCTAssertTrue(drawn.approvable)
        XCTAssertEqual(drawn.weighty.count, 1)
        XCTAssertEqual(drawn.context, ["The ledger is read-only."])
        XCTAssertEqual(drawn.proposes.first, command)
        XCTAssertEqual(drawn.followsBelowCommand.count, 2)
        model.openText(bead: "yd-run", ask: 20, index: 0)
        XCTAssertEqual(model.state.text?.name, "ledger.yaml")
        model.closeText()
        XCTAssertNil(model.state.text)

        // A run whose queue changed waits for the current bead read. Approving
        // the cached command during that gap could approve what now runs.
        let changedCommand = "yardr source add replacement.yaml"
        var changedOpen = open
        changedOpen.run = Run(command: changedCommand)
        var changedAsk = ask
        changedAsk.run = changedOpen.run
        home.holdBeadReads("yd-run", count: 1)
        home.beads["yd-run"] = Bead(id: "yd-run", title: "Card", asks: [changedAsk])
        var changedBoard = loaded(open: [changedOpen])
        changedBoard.head = 11
        home.up(changedBoard)
        try await waitFor("the changed run's bead read") { [home] in home?.pendingBeadReadCount("yd-run") == 1 }
        XCTAssertNotNil(shown("yd-run", 20)?.preview)
        await model.approveInline(bead: "yd-run", ask: 20)
        XCTAssertTrue(unlock.reasons.isEmpty)
        XCTAssertTrue(home.approvals.isEmpty)
        home.releaseBeadRead("yd-run")
        try await waitFor("the refreshed run") { [weak self] in self?.card("yd-run", 20)?.proposes.first == changedCommand }
        command = changedCommand
        open = changedOpen
        ask = changedAsk

        // A run is never picked, and a cancelled unlock approves nothing.
        await model.pickInline(bead: "yd-run", ask: 20)
        XCTAssertTrue(unlock.reasons.isEmpty)
        unlock.promptResults = [false]
        await model.approveInline(bead: "yd-run", ask: 20)
        XCTAssertEqual(unlock.reasons, [approveReason(what: command, yard: "south")])
        XCTAssertTrue(home.approvals.isEmpty)
        XCTAssertNil(card("yd-run", 20)?.unlocking)

        // The person leaves while the unlock is open.
        unlock.holdNextPrompt = true
        let left = Task { @MainActor in await model.approveInline(bead: "yd-run", ask: 20) }
        await unlock.waitForPrompt()
        XCTAssertNotNil(card("yd-run", 20)?.unlocking)
        await model.approveInline(bead: "yd-run", ask: 20)
        XCTAssertEqual(unlock.reasons.count, 2, "one unlock at a time")
        model.leave()
        model.open(yard: "", with: "yardmaster")
        await unlock.resumePrompt(true)
        await left.value
        XCTAssertTrue(home.approvals.isEmpty)

        // The yard files another follow-on while the unlock is open.
        try await waitFor("the card again") { [weak self] in self?.card("yd-run", 20) != nil }
        unlock.holdNextPrompt = true
        let stale = Task { @MainActor in await model.approveInline(bead: "yd-run", ask: 20) }
        await unlock.waitForPrompt()
        var more = open
        more.follows.append(Follow(ask: 23, command: "yardr depot tidy"))
        var moreAsk = ask
        moreAsk.follows = more.follows
        home.beads["yd-run"] = Bead(id: "yd-run", title: "Card", asks: [moreAsk])
        var changed = loaded(open: [more])
        changed.head = 11
        home.up(changed)
        await unlock.resumePrompt(true)
        await stale.value
        XCTAssertTrue(home.approvals.isEmpty)
        XCTAssertEqual(card("yd-run", 20)?.error, "The card changed while the unlock was open. Review it before answering.")

        // Reviewed, unlocked and sent once, weighed, with the three it drew.
        try await waitFor("the third follow-on") { [weak self] in self?.card("yd-run", 20)?.follows.count == 3 }
        home.followsAnswered = FollowsRan(ran: 3)
        home.asksAgain = Asks(open: [], decided: [DecidedAsk(
            bead: "yd-run", ask: 20, question: "Add the ledger?", asker: "yardmaster", since: open.since, state: "answered"
        )])
        await model.approveInline(bead: "yd-run", ask: 20)
        XCTAssertEqual(home.approvals.map(\.0), ["yd-run"])
        XCTAssertEqual(home.approvals.map(\.2), [true])
        XCTAssertEqual(home.approvalsShown, [3])
        XCTAssertEqual(card("yd-run", 20)?.done, "Ran it, then 3 more")
        await model.approveInline(bead: "yd-run", ask: 20)
        XCTAssertEqual(home.approvals.count, 1)
    }

    /// A weighty card is held until its gate passes: the unlock, or the ask's
    /// number typed back on that card where the phone has no screen lock. Its
    /// options are never folded where it carries follow-ons, and the pick says
    /// how many it drew.
    func testAWeightyCardIsHeldUntilItsGatePasses() async throws {
        var open = openAsk("yd-wgt", 27, "Which depot first?")
        open.weight = [AskWeight(kind: "trust", line: "grants access")]
        open.follows = [Follow(ask: 28, option: 6, command: "yardr depot add north")]
        var ask = beadAsk(from: open)
        ask.options = (1...6).map { AskOption(label: "Depot \($0)") }
        try await openCard(ask, open: open)
        model.chooseInline(bead: "yd-wgt", ask: 27, option: 6)
        XCTAssertEqual(card("yd-wgt", 27)?.chosen, 6, "a card with follow-ons draws every option")
        XCTAssertEqual(card("yd-wgt", 27)?.typeBack, false)
        unlock.promptResults = [false]
        await model.pickInline(bead: "yd-wgt", ask: 27)
        XCTAssertEqual(unlock.reasons, [pickReason(option: "Depot 6", yard: "south")])
        XCTAssertTrue(home.answers.isEmpty)

        // No screen lock: another card's number, or none, picks nothing.
        unlock.gateValue = .typeBack
        XCTAssertEqual(card("yd-wgt", 27)?.typeBack, true)
        await model.pickInline(bead: "yd-wgt", ask: 27)
        XCTAssertEqual(card("yd-wgt", 27)?.error, "ask 27's number was not typed back, so nothing was done")
        model.typedInline(bead: "yd-wgt", ask: 27, "28")
        XCTAssertNil(card("yd-wgt", 27)?.error)
        await model.pickInline(bead: "yd-wgt", ask: 27)
        XCTAssertTrue(home.answers.isEmpty)
        model.typedInline(bead: "yd-wgt", ask: 27, "27")

        // Refused: the yard's words and the command, and no second pick.
        home.answerRefuse = ApiError.refused(code: "error", message: "not through a device")
        await model.pickInline(bead: "yd-wgt", ask: 27)
        XCTAssertEqual(card("yd-wgt", 27)?.refusal, "not through a device")
        XCTAssertNotNil(card("yd-wgt", 27)?.elsewhere)
        XCTAssertEqual(card("yd-wgt", 27)?.typed, "", "a number typed back is good for one try")
        home.answerRefuse = nil
        await model.pickInline(bead: "yd-wgt", ask: 27)
        XCTAssertTrue(home.answers.isEmpty)

        // Opened afresh and unlocked, it goes once, weighed.
        unlock.gateValue = .prompt
        model.open(yard: "", with: "signalman")
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the card again") { [weak self] in self?.card("yd-wgt", 27) != nil }
        model.chooseInline(bead: "yd-wgt", ask: 27, option: 6)
        await model.pickInline(bead: "yd-wgt", ask: 27)
        XCTAssertEqual(home.answers.map(\.2), [6])
        XCTAssertEqual(home.answers.map(\.4), [true])
        XCTAssertEqual(home.answersShown, [1])
    }

    /// A pairing card approved here shows its QR over the conversation, held
    /// until it is shut or left, and no copy of its code is in the card.
    func testAPairingApprovedHereIsShownOverTheConversationAndDroppedWithIt() async throws {
        var open = openAsk("yd-pair", 65, "Pair jo's watch?")
        open.run = Run(argv: ["user", "device", "pair", "jo", "watch"], command: "yardr user device pair jo watch")
        try await openCard(beadAsk(from: open), open: open)
        XCTAssertNotNil(card("yd-pair", 65)?.door)
        home.pairingAnswered = Pairing(
            user: "jo", device: "watch", code: "K7QM-2XPD", address: "https://mac.example.net",
            expires: parseInstant("2026-10-08T10:21:00Z")!, qr: "https://mac.example.net#K7QM-2XPD"
        )
        await model.approveInline(bead: "yd-pair", ask: 65)
        XCTAssertEqual(home.approvals.count, 1)
        let screen = try XCTUnwrap(model.state.pairing?.screen)
        guard case .showing(let pairing) = screen.phase else { return XCTFail("not shown") }
        XCTAssertEqual(pairing.code, "K7QM-2XPD")
        XCTAssertNil(card("yd-pair", 65)?.pairing)
        await model.endPairing()
        XCTAssertEqual(home.endings, 1)
        XCTAssertEqual(model.state.pairing?.screen.phase, .over(.ended))
        model.closePairing()
        XCTAssertNil(model.state.pairing)

        // Left while it is shown, the code is gone with the conversation.
        await model.approveInline(bead: "yd-pair", ask: 65)
        XCTAssertNotNil(model.state.pairing)
        model.leave()
        model.open(yard: "", with: "yardmaster")
        XCTAssertNil(model.state.pairing)
    }

    /// A long plain ask folds past `inlineOptionFold` (4): options past the
    /// fold cannot be chosen or pre-ticked inline, while options 1..4 can.
    func testALongCardFoldsPastFourAndNeverPreTicksOrPicksHiddenOptions() async throws {
        let sixOptions = (1...6).map { AskOption(label: "Option \($0)") }
        home.beads["yd-long"] = Bead(id: "yd-long", title: "Long", asks: [
            BeadAsk(
                ask: 30, to: "jo", asker: "yardmaster", since: "2026-10-08T10:04:00Z",
                question: "Pick which lines?", options: sixOptions,
                recommend: 2, several: true, recommended: [2, 5], state: "open"
            ),
            BeadAsk(
                ask: 31, to: "jo", asker: "yardmaster", since: "2026-10-08T10:04:00Z",
                question: "Pick one line?", options: sixOptions, state: "open"
            ),
        ])
        try await openConversation([
            mail(1, "ask 30 on yd-long and ask 31 on yd-long."),
        ], open: [
            openAsk("yd-long", 30, "Pick which lines?"),
            openAsk("yd-long", 31, "Pick one line?"),
        ])
        try await waitFor("both folded cards") { [model] in
            model?.state.letters.first?.asks.compactMap(\.cardState).count == 2
        }
        XCTAssertEqual(inlineOptionFold, 4)
        let severalCard = try XCTUnwrap(model.state.letters[0].asks[0].cardState)
        XCTAssertEqual(severalCard.options.count, 6)
        // Recommended option 5 is behind the fold so only option 2 is pre-ticked.
        XCTAssertEqual(severalCard.ticked, [2])
        model.chooseInline(bead: "yd-long", ask: 30, option: 5)
        XCTAssertEqual(model.state.letters[0].asks[0].cardState?.ticked, [2], "hidden option 5 cannot be ticked inline")

        // Single-pick: option 5 is ignored, option 4 works.
        model.chooseInline(bead: "yd-long", ask: 31, option: 5)
        XCTAssertEqual(model.state.letters[0].asks[1].cardState?.chosen, 0)
        model.chooseInline(bead: "yd-long", ask: 31, option: 4)
        XCTAssertEqual(model.state.letters[0].asks[1].cardState?.chosen, 4)
    }

    /// Answered, put aside, declined, taken back and taken-by-default asks
    /// show their state inline and take no pick.
    func testDecidedStatesShowInlineAndTakeNoPick() async throws {
        let decided: [DecidedAsk] = [
            DecidedAsk(bead: "yd-d1", ask: 41, question: "Ship?", asker: "yardmaster", since: "2026-10-08T09:00:00Z", state: "answered", option: 1, optionLabel: "Ship now"),
            DecidedAsk(bead: "yd-d2", ask: 42, question: "Which?", asker: "yardmaster", since: "2026-10-08T09:00:00Z", state: "answered", option: 1, picks: [1, 3], pickLabels: ["A", "C"]),
            DecidedAsk(bead: "yd-d3", ask: 43, question: "Later?", asker: "yardmaster", since: "2026-10-08T09:00:00Z", state: "put aside", returnAt: "2026-10-08T13:00:00Z"),
            DecidedAsk(bead: "yd-d4", ask: 44, question: "Skip?", asker: "yardmaster", since: "2026-10-08T09:00:00Z", state: "declined"),
            DecidedAsk(bead: "yd-d5", ask: 45, question: "Rework?", asker: "yardmaster", since: "2026-10-08T09:00:00Z", state: "taken back", by: "yardmaster"),
            DecidedAsk(
                bead: "yd-d6", ask: 46, question: "Ring colour?", asker: "yardmaster", since: "2026-10-08T09:00:00Z",
                state: "answered", option: 2, optionLabel: "Amber", default: [2], defaultAt: "2026-10-08T10:00:00Z",
                byDefault: true, answeredAt: "2026-10-08T10:01:00Z"
            ),
        ]
        try await openConversation([
            mail(1, "ask 41, ask 42, ask 43, ask 44, ask 45 and ask 46."),
        ], open: [], decided: decided)
        let cards = model.state.letters[0].asks.compactMap(\.cardState)
        XCTAssertEqual(cards.count, 6)
        XCTAssertEqual(cards[0].done, "answered: Ship now")
        XCTAssertEqual(cards[1].done, "answered: 1, 3 · A; C")
        XCTAssertEqual(cards[2].done, "put aside until 13:00")
        XCTAssertEqual(cards[3].done, "declined")
        XCTAssertEqual(cards[4].done, "taken back by yardmaster")
        XCTAssertEqual(cards[5].taken?.line, "Taken by default at 10:01: 2 · Amber")
        for row in decided {
            model.chooseInline(bead: row.bead, ask: row.ask, option: 1)
            await model.pickInline(bead: row.bead, ask: row.ask)
        }
        XCTAssertTrue(home.answers.isEmpty, "decided asks never take a live pick inline")
    }

    /// How long an ask waits, as the desktop's `waits` says it: whole
    /// minutes under an hour, hours under a day, then days; none for a time
    /// that is none, and `now` for one still to come.
    func testHowLongAnAskWaitsIsSaidAsTheDesktopSaysIt() {
        let now = parseInstant("2026-10-08T10:11:00Z")!
        let rows: [(since: String, said: String)] = [
            ("2026-10-08T10:11:00Z", "now"),
            ("2026-10-08T10:10:01Z", "now"),
            ("2026-10-08T10:10:00Z", "1m"),
            ("2026-10-08T10:04:00Z", "7m"),
            // The yard's instants carry fractions; the desktop counts whole seconds.
            ("2026-10-08T10:04:00.9Z", "7m"),
            ("2026-10-08T09:12:00Z", "59m"),
            ("2026-10-08T09:11:00Z", "1h"),
            ("2026-10-08T08:11:00Z", "2h"),
            ("2026-10-07T10:12:00Z", "23h"),
            ("2026-10-07T10:11:00Z", "1d"),
            ("2026-10-05T10:11:00Z", "3d"),
            ("2026-10-08T10:12:30Z", "now"),
            ("", ""),
            ("yesterday", ""),
        ]
        for (since, said) in rows {
            XCTAssertEqual(waits(since, now: now), said, since)
        }
    }

    // MARK: - Dictation (footplate-ios-tedd)

    /// The microphone is drawn from the gate as the phone answers when the
    /// composer reads it, and from nothing before: not from an earlier
    /// read, and no prompt or microphone is made ready by reading. A model
    /// downloaded, or a consent changed in Settings, shows at the next read.
    func testTheMicrophoneIsDrawnFromTheGateReadAtTheComposersAppearanceAndNeverKept() async throws {
        try await openConversation([])
        XCTAssertEqual(dictation.standingReads, 0)
        XCTAssertEqual(model.state.dictation, DictationShown())
        dictation.current = DictationStanding(onDevice: false, speech: .granted, microphone: .granted)
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation, DictationShown())
        dictation.current.onDevice = true
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation, DictationShown(microphone: true))
        dictation.current.speech = .denied
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation, DictationShown(line: refusalWords(.speechDenied), settings: true))
        dictation.current.speech = .granted
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation, DictationShown(microphone: true))
        XCTAssertEqual(dictation.standingReads, 4, "every read asks the phone")

        // Where no locale hears on the device, the composer says so once
        // per conversation open, naming the language, with no microphone or
        // Settings link (footplate-ios-sz3n). A later read keeps the line;
        // it leaves with the gate, and the next open is told again.
        dictation.current = DictationStanding(onDevice: false, speech: .granted, microphone: .granted, language: "English")
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation, DictationShown(line: unheardWords("English"), settings: false))
        XCTAssertFalse(model.state.dictation.microphone)
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation.line, unheardWords("English"))
        dictation.current.onDevice = true
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation, DictationShown(microphone: true))
        dictation.current.onDevice = false
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation, DictationShown())
        model.leave()
        try await openConversation([])
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation.line, unheardWords("English"))
        XCTAssertFalse(model.state.dictation.microphone)

        // Reading made nothing ready: no prompt, no microphone.
        XCTAssertEqual(dictation.begun, 0)
        XCTAssertTrue(dictation.asked.isEmpty)
        // The yard's notices are read, not answered: no field, no microphone.
        model.open(yard: "", with: yardRow)
        XCTAssertEqual(model.state.dictation, DictationShown())
    }

    /// An icon drawn from a read that the phone has since contradicted
    /// records nothing: the tap reads the gate again, and asks nothing.
    func testATapWhereThePhoneDoesNotHearOnTheDeviceOpensNothing() async throws {
        try await openConversation([])
        dictation.current = DictationStanding(onDevice: true, speech: .undecided, microphone: .undecided)
        model.readDictationGate()
        XCTAssertTrue(model.state.dictation.microphone)
        dictation.current.onDevice = false
        await model.dictate()
        XCTAssertEqual(model.state.dictation, DictationShown())
        XCTAssertEqual(dictation.begun, 0)
        XCTAssertTrue(dictation.asked.isEmpty)
    }

    /// The first tap says what is heard and where it goes, then asks for
    /// speech, then for the microphone, then records, in that order and
    /// never the microphone before the prompts are answered. The line
    /// stands while that recording does, and a later tap asks and says
    /// nothing.
    func testTheFirstTapSaysWhatIsHeardThenAsksSpeechThenTheMicrophoneThenRecords() async throws {
        try await openConversation([])
        dictation.current = DictationStanding(onDevice: true, speech: .undecided, microphone: .undecided)
        dictation.holdPrompts = true
        model.readDictationGate()
        let tap = Task { await model.dictate() }
        try await waitFor("the first tap's line") { [model] in model?.state.dictation.line == dictationLine }
        XCTAssertEqual(model.state.dictation.recording, .starting)
        XCTAssertEqual(dictation.begun, 0, "no microphone before the prompts are answered")
        dictation.answerPrompts()
        await tap.value
        XCTAssertEqual(dictation.asked, ["speech", "microphone"])
        XCTAssertEqual(dictation.begun, 1)
        XCTAssertEqual(model.state.dictation.recording, .listening)
        XCTAssertEqual(model.state.dictation.line, dictationLine)
        model.cancelDictation()
        XCTAssertNil(model.state.dictation.line)
        dictation.holdPrompts = false
        await model.dictate()
        XCTAssertEqual(dictation.asked, ["speech", "microphone"], "decided consents are not asked again")
        XCTAssertEqual(dictation.begun, 2)
        XCTAssertNil(model.state.dictation.line)
        model.cancelDictation()
    }

    /// The words heard are written after the draft as they come, the field
    /// taking each write; a stop shuts the microphone at once and keeps the
    /// words the recognizer ends with, and the strip's bars read the sound
    /// while it is heard, none while it settles.
    func testTheWordsHeardAreWrittenAfterTheDraftAndAStopKeepsThem() async throws {
        try await openConversation([])
        model.readDictationGate()
        model.draft("Land")
        await model.dictate()
        XCTAssertEqual(model.state.dictation.recording, .listening)
        let run = dictation.run
        let written = model.state.dictation.written
        run.level(0.4)
        try await waitFor("the sound") { [model] in model?.levels == [0.4] }
        run.say("it")
        try await waitFor("the first words") { [model] in model?.state.draft == "Land it" }
        XCTAssertGreaterThan(model.state.dictation.written, written, "the field takes what the model wrote")
        run.say("it tonight")
        try await waitFor("the next words") { [model] in model?.state.draft == "Land it tonight" }
        let stop = Task { await model.stopDictation() }
        try await waitFor("the stop") { [model] in model?.state.dictation.recording == .finishing }
        XCTAssertEqual(run.finishes, 1)
        XCTAssertEqual(dictation.stopped, 1, "the microphone is shut at the stop, before the final")
        run.level(0.9)
        for _ in 0..<5 { await Task.yield() }
        XCTAssertEqual(model.levels, [0.4], "the settling recording keeps no new sound")
        run.say("it tonight.", final: true)
        await stop.value
        XCTAssertNil(model.state.dictation.recording)
        XCTAssertEqual(model.state.draft, "Land it tonight.")
        XCTAssertTrue(model.levels.isEmpty)
        XCTAssertEqual(dictation.begun, 1)
        XCTAssertEqual(dictation.stopped, 1)
    }

    /// A cross drops what was heard and puts the draft back as it was at the
    /// tap, empty or not; the field follows the model's write.
    func testACrossDropsTheWordsAndPutsBackTheDraftAsItWasAtTheTap() async throws {
        try await openConversation([])
        model.readDictationGate()
        for before in ["Land", ""] {
            model.draft(before)
            await model.dictate()
            let run = dictation.run
            run.say("it tonight")
            try await waitFor("the words") { [model] in model?.state.draft == dictated(before, "it tonight") }
            let written = model.state.dictation.written
            model.cancelDictation()
            XCTAssertEqual(model.state.draft, before)
            XCTAssertGreaterThan(model.state.dictation.written, written, "the field takes the draft put back")
            XCTAssertNil(model.state.dictation.recording)
            XCTAssertFalse(run.microphoneOpen)
            // What the recognizer says after is nobody's.
            run.say("and more", final: true)
            for _ in 0..<5 { await Task.yield() }
            XCTAssertEqual(model.state.draft, before)
        }
        XCTAssertEqual(dictation.begun, 2)
        XCTAssertEqual(dictation.stopped, 2)
    }

    /// A send that finds a recording stops it, waits for the final, takes
    /// the words into the letter and sends them with what was typed; one
    /// that heard nothing sends nothing.
    func testASendDuringARecordingStopsInsertsAndSends() async throws {
        try await openConversation([])
        model.readDictationGate()
        model.draft("Land")
        await model.dictate()
        dictation.run.say("it tonight")
        try await waitFor("the words") { [model] in model?.state.draft == "Land it tonight" }
        let sending = Task { await model.send() }
        try await waitFor("the stop a send makes") { [model] in model?.state.dictation.recording == .finishing }
        XCTAssertEqual(home.mailCalls, 0, "nothing goes before the final settles")
        dictation.run.say("it tonight.", final: true)
        await sending.value
        XCTAssertEqual(home.sent.map { "\($0.0)|\($0.1)" }, ["yardmaster|Land it tonight."])
        XCTAssertNil(model.state.dictation.recording)
        XCTAssertEqual(model.state.draft, "")
        XCTAssertEqual(dictation.stopped, 1)

        await model.dictate()
        let silent = Task { await model.send() }
        try await waitFor("the stop") { [model] in model?.state.dictation.recording == .finishing }
        dictation.run.say("", final: true)
        await silent.value
        XCTAssertEqual(home.mailCalls, 1, "a recording that heard nothing sends nothing")
        XCTAssertNil(model.state.dictation.recording)
        XCTAssertEqual(dictation.begun, 2)
        XCTAssertEqual(dictation.stopped, 2)
    }

    /// A call that takes the microphone, the app going to the background and
    /// the screen being left each end the recording where it stands: the
    /// microphone shut, the words heard kept in the draft.
    func testACallTheBackgroundAndTheScreenLeavingEndTheRecordingWithItsWordsStanding() async throws {
        try await openConversation([])
        model.readDictationGate()
        let endings: [(String, @MainActor () -> Void)] = [
            ("a call takes the microphone", { [self] in dictation.run.interrupt() }),
            ("the app goes to the background", { [self] in model.backgrounded() }),
            ("the screen is left", { [self] in model.leave() }),
        ]
        var recordings = 0
        for (what, end) in endings {
            model.open(yard: "", with: "yardmaster")
            model.draft("Land")
            await model.dictate()
            recordings += 1
            XCTAssertEqual(model.state.dictation.recording, .listening, what)
            dictation.run.say("it tonight")
            try await waitFor(what) { [model] in model?.state.draft == "Land it tonight" }
            end()
            try await waitFor(what) { [model] in model?.state.dictation.recording == nil }
            XCTAssertEqual(model.state.draft, "Land it tonight", what)
            XCTAssertEqual(dictation.begun, recordings, what)
            XCTAssertEqual(dictation.stopped, recordings, what)
            XCTAssertFalse(dictation.run.microphoneOpen, what)
        }
    }

    /// Silence says nothing and writes nothing: an empty final, or the
    /// recognizer's word that it heard no speech, ends the recording with the
    /// draft as it was and no error under the field.
    func testSilenceInsertsNothingAndSaysNothing() async throws {
        try await openConversation([])
        model.readDictationGate()
        let endings: [(String, @MainActor (FakeRun) -> Void)] = [
            ("an empty final", { $0.say("", final: true) }),
            ("no speech heard", { $0.fail(.notHeard) }),
        ]
        for (what, end) in endings {
            model.draft("Land")
            await model.dictate()
            end(dictation.run)
            try await waitFor(what) { [model] in model?.state.dictation.recording == nil }
            XCTAssertEqual(model.state.draft, "Land", what)
            XCTAssertNil(model.state.error, what)
        }
        XCTAssertEqual(dictation.begun, 2)
        XCTAssertEqual(dictation.stopped, 2)
    }

    /// A recognizer that fails says so under the field, in words, and the
    /// words it had given stand; the next tap clears the line. A stop names
    /// the domain and code it stopped with, so that a person on a real
    /// device can tell us what the recognizer said (footplate-ios-p2py),
    /// and what primes a device that has never dictated
    /// (footplate-ios-f8bt); the other failures say no word of the keyboard.
    func testATaskErrorIsSaidUnderTheFieldAndTheWordsStand() async throws {
        try await openConversation([])
        model.readDictationGate()
        for failure in [DictationFailure.stopped(domain: "kAFAssistantErrorDomain", code: 203), .unavailable, .couldNotStart] {
            model.draft("Land")
            await model.dictate()
            XCTAssertNil(model.state.error, "a tap clears the line before it")
            dictation.run.say("it")
            try await waitFor("\(failure)") { [model] in model?.state.draft == "Land it" }
            dictation.run.fail(failure)
            try await waitFor("\(failure)") { [model] in model?.state.dictation.recording == nil }
            XCTAssertEqual(model.state.error, failure.words)
            XCTAssertNotNil(model.state.error)
            if case .stopped(let domain, let code) = failure {
                XCTAssertTrue(
                    model.state.error?.contains("(\(domain) \(code))") == true,
                    "the line names the domain and code: \(model.state.error ?? "none")"
                )
                XCTAssertTrue(
                    model.state.error?.contains("dictate once from the keyboard's microphone") == true,
                    "the line tells what primes the device: \(model.state.error ?? "none")"
                )
            } else {
                XCTAssertFalse(
                    model.state.error?.contains("keyboard") == true,
                    "only a stop tells of the keyboard: \(model.state.error ?? "none")"
                )
            }
            XCTAssertEqual(model.state.draft, "Land it")
        }
        XCTAssertEqual(dictation.begun, 3)
        XCTAssertEqual(dictation.stopped, 3)
    }

    /// A recognizer that will not begin leaves the microphone shut and says
    /// so; where it no longer hears on the device the microphone goes too.
    func testARecognizerThatWillNotBeginLeavesTheMicrophoneShutAndSaysSo() async throws {
        try await openConversation([])
        model.readDictationGate()
        dictation.beginFails = .couldNotStart
        await model.dictate()
        XCTAssertNil(model.state.dictation.recording)
        XCTAssertEqual(model.state.error, DictationFailure.couldNotStart.words)
        XCTAssertTrue(model.state.dictation.microphone)
        XCTAssertEqual(dictation.begun, 0)
        dictation.beginFails = .unavailable
        dictation.whenBegun = { [dictation] in dictation?.current.onDevice = false }
        await model.dictate()
        XCTAssertEqual(model.state.error, DictationFailure.unavailable.words)
        XCTAssertEqual(model.state.dictation, DictationShown())
        XCTAssertEqual(dictation.begun, 0)
    }

    /// A refused consent hides the microphone and names which it was: speech
    /// first, and the microphone is never asked after it; a restricted one
    /// asks nothing; each with the way to Settings. The consent given back
    /// there shows when the app next reads the gate.
    func testADeniedOrRestrictedConsentHidesTheMicrophoneAndNamesWhichWasRefused() async throws {
        try await openConversation([])
        dictation.current = DictationStanding(onDevice: true, speech: .undecided, microphone: .undecided)
        dictation.speechAnswer = .denied
        model.readDictationGate()
        await model.dictate()
        XCTAssertEqual(dictation.asked, ["speech"], "the microphone is not asked after a refusal")
        XCTAssertEqual(model.state.dictation, DictationShown(line: refusalWords(.speechDenied), settings: true))

        dictation.current = DictationStanding(onDevice: true, speech: .granted, microphone: .undecided)
        dictation.microphoneAnswer = .denied
        model.readDictationGate()
        await model.dictate()
        XCTAssertEqual(dictation.asked, ["speech", "microphone"])
        XCTAssertEqual(model.state.dictation, DictationShown(line: refusalWords(.microphoneDenied), settings: true))

        dictation.current = DictationStanding(onDevice: true, speech: .restricted, microphone: .granted)
        model.readDictationGate()
        await model.dictate()
        XCTAssertEqual(dictation.asked, ["speech", "microphone"])
        XCTAssertEqual(model.state.dictation, DictationShown(line: refusalWords(.speechRestricted), settings: true))
        XCTAssertEqual(dictation.begun, 0)

        dictation.current = DictationStanding(onDevice: true, speech: .granted, microphone: .granted)
        model.readDictationGate()
        XCTAssertEqual(model.state.dictation, DictationShown(microphone: true))
    }

    /// The person's own edit while a recording stands ends it with the words
    /// heard so far, which are in the text they edited; nothing more is
    /// written over it.
    func testAnEditWhileARecordingStandsEndsItKeepingTheWords() async throws {
        try await openConversation([])
        model.readDictationGate()
        model.draft("Land")
        await model.dictate()
        let run = dictation.run
        run.say("it tonight")
        try await waitFor("the words") { [model] in model?.state.draft == "Land it tonight" }
        model.draft("Land it tonight, please")
        XCTAssertNil(model.state.dictation.recording)
        XCTAssertEqual(model.state.draft, "Land it tonight, please")
        XCTAssertEqual(dictation.stopped, 1)
        run.say("it tonight now", final: true)
        for _ in 0..<5 { await Task.yield() }
        XCTAssertEqual(model.state.draft, "Land it tonight, please")
    }

    /// A stop does not wait for a recognizer that never says it is done: at
    /// the bound the words that stand are the words.
    func testAStopWaitsForTheFinalOnlyAsLongAsTheBound() async throws {
        try await openConversation([])
        model.readDictationGate()
        model.draft("Land")
        await model.dictate()
        dictation.run.say("it tonight")
        try await waitFor("the words") { [model] in model?.state.draft == "Land it tonight" }
        let stop = Task { await model.stopDictation() }
        try await waitFor("the bound") { [timers] in timers?.waiting.contains(.seconds(3)) == true }
        XCTAssertEqual(model.state.dictation.recording, .finishing)
        timers.fire(.seconds(3))
        await stop.value
        XCTAssertNil(model.state.dictation.recording)
        XCTAssertEqual(model.state.draft, "Land it tonight")
        XCTAssertEqual(dictation.stopped, 1)
        XCTAssertNil(model.state.error)
    }

    /// A recording that hears no words ends itself after the quiet time, the
    /// microphone shut and nothing said; words begin the quiet time again,
    /// and a stop takes the timer away.
    func testARecordingThatHearsNoWordsEndsItselfAfterTheQuietTime() async throws {
        try await openConversation([])
        model.readDictationGate()
        model.draft("Land")
        await model.dictate()
        try await waitFor("the quiet timer") { [timers] in timers?.waiting == [.seconds(60)] }
        dictation.run.say("it")
        try await waitFor("the words") { [model] in model?.state.draft == "Land it" }
        try await waitFor("the quiet time begun again") { [timers] in timers?.started.count == 2 }
        XCTAssertEqual(timers.waiting, [.seconds(60)], "the earlier timer is gone, one stands")
        XCTAssertEqual(model.state.dictation.recording, .listening)
        timers.fire(.seconds(60))
        try await waitFor("the quiet end") { [model] in model?.state.dictation.recording == nil }
        XCTAssertEqual(model.state.draft, "Land it", "the words that stand are kept")
        XCTAssertNil(model.state.error)
        XCTAssertEqual(dictation.stopped, 1)
        XCTAssertTrue(timers.waiting.isEmpty)

        // One that heard nothing at all ends with the draft as it was.
        await model.dictate()
        try await waitFor("the quiet timer") { [timers] in timers?.waiting == [.seconds(60)] }
        timers.fire(.seconds(60))
        try await waitFor("the quiet end") { [model] in model?.state.dictation.recording == nil }
        XCTAssertEqual(model.state.draft, "Land it")
        XCTAssertEqual(dictation.begun, 2)
        XCTAssertEqual(dictation.stopped, 2)

        // A stop takes the quiet timer away: it cannot end what it did not start.
        await model.dictate()
        try await waitFor("the quiet timer") { [timers] in timers?.waiting == [.seconds(60)] }
        let stop = Task { await model.stopDictation() }
        try await waitFor("the bound") { [timers] in timers?.waiting == [.seconds(3)] }
        dictation.run.say("", final: true)
        await stop.value
        XCTAssertTrue(timers.waiting.isEmpty)
    }

    /// The cross, tapped while the prompts stand, starts nothing: the
    /// microphone is not opened when they are answered.
    func testTheCrossWhileThePromptsStandStartsNothing() async throws {
        try await openConversation([])
        dictation.current = DictationStanding(onDevice: true, speech: .undecided, microphone: .undecided)
        dictation.holdPrompts = true
        model.readDictationGate()
        let tap = Task { await model.dictate() }
        try await waitFor("the prompts") { [model] in model?.state.dictation.recording == .starting }
        model.cancelDictation()
        XCTAssertEqual(model.state.dictation, DictationShown(microphone: true))
        dictation.answerPrompts()
        await tap.value
        XCTAssertEqual(dictation.begun, 0)
        XCTAssertNil(model.state.dictation.recording)
    }

    /// The microphone is opened once for each tap that records and shut once
    /// for each recording, however it ended, and a tap that is turned away
    /// opens none.
    func testTheMicrophoneIsOpenedOncePerRecordingAndShutOnce() async throws {
        try await openConversation([])
        model.readDictationGate()
        // Ended by a stop, by a cross and by a call.
        await model.dictate()
        let stopping = Task { await model.stopDictation() }
        try await waitFor("the stop") { [model] in model?.state.dictation.recording == .finishing }
        dictation.run.say("one", final: true)
        await stopping.value
        await model.dictate()
        model.cancelDictation()
        await model.dictate()
        dictation.run.interrupt()
        try await waitFor("the call") { [model] in model?.state.dictation.recording == nil }
        XCTAssertEqual(dictation.begun, 3)
        XCTAssertEqual(dictation.stopped, 3)
        XCTAssertTrue(dictation.runs.allSatisfy { !$0.microphoneOpen })
        // A tap while one stands opens no second, and a refused one none.
        await model.dictate()
        await model.dictate()
        XCTAssertEqual(dictation.begun, 4)
        model.cancelDictation()
        dictation.current.speech = .denied
        await model.dictate()
        XCTAssertEqual(dictation.begun, 4)
        XCTAssertEqual(dictation.stopped, 4)
    }

    // MARK: - A letter's files

    private func file(_ bytes: Data, _ name: String, kind: String) -> BlobRef {
        BlobRef(hash: sha256Hex(bytes), kind: kind, bytes: Int64(bytes.count), name: name)
    }

    /// Opens the conversation over one letter carrying `files`, the fake yard
    /// holding the bytes of `held`.
    private func openFiles(_ files: [BlobRef], held: [Data] = []) async throws {
        for bytes in held { home.blobs[sha256Hex(bytes)] = bytes }
        var letter = mail(1, "The figures, and the signal.")
        letter.files = files
        try await openConversation([letter])
    }

    /// The rows of the letter's files, as drawn.
    private var rows: [ShownFile] { model.state.letters.first?.files ?? [] }

    /// A Save fetches the file through the yard's blob call, checks its
    /// digest and writes it as `<saves>/<hash>/<name>`, whose URL the Files
    /// dialog is offered; a nameless file goes under its hash with its type's
    /// extension. The dialog's end takes the file away, and only its own: a
    /// hash that is no digest takes nothing with it.
    func testSaveWritesTheYardsBytesUnderTheHashAndTheFilesName() async throws {
        let video = Data((0..<4096).map { UInt8($0 % 251) })
        let pdf = Data("%PDF-1.4 figures".utf8)
        let movie = file(video, "signal.mp4", kind: "video/mp4")
        let sheet = file(pdf, "", kind: "application/pdf")
        try await openFiles([movie, sheet], held: [video, pdf])
        let saved = await model.saveFile(movie.hash)
        let url = try XCTUnwrap(saved)
        XCTAssertEqual(url, saves.appendingPathComponent(movie.hash).appendingPathComponent("signal.mp4"))
        XCTAssertEqual(try Data(contentsOf: url), video)
        XCTAssertEqual(home.blobAsked, [movie.hash])
        let bare = await model.saveFile(sheet.hash)
        let nameless = try XCTUnwrap(bare)
        XCTAssertEqual(nameless.lastPathComponent, "\(sheet.hash).pdf")
        XCTAssertEqual(try Data(contentsOf: nameless), pdf)
        XCTAssertEqual(rows.map(\.state), [nil, nil], "the rows are at rest once the file is written")
        model.discardSaved(hash: "..")
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "a hash that is no digest takes nothing")
        model.discardSaved(hash: movie.hash)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: nameless.path), "only the file's own directory")
    }

    /// A yard that holds no file by the hash any more answers none: the row
    /// says so under it and nothing is written. A conversation opened again
    /// starts at rest, and a second Save asks again.
    func testSaveOfAFileTheYardNoLongerHoldsSaysSoAndAsksAgain() async throws {
        let pdf = Data("%PDF-1.4 figures".utf8)
        let sheet = file(pdf, "figures.pdf", kind: "application/pdf")
        try await openFiles([sheet])
        let none = await model.saveFile(sheet.hash)
        XCTAssertNil(none)
        XCTAssertEqual(rows.map(\.state), [.failed("not saved: the yard no longer holds this file")])
        XCTAssertFalse(FileManager.default.fileExists(atPath: saves.path), "nothing is written")
        model.leave()
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the letter") { [model] in model?.state.letters.count == 1 }
        XCTAssertEqual(rows.map(\.state), [nil], "a conversation opened again starts at rest")
        home.blobs[sheet.hash] = pdf
        let saved = await model.saveFile(sheet.hash)
        XCTAssertNotNil(saved)
        XCTAssertEqual(home.blobAsked, [sheet.hash, sheet.hash])
        XCTAssertEqual(rows.map(\.state), [nil])
    }

    /// The yard's answer is no proof of its hash: bytes the digest does not
    /// name are refused and nothing is written.
    func testSaveRefusesBytesTheHashDoesNotName() async throws {
        let sheet = file(Data("%PDF-1.4 figures".utf8), "figures.pdf", kind: "application/pdf")
        try await openFiles([sheet])
        home.blobs[sheet.hash] = Data("%PDF-1.4 another".utf8)
        let refused = await model.saveFile(sheet.hash)
        XCTAssertNil(refused)
        XCTAssertEqual(rows.map(\.state), [.failed("not saved: what the yard sent is not this file")])
        XCTAssertFalse(FileManager.default.fileExists(atPath: saves.path), "nothing is written")
    }

    /// An error the yard's call answers is the row's words, in the app's own
    /// for it; the Files dialog's refusal is said the same way.
    func testSaveSaysTheErrorTheYardAnsweredAndTheDialogs() async throws {
        let sheet = file(Data("%PDF-1.4 figures".utf8), "figures.pdf", kind: "application/pdf")
        try await openFiles([sheet])
        home.blobRefuse = ApiError.away
        let away = await model.saveFile(sheet.hash)
        XCTAssertNil(away)
        XCTAssertEqual(rows.map(\.state), [.failed("not saved: The yard is away: the edge cannot reach it.")])
        let full = CocoaError(.fileWriteOutOfSpace)
        model.notSaved(hash: sheet.hash, because: full)
        XCTAssertEqual(rows.map(\.state), [.failed("not saved: \(full.localizedDescription)")])
        model.notSaved(hash: "..", because: full)
        XCTAssertEqual(rows.count, 1, "a hash that is no digest names no row")
    }

    /// A phone that cannot write the file says so, and holds none.
    func testSaveSaysThePhoneCouldNotKeepAFileItCouldNotWrite() async throws {
        let pdf = Data("%PDF-1.4 figures".utf8)
        let sheet = file(pdf, "figures.pdf", kind: "application/pdf")
        try await openFiles([sheet], held: [pdf])
        // A file where the saves' directory is wanted.
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let blocker = base.appendingPathComponent("blocker")
        try Data("not a directory".utf8).write(to: blocker)
        let stuck = makeModel(saves: blocker)
        stuck.open(yard: "", with: "yardmaster")
        defer { stuck.leave() }
        try await waitFor("the letter") { stuck.state.letters.count == 1 }
        let none = await stuck.saveFile(sheet.hash)
        XCTAssertNil(none)
        XCTAssertEqual(stuck.state.letters[0].files.map(\.state), [.failed("not saved: this phone could not keep the file")])
    }

    /// One save goes at a time: while a file is fetched its row is fetching
    /// and a Save on another asks nothing. A screen that leaves meanwhile
    /// (the task cancelled) leaves every row at rest, with no words and no
    /// file, and the next Save goes.
    func testOneSaveGoesAtATimeAndACancelledOneLeavesNothing() async throws {
        let video = Data((0..<4096).map { UInt8($0 % 251) })
        let pdf = Data("%PDF-1.4 figures".utf8)
        let movie = file(video, "signal.mp4", kind: "video/mp4")
        let sheet = file(pdf, "figures.pdf", kind: "application/pdf")
        try await openFiles([movie, sheet], held: [video, pdf])
        home.holdNextBlob = true
        let first = Task { await model.saveFile(movie.hash) }
        try await waitFor("the fetch") { [home] in home?.blobHeld == true }
        XCTAssertEqual(rows.map(\.state), [.fetching, nil])
        let second = await model.saveFile(sheet.hash)
        XCTAssertNil(second)
        XCTAssertEqual(home.blobAsked, [movie.hash], "a Save while another goes asks nothing")
        XCTAssertEqual(rows.map(\.state), [.fetching, nil])
        first.cancel()
        home.releaseBlob(video)
        let cancelled = await first.value
        XCTAssertNil(cancelled)
        XCTAssertEqual(rows.map(\.state), [nil, nil], "a cancel is no failure to tell")
        XCTAssertFalse(FileManager.default.fileExists(atPath: saves.path), "and writes nothing")
        let next = await model.saveFile(sheet.hash)
        XCTAssertNotNil(next)
    }

    /// A Save names a file the conversation shows that is no picture: a
    /// picture (drawn, not saved), a hash no letter carries and a hash that
    /// is no digest ask the yard nothing and say nothing.
    func testSaveKnowsOnlyTheFilesTheConversationShows() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1])
        let picture = file(png, "shed.png", kind: "image/png")
        let sheet = file(Data("%PDF-1.4 figures".utf8), "figures.pdf", kind: "application/pdf")
        try await openFiles([picture, sheet], held: [png])
        try await waitFor("the picture") { [model] in model?.state.letters.first?.images.first?.bytes != nil }
        let drawn = home.blobAsked
        for hash in [picture.hash, sha256Hex(Data("none".utf8)), "../x", ""] {
            let none = await model.saveFile(hash)
            XCTAssertNil(none, hash)
        }
        XCTAssertEqual(home.blobAsked, drawn)
        XCTAssertEqual(rows.map(\.state), [nil])
        XCTAssertFalse(FileManager.default.fileExists(atPath: saves.path))
    }

    // MARK: - Helpers

    private func waitFor(_ what: String, _ match: @escaping @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !match() {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what)")
                throw TestTimeout(what: what)
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func loaded(open: [OpenAsk] = [], decided: [DecidedAsk] = [], notices: [Footplate.Notification] = []) -> Loaded {
        Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"),
            head: 10,
            settings: Settings(),
            user: User(name: "jo"),
            crew: [],
            users: [],
            inbox: Inbox(),
            notifications: Notifications(notifications: notices),
            asks: OpenQueue(open: open, decided: decided)
        )
    }
}
