import SwiftUI
import UIKit

// The controls the screens share, in yardr's tokens on SwiftUI's
// shapes: 48-point targets (yardr-design's Phone section), radius 6.

/// A disabled button of either kind is drawn as yardr-design's
/// `.yd-btn:disabled` draws it: no fill, the subtle hairline and the
/// disabled text colour. Tokens, not opacity, so it reads the same on
/// every surface.
struct FootplateButtonStyle: ButtonStyle {
    let primary: Bool
    /// No taller than a touch target, for a button that stands in the
    /// conversation, where what is asked is to stay small.
    var slim = false
    // A style hears of `.disabled` through the environment alone.
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .themeType(.label)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 16)
            .padding(.vertical, slim ? 0 : 4)
            .foregroundStyle(
                isEnabled
                    ? (primary ? ThemeColor.textOnAccent.color : ThemeColor.textPrimary.color)
                    : ThemeColor.textDisabled.color
            )
            .background(
                !isEnabled
                    ? Color.clear
                    : primary
                        ? (configuration.isPressed ? ThemeColor.buttonPrimaryPressed.color : ThemeColor.buttonPrimary.color)
                        : (configuration.isPressed ? ThemeColor.surfacePressed.color : ThemeColor.surfaceApp.color),
                in: RoundedRectangle(cornerRadius: 6)
            )
            .overlay {
                if !primary || !isEnabled {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder((isEnabled ? ThemeColor.borderStrong : ThemeColor.borderSubtle).color, lineWidth: 1)
                }
            }
    }
}

extension View {
    /// The box of a text field: 48 points high, a raised surface and a
    /// strong hairline, radius 6.
    func fieldBox() -> some View {
        padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(ThemeColor.surfaceRaised.color, in: RoundedRectangle(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(ThemeColor.borderStrong.color, lineWidth: 1) }
    }
}

/// What stands while something is read: the system's indicator in the middle of
/// the room it is given, and no words drawn. `says` is what a screen reader
/// says in their place.
struct Loading: View {
    var says: String

    var body: some View {
        ProgressView()
            .accessibilityLabel(says)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Items left to right, wrapping onto rows. It takes the width it is offered,
/// or, where it `hugs`, no more than its widest row, so that a bubble of them
/// is as narrow as they are.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8
    var hugs = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var height: CGFloat = 0
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if rowWidth > 0, rowWidth + spacing + size.width > width {
                height += rowHeight + rowSpacing
                rowWidth = 0
                rowHeight = 0
            }
            rowWidth += (rowWidth > 0 ? spacing : 0) + size.width
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, rowWidth)
        }
        return CGSize(width: hugs || !width.isFinite ? widest : width, height: height + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            // Half a point of room: a hugging row's width is its items' own
            // sum, which the bounds may round a hair under.
            if x > bounds.minX, x + size.width > bounds.maxX + 0.5 {
                x = bounds.minX
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// A value the person is shown to take away (a code card's, an outside link's
/// address), under its line where it has one: whole in the code face at the
/// question's size, to select, then Copy and Share side by side, one under the
/// other where the text is too large. The value is plain text, never a link.
/// `name` names the parts to a test: `<name>-value`, `<name>-copy` and
/// `<name>-share`.
struct ShownValue: View {
    var line: String?
    var value: String
    var name: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let line {
                Text(line)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(verbatim: value)
                .font(.custom(ThemeType.code.face, size: ThemeType.title.size, relativeTo: ThemeType.title.textStyle))
                .foregroundStyle(ThemeColor.textPrimary.color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                // The system keeps a picture of the screen for its app
                // switcher in a file of the app's, so the value is out of
                // sight while the app is not in front, as a pairing's code
                // is. The buttons stay, and a share sheet with them.
                .opacity(scenePhase == .active ? 1 : 0)
                .accessibilityIdentifier("\(name)-value")
            buttons
        }
    }

    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button("Copy") {
                UIPasteboard.general.string = value
            }
            .buttonStyle(FootplateButtonStyle(primary: false))
            .accessibilityIdentifier("\(name)-copy")
            ShareLink(item: value) {
                Text("Share")
            }
            .buttonStyle(FootplateButtonStyle(primary: false))
            .accessibilityIdentifier("\(name)-share")
        }
    }
}

/// A quiet Copy of words taken whole, with no frame and no ground: a target of
/// 48 points with its glyph in the middle. Under a letter it is smaller: a
/// 14-point glyph in a row 40 high, its target reaching 4 points more over the
/// gap below. For two seconds after a tap the glyph is a tick and it says
/// Copied.
struct CopyIcon: View {
    /// How far the target reaches past the glyph on each side. A caller pulls
    /// the icon over its margin by this, to stand the glyph in line with its
    /// words; `underLetterInset` is the same for the smaller one.
    static let glyphInset: CGFloat = 15
    static let underLetterInset: CGFloat = 16.33

