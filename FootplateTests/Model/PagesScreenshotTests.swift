@testable import Footplate
import SwiftUI
import UIKit
import XCTest

@MainActor
final class PagesScreenshotTests: XCTestCase {
    func testPagesScreensRender() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let home = FakeFollowed()
        home.beads["yd-report"] = publishedPage()
        home.publishedPages = [
            PageRow(id: "yd-report", title: "Weekly summary", originator: "jo", version: 2,
                    publishedAt: "2026-10-08T09:30:00Z", author: "yardmaster", shared: true),
            PageRow(id: "yd-plan", title: "The winter timetable", version: 1,
                    publishedAt: "2026-10-07T09:30:00Z", author: "signalman"),
        ]
        let nav = Nav(place: .lines)
        let dir = ProcessInfo.processInfo.environment["PAGES_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("pages-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var state = InboxState()
        state.yards = [YardRow(name: "", title: "south", user: "jo", device: "phone", selected: true, word: nil)]
        for (style, word) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
            try await renderScreenshot(
                YardSwitchView(state: state), scene: scene, size: CGSize(width: 402, height: 874),
                style: style, to: dir.appendingPathComponent("yard-pages-\(word).png")
            )
            try await renderScreenshot(
                NavigationStack { PagesListView(model: PagesModel(followers: { ["": home] }), yard: "", nav: nav) },
                scene: scene, size: CGSize(width: 402, height: 874), style: style,
                to: dir.appendingPathComponent("pages-list-\(word).png")
            )
            try await renderScreenshot(
                NavigationStack {
                    PageView(model: PagesModel(followers: { ["": home] }), route: PageRoute(yard: "", bead: "yd-report"), openBead: { _ in })
                }, scene: scene, size: CGSize(width: 402, height: 1100), style: style,
                to: dir.appendingPathComponent("page-view-\(word).png")
            )
        }
    }
}
