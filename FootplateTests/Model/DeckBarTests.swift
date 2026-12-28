@testable import Footplate
import PDFKit
import SwiftUI
import UIKit
import WebKit
import XCTest

/// A deck in the page view (footplate-ios-8w1m): the bar's arithmetic, what a
/// touch on a presented slide asks, and the deck over the page view's own web
/// view, on a small page of `100dvh` sections.
@MainActor
final class DeckBarTests: XCTestCase {
    func testSlidesAreCountedAndFoundInBands() {
        XCTAssertEqual(deckCount(content: 1800, band: 600), 3)
        XCTAssertEqual(deckCount(content: 1799.6, band: 600), 3, "rounded")
        XCTAssertEqual(deckCount(content: 1800.4, band: 600), 3, "rounded")
        XCTAssertEqual(deckCount(content: 1800, band: 0), 0, "no band")
        XCTAssertEqual(deckCount(content: 0, band: 600), 0, "the content's height is not known yet")

        XCTAssertEqual(deckSlide(offset: 0, band: 600, count: 3), 1)
        XCTAssertEqual(deckSlide(offset: 899, band: 600, count: 3), 2, "rounded to the nearer slide")
        XCTAssertEqual(deckSlide(offset: 901, band: 600, count: 3), 3)
        XCTAssertEqual(deckSlide(offset: 1200, band: 600, count: 3), 3, "the last slide")
        XCTAssertEqual(deckSlide(offset: 1900, band: 600, count: 3), 3, "held to the deck")
        XCTAssertEqual(deckSlide(offset: -60, band: 600, count: 3), 1, "a bounce over the top")
        XCTAssertEqual(deckSlide(offset: 600, band: 0, count: 3), 0)
        XCTAssertEqual(deckSlide(offset: 600, band: 600, count: 0), 0)
    }

    func testATapStepsByItsThirdAndASwipeByItsWay() {
        func touch(_ x: CGFloat, _ y: CGFloat, by dx: CGFloat = 0, _ dy: CGFloat = 0) -> DeckTouch {
            deckTouch(from: CGPoint(x: x, y: y), to: CGPoint(x: x + dx, y: y + dy), width: 900)
        }
        XCTAssertEqual(touch(40, 200), .back)
        XCTAssertEqual(touch(299, 200), .back)
        XCTAssertEqual(touch(450, 200), .middle)
        XCTAssertEqual(touch(601, 200), .forward)
        XCTAssertEqual(touch(860, 200), .forward)
        XCTAssertEqual(touch(40, 200, by: 6, 6), .back, "a finger that moved a little still taps")
        // A swipe goes by its way, wherever it starts and however far.
        XCTAssertEqual(touch(40, 200, by: -120), .forward, "left")
        XCTAssertEqual(touch(860, 200, by: 120), .back, "right")
        XCTAssertEqual(touch(450, 300, by: 10, -900), .forward, "up")
        XCTAssertEqual(touch(450, 100, by: -10, 900), .back, "down")
    }

