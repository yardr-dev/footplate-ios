import Foundation

// What a session's pane shows, as rows of styled cells: what the view draws,
// whether the pane is read every two seconds or followed as it changes. A
// `SessionScreen` answer is text with its ANSI styling and is read here
// (`paneSnapshot`); the live stream's frames move a cursor and change what
// stands, which takes the grid of `PaneGrid.swift`. Both read their bytes
// through `EscapeReader`, after footplate's `ansi.rs` and `grid.rs`.
//
// The bytes are untrusted, anything an agent printed: a sequence that is not
// known here is dropped, never shown and never run.

/// A colour a cell is drawn in: one of the 256, or a triple.
enum PaneColor: Equatable, Hashable, Sendable {
    case ansi(UInt8)
    case rgb(UInt8, UInt8, UInt8)

    /// The triple it draws as. The sixteen are Campbell's, as footplate has
    /// them, drawn for dark grounds; the rest are the standard 256: the cube
    /// of six, then the greys.
    var triple: (UInt8, UInt8, UInt8) {
        switch self {
        case .rgb(let r, let g, let b): return (r, g, b)
        case .ansi(let n) where n < 16: return Self.sixteen[Int(n)]
        case .ansi(let n) where n < 232:
            let cube = n - 16
            return (Self.levels[Int(cube / 36)], Self.levels[Int(cube % 36 / 6)], Self.levels[Int(cube % 6)])
        case .ansi(let n):
            let grey = 8 + 10 * (n - 232)
            return (grey, grey, grey)
        }
    }

    private static let levels: [UInt8] = [0, 95, 135, 175, 215, 255]
    private static let sixteen: [(UInt8, UInt8, UInt8)] = [
        (0x0C, 0x0C, 0x0C), (0xC5, 0x0F, 0x1F), (0x13, 0xA1, 0x0E), (0xC1, 0x9C, 0x00),
        (0x00, 0x37, 0xDA), (0x88, 0x17, 0x98), (0x3A, 0x96, 0xDD), (0xCC, 0xCC, 0xCC),
        (0x76, 0x76, 0x76), (0xE7, 0x48, 0x56), (0x16, 0xC6, 0x0C), (0xF9, 0xF1, 0xA5),
        (0x3B, 0x78, 0xFF), (0xB4, 0x00, 0x9E), (0x61, 0xD6, 0xD6), (0xF2, 0xF2, 0xF2),
    ]
}

/// How a cell is drawn: the styling panes use.
struct PaneStyle: Equatable, Hashable, Sendable {
    var bold = false
    var dim = false
    var italic = false
    var underline = false
    var inverse = false
    var fg: PaneColor? = nil
    var bg: PaneColor? = nil

    /// Takes in one styling sequence's codes, each with what a colon joined
    /// to it. No codes is a reset, as `ESC [ m` is.
    mutating func take(_ codes: [[Int]]) {
        var rest = codes[...]
        if rest.isEmpty { self = PaneStyle() }
        while let group = rest.popFirst() {
            switch group[0] {
            case 38, 48:
                // The colour stands joined by colons, or as codes of its own.
                // One that is malformed styles nothing, and what it stood
                // with goes with it.
                let color: PaneColor?
                if group.count > 1 {
                    color = Self.extended(group.dropFirst())
                } else {
                    let count = rest.first == [5] ? 2 : rest.first == [2] ? 4 : 1
                    color = Self.extended(rest.prefix(count).compactMap { $0.count == 1 ? $0[0] : nil }[...])
                    rest = rest.dropFirst(count)
                }
                guard let color else { continue }
                if group[0] == 38 { fg = color } else { bg = color }
            // An underline of any kind is drawn as the plain one; kind 0 is none.
            case 4: underline = group.count == 1 || group[1] != 0
            case let code where group.count == 1: take(code)
            default: break
            }
        }
    }

    private mutating func take(_ code: Int) {
        switch code {
        case 0: self = PaneStyle()
        case 1: bold = true
        case 2: dim = true
        case 3: italic = true
        case 7: inverse = true
        case 22: (bold, dim) = (false, false)
        case 23: italic = false
        case 24: underline = false
        case 27: inverse = false
        case 30...37: fg = .ansi(UInt8(code - 30))
        case 39: fg = nil
        case 40...47: bg = .ansi(UInt8(code - 40))
        case 49: bg = nil
        case 90...97: fg = .ansi(UInt8(code - 90 + 8))
        case 100...107: bg = .ansi(UInt8(code - 100 + 8))
        default: break
        }
    }

