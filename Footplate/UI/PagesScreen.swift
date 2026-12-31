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
        // A version picked or published meanwhile with no film closes their sheet.
        .onChange(of: model.films.isEmpty) { _, none in
            if none, sheet == .films { sheet = nil }
        }
        // The address of an outside link goes with the page.
        .onDisappear { model.leave(route) }
    }

    private func full(_ page: Bead, _ html: BlobRef) -> some View {
        let isDeck = html.pageKind == "deck"
        let title = page.title.isEmpty ? route.bead : page.title
        let web = PageHTML(file: html, origin: model.pageOrigin(on: route),
                           name: model.pageName(on: route), bead: route.bead,
                           scriptedPolicy: page.scriptedPolicy, fill: true,
                           deck: isDeck ? deck : nil,
                           anchor: model.marked?.id,
                           pull: { await model.open(route) },
                           openFile: { name in
                               if model.films.contains(where: { $0.name == name }) { sheet = .films }
                           },
                           films: model.pageFilms(on: route)) { await model.readHTML(html, on: route) }
            // A tap on a comment's place reads the page again, marked there. So
            // does a version with the same HTML and other films.
            .id([route.yard, route.bead, html.hash, model.marked?.tap.uuidString ?? ""]
                + model.films.flatMap { [$0.hash, $0.name] })
            .accessibilityIdentifier("page-html")
        return VStack(spacing: 0) {
            if !model.films.isEmpty, !deck.presenting {
                FilmsLine(count: model.films.count) { sheet = .films }
            }
            // Above the page, which moves down for it: a pull that failed is
            // seen to fail, and the line hides none of the page.
            if model.pageError != nil, !deck.presenting {
                readFailure
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("page-read-failure")
            }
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
                        // Where the yard answered the page's links: who may
                        // see them is the yard's to say.
                        if model.links != nil {
                            Button("Outside links") { sheet = .links }
                                .accessibilityIdentifier("page-outside-links")
                        }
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
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        readFailure
                        sheetBody(which)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id("sheet")
                }
                // A sheet reads the page again when it opens, and on a pull, as
                // the page under it does on a pull of its own.
                .task { await model.open(route) }
                .refreshable { await model.open(route) }
                // An outside link just made stands at the sheet's head, and why
                // one was not at its foot, under a list that can still grow:
                // the button tapped may be far from either.
                .onChange(of: model.made?.link.id) { _, made in
                    if made != nil { scroll.scrollTo("sheet", anchor: .top) }
                }
                .onChange(of: model.makeError) { if model.makeError != nil { scroll.scrollTo("sheet", anchor: .bottom) } }
                .onChange(of: model.links) { if model.makeError != nil { scroll.scrollTo("sheet", anchor: .bottom) } }
                .navigationTitle(which.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { sheet = nil }
                            .accessibilityIdentifier("sheet-done")
                    }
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
            PageComments(model: model, headed: false, deck: model.html?.pageKind == "deck" ? deck : nil) { place in
                model.show(place)
                sheet = nil
            }
            .environment(\.openURL, sheetLinks)
        case .versions:
            PageVersions(model: model, headed: false) { index in
                model.select(index)
                sheet = nil
            }
        case .information:
            PageInfo(model: model, yard: route.yard, openBead: openBeadFromSheet)
                .environment(\.openURL, sheetLinks)
        case .links:
            PageOutsideLinks(model: model)
        case .films:
            VStack(alignment: .leading, spacing: 8) {
                // By place, not by hash: a version may carry one file twice.
                ForEach(Array(model.films.enumerated()), id: \.offset) { _, film in
                    FileRow(file: film, yard: route.yard)
                }
            }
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
                    PageInfo(model: model, yard: route.yard, openBead: openBead)
                        .environment(\.openURL, scrollingLinks)
                    PageVersions(model: model, headed: true) { model.select($0) }
                    PageComments(model: model, headed: true) { model.show($0) }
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

/// Over a page whose version has films: how many there are, and a tap lists
/// them.
private struct FilmsLine: View {
    var count: Int
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: "play.fill").imageScale(.small).accessibilityHidden(true)
                Text(filmsHere(count)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .themeType(.meta)
            .foregroundStyle(ThemeColor.textSecondary.color)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The hairline to the page under it, as a deck's bar has over it.
        .overlay(alignment: .bottom) { Rectangle().fill(ThemeColor.borderSubtle.color).frame(height: 1) }
        .accessibilityIdentifier("page-films")
    }
}

