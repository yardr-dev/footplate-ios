@testable import Footplate
import XCTest

// The demo yard's transport (Try a demo) through the app's own client, as
// the follower uses it: a load, the calls a screen makes, the stream with
// its events and heartbeat, and what a yard does not answer. No socket is
// opened anywhere here: the transport is the seam, and the test reads what
// reached it.
final class DemoTransportTests: XCTestCase {
    private func client(_ transport: DemoTransport) throws -> YardClient {
        try Edge(origin: DemoTransport.origin, transport: transport).yardDirect(device: "demo")
    }

    private func request(_ path: String, method: String = "GET") -> URLRequest {
        var request = URLRequest(url: URL(string: DemoTransport.origin + path)!)
        request.httpMethod = method
        return request
    }

    /// Runs `read`, and fails the test where it has not finished in
    /// `timeout`: a stream that tells nothing is waited on for ever else.
    private func within(
        _ what: String, _ timeout: Duration = .seconds(10), _ read: @escaping @Sendable () async throws -> Void
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await read() }
            group.addTask {
                try await Task.sleep(for: timeout)
                XCTFail("timed out waiting for \(what)")
                throw TestTimeout(what: what)
            }
            _ = try await group.next()
            group.cancelAll()
        }
    }

    func testTheClientLoadsTheDemoYardAndAsksNothingElse() async throws {
        let transport = DemoTransport()
        let loaded = try await client(transport).load()
        XCTAssertEqual(loaded.me, Me(user: "guest", saidBy: "phone", yard: "demo", yardmaster: "yardmaster"))
        XCTAssertEqual(loaded.head, 295)
        XCTAssertEqual(loaded.settings.operator, "guest")
        XCTAssertEqual(loaded.user, User(name: "guest", cursor: 293, notificationCursor: 2))
        XCTAssertEqual(loaded.crew.map(\.name), ["yardmaster", "signalman", "shunter"])
        XCTAssertEqual(loaded.inbox.unread, 2)
        XCTAssertEqual(loaded.notifications.unread, 1)
        XCTAssertEqual(loaded.asks.open.map(\.bead), ["yd-4k2m"])
        XCTAssertNil(loaded.asks.decided, "the demo yard answers UserOpenAsks, so the load reads no history")
        // A load is /user/me and the calls of design 3.3, to a yard.
        let asked = transport.requests
        XCTAssertEqual(asked.first, "GET /user/me")
        XCTAssertTrue(asked.dropFirst().allSatisfy { $0.hasPrefix("POST /user/call/") }, "\(asked)")
        XCTAssertEqual(asked.count, 10)
        XCTAssertEqual(asked.last, "POST /user/call/UserOpenAsks")
    }

    func testTheCallsAScreenMakesAreAnswered() async throws {
        let client = try client(DemoTransport())
        let page = try await client.conversation(a: "guest", b: "yardmaster", limit: 30)
        XCTAssertEqual(page.letters.map(\.seq), Array(265...292) + [294, 295])
        XCTAssertTrue(page.more)
        let older = try await client.conversation(a: "guest", b: "yardmaster", limit: 1, before: 295)
        XCTAssertEqual(older.letters.map(\.seq), [294])
        XCTAssertTrue(older.more)
        let bead = try await client.bead("yd-4k2m")
        XCTAssertEqual(bead.title, "Cache the departures board")
        XCTAssertEqual(bead.asks.first?.options.count, 3)
        let flows = try await client.flows()
        XCTAssertEqual(flows.depots.map(\.name), ["timetable"])
        XCTAssertEqual(flows.travelling, 2)
        let line = try await client.line(depot: "timetable")
        XCTAssertEqual(line.flows.count, 2)
        XCTAssertEqual(line.crew.map(\.name), ["yardmaster", "signalman"])
        let none = try await client.line(depot: "nope")
        XCTAssertEqual(none, DepotLine(depot: "nope"))
        try await client.ackUserInbox(name: "guest", through: 295)
        try await client.ackUserNotifications(name: "guest", through: 3)
        let inbox = try await client.userInbox(name: "guest", limit: 0)
        XCTAssertEqual(inbox.unread, 0)
        // The demo's code card (`DEMO_ASKS`) has a made-up value, and no
        // other card has one.
        let cards = try self.client(DemoTransport(demoAsks: "1"))
        let code = try await cards.loginCode(bead: "yd-code1", ask: 14, actor: "guest")
        XCTAssertEqual(code, LoginCode(value: "DEMO-K7QM"))
        let held = await raisedApiError { _ = try await cards.loginCode(bead: "yd-sec1", ask: 13, actor: "guest") }
        XCTAssertEqual(held, .refused(code: "error", message: "The yard no longer holds what this card showed."))
    }

    func testTheDemoProviderCallsAndSignInCard() async throws {
        let transport = DemoTransport()
        let client = try client(transport)
        let providers = try await client.providers()
        XCTAssertEqual(providers.kinds.map(\.kind), ["claude", "codex", "pi", "kimi"])
        XCTAssertEqual(providers.kinds[0].label, "Claude")
        XCTAssertEqual(providers.kinds[0].ways, ["Claude subscription", "API key"])
        let status = try await client.providerStatus()
        XCTAssertEqual(status.signedOut.map(\.kind), ["codex"])
        // Two accounts of one harness, each with its windows, and a third
        // whose sign-in is lost, which says the yard's reason.
        let accounts = try XCTUnwrap(providers.accounts)
        XCTAssertEqual(accounts.map(\.kind), ["claude", "claude", "codex"])
        let sections = usageSections(accounts: accounts, limits: status.limits) { _ in false }
        XCTAssertEqual(sections.map(\.title), [
            "Anthropic · guest@example.com", "Anthropic · own sign-in of nightshift", "OpenAI · your sign-in",
        ])
        XCTAssertEqual(sections.map(\.windows.count), [2, 2, 0])
        XCTAssertEqual(sections.map(\.reasons.count), [0, 0, 1])
        XCTAssertTrue(sections[0].windows.contains { $0.overTarget })
        XCTAssertTrue(sections[1].windows.contains { $0.usedUp })
        XCTAssertEqual(sections[0].windows.map { $0.resets(at: Date()) }, ["resets in 2h 10m", "resets in 3d 4h"])
        assertNoDigest(sections)

        let first = try await client.providerStep(kind: "claude", step: "sign_in", actor: "guest")
        XCTAssertEqual(first.bead, "yard-providers")
        XCTAssertGreaterThan(first.ask, 0)
        let replay = try await client.providerStep(kind: "claude", step: "sign_in", actor: "guest")
        XCTAssertEqual(replay, first)

        let refused = await raisedApiError {
            _ = try await client.providerStep(kind: "kimi", step: "sign_in", actor: "guest")
        }
        XCTAssertEqual(refused, .refused(code: "error", message: "That harness is not installed or has no sign-in way."))
    }

    // The switches of the demo yard, as a real yard has them: a weighty one
    // refused on without `weighed` before anything is written, turned on with
    // it and off without, upgrade notices taking none either way, each read
    // back as it stands, and any other key refused with the three named.
    func testAWeightySwitchTakesOnOnlyWeighedAndUpgradeNoticesTakesNone() async throws {
        let client = try client(DemoTransport())
        for turned in SettingSwitch.allCases {
            let key = turned.key
            _ = try await client.setSwitch(key: key, on: false, actor: "guest")
            if turned != .upgradeNotices {
                let unweighed = await raisedApiError { _ = try await client.setSwitch(key: key, on: true, actor: "guest") }
                XCTAssertEqual(unweighed, .refused(code: "error", message: "turning \(key) on is weighty code: it takes weighed"))
                let stillOff = try await client.settings()
                XCTAssertEqual(stillOff.value(of: turned), "false")
            }
            let on = try await client.setSwitch(key: key, on: true, actor: "guest", weighed: turned != .upgradeNotices)
            XCTAssertEqual(on, SwitchChange(key: key, was: false, now: true))
            let nowOn = try await client.settings()
            XCTAssertEqual(nowOn.value(of: turned), turned == .upgradeNotices ? "notify" : "true")
            let off = try await client.setSwitch(key: key, on: false, actor: "guest")
            XCTAssertEqual(off, SwitchChange(key: key, was: true, now: false))
        }
        let none = await raisedApiError { _ = try await client.setSwitch(key: "max_sessions", on: false, actor: "guest") }
        XCTAssertEqual(none, .refused(
            code: "error", message: "no switch \"max_sessions\"; there is: shell_cards, general_cards, auto_upgrade"
        ))
    }

    func testAWriteIsToldToTheStreamOpenBeforeItAndToOneOpenedAfterIt() async throws {
        let client = try client(DemoTransport())
        try await within("the events of two writes") {
            var open = client.events(after: 295).makeAsyncIterator()
            try await client.mail(to: "yardmaster", text: "Land it today", actor: "guest")
            let told = try await open.next()
            XCTAssertEqual(told?.seq, 296)
            XCTAssertEqual(told?.kind, "mail")
            XCTAssertEqual(told?.text("text"), "Land it today")
            // A stream opened after it is told what it missed first.
            var late = client.events(after: 295).makeAsyncIterator()
            let replay = try await late.next()
            XCTAssertEqual(replay?.seq, 296)
            // And one opened after the head is told nothing before the next.
            var after = client.events(after: 296).makeAsyncIterator()
            try await client.answerAsk(bead: "yd-4k2m", ask: 3, option: 1, words: "", actor: "guest")
            let next = try await after.next()
            XCTAssertEqual(next?.seq, 297)
            XCTAssertEqual(next?.kind, "noted")
            XCTAssertEqual(next?.bead, "yd-4k2m")
        }
    }

    /// The yardmaster has no live text before the first letter to them. Each
    /// is then answered live, with a tool run in the middle, and by the letter
    /// whose words were the last that grew; nobody else answers. In the first
    /// of them they ask for a command's permission, and go on once it is
    /// picked.
    func testTheYardmasterAnswersEachLetterLive() async throws {
        let client = try client(DemoTransport(wait: { _ in await Task.yield() }))
        let early = await raisedApiError { _ = try await client.writing(member: "yardmaster") }
        XCTAssertEqual(early, .noDevice)
        try await within("two answers") {
            var events = client.events(after: 295).makeAsyncIterator()
            try await client.mail(to: "signalman", text: "All well?", actor: "guest")
            _ = try await events.next()
            for round in 1...2 {
                try await client.mail(to: "yardmaster", text: "How is the yard?", actor: "guest")
                let sent = try await events.next()
                if round == 1 {
                    let filed = try await events.next()
                    XCTAssertEqual([filed?.kind, filed?.actor, filed?.bead], ["noted", "yardmaster", "yardmaster-journal"])
                    let ask = try XCTUnwrap(filed?.number("ask"))
                    let bead = try await client.bead("yardmaster-journal")
                    XCTAssertEqual(bead.asks.map(\.ask), [ask])
                    XCTAssertEqual(bead.asks.first?.options.map(\.label), ["Allow once", "No", "You decide"])
                    var asking = try await client.writing(member: "yardmaster").makeAsyncIterator()
                    var line = try await asking.next()
                    while line?.state != "asking" { line = try await asking.next() }
                    XCTAssertEqual([line?.text, line?.state], [DemoWriter.first, "asking"])
                    XCTAssertEqual(line?.ask, ask, "who follows late is told the card too")
                    try await client.answerAsk(bead: "yardmaster-journal", ask: ask, option: 1, words: "", actor: "guest")
                    let decided = try await events.next()
                    XCTAssertEqual([decided?.kind, decided?.bead], ["noted", "yardmaster-journal"])
                }
                let answer = try await events.next()
                XCTAssertEqual(answer?.actor, "yardmaster")
                XCTAssertEqual(answer?.number("answered"), sent?.seq)
                XCTAssertEqual(answer?.text("text"), DemoWriter.answer)
            }
            // Who comes late has the whole of it at once.
            var late = try await client.writing(member: "yardmaster").makeAsyncIterator()
            let whole = try await late.next()
            XCTAssertEqual([whole?.state, whole?.text], ["ready", DemoWriter.answer])
        }
        let page = try await client.conversation(a: "guest", b: "yardmaster", limit: 1)
        XCTAssertEqual(page.letters.first?.answered, 301)

        // The lines of one answer, as its writer tells them.
        let said = LockedBox<[WritingLine]>([])
        let writer = DemoWriter(wait: { _ in }, say: { _, line in said.update { $0.append(line) } }, post: { _, _ in said.update { $0.append(WritingLine(ended: "")) } })
        writer.answer(7)
        try await within("the letter") { while said.value.last?.ended == nil { await Task.yield() } }
        writer.close()
        var texts: [String] = []
        for line in said.value {
            if let text = line.text { texts.append(text) }
            texts[texts.count - 1] += line.more
        }
        XCTAssertEqual(texts, ["", DemoWriter.first, DemoWriter.answer])
        XCTAssertEqual(said.value.map(\.state).filter { !$0.isEmpty }, ["working", "writing", "working", "writing", "ready"])

        // One that asks waits for its card, and no other decision moves it.
        let waited = LockedBox<[WritingLine]>([])
        let asker = DemoWriter(
            wait: { _ in }, say: { _, line in waited.update { $0.append(line) } }, ask: { _ in 7 },
            post: { _, _ in waited.update { $0.append(WritingLine(ended: "")) } }
        )
        defer { asker.close() }
        asker.answer(8)
        try await within("the wait") { while waited.value.last?.state != "asking" { await Task.yield() } }
        asker.decided(3)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(waited.value.last?.state, "asking")
        XCTAssertEqual(waited.value.last?.ask, 7)
        asker.decided(7)
        try await within("the letter") { while waited.value.last?.ended == nil { await Task.yield() } }
        XCTAssertEqual(waited.value.map(\.state).filter { !$0.isEmpty }, ["working", "writing", "working", "asking", "working", "writing", "ready"])
    }

    /// Stopped, an answer says no more: its card is taken back, and what there
    /// is of it comes as the letter that says it was stopped. Nothing writes
    /// after it, and a member that writes nothing is sent no interrupt.
    func testStopEndsTheAnswerWhereItIs() async throws {
        let transport = DemoTransport(wait: { _ in await Task.yield() })
        let client = try client(transport)
        defer { transport.close() }
        let quiet = await raisedApiError { try await client.interrupt(session: "yardmaster") }
        XCTAssertEqual(quiet, .refused(code: "error", message: "yardmaster was sent no interrupt: its agent is not working."))
        try await within("the stopped answer") {
            var events = client.events(after: 295).makeAsyncIterator()
            try await client.mail(to: "yardmaster", text: "How is the yard?", actor: "guest")
            let sent = try await events.next()
            let filed = try await events.next()
            let ask = try XCTUnwrap(filed?.number("ask"))
            let other = await raisedApiError { try await client.interrupt(session: "signalman") }
            XCTAssertEqual(other, .refused(code: "error", message: "signalman was sent no interrupt: its agent is not working."))
            try await client.interrupt(session: "yardmaster")
            let taken = try await events.next()
            XCTAssertEqual([taken?.kind, taken?.bead], ["noted", "yardmaster-journal"])
            XCTAssertEqual(taken?.number("ask"), ask)
            let letter = try await events.next()
            XCTAssertEqual(letter?.number("answered"), sent?.seq)
            XCTAssertEqual(letter?.text("text"), "\(DemoWriter.first)\n\n(This turn was stopped before it ended.)")
            let again = await raisedApiError { try await client.interrupt(session: "yardmaster") }
            XCTAssertEqual(again, .refused(code: "error", message: "yardmaster was sent no interrupt: its agent is not working."))
            var late = try await client.writing(member: "yardmaster").makeAsyncIterator()
            let whole = try await late.next()
            XCTAssertEqual([whole?.state, whole?.text], ["ready", letter?.text("text")])
        }
        let bead = try await client.bead("yardmaster-journal")
        XCTAssertEqual(bead.asks.map(\.state), ["taken back"])
        let asks = try await client.userAsks(name: "guest")
        XCTAssertEqual(asks.open.map(\.bead), ["yd-4k2m"])
        // Nothing is written after it, and the next letter is answered with no
        // card: they ask once.
        try await Task.sleep(for: .milliseconds(100))
        try await within("the next answer") {
            var events = client.events(after: 299).makeAsyncIterator()
            try await client.mail(to: "yardmaster", text: "And now?", actor: "guest")
            let sent = try await events.next()
            XCTAssertEqual(sent?.seq, 300)
            let answer = try await events.next()
            XCTAssertEqual(answer?.text("text"), DemoWriter.answer)
        }

        // Stopped before it wrote a word, the letter says that alone.
        let early = DemoTransport(wait: { _ in try await Task.sleep(for: .seconds(60)) })
        let other = try self.client(early)
        defer { early.close() }
        try await within("the stop before a word") {
            var events = other.events(after: 295).makeAsyncIterator()
            try await other.mail(to: "yardmaster", text: "Stop at once", actor: "guest")
            _ = try await events.next()
            try await other.interrupt(session: "yardmaster")
            let letter = try await events.next()
            XCTAssertEqual(letter?.text("text"), "(This turn was stopped before it ended.)")
        }
        let none = try await other.userAsks(name: "guest")
        XCTAssertEqual(none.open.map(\.bead), ["yd-4k2m"], "no card was filed")
    }

    func testAnAnswerIsInTheQueueTheClientReadsAgain() async throws {
        let client = try client(DemoTransport())
        try await client.answerAsk(bead: "yd-4k2m", ask: 3, option: 2, words: "after the release", actor: "guest")
        let asks = try await client.userAsks(name: "guest")
        XCTAssertEqual(asks.open, [])
        XCTAssertEqual(asks.decided.first?.optionLabel, "After Friday")
        XCTAssertEqual(asks.decided.first?.words, "after the release")
        // The open asks alone are the open half of that queue, with no
        // decided key to read.
        let open = try await client.userOpenAsks(name: "guest")
        XCTAssertEqual(open, OpenQueue(open: asks.open))

        // Answering with several picks records them through the transport too.
        let severalClient = try self.client(DemoTransport())
        try await severalClient.answerAsk(bead: "yd-4k2m", ask: 3, option: 0, words: "", actor: "guest", picks: [1, 2])
        let severalAsks = try await severalClient.userAsks(name: "guest")
        XCTAssertEqual(severalAsks.decided.first?.picks, [1, 2])
        XCTAssertEqual(severalAsks.decided.first?.pickLabels, ["Land it today", "After Friday"])
    }

    func testTheStreamKeepsItsLinesWholeThroughItsHeartbeats() async throws {
        // A heartbeat every millisecond between forty letters: one that fell
        // inside a line would split an event, and the client would fail
        // to read it.
        let client = try client(DemoTransport(heartbeat: .milliseconds(1)))
        try await within("forty events") {
            var events = client.events(after: 295).makeAsyncIterator()
            for number in 1...40 {
                try await client.mail(to: "yardmaster", text: "Letter \(number)", actor: "guest")
            }
            for number in 1...40 {
                let event = try await events.next()
                XCTAssertEqual(event?.seq, Int64(295 + number))
                XCTAssertEqual(event?.text("text"), "Letter \(number)")
            }
        }
    }

    func testAnIdleStreamIsToldItIsAliveBeforeTheFollowersWatchdog() async throws {
        let transport = DemoTransport(heartbeat: .milliseconds(5))
        let (bytes, head) = try await transport.bytes(for: request("/user/events?after=5"))
        XCTAssertEqual(head.status, 200)
        XCTAssertEqual(head.header("Content-Type"), "application/x-ndjson")
        try await within("a heartbeat") {
            var iterator = bytes.makeAsyncIterator()
            let first = try await iterator.next()
            XCTAssertEqual(first, 0x0A)
        }
        // The default beat comes well inside the 75 seconds the client waits.
        XCTAssertLessThan(DemoTransport.heartbeat * 2, YardClient.streamQuiet)
    }

    /// A session that runs has the recorded screen, streamed whole and read
    /// the same; one that does not is refused both.
    func testARunningSessionHasTheRecordedScreen() async throws {
        let client = try client(DemoTransport())
        for session in ["yardmaster", "builder-1"] {
            var lines = try await client.screen(session: session).makeAsyncIterator()
            let next = try await lines.next()
            let first = try XCTUnwrap(next)
            var grid = PaneGrid()
            grid.full(columns: first.cols, rows: first.rows, try XCTUnwrap(first.frame))
            XCTAssertTrue(first.full)
            XCTAssertEqual(grid.screen.width, 119)
            XCTAssertTrue(grid.screen.plain.contains { $0.contains("Signals at the east junction") })
            let read = try await client.sessionScreen(session: session)
            XCTAssertEqual(paneSnapshot(read.screen).plain, grid.screen.plain)
        }
        let refused = await raisedApiError { _ = try await client.screen(session: "shunter") }
        XCTAssertEqual(refused, .refused(code: "stream", message: "No session runs as shunter."))
        // What a session did last: the yardmaster, who works, is reading a
        // file, and another that runs says nothing.
        let act = try await client.sessionAction(session: "yardmaster")
        XCTAssertEqual(act.text, "Reading export.go")
        XCTAssertNotNil(parseInstant(act.at))
        let none = try await client.sessionAction(session: "builder-1")
        XCTAssertEqual(none, SessionAction())
        let gone = await raisedApiError { _ = try await client.sessionAction(session: "shunter") }
        XCTAssertEqual(gone, .refused(code: "not-found", message: "No session runs as shunter."))
    }

    func testAPictureIsKeptAndReadBack() async throws {
        let client = try client(DemoTransport())
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0x02])
        let ref = try await client.putBlob(png)
        XCTAssertEqual(ref.kind, "image/png")
        let back = try await client.blob(hash: ref.hash)
        XCTAssertEqual(back, png)
        let none = try await client.blob(hash: String(repeating: "a", count: 64))
        XCTAssertNil(none)
    }

    func testWhatTheYardRefusesIsTheYardsOwnSentence() async throws {
        let client = try client(DemoTransport())
        let noBead = await raisedApiError { _ = try await client.bead("yd-nothing") }
        XCTAssertEqual(noBead, .refused(code: "no_bead", message: "The demo yard holds no bead yd-nothing."))
        try await client.answerAsk(bead: "yd-4k2m", ask: 3, option: 1, words: "", actor: "guest")
        let twice = await raisedApiError {
            try await client.answerAsk(bead: "yd-4k2m", ask: 3, option: 2, words: "", actor: "guest")
        }
        XCTAssertEqual(twice, .refused(code: "not_open", message: "That question is not open any more."))
        // The cards a demo does not hold are not taken.
        let approve = await raisedApiError { try await client.approveAsk(bead: "yd-4k2m", ask: 3, actor: "guest") }
        XCTAssertEqual(approve, .refused(code: "not_in_demo", message: "The demo yard does not take that call."))
    }

    func testNothingButAYardsPathsIsAnswered() async throws {
        // No pairing, no sign-in, no push registration: a demo is none of
        // them, and the transport has nothing behind these.
        let transport = DemoTransport()
        for path in ["/user/pair", "/user/push/register", "/user/push/unregister", "/kratos/self-service/login/api", "/beads/yd-4k2m"] {
            for method in ["GET", "POST"] {
                let (_, head) = try await transport.data(for: request(path, method: method))
                XCTAssertEqual(head.status, 404, "\(method) \(path)")
            }
        }
        let (_, absent) = try await transport.data(for: request("/user/blobs/" + String(repeating: "b", count: 64)))
        XCTAssertEqual(absent.status, 404)
    }
}
