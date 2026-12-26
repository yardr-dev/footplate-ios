import XCTest
import SwiftUI
import UIKit
@testable import Footplate

final class ThemeTests: XCTestCase {
    // There was no existing test path in the skeleton. Read vendored upstream
    // CSS, rather than duplicating the catalogue's hex values in expectations.
    @MainActor
    func testThemeMatchesTokens() throws {
        let bundle = Bundle(for: ThemeTests.self)
        let css = try String(contentsOf: XCTUnwrap(bundle.url(forResource: "colors", withExtension: "css")), encoding: .utf8)
        let root = try block(css, selector: ":root")
        let light = try block(css, selector: "[data-theme=\"light\"]")
        for (style, overrides) in [(UIUserInterfaceStyle.dark, root), (.light, light)] {
            for role in ThemeColor.allCases {
                let expected = try hex(overrides[role.rawValue] ?? XCTUnwrap(root[role.rawValue]), root: root)
                let color = try XCTUnwrap(UIColor(named: role.rawValue, in: .main, compatibleWith: nil))
                    .resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
                var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
                XCTAssertTrue(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
                for (actual, shift) in [(red, 16), (green, 8), (blue, 0)] {
                    XCTAssertEqual(actual, CGFloat((expected >> shift) & 255) / 255, accuracy: 0.0001, "\(style): \(role)")
                }
                XCTAssertEqual(alpha, 1)
            }
        }
        let typeCSS = try String(contentsOf: XCTUnwrap(bundle.url(forResource: "typography", withExtension: "css")), encoding: .utf8)
        let phone = try block(typeCSS, selector: "[data-platform=\"phone\"]")
        for role in ThemeType.allCases {
            XCTAssertNotNil(UIFont(name: role.face, size: role.size), "Bundled face \(role.face) is registered")
            // An ask card's lead has no token of its own, and is held below.
            if role == .lead { continue }
            let value = try XCTUnwrap(phone["type-\(role.rawValue)"])
            let face = role == .code ? "font-mono" : "font-sans"
            XCTAssertEqual(value, "\(role.weight) \(Int(role.size))px/\(Int(role.leading))px var(--\(face))")
        }
        // It is the body's size and line, in the label's face and weight.
        XCTAssertEqual(ThemeType.lead.size, ThemeType.body.size)
        XCTAssertEqual(ThemeType.lead.leading, ThemeType.body.leading)
        XCTAssertEqual(ThemeType.lead.textStyle, ThemeType.body.textStyle)
        XCTAssertEqual(ThemeType.lead.face, ThemeType.label.face)
        XCTAssertEqual(ThemeType.lead.weight, ThemeType.label.weight)
    }

    // A disabled button is drawn as yardr-design draws `.yd-btn:disabled`,
    // whichever its kind: no fill, the subtle hairline, the disabled text
    // colour. An enabled one keeps its fill, its hairline (the secondary's
    // alone) and its text colour. FootplateButtonStyle once never read
    // `isEnabled`, so a disabled Approve was drawn like a live one. The four
    // are drawn together on a ground no token has, so a clear fill shows as
    // that ground; each label is a Rectangle, which takes the style's
    // foreground colour solid, so no antialiasing is read through.
    @MainActor
    func testButtonStyleDrawsDisabledWithDisabledTokens() throws {
        // Where a fill is nil, nothing is drawn and the ground shows.
        let looks: [(primary: Bool, enabled: Bool, label: ThemeColor, fill: ThemeColor?, edge: ThemeColor)] = [
            (true, true, .textOnAccent, .buttonPrimary, .buttonPrimary),
            (false, true, .textPrimary, .surfaceApp, .borderStrong),
            (true, false, .textDisabled, nil, .borderSubtle),
            (false, false, .textDisabled, nil, .borderSubtle),
        ]
        let width: CGFloat = 160, height: CGFloat = 56, gap: CGFloat = 8
        for (scheme, style) in [(ColorScheme.dark, UIUserInterfaceStyle.dark), (.light, .light)] {
            let renderer = ImageRenderer(content: VStack(spacing: gap) {
                ForEach(looks.indices, id: \.self) { at in
                    Button(action: {}) { Rectangle().frame(width: 40, height: 8) }
                        .buttonStyle(FootplateButtonStyle(primary: looks[at].primary))
                        .disabled(!looks[at].enabled)
                }
            }
            .frame(width: width)
            .background(Color(red: 0, green: 1, blue: 0))
            .environment(\.colorScheme, scheme))
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage?.cgImage, "the buttons did not draw")
            let scale = CGFloat(image.width) / width
            var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let drew = pixels.withUnsafeMutableBytes { bytes in
                CGContext(
                    data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)) != nil
            }
            XCTAssertTrue(drew, "no bitmap to read the buttons from")
            func read(_ x: CGFloat, _ y: CGFloat) -> [Int] {
                let at = (Int(y * scale) * image.width + Int(x * scale)) * 4
                return (0 ..< 3).map { Int(pixels[at + $0]) }
            }
            func token(_ role: ThemeColor) throws -> [Int] {
                let color = try XCTUnwrap(UIColor(named: role.rawValue, in: .main, compatibleWith: nil))
                    .resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
                var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
                XCTAssertTrue(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
                return [red, green, blue].map { Int(($0 * 255).rounded()) }
            }
            func isDrawn(_ got: [Int], as want: [Int], _ what: String) {
                XCTAssertTrue(zip(got, want).allSatisfy { abs($0 - $1) <= 3 }, "\(scheme) \(what): drawn \(got), wanted \(want)")
            }
            // Two roles of one colour would let a wrong draw pass.
            let roles = Set(looks.flatMap { [$0.label, $0.edge] + ($0.fill.map { [$0] } ?? []) })
            XCTAssertEqual(Set(try roles.map { try token($0) }).count, roles.count, "\(scheme): the tokens read apart")
            for (at, look) in looks.enumerated() {
                let name = "\(look.primary ? "primary" : "secondary") \(look.enabled ? "enabled" : "disabled")"
                let middle = CGFloat(at) * (height + gap) + height / 2
                // The label's centre; the padding left of the label, which is
                // the fill; and the hairline's middle on the left edge.
                isDrawn(read(width / 2, middle), as: try token(look.label), "\(name) label")
                isDrawn(read(8, middle), as: try look.fill.map(token) ?? [0, 255, 0], "\(name) fill")
                isDrawn(read(0.5, middle), as: try token(look.edge), "\(name) edge")
            }
        }
    }

    private func block(_ css: String, selector: String) throws -> [String: String] {
        let start = try XCTUnwrap(css.range(of: selector))
        let open = try XCTUnwrap(css.range(of: "{", range: start.upperBound..<css.endIndex))
        let close = try XCTUnwrap(css.range(of: "}", range: open.upperBound..<css.endIndex))
        let text = String(css[open.upperBound..<close.lowerBound])
        let pattern = try NSRegularExpression(pattern: #"--([\w-]+)\s*:\s*([^;]+);"#)
        return Dictionary(uniqueKeysWithValues: pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            let key = String(text[Range(match.range(at: 1), in: text)!])
            let value = String(text[Range(match.range(at: 2), in: text)!]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (key, value)
        })
    }

    private func hex(_ value: String, root: [String: String]) throws -> UInt32 {
        if value.hasPrefix("var(--") {
            return try hex(XCTUnwrap(root[String(value.dropFirst(6).dropLast())]), root: root)
        }
        return try XCTUnwrap(UInt32(value.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16))
    }
}
