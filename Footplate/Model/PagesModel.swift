import Foundation

/// Pages use the same followed yard as the three places. Each screen owns
/// its read, so a page pushed over a list cannot replace the list's state.
@MainActor
@Observable
final class PagesModel {
    var rows: [PageRow] = []
    var listed = false
    var listError: String?
    /// The yard `rows`, `listed` and `listError` are of.
    private var listedYard: String?
    var page: Bead?
    var originator: String?
    var read = false
    var pageError: String?
    var selectedVersion: Int?
    var draft = ""
    var sending = false
    var commentError: String?
    var host: String = ""
    /// What was picked for the next comment: a slide's or frame's id, "" the
    /// whole page, nil while nothing was picked and the default stands. Held
    /// while the comment is sent and after a refusal, and dropped when it is
    /// sent or another version or file is shown.
    var picked: String?
    /// The links that let someone outside read the open page, first made
    /// first; nil while the yard has told none for it, so the page's menu has
    /// no Outside links. Each holds its address where the yard tells it, and is
    /// printed without it; leaving the page drops them all.
    private(set) var links: [OutsideLink]?
    /// The link just made, with its address: held here from the answer until
    /// the page is left or another link is made, and printed by nothing.
    private(set) var made: MadeOutsideLink?
    /// The link made whose list is being read after it, by id: whether its row
    /// will hold the address is not yet known.
    private var listing: String?
    /// What the next link shows, a version from 1 or 0 for the current one and
    /// later ones, and for how many days.
    var linkVersion: Int64 = 0
    var linkDays = 7
    private(set) var making = false
    /// The links being taken back, by id.
    private(set) var ending: Set<String> = []
    /// Why the last link was not made, and why the last was not taken back.
    private(set) var makeError: String?
    private(set) var endError: String?
    /// What a link made or taken back answers to: another page, and the page
    /// left, drop it.
    private var linkVisit = UUID()
    /// The newest read of the links: one asked before it that answers after it
    /// is dropped.
    private var linksRead = UUID()
    /// The slide or frame a comment opened from the list marks.
    private var mark: PageMark?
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
    var html: BlobRef? {
        // A comment may be on the second page of a version that has two.
        if let mark, mark.version == version,
           let file = shown?.files.first(where: { $0.hash == mark.hash && isPageHTML($0) }) { return file }
        return shown?.files.first(where: isPageHTML)
    }
    /// The version and the file shown, which a pick is for.
    private var inView: (Int?, String?) { (version, html?.hash) }
    /// The mark that shows: on the version and the file it was made on only.
    var marked: PageMark? { mark.flatMap { $0.version == version && $0.hash == html?.hash ? $0 : nil } }
    var files: CardNote? {
        guard var shown else { return nil }
        if let html, let index = shown.files.firstIndex(of: html) { shown.files.remove(at: index) }
        return pictures.shown(cardDetails(Bead(notes: [shown]), me: "", error: nil, now: Date(), zone: .current).notes[0])
    }
    /// The shown version's films that the app plays, in its order: the page's own
    /// players play them, and so does the sheet of the line over the page.
    var films: [ShownFile] { files?.films.filter(\.playable) ?? [] }
    var canSend: Bool {
        page != nil && !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Reads the yard's pages. A second read of the same yard, as a pull makes,
    /// keeps what stands until the answer comes, and on a failure keeps the
    /// rows under the reason.
    func list(yard: String) async {
        let asked = UUID()
        visit = asked
        if listedYard != yard {
            listedYard = yard
            listed = false
            rows = []
            listError = nil
        }
        do {
            guard let followed = followers()[yard] else { throw ApiError.down(why: "the yard is not followed") }
            let answer = try await followed.pages()
            guard visit == asked, !Task.isCancelled, followers()[yard] === followed else { return }
            rows = newestPages(answer)
            listed = true
            listError = nil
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
            picked = nil
            mark = nil
            links = nil
            linkVersion = 0
            linkDays = 7
            dropLinkWork()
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
            let before = inView
            page = answer
            // A new version has its own slides and frames.
            if inView != before { picked = nil }
            read = true
            if let shown { pictures.fetch([shown], from: followed) }
            // Bead does not carry the originator. Read the device's Pages
            // rows also for a page opened directly from a conversation chip.
            // A failed list must not hide a page already read from Bead, and
            // the links are asked after it all the same.
            let rows = try? await followed.pages()
            guard visit == asked, !Task.isCancelled, followers()[route.yard] === followed else { return }
            if let rows {
                if let row = rows.first(where: { $0.id == route.bead }) {
                    originator = row.originator
                    host = row.host
                } else {
                    originator = nil
                    host = ""
                }
            }
            await readLinks(route, from: followed)
        } catch {
            guard visit == asked, !Task.isCancelled else { return }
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

    /// Where a comment's place is read: the version it names, nil where that
    /// version has not got its file.
    func versionIndex(of on: PageAt) -> Int? {
        let index = Int(on.version) - 1
        return versions.indices.contains(index) && versions[index].files.contains { $0.hash == on.hash } ? index : nil
    }

    /// Opens the version a comment is on and marks its slide or frame there.
    func show(_ on: PageAt) {
        guard let index = versionIndex(of: on) else { return }
        select(index)
        let before = inView
        mark = PageMark(version: index, hash: on.hash, id: on.id)
        if inView != before { picked = nil }
    }

    /// The anchor of the nth slide of the shown deck, from 1; nil unless the
    /// view counts as many slides as the file has, so that no slide is taken
    /// for another.
    func slideAnchor(_ slide: Int, of count: Int) -> String? {
        guard let html, count == (html.anchorsTotal > 0 ? Int(html.anchorsTotal) : html.anchors.count),
              html.anchors.indices.contains(slide - 1) else { return nil }
        return html.anchors[slide - 1].id
    }

    func select(_ index: Int) {
        guard versions.indices.contains(index) else { return }
        let before = inView
        mark = nil
        selectedVersion = index
        if inView != before { picked = nil }
        if let route, let followed = followers()[route.yard], let shown {
            pictures.fetch([shown], from: followed)
        }
    }

    func readHTML(_ file: BlobRef, on route: PageRoute) async -> String? {
        guard self.route == route, html?.hash == file.hash, let followed = followers()[route.yard] else { return nil }
        guard let bytes = try? await followed.blob(hash: file.hash),
              !Task.isCancelled, self.route == route, html?.hash == file.hash, followers()[route.yard] === followed,
              holds(file.hash, bytes), let text = String(validating: bytes, as: UTF8.self) else { return nil }
        // After the hash check, which holds for the page as the yard has it.
        guard let marked else { return text }
        return text + pageMarkStyle(marked.id, board: file.pageKind == "board")
    }

    /// What the players of `route`'s page play, fetched from the yard it is of:
    /// the one followed now, when the view is made, and not the one the model
    /// stands on when a player asks.
    func pageFilms(on route: PageRoute) -> PageFilms {
        let followed = followers()[route.yard]
        return PageFilms(films: films) { film, folder in
            guard let followed else { throw FileTrouble.gone }
            return try await stageFile(BlobRef(hash: film.hash, kind: film.kind), from: followed, under: folder)
        }
    }

    func pageOrigin(on route: PageRoute) -> String {
        followers()[route.yard]?.origin ?? ""
    }

    func pageName(on route: PageRoute) -> String {
        followers()[route.yard]?.name ?? route.yard
    }

    /// Sends the draft as a comment on `choice`, a slide's or frame's id of
    /// the shown file, or on the whole page where it is "".
    func comment(on choice: String = "") async {
        guard canSend, let route, let followed = followers()[route.yard] else { return }
        let text = draft
        let at = choice.isEmpty ? nil : html.map { "\($0.hash)#\(choice)" }
        let sent = UUID()
        commentVisit = sent
        defer { if commentVisit == sent { sending = false } }
        sending = true
        commentError = nil
        // The choice stands while the send is out, and after a refusal.
        picked = choice
        do {
            if let at {
                try await followed.commentPage(bead: route.bead, text: text, at: at)
            } else {
                try await followed.addNote(bead: route.bead, text: text)
            }
            guard commentVisit == sent, self.route == route, followers()[route.yard] === followed else { return }
            // The write succeeded even if the following read fails. Leaving
            // the words in the box would invite sending the comment twice.
            if draft == text { draft = "" }
            if picked == choice { picked = nil }
            await open(route)
        } catch {
            guard commentVisit == sent, self.route == route else { return }
            if let api = error as? ApiError, api.isNoSuchMethod("CommentPage") {
                commentError = "This yard takes no comment on a slide or a frame yet."
            } else {
                commentError = error.localizedDescription
            }
        }
    }

    /// The versions a link may show alone, newest first, numbered as the
    /// Versions sheet numbers them: those with an HTML file, which is all the
    /// yard links.
    var linkVersions: [Int64] {
        versions.enumerated().reversed()
            .filter { $0.element.files.contains(where: isPageHTML) }
            .map { Int64($0.offset + 1) }
    }

    /// The list read after making holds no address for the link made, so the
    /// one at the sheet's head is all there is of it: a yard from before it
    /// kept addresses, or a list that could not be read. While the list is
    /// read, it is not known.
    var madeShownOnce: Bool {
        guard let made, listing != made.link.id else { return false }
        return links?.first { $0.id == made.link.id }?.address == nil
    }

    /// Makes a link as the form says, and holds its address. A tap while one
    /// is made does nothing, and nothing is sent a second time by itself.
    func makeLink() async {
        guard !making, let route, let followed = followers()[route.yard] else { return }
        let asked = linkVisit
        making = true
        // What was said of the last tap goes with this one.
        makeError = nil
        endError = nil
        let answer: Result<MadeOutsideLink, Error>
        do {
            answer = .success(try await followed.makePageLink(page: route.bead, version: linkVersion, days: linkDays))
        } catch {
            answer = .failure(error)
        }
        guard linkVisit == asked else { return }
        making = false
        guard followers()[route.yard] === followed else { return }
        switch answer {
        case .success(let link):
            made = link
            listing = link.link.id
            await readLinks(route, from: followed)
        case .failure(let error):
            if case .refused(_, let message) = error as? ApiError {
                makeError = message
                return
            }
            // No answer that can be read: the yard may have made the link.
            makeError = "The yard did not answer. If a new link in the list has no Copy, nobody has its address: take it back."
            await readLinks(route, from: followed)
        }
    }

    /// Takes one link back by its id, and reads the list again. The address of
    /// the link just made goes with it.
    func takeBack(_ link: OutsideLink) async {
        guard !ending.contains(link.id), let route, let followed = followers()[route.yard] else { return }
        let asked = linkVisit
        ending.insert(link.id)
        // The sentence of a link not answered for says to take it back.
        makeError = nil
        endError = nil
        defer { if linkVisit == asked { ending.remove(link.id) } }
        do {
            try await followed.endPageLink(page: route.bead, link: link.id)
            guard linkVisit == asked, followers()[route.yard] === followed else { return }
            if made?.link.id == link.id { made = nil }
        } catch {
            guard linkVisit == asked, followers()[route.yard] === followed else { return }
            if case .refused(_, let message) = error as? ApiError {
                endError = message
            } else {
                endError = "The yard did not answer."
            }
        }
        // Where the answer was lost, or the link had ended already, the list
        // says whether its address is still worth holding.
        let standing = await readLinks(route, from: followed)
        if linkVisit == asked, let standing, made?.link.id == link.id, !standing.contains(where: { $0.id == link.id }) {
            made = nil
        }
    }

    /// The person left the page: every link's address goes with it, the one
    /// made and those the list holds, and a link being made drops its answer.
    /// Only for the page still open, since a screen replaced can say it went
    /// after its successor came.
    func leave(_ route: PageRoute) {
        guard self.route == route else { return }
        dropLinkWork()
        links = nil
        // A read still out would bring them back.
        linksRead = UUID()
    }

    private func dropLinkWork() {
        linkVisit = UUID()
        made = nil
        listing = nil
        making = false
        ending = []
        makeError = nil
        endError = nil
    }

    /// Reads the links of the page, and answers them where they were read. The
    /// yard decides who may: on a visit's first read a refusal, a yard from
    /// before the call and an answer that did not come all leave none, and the
    /// menu has no Outside links. Later only the yard's no takes the list away,
    /// so a read that got no answer leaves what a sheet stands on. None of them
    /// is shown, and none takes the page from under the person.
    @discardableResult
    private func readLinks(_ route: PageRoute, from followed: any Followed) async -> [OutsideLink]? {
        let asked = UUID()
        linksRead = asked
        do {
            let answer = try await followed.linksOfPage(route.bead)
            guard linksRead == asked, self.route == route, followers()[route.yard] === followed else { return nil }
            links = answer
            listing = nil
            return answer
        } catch {
            guard linksRead == asked, self.route == route, followers()[route.yard] === followed else { return nil }
            if case .refused = error as? ApiError { links = nil }
            listing = nil
            return nil
        }
    }
}

/// The slide or frame marked on one version's file. A tap on a comment makes a
/// new one, so that the page is read again and its place shown again.
struct PageMark: Equatable {
    var version: Int
    var hash: String
    var id: String
    var tap = UUID()
}

/// A style rule that outlines the element with `id`, to be put after a page's
/// text (yardr's design yardr-mpps, 3.3). The id is the page's author's words
/// and may hold quotes or `</style>`, so every character of it that is not an
/// ASCII letter or digit goes in as a CSS hex escape: nothing of it can end the
/// string, the rule or the element. On screen only, so a deck saved as a PDF
/// keeps no outline. A board is read zoomed out, so its outline is thicker.
func pageMarkStyle(_ id: String, board: Bool) -> String {
    let name = id.unicodeScalars.map { scalar in
        scalar.isASCII && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar))
            ? String(scalar) : "\\" + String(scalar.value, radix: 16) + " "
    }.joined()
    let width = board ? 12 : 4
    // yardr's accent (`--accent`), as the page frames write it.
    return "<style>@media screen{[id=\"\(name)\"]{outline:\(width)px solid #D3602F!important;outline-offset:-\(width)px!important}}</style>"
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

/// What the line over a page says of its version's films.
func filmsHere(_ count: Int) -> String {
    count == 1 ? "1 film. Play it here." : "\(count) films. Play them here."
}

/// What a standing link shows, on its row.
func linkShows(_ link: OutsideLink) -> String {
    link.version == 0 ? "Follows the current version" : "Version \(link.version) alone"
}

/// Under it, the day it ends and who made it.
func linkUntil(_ link: OutsideLink, now: Date = Date(), zone: TimeZone = .current) -> String {
    let day = dayOf(link.expires, now: now, zone: zone)
    return [day.isEmpty ? "" : "until \(day)", link.by]
        .filter { !$0.isEmpty }.joined(separator: " · ")
}
