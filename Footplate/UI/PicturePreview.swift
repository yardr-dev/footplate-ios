import ImageIO
import UIKit

// The small picture a tile draws (footplate-ios-m8fs). A tile that draws the
// original makes UIKit decode all of it on the main thread, 12 MB of pixels
// for a phone's screenshot, so the app makes a preview the tile's size off the
// main actor and keeps it: the main thread decodes no original for a tile.

/// A picture made small for its tile: the preview, and the original's own
/// size in points, as `UIImage` would report it, which is the most the tile
/// draws it at.
final class PicturePreview: Sendable {
    let image: UIImage
    let size: CGSize

    init(image: UIImage, size: CGSize) {
        self.image = image
        self.size = size
    }
}

/// The preview of `bytes`, its long side `pixels` at most and never larger
/// than the picture's own: made by ImageIO off the main actor, turned as the
/// picture's metadata says, and decoded as it is made, so that drawing it
/// decodes nothing. Nil where the bytes are no picture.
func makePicturePreview(_ bytes: Data, pixels: Int) async -> PicturePreview? {
    await Task.detached(priority: .userInitiated) {
        // Not the whole picture decoded and kept: only the preview is wanted.
        guard let source = CGImageSourceCreateWithData(bytes as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: pixels,
              ] as CFDictionary)
        else { return nil }
        // Orientations 5 to 8 stand the picture on its side.
        let sideways = (properties[kCGImagePropertyOrientation] as? Int ?? 1) > 4
        return PicturePreview(
            image: UIImage(cgImage: small),
            size: sideways ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
        )
    }.value
}

/// The previews made, in memory alone, so that a picture seen once stands in
/// its tile in the first frame. Each is kept by what it is (a letter's
/// picture by its hash, a picked one by its pick) and the pixel size it was
/// made for.
@MainActor
enum PicturePreviews {
    private static let cache: NSCache<NSString, PicturePreview> = {
        let cache = NSCache<NSString, PicturePreview>()
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()

    /// The preview kept for `key` at `pixels`, if any.
    static func cached(_ key: String, pixels: Int) -> PicturePreview? {
        cache.object(forKey: name(key, pixels))
    }

    /// The preview kept, else made of `bytes` and kept.
    static func preview(of bytes: Data, key: String, pixels: Int) async -> PicturePreview? {
        if let kept = cached(key, pixels: pixels) { return kept }
        guard let made = await makePicturePreview(bytes, pixels: pixels) else { return nil }
        let cost = made.image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        cache.setObject(made, forKey: name(key, pixels), cost: cost)
        return made
    }

    private static func name(_ key: String, _ pixels: Int) -> NSString {
        "\(key) \(pixels)" as NSString
    }
}
