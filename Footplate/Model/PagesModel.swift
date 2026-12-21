import Foundation

/// Pages use the same followed yard as the three places. Each screen owns
/// its read, so a page pushed over a list cannot replace the list's state.
@MainActor
@Observable
final class PagesModel {
    var rows: [PageRow] = []
    var listed = false
    var listError: String?
    var page: Bead?
    var originator: String?
    var read = false
    var pageError: String?
    var selectedVersion: Int?
    var draft = ""
    var sending = false
    var commentError: String?
    var host: String = ""
    private var route: PageRoute?
    private var visit = UUID()
    private var commentVisit = UUID()
    private let followers: @MainActor () -> [String: any Followed]
    private let pictures: NotePictures

    init(followers: @escaping @MainActor () -> [String: any Followed], pictures: NotePictures? = nil) {
        self.followers = followers
        self.pictures = pictures ?? NotePictures()
    }

    var versions: [BeadNote] { page?.notes.filter { !$0.files.isEmpty } ?? [] }
    var comments: [BeadNote] {
        page?.notes.filter { $0.files.isEmpty && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? []
    }
    var version: Int? {
        guard !versions.isEmpty else { return nil }
        return selectedVersion.flatMap { versions.indices.contains($0) ? $0 : nil } ?? versions.indices.last
    }
    var shown: BeadNote? { version.map { versions[$0] } }
    var html: BlobRef? { shown?.files.first(where: isPageHTML) }
    var files: CardNote? {
        guard var shown else { return nil }
        if let html, let index = shown.files.firstIndex(of: html) { shown.files.remove(at: index) }
        return pictures.shown(cardDetails(Bead(notes: [shown]), me: "", error: nil, now: Date(), zone: .current).notes[0])
    }
    var canSend: Bool {
        page != nil && !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func list(yard: String) async {
        let asked = UUID()
        visit = asked
        listed = false
        rows = []
        listError = nil
        do {
            guard let followed = followers()[yard] else { throw ApiError.down(why: "the yard is not followed") }
            let answer = try await followed.pages()
            guard visit == asked, !Task.isCancelled, followers()[yard] === followed else { return }
            rows = newestPages(answer)
            listed = true
        } catch {
            guard visit == asked, !Task.isCancelled else { return }
            if let api = error as? ApiError, api.isNoSuchMethod("Pages") {
                listError = "This yard serves no pages yet."
            } else {
                listError = error.localizedDescription
            }
        }
    }

    func open(_ route: PageRoute) async {
        let asked = UUID()
        visit = asked
        if self.route != route {
            commentVisit = UUID()
            page = nil
            originator = nil
            selectedVersion = nil
            draft = ""
            commentError = nil
            sending = false
            host = ""
        }
        self.route = route
        read = false
        pageError = nil
        do {
            guard let followed = followers()[route.yard] else { throw ApiError.down(why: "the yard is not followed") }
            let answer = try await followed.bead(route.bead)
            guard visit == asked, !Task.isCancelled, followers()[route.yard] === followed else { return }
            guard answer.stage == "page" else {
                page = nil
                pageError = "This page is missing."
                return
            }
            // An address's `/v/<n>/` names the nth version, as the Versions
            // sheet numbers them. It is taken at the first read of a visit,
            // so that a version picked afterwards, and a read again from a
            // sheet, stand. One the page does not hold shows the newest.
            if page == nil, let number = route.version { selectedVersion = number - 1 }
            page = answer
            read = true
            if let shown { pictures.fetch([shown], from: followed) }
            // Bead does not carry the originator. Read the device's Pages
            // rows also for a page opened directly from a conversation chip.
            let rows = try await followed.pages()
            guard visit == asked, !Task.isCancelled, followers()[route.yard] === followed else { return }
            if let row = rows.first(where: { $0.id == route.bead }) {
                originator = row.originator
                host = row.host
            } else {
                originator = nil
                host = ""
            }
        } catch {
            guard visit == asked, !Task.isCancelled else { return }
            // A failed list must not hide a page already read from Bead.
            guard !read else { return }
            if case .refused(let code, _) = error as? ApiError, code == "not-found" {
                page = nil
                pageError = "This page is missing."
            } else {
                // A page already read stays: a sheet reads it again over the
                // page, and a failed read must not take it from under them.
                pageError = error.localizedDescription
            }
        }
    }

    func select(_ index: Int) {
        guard versions.indices.contains(index) else { return }
        selectedVersion = index
        if let route, let followed = followers()[route.yard], let shown {
            pictures.fetch([shown], from: followed)
        }
    }

    func readHTML(_ file: BlobRef, on route: PageRoute) async -> String? {
        guard self.route == route, html?.hash == file.hash, let followed = followers()[route.yard] else { return nil }
        guard let bytes = try? await followed.blob(hash: file.hash),
              !Task.isCancelled, self.route == route, html?.hash == file.hash, followers()[route.yard] === followed,
              holds(file.hash, bytes) else { return nil }
        return String(validating: bytes, as: UTF8.self)
    }

    func pageOrigin(on route: PageRoute) -> String {
        followers()[route.yard]?.origin ?? ""
    }

    func pageName(on route: PageRoute) -> String {
        followers()[route.yard]?.name ?? route.yard
    }

    func comment() async {
        guard canSend, let route, let followed = followers()[route.yard] else { return }
        let text = draft
        let sent = UUID()
        commentVisit = sent
        defer { if commentVisit == sent { sending = false } }
        sending = true
        commentError = nil
        do {
            try await followed.addNote(bead: route.bead, text: text)
            guard commentVisit == sent, self.route == route, followers()[route.yard] === followed else { return }
            // The write succeeded even if the following read fails. Leaving
            // the words in the box would invite sending the comment twice.
            if draft == text { draft = "" }
            await open(route)
        } catch {
            guard commentVisit == sent, self.route == route else { return }
            commentError = error.localizedDescription
        }
    }
}

/// The first file a page draws. A published page's file has no name: it
/// is HTML by its type, parameters cut. A name ending in `.html` or
/// `.htm` still counts. XHTML and SVG stay with the other files.
func isPageHTML(_ file: BlobRef) -> Bool {
    if isHTML(file.kind) { return true }
    let name = file.name.lowercased()
    return name.hasSuffix(".html") || name.hasSuffix(".htm")
}

/// Equal publication times keep the yard's order; invalid times stand last.
func newestPages(_ rows: [PageRow]) -> [PageRow] {
    rows.enumerated().sorted {
        let a = parseInstant($0.element.publishedAt) ?? .distantPast
        let b = parseInstant($1.element.publishedAt) ?? .distantPast
        return a == b ? $0.offset < $1.offset : a > b
    }.map(\.element)
}

func pageVersionWords(_ number: Int64, author: String, at: String) -> String {
    ["v\(number)", author, dayClock(at, now: Date(), zone: .current)]
        .filter { !$0.isEmpty }.joined(separator: " · ")
}
