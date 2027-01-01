@testable import Footplate
import UIKit
import UserNotifications
import XCTest

// Try a demo, end to end in the simulator: the demo's own models over the
// demo yard, each place with its data, the writes a person makes, and the
// app's entering and leaving it. The app is made with a recording stand-in
// where `URLSession` stands and recording shelves where the Keychain
// stands, so what a demo sends out or keeps is read off them.

/// Stands where `URLSession` stands: a demo that reaches it has sent a
/// request out of the phone. It records the request and fails it.
private final class RecordingTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var seen: [String] = []

    var requests: [String] {
        lock.withLock { seen }
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPHead) {
        note(request)
        throw ApiError.down(why: "this test has no network")
    }

    func bytes(for request: URLRequest) async throws -> (AsyncThrowingStream<UInt8, Error>, HTTPHead) {
        note(request)
        throw ApiError.down(why: "this test has no network")
    }

    private func note(_ request: URLRequest) {
        lock.withLock { seen.append("\(request.httpMethod ?? "GET") \(request.url?.absoluteString ?? "")") }
    }
}

/// Stands where the Keychain stands: a shelf in memory that counts what
/// is written to it.
private final class RecordingShelf: Shelf, @unchecked Sendable {
    private let shelf = MemoryShelf()
    private let lock = NSLock()
    private var written = 0

    var writes: Int {
        lock.withLock { written }
    }

    var map: [String: String] { shelf.map }

    func get(_ key: String) -> String? { shelf.get(key) }
    func keys() -> Set<String> { shelf.keys() }

    func write(put: [String: String], remove: [String]) {
        lock.withLock { written += 1 }
        shelf.write(put: put, remove: remove)
    }
}

