@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// The decision screens rendered in the simulator against
// fake-followed state (design 3.5, the bead's screenshots): the
// decisions list, a routine card with its ask line, its context, its About
// and Activity buttons and its Ask about this, its About sheet (the card's
// own bead's description, whole, over a fenced block that scrolls) and the
// conversation Ask about this opens,
// a weighty card with its own row shut and a Trojan weight line drawn
// marked beside the plain one, a harness login's code card
// with its sign-in link, an API key's card, a sealed two-name secret
// card with its reach under its line and one field per name, and a
// source add's run card, a row for each file it carries, with the text of
// the second, and a Trojan run's card, its command, file name and text
// drawn marked.
// A question whose chosen option needs words says so in its field.
// A pairing card says the door its approval crosses, approving it shows the
// QR screen of the pairing it opened, and End ends it (yardr-6maq 3.4).
// An ask's default stays with these decision screens: its open and taken
// cards, Change, and the two quiet groups, in dark and light, as do the list
// of asks newest first and the card's sheets (About, an about bead pushed on it,
// and Activity), its ask line, and the recommended option's why under its
// row. The list's history is drawn folded and open, the mark stands where
// nothing waits, and a yard not read yet draws its sentence and no mark.
// A code card shows its value whole, with Copy and Share, up to the largest
// text size.
// Hand-run for the bead note; the gate runs it too, and it only
// asserts that each
// screen renders non-empty at phone size. PNGs land in
// `TEST_RUNNER_DECISION_SHOTS_DIR`, or the temporary directory's
// `decision-shots` where that names none.
@MainActor
final class DecisionScreenshotTests: XCTestCase {
    func testDecisionScreensRender() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let nav = Nav(place: .decide, records: records)
        let home = FakeFollowed()
        let laptop = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home, "laptop": laptop])
        let now = parseInstant("2026-10-08T11:30:00Z")!
        let pairer = Pairer(edge: try fake.edge(), records: records)
        let inbox = InboxModel(
            pairer: pairer, records: records,
            followers: { ["": home, "laptop": laptop] },
            mailroom: mailroom, nav: nav,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        // The card's own bead has a note that carries a picture the yard
        // holds; its pictures lie in a folder of their own, taken away with
        // the test.
        let png = timetablePNG()
        home.blobs[sha256Hex(png)] = png
        home.beads = beads(carrying: png).merging([
            "yd-source": sourceBead(), "yd-trojan": trojanBead(),
            "yd-chain": chainedBead(), "yd-chain-hidden": chainedBead(hidden: true), "yd-land": landingBead(),
            "yd-back": sendingBackBead(),
        ]) { $1 }
        let picturesDir = FileManager.default.temporaryDirectory.appendingPathComponent("note-pictures-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: picturesDir) }
        let notePictures = NotePictures(pictures: Pictures(directory: picturesDir))
        home.up(loaded())
        let decisions = DecisionsModel(records: records, mailroom: mailroom, nav: nav, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! })
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! })
        let unlock = FakeUnlock()
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: unlock,
            notePictures: notePictures, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        let line = LineModel(
            followers: { ["": home, "laptop": laptop] }, records: records, pairer: pairer, nav: nav,
            conversation: conversation, notePictures: notePictures, origins: { _ in fake.origin }, now: { now }
        )

        let dir = ProcessInfo.processInfo.environment["DECISION_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("decision-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let deadline = ContinuousClock.now + .seconds(10)
        while decisions.state.open.count < 3, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(decisions.state.open.count, 3)
        XCTAssertEqual(decisions.state.decided.map(\.what), ["declined"])

        try await render(DecisionsScreen(inbox: inbox, model: decisions, decision: decision, nav: nav), scene: scene, to: dir.appendingPathComponent("decisions.png"))
        // The list appearing is what reads the whole queue, once: the
        // decided lines of a yard that read the open asks alone.
        let reading = ContinuousClock.now + .seconds(10)
        while home.wholeAskReads == 0, ContinuousClock.now <= reading {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(home.wholeAskReads, 1)
        XCTAssertEqual(laptop.wholeAskReads, 0)
        XCTAssertEqual(home.openAskReads, 0)
        // The context is on the card with nothing tapped, and Ask about
        // this stands under Later and Decline.
        try await render(
            DecisionScreen(model: decision, yard: "", bead: "yd-links", ask: 3),
            scene: scene, to: dir.appendingPathComponent("routine.png")
        )
        let context = decision.state.context
        XCTAssertEqual(context, [
            "The links file declares the new source; **64 links** still point at the old one.",
            "yd-train leaves nightly with what is green.",
        ])
        XCTAssertEqual(decision.state.knownBeads, ["yd-links", "yd-train"])
        XCTAssertEqual(messageBlocks(context[0])[0].marks.map(\.marks), [Marks(bold: true)])
        XCTAssertTrue(cardText(decision.state).contains(context[0]), "the card's copy keeps the line's marks")
        // Over the question stands the line that names the bead and the ask,
        // who asks and how long ago; the own bead is first of the details and
        // the bead the ask is about second, and no sheet is open.
        XCTAssertEqual(decision.state.askLine, "yd-links · ask 3 · yardmaster · asked 2h")
        XCTAssertEqual(decision.state.details.map(\.id), ["yd-links", "yd-train"])
        XCTAssertNil(decision.state.sheet)
        // Both buttons stand: the description is of words and the ask is about
        // a bead (About), and the own bead has two notes (Activity · 2), the
        // newest first.
        XCTAssertTrue(decision.state.hasAbout)
        XCTAssertEqual(decision.state.activity.map(\.author), ["yardmaster", "builder"])
        let description = try XCTUnwrap(decision.state.details.first?.body)
        XCTAssertEqual(messageBlocks(description).map(\.kind), [.text, .code])
        XCTAssertEqual(copyableProse(description), description)
        XCTAssertEqual(
            copyableProse(decision.state.activity.first?.text ?? ""),
            "Checked: `links.yaml` is **valid**."
        )
        // The newest note's picture is asked for as the card is read and is
        // drawn under its words once it has come.
        let picturesDeadline = ContinuousClock.now + .seconds(10)
        while decision.state.activity.first?.images.first?.bytes == nil, ContinuousClock.now <= picturesDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(decision.state.activity.first?.images, [ShownImage(hash: sha256Hex(png), name: "timetable.png", bytes: png)])
        // About opens over the card at the own bead: its description whole,
        // the fenced block of it scrolling sideways on its own.
        let (markdownWindow, markdownHost) = host(
            DecisionScreen(model: decision, yard: "", bead: "yd-links", ask: 3),
            scene: scene, height: 1300
        )
        // The card is up (the windows above have said they left it) before a
        // button of it is pressed.
        try await Task.sleep(for: .milliseconds(700))
        decision.open(yard: "", bead: "yd-links", ask: 3)
        decision.show(.about("yd-links"))
        let markdownDeadline = ContinuousClock.now + .seconds(10)
        while horizontalScrolls(in: markdownWindow).isEmpty, ContinuousClock.now <= markdownDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(markdownHost.presentedViewController, "About did not open its sheet")
        // The sheet's rise takes its time to settle.
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(horizontalScrolls(in: markdownWindow).count, 1, "the one fenced block scrolls")
        try write(drawnImage(of: markdownWindow, in: markdownWindow), to: dir.appendingPathComponent("decision-markdown.png"), height: 1300)
        // Another sheet replaces the one that is up, and the presentation holds
        // through the swap: Activity in place of About, and then, as a chip in
        // one of its notes opens it, About at the bead the ask is about.
        decision.show(.activity)
        try await Task.sleep(for: .milliseconds(1500))
        XCTAssertEqual(decision.state.sheet, .activity)
        XCTAssertNotNil(markdownHost.presentedViewController, "Activity did not replace About")
        decision.show(.about("yd-train"))
        try await Task.sleep(for: .milliseconds(1500))
        XCTAssertEqual(decision.state.sheet, .about("yd-train"))
        XCTAssertNotNil(markdownHost.presentedViewController, "About did not replace Activity")
        try write(drawnImage(of: markdownWindow, in: markdownWindow), to: dir.appendingPathComponent("decision-chip-swap.png"), height: 1300)
        decision.closeSheet()
        let shut = ContinuousClock.now + .seconds(10)
        while markdownHost.presentedViewController != nil, ContinuousClock.now <= shut {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(markdownHost.presentedViewController, "shutting the sheet left it up")
        markdownWindow.isHidden = true
        // The bead the ask is about is read when its page opens: its
        // description and its notes, the newest first.
        await decision.readAbout("yd-train")
        let train = try XCTUnwrap(decision.state.details.first { $0.id == "yd-train" })
        XCTAssertEqual(train.notes.map(\.author), ["reviewer", "builder"])
        let trainBody = try XCTUnwrap(train.body)
        XCTAssertTrue(messageBlocks(trainBody).first?.marks.contains { $0.marks.bold } == true)
        XCTAssertEqual(copyableProse(trainBody), trainBody)
        // Ask about this: Chat on the yardmaster's conversation, kept for the
        // yard, its draft started with the bead's id.
        decision.askCoordinator()
        XCTAssertEqual(nav.place, .chat)
        XCTAssertEqual(records.kept.lastWith, ["": "yardmaster"])
        try await render(
            ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"),
            scene: scene, to: dir.appendingPathComponent("ask.png")
        )
        XCTAssertEqual(conversation.state.draft, "yd-links ")
        conversation.leave()
        decision.leave()
        try await render(
            DecisionScreen(model: decision, yard: "", bead: "yd-map", ask: 7),
            scene: scene, to: dir.appendingPathComponent("weighty.png")
        )
        // A weighty card about nothing still has its own bead, which has no
        // description and no note to open a sheet on: neither button stands.
        XCTAssertFalse(decision.state.weighty.isEmpty)
        XCTAssertEqual(decision.state.weighty.count, 2, "the shot's card carries the plain line and the Trojan one")
        XCTAssertEqual(decision.state.details.map(\.id), ["yd-map"])
        XCTAssertFalse(decision.state.hasAbout)
        XCTAssertEqual(decision.state.activity, [])
        decision.leave()
        try await render(
            DecisionScreen(model: decision, yard: "", bead: "yd-login", ask: 34),
            scene: scene, to: dir.appendingPathComponent("login.png")
        )
        XCTAssertTrue(decision.state.givable)
        XCTAssertEqual(decision.state.secretNames, ["INPUT"])
        XCTAssertTrue(decision.state.codeAsk)
        decision.leave()
        try await render(
            DecisionScreen(model: decision, yard: "", bead: "yd-key", ask: 22),
            scene: scene, to: dir.appendingPathComponent("key.png")
        )
        XCTAssertFalse(decision.state.givable, "plain: an API key keeps its command")
        decision.leave()
        // The same yard reached sealed: a two-name secret offers one
        // field per name, each headed by its name.
        home.sealed = true
        try await render(
            DecisionScreen(model: decision, yard: "", bead: "yd-two", ask: 71),
            scene: scene, to: dir.appendingPathComponent("two-names.png"), height: 1300
        )
        XCTAssertTrue(decision.state.givable)
        XCTAssertEqual(decision.state.secretNames, ["PROOF_ONE", "PROOF_TWO"])
        XCTAssertFalse(decision.state.codeAsk)
        XCTAssertNil(decision.state.elsewhere)
        XCTAssertEqual(decision.state.proposes, ["two names at once"] + Self.crmReach + ["PROOF_ONE, PROOF_TWO"])
        decision.leave()
        home.sealed = false

        // A source add's run card: its command and its help line, then a row
        // for each file it carries, in the yard's order, with no sentence of
        // the yard's beside them; then the sheet the second row opens over
        // the card.
        let card = DecisionScreen(model: decision, yard: "", bead: "yd-source", ask: 61)
        try await render(card, scene: scene, to: dir.appendingPathComponent("run-files.png"))
        XCTAssertEqual(decision.state.proposes, ["yardr source add ledger.yaml", "Add a source to the yard"])
        XCTAssertEqual(decision.state.files, ["ledger.yaml", "ping"])
        try await renderSheet(card, of: decision, opening: 1, scene: scene, to: dir.appendingPathComponent("run-file-text.png"))
        decision.leave()

        // A Trojan run: its command above the row, its file's name on the
        // row and in the sheet, and the lines of its text, show their
        // U+XXXX marks in the accent, over the untouched bytes.
        let trojanCard = DecisionScreen(model: decision, yard: "", bead: "yd-trojan", ask: 64)
        let trojanRow = try await render(
            trojanCard, scene: scene, to: dir.appendingPathComponent("run-file-trojan-row.png")
        )
        let trojanCommand = try XCTUnwrap(decision.state.proposes.first, "the Trojan card holds no command")
        XCTAssertEqual(markedSpans(of: trojanCommand).filter(\.mark).map(\.text), ["U+202E"])
        XCTAssertEqual(trojanCommand, trojanBeadCommand, "the command's bytes stay untouched")
        XCTAssertGreaterThan(
            accentPixels(in: trojanRow, around: CGRect(x: 15, y: 130, width: 372, height: 40)),
            5,
            "the command row draws its U+202E mark in the text accent"
        )
        try await renderSheet(trojanCard, of: decision, opening: 0, scene: scene, to: dir.appendingPathComponent("run-file-trojan.png"))
        decision.openText(0)
        let trojanText = try XCTUnwrap(decision.state.text)
        XCTAssertEqual(trojanText.name, trojanBeadName)
        XCTAssertEqual(trojanText.parts[0].body, trojanBeadText)
        XCTAssertEqual(
            trojanText.parts[0].lines.flatMap(\.spans).filter(\.mark).map(\.text),
            ["U+202E", "U+202C", "U+200B", "U+0007"]
        )
        decision.closeText()
        decision.leave()

        // A run card with two follow-on commands (yardr-tcvw): its own command
        // and help line, then `then, on approval:` and each of theirs, numbered,
        // whole, with what it does and, on the second, its weight, which the
        // card's own holds at the head.
        let chained = DecisionScreen(model: decision, yard: "", bead: "yd-chain", ask: 81)
        let clean = try await render(chained, scene: scene, to: dir.appendingPathComponent("follow-ons.png"), height: 1000)
        XCTAssertEqual(decision.state.proposes, ["yardr line apply yardr-packs", "Applies the line yardr-packs to its depot"])
        XCTAssertEqual(decision.state.follows.map(\.number), [1, 2])
        XCTAssertEqual(decision.state.follows.map(\.weighty).map(\.count), [0, 1])
        XCTAssertEqual(decision.state.weighty.count, 1, "the card's weight holds the follow-on's class")
        XCTAssertEqual(decision.state.followsBelowCommand.count, 2)
        decision.leave()

        // The same card whose follow-ons hide an override in a command and a
        // zero-width space in a line of what it does: each shows its mark in
        // the accent, over the untouched bytes, as a run card's own command does.
        let hidden = DecisionScreen(model: decision, yard: "", bead: "yd-chain-hidden", ask: 81)
        let marked = try await render(hidden, scene: scene, to: dir.appendingPathComponent("follow-ons-marked.png"), height: 1000)
        XCTAssertEqual(decision.state.follows.map(\.command), ["yardr group set pr-reviewers model=opus", "yardr source grant github read\u{202E} --group pr-reviewers"])
        XCTAssertEqual(
            decision.state.follows.flatMap { markedSpans(of: $0.command) + $0.does.flatMap { markedSpans(of: $0) } }.filter(\.mark).map(\.text),
            ["U+200B", "U+202E"]
        )
        let everywhere = CGRect(x: 0, y: 0, width: 402, height: 1000)
        XCTAssertGreaterThan(
            accentPixels(in: marked, around: everywhere) - accentPixels(in: clean, around: everywhere), 100,
            "the follow-ons' two marks are drawn in the text accent"
        )
        decision.leave()

        // Approved, with the count of what the card drew: the yard says the first
        // ran after it and the second waits, and why. The card stays and says so
        // in place of its buttons, and nothing more is approved on it.
        let why = "ask 83 was filed against a yard that has changed since: nothing of it ran"
        home.followsAnswered = FollowsRan(ran: 1, wait: [83], refused: why)
        try await render(chained, scene: scene, to: dir.appendingPathComponent("follow-ons-ran.png"), height: 1000) {
            await decision.approve()
            XCTAssertEqual(home.approvalsShown, [2])
            XCTAssertEqual(decision.state.done, "Ran it, then 1 more; 1 wait: \(why)")
            await decision.approve()
            XCTAssertEqual(home.approvalsShown, [2], "what is approved is approved")
        }
        home.followsAnswered = nil
        decision.leave()

        // The yard refuses an approval whose count is short, in its own words,
        // and runs nothing: the card says `Not approved:` and the words, as it
        // says any refusal, with the command that answers it at the yard.
        let short = "this card carries 2 more commands that were not shown here; approve it where they are shown, or update this client"
        home.answerRefuse = .refused(code: "error", message: short)
        try await render(chained, scene: scene, to: dir.appendingPathComponent("follow-ons-refused.png"), height: 1000) {
            await decision.approve()
            XCTAssertEqual(decision.state.refusal, short)
            XCTAssertEqual(decision.state.elsewhere, "yardr bead answer yd-chain 81 --approve")
            XCTAssertEqual(decision.state.follows.count, 2, "the card still draws what it carries")
        }
        home.answerRefuse = nil
        decision.leave()

        // A question whose first option carries a follow-on: drawn under that
        // option, with its number and the option that runs it.
        let landing = DecisionScreen(model: decision, yard: "", bead: "yd-land", ask: 91)
        try await render(landing, scene: scene, to: dir.appendingPathComponent("follow-ons-question.png"), height: 1000)
        XCTAssertEqual(decision.state.follows(under: 1).map(\.number), [1])
        XCTAssertEqual(decision.state.followsBelowCommand, [], "drawn under its option and nowhere else")
        decision.leave()

        // A question whose chosen option needs words (yardr-bbeq): the field
        // says so, and Pick waits while it is empty.
        let back = DecisionScreen(model: decision, yard: "", bead: "yd-back", ask: 95)
        try await render(back, scene: scene, to: dir.appendingPathComponent("words-needed.png")) {
            decision.choose(1)
        }
        XCTAssertTrue(decision.state.needsWords)
        decision.leave()
        try await renderKeptFields(decision, of: home, unlock: unlock, scene: scene, to: dir)
        try await renderDefaultScreens()
        try await renderSheetScreens()
        try await renderSeveralScreens()
        try await renderAskFileScreens()
        try await renderDecidedScreens()
        try await renderCodeScreens()
    }

    // A code card (footplate-ios-x0a3) in the dark and the light looks, with a
    // harness's short sign-in code and with a page link's address of 85
    // characters, and the address once more at the largest text size: every
    // letter of the value is on the screen, and Copy and Share stand whole
    // under it.
    private func renderCodeScreens() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T11:30:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        let address = "https://p-12.south-jo-k7qm2xpd.yardr.site/Qm7xK2vR9tL4-Nf8sW1yB6_cH3jD5gA0pE2uZ4oT8iC"
        XCTAssertEqual(address.count, 85)
        home.beads = [
            "yd-signin": Bead(id: "yd-signin", title: "Claude Code sign-in", stage: "decide", asks: [
                BeadAsk(
                    ask: 41, question: "Sign in to Claude Code and type the code this card shows",
                    context: ["Open claude.ai/device on any machine and type the code there."],
                    options: [AskOption(label: "Done", consequence: "the login goes on by itself once you have typed it")],
                    state: "open", showsCode: true
                ),
            ]),
            // With a description and a note, so that About and Activity stand
            // under the value.
            "yd-link": Bead(
                id: "yd-link", title: "The link to the board page", body: "A link for the depot's board.", stage: "decide",
                notes: [BeadNote(seq: 1, kind: "note", author: "yardmaster", text: "The page is ready.", at: "2026-10-08T09:30:00Z")],
                asks: [
                    BeadAsk(
                        ask: 42, question: "Copy the link to page p-12", context: ["Anyone who has it can read the page until 15 Oct 2026."],
                        options: [AskOption(label: "Done", consequence: "the yard forgets the address; the link stands until it ends")],
                        state: "open", showsCode: true
                    ),
                ]
            ),
        ]
        home.up(loaded())
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: Nav(place: .decide),
            conversation: ConversationModel(mailroom: mailroom, now: { now }, zone: { zone }),
            unlock: FakeUnlock(), now: { now }, zone: { zone }
        )
        let dir = ProcessInfo.processInfo.environment["DECISION_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("decision-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        func shot(
            _ bead: String, _ ask: Int64, value: String, name: String, style: UIUserInterfaceStyle,
            size: DynamicTypeSize = .large, height: CGFloat = 874
        ) async throws {
            home.codeAnswered = LoginCode(value: value)
            decision.leave()
            // The screen shown before says it left a moment after, and the card
            // is opened once it has.
            try await Task.sleep(for: .milliseconds(300))
            let picture = try await renderScreenshot(
                // The app's scene says it is in front; a hosting controller of a
                // test has none, so it is said here.
                DecisionScreen(model: decision, yard: "", bead: bead, ask: ask)
                    .environment(\.scenePhase, .active)
                    .environment(\.dynamicTypeSize, size),
                scene: scene, size: CGSize(width: 402, height: height), style: style,
                to: dir.appendingPathComponent("code-\(name).png")
            ) { _ in
                try await Task.sleep(for: .milliseconds(400))
                decision.open(yard: "", bead: bead, ask: ask)
                try await Task.sleep(for: .milliseconds(700))
            }
            XCTAssertEqual(decision.state.shownCode, .value(LoginCode(value: value)), name)
            let read = try words(in: picture).split(whereSeparator: \.isWhitespace).joined()
            // What stands between the line over the value and the Copy button.
            guard let over = read.range(of: "now."), let under = read.range(of: "Copy", range: over.upperBound..<read.endIndex) else {
                return XCTFail("\(name): no value and no Copy on the screen: \(read)")
            }
            let drawn = read[over.upperBound..<under.lowerBound]
            // Vision misreads single glyphs of a mono face (a Cyrillic es for
            // c, £ for f), so the value is held to its length and to all but a
            // tenth of its characters: cut short, ellipsized or given a hyphen
            // at a line's end, it fails. A short one is held to every letter.
            XCTAssertEqual(drawn.count, value.count, "\(name): not the value whole: \(drawn)")
            XCTAssertLessThanOrEqual(zip(drawn, value).filter { $0.0 != $0.1 }.count, value.count / 10, "\(name): \(drawn)")
            XCTAssertTrue(read[under.lowerBound...].hasPrefix("CopyShare"), "\(name): no Share: \(read)")
        }
        for (style, look) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
            try await shot("yd-signin", 41, value: "ABCD-1234", name: "short-\(look)", style: style)
            try await shot("yd-link", 42, value: address, name: "link-\(look)", style: style)
        }
        try await shot("yd-link", 42, value: address, name: "link-largest", style: .light, size: .accessibility5, height: 2400)
        decision.leave()

        // While the app is not in front the value is not drawn, so the picture
        // the system keeps for its app switcher holds none; the buttons stay.
        let aside = try await renderScreenshot(
            AskCodeView(shown: .value(LoginCode(value: "ABCD-1234"))).padding(20).environment(\.scenePhase, .inactive),
            scene: scene, size: CGSize(width: 402, height: 874), style: .light, to: dir.appendingPathComponent("code-hidden.png")
        )
        let left = try words(in: aside)
        XCTAssertFalse(left.contains("ABCD"), "the value is drawn for an app not in front: \(left)")
        XCTAssertTrue(left.contains("Copy"), left)
    }

    // A card opened again shows what was typed on it, since that is what an
    // answer sends (footplate-ios-bgvr): words, the number typed back and why
    // to decline are set on a card, it is left, and a new screen draws it.
    // Then the number is typed into that screen, and the yard fails the pick:
    // the card used the number up, so the field is empty, and the same text
    // written back to it leaves the error standing.
    private func renderKeptFields(
        _ decision: DecisionModel, of home: FakeFollowed, unlock: FakeUnlock, scene: UIWindowScene, to dir: URL
    ) async throws {
        unlock.gateValue = .typeBack
        defer {
            unlock.gateValue = .prompt
            home.answerRefuse = nil
        }
        decision.open(yard: "", bead: "yd-map", ask: 7)
        decision.choose(2)
        decision.words("Hal from the depot")
        decision.typed("7777")
        await decision.decline()
        decision.declineWords("not this week")
        decision.leave()

        let (window, hosting) = host(DecisionScreen(model: decision, yard: "", bead: "yd-map", ask: 7), scene: scene, height: 1300)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(700))
        // The windows above have said they left the card by now.
        decision.open(yard: "", bead: "yd-map", ask: 7)
        let picture = drawnImage(of: hosting.view, in: window)
        try write(picture, to: dir.appendingPathComponent("opened-again.png"), height: 1300)
        let drawn = try words(in: picture.image)
        for kept in ["Hal from the depot", "7777", "not this week"] {
            XCTAssertTrue(drawn.contains(kept), "\(kept) is not drawn: \(drawn)")
        }

        let fields = textViews(in: hosting.view)
        let number = try XCTUnwrap(fields.first { $0.text == "7777" }, "no field holds the number")
        number.text = ""
        number.insertText("7")
        XCTAssertEqual(decision.state.typed, "7", "what is typed reaches the card")
        // A person's tap comes after the screen has drawn what they typed; a
        // field emptied before that draw keeps the text, whatever binds it.
        try await Task.sleep(for: .milliseconds(300))
        home.answerRefuse = .away
        await decision.pick()
        let failed = "Not answered: The yard is away: the edge cannot reach it."
        XCTAssertEqual(decision.state.error, failed)
        let deadline = ContinuousClock.now + .seconds(10)
        while !number.text.isEmpty, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(number.text, "", "the field keeps a number the card has used")
        number.delegate?.textViewDidChange?(number)
        XCTAssertEqual(decision.state.error, failed)
        // The other two fields reach the card too.
        try XCTUnwrap(fields.first { $0.text == "Hal from the depot" }).insertText(" today")
        XCTAssertEqual(decision.state.words, "Hal from the depot today")
        try XCTUnwrap(fields.first { $0.text == "not this week" }).insertText(" either")
        XCTAssertEqual(decision.state.declineWords, "not this week either")
        decision.leave()
    }

    // The history folded into one row and opened, in the dark and the light
    // looks (footplate-ios-hrxw): nothing waiting, with the mark, folded; the
    // same with the ask this phone decided last under the shut row, and open;
    // cards over the shut row; and a yard not read yet, which says so with no
    // mark. Then the cards its lines open: one with a pick against the
    // recommendation and words, and one of an ask that took several. The words
    // on each screen are read back from its picture, since the model's state is
    // not what is drawn. PNGs land in `TEST_RUNNER_DECISION_SHOTS_DIR`.
    private func renderDecidedScreens() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let nav = Nav(place: .decide)
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T11:30:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records),
            records: records, followers: { ["": home] }, mailroom: mailroom, nav: nav, now: { now }, zone: { zone }
        )
        let history = [
            DecidedAsk(
                bead: "yd-land", beadTitle: "Land the departures cache", ask: 91,
                question: "Land the departures cache today?", state: "answered", option: 1, optionLabel: "Land it today"
            ),
            DecidedAsk(bead: "yd-greet", beadTitle: "The greeting", ask: 5, question: "What should the tone of the greeting be?", state: "declined"),
            DecidedAsk(
                bead: "yd-tidy", beadTitle: "Tidy the sidings", ask: 9, question: "Remove the merged worktrees now?",
                state: "put aside", returnAt: "2026-10-09T09:00:00Z"
            ),
            DecidedAsk(
                bead: "yd-find", beadTitle: "Which findings go first", ask: 6, question: "Which of the findings should go first?",
                state: "answered", option: 2, optionLabel: "The slow test", picks: [2, 4], pickLabels: ["The slow test", "The log typo"]
            ),
        ]
        // What the two answered lines' cards are read from.
        home.beads = [
            "yd-land": Bead(
                id: "yd-land", title: "Land the departures cache", body: "Cache the departures board for a minute.", stage: "merged",
                notes: [BeadNote(seq: 1, kind: "note", author: "builder", text: "Landed.", at: "2026-10-08T10:15:00Z")],
                asks: [
                    BeadAsk(
                        ask: 91, asker: "yardmaster", since: "2026-10-08T09:30:00Z", question: "Land the departures cache today?",
                        context: ["The cache is green; the release goes out on Friday."],
                        options: [
                            AskOption(label: "Land it today", consequence: "the cache reaches main tonight"),
                            AskOption(label: "After Friday", consequence: "it waits until the release is out"),
                            AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                        ],
                        recommend: 2, why: "the release is close", state: "answered", option: 1,
                        words: "The night service needs it first."
                    ),
                ]
            ),
            "yd-find": Bead(id: "yd-find", title: "Which findings go first", stage: "merged", asks: [
                BeadAsk(
                    ask: 6, asker: "yardmaster", since: "2026-10-08T09:30:00Z", question: "Which of the findings should go first?",
                    options: [
                        AskOption(label: "The race in the queue", consequence: "can drop a wake under load"),
                        AskOption(label: "The slow test", consequence: "adds twenty seconds to the gate"),
                        AskOption(label: "The stale cache", consequence: "keeps yesterday's labels until reload"),
                        AskOption(label: "The log typo", consequence: "harmless in the log"),
                    ],
                    recommend: 1, several: true, recommended: [1, 3], why: "both affect the release", state: "answered",
                    option: 2, picks: [2, 4]
                ),
            ]),
        ]
        var state = Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"), head: 151, settings: Settings(), user: User(name: "jo"),
            crew: [], users: [User(name: "jo")], inbox: Inbox(), notifications: Notifications(), asks: OpenQueue()
        )
        state.asks = OpenQueue(open: [], decided: history)
        home.up(state)
        let decisions = DecisionsModel(records: records, mailroom: mailroom, nav: nav, now: { now }, zone: { zone })
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { zone })
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: FakeUnlock(),
            now: { now }, zone: { zone }
        )
        // A yard that has not been read: its follow is down.
        let away = FakeFollowed()
        away.state.status = .down(words: "The yard is away: the edge cannot reach it.", short: "yard away")
        let awayRoom = Mailroom()
        awayRoom.setFollowers(["": away])
        let awayInbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records),
            records: records, followers: { ["": away] }, mailroom: awayRoom, nav: nav, now: { now }, zone: { zone }
        )
        let awayDecisions = DecisionsModel(records: records, mailroom: awayRoom, nav: nav, now: { now }, zone: { zone })
        XCTAssertEqual(awayInbox.state.nothing, "Nothing from south yet: yard away")
        let dir = ProcessInfo.processInfo.environment["DECISION_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("decision-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        for (style, look) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
            func shot(_ inbox: InboxModel, _ decisions: DecisionsModel, _ name: String) async throws -> String {
                let picture = try await renderScreenshot(
                    DecisionsScreen(inbox: inbox, model: decisions, decision: decision, nav: nav),
                    scene: scene, size: CGSize(width: 402, height: 874), style: style,
                    to: dir.appendingPathComponent("decided-\(name)-\(look).png")
                )
                return try words(in: picture)
            }
            home.up(state)
            mailroom.justDecided = nil
            let folded = try await shot(inbox, decisions, "none-folded")
            XCTAssertTrue(folded.contains("Nothing waits for you"), folded)
            XCTAssertTrue(folded.contains("Decided"), folded)
            XCTAssertFalse(folded.contains("Land it today"), "a folded history draws no line: \(folded)")

            mailroom.justDecided = DecisionRoute(yard: "", bead: "yd-land", ask: 91)
            let last = try await shot(inbox, decisions, "none-last")
            XCTAssertTrue(last.contains("Nothing waits for you"), last)
            XCTAssertTrue(last.contains("Decided"), last)
            XCTAssertTrue(last.contains("answered: Land it today"), last)
            XCTAssertFalse(last.contains("declined"), "one line, not the history: \(last)")

            decisions.toggleDecided()
            let open = try await shot(inbox, decisions, "none-open")
            XCTAssertTrue(open.contains("Nothing waits for you"), open)
            XCTAssertTrue(open.contains("Decided"), open)
            XCTAssertTrue(open.contains("answered: Land it today"), open)
            XCTAssertTrue(open.contains("declined"), open)
            decisions.toggleDecided()

            var waiting = state
            waiting.asks = OpenQueue(open: [
                OpenAsk(bead: "yd-links", beadTitle: "Move the links", ask: 3, question: "Move this yard's links to the declared source now?", asker: "yardmaster", since: "2026-10-08T09:30:00Z"),
                OpenAsk(bead: "yd-map", beadTitle: "Who wrote in", ask: 7, question: "Who is U024BE7LH on slack?", asker: "yardmaster", since: "2026-10-08T10:30:00Z"),
            ], decided: history)
            home.up(waiting)
            mailroom.justDecided = nil
            let cards = try await shot(inbox, decisions, "cards-folded")
            XCTAssertTrue(cards.contains("Who is"), cards)
            XCTAssertTrue(cards.contains("Decided"), cards)
            XCTAssertFalse(cards.contains("Nothing waits for you"), "no mark over cards: \(cards)")
            XCTAssertFalse(cards.contains("declined"), cards)

            let unread = try await shot(awayInbox, awayDecisions, "unread")
            XCTAssertTrue(unread.contains("Nothing from south yet"), unread)
            XCTAssertFalse(unread.contains("Nothing waits for you"), "the mark is for a yard that was read: \(unread)")

            func cardShot(_ bead: String, _ ask: Int64, _ name: String) async throws -> String {
                decision.leave()
                let picture = try await renderScreenshot(
                    DecisionScreen(model: decision, yard: "", bead: bead, ask: ask),
                    scene: scene, size: CGSize(width: 402, height: 874), style: style,
                    to: dir.appendingPathComponent("decided-card-\(name)-\(look).png")
                )
                return try words(in: picture)
            }
            home.up(state)
            let against = try await cardShot("yd-land", 91, "against")
            XCTAssertEqual(decision.state.standing, [1])
            XCTAssertEqual(decision.state.options.map(\.recommended), [false, true, false])
            XCTAssertTrue(against.contains("answered: Land it today"), against)
            XCTAssertTrue(against.contains("night service"), "the words stand under the line: \(against)")
            XCTAssertTrue(against.contains("recommended"), against)
            XCTAssertTrue(against.contains("About"), against)
            XCTAssertFalse(against.contains("Ask about this"), "no answer is offered: \(against)")
            XCTAssertFalse(against.contains("Decline"), against)

            let several = try await cardShot("yd-find", 6, "several")
            XCTAssertEqual(decision.state.standing, [2, 4])
            XCTAssertEqual(decision.state.options.map(\.recommended), [true, false, true, false])
            XCTAssertTrue(several.contains("answered: 2, 4"), several)
            XCTAssertFalse(several.contains("Pick one or more"), several)
            XCTAssertFalse(several.contains("Ask about this"), several)
        }
        decision.leave()
    }

    // An ask's default in the dark and the light looks (footplate-ios-zyqf):
    // the open card with what the yard takes under its options and `default`
    // beside `recommended`, the card the yard took with Change, Change opened
    // with the standing pick chosen, the card on a closed bead, and the list
    // with its two quiet groups under a card that waits. Hand-run for the bead
    // note; the gate runs it too, and it asserts what each screen is made of
    // and that each renders. PNGs land in `TEST_RUNNER_DECISION_SHOTS_DIR`.
    private func renderDefaultScreens() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let nav = Nav(place: .decide)
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T11:30:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records),
            records: records, followers: { ["": home] }, mailroom: mailroom, nav: nav, now: { now }, zone: { zone }
        )
        let options = [
            AskOption(label: "Red", consequence: "as loud as a fault"),
            AskOption(label: "Amber", consequence: "late, and not broken"),
            AskOption(label: "You decide", consequence: "leave it to yardmaster"),
        ]
        let held = BeadAsk(
            ask: 12, question: "Hold the release train until the links move?", context: ["The train leaves at six; the links move tonight."],
            options: [
                AskOption(label: "Hold it", consequence: "the train waits for the links"),
                AskOption(label: "Let it go", consequence: "the train leaves at six with the old links"),
                AskOption(label: "You decide", consequence: "leave it to yardmaster"),
            ],
            recommend: 1, why: "the links are the release's point", state: "open",
            default: [2], defaultAt: "2026-10-08T13:00:00Z"
        )
        let ringsTaken = BeadAsk(
            ask: 9, question: "Which ring colour for a late train?", context: ["The board shows a ring round a late train."],
            options: options, recommend: 1, why: "a late train is the first thing to see", state: "answered", option: 2,
            default: [2], defaultAt: "2026-10-08T09:20:00Z", byDefault: true, answeredAt: "2026-10-08T09:23:00Z"
        )
        var closed = Bead(id: "yd-closed", title: "Rings, closed", stage: "merged", asks: [ringsTaken])
        closed.asks[0].ask = 4
        closed.status = "closed"
        home.beads = [
            "yd-train": Bead(id: "yd-train", title: "Release train", stage: "new", asks: [held]),
            "yd-ring": Bead(id: "yd-ring", title: "Rings on the board", stage: "new", asks: [ringsTaken]),
            "yd-find": Bead(id: "yd-find", title: "Which findings go first", stage: "new", asks: [
                BeadAsk(
                    ask: 13, question: "Which of the findings go first?", options: [
                        AskOption(label: "The race", consequence: ""), AskOption(label: "The slow test", consequence: ""),
                        AskOption(label: "The flake", consequence: ""),
                    ], state: "open", default: [1, 3], defaultAt: "2026-10-09T09:15:00Z"
                ),
            ]),
            "yd-closed": closed,
        ]
        var state = Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"), head: 151, settings: Settings(), user: User(name: "jo"),
            crew: [], users: [User(name: "jo")], inbox: Inbox(), notifications: Notifications(), asks: OpenQueue()
        )
        state.asks = OpenQueue(open: [
            OpenAsk(bead: "yd-links", beadTitle: "Move the links", ask: 3, question: "Move this yard's 64 links to the declared source now?", asker: "yardmaster", since: "2026-10-08T10:40:00Z"),
            OpenAsk(
                bead: "yd-train", beadTitle: "Release train", ask: 12, question: "Hold the release train until the links move?",
                asker: "yardmaster", since: "2026-10-08T09:30:00Z", default: [2], defaultAt: "2026-10-08T13:00:00Z"
            ),
            OpenAsk(
                bead: "yd-find", beadTitle: "Which findings go first", ask: 13, question: "Which of the findings go first?",
                asker: "yardmaster", since: "2026-10-08T09:35:00Z", default: [1, 3], defaultAt: "2026-10-09T09:15:00Z"
            ),
        ], decided: [
            DecidedAsk(
                bead: "yd-ring", beadTitle: "Rings on the board", ask: 9, question: "Which ring colour for a late train?", asker: "yardmaster",
                state: "answered", option: 2, optionLabel: "Amber", default: [2], defaultAt: "2026-10-08T09:20:00Z", byDefault: true, answeredAt: "2026-10-08T09:23:00Z"
            ),
        ])
        home.up(state)
        let decisions = DecisionsModel(records: records, mailroom: mailroom, nav: nav, now: { now }, zone: { zone })
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { zone })
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: FakeUnlock(),
            now: { now }, zone: { zone }
        )
        let dir = ProcessInfo.processInfo.environment["DECISION_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("decision-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // The list: one card that waits, then the two quiet groups, the rows
        // saying what the yard takes (the labels read) and when.
        await decisions.read()
        await decisions.readLabels()
        XCTAssertEqual(decisions.state.open.map(\.ask), [3])
        XCTAssertEqual(decisions.state.defaulting.map(\.what), ["takes 2 · Let it go", "takes 1, 3 · The race; The flake"])
        XCTAssertEqual(decisions.state.defaulting.map(\.when), ["13:00", "Fri 9 Oct 09:15"])
        XCTAssertEqual(decisions.state.defaulted.map(\.what), ["took 2 · Amber"])
        XCTAssertEqual(decisions.state.defaulted.map(\.when), ["2 h ago"])
        XCTAssertEqual(inbox.state.waiting, 1, "the tab's count is the card that waits")

        for (style, look) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
            func shot(_ view: some View, _ name: String, height: CGFloat = 874) async throws {
                try await renderScreenshot(
                    view, scene: scene, size: CGSize(width: 402, height: height), style: style,
                    to: dir.appendingPathComponent("default-\(name)-\(look).png")
                )
            }
            decision.leave()
            try await shot(DecisionsScreen(inbox: inbox, model: decisions, decision: decision, nav: nav), "list")
            // At an accessibility size each row's time stands under its words
            // and nothing breaks.
            try await shot(
                DecisionsScreen(inbox: inbox, model: decisions, decision: decision, nav: nav)
                    .environment(\.dynamicTypeSize, .accessibility3),
                "list-ax", height: 1500
            )
            // The open card: the line under the options, `default` beside
            // `recommended`, and nothing chosen.
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-train", ask: 12), "open", height: 980)
            XCTAssertEqual(decision.state.defaultLine, "No answer by 13:00: takes 2 · Let it go")
            XCTAssertEqual(decision.state.options.map(\.defaulted), [false, true, false])
            XCTAssertEqual(decision.state.chosen, 0)
            decision.leave()
            // The card the yard took, Change shut, then opened with the
            // standing pick chosen.
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-ring", ask: 9), "taken")
            XCTAssertEqual(decision.state.taken?.line, "Taken by default at 09:23: 2 · Amber")
            XCTAssertEqual(decision.state.taken?.changeable, true)
            decision.toggleChange()
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-ring", ask: 9), "change", height: 980)
            XCTAssertEqual(decision.state.chosen, 2)
            decision.leave()
            // On a closed bead the default stands.
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-closed", ask: 4), "closed")
            XCTAssertEqual(decision.state.taken?.changeable, false)
            decision.leave()
        }
    }

    // The list and the sheets of a decision in the dark and the light looks
    // (footplate-ios-scqx): the list newest first (the beads by their newest
    // ask, each bead's asks in the order they were asked), a card with its ask
    // line over the question, About and Activity under its context and the
    // recommended option's why under its own row, About over it, a bead the ask
    // is about pushed on About, and Activity, its notes newest first; and a card
    // whose recommendation none of its options holds, with its line past them.
    // Hand-run for the bead note; the gate runs it too, and it asserts what each
    // screen is made of and that each renders. PNGs land in
    // `TEST_RUNNER_DECISION_SHOTS_DIR`.
    private func renderSheetScreens() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let nav = Nav(place: .decide)
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T11:30:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records),
            records: records, followers: { ["": home] }, mailroom: mailroom, nav: nav, now: { now }, zone: { zone }
        )
        let png = timetablePNG()
        home.blobs[sha256Hex(png)] = png
        home.beads = beads(carrying: png)
        home.beads["yd-rec"] = Bead(id: "yd-rec", title: "Rings on the board", stage: "new", asks: [
            BeadAsk(
                ask: 5, asker: "yardmaster", since: "2026-10-08T10:50:00Z", question: "Which ring colour for a late train?",
                context: ["The board shows a ring round a late train."],
                options: [
                    AskOption(label: "Red", consequence: "as loud as a fault"),
                    AskOption(label: "Amber", consequence: "late, and not broken"),
                    AskOption(label: "You decide", consequence: "leave it to yardmaster"),
                ],
                recommend: 5, why: "a late train is the first thing to see"
            ),
        ])
        let picturesDir = FileManager.default.temporaryDirectory.appendingPathComponent("note-pictures-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: picturesDir) }
        let notePictures = NotePictures(pictures: Pictures(directory: picturesDir))
        var state = Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"), head: 151, settings: Settings(), user: User(name: "jo"),
            crew: [], users: [User(name: "jo")], inbox: Inbox(), notifications: Notifications(), asks: OpenQueue()
        )
        // As the yard serves them, oldest first: the list stands yd-tidy first,
        // then yd-links with its two asks in the order they were asked, then
        // yd-map.
        state.asks = OpenQueue(open: [
            OpenAsk(bead: "yd-links", beadTitle: "Move the links", ask: 3, question: "Move this yard's 64 links to the declared source now?", asker: "yardmaster", since: "2026-10-08T09:30:00Z"),
            OpenAsk(bead: "yd-map", beadTitle: "Who wrote in", ask: 7, question: "Who is U024BE7LH on slack?", asker: "yardmaster", since: "2026-10-08T10:15:00Z"),
            OpenAsk(bead: "yd-links", beadTitle: "Move the links", ask: 4, question: "Keep the old source's links until the release is out?", asker: "yardmaster", since: "2026-10-08T10:40:00Z"),
            OpenAsk(bead: "yd-tidy", beadTitle: "Tidy the sidings", ask: 9, question: "Remove the merged worktrees now?", asker: "yardmaster", since: "2026-10-08T11:10:00Z"),
        ])
        home.up(state)
        let decisions = DecisionsModel(records: records, mailroom: mailroom, nav: nav, now: { now }, zone: { zone })
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { zone })
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: FakeUnlock(),
            notePictures: notePictures, now: { now }, zone: { zone }
        )
        let dir = ProcessInfo.processInfo.environment["DECISION_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("decision-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        await decisions.read()
        XCTAssertEqual(
            decisions.state.open.map { "\($0.bead) \($0.ask)" }, ["yd-tidy 9", "yd-links 3", "yd-links 4", "yd-map 7"],
            "the beads newest first by their newest ask, each bead's asks as they were asked"
        )
        XCTAssertEqual(decisions.state.open.map(\.meta), ["yardmaster · 20 min", "yardmaster · 2 h", "yardmaster · 50 min", "yardmaster · 1 h"])

        // The card the sheets open over. Shown with the model before the screen
        // stands, as the sheet is the model's value; the card's read is what
        // About and Activity draw, and the bead the ask is about is read, as
        // its page reads it as it opens.
        func openCard(_ sheet: DecisionSheet?, bead: String = "yd-links", ask: Int64 = 3) async throws {
            decision.leave()
            // The screen that left says so a moment after, and the card opens
            // after it.
            try await Task.sleep(for: .milliseconds(300))
            decision.open(yard: "", bead: bead, ask: ask)
            let deadline = ContinuousClock.now + .seconds(10)
            while !decision.state.read, ContinuousClock.now <= deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertTrue(decision.state.read)
            await decision.readAbout("yd-train")
            // The newest note's picture is asked for as the card is read.
            while decision.state.activity.first?.images.first?.bytes == nil, bead == "yd-links", ContinuousClock.now <= deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            if let sheet { decision.show(sheet) }
        }
        for (style, look) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
            func shot(_ view: some View, _ name: String, height: CGFloat = 874) async throws {
                // A sheet rises in its own time: a longer settle than a screen's.
                try await renderScreenshot(
                    view, scene: scene, size: CGSize(width: 402, height: height), style: style,
                    settle: .milliseconds(1500), to: dir.appendingPathComponent("decide-\(name)-\(look).png")
                )
            }
            decision.leave()
            try await shot(DecisionsScreen(inbox: inbox, model: decisions, decision: decision, nav: nav), "list")

            // The card: its ask line, About and Activity · 2 after its context,
            // the recommended option with its why under its own row.
            try await openCard(nil)
            let card = decision.state
            XCTAssertEqual(card.askLine, "yd-links · ask 3 · yardmaster · asked 2h")
            XCTAssertTrue(card.hasAbout)
            XCTAssertEqual(card.activity.count, 2)
            XCTAssertEqual(card.options.map(\.why), ["the test passed", "", ""])
            XCTAssertNil(card.recommendedLine)
            XCTAssertNil(card.sheet)
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-links", ask: 3), "card", height: 1000)

            // About, at the card's own bead; the same sheet at a bead the ask
            // is about, whose page stands on the first (a chip in the context
            // opens it so); and Activity.
            try await openCard(.about("yd-links"))
            XCTAssertEqual(decision.state.sheet, .about("yd-links"))
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-links", ask: 3), "about")
            try await openCard(.about("yd-train"))
            XCTAssertEqual(decision.state.sheet, .about("yd-train"))
            XCTAssertEqual(decision.state.details[1].notes.map(\.author), ["reviewer", "builder"])
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-links", ask: 3), "about-bead")
            try await openCard(.activity)
            XCTAssertEqual(decision.state.sheet, .activity)
            XCTAssertEqual(decision.state.activity.first?.images.first?.bytes, png)
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-links", ask: 3), "activity")

            // A recommendation no option holds stands past the options.
            try await openCard(nil, bead: "yd-rec", ask: 5)
            XCTAssertEqual(decision.state.recommendedLine, "recommended: a late train is the first thing to see")
            XCTAssertEqual(decision.state.options.map(\.why), ["", "", ""])
            XCTAssertEqual(decision.state.options.map(\.recommended), [false, false, false])
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-rec", ask: 5), "recommended", height: 980)
        }
        decision.leave()
    }

    // An ask that takes several picks in the dark and the light looks
    // (footplate-ios-am5b): a card with four options and You decide, 1 and 3
    // recommended (both ticked, why once under 1, "Pick one or more" above the
    // boxes, and "Pick 1, 3"), and its decided row on the list naming both
    // picks. Hand-run for the bead note; the gate runs it too, and asserts what
    // each screen is made of and that each renders. PNGs land in
    // `TEST_RUNNER_DECISION_SHOTS_DIR`.
    private func renderSeveralScreens() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let nav = Nav(place: .decide)
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T11:30:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records),
            records: records, followers: { ["": home] }, mailroom: mailroom, nav: nav, now: { now }, zone: { zone }
        )
        home.beads = [
            "yd-several": Bead(id: "yd-several", title: "Which findings go first", stage: "new", asks: [
                BeadAsk(
                    ask: 51, asker: "yardmaster", since: "2026-10-08T09:30:00Z",
                    question: "Which findings should we fix before the release?",
                    context: ["Four findings turned up in review."],
                    options: [
                        AskOption(label: "The race in the queue", consequence: "can drop a wake under load"),
                        AskOption(label: "The slow test", consequence: "adds twenty seconds to the gate"),
                        AskOption(label: "The stale cache", consequence: "keeps yesterday's labels until reload"),
                        AskOption(label: "The log typo", consequence: "harmless in the log"),
                        AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                    ],
                    recommend: 1, several: true, recommended: [1, 3], why: "both affect the release", state: "open"
                ),
            ]),
        ]
        var state = Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"), head: 151, settings: Settings(), user: User(name: "jo"),
            crew: [], users: [User(name: "jo")], inbox: Inbox(), notifications: Notifications(), asks: OpenQueue()
        )
        state.asks = OpenQueue(open: [
            OpenAsk(
                bead: "yd-links", beadTitle: "Move the links", ask: 3,
                question: "Move this yard's links to the declared source now?",
                asker: "yardmaster", since: "2026-10-08T09:30:00Z"
            ),
        ], decided: [
            DecidedAsk(
                bead: "yd-several", beadTitle: "Which findings go first", ask: 49,
                question: "Which findings should we fix before the release?",
                asker: "yardmaster", since: "2026-10-08T09:30:00Z", state: "answered",
                option: 1, optionLabel: "The race in the queue",
                picks: [1, 3], pickLabels: ["The race in the queue", "The stale cache"]
            ),
            DecidedAsk(
                bead: "yd-greet", beadTitle: "The greeting", ask: 5,
                question: "What should the tone of the greeting be?",
                asker: "yardmaster", since: "2026-10-08T09:00:00Z", state: "answered",
                option: 1, optionLabel: "Warm"
            ),
        ])
        home.up(state)
        let decisions = DecisionsModel(records: records, mailroom: mailroom, nav: nav, now: { now }, zone: { zone })
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { zone })
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: FakeUnlock(),
            now: { now }, zone: { zone }
        )
        let dir = ProcessInfo.processInfo.environment["DECISION_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("decision-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        await decisions.read()
        XCTAssertEqual(
            decisions.state.decided.map(\.what),
            ["answered: 1, 3 · The race in the queue; The stale cache", "answered: Warm"]
        )
        // The shot is of the decided lines, so the history is opened.
        decisions.toggleDecided()

        for (style, look) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
            func shot(_ view: some View, _ name: String, height: CGFloat = 874) async throws {
                try await renderScreenshot(
                    view, scene: scene, size: CGSize(width: 402, height: height), style: style,
                    to: dir.appendingPathComponent("several-\(name)-\(look).png")
                )
            }
            decision.leave()
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-several", ask: 51), "card")
            let card = decision.state
            XCTAssertTrue(card.several)
            XCTAssertEqual(card.ticked, [1, 3])
            XCTAssertEqual(card.options.map(\.recommended), [true, false, true, false, false])
            XCTAssertEqual(card.options.map(\.why), ["both affect the release", "", "", "", ""])
            decision.leave()
            try await shot(DecisionsScreen(inbox: inbox, model: decisions, decision: decision, nav: nav), "decided")
        }
        decision.leave()
    }

    // An ask's files in the dark and the light looks (footplate-ios-87qs):
    // picture tiles (with You decide full width beneath), two texts, a picture
    // over the question of a card with plain options, and there a film, six
    // pictures, and both (footplate-ios-taak). Hand-run for the bead
    // note; the gate runs it too, and asserts each card's state and renders
    // non-empty PNGs into `TEST_RUNNER_DECISION_SHOTS_DIR`.
    private func renderAskFileScreens() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.noteNotificationsAsked()
        let nav = Nav(place: .decide)
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T11:30:00Z")!
        let zone = TimeZone(secondsFromGMT: 0)!

        let tileA = labelledPNG("Option A")
        let tileB = labelledPNG("Option B")
        let contextPic = timetablePNG()
        let tileAHash = sha256Hex(tileA)
        let tileBHash = sha256Hex(tileB)
        let contextPicHash = sha256Hex(contextPic)
        let pdfBytes = Data("%PDF-1.4\n".utf8)
        let pdfHash = sha256Hex(pdfBytes)
        let draftOne = Data("Keep the declared source in links.yaml.\nMove the 64 remaining links tonight after the gate turns green.".utf8)
        let draftTwo = Data("Hold the links until Friday's release train leaves at 06:00.\nKeep the old source active while the train is on the track.".utf8)
        let draftOneHash = sha256Hex(draftOne)
        let draftTwoHash = sha256Hex(draftTwo)

        home.blobs[tileAHash] = tileA
        home.blobs[tileBHash] = tileB
        home.blobs[contextPicHash] = contextPic
        home.blobs[pdfHash] = pdfBytes
        home.blobs[draftOneHash] = draftOne
        home.blobs[draftTwoHash] = draftTwo

        home.beads = [
            "yd-tiles": Bead(id: "yd-tiles", title: "Pick a tile layout", stage: "new", asks: [
                BeadAsk(
                    ask: 71, asker: "yardmaster", since: "2026-10-08T09:30:00Z",
                    question: "Which layout for the departure card?",
                    context: ["Two mockups rendered from the current tokens."],
                    options: [
                        AskOption(
                            label: "Compact", consequence: "fits four rows",
                            file: BlobRef(hash: tileAHash, kind: "image/png", bytes: Int64(tileA.count), name: "compact.png")
                        ),
                        AskOption(
                            label: "Spaced", consequence: "wider gutters",
                            file: BlobRef(hash: tileBHash, kind: "image/png", bytes: Int64(tileB.count), name: "spaced.png")
                        ),
                        AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                    ],
                    recommend: 1, why: "keeps the whole board in view", state: "open"
                ),
            ]),
            // The same tiles answered, against the recommendation.
            "yd-tiled": Bead(id: "yd-tiled", title: "Pick a tile layout", stage: "merged", asks: [
                BeadAsk(
                    ask: 74, asker: "yardmaster", since: "2026-10-08T09:30:00Z",
                    question: "Which layout for the departure card?",
                    options: [
                        AskOption(
                            label: "Compact", consequence: "fits four rows",
                            file: BlobRef(hash: tileAHash, kind: "image/png", bytes: Int64(tileA.count), name: "compact.png")
                        ),
                        AskOption(
                            label: "Spaced", consequence: "wider gutters",
                            file: BlobRef(hash: tileBHash, kind: "image/png", bytes: Int64(tileB.count), name: "spaced.png")
                        ),
                        AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                    ],
                    recommend: 1, why: "keeps the whole board in view", state: "answered", option: 2
                ),
            ]),
            "yd-texts": Bead(id: "yd-texts", title: "Pick a release note", stage: "new", asks: [
                BeadAsk(
                    ask: 72, asker: "yardmaster", since: "2026-10-08T10:00:00Z",
                    question: "Which wording for the release note?",
                    context: ["Two drafts from the branch notes."],
                    options: [
                        AskOption(
                            label: "Move tonight", consequence: "points all 64 links at the new source",
                            file: BlobRef(hash: draftOneHash, kind: "text/plain; charset=utf-8", bytes: Int64(draftOne.count), name: "tonight.txt")
                        ),
                        AskOption(
                            label: "Hold for Friday", consequence: "waits for the release train",
                            file: BlobRef(hash: draftTwoHash, kind: "text/plain; charset=utf-8", bytes: Int64(draftTwo.count), name: "friday.txt")
                        ),
                        AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                    ],
                    recommend: 1, why: "the gate is already green", state: "open"
                ),
            ]),
            "yd-ctxpic": Bead(id: "yd-ctxpic", title: "Check the timetable", stage: "new", asks: [
                BeadAsk(
                    ask: 73, asker: "yardmaster", since: "2026-10-08T10:30:00Z",
                    question: "Does the night timetable look right to ship?",
                    context: ["Rendered from tonight's schedule before tagging."],
                    options: [
                        AskOption(label: "Ship it", consequence: "tags the release tonight"),
                        AskOption(label: "Hold until morning", consequence: "waits for the day run"),
                        AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                    ],
                    recommend: 1, why: "matches the declared times", state: "open",
                    files: [
                        BlobRef(hash: contextPicHash, kind: "image/png", bytes: Int64(contextPic.count), name: "timetable.png"),
                        BlobRef(hash: pdfHash, kind: "application/pdf", bytes: Int64(pdfBytes.count), name: "schedule.pdf"),
                    ]
                ),
            ]),
        ]
        let film = BlobRef(hash: String(repeating: "f", count: 64), kind: "video/mp4", bytes: 5_557_452, name: "night-service.mp4")
        let script = BlobRef(
            hash: draftOneHash, kind: "text/plain; charset=utf-8", bytes: Int64(draftOne.count), name: "script.txt"
        )
        // The seventh is a phone's, taller than a row may be.
        let scenes = (1...7).map { number in
            let png = labelledPNG("Scene \(number)", size: number == 7 ? CGSize(width: 450, height: 900) : CGSize(width: 720, height: 405))
            let ref = BlobRef(hash: sha256Hex(png), kind: "image/png", bytes: Int64(png.count), name: "scene-\(number).png")
            home.blobs[ref.hash] = png
            return ref
        }
        func filmed(_ id: String, _ files: [BlobRef], question: String = "Does this film go on the front page?") {
            home.beads[id] = Bead(id: id, title: "A film of the night service", stage: "decide", asks: [
                BeadAsk(
                    ask: 75, asker: "yardmaster", since: "2026-10-08T10:30:00Z", question: question,
                    context: ["Round two, with the changes you asked for."],
                    options: [
                        AskOption(label: "Hold it", consequence: "it goes out as it is"),
                        AskOption(label: "Change it", consequence: "say what in a line"),
                    ],
                    state: "open", files: files
                ),
            ])
        }
        filmed("yd-film", [script, film])
        filmed("yd-scenes", Array(scenes.prefix(6)))
        let both = [script, scenes[0], scenes[6], film]
        filmed("yd-both", both)
        filmed("yd-both-long", both, question: String(repeating: "Does this film go on the front page? ", count: 6))
        home.up(Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"), head: 151, settings: Settings(), user: User(name: "jo"),
            crew: [], users: [User(name: "jo")], inbox: Inbox(), notifications: Notifications(), asks: OpenQueue()
        ))

        let picturesDir = FileManager.default.temporaryDirectory.appendingPathComponent("ask-file-shots-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: picturesDir) }
        let notePictures = NotePictures(pictures: Pictures(directory: picturesDir))
        let conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { zone })
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: FakeUnlock(),
            notePictures: notePictures, now: { now }, zone: { zone }
        )
        let dir = ProcessInfo.processInfo.environment["DECISION_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("decision-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        func openAndWait(bead: String, ask: Int64, ready: (DecisionState) -> Bool) async throws {
            decision.leave()
            try await Task.sleep(for: .milliseconds(200))
            decision.open(yard: "", bead: bead, ask: ask)
            let deadline = ContinuousClock.now + .seconds(10)
            while !(decision.state.read && ready(decision.state)), ContinuousClock.now <= deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertTrue(decision.state.read && ready(decision.state), "card \(bead) did not load its files")
        }

        for (style, look) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
            func shot(_ view: some View, _ name: String, height: CGFloat = 920) async throws {
                try await renderScreenshot(
                    view, scene: scene, size: CGSize(width: 402, height: height), style: style,
                    to: dir.appendingPathComponent("files-\(name)-\(look).png")
                )
            }

            try await openAndWait(bead: "yd-tiles", ask: 71) {
                $0.options.count == 3 && $0.options[0].file?.picture?.bytes != nil && $0.options[1].file?.picture?.bytes != nil
            }
            XCTAssertEqual(decision.state.optionsLayout, .tiles)
            decision.choose(1)
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-tiles", ask: 71), "tiles")

            try await openAndWait(bead: "yd-tiled", ask: 74) {
                $0.options.count == 3 && $0.options[0].file?.picture?.bytes != nil && $0.options[1].file?.picture?.bytes != nil
            }
            XCTAssertEqual(decision.state.standing, [2])
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-tiled", ask: 74), "tiles-answered")

            try await openAndWait(bead: "yd-texts", ask: 72) {
                $0.options.count == 3 && !($0.options[0].file?.text.isEmpty ?? true) && !($0.options[1].file?.text.isEmpty ?? true)
            }
            XCTAssertEqual(decision.state.optionsLayout, .texts)
            decision.choose(1)
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-texts", ask: 72), "texts", height: 1000)

            try await openAndWait(bead: "yd-ctxpic", ask: 73) {
                $0.contextFiles.first?.picture?.bytes != nil
            }
            XCTAssertEqual(decision.state.optionsLayout, .rows)
            decision.choose(1)
            try await shot(DecisionScreen(model: decision, yard: "", bead: "yd-ctxpic", ask: 73), "context", height: 960)

            var tops: [CGFloat] = []
            for (id, name) in [("yd-film", "film"), ("yd-scenes", "pictures"), ("yd-both", "both"), ("yd-both-long", "both-long")] {
                try await openAndWait(bead: id, ask: 75) {
                    $0.contextFiles.allSatisfy { $0.kind != .picture || $0.picture?.bytes != nil }
                }
                let screen = DecisionScreen(model: decision, yard: "", bead: id, ask: 75).environment(Films())
                try await renderScreenshot(
                    screen, scene: scene, size: CGSize(width: 402, height: 874), style: style,
                    to: dir.appendingPathComponent("files-\(name)-\(look).png")
                ) { view in
                    guard id != "yd-film" else { return }
                    let deadline = ContinuousClock.now + .seconds(10)
                    var scrollRow: UIScrollView?
                    repeat {
                        view.setNeedsLayout()
                        view.layoutIfNeeded()
                        scrollRow = self.sidewaysRow(in: view)
                        if let scrollRow, scrollRow.contentSize.width > scrollRow.bounds.width + 1 { break }
                        try await Task.sleep(for: .milliseconds(10))
                    } while ContinuousClock.now <= deadline
                    let row = try XCTUnwrap(scrollRow, "\(id) has a row of pictures that scrolls sideways")
                    XCTAssertGreaterThan(row.contentSize.width, row.bounds.width + 1, "\(id)'s picture row is laid out")
                    // Six wide ones as high as they are, and a tall one
                    // no higher than a picture alone.
                    let (count, height): (CGFloat, CGFloat) = id == "yd-scenes" ? (6, 135) : (2, 240)
                    XCTAssertEqual(row.contentSize.width, count * 240 + (count - 1) * 8, accuracy: 1)
                    XCTAssertEqual(row.bounds.height, height, accuracy: 1)
                    tops.append(row.convert(row.bounds, to: view).minY)
                }
            }
            // The film's box, 362 wide and 16 to 9, stands over the pictures;
            // and a question three times as long moves them nowhere, so it is
            // under them.
            XCTAssertEqual(tops.count, 3)
            XCTAssertGreaterThan(tops[1] - tops[0], 362 * 9 / 16)
            XCTAssertEqual(tops[2], tops[1], accuracy: 1)
        }
        decision.leave()
    }

    /// The first scroll view under `view` that is wider inside than out.
    private func sidewaysRow(in view: UIView) -> UIScrollView? {
        if let scroll = view as? UIScrollView, scroll.contentSize.width > scroll.bounds.width + 1 { return scroll }
        for child in view.subviews {
            if let found = sidewaysRow(in: child) { return found }
        }
        return nil
    }

    // The pairing card before its approval, with the door its approval
    // crosses said under its weight (plain, then sealed), the QR screen the
    // approval opens, and the screen once End ended it. The QR that is
    // pictured reads back, as a camera would read it, as the string the yard
    // answered; and the ended screen holds neither the code nor a QR.
    func testPairingScreensRender() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        let nav = Nav(place: .decide)
        let home = FakeFollowed()
        let mailroom = Mailroom()
        mailroom.setFollowers(["": home])
        let now = parseInstant("2026-10-08T11:30:00Z")!
        let key = channelPublicString(Data(repeating: 0x2A, count: 32))
        let qr = "https://my.yardr.dev#K7QM-2XPD#jo/south#\(key)"
        home.beads = ["yd-pair": Bead(id: "yd-pair", title: "Pair jo's watch", stage: "new", asks: [
            BeadAsk(
                ask: 65, question: "Pair jo's watch?", context: ["jo asked for the watch to be paired."],
                run: Run(
                    argv: ["user", "device", "pair", "jo", "watch"], command: "yardr user device pair jo watch",
                    description: "Enrol a device by a short code, or a QR code, with no token to copy"
                ),
                weight: [AskWeight(kind: "trust", line: "widens who the yard listens to: a new device watch of jo speaks as them: whoever holds its token calls as jo until the device is removed")],
                follows: [Follow(ask: 66, command: "yardr user device list jo", argv: ["user", "device", "list", "jo"], does: ["lists jo's devices"])]
            ),
        ])]
        // A code with ten minutes and half of one to run, so the minutes read
        // ten as the shot is taken.
        let ends = Date().addingTimeInterval(630)
        home.pairingAnswered = Pairing(
            user: "jo", device: "watch", code: "K7QM-2XPD", address: "https://my.yardr.dev", yard: "jo/south",
            expires: ends, channelKey: key, qr: qr
        )
        home.followsAnswered = FollowsRan(ran: 1, wait: [66], refused: "ask 66 is stale")
        let decision = DecisionModel(
            mailroom: mailroom, records: records, nav: nav,
            conversation: ConversationModel(mailroom: mailroom, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }),
            unlock: FakeUnlock(), now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        let dir = ProcessInfo.processInfo.environment["DECISION_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("decision-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        home.up(loaded())

        // Before: the door says the code is shown on this screen and to be
        // shown to nobody else, for a phone whose yard is not sealed.
        try await render(
            DecisionScreen(model: decision, yard: "", bead: "yd-pair", ask: 65),
            scene: scene, to: dir.appendingPathComponent("pair-card.png"), height: 1100
        )
        XCTAssertEqual(decision.state.door, pairDoor(sealed: false))
        XCTAssertEqual(decision.state.proposes, [
            "yardr user device pair jo watch",
            "Enrol a device by a short code, or a QR code, with no token to copy",
        ])
        XCTAssertNil(decision.state.pairing)
        // And for one whose client is sealed inside the yard's channel.
        home.sealed = true
        XCTAssertEqual(decision.state.door, pairDoor(sealed: true))
        try await render(
            DecisionScreen(model: decision, yard: "", bead: "yd-pair", ask: 65),
            scene: scene, to: dir.appendingPathComponent("pair-card-sealed.png"), height: 1100
        )

        // Approved: the QR screen stands in the card's place. The windows
        // above left the card as they closed, and tell the model so a moment
        // after, so the next one is up, and the card opened again, only once
        // they have.
        try await Task.sleep(for: .milliseconds(300))
        // The app's scene says it is in front; a hosting controller of a test
        // has none, so it is said here.
        let (window, hosting) = host(
            DecisionScreen(model: decision, yard: "", bead: "yd-pair", ask: 65).environment(\.scenePhase, .active),
            scene: scene, height: 874
        )
        try await Task.sleep(for: .milliseconds(300))
        decision.open(yard: "", bead: "yd-pair", ask: 65)
        await decision.approve()
        XCTAssertEqual(home.approvals.count, 1)
        let screen = try XCTUnwrap(decision.state.pairing)
        XCTAssertEqual(screen.phase, .showing(try XCTUnwrap(home.pairingAnswered)))
        XCTAssertEqual(decision.state.done, "Ran it, then 1 more; 1 wait: ask 66 is stale")
        try await Task.sleep(for: .milliseconds(700))
        let drawn = drawnImage(of: hosting.view, in: window)
        try write(drawn, to: dir.appendingPathComponent("pair-qr.png"), height: 874)
        XCTAssertEqual(readQRPicture(drawn.image), qr, "the QR on the screen is the string the yard answered")

        // Ended: End ended it, and no code and no QR stand, on the same screen.
        await decision.endPairing()
        XCTAssertEqual(home.endings, 1)
        XCTAssertEqual(decision.state.pairing?.phase, .over(.ended))
        try await Task.sleep(for: .milliseconds(500))
        let ended = drawnImage(of: hosting.view, in: window)
        try write(ended, to: dir.appendingPathComponent("pair-ended.png"), height: 874)
        window.isHidden = true
        XCTAssertNil(readQRPicture(ended.image), "an ended pairing draws no QR")
        decision.leave()

        // The app leaves the front: the system takes a snapshot of the screen
        // for its app switcher, kept in a file of the app's own, so the screen
        // draws no QR then. Drawn alone, with the phase the app is in, so that
        // no screen's leaving drops anything meanwhile.
        let shown = PairingScreen(user: "jo", device: "watch", phase: .showing(try XCTUnwrap(home.pairingAnswered)))
        for (phase, reads) in [(ScenePhase.active, true), (.inactive, false), (.background, false)] {
            let (aside, hosted) = host(
                ApprovedPairingView(screen: shown, onEnd: {}).padding(20).environment(\.scenePhase, phase),
                scene: scene, height: 874
            )
            try await Task.sleep(for: .milliseconds(400))
            let picture = drawnImage(of: hosted.view, in: aside)
            if phase == .background { try write(picture, to: dir.appendingPathComponent("pair-hidden.png"), height: 874) }
            aside.isHidden = true
            XCTAssertEqual(readQRPicture(picture.image) == qr, reads, "scene phase \(phase)")
        }

        // An operator's approval of a member's pairing: End is the member's
        // own, so the screen says where it ends instead.
        var theirs = shown
        theirs.user = "hal"
        theirs.canEnd = false
        let (memberWindow, memberHosted) = host(
            ApprovedPairingView(screen: theirs, onEnd: {}).padding(20).environment(\.scenePhase, .active),
            scene: scene, height: 874
        )
        try await Task.sleep(for: .milliseconds(400))
        let memberPicture = drawnImage(of: memberHosted.view, in: memberWindow)
        try write(memberPicture, to: dir.appendingPathComponent("pair-qr-member.png"), height: 874)
        memberWindow.isHidden = true
        XCTAssertEqual(readQRPicture(memberPicture.image), qr)
    }

    /// A weight sentence carrying a Trojan pack file name, as the yard
    /// sends it raw: the weighty card's second line, drawn marked beside
    /// the plain first.
    private var trojanWeight: AskWeight {
        AskWeight(kind: "code", line: "the first install of pack starter into depot yard makes file roles/trojan\u{202E}note\u{2066}.md\u{001B}\u{2028}, and the yard reads its words")
    }

    /// A run card whose command and one file are a Trojan: the command hides
    /// an override, the file's name an override, its text an override, a
    /// zero-width space and a bell.
    private var trojanBeadCommand: String { "yardr pack apply star\u{202E}ter --depot yard" }
    private var trojanBeadName: String { "roles/trojan\u{202E}note.md" }
    private var trojanBeadText: String {
        "# Trojan file\n\nThis line hides an override: \u{202E}evil\u{202C} here.\nZero\u{200B}width and a bell\u{0007} here.\n"
    }

    private func trojanBead() -> Bead {
        let run = Run(
            argv: ["pack", "apply", "starter", "--depot", "yard"], command: trojanBeadCommand,
            description: "Import a pack into a depot",
            files: [RunFile(name: trojanBeadName, text: trojanBeadText)]
        )
        return Bead(id: "yd-trojan", asks: [BeadAsk(ask: 64, question: "Install the starter pack in depot yard?", run: run)])
    }

    /// A source add's run card: its command and help line, and the two texts
    /// it carries, a declaration and a command file, in the yard's order.
    private func sourceBead() -> Bead {
        let declaration = "name: ledger\nabout: The ledger service\ncalls:\n  read:\n    about: Read an entry\n    in: {}\n    out: {}\n"
        let ping = "#!/bin/sh\nset -eu\n# The ledger answers, or the call fails.\nexec curl --fail --silent \"${LEDGER_BASE:?}/ping\"\n"
        let run = Run(
            argv: ["source", "add", "ledger.yaml"], command: "yardr source add ledger.yaml", description: "Add a source to the yard",
            files: [RunFile(name: "ledger.yaml", text: declaration), RunFile(name: "ping", text: ping)]
        )
        return Bead(id: "yd-source", title: "Add the ledger source", stage: "new", asks: [
            BeadAsk(
                ask: 61, question: "Add the source ledger?", context: ["ledger.yaml declares one read call."], run: run,
                weight: [AskWeight(kind: "code", line: "brings a program the yard will run: ping, for the source ledger")]
            ),
        ])
    }

    /// A run card with two follow-on commands, the second weighty, as the yard
    /// serves it: the card's own weight holds every class of theirs. `hidden`
    /// gives the first's help line a zero-width space and the second's command
    /// an override, for the marks the card draws.
    private func chainedBead(hidden: Bool = false) -> Bead {
        let weight = AskWeight(kind: "trust", line: "widens who the yard listens to: the group pr-reviewers may call the source github")
        let run = Run(argv: ["line", "apply", "yardr-packs"], command: "yardr line apply yardr-packs", description: "Applies the line yardr-packs to its depot")
        return Bead(id: hidden ? "yd-chain-hidden" : "yd-chain", title: "Give the review stage its reviewers", stage: "new", asks: [
            BeadAsk(
                ask: 81, question: "Apply the line yardr-packs to depot yardr-packs?",
                context: ["The line names the group pr-reviewers; the two commands after it fill it."],
                run: run, weight: [weight],
                follows: [
                    Follow(
                        ask: 82, command: "yardr group set pr-reviewers model=opus", argv: ["group", "set", "pr-reviewers", "model=opus"],
                        does: [hidden ? "sets the model of the group\u{200B} pr-reviewers to opus" : "sets the model of the group pr-reviewers to opus"]
                    ),
                    Follow(
                        ask: 83, command: hidden ? "yardr source grant github read\u{202E} --group pr-reviewers" : "yardr source grant github read --group pr-reviewers",
                        argv: ["source", "grant", "github", "read", "--group", "pr-reviewers"],
                        does: ["lets the group pr-reviewers make the read calls of the source github", "they read it with the yard's credential"],
                        weight: [weight]
                    ),
                ]
            ),
        ])
    }

    /// A question whose first option carries a follow-on, run when that option
    /// is picked and not otherwise.
    private func landingBead() -> Bead {
        Bead(id: "yd-land", title: "Land the departures cache", stage: "new", asks: [
            BeadAsk(
                ask: 91, question: "Land the departures cache today, or after Friday's release?",
                options: [
                    AskOption(label: "Land it today", consequence: "the cache reaches main tonight"),
                    AskOption(label: "After Friday", consequence: "it waits in the yard until the release is out"),
                    AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                ],
                recommend: 1, why: "review found nothing to change",
                follows: [Follow(ask: 92, option: 1, command: "yardr depot tidy --merged", argv: ["depot", "tidy", "--merged"], does: ["removes the worktrees of landed beads"])]
            ),
        ])
    }

    /// A stage's card whose first option sends the bead back, which the yard
    /// says needs words.
    private func sendingBackBead() -> Bead {
        Bead(id: "yd-back", title: "Fix the count", stage: "review", asks: [
            BeadAsk(
                ask: 95, asker: "yardmaster", since: "2026-10-08T09:30:00Z",
                question: "The review found a fault. Send the bead back?",
                context: ["The counts on the board are off by one."],
                options: [
                    AskOption(label: "Send back to new", consequence: "The bead goes back to new, with your words as the note", noteRequired: true),
                    AskOption(label: "Try again", consequence: "the reviewer looks once more"),
                    AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                ]
            ),
        ])
    }

    /// The view as it is drawn, after `act` where the test gives one: a press
    /// made on the card once it is up, drawn as it leaves the card.
    @discardableResult
    private func render(
        _ view: some View, scene: UIWindowScene, to file: URL, height: CGFloat = 874, after act: (() async -> Void)? = nil
    ) async throws -> UIImage {
        let (window, hosting) = host(view, scene: scene, height: height)
        try await Task.sleep(for: .milliseconds(700))
        if let act {
            await act()
            await Task.yield()
            hosting.view.setNeedsLayout()
            hosting.view.layoutIfNeeded()
        }
        let rendered = drawnImage(of: hosting.view, in: window)
        try write(rendered, to: file, height: height)
        window.isHidden = true
        return rendered.image
    }

    /// The card with the file a row of it opens, as it is presented: the
    /// sheet is drawn from the window, since a modal is no part of the
    /// hosting view's hierarchy. Presenting it is no leaving the card, so
    /// the model still holds the text; shutting it takes the sheet away.
    private func renderSheet(_ view: some View, of decision: DecisionModel, opening index: Int, scene: UIWindowScene, to file: URL) async throws {
        let (window, hosting) = host(view, scene: scene, height: 874)
        // The card is up before a row of it is tapped: the screen shown
        // before it has left, and has told the model so.
        try await Task.sleep(for: .milliseconds(700))
        let deadline = ContinuousClock.now + .seconds(10)
        while !decision.state.read, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        decision.openText(index)
        while hosting.presentedViewController == nil, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNotNil(hosting.presentedViewController, "the row did not open its file")
        // The sheet's rise takes its time to settle.
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertNotNil(decision.state.text, "presenting the sheet left the card")
        try write(drawnImage(of: window, in: window), to: file, height: 874)
        decision.closeText()
        while hosting.presentedViewController != nil, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertNil(hosting.presentedViewController, "shutting the file left its sheet")
        window.isHidden = true
    }

    private func host(_ view: some View, scene: UIWindowScene, height: CGFloat) -> (UIWindow, UIHostingController<AnyView>) {
        let hosting = UIHostingController(rootView: AnyView(view))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: height)
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        hosting.view.frame = window.bounds
        return (window, hosting)
    }

    private func image(of drawn: UIView, in window: UIWindow) -> UIImage {
        drawnImage(of: drawn, in: window).image
    }

    private func drawnImage(of drawn: UIView, in window: UIWindow) -> (image: UIImage, drew: Bool) {
        drawn.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        var drew = false
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            drew = drawn.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return (image, drew)
    }

    private func snapshot(_ drawn: UIView, in window: UIWindow, to file: URL, height: CGFloat) throws {
        try write(drawnImage(of: drawn, in: window), to: file, height: height)
    }

    private func write(_ drawn: (image: UIImage, drew: Bool), to file: URL, height: CGFloat) throws {
        let image = drawn.image
        let png = try XCTUnwrap(image.pngData(), "the rendered screen has no PNG")
        XCTAssertEqual(image.size, CGSize(width: 402, height: height))
        try png.write(to: file)
        assertDrawn(image, drew: drawn.drew)
    }

    /// Count rust-colored pixels in a rendered screen region. This catches a
    /// line that still contains the right model data but is drawn without its
    /// invisible-character marks.
    private func accentPixels(in image: UIImage, around rect: CGRect) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = width * 4
        let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: height * bytesPerRow)
        defer { pixels.deallocate() }
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo
        ) else { return 0 }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let scale = image.scale
        let x0 = max(0, Int(rect.minX * scale))
        let y0 = max(0, Int(rect.minY * scale))
        let x1 = min(width, Int(rect.maxX * scale))
        let y1 = min(height, Int(rect.maxY * scale))
        var count = 0
        for y in y0..<y1 {
            for x in x0..<x1 {
                let offset = y * bytesPerRow + x * 4
                let red = Int(pixels[offset])
                let green = Int(pixels[offset + 1])
                let blue = Int(pixels[offset + 2])
                if red > green + 25 && green > blue + 15 {
                    count += 1
                }
            }
        }
        return count
    }

    /// The text views of the screen: a card's fields among them.
    private func textViews(in view: UIView) -> [UITextView] {
        ((view as? UITextView).map { [$0] } ?? []) + view.subviews.flatMap { textViews(in: $0) }
    }

    /// The scroll views that scroll sideways: the code blocks, which are
    /// short, beside the card's own, which fills the window.
    private func horizontalScrolls(in view: UIView) -> [UIScrollView] {
        var found = view.subviews.flatMap { horizontalScrolls(in: $0) }
        if let scroll = view as? UIScrollView, !(scroll is UITextView), scroll.bounds.height < 400 { found.append(scroll) }
        return found
    }

    /// What a source credential's value reaches, in the yard's words (the
    /// crm lines of docs/api.md at yardr a9100140c).
    private static let crmReach = [
        "lands in: the source's env_file, or sources/crm.env in the yard's home when it has none",
        "read by: declared calls (yardr call crm ...) and the source's check, from the file at each call",
        "not reached: thread commands (yardr reply, thread open, thread state), which read the speaker's own file; a crew member's is given with --for-crew",
        "mint: where the source mints, these names are its inputs; a static token beside them is left as it is, and not used while they are set",
    ]

    private func loaded() -> Loaded {
        Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"),
            head: 151,
            settings: Settings(),
            user: User(name: "jo", cursor: 12, notificationCursor: 10),
            crew: [CrewMember(name: "yardmaster", enabled: true, state: "running", status: "working", loginScreen: false)],
            users: [User(name: "jo")],
            inbox: Inbox(),
            notifications: Notifications(),
            asks: OpenQueue(open: [
                OpenAsk(bead: "yd-links", beadTitle: "Move the links", ask: 3, question: "Move this yard's links to the declared source now?", asker: "yardmaster", since: "2026-10-08T09:30:00Z"),
                OpenAsk(bead: "yd-map", beadTitle: "Who wrote in", ask: 7, question: "Who is U024BE7LH on slack?", asker: "yardmaster", since: "2026-10-08T09:30:00Z", identity: Identity(source: "slack", sender: "U024BE7LH", channel: "C1"), weight: [AskWeight(kind: "as-user", line: "writes who a sender is: U024BE7LH on slack becomes a user of the yard"), trojanWeight]),
                OpenAsk(bead: "yd-tidy", beadTitle: "Tidy the sidings", ask: 9, question: "Remove the merged worktrees now?", asker: "yardmaster", since: "2026-10-08T09:30:00Z"),
            ], decided: [
                DecidedAsk(bead: "yd-greet", beadTitle: "The greeting", ask: 5, question: "What should the tone of the greeting be?", state: "declined"),
            ])
        )
    }

    private func beads(carrying png: Data) -> [String: Bead] {
        let body = """
        The links file declares the new source. See https://example.com/links for the old and the new address.

        Move them with:

        ```
        yardr bead show yd-train
        ```
        """
        return [
            "yd-links": Bead(
                id: "yd-links", title: "Move the links",
                body: body,
                stage: "new",
                notes: [
                    BeadNote(seq: 1, kind: "note", author: "builder", text: "The test passed on a copy of the links file.", at: "2026-10-08T09:30:00Z"),
                    BeadNote(
                        seq: 2, kind: "note", author: "yardmaster", text: "Checked: `links.yaml` is **valid**.", at: "2026-10-08T10:15:00Z",
                        files: [BlobRef(hash: sha256Hex(png), kind: "image/png", bytes: Int64(png.count), name: "timetable.png")]
                    ),
                ],
                asks: [
                    BeadAsk(
                        ask: 3, asker: "yardmaster", since: "2026-10-08T09:30:00Z",
                        question: "Move this yard's links to the declared source now?",
                        context: [
                            "The links file declares the new source; **64 links** still point at the old one.",
                            "yd-train leaves nightly with what is green.",
                        ],
                        options: [
                            AskOption(label: "Move them now", consequence: "all 64 links point at the new source tonight"),
                            AskOption(label: "After Friday", consequence: "keep the old source until the release is out"),
                            AskOption(label: "You decide", consequence: "leave it to yardmaster"),
                        ],
                        recommend: 1, why: "the test passed", about: [AboutBead(id: "yd-train", title: "Release train", stage: "new")]
                    ),
                ]
            ),
            "yd-train": Bead(
                id: "yd-train", title: "Release train",
                body: "The release **train** leaves nightly with what is green. See https://example.com/train for the timetable.",
                stage: "new",
                notes: [
                    BeadNote(seq: 1, kind: "note", author: "builder", text: "Started. The timetable is kept at https://example.com/timetable.", at: "2026-10-08T09:30:00Z"),
                    BeadNote(seq: 2, kind: "note", author: "reviewer", text: "The **nightly** run is `green`.", at: "2026-10-08T10:15:00Z"),
                ],
                asks: []
            ),
            "yd-login": Bead(id: "yd-login", title: "Claude Code sign-in", stage: "new", asks: [
                BeadAsk(
                    ask: 34, question: "Paste what Claude Code's sign-in page gave you",
                    context: [
                        "Sign in on this page: https://claude.ai/oauth/authorize?code=true&client_id=9d1c250a-e61b-44d9-88ed-5944d1962f5e&response_type=code&scope=user%3Ainference&state=Xk3v",
                        "Claude Code's login waits for what the page gives you (Paste code here if prompted >).",
                        "What you type goes to the login in the yard's memory and is kept nowhere.",
                    ],
                    secret: Secret(env: ["INPUT"], line: "a secret: INPUT, for the waiting login claude-ab12", login: "claude-ab12"),
                    weight: [AskWeight(kind: "credential", line: "INPUT, for the waiting login claude-ab12")]
                ),
            ]),
            "yd-key": Bead(id: "yd-key", title: "Claude Code API key", stage: "new", asks: [
                BeadAsk(
                    ask: 22, question: "What is the API key Claude Code runs with?",
                    context: ["yardmaster is at Claude Code's login screen."],
                    secret: Secret(
                        env: ["ANTHROPIC_API_KEY"],
                        line: "a secret: ANTHROPIC_API_KEY, the API key Claude Code runs with, asked for crew member yardmaster; it is read by every Claude Code session that burns the operator's login, from its next start",
                        harness: "claude", crew: "yardmaster"
                    ),
                    weight: [AskWeight(kind: "credential", line: "ANTHROPIC_API_KEY, the API key Claude Code runs with, asked for crew member yardmaster")]
                ),
            ]),
            "yd-two": Bead(id: "yd-two", title: "Two names", stage: "new", asks: [
                BeadAsk(
                    ask: 71, question: "What are the two names the source asks for?",
                    context: ["The source check needs both names before it runs."],
                    secret: Secret(source: "crm", env: ["PROOF_ONE", "PROOF_TWO"], line: "two names at once", reach: Self.crmReach),
                    weight: [AskWeight(kind: "credential", line: "gives a credential or an address to the yard")]
                ),
            ]),
            "yd-map": Bead(id: "yd-map", title: "Who wrote in", stage: "new", asks: [
                BeadAsk(
                    ask: 7, question: "Who is U024BE7LH on slack?",
                    context: ["a delivery arrived from U024BE7LH in C1, who maps to nobody."],
                    options: [
                        AskOption(label: "jo", consequence: "messages from U024BE7LH count as jo's"),
                        AskOption(label: "Someone new", consequence: "pick this and write the new user's name with your answer"),
                        AskOption(label: mappingNobody, consequence: "ignores U024BE7LH in slack"),
                        AskOption(label: youDecide, consequence: "leave it to yardmaster"),
                    ],
                    recommend: 1, why: "jo wrote from this workspace before",
                    identity: Identity(source: "slack", sender: "U024BE7LH", channel: "C1"),
                    weight: [AskWeight(kind: "as-user", line: "writes who a sender is: U024BE7LH on slack becomes a user of the yard"), trojanWeight]
                ),
            ]),
        ]
    }
}
