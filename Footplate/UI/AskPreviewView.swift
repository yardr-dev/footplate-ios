import SwiftUI

/// An open ask with its question and one Open card into Decide.
/// No ground or border of its own: the cards are Decide's alone.
struct AskPreviewView: View {
    var ask: AskPreview
    var openAsk: (String, Int64) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(ask.head)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
            if !ask.defaultLine.isEmpty {
                Text(ask.defaultLine)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
            if !ask.question.isEmpty {
                Text(ask.question)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
            }
            Button {
                openAsk(ask.bead, ask.ask)
            } label: {
                // A bordered button of 32 points in a target of 48, as the
                // code block's Copy is, standing on the text's own edge.
                Text("Open card")
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textAccent.color)
                    .padding(.horizontal, 12)
                    .frame(minWidth: 48, minHeight: 32)
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(ThemeColor.borderStrong.color, lineWidth: 1) }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open card for ask \(ask.ask)")
            .accessibilityIdentifier("open-card-\(ask.bead)-\(ask.ask)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }
}

/// An ask in a conversation, a card under the letter that names it or by
/// itself at its time (footplate-ios-712j): the question leads, over which ask
/// it is and how long it has waited, or what the yard does instead where it
/// will take the default; once the ask is open no more, the answer leads behind
/// a tick, or what became of it, over which ask it was and what it asked. Each
/// line is one line, cut at its end, so that the cards are one height in every
/// state; from the first text size of 1.3 times the default the lead wraps to
/// three, for one line holds too few words of a question there. At the two
/// largest sizes the line of a wait shrinks before its words are cut, as their
/// end says whom the ask waits on (footplate-ios-kptb). The whole card is the
/// button, with a chevron to say so, and opens the ask in Decide: nothing is
/// answered here (footplate-ios-x2y5).
struct AskRow: View {
    var ask: AskPreview
    /// The row last opened from this conversation, drawn selected while its ask
    /// is open.
    var opened: Bool
    var openAsk: (String, Int64) -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    /// The tick stands among the lead's words and grows with them.
    @ScaledMetric(relativeTo: .body) private var tick: CGFloat = 18

    var body: some View {
        Button {
            openAsk(ask.bead, ask.ask)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if ask.answered {
                            Image(systemName: "checkmark")
                                .font(.system(size: tick * 0.72, weight: .semibold))
                                .foregroundStyle(ThemeColor.textPrimary.color)
                                .frame(width: tick, height: tick)
                                .accessibilityHidden(true)
                        }
                        Text(ask.lead)
                            .themeType(.lead)
                            .foregroundStyle(ThemeColor.textPrimary.color)
                            .lineLimit(textSize >= .xxxLarge ? 3 : 1)
                    }
                    Text(about)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .lineLimit(1)
                        .minimumScaleFactor(ask.isWait && textSize >= .accessibility4 ? 0.7 : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle((ask.became == nil ? ThemeColor.textAccent : ThemeColor.textSecondary).color)
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(AskCardStyle(decided: ask.became != nil, opened: opened))
        .accessibilityLabel(
            ["Open card for ask \(ask.ask)", spoken, ask.question].filter { !$0.isEmpty }.joined(separator: ", ")
        )
        .accessibilityIdentifier("ask-row-\(ask.bead)-\(ask.ask)")
        .accessibilityAddTraits(opened && ask.became == nil ? .isSelected : [])
    }

    /// The second line, with the words of a wait heavier and in the primary ink.
    private var about: AttributedString {
        var line = AttributedString(ask.about)
        if ask.isWait, let words = line.range(of: AskPreview.waitingWords) {
            line[words].font = .custom(ThemeType.section.face, size: ThemeType.meta.size, relativeTo: ThemeType.meta.textStyle)
            line[words].foregroundColor = ThemeColor.textPrimary.color
        }
        return line
    }

    /// What a screen reader is told of the ask before its question: the head,
    /// then what the yard will do if nobody answers.
    private var spoken: String {
        [ask.head, ask.defaultLine].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The box of an ask's card in a conversation: raised on a hairline while the
/// ask is open, on the hover surface under a 2-point accent where it is
/// selected, and once open no more a strong hairline round no surface. Selected
/// is the card under the finger and the one last opened from the conversation;
/// a decided card is never drawn so. A style, so that it hears of the press.
private struct AskCardStyle: ButtonStyle {
    var decided: Bool
    var opened: Bool

    func makeBody(configuration: Configuration) -> some View {
        let selected = !decided && (configuration.isPressed || opened)
        let box = RoundedRectangle(cornerRadius: 8)
        let edge: ThemeColor = selected ? .textAccent : decided ? .borderStrong : .borderSubtle
        configuration.label
            .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 12))
            // A least height: two lines of the default size stand in its
            // middle, and larger text grows it.
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(decided ? Color.clear : (selected ? ThemeColor.surfaceHover : .surfaceRaised).color, in: box)
            // Drawn inside the box, so that the 2 points of a selected one
            // change no size.
            .overlay { box.strokeBorder(edge.color, lineWidth: selected ? 2 : 1) }
            .contentShape(box)
    }
}
