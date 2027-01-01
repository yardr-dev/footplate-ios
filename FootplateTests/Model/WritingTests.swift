@testable import Footplate
import Foundation
import os
import XCTest

// The answer that grows at the foot of a conversation (footplate-ios-fqqy), by
// what the yard streams and which letters there are: what stands in the thread,
// what is said under it and when the stream is asked for again. Android's
// WritingFollower and `growing` are held to the same. With the card its member
// waits for, answered under the words, and the Stop of their turn
// (footplate-ios-81sz), as Android's LiveTurn is held to.
@MainActor
final class WritingTests: XCTestCase {
    private var home: FakeFollowed!
    private var mailroom: Mailroom!
    private var timers: FakeTimers!
    private var model: ConversationModel!
    private var following: Task<Void, Never>?

    override func setUp() async throws {
        home = FakeFollowed()
        mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let timers = FakeTimers()
        self.timers = timers
        model = ConversationModel(mailroom: mailroom, wait: { try await timers.wait($0) })
        home.up(loaded())
        // The person's letter 5 waits for its answer, and 4 has one.
        home.pages["yardmaster|0"] = Page(letters: [
            Letter(seq: 3, from: "jo", to: "yardmaster", text: "Is the gate shut?"),
            Letter(seq: 4, from: "yardmaster", to: "jo", text: "It is.", answered: 3),
            Letter(seq: 5, from: "jo", to: "yardmaster", text: "And the lamps?"),
        ], more: false)
        try await waitFor("the board") { mailroom.boards[""] != nil }
        try await open()
    }

    override func tearDown() async throws {
        following?.cancel()
        model.leave()
    }

    /// Words that grow, a tool between two messages, other words in their place,
    /// and the letter, which takes their place in the state that brings it: a
    /// moment before the stream says `ready`, and the line of work stays quiet.
    func testTheAnswerGrowsAndBecomesItsLetter() async throws {
        let stream = stream()
        follow()
        XCTAssertEqual(growing, Growing())
        stream.yield(WritingLine(at: 0, state: "working", answers: 5, text: ""))
        try await stands("", .working)
        stream.yield(WritingLine(at: 10, state: "writing", answers: 5, text: "Let me"))
        stream.yield(WritingLine(at: 20, more: " look."))
        try await stands("Let me look.", .writing)
        stream.yield(WritingLine(at: 30, state: "working", tool: "Bash"))
        try await stands("Let me look.", .working)
        stream.yield(WritingLine(at: 40, state: "writing", answers: 5, text: "They are"))
        stream.yield(WritingLine(at: 50, more: " lit."))
        stream.yield(WritingLine(at: 5000))
        // A state from a newer yard changes nothing.
        stream.yield(WritingLine(at: 5010, state: "dreaming"))
        try await stands("They are lit.", .writing)
        XCTAssertTrue(growing.quiet)
        letter(11, answering: 5)
        try await waitFor("the letter") { model.thread.letters.last?.answered == 5 }
        XCTAssertEqual(growing, Growing(quiet: true))
        stream.yield(WritingLine(at: 5100, state: "ready"))
        try await settle()
        XCTAssertEqual(growing, Growing(quiet: true))
        // The next turn is at work on something else: the line of work speaks.
        stream.yield(WritingLine(at: 5200, state: "working", text: ""))
        try await waitFor("the line of work") { growing == Growing() }
        XCTAssertEqual(home.writingAsked, ["yardmaster"], "one stream all the while")
    }

    /// `ready` before the letter: the words stand with nothing said under them,
    /// for 20 seconds where no letter comes. A beat does not put that off.
    func testFinishedWordsStandUntilTheLetterOrTwentySeconds() async throws {
        let stream = stream()
        follow()
        stream.yield(WritingLine(at: 0, state: "writing", answers: 5, text: "They are lit."))
        stream.yield(WritingLine(at: 10, state: "ready"))
        try await stands("They are lit.", nil)
        try await waitFor("the twenty seconds") { timers.waiting == [.seconds(20)] }
        stream.yield(WritingLine(at: 5000))
        try await settle()
        XCTAssertEqual(timers.started, [.seconds(20)])
        timers.fire(.seconds(20))
        try await waitFor("the words gone") { growing == Growing(quiet: true) }

        // The next answer's letter comes in time.
        letter(12, mine: true)
        stream.yield(WritingLine(at: 6000, state: "writing", answers: 12, text: "Both"))
        stream.yield(WritingLine(at: 6010, state: "ready"))
        try await stands("Both", nil)
        letter(13, answering: 12)
        try await waitFor("the letter") { growing == Growing(quiet: true) }
    }

    /// A stream opened late has the whole at once. One that opens on `ready`
    /// shows nothing: that letter has come, or comes by itself.
    func testAStreamOpenedLate() async throws {
        for (state, doing) in [("writing", Doing.writing), ("working", .working), ("ready", nil)] {
            let stream = stream()
            follow()
            stream.yield(WritingLine(at: 0, state: state, answers: 5, text: "They are lit."))
            if let doing {
                try await stands("They are lit.", doing)
            } else {
                try await waitFor("the first line") { growing.quiet }
                XCTAssertNil(growing.letter)
            }
            try await comeBack()
        }
    }

    /// The stream is the member's, not the conversation's: words to somebody
    /// else, to nobody, or to a letter that has its answer are not drawn, and
    /// leave the thread's own line to speak.
    func testOnlyAnAnswerToALetterHereStands() async throws {
        let stream = stream()
        follow()
        for answers: Int64 in [99, 0, 4, 3] {
            stream.yield(WritingLine(state: "working", answers: answers, text: "To \(answers)"))
            stream.yield(WritingLine(more: "!"))
            try await settle()
            XCTAssertEqual(growing, Growing(), "answers \(answers)")
        }
        stream.yield(WritingLine(state: "working", answers: 5, text: "To 5"))
        try await stands("To 5", .working)
    }

