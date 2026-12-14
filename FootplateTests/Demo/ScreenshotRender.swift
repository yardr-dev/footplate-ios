@testable import Footplate
import SwiftUI
import UIKit
import Vision
import XCTest

// The window draw the screenshot classes of this folder share: a view hosted
// in a window of a given size in points, dressed as the app's scene dresses
// it, and drawn at a given scale. A window draw has no status bar and no home
// indicator, since the system draws both. `DemoScreenshotTests` draws the demo's
// screens with it and `StoreShotsTests` the store listing's.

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

/// Draws `view` in a window of `size` points and writes its PNG to `file`,
/// returning the image drawn. `opaque` leaves the alpha channel out of the PNG,
/// which App Store Connect refuses. `settle` is how long the window stands
/// before it is drawn: a view that opens with a push or a sheet needs more than
/// the default. `ready` can wait for the view's content in place of that delay.
@MainActor
@discardableResult
func renderScreenshot(
    _ view: some View, scene: UIWindowScene, size: CGSize, scale: CGFloat = 3, style: UIUserInterfaceStyle,
    opaque: Bool = false, settle: Duration = .milliseconds(700), to file: URL,
    ready: ((UIView) async throws -> Void)? = nil
) async throws -> UIImage {
    // As the scene draws it: the accent is the app's, not the system's.
    let hosting = UIHostingController(rootView: AnyView(view.tint(ThemeColor.textAccent.color)))
    hosting.overrideUserInterfaceStyle = style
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
    let image = renderer.image { _ in
        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
    XCTAssertEqual(image.size, size)
    try png.write(to: file)
    XCTAssertGreaterThan(png.count, 10000, "the rendered screen looks blank")
    return image
}
