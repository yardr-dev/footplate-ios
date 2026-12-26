@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// The Screen on a phone, drawn from the recordings of live panes: upright,
// turned, with the pane's cursor, and once with its text shrunk until all its
// columns fit, a size this test sets and the app never has. `SCREEN_SHOTS_DIR`
// keeps the pictures. The gate's simulator draws every emoji as a small box,
// whatever the font.

@MainActor
final class SessionScreenScreenshotTests: XCTestCase {
    private let phone = CGSize(width: 402, height: 874)

    private func scroll(in view: UIView) -> PaneScrollView? {
        (view as? PaneScrollView) ?? view.subviews.lazy.compactMap { self.scroll(in: $0) }.first
    }

    func testTheScreenOfALivePane() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let yard = FakeFollowed()
        let model = ScreenModel(followers: { ["": yard] })
        defer { model.close() }
        let deadline = ContinuousClock.now + .seconds(20)
        func drawn() -> PaneScreen? {
            if case .here(let screen) = model.shown { return screen }
            return nil
        }
        /// Follows the recording to its end, which reads `last` somewhere.
        func follow(_ recording: String, to last: String) async throws -> PaneScreen {
            let (lines, sender) = AsyncThrowingStream<ScreenLine, Error>.makeStream()
            yard.screenAnswers = [.success(lines)]
            model.open(yard: "", session: "yardmaster")
            for line in try paneRecording(recording).lines {
                sender.yield(ScreenLine(at: 0, frame: line.frame, full: line.full, cols: line.cols, rows: line.rows))
            }
            while drawn()?.plain.contains(where: { $0.contains(last) }) != true, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            return try XCTUnwrap(drawn())
        }
        let screen = try await follow("claude", to: "retrying in 8s")
        XCTAssertEqual(screen.width, 119)

        let dir = ProcessInfo.processInfo.environment["SCREEN_SHOTS_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("screen-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var font = paneFont()
        func shot(_ name: String, _ size: CGSize, look: UIUserInterfaceStyle = .dark, _ check: @escaping (PaneScrollView) async throws -> Void) async throws -> UIImage {
            try await renderScreenshot(
                SessionScreenView(model: model, session: "yardmaster", font: font), scene: scene, size: size, style: look,
                to: dir.appendingPathComponent("\(name).png")
            ) { view in
                while self.scroll(in: view)?.contentSize.height ?? 0 == 0, ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(20))
                }
                try await Task.sleep(for: .milliseconds(300))
                try await check(try XCTUnwrap(self.scroll(in: view)))
            }
        }

        var columnsUpright: CGFloat = 0
        let upright = try await shot("screen-upright", phone) { pane in
            // It opens at the pane's bottom left, and is wider than the phone.
            XCTAssertEqual(pane.contentOffset.x, -PaneScrollView.margin, accuracy: 1)
            XCTAssertEqual(pane.contentOffset.y, max(-PaneScrollView.margin, pane.contentSize.height + PaneScrollView.margin - pane.bounds.height), accuracy: 1)
            XCTAssertGreaterThan(pane.contentSize.width, pane.bounds.width)
            XCTAssertTrue(pane.accessibilityLabel?.contains("Signals at the east junction") == true)
            columnsUpright = pane.bounds.width
        }
        let read = try words(in: upright)
        XCTAssertTrue(read.contains("yardmaster"), read)
        XCTAssertTrue(read.contains("Watching live. Keys go nowhere"), read)
        XCTAssertTrue(read.contains("home signal stands"), read)
        // Dark in the light look too.
        let light = try await shot("screen-upright-light", phone, look: .light) { _ in }
        XCTAssertEqual(try words(in: light), read)
        _ = try await shot("screen-turned", CGSize(width: phone.height, height: phone.width)) { pane in
            XCTAssertGreaterThan(pane.bounds.width, columnsUpright)
            XCTAssertEqual(pane.contentOffset.y, pane.contentSize.height + PaneScrollView.margin - pane.bounds.height, accuracy: 1)
        }
        // For mckean's eyes alone: what all the columns at once would be.
        font = font.withSize(font.pointSize * (phone.width - 2 * PaneScrollView.margin) / (CGFloat(screen.width) * ("0" as NSString).size(withAttributes: [.font: font]).width))
        _ = try await shot("screen-shrunk", phone) { pane in
            XCTAssertLessThanOrEqual(pane.contentSize.width, pane.bounds.width)
        }
        font = paneFont()
        let cursor = try await follow("muse", to: "Read signals.txt").cursor
        XCTAssertNotNil(cursor)
        _ = try await shot("screen-cursor", phone) { _ in }
    }

    /// The reader at the foot stays there as the pane grows and as the phone
    /// is turned; one who scrolled up is left where they are.
    func testAReaderKeepsTheirPlace() {
        func pane(_ rows: Int) -> PaneScreen {
            PaneScreen(rows: Array(repeating: [PaneCell(text: "x")], count: rows), width: 200)
        }
        let view = PaneScrollView()
        let font = paneFont()
        func foot() -> CGFloat { view.contentSize.height + PaneScrollView.margin - view.bounds.height }
        view.show(pane(100), font: font)
        view.frame = CGRect(x: 0, y: 0, width: 400, height: 700)
        view.layoutIfNeeded()
        XCTAssertEqual(view.contentOffset, CGPoint(x: -PaneScrollView.margin, y: foot()))
        view.show(pane(120), font: font)
        XCTAssertEqual(view.contentOffset.y, foot())
        view.frame = CGRect(x: 0, y: 0, width: 800, height: 300)
        view.layoutIfNeeded()
        XCTAssertEqual(view.contentOffset.y, foot())
        view.contentOffset = CGPoint(x: 90, y: 100)
        view.show(pane(130), font: font)
        view.frame = CGRect(x: 0, y: 0, width: 400, height: 700)
        view.layoutIfNeeded()
        XCTAssertEqual(view.contentOffset, CGPoint(x: 90, y: 100))
    }

    /// Two runs on one ground meet with no seam between them, though a column
    /// is no whole number of pixels.
    func testRunsOnOneGroundMeetWithoutASeam() throws {
        let canvas = PaneCanvas()
        let ground = PaneColor.rgb(50, 60, 70)
        canvas.screen = PaneScreen(
            rows: [(0..<20).map { PaneCell(style: PaneStyle(bold: $0 % 2 == 0, bg: ground)) }], width: 20
        )
        let size = CGSize(width: (20 * canvas.cell.width).rounded(.down) - 1, height: canvas.cell.height)
        canvas.frame = CGRect(origin: .zero, size: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.preferredRange = .standard
        let image = try XCTUnwrap(UIGraphicsImageRenderer(size: size, format: format).image { _ in canvas.draw(canvas.bounds) }.cgImage)
        XCTAssertNotEqual((canvas.cell.width * 3).truncatingRemainder(dividingBy: 1), 0, "the case this is for")
        let data = try XCTUnwrap(image.dataProvider?.data as Data?)
        let start = image.height / 2 * image.bytesPerRow
        let pixels = Set((0..<image.width).map { data.subdata(in: (start + $0 * 4)..<(start + $0 * 4 + 4)) })
        XCTAssertEqual(pixels.count, 1)
    }
}
