@testable import Footplate
import XCTest

@MainActor
final class PagesModelTests: XCTestCase {
    func testListOrderAndOldYard() async throws {
        let home = FakeFollowed()
        let model = PagesModel(followers: { ["": home] })
        home.publishedPages = [
            PageRow(id: "old", publishedAt: "2026-10-08T08:30:00Z"),
            PageRow(id: "new", publishedAt: "2026-10-08T11:30:00+02:00"),
            PageRow(id: "same", publishedAt: "2026-10-08T09:30:00Z"),
            PageRow(id: "invalid", publishedAt: "bad"),
        ]
        await model.list(yard: "")
        XCTAssertTrue(model.listed)
        XCTAssertEqual(model.rows.map(\.id), ["new", "same", "old", "invalid"])
        home.publishedPages = []
        await model.list(yard: "")
        XCTAssertTrue(model.listed)
        XCTAssertTrue(model.rows.isEmpty)
        home.pagesRefuse = .refused(code: "error", message: "no such method Pages")
        await model.list(yard: "")
        XCTAssertEqual(model.listError, "This yard serves no pages yet.")
        home.pagesRefuse = .refused(code: "error", message: "no such method Other")
        await model.list(yard: "")
        XCTAssertEqual(model.listError, "no such method Other")
    }

    /// The Pages tab and its stack (footplate-ios-ghsa): selected at its
    /// list, a page pushed from a row or opened from a conversation's chip,
    /// and the pages of a yard left behind closed. The forget is in the
    /// inbox tests, the yard switch in the tabs'.
    func testThePagesStackIsSelectedOpenedFromAChipAndClosedByYard() {
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: "https://edge.example")
        records.keepSession(account: "jo@example.com", handle: "jo", session: "ory_st_pages")
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        let nav = Nav(records: records)
        nav.openConversation(yard: "laptop", with: "yardmaster")
        nav.linesPath = [.bead(BeadRoute(yard: "laptop", bead: "yd-train"))]
        let report = PagesRoute.page(PageRoute(yard: "laptop", bead: "yd-report"))
        let plan = PagesRoute.page(PageRoute(yard: "laptop", bead: "yd-plan"))

        // The tab opens at its list, whatever a visit before left pushed.
        nav.openPage(yard: "laptop", bead: "yd-report")
        nav.showPages()
        XCTAssertEqual(nav.place, .pages)
        XCTAssertEqual(nav.pagesPath, [])

        // A row pushes its page, once.
        nav.openPage(yard: "laptop", bead: "yd-report")
        nav.openPage(yard: "laptop", bead: "yd-report")
        XCTAssertEqual(nav.pagesPath, [report])

        // A chip in a conversation opens a page from the Chat place: the
        // tab, with that page over its list and not over the page before.
        // The conversation stays Chat's for the way back, and the lines
        // stack holds nothing of pages.
        nav.place = .chat
        nav.showPage(yard: "laptop", bead: "yd-plan")
        XCTAssertEqual(nav.place, .pages)
        XCTAssertEqual(nav.pagesPath, [plan])
        // A kept page's address names a version (footplate-ios-az6p): it rides
        // in the route, and a page at another version is another route.
        let second = PagesRoute.page(PageRoute(yard: "laptop", bead: "yd-plan", version: 2))
        nav.showPage(yard: "laptop", bead: "yd-plan", version: 2)
        XCTAssertEqual(nav.pagesPath, [second])
        nav.openPage(yard: "laptop", bead: "yd-plan", version: 2)
        nav.openPage(yard: "laptop", bead: "yd-plan")
        XCTAssertEqual(nav.pagesPath, [second, plan])
        nav.showPage(yard: "laptop", bead: "yd-plan")
        XCTAssertEqual(records.kept.lastWith, ["laptop": "yardmaster"])
        XCTAssertEqual(nav.linesPath, [.bead(BeadRoute(yard: "laptop", bead: "yd-train"))])
        XCTAssertEqual(plan.yard, "laptop")

