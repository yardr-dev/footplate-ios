import SwiftUI
import UIKit

// Shared ask card views used by both Decide (`DecisionScreen`) and inline ask
// cards in conversations (`ConversationScreen`): context files, options (rows,
// several-pick boxes, picture tiles, text files, recommended/default marks and
// follow-ons), the taken-by-default block, and the inline card container.
// Both screens read the same `DecisionState` built by `buildDecisionState`.

/// The Pick button's label: `Answer` on a words-only ask, `Pick 1, 3` on an
/// ask that takes several with boxes ticked, and `Pick` otherwise.
func askPickTitle(_ state: DecisionState, wordsOnly: Bool = false) -> String {
    if wordsOnly { return "Answer" }
    if state.several, !state.ticked.isEmpty {
        return "Pick \(state.ticked.sorted().map(String.init).joined(separator: ", "))"
    }
    return "Pick"
}

/// Whether any file attached to `state` (context or options) is being fetched.
func askIsSaving(_ state: DecisionState) -> Bool {
    state.contextFiles.contains { $0.shown?.state == .fetching }
        || state.options.contains { $0.file?.shown?.state == .fetching }
}

/// Context files above the options: pictures drawn, texts shown as plain
/// letters, anything else a file row that opens/saves it.
struct AskContextFilesView: View {
    var files: [AskFile]
    var saving: Bool
    var nestedSurface: ThemeColor = .surfaceRaised
    var openPicture: (String) -> Void
    var saveFile: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(files.enumerated()), id: \.offset) { _, file in
                AskFileView(
                    file: file,
                    saving: saving,
                    nestedSurface: nestedSurface,
                    openPicture: openPicture,
                    saveFile: saveFile
                )
            }
        }
        .padding(.top, 4)
    }
}

/// The options list of an ask card: radio circles or several-pick boxes,
/// 2-column picture tiles, text previews, recommended/default marks, why line,
/// per-option follow-ons, and (when `optionLimit` folds a long inline card)
/// an Open control into Decide.
struct AskOptionsView: View {
    var state: DecisionState
    var enabled: Bool
    var saving: Bool
    /// When set and smaller than `state.options.count`, shows only that many
    /// options and offers `openInDecide` below them.
    var optionLimit: Int? = nil
    /// Key prefix for inline card accessibility identifiers; nil in Decide.
    var inlineBead: String? = nil
    var nestedSurface: ThemeColor = .surfaceRaised
    var choose: (Int64) -> Void
    var openPicture: (String) -> Void
    var saveFile: (String) -> Void
    var openInDecide: (() -> Void)? = nil

    private var visibleOptions: [Choice] {
        guard let limit = optionLimit, state.options.count > limit else { return state.options }
        return Array(state.options.prefix(limit))
    }

