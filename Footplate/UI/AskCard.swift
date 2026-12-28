import SwiftUI
import UIKit

// The ask card views of Decide (`DecisionScreen`): context files, options
// (rows, several-pick boxes, picture tiles, text files, recommended/default
// marks and follow-ons), the context's lines, a code card's value, what a run
// card proposes with its files and follow-ons, the command of an answer the edge
// does not carry, the words and type-back field and the taken-by-default block.
// They read the `DecisionState` that `buildDecisionState` builds.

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

/// The ask's context: its lines in place, always, each drawn as a letter's
/// words are, and selectable. The hold is the system's alone, with no menu of
/// the app's, which would take it from the selection's handles. Its links go
/// where the screen's `openURL` takes them.
struct AskContextView: View {
    var lines: [String]
    var beads: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                MessageText(text: line, beads: beads)
                    .textSelection(.enabled)
            }
        }
    }
}

/// What an approval runs, each line whole: the command and its help line, a
/// row for each file it carries, then the follow-ons of a run card.
struct AskProposalView: View {
    var state: DecisionState
    var openText: (Int) -> Void

    var body: some View {
        // The person approves these lines whole, so an invisible character in
        // one (an override, an isolate, a zero-width space) shows as its mark.
        ForEach(Array(state.proposes.enumerated()), id: \.offset) { _, line in
            markedText(markedSpans(of: line), base: .textPrimary)
                .themeType(.code)
        }
        ForEach(Array(state.files.enumerated()), id: \.offset) { index, name in
            textRow(index, name: name)
        }
        // What runs after the command once it is approved, each whole: the
        // person approves them with it, and the yard holds the approval to
        // how many were drawn here.
        let below = state.followsBelowCommand
        if !below.isEmpty {
            Text("then, on approval:")
                .themeType(.label)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            AskFollowRows(rows: below)
                .padding(.bottom, 8)
        }
    }

    /// A row of a run card that opens a file, by its place among the
    /// ask's: its name, and the chevron every row that opens something has.
    private func textRow(_ index: Int, name: String) -> some View {
        Button {
            openText(index)
        } label: {
            HStack(spacing: 8) {
                markedText(markedSpans(of: name), base: .textPrimary)
                    .themeType(.code)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the whole text")
        .accessibilityIdentifier("text/\(index)")
    }
}

/// The value a code card shows, under its context: the desktop's line, then
/// the value with Copy and Share (`ShownValue`). While the yard is asked, the
/// indicator, and where it gave no value, one quiet line with no buttons.
struct AskCodeView: View {
    var shown: ShownCode

    var body: some View {
        switch shown {
        case .asking:
            Loading(says: "Asking the yard.")
        case .line(let line):
            quiet(line)
        case .value(let code):
            ShownValue(line: "Only you are shown this. Copy it now.", value: code.value, name: "code")
        }
    }

    private func quiet(_ line: String) -> some View {
        Text(line)
            .themeType(.body)
            .foregroundStyle(ThemeColor.textSecondary.color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The command that answers a card on the yard's machine, with Copy, under why
/// the phone does not: a secret, or an answer the yard refused.
struct AskElsewhereView: View {
    var command: String
    var state: DecisionState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if state.secretElsewhere {
                Text("This is answered on the yard's machine: a secret never crosses the edge")
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .padding(.top, 8)
            } else if let refusal = state.refusal {
                Text("\(state.secret ? "Not given" : "Not approved"): \(refusal)")
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textError.color)
                    .padding(.top, 8)
            }
            HStack(alignment: .center, spacing: 12) {
                Text(command)
                    .themeType(.code)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Copy") {
                    UIPasteboard.general.string = command
                }
                .buttonStyle(FootplateButtonStyle(primary: false))
                .frame(width: 96)
            }
        }
    }
}

/// A card's field: the words that go with an answer, or the ask's number typed
/// back.
struct AskField: View {
    var label: String
    @Binding var text: String
    var mono: Bool = false

