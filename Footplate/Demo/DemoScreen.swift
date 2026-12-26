import Foundation

// What a session of the demo yard shows on its Screen: the pane of a coding
// agent, recorded for footplate's tests (`pane-claude.ansi`), without its line
// about a lost connection and with a made-up path. Nothing in it moves: the
// stream has it whole and then only beats.

enum DemoScreen {
    /// As `SessionScreen` reads it, a line to a row.
    static let text = rows.joined(separator: "\n")

    /// The same screen as the stream's first frame draws it: each row placed
    /// by a cursor move, and the cursor hidden, as the agent hides it.
    static let frame = Data(
        ("\u{1B}[?25l\u{1B}[2J" + rows.enumerated().map { "\u{1B}[\($0.offset + 1);1H\u{1B}[0m\($0.element)" }.joined()).utf8
    )

    private static let rows: [String] = {
        let (clay, grey, body) = ("\u{1B}[38;2;215;119;87m", "\u{1B}[38;2;168;168;168m", "\u{1B}[0m")
        let rule = "\u{1B}[38;2;136;136;136m" + String(repeating: "─", count: 119) + body
        let shell = "\u{1B}[48;2;50;50;50m"
        return [
            "",
            "\(clay) ▐\u{1B}[48;2;0;0;0m▛███▛█\u{1B}[49m   \(body)\u{1B}[1mClaude Code \(body)\(grey)v2.1.358",
            "\(clay)▝▜\u{1B}[48;2;0;0;0m█████\u{1B}[49m█▀  \(grey)Opus 5.6 · API Usage Billing",
            "\(clay) ▝▝   ▝▝   \(grey)~/yard/notes",
            "",
            "\(clay)▎ \(body)\u{1B}[1mAuto mode is now Claude Code's default permission mode.",
            "\(clay)▎ \(grey)Auto mode lets Claude handle permission prompts automatically. Claude checks each tool call for risky actions and",
            "\(clay)▎ \(grey)prompt injection before executing, runs the ones it assesses as lower-risk, and blocks the rest.",
            "",
            "\u{1B}[38;2;253;93;177m\(shell)! \u{1B}[38;2;255;255;255m cat signals.txt" + String(repeating: " ", count: 101),
            "\(grey)  ⎿  \(body)Signals at the east junction",
            "",
            "     1. The home signal stands at danger until the block is clear.",
            "     2. The distant signal repeats it, 800 m before.",
            "     3. 信号所 is the word for the cabin on the old plates. 🚦",
            "",
            "     A driver who passes one at danger stops, and calls the box.",
            "     Nobody moves the train before the signaller answers.",
            "", "", "", "", "", "", "", "", "", "", "", "", "",
            rule,
            "\(grey)❯ \(body)Which signal stands at 危険? 👩\u{200D}💻 é\u{1B}[7m ",
            rule,
            "  \u{1B}[38;2;255;193;7m⏵⏵ auto mode on\(grey) (shift+tab to cycle)",
        ]
    }()
}