@MainActor
final class DemoTests: XCTestCase {
    private func until(
        _ what: String,
        timeout: Duration = .seconds(10),
        file: StaticString = #filePath,
        line: UInt = #line,
        _ match: @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !match() {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what)", file: file, line: line)
                throw TestTimeout(what: what)
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// The demo as opened, read, with its Crew place.
    private func openedDemo(transport: DemoTransport = DemoTransport()) async throws -> Demo {
        let demo = Demo(transport: transport)
        try await until("the demo yard is read") { demo.inbox.state.rows.contains { $0.name == "yardmaster" } }
        return demo
    }

    func testEachPlaceHasDemoData() async throws {
        let demo = try await openedDemo()
        defer { demo.close() }

        // Chat and the crew sheet: the head line, the rows and what waits, and
        // the conversation Chat opens on, the coordinator's, in the header's words.
        let crew = demo.inbox.state
        XCTAssertEqual(crew.chat?.route, ConversationRoute(yard: "demo", with: "yardmaster"))
        XCTAssertEqual(crew.chat?.state, "waiting on you")
        XCTAssertEqual(crew.chat?.waiting, true)
        XCTAssertTrue(crew.otherUnread, "the yard's notices are unread, in another conversation")
        XCTAssertEqual(crew.head, "demo · guest")
        XCTAssertTrue(crew.demo)
        XCTAssertNil(crew.word)
        XCTAssertNil(crew.nothing)
        XCTAssertEqual(crew.yards.map(\.name), ["demo"])
        // The drawer's head counts the demo, which is not paired, and the
        // header's yard line names it.
        XCTAssertEqual(crew.yardsCount, "1 demo")
        XCTAssertEqual(crew.headYard, "demo")
        XCTAssertEqual(crew.headUser, "guest")
        // The demo's device is its operator's, so the drawer's foot has the
        // Providers entry and its three switches, as a yard starts: general
        // cards alone on.
        XCTAssertEqual(crew.switches, [
            SwitchRow(of: .shellCards, on: false), SwitchRow(of: .generalCards, on: true),
            SwitchRow(of: .upgradeNotices, on: false),
        ])
        XCTAssertTrue(crew.providers)
        XCTAssertFalse(crew.notOperator)
        // The crew first, the person's own notes and the yard's row at the foot.
        XCTAssertEqual(crew.rows.map(\.name), ["yardmaster", "signalman", "shunter", "guest", "yard"])
        XCTAssertEqual(crew.sections.notes?.name, "guest")
        let master = crew.rows.first { $0.name == "yardmaster" }
        XCTAssertEqual(master?.unread, 2)
        XCTAssertEqual(master?.state, "waiting on you")
        let signalman = crew.rows.first { $0.name == "signalman" }
        XCTAssertEqual(signalman?.state, "idle")
        XCTAssertNil(signalman?.listWord, "`idle` goes unsaid in the list")
        XCTAssertEqual(crew.rows.first { $0.name == "shunter" }?.state, "not running")
        XCTAssertEqual(crew.rows.first { $0.name == "yard" }?.unread, 1)
        XCTAssertEqual(crew.waiting, 1)
        // No permission is asked for a yard that is not paired, and the
        // crew sheet says nothing of notifications being off.
        XCTAssertTrue(demo.records.notificationsAsked)
        try await until("the notifier is allowed") { !demo.notifier.muted }

        // Decide: the one question, and what was decided before it. The
        // history is read where the place shows it, not with the load.
        XCTAssertEqual(demo.decisions.state.open.map(\.bead), ["yd-4k2m"])
        XCTAssertEqual(demo.decisions.state.open.first?.weighty, [])
        XCTAssertEqual(demo.decisions.state.decided, [])
        demo.nav.place = .decide
        await demo.decisions.read()
        XCTAssertEqual(demo.decisions.state.open.map(\.bead), ["yd-4k2m"])
        XCTAssertEqual(demo.decisions.state.decided.map(\.what), ["answered: In minutes"])

        // Lines: the line with its beads, and no page for any of them.
        demo.line.open(yard: "demo")
        try await until("the line is read") { demo.line.state.read }
        defer { demo.line.leave() }
        let line = demo.line.state
        XCTAssertEqual(line.lines.map(\.title), ["timetable · default"])
        XCTAssertEqual(line.stats.inTransit, 2)
        XCTAssertEqual(line.stats.moving, 1)
        XCTAssertEqual(line.stats.yourTurn, 1)
        XCTAssertNil(line.error)
        let card = try XCTUnwrap(demo.line.card(for: BeadRoute(yard: "demo", bead: "yd-4k2m")))
        XCTAssertEqual(card.stage, "decide")
        XCTAssertEqual(card.webView, "")
        let route = try XCTUnwrap(demo.line.routeMap(for: LineRoute(yard: "demo", depot: "timetable", flow: "default")))
        XCTAssertEqual(route.stations.map(\.name), ["backlog", "new", "review", "decide", "merged"])
        XCTAssertEqual(route.stations.last?.landings.map(\.id), ["yd-9w1x"])

        // The published page and its blob use the same in-memory edge.
        let pages = PagesModel(followers: demo.line.followers)
        await pages.list(yard: "demo")
        let page = try XCTUnwrap(pages.rows.first)
        let pageRoute = PageRoute(yard: "demo", bead: page.id)
        await pages.open(pageRoute)
        let file = try XCTUnwrap(pages.html)
        XCTAssertEqual(file.name, "")
        XCTAssertEqual(file.kind, "text/html; charset=utf-8")
        XCTAssertEqual(pages.files?.files, [])
        let html = await pages.readHTML(file, on: pageRoute)
        XCTAssertTrue(html?.contains("Friday and Saturday") == true)
        XCTAssertTrue(demo.transport.requests.contains("GET /user/blobs/\(file.hash)"))
        pages.draft = "Keep both departures."
        await pages.comment()
        XCTAssertEqual(pages.comments.last?.text, "Keep both departures.")
        // The page has one outside link; another is made, at an address that
        // answers nobody, and taken back. The list tells each one's address.
        XCTAssertEqual(pages.links?.map(\.version), [0])
        pages.linkVersion = 1
        pages.linkDays = 30
        await pages.makeLink()
        let made = try XCTUnwrap(pages.made)
        XCTAssertEqual(URL(string: made.address)?.host(), "s-41.preview.example.invalid")
        XCTAssertEqual(pages.links?.map(\.version), [0, 1])
        XCTAssertEqual(pages.links?.compactMap(\.address).map { URL(string: $0)?.host() },
                       Array(repeating: "s-41.preview.example.invalid", count: 2))
        XCTAssertEqual(pages.links?.last?.address, made.address)
        XCTAssertFalse(pages.madeShownOnce)
        await pages.takeBack(made.link)
        XCTAssertNil(pages.made)
        XCTAssertEqual(pages.links?.map(\.version), [0])
    }

    func testASearchIsAnsweredInMemory() async throws {
        let demo = try await openedDemo()
        defer { demo.close() }
        let search = SearchModel(yard: "demo", followers: demo.inbox.followers, nav: demo.nav, line: demo.line)
        search.query = "departures"
        search.search()
        try await until("the rows") { search.found != nil }
        XCTAssertEqual(search.found?.beads.map(\.id), ["yd-4k2m", "yd-9w1x"])
        XCTAssertNil(search.quietLine)
        XCTAssertTrue(demo.transport.requests.contains("POST /user/call/Search"))
    }

    func testALetterIsSentAndAQuestionAnsweredInMemory() async throws {
        // Their answer to the letter, which stops to ask for a command, stays
        // at its first word, so that the one question waiting is the demo's own.
        let demo = try await openedDemo(transport: DemoTransport(wait: { _ in try await Task.sleep(for: .seconds(3600)) }))
        defer { demo.close() }
        demo.line.open(yard: "demo")
        defer { demo.line.leave() }
        try await until("the line is read") { demo.line.state.read }

        demo.conversation.open(yard: "demo", with: "yardmaster")
        defer { demo.conversation.leave() }
        try await until("the conversation is read") { demo.conversation.state.letters.count == 30 }
        demo.conversation.draft("Land it today")
        await demo.conversation.send()
        try await until("the letter comes back as its event") { demo.conversation.state.letters.count == 31 }
        let sent = try XCTUnwrap(demo.conversation.state.letters.last)
        XCTAssertTrue(sent.mine)
        XCTAssertEqual(sent.text, "Land it today")
        XCTAssertEqual(demo.conversation.state.draft, "")
        // Reading it acknowledged the yardmaster's two letters.
        try await until("the mail is read") { demo.inbox.state.rows.first { $0.name == "yardmaster" }?.unread == nil }

        demo.decision.open(yard: "demo", bead: "yd-4k2m", ask: 3)
        defer { demo.decision.leave() }
        demo.nav.openDecision(yard: "demo", bead: "yd-4k2m", ask: 3)
        try await until("the card is read") { demo.decision.state.read }
        XCTAssertEqual(demo.decision.state.options.map(\.label), ["Land it today", "After Friday", "You decide"])
        XCTAssertFalse(demo.decision.state.typeBack)
        demo.decision.choose(1)
        await demo.decision.pick()
        try await until("the question is answered") { demo.decisions.state.open.isEmpty }
        // The person's own answer reads the whole queue, so the list moves
        // the question to Decided at once.
        try await until("the answer is listed as decided") { demo.decisions.state.decided.first?.what == "answered: Land it today" }
        XCTAssertEqual(demo.decisions.state.decided.count, 2)
        // The card leaves for the list, the count clears, and the line
        // moves with the bead no longer waiting.
        XCTAssertEqual(demo.nav.decidePath, [])
        XCTAssertEqual(demo.inbox.state.waiting, 0)
        XCTAssertEqual(demo.inbox.state.rows.first { $0.name == "yardmaster" }?.state, "working")
        try await until("the line is read again") { demo.line.state.stats.yourTurn == 0 }
    }

    func testAPictureSentInTheDemoIsTakenAwayWithIt() async throws {
        let demo = try await openedDemo()
        defer { demo.close() }
        demo.conversation.open(yard: "demo", with: "yardmaster")
        defer { demo.conversation.leave() }
        try await until("the conversation is read") { demo.conversation.state.letters.count == 30 }
        func png(_ color: UIColor) -> Data {
            UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { context in
                color.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            }
        }
        // Two pictures, one letter: the call carries both files through the
        // client and the demo's transport.
        demo.conversation.attach(bytes: png(.red), name: "shed.png", yard: "demo", with: "yardmaster")
        demo.conversation.attach(bytes: png(.blue), name: "photo 2", yard: "demo", with: "yardmaster")
        try await until("the pictures are shrunk") { demo.conversation.state.attached.count == 2 }
        await demo.conversation.send()
        try await until("the pictures' letter comes back") { demo.conversation.state.letters.count == 31 }
        XCTAssertEqual(demo.conversation.state.letters.last?.mine, true)
        XCTAssertEqual(demo.conversation.state.letters.last?.images.map(\.name), ["shed.jpg", "photo 2.jpg"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: demo.folder.path))
        demo.close()
        XCTAssertFalse(FileManager.default.fileExists(atPath: demo.folder.path))
    }

    // MARK: - The app entering and leaving it

    /// An app made on stand-ins for `URLSession` and the Keychain, and the
    /// notification delegate the host app set put back after it.
    private struct World {
        let services: AppServices
        let live: RecordingTransport
        let secret: RecordingShelf
        let plain: RecordingShelf
        let records: Records
    }

    private func makeWorld() throws -> World {
        let live = RecordingTransport()
        let secret = RecordingShelf()
        let plain = RecordingShelf()
        let edge = try Edge(origin: "https://my.yardr.dev", transport: live)
        let records = Records(secret: secret, plain: plain, origin: edge.origin)
        let services = AppServices(edge: edge, records: records, secret: secret)
        // The app set itself the notification centre's delegate; the
        // host app's own goes back at the end of the test.
        let host = UNUserNotificationCenter.current().delegate
        addTeardownBlock { @MainActor in
            UNUserNotificationCenter.current().delegate = host
        }
        services.setForeground(true)
        return World(services: services, live: live, secret: secret, plain: plain, records: records)
    }

    func testTheDemoOpensNoSocketAndKeepsNoToken() async throws {
        let world = try makeWorld()
        let services = world.services
        XCTAssertNil(services.demo)

        services.enterDemo()
        let demo = try XCTUnwrap(services.demo)
        let transport = demo.transport
        try await until("the demo yard is read") { demo.inbox.state.rows.contains { $0.name == "yardmaster" } }
        // Followed as any yard is: one stream open on it.
        try await until("its stream is open") { transport.streams == 1 }
        // Used as a person uses it: a letter sent, the question answered,
        // a bead and the line read.
        demo.conversation.open(yard: "demo", with: "yardmaster")
        demo.conversation.draft("Land it today")
        await demo.conversation.send()
        try await until("the letter is in") { demo.conversation.state.letters.contains { $0.mine } }
        // A thumb under the yardmaster's letter is given and taken back, each
        // once the demo yard's own event has come.
        let theirs = try XCTUnwrap(demo.conversation.state.letters.last { !$0.mine }).seq
        await demo.conversation.react(seq: theirs, emoji: thumbUp)
        try await until("the thumb is drawn") { demo.conversation.state.letters.first { $0.seq == theirs }?.ownReaction == thumbUp }
        await demo.conversation.react(seq: theirs, emoji: thumbUp)
        try await until("and taken back") { demo.conversation.state.letters.first { $0.seq == theirs }?.reactions.isEmpty == true }
        demo.conversation.leave()
        demo.decision.open(yard: "demo", bead: "yd-4k2m", ask: 3)
        try await until("the card is read") { demo.decision.state.read }
        demo.decision.choose(1)
        await demo.decision.pick()
        // Their answer may have stopped meanwhile to ask for a command.
        try await until("the question is answered") { !demo.decisions.state.open.contains { $0.bead == "yd-4k2m" } }
        demo.decision.leave()
        demo.line.open(yard: "demo")
        try await until("the line is read") { demo.line.state.read }
        demo.line.openBead("yd-7h9q")
        demo.line.leave()

        // The demo was served, and by the demo's own transport alone: what
        // it asked of a yard, and nothing of the edge, a pairing or the relay.
        let asked = transport.requests
        XCTAssertTrue(asked.contains("POST /user/call/Mail"))
        XCTAssertTrue(asked.contains("POST /user/call/React"))
        XCTAssertTrue(asked.contains("POST /user/call/AnswerAsk"))
        XCTAssertTrue(asked.contains("POST /user/call/Flows"))
        XCTAssertTrue(asked.contains("GET /user/events"))
        let yardPaths = asked.filter {
            $0 == "GET /user/me" || $0 == "GET /user/events" || $0.hasPrefix("POST /user/call/") || $0.hasPrefix("GET /user/blobs/")
        }
        XCTAssertEqual(asked, yardPaths)

        services.leaveDemo()
        XCTAssertNil(services.demo)
        // The stream is shut with it, and nothing runs for a demo left.
        try await until("its stream is shut") { transport.streams == 0 }
        // Nothing reached where `URLSession` stands, and nothing was
        // written where the Keychain stands: no token, no yard, no push.
        XCTAssertEqual(world.live.requests, [])
        XCTAssertEqual(world.secret.writes, 0)
        XCTAssertEqual(world.plain.writes, 0)
        XCTAssertEqual(world.secret.map, [:])
        XCTAssertEqual(world.plain.map, [:])
        XCTAssertEqual(world.records.kept, Kept())
        XCTAssertNil(services.registrar.token)
        XCTAssertEqual(services.followers.count, 0)
    }

    func testEnteringAndLeavingTheDemo() async throws {
        let world = try makeWorld()
        let services = world.services
        XCTAssertNil(services.demo)
        // The first screen of a phone with no yard: nothing is paired.
        XCTAssertEqual(services.records.kept.yards, [])

        services.enterDemo()
        let first = try XCTUnwrap(services.demo)
        // Entered once: asking again keeps the demo that is open.
        services.enterDemo()
        XCTAssertTrue(services.demo === first)
        try await until("the demo yard is read") { first.inbox.state.rows.contains { $0.name == "yardmaster" } }
        // The app's own places are as they were.
        XCTAssertEqual(services.records.kept, Kept())
        XCTAssertEqual(services.nav.place, .chat)
        XCTAssertFalse(services.nav.pairing)
        XCTAssertEqual(first.inbox.state.yards.map(\.title), ["demo"])

        // A write is the demo's alone, and goes with it.
        first.decision.open(yard: "demo", bead: "yd-4k2m", ask: 3)
        try await until("the card is read") { first.decision.state.read }
        first.decision.choose(2)
        await first.decision.pick()
        try await until("the question is answered") { first.decisions.state.open.isEmpty }
        first.decision.leave()

        // The yard drawer's way out and the banner's are one: leave for
        // the Pair screen.
        first.inbox.pairAnother()
        XCTAssertNil(services.demo)
        XCTAssertFalse(services.nav.pairing)

        // Entered again, the demo is as new: the question is open.
        services.enterDemo()
        let second = try XCTUnwrap(services.demo)
        XCTAssertFalse(second === first)
        try await until("the demo yard is read again") { second.decisions.state.open.count == 1 }
        second.nav.place = .decide
        await second.decisions.read()
        XCTAssertEqual(second.decisions.state.decided.count, 1)
        services.leaveDemo()
        XCTAssertNil(services.demo)
        // Leaving where no demo is open is nothing.
        services.leaveDemo()
        XCTAssertEqual(world.live.requests, [])
    }

    func testTheDemoFollowsTheAppToTheBackAndFront() async throws {
        let world = try makeWorld()
        let services = world.services
        services.enterDemo()
        let demo = try XCTUnwrap(services.demo)
        try await until("the demo yard is read") { demo.inbox.state.rows.contains { $0.name == "yardmaster" } }
        // The app to the back and the front again reads the yard again, as
        // for any yard: the demo follows the scene as the app's yards do.
        let transport = demo.transport
        let loads = transport.requests.filter { $0 == "GET /user/me" }.count
        services.setForeground(false)
        services.setForeground(true)
        try await until("the demo yard is read again") { transport.requests.filter { $0 == "GET /user/me" }.count > loads }
        services.leaveDemo()
        XCTAssertEqual(world.live.requests, [])
    }
}
