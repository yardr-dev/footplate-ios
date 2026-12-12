@testable import Footplate
import SwiftUI
import UIKit
import Vision
import XCTest

@MainActor
final class PageHTMLTests: XCTestCase {
    /// A published page's HTML file has no name. The failed state says what
    /// the file is, over the line that it cannot be shown. SwiftUI draws
    /// those lines without a UILabel, so the test reads the bitmap.
    func testAnUnnamedPageThatCannotBeShownSaysPage() async throws {
        let file = BlobRef(hash: String(repeating: "a", count: 64), kind: "text/html", bytes: 0)
        XCTAssertEqual(file.name, "")
        XCTAssertEqual(fileLine(file), "Page")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let hosting = UIHostingController(rootView: AnyView(
            PageHTML(file: file) { nil }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(20)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .background(ThemeColor.surfaceApp.color)
        ))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 200)
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        hosting.view.frame = window.bounds
        let deadline = ContinuousClock.now + .seconds(30)
        var seen = ""
        while ContinuousClock.now < deadline {
            hosting.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: hosting.view.bounds).image { _ in
                hosting.view.drawHierarchy(in: hosting.view.bounds, afterScreenUpdates: true)
            }
            seen = try read(image)
            if saysPage(seen) { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("unnamed page did not read Page over This page cannot be shown here:\n\(seen)")
    }

    private func saysPage(_ text: String) -> Bool {
        let folded = text.lowercased()
        let pages = folded.split(whereSeparator: { !$0.isLetter }).filter { $0 == "page" }
        return pages.count >= 2 && folded.contains("this page cannot be shown here")
    }

    private func read(_ image: UIImage) throws -> String {
        guard let bitmap = image.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let handler = VNImageRequestHandler(cgImage: bitmap, options: [:])
        try handler.perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
