@testable import Footplate
import Foundation
import XCTest

// The pane's text and frames as rows of cells, held to what footplate holds
// its own to (`src/ansi.rs` and `src/grid.rs`): the same recordings of real
// panes, in `Panes/`, and the same small cases beside them.

/// The recording `name`: the stream's lines, and herdr's own read of the same
/// pane at their end.
func paneRecording(_ name: String) throws -> (lines: [ScreenLine], read: String) {
    let bundle = Bundle(for: PaneTests.self)
    let frames = try XCTUnwrap(bundle.url(forResource: "pane-\(name)", withExtension: "jsonl"), "no recording \(name)")
    let read = try XCTUnwrap(bundle.url(forResource: "pane-\(name)", withExtension: "ansi"), "no read of \(name)")
    let lines = try String(contentsOf: frames, encoding: .utf8).split(separator: "\n").map {
        try JSONDecoder().decode(ScreenLine.self, from: Data($0.utf8))
    }
    return (lines, try String(contentsOf: read, encoding: .utf8))
}

final class PaneTests: XCTestCase {
    private func fed(_ frames: String...) -> PaneGrid {
        var grid = PaneGrid()
        grid.full(columns: 20, rows: 3, Data(frames[0].utf8))
        for frame in frames.dropFirst() { grid.frame(Data(frame.utf8)) }
        return grid
    }

    // MARK: - The grid

    /// The frames recorded of real panes leave the screen that herdr's own
    /// read of the pane gave at the same moment: the same characters in the
    /// same styles, but for blanks at a row's end. Two differences are
    /// herdr's. Its frames say reversed text in the colours it comes to, with
    /// black on white for the pane's own, where its read says that it is
    /// reversed. And its read goes on in the ground of the character before
    /// over cells that nothing was written to (a program that moved the cursor
    /// past them), where its frames say that they have none.
    func testRecordedPanesStandAsHerdrReadsThem() throws {
        /// The rows without what draws nothing at their end, and without the
        /// empty rows at the foot.
        func drawn(_ screen: PaneScreen) -> [[PaneCell]] {
            var rows = screen.rows.map { row in
                var cells = row.map { cell in
                    var cell = cell
                    if cell.style.inverse {
                        let (fg, bg) = (cell.style.fg, cell.style.bg)
                        cell.style.inverse = false
                        cell.style.fg = bg ?? .rgb(0, 0, 0)
                        cell.style.bg = fg ?? .rgb(255, 255, 255)
                    }
                    // A blank has no colour of its own to see.
                    if cell.text.isEmpty, !cell.style.underline { cell.style = PaneStyle(bg: cell.style.bg) }
                    return cell
                }
                while let last = cells.last, last == PaneCell() { cells.removeLast() }
                return cells
            }
            while rows.last?.isEmpty == true { rows.removeLast() }
            return rows
        }
        for name in ["claude", "muse", "vi", "top"] {
            let (lines, read) = try paneRecording(name)
            var grid = PaneGrid()
            for line in lines {
                let frame = try XCTUnwrap(line.frame)
                if line.full { grid.full(columns: line.cols, rows: line.rows, frame) } else { grid.frame(frame) }
            }
            XCTAssertGreaterThan(lines.filter { !$0.full }.count, 5, name)
            let stands = drawn(grid.screen)
            let wants = drawn(paneSnapshot(read))
            XCTAssertEqual(stands.count, wants.count, name)
            for (row, (stands, wants)) in zip(stands, wants).enumerated() {
                var wants = wants
                // From the end, so that each is held against the one before it
                // as the read has it.
                for at in stride(from: min(wants.count, stands.count) - 1, to: 0, by: -1)
                where stands[at] == PaneCell() && wants[at].text.isEmpty && wants[at].style.bg == wants[at - 1].style.bg {
                    wants[at].style = PaneStyle()
                }
                XCTAssertEqual(stands, wants, "\(name), row \(row)")
            }
        }
    }

    func testAFrameChangesOnlyTheCellsItNames() {
        // The frames of a typed `echo hi` and a Backspace, as herdr sent them.
        var grid = fed(
            "\u{1B}[?2026h\u{1B}[?25l\u{1B}]8;;\u{1B}\\\u{1B}[2J\u{1B}[1;1H\u{1B}[0;39;49msh-3.2$\u{1B}[?25h\u{1B}[?2026l",
            "\u{1B}[1;9H\u{1B}[0;39;49mecho\u{1B}[1;14Hhi\u{1B}[1;16H",
            "\u{1B}[1;15H \u{1B}[1;15H"
        )
        XCTAssertEqual(grid.screen.plain, ["sh-3.2$ echo h"])
        XCTAssertEqual(grid.screen.cursor, PaneCursor(row: 0, column: 14))
        // What no frame reached is not drawn: the row goes on to the cursor.
        XCTAssertEqual(grid.screen.width, 16)
        XCTAssertEqual(grid.screen.rows[0].count, 15)
        // A hidden cursor is not drawn, nor the blank it stood on.
        grid.frame(Data("\u{1B}[?25l".utf8))
        XCTAssertNil(grid.screen.cursor)
        XCTAssertEqual(grid.screen.rows[0].count, 14)
    }

