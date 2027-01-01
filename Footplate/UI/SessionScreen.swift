import SwiftUI
import UIKit

// A session's Screen (footplate-fjwn): what its pane shows, over the whole
// screen and read only, with no keyboard. The head has the session's name, how
// the screen stands to the pane's now, Refresh where it is not followed, and
// the close button. It is dark in both looks, as the terminal is. The pane has
// one text size and scrolls both ways (`PaneView`): a turned phone shows more
// of its columns.
struct SessionScreenView: View {
    @Bindable var model: ScreenModel
    /// Given by the cover, which holds it while it slides away.
    var session: String
    var font: UIFont = paneFont()

    var body: some View {
        VStack(spacing: 0) {
            head
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        // The status bar over it too.
        .preferredColorScheme(.dark)
    }

    private var head: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(session)
                    .themeType(.title)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .truncationMode(.tail)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("screen-session")
                if let words = model.standing.words {
                    Text([words, model.standing.why].compactMap { $0 }.joined(separator: " · "))
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .accessibilityIdentifier("screen-standing")
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if model.standing != .live {
                button("Refresh", "arrow.clockwise") { model.refresh() }
            }
            button("Close", "xmark") { model.close() }
        }
        .padding(.leading, 20)
        .padding(.trailing, 6)
        .frame(minHeight: 56)
        .clearOfWindowControls()
    }

    private func button(_ label: String, _ glyph: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: glyph)
                .font(.system(size: 18))
                .foregroundStyle(ThemeColor.textPrimary.color)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("screen-\(label.lowercased())")
    }

    @ViewBuilder
    private var content: some View {
        switch model.shown {
        case .asked:
            Loading(says: "Reading the screen…")
        case .not(let why):
            ScrollView { line(why, .textError) }
        case .here(let screen):
            PaneView(screen: screen, font: font)
        }
    }

    private func line(_ text: String, _ color: ThemeColor) -> some View {
        Text(text)
            .themeType(.body)
            .foregroundStyle(color.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .accessibilityIdentifier("screen-line")
    }
}

/// The button that opens a crew member's Screen, in Chat's header: the
/// terminal's glyph in its 48 point target.
struct ScreenButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "terminal")
                .font(.system(size: 20))
                .foregroundStyle(ThemeColor.textPrimary.color)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Screen")
        .accessibilityHint("Shows what their session shows")
        .accessibilityIdentifier("screen-button")
    }
}

extension View {
    /// Hangs the open Screen over this view: over the tabs, and over the bead
    /// sheet of a conversation, since a view under a sheet can cover nothing.
    /// It stands here and not at the button that opens it, which goes when the
    /// session ends, while the last screen is to stay.
    func screenCover(_ model: ScreenModel?, overSheet: Bool = false) -> some View {
        fullScreenCover(item: Binding(
            get: { model?.overSheet == overSheet ? model?.route : nil },
            set: { if $0 == nil { model?.close() } }
        )) { route in
            if let model { SessionScreenView(model: model, session: route.session) }
        }
    }
}
