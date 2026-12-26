import CoreText
import SwiftUI
import UIKit

// A pane's cells as the terminal draws them: monospace, on the dark ground, no
// row wrapped. A pane is wider than a phone and can be as large as 1000 by 500
// cells, so nothing is drawn but the cells in sight, on a view that stays where
// the scroll view's window is. Each character stands at its own column: one
// that comes from another face than the text's, with a width of its own, does
// not push the rest of its row.

/// The text's one size: the code role, scaled as the rest of the app's text is.
@MainActor
func paneFont() -> UIFont {
    let font = UIFont(name: ThemeType.code.face, size: ThemeType.code.size)
        ?? .monospacedSystemFont(ofSize: ThemeType.code.size, weight: .regular)
    return UIFontMetrics(forTextStyle: .callout).scaledFont(for: font)
}

struct PaneView: UIViewRepresentable {
    var screen: PaneScreen
    var font: UIFont

    func makeUIView(context: Context) -> PaneScrollView { PaneScrollView() }

    func updateUIView(_ view: PaneScrollView, context: Context) {
        view.show(screen, font: font)
    }
}

final class PaneScrollView: UIScrollView {
    static let margin: CGFloat = 12

    private let canvas = PaneCanvas()
    /// The size the pane was last stood at; none before the first layout.
    private var stood = CGSize.zero

    init() {
        super.init(frame: .zero)
        backgroundColor = canvas.backgroundColor
        indicatorStyle = .white
        // A pane is read along a row or down it, not across.
        isDirectionalLockEnabled = true
        contentInsetAdjustmentBehavior = .never
        contentInset = UIEdgeInsets(top: Self.margin, left: Self.margin, bottom: Self.margin, right: Self.margin)
        addSubview(canvas)
        isAccessibilityElement = true
        accessibilityIdentifier = "pane"
        accessibilityTraits = .staticText
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("made in code") }

    /// Read when it is asked for: a pane that moves would build it for no one.
    override var accessibilityLabel: String? {
        get { canvas.screen.plain.joined(separator: "\n") }
        set {}
    }

    func show(_ screen: PaneScreen, font: UIFont) {
        guard screen != canvas.screen || font != canvas.font else { return }
        let atFoot = atFoot
        canvas.screen = screen
        canvas.font = font
        contentSize = CGSize(
            width: CGFloat(screen.width) * canvas.cell.width, height: CGFloat(screen.rows.count) * canvas.cell.height
        )
        stand(atFoot: atFoot)
        canvas.setNeedsDisplay()
    }

    private var foot: CGFloat { max(-Self.margin, contentSize.height + Self.margin - bounds.height) }
    private var atFoot: Bool { contentOffset.y >= foot - 1 }

    /// The pane's now is at its bottom, where the agent's input line is, and
    /// its rows begin at the left: it opens there, and a reader at the bottom
    /// stays at it, as the pane grows and as the phone is turned. One who
    /// scrolled up is left where they are.
    private func stand(atFoot: Bool) {
        guard bounds.height > 0, contentSize.height > 0 else { return }
        if stood == .zero {
            contentOffset = CGPoint(x: -Self.margin, y: foot)
        } else {
            let right = max(-Self.margin, contentSize.width + Self.margin - bounds.width)
            let to = CGPoint(x: min(contentOffset.x, right), y: atFoot ? foot : min(contentOffset.y, foot))
            // Not while a finger holds it, which would lose its place.
            if to != contentOffset, !isTracking { contentOffset = to }
        }
        stood = bounds.size
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != stood {
            // By the room it had: the new one has moved the foot already.
            stand(atFoot: contentOffset.y >= contentSize.height + Self.margin - stood.height - 1)
        }
        canvas.frame = bounds
        canvas.setNeedsDisplay()
    }
}

/// Draws the cells in sight, wherever its frame stands over the pane.
final class PaneCanvas: UIView {
    var screen = PaneScreen()
    var font = paneFont() {
        didSet { measure() }
    }
    /// One column wide and one row high, on whole pixels.
    private(set) var cell = CGSize.zero

    /// The theme's own colours in their dark form, whatever the phone's look.
    private let ink = PaneCanvas.dark(.textPrimary)
    private let ground = PaneCanvas.dark(.surfaceApp)
    /// Each character the text's face lacks, with the font that fits its cell.
    private var others: [String: UIFont] = [:]

    init() {
        super.init(frame: .zero)
        backgroundColor = ground
        contentMode = .redraw
        isUserInteractionEnabled = false
        measure()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("made in code") }

