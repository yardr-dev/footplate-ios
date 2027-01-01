import SwiftUI

// A crew member's answer at the foot of their conversation as they write it
// (footplate-ios-fqqy, after Android's ui/GrowingLetter.kt).

/// The live `letter`, drawn as the letter it becomes: its words stand where that
/// one's do, and what its member is doing stands in the room that one's
/// `LetterFoot` takes, so that nothing moves as the one takes the other's place.
/// It has no Copy, no thumbs and no time. VoiceOver passes over the words, which
/// it reads once they are a letter.
struct LiveLetterView: View {
    var letter: LiveLetter
    /// The bead ids that chip, as in a letter.
    var beads: Set<String>
    /// The letter to come has thumbs.
    var reactable: Bool
    var links: OpenURLAction

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !letter.text.isEmpty {
                MessageText(text: letter.text, beads: beads)
                    .equatable()
                    .environment(\.openURL, links)
                    .accessibilityHidden(true)
            }
            ZStack(alignment: .leading) {
                // The foot to come, for its room alone: at a large text size it
                // is two lines high.
                LetterFoot(row: LetterRow(copy: "-", thumbs: reactable, after: "00:00"), mine: false) { _ in }
                    .hidden()
                if let doing = letter.doing { DoingLine(doing: doing) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What the member is doing, in the look of the thread's own line of them at
/// work: dots that move while they go on by themselves, a still one where they
/// wait for somebody, in the accent but where that is another person.
private struct DoingLine: View {
    var doing: Doing

    var body: some View {
        HStack(spacing: 8) {
            if doing.moves {
                WorkingDots()
            } else {
                Circle()
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
            }
            Text(doing.rawValue)
        }
        .themeType(.meta)
        .foregroundStyle((doing.moves || doing == .waitsForOperator ? ThemeColor.textSecondary : ThemeColor.textAccent).color)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("live-state")
    }
}
