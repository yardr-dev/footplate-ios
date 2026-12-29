@testable import Footplate
import SwiftUI
import UIKit
import Vision
import XCTest

// The window draw the screenshot classes of this folder share: a view hosted
// in a window of a given size in points, dressed as the app's scene dresses
// it, and drawn at a given scale. A window draw has no status bar and no home
// indicator, since the system draws both. `DemoScreenshotTests` draws the demo's
// screens with it and `StoreShotsTests` the store listing's. Whether a draw
// shows anything, `assertDrawn`, is every screenshot class's check.

/// The words a drawn image shows, line by line. SwiftUI draws its text
/// without a UILabel, so a test that asks what stands on screen reads the
/// bitmap.
func words(in image: UIImage) throws -> String {
    guard let bitmap = image.cgImage else { return "" }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    let handler = VNImageRequestHandler(cgImage: bitmap, options: [:])
    try handler.perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
}

/// A drawn picture's pixels as 8-bit RGBA, row by row from the top,
/// whatever depth it was drawn at.
func bytes(of image: UIImage) throws -> Data {
    let bitmap = try XCTUnwrap(image.cgImage, "nothing drawn")
    let row = bitmap.width * 4
    let context = try XCTUnwrap(CGContext(
        data: nil, width: bitmap.width, height: bitmap.height, bitsPerComponent: 8, bytesPerRow: row,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.draw(bitmap, in: CGRect(x: 0, y: 0, width: bitmap.width, height: bitmap.height))
    return Data(bytes: try XCTUnwrap(context.data), count: row * bitmap.height)
}

/// Whether a drawn picture shows nothing: every fourth pixel in both directions
/// is one colour, a channel within 2 of the first pixel's. A grid, as a debug
/// build is slow over every pixel of some hundred shots. The PNG's size says
/// nothing of it: a window too tall to be drawn comes out transparent all over,
/// and its PNG is large all the same (footplate-ios-yd7z).
func looksBlank(_ image: UIImage) -> Bool {
    guard let bitmap = image.cgImage, let pixels = try? bytes(of: image) else { return true }
    for y in stride(from: 0, to: bitmap.height, by: 4) {
        for x in stride(from: 0, to: bitmap.width, by: 4) {
            let start = (y * bitmap.width + x) * 4
            for channel in 0..<4 where abs(Int(pixels[start + channel]) - Int(pixels[channel])) > 2 {
                return false
            }
        }
    }
    return true
}

/// Fails where a drawn picture shows nothing. `drew` is what `drawHierarchy`
/// answered: named in the failure and never failed on by itself, as it answers
/// false for a view only partly drawn.
func assertDrawn(_ image: UIImage, drew: Bool? = nil, file: StaticString = #filePath, line: UInt = #line) {
    let answer = drew.map { " (drawHierarchy answered \($0))" } ?? ""
    XCTAssertFalse(looksBlank(image), "the rendered screen looks blank\(answer)", file: file, line: line)
}

/// Waits on `match`, and fails past ten seconds.
@MainActor
func waitFor(_ what: String, _ match: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(10)
    while !match() {
        if ContinuousClock.now > deadline {
            XCTFail("timed out waiting for \(what)")
            throw TestTimeout(what: what)
        }
        try await Task.sleep(for: .milliseconds(10))
    }
}

/// The first scroll view under `view` that is taller than `height` and no text
/// view: the one that fills the window, a list's or a conversation's.
@MainActor
func verticalScroll(in view: UIView, tallerThan height: CGFloat = 400) -> UIScrollView? {
    if let scroll = view as? UIScrollView, !(scroll is UITextView), scroll.bounds.height > height { return scroll }
    for subview in view.subviews {
        if let found = verticalScroll(in: subview, tallerThan: height) { return found }
    }
    return nil
}

/// Draws `view` in a window of `size` points and writes its PNG to `file`,
/// returning the image drawn. `opaque` leaves the alpha channel out of the PNG,
/// which App Store Connect refuses. `settle` is how long the window stands
/// before it is drawn: a view that opens with a push or a sheet needs more than
/// the default. `ready` can wait for the view's content in place of that delay.
/// `extraSafeArea` adds to the window's safe area, for the parts a window drawn
/// in a test lacks, such as the sides of a phone held sideways.
@MainActor
@discardableResult
func renderScreenshot(
    _ view: some View, scene: UIWindowScene, size: CGSize, scale: CGFloat = 3, style: UIUserInterfaceStyle,
    opaque: Bool = false, extraSafeArea: UIEdgeInsets = .zero, settle: Duration = .milliseconds(700),
    to file: URL, ready: ((UIView) async throws -> Void)? = nil
) async throws -> UIImage {
    // As the scene draws it: the accent is the app's, not the system's.
    let hosting = UIHostingController(rootView: AnyView(view.tint(ThemeColor.textAccent.color)))
    hosting.overrideUserInterfaceStyle = style
    hosting.additionalSafeAreaInsets = extraSafeArea
    let window = UIWindow(windowScene: scene)
    // A sheet takes its traits from the window, not from the controller.
    window.overrideUserInterfaceStyle = style
    window.frame = CGRect(origin: .zero, size: size)
    window.rootViewController = hosting
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    hosting.view.frame = window.bounds
    if let ready {
        try await ready(hosting.view)
    } else {
        try await Task.sleep(for: settle)
    }
    hosting.view.layoutIfNeeded()
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = opaque
    let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
    // The window and not its controller's view: a sheet stands over the view,
    // in the window's own layers.
    var drew = false
    let image = renderer.image { _ in
        drew = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
    XCTAssertEqual(image.size, size)
    try png.write(to: file)
    assertDrawn(image, drew: drew)
    return image
}
