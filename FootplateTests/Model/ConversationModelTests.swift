@testable import Footplate
import Observation
import UIKit
import XCTest
import os

// A letter's Copy takes its whole text, the person's own and the
// yard's alike; a letter with no text (an image alone) has none to
// take. A known full id chips in mail, and an
// unknown one is asked about once: the yard confirming it chips it,
// refusing it leaves it plain, and answering nothing for want of a
// link asks again when mail next comes into view. A chip's tap
// presents the bead as a sheet over the conversation, leaving the
// tab alone. An ask a letter names stands under it as a row made from the
// queue alone, by footplate's rules: a number alone where one bead carries
// it, the bead's own with `on`, once each, in the order named; one no letter
// names stands at its time. A row says what kind it is, what the yard will
// take in place of a wait, and what became of an ask open no more, and none
// reads its bead. A letter's pictures stand in rows keyed by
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
// The line of work on the operator's device is asked for what its member did
// last (footplate-ios-cggc): as the line begins and after each pause, not of
// an earlier spell, not of a yard that said no until it is read anew, and
// never for a conversation or yard left.
@MainActor
final class ConversationModelTests: XCTestCase {
    private var home: FakeFollowed!
    private var mailroom: Mailroom!
    private var model: ConversationModel!
    private var dictation: FakeDictation!
    private var timers: FakeTimers!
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
    /// The row under a letter (footplate-ios-sdkk): Copy where it has text,
    /// the thumbs under another's letter in a conversation that takes
    /// reactions, the person's chosen thumb said by the thumb alone, and then
    /// the time with the emoji no thumb says.
    func testTheRowUnderALetterHoldsItsThumbsAndTheEmojiNoThumbSays() {
        func row(
            _ text: String = "Done.", mine: Bool = false, by reactions: [(String, String)] = [],
            time: String = "09:30", reactable: Bool = true
        ) -> LetterRow {
            letterRow(Shown(
                seq: 1, mine: mine, text: text, time: time,
                reactions: reactions.map { Reaction(from: $0.0, emoji: $0.1) },
                ownReaction: reactions.first { $0.0 == "jo" }?.1
            ), reactable: reactable)
        }
        let theirs = LetterRow(copy: "Done.", thumbs: true, after: "09:30")
        let cases: [(String, LetterRow, LetterRow)] = [
            ("another's letter", row(), theirs),
            ("the person's own", row(mine: true), LetterRow(copy: "Done.", after: "09:30")),
            // The yard's notices, and a yard from before `React`.
            ("no reactions taken", row(reactable: false), LetterRow(copy: "Done.", after: "09:30")),
            ("no words, another's", row(""), LetterRow(copy: nil, thumbs: true, after: "09:30")),
            ("no words, the person's", row("", mine: true), LetterRow(copy: nil, after: "09:30")),
            ("the person's thumb", row(by: [("jo", thumbUp)]), LetterRow(copy: "Done.", thumbs: true, chosen: thumbUp, after: "09:30")),
            (
                "the person's thumb beside another's emoji", row(by: [("yardmaster", "🎉"), ("jo", thumbDown)]),
                LetterRow(copy: "Done.", thumbs: true, chosen: thumbDown, after: "09:30 🎉")
            ),
            (
                "the same thumb from another stays said", row(by: [("yardmaster", thumbUp), ("jo", thumbUp)]),
                LetterRow(copy: "Done.", thumbs: true, chosen: thumbUp, after: "09:30 👍")
            ),
            ("an emoji of the person's no thumb says", row(by: [("jo", "❤️")]), LetterRow(copy: "Done.", thumbs: true, after: "09:30 ❤️")),
            (
                "on the person's own letter, the other's alone", row(mine: true, by: [("yardmaster", thumbUp), ("jo", thumbDown)]),
                LetterRow(copy: "Done.", after: "09:30 👍")
            ),
            ("where none are taken, the person's too", row(by: [("jo", thumbUp)], reactable: false), LetterRow(copy: "Done.", after: "09:30 👍")),
            ("with no time", row(by: [("jo", thumbUp)], time: ""), LetterRow(copy: "Done.", thumbs: true, chosen: thumbUp)),
        ]
        for (name, shown, expected) in cases {
            XCTAssertEqual(shown, expected, name)
        }
    }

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
        XCTAssertEqual(model.state.letters.map(\.asks), [[]], "a notice names an ask, and no row stands under it: mail alone has them, as the desktop's")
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
        XCTAssertEqual(home.beadAsked, [], "an opening reads no bead for an ask")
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
        // What one opening reads: the ids in its letters that the queue does
        // not list, for their chips, each once. None for an ask, and none for
        // the hundred decided asks no letter names.
        XCTAssertEqual(home.beadAsked.sorted(), ["yd-7h9q", "yd-9w1x"])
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

