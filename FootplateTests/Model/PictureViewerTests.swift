@testable import Footplate
import SwiftUI
import UIKit
import XCTest

/// The viewer every opened picture is shown by (footplate-ios-q5wg): only the
/// picture shown and its neighbours hold a whole decoded image.
@MainActor
final class PictureViewerTests: XCTestCase {
    /// A conversation may have dozens of pictures, each some 12 MB decoded:
    /// only the picture shown and those next to it may hold one. What is counted
    /// is the bitmaps anything still holds, the render tree included: a UIImage
    /// let go may leave its pixels there, as a paged TabView's left pages did.
    func testOnlyThePictureShownAndItsNeighboursHoldAWholeOne() async throws {
        let pictures = (0..<7).map { place -> ViewedPicture in
            let bytes = picture(place)
            return ViewedPicture(id: "\(place)", image: ShownImage(hash: sha256Hex(bytes), name: "\(place).png", bytes: bytes))
        }
        let bitmaps = Bitmaps()
        let pager = Pager()
        pager.shown = "3"
        let host = UIHostingController(rootView: PagerHost(pager: pager, pictures: pictures) { bytes in
            bitmaps.image(of: pictures.firstIndex { $0.image.bytes == bytes } ?? -1)
        })
        let window = try window(host)
        defer { window.isHidden = true }

        // Opened in the middle; a page at a time to the last and to the first,
        // then further at once.
        for shown in [3, 4, 5, 4, 3, 2, 1, 0, 3] {
            pager.shown = "\(shown)"
            try await until("page \(shown) shown with only its neighbours held, not \(bitmaps.held.sorted())") {
                let held = bitmaps.held
                return stands(host.view, at: shown, of: 6) && held.contains(shown)
                    && held.isSubset(of: [shown - 1, shown, shown + 1])
            }
        }
        XCTAssertGreaterThan(bitmaps.decodes(of: 3), 1, "shown again, it is decoded again")
        // A letter brings one more picture, then the screen turns: the one
        // shown stays.
        pager.count = 7
        try await until("page 3 still shown, one more picture") { stands(host.view, at: 3, of: 7) }
        window.frame = CGRect(x: 0, y: 0, width: 700, height: 390)
        try await until("page 3 still shown, sideways") { stands(host.view, at: 3, of: 7, width: 700) }
    }

    /// Whether the viewer's pager, the one view here that scrolls sideways,
    /// has that many pages and stands squarely at that one.
    private func stands(_ view: UIView, at page: Int, of pages: Int, width: CGFloat = 390) -> Bool {
        if let pager = view as? UIScrollView, pager.contentSize.width > pager.bounds.width {
            return pager.bounds.width == width && abs(pager.contentSize.width - CGFloat(pages) * width) < 1
                && abs(pager.contentOffset.x - CGFloat(page) * width) < 1
        }
        return view.subviews.contains { stands($0, at: page, of: pages, width: width) }
    }

    /// A picture's bytes, no two alike.
    private func picture(_ number: Int) -> Data {
        let size = CGSize(width: 120, height: 200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor(hue: CGFloat(number) / 7, saturation: 0.7, brightness: 0.8, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    private func window(_ root: UIViewController) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = root
        window.makeKeyAndVisible()
        return window
    }

    private func until(_ what: @autoclosure () -> String, _ met: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(20)
        while ContinuousClock.now < deadline {
            if met() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("not \(what())")
    }
}

/// Stands in for the decoder with pictures whose pixels say when the last
/// holder lets them go.
private final class Bitmaps: @unchecked Sendable {
    private let lock = NSLock()
    private var made: [Int: Int] = [:]
    private var gone: [Int: Int] = [:]

    /// The pictures a bitmap of which is still held.
    var held: Set<Int> { lock.withLock { Set(made.keys.filter { made[$0, default: 0] > gone[$0, default: 0] }) } }

    func decodes(of place: Int) -> Int { lock.withLock { made[place, default: 0] } }

    func image(of place: Int) -> UIImage {
        lock.withLock { made[place, default: 0] += 1 }
        let width = 300, height = 500, size = width * height * 4
        let pixels = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 16)
        memset(pixels, 120, size)
        let owner = Unmanaged.passRetained(Owner(bitmaps: self, place: place)).toOpaque()
        let provider = CGDataProvider(dataInfo: owner, data: pixels, size: size) { owner, pixels, _ in
            let owner = Unmanaged<Owner>.fromOpaque(owner!).takeRetainedValue()
            owner.bitmaps.lock.withLock { owner.bitmaps.gone[owner.place, default: 0] += 1 }
            UnsafeMutableRawPointer(mutating: pixels).deallocate()
        }!
        return UIImage(cgImage: CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!)
    }

    private final class Owner {
        let bitmaps: Bitmaps
        let place: Int

        init(bitmaps: Bitmaps, place: Int) {
            self.bitmaps = bitmaps
            self.place = place
        }
    }
}

/// Names the picture the viewer is to show, as its caller does.
@MainActor
@Observable
private final class Pager {
    var shown = "0"
    /// How many of the pictures are there yet.
    var count = 6
}

private struct PagerHost: View {
    var pager: Pager
    var pictures: [ViewedPicture]
    var decode: @MainActor (Data) async -> UIImage?

    var body: some View {
        PictureViewer(pictures: Array(pictures.prefix(pager.count)), shown: pager.shown, decode: decode) {}
    }
}
