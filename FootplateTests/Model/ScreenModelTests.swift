@testable import Footplate
import Foundation
import XCTest

// The open Screen: what its head says and what it asks the yard for, by what
// the yard answers (footplate's `window/screen.rs` holds its own to the same).

@MainActor
final class ScreenModelTests: XCTestCase {
    private let yard = FakeFollowed()
    private let clock = TestClock()
    private var now = ContinuousClock.now
    private var model: ScreenModel!

    override func setUp() async throws {
        yard.up(Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"), head: 1, settings: Settings(operator: "jo"),
            user: User(name: "jo"), crew: [CrewMember(name: "yardmaster", enabled: true, state: "running", status: "working")],
            users: [], inbox: Inbox(), notifications: Notifications(), asks: OpenQueue()
        ))
        model = ScreenModel(followers: { [yard] in ["": yard] }, clock: clock, now: { [unowned self] in now })
    }

    override func tearDown() async throws {
        model.close()
    }

    /// The sending end of a stream answered to the next ask; `gone` says that
    /// its reader let go of it, which it cannot while the stream is held here.
    private final class Pane: @unchecked Sendable {
        private let sender: AsyncThrowingStream<ScreenLine, Error>.Continuation
        private let lock = NSLock()
        private var ended = false
        var gone: Bool { lock.withLock { ended } }

        init(_ sender: AsyncThrowingStream<ScreenLine, Error>.Continuation) {
            self.sender = sender
            sender.onTermination = { [weak self] _ in self?.lock.withLock { self?.ended = true } }
        }

        func full(_ text: String, at: Int64 = 0) {
            sender.yield(ScreenLine(at: at, frame: Data("\u{1B}[?25l\u{1B}[1;1H\(text)".utf8), full: true, cols: 400, rows: 120))
        }

        func frame(_ text: String, at: Int64) { sender.yield(ScreenLine(at: at, frame: Data(text.utf8))) }
        func end(_ why: String) { sender.yield(ScreenLine(ended: why)); sender.finish() }
        func cut(_ error: ApiError? = nil) { sender.finish(throwing: error) }
    }

    private func pane() -> Pane {
        let (lines, sender) = AsyncThrowingStream<ScreenLine, Error>.makeStream()
        yard.screenAnswers.append(.success(lines))
        return Pane(sender)
    }

    private func wait(_ what: String, _ match: @MainActor () -> Bool, line: UInt = #line) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !match() {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what); \(model.standing), \(model.shown)", line: line)
                throw TestTimeout(what: what)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private var text: [String]? {
        if case .here(let screen) = model.shown { return screen.plain }
        return nil
    }

    /// Lets the two seconds before the next ask pass.
    private func passTwoSeconds() async throws {
        let pending = try await waitPending(clock)
        XCTAssertEqual(pending, [.seconds(2)])
        clock.advance(.seconds(2))
    }

    func testAFollowedPaneIsLiveAndChangesAsItsFramesCome() async throws {
        let first = pane()
        model.open(yard: "", session: "yardmaster")
        XCTAssertEqual(model.shown, .asked)
        XCTAssertNil(model.standing.words)
        first.full("one")
        try await wait("the first frame") { text == ["one"] }
        XCTAssertEqual(model.standing.words, "Watching live. Keys go nowhere")
        first.frame("\u{1B}[1;4H two", at: 400)
        try await wait("the change") { text == ["one two"] }
        // The beat changes nothing.
        first.frame("", at: 5000)
        XCTAssertEqual(yard.screenAsked, ["yardmaster"])
        XCTAssertEqual(yard.screenReads, [])
        // Shutting the view closes the stream.
        model.close()
        try await wait("the stream closed") { first.gone }
        XCTAssertNil(model.route)
    }

    /// On any answer but 200 the pane is read every two seconds: a yard from
    /// before the route among them.
    func testWithNoStreamThePaneIsReadEveryTwoSeconds() async throws {
        for refusal in [
            ApiError.noDevice, .notLetIn, .refused(code: "stream", message: "no pane to watch"),
            .busy(retryAfter: .seconds(30)), .down(why: "no answer in time"), .away,
        ] {
            yard.screenAnswers = [.failure(refusal)]
            yard.screenTexts = [.success("one"), .success("\u{1B}[1mtwo")]
            yard.screenReads = []
            model.open(yard: "", session: "builder-1")
            try await wait("the read") { text == ["one"] }
            XCTAssertEqual(model.standing.words, "Read every 2 s", "\(refusal)")
            try await passTwoSeconds()
            try await wait("the next read") { text == ["two"] }
            XCTAssertEqual(yard.screenReads, ["builder-1", "builder-1"])
            _ = try await waitPending(clock)
            model.close()
            try await wait("no wait left") { clock.pending().isEmpty }
        }
        XCTAssertEqual(yard.screenAsked.count, 6, "the stream is not asked for again")
    }

    func testAReadThatFailsKeepsTheScreenAndSaysWhy() async throws {
        yard.screenTexts = [.success("one"), .failure(.slow), .success("two"), .failure(.refused(code: "error", message: "no such session"))]
        model.open(yard: "", session: "builder-1")
        try await wait("the read") { text == ["one"] }
        try await passTwoSeconds()
        try await wait("not updating") { model.standing.words == "Not updating" }
        XCTAssertNotNil(model.standing.why)
        XCTAssertEqual(text, ["one"])
        try await passTwoSeconds()
        try await wait("the next") { text == ["two"] }
        XCTAssertEqual(model.standing, .read)
        // The yard's own no is not asked again.
        try await passTwoSeconds()
        try await wait("the refusal") { model.standing == .notUpdating("no such session") }
        XCTAssertEqual(text, ["two"])
        try await settle(50)
        XCTAssertEqual(clock.pending(), [])
        // Refresh asks from the start, for the stream first.
        let again = pane()
        model.refresh()
        XCTAssertEqual(model.shown, .asked)
        again.full("three")
        try await wait("live") { model.standing == .live }
        // Where nothing was ever read, the reason stands in its place.
        yard.screenTexts = [.failure(.refused(code: "error", message: "no such session"))]
        model.open(yard: "", session: "builder-2")
        try await wait("the reason") { model.shown == .not("The screen could not be read: no such session") }
        XCTAssertNil(model.standing.words)
    }

    /// A stream that was followed and cut is asked for again under Not
    /// updating, for as long as the yard is not reached; its refusal then
    /// starts the reading.
    func testACutStreamIsAskedForAgain() async throws {
        let first = pane()
        model.open(yard: "", session: "builder-1")
        first.full("one")
        try await wait("live") { model.standing == .live }
        first.cut()
        try await wait("not updating") { model.standing.words == "Not updating" }
        XCTAssertEqual(text, ["one"], "what was shown stays")
        yard.screenAnswers = [.failure(.away)]
        try await passTwoSeconds()
        try await wait("the second ask") { yard.screenAsked.count == 2 }
        _ = try await waitPending(clock)
        XCTAssertEqual(model.standing.words, "Not updating")
        XCTAssertEqual(yard.screenReads, [])
        let second = pane()
        clock.advance(.seconds(2))
        second.full("two")
        try await wait("live again") { text == ["two"] && model.standing == .live }
        // One that went silent says so.
        second.cut(.down(why: "the stream said nothing for 15.0 seconds"))
        try await wait("silent") { model.standing.why?.contains("said nothing") == true }
        yard.screenAnswers = [.failure(.refused(code: "stream", message: "no pane"))]
        yard.screenTexts = [.success("three")]
        try await passTwoSeconds()
        try await wait("read") { model.standing == .read && text == ["three"] }
    }

    /// A crew member's session that ended starts again under its name: the
    /// last screen stays, under Ended, until the stream answers, and a refusal
    /// meanwhile starts no reading. A builder's is over.
    func testACrewMembersScreenComesBackAfterARestart() async throws {
        let first = pane()
        model.open(yard: "", session: "yardmaster")
        first.full("one")
        try await wait("live") { model.standing == .live }
        first.end("the pane closed")
        try await wait("ended") { model.standing == .ended("the pane closed") }
        XCTAssertEqual(model.standing.words, "Ended")
        for ask in 2...3 {
            yard.screenAnswers = [.failure(.refused(code: "stream", message: "no live session"))]
            try await passTwoSeconds()
            try await wait("ask \(ask)") { yard.screenAsked.count == ask }
            _ = try await waitPending(clock)
            XCTAssertEqual(model.standing, .ended("the pane closed"))
            XCTAssertEqual(text, ["one"])
        }
        XCTAssertEqual(yard.screenReads, [])
        let second = pane()
        clock.advance(.seconds(2))
        second.full("new")
        try await wait("live again") { model.standing == .live && text == ["new"] }

        let builder = pane()
        model.open(yard: "", session: "builder-1")
        builder.full("done")
        try await wait("live") { text == ["done"] }
        builder.end("the session ended")
        try await wait("ended") { model.standing.words == "Ended" }
        try await settle(50)
        XCTAssertEqual(clock.pending(), [], "nothing is asked again")
        XCTAssertEqual(text, ["done"])
    }

    /// The app's leaving the front closes the stream, and its return opens
    /// another, which begins with the whole screen.
    func testTheBackClosesTheStreamAndTheReturnOpensAnother() async throws {
        let first = pane()
        model.open(yard: "", session: "builder-1")
        first.full("one")
        try await wait("live") { model.standing == .live }
        model.wentToBack()
        try await wait("the stream closed") { first.gone }
        XCTAssertEqual(model.standing.words, "Not updating")
        try await settle(50)
        XCTAssertEqual(yard.screenAsked.count, 1)
        XCTAssertEqual(clock.pending(), [])
        let second = pane()
        model.cameToFront()
        second.full("two")
        try await wait("live again") { model.standing == .live && text == ["two"] }
        // Coming to the front once more opens nothing beside it.
        model.cameToFront()
        try await settle(50)
        XCTAssertEqual(yard.screenAsked.count, 2)
        // One that had ended stays ended.
        second.end("the pane closed")
        try await wait("ended") { model.standing.words == "Ended" }
        model.wentToBack()
        model.cameToFront()
        try await settle(50)
        XCTAssertEqual(model.standing.words, "Ended")
        XCTAssertEqual(yard.screenAsked.count, 2)
    }

    /// A line that comes more than two seconds later than its stream's best
    /// has another stream opened at once, and the head goes on saying live.
    func testAStreamThatFallsBehindIsLetGoForAnother() async throws {
        let first = pane()
        model.open(yard: "", session: "builder-1")
        first.full("one")
        try await wait("live") { text == ["one"] }
        now += .milliseconds(5101)
        let second = pane()
        first.frame("\u{1B}[1;1Hold", at: 3000)
        try await wait("the second stream") { yard.screenAsked.count == 2 && first.gone }
        XCTAssertEqual(model.standing, .live)
        XCTAssertEqual(text, ["one"], "the late line is not drawn")
        second.full("two")
        try await wait("the new screen") { text == ["two"] }
        XCTAssertEqual(clock.pending(), [], "no wait between them")

        var pace = ScreenPace()
        for (at, came, behind) in [
            (0, 300, false), (1000, 1300, false), (2000, 2100, false), (3000, 5100, false), (3000, 5101, true), (9000, 9200, false),
        ] {
            XCTAssertEqual(pace.isBehind(at: .milliseconds(at), came: .milliseconds(came)), behind, "\(at), \(came)")
        }
    }
}
