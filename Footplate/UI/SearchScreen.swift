import SwiftUI

// The search of the selected yard, a sheet over the tabs (`Nav.searchShown`)
// that the magnifier in the header of Decide, Lines and Pages opens (after
// Android's `SearchScreen.kt`): the system's search field, open as the sheet
// is, with its own Cancel, which shuts the sheet; the quiet line of a yard away
// or one that cannot search; and under them one list that scrolls: the beads,
// depots, lines and crew found, what is said of them, and last the row that
// looks further. A found bead opens in the chip's sheet over the results
// (`BeadSheet`).
struct SearchScreen: View {
    @State private var model: SearchModel
    private let line: LineModel
    private let onCancel: () -> Void
    @State private var presented = true
    @FocusState private var focused: Bool

    init(model: SearchModel, line: LineModel, onCancel: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.line = line
        self.onCancel = onCancel
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            VStack(spacing: 0) {
                if let quiet = model.quietLine {
                    said(quiet)
                        .accessibilityIdentifier("search-quiet")
                }
                results
            }
            .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $model.query, isPresented: $presented,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search beads, depots, lines and crew"
            )
            .searchFocused($focused)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit(of: .search) { model.search() }
            // The sheet's Cancel is the field's own, which the system draws
            // beside it: ending the search shuts the sheet. A second button of
            // the sheet's would stand beside it and do another thing.
            .onChange(of: presented) { _, searching in
                if !searching { onCancel() }
            }
        }
        .sheet(item: $model.sheetShown) { route in
            BeadSheet(
                line: line, route: route,
                openOnLine: { model.openOnLine($0) },
                openAsk: { model.openAsk(bead: $0, ask: $1) },
                openPage: { model.openPage($0) }
            )
        }
        .onAppear {
            model.shown()
            focused = true
        }
        .onDisappear { model.hidden() }
    }

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id(Self.top)
                    if let found = model.found {
                        rows(found)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("search-results")
            // New words start at the top of their results.
            .onChange(of: model.query) { proxy.scrollTo(Self.top, anchor: .top) }
        }
    }

    private static let top = "search-top"

    /// The groups under their heads, one that found nothing left out, then what
    /// is said of the answer and the row that looks further.
    @ViewBuilder
    private func rows(_ found: Found) -> some View {
        if !found.beads.isEmpty {
            head("Beads")
            ForEach(found.beads, id: \.id) { bead in
                beadRow(bead)
            }
        }
        if !found.depots.isEmpty {
            head("Depots")
            ForEach(found.depots, id: \.name) { depot in
                row { model.openDepot(depot.name) } label: { name(depot.name) }
            }
        }
        if !found.lines.isEmpty {
            head("Lines")
            // Two lines of a name in a depot are two rows, and each is a row.
            ForEach(Array(found.lines.enumerated()), id: \.offset) { _, line in
                row { model.openLine(line) } label: { lineRow(line) }
            }
        }
        if !found.crew.isEmpty {
            head("Crew")
            ForEach(found.crew, id: \.name) { member in
                row { model.openCrew(member.name) } label: { name(member.name) }
            }
        }
        if found.isEmpty {
            said("Nothing found.")
        }
        if found.more > 0 {
            said(found.more == 1 ? "1 more bead matches." : "\(found.more) more beads match.")
        }
        if found.cut {
            said("The search stopped early: other words may find more.")
        }
        if let further = model.depth.further {
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
            row { model.further() } label: {
                Text(further.words)
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textAccent.color)
            }
            .accessibilityIdentifier("search-further")
        }
    }

    private func head(_ title: String) -> some View {
        Text(title)
            .themeType(.meta)
            .foregroundStyle(ThemeColor.textSecondary.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .accessibilityAddTraits(.isHeader)
    }

    /// A line said over the rows or under them, quiet.
    private func said(_ words: String) -> some View {
        Text(words)
            .themeType(.meta)
            .foregroundStyle(ThemeColor.textSecondary.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
    }

    /// A row that opens what it names, 48 points at least.
    private func row<Content: View>(action: @escaping () -> Void, @ViewBuilder label: () -> Content) -> some View {
        Button {
            focused = false
            action()
        } label: {
            label()
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// A bead: its title, and under it the id, where the words were found
    /// where the title does not hold them, its depot and its stage. A closed
    /// one is quieter.
    private func beadRow(_ bead: FoundBead) -> some View {
        row { model.openBead(bead.id) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(bead.title.isEmpty ? bead.id : bead.title)
                    .themeType(.label)
                    .foregroundStyle(
                        bead.status == "closed" ? ThemeColor.textSecondary.color : ThemeColor.textPrimary.color
                    )
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(under(bead))
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    private func under(_ bead: FoundBead) -> AttributedString {
        var words = AttributedString(bead.id)
        words.swiftUI.font = codeFont(in: .meta)
        let inside = switch bead.inside {
        case "text": "in the text"
        case "note": "in a note"
        default: ""
        }
        for part in [inside, bead.depot, bead.stage] where !part.isEmpty {
            words += AttributedString(" · \(part)")
        }
        return words
    }

    private func name(_ name: String) -> some View {
        Text(name)
            .themeType(.label)
            .foregroundStyle(ThemeColor.textPrimary.color)
    }

    /// A line: its name and its depot, the depot under the name where they do
    /// not fit beside each other.
    private func lineRow(_ line: FoundLine) -> some View {
        let depot = Text(line.depot)
            .themeType(.meta)
            .foregroundStyle(ThemeColor.textSecondary.color)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                name(line.name)
                depot
            }
            VStack(alignment: .leading, spacing: 0) {
                name(line.name)
                depot
            }
        }
    }
}