    func testWideAndJoinedCharactersTakeTheirCells() {
        // As herdr sent them: it places the cursor after each.
        let grid = fed(
            "\u{1B}[1;1Ha漢\u{1B}[1;4H字\u{1B}[1;6Hb\u{1B}[1;8H👩\u{200D}💻\u{1B}[1;10Hx\u{1B}[1;12He\u{301}\u{1B}[1;13Hz",
            "\u{1B}[2;1H❤\u{FE0F}\u{1B}[2;3Hy\u{1B}[2;5H🇩🇪\u{1B}[2;7Hw\u{1B}[2;8H👍🏽\u{1B}[3;1H"
        )
        XCTAssertEqual(grid.screen.plain, ["a漢字b 👩\u{200D}💻x e\u{301}z", "❤\u{FE0F}y 🇩🇪w👍🏽", ""])
        // Two halves are one character, and the width counts both: the last
        // letter is the thirteenth cell, and the cursor stood after it.
        XCTAssertEqual(grid.screen.width, 14)
        // Half of a wide character written over takes the other half too.
        XCTAssertEqual(fed("\u{1B}[1;1H漢", "\u{1B}[1;2Hx").screen.plain, [" x"])
        XCTAssertEqual(fed("\u{1B}[1;1H漢z", "\u{1B}[1;1Hx").screen.plain, ["x z"])
    }

    /// A pane that clears itself is as high and wide to its reader as it was,
    /// and one drawn whole anew within the stream too.
    func testAScreenDoesNotShrink() {
        var grid = fed("\u{1B}[1;1Hone\u{1B}[3;1Hthree", "\u{1B}[2J\u{1B}[1;1H")
        XCTAssertEqual(grid.screen.rows.count, 3)
        XCTAssertEqual(grid.screen.width, 6)
        grid.full(columns: 20, rows: 3, Data("\u{1B}[1;1Hx".utf8))
        XCTAssertEqual(grid.screen.plain, ["x", "", ""])
        XCTAssertEqual(grid.screen.width, 6)
        // One of fewer rows has no more than it says.
        grid.full(columns: 20, rows: 2, Data())
        XCTAssertEqual(grid.screen.rows.count, 2)
    }

    /// Whatever size a frame says and whatever it writes, the grid stays
    /// within its bounds.
    func testAFrameBeyondAllBoundsIsKeptInThem() {
        var grid = PaneGrid()
        // Before any size is said there is nowhere to write.
        grid.frame(Data("\u{1B}[9;9Hx\u{1B}[2J".utf8))
        XCTAssertEqual(grid.screen, PaneScreen())
        for size in [-1, 0] {
            grid.full(columns: size, rows: 5, Data("\u{1B}[2;2Hx".utf8))
            grid.full(columns: 5, rows: size, Data("\u{1B}[2;2Hx".utf8))
            XCTAssertTrue(grid.screen.rows.isEmpty)
        }
        grid.full(columns: .max, rows: .max, Data("\u{1B}[65535;99999999999999999999Hxyz".utf8))
        XCTAssertEqual(grid.screen.rows.count, mostPaneRows)
        XCTAssertEqual(grid.screen.width, mostPaneColumns)
        grid.full(columns: 4, rows: 1, Data(("a" + String(repeating: "\u{301}", count: 1000)).utf8))
        XCTAssertLessThanOrEqual(grid.screen.rows[0][0].text.utf8.count, mostPaneText)
        // A wide character with one cell left takes that one.
        grid.full(columns: 4, rows: 1, Data("\u{1B}[1;4H漢".utf8))
        XCTAssertEqual(grid.screen.plain, ["   漢"])
        // A sequence without end says nothing, and what follows it stands.
        grid.full(columns: 4, rows: 1, Data(("\u{1B}[" + String(repeating: "1;", count: 5000) + "mok").utf8))
        XCTAssertEqual(grid.screen.plain, ["ok"])
        XCTAssertTrue(grid.screen.rows[0].allSatisfy { $0.style == PaneStyle() })
    }

