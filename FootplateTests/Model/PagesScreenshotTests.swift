@testable import Footplate
import SwiftUI
import UIKit
import WebKit
import XCTest

@MainActor
final class PagesScreenshotTests: XCTestCase {
    func testPagesScreensRender() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let demo = Demo()
        defer { demo.close() }
        let demoRoute = PageRoute(yard: DemoYard.yard, bead: "yd-weekend")
        let untrustedHTML = Data("""
        <!doctype html>
        <html lang="en">
        <head>
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <style>
            :root { color-scheme: light dark; }
            body { margin: 20px; font: 16px/1.5 system-ui; }
            h1 { font-size: 1.4rem; }
            img { border: 1px solid currentColor; vertical-align: middle; }
          </style>
        </head>
        <body>
          <h1>Image check</h1>
          <p>Inline image
            <img id="inline" width="24" height="24" alt=""
            src="data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEklEQVR4nGP4z8CAFWEXHbQSACj/P8Fu7N9hAAAAAElFTkSuQmCC">
          </p>
          <p>Remote image
            <img id="remote" width="24" height="24" alt="" src="https://example.invalid/report.png">
          </p>
          <p><a id="report" href="https://example.invalid/report">Open report</a> ·
            <a id="archive" href="http://example.invalid/archive" target="_blank">Archive</a></p>
          <script>document.write('<p>SCRIPT RAN</p>')</script>
        </body>
        </html>
        """.utf8)
        let home = FakeFollowed()
        home.beads["yd-report"] = publishedPage(latestHTML: untrustedHTML)
        home.blobs[sha256Hex(untrustedHTML)] = untrustedHTML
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
                    PageView(model: PagesModel(followers: demo.line.followers), route: demoRoute, openBead: { _ in })
                }, scene: scene, size: CGSize(width: 402, height: 874), style: style,
                to: dir.appendingPathComponent("page-view-\(word).png")
            ) { root in
                let web = try await self.loadedPage(in: root)
                let words = try await web.evaluateJavaScript("document.body.innerText") as? String
                XCTAssertTrue(words?.contains("Friday and Saturday") == true)
                try await self.captureWebContent(web)
            }
            let browser = expectation(description: "WebKit hands both links to the browser")
            browser.expectedFulfillmentCount = 2
            browser.assertForOverFulfill = true
            var handedLinks: Set<String> = []
            try await renderScreenshot(
                NavigationStack {
                    PageView(model: PagesModel(followers: { ["": home] }), route: PageRoute(yard: "", bead: "yd-report"), openBead: { _ in })
                }
                .environment(\.openURL, OpenURLAction { url in
                    handedLinks.insert(url.absoluteString)
                    browser.fulfill()
                    return .handled
                }),
                scene: scene, size: CGSize(width: 402, height: 874), style: style,
                to: dir.appendingPathComponent("page-inert-\(word).png")
            ) { root in
                let web = try await self.loadedPage(in: root)
                // The test reads the finished DOM through WebKit's native API.
                let words = try await web.evaluateJavaScript("document.body.innerText") as? String
                XCTAssertTrue(words?.contains("Image check") == true)
                XCTAssertFalse(words?.contains("SCRIPT RAN") == true)
                let widths = try await web.evaluateJavaScript(
                    "['inline', 'remote'].map(id => document.getElementById(id).naturalWidth)"
                ) as? [Int]
                XCTAssertEqual(widths, [8, 0])
                XCTAssertFalse(web.configuration.defaultWebpagePreferences.allowsContentJavaScript)
                XCTAssertTrue(web.configuration.userContentController.userScripts.isEmpty)
                XCTAssertFalse(web.configuration.websiteDataStore.isPersistent)
                _ = try await web.evaluateJavaScript("document.getElementById('report').click(); true")
                _ = try await web.evaluateJavaScript("document.getElementById('archive').click(); true")
                await self.fulfillment(of: [browser], timeout: 3)
                XCTAssertEqual(handedLinks, ["https://example.invalid/report", "http://example.invalid/archive"])
                XCTAssertEqual(web.url?.absoluteString, "about:blank")
                try await self.captureWebContent(web, withInlineImage: true)
            }
        }
    }

    private func loadedPage(in root: UIView) async throws -> WKWebView {
        let deadline = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < deadline {
            if let web = webView(in: root), web.url?.absoluteString == "about:blank",
               !web.isLoading, web.estimatedProgress == 1 {
                return web
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("timed out waiting for the page's HTML")
        throw TestTimeout(what: "the page's HTML")
    }

    private func webView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        return view.subviews.lazy.compactMap(webView(in:)).first
    }

    private func captureWebContent(_ web: WKWebView, withInlineImage: Bool = false) async throws {
        // drawHierarchy can miss WebKit's out-of-process layers on the first
        // draw. Wait for WebKit's own snapshot to show the text or the image.
        let window = try XCTUnwrap(web.window)
        let deadline = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < deadline {
            let image = try await web.takeSnapshot(configuration: nil)
            if let bitmap = image.cgImage, hasPageContent(bitmap, withInlineImage: withInlineImage) {
                let capture = UIImageView(image: image)
                capture.frame = web.convert(web.bounds, to: window)
                window.addSubview(capture)
                return
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("timed out waiting for WebKit to paint the page")
        throw TestTimeout(what: "the painted page")
    }

    private func hasPageContent(_ image: CGImage, withInlineImage: Bool) -> Bool {
        let side = 64
        guard let raster = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
        ), let pixels = raster.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        raster.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        var darkest = 255
        var lightest = 0
        for offset in stride(from: 0, to: side * side * 4, by: 4) {
            let red = Int(pixels[offset])
            if withInlineImage, red > Int(pixels[offset + 1]) + 100 { return true }
            darkest = min(darkest, red)
            lightest = max(lightest, red)
        }
        return !withInlineImage && lightest - darkest > 90
    }
}