    /// The yard's no is an answer: nothing is shown or said, and the yard is not
    /// asked again by itself, as one from before the live text is not. A letter
    /// sent, and the conversation come back to, ask again.
    func testARefusalIsAskedAgainOnlyByALetterOrAVisit() async throws {
        for (asked, refusal) in [ApiError.noDevice, .notLetIn, .refused(code: "stream", message: "no"), .protocol(what: "no")].enumerated() {
            home.writingAnswers = [.failure(refusal)]
            follow()
            try await waitFor("the ask") { home.writingAsked.count == asked + 1 }
            try await settle()
            XCTAssertEqual(growing, Growing(), "\(refusal)")
            XCTAssertNil(model.state.error, "\(refusal)")
            XCTAssertEqual(timers.waiting, [], "\(refusal)")
            try await comeBack()
        }
        follow()
        try await waitFor("the ask") { home.writingAsked.count == 5 }
        let stream = stream()
        model.draft("And the lamps?")
        await model.send()
        try await waitFor("the ask after the letter") { home.writingAsked.count == 6 }
        stream.yield(WritingLine(state: "writing", answers: 5, text: "They"))
        try await stands("They", .writing)
    }

    /// A stream cut, a yard not reached and a session that ended are asked
    /// again after two seconds, and a yard with its streams full when it says.
    /// What was written stands over a cut, until the next first line.
    func testACutStreamIsAskedAgainWithItsWordsStanding() async throws {
        let first = stream()
        home.writingAnswers += [.failure(.away), .failure(.busy(retryAfter: .seconds(7)))]
        let second = stream(), third = stream()
        follow()
        first.yield(WritingLine(state: "writing", answers: 5, text: "They"))
        try await stands("They", .writing)
        first.finish(throwing: ApiError.down(why: "the stream said nothing"))
        for (asked, pause) in [(1, Duration.seconds(2)), (2, .seconds(2)), (3, .seconds(7))] {
            try await waitFor("the pause \(asked)") { timers.waiting == [pause] }
            XCTAssertEqual(home.writingAsked.count, asked)
            XCTAssertEqual(growing.letter?.text, "They")
            timers.fire(pause)
        }
        second.yield(WritingLine(at: 0, state: "ready", answers: 5, text: "They are lit."))
        try await stands("They are lit.", nil)
        second.yield(WritingLine(ended: "the crew member's session ended"))
        second.finish()
        try await waitFor("the words gone") { growing == Growing() }
        try await waitFor("the pause") { timers.waiting == [.seconds(2)] }
        timers.fire(.seconds(2))
        third.yield(WritingLine(at: 0, state: "working", answers: 5, text: ""))
        try await stands("", .working)
    }

    /// A conversation left shows nothing of its stream on the way back before
    /// that is asked again. With the app in the back the following ends and the
    /// words stand, and the next stream's first line sets them right.
    func testLeavingAndComingBack() async throws {
        var stream = stream()
        follow()
        stream.yield(WritingLine(state: "writing", answers: 5, text: "They"))
        try await stands("They", .writing)
        following?.cancel()
        await following?.value
        XCTAssertEqual(growing.letter?.text, "They")
        stream = self.stream()
        follow()
        stream.yield(WritingLine(at: 0, state: "writing", answers: 5, text: "They are"))
        try await stands("They are", .writing)
        XCTAssertEqual(home.writingAsked.count, 2)

        try await comeBack()
        XCTAssertEqual(growing, Growing())
        // Another conversation has none of it, and its stream is its own.
        model.open(yard: "", with: "signalman")
        XCTAssertEqual(growing, Growing())
        await model.followWriting(yard: "", with: "yardmaster")
        XCTAssertEqual(home.writingAsked.count, 2, "the one left is not followed")
    }

    /// The words under it, by the card the stream names and what the yard has of
    /// it. While the yard is away the answer stands with nothing said.
    func testWhatIsSaidOfAWait() async throws {
        let theirs = OpenAsk(bead: "yd-a", ask: 7, question: "Run it?", asker: "yardmaster")
        let others = OpenAsk(bead: "yd-a", ask: 7, question: "Run it?", asker: "signalman")
        let taken = OpenAsk(bead: "yd-a", ask: 7, question: "Run it?", asker: "yardmaster", default: [1], defaultAt: "2026-10-08T12:00:00Z")
        let letters = model.thread.letters
        for (ask, open, operators, says) in [
            (Int64(0), [theirs], true, Doing.asksAtItsChat), (7, [theirs], true, .waitingOnYou), (7, [theirs], false, .waitingOnYou),
            (7, [], true, .asksAtItsChat), (7, [others], true, .asksAtItsChat), (7, [taken], true, .asksAtItsChat),
            (7, [], false, .waitsForOperator), (0, [], false, .asksAtItsChat),
        ] {
            var read = loaded()
            read.asks = OpenQueue(open: open)
            read.settings = Settings(operator: operators ? "jo" : "mac")
            let told = Written(route: ConversationRoute(yard: "", with: "yardmaster"), state: .asking, text: "Hm.", answers: 5, ask: ask)
            let here = try await boardOf(read)
            let board = try XCTUnwrap(here)
            XCTAssertEqual(
                Footplate.growing(told, under: letters, board: board, away: false).letter?.doing, says,
                "ask \(ask), open \(open.map(\.asker)), the operator's \(operators)"
            )
        }
        // A card decided is waited for no longer, whatever the stream still says:
        // by the queue's history, or because it was on show here.
        for (open, history, seen, says) in [
            ([OpenAsk](), [DecidedAsk(bead: "yd-a", ask: 7, asker: "yardmaster")], false, Doing.working),
            ([], [DecidedAsk(bead: "yd-a", ask: 7, asker: "signalman")], false, .asksAtItsChat),
            ([], [], true, .working),
            ([others], [], true, .working),
            ([theirs], [], true, .waitingOnYou),
        ] {
            var read = loaded()
            read.asks = OpenQueue(open: open, decided: history)
            read.settings = Settings(operator: "jo")
            let told = Written(route: ConversationRoute(yard: "", with: "yardmaster"), state: .asking, text: "Hm.", answers: 5, ask: 7)
            let here = try await boardOf(read)
            XCTAssertEqual(
                Footplate.growing(told, under: letters, board: here, away: false, decided: seen).letter?.doing, says,
                "decided \(history.map(\.asker)), seen \(seen), open \(open.map(\.asker))"
            )
        }
        let stream = stream()
        follow()
        stream.yield(WritingLine(state: "asking", ask: 7, answers: 5, text: "Hm."))
        try await stands("Hm.", .waitsForOperator)
        stream.yield(WritingLine(state: "asking"))
        try await stands("Hm.", .asksAtItsChat)
        home.state.status = .down(words: "The yard is away.", short: "away")
        var away = LiveLetter(answers: 5, text: "Hm.", doing: nil)
        away.spell = growing.letter?.spell ?? 0
        XCTAssertEqual(growing.letter, away)
    }

