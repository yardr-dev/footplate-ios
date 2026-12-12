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
        let nav = Nav()
        nav.yardListShown = true
        nav.showPages(yard: "laptop")
        XCTAssertEqual(nav.place, .lines)
        XCTAssertEqual(nav.linesPath, [.pages("laptop")])
        XCTAssertFalse(nav.yardListShown)
        XCTAssertEqual(LinesRoute.page(PageRoute(yard: "laptop", bead: "new")).yard, "laptop")
    }

    func testVersionsCommentsSelectionAndCommentWrite() async throws {
        let home = FakeFollowed()
        home.beads["yd-report"] = publishedPage()
        home.publishedPages = [PageRow(id: "yd-report", originator: "jo")]
        let model = PagesModel(followers: { ["": home] })
        let route = PageRoute(yard: "", bead: "yd-report")
        await model.open(route)
        XCTAssertTrue(model.read)
        XCTAssertEqual(model.originator, "jo")
        XCTAssertEqual(model.versions.map(\.seq), [1, 3])
        XCTAssertEqual(model.comments.map(\.seq), [2])
        XCTAssertEqual(model.version, 1)
        XCTAssertEqual(model.html?.name, "summary.htm")
        XCTAssertEqual(model.files?.files.count, 1)
        model.select(0)
        XCTAssertEqual(model.html?.name, "first.html")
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
    }
}

func publishedPage() -> Bead {
    Bead(id: "yd-report", title: "Weekly summary", stage: "page", notes: [
        BeadNote(seq: 1, author: "yardmaster", text: "First publication", at: "2026-10-07T09:30:00Z", files: [
            BlobRef(hash: String(repeating: "a", count: 64), kind: "text/html", bytes: 140, name: "first.html"),
        ]),
        BeadNote(seq: 2, author: "jo", text: "Keep the night run.", at: "2026-10-08T08:30:00Z"),
        BeadNote(seq: 3, author: "yardmaster", text: "The departures are ready.", at: "2026-10-08T09:30:00Z", files: [
            BlobRef(hash: String(repeating: "b", count: 64), kind: "text/html", bytes: 260, name: "summary.htm"),
            BlobRef(hash: String(repeating: "c", count: 64), kind: "text/plain", bytes: 42, name: "departures.txt"),
        ]),
        BeadNote(seq: 4, text: " \n "),
    ], pageFrom: "yd-train")
}