    private var foldedCount: Int {
        max(0, state.options.count - visibleOptions.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !visibleOptions.isEmpty {
                Spacer().frame(height: 4)
            }
            if state.several, !visibleOptions.isEmpty, state.done == nil {
                Text("Pick one or more")
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier("decision-several-hint")
            }
            if state.optionsLayout == .tiles {
                let hasYouDecide = visibleOptions.last?.label == youDecide
                let tileOptions = hasYouDecide ? Array(visibleOptions.dropLast()) : visibleOptions
                let trailingYouDecide = hasYouDecide ? visibleOptions.last : nil
                let columns = [
                    GridItem(.flexible(), spacing: 8, alignment: .top),
                    GridItem(.flexible(), spacing: 8, alignment: .top),
                ]
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(tileOptions, id: \.number) { option in
                        optionTile(option)
                    }
                }
                .padding(.vertical, 4)
                ForEach(tileOptions, id: \.number) { option in
                    let under = state.follows(under: option.number)
                    if !under.isEmpty {
                        AskFollowRows(rows: under)
                            .padding(.top, 4)
                            .padding(.bottom, 8)
                    }
                }
                if let trailingYouDecide {
                    optionRow(trailingYouDecide)
                }
            } else {
                ForEach(Array(visibleOptions.enumerated()), id: \.offset) { _, option in
                    optionRow(option)
                }
            }
            // A recommendation none of the options holds stands past them, as
            // nothing else names it.
            if let line = state.recommendedLine {
                Text(line)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .padding(.leading, enabled ? 60 : 0)
                    .padding(.top, 4)
                    .accessibilityIdentifier("decision-recommended")
            }
            if foldedCount > 0, let openInDecide {
                HStack(spacing: 12) {
                    Text("\(foldedCount) more in Decide")
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Open") {
                        openInDecide()
                    }
                    .buttonStyle(SaveButtonStyle())
                    .accessibilityLabel("Open card for ask \(state.ask)")
                    .accessibilityIdentifier(
                        inlineBead.map { "inline-ask-open-\($0)-\(state.ask)" } ?? "inline-ask-open-\(state.ask)"
                    )
                }
                .padding(.top, 4)
            }
        }
    }

    /// One option row: radio/checkbox, label, consequence, why, recommended and
    /// default marks, with the option's file under its label where it carries
    /// one and its follow-ons below.
    @ViewBuilder
    private func optionRow(_ option: Choice) -> some View {
        let selected = state.several ? state.ticked.contains(option.number) : state.chosen == option.number
        let icon = state.several
            ? (selected ? "checkmark.square.fill" : "square")
            : (selected ? "largecircle.fill.circle" : "circle")
        let header = Button {
            choose(option.number)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                if enabled {
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundStyle(ThemeColor.textAccent.color)
                        .frame(width: 48, height: 48)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label)
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                    if !option.consequence.isEmpty {
                        Text(option.consequence)
                            .themeType(.body)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                    // The recommended option's reason, inside its own row.
                    if !option.why.isEmpty {
                        whyLine(option.why)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // `recommended` calls in the accent; `default`, which
                // calls no one, is quiet beside it.
                if option.recommended || option.defaulted {
                    VStack(alignment: .trailing, spacing: 2) {
                        if option.recommended {
                            Text("recommended")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textAccent.color)
                        }
                        if option.defaulted {
                            Text("default")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                    }
                    .padding(.leading, 12)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)

        if let file = option.file {
            VStack(alignment: .leading, spacing: 6) {
                header
                AskFileView(
                    file: file,
                    saving: saving,
                    nestedSurface: nestedSurface,
                    openPicture: openPicture,
                    saveFile: saveFile
                )
                .padding(.leading, enabled ? 60 : 0)
                .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background {
                selectionBackground(for: option)
            }
        } else {
            header
        }
        // What this option's pick runs after it stands under it, as a
        // run card's follow-ons are drawn, in line with its words.
        let under = state.follows(under: option.number)
        if !under.isEmpty {
            AskFollowRows(rows: under)
                .padding(.leading, enabled ? 60 : 0)
                .padding(.top, 4)
                .padding(.bottom, 8)
        }
    }

    /// One option tile in the 2-column picture-tile grid: radio/checkbox and
    /// label at the top, its picture beneath. Tapping the picture opens it
    /// full screen without changing the choice; tapping elsewhere on the tile
    /// chooses or ticks it.
    private func optionTile(_ option: Choice) -> some View {
        let selected = state.several ? state.ticked.contains(option.number) : state.chosen == option.number
        let icon = state.several
            ? (selected ? "checkmark.square.fill" : "square")
            : (selected ? "largecircle.fill.circle" : "circle")
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                choose(option.number)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    if enabled {
                        Image(systemName: icon)
                            .font(.system(size: 20))
                            .foregroundStyle(ThemeColor.textAccent.color)
                            .frame(width: 24, height: 24)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(option.label)
                            .themeType(.label)
                            .foregroundStyle(ThemeColor.textPrimary.color)
                        if !option.consequence.isEmpty {
                            Text(option.consequence)
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        if option.recommended {
                            Text("recommended")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textAccent.color)
                        }
                        if option.defaulted {
                            Text("default")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        if !option.why.isEmpty {
                            whyLine(option.why)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 48, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            Spacer(minLength: 0)
            if let file = option.file {
                AskFileView(
                    file: file,
                    saving: saving,
                    inTile: true,
                    nestedSurface: nestedSurface,
                    openPicture: openPicture,
                    saveFile: saveFile
                )
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            selectionBackground(for: option)
        }
        .background(nestedSurface.color, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder((selected && enabled ? ThemeColor.accent : ThemeColor.borderSubtle).color, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }

    /// A selection target behind an option's content. The labels and empty
    /// space choose the option, while the picture and Save buttons above it
    /// keep their own actions without also choosing or toggling the option.
    private func selectionBackground(for option: Choice) -> some View {
        Button {
            choose(option.number)
        } label: {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityHidden(true)
    }

    /// `why` in the accent, two spaces, then the reason: the desktop's
    /// `why_text`, at the meta size.
    private func whyLine(_ why: String) -> some View {
        (Text("why").foregroundStyle(ThemeColor.textAccent.color)
            + Text("  \(why)").foregroundStyle(ThemeColor.textPrimary.color))
            .themeType(.meta)
            // Apart from the option under it: the row has no gap of its own.
            .padding(.top, 2)
            .padding(.bottom, 6)
            .accessibilityIdentifier("decision-why")
    }
}

/// One file attached to an ask's context or to an option: a picture
/// thumbnail (tapping opens it full screen), plain UTF-8 text (with "open
/// the whole" where cut at 64 KiB), or a file row with Save (and no action
/// for a bad hash).
struct AskFileView: View {
    var file: AskFile
    var saving: Bool
    var inTile: Bool = false
    var nestedSurface: ThemeColor = .surfaceRaised
    var openPicture: (String) -> Void
    var saveFile: (String) -> Void

    var body: some View {
        switch file.kind {
        case .picture:
            let image = file.picture ?? ShownImage(hash: file.ref.hash, name: file.ref.name)
            let name = image.name.isEmpty ? "Picture" : image.name
            if let decoded = image.bytes.flatMap({ UIImage(data: $0) }) {
                Button {
                    openPicture(image.hash)
                } label: {
                    let radius: CGFloat = inTile ? 6 : 8
                    Image(uiImage: decoded)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: radius))
                        .overlay {
                            RoundedRectangle(cornerRadius: radius)
                                .strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1)
                        }
                        .frame(maxWidth: .infinity, maxHeight: inTile ? 180 : 240, alignment: inTile ? .bottom : .leading)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityHint("Opens the picture full size")
                .accessibilityIdentifier("ask-picture-\(image.hash)")
            } else {
                RoundedRectangle(cornerRadius: inTile ? 6 : 8)
                    .fill(ThemeColor.surfaceSunken.color)
                    .frame(maxWidth: .infinity)
                    .frame(height: inTile ? 120 : 160)
                    .overlay {
                        if image.missed || image.bytes != nil {
                            Text(name)
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                                .padding(.horizontal, 12)
                        }
                    }
            }
        case .text:
            VStack(alignment: .leading, spacing: 6) {
                if !file.ref.name.isEmpty {
                    markedText(markedSpans(of: file.ref.name), base: .textSecondary)
                        .themeType(.meta)
                }
                Text(file.text)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                if file.cut {
                    if file.shown?.state == .fetching {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Fetching…")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        .frame(minHeight: 48)
                    } else if file.openable {
                        Button("open the whole") {
                            saveFile(file.ref.hash)
                        }
                        .buttonStyle(.plain)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textAccent.color)
                        .frame(minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                        .disabled(saving)
                        .accessibilityIdentifier("ask-open-whole-\(file.ref.hash)")
                    }
                    if case .failed(let why) = file.shown?.state {
                        Text(why)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textError.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(nestedSurface.color, in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1)
            }
        case .link:
            if let shown = file.shown {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        markedText(markedSpans(of: shown.words), base: .textPrimary)
                            .themeType(.meta)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("ask-file-\(shown.hash)")
                        if shown.state == .fetching {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Fetching…")
                                    .themeType(.meta)
                                    .foregroundStyle(ThemeColor.textSecondary.color)
                            }
                            .frame(minHeight: 48)
                        } else if file.openable {
                            Button("Save") { saveFile(file.ref.hash) }
                                .buttonStyle(SaveButtonStyle())
                                .disabled(saving)
                                .accessibilityLabel("Save \(shown.name.isEmpty ? "file" : shown.name)")
                                .accessibilityIdentifier("ask-file-save-\(shown.hash)")
                        }
                    }
                    if case .failed(let why) = shown.state {
                        Text(why)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textError.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("ask-file-error-\(shown.hash)")
                    }
                }
            }
        }
    }
}

/// A card the yard took by default: its line in place of the answer, and
/// (where `allowChange` is set, on Decide) Change, which opens the options
/// with the standing pick chosen, or on a closed bead the sentence that says
/// the default stands. Inline cards pass `allowChange: false` and show the
/// state alone with no live pick.
struct AskTakenView<ChangeControls: View>: View {
    var state: DecisionState
    var taken: TakenDefault
    var canChoose: Bool
    var saving: Bool
    var allowChange: Bool = true
    var toggleChange: () -> Void = {}
    var choose: (Int64) -> Void = { _ in }
    var openPicture: (String) -> Void = { _ in }
    var saveFile: (String) -> Void = { _ in }
    @ViewBuilder var changeControls: () -> ChangeControls

    var body: some View {
        Text(taken.line)
            .themeType(.label)
            .foregroundStyle(ThemeColor.textPrimary.color)
            .padding(.top, allowChange ? 8 : 2)
        if allowChange {
            if taken.changeable {
                Button {
                    toggleChange()
                } label: {
                    HStack(spacing: 8) {
                        Text("Change")
                        Image(systemName: taken.changing ? "chevron.up" : "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
                .buttonStyle(FootplateButtonStyle(primary: false))
                .disabled(state.sending || state.unlocking != nil)
                .accessibilityValue(taken.changing ? "Open" : "Shut")
                .accessibilityIdentifier("decision-change")
                if taken.changing {
                    AskOptionsView(
                        state: state,
                        enabled: canChoose,
                        saving: saving,
                        choose: choose,
                        openPicture: openPicture,
                        saveFile: saveFile
                    )
                    changeControls()
                }
            } else {
                Text(defaultStands)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
        }
    }
}

/// Follow-on commands, each numbered, with "When option N is picked:"
/// where it names an option, the command whole in code type, what it does
/// and what it weighs. The yard's bytes: an invisible character in any
/// line shows as its mark, as in the command of the run card above them.
struct AskFollowRows: View {
    var rows: [FollowRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows, id: \.number) { row in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(row.number).")
                        .themeType(.code)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                    VStack(alignment: .leading, spacing: 4) {
                        if row.option > 0 {
                            Text("When option \(row.option) is picked:")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        markedText(markedSpans(of: row.command), base: .textPrimary)
                            .themeType(.code)
                        ForEach(Array(row.does.enumerated()), id: \.offset) { _, line in
                            markedText(markedSpans(of: line), base: .textSecondary)
                                .themeType(.body)
                        }
                        ForEach(Array(row.weighty.enumerated()), id: \.offset) { _, line in
                            markedText(markedSpans(of: line), base: .textPrimary)
                                .themeType(.label)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // One command, read as one: its number, the command, what it
                // does and what it weighs.
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("follow/\(row.number)")
            }
        }
    }
}

/// An ask drawn inline under a letter in a conversation, reusing Decide's
/// `DecisionState` and shared option/file/default/taken views. An open plain
/// option ask answers here with Pick (folding past `inlineOptionFold` behind
/// Open into Decide); an ask open no more shows its state with no live pick.
struct InlineAskCard: View {
    var bead: String
    var state: DecisionState
    var saving: Bool
    /// True inside the person's own raised letter bubble so the card's ground
    /// stays distinct from its bubble.
    var inBubble: Bool = false
    var choose: (Int64) -> Void
    var pick: () -> Void
    var openPicture: (String) -> Void
    var saveFile: (String) -> Void
    var openInDecide: () -> Void
    @Environment(\.pageLinks) private var pageLinks

    private var cardSurface: ThemeColor {
        inBubble ? .surfaceApp : .surfaceRaised
    }

    private var nestedSurface: ThemeColor {
        inBubble ? .surfaceRaised : .surfaceApp
    }

    var body: some View {
        let decided = state.taken != nil || state.done != nil
        VStack(alignment: .leading, spacing: 8) {
            if !state.askLine.isEmpty {
                Text(state.askLine)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .accessibilityIdentifier("inline-ask-line-\(bead)-\(state.ask)")
            }
            if !state.question.isEmpty {
                linkedText(state.question)
                    .themeType(.section)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    // The question names no chip, so only an address is a link.
                    .environment(\.openURL, proseLinks(openBead: { _ in }, pages: pageLinks))
            }
            if let taken = state.taken {
                AskTakenView(
                    state: state,
                    taken: taken,
                    canChoose: false,
                    saving: false,
                    allowChange: false
                ) {
                    EmptyView()
                }
            } else if let done = state.done {
                Text(done)
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .padding(.top, 2)
                    .accessibilityIdentifier("inline-ask-done-\(bead)-\(state.ask)")
            } else {
                if !state.contextFiles.isEmpty {
                    AskContextFilesView(
                        files: state.contextFiles,
                        saving: saving,
                        nestedSurface: nestedSurface,
                        openPicture: openPicture,
                        saveFile: saveFile
                    )
                }
                AskOptionsView(
                    state: state,
                    enabled: !state.sending,
                    saving: saving,
                    optionLimit: inlineOptionFold,
                    inlineBead: bead,
                    nestedSurface: nestedSurface,
                    choose: choose,
                    openPicture: openPicture,
                    saveFile: saveFile,
                    openInDecide: openInDecide
                )
                if let line = state.defaultLine {
                    Text(line)
                        .themeType(.body)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .accessibilityIdentifier("inline-ask-default-\(bead)-\(state.ask)")
                }
                if let error = state.error {
                    Text(error)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textError.color)
                }
                let ready = state.several ? !state.ticked.isEmpty : state.chosen != 0
                Button(askPickTitle(state)) {
                    pick()
                }
                .buttonStyle(FootplateButtonStyle(primary: true))
                .disabled(!ready || state.sending)
                .accessibilityIdentifier("inline-ask-pick-\(bead)-\(state.ask)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardSurface.color, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(decided ? "inline-ask-decided-\(bead)-\(state.ask)" : "inline-ask-\(bead)-\(state.ask)")
    }
}