        // The yard switched to is no other's: its pages stay, the pages of
        // any other yard go.
        nav.closePages { $0.yard != "laptop" }
        XCTAssertEqual(nav.pagesPath, [plan])
        nav.closePages { $0.yard != "south" }
        XCTAssertEqual(nav.pagesPath, [])
    }

    func testVersionsCommentsSelectionAndCommentWrite() async throws {
        let home = FakeFollowed()
        let oldBytes = Data("<p>First publication.</p>".utf8)
        let latestBytes = Data("<p>Départs de nuit.</p>".utf8)
        home.beads["yd-report"] = publishedPage(firstHTML: oldBytes, latestHTML: latestBytes)
        home.blobs[sha256Hex(oldBytes)] = oldBytes
        home.blobs[sha256Hex(latestBytes)] = latestBytes
        home.publishedPages = [PageRow(id: "yd-report", originator: "jo", host: "yard.example")]
        let model = PagesModel(followers: { ["": home] })
        let route = PageRoute(yard: "", bead: "yd-report")
        // A kept page's address names a version (footplate-ios-az6p): the nth
        // the Versions sheet numbers, taken at the visit's first read, so a pick
        // after it stands through a read again from a sheet. One the page does
        // not hold shows the newest, and a route with none is the newest too.
        let linked = PageRoute(yard: "", bead: "yd-report", version: 1)
        await model.open(linked)
        XCTAssertEqual(model.version, 0)
        XCTAssertEqual(model.html?.name, "first.html")
        model.select(1)
        await model.open(linked)
        XCTAssertEqual(model.version, 1, "a read again keeps the pick")
        await model.open(PageRoute(yard: "", bead: "yd-report", version: 9))
        XCTAssertEqual(model.version, 1)
        XCTAssertEqual(model.html?.name, "summary.htm")
        await model.open(PageRoute(yard: "", bead: "yd-report", version: 2))
        XCTAssertEqual(model.version, 1)
        await model.open(linked)
        XCTAssertEqual(model.version, 0, "a visit of its own opens at its own version")
        await model.open(route)
        XCTAssertTrue(model.read)
        XCTAssertEqual(model.originator, "jo")
        XCTAssertEqual(model.host, "yard.example")
        XCTAssertEqual(model.versions.map(\.seq), [1, 3])
        XCTAssertEqual(model.comments.map(\.seq), [2])
        XCTAssertEqual(model.version, 1)
        XCTAssertEqual(model.html?.name, "summary.htm")
        XCTAssertEqual(model.files?.files.count, 1)
        let latest = try XCTUnwrap(model.html)
        let latestHTML = await model.readHTML(latest, on: route)
        XCTAssertEqual(latestHTML, "<p>Départs de nuit.</p>")
        XCTAssertEqual(home.blobAsked, [latest.hash])
        home.blobs[latest.hash] = oldBytes
        let mismatched = await model.readHTML(latest, on: route)
        XCTAssertNil(mismatched)
        home.blobs[latest.hash] = nil
        let missing = await model.readHTML(latest, on: route)
        XCTAssertNil(missing)
        home.blobRefuse = .away
        let refused = await model.readHTML(latest, on: route)
        XCTAssertNil(refused)
        home.blobRefuse = nil
        home.holdNextBlob = true
        let loading = Task { await model.readHTML(latest, on: route) }
        let blobDeadline = ContinuousClock.now + .seconds(3)
        while !home.blobHeld, ContinuousClock.now < blobDeadline { await Task.yield() }
        XCTAssertTrue(home.blobHeld)
        model.select(0)
        XCTAssertEqual(model.html?.name, "first.html")
        home.releaseBlob(latestBytes)
        let stale = await loading.value
        XCTAssertNil(stale)
        let first = try XCTUnwrap(model.html)
        let firstHTML = await model.readHTML(first, on: route)
        XCTAssertEqual(firstHTML, "<p>First publication.</p>")
        model.select(20)
        XCTAssertEqual(model.version, 0)
        model.draft = " \n "
        XCTAssertFalse(model.canSend)
        await model.comment()
        XCTAssertTrue(home.notesAdded.isEmpty)
        model.draft = "Keep the night run."
        home.refuse = .away
        await model.comment()
        XCTAssertEqual(model.draft, "Keep the night run.")
        XCTAssertNotNil(model.commentError)
        XCTAssertFalse(model.sending)
        home.refuse = nil
        await model.comment()
        XCTAssertEqual(home.notesAdded.count, 1)
        XCTAssertEqual(home.notesAdded.first?.0, route.bead)
        XCTAssertEqual(home.notesAdded.first?.1, "Keep the night run.")
        XCTAssertEqual(model.draft, "")
        XCTAssertNil(model.commentError)
        XCTAssertEqual(model.comments.last?.text, "Keep the night run.")
        XCTAssertEqual(model.version, 0)
        XCTAssertFalse(model.sending)
        // A successful write followed by a refused refresh still clears
        // the sent draft, so a retry cannot duplicate the comment.
        model.draft = "Read it on the train."
        home.beadRefuse = .away
        await model.comment()
        XCTAssertEqual(home.notesAdded.count, 2)
        XCTAssertEqual(model.draft, "")
        XCTAssertFalse(model.sending)
        XCTAssertNotNil(model.pageError)
        home.beadRefuse = nil
        await model.open(route)
        model.draft = "A late comment."
        home.holdNextNote = true
        let sending = Task { await model.comment() }
        let deadline = ContinuousClock.now + .seconds(3)
        while !home.notePending, ContinuousClock.now < deadline { await Task.yield() }
        XCTAssertTrue(home.notePending)
        XCTAssertFalse(model.canSend)
        // Leave and return while the old write is out. Its completion
        // belongs to the old visit, not to the newly opened draft.
        await model.open(PageRoute(yard: "", bead: "gone"))
        await model.open(route)
        model.draft = "A new draft."
        home.releaseNote()
        await sending.value
        XCTAssertEqual(model.draft, "A new draft.")
        XCTAssertFalse(model.sending)

        home.beads[route.bead]?.notes.append(BeadNote(seq: 99, files: [
            BlobRef(hash: String(repeating: "d", count: 64), kind: "text/plain", bytes: 24, name: "times.txt"),
        ]))
        await model.open(route)
        model.select(2)
        XCTAssertNil(model.html)
        XCTAssertEqual(model.files?.files, ["times.txt"])

        // A published page's file has no name. The type names it HTML,
        // parameters cut, and the drawn file leaves the rows. A plain
        // file does not, and neither do XHTML or SVG. A name ending in
        // .html still counts, and the first HTML file is the one drawn.
        let unnamedBytes = Data("<p>No name.</p>".utf8)
        let unnamed = BlobRef(
            hash: sha256Hex(unnamedBytes), kind: "text/html; charset=utf-8", bytes: Int64(unnamedBytes.count)
        )
        home.blobs[unnamed.hash] = unnamedBytes
        let plain = BlobRef(hash: String(repeating: "e", count: 64), kind: "text/plain", bytes: 4)
        let xhtml = BlobRef(hash: String(repeating: "f", count: 64), kind: "application/xhtml+xml", bytes: 4)
        let svg = BlobRef(hash: String(repeating: "a", count: 64), kind: "image/svg+xml", bytes: 4, name: "mark.svg")
        let byName = BlobRef(hash: String(repeating: "b", count: 64), kind: "application/octet-stream", bytes: 4, name: "notes.HTML")
        let pdf = BlobRef(hash: String(repeating: "c", count: 64), kind: "application/pdf", bytes: 9, name: "figures.pdf")
        let upper = BlobRef(hash: String(repeating: "1", count: 64), kind: " TEXT/HTML ; charset=UTF-8", bytes: 8)
        let second = BlobRef(hash: String(repeating: "2", count: 64), kind: "text/html", bytes: 8, name: "other.html")
        home.beads[route.bead]?.notes.append(contentsOf: [
            BeadNote(seq: 100, files: [unnamed]),
            BeadNote(seq: 101, files: [plain]),
            BeadNote(seq: 102, files: [xhtml, svg]),
            BeadNote(seq: 103, files: [pdf, byName]),
            BeadNote(seq: 104, files: [plain, unnamed, second]),
            BeadNote(seq: 105, files: [upper]),
        ])
        await model.open(route)
        model.select(3)
        XCTAssertEqual(model.html, unnamed)
        XCTAssertEqual(model.files?.files, [])
        let drawn = await model.readHTML(unnamed, on: route)
        XCTAssertEqual(drawn, "<p>No name.</p>")
        model.select(4)
        XCTAssertNil(model.html)
        XCTAssertEqual(model.files?.files, ["File"])
        model.select(5)
        XCTAssertNil(model.html)
        XCTAssertEqual(model.files?.files, ["File", "mark.svg"])
        model.select(6)
        XCTAssertEqual(model.html, byName)
        XCTAssertEqual(model.files?.files, ["figures.pdf"])
        model.select(7)
        XCTAssertEqual(model.html, unnamed)
        XCTAssertEqual(model.files?.files, ["File", "other.html"])
        model.select(8)
        XCTAssertEqual(model.html, upper)
        XCTAssertEqual(model.files?.files, [])
        model.select(0)
        XCTAssertEqual(model.html?.name, "first.html")
        XCTAssertFalse(isHTML("text/htmlfoo"))
        XCTAssertFalse(isHTML("application/xhtml+xml"))
        XCTAssertFalse(isHTML("image/svg+xml"))
        XCTAssertEqual(fileLine(BlobRef(kind: "TEXT/HTML; charset=utf-8")), "Page")
        XCTAssertEqual(fileLine(BlobRef(kind: "application/xhtml+xml")), "File")

        // A deck and comments on its slides (footplate-ios-wcqx). The first
        // version has three slides and a second page of its own, the next
        // one drops the middle slide.
        let threeSlides = Data("<section class=slide id=s1></section>".utf8)
        let annex = Data("<section class=slide id=a1></section>".utf8)
        let twoSlides = Data("<section class=slide id=s3></section>".utf8)
        func deck(_ bytes: Data, _ ids: [String], total: Int64 = 0) -> BlobRef {
            BlobRef(hash: sha256Hex(bytes), kind: "text/html", pageKind: "deck",
                    anchors: ids.map { PageAnchor(id: $0) }, anchorsTotal: total)
        }
        func comment(_ seq: Int64, on bytes: Data, _ id: String, _ version: Int64) -> BeadNote {
            BeadNote(seq: seq, author: "jo", text: "Too early.",
                     on: PageAt(hash: sha256Hex(bytes), id: id, heading: "", version: version))
        }
        for bytes in [threeSlides, annex, twoSlides] { home.blobs[sha256Hex(bytes)] = bytes }
        home.beads["yd-deck"] = Bead(id: "yd-deck", stage: "page", notes: [
            BeadNote(seq: 1, files: [deck(threeSlides, ["s1", "s2", "s3"]), deck(annex, ["a1"])]),
            comment(2, on: threeSlides, "s2", 1),
            comment(3, on: annex, "a1", 1),
            BeadNote(seq: 4, files: [deck(twoSlides, ["s1", "s3"])]),
            comment(5, on: threeSlides, "s2", 2),
        ])
        let deckRoute = PageRoute(yard: "", bead: "yd-deck")
        await model.open(deckRoute)
        XCTAssertEqual(model.version, 1)
        // The slide in view is a comment's default only where the view counts
        // as many slides as the file has, `anchors_total` of them where it
        // lists fewer.
        XCTAssertEqual(model.slideAnchor(2, of: 2), "s3")
        XCTAssertNil(model.slideAnchor(2, of: 3))
        XCTAssertNil(model.slideAnchor(3, of: 2))
        XCTAssertNil(model.slideAnchor(0, of: 0))
        // A comment's place opens in the version it names, and is marked
        // there; a version that has not got the file opens nothing.
        let places = model.comments.compactMap(\.on)
        XCTAssertEqual(places.map { model.versionIndex(of: $0) }, [0, 0, nil])
        XCTAssertNil(model.marked)
        model.show(places[0])
        XCTAssertEqual(model.version, 0)
        XCTAssertEqual(model.marked?.id, "s2")
        let marked = await model.readHTML(try XCTUnwrap(model.html), on: deckRoute)
        XCTAssertEqual(marked, "<section class=slide id=s1></section>" + pageMarkStyle("s2", board: false))
        let tap = model.marked?.tap
        model.show(places[0])
        XCTAssertNotEqual(model.marked?.tap, tap, "a tap again reads the page again")
        model.show(places[2])
        XCTAssertEqual(model.version, 0)
        XCTAssertEqual(model.marked?.id, "s2")
        // Where the version has a second page and the comment is on it. A
        // pick is for the file it was made on.
        model.picked = "s1"
        model.show(places[1])
        XCTAssertEqual(model.html?.hash, sha256Hex(annex))
        XCTAssertEqual(model.marked?.id, "a1")
        XCTAssertNil(model.picked)
        // Another version marks nothing, and going back marks nothing either.
        model.select(1)
        XCTAssertNil(model.marked)
        let unmarked = await model.readHTML(try XCTUnwrap(model.html), on: deckRoute)
        XCTAssertEqual(unmarked, "<section class=slide id=s3></section>")
        model.select(0)
        XCTAssertNil(model.marked)
        XCTAssertEqual(model.html?.hash, sha256Hex(threeSlides))

        // A choice goes with the comment, a slide by CommentPage and the whole
        // page by AddNote. A refused one keeps its words and its choice.
        model.select(1)
        model.draft = "The total is last week's."
        home.commentAtRefuses = .refused(code: "error", message: "no such method CommentPage")
        await model.comment(on: "s3")
        XCTAssertEqual(model.commentError, "This yard takes no comment on a slide or a frame yet.")
        XCTAssertEqual(model.draft, "The total is last week's.")
        XCTAssertEqual(model.picked, "s3")
        home.commentAtRefuses = .refused(code: "error", message: "page yd-deck: at names no file of it")
        await model.comment(on: "s3")
        XCTAssertEqual(model.commentError, "page yd-deck: at names no file of it")
        XCTAssertEqual(model.picked, "s3")
        home.commentAtRefuses = nil
        let notes = home.notesAdded.count
        await model.comment(on: "s3")
        XCTAssertEqual(home.commentsAt.map { "\($0.0) \($0.1) \($0.2)" },
                       ["yd-deck The total is last week's. \(sha256Hex(twoSlides))#s3"])
        XCTAssertEqual(home.notesAdded.count, notes)
        XCTAssertNil(model.commentError)
        XCTAssertEqual(model.draft, "")
        XCTAssertNil(model.picked, "the default stands again after a send")
        model.draft = "All of it."
        await model.comment(on: "")
        XCTAssertEqual(home.commentsAt.count, 1)
        XCTAssertEqual(home.notesAdded.count, notes + 1)
        // Another version starts the choice over, picked there or published.
        model.picked = "s3"
        model.select(1)
        XCTAssertEqual(model.picked, "s3", "the same version")
        model.select(0)
        XCTAssertNil(model.picked)
        model.draft = "A new one."
        model.picked = "s2"
        await model.open(deckRoute)
        XCTAssertEqual(model.picked, "s2", "a read again of the same version keeps it")
        await model.open(PageRoute(yard: "", bead: "yd-deck", version: 2))
        XCTAssertNil(model.picked)

        // The yard lists 200 of a long deck's slides.
        home.beads["yd-long"] = Bead(id: "yd-long", stage: "page", notes: [
            BeadNote(seq: 1, files: [deck(threeSlides, ["s1", "s2"], total: 5)]),
        ])
        await model.open(PageRoute(yard: "", bead: "yd-long"))
        XCTAssertEqual(model.slideAnchor(2, of: 5), "s2")
        XCTAssertNil(model.slideAnchor(2, of: 2))
        XCTAssertNil(model.slideAnchor(3, of: 5), "not listed")
    }

    func testMissingAndLateReads() async throws {
        let home = FakeFollowed()
        let model = PagesModel(followers: { ["": home] })
        let route = PageRoute(yard: "", bead: "yd-report")
        home.beadRefuse = .refused(code: "not-found", message: "bead not found")
        await model.open(route)
        XCTAssertNil(model.page)
        XCTAssertEqual(model.pageError, "This page is missing.")
        home.beadRefuse = .away
        await model.open(route)
        XCTAssertNotEqual(model.pageError, "This page is missing.")
        home.beadRefuse = nil
        await model.open(route)
        XCTAssertEqual(model.pageError, "This page is missing.")
        home.beads[route.bead] = publishedPage()
        home.holdBeadReads(route.bead, count: 1)
        let old = Task { await model.open(route) }
        let deadline = ContinuousClock.now + .seconds(3)
        while home.pendingBeadReadCount(route.bead) == 0, ContinuousClock.now < deadline { await Task.yield() }
        XCTAssertEqual(home.pendingBeadReadCount(route.bead), 1)
        let missing = PageRoute(yard: "", bead: "gone")
        await model.open(missing)
        home.releaseBeadRead(route.bead)
        await old.value
        XCTAssertNil(model.page)
        XCTAssertEqual(model.pageError, "This page is missing.")
        // The metadata call cannot hide a successfully read page.
        home.pagesRefuse = .away
        await model.open(route)
        XCTAssertTrue(model.read)
        XCTAssertNotNil(model.page)
        XCTAssertNil(model.pageError)
        // A failed re-read leaves the page that was read, as a sheet's own
        // read must: only the yard saying it is gone takes it away.
        home.beadRefuse = .away
        await model.open(route)
        XCTAssertNotNil(model.page)
        XCTAssertNotNil(model.pageError)
        home.beadRefuse = .refused(code: "not-found", message: "bead not found")
        await model.open(route)
        XCTAssertNil(model.page)
        XCTAssertEqual(model.pageError, "This page is missing.")
    }
}

func publishedPage(firstHTML: Data = Data(), latestHTML: Data = Data()) -> Bead {
    Bead(id: "yd-report", title: "Weekly summary", stage: "page", notes: [
        BeadNote(seq: 1, author: "yardmaster", text: "First publication", at: "2026-10-07T09:30:00Z", files: [
            BlobRef(hash: sha256Hex(firstHTML), kind: "text/html", bytes: Int64(firstHTML.count), name: "first.html"),
        ]),
        BeadNote(seq: 2, author: "jo", text: "Keep the night run.", at: "2026-10-08T08:30:00Z"),
        BeadNote(seq: 3, author: "yardmaster", text: "The departures are ready.", at: "2026-10-08T09:30:00Z", files: [
            BlobRef(hash: sha256Hex(latestHTML), kind: "text/html", bytes: Int64(latestHTML.count), name: "summary.htm"),
            BlobRef(hash: String(repeating: "c", count: 64), kind: "text/plain", bytes: 42, name: "departures.txt"),
        ]),
        BeadNote(seq: 4, text: " \n "),
    ], pageFrom: "yd-train")
}