/// Which sheet stands over a full-screen page.
private enum PageSheet: String, Identifiable {
    case comments
    case versions
    case information
    case links
    case films

    var id: String { rawValue }

    var title: String {
        switch self {
        case .comments: return "Comments"
        case .versions: return "Versions"
        case .information: return "Information"
        case .links: return "Outside links"
        case .films: return "Films"
        }
    }
}

/// The links that show the page to someone with no account: the address of the
/// one just made, a row for each that stands, and the form for another.
struct PageOutsideLinks: View {
    @Bindable var model: PagesModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let made = model.made {
                // Named apart from the rows' Copy, which is `link-copy`.
                ShownValue(line: model.madeShownOnce ? "It is shown this once. Copy it now." : nil,
                           value: made.address, name: "made-link")
                Divider()
            }
            if let links = model.links {
                if links.isEmpty { Text("No link stands.").themeType(.body) }
                ForEach(links) { row($0) }
            }
            refusal(model.endError)
            Divider()
            form
            refusal(model.makeError)
        }
    }

    /// The buttons beside the words, and under them where the text is large:
    /// Copy where the yard tells the address, which the row does not draw, and
    /// Take back.
    private func row(_ link: OutsideLink) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(linkShows(link)).themeType(.body)
                Text(linkUntil(link)).themeType(.meta).foregroundStyle(ThemeColor.textSecondary.color)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let address = link.address { LinkCopy(address: address, large: large) }
            Button("Take back") { Task { await model.takeBack(link) } }
                .buttonStyle(FootplateButtonStyle(primary: false))
                .fixedSize(horizontal: !large, vertical: false)
                .disabled(model.ending.contains(link.id))
                .accessibilityIdentifier("link-take-back")
        }
        .accessibilityElement(children: .contain)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            // A menu with a label of our own, which wraps: a menu picker's
            // cuts a sentence at large text.
            Menu {
                Picker("The version", selection: $model.linkVersion) {
                    Text(versionChoice(0)).tag(Int64(0))
                    ForEach(model.linkVersions, id: \.self) { Text(versionChoice($0)).tag($0) }
                }
            } label: {
                Text("\(versionChoice(model.linkVersion)) \(Image(systemName: "chevron.up.chevron.down"))")
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textAccent.color)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityLabel(versionChoice(model.linkVersion))
            }
            .accessibilityIdentifier("link-version")
            // The house's chips, each a 48 point target, and no segmented
            // control, which is shorter than a phone's target.
            FlowLayout(spacing: 8) {
                ForEach([1, 7, 30], id: \.self) { days in
                    Button { model.linkDays = days } label: {
                        ChipLabel(text: days == 1 ? "1 day" : "\(days) days", selected: model.linkDays == days)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(model.linkDays == days ? .isSelected : [])
                    .accessibilityIdentifier("link-days-\(days)")
                }
            }
            Text("Anyone who has the address can read the page until it ends, with no account, and can keep a copy.")
                .themeType(.body).foregroundStyle(ThemeColor.textSecondary.color)
            Button(model.making ? "Making the link…" : "Make a link") {
                Task { await model.makeLink() }
            }
            .buttonStyle(FootplateButtonStyle(primary: true))
            .disabled(model.making)
            .accessibilityIdentifier("link-make")
        }
    }

    /// A version a link may show, in the words of its menu.
    private func versionChoice(_ version: Int64) -> String {
        version == 0 ? "The current version, and later ones" : "Version \(version) alone"
    }

    @ViewBuilder
    private func refusal(_ error: String?) -> some View {
        if let error {
            Text(error).themeType(.body).foregroundStyle(ThemeColor.textError.color)
        }
    }
}