    private static func dark(_ color: ThemeColor) -> UIColor {
        UIColor(color.color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
    }

    private func measure() {
        others = [:]
        cell = CGSize(width: ("0" as NSString).size(withAttributes: [.font: font]).width, height: font.lineHeight.rounded(.up))
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.translateBy(x: -frame.minX, y: -frame.minY)
        let rows = max(0, Int(frame.minY / cell.height))..<max(0, Int(frame.maxY / cell.height) + 1)
        let columns = max(0, Int(frame.minX / cell.width))..<max(0, Int(frame.maxX / cell.width) + 1)
        for row in rows.clamped(to: 0..<screen.rows.count) { draw(row, columns, context) }
    }

    /// Draws the row's cells in `sight`, those of one style that the face has
    /// in one piece: every glyph of it is a cell wide.
    private func draw(_ row: Int, _ sight: Range<Int>, _ context: CGContext) {
        var column = 0
        var run = (text: "", start: 0, columns: 0, style: PaneStyle())
        func flush() {
            if run.columns > 0 { draw(run.text, font, at: run.start, row, columns: run.columns, run.style, context) }
            run.columns = 0
        }
        for one in screen.rows[row] {
            defer { column += one.columns }
            guard column < sight.upperBound else { break }
            guard column + one.columns > sight.lowerBound else { continue }
            if let other = other(one) {
                flush()
                draw(one.text, other, at: column, row, columns: one.columns, one.style, context)
                continue
            }
            if run.columns == 0 || run.style != one.style {
                flush()
                run = ("", column, 0, one.style)
            }
            run.text += one.text.isEmpty ? " " : one.text
            run.columns += one.columns
        }
        flush()
        if let cursor = screen.cursor, cursor.row == row, sight.contains(cursor.column) { drawCursor(cursor, context) }
    }

    /// Hollow, as a terminal draws it where the keys go nowhere.
    private func drawCursor(_ cursor: PaneCursor, _ context: CGContext) {
        var column = 0
        let on = screen.rows[cursor.row].first { cell in
            defer { column += cell.columns }
            return column == cursor.column
        }
        let box = CGRect(
            x: CGFloat(cursor.column) * cell.width, y: CGFloat(cursor.row) * cell.height,
            width: CGFloat(on?.columns ?? 1) * cell.width, height: cell.height
        )
        context.setStrokeColor(colors(on?.style ?? PaneStyle()).ink.cgColor)
        context.stroke(box.insetBy(dx: 0.5, dy: 0.5), width: 1)
    }

    /// The font for a character that the text's own face lacks, no wider than
    /// its cells; nil for one that it has.
    private func other(_ cell: PaneCell) -> UIFont? {
        if cell.text.isEmpty || cell.text.utf8.count == 1 { return nil }
        if let known = others[cell.text] { return known == font ? nil : known }
        var units = Array(cell.text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        var fits = font
        if cell.wide || !CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count) || units.count > 1 {
            let width = (cell.text as NSString).size(withAttributes: [.font: font]).width
            let room = CGFloat(cell.columns) * self.cell.width
            // A hair smaller where it is as wide already: a font of its own
            // says that it is drawn by itself.
            fits = font.withSize(font.pointSize * min(0.999, room / max(width, 1)))
        }
        others[cell.text] = fits
        return fits == font ? nil : fits
    }

    private func draw(_ text: String, _ font: UIFont, at column: Int, _ row: Int, columns: Int, _ style: PaneStyle, _ context: CGContext) {
        let (ink, ground) = colors(style)
        let place = CGRect(
            x: CGFloat(column) * cell.width, y: CGFloat(row) * cell.height,
            width: CGFloat(columns) * cell.width, height: cell.height
        )
        if let ground {
            // To whole pixels, where the next run's ground begins: a column is
            // no whole number of them, and two half covered edges leave a seam.
            let box = context.convertToDeviceSpace(place)
            let (left, right) = (box.minX.rounded(), box.maxX.rounded())
            context.setFillColor(ground.cgColor)
            context.fill(context.convertToUserSpace(CGRect(x: left, y: box.minY, width: right - left, height: box.height)))
        }
        if style.underline {
            context.setFillColor(ink.cgColor)
            context.fill(CGRect(x: place.minX, y: place.maxY - 2, width: place.width, height: 1))
        }
        guard text.contains(where: { $0 != " " }) else { return }
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
        // A ligature of the text's face would take its letters off their
        // columns; one of an emoji is the character itself.
        if font == self.font { attributes[.ligature] = 0 }
        // The app carries the face's regular alone: the weight is a stroke in
        // the letters' own colour, and the slant a lean of them.
        if style.bold {
            attributes[.strokeWidth] = -3
            attributes[.strokeColor] = ink
        }
        if style.italic { attributes[.obliqueness] = 0.2 }
        // On the text's own baseline, whatever font it is drawn in.
        (text as NSString).draw(at: CGPoint(x: place.minX, y: place.minY + self.font.ascender - font.ascender), withAttributes: attributes)
    }

    /// The colours of `style`: reversed, the pane's own stand for the missing
    /// ones, and dim is halfway to the ground.
    private func colors(_ style: PaneStyle) -> (ink: UIColor, ground: UIColor?) {
        var (ink, ground) = (style.fg.map(Self.color) ?? self.ink, style.bg.map(Self.color))
        if style.inverse { (ink, ground) = (ground ?? self.ground, ink) }
        if style.dim { ink = Self.halfway(ink, ground ?? self.ground) }
        return (ink, ground)
    }

    private static func color(_ color: PaneColor) -> UIColor {
        let (r, g, b) = color.triple
        return UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    private static func halfway(_ one: UIColor, _ other: UIColor) -> UIColor {
        func parts(_ color: UIColor) -> [CGFloat] {
            var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            return [r, g, b]
        }
        let mid = zip(parts(one), parts(other)).map { ($0 + $1) / 2 }
        return UIColor(red: mid[0], green: mid[1], blue: mid[2], alpha: 1)
    }
}