    /// The page stands the orientations the project lists, and landscape alone
    /// while a deck is presented; the screen stays lit for it, and both go back.
    func testPresentTurnsToLandscapeAndPutsBackWhatItChanged() {
        let delegate = PushAppDelegate()
        let listed = Bundle.main.object(forInfoDictionaryKey: "UISupportedInterfaceOrientations") as? [String] ?? []
        let masks: [String: UIInterfaceOrientationMask] = [
            "UIInterfaceOrientationPortrait": .portrait,
            "UIInterfaceOrientationPortraitUpsideDown": .portraitUpsideDown,
            "UIInterfaceOrientationLandscapeLeft": .landscapeLeft,
            "UIInterfaceOrientationLandscapeRight": .landscapeRight,
        ]
        let project = listed.reduce(into: UIInterfaceOrientationMask()) { $0.formUnion(masks[$1] ?? []) }
        XCTAssertEqual(delegate.application(UIApplication.shared, supportedInterfaceOrientationsFor: nil), project)

        let lit = UIApplication.shared.isIdleTimerDisabled
        defer { UIApplication.shared.isIdleTimerDisabled = lit }
        let deck = Deck()
        deck.present()
        XCTAssertTrue(deck.presenting)
        XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)
        XCTAssertEqual(delegate.application(UIApplication.shared, supportedInterfaceOrientationsFor: nil), .landscape)
        deck.barShown = true
        deck.leave()
        XCTAssertFalse(deck.presenting)
        XCTAssertFalse(deck.barShown)
        XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
        XCTAssertEqual(delegate.application(UIApplication.shared, supportedInterfaceOrientationsFor: nil), project)
    }

    func testTheDeckStepsASlideKeepsItOverANewSizeAndPrintsASlideAPage() async throws {
        let deck = Deck()
        let (window, file) = try shown(deck, """
        section{height:100dvh;scroll-snap-align:start;scroll-snap-stop:always}
        @media print{section{height:56.25vw;break-after:page}}
        """)
        defer { window.isHidden = true }

        // Laid out whole: a part of the page counts three too, and WebKit's
        // first layout commit puts the offset back to the top.
        try await until("the deck of three, laid out", deck) {
            guard let scroll = $0.web?.scrollView else { return false }
            return $0.count == 3 && $0.web?.isLoading == false
                && abs(scroll.contentSize.height - 3 * scroll.bounds.height) < 1
        }
        let web = try XCTUnwrap(deck.web)
        XCTAssertEqual(web.scrollView.contentInsetAdjustmentBehavior, .never)
        XCTAssertEqual(deck.slide, 1)

        deck.step(1)
        deck.step(1)
        deck.step(-1)
        XCTAssertEqual(deck.slide, 2)
        try await until("resting on the second slide", deck) { self.rests($0, on: 2) }

        // A turn or Present is a new size: the slide stays, both ways.
        for size in [CGSize(width: 700, height: 390), CGSize(width: 390, height: 700)] {
            window.frame.size = size
            try await until("the second slide at \(size)", deck) {
                $0.held == nil && $0.web?.bounds.height == size.height && self.rests($0, on: 2)
            }
        }

        deck.step(1)
        deck.step(1)
        XCTAssertEqual(deck.slide, 3, "next on the last slide stays there")
        try await until("resting on the last slide", deck) { self.rests($0, on: 3) }

        let pdf = try XCTUnwrap(PDFDocument(data: try XCTUnwrap(deckPDF(web))))
        XCTAssertEqual(pdf.pageCount, 3, "a slide a page")
        XCTAssertEqual(pdf.page(at: 0)?.bounds(for: .mediaBox).size, CGSize(width: 1280, height: 720))

        // Save as PDF hands the share sheet a file, which goes when it closes.
        deck.savePDF(title: "Where/when")
        XCTAssertFalse(deck.pdfFailed)
        let saved = try XCTUnwrap(
            FileManager.default.contentsOfDirectory(at: savesFolder, includingPropertiesForKeys: nil)
                .map { $0.appendingPathComponent("Where-when.pdf") }
                .first { FileManager.default.fileExists(atPath: $0.path) }
        )
        let savedBytes = try Data(contentsOf: saved)
        XCTAssertEqual(saved.deletingLastPathComponent().lastPathComponent, sha256Hex(savedBytes))
        XCTAssertTrue(FileManager.default.fileExists(atPath: saved.path))
        try await until("the share sheet up", deck) { _ in
            window.rootViewController?.presentedViewController is UIActivityViewController
        }
        let sheet = try XCTUnwrap(window.rootViewController?.presentedViewController as? UIActivityViewController)
        sheet.completionWithItemsHandler?(nil, false, nil, nil)
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.path))
        sheet.dismiss(animated: false)

        // An opened picture uses the same presenter and leaves its exact bytes
        // under a picture extension until that sheet closes too.
        try await until("the PDF sheet dismissed", deck) { _ in
            window.rootViewController?.presentedViewController == nil
        }
        let pictureBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3])
        let pictureHash = sha256Hex(pictureBytes)
        sharePicture(ShownImage(hash: pictureHash, name: "shed.png", bytes: pictureBytes), over: web)
        let sharedPicture = savesFolder.appendingPathComponent(pictureHash).appendingPathComponent("shed.png")
        XCTAssertEqual(try Data(contentsOf: sharedPicture), pictureBytes)
        try await until("the picture share sheet up", deck) { _ in
            window.rootViewController?.presentedViewController is UIActivityViewController
        }
        let pictureSheet = try XCTUnwrap(window.rootViewController?.presentedViewController as? UIActivityViewController)
        pictureSheet.completionWithItemsHandler?(nil, false, nil, nil)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sharedPicture.path))
        pictureSheet.dismiss(animated: false)

        // A comment's slide (footplate-ios-wcqx): a deck read at its id opens
        // on it, the frame's snapping and the bar's number with it.
        window.isHidden = true
        let marked = Deck()
        let (second, _) = try shown(marked, """
        section{height:100dvh;scroll-snap-align:start;scroll-snap-stop:always}
        """, anchor: "s3")
        defer { second.isHidden = true }
        try await until("opened on the third slide", marked) {
            $0.web?.isLoading == false && self.rests($0, on: 3)
        }
    }

    /// Slides of a fixed height never fill a new band a whole number of times:
    /// the slide is let go all the same, and the number follows the page again.
    func testAPageThatNeverFitsItsBandIsNotHeldForGood() async throws {
        let deck = Deck()
        let (window, _) = try shown(deck, "section{height:500px}")
        defer { window.isHidden = true }
        try await until("the page, laid out", deck) {
            $0.web?.isLoading == false && $0.web?.scrollView.contentSize.height == 1500 && $0.slide == 1
        }
        deck.step(1)
        XCTAssertEqual(deck.slide, 2)

        window.frame.size = CGSize(width: 700, height: 390)
        try await until("held over the new size", deck) { $0.held == 2 }
        try await until("let go", deck) { $0.held == nil }
        let scroll = try XCTUnwrap(deck.web).scrollView
        scroll.setContentOffset(.zero, animated: false)
        try await until("the number follows the page", deck) { $0.slide == 1 }
    }

    /// A pull reads a deck again (footplate-ios-s9hd), and a presented deck has
    /// none. Presented before the web view is made, so that nothing turns.
    func testAPresentedDeckHasNoPull() async throws {
        let deck = Deck()
        let (window, _) = try shown(deck, "section{height:100dvh}") {}
        defer {
            deck.leave()
            window.isHidden = true
        }
        deck.present()
        try await until("the deck's web view", deck) { $0.web != nil }
        XCTAssertNil(deck.web?.scrollView.refreshControl)
        deck.leave()
        try await until("the pull back", deck) { $0.web?.scrollView.refreshControl != nil }
    }

    /// Three sections styled by `rules`, a deck in the page view's own web view,
    /// in a window of a phone's size.
    private func shown(
        _ deck: Deck, _ rules: String, anchor: String? = nil, pull: (@MainActor () async -> Void)? = nil
    ) throws -> (UIWindow, BlobRef) {
        let sections = (1...3).map { "<section id=\"s\($0)\">\($0)</section>" }.joined()
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
        <style>html{scroll-snap-type:y mandatory}body{margin:0}\(rules)</style></head>
        <body>\(sections)</body></html>
        """
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let file = BlobRef(hash: sha256Hex(Data(html.utf8)), kind: "text/html", pageKind: "deck")
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        // Past the safe area, so that the page is the window's size.
        window.rootViewController = UIHostingController(
            rootView: PageHTML(file: file, fill: true, deck: deck, anchor: anchor, pull: pull) { html }.ignoresSafeArea())
        window.makeKeyAndVisible()
        return (window, file)
    }

    private func rests(_ deck: Deck, on slide: Int) -> Bool {
        guard let scroll = deck.web?.scrollView else { return false }
        return deck.slide == slide && deck.count == 3
            && abs(scroll.contentOffset.y - CGFloat(slide - 1) * scroll.bounds.height) < 1
    }

    private func until(_ what: String, _ deck: Deck, _ met: (Deck) -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while ContinuousClock.now < deadline {
            if met(deck) { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("not \(what): slide \(deck.slide) of \(deck.count), offset \(deck.web?.scrollView.contentOffset.y ?? -1) in \(deck.web?.scrollView.bounds.height ?? -1) of \(deck.web?.scrollView.contentSize.height ?? -1)")
    }
}
