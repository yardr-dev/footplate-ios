@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// The tabs rendered in the simulator against fake-followed state
// (design 3.5, the bead's screenshots): the Chat, Decide, Lines and
// Pages tabs, Chat on the coordinator's conversation with its crew sheet
// from the right (the one-header design, 3.4), one pushed route map, the
// backlog shut and open, and the bead cards pushed from it (a worked bead on
// its line, one held in Elsewhere, the Ask landing in the
// yardmaster's conversation), at phone and pad size, and the yard drawer
// over a place (the one-header design, 3.3) with two yards, at two
// accessibility text sizes too, with one, and with a device that is no
// operator's. Hand-run for the bead note; the gate
// runs it too, and it asserts that each tab renders non-empty at each size,
// that each place's header says its name and its yard (Chat's, the crew
// member's state word and the crew button's dot too), what the crew sheet
// lists, and what the drawer says. PNGs land in `TEST_RUNNER_NAV_SHOTS_DIR`, or the temporary
// directory's `nav-shots` where that names none.
@MainActor
final class TabsScreenshotTests: XCTestCase {
    private let phone = CGSize(width: 402, height: 874)
    private let pad = CGSize(width: 834, height: 1194)

    func testTabsRender() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let secret = MemoryShelf()
        let plain = MemoryShelf()
        let records = Records(secret: secret, plain: plain, origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        records.select("")
        let nav = Nav(records: records)
        let home = FakeFollowed()
        let laptop = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home, "laptop": laptop])
        let now = parseInstant("2026-10-08T12:00:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        let pairer = Pairer(edge: try fake.edge(), records: records)
        let inbox = InboxModel(
            pairer: pairer, records: records,
            followers: { ["": home, "laptop": laptop] },
            mailroom: mailroom, nav: nav,
            now: { now }, zone: { zone }
        )
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { zone })
        let decisions = DecisionsModel(records: records, mailroom: mailroom, nav: nav, now: { now }, zone: { zone })
        let decision = DecisionModel(mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: FakeUnlock(), now: { now }, zone: { zone })
        let line = LineModel(
            followers: { ["": home, "laptop": laptop] }, records: records, pairer: pairer, nav: nav,
            conversation: conversation, origins: { _ in fake.origin }, now: { now }
        )
        let pair = PairModel(pairer: pairer, records: records, nav: nav)
        let signIn = SignInModel(pairer: pairer, records: records, nav: nav)
        let notifier = Notifier(mailroom: mailroom, records: records, allowed: { true }, tell: { _ in })
        await notifier.refresh()
        func tabs(screens: ScreenModel? = nil) -> TabsView {
            TabsView(nav: nav, inbox: inbox, records: records, conversation: conversation, decisions: decisions, decision: decision, line: line, pair: pair, signIn: signIn, notifier: notifier, screens: screens)
        }

        home.up(loaded())
        home.pages["yardmaster|0"] = Page(letters: [
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "The shed is painted. Shall I land it?"),
            Letter(seq: 14, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "Or after Friday?"),
            Letter(seq: 36, at: "2026-10-08T09:32:00Z", from: "jo", to: "yardmaster", text: "On the train. Land the shed when it is green."),
        ], more: false)
        home.board = try routeBoard()
        home.publishedPages = [
            PageRow(id: "yd-report", title: "Weekly summary", originator: "jo", version: 2,
                    publishedAt: "2026-10-08T09:30:00Z", author: "yardmaster", shared: true),
            PageRow(id: "yd-plan", title: "The winter timetable", version: 1,
                    publishedAt: "2026-10-07T09:30:00Z", author: "signalman"),
        ]
        laptop.state.status = .down(words: "The yard is away: the edge cannot reach it.", short: "yard away")
        line.open(yard: "")

        let deadline = ContinuousClock.now + .seconds(10)
        while inbox.state.rows.isEmpty || decisions.state.open.isEmpty || !line.state.read,
            ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(inbox.state.rows.isEmpty)
        XCTAssertFalse(decisions.state.open.isEmpty)
        XCTAssertTrue(line.state.read)

        let dir = ProcessInfo.processInfo.environment["NAV_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("nav-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // Each place has the one header: its name beside the burger, and the
        // yard under it. Chat's is the crew member it stands on, on a first
        // visit the coordinator, with their state word beside the name and the
        // crew button at the end, which has the accent's dot for the yard's
        // unread notices, a conversation other than the one it stands on.
        nav.place = .chat
        XCTAssertEqual(inbox.state.chat?.route, ConversationRoute(yard: "", with: "yardmaster"))
        XCTAssertTrue(inbox.state.otherUnread)
        // The screen opens the conversation itself, and its letters are the root.
        let chat = try await renderScreenshot(
            tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("chat-iphone.png")
        ) { _ in
            let read = ContinuousClock.now + .seconds(10)
            while conversation.state.letters.count < 3, ContinuousClock.now <= read {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(conversation.state.letters.count, 3)
            try await Task.sleep(for: .milliseconds(300))
        }
        try assertHeader(chat, title: "yardmaster", yard: "south")
        let said = try headerWords(of: chat)
        XCTAssertTrue(said.contains("waiting on you"), "the crew member's state word is not in the header: \(said)")
        XCTAssertFalse(said.contains("Crew"), "the place's name is the crew member's, not the list's: \(said)")
        XCTAssertTrue(try crewDot(in: chat, style: .light), "the crew button has no dot for unread mail in another conversation")
        let chatDark = try await renderScreenshot(
            tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("chat-iphone-dark.png")
        )
        try assertHeader(chatDark, title: "yardmaster", yard: "south")
        XCTAssertTrue(try crewDot(in: chatDark, style: .dark))
        try await render(tabs(), scene: scene, size: pad, to: dir.appendingPathComponent("chat-ipad.png"))
        // At an accessibility size the word stands under the name, which never
        // wraps, and the crew button keeps the end.
        let chatLarge = try await render(
            tabs().environment(\.dynamicTypeSize, .accessibility3),
            scene: scene, size: phone, to: dir.appendingPathComponent("chat-ax-iphone.png")
        )
        let largeWords = try words(in: chatLarge)
        XCTAssertTrue(largeWords.contains("waiting on you"), "the state word is lost at an accessibility size: \(largeWords)")
        // At the largest one the word shrinks before it cuts, in the room
        // that the one button at the end, the crew's, leaves it. The Screen an
        // operator watches is in the crew sheet, not here.
        var operators = loaded()
        operators.settings = Settings(operator: "jo", shellCards: "false", generalCards: "true", autoUpgrade: "off")
        home.up(operators)
        XCTAssertEqual(inbox.state.chat?.screen, true)
        for (style, shot) in [(UIUserInterfaceStyle.light, "chat-ax5-iphone"), (.dark, "chat-ax5-iphone-dark")] {
            let largest = try await renderScreenshot(
                tabs(screens: ScreenModel()).environment(\.dynamicTypeSize, .accessibility5),
                scene: scene, size: phone, style: style, to: dir.appendingPathComponent("\(shot).png")
            )
            let largestWords = try words(in: largest)
            XCTAssertTrue(largestWords.contains("waiting on you"), "the state word is cut in \(shot): \(largestWords)")
        }
        home.up(loaded())

        // The crew sheet, from the right (screen 10 of the design): headed
        // Crew, the groups under it, and the notes and the yard's row on its
        // foot, over Chat, which stays under the scrim.
        nav.showCrew()
        XCTAssertTrue(nav.crewShown)
        XCTAssertFalse(nav.yardListShown)
        let sheet = try await renderScreenshot(
            tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("crew-sheet-iphone.png")
        )
        let listed = try words(in: sheet)
        for name in ["Crew", "yardmaster", "signalman", "relief", "yard"] {
            XCTAssertTrue(listed.contains(name), "\(name) is not in the crew sheet: \(listed)")
        }
        try await renderScreenshot(
            tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("crew-sheet-iphone-dark.png")
        )
        try await render(tabs(), scene: scene, size: pad, to: dir.appendingPathComponent("crew-sheet-ipad.png"))
        // Watch screen stands first in the list for the yard's operator, on
        // the crew member Chat stands on, and on no other device.
        home.up(operators)
        let watching = try await renderScreenshot(
            tabs(screens: ScreenModel()), scene: scene, size: phone, style: .light,
            to: dir.appendingPathComponent("crew-sheet-watch-iphone.png")
        )
        let offered = try words(in: watching)
        XCTAssertTrue(offered.contains("Watch screen"), "the operator's sheet offers it: \(offered)")
        home.up(loaded())
        let member = try await renderScreenshot(
            tabs(screens: ScreenModel()), scene: scene, size: phone, style: .light,
            to: dir.appendingPathComponent("crew-sheet-member-iphone.png")
        )
        let unoffered = try words(in: member)
        XCTAssertFalse(unoffered.contains("Watch screen"), "a member's sheet offers none: \(unoffered)")
        // A row's tap makes it Chat's conversation and shuts the sheet.
        inbox.open("signalman")
        XCTAssertFalse(nav.crewShown)
        XCTAssertEqual(inbox.state.chat?.route, ConversationRoute(yard: "", with: "signalman"))
        XCTAssertEqual(records.kept.lastWith, ["": "signalman"])
        let signalman = try await renderScreenshot(
            tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("chat-signalman-iphone.png")
        )
        try assertHeader(signalman, title: "signalman", yard: "south")
        // Their word is quiet: only a wait on the person is the accent's.
        let signalmanWords = try headerWords(of: signalman)
        XCTAssertTrue(signalmanWords.contains("not logged in"), "signalman's state word is not in the header: \(signalmanWords)")
        // The yardmaster's mail is unread now, the dot's reason.
        XCTAssertTrue(inbox.state.otherUnread)
        XCTAssertTrue(try crewDot(in: signalman, style: .light))
        // Nothing unread anywhere: the crew button has no dot, so the dot says
        // something where it stands.
        var quiet = loaded()
        quiet.inbox.mail = quiet.inbox.mail.map { letter in
            var read = letter
            read.read = true
            return read
        }
        quiet.notifications = Notifications()
        home.up(quiet)
        XCTAssertFalse(inbox.state.otherUnread)
        let calm = try await renderScreenshot(
            tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("chat-nothing-unread-iphone.png")
        )
        try assertHeader(calm, title: "signalman", yard: "south")
        XCTAssertFalse(try crewDot(in: calm, style: .light), "a dot stands on the crew button with no unread mail anywhere")
        home.up(loaded())
        inbox.open("yardmaster")
        nav.place = .decide
        try assertHeader(
            await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("decide-iphone.png")),
            title: "Decide", yard: "south"
        )
        try await render(tabs(), scene: scene, size: pad, to: dir.appendingPathComponent("decide-ipad.png"))
        nav.place = .lines
        try assertHeader(
            await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("lines-iphone.png")),
            title: "Lines", yard: "south"
        )
        try await render(tabs(), scene: scene, size: pad, to: dir.appendingPathComponent("lines-ipad.png"))
        // One line pushed: its route map with the backlog shut, then open.
        nav.openLine(yard: "", depot: "yard", flow: "default")
        XCTAssertEqual(
            line.routeMap(for: LineRoute(yard: "", depot: "yard", flow: "default"))?.stations.map(\.name),
            ["backlog", "new", "review", "decide", "landed"]
        )
        try await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("route-iphone.png"))
        try await render(tabs(), scene: scene, size: pad, to: dir.appendingPathComponent("route-ipad.png"))
        // The shut backlog at the largest text size and at an accessibility
        // one: its words under its name where they no longer fit beside it.
        try await render(
            tabs().environment(\.dynamicTypeSize, .xxxLarge),
            scene: scene, size: phone, to: dir.appendingPathComponent("route-xxxl-iphone.png")
        )
        try await render(
            tabs().environment(\.dynamicTypeSize, .accessibility3),
            scene: scene, size: phone, to: dir.appendingPathComponent("route-ax-iphone.png")
        )
        line.toggleBacklog(depot: "yard", flow: "default", stage: "backlog")
        try await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("route-open-iphone.png"))
        line.toggleBacklog(depot: "yard", flow: "default", stage: "backlog")

        // A station's bead pushed as its card on the route map: the
        // worked bead on its line's strip with its stage marked, and what
        // is happening now.
        line.openBead("yd-train")
        XCTAssertEqual(nav.linesPath.count, 2)
        XCTAssertEqual(
            line.card(for: BeadRoute(yard: "", bead: "yd-train"))?.head,
            "yard · default · new for 2h · expected 11–25m"
        )
        try await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("bead-iphone.png"))
        try await render(tabs(), scene: scene, size: pad, to: dir.appendingPathComponent("bead-ipad.png"))
        // A bead held in Elsewhere: no strip, only the line's name in
        // the head, and its remark under Now.
        nav.linesPath = []
        line.openBead("yd-fence")
        XCTAssertEqual(line.card(for: BeadRoute(yard: "", bead: "yd-fence"))?.head, "yard · Elsewhere")
        try await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("bead-elsewhere-iphone.png"))

        // The card's Ask: Chat on the coordinator's conversation, its field
        // started with the bead's id.
        nav.linesPath = []
        line.openBead("yd-train")
        line.askCoordinator(about: "yd-train")
        XCTAssertEqual(nav.place, .chat)
        XCTAssertEqual(records.kept.lastWith, ["": "yardmaster"])
        XCTAssertEqual(inbox.state.chat?.route, ConversationRoute(yard: "", with: "yardmaster"))
        // The screen's open starts the draft; the test makes it, so nothing
        // waits on the screen to appear.
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "yd-train ")
        try await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("ask-iphone.png"))
        conversation.draft("")
        conversation.leave()
        nav.linesPath = []

        // Pages, the fourth tab: the selected yard's pages are the root of
        // its own stack, with the other three tabs beside it.
        nav.place = .pages
        try assertHeader(
            await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("pages-iphone.png")),
            title: "Pages", yard: "south"
        )
        try await render(tabs(), scene: scene, size: pad, to: dir.appendingPathComponent("pages-ipad.png"))

        // The yard drawer over Decide (the one-header design, 3.3): two yards,
        // the second away, and the foot of the selected one, whose device is
        // its operator's. The place stays under the scrim.
        home.up(operators)
        nav.place = .decide
        nav.yardListShown = true
        XCTAssertEqual(inbox.state.yardsCount, "2 paired")
        XCTAssertTrue(inbox.state.providers)
        XCTAssertFalse(inbox.state.notOperator)
        try await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("drawer-iphone.png"))
        try await render(tabs(), scene: scene, size: pad, to: dir.appendingPathComponent("drawer-ipad.png"))
        // The drawer's width to a whole point, which a drawn image is made of.
        let drawerSize = CGSize(width: SidePanel<EmptyView>.width(in: phone.width).rounded(.down), height: phone.height)
        // At the accessibility text sizes the foot's sentence alone takes most
        // of the panel, so the foot follows the rows in their scroll and never
        // pushes them out (the standard sizes, above, pin it). As it opens the
        // drawer shows its head, its rows and Pair another yard: "laptop" is a
        // word only a row says, since the foot repeats the current yard's
        // name. Scrolled from its top to its end, the foot's entries and the
        // last line of the last one's sentence come into view too.
        for (textSize, shot) in [(DynamicTypeSize.accessibility3, "drawer-ax3"), (.accessibility5, "drawer-ax")] {
            let opened = try await render(
                tabs().environment(\.dynamicTypeSize, textSize),
                scene: scene, size: phone, to: dir.appendingPathComponent("\(shot)-iphone.png")
            )
            let seen = try words(in: opened)
            for word in ["Yards", "laptop", "south", "Pair another"] {
                XCTAssertTrue(seen.contains(word), "\(word) is not in the drawer as it opens at \(textSize): \(seen)")
            }
            let scrolled = try await wordsScrollingThrough(
                YardSwitchView(state: inbox.state).environment(\.dynamicTypeSize, textSize),
                scene: scene, size: drawerSize, to: dir.appendingPathComponent("\(shot)-foot-iphone.png")
            )
            for word in ["Providers", "Shell cards", "General", "Upgrade", "installs"] {
                XCTAssertTrue(scrolled.contains(word), "\(word) is out of reach by scrolling at \(textSize): \(scrolled)")
            }
        }
        // The device is no operator's of this yard: its foot says whose the
        // entries are.
        home.up(loaded())
        XCTAssertTrue(inbox.state.notOperator)
        XCTAssertNil(inbox.state.row(.shellCards))
        try await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("drawer-member-iphone.png"))
        nav.yardListShown = false

        // A yard that is away says so in the place of its user, in the
        // header of every place; the yard is read, so the drawer stays as the
        // operator's yard had it.
        records.select("laptop")
        nav.place = .lines
        XCTAssertEqual(inbox.state.word, "yard away")
        try assertHeader(
            await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("lines-away-iphone.png")),
            title: "Lines", yard: "laptop"
        )
        records.select("")
        home.up(operators)

        // One yard: the count says so, and Pair another yard is the row
        // right under it. The yard before is forgotten for it, and the rest
        // of this test goes on with the one.
        records.forgetYard("laptop")
        XCTAssertEqual(inbox.state.yardsCount, "1 paired")
        nav.yardListShown = true
        try await render(tabs(), scene: scene, size: phone, to: dir.appendingPathComponent("drawer-one-iphone.png"))
        nav.yardListShown = false
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        records.select("")

        // A yard switched to takes the pages of the yard before away, from
        // whichever tab the switch is made on: here Chat, with Pages shown
        // for the yard before and shown no more.
        nav.place = .chat
        nav.openPage(yard: "", bead: "yd-report")
        try await renderScreenshot(
            tabs(), scene: scene, size: phone, style: .light,
            to: dir.appendingPathComponent("chat-yard-switched-iphone.png")
        ) { _ in
            try await Task.sleep(for: .milliseconds(300))
            records.select("laptop")
            let switched = ContinuousClock.now + .seconds(10)
            while !nav.pagesPath.isEmpty, ContinuousClock.now <= switched {
                try await Task.sleep(for: .milliseconds(10))
            }
        }
        XCTAssertEqual(nav.pagesPath, [])

        // A kept page's address, tapped where the selected yard is not the
        // page's (footplate-ios-az6p): the page's yard is selected and its page
        // pushed in one go, and the close of the pages of the yard before,
        // which the selection brings, leaves the page it opened.
        let bytes = Data("<p>Winter.</p>".utf8)
        var winter = publishedPage(firstHTML: bytes, latestHTML: bytes)
        winter.id = "yd-plan"
        winter.title = "The winter timetable"
        home.beads["yd-plan"] = winter
        home.blobs[sha256Hex(bytes)] = bytes
        let links = PageLinks(followers: { ["": home, "laptop": laptop] }, records: records, nav: nav)
        XCTAssertEqual(records.kept.selected, "laptop")
        try await renderScreenshot(
            TabsView(
                nav: nav, inbox: inbox, records: records, conversation: conversation, decisions: decisions,
                decision: decision, line: line, pair: pair, signIn: signIn, notifier: notifier, links: links),
            scene: scene, size: phone, style: .light,
            to: dir.appendingPathComponent("chat-page-address-iphone.png")
        ) { _ in
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertTrue(links.show(PageHit(yard: "", id: "yd-plan", version: 2)))
            let opened = ContinuousClock.now + .seconds(10)
            while !home.beadAsked.contains("yd-plan"), ContinuousClock.now <= opened {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertTrue(home.beadAsked.contains("yd-plan"), "the page stands on the Pages stack")
            // The close of the pages of the yard before has had its turn.
            try await Task.sleep(for: .milliseconds(300))
        }
        XCTAssertEqual(records.kept.selected, "")
        XCTAssertEqual(nav.place, .pages)
        XCTAssertEqual(nav.pagesPath, [.page(PageRoute(yard: "", bead: "yd-plan", version: 2))])
        line.leave()
    }

    @discardableResult
    private func render(_ view: some View, scene: UIWindowScene, size: CGSize, to file: URL) async throws -> UIImage {
        let hosting = UIHostingController(rootView: AnyView(view.tint(ThemeColor.textAccent.color)))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        hosting.view.frame = window.bounds
        try await Task.sleep(for: .milliseconds(700))
        hosting.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        var drew = false
        let image = renderer.image { _ in
            drew = hosting.view.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        XCTAssertEqual(image.size, size)
        try png.write(to: file)
        assertDrawn(image, drew: drew)
        window.isHidden = true
        return image
    }

    /// The words a view's one scroll shows from its top to its end, as one text:
    /// a screen at a time, each sharing a quarter of its height with the next,
    /// and the last screen written to `file`. At an accessibility size the
    /// drawer's foot is taller than the panel, so no one screen shows all that
    /// scrolling reaches. `size` is the drawer's width, since the sentence in
    /// the foot wraps by it.
    private func wordsScrollingThrough(
        _ view: some View, scene: UIWindowScene, size: CGSize, to file: URL
    ) async throws -> String {
        let hosting = UIHostingController(rootView: AnyView(view))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        hosting.view.frame = window.bounds
        try await Task.sleep(for: .milliseconds(1500))
        window.layoutIfNeeded()
        func scrolls(in view: UIView) -> [UIScrollView] {
            var found = view.subviews.flatMap { scrolls(in: $0) }
            if let scroll = view as? UIScrollView { found.append(scroll) }
            return found
        }
        let scroll = try XCTUnwrap(scrolls(in: window).first, "the drawer content does not scroll")
        let end = max(0, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        let step = scroll.bounds.height * 3 / 4
        guard step > 0 else {
            XCTFail("the drawer's scroll has no height")
            return ""
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        var seen: [String] = []
        var drew = false
        var last = UIImage()
        for stop in Array(stride(from: CGFloat(0), to: end, by: step)) + [end] {
            scroll.contentOffset.y = stop
            try await Task.sleep(for: .milliseconds(300))
            window.layoutIfNeeded()
            last = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                drew = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            seen.append(try words(in: last))
        }
        let png = try XCTUnwrap(last.pngData(), "the rendered screen has no PNG")
        XCTAssertEqual(last.size, size)
        try png.write(to: file)
        assertDrawn(last, drew: drew)
        return seen.joined(separator: "\n")
    }

    /// The words in the top of a drawn place, where its header stands: the
    /// place's name is also a tab's label at the foot, so the whole screen
    /// would say it whether or not the header did.
    private func headerWords(of image: UIImage) throws -> String {
        let band = CGRect(x: 0, y: 0, width: image.size.width * image.scale, height: 150 * image.scale)
        let top = try XCTUnwrap(image.cgImage?.cropping(to: band), "no header to read")
        return try words(in: UIImage(cgImage: top))
    }

    /// Whether the crew button's dot stands at the header's trailing end: a
    /// few of the pixels there are the accent's, as the 8 point dot's are, and
    /// none where mail is read.
    private func crewDot(in image: UIImage, style: UIUserInterfaceStyle) throws -> Bool {
        let bitmap = try XCTUnwrap(image.cgImage, "nothing drawn")
        let scale = image.scale
        let band = CGRect(
            x: image.size.width * scale - 36 * scale, y: 0, width: 36 * scale, height: 150 * scale
        )
        let corner = try XCTUnwrap(bitmap.cropping(to: band), "no header to read")
        let width = corner.width
        let height = corner.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(corner, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        XCTAssertTrue(drawn, "the header's corner has no bitmap")
        // The accent as the scheme the render was made in has it.
        let traits = UITraitCollection(userInterfaceStyle: style)
        let accent = try XCTUnwrap(UIColor(named: ThemeColor.accent.rawValue), "no accent colour").resolvedColor(with: traits)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        accent.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        var near = 0
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let distance = abs(CGFloat(pixels[offset]) / 255 - red)
                + abs(CGFloat(pixels[offset + 1]) / 255 - green)
                + abs(CGFloat(pixels[offset + 2]) / 255 - blue)
            if distance < 0.15 { near += 1 }
        }
        // A dot of 8 points drawn at the scale is 200 pixels or more, whatever
        // its edge does; the header's own text is nowhere near the accent.
        return near > 100
    }

    /// The header of a place says its name and the yard it shows, and no
    /// system bar stands over it.
    private func assertHeader(
        _ image: UIImage, title: String, yard: String, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let seen = try headerWords(of: image)
        XCTAssertTrue(seen.contains(title), "\(title) is not in the header: \(seen)", file: file, line: line)
        XCTAssertTrue(seen.contains(yard), "\(yard) is not in the header: \(seen)", file: file, line: line)
    }

    /// The canned board with what the route map draws besides: a range
    /// on the worked bead, a bead standing for a seat on a full stage,
    /// waits on the reader at the review, at the person's own stage and
    /// in the backlog, and a landed stage so the person's stage has
    /// track under it.
    private func routeBoard() throws -> Flows {
        var board = try cannedBoard()
        var stages = board.depots[0].flows[0].stages
        XCTAssertEqual(stages.map(\.stage), ["new", "review", "decide", "backlog"])
        stages[0].beads[1].expected = "11–25m"
        stages[0].taken = 4
        stages[0].beads.append(FlowBead(bead: "yd-bolt", title: "Oil the points", expected: "5h–8h"))
        stages[1].beads[0].remark = "waits for jo"
        stages[2].lamp = "turn"
        stages[2].beads[0].remark = "waits for jo"
        for index in 0..<3 {
            stages[3].beads[index].remark = "waits for jo"
        }
        stages.insert(FlowStage(stage: "landed", group: "muse-landers", terminal: true, limit: 1, taken: 0), at: 3)
        board.depots[0].flows[0].stages = stages
        return board
    }

    /// The fake yard's board, as Canned serves it: two depots.
    private func cannedBoard() throws -> Flows {
        struct Result: Decodable {
            var result: Flows
        }
        let canned = try XCTUnwrap(Canned.replies["Flows"])
        return try JSONDecoder().decode(Result.self, from: Data(canned.utf8)).result
    }

    private func loaded() -> Loaded {
        Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"),
            head: 151,
            settings: Settings(),
            user: User(name: "jo", cursor: 12, notificationCursor: 10),
            crew: [
                CrewMember(name: "signalman", enabled: true, state: "running", status: "idle", loginScreen: true),
                CrewMember(name: "yardmaster", enabled: true, state: "running", status: "working", loginScreen: false),
                CrewMember(name: "relief", enabled: true, state: "running", status: "idle", loginScreen: false),
            ],
            users: [User(name: "jo")],
            inbox: Inbox(mail: [
                Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "The shed is painted. Shall I land it?"),
                Letter(seq: 14, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "Or after Friday?\nEither."),
                Letter(seq: 40, at: "2026-10-08T09:32:00Z", from: "signalman", to: "jo", text: "Read the diff when you can.", read: true),
            ], unread: 2, last: 14, from: []),
            notifications: Notifications(notifications: [
                Notification(seq: 10, at: "2026-10-08T09:30:00Z", kind: "created", bead: "yd-shed", text: "yd-shed created (all) by yardmaster", read: true),
                Notification(seq: 11, at: "2026-10-08T09:31:00Z", kind: "noted", bead: "yd-shed", text: "yd-shed noted (all) by yardmaster note=1", read: false),
            ], unread: 1, last: 11),
            asks: OpenQueue(open: [
                OpenAsk(bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster"),
                OpenAsk(bead: "yd-map", ask: 7, question: "Who is U024BE7LH?", asker: "yardmaster"),
            ], decided: [])
        )
    }
}