    /// `5` and an index, or `2` and a triple.
    private static func extended(_ codes: ArraySlice<Int>) -> PaneColor? {
        let bytes = codes.dropFirst().compactMap { UInt8(exactly: $0) }
        switch (codes.first, codes.count, bytes.count) {
        case (5, 2, 1): return .ansi(bytes[0])
        case (2, 4, 3): return .rgb(bytes[0], bytes[1], bytes[2])
        default: return nil
        }
    }
}

/// One character as it stands in the pane, however many code points it is
/// (none for a blank), how it is drawn, and whether it takes two columns.
struct PaneCell: Equatable, Sendable {
    var text = ""
    var style = PaneStyle()
    var wide = false

    var columns: Int { wide ? 2 : 1 }
}

/// The screen to draw: its rows from the top, how many columns the widest is
/// or ever was, and the cell the cursor stands on, where it is shown. A read
/// says nothing of the cursor.
struct PaneScreen: Equatable, Sendable {
    var rows: [[PaneCell]] = []
    var width = 0
    var cursor: PaneCursor? = nil

    /// The rows' text, blanks as spaces and none at a row's end: what is read
    /// out, and what a test reads the screen by.
    var plain: [String] {
        rows.map { row in
            var line = row.map { $0.text.isEmpty ? " " : $0.text }.joined()
            while line.last == " " { line.removeLast() }
            return line
        }
    }
}

struct PaneCursor: Equatable, Sendable {
    var row: Int
    var column: Int
}

/// The most bytes of one cell's text. The longest joined emoji are half of it,
/// and marks without end on one letter would grow it with each frame.
let mostPaneText = 64

/// How a printed character stands to the one before it.
enum PanePrint: Equatable {
    /// It is a character of its own, over two columns where `wide`.
    case stands(wide: Bool)
    /// It belongs to the one before, which is this now.
    case joins(String, wide: Bool)
    /// It is not drawn.
    case dropped
}

/// What becomes of `scalar` printed after `last`, the text written just
/// before it, nil where the cursor was moved since. A mark, what a joiner
/// joins and a flag's second letter go into the character before them.
func panePrint(_ scalar: Unicode.Scalar, after last: String?) -> PanePrint {
    if scalar.value >= 0x20, scalar.value < 0x7F { return .stands(wide: false) }
    let properties = scalar.properties
    // One that turns the direction of the text would redraw the rest of the
    // row in another order than the pane's.
    if properties.generalCategory == .control || properties.isBidiControl { return .dropped }
    if let last, !last.isEmpty {
        let joined = last + String(scalar)
        if joined.count == 1 {
            guard joined.utf8.count <= mostPaneText else { return .dropped }
            return .joins(joined, wide: isWide(joined))
        }
    }
    return takesNoColumn(scalar) ? .dropped : .stands(wide: isWide(String(scalar)))
}

private func takesNoColumn(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
    case .nonspacingMark, .enclosingMark, .format: return scalar.value != 0xAD
    default: return false
    }
}

/// Whether a terminal gives the character two columns: the East Asian wide
/// and fullwidth blocks, and what is drawn as an emoji, by itself or as the
/// variation selector asks.
private func isWide(_ text: String) -> Bool {
    let scalars = text.unicodeScalars
    guard let first = scalars.first else { return false }
    if first.properties.isEmojiPresentation || scalars.contains("\u{FE0F}") { return true }
    return wideBlocks.contains { $0.contains(first.value) }
}

private let wideBlocks: [ClosedRange<UInt32>] = [
    0x1100...0x115F, 0x2E80...0x303E, 0x3041...0xA4CF, 0xA960...0xA97F, 0xAC00...0xD7A3,
    0xF900...0xFAFF, 0xFE10...0xFE19, 0xFE30...0xFE6F, 0xFF01...0xFF60, 0xFFE0...0xFFE6,
    0x16FE0...0x18DFF, 0x1AFF0...0x1B2FF, 0x1F200...0x1F265, 0x20000...0x3FFFD,
]

/// What a reader of terminal bytes is told of them.
protocol PaneWriter {
    mutating func print(_ scalar: Unicode.Scalar)
    /// A control character that stands alone: a line's end, a tab.
    mutating func control(_ code: UInt32)
    /// A control sequence: its codes, each with what a colon joined to it,
    /// `mark` what stood before or between them (`?` for a private one), and
    /// the letter that says which it is.
    mutating func sequence(_ codes: [[Int]], mark: String, _ action: Unicode.Scalar)
}

/// Tells text and control sequences apart, as a terminal does (after the
/// states of vte, which footplate reads them by). A title, a link and a
/// device's string are read past, and so is any other escape.
struct EscapeReader: Sendable {
    private enum State {
        case ground
        case escape
        /// An escape of three or more characters, read to its last.
        case longEscape
        case sequence
        /// A string runs to its end mark, `ESC \`, or for a title or a link
        /// the bell too.
        case string(bell: Bool)
    }