    /// A hundred lines of the stream draw the live letter, and nothing the
    /// letters are drawn from.
    func testLinesOfTheStreamChangeNothingTheThreadReads() async throws {
        let stream = stream()
        follow()
        stream.yield(WritingLine(state: "writing", answers: 5, text: "0"))
        try await stands("0", .writing)
        let redrawn = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking { _ = model.thread } onChange: { redrawn.withLock { $0 = true } }
        for number in 1...100 { stream.yield(WritingLine(more: " \(number)")) }
        try await waitFor("the lines") { growing.letter?.text.hasSuffix(" 100") == true }
        XCTAssertFalse(redrawn.withLock { $0 })

        // While a question stands there too.
        try await ask()
        stream.yield(WritingLine(state: "asking", ask: 41))
        try await waitFor("the question") { growing.letter?.question != nil }
        // The card's own reads are done with before the lines are counted, by a
        // flag of their own: the first watch still stands.
        try await settle()
        let again = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking { _ = model.thread } onChange: { again.withLock { $0 = true } }
        for number in 101...200 { stream.yield(WritingLine(more: " \(number)")) }
        try await waitFor("the lines") { growing.letter?.text.hasSuffix(" 200") == true }
        XCTAssertNotNil(growing.letter?.question)
        XCTAssertFalse(again.withLock { $0 })
    }

    /// The card stands under the words with its question and two buttons, and no
    /// row of its own; one tap sends one pick, off until it is taken, and the
    /// queue is read as after Decide's pick. Once decided its row comes and the
    /// member is at work.
    func testAQuestionIsAnsweredUnderTheWords() async throws {
        let stream = try await waiting()
        try await waitFor("the question") { growing.letter?.question != nil }
        let question = try XCTUnwrap(growing.letter?.question)
        XCTAssertEqual(question, LiveQuestion(
            card: DecisionRoute(yard: "", bead: "yardmaster-journal", ask: 41),
            question: "yardmaster wants to use Bash, which needs a permission: may it?",
            context: ["It is to run: `go test ./...`"], options: ["Allow once", "No"]
        ))
        XCTAssertEqual(growing.letter?.doing, .waitingOnYou)
        XCTAssertEqual(growing.letter?.stop, LiveStop())
        XCTAssertEqual(rows(41), [], "the card has no row while its question stands")

        home.holdNextAnswer = true
        let sent = Task { await model.answerLive(question.card, option: 2, in: route) }
        try await waitFor("the answer on its way") { home.answerCalls == 1 }
        XCTAssertEqual(growing.letter?.question?.sending, true)
        await model.answerLive(question.card, option: 1, in: route)
        XCTAssertEqual(home.answerCalls, 1, "one pick at a time")
        XCTAssertEqual(home.wholeAskReads, 0, "nothing read whole before it is decided")
        home.asksAgain = answered(option: 2, label: "No")
        home.releaseAnswer()
        await sent.value
        XCTAssertEqual(home.answers.map { "\($0.0) \($0.1) \($0.2) '\($0.3)' \($0.4)" }, ["yardmaster-journal 41 2 '' false"])
        XCTAssertEqual([home.answersShown, home.answersPicks.map(\.count)], [[0], [0]])
        try await waitFor("the row of the decided card") { rows(41).first?.became != nil }
        XCTAssertEqual(rows(41).map(\.became), ["answered: No"])
        XCTAssertNil(growing.letter?.question)
        XCTAssertEqual(growing.letter?.doing, .working, "whatever the stream still says")
        stream.yield(WritingLine(state: "working"))
        try await stands("I will run them.", .working)
    }

    /// Decided elsewhere, by Decide or another phone: the question goes and the
    /// row comes.
    func testAQuestionDecidedElsewhereLeavesTheThread() async throws {
        _ = try await waiting()
        try await waitFor("the question") { growing.letter?.question != nil }
        home.openAsksAgain = OpenQueue()
        home.asksAgain = answered(option: 1, label: "Allow once")
        home.event(Event(seq: 11, kind: "noted", actor: "jo", at: "2026-10-08T11:30:00Z", bead: "yardmaster-journal", data: ["ask": .int(41)]))
        try await waitFor("the row of the decided card") { rows(41).first?.became != nil }
        XCTAssertNil(growing.letter?.question)
        XCTAssertEqual(growing.letter?.doing, .working)
        XCTAssertEqual(home.answerCalls, 0)
    }

