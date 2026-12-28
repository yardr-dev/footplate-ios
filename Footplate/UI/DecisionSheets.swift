import SwiftUI
import UIKit

// The two sheets a decision's bead opens in, over the card, as the desktop
// draws them under an ask's band (`band_activity`): About, what the work is,
// and Activity, what happened to it. Both are driven by the model's one
// `DecisionSheet` value, so a chip, a button or a swipe down is the model's
// to say, and neither is a row that folds open in the card.
//
// About is its own NavigationStack: the card's own bead is its first page
// (`About <bead> · <title>`, its stage, its description whole, then `about`,
// one row for each bead the ask is about), and a row pushes that bead's page,
// its description and notes, read once. Activity is the card's own bead's
// notes, newest first, as the desktop's feed is, each with the time it was
// written. Both open at the medium height and pull up to the large.

/// The About sheet, opened at `start`: the card's own bead, or one the ask is
/// about, whose page is already pushed on the card's own.
struct AboutSheet: View {
    @Bindable var model: DecisionModel
    /// The yard the card is of.
    var yard: String
    var start: String
    /// The pages pushed on the card's own: the ids of the beads the ask is
    /// about. View state alone; the model knows which bead the sheet opened at.
    @State private var path: [String]

    init(model: DecisionModel, yard: String, start: String) {
        self.model = model
        self.yard = yard
        self.start = start
        let own = model.state.details.first?.id
        _path = State(initialValue: start == own ? [] : [start])
    }

    var body: some View {
        NavigationStack(path: $path) {
            AboutPage(model: model, yard: yard, id: model.state.details.first?.id ?? start, open: open)
                .navigationDestination(for: String.self) { id in
                    AboutPage(model: model, yard: yard, id: id, open: open)
                }
        }
        .presentationDetents([.medium, .large])
    }

    /// A chip in a page's words: the card's own bead takes the sheet back to
    /// its first page, one the ask is about opens its page on it, and any
    /// other bead (the card names none) opens nothing.
    private func open(_ id: String) {
        let state = model.state
        if id == state.details.first?.id {
            path = []
        } else if state.knownBeads.contains(id), path.last != id {
            path.append(id)
        }
    }
}

/// One page of the About sheet: a bead's head, stage and description. The
/// card's own bead's page ends in the beads the ask is about; an about-bead's
/// ends in its notes, which its page reads when it opens.
private struct AboutPage: View {
    @Bindable var model: DecisionModel
    var yard: String
    var id: String
    var open: (String) -> Void
    @Environment(\.pageLinks) private var pageLinks

    var body: some View {
        let state = model.state
        if let detail = state.details.first(where: { $0.id == id }) {
            let own = state.details.first?.id == id
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(detail.head)
                        .themeType(.title)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                        .textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                    if !detail.stage.isEmpty {
                        Text(detail.stage)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                    description(detail, beads: state.knownBeads)
                    if own {
                        aboutRows(Array(state.details.dropFirst()))
                    } else {
                        notes(detail, beads: state.knownBeads)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .foregroundStyle(ThemeColor.textPrimary.color)
            .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { model.closeSheet() }
                        .accessibilityIdentifier("sheet-done")
                }
            }
            // The page reads its bead as it opens, unattached to the page's
            // own lifetime: a read the page leaves behind is kept for its
            // return.
            .onAppear {
                if !own { Task { await model.readAbout(id) } }
            }
        }
    }

    /// The bead's description whole, drawn as a letter's words are with their
    /// web addresses and bead ids as links, selectable with a copy of it as
    /// written; or while it is read, or why it was not.
    @ViewBuilder
    private func description(_ detail: AboutDetail, beads: Set<String>) -> some View {
        if let error = detail.error {
            Text(error)
                .themeType(.body)
                .foregroundStyle(ThemeColor.textError.color)
        } else if let body = detail.body {
            if detail.hasBody {
                MessageText(text: body, beads: beads)
                    .environment(\.openURL, proseLinks(openBead: open, pages: pageLinks))
                    .textSelection(.enabled)
                    .contextMenu {
                        if let copy = copyableProse(body) {
                            Button("Copy description") {
                                UIPasteboard.general.string = copy
                            }
                        }
                    }
            } else {
                Text("No description.")
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
        } else {
            ProgressView()
                .padding(.vertical, 4)
        }
    }

    /// `about`, then one row for each bead the ask is about: `id · title ·
    /// stage`, a tap pushing that bead's page.
    @ViewBuilder
    private func aboutRows(_ beads: [AboutDetail]) -> some View {
        if !beads.isEmpty {
            Text("about")
                .themeType(.section)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)
            ForEach(Array(beads.enumerated()), id: \.offset) { _, bead in
                Button {
                    open(bead.id)
                } label: {
                    HStack(spacing: 8) {
                        Text(bead.line)
                            .themeType(.label)
                            .foregroundStyle(ThemeColor.textPrimary.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the bead's description and notes")
                .accessibilityIdentifier("about/\(bead.id)")
            }
        }
    }

    /// An about-bead's notes, newest first as Activity stands them, once they
    /// are read with its description.
    @ViewBuilder
    private func notes(_ detail: AboutDetail, beads: Set<String>) -> some View {
        if detail.error == nil, detail.body != nil, !detail.notes.isEmpty {
            Text("Notes")
                .themeType(.section)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)
            ForEach(Array(detail.notes.enumerated()), id: \.offset) { _, note in
                NoteRow(note: note, yard: yard, beads: beads, openBead: open, showTime: true)
                    .padding(.top, 8)
            }
        }
    }
}

/// The Activity sheet: the card's own bead's notes, newest first, all of
/// them, each by its author and the time it was written, with its words and
/// the pictures and files it carries.
struct ActivitySheet: View {
    @Bindable var model: DecisionModel
    /// The yard the card is of.
    var yard: String

    var body: some View {
        let state = model.state
        let notes = state.activity
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Activity · \(notes.count)")
                        .themeType(.title)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                        // A chip in a note opens About at that bead, in place
                        // of this sheet.
                        NoteRow(note: note, yard: yard, beads: state.knownBeads, openBead: { model.show(.about($0)) }, showTime: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .foregroundStyle(ThemeColor.textPrimary.color)
            .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { model.closeSheet() }
                        .accessibilityIdentifier("sheet-done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