    /// More than any sequence holds: one longer is read past and says nothing.
    private static let mostCodes = 128

    private var state = State.ground
    private var codes = ""
    private var mark = ""

    mutating func read(_ text: String, into writer: inout some PaneWriter) {
        for scalar in text.unicodeScalars { take(scalar, &writer) }
    }

    private mutating func take(_ scalar: Unicode.Scalar, _ writer: inout some PaneWriter) {
        let code = scalar.value
        // These begin or end a sequence wherever they stand.
        if code == 0x1B {
            state = .escape
            return
        }
        if code == 0x18 || code == 0x1A {
            state = .ground
            return
        }
        switch state {
        case .ground:
            if code < 0x20 { writer.control(code) } else { writer.print(scalar) }
        case .string(let bell):
            if bell, code == 0x07 { state = .ground }
        case .escape:
            switch scalar {
            case "[": (state, codes, mark) = (.sequence, "", "")
            case "]": state = .string(bell: true)
            case "P", "X", "^", "_": state = .string(bell: false)
            default:
                if code < 0x20 { writer.control(code) } else { state = code < 0x30 ? .longEscape : .ground }
            }
        case .longEscape:
            if code < 0x20 { writer.control(code) } else if code >= 0x30 { state = .ground }
        case .sequence:
            switch code {
            case 0..<0x20: writer.control(code)
            case 0x30...0x3B: codes.unicodeScalars.append(scalar)
            case 0x20...0x2F, 0x3C...0x3F: mark.unicodeScalars.append(scalar)
            case 0x40...0x7E:
                state = .ground
                if codes.utf8.count <= Self.mostCodes, mark.utf8.count <= 2 {
                    writer.sequence(Self.parsed(codes), mark: mark, scalar)
                }
            default: state = .ground
            }
            if codes.utf8.count > Self.mostCodes { codes = String(repeating: "0", count: Self.mostCodes + 1) }
            if mark.utf8.count > 2 { mark = "???" }
        }
    }

    /// `1;38:5:7` as its codes; one left out is 0, and one too large to be
    /// any is none of them.
    private static func parsed(_ codes: String) -> [[Int]] {
        if codes.isEmpty { return [] }
        return codes.split(separator: ";", omittingEmptySubsequences: false).map { group in
            group.split(separator: ":", omittingEmptySubsequences: false).map { $0.isEmpty ? 0 : Int($0) ?? Int(UInt16.max) }
        }
    }
}

/// A `SessionScreen` answer as rows of cells: a pane read once, or what a
/// command printed to its log. It moves no cursor: a line's end breaks the
/// row, and every sequence but the styling is dropped.
func paneSnapshot(_ text: String) -> PaneScreen {
    var reader = EscapeReader()
    var writer = SnapshotWriter()
    reader.read(text, into: &writer)
    return writer.screen
}

private struct SnapshotWriter: PaneWriter {
    var screen = PaneScreen(rows: [[]])
    private var style = PaneStyle()
    private var column = 0
    /// A carriage return stands before what comes next: with a line's end
    /// after it the two break the row once, and alone it breaks it too.
    private var returned = false

    mutating func print(_ scalar: Unicode.Scalar) {
        if returned { breakRow() }
        let row = screen.rows.count - 1
        switch panePrint(scalar, after: screen.rows[row].last?.text) {
        case .dropped: return
        case .joins(let text, let wide):
            let last = screen.rows[row].count - 1
            column += (wide ? 2 : 1) - screen.rows[row][last].columns
            screen.rows[row][last].text = text
            screen.rows[row][last].wide = wide
        case .stands(let wide):
            screen.rows[row].append(PaneCell(text: scalar == " " ? "" : String(scalar), style: style, wide: wide))
            column += wide ? 2 : 1
        }
        screen.width = max(screen.width, column)
    }

    mutating func control(_ code: UInt32) {
        switch code {
        case 0x0A, 0x0B, 0x0C: breakRow()
        case 0x0D: returned = true
        case 0x09:
            // To the next stop of eight.
            if returned { breakRow() }
            for _ in 0..<(8 - column % 8) { print(" ") }
        default: break
        }
    }

    mutating func sequence(_ codes: [[Int]], mark: String, _ action: Unicode.Scalar) {
        if action == "m", mark.isEmpty { style.take(codes) }
    }

    private mutating func breakRow() {
        returned = false
        column = 0
        screen.rows.append([])
    }
}
