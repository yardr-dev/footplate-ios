import SwiftUI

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
                        nav.linesPath.append(.page(PageRoute(yard: yard, bead: row.id)))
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
        .navigationTitle("Pages")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: yard) { await model.list(yard: yard) }
        .refreshable { await model.list(yard: yard) }
    }
}

struct PageView: View {
    @State var model: PagesModel
    var route: PageRoute
    var openBead: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let page = model.page {
                    Text(page.title).themeType(.title).accessibilityAddTraits(.isHeader)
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
                    if let html = model.html {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(html.name).themeType(.label)
                            Text("Shown in the app soon.").themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        .accessibilityIdentifier("page-html")
                    }
                    if let files = model.files { NoteFiles(note: files) }
                    if let shown = model.shown, !shown.text.isEmpty {
                        MessageText(text: shown.text, beads: [])
                    }
                    if !model.versions.isEmpty {
                        Text("Versions").themeType(.section).accessibilityAddTraits(.isHeader)
                        ForEach(Array(model.versions.enumerated().reversed()), id: \.offset) { index, version in
                            Button { model.select(index) } label: {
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
                    Text("Comments").themeType(.section).accessibilityAddTraits(.isHeader)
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
                } else if model.pageError == nil {
                    ProgressView()
                }
                if let error = model.pageError {
                    Text(error).themeType(.body).foregroundStyle(ThemeColor.textError.color)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(ThemeColor.textPrimary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .navigationTitle(route.bead)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: route) { await model.open(route) }
        .refreshable { await model.open(route) }
    }
}
