import UIKit

/// A picture drawn to look like a phone's screenshot, 1179 x 2556 pixels, as a
/// PNG: the app's light ground, a title, rows of words and a tab bar.
/// `number` moves the words and colours, so no two are alike. The demo draws
/// them at launch for `DEMO_PICTURES=large` (footplate-ios-m8fs), to measure a
/// conversation full of pictures.
func demoScreenshot(_ number: Int) -> Data {
    let light = UITraitCollection(userInterfaceStyle: .light)
    func color(_ token: ThemeColor) -> UIColor {
        (UIColor(named: token.rawValue, in: .main, compatibleWith: light) ?? .systemGray).resolvedColor(with: light)
    }
    let words = [
        "the night run", "platform two", "the signal is clear", "land it when green", "the shed door",
        "ask the yardmaster", "after Friday", "the timetable", "a slow train", "the points are greased",
    ]
    func line(_ start: Int, _ count: Int) -> String {
        (0..<count).map { words[(start + $0) % words.count] }.joined(separator: ", ")
    }
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    format.preferredRange = .standard
    let size = CGSize(width: 1179, height: 2556)
    return UIGraphicsImageRenderer(size: size, format: format).pngData { _ in
        func text(_ said: String, _ size: CGFloat, _ weight: UIFont.Weight, _ token: ThemeColor, x: CGFloat, y: CGFloat) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            said.draw(in: CGRect(x: x, y: y, width: 1179 - x - 48, height: size * 1.4), withAttributes: [
                .font: UIFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: color(token),
                .paragraphStyle: paragraph,
            ])
        }
        func fill(_ rect: CGRect, _ fill: UIColor, radius: CGFloat = 0) {
            fill.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: radius).fill()
        }
        fill(CGRect(origin: .zero, size: size), color(.surfaceApp))
        text("9:41", 48, .semibold, .textPrimary, x: 96, y: 40)
        fill(CGRect(x: 990, y: 52, width: 96, height: 44), color(.textPrimary), radius: 12)
        text("Siding \(number + 1)", 84, .semibold, .textPrimary, x: 60, y: 180)
        for row in 0..<12 {
            let top = 360 + CGFloat(row) * 160
            let hue = CGFloat((number * 5 + row) % 12) / 12
            fill(CGRect(x: 60, y: top + 24, width: 96, height: 96), UIColor(hue: hue, saturation: 0.55, brightness: 0.8, alpha: 1), radius: 48)
            text(line(number + row, 2), 46, .semibold, .textPrimary, x: 192, y: top + 20)
            text(line(number + row * 3 + 4, 4), 40, .regular, .textSecondary, x: 192, y: top + 86)
            fill(CGRect(x: 192, y: top + 158, width: 927, height: 2), color(.borderSubtle))
        }
        fill(CGRect(x: 0, y: 2340, width: 1179, height: 216), color(.surfaceRaised))
        for (index, tab) in ["Chat", "Decide", "Lines", "Pages"].enumerated() {
            let x = 90 + CGFloat(index) * 290
            fill(CGRect(x: x + 24, y: 2376, width: 72, height: 72), color(index == number % 4 ? .textAccent : .textSecondary), radius: 16)
            text(tab, 34, .regular, .textSecondary, x: x, y: 2460)
        }
    }
}
