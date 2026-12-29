import SwiftUI
import UIKit
import XCTest

/// The rule every screenshot class holds its draws to (footplate-ios-yd7z).
/// The pictures are made with no window, so the rule is all that runs.
@MainActor
final class ScreenshotRenderTests: XCTestCase {
    func testAPictureOfOneColourIsBlankAndOneWithALineOfTextIsNot() throws {
        let empty = try picture(of: Color.white)
        XCTAssertTrue(looksBlank(empty), "one colour all over")
        let written = try picture(
            of: Text("Nothing waits for you").foregroundStyle(.black)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white)
        )
        XCTAssertFalse(looksBlank(written), "one short line of text on the same ground")
    }

    /// `view` at a phone's size and scale.
    private func picture(of view: some View) throws -> UIImage {
        let renderer = ImageRenderer(content: view.frame(width: 402, height: 874))
        renderer.scale = 3
        return try XCTUnwrap(renderer.uiImage, "nothing drawn")
    }
}
