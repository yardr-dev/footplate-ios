@testable import Footplate
import SwiftUI
import UIKit
import WebKit
import XCTest

/// A board in the page view (footplate-ios-wcqx): it opens zoomed out to its
/// width, the reader's zoom stands after that, and a marked frame is scrolled
/// to as it opens.
@MainActor
final class BoardFitTests: XCTestCase {
    func testTheFitIsTheWholeWidthAndNeverPastOneToOne() {
        XCTAssertEqual(boardFit(page: 1560, view: 390), 0.25)
        XCTAssertEqual(boardFit(page: 390, view: 390), 1)
        XCTAssertEqual(boardFit(page: 200, view: 390), 1, "a board narrower than the view stands at 1 to 1")
        XCTAssertNil(boardFit(page: 0, view: 390))
        XCTAssertNil(boardFit(page: 1560, view: 0))
    }

    /// The default board frame's layout, four lanes down and three frames
    /// across: 1298 by 3584 points at 1 to 1, so WebKit's own smallest scale,
    /// which fills the view's height, stops short of the whole width.
    private static let board: String = {
        let lanes = (1...4).map { lane in
            let frames = (1...(lane == 1 ? 3 : 1)).map { "<section class=\"frame\" id=\"f\(lane)-\($0)\">\(lane).\($0)</section>" }
            return "<section class=\"lane\">\(frames.joined())</section>"
        }.joined()
        return """
        <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>body{margin:0}.board{display:grid;gap:48px;width:max-content;min-width:100%;padding:32px;box-sizing:border-box}
        .lane{display:flex;gap:32px}.frame{flex:none;width:390px;height:844px;outline:1px solid gray}</style></head>
        <body><main class="board">\(lanes)</main></body></html>
        """
    }()

    func testABoardOpensFittedToItsWidthAndKeepsTheReadersZoom() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.ignoresViewportScaleLimits = true
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: configuration)
        let window = try window(showing: web)
        defer { window.isHidden = true }
        let fit = BoardFit()
        fit.attach(web)
        web.loadHTMLString(Self.board, baseURL: nil)
        let scroll = web.scrollView
        try await until("open, fitted to the whole width", web) {
            !fit.opening && abs($0.zoomScale - 390 / 1298) < 0.002 && abs($0.contentSize.width - 390) < 1
        }

        // The reader's zoom stands, and they can zoom back out to the whole
        // width, which WebKit alone would stop short of.
        scroll.setZoomScale(2, animated: false)
        try await until("zoomed in, laid out", web) { abs($0.contentSize.width - 2 * 1298) < 2 }
        XCTAssertEqual(scroll.zoomScale, 2)
        scroll.setZoomScale(0.01, animated: false)
        XCTAssertEqual(scroll.zoomScale, 390 / 1298, accuracy: 0.002)
        // WebKit sets its own smallest scale at every layout, in the middle of
        // a pinch too, and the fit's is back before the pinch can end there.
        scroll.minimumZoomScale = 0.9
        XCTAssertEqual(scroll.minimumZoomScale, 390 / 1298, accuracy: 0.002)

        // Read again from the top, as after its process died, it opens fitted.
        scroll.setZoomScale(2, animated: false)
        fit.reset()
        web.loadHTMLString(Self.board, baseURL: nil)
        try await until("fitted again", web) { abs($0.zoomScale - 390 / 1298) < 0.002 }
    }

    /// The same board through the page view: fitted, its frame marked by a
    /// comment in view, and zoomable whatever its viewport line says. A pull
    /// (footplate-ios-s9hd) asks for the page again, its spinner standing until
    /// that returns, and leaves the board fitted.
    func testAMarkedFrameIsInViewAsABoardOpens() async throws {
        var pulls = 0
        var out: CheckedContinuation<Void, Never>?
        let (window, web) = try await shown(kind: "board", anchor: "f4-1") {
            pulls += 1
            await withCheckedContinuation { out = $0 }
        }
        defer { window.isHidden = true }
        // The fourth lane's frame stands 2708 points down the page, past the
        // view at the fit.
        try await until("fitted, at the marked frame", web) {
            let top = 2708 * $0.zoomScale
            return abs($0.zoomScale - 390 / 1298) < 0.002 && $0.contentOffset.y > 100
                && top >= $0.contentOffset.y && top < $0.contentOffset.y + $0.bounds.height
        }
        XCTAssertGreaterThan(web.scrollView.maximumZoomScale, 1)

        let control = try XCTUnwrap(web.scrollView.refreshControl)
        control.beginRefreshing()
        control.sendActions(for: .valueChanged)
        try await until("asked for again", web) { _ in out != nil }
        XCTAssertTrue(control.isRefreshing)
        out?.resume()
        try await until("the spinner gone, fitted still", web) {
            !control.isRefreshing && abs($0.zoomScale - 390 / 1298) < 0.002
        }
        XCTAssertEqual(pulls, 1)
    }

    func testADocumentIsNotFitted() async throws {
        let (window, web) = try await shown(kind: "")
        defer { window.isHidden = true }
        try await until("laid out", web) { abs($0.contentSize.width - 1298) < 1 }
        XCTAssertEqual(web.scrollView.zoomScale, 1)
        XCTAssertNil(web.scrollView.refreshControl, "nothing to pull for")
    }

    /// The board in the page view's own web view, in a window of a phone's size.
    private func shown(
        kind: String, anchor: String? = nil, pull: (@MainActor () async -> Void)? = nil
    ) async throws -> (UIWindow, WKWebView) {
        let html = Self.board
        let scene = try scene()
        let file = BlobRef(hash: sha256Hex(Data(html.utf8)), kind: "text/html", pageKind: kind)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = UIHostingController(
            rootView: PageHTML(file: file, fill: true, anchor: anchor, pull: pull) { html }.ignoresSafeArea())
        window.makeKeyAndVisible()
        func web(in view: UIView) -> WKWebView? {
            (view as? WKWebView) ?? view.subviews.lazy.compactMap(web(in:)).first
        }
        let deadline = ContinuousClock.now + .seconds(30)
        while ContinuousClock.now < deadline {
            if let found = web(in: window) { return (window, found) }
            try await Task.sleep(for: .milliseconds(20))
        }
        window.isHidden = true
        throw TestTimeout(what: "the page's web view")
    }

    private func scene() throws -> UIWindowScene {
        try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    }

    private func window(showing web: WKWebView) throws -> UIWindow {
        let window = UIWindow(windowScene: try scene())
        window.frame = web.frame
        let host = UIViewController()
        host.view.addSubview(web)
        window.rootViewController = host
        window.makeKeyAndVisible()
        return window
    }

    private func until(_ what: String, _ web: WKWebView, _ met: (UIScrollView) -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while ContinuousClock.now < deadline {
            if met(web.scrollView) { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        let scroll = web.scrollView
        XCTFail("not \(what): zoom \(scroll.zoomScale) of \(scroll.minimumZoomScale)...\(scroll.maximumZoomScale), content \(scroll.contentSize), offset \(scroll.contentOffset), bounds \(scroll.bounds.size)")
    }
}