    var body: some View {
        TextField(label, text: $text, axis: .vertical)
            .lineLimit(1...5)
            .themeType(mono ? .code : .body)
            .fieldBox()
    }
}

/// The ask's own files over its question (films, then pictures) or under its
/// context (texts as plain letters, anything else a file row that opens/saves
/// it). A picture alone has the card's width; two or more stand in one row that
/// scrolls sideways, so that they push the answer down by one picture at most.
struct AskContextFilesView: View {
    var files: [AskFile]
    /// The yard that holds the files.
    var yard: String
    var saving: Bool
    var openPicture: (String) -> Void
    var saveFile: (String) -> Void

    var body: some View {
        let pictures = files.filter { $0.kind == .picture }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(files.filter { $0.kind != .picture }.enumerated()), id: \.offset) { _, file in
                view(file)
            }
            if pictures.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(pictures.enumerated()), id: \.offset) { _, file in
                            view(file, rowWidth: 240)
                        }
                    }
                    // As high as its highest, which the others fill.
                    .fixedSize(horizontal: false, vertical: true)
                }
                .scrollIndicators(.hidden)
                // The next picture runs on to the screen's edge, past the
                // card's own margin.
                .scrollClipDisabled()
            } else if let picture = pictures.first {
                view(picture)
            }
        }
        .padding(.top, 4)
    }

    private func view(_ file: AskFile, rowWidth: CGFloat? = nil) -> some View {
        AskFileView(
            file: file,
            yard: yard,
            saving: saving,
            rowWidth: rowWidth,
            openPicture: openPicture,
            saveFile: saveFile
        )
    }
}

/// The options list of an ask card: radio circles or several-pick boxes,
/// 2-column picture tiles, text previews, recommended/default marks, why line
/// and per-option follow-ons. An answered card draws the marks too, on for
/// what stands, with nothing to press.
struct AskOptionsView: View {
    var state: DecisionState
    /// The yard the card is of.
    var yard: String
    var enabled: Bool
    var saving: Bool
    var choose: (Int64) -> Void
    var openPicture: (String) -> Void
    var saveFile: (String) -> Void

