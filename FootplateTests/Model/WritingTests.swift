@testable import Footplate
import Foundation
import os
import XCTest

// The answer that grows at the foot of a conversation (footplate-ios-fqqy), by
// what the yard streams and which letters there are: what stands in the thread,
// what is said under it and when the stream is asked for again. Android's
// WritingFollower and `growing` are held to the same.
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
        let stream = stream()
        follow()
        stream.yield(WritingLine(state: "asking", ask: 7, answers: 5, text: "Hm."))
        try await stands("Hm.", .waitsForOperator)
        stream.yield(WritingLine(state: "asking"))
        try await stands("Hm.", .asksAtItsChat)
        home.state.status = .down(words: "The yard is away.", short: "away")
        XCTAssertEqual(growing.letter, LiveLetter(answers: 5, text: "Hm.", doing: nil))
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
            XCTAssertEqual(growing.letter, LiveLetter(answers: 5, text: "They are", doing: .writing), "sealed: \(sealed)")
            timers.fire(.seconds(2))
            try await stands("They are lit.", .working)
            XCTAssertEqual(fake.openStreamCount, 1)
            try await comeBack()
            try await waitForOpenStreams(fake, 0)
        }
    }

    // MARK: - Helpers

    private var growing: Growing { model.growing(under: model.thread.letters) }

    private func stands(_ text: String, _ doing: Doing?, line: UInt = #line) async throws {
        try await waitFor("\"\(text)\", \(doing?.rawValue ?? "nothing said"), at line \(line)") {
            growing.letter == LiveLetter(answers: 5, text: text, doing: doing)
                || growing.letter == LiveLetter(answers: 12, text: text, doing: doing)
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
