@testable import Footplate
import SwiftUI
import XCTest

// A kept page's address tapped in prose (footplate-ios-az6p): which addresses
// are one, which paired yard's list a host is found in, what the wait and a
// failing yard end in, and what the tap does to the tabs.
@MainActor
final class PageLinksTests: XCTestCase {
    private let host = "p-41.yardr.page"

    private func url(_ address: String) -> URL {
        URL(string: address)!
    }

    private func records() -> Records {
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: "https://my.yardr.dev")
        records.keepSession(account: "jo@example.com", session: "session")
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "phone", token: "yardr-dev-laptop-1"))
        records.keepYard(PairedYard(name: "south", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.select("south")
        return records
    }

    /// A yard whose pages hold `rows`.
    private func yard(_ rows: [PageRow]) -> FakeFollowed {
        let yard = FakeFollowed()
        yard.publishedPages = rows
        return yard
    }

    private func makeLinks(
        _ followers: [String: FakeFollowed], records: Records? = nil, nav: Nav = Nav(),
        clock: any Clock = SystemClock(), closeSheets: @escaping @MainActor () -> Void = {},
        external: @escaping @MainActor (URL) -> Void = { XCTFail("the browser opened \($0)") }
    ) -> PageLinks {
        PageLinks(
            followers: { followers.mapValues { $0 as any Followed } },
            records: records ?? self.records(), nav: nav, closeSheets: closeSheets, external: external, clock: clock
        )
    }

    private func until(_ what: String, _ done: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !done() {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what)")
                throw TestTimeout(what: what)
            }
            await Task.yield()
        }
    }

    /// What makes an address a kept page's before any yard is asked: the
    /// shape the host serves, `/` and `/v/<n>/`, as the yard reads it.
    func testAnAddressIsAKeptPagesByItsShapeAlone() {
        let current = PageAddress(host: host, version: nil)
        let table: [(String, PageAddress?)] = [
            ("https://\(host)/", current),
            ("https://\(host)", current),
            ("HTTPS://P-41.Yardr.Page/", current),
            ("https://\(host)/?from=mail", current),
            ("https://\(host)/#top", current),
            ("https://\(host):443/", current),
            ("https://\(host)/v/2/", PageAddress(host: host, version: 2)),
            ("https://\(host)/v/10/?x=1#y", PageAddress(host: host, version: 10)),
            // Not the page's address: the browser opens these.
            ("http://\(host)/", nil),
            ("https://\(host)/v/2", nil),
            ("https://\(host)/v/02/", nil),
            ("https://\(host)/v/0/", nil),
            ("https://\(host)/v/-1/", nil),
            ("https://\(host)/v/+1/", nil),
            ("https://\(host)/v//", nil),
            ("https://\(host)/v/", nil),
            ("https://\(host)/v/2/x/", nil),
            ("https://\(host)/v/%D9%A2/", nil),
            ("https://\(host)/v/99999999999999999999/", nil),
            ("https://\(host)/notes", nil),
            ("https://\(host):8443/", nil),
            ("https://jo@\(host)/", nil),
            ("https://jo:pw@\(host)/", nil),
            ("mailto:jo@example.com", nil),
            ("footplate-bead:yd-gate", nil),
        ]
        for (address, expected) in table {
            XCTAssertEqual(pageAddress(url(address)), expected, address)
        }
    }

    func testAListedPagesAddressesOpenThatYardsPageAtTheVersionTheyName() async {
        let laptop = yard([PageRow(id: "yd-other", host: ""), PageRow(id: "yd-summary", host: "P-41.Yardr.Page")])
        let south = yard([PageRow(id: "yd-south", host: "p-1.yardr.page")])
        let links = makeLinks(["south": south, "laptop": laptop])
        for (address, version) in [
            ("https://\(host)/", nil), ("https://\(host)", nil), ("https://\(host)/?from=mail", nil),
            ("https://\(host)/v/2/", 2), ("HTTPS://\(host.uppercased())/v/10/#top", 10),
        ] as [(String, Int?)] {
            let hit = await links.resolve(url(address))
            XCTAssertEqual(hit, PageHit(yard: "laptop", id: "yd-summary", version: version), address)
        }
        // Two paired yards: the one whose list holds the host is the one found.
        let other = await links.resolve(url("https://p-1.yardr.page/v/3/"))
        XCTAssertEqual(other, PageHit(yard: "south", id: "yd-south", version: 3))
    }

    /// Only a row of a paired yard's own list counts. A page of a stranger on
    /// the same domain is none of this phone's, and neither is a row with no
    /// host, which is a page the edge gave none yet and every page of the demo.
    func testOnlyAHostAPairedYardListsMatches() async {
        let laptop = yard([PageRow(id: "yd-new", host: ""), PageRow(id: "yd-summary", host: host)])
        let links = makeLinks(["laptop": laptop])
        for address in [
            "https://p-99.yardr.page/", "https://yardr.page/", "https://evil.\(host)/", "https://\(host).evil.example/",
            // The shapes the host does not serve go to the browser, listed or not.
            "http://\(host)/", "https://\(host)/v/2", "https://\(host)/notes", "https://\(host):8443/",
        ] {
            let hit = await links.resolve(url(address))
            XCTAssertNil(hit, address)
        }
        // A tap on a host of no row asked each yard its pages, once; the others were not asked.
        XCTAssertEqual(laptop.pagesAsked, 4)
        let none = makeLinks(["laptop": yard([PageRow(id: "yd-new", host: "")])])
        let empty = await none.resolve(url("https://p-99.yardr.page/"))
        XCTAssertNil(empty)
        let nobody = makeLinks([:])
        let unpaired = await nobody.resolve(url("https://\(host)/"))
        XCTAssertNil(unpaired)
    }

    /// A yard that throws is no match and is asked again by the next tap: no
    /// list is kept, so a page published since is found.
    func testNoListIsKeptAndAFailedYardIsAskedAgain() async {
        let laptop = yard([])
        let links = makeLinks(["laptop": laptop])
        laptop.pagesRefuse = .away
        let failed = await links.resolve(url("https://\(host)/"))
        XCTAssertNil(failed)
        laptop.pagesRefuse = nil
        let before = await links.resolve(url("https://\(host)/"))
        XCTAssertNil(before)
        laptop.publishedPages = [PageRow(id: "yd-summary", host: host)]
        let after = await links.resolve(url("https://\(host)/"))
        XCTAssertEqual(after, PageHit(yard: "laptop", id: "yd-summary", version: nil))
        XCTAssertEqual(laptop.pagesAsked, 3)
    }

    /// A yard that does not answer in time ends the lookup with no match, and a
    /// match from another yard does not wait for it.
    func testASlowYardFallsBackAndAMatchDoesNotWaitOnIt() async throws {
        let clock = TestClock()
        let slow = yard([PageRow(id: "yd-summary", host: host)])
        slow.holdNextPages = true
        var browser: [URL] = []
        var closed = 0
        let address = url("https://\(host)/")
        let links = makeLinks(["laptop": slow], clock: clock, external: { browser.append($0) })
        let waiting = Task { await links.follow(address, closing: { closed += 1 }) }
        try await until("the lookup to wait") { slow.pagesHeld && !clock.pending().isEmpty }
        XCTAssertEqual(clock.pending(), [.seconds(3)])
        clock.advance(.seconds(3))
        await waiting.value
        XCTAssertEqual(browser, [address], "a lookup past the wait opens the address in the browser")
        XCTAssertEqual(closed, 0, "and shuts nothing the tap stands in")
        slow.releasePages()

        // One yard is out, another has the page: it opens at once, with the wait unspent.
        // The one with the page is held too until the wait has begun: an answer ahead of
        // it would leave no sleep to cancel, and the empty list would prove nothing.
        let fast = yard([PageRow(id: "yd-fast", host: host)])
        fast.holdNextPages = true
        let out = yard([])
        out.holdNextPages = true
        let both = makeLinks(["south": out, "laptop": fast], clock: clock)
        let lookup = Task { await both.resolve(url("https://\(host)/v/2/")) }
        try await until("the lookup to wait") { out.pagesHeld && fast.pagesHeld && !clock.pending().isEmpty }
        fast.releasePages()
        let hit = await lookup.value
        XCTAssertEqual(hit, PageHit(yard: "laptop", id: "yd-fast", version: 2))
        // The clock can drop a cancelled sleep a moment after the lookup returns.
        try await until("the wait to be cancelled with the lookup") { clock.pending().isEmpty }
        out.releasePages()

        // Every yard answered with none, or failed: no wait for the clock either.
        let failing = yard([])
        failing.pagesRefuse = .away
        var failedBrowser: [URL] = []
        let down = makeLinks(
            ["south": failing, "laptop": yard([])], clock: clock,
            external: { failedBrowser.append($0) }
        )
        await down.follow(address, closing: { closed += 1 })
        XCTAssertEqual(failedBrowser, [address], "failed and unlisted yards open the address in the browser")
        XCTAssertEqual(closed, 0, "and shut nothing the tap stands in")
    }

    /// The hit's page opens on the Pages tab, in its yard.
    func testAHitSelectsItsYardShutsTheSheetsAndOpensThePage() {
        let records = records()
        let nav = Nav()
        nav.place = .chat
        var shut = 0
        // What `shut` stood at when each `closing` ran: after the sheets, once per hit.
        var closedAfter: [Int] = []
        let links = makeLinks([:], records: records, nav: nav, closeSheets: { shut += 1 })
        XCTAssertEqual(records.kept.selected, "south")
        XCTAssertTrue(links.show(PageHit(yard: "laptop", id: "yd-report", version: 2), closing: { closedAfter.append(shut) }))
        XCTAssertEqual(records.kept.selected, "laptop")
        XCTAssertEqual(nav.place, .pages)
        XCTAssertEqual(nav.pagesPath, [.page(PageRoute(yard: "laptop", bead: "yd-report", version: 2))])
        XCTAssertEqual(shut, 1)
        // The yard already selected stays, the current version is none in particular.
        XCTAssertTrue(links.show(PageHit(yard: "laptop", id: "yd-plan", version: nil), closing: { closedAfter.append(shut) }))
        XCTAssertEqual(records.kept.selected, "laptop")
        XCTAssertEqual(nav.pagesPath, [.page(PageRoute(yard: "laptop", bead: "yd-plan"))])
        // A yard forgotten since the lookup is none to open.
        nav.place = .decide
        XCTAssertFalse(links.show(PageHit(yard: "gone", id: "yd-plan", version: nil), closing: { closedAfter.append(shut) }))
        XCTAssertEqual(nav.place, .decide)
        XCTAssertEqual(shut, 2)
        XCTAssertEqual(closedAfter, [1, 2], "closing runs once for each page shown, after the sheets, and not for a yard gone")
    }

    func testAFollowedAddressOpensThePageOrTheBrowser() async {
        let records = records()
        let nav = Nav()
        var browser: [URL] = []
        var closed = 0
        let laptop = yard([PageRow(id: "yd-summary", host: host)])
        let links = makeLinks(["laptop": laptop, "ghost": yard([PageRow(id: "yd-ghost", host: "p-7.yardr.page")])],
                          records: records, nav: nav, external: { browser.append($0) })
        await links.follow(url("https://\(host)/v/2/"), closing: { closed += 1 })
        XCTAssertEqual(nav.pagesPath, [.page(PageRoute(yard: "laptop", bead: "yd-summary", version: 2))])
        XCTAssertEqual(browser, [])
        XCTAssertEqual(closed, 1, "the page shown shuts what the tap stands in, once")
        // A stranger's page of the same domain, and a yard followed that is paired no more.
        let stranger = url("https://p-99.yardr.page/")
        await links.follow(stranger, closing: { closed += 1 })
        let ghost = url("https://p-7.yardr.page/")
        await links.follow(ghost, closing: { closed += 1 })
        XCTAssertEqual(browser, [stranger, ghost])
        XCTAssertEqual(nav.pagesPath.count, 1)
        XCTAssertEqual(closed, 1, "an address that goes to the browser shuts nothing")
    }

    /// The tap itself: an address of a page's shape is taken and looked for,
    /// once however many times it is tapped meanwhile; any other is left to the system.
    func testATapTakesOnlyAnAddressOfAPagesShapeAndOnceAtATime() async throws {
        let nav = Nav()
        var browser: [URL] = []
        let laptop = yard([PageRow(id: "yd-summary", host: host)])
        let links = makeLinks(["laptop": laptop], nav: nav, external: { browser.append($0) })
        for address in ["https://example.com/docs/page", "http://\(host)/", "https://\(host)/v/2", "mailto:jo@example.com"] {
            XCTAssertFalse(links.open(url(address)), address)
        }
        XCTAssertEqual(laptop.pagesAsked, 0)
        laptop.holdNextPages = true
        var closed: [String] = []
        XCTAssertTrue(links.open(url("https://\(host)/"), closing: { closed.append("first") }))
        XCTAssertTrue(links.open(url("https://\(host)/"), closing: { closed.append("second") }))
        try await until("the lookup") { laptop.pagesHeld }
        XCTAssertEqual(laptop.pagesAsked, 1)
        laptop.releasePages()
        try await until("the page") { nav.place == .pages }
        XCTAssertEqual(nav.pagesPath, [.page(PageRoute(yard: "laptop", bead: "yd-summary"))])
        XCTAssertEqual(browser, [])
        XCTAssertEqual(closed, ["first"], "the second tap is dropped, its closing with it")
        // Looked for again once it is done.
        nav.place = .chat
        XCTAssertTrue(links.open(url("https://\(host)/")))
        try await until("the page again") { nav.place == .pages }
        XCTAssertEqual(laptop.pagesAsked, 2)
    }

    /// Every screen's words go through the one handler: a chip is the bead's,
    /// and an address of a page's shape is `PageLinks`'.
    func testProseLinksTakeAChipAndAKeptPagesAddress() async throws {
        let nav = Nav()
        let laptop = yard([PageRow(id: "yd-summary", host: host)])
        let links = makeLinks(["laptop": laptop], nav: nav)
        var beads: [String] = []
        var taken: [Bool] = []
        var closed = 0
        let action = proseLinks(openBead: { beads.append($0) }, pages: links, closing: { closed += 1 })
        action(beadURL("yd-gate")!) { taken.append($0) }
        action(url("https://\(host)/")) { taken.append($0) }
        try await until("both taps to be taken") { taken.count == 2 }
        XCTAssertEqual(beads, ["yd-gate"])
        XCTAssertEqual(taken, [true, true])
        try await until("the page") { nav.place == .pages }
        XCTAssertEqual(nav.pagesPath, [.page(PageRoute(yard: "laptop", bead: "yd-summary"))])
        XCTAssertEqual(closed, 1, "the address shuts what it stands in once its page shows, the chip nothing")
    }

    /// A demo's pages carry no host, so none of its words opens one.
    func testTheDemoNeverMatches() async {
        let demo = Demo()
        defer { demo.close() }
        let hit = await demo.links.resolve(url("https://p-weekend.yardr.page/"))
        XCTAssertNil(hit)
        XCTAssertFalse(demo.links.open(url("http://p-weekend.yardr.page/")))
    }
}
