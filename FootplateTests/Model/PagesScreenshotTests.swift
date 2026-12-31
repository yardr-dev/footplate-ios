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
        let scriptedPolicy = "sandbox allow-scripts; default-src 'none'; script-src 'unsafe-inline'; connect-src 'none'; frame-src 'none'; child-src 'none'; worker-src 'none'; webrtc 'block'; object-src 'none'; font-src 'none'; media-src 'none'; img-src data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
        let home = FakeFollowed()
        var runningPage = publishedPage(latestHTML: untrustedHTML)
        runningPage.scriptedPolicy = scriptedPolicy
        home.beads["yd-report"] = runningPage
        home.blobs[sha256Hex(untrustedHTML)] = untrustedHTML
        home.publishedPages = [
            PageRow(id: "yd-report", title: "Weekly summary", originator: "jo", version: 2,
                    publishedAt: "2026-10-08T09:30:00Z", author: "yardmaster", shared: true),
            PageRow(id: "yd-plan", title: "The winter timetable", version: 1,
                    publishedAt: "2026-10-07T09:30:00Z", author: "signalman"),
        ]
        let dir = ProcessInfo.processInfo.environment["PAGES_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("pages-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try await renderOutsideLinks(scene: scene, to: dir)
        try await renderFilms(scene: scene, to: dir, scriptedPolicy: scriptedPolicy)
        for (style, word) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
            // The list is the root of the Pages tab's own stack, the fourth
            // of the tabs, with the demo yard's page in it: the one yard
            // whose models are all to hand here.
            demo.nav.place = .pages
            try await renderScreenshot(
                DemoTabs(demo: demo, onLeave: {}), scene: scene, size: CGSize(width: 402, height: 874),
                style: style, to: dir.appendingPathComponent("pages-tabs-\(word).png")
            ) { root in
                try await self.seeWords(
                    ["Crew", "Decide", "Lines", "Pages", "Weekend timetable"], in: try XCTUnwrap(root.window))
            }
            try await renderScreenshot(
                NavigationStack {
                    PageView(model: PagesModel(followers: demo.line.followers), route: demoRoute, openBead: { _ in })
                }, scene: scene, size: CGSize(width: 402, height: 874), style: style,
                to: dir.appendingPathComponent("page-view-\(word).png")
            ) { root in
                let web = try await self.loadedPage(in: root)
                try await self.captureWebContent(web)
            }
            try await renderScreenshot(
                NavigationStack {
                    PageView(model: PagesModel(followers: { ["": home] }), route: PageRoute(yard: "", bead: "yd-report"), openBead: { _ in })
                },
                scene: scene, size: CGSize(width: 402, height: 874), style: style,
                to: dir.appendingPathComponent("page-running-\(word).png")
            ) { root in
                let web = try await self.loadedPage(in: root)
                XCTAssertTrue(web.configuration.defaultWebpagePreferences.allowsContentJavaScript)
                XCTAssertEqual(web.configuration.userContentController.userScripts.count, 0)
                XCTAssertFalse(web.configuration.websiteDataStore.isPersistent)
                XCTAssertEqual(web.url?.scheme, "footplate-page")
                let ran = try await web.evaluateJavaScript("document.body.innerText.includes('SCRIPT RAN')")
                XCTAssertEqual(ran as? Bool, true)
                try await self.captureWebContent(web, withInlineImage: true)
            }
            // The full-screen page has no pull of its own, so a sheet over it
            // reads the page again when it opens and on a pull. A read that
            // fails leaves the page, its words and a half-written comment, and
            // says why.
            var commentsPage = publishedPage(latestHTML: untrustedHTML)
            commentsPage.scriptedPolicy = scriptedPolicy
            home.beads["yd-report"] = commentsPage
            let sheetModel = PagesModel(followers: { ["": home] })
            try await renderScreenshot(
                NavigationStack {
                    PageView(model: sheetModel, route: PageRoute(yard: "", bead: "yd-report"), openBead: { _ in })
                }, scene: scene, size: CGSize(width: 402, height: 874), style: style,
                to: dir.appendingPathComponent("page-comments-\(word).png")
            ) { root in
                _ = try await self.loadedPage(in: root)
                home.beads["yd-report"]?.notes.append(
                    BeadNote(seq: 100, author: "jo", text: "Posted before.", at: "2026-10-08T10:30:00Z"))
                XCTAssertFalse(sheetModel.comments.contains { $0.text == "Posted before." }, "the open page has not read it")
                try self.pressComments(in: root)
                try await self.until("the sheet's read as it opens") { sheetModel.comments.last?.text == "Posted before." }
                sheetModel.draft = "Half written."
                home.beads["yd-report"]?.notes.append(
                    BeadNote(seq: 101, author: "jo", text: "Posted after.", at: "2026-10-08T10:31:00Z"))
                try await self.pull(in: root)
                try await self.until("the pull's read") { sheetModel.comments.last?.text == "Posted after." }
                home.beadRefuse = .away
                try await self.pull(in: root)
                try await self.until("the failed pull's reason") { sheetModel.pageError != nil }
                home.beadRefuse = nil
                XCTAssertNotNil(sheetModel.page, "a failed read keeps the page")
                XCTAssertNotNil(self.webView(in: try XCTUnwrap(root.window)), "the page stays full screen")
                XCTAssertEqual(sheetModel.draft, "Half written.", "a read keeps a half-written comment")
                try await self.seeWords(
                    ["Posted before.", "Posted after.", "Half written.", "the yard is away"],
                    in: try XCTUnwrap(root.window))
            }
            // A pull of the page itself that fails says why above the page,
            // which moves down for it: the line hides none of the page. A
            // pull that succeeds takes the line away.
            let pulledModel = PagesModel(followers: { ["": home] })
            try await renderScreenshot(
                NavigationStack {
                    PageView(model: pulledModel, route: PageRoute(yard: "", bead: "yd-report"), openBead: { _ in })
                }, scene: scene, size: CGSize(width: 402, height: 874), style: style,
                to: dir.appendingPathComponent("page-pull-failed-\(word).png")
            ) { root in
                let web = try await self.loadedPage(in: root)
                let top = web.convert(web.bounds, to: nil).minY
                let pull = try XCTUnwrap(web.scrollView.refreshControl, "the page has no pull")
                home.beadRefuse = .away
                pull.sendActions(for: .valueChanged)
                try await self.until("the line above the page") { web.convert(web.bounds, to: nil).minY > top }
                try await self.seeWords(["the yard is away"], in: try XCTUnwrap(root.window))
                XCTAssertTrue(self.webView(in: try XCTUnwrap(root.window)) === web, "the page is not made again")
                home.beadRefuse = nil
                pull.sendActions(for: .valueChanged)
                try await self.until("the line gone") { web.convert(web.bounds, to: nil).minY == top }
            }
        }
    }

    /// The Outside links sheet (footplate-ios-aad0) with no link, with two and
    /// the form, one link with an address and one without, at the largest text
    /// size too; and with an address of 85 characters just made, whole at that
    /// size with every button under and over it, on a yard that lists it again
    /// and on one that does not. The sheet's own content, in a bar as the sheet
    /// frames it; the menu that opens it, and the rows' Copy pressed, are the UI
    /// test's to see (`PageScreenTests`).
    private func renderOutsideLinks(scene: UIWindowScene, to dir: URL) async throws {
        let route = PageRoute(yard: "", bead: "yd-report")
        let address = "https://p-12.south-jo-k7qm2xpd.yardr.site/Qm7xK2vR9tL4-Nf8sW1yB6_cH3jD5gA0pE2uZ4oT8iC"
        XCTAssertEqual(address.count, 85)
        let day = 24 * 3600.0
        let later = ISO8601DateFormatter().string(from: Date().addingTimeInterval(7 * day))
        let follows = OutsideLink(id: "3f9a1c02", page: route.bead, expires: later, by: "jo", address: address)
        // As a link made before the yard kept addresses is listed, and every
        // link by an older yard.
        let alone = OutsideLink(id: "5d3a9f12", page: route.bead, version: 1, expires: later, by: "yardmaster")
        var older = follows
        older.address = nil

        func opened(_ links: [OutsideLink], made: OutsideLink? = nil) async -> PagesModel {
            let home = FakeFollowed()
            home.beads[route.bead] = publishedPage()
            home.linksAnswer = links
            home.madeAnswered = MadeOutsideLink(link: made ?? older, address: address)
            let model = PagesModel(followers: { ["": home] })
            await model.open(route)
            return model
        }
        func times(_ words: String, in read: String) -> Int {
            read.components(separatedBy: words).count - 1
        }
        func shot(_ model: PagesModel, _ name: String, style: UIUserInterfaceStyle,
                  size: DynamicTypeSize = .large, height: CGFloat = 874) async throws -> String {
            let picture = try await renderScreenshot(
                NavigationStack {
                    ScrollView {
                        PageOutsideLinks(model: model).padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .navigationTitle("Outside links")
                    .navigationBarTitleDisplayMode(.inline)
                }
                .foregroundStyle(ThemeColor.textPrimary.color)
                .environment(\.dynamicTypeSize, size)
                // The app's scene says it is in front; a test's controller has none.
                .environment(\.scenePhase, .active),
                scene: scene, size: CGSize(width: 402, height: height), style: style,
                to: dir.appendingPathComponent("links-\(name).png")
            )
            // A sentence that wraps is read line by line.
            return try words(in: picture).replacingOccurrences(of: "\n", with: " ")
        }

        for (style, look) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
            let empty = try await shot(await opened([]), "none-\(look)", style: style)
            XCTAssertTrue(empty.contains("No link stands."), empty)
            let two = try await shot(await opened([follows, alone]), "two-\(look)", style: style)
            for said in ["Follows the current version", "Version 1 alone", "until ", "Take back",
                         "The current version, and later ones", "30 days", "Make a link",
                         "Anyone who has the address can read the page"] {
                XCTAssertTrue(two.contains(said), "\(said): \(two)")
            }
            // The link with an address has Copy beside Take back, the other
            // Take back alone, and neither draws an address.
            XCTAssertEqual(times("Copy", in: two), 1, two)
            XCTAssertEqual(times("Take back", in: two), 2, two)
            XCTAssertFalse(two.contains("yardr.site"), two)
            // At the largest text the buttons stand under the words.
            let large = try await shot(await opened([follows, alone]), "two-largest-\(look)", style: style,
                                       size: .accessibility5, height: 2600)
                .split(whereSeparator: \.isWhitespace).joined()
            XCTAssertEqual(times("Copy", in: large), 1, large)
            XCTAssertEqual(times("Takeback", in: large), 2, large)
            // A yard that lists the address of the link just made says nothing
            // over it at the sheet's head, and the link's row has Copy.
            let kept = await opened([], made: follows)
            await kept.makeLink()
            let told = try await shot(kept, "made-kept-\(look)", style: style)
                .split(whereSeparator: \.isWhitespace).joined()
            XCTAssertFalse(told.contains("shownthisonce"), told)
            XCTAssertEqual(times("Copy", in: told), 2, told)
            XCTAssertTrue(told.contains("CopyShare"), told)
            // The largest text stands taller than the screen. A window over some
            // 2700 points, 8192 pixels on this screen, draws blank.
            for (size, name, height) in [(DynamicTypeSize.large, "made-\(look)", CGFloat(874)),
                                         (.accessibility5, "made-largest-\(look)", 2600)] {
                let model = await opened([])
                await model.makeLink()
                XCTAssertNotNil(model.made, name)
                let read = try await shot(model, name, style: style, size: size, height: height)
                    .split(whereSeparator: \.isWhitespace).joined()
                // What stands between the line over the address and Copy.
                guard let over = read.range(of: "now."),
                      let under = read.range(of: "Copy", range: over.upperBound..<read.endIndex) else {
                    XCTFail("\(name): no address and no Copy on the screen: \(read)")
                    continue
                }
                let drawn = read[over.upperBound..<under.lowerBound]
                // Vision misreads single glyphs of a mono face, as in the code
                // card's shot: the address is held to its length and to all but
                // a tenth of its characters.
                XCTAssertEqual(drawn.count, address.count, "\(name): not the address whole: \(drawn)")
                XCTAssertLessThanOrEqual(zip(drawn, address).filter { $0.0 != $0.1 }.count, address.count / 10,
                                         "\(name): \(drawn)")
                for words in ["CopyShare", "Takeback", "Thecurrentversion,andlaterones", "Makealink"] {
                    XCTAssertTrue(read.contains(words), "\(name): no \(words): \(read)")
                }
            }
        }

        // A version with no HTML file swaps the page's layout, and the address
        // stays: the person has not left the page.
        let home = FakeFollowed()
        let html = Data("<p>Departures</p>".utf8)
        home.beads[route.bead] = publishedPage(latestHTML: html)
        home.blobs[sha256Hex(html)] = html
        home.beads[route.bead]?.notes.append(BeadNote(seq: 9, files: [
            BlobRef(hash: String(repeating: "d", count: 64), kind: "text/plain", bytes: 24, name: "times.txt"),
        ]))
        home.madeAnswered = MadeOutsideLink(link: follows, address: address)
        let swapped = PagesModel(followers: { ["": home] })
        _ = try await renderScreenshot(
            NavigationStack { PageView(model: swapped, route: route, openBead: { _ in }) },
            scene: scene, size: CGSize(width: 402, height: 874), style: .light,
            to: dir.appendingPathComponent("links-swap.png")
        ) { root in
            try await waitFor("the page to be read") { swapped.read }
            await swapped.makeLink()
            XCTAssertNotNil(swapped.made)
            // The full-screen layout and its web view, then the list again.
            swapped.select(1)
            _ = try await self.loadedPage(in: root)
            XCTAssertNotNil(swapped.made, "a version with HTML shown")
            swapped.select(2)
            try await waitFor("the list") { self.webView(in: root.window ?? root) == nil }
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertNotNil(swapped.made, "a version with none shown")
        }
    }

    /// A version's films (footplate-ios-pn98), which the page's own players
    /// cannot play: the line over the page, the Films sheet that a link of the
    /// page to one of them opens, with their rows and no picture, and neither on
    /// a version that has none. The page is one the yard lets run scripts, so
    /// that the test can click its link, which WebKit takes as a link followed,
    /// as a finger's tap is.
    private func renderFilms(scene: UIWindowScene, to dir: URL, scriptedPolicy: String) async throws {
        let html = Data("""
        <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
        <style>:root { color-scheme: light dark; } body { margin: 20px; font: 17px/1.5 system-ui; }
        video { width: 100%; aspect-ratio: 16 / 9; }</style></head>
        <body><h1>The last trains</h1><video controls src="night%20service.mp4"></video>
        <p><a id="night" href="night%20service.mp4" download>Night service</a></p></body></html>
        """.utf8)
        let plain = Data("<!doctype html><h1>The timetable</h1>".utf8)
        let route = PageRoute(yard: "", bead: "yd-report")
        let home = FakeFollowed()
        var page = publishedPage(firstHTML: plain, latestHTML: html)
        page.scriptedPolicy = scriptedPolicy
        page.notes[2].files = [
            page.notes[2].files[0],
            BlobRef(hash: sha256Hex(Data("night".utf8)), kind: "video/mp4", bytes: 2_990_000, name: "night service.mp4"),
            BlobRef(hash: sha256Hex(Data("platform".utf8)), kind: "image/png", bytes: 42, name: "platform.png"),
            BlobRef(hash: sha256Hex(Data("day".utf8)), kind: "video/mp4", bytes: 5_557_452, name: "day.mp4"),
        ]
        home.beads[route.bead] = page
        home.blobs[sha256Hex(html)] = html
        home.blobs[sha256Hex(plain)] = plain

        func view(_ model: PagesModel) -> some View {
            NavigationStack { PageView(model: model, route: route, openBead: { _ in }) }.environment(Films())
        }
        func sheet(of root: UIView) -> UIViewController? { root.window?.rootViewController?.presentedViewController }

        for (style, look) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
            let size = CGSize(width: 402, height: 874)
            try await renderScreenshot(
                view(PagesModel(followers: { ["": home] })), scene: scene, size: size, style: style,
                to: dir.appendingPathComponent("films-line-\(look).png")
            ) { root in
                let web = try await self.loadedPage(in: root)
                try await self.seeWords(["2 films. Play them here."], in: try XCTUnwrap(root.window))
                try await self.captureWebContent(web)
            }
            try await renderScreenshot(
                view(PagesModel(followers: { ["": home] })), scene: scene, size: size, style: style,
                to: dir.appendingPathComponent("films-sheet-\(look).png")
            ) { root in
                let web = try await self.loadedPage(in: root)
                _ = try await web.evaluateJavaScript("document.getElementById('night').click()")
                let read = try await self.seeWords(
                    ["Films", "night service.mp4", "day.mp4", "Play"], in: try XCTUnwrap(root.window))
                XCTAssertFalse(read.contains("platform"), "no picture: \(read)")
                XCTAssertNotNil(sheet(of: root))
            }
        }

        // A version picked with no film closes the sheet, and has no line.
        let picked = PagesModel(followers: { ["": home] })
        try await renderScreenshot(
            view(picked), scene: scene, size: CGSize(width: 402, height: 874), style: .light,
            to: dir.appendingPathComponent("films-none.png")
        ) { root in
            let web = try await self.loadedPage(in: root)
            _ = try await web.evaluateJavaScript("document.getElementById('night').click()")
            try await self.until("the sheet") { sheet(of: root) != nil }
            picked.select(0)
            try await self.until("the sheet gone") { sheet(of: root) == nil }
            try await self.captureWebContent(try await self.loadedPage(in: root))
            let read = try await self.seeWords(["The timetable"], in: try XCTUnwrap(root.window))
            XCTAssertFalse(read.localizedCaseInsensitiveContains("film"), read)
        }
    }

    /// Waits until the window, sheet and all, shows each of `said`: SwiftUI
    /// draws a change some time after the model holds it. Answers what it read.
    @discardableResult
    private func seeWords(_ said: [String], in window: UIWindow) async throws -> String {
        let deadline = ContinuousClock.now + .seconds(30)
        var seen = ""
        while ContinuousClock.now < deadline {
            seen = try words(in: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            })
            if said.allSatisfy({ seen.localizedCaseInsensitiveContains($0) }) { return seen }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("the window does not show all of \(said):\n\(seen)")
        return seen
    }

    /// Presses the bar's comments button. SwiftUI gives a plain toolbar
    /// button a target and an action, and the menu beside it neither.
    private func pressComments(in root: UIView) throws {
        let bar = try XCTUnwrap(
            firstView(in: try XCTUnwrap(root.window), of: UINavigationBar.self) { _ in true }, "no navigation bar")
        let items = (bar.topItem?.rightBarButtonItems ?? [])
            + (bar.topItem?.trailingItemGroups.flatMap(\.barButtonItems) ?? [])
        let button = try XCTUnwrap(items.first { $0.action != nil }, "no comments button in the bar")
        XCTAssertTrue(UIApplication.shared.sendAction(
            try XCTUnwrap(button.action), to: button.target, from: button, for: nil))
    }

    /// Pulls the sheet, once it stands and its scroll view can be pulled:
    /// nothing else on this screen can. The sheet's read is often done while
    /// it is still coming up, and SwiftUI can drop a pull that comes then.
    private func pull(in root: UIView) async throws {
        let window = try XCTUnwrap(root.window)
        let sheet = try XCTUnwrap(window.rootViewController?.presentedViewController, "no sheet is up")
        try await until("the sheet to stand") { !sheet.isBeingPresented && sheet.transitionCoordinator == nil }
        var control: UIRefreshControl?
        try await until("the sheet's pull") {
            control = self.firstView(in: window, of: UIScrollView.self) { $0.refreshControl != nil }?.refreshControl
            return control != nil
        }
        try XCTUnwrap(control).sendActions(for: .valueChanged)
    }

    private func firstView<V: UIView>(in view: UIView, of type: V.Type, where match: (V) -> Bool) -> V? {
        if let found = view as? V, match(found) { return found }
        for sub in view.subviews {
            if let found = firstView(in: sub, of: type, where: match) { return found }
        }
        return nil
    }

    private func until(_ what: String, _ done: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !done() {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what)")
                throw TestTimeout(what: what)
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private func loadedPage(in root: UIView) async throws -> WKWebView {
        let deadline = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < deadline {
            if let web = webView(in: root.window ?? root) {
                if web.url?.scheme == "footplate-page",
                   !web.isLoading, web.estimatedProgress == 1 {
                    return web
                }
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
