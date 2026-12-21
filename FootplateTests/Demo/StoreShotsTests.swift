@testable import Footplate
import ImageIO
import SwiftUI
import UIKit
import XCTest

// The App Store listing's screens, drawn by the same tabs and banner as Try
// a demo, over DemoTransport and its DemoYard. The yard, the models and their
// zone share a fixed clock: 9:41 UTC on 5 Nov 2026. No request leaves the
// phone. The window draw of DemoScreenshotTests is used in the light theme,
// without a status bar. The phone sets are 440 x 956 points at scale 3
// (1320 x 2868 pixels) and 402 x 874 points at scale 3 (1206 x 2622); the
// pad set is 1032 x 1376 points at scale 2 (2064 x 2752). Each PNG is opaque
// and the test checks its pixels and alpha. The device idiom picks the group:
// a phone makes both iPhone sizes and skips the iPad one, and an iPad does the
// reverse. Files land in
// TEST_RUNNER_STORE_SHOTS_DIR, or the temporary directory's store-shots.
@MainActor
final class StoreShotsTests: XCTestCase {
    func testTheIPhoneShots() async throws {
        try XCTSkipUnless(
            UIDevice.current.userInterfaceIdiom == .phone, "the iPad set is made by hand on an iPad simulator"
        )
        try await makeShots(sets: [
            ShotSet(
                name: "iphone", size: CGSize(width: 440, height: 956), scale: 3,
                pixels: CGSize(width: 1320, height: 2868)
            ),
            ShotSet(
                name: "iphone-medium", size: CGSize(width: 402, height: 874), scale: 3,
                pixels: CGSize(width: 1206, height: 2622)
            ),
        ])
    }