    // MARK: - A read

    func testTheStylingOfARead() {
        func style(_ text: String) -> PaneStyle? { paneSnapshot(text).rows[0].last?.style }
        let cases: [(String, PaneStyle)] = [
            ("1", PaneStyle(bold: true)), ("2", PaneStyle(dim: true)), ("3", PaneStyle(italic: true)),
            ("4", PaneStyle(underline: true)), ("7", PaneStyle(inverse: true)),
            ("1;2;22", PaneStyle()), ("3;23", PaneStyle()), ("4;24", PaneStyle()), ("7;27", PaneStyle()),
            // An underline of any kind is the plain one, and kind 0 is none.
            ("4:3", PaneStyle(underline: true)), ("4;4:0", PaneStyle()),
            ("31", PaneStyle(fg: .ansi(1))), ("91", PaneStyle(fg: .ansi(9))), ("31;39", PaneStyle()),
            ("44", PaneStyle(bg: .ansi(4))), ("104", PaneStyle(bg: .ansi(12))), ("44;49", PaneStyle()),
            ("38;5;200", PaneStyle(fg: .ansi(200))), ("48:5:8", PaneStyle(bg: .ansi(8))),
            ("38;2;1;2;3", PaneStyle(fg: .rgb(1, 2, 3))), ("48:2:1:2:3", PaneStyle(bg: .rgb(1, 2, 3))),
            ("1;3;38;5;7;48;2;1;2;3", PaneStyle(bold: true, italic: true, fg: .ansi(7), bg: .rgb(1, 2, 3))),
            // No codes is a reset, as 0 is.
            ("1m\u{1B}[", PaneStyle()), ("1;31;0", PaneStyle()),
            // What is no code, no colour or no plain sequence styles nothing.
            ("999", PaneStyle()), ("21", PaneStyle()), ("38;5;999", PaneStyle()), ("38;2;1;2;999", PaneStyle()),
            ("38;1", PaneStyle()), ("38", PaneStyle()), ("38;2;1", PaneStyle()), ("?1", PaneStyle()),
        ]
        for (codes, wants) in cases {
            XCTAssertEqual(style("\u{1B}[\(codes)mx"), wants, codes)
        }
        // A style runs past a line's end, as the terminal keeps it.
        XCTAssertEqual(paneSnapshot("\u{1B}[1ma\nb").rows[1][0].style.bold, true)
    }

    func testAReadShowsNothingButItsText() {
        for (text, wants) in [
            ("a\u{1B}[2Jb", "ab"), ("a\u{1B}[1;1Hb", "ab"), ("a\u{1B}[?25lb", "ab"),
            ("a\u{1B}]0;title\u{07}b", "ab"), ("a\u{1B}]8;;http://x\u{1B}\\b", "ab"),
            ("a\u{1B}P1$r0$q\u{1B}\\b", "ab"), ("a\u{1B}MX", "aX"), ("a\u{1B}(Pb", "ab"),
            // One cut off takes no text with it.
            ("a\u{1B}[", "a"), ("a\u{1B}", "a"), ("a\u{1B}[38;5", "a"),
            // One that turns the text's direction would redraw the row.
            ("a\u{202E}b\u{7}\u{7F}\u{85}", "ab"),
        ] {
            XCTAssertEqual(paneSnapshot(text).plain, [wants], text.debugDescription)
        }
        // A carriage return breaks the row, once with a line's end after it.
        XCTAssertEqual(paneSnapshot("ab\r\nc\nd\re").plain, ["ab", "c", "d", "e"])
        XCTAssertEqual(paneSnapshot("a\tb\nabcdefgh\ti").plain, ["a       b", "abcdefgh        i"])
        XCTAssertEqual(paneSnapshot("ab\r\n漢字f\ng").width, 5)
        XCTAssertEqual(paneSnapshot(""), PaneScreen(rows: [[]]))
    }

    func testTheSixteenAreCampbellsAndTheRestAreStandard() {
        for (color, wants) in [
            (PaneColor.ansi(1), [0xC5, 0x0F, 0x1F]), (.ansi(8), [0x76, 0x76, 0x76]), (.ansi(16), [0, 0, 0]),
            (.ansi(21), [0, 0, 255]), (.ansi(231), [255, 255, 255]), (.ansi(232), [8, 8, 8]),
            (.ansi(255), [238, 238, 238]), (.rgb(1, 2, 3), [1, 2, 3]),
        ] as [(PaneColor, [UInt8])] {
            let (r, g, b) = color.triple
            XCTAssertEqual([r, g, b], wants, "\(color)")
        }
    }
}
