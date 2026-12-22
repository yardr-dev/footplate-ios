import SwiftUI
import UIKit

// The pages place (the one-header design, 3.5): the pages published for the
// person in the selected yard, as the root of the place's own stack, and a
// page pushed over it with the tab bar hidden, as the other places push
// their inside views. A bead the page names is the Lines place's card, so
// a tap on its chip leaves for that tab.
struct PagesScreen: View {
    @Bindable var inbox: InboxModel
    @Bindable var records: Records
    @Bindable var line: LineModel
    @Bindable var nav: Nav

    var body: some View {
        NavigationStack(path: $nav.pagesPath) {
            PagesListView(model: PagesModel(followers: line.followers), yard: records.kept.selected ?? "", nav: nav)
                .yardPlace(inbox: inbox, nav: nav, title: "Pages")
                .navigationDestination(for: PagesRoute.self) { route in
                    switch route {
                    case .page(let page):
                        PageView(model: PagesModel(followers: line.followers), route: page, openBead: { bead in
                            line.open(yard: page.yard)
                            line.openBead(bead)
                            nav.place = .lines
                        })
                    }
                }
        }
    }
}

struct PagesListView: View {
    @State var model: PagesModel
    var yard: String
    @Bindable var nav: Nav

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let error = model.listError {
                    Text(error).themeType(.body)
                } else if !model.listed {
                    ProgressView()
                } else if model.rows.isEmpty {
                    Text("No page has been published for you.").themeType(.body)
                }
                ForEach(model.rows, id: \.id) { row in
                    Button {
                        nav.openPage(yard: yard, bead: row.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.title).themeType(.section)
                                .foregroundStyle(ThemeColor.textPrimary.color)
                            Text(pageVersionWords(row.version, author: row.author, at: row.publishedAt))
                                .themeType(.meta)
                            if row.shared { Text("shared").themeType(.meta) }
                        }
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(ThemeColor.textSecondary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .task(id: yard) { await model.list(yard: yard) }
        .refreshable { await model.list(yard: yard) }
    }
}

struct PageView: View {
    @State var model: PagesModel
    var route: PageRoute
    var openBead: (String) -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.pageLinks) private var pageLinks
    /// Comments, versions and information, one at a time.
    @State private var sheet: PageSheet?
    @State private var copied = false
    /// A deck's bar, Present and PDF; unused by any other page.
    @State private var deck = Deck()

    var body: some View {
        Group {
            // An HTML file fills the screen under the bar. A page with
            // none, still loading, or failed, keeps the list.
            if let page = model.page, let html = model.html {
                full(page, html)
            } else {
                scrolling
            }
        }
        .foregroundStyle(ThemeColor.textPrimary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: route) { await model.open(route) }
        // Here, not on the full-screen layout: a read that swaps the layout
        // must not take an open sheet with it.
        .sheet(item: $sheet) { sheetView($0) }
    }

    private func full(_ page: Bead, _ html: BlobRef) -> some View {
        let isDeck = html.pageKind == "deck"
        let title = page.title.isEmpty ? route.bead : page.title
        let web = PageHTML(file: html, origin: model.pageOrigin(on: route),
                           name: model.pageName(on: route), bead: route.bead,
                           scriptedPolicy: page.scriptedPolicy, fill: true,
                           deck: isDeck ? deck : nil) { await model.readHTML(html, on: route) }
            .id([route.yard, route.bead, html.hash])
            .accessibilityIdentifier("page-html")
        return Group {
            if isDeck {
                // A deck stands above its bar, not under the bottom edge.
                DeckPage(deck: deck, numbered: page.scriptedPolicy.isEmpty) { web }
            } else {
                web.ignoresSafeArea(edges: .bottom)
            }
        }
            .navigationTitle(title)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { sheet = .comments } label: {
                        Image(systemName: "bubble.left")
                    }
                    .accessibilityLabel(model.comments.isEmpty ? "Comments" : "Comments, \(model.comments.count)")
                    .accessibilityIdentifier("page-comments")
                    Menu {
                        Button("Versions") { sheet = .versions }
                        Button("Information") { sheet = .information }
                        if isDeck {
                            Button("Save as PDF") { deck.savePDF(title: title) }
                                .disabled(deck.count == 0)
                                .accessibilityIdentifier("page-save-pdf")
                        }
                        if !model.host.isEmpty {
                            Button("Open in browser") {
                                if let url = URL(string: "https://\(model.host)/") {
                                    openURL(url)
                                }
                            }
                            .accessibilityIdentifier("page-open-browser")
                            Button(copied ? "Copied" : "Copy link") {
                                UIPasteboard.general.string = "https://\(model.host)/"
                                copied = true
                            }
                            .accessibilityIdentifier("page-copy-link")
                        }
                    } label: {
                        if copied {
                            Label("Copied", systemImage: "checkmark")
                        } else {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                    .accessibilityLabel(copied ? "Copied" : "More")
                    .accessibilityIdentifier("page-menu")
                }
            }
            .task(id: copied) {
                guard copied else { return }
                try? await Task.sleep(for: .seconds(2))
                copied = false
            }
    }

