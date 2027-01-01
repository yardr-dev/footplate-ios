@testable import Footplate
import SwiftUI
import UIKit
import Vision
import XCTest

// The crew screens rendered in the simulator against fake-followed
// state (design 3.5, the bead's screenshots): the inbox with unread
// rows, and in its three groups, the linked yards' shut behind their row,
// with the notes and the yard's row on the foot (light, dark, at a large
// text size, and a long list scrolled: footplate-ios-d7se), one conversation and its composer
// (one box) empty, with a
// picture picked, with three and with words, with a recording standing
// and with the speech consent refused (footplate-ios-tedd; the microphone
// is forced through the fake recognizer, so that the shots do not depend on
// what the simulator hears, nor on a microphone to record from), a
// conversation naming bead ids, a chip's
// bead as a sheet over the chat, letters naming open asks, each with its
// card, the asks of a conversation as cards under their letters and by
// themselves, in every state (footplate-ios-712j), a conversation with a party of a
// linked yard, and the yard drawer with two yards,
// one away, at the default text size and at two
// large ones, with a yard of its own beside the edge's, and with a yard
// of another account's the account is a member of, and with a yard of each
// way its channel can stand (footplate-ios-ja7d), and the yard drawer of an
// operator's device with its Shell cards row off, on and from before the
// switch (footplate-ios-m49h), and with the yard's three switches
// (footplate-ios-vakw; the drawer is footplate-ios-dvqk's, and the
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
        // A crew member with a long name who waits on the person, their
        // letter from another year: the longest name, state word and date a
        // row says, at the head of the crew (footplate-ios-ctaa).
        let longName = "night-relief-signalman"
        grouped.crew.append(CrewMember(name: longName, enabled: true, state: "running", status: "working", loginScreen: false))
        grouped.inbox.mail.append(Letter(seq: 44, at: "2025-12-31T23:50:00Z", from: longName, to: "jo", text: "The night turn is handed over."))
        grouped.asks.open.append(OpenAsk(bead: "yd-night", ask: 9, question: "Lock the shed?", asker: longName, since: "2026-10-08T11:53:00Z"))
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
        // One head to a group but the linked yards', which stand shut behind a
        // row of their own, and the foot outside the list's scroll: SwiftUI's
        // list is a collection view, whose section headers are the heads, and
        // the foot's two rows (a touch target each at the least) are an inset
        // under what it scrolls.
        let list = try XCTUnwrap(verticalScroll(in: groups) as? UICollectionView, "the list's collection view")
        XCTAssertNotNil(list.refreshControl, "the crew list can be pulled to refresh")
        XCTAssertEqual(list.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader).count, 2)
        let shut = try words(in: XCTUnwrap(UIImage(contentsOfFile: dir.appendingPathComponent("inbox-groups.png").path)))
        XCTAssertTrue(shut.contains("Linked yards"), "the linked yards' row: \(shut)")
        XCTAssertFalse(shut.contains("ledger"), "the linked yards stand shut, with their letter behind them: \(shut)")
        XCTAssertGreaterThanOrEqual(list.adjustedContentInset.bottom, groups.safeAreaInsets.bottom + 2 * 48)
        groups.isHidden = true
        // At the large size in the panel that carries the sheet, which is
        // narrower than the screen: what a row cuts or wraps is what a phone
        // does.
        let large = try await renderWindow(
            SidePanel(edge: .trailing, isPresented: .constant(true)) {
                CrewScreen(model: inbox, notifier: notifier)
            }
            .environment(\.dynamicTypeSize, .accessibility2),
            scene: scene, style: .dark, to: dir.appendingPathComponent("inbox-groups-large-dark.png")
        )
        large.isHidden = true
        // At an accessibility size a row stands as one column, so the name,
        // the state word and the date are said whole. The name and the state
        // word may wrap, so they are read with the breaks taken out; the date
        // stands on one line.
        let stacked = try words(in: XCTUnwrap(UIImage(contentsOfFile: dir.appendingPathComponent("inbox-groups-large-dark.png").path)))
        let unbroken = stacked.filter { !$0.isWhitespace }
        XCTAssertTrue(unbroken.contains(longName), "the whole name: \(stacked)")
        XCTAssertTrue(unbroken.contains("waitingonyou"), "the whole state word: \(stacked)")
        XCTAssertTrue(stacked.contains("31 Dec 2025"), "the whole date: \(stacked)")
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
        // yd-map is known from the open asks, unnamed; no bead is read for an
        // ask, and yd-old, for its chip, is asked once.
        XCTAssertEqual(conversation.state.knownBeads, ["yd-links", "yd-map", "yd-old"])
        XCTAssertEqual(home.beadAsked, ["yd-old"])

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

    /// An open ask a letter names stands under it as a card (footplate-ios-rsgt): the
    /// crew's letter naming two, one by its bead and one a secret ask; the
    /// person's own naming one of them again, with no second row; and a letter
    /// that names none, with none. One the yard will take the default of stands with the
    /// line that says what the yard will do, in place of that it waits
    /// (footplate-ios-hndz).
    func testALetterNamingAnOpenAskStandsWithItsRow() async throws {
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
            conversation.state.letters[1].asks.map(\.head),
            ["Waiting on you · ask 3 · asked 7m", "Waiting on you · secret ask 9 · asked 2h"]
        )
        XCTAssertEqual(conversation.state.letters[3].asks.map(\.head), ["ask 12 · asked 2h"])
        XCTAssertEqual(conversation.state.letters[3].asks.map(\.defaultLine), ["No answer by 13:00: takes 2"])
        let dir = try shotsDirectory()
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-ask-named.png")
        )
        defer { window.isHidden = true }
        try await shootAppearances(of: window, named: "conversation-ask-named", in: dir)
        conversation.leave()
    }

    /// An ask in a conversation is a card (footplate-ios-712j): its question
    /// over which ask it is and how long it waits, or the answer over which ask
    /// and what it asked. At every text size under 1.3 times the default the
    /// card is one height in every state, 76 points at the default, whether its
    /// words are short or cut and whether it is the one last opened. From 1.3
    /// times the default the lead wraps to three lines and no more, and the
    /// second line stays one. 12 points stand between a letter's bubble and its
    /// card, and between two cards. Light and dark iPhone shots of each state,
    /// with the opened card selected, and of the states at the largest text.
    func testAsksInAConversationAreCardsOfOneHeightInEveryState() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let dir = try shotsDirectory()
        func open(_ number: Int64, _ question: String, at since: String = "2026-10-08T11:55:00Z") -> OpenAsk {
            OpenAsk(bead: "yd-\(number)", ask: number, question: question, asker: "yardmaster", since: since)
        }
        func decided(_ number: Int64, _ question: String, _ change: (inout DecidedAsk) -> Void) -> DecidedAsk {
            var ask = DecidedAsk(
                bead: "yd-\(number)", ask: number, question: question, asker: "yardmaster",
                since: "2026-10-08T08:30:00Z", state: "answered"
            )
            change(&ask)
            return ask
        }
        let long = open(3, "Drop the old platform field from the board now, or keep it one more release so that the iPhone build still reads it?")
        let short = open(4, "Keep sorting as an alias for a week?")
        var secret = open(9, "yardmaster needs the GitHub token to open the pull request")
        secret.secret = Secret(source: "github", env: ["GITHUB_TOKEN"], line: "The GitHub token")
        var run = open(10, "Add the ledger source to this yard?")
        run.run = Run(command: "yardr source add ledger.yaml")
        var defaulted = open(12, "Which name for the new stage: marshalling or make-up?")
        (defaulted.default, defaulted.defaultAt) = ([2], "2026-10-08T21:40:00Z")
        let answered = decided(21, "Land the timetable branch tonight, or in the morning?") {
            ($0.option, $0.optionLabel) = (1, "Land tonight")
        }
        let taken = decided(22, "When shall the release go out?") {
            ($0.option, $0.optionLabel, $0.byDefault, $0.answeredAt) = (2, "After Friday", true, "2026-10-08T10:00:00Z")
        }
        let declined = decided(23, "Paint the shelter as well, while the shed is being done?") { $0.state = "declined" }

        let now = parseInstant("2026-10-08T12:00:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        let waiting = [long, short, secret, run, defaulted].map { askPreview(of: $0, now: now, zone: zone) }
        let closed = [answered, taken, declined].map { askPreview(of: $0, now: now, zone: zone) }
        let previews = waiting + closed

        // A card's height as the screen proposes it: the conversation's width.
        func height(_ view: some View, at size: DynamicTypeSize) -> CGFloat {
            UIHostingController(rootView: view.environment(\.dynamicTypeSize, size))
                .sizeThatFits(in: CGSize(width: 370, height: CGFloat.greatestFiniteMagnitude)).height
        }
        func card(_ ask: AskPreview, opened: Bool = false, at size: DynamicTypeSize = .large) -> CGFloat {
            height(AskRow(ask: ask, opened: opened, openAsk: { _, _ in }), at: size)
        }
        for ask in previews {
            XCTAssertEqual(card(ask), 76, accuracy: 1, "ask \(ask.ask)")
            XCTAssertEqual(card(ask, opened: true), 76, accuracy: 1, "ask \(ask.ask), last opened")
        }
        for size in [DynamicTypeSize.xSmall, .xxLarge] {
            let heights = previews.map { card($0, at: size) }
            XCTAssertEqual(try XCTUnwrap(heights.max()), try XCTUnwrap(heights.min()), accuracy: 1, "\(size): \(heights)")
        }
        // From 1.3 times the default a card is as high as its lead, of one to
        // three lines, over one line.
        let longer = askPreview(of: open(3, long.question + " " + long.question), now: now, zone: zone)
        for size in [DynamicTypeSize.xxxLarge, .accessibility5] {
            func stack(_ lines: Int) -> CGFloat {
                height(VStack(alignment: .leading, spacing: 2) {
                    Text(Array(repeating: "x", count: lines).joined(separator: "\n")).themeType(.lead)
                    Text("x").themeType(.meta)
                }.padding(.vertical, 12), at: size)
            }
            XCTAssertGreaterThan(stack(1), 76, "\(size): the text size took")
            // At the two largest sizes the second line of a wait shrinks to
            // keep its words (footplate-ios-kptb), so a card that waits may be
            // a little lower there than three lines over one, never higher.
            func assertThreeLines(_ ask: AskPreview, _ what: String) {
                let high = card(ask, at: size)
                XCTAssertGreaterThan(high, size >= .accessibility4 ? stack(2) : stack(3) - 1, "\(size): \(what)")
                XCTAssertLessThan(high, stack(3) + 1, "\(size): \(what)")
            }
            assertThreeLines(waiting[0], "a long question")
            assertThreeLines(longer, "cut at three lines")
            XCTAssertEqual(card(closed[2], at: size), stack(1), accuracy: 1, "\(size): one line over one line")
        }

        // Each state in the conversation, the one last opened selected: under
        // the crew's letters and under the person's own bubble.
        let (conversation, line) = try await openConversation([
            Letter(seq: 20, at: "2026-10-08T11:50:00Z", from: "yardmaster", to: "jo", text: "Settled: ask 21, ask 22 and ask 23."),
            Letter(seq: 21, at: "2026-10-08T11:54:00Z", from: "yardmaster", to: "jo", text: "Yours now: ask 3 and ask 12."),
            Letter(seq: 22, at: "2026-10-08T11:57:00Z", from: "jo", to: "yardmaster", text: "I'll answer ask 4 from here."),
        ], moreAsks: [long, short, defaulted], moreDecided: [answered, taken, declined], boardAsks: false)
        XCTAssertEqual(conversation.state.letters.map { $0.asks.map(\.ask) }, [[21, 22, 23], [3, 12], [4]])
        conversation.askOpened(bead: short.bead, ask: short.ask)
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-ask-cards.png")
        )
        defer { window.isHidden = true }
        try await shootAppearances(of: window, named: "conversation-ask-cards", in: dir)
        conversation.leave()

        // The raised boxes of a shot: the bubble, the card under it, two cards
        // by themselves and the composer. A hairline at each edge is no part.
        let (spaced, spacedLine) = try await openConversation(
            [Letter(seq: 24, at: "2026-10-08T11:56:00Z", from: "jo", to: "yardmaster", text: "Is ask 4 the one for tonight?")],
            moreAsks: [short, open(5, "Keep the old name?", at: "2026-10-08T11:58:00Z"), open(6, "And the new one?", at: "2026-10-08T11:59:00Z")],
            boardAsks: false
        )
        let shot = try await renderScreenshot(
            ConversationScreen(model: spaced, line: spacedLine, yard: "", with: "yardmaster"),
            scene: scene, size: CGSize(width: 402, height: 874), style: .light, settle: .milliseconds(1500),
            to: dir.appendingPathComponent("conversation-ask-cards-apart.png")
        )
        let boxes = try patches(of: try token(.surfaceRaised), tolerance: 2, in: shot)
            .filter { $0.width > 100 && $0.height > 30 }
            .sorted { $0.minY < $1.minY }
        XCTAssertEqual(boxes.count, 5, "\(boxes)")
        if boxes.count == 5 {
            XCTAssertEqual(boxes[1].minY - boxes[0].maxY, 12 + 2, accuracy: 1, "a bubble and its card")
            XCTAssertEqual(boxes[3].minY - boxes[2].maxY, 12 + 2, accuracy: 1, "two cards")
        }
        spaced.leave()

        // The states at the largest text size, by themselves so that all show.
        // A card that waits on the person says so whole there
        // (footplate-ios-kptb).
        let large = [waiting[0], waiting[1], waiting[4], closed[0], closed[2]]
        for style in [UIUserInterfaceStyle.dark, .light] {
            let picture = try await renderScreenshot(
                VStack(spacing: 12) {
                    ForEach(large) { AskRow(ask: $0, opened: $0.id == waiting[1].id, openAsk: { _, _ in }) }
                }
                .padding(16)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(ThemeColor.surfaceApp.color)
                .environment(\.dynamicTypeSize, .accessibility5),
                scene: scene, size: CGSize(width: 402, height: 1400), style: style,
                to: dir.appendingPathComponent("conversation-ask-cards-ax5-\(style == .dark ? "dark" : "light").png")
            )
            let read = try words(in: picture)
            XCTAssertEqual(
                read.components(separatedBy: AskPreview.waitingWords).count - 1, large.filter(\.isWait).count,
                "a wait is cut: \(read)"
            )
        }
    }

    /// A letter's files are rows (footplate-ios-6frj): the crew's letter that
    /// carries `signal.mp4` and `figures.pdf` has a row each, of its name and
    /// size with a Save, the film's with a Play before it, and the person's own
    /// that carries `notes.txt` has its row inside the bubble. A Save under way says Fetching… on its row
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
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster").environment(Films()),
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
                .environment(Films())
                .environment(\.dynamicTypeSize, .accessibility2),
            scene: scene, to: dir.appendingPathComponent("conversation-files-ax.png")
        )
        defer { large.isHidden = true }
        conversation.leave()
    }

    /// A letter's pictures are square tiles of one size in rows that wrap,
    /// each picture fitted whole and never made larger than it is
    /// (footplate-ios-dh7w), upright and on the side: one picture, a wide, a
    /// tall and a tiny one together, and more than a row's worth. The
    /// composer's are the same tiles, smaller, and one on its way to the yard
    /// says so and has no cross.
    func testALettersPicturesAreEqualSquareTiles() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        // Colours no part of the app wears, one to a picture.
        let pink = UIColor(red: 0.80, green: 0.05, blue: 0.40, alpha: 1)
        let cyan = UIColor(red: 0.05, green: 0.65, blue: 0.65, alpha: 1)
        let violet = UIColor(red: 0.40, green: 0.10, blue: 0.90, alpha: 1)
        let yellow = UIColor(red: 0.95, green: 0.75, blue: 0.05, alpha: 1)
        let blue = UIColor(red: 0.05, green: 0.35, blue: 0.90, alpha: 1)
        var blobs: [String: Data] = [:]
        func picture(_ width: CGFloat, _ height: CGFloat, _ color: UIColor, _ name: String) -> (data: Data, ref: BlobRef) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.preferredRange = .standard
            let data = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).pngData { context in
                color.setFill()
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
            let hash = sha256Hex(data)
            blobs[hash] = data
            return (data, BlobRef(hash: hash, kind: "image/png", bytes: Int64(data.count), name: name))
        }
        let one = picture(300, 300, blue, "one.png")
        let wide = picture(600, 200, pink, "wide.png")
        let tall = picture(200, 600, cyan, "tall.png")
        let tiny = picture(24, 24, violet, "tiny.png")
        let many = (0..<7).map { picture(300 + CGFloat($0), 240, yellow, "many \($0 + 1).png") }
        let letters = [
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "One picture.", files: [one.ref]),
            Letter(seq: 14, at: "2026-10-08T09:31:00Z", from: "jo", to: "yardmaster", text: "Three shapes.", files: [wide.ref, tall.ref, tiny.ref]),
            Letter(seq: 15, at: "2026-10-08T09:32:00Z", from: "yardmaster", to: "jo", text: "Seven.", files: many.map(\.ref)),
        ]
        var home: FakeFollowed?
        let (conversation, line) = try await openConversation(letters, boardAsks: false) {
            $0.blobs = blobs
            home = $0
        }
        let deadline = ContinuousClock.now + .seconds(10)
        while !conversation.state.letters.allSatisfy({ $0.images.allSatisfy { $0.bytes != nil } }), ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let dir = try shotsDirectory()

        /// The tiles' ground, one patch to a tile, sized as a tile is.
        func tiles(_ side: CGFloat, in image: UIImage) throws -> [CGRect] {
            try patches(of: try token(.surfaceSunken), tolerance: 2, in: image).filter {
                abs($0.width - side) <= 1 && abs($0.height - side) <= 1
            }
        }
        /// The size each picture is drawn at, from its own colour.
        func drawn(_ color: UIColor, in image: UIImage) throws -> [CGSize] {
            try patches(of: color, tolerance: 12, in: image).filter { $0.width > 8 }.map(\.size)
        }
        /// What stands in a window right now.
        func seen(_ view: UIView) -> UIImage {
            UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
                view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
            }
        }
        /// Held until `done`, or the deadline: the effect, not a wait.
        func until(_ done: () throws -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(10)
            while try !done(), ContinuousClock.now <= deadline {
                try await Task.sleep(for: .milliseconds(100))
            }
        }
        func shot(_ name: String, _ size: CGSize) async throws -> UIImage {
            try await renderScreenshot(
                ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
                    .environment(\.horizontalSizeClass, .compact)
                    .environment(\.verticalSizeClass, size.height > size.width ? .regular : .compact),
                scene: scene, size: size, style: .light, settle: .milliseconds(1500),
                to: dir.appendingPathComponent("\(name).png")
            )
        }

        // A tall window, to hold every letter at once.
        let upright = try await shot("conversation-tiles-upright", CGSize(width: 402, height: 1100))
        XCTAssertEqual(try tiles(100, in: upright).count, 11, "one, three and seven tiles of 100 points")
        // Fitted whole, centred and never enlarged: the wide one is 92 across,
        // the tall one 92 high, and the tiny one its own 24.
        for (color, size, what) in [
            (pink, CGSize(width: 92, height: 31), "wide"), (cyan, CGSize(width: 31, height: 92), "tall"),
            (violet, CGSize(width: 24, height: 24), "tiny"), (blue, CGSize(width: 92, height: 92), "one"),
        ] {
            let found = try drawn(color, in: upright)
            XCTAssertEqual(found.count, 1, "\(what): \(found)")
            XCTAssertEqual(found.first?.width ?? 0, size.width, accuracy: 1, what)
            XCTAssertEqual(found.first?.height ?? 0, size.height, accuracy: 1, what)
        }
        // Three to a row upright, so the seven stand in three rows.
        let rows = try tiles(100, in: upright).map(\.minY).reduce(into: [CGFloat]()) { rows, y in
            if !rows.contains(where: { abs($0 - y) <= 2 }) { rows.append(y) }
        }
        XCTAssertEqual(rows.count, 5, "one row for the one, one for the three and three for the seven: \(rows)")

        // Seen once, the pictures stand in the first frame of a screen opened
        // again (footplate-ios-m8fs): drawn with nothing yielded, so that no
        // tile's task has run.
        let again = try await renderScreenshot(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, size: CGSize(width: 402, height: 1100), style: .light,
            to: dir.appendingPathComponent("conversation-tiles-again.png"), ready: { _ in }
        )
        for (color, what) in [(pink, "wide"), (cyan, "tall"), (violet, "tiny"), (blue, "one")] {
            XCTAssertEqual(try drawn(color, in: again).count, 1, "\(what) stands in the first frame")
        }

        let side = try await shot("conversation-tiles-side", CGSize(width: 874, height: 402))
        XCTAssertGreaterThanOrEqual(try tiles(100, in: side).count, 7, "the seven, whole, on the side")

        // Two pictures picked: the same tiles at 64 points, each with its
        // cross. This window stands to the end: a hidden one leaves the
        // conversation a moment later, and the picks with it.
        try await Task.sleep(for: .seconds(1))
        let composing = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, style: .light, to: dir.appendingPathComponent("conversation-tiles-composer.png")
        )
        defer { composing.isHidden = true }
        /// The window as it stands, written and read back in points.
        func standing(_ name: String) async throws -> UIImage {
            try await Task.sleep(for: .milliseconds(600))
            let file = dir.appendingPathComponent("\(name).png")
            try snapshot(composing, to: file)
            return try XCTUnwrap(UIImage(data: try Data(contentsOf: file), scale: 3))
        }
        conversation.attach(bytes: wide.data, name: "photo 1", yard: "", with: "yardmaster")
        conversation.attach(bytes: tall.data, name: "photo 2", yard: "", with: "yardmaster")
        let picked = ContinuousClock.now + .seconds(10)
        while conversation.state.attached.count < 2, ContinuousClock.now <= picked {
            try await Task.sleep(for: .milliseconds(10))
        }
        let composer = try await standing("conversation-tiles-composer")
        XCTAssertEqual(try tiles(64, in: composer).count, 2, "two tiles of 64 points")

        // The first on its way to the yard says so on its tile.
        let followed = try XCTUnwrap(home)
        followed.holdPut = 1
        let sending = Task { await conversation.send() }
        let held = ContinuousClock.now + .seconds(10)
        while !followed.putHeld, ContinuousClock.now <= held {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.state.tiles.map(\.busy), [true, true])
        _ = try await standing("conversation-tiles-sending")
        followed.releasePut()
        await sending.value
        conversation.leave()

        // Bytes that are no picture, and a picture the yard holds no more:
        // each tile says its name.
        let broken = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data("no picture".utf8)
        let (unhad, unhadLine) = try await openConversation([
            Letter(seq: 16, at: "2026-10-08T09:33:00Z", from: "yardmaster", to: "jo", text: "Neither can be drawn.", files: [
                BlobRef(hash: sha256Hex(broken), kind: "image/png", bytes: Int64(broken.count), name: "broken.png"),
                BlobRef(hash: sha256Hex(Data("gone".utf8)), kind: "image/png", bytes: 4, name: "gone.png"),
            ]),
        ], boardAsks: false) { $0.blobs = [sha256Hex(broken): broken] }
        let answered = ContinuousClock.now + .seconds(10)
        while !unhad.state.letters[0].images.allSatisfy({ $0.bytes != nil || $0.missed }), ContinuousClock.now <= answered {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(unhad.state.letters[0].images.map(\.missed), [false, true])
        var said = ""
        try await renderScreenshot(
            ConversationScreen(model: unhad, line: unhadLine, yard: "", with: "yardmaster"),
            scene: scene, size: CGSize(width: 402, height: 874), style: .light,
            to: dir.appendingPathComponent("conversation-tiles-unhad.png"), ready: { view in
                try await until {
                    said = try words(in: seen(view))
                    return said.contains("broken.png") && said.contains("gone.png")
                }
            }
        )
        XCTAssertTrue(said.contains("broken.png"), said)
        XCTAssertTrue(said.contains("gone.png"), said)
        unhad.leave()

        // Opened where no preview was made, as a note's picture is: the ground
        // until it is decoded, never the name, then the picture.
        let orange = UIColor(red: 0.95, green: 0.45, blue: 0.05, alpha: 1)
        let fresh = picture(300, 200, orange, "full.png")
        let opened = VStack(spacing: 0) {
            Text("A picture opened")
            FullPicture(image: ShownImage(hash: fresh.ref.hash, name: "full.png", bytes: fresh.data), onClose: {})
        }
        let unready = try await renderScreenshot(
            opened, scene: scene, size: CGSize(width: 402, height: 874), style: .light,
            to: dir.appendingPathComponent("picture-opening.png"), ready: { _ in }
        )
        XCTAssertFalse(try words(in: unready).contains("full.png"))
        let decoded = try await renderScreenshot(
            opened, scene: scene, size: CGSize(width: 402, height: 874), style: .light,
            to: dir.appendingPathComponent("picture-open.png"), ready: { view in
                try await until { try drawn(orange, in: seen(view)).count == 1 }
            }
        )
        XCTAssertEqual(try drawn(orange, in: decoded).count, 1)
    }

    /// The crew's letter is the width of the conversation on no surface,
    /// and the person's own is a bubble at the right, short of the left
    /// edge (footplate-ios-qzxm); each is drawn by its Markdown, and a
    /// bead's chip still chips in a list and not in code. The bubble grows
    /// with its words to 20 points short of the left on a phone and 60 on an
    /// iPad (footplate-ios-43jb): a long letter fills it and a one word
    /// letter stays small, upright and on its side, at a large text size too.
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
        // edge. A code block takes all the width it is offered, so this
        // bubble is at its widest, 20 points short of the left.
        XCTAssertEqual(blocks[1].maxX, 402 - 16 - 12, accuracy: 1)
        XCTAssertEqual(blocks[1].minX, 16 + 20 + 12, accuracy: 1)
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

        // Words alone make a bubble as wide as they are.
        let (bubbled, bubbledLine) = try await openConversation([
            Letter(seq: 16, at: "2026-10-08T09:33:00Z", from: "jo", to: "yardmaster", text: """
            Go on and land it when the run is green, and then tell me how it went, as I am on the train now and can not see \
            the board from here. If it is red, put it aside for me and I will look at it in the yard in the morning.
            """),
            Letter(seq: 17, at: "2026-10-08T09:34:00Z", from: "jo", to: "yardmaster", text: "Yes."),
        ], boardAsks: false)
        for (name, size, text, pad) in [
            ("upright", CGSize(width: 402, height: 874), DynamicTypeSize.large, false),
            ("upright-ax", CGSize(width: 402, height: 874), .accessibility2, false),
            ("side", CGSize(width: 874, height: 402), .large, false),
            ("side-ax", CGSize(width: 874, height: 402), .accessibility2, false),
            ("ipad", CGSize(width: 834, height: 1194), .large, true),
        ] {
            let shot = try await renderScreenshot(
                ConversationScreen(model: bubbled, line: bubbledLine, yard: "", with: "yardmaster")
                    .environment(\.dynamicTypeSize, text)
                    .environment(\.horizontalSizeClass, pad ? .regular : .compact)
                    .environment(\.verticalSizeClass, pad || size.height > size.width ? .regular : .compact),
                scene: scene, size: size, style: .light, settle: .milliseconds(1500),
                to: dir.appendingPathComponent("conversation-bubbles-\(name).png")
            )
            let raised = try raisedRuns(in: shot)
            XCTAssertEqual(raised.count, 3, "\(name): the two bubbles and the composer's box: \(raised)")
            guard raised.count == 3 else { continue }
            let (long, word) = (raised[0], raised[1])
            XCTAssertEqual(long.maxX, size.width - 16, accuracy: 1, "\(name): the long letter at the right")
            XCTAssertEqual(word.maxX, size.width - 16, accuracy: 1, "\(name): the word at the right")
            let widest = size.width - 32 - (pad ? 60 : 20)
            XCTAssertGreaterThan(long.width, widest - 20, "\(name): the long letter fills the bubble")
            XCTAssertLessThanOrEqual(long.width, widest + 1, "\(name): no wider than it may be")
            XCTAssertLessThan(word.width, 120, "\(name): one word is a small bubble")
            if size.width < size.height {
                XCTAssertTrue((0.85...0.9).contains(long.width / size.width), "\(name): \(long.width) of \(size.width)")
            }
        }
        bubbled.leave()
    }

    /// The thumbs under another's letter (footplate-ios-sdkk): none given, one
    /// given, another's emoji under the person's own, and a picture alone,
    /// which has thumbs and no Copy; then the same letters at the largest text
    /// size, where the longer time of last year's letter leaves no room beside
    /// the icons and goes to a line of its own.
    func testTheThumbsAndReactionsUnderLettersRender() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let picture = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 120, height: 90)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 90))
        }.pngData())
        let letters = [
            Letter(
                seq: 12, at: "2025-10-06T09:00:00Z", from: "yardmaster", to: "jo", text: "The old shed came down.",
                reactions: [Reaction(from: "jo", emoji: "👎"), Reaction(from: "yardmaster", emoji: "🎉")]
            ),
            Letter(seq: 13, at: "2026-10-08T09:30:00Z", from: "yardmaster", to: "jo", text: "The shed is painted. Shall I land it?"),
            Letter(
                seq: 14, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "The run is green.",
                reactions: [Reaction(from: "jo", emoji: "👍")]
            ),
            Letter(
                seq: 15, at: "2026-10-08T09:32:00Z", from: "yardmaster", to: "jo",
                files: [BlobRef(hash: sha256Hex(picture), kind: "image/png", bytes: Int64(picture.count), name: "shed.png")]
            ),
            Letter(
                seq: 16, at: "2026-10-08T09:33:00Z", from: "jo", to: "yardmaster", text: "Land it when it is green.",
                reactions: [Reaction(from: "yardmaster", emoji: "👀")]
            ),
            Letter(
                seq: 17, at: "2026-10-08T09:34:00Z", from: "yardmaster", to: "jo", text: "Landed.",
                reactions: [Reaction(from: "jo", emoji: "❤️"), Reaction(from: "yardmaster", emoji: "🎉")]
            ),
        ]
        let (conversation, line) = try await openConversation(letters, boardAsks: false, prepare: { $0.blobs[sha256Hex(picture)] = picture })
        try await waitFor("the picture") { conversation.state.letters.contains { $0.images.first?.bytes != nil } }
        let dir = try shotsDirectory()
        for (name, text, size) in [
            ("usual", DynamicTypeSize.large, CGSize(width: 402, height: 874)),
            ("largest", .accessibility5, CGSize(width: 402, height: 1700)),
        ] {
            for (style, word) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
                try await renderScreenshot(
                    ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
                        .environment(\.dynamicTypeSize, text),
                    scene: scene, size: size, style: style, settle: .milliseconds(1500),
                    to: dir.appendingPathComponent("conversation-thumbs-\(name)-\(word).png")
                )
            }
        }
        conversation.leave()
    }

    /// The image's pixels, red, green, blue and alpha, and its size in them.
    private func pixels(of image: UIImage) throws -> ([UInt8], Int, Int) {
        let bitmap = try XCTUnwrap(image.cgImage, "nothing drawn")
        let (width, height) = (bitmap.width, bitmap.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drew = pixels.withUnsafeMutableBytes { bytes in
            CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.draw(bitmap, in: CGRect(x: 0, y: 0, width: width, height: height)) != nil
        }
        XCTAssertTrue(drew, "no bitmap to read from")
        return (pixels, width, height)
    }

    /// A token's colour in the light appearance.
    private func token(_ color: ThemeColor) throws -> UIColor {
        try XCTUnwrap(UIColor(named: color.rawValue, in: .main, compatibleWith: nil))
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
    }

    private func channels(of color: UIColor) throws -> [Int] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        XCTAssertTrue(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        return [red, green, blue].map { Int(($0 * 255).rounded()) }
    }

    /// Each connected patch of a colour in a shot drawn at the screen's own
    /// scale, as the points its bounds span, read from the middle pixel of
    /// each point.
    private func patches(of color: UIColor, tolerance: Int, in image: UIImage) throws -> [CGRect] {
        let (pixels, width, height) = try pixels(of: image)
        let want = try channels(of: color)
        let scale = Int(image.scale)
        let (across, down) = (width / scale, height / scale)
        var left = [Bool](repeating: false, count: across * down)
        for y in 0..<down {
            for x in 0..<across {
                let at = ((y * scale + scale / 2) * width + x * scale + scale / 2) * 4
                left[y * across + x] = abs(Int(pixels[at]) - want[0]) <= tolerance
                    && abs(Int(pixels[at + 1]) - want[1]) <= tolerance
                    && abs(Int(pixels[at + 2]) - want[2]) <= tolerance
            }
        }
        var patches: [CGRect] = []
        var stack: [Int] = []
        for start in 0..<across * down where left[start] {
            left[start] = false
            stack.append(start)
            var (minX, maxX, minY, maxY) = (across, 0, down, 0)
            while let at = stack.popLast() {
                let (x, y) = (at % across, at / across)
                (minX, maxX, minY, maxY) = (min(minX, x), max(maxX, x), min(minY, y), max(maxY, y))
                for (next, inside) in [(at - 1, x > 0), (at + 1, x < across - 1), (at - across, y > 0), (at + across, y < down - 1)]
                where inside && left[next] {
                    left[next] = false
                    stack.append(next)
                }
            }
            patches.append(CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
        }
        return patches
    }

    /// The person's bubbles as a shot draws them, top to bottom: each run of
    /// rows holding the raised surface, as the points it spans with its
    /// hairline. The composer's box wears that surface too and comes last.
    private func raisedRuns(in image: UIImage) throws -> [CGRect] {
        let (pixels, width, height) = try pixels(of: image)
        let want = try channels(of: try token(.surfaceRaised))
        var runs: [CGRect] = []
        var run: CGRect?
        // The middle pixel of each point, of a shot drawn at the screen's own
        // scale: one scaled down has halos by the words that read as the
        // surface. Plain loops, as a closure to a sample takes seconds here.
        let scale = Int(image.scale)
        for y in 0..<height / scale {
            var first = -1, last = -1
            for x in 0..<width / scale {
                let at = ((y * scale + scale / 2) * width + x * scale + scale / 2) * 4
                if abs(Int(pixels[at]) - want[0]) <= 2, abs(Int(pixels[at + 1]) - want[1]) <= 2,
                   abs(Int(pixels[at + 2]) - want[2]) <= 2 {
                    if first < 0 { first = x }
                    last = x
                }
            }
            if first >= 0 {
                let line = CGRect(x: first, y: y, width: last - first + 1, height: 1)
                run = run?.union(line) ?? line
            } else if let done = run {
                runs.append(done.insetBy(dx: -1, dy: -1))
                run = nil
            }
        }
        if let run { runs.append(run.insetBy(dx: -1, dy: -1)) }
        return runs
    }

    /// The line under the last letter says that a crew member works, with the
    /// seconds, or is blocked, and goes when the status does; the thread stays
    /// at its foot as it comes and goes (footplate-ios-rpk6). On the operator's
    /// device it ends with what the member did last, in one line however long
    /// that is, and says the word and the seconds whole.
    func testTheLineOfWorkStandsUnderTheLastLetterAndTheThreadStaysAtItsFoot() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let letters = (0..<14).map { number -> Letter in
            let mine = number % 3 == 2
            return Letter(
                seq: 13 + Int64(number), at: "2026-10-08T09:30:00Z",
                from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo",
                text: "Letter \(number + 1): the shed is painted and the run is green."
            )
        }
        var home: FakeFollowed?
        let timers = FakeTimers()
        let read = SessionAction(text: "Reading window.rs")
        let long = SessionAction(text: "Reading the timetable of the night service and every note the yardmaster has left on it since the spring")
        // The member is seen working seven seconds ago, so the line says so,
        // and this is the operator's device, so it says what they do.
        let (conversation, line) = try await openConversation(
            letters, boardAsks: false,
            prepare: { fake in
                home = fake
                fake.actAnswers = [.success(read)]
                if var loaded = fake.state.loaded {
                    loaded.settings = Settings(operator: "jo")
                    fake.up(loaded)
                }
            },
            seenAt: { Date().addingTimeInterval(-7) }, wait: { try await timers.wait($0) }
        )
        let followed = try XCTUnwrap(home)
        // A screen left and come back to asks again as its line shows.
        conversation.leave()
        let dir = try shotsDirectory()
        // Under a header, as the app stands it: the thread's scroll view then
        // reaches no edge of the screen and has no inset of its own. No style of
        // its own, so that the shots can be drawn light and dark.
        let window = try await renderWindow(
            VStack(spacing: 0) {
                Text("yardmaster").frame(maxWidth: .infinity, minHeight: 48)
                ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
            },
            scene: scene, to: dir.appendingPathComponent("conversation-working.png")
        )
        defer { window.isHidden = true }
        let scroll = try XCTUnwrap(verticalScroll(in: window), "the conversation's scroll view")
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height, "a thread that scrolls")

        /// Waits out the scroll, then reads the screen: at the foot, saying
        /// `says` and neither of the other words, and an act where `acts`. At
        /// the foot the last row or line rests on the composer, the thread's 16
        /// points of padding below.
        func check(_ name: String, says: String?, acts: Bool = false) async throws {
            var offsets: [Int] = []
            for _ in 0..<6 {
                try await Task.sleep(for: .milliseconds(200))
                offsets.append(Int(scroll.contentOffset.y))
            }
            let foot = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
            XCTAssertGreaterThanOrEqual(scroll.contentOffset.y, foot - 17, "\(name): at the foot of \(Int(foot)), after \(offsets)")
            let file = dir.appendingPathComponent("conversation-\(name).png")
            try snapshot(window, to: file)
            let shown = try words(in: try XCTUnwrap(UIImage(contentsOfFile: file.path)))
            XCTAssertEqual(shown.contains("Working"), says == "Working", "\(name): \(shown)")
            XCTAssertEqual(shown.contains("is blocked"), says == "is blocked", "\(name): \(shown)")
            XCTAssertEqual(shown.contains("Reading"), acts, "\(name): \(shown)")
            if says == "Working" {
                XCTAssertNotNil(shown.range(of: "Working [0-9]+s", options: .regularExpression), "\(name): \(shown)")
            }
        }
        /// The next ask, answered `act`.
        func asks(_ act: SessionAction) async throws {
            followed.actAnswers = [.success(act)]
            try await waitFor("the pause") { timers.waiting.contains(.seconds(10)) }
            timers.fire(.seconds(10))
        }
        func status(_ seq: Int64, _ said: String) {
            followed.event(Event(
                seq: seq, kind: "crew_status", actor: "", at: "2026-10-08T11:00:00Z", bead: "",
                data: ["crew": .string("yardmaster"), "status": .string(said)]
            ))
        }

        try await check("working", says: "Working", acts: true)
        try await shootAppearances(of: window, named: "conversation-act", in: dir)
        // One line: a long act is cut and takes no more room, and no act
        // leaves the line as tall.
        let height = scroll.contentSize.height
        try await asks(long)
        try await check("act-long", says: "Working", acts: true)
        XCTAssertEqual(scroll.contentSize.height, height, accuracy: 1, "a long act takes no second line")
        try await shootAppearances(of: window, named: "conversation-act-long", in: dir)
        try await asks(SessionAction())
        try await check("act-none", says: "Working")
        XCTAssertEqual(scroll.contentSize.height, height, accuracy: 1, "no act leaves the line")
        followed.actAnswers = [.success(read)]
        status(152, "blocked")
        try await check("blocked", says: "is blocked")
        status(153, "idle")
        try await check("idle", says: nil)
        // Once gone and back, the line is scrolled to as it was at first.
        status(154, "working")
        try await check("working-again", says: "Working", acts: true)
        let asksAtFoot = followed.actAsked.count
        // A reader up the thread is left where they are.
        scroll.contentOffset.y = -scroll.adjustedContentInset.top
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(timers.waiting, [], "a line out of view asks nothing")
        let up = scroll.contentOffset.y
        status(155, "idle")
        try await Task.sleep(for: .milliseconds(900))
        status(156, "working")
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(scroll.contentOffset.y, up, accuracy: 1, "a reader up the thread stays there")
        XCTAssertEqual(followed.actAsked.count, asksAtFoot, "a line out of view asks nothing")
        window.isHidden = true
        // At a large text size the act gives way, and the word and the seconds
        // stand whole.
        followed.actAnswers = [.success(long)]
        let file = dir.appendingPathComponent("conversation-act-large.png")
        let large = try await renderWindow(
            VStack(spacing: 0) {
                Text("yardmaster").frame(maxWidth: .infinity, minHeight: 48)
                ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
            }
            .environment(\.dynamicTypeSize, .accessibility2),
            scene: scene, style: .light, to: file
        )
        defer { large.isHidden = true }
        let shown = try words(in: try XCTUnwrap(UIImage(contentsOfFile: file.path)))
        XCTAssertNotNil(shown.range(of: "Working [0-9]+s", options: .regularExpression), "large: \(shown)")
        XCTAssertTrue(shown.contains("Read"), "large: \(shown)")
        conversation.leave()
    }

    /// The answer a crew member writes grows under the last letter and becomes
    /// the letter with nothing moving, at the default and at the largest text
    /// size (footplate-ios-fqqy). A reader at the foot is at the foot in every
    /// frame, one up the thread stays where they are, and a hundred lines of the
    /// stream read the thread no more often than none.
    /// The question of the card a live answer waits for, with Stop at the end
    /// of the words' line, and a card with a file, which two buttons cannot
    /// answer, as its row: light and dark, at the default and the largest text
    /// size (footplate-ios-81sz). The question of a one-line command is drawn
    /// no taller than about six lines of text at the default size.
    func testAQuestionAndStopUnderALiveAnswer() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let letters = (0..<6).map { number -> Letter in
            let mine = number % 3 == 2
            return Letter(
                seq: 13 + Int64(number), at: "2026-10-08T09:30:00Z",
                from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo",
                text: mine ? "Run the tests before you land it." : "The shed is painted and the run is green."
            )
        }
        let dir = try shotsDirectory()
        let file = BlobRef(hash: String(repeating: "ab", count: 32), kind: "text/plain", bytes: 1204, name: "permission.txt")
        for (size, word) in [(DynamicTypeSize.large, "default"), (.accessibility5, "largest")] {
            for (name, files) in [("question", [BlobRef]()), ("file-card", [file])] {
                let card = OpenAsk(
                    bead: "yardmaster-journal", beadTitle: "Journal of yardmaster", ask: 41,
                    question: "yardmaster wants to use Bash, which needs a permission: may it?", asker: "yardmaster",
                    since: "2026-10-08T11:20:00Z", files: files
                )
                let bead = Bead(id: card.bead, title: card.beadTitle, asks: [BeadAsk(
                    ask: card.ask, to: "jo", asker: card.asker, since: card.since, question: card.question,
                    context: ["It is to run: `go test ./...`", "\"You decide\" counts as No."],
                    options: [AskOption(label: "Allow once"), AskOption(label: "No"), AskOption(label: youDecide)],
                    state: "open", files: files
                )])
                let (lines, stream) = AsyncThrowingStream<WritingLine, Error>.makeStream()
                var home: FakeFollowed?
                let (conversation, line) = try await openConversation(
                    letters, boardAsks: false,
                    prepare: { fake in
                        home = fake
                        fake.writingAnswers = [.success(lines)]
                        fake.beadRefuse = nil
                        fake.beads[card.bead] = bead
                        // Stop is the operator's.
                        if var read = fake.state.loaded {
                            read.settings.operator = "jo"
                            fake.up(read)
                        }
                    }
                )
                let followed = try XCTUnwrap(home)
                conversation.leave()
                let window = try await renderWindow(
                    VStack(spacing: 0) {
                        Text("yardmaster").frame(maxWidth: .infinity, minHeight: 48)
                        ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
                    }
                    .environment(\.dynamicTypeSize, size).environment(\.scenePhase, .active),
                    scene: scene, to: dir.appendingPathComponent("\(name)-before-\(word).png")
                )
                defer {
                    window.isHidden = true
                    conversation.leave()
                }
                let scroll = try XCTUnwrap(verticalScroll(in: window), "the conversation's scroll view")
                func live() -> LiveLetter? { conversation.growing(under: conversation.thread.letters).letter }
                stream.yield(WritingLine(state: "writing", answers: 18, text: "I will run them now."))
                try await waitFor("the words") { live()?.stop != nil }
                try await Task.sleep(for: .milliseconds(600))
                let before = scroll.contentSize.height
                if files.isEmpty { try await shootAppearances(of: window, named: "stop-\(word)", in: dir) }
                // The card is filed, as the yard tells it, and they wait for it.
                followed.openAsksAgain = OpenQueue(open: [card])
                followed.event(Event(
                    seq: 152, kind: "noted", actor: "yardmaster", at: card.since, bead: card.bead, data: ["ask": .int(41)]
                ))
                stream.yield(WritingLine(state: "asking", ask: 41))
                try await waitFor("the wait") {
                    live()?.doing == .waitingOnYou && (live()?.question != nil) == files.isEmpty
                }
                try await Task.sleep(for: .milliseconds(600))
                if files.isEmpty, word == "default" {
                    // The box, without the 8 points over it: the card has no
                    // row meanwhile.
                    let box = scroll.contentSize.height - before - 8
                    XCTAssertLessThanOrEqual(box, 6 * 24, "no taller than six lines of text")
                }
                XCTAssertLessThanOrEqual(
                    scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom - scroll.contentOffset.y, 17,
                    "\(word): the reader stays at the foot"
                )
                try await shootAppearances(of: window, named: "\(name)-\(word)", in: dir)
                // A letter sent under the question is on the screen after it
                // (footplate-ios-a38p): where it fits with all under it the
                // thread stands at the foot as ever, else at the letter's top,
                // and an answer that grows meanwhile does not take it away.
                guard files.isEmpty else { continue }
                func gap() -> CGFloat { scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom - scroll.contentOffset.y }
                conversation.draft("And the lamps?")
                await conversation.send()
                followed.event(Event(seq: 153, kind: "mail", actor: "jo", at: "2026-10-08T11:30:00Z", bead: "", data: [
                    "to": .string("yardmaster"), "to_user": .bool(false), "text": .string("And the lamps?"),
                ]))
                try await waitFor("the letter") { conversation.thread.letters.last?.seq == 153 }
                // Growth while the scrolls run, the one at once and the one
                // that waits: where the letter does not fit, all through both.
                for number in 1...(word == "default" ? 3 : 16) {
                    stream.yield(WritingLine(more: "\n\nLamp \(number) is lit."))
                    try await Task.sleep(for: .milliseconds(50))
                }
                try await Task.sleep(for: .milliseconds(700))
                let at = try XCTUnwrap(top(of: "lamps", in: window), "\(word): the sent letter is on the screen")
                let threadTop = scroll.convert(scroll.bounds, to: window).minY
                XCTAssertGreaterThan(at, threadTop, "\(word): its words are under the header")
                if word == "default" {
                    XCTAssertEqual(gap(), 16, accuracy: 1, "\(word): both fit, and the thread stands as ever")
                } else {
                    XCTAssertLessThan(at, threadTop + 100, "\(word): it stands at the top")
                    let (stood, grew) = (scroll.contentOffset.y, scroll.contentSize.height)
                    stream.yield(WritingLine(more: "\n\nAll the lamps are lit."))
                    try await Task.sleep(for: .milliseconds(500))
                    XCTAssertGreaterThan(scroll.contentSize.height, grew, "\(word): the answer grew")
                    XCTAssertEqual(scroll.contentOffset.y, stood, accuracy: 1, "\(word): and did not move it")
                }
                try await shootAppearances(of: window, named: "sent-\(word)", in: dir)
            }
        }
    }

    func testALiveAnswerGrowsAtTheFootAndBecomesItsLetterInPlace() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let letters = (0..<15).map { number -> Letter in
            let mine = number % 3 == 2
            return Letter(
                seq: 13 + Int64(number), at: "2026-10-08T09:30:00Z",
                from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo",
                text: "Letter \(number + 1): the shed is painted and the run is green."
            )
        }
        let dir = try shotsDirectory()
        for (size, word) in [(DynamicTypeSize.large, "default"), (.accessibility5, "largest")] {
            var home: FakeFollowed?
            let reads = LockedBox(0)
            let (lines, stream) = AsyncThrowingStream<WritingLine, Error>.makeStream()
            let (conversation, line) = try await openConversation(letters, boardAsks: false, prepare: { fake in
                home = fake
                fake.writingAnswers = [.success(lines)]
                // The operator's phone, where Stop ends the state's line.
                if var read = fake.state.loaded {
                    read.settings.operator = "jo"
                    fake.up(read)
                }
            }, threadRead: { reads.update { $0 += 1 } })
            let followed = try XCTUnwrap(home)
            conversation.leave()
            if word == "default" {
                // Chat stays mounted under the other tabs and its panels. Its
                // stream follows only while that place is in front.
                let hidden = try await renderWindow(
                    ConversationScreen(
                        model: conversation, line: line, yard: "", with: "yardmaster", workLineVisible: false
                    ).environment(\.dynamicTypeSize, size).environment(\.scenePhase, .active),
                    scene: scene, to: dir.appendingPathComponent("live-hidden-chat.png")
                )
                XCTAssertTrue(followed.writingAsked.isEmpty, "a covered Chat must not open the writing stream")
                hidden.isHidden = true
                conversation.leave()
            }
            let window = try await renderWindow(
                VStack(spacing: 0) {
                    Text("yardmaster").frame(maxWidth: .infinity, minHeight: 48)
                    ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
                }
                .environment(\.dynamicTypeSize, size).environment(\.scenePhase, .active),
                scene: scene, to: dir.appendingPathComponent("live-before-\(word).png")
            )
            defer { window.isHidden = true }
            let scroll = try XCTUnwrap(verticalScroll(in: window), "the conversation's scroll view")
            let frames = Frames(scroll)
            defer { frames.stop() }
            /// How far the reader is from the foot, where the last row rests on
            /// the composer with the thread's 16 points of padding below.
            func gap() -> CGFloat { scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom - scroll.contentOffset.y }
            func live() -> LiveLetter? { conversation.growing(under: conversation.thread.letters).letter }
            func says(_ line: WritingLine, _ doing: Doing?) async throws {
                stream.yield(line)
                try await waitFor("\(doing?.rawValue ?? "nothing said")") { live()?.doing == doing && live() != nil }
                try await Task.sleep(for: .milliseconds(300))
            }
            try await waitFor("the foot") { gap() <= 17 }
            XCTAssertEqual(followed.writingAsked, ["yardmaster"])

            try await says(WritingLine(state: "working", answers: 27, text: ""), .working)
            XCTAssertLessThanOrEqual(gap(), 17, "\(word): the live letter begins at the foot")
            try await says(WritingLine(state: "writing", answers: 27, text: "The lamps **are** lit:"), .writing)
            try await Task.sleep(for: .milliseconds(300))
            func readsIn(_ body: () async throws -> Void) async rethrows -> Int {
                let before = reads.value
                try await body()
                return reads.value - before
            }
            let idle = await readsIn { try? await Task.sleep(for: .milliseconds(1500)) }
            frames.begin()
            let busy = try await readsIn {
                for number in 1...100 {
                    stream.yield(WritingLine(more: number % 12 == 0 ? "\n- lamp \(number)" : " lamp \(number)"))
                    try await Task.sleep(for: .milliseconds(15))
                }
                try await Task.sleep(for: .milliseconds(300))
            }
            XCTAssertEqual(busy, idle, "\(word): lines of the stream read the thread")
            XCTAssertGreaterThan(frames.heights.count, 5, "\(word): it grew in \(frames.heights)")
            XCTAssertLessThanOrEqual(frames.furthest, 17, "\(word): at the foot in every frame")
            try await shootAppearances(of: window, named: "live-writing-\(word)", in: dir)
            try await says(WritingLine(state: "working", tool: "Bash"), .working)
            // The next message in its place, first empty and so shorter: they
            // are as far from the foot as they were.
            let (from, long) = (gap(), scroll.contentSize.height)
            let whole = try XCTUnwrap(live()?.text)
            try await says(WritingLine(state: "writing", answers: 27, text: ""), .writing)
            XCTAssertLessThan(scroll.contentSize.height, long)
            XCTAssertEqual(gap(), from, accuracy: 1, "\(word): a shorter message moves them from the foot")
            try await says(WritingLine(state: "working", answers: 27, text: whole), .working)
            XCTAssertEqual(gap(), from, accuracy: 1, "\(word): and the next one's words")
            try await shootAppearances(of: window, named: "live-working-\(word)", in: dir)
            try await says(WritingLine(state: "asking"), .asksAtItsChat)
            try await shootAppearances(of: window, named: "live-asking-\(word)", in: dir)
            // The longest words a Stop stands beside.
            XCTAssertNotNil(live()?.stop)
            let stopping = scroll.contentSize.height
            try await says(WritingLine(state: "ready"), nil)
            XCTAssertEqual(scroll.contentSize.height, stopping, accuracy: 1, "\(word): the words and Stop take no room of their own")

            // The letter takes its place: nothing is taller, and nothing moves.
            let text = try XCTUnwrap(live()?.text)
            func arrives(_ seq: Int64, _ text: String, answering: Int64) {
                followed.event(Event(seq: seq, kind: "mail", actor: "yardmaster", at: "2026-10-08T11:00:00Z", bead: "", data: [
                    "to": .string("jo"), "to_user": .bool(true), "text": .string(text), "answered": .int(answering),
                ]))
            }
            let (offset, height) = (scroll.contentOffset.y, scroll.contentSize.height)
            frames.begin()
            arrives(152, text, answering: 27)
            try await waitFor("the letter") { live() == nil && conversation.thread.letters.last?.seq == 152 }
            try await Task.sleep(for: .milliseconds(900))
            XCTAssertEqual(scroll.contentSize.height, height, accuracy: 1, "\(word): the letter is as tall as the live one")
            XCTAssertEqual(scroll.contentOffset.y, offset, accuracy: 1, "\(word): the letter does not rise")
            XCTAssertTrue(frames.offsets.allSatisfy { abs($0 - offset) <= 1 }, "\(word): \(frames.offsets)")
            try await shootAppearances(of: window, named: "live-letter-\(word)", in: dir)

            // The next answer grows under a reader who went up the thread.
            followed.event(Event(seq: 153, kind: "mail", actor: "jo", at: "2026-10-08T11:01:00Z", bead: "", data: [
                "to": .string("yardmaster"), "to_user": .bool(false), "text": .string("And the gate?"),
            ]))
            try await waitFor("the person's letter") { conversation.thread.letters.last?.seq == 153 }
            try await Task.sleep(for: .milliseconds(900))
            try await says(WritingLine(state: "writing", answers: 153, text: "It"), .writing)
            scroll.contentOffset.y -= 200
            try await Task.sleep(for: .milliseconds(300))
            let up = scroll.contentOffset.y
            frames.begin()
            for number in 1...30 {
                stream.yield(WritingLine(more: " is shut and shut again \(number)"))
                try await Task.sleep(for: .milliseconds(15))
            }
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertGreaterThan(frames.heights.count, 2, "\(word): it grew below them")
            arrives(154, try XCTUnwrap(live()?.text), answering: 153)
            try await waitFor("the second letter") { live() == nil }
            try await Task.sleep(for: .milliseconds(900))
            XCTAssertTrue(frames.offsets.allSatisfy { abs($0 - up) <= 1 }, "\(word): a reader up the thread at \(up) was moved: \(frames.offsets)")
            conversation.leave()
        }
    }

    /// Where a scroll view stands in each frame it is drawn in.
    private final class Frames: NSObject {
        private let scroll: UIScrollView
        private var link: CADisplayLink?
        private(set) var offsets: Set<CGFloat> = []
        private(set) var heights: Set<CGFloat> = []
        /// The most it was from its foot.
        private(set) var furthest: CGFloat = 0

        init(_ scroll: UIScrollView) {
            self.scroll = scroll
            super.init()
            link = CADisplayLink(target: self, selector: #selector(frame))
            link?.add(to: .main, forMode: .common)
        }

        func begin() { (offsets, heights, furthest) = ([], [], 0) }

        func stop() { link?.invalidate() }

        @objc private func frame() {
            // What the last pass laid out and the screen now shows.
            offsets.insert(scroll.contentOffset.y)
            heights.insert(scroll.contentSize.height)
            furthest = max(furthest, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom - scroll.contentOffset.y)
        }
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

    /// The foot is where the thread's own scroll view has it, whatever insets
    /// it has, which the screen's reading of it must leave out: a thread at
    /// rest on its last row is at its foot, so a letter that comes is followed,
    /// and a reader a little further up than the row's padding counts for is
    /// left there (footplate-ios-w0sw). `contentMargins` gives the thread both a
    /// top and a bottom inset; under `YardPlace` it has none.
    func testAThreadWithInsetsAtRestOnItsLastRowIsAtItsFoot() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let letters = (0..<30).map { number -> Letter in
            let mine = number % 3 == 2
            return Letter(
                seq: 13 + Int64(number), at: "2026-10-08T09:30:00Z",
                from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo",
                text: "Letter \(number + 1): all quiet."
            )
        }
        var yard: FakeFollowed?
        let (conversation, line) = try await openConversation(letters, boardAsks: false, prepare: { yard = $0 })
        let home = try XCTUnwrap(yard)
        let dir = try shotsDirectory()
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster")
                .contentMargins(.vertical, 40, for: .scrollContent),
            scene: scene, to: dir.appendingPathComponent("conversation-insets.png")
        )
        defer { window.isHidden = true }
        let scroll = try XCTUnwrap(verticalScroll(in: window), "the conversation's scroll view")
        XCTAssertGreaterThan(scroll.adjustedContentInset.top, 0, "a top inset")
        XCTAssertGreaterThan(scroll.adjustedContentInset.bottom, 0, "and a bottom one")
        func foot() -> CGFloat {
            scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
        }
        // The last row rests the thread's 16 points of padding short of the foot.
        try await waitFor("the thread at rest on its last row") {
            scroll.contentSize.height > scroll.bounds.height && scroll.contentOffset.y >= foot() - 17
        }
        try await Task.sleep(for: .milliseconds(500))

        var later = loaded()
        later.asks.open = []
        later.inbox = Inbox()
        /// A letter of the yardmaster's, and the time its scroll would take.
        func arrive(_ seq: Int64) async throws {
            later.head += 1
            later.inbox.mail.append(Letter(seq: seq, at: "2026-10-08T09:31:00Z", from: "yardmaster", to: "jo", text: "Letter \(seq): the first train is out."))
            home.up(later)
            try await waitFor("letter \(seq)") { conversation.state.letters.last?.seq == seq }
            try await Task.sleep(for: .milliseconds(700))
        }
        try await arrive(43)
        // The followed letter's scroll is deferred and then animated, so a
        // busy machine has it on the way past `arrive`'s time.
        try await waitFor("the letter followed to the foot") { scroll.contentOffset.y >= foot() - 17 }
        // The end of the animation must not undo the move up that follows.
        try await Task.sleep(for: .milliseconds(500))

        // Up the thread by more than the 64 points that count as the foot, and
        // by less than they and the bottom inset together.
        scroll.contentOffset.y = foot() - 90
        try await Task.sleep(for: .milliseconds(500))
        let up = scroll.contentOffset.y
        try await arrive(44)
        XCTAssertEqual(scroll.contentOffset.y, up, accuracy: 1, "a reader up the thread stays there")
        conversation.leave()
    }

    /// A reader at the foot stays there when the phone is turned, either way,
    /// and when the keyboard takes the lower part of the screen; a reader up
    /// the thread is left where they are (footplate-ios-w0sw). The window is
    /// set to the sizes: upright, sideways, upright, and upright less the
    /// keyboard.
    func testAReaderAtTheFootStaysThereWhenTheThreadChangesSize() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        // Short words, which stand on a line in every width: the thread's height
        // hardly changes with a turn, and its foot moves with the room alone.
        let letters = (0..<40).map { number -> Letter in
            let mine = number % 3 == 2
            return Letter(
                seq: 13 + Int64(number), at: "2026-10-08T09:30:00Z",
                from: mine ? "jo" : "yardmaster", to: mine ? "yardmaster" : "jo",
                text: "Letter \(number + 1): all quiet."
            )
        }
        let (conversation, line) = try await openConversation(letters, boardAsks: false)
        let dir = try shotsDirectory()
        let window = try await renderWindow(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("conversation-turned-upright.png")
        )
        defer { window.isHidden = true }
        // Found while the window is tall: the thread's scroll view is shorter
        // than the finder asks in the sizes below.
        let scroll = try XCTUnwrap(verticalScroll(in: window), "the conversation's scroll view")
        func foot() -> CGFloat {
            scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
        }
        /// The window and its hosting view set to `size`, once the thread has
        /// the room that gives it.
        func resize(_ size: CGSize) async throws {
            let before = scroll.bounds.size
            window.frame = CGRect(origin: .zero, size: size)
            window.rootViewController?.view.frame = window.bounds
            window.layoutIfNeeded()
            try await waitFor("the thread at \(size)") { scroll.bounds.size != before }
            // Past the time a scroll to the foot takes.
            try await Task.sleep(for: .milliseconds(700))
        }
        let upright = CGSize(width: 402, height: 874)
        let turned = CGSize(width: 874, height: 402)
        let keyboard = CGSize(width: 402, height: 540)
        let changes = [("turned", turned), ("turned back", upright), ("keyboard", keyboard), ("keyboard shut", upright)]
        try await waitFor("the thread at its foot") {
            scroll.contentSize.height > scroll.bounds.height && scroll.contentOffset.y >= foot() - 64
        }
        // The screen has heard it is at the foot.
        try await Task.sleep(for: .milliseconds(200))
        for (name, size) in changes {
            try await resize(size)
            XCTAssertGreaterThanOrEqual(scroll.contentOffset.y, foot() - 64, "\(name): at the foot of \(foot())")
        }

        // A reader up the thread is not taken to the foot by any of them.
        scroll.contentOffset.y = -scroll.adjustedContentInset.top + 400
        try await Task.sleep(for: .milliseconds(500))
        for (name, size) in changes {
            try await resize(size)
            XCTAssertLessThan(scroll.contentOffset.y, foot() - 64, "\(name): a reader up the thread stays there")
        }
        conversation.leave()
    }

    /// A conversation with the yardmaster holding `letters`, open and read,
    /// on a board that holds `moreAsks` open beside the fixture's own, which
    /// `boardAsks` false leaves out;
    /// `prepare` is handed the fake yard before the conversation opens.
    private func openConversation(
        _ letters: [Letter], moreAsks: [OpenAsk] = [], moreDecided: [DecidedAsk] = [], boardAsks: Bool = true,
        prepare: (FakeFollowed) -> Void = { _ in }, seenAt: @escaping @Sendable () -> Date = { Date() },
        wait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        threadRead: @escaping @Sendable () -> Void = {}
    ) async throws -> (ConversationModel, LineModel) {
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let home = FakeFollowed()
        let mailroom = Mailroom(now: seenAt)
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
        // The thread asks the time once a reading, and nothing else here does.
        let conversation = ConversationModel(
            mailroom: mailroom, pictures: pictures,
            now: {
                threadRead()
                return now
            },
            zone: { TimeZone(secondsFromGMT: 0)! }, wait: wait
        )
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

    /// How far from the window's top the words `needle` are seen to stand,
    /// or nil where they are not on the screen.
    private func top(of needle: String, in window: UIWindow) throws -> CGFloat? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(cgImage: try XCTUnwrap(image.cgImage), options: [:]).perform([request])
        let found = request.results?.first { $0.topCandidates(1).first?.string.contains(needle) == true }
        return found.map { (1 - $0.boundingBox.maxY) * window.bounds.height }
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
        var drew = false
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            drew = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        try png.write(to: file)
        assertDrawn(image, drew: drew)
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
        XCTAssertEqual(inbox.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))
        try await shoot("off")
        await inbox.turn(.shellCards, on: true)
        XCTAssertEqual(unlock.reasons, ["turn on shell cards in south"])
        XCTAssertEqual(home.switches.map { $0.1 }, [true])
        XCTAssertEqual(home.switches.map { $0.2 }, [true])
        XCTAssertEqual(inbox.state.row(.shellCards), SwitchRow(of: .shellCards, on: true))
        try await shoot("on")
        await inbox.turn(.shellCards, on: false)
        home.switchRefuse = .refused(code: "error", message: "no such method SetSwitch")
        await inbox.turn(.shellCards, on: true)
        XCTAssertEqual(inbox.state.row(.shellCards), SwitchRow(of: .shellCards, on: false, said: SettingSwitch.shellCards.tooOld))
        try await shoot("old")
        try await renderScreenshot(
            YardSwitchView(state: inbox.state).environment(\.dynamicTypeSize, .accessibility3),
            scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("switch-shell-cards-old-ax.png")
        )
        // A yard that tells all three switches: the drawer whole in light and
        // dark, on the smallest phone, at the largest standard text size and at
        // the largest of all. Three sentences pinned under the list would push
        // the yards out of the small and the large ones (footplate-ios-vakw):
        // the list keeps its room, down to Pair another yard, in each.
        homeLoaded.settings = Settings(operator: "jo", shellCards: "false", generalCards: "true", autoUpgrade: "off")
        home.up(homeLoaded)
        home.switchRefuse = nil
        await inbox.turn(.shellCards, on: true)
        await inbox.turn(.shellCards, on: false)
        XCTAssertEqual(inbox.state.switches, [
            SwitchRow(of: .shellCards, on: false), SwitchRow(of: .generalCards, on: true),
            SwitchRow(of: .upgradeNotices, on: false),
        ])
        let drawer = CGSize(width: 341, height: 874)
        for (name, size, text) in [
            ("three", drawer, DynamicTypeSize.large), ("three-xxxl", drawer, .xxxLarge),
            ("three-se", CGSize(width: 318, height: 667), .large), ("three-se-xxxl", CGSize(width: 318, height: 667), .xxxLarge),
            ("three-ax5", CGSize(width: 341, height: 2600), .accessibility5),
        ] {
            for (style, word) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
                let shot = try await renderScreenshot(
                    YardSwitchView(state: inbox.state).environment(\.dynamicTypeSize, text),
                    scene: scene, size: size, style: style, to: dir.appendingPathComponent("switches-\(name)-\(word).png")
                )
                let seen = try words(in: shot)
                XCTAssertTrue(seen.contains("Pair another"), "the list is pushed out of \(name): \(seen)")
            }
        }
        // The member's yard has none.
        inbox.select("alice/lab")
        XCTAssertNil(inbox.state.row(.shellCards))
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
    /// and the yard's switches, stands pinned under the list: it is in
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
        var drew = false
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            drew = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        try png.write(to: dir.appendingPathComponent("switch-thirteen-end.png"))
        assertDrawn(image, drew: drew)
        XCTAssertTrue(try words(in: image).contains("Pair another yard"), "the end of the list has the add row")
        window.isHidden = true

        // The operator's foot is pinned under the list: at the top of a
        // list of thirteen it is in view, and it is the list's end that
        // is not.
        var operators = InboxState(head: "Yard 4 · jo", yards: rows)
        operators.providers = true
        operators.switches = SettingSwitch.allCases.map { SwitchRow(of: $0, on: false) }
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
        // What a refused change says takes from the list, and leaves the foot
        // pinned where the person is pressing.
        operators.switches[1].said = SettingSwitch.generalCards.noLock
        pinned.isHidden = true
        let refused = try await renderWindow(
            YardSwitchView(state: operators), scene: scene, to: dir.appendingPathComponent("switch-thirteen-refused.png")
        )
        defer { refused.isHidden = true }
        let after = try words(in: UIGraphicsImageRenderer(bounds: refused.bounds, format: format).image { _ in
            refused.drawHierarchy(in: refused.bounds, afterScreenUpdates: true)
        })
        XCTAssertTrue(after.contains("no screen lock"), "the row says why: \(after)")
        XCTAssertTrue(after.contains("Upgrade notices"), "the foot stays pinned: \(after)")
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
        var drew = false
        let image = renderer.image { _ in
            drew = hosting.view.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        XCTAssertEqual(image.size, CGSize(width: 402, height: 874))
        try png.write(to: file)
        assertDrawn(image, drew: drew)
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
        var drew = false
        let image = renderer.image { _ in
            drew = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        XCTAssertEqual(image.size, CGSize(width: 402, height: 874))
        try png.write(to: file)
        assertDrawn(image, drew: drew)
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