    func testTheIPadShots() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPhone set is made on the gate's phone")
        try await makeShots(sets: [
            ShotSet(
                name: "ipad", size: CGSize(width: 1032, height: 1376), scale: 2,
                pixels: CGSize(width: 2064, height: 2752)
            ),
        ])
    }

    private func makeShots(sets: [ShotSet]) async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let now = parseInstant("2026-11-05T09:41:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        let transport = DemoTransport(now: { now })
        let edge = try Edge(origin: DemoTransport.origin, transport: transport)
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: edge.origin)
        let yard = PairedYard(
            name: DemoYard.yard, yard: DemoYard.yard, user: DemoYard.user, device: "phone",
            token: "demo", origin: edge.origin
        )
        records.keepYard(yard)
        records.noteNotificationsAsked()

        let pairer = Pairer(edge: edge, records: records)
        let nav = Nav()
        let mailroom = Mailroom()
        let yards = Yards()
        let follower = yards.follow(try edge.yardDirect(device: yard.token))
        let followers: [String: any Followed] = [yard.name: follower]
        mailroom.setFollowers(followers)

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("store-shots-\(UUID().uuidString)", isDirectory: true)
        let pictures = Pictures(directory: folder)
        let notePictures = NotePictures(pictures: pictures)
        let conversation = ConversationModel(
            mailroom: mailroom, pictures: pictures, now: { now }, zone: { zone }
        )
        let decisions = DecisionsModel(records: records, mailroom: mailroom, nav: nav, now: { now }, zone: { zone })
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: FakeUnlock(),
            notePictures: notePictures, now: { now }, zone: { zone }
        )
        let inbox = InboxModel(
            pairer: pairer, records: records, followers: { followers }, mailroom: mailroom, nav: nav, leave: {},
            now: { now }, zone: { zone }
        )
        let line = LineModel(
            followers: { followers }, records: records, pairer: pairer, nav: nav, conversation: conversation,
            notePictures: notePictures, origins: { _ in "" }, now: { now }, zone: { zone }
        )
        let notifier = Notifier(mailroom: mailroom, records: records, allowed: { true }, tell: { _ in })
        let pair = PairModel(pairer: pairer, records: records, nav: nav)
        let signIn = SignInModel(pairer: pairer, records: records, nav: nav)
        await notifier.refresh()
        defer {
            line.leave()
            conversation.leave()
            decision.leave()
            mailroom.setFollowers([:])
            yards.close()
            try? FileManager.default.removeItem(at: folder)
        }

        func tabs() -> StoreDemoTabs {
            StoreDemoTabs(content: TabsView(
                nav: nav, inbox: inbox, records: records, conversation: conversation,
                decisions: decisions, decision: decision, line: line, pair: pair,
                signIn: signIn, notifier: notifier
            ))
        }
        try await until("the demo yard and its question") {
            !inbox.state.rows.isEmpty && inbox.state.waiting == 1 && inbox.state.yards.count == 1
        }
        XCTAssertEqual(inbox.state.yards.map(\.title), ["demo"])

        for set in sets {
            let dir = try shots(named: set.name)
            func shoot(_ name: String) async throws {
                try await shot(
                    name, of: tabs(), scene: scene, size: set.size, scale: set.scale, pixels: set.pixels, in: dir
                )
            }

            nav.place = .decide
            await decisions.read()
            try await until("the demo asks") { decisions.state.open.count == 1 && decisions.state.decided.count == 1 }
            try await shoot("01-decide")

            nav.openDecision(yard: DemoYard.yard, bead: "yd-4k2m", ask: 3)
            decision.open(yard: DemoYard.yard, bead: "yd-4k2m", ask: 3)
            try await until("the demo question") { decision.state.read && decision.state.options.count == 3 }
            decision.choose(1)
            XCTAssertEqual(decision.state.options.map(\.recommended), [true, false, false])
            try await shoot("02-ask")
            decision.leave()
            nav.decidePath = []

            // Chat stands on the coordinator's conversation: the crew sheet
            // from the right over it, then the conversation itself.
            nav.openConversation(yard: DemoYard.yard, with: "yardmaster")
            conversation.open(yard: DemoYard.yard, with: "yardmaster")
            try await until("the demo conversation") {
                conversation.state.letters.count == 30 && conversation.state.knownBeads.contains("yd-4k2m")
            }
            nav.showCrew()
            try await shoot("03-crew")
            nav.crewShown = false
            try await shoot("04-conversation")
            conversation.leave()

            nav.place = .lines
            line.open(yard: DemoYard.yard)
            try await until("the demo line") { line.state.read && !line.state.lines.isEmpty }
            try await shoot("05-lines")
            line.leave()

            nav.place = .chat
            nav.showYards()
            try await shoot("06-yards")
            nav.yardListShown = false

            // Pages stands on the yard's list, the demo's one page. The list is
            // read by the screen's own model, so the shot's settle is the wait.
            nav.showPages()
            try await shoot("07-pages")
        }
    }

    /// Where one size's shots land, under STORE_SHOTS_DIR or the temporary
    /// directory's store-shots.
    private func shots(named name: String) throws -> URL {
        let root = ProcessInfo.processInfo.environment["STORE_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("store-shots")
        let dir = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func until(_ what: String, _ done: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !done(), ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(done(), "waited for \(what)")
    }

    /// One shot of view, drawn at size points and scale, and read back as
    /// App Store Connect reads it: pixels it takes, and no alpha channel.
    private func shot(
        _ name: String, of view: some View, scene: UIWindowScene, size: CGSize, scale: CGFloat, pixels: CGSize, in dir: URL
    ) async throws {
        let file = dir.appendingPathComponent("\(name).png")
        try await renderScreenshot(
            view, scene: scene, size: size, scale: scale, style: .light, opaque: true,
            settle: .milliseconds(1200), to: file
        )
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(file as CFURL, nil), "\(name) is not an image")
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), "\(name) does not read")
        XCTAssertEqual(CGSize(width: image.width, height: image.height), pixels, "\(name) is not the size App Store Connect takes")
        XCTAssertTrue(
            [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo),
            "\(name) has an alpha channel: \(image.alphaInfo)"
        )
    }
}

private struct ShotSet {
    var name: String
    var size: CGSize
    var scale: CGFloat
    var pixels: CGSize
}

/// The same banner and tabs as DemoTabs, over this test's fixed-clock models.
private struct StoreDemoTabs: View {
    var content: TabsView

    var body: some View {
        VStack(spacing: 0) {
            DemoBanner(onLeave: {})
            content
        }
    }
}
