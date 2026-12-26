import Foundation

// A session's pane as it stands between the frames of the yard's screen
// stream, after footplate's `grid.rs`. herdr sends the whole screen once and
// then only the cells that changed, each run placed by a cursor move, so what
// a frame does not name stands. The yard streams every pane as 400 columns by
// 120 rows, whatever its own size, so that none is cut: what no frame has
// reached is never drawn.

/// The most columns and rows a frame is taken at: the grid is made at the size
/// the yard says, and no pane comes near these.
let mostPaneColumns = 1000
let mostPaneRows = 500

struct PaneGrid: Sendable {
    private var reader = EscapeReader()
    private var cells = GridWriter()

    /// Takes in a frame that draws the whole screen anew, `columns` by `rows`:
    /// the first of a stream, and any the yard sends whole after it.
    mutating func full(columns: Int, rows: Int, _ bytes: Data) {
        reader = EscapeReader()
        cells = GridWriter(
            columns: min(max(columns, 0), mostPaneColumns), rows: min(max(rows, 0), mostPaneRows), reached: cells.reached
        )
        frame(bytes)
    }

    /// Takes in a frame of the cells that changed since the one before. Each
    /// is a whole update, so no character is cut between two.
    mutating func frame(_ bytes: Data) {
        reader.read(String(decoding: bytes, as: UTF8.self), into: &cells)
        cells.reach()
    }

    /// The screen to draw: its rows as far as any frame has reached, so that
    /// it does not shrink and grow under its reader as a pane is cleared and
    /// written again, each cut after the last cell that shows.
    var screen: PaneScreen { cells.screen }
}

/// The cells and where the next is written.
private struct GridWriter: PaneWriter {
    private struct Slot {
        var cell = PaneCell()
        /// The right half of the wide character before it.
        var half = false

        /// It draws something: a character, or a ground or a line under a
        /// blank one.
        var shows: Bool {
            !cell.text.isEmpty || half || cell.style.bg != nil || cell.style.inverse || cell.style.underline
        }
    }

    private let columns: Int
    private let rows: Int
    private var slots: [Slot]
    /// From 0. The column stands one past the last after a character there.
    private var cursor = PaneCursor(row: 0, column: 0)
    private var cursorShown = true
    private var style = PaneStyle()
    /// The slot written last, which a mark or a joined character goes into;
    /// none once the cursor was moved.
    private var last: Int?
    /// How many rows and columns anything was ever drawn in.
    private(set) var reached: (rows: Int, columns: Int)

    init(columns: Int = 0, rows: Int = 0, reached: (rows: Int, columns: Int) = (0, 0)) {
        // A grid with no columns has no rows: there is nowhere to write.
        self.columns = columns
        self.rows = columns == 0 ? 0 : rows
        self.reached = reached
        slots = Array(repeating: Slot(), count: self.columns * self.rows)
    }

    /// The cell the cursor stands on, where it is shown: the last of its row
    /// while it waits past the edge, and a wide character's first.
    private var cursorCell: PaneCursor? {
        guard cursorShown, !slots.isEmpty else { return nil }
        let column = min(cursor.column, columns - 1)
        return PaneCursor(row: cursor.row, column: slots[cursor.row * columns + column].half ? column - 1 : column)
    }

    /// Where the row ends: after its last cell that shows, or the cursor.
    private func end(_ row: Int, _ cursor: PaneCursor?) -> Int {
        let start = row * columns
        var end = columns
        while end > 0, !slots[start + end - 1].shows { end -= 1 }
        return cursor?.row == row ? max(end, cursor!.column + 1) : end
    }

    mutating func reach() {
        let cursor = cursorCell
        for row in 0..<rows {
            let end = end(row, cursor)
            if end > 0 { reached = (max(reached.rows, row + 1), max(reached.columns, end)) }
        }
    }

    var screen: PaneScreen {
        let cursor = cursorCell
        return PaneScreen(
            rows: (0..<min(reached.rows, rows)).map { row in
                slots[(row * columns)..<(row * columns + end(row, cursor))].compactMap { $0.half ? nil : $0.cell }
            },
            width: reached.columns, cursor: cursor
        )
    }

    /// Blanks the slot, and the other half of a wide character it was in.
    private mutating func blank(_ at: Int) {
        if slots[at].half { slots[at - 1] = Slot() }
        if slots[at].cell.wide { slots[at + 1] = Slot() }
        slots[at] = Slot()
    }

    /// Stands `text` at the slot, over two where it is wide. One with a single
    /// column left takes that one.
    private mutating func put(_ text: String, wide: Bool, at: Int) {
        let row = at / columns
        let wide = wide && (at + 1) % columns != 0
        blank(at)
        if wide {
            blank(at + 1)
            slots[at + 1] = Slot(cell: PaneCell(style: style), half: true)
        }
        slots[at].cell = PaneCell(text: text == " " ? "" : text, style: style, wide: wide)
        last = at
        cursor = PaneCursor(row: row, column: at % columns + (wide ? 2 : 1))
    }

    mutating func print(_ scalar: Unicode.Scalar) {
        switch panePrint(scalar, after: last.map { slots[$0].cell.text }) {
        case .dropped: return
        case .joins(let text, let wide): put(text, wide: wide, at: last!)
        case .stands(let wide):
            // herdr places every run inside the screen: nothing wraps.
            guard cursor.row < rows, cursor.column < columns else { return }
            put(String(scalar), wide: wide, at: cursor.row * columns + cursor.column)
        }
    }

    /// herdr moves the cursor by sequences alone.
    mutating func control(_ code: UInt32) {}

    mutating func sequence(_ codes: [[Int]], mark: String, _ action: Unicode.Scalar) {
        last = nil
        func code(_ at: Int) -> Int { codes.indices.contains(at) ? codes[at][0] : 0 }
        switch (mark, action) {
        case ("", "H"):
            cursor = PaneCursor(
                row: min(max(code(0) - 1, 0), max(rows - 1, 0)), column: min(max(code(1) - 1, 0), max(columns - 1, 0))
            )
        case ("", "m"): style.take(codes)
        case ("", "J") where code(0) == 2: slots = Array(repeating: Slot(), count: slots.count)
        case ("?", "h") where code(0) == 25: cursorShown = true
        case ("?", "l") where code(0) == 25: cursorShown = false
        // Any other, the marks around a frame among them: a frame is taken in
        // whole anyway.
        default: break
        }
    }
}
