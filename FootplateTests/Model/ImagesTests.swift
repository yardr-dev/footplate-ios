@testable import Footplate
import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest

// A picture shrunk for a letter: the target size, the name, and
// the downscale driven end to end through the platform codec
// (after Android's ImagesTest). A large input stands for a phone
// photo. And the preview a tile draws (footplate-ios-m8fs).
final class ImagesTests: XCTestCase {
    /// The long side of a preview is the tile's pixels, or the picture's own
    /// where that is smaller; the size kept beside it is the original's, turned
    /// as its metadata says, and bytes that are no picture give none.
    func testAPreviewIsTheTilesSizeAndNeverLargerThanThePicture() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        func picture(_ width: CGFloat, _ height: CGFloat) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
                UIColor.systemTeal.setFill()
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        // A phone's photo lying on its side, turned by its metadata alone.
        let turned = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(turned, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(picture(600, 400).cgImage), [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let pictures: [(String, Data, [Int], CGSize)] = [
            ("tall", try XCTUnwrap(picture(1179, 2556).pngData()), [138, 300], CGSize(width: 1179, height: 2556)),
            ("wide", try XCTUnwrap(picture(2400, 800).pngData()), [300, 100], CGSize(width: 2400, height: 800)),
            ("tiny", try XCTUnwrap(picture(24, 24).pngData()), [24, 24], CGSize(width: 24, height: 24)),
            ("turned", turned as Data, [200, 300], CGSize(width: 400, height: 600)),
        ]
        for (what, bytes, made, original) in pictures {
            let found = await makePicturePreview(bytes, pixels: 300)
            let preview = try XCTUnwrap(found, what)
            let drawn = try XCTUnwrap(preview.image.cgImage, what)
            XCTAssertEqual([drawn.width, drawn.height], made, what)
            XCTAssertEqual(preview.size, original, what)
        }
        for bytes in [Data("not a picture".utf8), Data(), Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00])] {
            let none = await makePicturePreview(bytes, pixels: 300)
            XCTAssertNil(none)
        }
    }

    /// A tile moved to a different display scale needs a different preview;
    /// the cache must not hand it the one made for its old pixel size.
    @MainActor
    func testPreviewCacheKeepsPixelSizesSeparate() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let bytes = try XCTUnwrap(
            UIGraphicsImageRenderer(size: CGSize(width: 200, height: 100), format: format)
                .pngData { UIColor.systemTeal.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 200, height: 100)) }
        )
        let key = UUID().uuidString

        let smallMade = await PicturePreviews.preview(of: bytes, key: key, pixels: 40)
        let largeMade = await PicturePreviews.preview(of: bytes, key: key, pixels: 80)
        let small = try XCTUnwrap(smallMade)
        let large = try XCTUnwrap(largeMade)
        XCTAssertEqual(small.image.cgImage?.width, 40)
        XCTAssertEqual(large.image.cgImage?.width, 80)
        XCTAssertEqual(PicturePreviews.cached(key, pixels: 40)?.image.cgImage?.width, 40)
        XCTAssertEqual(PicturePreviews.cached(key, pixels: 80)?.image.cgImage?.width, 80)
    }

    func testTheLongSideIs1600AndTheAspectIsKept() {
        XCTAssertEqual(targetSize(width: 4000, height: 3000).width, 1600)
        XCTAssertEqual(targetSize(width: 4000, height: 3000).height, 1200)
        XCTAssertEqual(targetSize(width: 3000, height: 4000).width, 1200)
        XCTAssertEqual(targetSize(width: 3000, height: 4000).height, 1600)
        XCTAssertEqual(targetSize(width: 4000, height: 1000).height, 400)
        XCTAssertEqual(targetSize(width: 100, height: 4000).width, 40)
        // Smaller already: as it is, never grown.
        XCTAssertEqual(targetSize(width: 800, height: 600).width, 800)
        XCTAssertEqual(targetSize(width: 1600, height: 1200).height, 1200)
    }

    func testTheNameIsAValidBaseNameForTheJpeg() {
        XCTAssertEqual(jpegName("yard.png"), "yard.jpg")
        XCTAssertEqual(jpegName("IMG_1234.HEIC"), "IMG_1234.jpg")
        XCTAssertEqual(jpegName("a.b.png"), "a.b.jpg")
        XCTAssertEqual(jpegName("photo"), "photo.jpg")
        XCTAssertEqual(jpegName(""), "photo.jpg")
        XCTAssertEqual(jpegName("/private/photos/shed.png"), "shed.jpg")
        XCTAssertEqual(jpegName("C:\\photos\\shed.heic"), "shed.jpg")
        XCTAssertEqual(jpegName("exe\u{202E}gpj.png"), "exegpj.jpg")
        XCTAssertEqual(jpegName("a\nb.png"), "ab.jpg")
        XCTAssertEqual(jpegName(".."), "photo.jpg")
        XCTAssertEqual(jpegName(String(repeating: "x", count: 300) + ".png").utf8.count, 255)
        XCTAssertEqual(jpegName(String(repeating: "😀", count: 100) + ".png").utf8.count, 252)
    }

    func testDownscaleFitsALargePhotoAndIgnoresWhatIsNotAPicture() throws {
        // A smooth photo-like gradient, 1200 by 900: over the fit
        // only in pixels, so the ladder's first size stands.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800), format: format).image { context in
            UIColor(red: 0.4, green: 0.3, blue: 0.2, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2400, height: 1800))
        }
        let jpeg = try XCTUnwrap(photo.jpegData(compressionQuality: 0.9))
        let shrunk = try XCTUnwrap(downscaleForLetter(jpeg), "no picture shrunk")
        let back = try XCTUnwrap(UIImage(data: shrunk), "the shrunk bytes are no picture")
        XCTAssertEqual(Int(back.size.width * back.scale), 1600)
        XCTAssertEqual(Int(back.size.height * back.scale), 1200)
        XCTAssertLessThanOrEqual(shrunk.count, letterPictureFit)
        XCTAssertTrue(isPicture(shrunk))
        // No picture is the same downscale path, with no output.
        XCTAssertNil(downscaleForLetter(Data("not a picture".utf8)))
        XCTAssertNil(downscaleForLetter(Data()))
    }

    /// The clipboard's pictures in its order (footplate-ios-0kb9): a PNG or a
    /// JPEG as the bytes it holds, any other picture as one the shrink reads,
    /// and nothing of what is no picture. A board of the test's own: reading
    /// what the app wrote asks nobody.
    func testTheClipboardsPicturesAreTakenInOrder() async throws {
        let board = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: board.name) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 20), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 30, height: 20))
        }
        let png = try XCTUnwrap(picture.pngData())
        let jpeg = try XCTUnwrap(picture.jpegData(compressionQuality: 0.9))
        let tiff = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(tiff, UTType.tiff.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(picture.cgImage), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        board.setItems([
            [UTType.plainText.identifier: "words"],
            [UTType.png.identifier: png],
            [UTType.jpeg.identifier: jpeg],
            [UTType.tiff.identifier: tiff as Data],
        ])
        var taken: [Data] = []
        for load in await clipboardPictures(board) {
            let bytes = await load()
            taken.append(try XCTUnwrap(bytes))
        }
        XCTAssertEqual(taken.count, 3)
        XCTAssertEqual(Array(taken.prefix(2)), [png, jpeg])
        XCTAssertEqual(UIImage(data: taken[2])?.size, CGSize(width: 30, height: 20))

        // An image put on the board as UIKit puts one.
        board.image = picture
        let put = await clipboardPictures(board)
        XCTAssertEqual(put.count, 1)
    }
}