/// The Copy of a link's row. It reads Copied for as long as the page menu's
/// Copy link does.
private struct LinkCopy: View {
    var address: String
    var large: Bool
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = address
            copied = true
        } label: {
            // As wide as the longer word, so the row does not move as it turns.
            Text("Copied").hidden().overlay { Text(copied ? "Copied" : "Copy") }
        }
        .buttonStyle(FootplateButtonStyle(primary: false))
        .fixedSize(horizontal: !large, vertical: false)
        .clearsCopied($copied)
        .accessibilityIdentifier("link-copy")
    }
}

/// For whom, the page it came from, and the shown version's files and note.
private struct PageInfo: View {
    var model: PagesModel
    var yard: String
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
                }
                if let files = model.files { NoteFiles(note: files, yard: yard) }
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

/// The comments, what the next one is on, the field and the send button.
private struct PageComments: View {
    @Bindable var model: PagesModel
    var headed: Bool
    /// The deck being read, whose slide in view the comment starts on.
    var deck: Deck? = nil
    /// Opens the slide or frame a comment is on.
    var open: (PageAt) -> Void

    /// What the next comment is on: a slide's or frame's id, "" the whole
    /// page.
    private var choice: String {
        model.picked ?? deck.flatMap { model.slideAnchor($0.slide, of: $0.count) } ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if headed {
                Text("Comments").themeType(.section).accessibilityAddTraits(.isHeader)
            }
            ForEach(Array(model.comments.enumerated()), id: \.offset) { _, note in
                VStack(alignment: .leading, spacing: 4) {
                    Text([note.author, dayClock(note.at, now: Date(), zone: .current)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .themeType(.meta).foregroundStyle(ThemeColor.textSecondary.color)
                    if let place = note.on { placeLine(place) }
                    MessageText(text: note.text, beads: [])
                }
            }
            if let file = model.html, !file.anchors.isEmpty { commentOn(file) }
            TextField("Comment on this page…", text: $model.draft, axis: .vertical)
                .themeType(.body).lineLimit(2...6)
                .padding(12)
                .background(ThemeColor.surfaceSunken.color, in: RoundedRectangle(cornerRadius: 8))
            Button(model.sending ? "Sending…" : "Send comment") {
                let on = choice
                Task { await model.comment(on: on) }
            }
            .buttonStyle(FootplateButtonStyle(primary: true))
            .disabled(!model.canSend)
            if let error = model.commentError {
                Text(error).themeType(.body).foregroundStyle(ThemeColor.textError.color)
            }
        }
    }

    /// "on B: two steps, version 1": a button where the version it names is
    /// here to open.
    @ViewBuilder
    private func placeLine(_ place: PageAt) -> some View {
        if model.versionIndex(of: place) != nil {
            Button { open(place) } label: {
                Text(place.says).themeType(.meta).foregroundStyle(ThemeColor.textAccent.color)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("comment-place")
        } else {
            Text(place.says).themeType(.meta).foregroundStyle(ThemeColor.textSecondary.color)
        }
    }

    /// The whole page, or one slide or frame of the shown file, named by its
    /// first heading.
    private func commentOn(_ file: BlobRef) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Comment on").themeType(.label)
                Picker("Comment on", selection: Binding(get: { choice }, set: { model.picked = $0 })) {
                    Text("The whole page").tag("")
                    ForEach(file.anchors, id: \.id) { anchor in
                        Text(anchor.heading.isEmpty ? anchor.id : anchor.heading).tag(anchor.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(ThemeColor.textAccent.color)
                .frame(minHeight: 48)
                .accessibilityIdentifier("comment-on")
            }
            if file.anchorsTotal > 0 {
                Text("first \(file.anchors.count) of \(file.anchorsTotal)")
                    .themeType(.meta).foregroundStyle(ThemeColor.textSecondary.color)
            }
        }
    }
}
