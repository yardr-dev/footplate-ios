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

/// An ask in a conversation, two lines under the letter that names it or by
/// itself at its time: in meta which ask it is and how long it has waited, with
/// what the yard does instead where it will take the default, or what became of
/// it; then the question's first line beside Open card. Each line is one line,
/// cut at the end. The whole row is the button, and opens the card in Decide:
/// nothing is answered here (footplate-ios-x2y5).
struct AskRow: View {
    var ask: AskPreview
    var openAsk: (String, Int64) -> Void

    var body: some View {
        Button {
            openAsk(ask.bead, ask.ask)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(about)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .lineLimit(1)
                HStack(spacing: 12) {
                    Text(ask.question)
                        .themeType(.body)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // Laid out first and on one line, so that large text cuts
                    // the question and never wraps these words.
                    Text("Open card")
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textAccent.color)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            ["Open card for ask \(ask.ask)", about, ask.question].filter { !$0.isEmpty }.joined(separator: ", ")
        )
        .accessibilityIdentifier("ask-row-\(ask.bead)-\(ask.ask)")
    }

    /// The first line: the head, then what the yard will do if nobody answers.
    private var about: String {
        [ask.head, ask.defaultLine].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