    /// Each row and tile draws its circle or box: while it can be pressed,
    /// and on an answered card, for what stands. The indents follow.
    private var marked: Bool { enabled || !state.standing.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !state.options.isEmpty {
                Spacer().frame(height: 4)
            }
            if state.several, !state.options.isEmpty, state.done == nil {
                Text("Pick one or more")
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier("decision-several-hint")
            }
            if state.optionsLayout == .tiles {
                let hasYouDecide = state.options.last?.label == youDecide
                let tileOptions = hasYouDecide ? Array(state.options.dropLast()) : state.options
                let trailingYouDecide = hasYouDecide ? state.options.last : nil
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
                ForEach(Array(state.options.enumerated()), id: \.offset) { _, option in
                    optionRow(option)
                }
            }
            // A recommendation none of the options holds stands past them, as
            // nothing else names it.
            if let line = state.recommendedLine {
                Text(line)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .padding(.leading, marked ? 60 : 0)
                    .padding(.top, 4)
                    .accessibilityIdentifier("decision-recommended")
            }
        }
    }

    /// One option row: radio/checkbox, label, consequence, why, recommended and
    /// default marks, with the option's file under its label where it carries
    /// one and its follow-ons below.
    @ViewBuilder
    private func optionRow(_ option: Choice) -> some View {
        let selected = state.isOn(option.number)
        let icon = state.several
            ? (selected ? "checkmark.square.fill" : "square")
            : (selected ? "largecircle.fill.circle" : "circle")
        let header = Button {
            choose(option.number)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                if marked {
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
        .accessibilityAddTraits(state.standing.contains(option.number) ? .isSelected : [])

        if let file = option.file {
            VStack(alignment: .leading, spacing: 6) {
                header
                AskFileView(
                    file: file,
                    yard: yard,
                    saving: saving,
                    openPicture: openPicture,
                    saveFile: saveFile
                )
                .padding(.leading, marked ? 60 : 0)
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
                .padding(.leading, marked ? 60 : 0)
                .padding(.top, 4)
                .padding(.bottom, 8)
        }
    }

    /// One option tile in the 2-column picture-tile grid: radio/checkbox and
    /// label at the top, its picture beneath. Tapping the picture opens it
    /// full screen without changing the choice; tapping elsewhere on the tile
    /// chooses or ticks it.
    private func optionTile(_ option: Choice) -> some View {
        let selected = state.isOn(option.number)
        let icon = state.several
            ? (selected ? "checkmark.square.fill" : "square")
            : (selected ? "largecircle.fill.circle" : "circle")
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                choose(option.number)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    if marked {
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
            .accessibilityAddTraits(state.standing.contains(option.number) ? .isSelected : [])
            Spacer(minLength: 0)
            if let file = option.file {
                AskFileView(
                    file: file,
                    yard: yard,
                    saving: saving,
                    inTile: true,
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
        .background(ThemeColor.surfaceRaised.color, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder((selected && marked ? ThemeColor.accent : ThemeColor.borderSubtle).color, lineWidth: 1)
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
/// thumbnail (tapping opens it full screen), a film in its box (`FileRow`),
/// plain UTF-8 text (with "open the whole" where cut at 64 KiB), or a file row
/// with Save (and no action for a bad hash).
struct AskFileView: View {
    var file: AskFile
    /// The yard that holds the file.
    var yard: String
    var saving: Bool
    var inTile: Bool = false
    /// The width of a picture that stands in a row with others; nil for one
    /// that has the width it is given.
    var rowWidth: CGFloat? = nil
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
                    let picture = Image(uiImage: decoded)
                        .resizable()
                        .scaledToFit()
                    let edge = RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1)
                    if let rowWidth {
                        // As high as the picture is at the row's width, and no
                        // higher than one alone, or as the row is: the ground
                        // is what the picture, fitted whole, leaves.
                        picture
                            .frame(width: rowWidth, height: min(rowWidth * decoded.size.height / decoded.size.width, 240))
                            .frame(maxHeight: .infinity)
                            .background(ThemeColor.surfaceSunken.color)
                            .clipShape(RoundedRectangle(cornerRadius: radius))
                            .overlay { edge }
                    } else {
                        picture
                            .clipShape(RoundedRectangle(cornerRadius: radius))
                            .overlay { edge }
                            .frame(maxWidth: .infinity, maxHeight: inTile ? 180 : 240, alignment: inTile ? .bottom : .leading)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityHint("Opens the picture full size")
                .accessibilityIdentifier("ask-picture-\(image.hash)")
            } else {
                RoundedRectangle(cornerRadius: inTile ? 6 : 8)
                    .fill(ThemeColor.surfaceSunken.color)
                    .frame(maxWidth: rowWidth ?? .infinity)
                    .frame(width: rowWidth, height: inTile ? 120 : 160)
                    .overlay {
                        if image.missed || image.bytes != nil {
                            Text(name)
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                                .padding(.horizontal, 12)
                        }
                    }
            }
        case .film:
            if let shown = file.shown {
                FileRow(file: shown, yard: yard, saving: saving, boxed: true) { saveFile(file.ref.hash) }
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
            .background(ThemeColor.surfaceRaised.color, in: RoundedRectangle(cornerRadius: 6))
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
/// Change, which opens the options with the standing pick chosen, or on a
/// closed bead the sentence that says the default stands.
struct AskTakenView<ChangeControls: View>: View {
    var state: DecisionState
    /// The yard the card is of.
    var yard: String
    var taken: TakenDefault
    var canChoose: Bool
    var saving: Bool
    var toggleChange: () -> Void
    var choose: (Int64) -> Void
    var openPicture: (String) -> Void
    var saveFile: (String) -> Void
    @ViewBuilder var changeControls: () -> ChangeControls

    var body: some View {
        Text(taken.line)
            .themeType(.label)
            .foregroundStyle(ThemeColor.textPrimary.color)
            .padding(.top, 8)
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
                    yard: yard,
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