    private func sheetView(_ which: PageSheet) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    readFailure
                    sheetBody(which)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // The page fills the screen with a web view that scrolls itself,
            // so it has no pull of its own: a sheet reads the page again
            // when it opens, and on a pull.
            .task { await model.open(route) }
            .refreshable { await model.open(route) }
            .navigationTitle(which.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { sheet = nil }
                        .accessibilityIdentifier("sheet-done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .foregroundStyle(ThemeColor.textPrimary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
    }

    @ViewBuilder
    private func sheetBody(_ which: PageSheet) -> some View {
        switch which {
        case .comments:
            PageComments(model: model, headed: false)
                .environment(\.openURL, sheetLinks)
        case .versions:
            PageVersions(model: model, headed: false) { index in
                model.select(index)
                sheet = nil
            }
        case .information:
            PageInfo(model: model, openBead: openBeadFromSheet)
                .environment(\.openURL, sheetLinks)
        }
    }

    /// A bead opens under a sheet, so the sheet goes first.
    private func openBeadFromSheet(_ bead: String) {
        sheet = nil
        openBead(bead)
    }

    /// The words of a sheet. A kept page's address shuts the sheet when its
    /// page opens: the sheet is this view's own state, which `PageLinks` cannot
    /// reach, and left up it would stand over the page the tap opened, or over
    /// the one it was already on.
    private var sheetLinks: OpenURLAction {
        proseLinks(openBead: openBeadFromSheet, pages: pageLinks, closing: { sheet = nil })
    }

    private var scrolling: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                readFailure
                if let page = model.page {
                    Text(page.title).themeType(.title).accessibilityAddTraits(.isHeader)
                    PageInfo(model: model, openBead: openBead)
                        .environment(\.openURL, scrollingLinks)
                    PageVersions(model: model, headed: true) { model.select($0) }
                    PageComments(model: model, headed: true)
                        .environment(\.openURL, scrollingLinks)
                } else if model.pageError == nil {
                    ProgressView()
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(route.bead)
        .refreshable { await model.open(route) }
    }

    /// The words of the `scrolling` layout, which draws no sheet of its own.
    private var scrollingLinks: OpenURLAction {
        proseLinks(openBead: openBead, pages: pageLinks)
    }

    /// Why the page could not be read, at the top of what is pulled, so a
    /// pull that failed is seen to fail.
    @ViewBuilder
    private var readFailure: some View {
        if let error = model.pageError {
            Text(error).themeType(.body).foregroundStyle(ThemeColor.textError.color)
        }
    }
}

/// Which sheet stands over a full-screen page.
private enum PageSheet: String, Identifiable {
    case comments
    case versions
    case information

    var id: String { rawValue }

    var title: String {
        switch self {
        case .comments: return "Comments"
        case .versions: return "Versions"
        case .information: return "Information"
        }
    }
}

/// For whom, the page it came from, and the shown version's files and note.
private struct PageInfo: View {
    var model: PagesModel
    var openBead: (String) -> Void

    var body: some View {
        if let page = model.page {
            VStack(alignment: .leading, spacing: 12) {
                if let who = model.originator {
                    Text(who.isEmpty ? "for the yard's operator" : "for \(who)")
                        .themeType(.meta).foregroundStyle(ThemeColor.textSecondary.color)
                }
                if !page.pageFrom.isEmpty {
                    Button { openBead(page.pageFrom) } label: {
                        ChipLabel(text: page.pageFrom, selected: false)
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 48)
                }
                if let files = model.files { NoteFiles(note: files) }
                if let shown = model.shown, !shown.text.isEmpty {
                    MessageText(text: shown.text, beads: [])
                }
            }
        }
    }
}

/// The version rows, newest first. `headed` is the list's section title;
/// the sheet uses its own.
private struct PageVersions: View {
    var model: PagesModel
    var headed: Bool
    var pick: (Int) -> Void

    var body: some View {
        if !model.versions.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if headed {
                    Text("Versions").themeType(.section).accessibilityAddTraits(.isHeader)
                }
                ForEach(Array(model.versions.enumerated().reversed()), id: \.offset) { index, version in
                    Button { pick(index) } label: {
                        HStack {
                            Text(pageVersionWords(Int64(index + 1), author: version.author, at: version.at))
                                .themeType(.meta)
                            Spacer()
                            if model.version == index { Text("shown").themeType(.meta) }
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(model.version == index ? ThemeColor.textAccent.color : ThemeColor.textSecondary.color)
                }
            }
        }
    }
}

/// The comments, the field and the send button.
private struct PageComments: View {
    @Bindable var model: PagesModel
    var headed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if headed {
                Text("Comments").themeType(.section).accessibilityAddTraits(.isHeader)
            }
            ForEach(Array(model.comments.enumerated()), id: \.offset) { _, note in
                VStack(alignment: .leading, spacing: 4) {
                    Text([note.author, dayClock(note.at, now: Date(), zone: .current)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .themeType(.meta).foregroundStyle(ThemeColor.textSecondary.color)
                    MessageText(text: note.text, beads: [])
                }
            }
            TextField("Comment on this page…", text: $model.draft, axis: .vertical)
                .themeType(.body).lineLimit(2...6)
                .padding(12)
                .background(ThemeColor.surfaceSunken.color, in: RoundedRectangle(cornerRadius: 8))
            Button(model.sending ? "Sending…" : "Send comment") {
                Task { await model.comment() }
            }
            .buttonStyle(FootplateButtonStyle(primary: true))
            .disabled(!model.canSend)
            if let error = model.commentError {
                Text(error).themeType(.body).foregroundStyle(ThemeColor.textError.color)
            }
        }
    }
}