    var text: String
    /// What a screen reader calls it while it has not just copied.
    var label: String
    /// The smaller one that stands under a letter (footplate-ios-j9p8).
    var underLetter = false
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            copied = true
        } label: {
            Image(systemName: copied ? "checkmark" : "square.on.square")
                .font(.system(size: underLetter ? 14 : 17))
                .foregroundStyle((copied ? ThemeColor.textPrimary : ThemeColor.textSecondary).color)
                .frame(width: 48, height: underLetter ? 40 : 48)
                .contentShape(Rectangle().size(width: 48, height: underLetter ? 44 : 48))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(copied ? "Copied" : label)
        .clearsCopied($copied)
    }
}

extension View {
    /// How long a Copy says that it did: two seconds after `copied` turns true
    /// it turns back.
    func clearsCopied(_ copied: Binding<Bool>) -> some View {
        task(id: copied.wrappedValue) {
            guard copied.wrappedValue else { return }
            try? await Task.sleep(for: .seconds(2))
            copied.wrappedValue = false
        }
    }
}

/// A sentence the person is told once, with its dismissal: over the
/// places and the Pair screen.
struct NoticeRow: View {
    let text: String
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(text)
                .themeType(.body)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Dismiss", action: onDismiss)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textAccent.color)
                .frame(minWidth: 48, minHeight: 48)
                .contentShape(Rectangle())
        }
    }
}

/// A line of someone's words: the web addresses in it are links, opened as
/// `proseLinks` has it, underlined and in the accent, so no colour alone
/// says what is a link; the bead ids of `beads` are chips that open the
/// bead whole, in the accent on the sunken surface, in mono, with no
/// underline. A decision's question; every longer prose draws through
/// `MessageText`.
func linkedText(_ line: String, beads: Set<String> = []) -> Text {
    var words = linked(line, beads: beads)
    styleLinks(&words)
    return Text(words)
}

/// Links in prose, the one handler every screen's words are drawn with: a
/// chip opens its bead through `openBead`; a web address of a kept page's
/// shape is `pages`' to look for in the paired yards' pages, and opens in the
/// page view or, where none lists it, in the browser; any other address opens
/// as before, by the system. `closing` is for a screen whose words stand in a
/// sheet of its own state, which `pages` cannot shut: it runs when a kept
/// page's address opens its page, and for no other tap.
@MainActor
func proseLinks(
    openBead: @escaping (String) -> Void,
    pages: PageLinks? = nil,
    closing: @escaping @MainActor () -> Void = {}
) -> OpenURLAction {
    OpenURLAction { url in
        if let id = chippedBead(url) {
            openBead(id)
            return .handled
        }
        return pages?.open(url, closing: closing) == true ? .handled : .systemAction
    }
}

private struct PageLinksKey: EnvironmentKey {
    static var defaultValue: PageLinks? { nil }
}

extension EnvironmentValues {
    /// The paired yards' kept pages that a web address in prose may open,
    /// which the tabs set. A screen drawn with none leaves every address to
    /// the system. Not `openURL` itself: a page's Open in browser and a card's
    /// web view call that, and must reach the browser.
    var pageLinks: PageLinks? {
        get { self[PageLinksKey.self] }
        set { self[PageLinksKey.self] = newValue }
    }
}

/// The links and the chips of `words` drawn as `linkedText` draws them.
func styleLinks(_ words: inout AttributedString) {
    for run in words.runs {
        if let link = run.link, chippedBead(link) != nil {
            words[run.range].swiftUI.foregroundColor = ThemeColor.textAccent.color
            words[run.range].swiftUI.backgroundColor = ThemeColor.surfaceSunken.color
            words[run.range].swiftUI.font = codeFont()
        } else if run.link != nil {
            words[run.range].swiftUI.underlineStyle = .single
            words[run.range].swiftUI.foregroundColor = ThemeColor.textAccent.color
        }
    }
}