        // The screen draws the letters and rows from `thread`, and nothing
        // a keystroke writes is read for it: typing redraws none of them.
        let redrawn = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = model.thread
        } onChange: {
            redrawn.withLock { $0 = true }
        }
        model.draft("On my way")
        XCTAssertFalse(redrawn.withLock { $0 }, "a keystroke changed what the letters and rows are drawn from")
        _ = model.composing
        XCTAssertEqual(model.composing.draft, "On my way")
        XCTAssertEqual(model.state.draft, "On my way")
        // What the thread does draw from moves it.
        model.openBead("yd-n0")
        XCTAssertTrue(redrawn.withLock { $0 })
    }

    /// The yardmaster's thread of the demo yard with `DEMO_ASKS=many`, opened
    /// as a follower loads it: the open asks alone, and the decided history read
    /// once the letters name an ask the queue does not hold. Puts `home`,
    /// `mailroom` and `model` of its own in the test's.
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

    // MARK: - The thumbs (footplate-ios-sdkk)

    /// A thumb's tap sends the yard's emoji and draws nothing until the
    /// `reaction` event comes; a second tap sends an empty one. The person's
    /// own letter, which no inbox holds, moves on another's event too.
    func testAThumbSendsItsEmojiAndASecondTapTakesItBack() async throws {
        let theirs = mail(1, "Landed.")
        try await openConversation([theirs, mail(2, "Land it.", mine: true)], inbox: [theirs])
        func reaction(_ seq: Int64, of letter: Int64, by actor: String, _ emoji: String) {
            home.event(Event(seq: seq, kind: "reaction", actor: actor, data: ["seq": .int(letter), "emoji": .string(emoji)]))
        }
        await model.react(seq: 1, emoji: thumbUp)
        XCTAssertEqual(model.state.letters.map(\.reactions), [[], []], "nothing is drawn before the event")
        reaction(11, of: 1, by: "jo", thumbUp)
        try await waitFor("the thumb") { [model] in model?.state.letters.first?.ownReaction == thumbUp }
        await model.react(seq: 1, emoji: thumbUp)
        reaction(12, of: 1, by: "jo", "")
        try await waitFor("no thumb") { [model] in model?.state.letters.first?.reactions.isEmpty == true }
        XCTAssertNil(model.state.letters.first?.ownReaction)
        await model.react(seq: 1, emoji: thumbDown)
        XCTAssertEqual(home.reacted.map(\.0), [1, 1, 1])
        XCTAssertEqual(home.reacted.map(\.1), [thumbUp, "", thumbDown])
        reaction(13, of: 2, by: "yardmaster", "🎉")
        try await waitFor("the other's emoji") { [model] in
            model?.state.letters.last?.reactions == [Reaction(from: "yardmaster", emoji: "🎉")]
        }
        XCTAssertNil(model.composing.error)
    }

    /// A refused thumb is said under the field of the conversation it was
    /// tapped in, and of no other; a yard from before `React` loses its thumbs
    /// without a word. The yard's notices have none.
    func testARefusedThumbIsSaidInItsOwnConversationAndAnOldYardHasNone() async throws {
        try await openConversation([mail(1, "Landed.")])
        XCTAssertTrue(model.state.reactable)
        home.reactRefuse = .refused(code: "error", message: "mail 1 takes no reactions")
        await model.react(seq: 1, emoji: thumbUp)
        XCTAssertEqual(model.composing.error, "The reaction did not go: mail 1 takes no reactions")
        XCTAssertTrue(model.state.reactable)
        // Another conversation opened while the call was out says nothing of it.
        home.holdNextReact = true
        let tapped = Task { await model.react(seq: 1, emoji: thumbUp) }
        try await waitFor("the call") { [home] in home?.reactHeld == true }
        model.open(yard: "", with: "signalman")
        home.releaseReact()
        await tapped.value
        XCTAssertNil(model.composing.error)

        model.open(yard: "", with: yardRow)
        XCTAssertFalse(model.state.reactable, "the yard's notices take none")
        let asked = home.reacted.count
        await model.react(seq: 1, emoji: thumbUp)
        XCTAssertEqual(home.reacted.count, asked)

        model.open(yard: "", with: "yardmaster")
        home.reactRefuse = .refused(code: "error", message: "no such method React")
        await model.react(seq: 1, emoji: thumbUp)
        XCTAssertNil(model.composing.error)
        XCTAssertFalse(model.state.reactable)
        await model.react(seq: 1, emoji: thumbUp)
        XCTAssertEqual(home.reacted.count, asked + 1, "an old yard is asked once")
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
    /// board holding `open`, `decided` and the `inbox`'s letters.
    private func openConversation(_ letters: [Letter], open: [OpenAsk] = [], decided: [DecidedAsk] = [], inbox: [Letter] = []) async throws {
        home.up(loaded(open: open, decided: decided, inbox: inbox))
        home.pages["yardmaster|0"] = Page(letters: letters, more: false)
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the letters") { [model] in model?.state.letters.count == letters.count }
    }

    /// An open ask a letter names, the person's own or another's, stands
    /// under the first that does, as a row of the queue's words: its kind and
    /// number, how long it waits and the question's first line. A re-ask and a
    /// letter that names none have none, and a later letter that names it again
    /// has no second row.
    func testAnOpenAskALetterNamesStandsUnderIt() async throws {
        try await openConversation([
            mail(1, "I put the grant to you as a card (ask 3)."),
            mail(2, "The turn (yd-zulu) waits, and re-ask 4 stands plain."),
            mail(3, "First.\n\n- See ask 3 again.", mine: true),
        ], open: [openAsk("yardr-n8ta", 3, "Grant yardmaster replace on google-docs?\nIt reads the documents.")])
        let preview = AskPreview(bead: "yardr-n8ta", ask: 3, kind: "ask", question: "Grant yardmaster replace on google-docs?", waits: "7m")
        XCTAssertEqual(model.state.letters.map(\.asks), [[preview], [], []])
        XCTAssertTrue(model.state.put.isEmpty, "an ask a letter names stands under it alone")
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
    /// listed decided ask says what became of it, and an ask on a bead that does
    /// not carry it stays plain.
    func testASharedOrUnknownAskStaysPlainAndADecidedOneShowsItsState() async throws {
        try await openConversation([
            mail(1, "ask 3, ask 99 and ask 2."),
            mail(2, "ask 3 on yardr-n8ta is yours."),
            mail(3, "ask 4 is open on one bead and decided on another."),
            mail(4, "ask 3 on yardr-9zzz and ask 2 on yardr-n8ta."),
        ], open: [openAsk("yardr-n8ta", 3), openAsk("yardr-3msx", 3), openAsk("yardr-4aaa", 4)],
        decided: [decidedAsk("yardr-n8ta", 2), decidedAsk("yardr-4bbb", 4)])
        XCTAssertEqual(model.state.letters.map { $0.asks.map(\.id) }, [["yardr-n8ta 2"], ["yardr-n8ta 3"], [], []])
        XCTAssertEqual(model.state.letters[0].asks.first?.became, "answered")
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
        let asks = model.state.letters[0].asks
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
        // A conversation's card leads with the question, over the head of a
        // wait; where the question is empty, which ask it is leads.
        XCTAssertEqual(asks.map(\.lead), ["Give yardmaster the GitHub token", "Ring the\tbell?"])
        XCTAssertEqual(asks.map(\.about), asks.map(\.head))
        XCTAssertEqual(asks.map(\.answered), [false, false])
        let empty = AskPreview(bead: "yd-s", ask: 25527, kind: "secret ask", question: "", waits: "3m")
        XCTAssertEqual(empty.lead, "secret ask 25527")
        XCTAssertEqual(empty.about, "Waiting on you · secret ask 25527 · asked 3m")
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
        let asks = model.state.letters[0].asks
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
        // A card leads with the question, over which ask and what the yard
        // will do, the wait's age left out; a wait keeps its head.
        XCTAssertEqual(asks.map(\.lead), Array(repeating: "Which ring colour?", count: 5) + ["Move the links?"])
        XCTAssertEqual(asks.map(\.about), [
            "ask 12 · No answer by 13:00: takes 2",
            "ask 13 · No answer by Fri 9 Oct 09:15: takes 1, 3",
            "Waiting on you · ask 14 · asked 7m",
            "Waiting on you · ask 15 · asked 7m",
            "Waiting on you · ask 16 · asked 7m",
            "Waiting on you · ask 17 · asked 7m",
        ])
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

    /// The next board that decides an ask moves its row to what became of it,
    /// with nothing told to the conversation, and back to waiting when the board
    /// has it open again. A board that lets the ask go without the history reads
    /// the whole queue once for it, and never its bead.
    func testTheNextBoardSaysWhatBecameOfAnAskAndBringsItBack() async throws {
        let asked = openAsk("yd-links", 3)
        let decided = DecidedAsk(
            bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster",
            since: "2026-10-08T10:04:00Z", state: "answered", option: 1, optionLabel: "Move them"
        )
        try await openConversation([mail(1, "Shall I land it (ask 3 on yd-links)?")], open: [asked])
        XCTAssertEqual(model.state.letters[0].asks.map(\.head), ["Waiting on you · ask 3 · asked 7m"])

        // Decided elsewhere, with the history in the same read.
        var answered = loaded(decided: [decided])
        answered.head = 11
        home.up(answered)
        XCTAssertEqual(model.state.letters[0].asks.map(\.head), ["ask 3 · asked 7m · answered: Move them"])
        try await waitFor("the history read for the ask that left") { [home] in home?.wholeAskReads == 1 }

        var reopened = loaded(open: [asked])
        reopened.head = 12
        home.up(reopened)
        XCTAssertEqual(model.state.letters[0].asks.map(\.head), ["Waiting on you · ask 3 · asked 7m"])

        // The open list alone moves on: the row has nothing to say of it until
        // the history is read.
        home.asksAgain = Asks(open: [], decided: [decided])
        let reads = home.wholeAskReads
        var gone = loaded()
        gone.head = 13
        home.up(gone)
        try await waitFor("the history") { [model] in
            model?.state.letters.first?.asks.first?.became != nil
        }
        XCTAssertEqual(model.state.letters[0].asks.map(\.head), ["ask 3 · asked 7m · answered: Move them"])
        XCTAssertEqual(home.wholeAskReads, reads + 1)
        XCTAssertTrue(home.beadAsked.isEmpty)
    }

    /// Every kind of ask is a row, and none reads its bead: a secret, a sign-in
    /// code, an identity and a mapping ask, a run, a depot push, follow-ons, a
    /// weight and words alone. A secret and a run say so in the head.
    func testEveryKindOfAskIsARowAndReadsNoBead() async throws {
        func row(_ bead: String, _ ask: Int64, _ change: (inout OpenAsk) -> Void) -> OpenAsk {
            var open = openAsk(bead, ask, "Shall it go?")
            change(&open)
            return open
        }
        let asks = [
            row("yd-run", 20) { $0.run = Run(command: "yardr doctor") },
            row("yd-sec", 21) { $0.secret = Secret(source: "gh", env: ["TOKEN"], line: "GitHub token") },
            row("yd-push", 22) { $0.depotPush = DepotPush(depot: "footplate", does: ["enable push"]) },
            row("yd-who", 23) { $0.identity = Identity(source: "talk", sender: "T1") },
            row("yd-code", 24) { $0.showsCode = true },
            row("yd-fol", 25) { $0.follows = [Follow(ask: 26, option: 1, command: "yardr doctor")] },
            row("yd-wgt", 27) { $0.weight = [AskWeight(kind: "trust", line: "grants access")] },
            row("yd-wrd", 28) { _ in },
            row("yd-map", 29) {
                $0.identity = Identity(source: "slack", sender: "U024BE7LH", channel: "C1")
                $0.weight = [AskWeight(kind: "as-user", line: "writes who a sender is")]
            },
        ]
        try await openConversation([
            mail(1, "ask 20, ask 21, ask 22, ask 23 and ask 24."),
            mail(2, "ask 25, ask 27, ask 28 and ask 29."),
        ], open: asks)
        XCTAssertEqual(model.state.letters.flatMap(\.asks).map(\.head), [
            "Waiting on you · run ask 20 · asked 7m",
            "Waiting on you · secret ask 21 · asked 7m",
            "Waiting on you · ask 22 · asked 7m",
            "Waiting on you · ask 23 · asked 7m",
            "Waiting on you · ask 24 · asked 7m",
            "Waiting on you · ask 25 · asked 7m",
            "Waiting on you · ask 27 · asked 7m",
            "Waiting on you · ask 28 · asked 7m",
            "Waiting on you · ask 29 · asked 7m",
        ])
        XCTAssertTrue(home.beadAsked.isEmpty)
        XCTAssertEqual(home.wholeAskReads, 0, "the board lists every one of them")
    }

    /// A long history is drawn from the queue's rows alone (footplate-ios-x2y5):
    /// thirty letters, some naming asks, and two hundred old decided asks that
    /// no letter names, and not one `Bead` call for an ask.
    func testALongHistoryOfDecidedAsksIsDrawnWithNoBeadRead() async throws {
        let letters = (1...30).map { (number: Int) -> Letter in
            // Letters 10, 20 and 30 name an open ask and a decided one each.
            let words = number % 10 == 0 ? "Is ask \(number / 10) on yd-open-\(number / 10) yours, or ask \(number + 3) on yd-old-\(number)?" : "All quiet."
            return Letter(
                seq: Int64(number), at: String(format: "2026-10-08T09:%02d:00Z", number),
                from: "yardmaster", to: "jo", text: words
            )
        }
        let open = (1...3).map { openAsk("yd-open-\($0)", Int64($0)) }
        let old = (1...200).map { (number: Int) -> DecidedAsk in
            DecidedAsk(
                bead: "yd-old-\(number)", ask: Int64(number + 3), question: "Shall it go?", asker: "yardmaster",
                since: String(format: "2026-10-07T%02d:%02d:00Z", number / 60, number % 60),
                state: "answered", option: 1, optionLabel: "Yes"
            )
        }
        try await openConversation(letters, open: open, decided: old)
        XCTAssertEqual(model.state.asks.count, 203)
        XCTAssertEqual(model.state.put.count, 197, "the six a letter names stand under their letters")
        XCTAssertEqual(model.state.asks.filter { $0.became != nil }.count, 200)
        XCTAssertEqual(model.state.rows.count, 30 + 197)
        try await settle()
        XCTAssertTrue(home.beadAsked.isEmpty)
        XCTAssertEqual(home.wholeAskReads, 0)
    }

    /// The row a conversation draws for an ask, wherever it stands.
    private func shown(_ bead: String, _ ask: Int64) -> AskPreview? {
        model.state.asks.first { $0.bead == bead && $0.ask == ask }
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
        XCTAssertEqual(shown("yd-first", 2)?.became, "answered: Yes")
        try await settle()
        XCTAssertTrue(home.beadAsked.isEmpty, "no bead is read for an ask")

        // The card last opened is the conversation's, over a leave and a
        // return, until another conversation opens.
        XCTAssertNil(model.state.openedAsk)
        model.askOpened(bead: "yd-mid", ask: 4)
        model.leave()
        model.open(yard: "", with: "yardmaster")
        XCTAssertEqual(model.state.openedAsk, shown("yd-mid", 4)?.id)
        XCTAssertNotNil(model.state.openedAsk)

        // The signalman's conversation has the signalman's.
        home.pages["signalman|0"] = Page(letters: [], more: false)
        model.open(yard: "", with: "signalman")
        try await waitFor("the other's card") { [model] in model?.state.rows.map(\.id) == [.ask("yd-other 5")] }
        XCTAssertNil(model.state.openedAsk)
        model.open(yard: "", with: "yardmaster")
        XCTAssertNil(model.state.openedAsk, "another conversation opened lets it go for good")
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
        // The indicator stands where nothing is drawn yet and nothing says
        // why (footplate-ios-s9hd): before the yard's first read, and not
        // once the yard says why that did not come.
        model.open(yard: "", with: "yardmaster")
        XCTAssertTrue(model.state.loading)
        home.state.status = .down(words: "The yard is away.", short: "yard away")
        XCTAssertFalse(model.state.loading)
        model.leave()
        home.up(loaded(open: [old]))
        home.pages["yardmaster|0"] = Page(letters: [mail(5, "Newest.")], more: true)
        home.pages["yardmaster|5"] = Page(letters: [mail(1, "Oldest."), mail(3, "Later.")], more: false)
        home.holdPageCalls([1])
        try await waitFor("the board") { [mailroom] in mailroom?.boards[""] != nil }
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the page asked for") { [home] in home?.asked.count == 1 }
        XCTAssertTrue(model.state.rows.isEmpty)
        XCTAssertTrue(model.state.loading, "the first page is on its way")
        home.releasePageCall(1)
        try await waitFor("the first page") { [model] in model?.state.letters.count == 1 }
        XCTAssertFalse(model.state.loading)
        XCTAssertEqual(model.state.rows.map(\.id), [.letter(5)])
        await model.older()
        XCTAssertEqual(model.state.rows.map(\.id), [.letter(1), .ask("yd-old 4"), .letter(3), .letter(5)])
    }

    /// Answered, put aside, declined, taken back and taken-by-default asks say
    /// what became of them in the words their card says, on one line, at the end
    /// of a head that no longer says anything waits.
    func testDecidedAsksSayWhatBecameOfThemAtTheEndOfTheirHead() async throws {
        func decided(_ number: Int, _ change: (inout DecidedAsk) -> Void) -> DecidedAsk {
            var ask = DecidedAsk(
                bead: "yd-d\(number)", ask: Int64(40 + number), question: "Ship?", asker: "yardmaster",
                since: "2026-10-08T09:00:00Z", state: "answered"
            )
            change(&ask)
            return ask
        }
        let rows = [
            decided(1) { $0.option = 1; $0.optionLabel = "Ship now" },
            decided(2) { $0.option = 1; $0.picks = [1, 3]; $0.pickLabels = ["A", "C"] },
            decided(3) { $0.state = "put aside"; $0.returnAt = "2026-10-08T13:00:00Z" },
            decided(4) { $0.state = "declined" },
            decided(5) { $0.state = "taken back"; $0.by = "yardmaster" },
            decided(6) {
                $0.option = 2
                $0.optionLabel = "Amber"
                $0.default = [2]
                $0.defaultAt = "2026-10-08T10:00:00Z"
                $0.byDefault = true
                $0.answeredAt = "2026-10-08T10:01:00Z"
            },
            decided(7) { $0.words = "Friday\nmorning" },
            decided(8) { $0.run = Run(command: "yardr doctor"); $0.option = 1; $0.optionLabel = "Ran" },
            // An answer with no option's label, and a question that is empty.
            decided(9) { _ in },
            decided(10) { $0.question = ""; $0.option = 1; $0.optionLabel = "Go" },
        ]
        try await openConversation([
            mail(1, "ask 41, ask 42, ask 43, ask 44, ask 45, ask 46, ask 47, ask 48, ask 49 and ask 50."),
        ], decided: rows)
        let asks = model.state.letters[0].asks
        XCTAssertEqual(asks.map(\.became), [
            "answered: Ship now",
            "answered: 1, 3 · A; C",
            "put aside until 13:00",
            "declined",
            "taken back by yardmaster",
            "Taken by default at 10:01: 2 · Amber",
            "answered: Friday morning",
            "answered: Ran",
            "answered",
            "answered: Go",
        ])
        XCTAssertEqual(asks[0].head, "ask 41 · asked 1h · answered: Ship now")
        XCTAssertEqual(asks[7].head, "run ask 48 · asked 1h · answered: Ran")
        XCTAssertTrue(asks.allSatisfy { $0.defaultLine.isEmpty && !$0.head.contains("Waiting on you") })
        // A card leads with the answer alone, behind a tick, and a default the
        // yard took keeps its line; any other leads with what became of it.
        // Under either stands which ask it was and what it asked.
        XCTAssertEqual(asks.map(\.answered), [true, true, false, false, false, true, true, true, true, true])
        XCTAssertEqual(asks.map(\.lead), [
            "Ship now",
            "1, 3 · A; C",
            "put aside until 13:00",
            "declined",
            "taken back by yardmaster",
            "Taken by default at 10:01: 2 · Amber",
            "Friday morning",
            "Ran",
            "answered",
            "Go",
        ])
        XCTAssertEqual(asks.map(\.about), [
            "ask 41 · Ship?",
            "ask 42 · Ship?",
            "ask 43 · Ship?",
            "ask 44 · Ship?",
            "ask 45 · Ship?",
            "ask 46 · Ship?",
            "ask 47 · Ship?",
            "run ask 48 · Ship?",
            "ask 49 · Ship?",
            "ask 50",
        ])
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
        let written = model.composing.written
        run.level(0.4)
        try await waitFor("the sound") { [model] in model?.levels == [0.4] }
        run.say("it")
        try await waitFor("the first words") { [model] in model?.state.draft == "Land it" }
        XCTAssertGreaterThan(model.composing.written, written, "the field takes what the model wrote")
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
            let written = model.composing.written
            model.cancelDictation()
            XCTAssertEqual(model.state.draft, before)
            XCTAssertGreaterThan(model.composing.written, written, "the field takes the draft put back")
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

    /// A recording begun while a letter is on its way holds, as the draft at
    /// its tap, the words on their way. The yard taking the letter takes them
    /// off there too, so that neither the words heard after nor the cross
    /// brings them back for the next send; a letter refused keeps them.
    func testARecordingBegunWhileALetterGoesBringsBackNothingThatWent() async throws {
        try await openConversation([])
        model.readDictationGate()

        /// `draft` sent with the mail held, and the microphone tapped while
        /// it is, the draft by then `meanwhile`.
        func sendThenDictate(_ draft: String = "Land it.", meanwhile: String? = nil) async throws -> Task<Void, Never> {
            model.draft(draft)
            home.holdNextMail = true
            let calls = home.mailCalls
            let sending = Task { await model.send() }
            try await waitFor("the mail held") { [home] in home?.mailCalls == calls + 1 }
            if let meanwhile { model.draft(meanwhile) }
            await model.dictate()
            XCTAssertEqual(model.state.dictation.recording, .listening)
            return sending
        }
        /// The recognizer says `words`, and the model writes what it makes of them.
        func hear(_ words: String) async throws {
            let written = model.composing.written
            dictation.run.say(words)
            try await waitFor(words) { [model] in model?.composing.written != written }
        }

        var sending = try await sendThenDictate()
        home.releaseMail()
        await sending.value
        try await hear("tonight")
        XCTAssertEqual(model.state.draft, "tonight", "heard after the letter went")
        let second = Task { await model.send() }
        try await waitFor("the stop a send makes") { [model] in model?.state.dictation.recording == .finishing }
        dictation.run.say("tonight", final: true)
        await second.value
        XCTAssertEqual(home.sent.map(\.1), ["Land it.", "tonight"], "the next letter carries the words heard alone")

        sending = try await sendThenDictate()
        try await hear("tonight")
        home.releaseMail()
        await sending.value
        XCTAssertEqual(model.state.draft, "tonight", "heard before the letter went")
        try await hear("tonight please")
        XCTAssertEqual(model.state.draft, "tonight please", "heard on after it went")
        model.backgrounded()

        sending = try await sendThenDictate()
        home.releaseMail()
        await sending.value
        model.cancelDictation()
        XCTAssertEqual(model.state.draft, "", "a cross puts back no word that went")

        // The keyboard took the space behind the last word for the comma that
        // followed: the recording's base goes by the draft's rule.
        sending = try await sendThenDictate("Land it. ", meanwhile: "Land it., then push.")
        home.releaseMail()
        await sending.value
        XCTAssertEqual(model.state.draft, ", then push.")
        try await hear("tonight")
        XCTAssertEqual(model.state.draft, ", then push. tonight", "heard behind the rest")
        model.cancelDictation()
        XCTAssertEqual(model.state.draft, ", then push.", "a cross puts back no word that went")

        sending = try await sendThenDictate()
        try await hear("tonight")
        home.mailRefuse = .away
        home.releaseMail()
        await sending.value
        XCTAssertEqual(model.state.error, "The letter did not go: The yard is away: the edge cannot reach it.", "a refusal is said though words were heard")
        try await hear("tonight please")
        XCTAssertEqual(model.state.draft, "Land it. tonight please", "a letter refused keeps its words")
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

    // MARK: - What the crew member does

    /// The act is asked as the line begins and again after each pause, one
    /// answer replacing the other while the seconds count on. No words, and a
    /// call that got none, take it away, and the next is asked as before. The
    /// thread, which draws the letters, hears nothing of it.
    func testTheActIsAskedAsTheLineBeginsAndAfterEachPause() async throws {
        home.up(crewed())
        home.actAnswers = [.success(SessionAction(text: "Reading window.rs"))]
        let since = try await openWorking()
        let loop = try await follow(since: since)
        XCTAssertEqual(home.actAsked, ["yardmaster"], "asked at once")
        XCTAssertEqual(act(since: since), "Reading window.rs")

        let redrawn = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = model.thread
        } onChange: {
            redrawn.withLock { $0 = true }
        }
        home.actAnswers = [.success(SessionAction(text: "Running go"))]
        try await turn()
        XCTAssertEqual(home.actAsked.count, 2)
        XCTAssertEqual(act(since: since), "Running go")
        XCTAssertEqual(mailroom.work[""]?["yardmaster"], .working(since: since))
        XCTAssertFalse(redrawn.withLock { $0 }, "a new act redraws no letter")

        let none: [Result<SessionAction, ApiError>] = [
            .success(SessionAction()),
            .failure(.down(why: "nothing answers")),
            .failure(.refused(code: "not-found", message: "session yardmaster: not found")),
        ]
        for answer in none {
            home.actAnswers = [.success(SessionAction(text: "Running go"))]
            try await turn()
            XCTAssertEqual(act(since: since), "Running go", "\(answer)")
            home.actAnswers = [answer]
            try await turn()
            XCTAssertNil(act(since: since), "\(answer)")
        }
        XCTAssertEqual(home.actAsked.count, 8)
        // Under a bead's sheet the line is not seen: nothing is asked of it.
        model.openBead("yd-zulu")
        try await turn()
        XCTAssertEqual(home.actAsked.count, 8)
        model.closeBeadSheet()
        try await turn()
        XCTAssertEqual(home.actAsked.count, 9)
        loop.cancel()
        await loop.value
        XCTAssertEqual(timers.waiting, [], "a line gone asks no more")
        // Nor as the line begins under something over it, the session's Screen
        // say: it is asked once the line is seen.
        let over = OSAllocatedUnfairLock(initialState: true)
        let covered = Task { [model] in
            await model?.followAct(yard: "", with: "yardmaster", since: since, covered: { over.withLock { $0 } })
        }
        try await pause()
        XCTAssertEqual(home.actAsked.count, 9)
        over.withLock { $0 = false }
        try await turn()
        XCTAssertEqual(home.actAsked.count, 10)
        covered.cancel()
    }

    /// An act done more than 30 seconds before the spell of work began is of an
    /// earlier one and is not said. The spell begins at the event that turns the
    /// member to working from neither working nor blocked, so a wait at a prompt
    /// does not end it, and a load read anew does not forget it. Where either
    /// time is missing, the act is said.
    func testAnActOfAnEarlierSpellIsNotSaid() async throws {
        let ten = "2026-10-08T10:00:00Z"
        for (at, spell, said) in [
            ("2026-10-08T09:59:30Z", ten, true),
            ("2026-10-08T09:59:29.999Z", ten, false),
            ("2026-10-08T11:59:29.123456789+02:00", ten, false),
            ("2026-10-08T09:00:00Z", nil, true),
            ("", ten, true),
            ("last week", ten, true),
        ] as [(String, String?, Bool)] {
            XCTAssertEqual(actWords(SessionAction(text: "Running go", at: at), spellBegan: spell), said ? "Running go" : nil, "\(at) after \(spell ?? "nothing")")
        }
        XCTAssertNil(actWords(SessionAction(at: ten), spellBegan: nil), "no words are none")

        home.up(crewed())
        // No event told the spell this load stands in.
        home.actAnswers = [.success(SessionAction(text: "Reading", at: "2026-10-08T08:00:00Z"))]
        var since = try await openWorking()
        var loop = try await follow(since: since)
        XCTAssertEqual(act(since: since), "Reading")

        /// The yardmaster's status turns, and the line, if it says they work,
        /// is asked for anew.
        func turns(_ seq: Int64, _ said: String, _ at: String) async throws {
            home.event(Event(
                seq: seq, kind: "crew_status", actor: "", at: at, bead: "",
                data: ["crew": .string("yardmaster"), "status": .string(said)]
            ))
            loop.cancel()
            await loop.value
            guard said == "working" else { return }
            since = try self.since()
            loop = try await follow(since: since)
        }
        func answered(_ at: String, _ said: String?, line: UInt = #line) async throws {
            home.actAnswers = [.success(SessionAction(text: "Running go", at: at))]
            try await turn()
            XCTAssertEqual(act(since: since), said, "an act at \(at)", line: line)
        }
        try await turns(11, "idle", "2026-10-08T09:55:00Z")
        try await turns(12, "working", "2026-10-08T10:00:00Z")
        try await answered("2026-10-08T09:59:00Z", nil)
        try await answered("2026-10-08T09:59:45Z", "Running go")
        // A wait at a prompt is part of the spell.
        try await turns(13, "blocked", "2026-10-08T10:05:00Z")
        try await turns(14, "working", "2026-10-08T10:20:00Z")
        try await answered("2026-10-08T10:00:01Z", "Running go")
        try await answered("2026-10-08T09:59:00Z", nil)
        // A rest ends it.
        try await turns(15, "idle", "2026-10-08T10:21:00Z")
        try await turns(16, "working", "2026-10-08T10:30:00Z")
        try await answered("2026-10-08T10:00:01Z", nil)
        // The yard read anew: the spell is the board's, which the load says
        // nothing of.
        home.up(crewed(head: 20))
        try await answered("2026-10-08T10:00:01Z", nil)
        try await answered("2026-10-08T10:29:45Z", "Running go")
        loop.cancel()
    }

    /// A yard that says no, as one from before `SessionAction` does, is asked
    /// once, by this line and the next, until it is read anew: a load of its
    /// own, or a follower of its own, which a sign-in makes.
    func testAYardThatSaysNoIsAskedAgainOnlyOnceReadAnew() async throws {
        for error: ApiError in [.refused(code: "error", message: "no"), .notSignedIn, .notLetIn, .noDevice] {
            XCTAssertTrue(endsAskingActs(error), "\(error)")
        }
        for error: ApiError in [
            .refused(code: "not-found", message: "no"), .away, .slow, .down(why: "no"), .edgeDown(why: "no"),
            .busy(retryAfter: .seconds(1)), .notReady(why: "no"), .protocol(what: "no"),
        ] {
            XCTAssertFalse(endsAskingActs(error), "\(error)")
        }

        home.up(crewed())
        home.actAnswers = [.failure(.notSignedIn)]
        var since = try await openWorking()
        var loop = try await follow(since: since)
        try await turn()
        XCTAssertEqual(home.actAsked.count, 1)
        // A new line of the same yard asks nothing either.
        loop.cancel()
        await loop.value
        loop = try await follow(since: since)
        XCTAssertEqual(home.actAsked.count, 1)
        loop.cancel()
        await loop.value

        // Followed anew, at its first load as the old follower was.
        let fresh = FakeFollowed()
        fresh.up(crewed())
        fresh.actAnswers = [.failure(.refused(code: "error", message: "no such method SessionAction"))]
        mailroom.setFollowers(["": fresh])
        since = try self.since()
        loop = try await follow(since: since)
        try await turn()
        try await turn()
        XCTAssertEqual(fresh.actAsked, ["yardmaster"])
        XCTAssertNil(act(since: since))

        // Read anew by a load.
        let generation = mailroom.loadGeneration(of: "")
        fresh.actAnswers = [.success(SessionAction(text: "Running go"))]
        fresh.up(crewed())
        XCTAssertEqual(mailroom.loadGeneration(of: ""), generation + 1, "an unchanged board was read anew")
        try await turn()
        XCTAssertEqual(fresh.actAsked, ["yardmaster", "yardmaster"])
        XCTAssertEqual(act(since: since), "Running go")
        loop.cancel()
    }

    /// Nothing is asked for a device that is not the operator's, a member who
    /// does not work, or a party that is none of this yard's crew.
    func testADeviceThatIsNotTheOperatorsAndAMemberWhoIsIdleAskNothing() async throws {
        home.up(crewed(operator: ""))
        home.actAnswers = [.success(SessionAction(text: "Running go"))]
        let since = try await openWorking()
        var loop = try await follow(since: since)
        try await turn()
        XCTAssertNil(act(since: since))
        loop.cancel()
        await loop.value
        for (seq, status) in [(Int64(20), "idle"), (30, "blocked")] {
            home.up(crewed([member("yardmaster", status)], head: seq))
            loop = try await follow(since: since)
            try await turn()
            loop.cancel()
            await loop.value
        }
        model.open(yard: "", with: "clerk@north")
        loop = try await follow("clerk@north", since: since)
        try await turn()
        loop.cancel()
        XCTAssertEqual(home.actAsked, [])
    }

    /// Another conversation or yard shows no act of the one left, and an answer
    /// that comes after the change is dropped.
    func testASwitchShowsNoActOfTheConversationOrYardLeft() async throws {
        let north = FakeFollowed()
        north.up(crewed())
        home.up(crewed())
        mailroom.setFollowers(["": home, "north": north])
        home.actAnswers = [.success(SessionAction(text: "Reading window.rs"))]
        let since = try await openWorking()
        var loop = try await follow(since: since)
        XCTAssertEqual(act(since: since), "Reading window.rs")
        loop.cancel()
        await loop.value

        let theirs = try await openWorking("signalman")
        XCTAssertNil(act("signalman", since: theirs))
        XCTAssertNil(act("signalman", since: since))
        home.holdNextAct = true
        loop = Task { await model.followAct(yard: "", with: "signalman", since: theirs) }
        try await waitFor("the ask held") { [home] in home?.actAsked.count == 2 }
        XCTAssertNil(model.crewAct, "cleared as the asking begins")
        let norths = try await openWorking(in: "north")
        home.releaseAct()
        try await pause()
        XCTAssertNil(model.crewAct, "an answer for the conversation left is dropped")
        XCTAssertNil(act(in: "north", since: norths))
        loop.cancel()
    }

    private func member(_ name: String, _ status: String) -> CrewMember {
        CrewMember(name: name, enabled: true, state: "running", status: status)
    }

    /// A yard of jo's own, the operator's device where `operator` is jo, with
    /// the yardmaster and the signalman at work, read at `head`.
    private func crewed(_ crew: [CrewMember]? = nil, operator operatorName: String = "jo", head: Int64 = 10) -> Loaded {
        var read = loaded()
        read.head = head
        read.settings = Settings(operator: operatorName)
        read.crew = crew ?? [member("yardmaster", "working"), member("signalman", "working")]
        return read
    }

    /// Opens `name`'s conversation, and answers what its line counts from once
    /// it stands under the letters.
    private func openWorking(_ name: String = "yardmaster", in yard: String = "") async throws -> Date {
        try await waitFor("the board") { [mailroom] in mailroom?.boards[yard] != nil }
        model.open(yard: yard, with: name)
        try await waitFor("the line") { [model] in model?.state.work != nil && model?.state.reading == false }
        return try since(name, in: yard)
    }

    private func since(_ name: String = "yardmaster", in yard: String = "") throws -> Date {
        guard case .working(let since)? = mailroom.work[yard]?[name] else {
            XCTFail("\(name) does not work")
            throw TestTimeout(what: "\(name) at work")
        }
        return since
    }

    /// The asking a line begins, as `CrewWorkLine` begins it, once it has had
    /// its first turn.
    private func follow(_ name: String = "yardmaster", in yard: String = "", since: Date) async throws -> Task<Void, Never> {
        let model = self.model!
        let loop = Task { await model.followAct(yard: yard, with: name, since: since) }
        try await pause()
        return loop
    }

    private func pause() async throws {
        try await waitFor("the pause") { [timers] in timers?.waiting == [.seconds(10)] }
    }

    /// Lets the pause go, and waits for the turn it takes to end in the next.
    private func turn() async throws {
        timers.fire(.seconds(10))
        try await pause()
    }

    private func act(_ name: String = "yardmaster", in yard: String = "", since: Date) -> String? {
        model.act(yard: yard, with: name, since: since)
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

    private func loaded(open: [OpenAsk] = [], decided: [DecidedAsk] = [], notices: [Footplate.Notification] = [], inbox: [Letter] = []) -> Loaded {
        Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"),
            head: 10,
            settings: Settings(),
            user: User(name: "jo"),
            crew: [],
            users: [],
            inbox: Inbox(mail: inbox),
            notifications: Notifications(notifications: notices),
            asks: OpenQueue(open: open, decided: decided)
        )
    }
}