    /// One read of the card's bead, however long the turn and the history: no
    /// row of an old ask reads any. A conversation come back to does not read it
    /// again.
    func testAQuestionReadsItsBeadOnce() async throws {
        home.pages["yardmaster|0"] = Page(letters: (11...40).map { seq in
            let mine = seq.isMultiple(of: 2)
            return Letter(seq: Int64(seq), from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo", text: "Letter \(seq).")
        }, more: false)
        try await comeBack()
        let history = (1...200).map { DecidedAsk(bead: "yd-h\($0)", ask: Int64(100 + $0), asker: "yardmaster", state: "answered") }
        let stream = try await waiting(decided: history, answering: 40)
        try await waitFor("the question") { growing.letter?.question != nil }
        XCTAssertEqual(model.thread.asks.count, 200, "every old ask has its row, and the question's has none")
        stream.yield(WritingLine(more: " Now."))
        stream.yield(WritingLine(state: "asking", ask: 41))
        try await settle()
        XCTAssertEqual(home.beadAsked, ["yardmaster-journal"])
        try await comeBack()
        let again = self.stream()
        follow()
        again.yield(WritingLine(state: "asking", ask: 41, answers: 40, text: "I will run them."))
        try await waitFor("the question again") { growing.letter?.question != nil }
        XCTAssertEqual(home.beadAsked, ["yardmaster-journal"])
        XCTAssertEqual(home.wholeAskReads, 0, "no read of the whole queue until it is decided")
    }

    /// A card that says more than two buttons can, one that cannot be read, one
    /// no longer open and one of another member stand as they did.
    func testACardTwoButtonsCannotAnswerIsItsRow() async throws {
        let file = BlobRef(hash: String(repeating: "ab", count: 32), kind: "text/plain", bytes: 9, name: "permission.txt")
        _ = try await waiting(permission(files: [file]))
        try await waitFor("the read") { home.beadCompleted == ["yardmaster-journal"] }
        try await settle()
        XCTAssertNil(growing.letter?.question)
        XCTAssertEqual(rows(41).count, 1)

        // Another member's card with that number is no question here.
        try await comeBack()
        var others = permission()
        others.asker = "signalman"
        _ = try await waiting(others)
        try await settle()
        XCTAssertNil(growing.letter?.question)
        XCTAssertEqual(home.beadAsked, ["yardmaster-journal"], "nor is its bead read")

        // A bead that says it is not open, or nothing at all.
        for state in ["answered", "a state this app does not know", ""] {
            try await freshModel()
            var closed = permissionBead()
            closed.asks[0].state = state
            _ = try await waiting(bead: closed)
            try await waitFor("the read") { home.beadCompleted == ["yardmaster-journal"] }
            try await settle()
            XCTAssertNil(growing.letter?.question, "\(state) is not open")
            XCTAssertEqual(rows(41).count, 1, "\(state) keeps its row")
        }

        // A read that failed is made again at the next visit.
        try await freshModel()
        home.beadRefuse = .down(why: "no answer")
        let lost = try await waiting()
        try await settle()
        XCTAssertNil(growing.letter?.question)
        XCTAssertEqual(rows(41).count, 1)
        lost.yield(WritingLine(more: " Still."))
        try await settle()
        let reads = home.beadAsked.count
        home.beadRefuse = nil
        try await comeBack()
        let next = stream()
        follow()
        next.yield(WritingLine(state: "asking", ask: 41, answers: 5, text: "I will run them."))
        try await waitFor("the question") { growing.letter?.question != nil }
        XCTAssertEqual(home.beadAsked.count, reads + 1)
        XCTAssertEqual(rows(41), [])
    }

    /// Only a card whose two options say all that is asked is a question.
    func testOnlyTwoPlainOptionsMakeAQuestion() {
        let card = DecisionRoute(yard: "", bead: "yardmaster-journal", ask: 41)
        let open = permission()
        let read = permissionBead().asks[0]
        XCTAssertEqual(quickQuestion(card, open: open, read: read)?.options, ["Allow once", "No"])
        let file = BlobRef(hash: "ab", kind: "text/plain", bytes: 1, name: "a.txt")
        let changes: [(String, (inout OpenAsk, inout BeadAsk) -> Void)] = [
            ("answered", { $1.state = "answered" }),
            ("a state the app does not know", { $1.state = "later" }),
            ("no state", { $1.state = "" }),
            ("one option", { $1.options = [AskOption(label: "No"), AskOption(label: youDecide)] }),
            ("three options", { $1.options = [AskOption(label: "A"), AskOption(label: "B"), AskOption(label: "C")] }),
            ("You decide not last", { $1.options = [AskOption(label: youDecide), AskOption(label: "A"), AskOption(label: "B")] }),
            ("words needed", { $1.options[0].noteRequired = true }),
            ("words needed in the queue", { q, _ in q.options = [AskOption(label: "A", noteRequired: true), AskOption(label: "B")] }),
            ("an option's file", { $1.options[0].file = file }),
            ("several", { $1.several = true }),
            ("several in the queue", { q, _ in q.several = true }),
            ("a file", { $1.files = [file] }),
            ("a file in the queue", { q, _ in q.files = [file] }),
            ("a weight", { $1.weight = [AskWeight(kind: "as-user", line: "writes")] }),
            ("a weight in the queue", { q, _ in q.weight = [AskWeight(kind: "as-user", line: "writes")] }),
            ("a run", { $1.run = Run(argv: ["ls"], command: "ls") }),
            ("a run in the queue", { q, _ in q.run = Run(argv: ["ls"], command: "ls") }),
            ("a secret", { $1.secret = Secret(source: "slack") }),
            ("a secret in the queue", { q, _ in q.secret = Secret(source: "slack") }),
            ("an identity", { $1.identity = Identity(source: "slack", sender: "U1", channel: "C1") }),
            ("an identity in the queue", { q, _ in q.identity = Identity(source: "slack", sender: "U1", channel: "C1") }),
            ("a depot push", { $1.depotPush = DepotPush(depot: "yard") }),
            ("a depot push in the queue", { q, _ in q.depotPush = DepotPush(depot: "yard") }),
            ("a follow-on", { $1.follows = [Follow(ask: 42, command: "ls")] }),
            ("a follow-on in the queue", { q, _ in q.follows = [Follow(ask: 42, command: "ls")] }),
            ("a code", { $1.showsCode = true }),
            ("a code in the queue", { q, _ in q.showsCode = true }),
        ]
        for (name, change) in changes {
            var queued = open, asked = read
            change(&queued, &asked)
            XCTAssertNil(quickQuestion(card, open: queued, read: asked), name)
        }
    }

    /// The yard's no to a pick or to Stop is said there, in its words; two taps
    /// on Stop send one call, which is off until the state changes. A refusal
    /// that comes after leaving is not said on the next visit.
    func testAPickOrAStopTheYardRefusesIsSaidThere() async throws {
        let stream = try await waiting()
        try await waitFor("the question") { growing.letter?.question != nil }
        let card = try XCTUnwrap(growing.letter?.question?.card)
        home.answerRefuse = .refused(code: "stale", message: "ask 41 of yardmaster-journal was answered by sam")
        await model.answerLive(card, option: 1, in: route)
        XCTAssertEqual(growing.letter?.question?.refusal, "Not answered: ask 41 of yardmaster-journal was answered by sam")
        XCTAssertEqual(growing.letter?.question?.sending, false)
        XCTAssertEqual(home.wholeAskReads, 0)

        home.interruptRefuse = .refused(code: "error", message: "yardmaster was sent no interrupt: its agent is not working")
        await stop()
        XCTAssertEqual(growing.letter?.stop, LiveStop(
            refusal: "Not stopped: yardmaster was sent no interrupt: its agent is not working"
        ))
        home.interruptRefuse = nil
        home.holdNextInterrupt = true
        let stopping = Task { await stop() }
        try await waitFor("the stop on its way") { home.interrupted.count == 2 }
        XCTAssertEqual(growing.letter?.stop, LiveStop(off: true))
        await stop()
        XCTAssertEqual(home.interrupted, ["yardmaster", "yardmaster"], "one call while it is off")
        home.releaseInterrupt()
        await stopping.value
        XCTAssertEqual(growing.letter?.stop, LiveStop(off: true), "off until the state changes")
        stream.yield(WritingLine(more: " Stopping."))
        try await stands("I will run them. Stopping.", .waitingOnYou)
        XCTAssertEqual(growing.letter?.stop, LiveStop(off: true))
        let askingSpell = try XCTUnwrap(growing.letter).spell
        stream.yield(WritingLine(state: "working"))
        try await waitFor("the Stop again") { growing.letter?.stop == LiveStop() }
        await model.stopTurn(in: route, spell: askingSpell)
        XCTAssertEqual(home.interrupted.count, 2, "a stale button cannot stop the next state")
        // Ready, there is no turn to stop.
        stream.yield(WritingLine(state: "ready"))
        try await waitFor("no Stop") { growing.letter != nil && growing.letter?.stop == nil }

        // Refusals that come after leaving belong to that visit alone.
        stream.yield(WritingLine(state: "asking", ask: 41))
        try await waitFor("the question") { growing.letter?.question != nil }
        home.holdNextAnswer = true
        home.holdNextInterrupt = true
        home.interruptRefuse = .refused(code: "error", message: "yardmaster was sent no interrupt: its agent is not working")
        let picked = Task { await model.answerLive(card, option: 1, in: route) }
        let late = Task { await stop() }
        try await waitFor("both on their way") { home.answerCalls == 2 && home.interrupted.count == 3 }
        try await comeBack()
        home.releaseAnswer()
        home.releaseInterrupt()
        await picked.value
        await late.value
        let next = self.stream()
        follow()
        next.yield(WritingLine(state: "asking", ask: 41, answers: 5, text: "I will run them."))
        try await waitFor("the question") { growing.letter?.question != nil }
        XCTAssertNil(growing.letter?.question?.refusal, "the old refusal is not said again")
        XCTAssertEqual(growing.letter?.question?.sending, false, "and the next visit may try again")
        XCTAssertEqual(growing.letter?.stop, LiveStop())
    }

    /// A yard from before the card's number and the call shows what it did: no
    /// question, the row, and no Stop once the call was refused.
    func testAYardWithNoCardNumberAndNoStopShowsTodaysConversation() async throws {
        let stream = try await waiting()
        stream.yield(WritingLine(state: "asking"))
        try await stands("I will run them.", .asksAtItsChat)
        XCTAssertNil(growing.letter?.question)
        XCTAssertEqual(rows(41).count, 1)
        home.interruptRefuse = .refused(code: "error", message: "no such method InterruptSession")
        await stop()
        XCTAssertNil(growing.letter?.stop, "no Stop from then on")
        XCTAssertNil(model.state.error, "and no word of it")
        stream.yield(WritingLine(state: "working"))
        try await stands("I will run them.", .working)
        XCTAssertNil(growing.letter?.stop)
        try await comeBack()
        let again = self.stream()
        follow()
        again.yield(WritingLine(state: "writing", answers: 5, text: "Again."))
        try await stands("Again.", .writing)
        XCTAssertNil(growing.letter?.stop)
        await stop()
        XCTAssertEqual(home.interrupted.count, 1)
    }

    /// Stop is the operator's, and none stands while the yard is away. The
    /// question stays then, and a tap is refused in words.
    func testStopIsTheOperatorsAndNoneStandsWhileTheYardIsAway() async throws {
        _ = try await waiting(operator: "mac")
        try await waitFor("the question") { growing.letter?.question != nil }
        XCTAssertNil(growing.letter?.stop)
        await stop()
        XCTAssertEqual(home.interrupted, [])

        try await freshModel()
        _ = try await waiting()
        try await waitFor("the question") { growing.letter?.question != nil }
        let card = try XCTUnwrap(growing.letter?.question?.card)
        home.state.status = .down(words: "The yard is away.", short: "away")
        XCTAssertNil(growing.letter?.doing)
        XCTAssertNil(growing.letter?.stop)
        XCTAssertNotNil(growing.letter?.question, "the question stays")
        home.answerRefuse = .away
        await model.answerLive(card, option: 1, in: route)
        XCTAssertEqual(growing.letter?.question?.refusal, "Not answered: \(words(.away))")
        await stop()
        XCTAssertEqual(home.interrupted, [], "a yard away takes no Stop call")
    }

    /// A button that outlives the conversation it was drawn in cannot answer
    /// that member's card or stop the member now shown.
    func testActionsFromAReplacedConversationAreIgnored() async throws {
        _ = try await waiting()
        try await waitFor("the question") { growing.letter?.question != nil }
        let card = try XCTUnwrap(growing.letter?.question?.card)
        let spell = try XCTUnwrap(growing.letter).spell
        following?.cancel()
        await following?.value
        model.open(yard: "", with: "signalman", standing: ConversationRoute(yard: "", with: "signalman"))

        await model.answerLive(card, option: 1, in: route)
        await model.stopTurn(in: route, spell: spell)

        XCTAssertEqual(home.answerCalls, 0)
        XCTAssertEqual(home.interrupted, [])
    }

    /// A tap within half a second of the buttons coming up, or of their moving,
    /// sends nothing.
    func testATapWithinHalfASecondOfTheButtonsSendsNothing() {
        var now = ContinuousClock.now
        let gate = StillGate(now: { now })
        let card = DecisionRoute(yard: "", bead: "yardmaster-journal", ask: 41)
        var sent = 0
        func tap() { gate.tap { sent += 1 } }
        tap()
        XCTAssertEqual(sent, 0, "nothing has stood yet")
        gate.stands(for: card, at: CGRect(x: 16, y: 600, width: 370, height: 56))
        tap()
        now += .milliseconds(499)
        tap()
        XCTAssertEqual(sent, 0)
        now += .milliseconds(1)
        tap()
        XCTAssertEqual(sent, 1)
        // Moved: the words over them grew.
        gate.stands(for: card, at: CGRect(x: 16, y: 620, width: 370, height: 56))
        tap()
        now += .milliseconds(499)
        tap()
        XCTAssertEqual(sent, 1)
        // The same place again is no move.
        now += .milliseconds(1)
        gate.stands(for: card, at: CGRect(x: 16, y: 620, width: 370, height: 56))
        tap()
        XCTAssertEqual(sent, 2)
        let next = DecisionRoute(yard: "", bead: "yardmaster-journal", ask: 42)
        gate.stands(for: next, at: CGRect(x: 16, y: 620, width: 370, height: 56))
        tap()
        XCTAssertEqual(sent, 2, "a different card at the same place starts its own hold")
        now += .milliseconds(500)
        tap()
        XCTAssertEqual(sent, 3)
        gate.reset()
        gate.stands(for: next, at: CGRect(x: 16, y: 620, width: 370, height: 56))
        tap()
        XCTAssertEqual(sent, 3, "a card that went away must stand again")
    }

    /// Over the client and the fake yard, plain and in the channel: the card is
    /// answered under the words and is gone from Decide, or answered in Decide and
    /// gone from the thread, and the turn is stopped. The card is the canned ask
    /// 3: two options beside "You decide".
    func testACardIsAnsweredThereOrInDecidePlainAndInTheChannel() async throws {
        for (sealed, inDecide) in [(false, false), (false, true), (true, false), (true, true)] {
            let fake = FakeYard()
            let client: YardClient
            if sealed {
                let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
                records.keepSession(account: fake.email, session: fake.session())
                let code = PairingCode(code: "K7QM-2XPD", yard: "", channel: fake.channelPublic(yardName: ""))
                let yard = try await Pairer(edge: try fake.edge(), records: records).pair(code: code)
                client = try fake.edge().yard(device: yard.token, session: records.kept.account!.session, name: yard.name, channel: yard.channel)
            } else {
                client = try fake.edge().yard(device: fake.token(yardName: ""), session: fake.session())
            }
            let what = "sealed \(sealed), in Decide \(inDecide)"
            // The follower's own stream of events, which stays open.
            fake.stream(lines: [], hang: true)
            let yards = Yards(clock: TestClock(), foreground: true)
            let follower = yards.follow(client)
            let mail = Mailroom()
            mail.setFollowers(["": follower])
            let conversation = ConversationModel(mailroom: mail, wait: { try await Task.sleep(for: $0) })
            defer {
                conversation.leave()
                follower.close()
                yards.close()
                fake.closeStreams()
            }
            _ = try await follower.waitFor("up") { $0.status == .up }
            // Once the follower's own stream is open, the next is the member's.
            try await waitForOpenStreams(fake, 1)
            fake.stream(lines: [
                #"{"at":0,"state":"writing","answers":36,"text":"I will move them."}"#, #"{"at":90,"state":"asking","tool":"Bash","ask":3}"#,
            ], hang: true)
            conversation.open(yard: "", with: "yardmaster")
            try await waitFor("the page") { conversation.thread.letters.contains { $0.seq == 36 } }
            let following = Task { await conversation.followWriting(yard: "", with: "yardmaster") }
            defer { following.cancel() }
            var live: LiveLetter? { conversation.growing(under: conversation.thread.letters).letter }
            try await waitFor("the question, \(what)") { live?.question != nil }
            let question = try XCTUnwrap(live?.question)
            XCTAssertEqual(question.card, DecisionRoute(yard: "", bead: "yd-links", ask: 3), what)
            XCTAssertEqual(question.options, ["Move them now", "After Friday"], what)
            XCTAssertEqual(question.context, ["The links file declares the new source; 64 links still point at the old one."], what)
            XCTAssertEqual(live?.doing, .waitingOnYou, what)
            var shown: [AskPreview] {
                (conversation.thread.letters.flatMap(\.asks) + conversation.thread.put.map(\.ask)).filter { $0.ask == 3 }
            }
            XCTAssertEqual(shown, [], what)
            let decided = #"{"result": {"open": [], "decided": [{"bead": "yd-links", "bead_title": "Move the links", "ask": 3, "question": "Move this yard's links to the declared source now?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "state": "answered", "option": 2, "option_label": "After Friday", "by": "jo"}]}}"#
            fake.nextFor(yard: "", path: "/user/call/UserAsks", .json(200, decided))
            if inDecide {
                await mail.fetchWhole("")
            } else {
                await conversation.answerLive(question.card, option: 2, in: ConversationRoute(yard: "", with: "yardmaster"))
            }
            try await waitFor("the row of the decided card, \(what)") { shown.first?.became != nil }
            XCTAssertEqual(shown.map(\.became), ["answered: After Friday"], what)
            XCTAssertNil(live?.question, what)
            XCTAssertEqual(live?.doing, .working, what)
            XCTAssertFalse(mail.boards[""]?.open.contains { $0.ask == 3 } ?? true, what)

            // Stop, by the same road, on a yard that has the call and on one
            // from before it, which says it has no such method.
            XCTAssertEqual(live?.stop, LiveStop(), what)
            if inDecide {
                let route = ConversationRoute(yard: "", with: "yardmaster")
                let spell = conversation.growing(under: conversation.thread.letters).letter?.spell ?? 0
                await conversation.stopTurn(in: route, spell: spell)
                XCTAssertNil(live?.stop, what)
                XCTAssertNotNil(live, what)
            } else {
                fake.nextFor(yard: "", path: "/user/call/InterruptSession", .json(200, #"{"result": {"sent": true}}"#))
                let route = ConversationRoute(yard: "", with: "yardmaster")
                let spell = conversation.growing(under: conversation.thread.letters).letter?.spell ?? 0
                await conversation.stopTurn(in: route, spell: spell)
                XCTAssertEqual(live?.stop, LiveStop(off: true), what)
                if !sealed {
                    let asked = fake.allRequests.filter { $0.path == "/user/call/InterruptSession" }
                    XCTAssertEqual(asked.map { $0.bodyObject()["session"] as? String }, ["yardmaster"], what)
                }
            }
        }
    }

    /// The same over the client and the fake yard, plain and in the channel: a
    /// yard without the route, a stream that is cut, and the next one's words.
    func testItIsFollowedPlainAndInTheChannel() async throws {
        for sealed in [false, true] {
            let fake = FakeYard()
            let client: YardClient
            if sealed {
                let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
                records.keepSession(account: fake.email, session: fake.session())
                let code = PairingCode(code: "K7QM-2XPD", yard: "", channel: fake.channelPublic(yardName: ""))
                let yard = try await Pairer(edge: try fake.edge(), records: records).pair(code: code)
                client = try fake.edge().yard(device: yard.token, session: records.kept.account!.session, name: yard.name, channel: yard.channel)
            } else {
                client = try fake.edge().yard(device: fake.token(yardName: ""), session: fake.session())
                fake.next("/user/screen", .noDevice())
            }
            home.writes = { try await client.writing(member: $0) }
            if !sealed {
                follow()
                try await waitFor("the refusal") { fake.allRequests.contains { $0.path.hasPrefix("/user/screen") } }
                try await settle()
                XCTAssertEqual(growing, Growing())
                XCTAssertEqual(timers.waiting, [])
                try await comeBack()
            }
            fake.stream(lines: [#"{"at":0,"state":"writing","answers":5,"text":"They"}"#, #"{"at":90,"more":" are"}"#])
            fake.stream(lines: [#"{"at":0,"state":"working","tool":"Bash","answers":5,"text":"They are lit."}"#], hang: true)
            follow()
            try await waitFor("the cut") { timers.waiting == [.seconds(2)] }
            var expected = LiveLetter(answers: 5, text: "They are", doing: .writing)
            expected.spell = growing.letter?.spell ?? 0
            XCTAssertEqual(growing.letter, expected, "sealed: \(sealed)")
            timers.fire(.seconds(2))
            try await stands("They are lit.", .working)
            XCTAssertEqual(fake.openStreamCount, 1)
            try await comeBack()
            try await waitForOpenStreams(fake, 0)
        }
    }

    // MARK: - Helpers

    private var growing: Growing { model.growing(under: model.thread.letters) }
    private var route: ConversationRoute { ConversationRoute(yard: "", with: "yardmaster") }

    private func stop() async {
        guard let letter = growing.letter else { return }
        await model.stopTurn(in: route, spell: letter.spell)
    }

    private func stands(_ text: String, _ doing: Doing?, line: UInt = #line) async throws {
        try await waitFor("\"\(text)\", \(doing?.rawValue ?? "nothing said"), at line \(line)") {
            guard let letter = growing.letter else { return false }
            return [5, 12].contains(letter.answers) && letter.text == text && letter.doing == doing
        }
    }

    /// The next stream the yard answers, by its sending end.
    private func stream() -> AsyncThrowingStream<WritingLine, Error>.Continuation {
        let (lines, sender) = AsyncThrowingStream<WritingLine, Error>.makeStream()
        home.writingAnswers.append(.success(lines))
        return sender
    }

    private func follow() {
        following = Task { [model] in await model?.followWriting(yard: "", with: "yardmaster") }
    }

    private func open() async throws {
        model.open(yard: "", with: "yardmaster")
        try await waitFor("the page") { model.thread.letters.count >= 3 && !model.reading }
    }

    /// The conversation is left, as its screen leaves it, and opened again.
    private func comeBack() async throws {
        following?.cancel()
        model.leave()
        await following?.value
        try await open()
    }

    private func letter(_ seq: Int64, mine: Bool = false, answering: Int64 = 0) {
        home.event(Event(seq: seq, kind: "mail", actor: mine ? "jo" : "yardmaster", at: "2026-10-08T11:00:00Z", bead: "", data: [
            "to": .string(mine ? "yardmaster" : "jo"), "to_user": .bool(!mine), "text": .string("They are lit."), "answered": .int(answering),
        ]))
    }

    /// Lets the lines already sent be read.
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(50))
    }

    /// The permission the yardmaster asked on their journal, as the queue has
    /// it.
    private func permission(ask: Int64 = 41, files: [BlobRef] = []) -> OpenAsk {
        OpenAsk(
            bead: "yardmaster-journal", beadTitle: "Journal of yardmaster", ask: ask,
            question: "yardmaster wants to use Bash, which needs a permission: may it?", asker: "yardmaster",
            since: "2026-10-08T11:20:00Z", files: files
        )
    }

    /// The same card as its bead has it, with yardr's "You decide".
    private func permissionBead(_ card: OpenAsk? = nil) -> Bead {
        let card = card ?? permission()
        return Bead(id: card.bead, title: card.beadTitle, asks: [BeadAsk(
            ask: card.ask, to: "jo", asker: card.asker, since: card.since, question: card.question,
            context: ["It is to run: `go test ./...`", "\"You decide\" counts as No."],
            options: [AskOption(label: "Allow once"), AskOption(label: "No"), AskOption(label: youDecide, consequence: "leave it to yardmaster")],
            state: "open", files: card.files
        )])
    }

    private func answered(option: Int64, label: String) -> Asks {
        Asks(decided: [DecidedAsk(
            bead: "yardmaster-journal", ask: 41, question: permission().question, asker: "yardmaster",
            since: "2026-10-08T11:20:00Z", state: "answered", option: option, optionLabel: label, by: "jo"
        )])
    }

    /// The yard as the operator's phone sees it with `card` waiting.
    private func ask(
        _ card: OpenAsk? = nil, bead: Bead? = nil, decided: [DecidedAsk] = [], operator name: String = "jo"
    ) async throws {
        let card = card ?? permission()
        var read = loaded()
        read.settings = Settings(operator: name)
        read.asks = OpenQueue(open: [card], decided: decided)
        home.beads[card.bead] = bead ?? permissionBead(card)
        home.up(read)
        try await waitFor("the card") { mailroom.boards[""]?.open == [card] }
    }

    /// `ask`, and the person's letter `answering` being answered, which waits for
    /// `card`.
    private func waiting(
        _ card: OpenAsk? = nil, bead: Bead? = nil, decided: [DecidedAsk] = [], operator name: String = "jo", answering: Int64 = 5
    ) async throws -> AsyncThrowingStream<WritingLine, Error>.Continuation {
        try await ask(card, bead: bead, decided: decided, operator: name)
        let stream = stream()
        follow()
        stream.yield(WritingLine(state: "writing", answers: answering, text: "I will run them."))
        stream.yield(WritingLine(state: "asking", ask: (card ?? permission()).ask))
        try await waitFor("the wait") { growing.letter?.text == "I will run them." && growing.letter?.doing != .writing }
        return stream
    }

    /// A conversation anew, with nothing read of any card.
    private func freshModel() async throws {
        following?.cancel()
        model.leave()
        await following?.value
        home.beadAsked = []
        home.beadCompleted = []
        home.writingAnswers = []
        let timers = self.timers!
        model = ConversationModel(mailroom: mailroom, wait: { try await timers.wait($0) })
        try await open()
    }

    /// The rows of the ask `ask` in the thread, under a letter or by itself.
    private func rows(_ ask: Int64) -> [AskPreview] {
        let state = model.thread
        return (state.letters.flatMap(\.asks) + state.put.map(\.ask)).filter { $0.ask == ask }
    }

    private func boardOf(_ read: Loaded) async throws -> Board? {
        let yard = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": yard])
        yard.up(read)
        try await waitFor("a board") { mailroom.boards[""] != nil }
        return mailroom.boards[""]
    }

    private func loaded() -> Loaded {
        Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"), head: 10, settings: Settings(operator: "mac"), user: User(name: "jo"),
            crew: ["yardmaster", "signalman"].map { CrewMember(name: $0, enabled: true, state: "running", status: "working") },
            users: [], inbox: Inbox(), notifications: Notifications(), asks: OpenQueue()
        )
    }
}
