@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// The crew screens rendered in the simulator against fake-followed
// state (design 3.5, the bead's screenshots): the inbox with unread
// rows, and in its three groups under their heads with the notes and the
// yard's row on the foot (light, dark, at a large text size, and a long
// list scrolled: footplate-ios-d7se), one conversation and its composer
// (one box) empty, with a
// picture picked, with three and with words, with a recording standing
// and with the speech consent refused (footplate-ios-tedd; the microphone
// is forced through the fake recognizer, so that the shots do not depend on
// what the simulator hears, nor on a microphone to record from), a
// conversation naming bead ids, a chip's
// bead as a sheet over the chat, letters naming open asks, each with its
// preview and its Open card, a conversation with a party of a
// linked yard, and the yard drawer with two yards,
// one away, at the default text size and at two
// large ones, with a yard of its own beside the edge's, and with a yard
// of another account's the account is a member of, and with a yard of each
// way its channel can stand (footplate-ios-ja7d), and the yard drawer of an
// operator's device with its Shell cards row off, on and from before the
// switch (footplate-ios-m49h; the drawer is footplate-ios-dvqk's, and the
// shots still carry the names of the sheet it replaced). Hand-run for the bead
// note; the gate runs it too, and it only asserts that each screen
// renders non-empty at phone size, and, of a conversation, that an older page
// leaves the reader on the letters they were reading (footplate-ios-sc5e).
// PNGs land in `TEST_RUNNER_CREW_SHOTS_DIR`, or the temporary
// directory's `crew-shots` where that names none. A letter sent to
// a linked yard's party stands in its bubble with no refusal under
// the field (footplate-ios-s70v).
@MainActor
final class CrewScreenshotTests: XCTestCase {
    func testCrewScreensRender() async throws {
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
        let nav = Nav(records: records)
        let home = FakeFollowed()
        let laptop = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home, "laptop": laptop])
        let now = parseInstant("2026-10-08T12:00:00Z")!
        let pairer = Pairer(edge: try fake.edge(), records: records)
        let inbox = InboxModel(
            pairer: pairer, records: records,
            followers: { ["": home, "laptop": laptop] },
            mailroom: mailroom, nav: nav,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        // The list in its three groups (footplate-ios-d7se): ann is a user
        // and no crew member, clerk@north a party of a linked yard, and jo,
        // the person, has a note to themselves.
        var grouped = loaded()
        grouped.users.append(User(name: "ann"))
        grouped.inbox.mail += [
            Letter(seq: 41, at: "2026-10-08T09:33:00Z", from: "clerk@north", to: "jo", text: "The ledger closes at noon. Is yours shut?"),
            Letter(seq: 42, at: "2026-10-08T09:20:00Z", from: "ann", to: "jo", text: "Can you cover the Friday shift?", read: true),
            Letter(seq: 43, at: "2026-10-08T08:45:00Z", from: "jo", to: "jo", text: "Order sleepers for the siding.", read: true),
        ]
        home.up(grouped)
        // A picture the conversation draws: a rust shed wall, as
        // PNG bytes the fake yard holds under its hash.
        let shedFormat = UIGraphicsImageRendererFormat()
        shedFormat.scale = 1
        let shed = UIGraphicsImageRenderer(size: CGSize(width: 480, height: 320), format: shedFormat).image { context in
            UIColor(red: 0.62, green: 0.28, blue: 0.12, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 480, height: 320))
            UIColor(red: 0.92, green: 0.85, blue: 0.75, alpha: 1).setFill()
            context.fill(CGRect(x: 60, y: 60, width: 360, height: 200))
        }
        let shedPNG = shed.pngData()!
        let shedHash = sha256Hex(shedPNG)
        home.blobs[shedHash] = shedPNG
        home.pages["yardmaster|0"] = Page(letters: [
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "The shed is painted. Shall I land it?"),
            Letter(seq: 14, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "Or after Friday?"),
            Letter(seq: 15, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "The shed, painted.", files: [BlobRef(hash: shedHash, kind: "image/png", bytes: 70, name: "shed.png")]),
            Letter(seq: 36, at: "2026-10-08T09:32:00Z", from: "jo", to: "yardmaster", text: "On the train. Land the shed when it is green."),
        ], more: false)
        laptop.state.status = .down(words: "The yard is away: the edge cannot reach it.", short: "yard away")

        let dir = ProcessInfo.processInfo.environment["CREW_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("crew-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let deadline = ContinuousClock.now + .seconds(10)
        while inbox.state.rows.isEmpty, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(inbox.state.rows.isEmpty)

        // The phone's recognizer, forced: it offers the microphone, as a phone
        // with an on-device model does, so that the composers below draw it.
        let dictation = FakeDictation()
        let conversation = ConversationModel(
            mailroom: mailroom, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }, dictation: dictation
        )
        let line = LineModel(
            followers: { ["": home, "laptop": laptop] }, records: records, pairer: pairer,
            nav: nav, conversation: conversation, origins: { _ in "https://edge.example" },
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        let notifier = Notifier(mailroom: mailroom, records: records, allowed: { true }, tell: { _ in })
        await notifier.refresh()
        try await render(CrewScreen(model: inbox, notifier: notifier), scene: scene, to: dir.appendingPathComponent("inbox.png"))
        // Each group under its head, the notes and the yard's row on the foot
        // under a hairline: light and dark, and at one large text size.
        XCTAssertEqual(inbox.state.sections.groups.map(\.title), ["This yard's crew", "Linked yards", "People"])
        XCTAssertEqual(inbox.state.sections.foot.map(\.name), ["jo", "yard"])
        let groups = try await renderWindow(
            CrewScreen(model: inbox, notifier: notifier),
            scene: scene, to: dir.appendingPathComponent("inbox-groups.png")
        )
        try await shootAppearances(of: groups, named: "inbox-groups", in: dir)
        // One head to a group, and the foot outside the list's scroll: SwiftUI's
        // list is a collection view, whose section headers are the heads, and
        // the foot's two rows (a touch target each at the least) are an inset
        // under what it scrolls.
        let list = try XCTUnwrap(verticalScroll(in: groups) as? UICollectionView, "the list's collection view")
        XCTAssertEqual(list.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader).count, 3)
        XCTAssertGreaterThanOrEqual(list.adjustedContentInset.bottom, groups.safeAreaInsets.bottom + 2 * 48)
        groups.isHidden = true
        let large = try await renderWindow(
            CrewScreen(model: inbox, notifier: notifier)
                .environment(\.dynamicTypeSize, .accessibility2),
            scene: scene, style: .dark, to: dir.appendingPathComponent("inbox-groups-large-dark.png")
        )
        large.isHidden = true
        // A long list scrolled: the foot stays in view under it, and so does
        // the head of the group the list is in.
        var long = grouped
        long.users += [
            "cal", "dee", "eli", "fay", "gus", "hal", "ida", "jed", "kit", "lou", "mae", "ned",
            "ola", "pat", "quin", "rae", "sol", "tia", "una", "vic", "wes", "xan", "yee", "zed",
        ].map { User(name: $0) }
        home.up(long)
        let longDeadline = ContinuousClock.now + .seconds(10)
        while inbox.state.sections.people.count < 25, ContinuousClock.now <= longDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(inbox.state.sections.people.count, 25)
        let longList = try await renderWindow(
            CrewScreen(model: inbox, notifier: notifier),
            scene: scene, style: .dark, to: dir.appendingPathComponent("inbox-groups-long-dark.png")
        )
        let scroll = try XCTUnwrap(verticalScroll(in: longList), "the list's scroll view")
        // Long enough to scroll the 500 points below, with room to spare.
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height + 500)
        scroll.contentOffset.y = -scroll.adjustedContentInset.top + 500
        try await Task.sleep(for: .milliseconds(400))
        try snapshot(longList, to: dir.appendingPathComponent("inbox-groups-scrolled-dark.png"))
        longList.isHidden = true
        home.up(grouped)
        conversation.open(yard: "", with: "yardmaster")
        let convDeadline = ContinuousClock.now + .seconds(10)
        while conversation.state.letters.count < 4
            || conversation.state.letters.first { $0.seq == 15 }?.images.first?.bytes == nil,
            ContinuousClock.now <= convDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.letters.count, 4)
        XCTAssertNotNil(conversation.state.letters.first { $0.seq == 15 }?.images.first?.bytes)
        try await render(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation.png")
        )
        // The composer (footplate-ios-xb4g): the field with the plus and
        // the arrow under it in one box, empty, with a picture picked and
        // with words, each light and dark. The field reads the model's
        // draft as its screen appears, so the words stand before a new one.
        let empty = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("composer-empty.png")
        )
        try await shootAppearances(of: empty, named: "composer-empty", in: dir)
        conversation.attach(bytes: shedPNG, name: "shed.png", yard: "", with: "yardmaster")
        let pickDeadline = ContinuousClock.now + .seconds(10)
        while conversation.state.attached.count < 1, ContinuousClock.now <= pickDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.attached.map(\.name), ["shed.jpg"])
        // Draw the updated window before changing appearance so the
        // attached-state image records the settled composer.
        try snapshot(empty, to: dir.appendingPathComponent("composer-attached.png"))
        try await shootAppearances(of: empty, named: "composer-attached", in: dir)
        // Three pictures picked at once (footplate-ios-377n): three
        // thumbnails in the order picked, each with its own cross.
        func wall(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> Data {
            UIGraphicsImageRenderer(size: CGSize(width: 480, height: 320), format: shedFormat).pngData { context in
                UIColor(red: red, green: green, blue: blue, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 480, height: 320))
                UIColor(red: 0.92, green: 0.85, blue: 0.75, alpha: 1).setFill()
                context.fill(CGRect(x: 140, y: 60, width: 200, height: 200))
            }
        }
        conversation.attach(bytes: wall(0.18, 0.42, 0.36), name: "photo 2", yard: "", with: "yardmaster")
        conversation.attach(bytes: wall(0.20, 0.28, 0.50), name: "photo 3", yard: "", with: "yardmaster")
        while conversation.state.attached.count < 3, ContinuousClock.now <= pickDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.attached.map(\.name), ["shed.jpg", "photo 2.jpg", "photo 3.jpg"])
        try snapshot(empty, to: dir.appendingPathComponent("composer-attached-three.png"))
        try await shootAppearances(of: empty, named: "composer-attached-three", in: dir)
        empty.isHidden = true
        for picture in conversation.state.attached { conversation.removeAttach(id: picture.id) }
        XCTAssertTrue(conversation.state.attached.isEmpty)
        conversation.draft("Land it tonight.")
        let words = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("composer-text.png")
        )
        try await shootAppearances(of: words, named: "composer-text", in: dir)
        words.isHidden = true
        conversation.draft("")
        // A recording (footplate-ios-tedd): the strip stands where the plus and
        // the microphone were, with the cross, the sound and the stop, and the
        // words heard so far are written into the field.
        await conversation.dictate()
        XCTAssertEqual(conversation.state.dictation.recording, .listening)
        for level in [0.08, 0.2, 0.55, 0.4, 0.75, 0.5, 0.15, 0.3, 0.65, 0.5, 0.2, 0.35, 0.7, 0.45, 0.25, 0.6, 0.35, 0.1] {
            dictation.run.level(Float(level))
        }
        dictation.run.say("Land it tonight, and the shed after")
        let heardDeadline = ContinuousClock.now + .seconds(10)
        while conversation.state.draft != "Land it tonight, and the shed after" || conversation.levels.count < 18,
            ContinuousClock.now <= heardDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.draft, "Land it tonight, and the shed after")
        let recording = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("composer-recording.png")
        )
        try await shootAppearances(of: recording, named: "composer-recording", in: dir)
        recording.isHidden = true
        conversation.cancelDictation()
        XCTAssertEqual(conversation.state.draft, "")
        // The speech consent refused: no microphone, and the line names which
        // consent it was, with the way to Settings.
        dictation.current = DictationStanding(onDevice: true, speech: .denied, microphone: .granted)
        let refused = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("composer-refused.png")
        )
        XCTAssertEqual(conversation.state.dictation.line, refusalWords(.speechDenied))
        try await shootAppearances(of: refused, named: "composer-refused", in: dir)
        refused.isHidden = true
        conversation.leave()
        try await render(YardSwitchView(state: inbox.state), scene: scene, to: dir.appendingPathComponent("switch.png"))
        // The rows at the largest text size and at an accessibility one:
        // each as tall as its two lines, none drawn into the next.
        try await render(
            YardSwitchView(state: inbox.state).environment(\.dynamicTypeSize, .xxxLarge),
            scene: scene, to: dir.appendingPathComponent("switch-xxxl.png")
        )
        try await render(
            YardSwitchView(state: inbox.state).environment(\.dynamicTypeSize, .accessibility3),
            scene: scene, to: dir.appendingPathComponent("switch-ax.png")
        )
    }

    /// A conversation naming bead ids (footplate-ios-ah48): a known
    /// id and a yard-confirmed closed one chip, while a bare suffix, a
    /// code span and a link stand as they are.
    func testConversationWithChipsRenders() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T12:00:00Z")!
        // No inbox mail: the board's letters would stand in for the
        // page's where their seqs meet.
        var quiet = loaded()
        quiet.inbox = Inbox()
        home.up(quiet)
        home.pages["yardmaster|0"] = Page(letters: [
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "Landed yd-old this morning; yd-links moves next. The list is at https://yard.example/links, and the old `yd-map` row stands as it was."),
            Letter(seq: 14, at: "2026-10-08T09:31:00Z", from: "jo", to: "yardmaster", text: "Reading it now. The relief arrives at bay w311."),
        ], more: false)

        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! })
        conversation.open(yard: "", with: "yardmaster")
        let deadline = ContinuousClock.now + .seconds(10)
        while conversation.state.letters.count < 2
            || !conversation.state.knownBeads.isSuperset(of: ["yd-links", "yd-old"]),
            ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.letters.count, 2)
        // yd-map is known from the open asks, unnamed; the beads of those asks
        // are read for their cards, and yd-old is asked once.
        XCTAssertEqual(conversation.state.knownBeads, ["yd-links", "yd-map", "yd-old"])
        XCTAssertEqual(home.beadAsked.filter { $0 == "yd-old" }, ["yd-old"])

        let dir = ProcessInfo.processInfo.environment["CREW_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("crew-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let nav = Nav()
        let pairer = Pairer(edge: try fake.edge(), records: records)
        let line = LineModel(
            followers: { ["": home] }, records: records, pairer: pairer,
            nav: nav, conversation: conversation, origins: { _ in "https://edge.example" },
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        try await render(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-chips.png")
        )
        conversation.leave()
    }

    /// A conversation with a party of a linked yard (footplate-ios-8mhz,
    /// footplate-ios-s70v): the party's letter is read from the page, the
    /// person replies through the field, and the yard's `mail` event with
    /// `to_peer` draws the reply in its bubble. The Crew list holds the
    /// conversation's row, and its tap makes the conversation Chat's, under the
    /// party's address.
    func testAReplyToALinkedYardsPartyIsSentAndShownInTheConversation() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let nav = Nav(records: records)
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T12:00:00Z")!
        let pairer = Pairer(edge: try fake.edge(), records: records)
        let inbox = InboxModel(
            pairer: pairer, records: records, followers: { ["": home] },
            mailroom: mailroom, nav: nav, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! })
        let line = LineModel(
            followers: { ["": home] }, records: records, pairer: pairer,
            nav: nav, conversation: conversation, origins: { _ in "https://edge.example" },
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        let notifier = Notifier(mailroom: mailroom, records: records, allowed: { true }, tell: { _ in })
        // The party's letter is in the inbox, as the yard keeps mail
        // from `<name>@<peer>`, and is what the page holds.
        let party = Letter(
            seq: 30, at: "2026-10-08T09:30:00Z", from: "clerk@north", to: "jo",
            text: "The ledger closes at noon. Is yours shut?", read: true
        )
        var read = loaded()
        read.inbox.mail.append(party)
        home.up(read)
        home.pages["clerk@north|0"] = Page(letters: [party], more: false)

        let dir = try shotsDirectory()
        let deadline = ContinuousClock.now + .seconds(10)
        while inbox.state.rows.isEmpty, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        conversation.open(yard: "", with: "clerk@north")
        while conversation.state.letters.isEmpty, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.letters.map(\.mine), [false])
        conversation.draft("Ours is shut. Is the ledger closed?")
        await conversation.send()
        XCTAssertEqual(home.sent.map { $0.0 }, ["clerk@north"])
        XCTAssertEqual(home.sent.map { $0.1 }, ["Ours is shut. Is the ledger closed?"])
        XCTAssertNil(conversation.state.error, "the send was not refused")
        XCTAssertEqual(conversation.state.draft, "")
        // The yard tells of the sent letter with the recipient split
        // between `to` and `to_peer`.
        home.event(Event(
            seq: 152, kind: "mail", actor: "jo", at: "2026-10-08T09:33:00Z", bead: "",
            data: [
                "to": .string("clerk"), "to_peer": .string("north"),
                "text": .string("Ours is shut. Is the ledger closed?"), "id": .string("m-1"),
            ]
        ))
        while conversation.state.letters.count < 2, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.title, "clerk@north")
        XCTAssertEqual(conversation.state.letters.map(\.mine), [false, true])
        XCTAssertEqual(home.asked.map { "\($0.0)|\($0.1)" }, ["clerk@north|0"], "the letter came by the stream, not by a page read")
        XCTAssertTrue(inbox.state.rows.contains { $0.name == "clerk@north" && $0.line == "Ours is shut. Is the ledger closed?" })

        await notifier.refresh()
        try await render(CrewScreen(model: inbox, notifier: notifier), scene: scene, to: dir.appendingPathComponent("inbox-linked-yard.png"))
        inbox.open("clerk@north")
        XCTAssertEqual(records.kept.lastWith, ["": "clerk@north"])
        XCTAssertEqual(inbox.state.chat?.route, ConversationRoute(yard: "", with: "clerk@north"))
        let chat = ChatScreen(inbox: inbox, nav: nav, conversation: conversation, line: line)
        let light = try await renderWindow(
            chat, scene: scene, style: .light, to: dir.appendingPathComponent("conversation-mailpeer-sent-light.png")
        )
        defer { light.isHidden = true }
        let dark = try await renderWindow(
            chat, scene: scene, style: .dark, to: dir.appendingPathComponent("conversation-mailpeer-sent-dark.png")
        )
        defer { dark.isHidden = true }
        conversation.leave()
    }

    /// Letters drawn by their Markdown (footplate-ios-qzxm): mckean's
    /// Snowflake message, whose code block holds one long line, stands
    /// the width of the conversation, scrolls sideways and does not wrap.
    func testAMessageWithACodeBlockDrawsItScrollingSideways() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let (conversation, line) = try await openConversation([
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: MarkdownFixture.snowflake),
        ])
        let dir = try shotsDirectory()
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-markdown.png")
        )
        defer { window.isHidden = true }
        let blocks = horizontalScrolls(in: window)
        XCTAssertEqual(blocks.count, 1, "the one code block scrolls")
        let code = try XCTUnwrap(blocks.first)
        // The long line is one line, a screen wide many times over.
        XCTAssertGreaterThan(code.contentSize.width, 4 * code.bounds.width)
        XCTAssertEqual(code.convert(code.bounds, to: window).width, 402 - 2 * 16, accuracy: 1)
        try await shootAppearances(of: window, named: "conversation-markdown", in: dir)
        // Scrolled to the end of the long line.
        code.contentOffset.x = code.contentSize.width - code.bounds.width
        try await Task.sleep(for: .milliseconds(300))
        try await shootAppearances(of: window, named: "conversation-markdown-scrolled", in: dir)
        conversation.leave()
    }

    /// An open ask a letter names stands under it (footplate-ios-rsgt): the
    /// crew's letter naming two, one by its bead and one a secret ask; the
    /// person's own naming one of them again, with no second card; and a letter
    /// that names none, with none. One the yard will take the default of stands with the
    /// line that says what the yard will do, in place of that it waits
    /// (footplate-ios-hndz).
    func testALetterNamingAnOpenAskStandsWithItsPreview() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let secret = OpenAsk(
            bead: "yd-gate", ask: 9,
            question: "yardmaster needs the GitHub token to open the pull request\nIt is kept in the yard's secret store.",
            asker: "yardmaster", since: "2026-10-08T09:41:00Z",
            secret: Secret(source: "github", env: ["GITHUB_TOKEN"], line: "The GitHub token the pull request is opened with")
        )
        let ring = OpenAsk(
            bead: "yd-ring", beadTitle: "Rings on the board", ask: 12,
            question: "Which ring colour for a late train?\nThe board shows a ring round a late train.",
            asker: "yardmaster", since: "2026-10-08T10:00:00Z", default: [2], defaultAt: "2026-10-08T13:00:00Z"
        )
        let (conversation, line) = try await openConversation([
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "The shed is painted. Shall I land it?"),
            Letter(seq: 14, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "I put the link move to you as a card (ask 3 on yd-links), and the token for the pull request is ask 9."),
            Letter(seq: 15, at: "2026-10-08T09:32:00Z", from: "jo", to: "yardmaster", text: "Is ask 3 still open?"),
            Letter(seq: 16, at: "2026-10-08T09:33:00Z", from: "yardmaster", to: "jo", text: "The ring colour is ask 12 on yd-ring. It has a default, so I go on with it if you do not answer."),
        ], moreAsks: [secret, ring])
        XCTAssertEqual(conversation.state.letters.map { $0.asks.map(\.id) }, [[], ["yd-links 3", "yd-gate 9"], [], ["yd-ring 12"]])
        XCTAssertEqual(
            conversation.state.letters[1].asks.compactMap(\.preview).map(\.head),
            ["Waiting on you · ask 3 · asked 7m", "Waiting on you · secret ask 9 · asked 2h"]
        )
        XCTAssertEqual(conversation.state.letters[3].asks.compactMap(\.preview).map(\.head), ["ask 12 · asked 2h"])
        XCTAssertEqual(conversation.state.letters[3].asks.compactMap(\.preview).map(\.defaultLine), ["No answer by 13:00: takes 2"])
        let dir = try shotsDirectory()
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-ask-previews.png")
        )
        defer { window.isHidden = true }
        try await shootAppearances(of: window, named: "conversation-ask-previews", in: dir)
        conversation.leave()
    }

    /// Inline ask cards in a conversation (footplate-ios-8k58): light and dark
    /// iPhone shots of a plain ask (with recommended mark and default line),
    /// a picture-tile ask, a several-pick ask, a folded 6-option ask, answered
    /// and taken states, a run and a weighty card no letter names, and the
    /// kinds that keep their preview with Open card.
    func testInlineAskCardsRenderInLightAndDark() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let dir = try shotsDirectory()

        let swatchFormat = UIGraphicsImageRendererFormat()
        swatchFormat.scale = 1
        func tilePNG(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, accent: UIColor) -> Data {
            UIGraphicsImageRenderer(size: CGSize(width: 240, height: 180), format: swatchFormat).pngData { ctx in
                UIColor(red: r, green: g, blue: b, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
                accent.setFill()
                ctx.fill(CGRect(x: 24, y: 24, width: 192, height: 32))
                UIColor(white: 1, alpha: 0.25).setFill()
                ctx.fill(CGRect(x: 24, y: 74, width: 140, height: 18))
                ctx.fill(CGRect(x: 24, y: 104, width: 180, height: 18))
            }
        }
        let duskPNG = tilePNG(0.11, 0.12, 0.14, accent: UIColor(red: 0.83, green: 0.38, blue: 0.18, alpha: 1))
        let slatePNG = tilePNG(0.16, 0.20, 0.24, accent: UIColor(red: 0.30, green: 0.76, blue: 0.54, alpha: 1))
        let duskHash = sha256Hex(duskPNG)
        let slateHash = sha256Hex(slatePNG)

        // 1. Plain ask with recommended mark, why and default line.
        do {
            let plainAsk = BeadAsk(
                ask: 3, to: "jo", asker: "yardmaster", since: "2026-10-08T11:53:00Z",
                question: "Land the departures cache today, or after Friday's release?",
                options: [
                    AskOption(label: "Land it today", consequence: "the cache reaches main tonight"),
                    AskOption(label: "After Friday", consequence: "waits until the release is out"),
                    AskOption(label: "You decide", consequence: "leave it to yardmaster"),
                ],
                recommend: 1, why: "review found nothing to change", state: "open",
                default: [2], defaultAt: "2026-10-08T15:00:00Z"
            )
            let (conversation, line) = try await openConversation(
                [Letter(seq: 20, at: "2026-10-08T11:54:00Z", from: "yardmaster", to: "jo", text: "yd-4k2m passed review. I put the timing to you in ask 3 on yd-4k2m.")],
                moreAsks: [OpenAsk(bead: "yd-4k2m", ask: 3, question: plainAsk.question, asker: "yardmaster", since: plainAsk.since, default: [2], defaultAt: plainAsk.defaultAt)],
                prepare: { home in
                    home.beadRefuse = nil
                    home.beads["yd-4k2m"] = Bead(id: "yd-4k2m", title: "Departures cache", asks: [plainAsk])
                }
            )
            let deadline = ContinuousClock.now + .seconds(10)
            while conversation.state.letters.first?.asks.first?.cardState == nil, ContinuousClock.now <= deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(conversation.state.letters[0].asks[0].cardState?.options.count, 3)
            XCTAssertEqual(conversation.state.letters[0].asks[0].cardState?.defaultLine, "No answer by 15:00: takes 2 · After Friday")
            conversation.chooseInline(bead: "yd-4k2m", ask: 3, option: 1)
            let window = try await renderWindow(
                ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
                scene: scene, to: dir.appendingPathComponent("inline-ask-plain.png")
            )
            defer { window.isHidden = true }
            try await shootAppearances(of: window, named: "inline-ask-plain", in: dir)
            conversation.leave()
        }

        // 2. Picture ask (2-column picture tiles + trailing You decide).
        do {
            let picAsk = BeadAsk(
                ask: 12, to: "jo", asker: "yardmaster", since: "2026-10-08T11:40:00Z",
                question: "Which departure board treatment?",
                options: [
                    AskOption(label: "Dusk rust", consequence: "Matches the rail yard palette", file: BlobRef(hash: duskHash, kind: "image/png", bytes: Int64(duskPNG.count), name: "dusk.png")),
                    AskOption(label: "Slate signal", consequence: "Cooler surface with signal bar", file: BlobRef(hash: slateHash, kind: "image/png", bytes: Int64(slatePNG.count), name: "slate.png")),
                    AskOption(label: "You decide"),
                ],
                recommend: 1, state: "open"
            )
            let (conversation, line) = try await openConversation(
                [Letter(seq: 21, at: "2026-10-08T11:41:00Z", from: "yardmaster", to: "jo", text: "Two board mockups are ready in ask 12 on yd-board.")],
                moreAsks: [OpenAsk(bead: "yd-board", ask: 12, question: picAsk.question, asker: "yardmaster", since: picAsk.since)],
                prepare: { home in
                    home.beadRefuse = nil
                    home.blobs[duskHash] = duskPNG
                    home.blobs[slateHash] = slatePNG
                    home.beads["yd-board"] = Bead(id: "yd-board", title: "Board treatment", asks: [picAsk])
                }
            )
            let deadline = ContinuousClock.now + .seconds(10)
            while conversation.state.letters.first?.asks.first?.cardState?.options.first?.file?.picture?.bytes == nil,
                  ContinuousClock.now <= deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(conversation.state.letters[0].asks[0].cardState?.optionsLayout, .tiles)
            conversation.chooseInline(bead: "yd-board", ask: 12, option: 1)
            let window = try await renderWindow(
                ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
                scene: scene, to: dir.appendingPathComponent("inline-ask-picture.png")
            )
            defer { window.isHidden = true }
            try await shootAppearances(of: window, named: "inline-ask-picture", in: dir)
            conversation.leave()
        }

        // 3. Several-pick ask (checkboxes with recommended pre-ticked).
        do {
            let sevAsk = BeadAsk(
                ask: 15, to: "jo", asker: "yardmaster", since: "2026-10-08T11:30:00Z",
                question: "Which review findings go into this release?",
                options: [
                    AskOption(label: "The race in the queue", consequence: "blocks landing"),
                    AskOption(label: "The timetable padding", consequence: "small layout tidy"),
                    AskOption(label: "The slow simulator test", consequence: "saves a minute per gate"),
                    AskOption(label: "You decide"),
                ],
                recommend: 1, several: true, recommended: [1, 3], state: "open"
            )
            let (conversation, line) = try await openConversation(
                [Letter(seq: 22, at: "2026-10-08T11:31:00Z", from: "yardmaster", to: "jo", text: "Pick the findings to include in ask 15 on yd-find.")],
                moreAsks: [OpenAsk(bead: "yd-find", ask: 15, question: sevAsk.question, asker: "yardmaster", since: sevAsk.since)],
                prepare: { home in
                    home.beadRefuse = nil
                    home.beads["yd-find"] = Bead(id: "yd-find", title: "Findings", asks: [sevAsk])
                }
            )
            let deadline = ContinuousClock.now + .seconds(10)
            while conversation.state.letters.first?.asks.first?.cardState == nil, ContinuousClock.now <= deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(conversation.state.letters[0].asks[0].cardState?.ticked, [1, 3])
            let window = try await renderWindow(
                ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
                scene: scene, to: dir.appendingPathComponent("inline-ask-several.png")
            )
            defer { window.isHidden = true }
            try await shootAppearances(of: window, named: "inline-ask-several", in: dir)
            conversation.leave()
        }

        // 4. Folded ask (6 options -> shows first 4 and "Open").
        do {
            let longAsk = BeadAsk(
                ask: 16, to: "jo", asker: "yardmaster", since: "2026-10-08T11:20:00Z",
                question: "Which depot gets the new timetable flow first?",
                options: [
                    AskOption(label: "south-main"),
                    AskOption(label: "north-freight"),
                    AskOption(label: "west-siding"),
                    AskOption(label: "east-branch"),
                    AskOption(label: "harbour-loop"),
                    AskOption(label: "You decide"),
                ],
                recommend: 1, state: "open"
            )
            let (conversation, line) = try await openConversation(
                [Letter(seq: 23, at: "2026-10-08T11:21:00Z", from: "yardmaster", to: "jo", text: "Six depots are ready; choose one in ask 16 on yd-rollout.")],
                moreAsks: [OpenAsk(bead: "yd-rollout", ask: 16, question: longAsk.question, asker: "yardmaster", since: longAsk.since)],
                prepare: { home in
                    home.beadRefuse = nil
                    home.beads["yd-rollout"] = Bead(id: "yd-rollout", title: "Rollout", asks: [longAsk])
                }
            )
            let deadline = ContinuousClock.now + .seconds(10)
            while conversation.state.letters.first?.asks.first?.cardState == nil, ContinuousClock.now <= deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertEqual(conversation.state.letters[0].asks[0].cardState?.options.count, 6)
            let window = try await renderWindow(
                ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
                scene: scene, to: dir.appendingPathComponent("inline-ask-folded.png")
            )
            defer { window.isHidden = true }
            try await shootAppearances(of: window, named: "inline-ask-folded", in: dir)
            conversation.leave()
        }

        // 5. Answered, taken-by-default and taken-back inline cards (read-only).
        do {
            let answered = DecidedAsk(
                bead: "yd-4k2m", ask: 21, question: "Land the departures cache today, or after Friday's release?",
                asker: "yardmaster", since: "2026-10-08T10:00:00Z",
                state: "answered", option: 1, optionLabel: "Land it today"
            )
            let taken = DecidedAsk(
                bead: "yd-ring", ask: 22, question: "Which ring colour for a late train?",
                asker: "yardmaster", since: "2026-10-08T09:00:00Z",
                state: "answered", option: 2, optionLabel: "Amber",
                default: [2], defaultAt: "2026-10-08T11:00:00Z",
                byDefault: true, answeredAt: "2026-10-08T11:01:00Z"
            )
            let takenBack = DecidedAsk(
                bead: "yd-old", ask: 23, question: "Split the migration into two beads?",
                asker: "yardmaster", since: "2026-10-08T08:30:00Z",
                state: "taken back", by: "yardmaster"
            )
            let (conversation, line) = try await openConversation(
                [
                    Letter(seq: 24, at: "2026-10-08T10:05:00Z", from: "yardmaster", to: "jo", text: "Timing is in ask 21 on yd-4k2m."),
                    Letter(seq: 25, at: "2026-10-08T10:10:00Z", from: "yardmaster", to: "jo", text: "Ring colour was ask 22 on yd-ring, and the split was ask 23 on yd-old."),
                ],
                moreDecided: [answered, taken, takenBack],
                prepare: { home in home.beadRefuse = nil }
            )
            XCTAssertEqual(conversation.state.letters[0].asks[0].cardState?.done, "answered: Land it today")
            XCTAssertEqual(conversation.state.letters[1].asks[0].cardState?.taken?.line, "Taken by default at 11:01: 2 · Amber")
            XCTAssertEqual(conversation.state.letters[1].asks[1].cardState?.done, "taken back by yardmaster")
            let window = try await renderWindow(
                ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
                scene: scene, to: dir.appendingPathComponent("inline-ask-answered.png")
            )
            defer { window.isHidden = true }
            try await shootAppearances(of: window, named: "inline-ask-answered", in: dir)
            conversation.leave()
        }

        // 6. A put run card whole, with its follow-ons and file, a weighty card
        // whose number is typed back, and the kinds that keep Open card
        // (footplate-ios-317k): no letter names any of them.
        do {
            func row(_ bead: String, _ ask: Int64, _ at: String, _ question: String, _ change: (inout BeadAsk) -> Void) -> (OpenAsk, Bead) {
                var asked = BeadAsk(ask: ask, to: "jo", asker: "yardmaster", since: at, question: question, state: "open")
                change(&asked)
                let open = OpenAsk(
                    bead: bead, ask: ask, question: question, asker: "yardmaster", since: at, secret: asked.secret,
                    run: asked.run, identity: asked.identity, weight: asked.weight, follows: asked.follows, showsCode: asked.showsCode
                )
                return (open, Bead(id: bead, title: "Card", asks: [asked]))
            }
            let run = row("yd-cmd", 30, "2026-10-08T11:45:00Z", "Add the ledger source to this yard?") {
                $0.context = ["The ledger is read-only: nothing here writes to it."]
                $0.run = Run(
                    command: "yardr source add ledger.yaml", description: "Add a source to the yard",
                    files: [RunFile(name: "ledger.yaml", text: "name: ledger\n")]
                )
                $0.weight = [AskWeight(kind: "code", line: "runs a source's code on the yard")]
                $0.follows = [Follow(ask: 31, command: "yardr source test ledger", does: ["reads one page of the ledger"])]
            }
            let weighty = row("yd-trust", 32, "2026-10-08T11:50:00Z", "How far do we trust the north yard?") {
                $0.options = [
                    AskOption(label: "Read only", consequence: "it sees the board"),
                    AskOption(label: "Send mail", consequence: "its crew writes to ours"),
                ]
                $0.recommend = 1
                $0.weight = [AskWeight(kind: "trust", line: "lets another yard in")]
            }
            let kept = [
                row("yd-tok", 33, "2026-10-08T11:51:00Z", "What is the callback token?") {
                    $0.secret = Secret(source: "crm", env: ["CRM_TOKEN"], line: "the token the yard calls back with")
                },
                row("yd-code", 34, "2026-10-08T11:52:00Z", "Show the sign-in code?") { $0.showsCode = true },
                row("yd-who", 35, "2026-10-08T11:53:00Z", "Who is U024BE7LH on slack?") {
                    $0.identity = Identity(source: "slack", sender: "U024BE7LH")
                },
            ]
            let unlock = FakeUnlock()
            unlock.gateValue = .typeBack
            for (name, cards) in [("run", [run]), ("weighty", [weighty]), ("kept", kept)] {
                let (conversation, line) = try await openConversation(
                    [Letter(seq: 26, at: "2026-10-08T11:44:00Z", from: "yardmaster", to: "jo", text: "The ledger is next. The card for it is with you.")],
                    moreAsks: cards.map(\.0), unlock: unlock,
                    prepare: { home in
                        home.beadRefuse = nil
                        for (_, bead) in cards { home.beads[bead.id] = bead }
                    }
                )
                let ids = cards.map(\.0).map { "\($0.bead) \($0.ask)" }
                func put() -> [LetterAsk] { conversation.state.put.map(\.ask).filter { ids.contains($0.id) } }
                let deadline = ContinuousClock.now + .seconds(10)
                while name != "kept", put().first?.cardState == nil, ContinuousClock.now <= deadline {
                    try await Task.sleep(for: .milliseconds(10))
                }
                XCTAssertEqual(put().map(\.id), ids)
                XCTAssertEqual(put().compactMap(\.preview).count, name == "kept" ? 3 : 0)
                if name == "weighty" {
                    conversation.chooseInline(bead: "yd-trust", ask: 32, option: 1)
                    await conversation.pickInline(bead: "yd-trust", ask: 32)
                    XCTAssertEqual(put().first?.cardState?.error, "ask 32's number was not typed back, so nothing was done")
                }
                let window = try await renderWindow(
                    ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
                    scene: scene, to: dir.appendingPathComponent("inline-ask-\(name).png")
                )
                defer { window.isHidden = true }
                try await shootAppearances(of: window, named: "inline-ask-\(name)", in: dir)
                conversation.leave()
            }
        }
    }

    /// A letter's files are rows (footplate-ios-6frj): the crew's letter that
    /// carries `signal.mp4` and `figures.pdf` has a row each, of its name and
    /// size with a Save, and the person's own that carries `notes.txt` has
    /// its row inside the bubble. A Save under way says Fetching… on its row
    /// and the Save of every other waits; one the yard cannot answer says why
    /// under its row, and the others stand at rest.
    func testALetterCarryingFilesDrawsARowEachWithSave() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let video = BlobRef(hash: sha256Hex(Data("signal".utf8)), kind: "video/mp4", bytes: 2_990_000, name: "signal.mp4")
        let sheet = BlobRef(hash: sha256Hex(Data("figures".utf8)), kind: "application/pdf", bytes: 900, name: "figures.pdf")
        let notes = BlobRef(hash: sha256Hex(Data("notes".utf8)), kind: "text/plain", bytes: 1300, name: "notes.txt")
        var yard: FakeFollowed?
        let (conversation, line) = try await openConversation([
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "The signal is recorded, with the figures that go with it.", files: [video, sheet]),
            Letter(seq: 14, at: "2026-10-08T09:32:00Z", from: "jo", to: "yardmaster", text: "Thanks. My notes on it.", files: [notes]),
        ], prepare: { yard = $0 })
        let fake = try XCTUnwrap(yard)
        XCTAssertEqual(conversation.state.letters.map { $0.files.map(\.words) }, [
            ["signal.mp4, 2.9 MiB", "figures.pdf, 900 bytes"], ["notes.txt, 1 KiB"],
        ])
        let dir = try shotsDirectory()
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-files.png")
        )
        defer { window.isHidden = true }
        try await shootAppearances(of: window, named: "conversation-files", in: dir)
        // The video is being fetched: its row says so, and no Save goes.
        fake.holdNextBlob = true
        let saving = Task { await conversation.saveFile(video.hash) }
        let held = ContinuousClock.now + .seconds(10)
        while !fake.blobHeld, ContinuousClock.now <= held {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.letters[0].files.map(\.state), [.fetching, nil])
        try await shootAppearances(of: window, named: "conversation-files-fetching", in: dir)
        // The yard holds no such file any more: the words stand under its row.
        fake.releaseBlob(nil)
        let none = await saving.value
        XCTAssertNil(none)
        XCTAssertEqual(
            conversation.state.letters[0].files.map(\.state),
            [.failed("not saved: the yard no longer holds this file"), nil]
        )
        try await shootAppearances(of: window, named: "conversation-files-failed", in: dir)
        // At an accessibility text size a row's words and its Save share the
        // line as they can, and the reason under the row wraps.
        let large = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
                .environment(\.dynamicTypeSize, .accessibility2),
            scene: scene, to: dir.appendingPathComponent("conversation-files-ax.png")
        )
        defer { large.isHidden = true }
        conversation.leave()
    }

    /// The crew's letter is the width of the conversation on no surface,
    /// and the person's own is a bubble at the right, short of the left
    /// edge (footplate-ios-qzxm); each is drawn by its Markdown, and a
    /// bead's chip still chips in a list and not in code.
    func testTheCrewsLetterIsFullWidthAndThePersonsIsABubble() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let (conversation, line) = try await openConversation([
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: """
            ## What moved

            Two beads **landed**, in this order:

            - yd-links is in, and `yd-map` waits in review
            - _Checked_ against https://example.org/docs
              - the second pass reads *clean*
            1. Land the shed
            2. Tell the signalman
            """),
            Letter(seq: 14, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "Look at it with:\n\n```\nyardr bead show yd-links\n```"),
            Letter(seq: 15, at: "2026-10-08T09:32:00Z", from: "jo", to: "yardmaster", text: "Run this on the **Mac**:\n\n```sh\nyardr bead show yd-links --json | head -20\n```\n\nThen `land` it."),
        ])
        XCTAssertTrue(conversation.state.letters.map(\.mine) == [false, false, true])
        let dir = try shotsDirectory()
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-letters.png")
        )
        defer { window.isHidden = true }
        let blocks = horizontalScrolls(in: window).map { $0.convert($0.bounds, to: window) }.sorted { $0.minY < $1.minY }
        XCTAssertEqual(blocks.count, 2, "a code block in the crew's letter and one in the person's")
        guard blocks.count == 2 else { return }
        // The crew's: the width of the conversation, 16 points in from each side.
        XCTAssertEqual(blocks[0].minX, 16, accuracy: 1)
        XCTAssertEqual(blocks[0].maxX, 402 - 16, accuracy: 1)
        // The person's: inside a bubble at the right, 12 points in from its
        // edge, and short of the left by 60 points and the bubble's padding.
        XCTAssertEqual(blocks[1].maxX, 402 - 16 - 12, accuracy: 1)
        XCTAssertGreaterThanOrEqual(blocks[1].minX, 16 + 60 + 12 - 1)
        try await shootAppearances(of: window, named: "conversation-letters", in: dir)
        // At an accessibility text size the markers, the words and the code
        // grow together: the same letters, none standing on another.
        let large = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
                .environment(\.dynamicTypeSize, .accessibility2),
            scene: scene, to: dir.appendingPathComponent("conversation-letters-ax.png")
        )
        defer { large.isHidden = true }
        conversation.leave()
    }

    /// An older page stands above the reader, who stays on the letters they
    /// were reading (footplate-ios-sc5e): with the offset at the top, the
    /// distance from there to the end of the content is what it was once the
    /// older letters are in. One arrival at the top reads one page, leaving
    /// the top and coming back reads the next, and a letter arriving while
    /// the reader is up the thread moves them nowhere.
    func testAnOlderPageLeavesTheReaderOnTheirLetters() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        // Four pages: the newest 30 open, three older ones wait behind them.
        let thread: [Letter] = (1...120).map { (seq: Int) -> Letter in
            let mine = seq % 3 == 0
            let long = "the late train is in, the points are greased, and the night shift has the key to the shed until morning."
            let words: String = "Letter \(seq): " + (seq % 4 == 0 ? long : "all quiet.")
            return Letter(
                seq: Int64(seq), at: "2026-10-08T09:30:00Z",
                from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo", text: words
            )
        }
        func page(before: Int64) -> Page {
            let older = before > 0 ? thread.filter { $0.seq < before } : thread
            let slice = Array(older.suffix(30))
            return Page(letters: slice, more: older.count > slice.count)
        }
        var yard: FakeFollowed?
        let (conversation, line) = try await openConversation(page(before: 0).letters, boardAsks: false, prepare: { home in
            yard = home
            for before: Int64 in [0, 91, 61, 31] { home.pages["yardmaster|\(before)"] = page(before: before) }
        })
        let home = try XCTUnwrap(yard)
        let dir = try shotsDirectory()
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-older-page-foot.png")
        )
        defer { window.isHidden = true }
        let scroll = try XCTUnwrap(verticalScroll(in: window), "the conversation's scroll view")
        let top = -scroll.adjustedContentInset.top
        // The foot as the screen counts it: within the last row's padding.
        try await waitFor("the first page at its foot") {
            let foot = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
            return scroll.contentSize.height > scroll.bounds.height && scroll.contentOffset.y >= foot - 64
        }
        // The screen has heard it is at the foot, so the top is an arrival.
        try await Task.sleep(for: .milliseconds(200))

        // Every offset written while the pages load lies within the content
        // the scroll view knows of at that moment. A shift written before it
        // has the grown size is beyond its foot, and under a dragging finger
        // UIKit's pan rubber-bands it back from there, some 570 points.
        var beyond: [CGFloat] = []
        let watching = scroll.observe(\.contentOffset) { view, _ in
            MainActor.assumeIsolated {
                let foot = view.contentSize.height - view.bounds.height + view.adjustedContentInset.bottom
                if view.contentOffset.y > foot + 1 { beyond.append(view.contentOffset.y - foot) }
            }
        }

        for count in [60, 90] {
            // Away from the top first, so that coming to it is an arrival; from
            // the foot it is one already.
            if count > 60 {
                scroll.contentOffset.y = top + 400
                try await Task.sleep(for: .milliseconds(200))
            }
            scroll.contentOffset.y = top
            let height = scroll.contentSize.height
            let toEnd = height - top
            try snapshot(window, to: dir.appendingPathComponent("conversation-older-page-\(count)-before.png"))
            try await waitFor("\(count) letters") { conversation.state.letters.count == count }
            try await waitFor("the older page laid out") { scroll.contentSize.height > height + 100 }
            try await Task.sleep(for: .milliseconds(400))
            try snapshot(window, to: dir.appendingPathComponent("conversation-older-page-\(count)-after.png"))
            XCTAssertEqual(conversation.state.letters.count, count, "one arrival at the top reads one page")
            XCTAssertEqual(
                scroll.contentSize.height - scroll.contentOffset.y, toEnd, accuracy: 2,
                "with \(count) letters in, the reader stays on the letters they were reading"
            )
        }
        watching.invalidate()
        XCTAssertEqual(beyond, [], "nothing is written before the scroll view knows the grown content")
        XCTAssertEqual(home.asked.map(\.1), [0, 91, 61])

        // A letter arriving at the foot moves a reader who is up the thread
        // nowhere: only an older page does.
        let at = scroll.contentOffset.y
        var later = loaded()
        later.asks.open = []
        later.head += 1
        later.inbox = Inbox(mail: [
            Letter(seq: 121, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "Letter 121: the first train is out."),
        ])
        home.up(later)
        try await waitFor("the new letter") { conversation.state.letters.last?.seq == 121 }
        // Past the time a followed letter is scrolled to.
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(scroll.contentOffset.y, at, accuracy: 2, "a letter arriving moves a reader up the thread nowhere")

        // Their own letter is still followed to the foot, from where the page
        // left them.
        later.head += 1
        later.inbox.mail.append(Letter(seq: 122, at: "2026-10-08T09:32:00Z", from: "jo", to: "yardmaster", text: "Letter 122: seen."))
        home.up(later)
        try await waitFor("their own letter followed to the foot") {
            scroll.contentOffset.y >= scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom - 64
        }
        conversation.leave()
    }

    private func waitFor(_ what: String, _ match: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !match() {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what)")
                throw TestTimeout(what: what)
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// A conversation with the yardmaster holding `letters`, open and read,
    /// on a board that holds `moreAsks` open beside the fixture's own, which
    /// `boardAsks` false leaves out;
    /// `prepare` is handed the fake yard before the conversation opens.
    private func openConversation(
        _ letters: [Letter], moreAsks: [OpenAsk] = [], moreDecided: [DecidedAsk] = [], boardAsks: Bool = true,
        unlock: any UnlockPrompt = FakeUnlock(), prepare: (FakeFollowed) -> Void = { _ in }
    ) async throws -> (ConversationModel, LineModel) {
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T12:00:00Z")!
        // No inbox mail: the board's letters would stand in for the
        // page's where their seqs meet.
        var quiet = loaded()
        quiet.inbox = Inbox()
        if !boardAsks { quiet.asks.open = [] }
        quiet.asks.open += moreAsks
        quiet.asks.decided = (quiet.asks.decided ?? []) + moreDecided
        home.up(quiet)
        home.pages["yardmaster|0"] = Page(letters: letters, more: false)
        // The yard knows no bead by the id-shaped words of a message
        // (read-only, ORGNAME-ACCOUNTNAME), as a real yard says.
        home.beadRefuse = ApiError.refused(code: "no_bead", message: "no such bead")
        prepare(home)
        let picturesDir = FileManager.default.temporaryDirectory.appendingPathComponent("crew-ask-pics-\(UUID().uuidString)")
        let pictures = Pictures(directory: picturesDir)
        let conversation = ConversationModel(mailroom: mailroom, pictures: pictures, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }, unlock: unlock)
        let line = LineModel(
            followers: { ["": home] }, records: records, pairer: Pairer(edge: try fake.edge(), records: records),
            nav: Nav(), conversation: conversation, origins: { _ in "https://edge.example" },
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        conversation.open(yard: "", with: "yardmaster")
        let named: Set<String> = boardAsks ? ["yd-links", "yd-map"] : []
        let deadline = ContinuousClock.now + .seconds(10)
        while conversation.state.letters.count < letters.count
            || !conversation.state.knownBeads.isSuperset(of: named),
            ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.letters.count, letters.count)
        return (conversation, line)
    }

    private func shotsDirectory() throws -> URL {
        let dir = ProcessInfo.processInfo.environment["CREW_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("crew-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// The scroll views that scroll sideways: the code blocks, which are
    /// short, beside the conversation's own, which fills the window, and
    /// the field's text view.
    private func horizontalScrolls(in view: UIView) -> [UIScrollView] {
        var found = view.subviews.flatMap { horizontalScrolls(in: $0) }
        if let scroll = view as? UIScrollView, !(scroll is UITextView), scroll.bounds.height < 400 { found.append(scroll) }
        return found
    }

    /// The list's own scroll view: the one that fills the window.
    private func verticalScroll(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView, !(scroll is UITextView), scroll.bounds.height > 400 { return scroll }
        for subview in view.subviews {
            if let found = verticalScroll(in: subview) { return found }
        }
        return nil
    }

    /// The window drawn light and then dark, as `<name>-light.png` and
    /// `<name>-dark.png`, whatever the simulator is set to.
    private func shootAppearances(of window: UIWindow, named name: String, in dir: URL) async throws {
        for (style, word) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
            window.overrideUserInterfaceStyle = style
            try await Task.sleep(for: .milliseconds(400))
            try snapshot(window, to: dir.appendingPathComponent("\(name)-\(word).png"))
        }
        window.overrideUserInterfaceStyle = .unspecified
    }

    /// The window as it stands, written as a PNG.
    private func snapshot(_ window: UIWindow, to file: URL) throws {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        try png.write(to: file)
        XCTAssertGreaterThan(png.count, 10000, "the rendered screen looks blank")
    }

    /// A chip's tap (footplate-ios-f9qs): the bead's card as a sheet
    /// over the chat, with Open on the line under it, the tab left on
    /// the crew and nothing pushed.
    func testConversationBeadSheetRenders() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T12:00:00Z")!
        var quiet = loaded()
        quiet.inbox = Inbox()
        home.up(quiet)
        home.pages["yardmaster|0"] = Page(letters: [
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "The release yd-train leaves nightly with what is green."),
            Letter(seq: 14, at: "2026-10-08T09:31:00Z", from: "jo", to: "yardmaster", text: "Reading it now."),
        ], more: false)
        home.board = try cannedBoard()
        home.beads["yd-train"] = trainBead()

        let nav = Nav()
        let pairer = Pairer(edge: try fake.edge(), records: records)
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! })
        let line = LineModel(
            followers: { ["": home] }, records: records, pairer: pairer,
            nav: nav, conversation: conversation, origins: { _ in "https://edge.example" },
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        conversation.open(yard: "", with: "yardmaster")
        let observersBeforeLine = home.observerCount
        line.open(yard: "")
        let deadline = ContinuousClock.now + .seconds(10)
        while conversation.state.letters.count < 2
            || !conversation.state.knownBeads.contains("yd-train")
            || !line.state.read,
            ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.letters.count, 2)
        XCTAssertTrue(conversation.state.knownBeads.contains("yd-train"))
        XCTAssertTrue(line.state.read)
        // The tap, as Chat's chip closure does it.
        let route = BeadRoute(yard: "", bead: "yd-train")
        line.peekBead("yd-train")
        conversation.openBead("yd-train")
        while line.card(for: route)?.details.read != true, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.sheet, route)
        XCTAssertEqual(nav.place, .chat)
        XCTAssertTrue(nav.linesPath.isEmpty)
        XCTAssertEqual(home.observerCount, observersBeforeLine + 1)

        let dir = ProcessInfo.processInfo.environment["CREW_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("crew-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let window = try await renderWindow(
            ConversationScreen(
                model: conversation, line: line, yard: "", with: "yardmaster",
                openPage: { _ in XCTFail("the train is no page, and its card stays in the sheet") },
                beadSheetDismissed: { if nav.place != .lines { line.leave() } }
            ),
            scene: scene, to: dir.appendingPathComponent("conversation-sheet.png")
        )
        defer { window.isHidden = true }
        window.isHidden = true
        home.beads["yd-train"] = Bead(id: "yd-train", title: "Release train", asks: [
            BeadAsk(ask: 40014, to: "jo", since: "2026-10-08T11:58:00Z",
                    question: "Run the release train?\nThe command is on the card.",
                    state: "open", run: Run(command: "yardr doctor")),
        ])
        line.peekBead("yd-train")
        let askDeadline = ContinuousClock.now + .seconds(10)
        while line.card(for: route)?.details.asks.isEmpty != false, ContinuousClock.now <= askDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(line.card(for: route)?.details.asks.first?.head, "Waiting on you · run ask 40014 · asked 2m")
        let askWindow = try await renderWindow(
            ConversationScreen(
                model: conversation, line: line, yard: "", with: "yardmaster",
                openAsk: { nav.showDecision(yard: "", bead: $0, ask: $1) },
                beadSheetDismissed: { if nav.place != .lines { line.leave() } }
            ), scene: scene, to: dir.appendingPathComponent("conversation-sheet-open-ask.png")
        )
        try await shootAppearances(of: askWindow, named: "conversation-sheet-open-ask", in: dir)
        defer { askWindow.isHidden = true }
        conversation.closeBeadSheet()
        let dismissDeadline = ContinuousClock.now + .seconds(3)
        while home.observerCount > observersBeforeLine, ContinuousClock.now <= dismissDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(home.observerCount, observersBeforeLine, "dismissing the sheet releases its line observer")
        conversation.leave()
        line.leave()
        askWindow.isHidden = true

        // A page chip is the Pages place's: the sheet hands the page off as
        // the crew screen does, shutting for it, and the tab opens on the
        // page over its list. The models are its own, as a hidden test
        // window neither guarantees disappearance nor preserves a presented
        // sheet for the next window.
        var page = publishedPage()
        page.id = "yd-train"
        home.beads["yd-train"] = page
        home.publishedPages = [PageRow(id: "yd-train", originator: "jo")]
        let pageNav = Nav()
        let pageConversation = ConversationModel(mailroom: mailroom, now: { now })
        let pageLine = LineModel(
            followers: { ["": home] }, records: records, pairer: pairer,
            nav: pageNav, conversation: pageConversation, origins: { _ in fake.origin }, now: { now }
        )
        pageConversation.open(yard: "", with: "yardmaster")
        pageLine.open(yard: "")
        pageLine.peekBead("yd-train")
        pageConversation.openBead("yd-train")
        let pageDeadline = ContinuousClock.now + .seconds(10)
        while pageLine.card(for: route)?.details.page != true, ContinuousClock.now <= pageDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(pageLine.card(for: route)?.details.page == true)
        let pageWindow = try await renderWindow(
            ConversationScreen(
                model: pageConversation, line: pageLine, yard: "", with: "yardmaster",
                openPage: { opened in
                    pageConversation.closeBeadSheet()
                    pageNav.showPage(yard: opened.yard, bead: opened.bead)
                }
            ),
            scene: scene, to: dir.appendingPathComponent("conversation-sheet-page-handoff.png")
        )
        defer { pageWindow.isHidden = true }
        while pageNav.place != .pages, ContinuousClock.now <= pageDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(pageNav.place, .pages)
        XCTAssertEqual(pageNav.pagesPath, [.page(PageRoute(yard: "", bead: "yd-train"))])
        XCTAssertNil(pageConversation.state.sheet, "the sheet shut for the page")
        XCTAssertTrue(pageNav.linesPath.isEmpty, "nothing is pushed on the lines stack")
        pageConversation.leave()
        pageLine.leave()
    }

    /// The yard drawer with the edge's own yard and a yard of its own
    /// beside it, the second called by its address (footplate-ios-hj6s).
    func testYardSwitchNamesAYardOfItsOwnByItsAddress() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        let plantime = "workshop-mini.tail1a2b3c.ts.net:8446"
        records.keepYard(PairedYard(
            name: plantime, yard: "plantime", user: "jo", device: "phone", token: "yardr-dev-plantime-1",
            origin: "https://workshop-mini.tail1a2b3c.ts.net:8446"
        ))
        records.select("")
        let home = FakeFollowed()
        let own = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home, plantime: own])
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records), records: records,
            followers: { ["": home, plantime: own] },
            mailroom: mailroom, nav: Nav()
        )
        home.up(loaded())
        var ownLoaded = loaded()
        ownLoaded.me = Me(user: "jo", saidBy: "phone", yard: "plantime")
        ownLoaded.asks = OpenQueue(open: [OpenAsk(bead: "pt-shift", ask: 2, question: "Publish the shift?", asker: "yardmaster")], decided: [])
        own.up(ownLoaded)

        let deadline = ContinuousClock.now + .seconds(10)
        while inbox.state.yards.contains(where: { $0.waiting == nil }), ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(inbox.state.yards.map(\.title), ["south", plantime])
        XCTAssertEqual(inbox.state.yards.map(\.waiting), ["2 to decide", "1 to decide"])

        let dir = ProcessInfo.processInfo.environment["CREW_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("crew-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try await render(YardSwitchView(state: inbox.state), scene: scene, to: dir.appendingPathComponent("switch-own-address.png"))
        // A host and its port are long: at the largest text size the
        // name loses its middle and keeps the port.
        try await render(
            YardSwitchView(state: inbox.state).environment(\.dynamicTypeSize, .xxxLarge),
            scene: scene, to: dir.appendingPathComponent("switch-own-address-xxxl.png")
        )
    }

    /// The yard drawer with the account's own yard and one of another
    /// account's it is a member of, which says so beside its name
    /// (footplate-ios-n0vs), and the Shell cards row of the operator's
    /// device (footplate-ios-m49h).
    func testYardSwitchSaysWhoseYardAMemberYardIs() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.keepYard(PairedYard(name: "alice/lab", yard: "lab", user: "joe", device: "phone", token: "yardr-dev-lab-1"))
        records.select("")
        let home = FakeFollowed()
        let lab = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home, "alice/lab": lab])
        let unlock = FakeUnlock()
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records), records: records,
            followers: { ["": home, "alice/lab": lab] },
            mailroom: mailroom, nav: Nav(), unlock: unlock
        )
        var homeLoaded = loaded()
        homeLoaded.settings = Settings(operator: "jo", shellCards: "false")
        home.up(homeLoaded)
        var labLoaded = loaded()
        labLoaded.me = Me(user: "joe", saidBy: "phone", yard: "lab")
        labLoaded.asks = OpenQueue(open: [OpenAsk(bead: "al-shift", ask: 2, question: "Publish the shift?", asker: "yardmaster")], decided: [])
        labLoaded.settings = Settings(operator: "alice")
        lab.up(labLoaded)

        let deadline = ContinuousClock.now + .seconds(10)
        while inbox.state.yards.contains(where: { $0.waiting == nil }), ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(inbox.state.yards.map(\.title), ["south", "lab — member of alice's yard"])
        XCTAssertEqual(inbox.state.yards.map(\.waiting), ["2 to decide", "1 to decide"])

        let dir = ProcessInfo.processInfo.environment["CREW_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("crew-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try await render(YardSwitchView(state: inbox.state), scene: scene, to: dir.appendingPathComponent("switch-member.png"))
        let phone = CGSize(width: 402, height: 874)
        func shoot(_ name: String) async throws {
            for (style, word) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
                try await renderScreenshot(
                    YardSwitchView(state: inbox.state), scene: scene, size: phone, style: style,
                    to: dir.appendingPathComponent("switch-shell-cards-\(name)-\(word).png")
                )
            }
        }
        // The operator sees the switch off, then on only after the unlock
        // and the yard's answer. Capture the same yard drawer in each state
        // and appearance.
        XCTAssertEqual(inbox.state.shellCards, ShellCardsRow(on: false))
        try await shoot("off")
        await inbox.turnShellCards(true)
        XCTAssertEqual(unlock.reasons, ["turn on shell cards in south"])
        XCTAssertEqual(home.switches.map { $0.1 }, [true])
        XCTAssertEqual(home.switches.map { $0.2 }, [true])
        XCTAssertEqual(inbox.state.shellCards, ShellCardsRow(on: true))
        try await shoot("on")
        await inbox.turnShellCards(false)
        home.switchRefuse = .refused(code: "error", message: "no such method SetSwitch")
        await inbox.turnShellCards(true)
        XCTAssertEqual(inbox.state.shellCards, ShellCardsRow(on: false, said: shellCardsTooOld))
        try await shoot("old")
        try await renderScreenshot(
            YardSwitchView(state: inbox.state).environment(\.dynamicTypeSize, .accessibility3),
            scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("switch-shell-cards-old-ax.png")
        )
        // The member's yard has none.
        inbox.select("alice/lab")
        XCTAssertNil(inbox.state.shellCards)
        try await renderScreenshot(
            YardSwitchView(state: inbox.state), scene: scene, size: phone, style: .light,
            to: dir.appendingPathComponent("switch-shell-cards-member.png")
        )
    }

    /// The yard drawer with yards the person named themselves: an edge
    /// yard and a yard of its own under the names given them, a yard of
    /// another account with its note beside the name given, and one
    /// never named, called as it was (footplate-ios-jyh8). Rename this
    /// yard and Forget this yard are the current row's menu.
    func testYardSwitchShowsTheNamesAPersonGaveTheirYards() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        let plantime = "workshop-mini.tail1a2b3c.ts.net:8446"
        records.keepYard(PairedYard(
            name: plantime, yard: "plantime", user: "jo", device: "phone", token: "yardr-dev-plantime-1",
            origin: "https://workshop-mini.tail1a2b3c.ts.net:8446"
        ))
        records.keepYard(PairedYard(name: "alice/lab", yard: "lab", user: "joe", device: "phone", token: "yardr-dev-lab-1"))
        records.renameYard("laptop", to: "Back shed")
        records.renameYard(plantime, to: "Workshop")
        records.renameYard("alice/lab", to: "Bench")
        records.select("laptop")
        let home = FakeFollowed()
        let shed = FakeFollowed()
        let own = FakeFollowed()
        let lab = FakeFollowed()
        let mailroom = Mailroom()
        let followed: [String: FakeFollowed] = ["": home, "laptop": shed, plantime: own, "alice/lab": lab]
        mailroom.setFollowers(followed)
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records), records: records,
            followers: { followed }, mailroom: mailroom, nav: Nav()
        )
        home.up(loaded())
        for (name, follow) in [("laptop", shed), (plantime, own), ("alice/lab", lab)] {
            var one = loaded()
            one.me = Me(user: name == "alice/lab" ? "joe" : "jo", saidBy: "phone", yard: name)
            one.asks = OpenQueue(open: [OpenAsk(bead: "yd-\(follow === own ? "shift" : "gate")", ask: 2, question: "Land it?", asker: "yardmaster")], decided: [])
            follow.up(one)
        }

        let deadline = ContinuousClock.now + .seconds(10)
        while inbox.state.yards.contains(where: { $0.waiting == nil }), ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(inbox.state.yards.map(\.title), ["south", "Back shed", "Workshop", "Bench — member of alice's yard"])
        XCTAssertEqual(inbox.state.yards.map(\.waiting), ["2 to decide", "1 to decide", "1 to decide", "1 to decide"])
        XCTAssertEqual(inbox.state.head, "Back shed · jo")

        let dir = ProcessInfo.processInfo.environment["CREW_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("crew-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try await render(YardSwitchView(state: inbox.state), scene: scene, to: dir.appendingPathComponent("switch-named.png"))
    }

    /// The yard drawer with a yard of each way a channel can stand
    /// (footplate-ios-ja7d): sealed in place, with the line that lasts and
    /// the offer to pair again by QR; sealed by a pairing; one that refused
    /// its key, which could not be sealed; and two that say nothing, a key
    /// waiting for its registration and a yard of its own, whose calls go
    /// plain. Drawn light, dark and at a large text size, where the line
    /// that lasts wraps and is not cut.
    func testYardSwitchSaysHowEachYardsChannelStands() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        func key(_ byte: UInt8) -> Data { Data(repeating: byte, count: 32) }
        records.keepYard(PairedYard(
            name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1",
            channelPrivate: key(0x11), yardChannelPublic: key(0x22), sealedHow: "in place"
        ))
        records.keepYard(PairedYard(
            name: "laptop", yard: "laptop", user: "jo", device: "phone", token: "yardr-dev-laptop-1",
            channelPrivate: key(0x33), yardChannelPublic: key(0x44), sealedHow: "paired"
        ))
        records.keepYard(PairedYard(
            name: "shed", yard: "shed", user: "jo", device: "phone", token: "yardr-dev-shed-1",
            channelPrivate: key(0x55), sealedHow: "in place"
        ))
        records.keepYard(PairedYard(
            name: "annex", yard: "annex", user: "jo", device: "phone", token: "yardr-dev-annex-1",
            channelPrivate: key(0x66), sealedHow: "in place"
        ))
        let plantime = "workshop-mini.tail1a2b3c.ts.net:8446"
        records.keepYard(PairedYard(
            name: plantime, yard: "plantime", user: "jo", device: "phone", token: "yardr-dev-plantime-1",
            origin: "https://workshop-mini.tail1a2b3c.ts.net:8446"
        ))
        records.noteKeyRefused(try XCTUnwrap(records.kept.yards.first { $0.name == "shed" }))
        records.select("")
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records), records: records,
            followers: { [:] }, mailroom: Mailroom(), nav: Nav()
        )
        XCTAssertEqual(
            inbox.state.yards.map(\.channelNote),
            ["sealed (in place)", "sealed (paired)", "could not be sealed", nil, nil]
        )

        let dir = try shotsDirectory()
        let window = try await renderWindow(
            YardSwitchView(state: inbox.state),
            scene: scene, to: dir.appendingPathComponent("switch-sealed.png")
        )
        defer { window.isHidden = true }
        try await shootAppearances(of: window, named: "switch-sealed", in: dir)
        window.isHidden = true
        try await render(
            YardSwitchView(state: inbox.state).environment(\.dynamicTypeSize, .accessibility3),
            scene: scene, to: dir.appendingPathComponent("switch-sealed-ax.png")
        )
    }

    /// A person with a dozen yards (footplate-ios-jyh8): their rows are
    /// taller than the drawer, so its list scrolls, and what it holds takes
    /// in the Pair another yard row under the rows. Rename and Forget are the
    /// current row's menu now (footplate-ios-dvqk), and the foot, Providers
    /// and the Shell cards switch, stands pinned under the list: it is in
    /// view whatever the list's offset.
    func testYardSwitchOfThirteenYardsScrollsToItsButtons() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let rows = (1...13).map { n in
            YardRow(
                name: "yard\(n)", title: "Yard \(n)", user: "jo", device: "phone",
                selected: n == 4, word: nil, waiting: n % 3 == 0 ? "\(n) to decide" : nil
            )
        }
        let dir = ProcessInfo.processInfo.environment["CREW_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("crew-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let window = try await renderWindow(
            YardSwitchView(state: InboxState(head: "Yard 4 · jo", yards: rows)),
            scene: scene, to: dir.appendingPathComponent("switch-thirteen.png")
        )
        defer { window.isHidden = true }
        func scrollViews(in view: UIView) -> [UIScrollView] {
            var found = view.subviews.flatMap { scrollViews(in: $0) }
            if let scroll = view as? UIScrollView { found.append(scroll) }
            return found
        }
        let scroll = try XCTUnwrap(scrollViews(in: window).first, "the drawer's list does not scroll")
        // Thirteen rows of 64 and the add row of 48 are more than the
        // window is tall, and all of it is in what scrolls.
        XCTAssertGreaterThan(scroll.contentSize.height, 13 * 64 + 48)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        // Scrolled to its end, the add row stands in view.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
        try await Task.sleep(for: .milliseconds(300))
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        try png.write(to: dir.appendingPathComponent("switch-thirteen-end.png"))
        XCTAssertGreaterThan(png.count, 10000, "the rendered screen looks blank")
        XCTAssertTrue(try words(in: image).contains("Pair another yard"), "the end of the list has the add row")
        window.isHidden = true

        // The operator's foot is pinned under the list: at the top of a
        // list of thirteen it is in view, and it is the list's end that
        // is not.
        var operators = InboxState(head: "Yard 4 · jo", yards: rows)
        operators.providers = true
        operators.shellCards = ShellCardsRow(on: false)
        let pinned = try await renderWindow(
            YardSwitchView(state: operators), scene: scene, to: dir.appendingPathComponent("switch-thirteen-foot.png")
        )
        defer { pinned.isHidden = true }
        let top = UIGraphicsImageRenderer(bounds: pinned.bounds, format: format).image { _ in
            pinned.drawHierarchy(in: pinned.bounds, afterScreenUpdates: true)
        }
        let shown = try words(in: top)
        XCTAssertTrue(shown.contains("Providers"), "the foot stands in view over a long list: \(shown)")
        XCTAssertTrue(shown.contains("Shell cards"), "the foot stands in view over a long list: \(shown)")
        XCTAssertFalse(shown.contains("Pair another yard"), "the add row is the list's end, below the fold")
    }

    private func render(_ view: some View, scene: UIWindowScene, to file: URL) async throws {
        let hosting = UIHostingController(rootView: AnyView(view))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        hosting.view.frame = window.bounds
        try await Task.sleep(for: .milliseconds(700))
        hosting.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        let image = renderer.image { _ in
            hosting.view.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        XCTAssertEqual(image.size, CGSize(width: 402, height: 874))
        try png.write(to: file)
        XCTAssertGreaterThan(png.count, 10000, "the rendered screen looks blank")
        window.isHidden = true
    }

    /// As `render`, but drawing the window whole: a presented sheet
    /// stands outside the hosting view, so the hosting view alone
    /// would shoot the chat without it. `style` is the appearance from
    /// the first draw, where a navigation bar's large title takes it;
    /// the system's where none is given.
    private func renderWindow(
        _ view: some View, scene: UIWindowScene, style: UIUserInterfaceStyle = .unspecified, to file: URL
    ) async throws -> UIWindow {
        let hosting = UIHostingController(rootView: AnyView(view))
        hosting.overrideUserInterfaceStyle = style
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = style
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        hosting.view.frame = window.bounds
        try await Task.sleep(for: .milliseconds(1500))
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        let image = renderer.image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        XCTAssertEqual(image.size, CGSize(width: 402, height: 874))
        try png.write(to: file)
        XCTAssertGreaterThan(png.count, 10000, "the rendered screen looks blank")
        return window
    }

    /// What the fake yard answers for the train: labels, a body with a
    /// link, and three notes.
    private func trainBead() -> Bead {
        Bead(
            id: "yd-train", title: "Release train",
            body: "The release train leaves nightly with what is green.\nSee https://example.com/train for the timetable.",
            stage: "new",
            labels: ["topic:trains", "kind:feat", "size:medium"],
            notes: [
                BeadNote(seq: 2, kind: "note", author: "mckean", text: "Keep the night run; the day run can wait.", at: "2026-10-07T16:20:00Z"),
                BeadNote(seq: 5, kind: "note", author: "yardmaster", text: "Plan: read the timetable, then move the departure to 02:00.", at: "2026-10-08T09:45:00Z"),
                BeadNote(seq: 6, kind: "note", author: "train-new", text: "Moved. test: sh .yardr/test @ a1b2c3d: pass, 226 ok, 0 failed", at: "2026-10-08T11:20:00Z"),
            ]
        )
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
                OpenAsk(bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster", since: "2026-10-08T11:53:00Z"),
                OpenAsk(bead: "yd-map", ask: 7, question: "Who is U024BE7LH?", asker: "yardmaster", since: "2026-10-08T11:53:00Z"),
            ], decided: [])
        )
    }
}
