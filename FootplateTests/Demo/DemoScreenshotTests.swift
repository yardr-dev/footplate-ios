@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// Try a demo rendered in the simulator (the bead's screenshots): the Pair
// screen a person with no yard sees, with the button, and the demo's tabs
// under their banner with the data the yard makes up, Chat on the
// coordinator's conversation with the crew sheet and the yard drawer over it,
// in the system's dark and light, at phone and pad size. Hand-run for the bead note; the gate
// runs it too, and it only asserts that each screen renders non-empty and
// that the demo has data to draw. PNGs land in
// `TEST_RUNNER_DEMO_SHOTS_DIR`, or the temporary directory's `demo-shots`
// where that names none.
@MainActor
final class DemoScreenshotTests: XCTestCase {
    private let phone = CGSize(width: 402, height: 874)
    private let pad = CGSize(width: 834, height: 1194)

    private func scene() throws -> UIWindowScene {
        try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
    }

    private func shots() throws -> URL {
        let dir = ProcessInfo.processInfo.environment["DEMO_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("demo-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testTheFirstScreenOffersTheDemo() async throws {
        let scene = try scene()
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        let pair = PairModel(pairer: Pairer(edge: try fake.edge(), records: records), records: records, nav: Nav())
        XCTAssertEqual(records.kept.yards, [])
        XCTAssertEqual(pair.state.step, .choose)
        let dir = try shots()
        // The camera is there on a phone, so the screen is drawn as a
        // phone's: Scan, Type the code and Try a demo.
        let screen = PairScreen(model: pair, scannerAvailable: true, onDemo: {})
        try await render(screen, scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("first-iphone-dark.png"))
        try await render(screen, scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("first-iphone-light.png"))
        try await render(screen, scene: scene, size: pad, style: .dark, to: dir.appendingPathComponent("first-ipad-dark.png"))
    }

    func testTheDemoTabsRender() async throws {
        let scene = try scene()
        let demo = Demo()
        defer { demo.close() }
        let deadline = ContinuousClock.now + .seconds(10)
        while demo.inbox.state.rows.isEmpty || demo.decisions.state.open.isEmpty, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(demo.inbox.state.rows.isEmpty)
        XCTAssertEqual(demo.decisions.state.open.count, 1)
        demo.line.open(yard: "demo")
        defer { demo.line.leave() }
        while !demo.line.state.read, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(demo.line.state.read)
        let dir = try shots()
        func tabs() -> DemoTabs {
            DemoTabs(demo: demo, onLeave: {})
        }

        // Chat on a first visit is the coordinator's conversation, kept for
        // no yard until one is opened, under the header with the crew
        // member's state word and the crew button, whose dot says the yard's
        // notices are unread. The crew sheet comes from the right over it.
        demo.nav.place = .chat
        let first = try XCTUnwrap(demo.inbox.state.chat)
        XCTAssertEqual(first.route, ConversationRoute(yard: "demo", with: "yardmaster"))
        XCTAssertEqual(first.state, "waiting on you")
        XCTAssertTrue(demo.inbox.state.otherUnread)
        XCTAssertEqual(demo.records.kept.lastWith, [:])
        demo.conversation.open(yard: "demo", with: "yardmaster")
        defer { demo.conversation.leave() }
        while demo.conversation.state.letters.count < 30, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(demo.conversation.state.letters.count, 30)
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("chat-iphone-dark.png"))
        try await render(tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("chat-iphone-light.png"))
        try await render(tabs(), scene: scene, size: pad, style: .dark, to: dir.appendingPathComponent("chat-ipad-dark.png"))
        demo.nav.showCrew()
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("crew-sheet-iphone-dark.png"))
        try await render(tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("crew-sheet-iphone-light.png"))
        demo.nav.crewShown = false
        demo.nav.place = .decide
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("decide-iphone-dark.png"))
        demo.nav.place = .lines
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("lines-iphone-dark.png"))
        // The line pushed as its route map, and a bead as its card: no
        // page to open in a browser.
        demo.nav.openLine(yard: "demo", depot: "timetable", flow: "default")
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("route-iphone-dark.png"))
        demo.line.openBead("yd-7h9q")
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("bead-iphone-dark.png"))
        demo.nav.linesPath = []

        // The yard drawer over the demo's tabs (the one-header design, 3.7):
        // the demo yard counted as a demo, since it is not paired, with no
        // chevron and nothing to rename or forget, the way out in place of
        // pairing another yard, and the operator's foot. The banner stands
        // above the header and the drawer.
        XCTAssertTrue(demo.inbox.state.demo)
        XCTAssertEqual(demo.inbox.state.yardsCount, "1 demo")
        demo.nav.place = .chat
        demo.nav.showYards()
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("drawer-iphone-dark.png"))
        try await render(tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("drawer-iphone-light.png"))
        demo.nav.yardListShown = false

        // A row of the crew sheet is Chat on it, and the question's card.
        demo.nav.openConversation(yard: "demo", with: "signalman")
        XCTAssertEqual(demo.nav.place, .chat)
        XCTAssertEqual(demo.records.kept.lastWith, ["demo": "signalman"])
        XCTAssertEqual(demo.inbox.state.chat?.route, ConversationRoute(yard: "demo", with: "signalman"))
        demo.nav.place = .decide
        demo.nav.openDecision(yard: "demo", bead: "yd-4k2m", ask: 3)
        demo.decision.open(yard: "demo", bead: "yd-4k2m", ask: 3)
        defer { demo.decision.leave() }
        while !demo.decision.state.read, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(demo.decision.state.read)
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("decision-iphone-dark.png"))
    }

    func testTheDemoProvidersListAndCardRender() async throws {
        let scene = try scene()
        let demo = Demo()
        defer { demo.close() }
        let deadline = ContinuousClock.now + .seconds(10)
        while demo.inbox.state.rows.isEmpty, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let dir = try shots()

        demo.inbox.providersModel.open()
        defer { demo.inbox.providersModel.leave() }
        while demo.inbox.providersModel.state.rows == nil, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(demo.inbox.providersModel.state.rows?.count, 4)
        try await render(
            ProvidersScreen(model: demo.inbox.providersModel, onClose: {}),
            scene: scene, size: phone, style: .dark,
            to: dir.appendingPathComponent("providers-iphone-dark.png")
        )

        let edge = try Edge(origin: DemoTransport.origin, transport: demo.transport)
        let client = try edge.yardDirect(device: "demo")
        let step = try await client.providerStep(kind: "claude", step: "sign_in", actor: "guest")
        demo.nav.showDecision(yard: "demo", bead: step.bead, ask: step.ask)
        demo.decision.open(yard: "demo", bead: step.bead, ask: step.ask)
        defer { demo.decision.leave() }
        while !demo.decision.state.read, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(demo.decision.state.read)
        try await render(
            DemoTabs(demo: demo, onLeave: {}),
            scene: scene, size: phone, style: .dark,
            to: dir.appendingPathComponent("provider-card-iphone-dark.png")
        )
    }

    private func render(
        _ view: some View, scene: UIWindowScene, size: CGSize, style: UIUserInterfaceStyle, to file: URL
    ) async throws {
        try await renderScreenshot(view, scene: scene, size: size, style: style, to: file)
    }
}