/// The face of a chip and of code in a line of words: Plex Mono at the
/// size of `role`, the body's by default, scaled with the system's text
/// size.
func codeFont(in role: ThemeType = .body) -> Font {
    Font.custom(ThemeType.code.face, size: role.size, relativeTo: role.textStyle)
}

/// A label and its value, one row of what was read.
struct FieldRow: View {
    let label: String
    let value: String
    var mono: Bool = false

    var body: some View {
        HStack(alignment: .center) {
            Text(label)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .themeType(mono ? .code : .label)
                .foregroundStyle(ThemeColor.textPrimary.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }
}

/// One note of a bead, on its card and in a decision's details: who
/// wrote it, when where the card says so, its words drawn as a
/// letter's are with their links and chips, selectable with a copy of
/// them as written, then the pictures and files it carries.
struct NoteRow: View {
    var note: CardNote
    /// The yard the note is of, which a film of it is asked of.
    var yard: String
    var beads: Set<String> = []
    var openBead: (String) -> Void = { _ in }
    /// The bead card says when each note was written; a decision's
    /// details say whose alone.
    var showTime: Bool = true
    @Environment(\.pageLinks) private var pageLinks

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(note.author)
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                if showTime, !note.at.isEmpty {
                    Text(note.at)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                }
            }
            MessageText(text: note.text, beads: beads)
                .environment(\.openURL, proseLinks(openBead: openBead, pages: pageLinks))
                .textSelection(.enabled)
                .contextMenu {
                    if let copy = copyableProse(note.text) {
                        Button("Copy note") {
                            UIPasteboard.general.string = copy
                        }
                    }
                }
            if note.carriesFiles {
                NoteFiles(note: note, yard: yard)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What a note carries, under its words on the bead card and in a
/// decision's details: each picture a thumbnail no higher than 240
/// points, as the desktop's, a tap opening it full screen; each film a row
/// with its Play (`FileRow`); each page or file one line by its name, nothing
/// fetched for it. A box stands where
/// a picture is asked for, and the picture's name where the yard held
/// none.
struct NoteFiles: View {
    var note: CardNote
    var yard: String
    @State private var full: ShownImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // By place, not by hash: a note may carry one file twice.
            ForEach(Array(note.images.enumerated()), id: \.offset) { _, image in
                thumbnail(image)
            }
            ForEach(Array(note.films.enumerated()), id: \.offset) { _, film in
                FileRow(file: film, yard: yard)
            }
            ForEach(Array(note.files.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
        }
        .fullScreenCover(item: $full) { image in
            let picture = ViewedPicture(id: image.hash, image: image, author: note.author, at: note.at)
            PictureViewer(pictures: [picture], shown: picture.id) { full = nil }
        }
    }

    private func thumbnail(_ image: ShownImage) -> some View {
        let name = image.name.isEmpty ? "Picture" : image.name
        return Group {
            if let decoded = image.bytes.flatMap({ UIImage(data: $0) }) {
                Image(uiImage: decoded)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .onTapGesture { full = image }
                    .accessibilityLabel(name)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Opens the picture full size")
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(ThemeColor.surfaceSunken.color)
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
                    .overlay {
                        // Asked and answered with nothing (or with bytes
                        // no picture): the file's name. While asked for,
                        // the box alone.
                        if image.missed || image.bytes != nil {
                            Text(name)
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                                .padding(.horizontal, 12)
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("note-picture")
    }
}

extension ShownImage: Identifiable {
    var id: String { hash }
}

extension CardNote {
    /// It carries a picture, a film, a page or a file: `NoteFiles` has
    /// something to draw under its words.
    var carriesFiles: Bool { !images.isEmpty || !films.isEmpty || !files.isEmpty }
}

/// The Save and the Play of a file's row: a bordered button of 32 points in a target of
/// 48, as the preview's Open card is, drawn from tokens and not from opacity,
/// as `FootplateButtonStyle` is, dimmed while another file is fetched.
struct SaveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .themeType(.label)
            .foregroundStyle((isEnabled ? ThemeColor.textAccent : ThemeColor.textDisabled).color)
            .padding(.horizontal, 12)
            .frame(minWidth: 48, minHeight: 32)
            .background(
                isEnabled && configuration.isPressed ? ThemeColor.surfacePressed.color : Color.clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder((isEnabled ? ThemeColor.borderStrong : ThemeColor.borderSubtle).color, lineWidth: 1)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
    }
}
