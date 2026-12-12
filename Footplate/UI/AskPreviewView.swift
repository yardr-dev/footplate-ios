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
