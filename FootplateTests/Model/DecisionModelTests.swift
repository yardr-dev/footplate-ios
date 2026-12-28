@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// The decisions list and one decision (design 3.5, 3.4) against the
// fake yard, over a real follower: a weighty pick sends `weighed` only
// after the unlock passed or the number was typed back, and nothing
// after a cancelled one; nobody and you decide go without the gate; a
// run ask is approved behind the unlock, a secret ask the phone does
// not offer shows its command and sends nothing, and what it offers —
// the login's code anywhere, every secret where the yard is reached
// sealed — is given behind the unlock, and a refused answer shows the
// yard's sentence with the per-type command;
// the queue is read open-only on the load and on each `noted` event, and
// whole where the Decide place appears or reloads, after the person's own
// decision, and when an open card's ask leaves the open list, so Later,
// Decline and a pick move the card to
// Decided at once; the ask's context is on the card from
// the read, a details row for the card's own bead stands first on every
// card and one for each bead the ask is about after it, each opening to
// the bead's description and notes, and Ask about this opens the
// coordinator's conversation with the bead's id first in its draft;
// an ask's default is said on its open card and marks its option, a card
// the yard took says so and Change sends a pick (none on a closed bead, and
// a refused Change reads the card again), and the list keeps the asks that
// name a default in two quiet groups outside its count, over a stand-in yard,
// the row of one the yard takes while the list is in front moving to the
// second group with one whole read (footplate-ios-kddj).
@MainActor
final class DecisionModelTests: XCTestCase {
    private var fake: FakeYard!
    private var clock: TestClock!
    private var yards: Yards!
    private var follower: Follower!
    private var records: Records!
    private var nav: Nav!
    private var mailroom: Mailroom!
    private var conversation: ConversationModel!
    private var unlock: FakeUnlock!
    /// Where the pictures of the details rows' notes are kept, apart from
    /// the phone's own.
    private var picturesDir: URL!

    private let fixedNow = parseInstant("2026-10-08T11:30:00Z")!

    override func setUp() async throws {
        try await super.setUp()
        picturesDir = FileManager.default.temporaryDirectory.appendingPathComponent("note-pictures-\(UUID().uuidString)")
        fake = FakeYard()
        clock = TestClock()
        unlock = FakeUnlock()
        let session = fake.session()
        let token = fake.token(yardName: "laptop")
        records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: session)
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: token))
        nav = Nav(place: .decide)
        yards = Yards(clock: clock, foreground: true)
        let client = try fake.edge().yard(device: token, session: session, name: "laptop")
        follower = yards.follow(client)
        let now = fixedNow
        mailroom = Mailroom(clock: clock, now: { now })
        mailroom.setFollowers(["laptop": follower])
        conversation = ConversationModel(mailroom: mailroom, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! })
        _ = try await follower.waitFor("laptop up") { $0.status == .up }
    }

    override func tearDown() async throws {
        conversation?.leave()
        follower?.close()
        yards?.close()
        fake?.closeStreams()
        try? FileManager.default.removeItem(at: picturesDir)
        try await super.tearDown()
    }

    private func decision(
        now: @escaping @Sendable () -> Date? = { nil },
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) -> DecisionModel {
        let fixed = fixedNow
        return DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: unlock,
            notePictures: NotePictures(pictures: Pictures(directory: picturesDir)),
            now: { now() ?? fixed }, zone: { TimeZone(secondsFromGMT: 0)! }, sleep: sleep
        )
    }

    private func decisions() -> DecisionsModel {
        let now = fixedNow
        return DecisionsModel(
            records: records, mailroom: mailroom, nav: nav,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
    }

    private func opened(_ bead: String, _ ask: Int64, as model: DecisionModel? = nil) async -> DecisionModel {
        nav.openDecision(yard: "laptop", bead: bead, ask: ask)
        let model = model ?? decision()
        model.open(yard: "laptop", bead: bead, ask: ask)
        _ = await waitFor("the card \(bead)", state: { model.state }) { $0.read }
        return model
    }

    private func waitFor<T>(_ what: String, state: @escaping @MainActor () -> T, match: (T) -> Bool) async -> T {
        let deadline = ContinuousClock.now + .seconds(10)
        while true {
            let value = state()
            if match(value) { return value }
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what); last=\(value)")
                return value
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func calls(_ method: String) -> [[String: Any]] {
        fake.allRequests
            .filter { $0.path == "/user/call/\(method)" }
            .map { $0.bodyObject() }
    }

    /// The yard notes `bead`, and the open asks then read `open`, where
    /// the test says (it scripts the yard's answer itself where not): the
    /// ended stream is opened again as the clock moves, and carries the
    /// event. A noted event reads the open asks alone.
    private func noted(_ seq: Int64, _ bead: String, open: [String]? = nil) async {
        if let open {
            fake.nextFor(yard: "laptop", path: "/user/call/UserOpenAsks", FakeResponse.json(200, Self.openAsks(open: open)))
        }
        fake.stream(lines: [#"{"seq": \#(seq), "kind": "noted", "actor": "jo", "bead": "\#(bead)", "at": "2026-10-08T11:30:00Z", "data": {"note": 4}}"#])
        for _ in 0..<30 {
            clock.advance(.seconds(3))
            try? await Task.sleep(for: .milliseconds(20))
            if mailroom.boards["laptop"]?.beadEvents[bead] == seq { return }
        }
        XCTFail("the noted event for \(bead) never reached the board")
    }

    func testAWeightyPickSendsWeighedOnlyAfterTheUnlockPassed() async {
        let card = await opened("yd-map", 7)
        let state = card.state
        XCTAssertEqual(state.weighty, ["WEIGHTY · as-user: writes who a sender is: U024BE7LH on slack becomes a user of the yard"])
        XCTAssertEqual(state.question, "Who is U024BE7LH on slack?")
        XCTAssertEqual(state.options.map(\.label), ["jo", "Someone new", "Nobody — ignore this sender", "You decide"])
        XCTAssertTrue(state.options[0].recommended)
        XCTAssertEqual(
            state.options.map(\.why), ["jo wrote from this workspace before", "", "", ""],
            "the why is the recommended option's alone"
        )
        XCTAssertNil(state.recommendedLine, "one of the options is the recommended")
        XCTAssertNil(state.elsewhere)

        // Pick with no option chosen does nothing.
        await card.pick()
        XCTAssertTrue(calls("AnswerAsk").isEmpty)

        // Cancelled: nothing is sent, and the choice stays.
        unlock.promptResults = [false]
        card.choose(1)
        await card.pick()
        XCTAssertEqual(unlock.reasons, ["pick jo in laptop"])
        XCTAssertTrue(calls("AnswerAsk").isEmpty)
        XCTAssertEqual(card.state.chosen, 1)
        XCTAssertNil(card.state.unlocking)
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-map", ask: 7)])

        // A choice cannot change and another pick cannot start while the
        // prompt is open. A new bead event also cancels an approval of the
        // old card, which must be read again before a weighed answer.
        unlock.holdNextPrompt = true
        let heldPick = Task { @MainActor in await card.pick() }
        await unlock.waitForPrompt()
        card.choose(2)
        XCTAssertEqual(card.state.chosen, 1)
        XCTAssertNotNil(card.state.unlocking)
        await card.pick()
        XCTAssertEqual(unlock.reasons.count, 2, "a second prompt cannot start")
        await noted(152, "yd-map", open: [Self.links, Self.map, Self.tidy])
        await unlock.resumePrompt(true)
        await heldPick.value
        XCTAssertTrue(calls("AnswerAsk").isEmpty, "a card changed while its unlock was open")
        XCTAssertEqual(card.state.error, "The card changed while the unlock was open. Review it before answering.")

        // After reviewing the current card again, the passed pick goes
        // with weighed, and the card is left.
        card.choose(1)
        unlock.promptResults = [true]
        await card.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 1)
        let body = calls("AnswerAsk")[0]
        XCTAssertEqual(body["bead"] as? String, "yd-map")
        XCTAssertEqual(body["ask"] as? Int, 7)
        XCTAssertEqual(body["option"] as? Int, 1)
        XCTAssertEqual(body["actor"] as? String, "jo")
        XCTAssertEqual(body["weighed"] as? Bool, true)
        XCTAssertNil(body["shown"], "a card with no follow-ons says nothing of them")
        XCTAssertEqual(nav.decidePath, [])
        card.leave()
        await checkQuestionFollowOns()
        await checkAPickThatNeedsWords()
        await checkAPullOnTheCard()
    }

    // A pull on the card (footplate-ios-s9hd) reads its bead again and leaves
    // what the person chose and typed. Why a read failed is said until one
    // comes, and a read that a later one replaced says nothing.
    private func checkAPullOnTheCard() async {
        func bead(_ question: String) -> FakeResponse {
            FakeResponse.json(200, #"{"result": {"id": "yd-pull", "title": "Pull", "stage": "review", "labels": [], "notes": [], "asks": [{"ask": 82, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": "\#(question)", "options": [{"label": "Now"}, {"label": "Later on"}], "state": "open"}]}}"#)
        }
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", bead("When?"))
        let card = await opened("yd-pull", 82)
        card.choose(2)
        card.words("after the shed")

        fake.nextFor(yard: "laptop", path: "/user/call/Bead", bead("When, then?"))
        await card.refresh()
        XCTAssertEqual(card.state.question, "When, then?")
        XCTAssertEqual(card.state.chosen, 2)
        XCTAssertEqual(card.state.words, "after the shed")

        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.away())
        await card.refresh()
        XCTAssertNotNil(card.state.error)
        XCTAssertEqual(card.state.question, "When, then?", "the card read stays")
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", bead("When, then?"))
        await card.refresh()
        XCTAssertNil(card.state.error)
        XCTAssertEqual(card.state.chosen, 2)

        // Held reads: the first is replaced by the second, which is out still
        // when the first ends.
        let asked: @MainActor () -> Int = { self.calls("Bead").filter { $0["bead"] as? String == "yd-pull" }.count }
        let before = asked()
        fake.delay("/user/call/Bead", .seconds(30))
        fake.delay("/user/call/Bead", .seconds(30))
        let replaced = Task { @MainActor in await card.refresh() }
        _ = await waitFor("the first pull's read", state: asked) { $0 == before + 1 }
        let standing = Task { @MainActor in await card.refresh() }
        _ = await waitFor("the second pull's read", state: asked) { $0 == before + 2 }
        await replaced.value
        XCTAssertNil(card.state.error, "a replaced read says nothing")
        card.leave()
        await standing.value
    }

    // An option the yard says needs words goes only with them: none, or only
    // spaces, makes no call and asks for no unlock, and with them the pick
    // passes the gate and takes them along. An option that says nothing of it
    // goes with none.
    private func checkAPickThatNeedsWords() async {
        let answersBefore = calls("AnswerAsk").count
        let unlocksBefore = unlock.reasons.count
        let bead = #"{"result": {"id": "yd-back", "title": "Send it back", "stage": "review", "labels": [], "notes": [], "asks": [{"ask": 81, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": "Send it back?", "options": [{"label": "Send back to new", "consequence": "the bead goes back to new, with your words as the note", "note_required": true}, {"label": "Try again", "consequence": "the reviewer looks once more"}], "state": "open", "weight": [{"class": "trust", "line": "sends work back"}]}]}}"#
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, bead))
        let card = await opened("yd-back", 81)
        XCTAssertEqual(card.state.options.map(\.noteRequired), [true, false])
        XCTAssertFalse(card.state.needsWords, "nothing is chosen yet")
        card.choose(1)
        XCTAssertTrue(card.state.needsWords)
        await card.pick()
        card.words(" \n ")
        await card.pick()
        XCTAssertEqual(calls("AnswerAsk").count, answersBefore)
        XCTAssertEqual(unlock.reasons.count, unlocksBefore, "no unlock for a pick that cannot go")
        card.words("the counts are off")
        await card.pick()
        XCTAssertEqual(unlock.reasons.count, unlocksBefore + 1)
        XCTAssertEqual(calls("AnswerAsk").count, answersBefore + 1)
        XCTAssertEqual(calls("AnswerAsk")[answersBefore]["option"] as? Int, 1)
        XCTAssertEqual(calls("AnswerAsk")[answersBefore]["words"] as? String, "the counts are off")
        card.leave()

        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, bead))
        let other = await opened("yd-back", 81)
        other.choose(2)
        XCTAssertFalse(other.state.needsWords)
        await other.pick()
        XCTAssertEqual(calls("AnswerAsk").count, answersBefore + 2)
        XCTAssertEqual(calls("AnswerAsk")[answersBefore + 1]["option"] as? Int, 2)
        XCTAssertNil(calls("AnswerAsk")[answersBefore + 1]["words"])
        other.leave()
    }

    func testWithoutAScreenLockTheNumberTypedBackStandsForTheUnlock() async {
        unlock.gateValue = .typeBack
        let card = await opened("yd-map", 7)
        XCTAssertFalse(card.state.typeBack, "no field before a gated pick is chosen")
        card.choose(2)
        card.words("hal")
        XCTAssertTrue(card.state.typeBack)
        card.typed("8")
        await card.pick()
        XCTAssertEqual(card.state.error, "ask 7's number was not typed back, so nothing was done")
        XCTAssertTrue(calls("AnswerAsk").isEmpty)
        card.typed("7")
        // The right number is used up: a pick the yard then fails leaves
        // none typed, and it is typed again for the next.
        fake.nextFor(yard: "laptop", path: "/user/call/AnswerAsk", .away())
        await card.pick()
        XCTAssertEqual(card.state.typed, "")
        XCTAssertEqual(card.state.error, "Not answered: The yard is away: the edge cannot reach it.")
        card.typed("7")
        await card.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 2)
        XCTAssertEqual(calls("AnswerAsk")[1]["option"] as? Int, 2)
        XCTAssertEqual(calls("AnswerAsk")[1]["words"] as? String, "hal")
        XCTAssertEqual(calls("AnswerAsk")[1]["weighed"] as? Bool, true)

        // A login's code is always behind the gate, so the number is
        // wanted at once.
        card.leave()
        let login = await opened("yd-login", 34)
        XCTAssertTrue(login.state.typeBack)
        login.typed("35")
        await login.give(values: ["INPUT": "the-code"])
        XCTAssertEqual(login.state.error, "ask 34's number was not typed back, so nothing was done")
        XCTAssertTrue(calls("GiveSecret").isEmpty)
        login.typed("34")
        await login.give(values: ["INPUT": "the-code"])
        XCTAssertEqual(calls("GiveSecret").count, 1)
        XCTAssertEqual(calls("GiveSecret")[0]["weighed"] as? Bool, true)
    }

    func testNobodyAndYouDecideGoWithoutTheGate() async {
        let card = await opened("yd-map", 7)
        card.choose(3)
        await card.pick()
        card.leave()
        nav.openDecision(yard: "laptop", bead: "yd-map", ask: 7)
        card.open(yard: "laptop", bead: "yd-map", ask: 7)
        card.choose(4)
        await card.pick()
        XCTAssertTrue(unlock.reasons.isEmpty, "no prompt was asked")
        XCTAssertEqual(calls("AnswerAsk").map { $0["option"] as? Int }, [3, 4])
        XCTAssertTrue(calls("AnswerAsk").allSatisfy { $0["weighed"] == nil }, "weighed is sent only after a passed gate")
        XCTAssertTrue(calls("AnswerAsk").allSatisfy { $0["shown"] == nil }, "no follow-ons are drawn, and none is said to be")
    }

    // The screen of the card a new one replaced goes after the new one opened,
    // or appears once more and goes: the new card stays live, following its
    // yard and taking an answer.
    func testAnEarlierCardsScreenLateLeavesTheNewCardLive() async {
        let orders: [(String, @MainActor (DecisionModel) -> Void)] = [
            ("goes late", { $0.leave(yard: "laptop", bead: "yd-links", ask: 3) }),
            ("appears and goes late", {
                $0.open(yard: "laptop", bead: "yd-links", ask: 3)
                $0.leave(yard: "laptop", bead: "yd-links", ask: 3)
            }),
        ]
        var seq: Int64 = 152
        for (what, earlier) in orders {
            let model = await opened("yd-links", 3)
            // The path is replaced, as a row of Chat replaces it.
            nav.showDecision(yard: "laptop", bead: "yd-map", ask: 7)
            model.open(yard: "laptop", bead: "yd-map", ask: 7)
            earlier(model)
            _ = await waitFor("the new card as the old screen \(what)", state: { model.state }) { $0.read && $0.ask == 7 }
            let reads: @MainActor () -> Int = { self.calls("Bead").filter { $0["bead"] as? String == "yd-map" }.count }
            let before = reads()
            await noted(seq, "yd-map", open: [Self.links, Self.map, Self.tidy])
            _ = await waitFor("the new card read again as the old screen \(what)", state: reads) { $0 > before }
            seq += 1
            // The pick is weighty: past the unlock only a card on the screen
            // sends it, and the card leaves once the yard takes it.
            model.choose(1)
            await model.pick()
            XCTAssertEqual(calls("AnswerAsk").last?["bead"] as? String, "yd-map", "the old screen \(what)")
            XCTAssertEqual(nav.decidePath, [], "the old screen \(what)")
            model.leave()
        }
        XCTAssertEqual(calls("AnswerAsk").count, 2)
    }

    // A card on the screen replaced by another, as a notification's tap does:
    // SwiftUI would keep a screen whose value only changed, and a kept screen
    // does not appear again, so the second card would never be opened.
    func testACardReplacedOnTheScreenIsOpened() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first, "no window scene to show in")
        let now = fixedNow
        let inbox = InboxModel(
            pairer: Pairer(edge: try fake.edge(), records: records), records: records,
            followers: { [follower] in ["laptop": follower!] }, mailroom: mailroom, nav: nav,
            unlock: unlock, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        let model = decision()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: DecisionsScreen(inbox: inbox, model: decisions(), decision: model, nav: nav)
        )
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            model.leave()
        }
        nav.showDecision(yard: "laptop", bead: "yd-links", ask: 3)
        _ = await waitFor("the first card", state: { model.state }) { $0.read && $0.ask == 3 }
        nav.showDecision(yard: "laptop", bead: "yd-map", ask: 7)
        _ = await waitFor("the second card", state: { model.state }) { $0.read && $0.ask == 7 }
    }

    func testARunAskIsApprovedBehindTheUnlock() async {
        let card = await opened("yd-tidy", 9)
        let state = card.state
        XCTAssertTrue(state.approvable)
        XCTAssertNil(state.elsewhere)
        // The yard's own sentence ("deletes 12 directories under ...") is
        // not drawn: the card is its command and its help line.
        XCTAssertEqual(state.proposes, ["yardr depot tidy --merged", "removes the worktrees of landed beads"])
        XCTAssertEqual(state.files, [], "no other run card opens a text")
        XCTAssertEqual(state.follows, [], "no other run card carries a follow-on")
        XCTAssertNil(state.door, "no other run card says a door")
        XCTAssertNil(state.pairing)
        // A run ask is approved, not picked, and wants nothing chosen.
        await card.pick()
        XCTAssertTrue(calls("AnswerAsk").isEmpty)

        unlock.promptResults = [false]
        await card.approve()
        XCTAssertEqual(unlock.reasons, ["approve yardr depot tidy --merged in laptop"])
        XCTAssertTrue(calls("ApproveAsk").isEmpty, "a cancelled unlock sends nothing")
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-tidy", ask: 9)])

        unlock.promptResults = [true]
        await card.approve()
        XCTAssertEqual(calls("ApproveAsk").count, 1)
        XCTAssertEqual(calls("ApproveAsk")[0]["weighed"] as? Bool, true)
        XCTAssertNil(calls("ApproveAsk")[0]["shown"], "a card with no follow-ons says nothing of them")
        XCTAssertEqual(nav.decidePath, [])
        card.leave()
        await checkRunCardWithFollowOns()

        // Without a screen lock the number typed back stands for the
        // unlock, wanted at once since a run wants nothing picked.
        let approvalsBeforeTypeBack = calls("ApproveAsk").count
        unlock.gateValue = .typeBack
        let typed = await opened("yd-tidy", 9)
        XCTAssertTrue(typed.state.typeBack)
        typed.typed("8")
        await typed.approve()
        XCTAssertEqual(typed.state.error, "ask 9's number was not typed back, so nothing was done")
        typed.typed("9")
        await typed.approve()
        XCTAssertEqual(calls("ApproveAsk").count, approvalsBeforeTypeBack + 1)

        // A yard from before yardr v0.15.0 takes no weighed: after the same
        // unlock the call is made again without it and goes through, with
        // no refusal or command in the card's place.
        let approvalsBeforeOldYard = calls("ApproveAsk").count
        fake.setTakes(yardName: "laptop", method: "ApproveAsk", ["bead", "ask", "actor"])
        typed.leave()
        let older = await opened("yd-tidy", 9)
        older.typed("9")
        await older.approve()
        // Its first attempt includes `weighed`, the old yard refuses it, and
        // the retry leaves it out.
        let oldYardApprovals = Array(calls("ApproveAsk").dropFirst(approvalsBeforeOldYard))
        XCTAssertEqual(oldYardApprovals.map { $0["weighed"] as? Bool }, [true, nil])
        XCTAssertNil(older.state.error)
        XCTAssertEqual(nav.decidePath, [])
        older.leave()
    }

    // A pairing card (yardr-6maq 3.4) says the door its approval crosses under
    // its weight, plain here and sealed once the yard's channel is pinned.
    // Approving it keeps the card on the screen and puts the QR screen of
    // the pairing the yard opened in its place: the QR as the yard made it,
    // the code, its end. End ends it with the phone's own user's name and
    // the screen shows no code after; leaving drops it, and the card comes
    // back as it was.
    func testAPairingCardSaysItsDoorAndItsApprovalSeatsTheQRScreenUntilTheCardIsLeft() async throws {
        await noted(152, "yd-pair", open: [Self.row(of: "yd-pair", follows: [[
            "ask": 66, "command": "yardr user device list jo", "argv": ["user", "device", "list", "jo"],
            "does": ["lists jo's devices"],
        ]])])
        let card = await opened("yd-pair", 65)
        let state = card.state
        XCTAssertTrue(state.approvable)
        XCTAssertEqual(state.weighty.count, 1)
        XCTAssertTrue(state.weighty[0].hasPrefix("WEIGHTY · trust: "), state.weighty[0])
        // This yard's client has no channel: the token crosses in the clear,
        // and the card says so. (The sealed door is the client's `sealed`,
        // held by the screenshot test over a follower that is.)
        XCTAssertEqual(state.door, pairDoor(sealed: false))
        XCTAssertNil(state.pairing)
        // The yard's sentences and its back command are not drawn: the
        // card is its command, and the door above says the rest.
        XCTAssertEqual(state.proposes, ["yardr user device pair jo watch --url https://mac.example.net"])

        let qr = "https://mac.example.net#K7QM-2XPD"
        let ends = parseInstant("2026-10-08T11:40:00Z")!
        let opens = Pairing(user: "jo", device: "watch", code: "K7QM-2XPD", address: "https://mac.example.net", expires: ends, qr: qr)
        let why = "ask 66 is stale"
        let answer = #"{"result": {"bead": "yd-pair", "ask": 65, "asker": "yardmaster", "argv": ["user", "device", "pair", "jo", "watch"], "result": "a pairing was opened", "pairing": {"user": "jo", "device": "watch", "code": "K7QM-2XPD", "address": "https://mac.example.net", "expires": "2026-10-08T11:40:00Z", "qr": "\#(qr)"}, "follows": {"ran": [{"ask": 66}], "wait": [66], "refused": "\#(why)"}}}"#
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, answer))
        unlock.promptResults = [true]
        await card.approve()
        XCTAssertEqual(calls("ApproveAsk").count, 1)
        XCTAssertEqual(calls("ApproveAsk")[0]["weighed"] as? Bool, true)
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-pair", ask: 65)], "the card stays: its QR screen stands in its place")
        let seated = try XCTUnwrap(card.state.pairing)
        XCTAssertEqual(seated.user, "jo")
        XCTAssertEqual(seated.device, "watch")
        XCTAssertEqual(seated.phase, .showing(opens))
        XCTAssertFalse(seated.ending)
        XCTAssertNil(seated.refusal)
        XCTAssertEqual(card.state.done, "Ran it, then 1 more; 1 wait: \(why)", "the QR and the follow-on outcome both stay on the card")
        XCTAssertEqual(calls("ApproveAsk")[0]["shown"] as? Int, 1)
        // What was opened is approved: a second approval is not sent.
        await card.approve()
        XCTAssertEqual(calls("ApproveAsk").count, 1)
        // Nothing the model prints holds the code or the QR.
        XCTAssertFalse(String(describing: card.state).contains("K7QM"), "the state printed the code")
        XCTAssertFalse(String(reflecting: card.state).contains("K7QM"), "the state's debug text printed the code")

        // End is refused in the yard's words, and the pairing stands with the
        // words beside it, End there to press again.
        let none = "an open device pairing: not found (one lives in the server's memory, and ends with it)"
        fake.nextFor(yard: "laptop", path: "/user/call/DevicePairCloseSelf", .refused(none, code: "not-found"))
        await card.endPairing()
        let refused = try XCTUnwrap(card.state.pairing)
        XCTAssertEqual(refused.phase, .showing(opens))
        XCTAssertEqual(refused.refusal, "Not ended: \(none)")
        XCTAssertFalse(refused.ending)
        // End names the phone's own user, as /user/me answered, alone.
        await card.endPairing()
        XCTAssertEqual(calls("DevicePairCloseSelf").map { $0["user"] as? String }, ["jo", "jo"])
        let ended = try XCTUnwrap(card.state.pairing)
        XCTAssertEqual(ended.phase, .over(.ended), "no code and no QR stand after End")
        XCTAssertNil(ended.refusal)
        XCTAssertFalse(fake.hasPairingOpen(yardName: "laptop"))
        // An ended pairing is ended once.
        await card.endPairing()
        XCTAssertEqual(calls("DevicePairCloseSelf").count, 2)

        // Leaving drops it: the card is as the yard has it, and nothing is
        // held for a screen that comes back.
        card.leave()
        XCTAssertNil(card.state.pairing)
        card.open(yard: "laptop", bead: "yd-pair", ask: 65)
        XCTAssertNil(card.state.pairing)
        card.leave()

        // An operator approves a member's pairing: the screen shows it the
        // same, but End is the user's own (the yard answers a device no
        // pairing of another's), so there is none to press and nothing is
        // sent where it is tried.
        let member = await opened("yd-pair-hal", 65)
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, Canned.pairingApproved(
            expires: "2026-10-08T11:40:00Z", qr: qr, user: "hal", device: "phone2"
        )))
        await member.approve()
        let theirs = try XCTUnwrap(member.state.pairing)
        XCTAssertEqual(theirs.user, "hal")
        XCTAssertEqual(theirs.device, "phone2")
        XCTAssertFalse(theirs.canEnd)
        guard case .showing = theirs.phase else { return XCTFail("not shown: \(theirs)") }
        let before = calls("DevicePairCloseSelf").count
        await member.endPairing()
        XCTAssertEqual(calls("DevicePairCloseSelf").count, before, "End sends nothing for another user's pairing")
        XCTAssertEqual(member.state.pairing, theirs)
        member.leave()
    }

    // The pairing's time: its screen is dropped when the time runs out, by
    // the model's own wait (not for the screen to be drawn), and a screen
    // asked after the time never shows a code, even before the wait ended.
    // Another card opening drops it too, and so does an answer that comes
    // after the card was left.
    func testAPairingsScreenIsDroppedAtItsTimeWhenAnotherCardOpensAndWhenTheAnswerComesTooLate() async throws {
        let qr = "https://mac.example.net#K7QM-2XPD"
        let approved = Canned.pairingApproved(expires: "2026-10-08T11:40:00Z", qr: qr)
        // The wait is asked for the time between now and the end, and is
        // the model's: here it is over at once.
        let asked = LockedBox<[Duration]>([])
        let late = decision(sleep: { duration in asked.update { $0.append(duration) } })
        let card = await opened("yd-pair", 65, as: late)
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, approved))
        await card.approve()
        let over = await waitFor("the pairing's time to run out", state: { card.state.pairing }) { $0?.phase == .over(.ranOut) }
        XCTAssertEqual(over?.phase, .over(.ranOut))
        XCTAssertEqual(asked.value, [.seconds(600)])
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-pair", ask: 65)])
        card.leave()

        // A clock past the end draws the screen over before any wait ends.
        let clock = LockedBox<Date?>(nil)
        let held = decision(now: { clock.value })
        let again = await opened("yd-pair", 65, as: held)
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, approved))
        await again.approve()
        guard case .showing = again.state.pairing?.phase else { return XCTFail("not shown: \(String(describing: again.state.pairing))") }
        clock.update { $0 = parseInstant("2026-10-08T11:40:00Z")! }
        XCTAssertEqual(again.state.pairing?.phase, .over(.ranOut))
        clock.update { $0 = nil }
        // Another card opening takes the screen with it.
        nav.showDecision(yard: "laptop", bead: "yd-tidy", ask: 9)
        again.open(yard: "laptop", bead: "yd-tidy", ask: 9)
        XCTAssertNil(again.state.pairing)
        nav.showDecision(yard: "laptop", bead: "yd-pair", ask: 65)
        again.open(yard: "laptop", bead: "yd-pair", ask: 65)
        XCTAssertNil(again.state.pairing)
        again.leave()

        // The answer comes after the person left: nothing is held for it.
        fake.delay("/user/call/ApproveAsk", .milliseconds(200))
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, approved))
        let slow = await opened("yd-pair", 65)
        let approving = Task { @MainActor in await slow.approve() }
        _ = await waitFor("the approval to be sent", state: { self.calls("ApproveAsk").count }) { $0 == 3 }
        slow.leave()
        await approving.value
        XCTAssertNil(slow.state.pairing, "no screen for a pairing nobody is looking at")
        slow.open(yard: "laptop", bead: "yd-pair", ask: 65)
        XCTAssertNil(slow.state.pairing)
        slow.leave()
    }

    // A pairing card the yard approved with no pairing to show (an answer
    // of a shape it cannot read) is approved: the screen says so, with no
    // code, and never that nothing was approved.
    func testAPairingCardApprovedWithNoPairingToShowSaysSoAndIsNotCalledRefused() async throws {
        let card = await opened("yd-pair", 65)
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, #"{"result": {"result": "a pairing was opened"}}"#))
        await card.approve()
        XCTAssertEqual(card.state.pairing?.phase, .over(.unshown))
        XCTAssertEqual(card.state.pairing?.device, "watch")
        XCTAssertNil(card.state.error)
        XCTAssertNil(card.state.refusal)
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-pair", ask: 65)])
        card.leave()

        // A pairing the yard answers is shown whatever the card said, since
        // its code is answered to this call alone: a run card that does not
        // name a pairing, approved with a pairing in the answer, gets the
        // screen, with the names the yard gave, and does not close.
        let tidy = await opened("yd-tidy", 9)
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, Canned.pairingApproved(
            expires: "2026-10-08T11:40:00Z", qr: "https://mac.example.net#K7QM-2XPD"
        )))
        await tidy.approve()
        XCTAssertEqual(tidy.state.pairing?.user, "jo")
        XCTAssertEqual(tidy.state.pairing?.device, "watch")
        guard case .showing = tidy.state.pairing?.phase else { return XCTFail("not shown: \(String(describing: tidy.state.pairing))") }
        XCTAssertEqual(nav.decidePath.last, DecisionRoute(yard: "laptop", bead: "yd-tidy", ask: 9), "the card did not close")
        tidy.leave()

        // A refused approval is the other ordinary run card's: the yard's
        // sentence with the command, and no screen.
        let refused = await opened("yd-pair", 65)
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .refused("a pairing already stands: jo's"))
        await refused.approve()
        XCTAssertNil(refused.state.pairing)
        XCTAssertEqual(refused.state.refusal, "a pairing already stands: jo's")
        XCTAssertNil(refused.state.door, "a refused card is answered on the yard's machine, and says no door")
        refused.leave()
    }

    // A code card (`shows_code`) asks LoginCode once for each visit of it, by
    // bead and ask as the card's user, and holds what it is answered; the
    // reads that follow the queue ask nothing, leaving drops the value, and
    // the same card opened again asks again. The yard's refusal stands in the
    // value's place in its own words, and an answer that does not come says
    // so. A card without shows_code asks nothing, and a read that finds the ask
    // open no more drops the value.
    func testACodeCardAsksForItsValueOnceAVisitAndDropsItAsItIsLeft() async throws {
        let plain = await opened("yd-links", 3)
        XCTAssertNil(plain.state.shownCode, "no code card, no value")
        XCTAssertEqual(calls("LoginCode").count, 0)
        plain.leave()

        let served = LockedBox(Self.codeBead())
        fake.setAlways(yard: "laptop", path: "/user/call/Bead") { .json(200, served.value) }
        fake.nextFor(yard: "laptop", path: "/user/call/LoginCode", .json(200, #"{"result": {"code": "ABCD-1234"}}"#))
        let card = await opened("yd-code", 41)
        let first = ShownCode.value(LoginCode(value: "ABCD-1234"))
        _ = await waitFor("the value", state: { card.state.shownCode }) { $0 == first }
        XCTAssertEqual(calls("LoginCode").count, 1)
        let asked = calls("LoginCode").first
        XCTAssertEqual(asked?["bead"] as? String, "yd-code")
        XCTAssertEqual((asked?["ask"] as? NSNumber)?.int64Value, 41)
        XCTAssertEqual(asked?["actor"] as? String, "jo")
        XCTAssertFalse(String(describing: card.state).contains("ABCD"), "the state printed the value")
        XCTAssertFalse(String(reflecting: card.state).contains("ABCD"), "the state's debug text printed the value")
        XCTAssertFalse(cardText(card.state).contains("ABCD"), "the card's copy holds the value")

        // The queue moves and the card is read again: the value stands, and
        // nothing more is asked.
        served.update { $0 = Self.codeBead(question: "Copy the link to page p-3 now") }
        await noted(152, "yd-code", open: [Self.codeRow])
        _ = await waitFor("the card read again", state: { card.state.question }) { $0.hasSuffix("now") }
        XCTAssertEqual(card.state.shownCode, first)
        XCTAssertEqual(calls("LoginCode").count, 1)

        card.leave()
        XCTAssertNil(card.state.shownCode, "leaving drops the value")
        let gone = "The yard no longer holds what this card showed."
        fake.nextFor(yard: "laptop", path: "/user/call/LoginCode", .refused(gone))
        card.open(yard: "laptop", bead: "yd-code", ask: 41)
        _ = await waitFor("the refusal", state: { card.state.shownCode }) { $0 == .line(gone) }
        XCTAssertEqual(calls("LoginCode").count, 2)

        card.leave()
        fake.nextFor(yard: "laptop", path: "/user/call/LoginCode", .away())
        card.open(yard: "laptop", bead: "yd-code", ask: 41)
        let unanswered = ShownCode.line("The yard did not answer. Open this card again to ask again.")
        _ = await waitFor("the lost answer", state: { card.state.shownCode }) { $0 == unanswered }
        XCTAssertEqual(calls("LoginCode").count, 3)

        // An ask put aside lets the value go; one that stands open again is
        // asked for once more, as on the desktop.
        card.leave()
        fake.nextFor(yard: "laptop", path: "/user/call/LoginCode", .json(200, #"{"result": {"code": "WXYZ-9999"}}"#))
        card.open(yard: "laptop", bead: "yd-code", ask: 41)
        _ = await waitFor("the value again", state: { card.state.shownCode }) { $0 == .value(LoginCode(value: "WXYZ-9999")) }
        served.update { $0 = Self.codeBead(state: "put aside") }
        await noted(153, "yd-code", open: [])
        _ = await waitFor("the value let go of", state: { card.state.shownCode }) { $0 == nil }
        XCTAssertEqual(calls("LoginCode").count, 4)
        fake.nextFor(yard: "laptop", path: "/user/call/LoginCode", .json(200, #"{"result": {"code": "BACK-0001"}}"#))
        served.update { $0 = Self.codeBead() }
        await noted(154, "yd-code", open: [Self.codeRow])
        _ = await waitFor("the value once it is back", state: { card.state.shownCode }) { $0 == .value(LoginCode(value: "BACK-0001")) }
        XCTAssertEqual(calls("LoginCode").count, 5)
        card.leave()
    }

    // An answer for a visit that has ended is held by nothing, and a card
    // opened before its yard is read asks once it is.
    func testACodeCardsLateAnswerIsDroppedAndAYardNotReadIsAskedOnceItIs() async throws {
        let home = FakeFollowed()
        home.beads = ["yd-code": Bead(id: "yd-code", title: "Copy the link", stage: "decide", asks: [
            BeadAsk(ask: 41, question: "Copy the link to page p-3", options: [AskOption(label: "Done")], state: "open", showsCode: true),
        ])]
        let room = Mailroom()
        room.setFollowers(["": home])
        let now = fixedNow
        let card = DecisionModel(
            mailroom: room, records: records, nav: nav, conversation: conversation, unlock: unlock,
            notePictures: NotePictures(pictures: Pictures(directory: picturesDir)),
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        nav.openDecision(yard: "", bead: "yd-code", ask: 41)
        card.open(yard: "", bead: "yd-code", ask: 41)
        _ = await waitFor("the read", state: { card.state }) { $0.read }
        XCTAssertEqual(home.codeReads.count, 0, "a yard not read yet names no one to ask as")
        home.holdNextCode = true
        home.up(loaded())
        _ = await waitFor("the value asked for", state: { home.codeReads.count }) { $0 == 1 }
        XCTAssertEqual(card.state.shownCode, .asking)

        card.leave()
        XCTAssertNil(card.state.shownCode)
        home.codeAnswered = LoginCode(value: "SECOND")
        card.open(yard: "", bead: "yd-code", ask: 41)
        let second = ShownCode.value(LoginCode(value: "SECOND"))
        _ = await waitFor("the second visit's value", state: { card.state.shownCode }) { $0 == second }
        home.releaseCode(LoginCode(value: "FIRST"))
        _ = await waitFor("the first visit's answer", state: { home.codeReadsAnswered }) { $0 == 2 }
        XCTAssertEqual(card.state.shownCode, second, "an earlier visit's answer changes nothing")

        card.leave()
        home.holdNextCode = true
        card.open(yard: "", bead: "yd-code", ask: 41)
        _ = await waitFor("the third read", state: { home.codeReads.count }) { $0 == 3 }
        card.leave()
        home.releaseCode(LoginCode(value: "THIRD"))
        _ = await waitFor("the answer after leaving", state: { home.codeReadsAnswered }) { $0 == 3 }
        XCTAssertNil(card.state.shownCode, "an answer after the card was left is held by nothing")
    }

    // A run card that carries follow-on commands (yardr-tcvw): its own command
    // and then each of theirs, numbered in the order they run, with what each
    // does and weighs; the card's own weight holds every class of theirs.
    // Approving it says how many were drawn, which the yard holds the approval
    // to. Where the yard answers what they did, the card stays and says so, and
    // nothing more is approved on it; the yard's refusal of a count that is not
    // the card's is drawn as any refusal is, with the command that answers it.
    private func checkRunCardWithFollowOns() async {
        let approvalsBefore = calls("ApproveAsk").count
        let unlocksBefore = unlock.reasons.count
        await noted(152, "yd-chain", open: [Self.row(of: "yd-chain")])
        let card = await opened("yd-chain", 31)
        let state = card.state
        XCTAssertTrue(state.approvable)
        // Three commands: the card's own, and the two that follow it.
        XCTAssertEqual(state.proposes, ["yardr line apply yardr-packs", "Applies the line yardr-packs to its depot"])
        XCTAssertEqual(state.follows.map(\.number), [1, 2])
        XCTAssertEqual(state.follows.map(\.command), [
            "yardr group set pr-reviewers model=opus", "yardr source grant github read --group pr-reviewers",
        ])
        XCTAssertEqual(state.follows[0].does, ["sets the model of the group pr-reviewers to opus"])
        XCTAssertEqual(state.follows[1].does, ["lets the group pr-reviewers make the read calls of the source github", "they read it with the yard's credential"])
        // The second is weighty and says so on its own row; the card's weight
        // holds it and heads the card.
        let weighty = "WEIGHTY · trust: widens who the yard listens to: the group pr-reviewers may call the source github"
        XCTAssertEqual(state.follows.map(\.weighty), [[], [weighty]])
        XCTAssertEqual(state.weighty, [weighty])
        XCTAssertEqual(state.follows.map(\.option), [0, 0], "under a run ask none names an option")
        XCTAssertEqual(state.followsBelowCommand, state.follows, "a run card draws every one below its command")
        XCTAssertNil(state.done)

        // The yard's answer: the first ran, the second waits, and why.
        let why = "ask 33 was filed against a yard that has changed since: nothing of it ran"
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, Self.approved(ran: 1, wait: [33], refused: why)))
        await card.approve()
        XCTAssertEqual(Array(unlock.reasons.dropFirst(unlocksBefore)), ["approve yardr line apply yardr-packs in laptop"])
        XCTAssertEqual(calls("ApproveAsk").count, approvalsBefore + 1)
        XCTAssertEqual(calls("ApproveAsk")[approvalsBefore]["weighed"] as? Bool, true)
        XCTAssertEqual(calls("ApproveAsk")[approvalsBefore]["shown"] as? Int, 2)
        XCTAssertEqual(card.state.done, "Ran it, then 1 more; 1 wait: \(why)")
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-chain", ask: 31)], "the card stays to say what ran")
        XCTAssertNil(card.state.error)
        // What is approved is approved: a second press sends nothing.
        await card.approve()
        XCTAssertEqual(calls("ApproveAsk").count, approvalsBefore + 1)
        // The line is the screen's, and goes with it: the card opened again
        // says what the yard's history says of it, as any card does.
        card.leave()
        let again = await opened("yd-chain", 31)
        XCTAssertNil(again.state.done)
        again.leave()
        nav.closeDecision(yard: "laptop", bead: "yd-chain", ask: 31)

        // The yard refuses an approval whose count is not the card's, in its
        // words, or as a conflict where the card carries fewer now; nothing
        // ran, and the card gives the command that answers it on the yard's
        // machine in place of Approve.
        let short = "this card carries 2 more commands that were not shown here; approve it where they are shown, or update this client"
        let fewer = "ask 31 carries 1 follow-on commands now, not the 2 shown: read the card again: stale"
        for (code, words) in [("error", short), ("conflict", fewer)] {
            fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .refused(words, code: code))
            let refused = await opened("yd-chain", 31)
            await refused.approve()
            XCTAssertEqual(refused.state.refusal, words, code)
            XCTAssertEqual(refused.state.elsewhere, "yardr bead answer yd-chain 31 --approve", code)
            XCTAssertFalse(refused.state.approvable, code)
            XCTAssertNil(refused.state.done, code)
            XCTAssertEqual(refused.state.follows.count, 2, "\(code): the card still draws what it carries")
            XCTAssertEqual(calls("ApproveAsk").last?["shown"] as? Int, 2, code)
            refused.leave()
        }
        nav.closeDecision(yard: "laptop", bead: "yd-chain", ask: 31)
        checkWhatAnApprovalSaysOfItsFollowOns()
    }

    // A question one of whose options carries a follow-on draws it under that
    // option, from the bead's own read where the queue holds no row. A pick says
    // how many follow-ons the whole card draws, whichever option it picks, since
    // the yard holds a pick to the card's count; a weighty one passes the unlock
    // first and says that too. A follow-on that names no option the card has is
    // drawn below, so every one is drawn once and the count is the count drawn.
    private func checkQuestionFollowOns() async {
        let answersBefore = calls("AnswerAsk").count
        let unlocksBefore = unlock.reasons.count
        let card = await opened("yd-land", 41)
        let state = card.state
        XCTAssertEqual(state.follows.map(\.number), [1])
        XCTAssertEqual(state.follows.map(\.option), [1])
        XCTAssertEqual(state.follows(under: 1).map(\.command), ["yardr depot tidy --merged"])
        XCTAssertEqual(state.follows(under: 2), [])
        XCTAssertEqual(state.followsBelowCommand, [], "drawn under its option, and nowhere else")
        XCTAssertEqual(state.weighty, [])

        // No weight: no unlock, and the count of the card goes with the pick,
        // for the option that runs it and for one that does not.
        card.choose(1)
        await card.pick()
        XCTAssertEqual(unlock.reasons.count, unlocksBefore, "a routine follow-on asks no unlock")
        XCTAssertEqual(nav.decidePath, [], "a pick leaves")
        let second = await opened("yd-land", 41)
        second.choose(2)
        await second.pick()
        let routineAnswers = Array(calls("AnswerAsk").dropFirst(answersBefore))
        XCTAssertEqual(routineAnswers.map { $0["option"] as? Int }, [1, 2])
        XCTAssertEqual(routineAnswers.map { $0["shown"] as? Int }, [1, 1])
        XCTAssertTrue(routineAnswers.allSatisfy { $0["weighed"] == nil })

        // The queue's row holds the card's weight with the follow-on's class: the
        // pick passes the unlock and goes with weighed and the count.
        let trust = [["class": "trust", "line": "widens who the yard listens to: the group pr-reviewers may call the source github"]]
        await noted(153, "yd-land", open: [Self.row(of: "yd-land", weight: trust)])
        let weighed = await opened("yd-land", 41)
        weighed.choose(1)
        unlock.promptResults = [false]
        await weighed.pick()
        XCTAssertEqual(Array(unlock.reasons.dropFirst(unlocksBefore)), ["pick Land it today in laptop"])
        XCTAssertEqual(calls("AnswerAsk").count, answersBefore + 2, "a cancelled unlock sends nothing")
        unlock.promptResults = [true]
        await weighed.pick()
        XCTAssertEqual(calls("AnswerAsk").count, answersBefore + 3)
        XCTAssertEqual(calls("AnswerAsk")[answersBefore + 2]["weighed"] as? Bool, true)
        XCTAssertEqual(calls("AnswerAsk")[answersBefore + 2]["shown"] as? Int, 1)

        // Where it names no option the card has, it is drawn below the command.
        var odd = DecisionState()
        odd.options = [Choice(number: 1, label: "Land it", consequence: ""), Choice(number: 2, label: "Wait", consequence: "")]
        odd.follows = followRows([Follow(ask: 5, option: 2, command: "a"), Follow(ask: 6, option: 9, command: "b"), Follow(ask: 7, command: "c")])
        XCTAssertEqual(odd.follows(under: 1).map(\.number), [])
        XCTAssertEqual(odd.follows(under: 2).map(\.number), [1])
        XCTAssertEqual(odd.followsBelowCommand.map(\.number), [2, 3])
        XCTAssertEqual(
            odd.follows(under: 1).count + odd.follows(under: 2).count + odd.followsBelowCommand.count,
            odd.follows.count, "each is drawn once"
        )
    }

    // What an approval says of its follow-ons is one line, with the yard's
    // words for why the first that waits was refused. A command filed to follow
    // a card is read as the yard serves it; one with no argv or no command
    // is still a row, and the row is the command it can be typed as.
    private func checkWhatAnApprovalSaysOfItsFollowOns() {
        XCTAssertEqual(ranLine(FollowsRan(ran: 2)), "Ran it, then 2 more")
        XCTAssertEqual(ranLine(FollowsRan(ran: 1, wait: [33, 34], refused: "ask 33 is stale")), "Ran it, then 1 more; 2 wait: ask 33 is stale")
        XCTAssertEqual(ranLine(FollowsRan(ran: 0, wait: [32], refused: "  not now\n")), "Ran it; 1 wait: not now")
        XCTAssertEqual(ranLine(FollowsRan(ran: 0, wait: [32])), "Ran it; 1 wait")
        XCTAssertEqual(ranLine(FollowsRan()), "Ran it")
        let rows = followRows([Follow(ask: 9, command: "", argv: ["group", "set", "g"]), Follow(ask: 10, option: 2, command: "yardr x", does: ["d"], weight: [AskWeight(kind: "code", line: "l")])])
        XCTAssertEqual(rows, [
            FollowRow(number: 1, option: 0, command: "group set g", does: [], weighty: []),
            FollowRow(number: 2, option: 2, command: "yardr x", does: ["d"], weighty: ["WEIGHTY · code: l"]),
        ])
    }

    // A run ask's card (yardr-8dbf): its command as typed, its help line and a
    // row for each file the ask carries, in the yard's order, each opening
    // that file's whole text under its name. What an older yard sends beside
    // them (the sentences, the back command, the carried declarations) is
    // drawn by no card.
    func testARunCardDrawsItsCommandItsHelpLineAndOneRowForEachFileItCarries() async throws {
        let card = await opened("yd-source", 21)
        let state = card.state
        XCTAssertTrue(state.approvable)
        XCTAssertEqual(state.weighty, ["WEIGHTY · code: brings programs the yard will run: ping and limits, for the source ledger"])
        XCTAssertEqual(state.proposes, ["yardr source add ledger.yaml", "Add a source to the yard"])
        XCTAssertEqual(state.files, ["ledger.yaml", "ping", "limits"])
        XCTAssertNil(state.text, "no file is open until a row is tapped")

        // The second row opens its file whole, under its name; the card
        // under the sheet stands as it was.
        let ping = "exec curl --fail --silent \"$LEDGER_BASE/ping\"\n"
        card.openText(1)
        let shown = try XCTUnwrap(card.state.text)
        XCTAssertEqual(shown.name, "ping")
        XCTAssertEqual(shown.parts, [PackPart(title: "", body: ping)])
        XCTAssertEqual(shown.parts[0].lines.map(\.text), ["exec curl --fail --silent \"$LEDGER_BASE/ping\""], "the newline that ends the text is no line")
        XCTAssertEqual(card.state.proposes, state.proposes)
        XCTAssertEqual(card.state.files, state.files)
        card.closeText()
        XCTAssertNil(card.state.text)
        card.openText(0)
        XCTAssertEqual(card.state.text?.name, "ledger.yaml")
        XCTAssertEqual(card.state.text?.parts[0].lines.count, 7)

        // A place the card has no file at opens nothing, and a file open is
        // shut with the card.
        card.closeText()
        card.openText(3)
        card.openText(-1)
        XCTAssertNil(card.state.text)
        card.openText(2)
        card.leave()
        card.open(yard: "laptop", bead: "yd-source", ask: 21)
        XCTAssertNil(card.state.text)

        // Approving is the run card's: behind the unlock, always with
        // `weighed`. A strong card the yard refuses from a device shows the
        // yard's sentence and the command, and its files stay readable.
        let strong = "ask 21 is strong (code): this approval arrived through the device phone, and a strong card is not approved through a device. Approve it at a terminal on the yard's machine. Nothing ran, and the ask stays open"
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", FakeResponse.json(200, #"{"error": {"code": "error", "message": "\#(strong)"}}"#))
        unlock.promptResults = [true]
        await card.approve()
        let refused = await waitFor("the refusal shown", state: { card.state }) { $0.elsewhere != nil }
        XCTAssertEqual(unlock.reasons, ["approve yardr source add ledger.yaml in laptop"])
        XCTAssertEqual(calls("ApproveAsk").count, 1)
        XCTAssertEqual(calls("ApproveAsk")[0]["weighed"] as? Bool, true)
        XCTAssertEqual(refused.elsewhere, "yardr bead answer yd-source 21 --approve")
        XCTAssertEqual(refused.refusal, strong)
        XCTAssertEqual(refused.files, state.files)
        card.openText(2)
        XCTAssertEqual(card.state.text?.name, "limits")
        card.leave()

        // Two files may bear one name, so a row is its place and not its
        // name.
        let writer = "You write the ledger.\n"
        let reader = "You read the ledger.\n"
        let twice = [RunFile(name: "role", text: writer), RunFile(name: "role", text: reader)]
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, Self.sourceCard(files: twice)))
        let roles = await opened("yd-source", 21)
        XCTAssertEqual(roles.state.files, ["role", "role"])
        roles.openText(1)
        XCTAssertEqual(roles.state.text?.parts[0].body, reader)
        roles.openText(0)
        XCTAssertEqual(roles.state.text?.parts[0].body, writer)

        // The file stays open as the yard's queue moves under it: the card
        // is read again, with other words over the same files, and the file
        // stands.
        roles.openText(1)
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, Self.sourceCard(files: twice, question: "Add the source ledger now?")))
        await noted(152, "yd-source")
        let moved = await waitFor("the card read again", state: { roles.state }) { $0.question == "Add the source ledger now?" }
        XCTAssertEqual(moved.text?.parts[0].body, reader)

        // A read with no file at the open place shuts it for good: if one
        // returns there on a later read, it does not reopen without another
        // tap.
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, Self.sourceCard(files: [twice[0]], question: "Add the source ledger, once?")))
        await noted(153, "yd-source")
        let dropped = await waitFor("the read without the second file", state: { roles.state }) { $0.files.count == 1 }
        XCTAssertNil(dropped.text)
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, Self.sourceCard(files: twice, question: "Add the source ledger, twice?")))
        await noted(154, "yd-source")
        let returned = await waitFor("the second file returns", state: { roles.state }) { $0.files.count == 2 }
        XCTAssertNil(returned.text, "a read does not reopen a file that was shut")
        roles.leave()

        // A card that carries none has no row: the yard leaves `files` out
        // (yd-tidy's older sentence is not drawn either), or says null.
        let tidy = await opened("yd-tidy", 9)
        XCTAssertEqual(tidy.state.proposes, ["yardr depot tidy --merged", "removes the worktrees of landed beads"])
        XCTAssertEqual(tidy.state.files, [])
        tidy.openText(0)
        XCTAssertNil(tidy.state.text)
        tidy.leave()
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, Self.sourceCard(files: nil)))
        let none = await opened("yd-source", 21)
        XCTAssertEqual(none.state.proposes, ["yardr source add ledger.yaml", "Add a source to the yard"])
        XCTAssertEqual(none.state.files, [])
        none.leave()
    }

    // The invisible characters of a run file (footplate-ios-6e0w's Trojan):
    // its name and its text are the yard's bytes, so the model holds them
    // untouched and each screen that draws them draws the `U+XXXX` marks of
    // `markedSpans`: the row, the sheet's name and its lines, and a weight
    // line.
    func testATrojanRunFilesNameAndTextAreMarkedWhereDrawnAndTheirBytesStayUntouched() async throws {
        let trojan = "# Trojan\n\nline with override \u{202E}reversed\u{202C} here\nzero\u{200B}width, bell\u{0007} and bom\u{FEFF} here\nfamily: 👩\u{200D}👩\u{200D}👧\n"
        let direct = PackPart(title: "Text", body: trojan)
        XCTAssertEqual(direct.body, trojan, "the body stays untouched")
        let marks = ["U+202E", "U+202C", "U+200B", "U+0007", "U+FEFF", "U+200D", "U+200D"]
        XCTAssertEqual(direct.lines.flatMap(\.spans).filter(\.mark).map(\.text), marks)
        // A leading BOM marks at the model's own layer. The wire below
        // cannot carry one: JSONSerialization.jsonObject strips a string
        // value's first U+FEFF before the model sees it (footplate-ios-6e0w).
        XCTAssertEqual(PackPart(title: "Text", body: "\u{FEFF}abc\n").lines[0].text, "U+FEFFabc")

        // An ordinary text: its lines as they are, all plain, a blank one
        // kept.
        let ordinary = "# Builder\n\nYou implement one bead, in its own worktree on branch `yard/<bead>`.\n"
        let plain = PackPart(title: "Text", body: ordinary).lines
        XCTAssertEqual(plain.map(\.text), ["# Builder", "", "You implement one bead, in its own worktree on branch `yard/<bead>`."])
        XCTAssertTrue(plain.flatMap(\.spans).allSatisfy { !$0.mark })
        // A tab is visible spacing, kept literal; a lone CR is line
        // structure, never a mark; a literal U+XXXX stays plain.
        let tabbed = PackPart(title: "Text", body: "a\tb\n").lines
        XCTAssertEqual(tabbed.map(\.text), ["a\tb"])
        XCTAssertTrue(tabbed.flatMap(\.spans).allSatisfy { !$0.mark })
        XCTAssertEqual(PackPart(title: "Text", body: "a\rb\n").lines.map(\.text), ["a", "b"])
        let literal = PackPart(title: "Text", body: "see U+202E here\n").lines[0]
        XCTAssertEqual(literal.text, "see U+202E here")
        XCTAssertTrue(literal.spans.allSatisfy { !$0.mark }, "a literal code point draws as its neighbours do")

        // The same lens over a weight line, as both card draws draw it: a
        // Trojan file name in the sentence marks each of its characters, in
        // place, so the line never reorders and nothing hides; a plain
        // weight line is one plain span, drawn unchanged.
        let trojanName = "roles/trojan\u{202E}note\u{2066}.md\u{001B}\u{2028}"
        let trojanLine = weightLine(AskWeight(kind: "code", line: "the first install of pack starter into depot yard makes file \(trojanName), and the yard reads its words"))
        XCTAssertEqual(
            markedSpans(of: trojanLine).filter(\.mark).map(\.text),
            ["U+202E", "U+2066", "U+001B", "U+2028"]
        )
        XCTAssertEqual(
            markedReading(of: trojanLine),
            "WEIGHTY · code: the first install of pack starter into depot yard makes file roles/trojanU+202EnoteU+2066.mdU+001BU+2028, and the yard reads its words"
        )
        let plainLine = weightLine(AskWeight(kind: "as-user", line: "writes who a sender is: U024BE7LH on slack becomes a user of the yard"))
        XCTAssertEqual(markedSpans(of: plainLine), [MarkedSpan(text: plainLine)])

        // End to end: a run card whose files are a Trojan text under a
        // Trojan name and a command file under a zero-width name, as the
        // yard sends them. The model holds each raw; the row's name and the
        // sheet's marks are read off the raw name and text.
        let evil = "roles/evil\u{202E}note.md"
        let limits = "wired/limi\u{200B}ts"
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, Self.sourceCard(
            files: [RunFile(name: evil, text: trojan), RunFile(name: limits, text: "exit 0\n")]
        )))
        let card = await opened("yd-source", 21)
        XCTAssertEqual(card.state.files, [evil, limits], "the row's name is the yard's, raw")
        XCTAssertEqual(markedReading(of: evil), "roles/evilU+202Enote.md")
        XCTAssertEqual(markedSpans(of: limits).filter(\.mark).map(\.text), ["U+200B"])
        card.openText(0)
        let created = try XCTUnwrap(card.state.text)
        XCTAssertEqual(created.name, evil, "the sheet keeps the raw name it is headed by")
        XCTAssertEqual(created.parts[0].body, trojan)
        XCTAssertEqual(created.parts[0].lines.flatMap(\.spans).filter(\.mark).map(\.text), marks)
        card.leave()
    }

    func testARefusedRunApprovalShowsTheApproveCommandWithItsValues() async {
        // A run card that asks for values in the clear.
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, #"{"result": {"id": "yd-hook", "title": "Add the hook", "stage": "new", "labels": [], "notes": [], "asks": [{"ask": 21, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": "Add the hook?", "context": [], "options": [], "state": "open", "run": {"argv": ["yardr", "hook", "add"], "command": "yardr hook add", "description": "registers the hook", "ask": ["url"]}}]}}"#))
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", FakeResponse.json(200, #"{"error": {"code": "error", "message": "an approval never crosses the edge"}}"#))
        let card = await opened("yd-hook", 21)
        unlock.promptResults = [true]
        await card.approve()
        let refused = await waitFor("the refusal shown", state: { card.state }) { $0.elsewhere != nil }
        XCTAssertEqual(refused.elsewhere, "yardr bead answer yd-hook 21 --approve --value url=<value>")
        XCTAssertEqual(refused.refusal, "an approval never crosses the edge")
        XCTAssertFalse(refused.secretElsewhere)
        XCTAssertFalse(refused.approvable, "no Approve after a refusal")
        unlock.promptResults = [true]
        await card.approve()
        XCTAssertEqual(calls("ApproveAsk").count, 1, "the refused approval is not made again")
    }

    func testARefusedMappingPickShowsItsOptionCommand() async {
        fake.nextFor(yard: "laptop", path: "/user/call/AnswerAsk", FakeResponse.json(200, #"{"error": {"code": "error", "message": "ask 7 is weighty: approve it where its weight is shown"}}"#))
        let card = await opened("yd-map", 7)
        card.choose(1)
        unlock.promptResults = [true]
        await card.pick()
        let refused = await waitFor("the pick refusal", state: { card.state }) { $0.elsewhere != nil }
        XCTAssertEqual(refused.elsewhere, "yardr bead answer yd-map 7 1 [words]")
        XCTAssertEqual(calls("AnswerAsk").count, 1)
    }

    func testOfferedSecretCardsGiveTheirValuesBehindTheUnlock() async throws {
        let card = await opened("yd-login", 34)
        let state = card.state
        XCTAssertTrue(state.givable)
        XCTAssertEqual(state.secretNames, ["INPUT"])
        XCTAssertTrue(state.codeAsk, "the one field is headed as the sign-in code")
        XCTAssertTrue(state.secret)
        XCTAssertFalse(state.secretElsewhere)
        XCTAssertNil(state.elsewhere, "the phone gives it: no command in its place")
        XCTAssertFalse(state.approvable)
        XCTAssertFalse(state.typeBack, "the prompt stands for the unlock")
        XCTAssertEqual(state.weighty, ["WEIGHTY · credential: INPUT, for the waiting login claude-ab12"])
        XCTAssertEqual(state.question, "Paste what Claude Code's sign-in page gave you")

        // The sign-in line is a context line of the card, and a link to
        // the page it names: the browser opens on it.
        let page = "https://claude.ai/oauth/authorize?code=true&client_id=9d1c250a-e61b-44d9-88ed-5944d1962f5e&response_type=code&scope=user%3Ainference&state=Xk3v"
        XCTAssertEqual(state.context.first, "Sign in on this page: \(page)")
        XCTAssertEqual(linked(try XCTUnwrap(state.context.first)).runs.compactMap { $0.link }, [try XCTUnwrap(URL(string: page))])

        // A secret is given, never picked or answered in words: what is
        // typed in the words field is no code, and Approve is for a run.
        card.words("123456")
        await card.pick()
        await card.approve()
        XCTAssertTrue(calls("AnswerAsk").isEmpty)
        XCTAssertTrue(calls("ApproveAsk").isEmpty)
        XCTAssertTrue(unlock.reasons.isEmpty)

        // No code, no giving, and no prompt: blank, missing, or under a
        // name the ask has none of.
        await card.give(values: ["INPUT": " \n"])
        await card.give(values: [:])
        await card.give(values: ["CODE": "the-code"])
        XCTAssertTrue(calls("GiveSecret").isEmpty)
        XCTAssertTrue(unlock.reasons.isEmpty)

        // A cancelled unlock sends nothing, and the card stays.
        unlock.promptResults = [false]
        await card.give(values: ["INPUT": "the-code"])
        XCTAssertEqual(unlock.reasons, ["give the sign-in code in laptop"])
        XCTAssertTrue(calls("GiveSecret").isEmpty)
        XCTAssertTrue(card.state.givable)
        XCTAssertNil(card.state.unlocking)
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-login", ask: 34)])

        // A card that changed while the unlock was open is read again
        // before anything goes.
        unlock.holdNextPrompt = true
        let held = Task { @MainActor in await card.give(values: ["INPUT": "the-code"]) }
        await unlock.waitForPrompt()
        XCTAssertNotNil(card.state.unlocking)
        await card.give(values: ["INPUT": "the-code"])
        XCTAssertEqual(unlock.reasons.count, 2, "a second prompt cannot start")
        await noted(152, "yd-login", open: [Self.links, Self.map, Self.tidy, Self.login])
        await unlock.resumePrompt(true)
        await held.value
        XCTAssertTrue(calls("GiveSecret").isEmpty, "a card changed while its unlock was open")
        XCTAssertEqual(card.state.error, "The card changed while the unlock was open. Review it before answering.")

        // Passed: the code, trimmed, goes under the name the ask asks
        // for, with weighed, and the card is left.
        unlock.promptResults = [true]
        await card.give(values: ["INPUT": " the-code\n"])
        XCTAssertEqual(calls("GiveSecret").count, 1)
        let body = calls("GiveSecret")[0]
        XCTAssertEqual(body["bead"] as? String, "yd-login")
        XCTAssertEqual(body["ask"] as? Int, 34)
        XCTAssertEqual(body["values"] as? [String: String], ["INPUT": "the-code"])
        XCTAssertEqual(body["actor"] as? String, "jo")
        XCTAssertEqual(body["weighed"] as? Bool, true)
        XCTAssertEqual(nav.decidePath, [])
        // The code is in the call alone: nowhere the card is described.
        XCTAssertFalse(String(describing: card.state).contains("the-code"))

        // A yard from before yardr v0.15.0 takes no weighed: the code is
        // given all the same, the second time without it.
        fake.setTakes(yardName: "laptop", method: "GiveSecret", ["bead", "ask", "values", "actor"])
        card.leave()
        let older = await opened("yd-login", 34)
        unlock.promptResults = [true]
        await older.give(values: ["INPUT": "the-code"])
        let givings = calls("GiveSecret")
        XCTAssertEqual(givings.map { $0["weighed"] as? Bool }, [true, true, nil], "tried with weighed, refused, tried again without")
        XCTAssertEqual(givings.last?["values"] as? [String: String], ["INPUT": "the-code"])
        XCTAssertNil(older.state.error)
        XCTAssertEqual(nav.decidePath, [])
        XCTAssertFalse(String(describing: older.state).contains("the-code"))

        // A sealed yard's two-name secret uses the same Give path: one field
        // per asked name behind the weighed gate, and both values are sent.
        older.leave()
        let (sealedCardModel, followed) = await sealedCard(Bead(
            id: "yd-two", title: "Two names",
            asks: [BeadAsk(
                ask: 71, question: "What are the two names?",
                secret: Secret(source: "crm", env: ["PROOF_ONE", "PROOF_TWO"], line: "two names at once", reach: Self.crmReach),
                weight: [AskWeight(kind: "credential", line: "gives a credential or an address to the yard")]
            )]
        ), ask: 71)
        defer { sealedCardModel.leave() }
        let sealedState = sealedCardModel.state
        XCTAssertTrue(sealedState.givable)
        XCTAssertEqual(sealedState.secretNames, ["PROOF_ONE", "PROOF_TWO"])
        XCTAssertFalse(sealedState.codeAsk, "named fields, not the sign-in code")
        XCTAssertTrue(sealedState.secret)
        XCTAssertFalse(sealedState.secretElsewhere)
        XCTAssertNil(sealedState.elsewhere, "the phone gives them: no command in their place")
        XCTAssertEqual(sealedState.proposes, ["two names at once"] + Self.crmReach + ["PROOF_ONE, PROOF_TWO"])

        // One name blank, nothing is asked and no prompt opens.
        let reasonsBeforeBlank = unlock.reasons.count
        await sealedCardModel.give(values: ["PROOF_ONE": "one-value", "PROOF_TWO": " \n"])
        XCTAssertTrue(followed.gives.isEmpty)
        XCTAssertEqual(unlock.reasons.count, reasonsBeforeBlank)

        // A cancelled unlock sends nothing, and the card stays.
        unlock.promptResults = [false]
        await sealedCardModel.give(values: ["PROOF_ONE": "one-value", "PROOF_TWO": "two-value"])
        XCTAssertEqual(unlock.reasons.last, "give the secrets in laptop")
        XCTAssertTrue(followed.gives.isEmpty)
        XCTAssertTrue(sealedCardModel.state.givable)

        // Passed: both values, trimmed, go with weighed.
        unlock.promptResults = [true]
        await sealedCardModel.give(values: [
            "PROOF_ONE": " one-value\n",
            "PROOF_TWO": "two-value ",
            "EXTRA_NAME": "extra-value",
        ])
        XCTAssertEqual(followed.gives.count, 1)
        XCTAssertEqual(followed.gives[0].0, "yd-two")
        XCTAssertEqual(followed.gives[0].1, 71)
        XCTAssertEqual(followed.gives[0].2, ["PROOF_ONE": "one-value", "PROOF_TWO": "two-value"])
        XCTAssertTrue(followed.gives[0].3, "weighed after the passed gate")
        // The values are in the call alone: nowhere the card is described.
        XCTAssertFalse(String(describing: sealedCardModel.state).contains("one-value"))
        XCTAssertFalse(String(describing: sealedCardModel.state).contains("two-value"))
    }

    func testAGivingTheYardRefusesShowsItsSentenceAndTheSecretCommand() async {
        // Not confirmed is not refused: the field stays for another try.
        fake.nextFor(yard: "laptop", path: "/user/call/GiveSecret", FakeResponse.slow())
        let card = await opened("yd-login", 34)
        unlock.promptResults = [true, true]
        await card.give(values: ["INPUT": "the-code"])
        XCTAssertEqual(card.state.error, "Not confirmed: The yard took too long to answer.")
        XCTAssertTrue(card.state.givable)
        XCTAssertNil(card.state.elsewhere)

        // Refused: the yard's sentence, and the command that answers it
        // on the yard's machine, in place of the field, not made again.
        fake.nextFor(yard: "laptop", path: "/user/call/GiveSecret", FakeResponse.json(200, #"{"error": {"code": "error", "message": "a secret never crosses the edge: give it at the yard's own machine"}}"#))
        await card.give(values: ["INPUT": "the-code"])
        let refused = await waitFor("the giving refused", state: { card.state }) { $0.elsewhere != nil }
        XCTAssertEqual(refused.elsewhere, "yardr bead answer yd-login 34 --secret")
        XCTAssertEqual(refused.refusal, "a secret never crosses the edge: give it at the yard's own machine")
        XCTAssertTrue(refused.secret)
        XCTAssertFalse(refused.givable, "no field after a refusal")
        XCTAssertEqual(refused.secretNames, [], "no field after a refusal")
        XCTAssertNil(refused.error)
        XCTAssertEqual(calls("GiveSecret").count, 2)
        await card.give(values: ["INPUT": "the-code"])
        XCTAssertEqual(calls("GiveSecret").count, 2, "the refused giving is not made again")

        card.leave()
        // The sealed member's refusal takes the same path, with the yard's
        // sentence verbatim and no fields after the refusal.
        let sentence = "a secret from a member's device does not cross the edge, except the code of their own sign-in from a sealed device (pairing the device with the QR makes it one); the operator gives any other on the yard's machine, from their own sealed device, or from any paired device of theirs where the yard is hosted."
        let (sealed, _) = await sealedCard(Bead(
            id: "yd-two", title: "Two names",
            asks: [BeadAsk(
                ask: 71, question: "What are the two names?",
                secret: Secret(source: "crm", env: ["PROOF_ONE", "PROOF_TWO"], line: "two names at once")
            )]
        ), ask: 71, refused: .refused(code: "error", message: sentence))
        defer { sealed.leave() }
        XCTAssertTrue(sealed.state.givable, "the phone offers first; the yard judges")
        unlock.promptResults = [true]
        await sealed.give(values: ["PROOF_ONE": "one-value", "PROOF_TWO": "two-value"])
        let memberRefused = await waitFor("the member refusal", state: { sealed.state }) { $0.elsewhere != nil }
        XCTAssertEqual(memberRefused.elsewhere, "yardr bead answer yd-two 71 --secret")
        XCTAssertEqual(memberRefused.refusal, sentence)
        XCTAssertFalse(memberRefused.givable, "no fields after a refusal")
        XCTAssertEqual(memberRefused.secretNames, [])
        XCTAssertEqual(unlock.reasons.last, "give the secrets in laptop")
        let reasonsBeforeRetry = unlock.reasons.count
        await sealed.give(values: ["PROOF_ONE": "one-value", "PROOF_TWO": "two-value"])
        XCTAssertEqual(unlock.reasons.count, reasonsBeforeRetry, "the refused giving is not made again")
    }

    /// A card over a sealed stand-in yard holding `bead`, opened and read.
    private func sealedCard(_ bead: Bead, ask: Int64, refused: ApiError? = nil) async -> (DecisionModel, FakeFollowed) {
        let followed = FakeFollowed()
        followed.sealed = true
        followed.beads[bead.id] = bead
        followed.up(loaded())
        if let refused { followed.answerRefuse = refused }
        let sealedMailroom = Mailroom()
        sealedMailroom.setFollowers(["laptop": followed])
        let now = fixedNow
        let card = DecisionModel(
            mailroom: sealedMailroom, records: records, nav: Nav(place: .decide), conversation: conversation, unlock: unlock,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        card.open(yard: "laptop", bead: bead.id, ask: ask)
        _ = await waitFor("the card \(bead.id)", state: { card.state }) { $0.read }
        return (card, followed)
    }

    func testASecretCardSendsNothingAndShowsItsCommand() async {
        let secret = await opened("yd-token", 18)
        let state = secret.state
        XCTAssertEqual(state.elsewhere, "yardr bead answer yd-token 18 --secret")
        XCTAssertFalse(state.approvable)
        XCTAssertFalse(state.givable, "plain: no field for a non-code secret")
        XCTAssertEqual(state.secretNames, [])
        XCTAssertFalse(state.codeAsk)
        XCTAssertTrue(state.secretElsewhere)
        XCTAssertEqual(state.proposes, ["the token the yard calls back with", "CRM_UPDATE_TOKEN"])
        await secret.pick()
        await secret.approve()
        XCTAssertTrue(calls("AnswerAsk").isEmpty)
        XCTAssertTrue(calls("ApproveAsk").isEmpty)
        XCTAssertTrue(unlock.reasons.isEmpty)
        // Later stays, since it is no approval.
        await secret.later()
        XCTAssertEqual(calls("DeferAsk").count, 1)
        secret.leave()

        // A yard that sends what the value reaches: the card carries the
        // reach lines under the yard's line, above the names.
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, #"{"result": {"id": "yd-reach", "title": "The token's reach", "stage": "new", "labels": [], "notes": [], "asks": [{"ask": 19, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": "What is the callback token?", "context": [], "options": [], "state": "open", "secret": {"source": "crm", "env": ["CRM_UPDATE_TOKEN"], "reach": ["lands in: the source's env_file, or sources/crm.env in the yard's home when it has none", "read by: declared calls (yardr call crm ...) and the source's check, from the file at each call", "not reached: thread commands (yardr reply, thread open, thread state), which read the speaker's own file; a crew member's is given with --for-crew", "mint: where the source mints, these names are its inputs; a static token beside them is left as it is, and not used while they are set"], "line": "the token the yard calls back with"}}]}}"#))
        let reach = await opened("yd-reach", 19)
        XCTAssertEqual(reach.state.proposes, ["the token the yard calls back with"] + Self.crmReach + ["CRM_UPDATE_TOKEN"])
        reach.leave()

        // An API key asked for at a crew member's login screen: no
        // field, no giving, whatever is sent at it.
        let key = await opened("yd-key", 22)
        XCTAssertFalse(key.state.givable)
        XCTAssertTrue(key.state.secret)
        XCTAssertTrue(key.state.secretElsewhere)
        XCTAssertEqual(key.state.elsewhere, "yardr bead answer yd-key 22 --secret")
        await key.give(values: ["ANTHROPIC_API_KEY": "sk-ant-not-given"])
        key.words("sk-ant-not-given")
        await key.pick()
        XCTAssertTrue(calls("GiveSecret").isEmpty)
        XCTAssertTrue(calls("AnswerAsk").isEmpty)
        XCTAssertTrue(unlock.reasons.isEmpty)
        key.leave()

        // The code of a user's own login is refused down the link, so
        // the phone does not take it either.
        let own = await opened("yd-own", 36)
        XCTAssertFalse(own.state.givable)
        XCTAssertTrue(own.state.secretElsewhere)
        XCTAssertEqual(own.state.elsewhere, "yardr bead answer yd-own 36 --secret")
        await own.give(values: ["INPUT": "the-code"])
        XCTAssertTrue(calls("GiveSecret").isEmpty)
        XCTAssertTrue(unlock.reasons.isEmpty)
        own.leave()

        // A two-name secret on a plain channel: the command, no fields,
        // and nothing sent at it.
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, #"{"result": {"id": "yd-pair-names", "title": "Two names", "stage": "new", "labels": [], "notes": [], "asks": [{"ask": 71, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": "What are the two names?", "context": [], "options": [], "state": "open", "secret": {"source": "crm", "env": ["PROOF_ONE", "PROOF_TWO"], "line": "two names at once"}}]}}"#))
        let two = await opened("yd-pair-names", 71)
        XCTAssertFalse(two.state.givable)
        XCTAssertEqual(two.state.secretNames, [])
        XCTAssertTrue(two.state.secretElsewhere)
        XCTAssertEqual(two.state.elsewhere, "yardr bead answer yd-pair-names 71 --secret")
        await two.give(values: ["PROOF_ONE": "one-value", "PROOF_TWO": "two-value"])
        XCTAssertTrue(calls("GiveSecret").isEmpty)
        XCTAssertTrue(unlock.reasons.isEmpty)
        two.leave()

        // An ask with no options is answered as option 0 with words.
        let wordsOnly = await opened("yd-words", 12)
        XCTAssertTrue(wordsOnly.state.options.isEmpty)
        await wordsOnly.pick()
        XCTAssertTrue(calls("AnswerAsk").isEmpty, "no words, no answer")
        wordsOnly.words("Tomorrow afternoon")
        fake.nextFor(yard: "laptop", path: "/user/call/AnswerAsk", FakeResponse.json(200, #"{"error": {"code": "error", "message": "this answer needs a note on the yard"}}"#))
        await wordsOnly.pick()
        XCTAssertEqual(wordsOnly.state.error, "Not answered: this answer needs a note on the yard")
        XCTAssertNil(wordsOnly.state.elsewhere, "a words-only answer has no option command")

        // The refusal is visible, and a corrected answer can still be sent.
        wordsOnly.words("Tomorrow afternoon, please")
        await wordsOnly.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 2)
        XCTAssertEqual(calls("AnswerAsk")[1]["option"] as? Int, 0)
        XCTAssertEqual(calls("AnswerAsk")[1]["words"] as? String, "Tomorrow afternoon, please")
        XCTAssertNil(calls("AnswerAsk")[1]["weighed"])
    }

    func testLaterAndDeclineMoveTheCardToDecidedAtOnceAndTheEventAfterReadsTheOpenAsksAlone() async {
        let list = decisions()
        let first = await waitFor("the open asks", state: { list.state }) { $0.open.count == 3 }
        XCTAssertEqual(first.open.map(\.bead), ["yd-tidy", "yd-map", "yd-links"], "the yard serves yd-links first, and the list stands it last")
        XCTAssertEqual(first.open[1].title, "Who wrote in")
        XCTAssertEqual(first.open[1].meta, "yardmaster · 2 h")
        XCTAssertEqual(first.open[1].weighty.count, 1)
        // The load read the open asks alone; the Decide place appearing
        // reads the history.
        XCTAssertEqual(first.decided, [])
        await list.read()
        XCTAssertEqual(list.state.decided.map(\.what), ["declined"])
        XCTAssertEqual(calls("UserAsks").count, 1)

        // Later: once the yard took it, its whole queue is read and the card
        // moves to Decided at once, in the list the person stands in. The
        // `noted` event that follows reads the open asks alone, and leaves
        // the history as it is.
        let links = await opened("yd-links", 3)
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.map, Self.tidy], decided: [Self.linksAside, Self.greetDeclined]
        )))
        await links.later()
        XCTAssertEqual(calls("DeferAsk").count, 1)
        let aside = await waitFor("yd-links put aside", state: { list.state }) { s in !s.open.contains { $0.bead == "yd-links" } }
        XCTAssertEqual(aside.decided.first { $0.bead == "yd-links" }?.what, "put aside until 12:00")
        XCTAssertEqual(calls("UserAsks").count, 2)
        await noted(152, "yd-links", open: [Self.map, Self.tidy])
        XCTAssertEqual(calls("UserAsks").count, 2, "a noted event is no reason to read the history again")
        XCTAssertEqual(list.state.decided.map(\.what), ["put aside until 12:00", "declined"])
        links.leave()

        // Decline: the field for why first, then the call; the card moves
        // when the yard has taken it.
        let map = await opened("yd-map", 7)
        await map.decline()
        XCTAssertTrue(map.state.declining)
        await map.decline()
        XCTAssertTrue(calls("DeclineAsk").isEmpty, "no words, no decline")
        map.declineWords("ask me on Monday")
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.tidy], decided: [Self.mapDeclined, Self.linksAside, Self.greetDeclined]
        )))
        await map.decline()
        XCTAssertEqual(calls("DeclineAsk").count, 1)
        XCTAssertEqual(calls("DeclineAsk")[0]["words"] as? String, "ask me on Monday")
        let declined = await waitFor("yd-map declined", state: { list.state }) { s in !s.open.contains { $0.bead == "yd-map" } }
        XCTAssertEqual(declined.decided.first { $0.bead == "yd-map" }?.what, "declined")
        XCTAssertEqual(map.state.done, "declined")
        map.leave()

        // The yard asks for a secret meanwhile: the open asks, read on the
        // event, carry it, with the history as it was.
        await noted(153, "yd-map", open: [Self.tidy, Self.token])
        let asked = await waitFor("yd-token open", state: { list.state }) { s in s.open.contains { $0.bead == "yd-token" } }
        XCTAssertEqual(asked.decided.map(\.what), ["declined", "put aside until 12:00", "declined"])

        // A secret card is declined at the first press, with no words and
        // no field for why: the yard refuses words on a secret ask, since
        // they may be the secret. It moves as the others do.
        let token = await opened("yd-token", 18)
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.tidy], decided: [Self.tokenDeclined, Self.mapDeclined, Self.linksAside, Self.greetDeclined]
        )))
        await token.decline()
        XCTAssertFalse(token.state.declining, "no field for why")
        let declines = calls("DeclineAsk")
        XCTAssertEqual(declines.count, 2)
        XCTAssertEqual(declines.last?["bead"] as? String, "yd-token")
        XCTAssertEqual(declines.last?["ask"] as? Int, 18)
        XCTAssertEqual(declines.last?["words"] as? String, "")
        XCTAssertNil(token.state.error)
        let tokenDeclined = await waitFor("yd-token declined", state: { list.state }) { s in !s.open.contains { $0.bead == "yd-token" } }
        XCTAssertEqual(tokenDeclined.decided.first { $0.bead == "yd-token" }?.what, "declined")
        XCTAssertEqual(token.state.done, "declined")
        XCTAssertEqual(calls("UserAsks").count, 4, "the history was read at appearing and after each decision the yard took, and no other time")
    }

    // The queue is read open-only on the hot path and whole only where
    // the Decide place shows the history: the load and each noted event
    // read the open asks, the place appearing reads the whole queue once,
    // and a noted event with the place in front reads the open asks again
    // and leaves the history held.
    func testTheQueueIsReadOpenAloneAndWholeOnlyWhereTheDecidePlaceShowsIt() async {
        let list = decisions()
        _ = await waitFor("the open asks", state: { list.state }) { $0.open.count == 3 }
        XCTAssertEqual(calls("UserOpenAsks").count, 1, "the load")
        XCTAssertTrue(calls("UserAsks").isEmpty)
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1))

        // A card arrives on a noted event: the open asks are read, the
        // history is not asked for.
        await noted(152, "yd-token", open: [Self.links, Self.map, Self.tidy, Self.token])
        let moved = await waitFor("yd-token open", state: { list.state }) { s in s.open.contains { $0.bead == "yd-token" } }
        XCTAssertEqual(calls("UserOpenAsks").count, 2)
        XCTAssertTrue(calls("UserAsks").isEmpty, "a noted event never reads the history")
        XCTAssertEqual(moved.decided, [])

        // The place appears: the whole queue, once, which lists the Decided
        // lines and the same open cards the open asks did.
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.links, Self.map, Self.tidy, Self.token], decided: [Self.greetDeclined]
        )))
        await list.read()
        XCTAssertEqual(calls("UserAsks").count, 1)
        let whole = list.state
        XCTAssertEqual(whole.open, moved.open, "open cards match a full read")
        XCTAssertEqual(whole.decided.map(\.what), ["declined"])

        // With it in front, a noted event still reads the open asks alone:
        // every note would cost the whole history again. The open cards
        // move at once, and the answer never wipes the history held.
        await noted(153, "yd-token", open: [Self.links, Self.map, Self.tidy])
        let after = await waitFor("yd-token gone", state: { list.state }) { s in !s.open.contains { $0.bead == "yd-token" } }
        XCTAssertEqual(calls("UserOpenAsks").count, 3)
        XCTAssertEqual(calls("UserAsks").count, 1)
        XCTAssertEqual(after.decided, whole.decided)

        // The place is read where it is in front, for the yard it is in
        // front of; a card pushed over the list, and the way back to it,
        // are no new appearing.
        nav.place = .lines
        XCTAssertNil(list.reading)
        await list.read()
        XCTAssertEqual(calls("UserAsks").count, 1, "nothing is read where the place is not in front")
        nav.place = .decide
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1))
        nav.openDecision(yard: "laptop", bead: "yd-links", ask: 3)
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1))
    }

    // A put-aside ask returns on its time with no event: the whole read
    // that listed it armed that, and the read at its time is of the open
    // asks, which show it open again.
    func testAPutAsideAskReturnsOnItsTimeFromAnOpenOnlyReadTheWholeReadArmed() async {
        let list = decisions()
        _ = await waitFor("the open asks", state: { list.state }) { $0.open.count == 3 }
        // Nothing is armed while the history is unread.
        XCTAssertTrue(clock.pending().allSatisfy { $0 < .seconds(1800) })

        // It is 11:30; the ask comes back at 12:00.
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.map, Self.tidy], decided: [Self.linksAside, Self.greetDeclined]
        )))
        await list.read()
        XCTAssertEqual(list.state.decided.map(\.what), ["put aside until 12:00", "declined"])
        _ = await waitFor("its return waited for", state: { self.clock.pending() }) { $0.contains(.seconds(1800)) }

        fake.nextFor(yard: "laptop", path: "/user/call/UserOpenAsks", FakeResponse.json(200, Self.openAsks(open: [Self.links, Self.map, Self.tidy])))
        clock.advance(.seconds(1800))
        let back = await waitFor("yd-links open again", state: { list.state }) { s in s.open.contains { $0.bead == "yd-links" } }
        XCTAssertEqual(calls("UserOpenAsks").count, 2, "the load and the one read at its time")
        XCTAssertEqual(calls("UserAsks").count, 1, "the return reads the open asks, never the whole queue")
        XCTAssertEqual(back.decided.map(\.what), ["declined"], "an ask open again is not held decided any more")
    }

    // A yard from before UserOpenAsks refuses it as a call it does not
    // have: each read of the queue is then the whole one, applied whole,
    // and the refusal is paid again by the next read. Any other refusal
    // is read once, with no second read, and changes nothing.
    func testAnOldYardReadsTheWholeQueueOnEveryReadAndAnyOtherRefusalReadsOnce() async {
        let list = decisions()
        _ = await waitFor("the open asks", state: { list.state }) { $0.open.count == 3 }
        fake.setAlways(yard: "laptop", path: "/user/call/UserOpenAsks") { .refused("no such method UserOpenAsks") }

        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.map, Self.tidy], decided: [Self.linksAside, Self.greetDeclined]
        )))
        await noted(152, "yd-links")
        let first = await waitFor("yd-links put aside", state: { list.state }) { s in !s.open.contains { $0.bead == "yd-links" } }
        XCTAssertEqual(first.decided.map(\.what), ["put aside until 12:00", "declined"], "the whole queue is applied whole, the history with it")
        XCTAssertEqual(calls("UserOpenAsks").count, 2)
        XCTAssertEqual(calls("UserAsks").count, 1)

        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.map, Self.tidy, Self.token], decided: [Self.linksAside, Self.greetDeclined]
        )))
        await noted(153, "yd-token")
        _ = await waitFor("yd-token open", state: { list.state }) { s in s.open.contains { $0.bead == "yd-token" } }
        XCTAssertEqual(calls("UserOpenAsks").count, 3, "nothing is remembered of an old yard")
        XCTAssertEqual(calls("UserAsks").count, 2)

        // Any other refusal: the one call, and the board as it was.
        let held = list.state
        fake.setAlways(yard: "laptop", path: "/user/call/UserOpenAsks") { .refused("the queue is not readable") }
        await noted(154, "yd-token")
        _ = await waitFor("the refused read", state: { self.calls("UserOpenAsks").count }) { $0 == 4 }
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(calls("UserOpenAsks").count, 4)
        XCTAssertEqual(calls("UserAsks").count, 2, "no second read")
        XCTAssertEqual(list.state, held)
    }

    // What the yard took of the person's own decision is read at once: the
    // whole queue, once per decision, however it was made; a decision the
    // yard refused reads nothing. The list keeps the last one the phone made
    // in sight, under the folded history, until the place is left or another
    // yard selected; the fold is shut each time the place comes back.
    func testEachOwnDecisionTheYardTookReadsTheWholeQueueOnceAndARefusedOneReadsNone() async {
        func whole(_ count: Int) async {
            _ = await waitFor("\(count) whole reads", state: { self.calls("UserAsks").count }) { $0 == count }
        }
        // A second paired yard, for a change of yard.
        records.keepYard(PairedYard(name: "south", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.select("laptop")
        // A pick, past the unlock where the pick is weighty: the card goes
        // back to the list, which holds the ask as decided at once.
        let list = decisions()
        _ = await waitFor("the open asks", state: { list.state }) { $0.open.count == 3 }
        XCTAssertNil(list.state.justDecided)
        XCTAssertFalse(list.state.decidedOpen)
        let map = await opened("yd-map", 7)
        map.choose(1)
        unlock.promptResults = [true]
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.links, Self.tidy], decided: [Self.mapAnswered, Self.greetDeclined]
        )))
        await map.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 1)
        let picked = await waitFor("yd-map decided", state: { list.state }) { s in !s.open.contains { $0.bead == "yd-map" } }
        XCTAssertEqual(picked.decided.map(\.what), ["answered: jo", "declined"])
        XCTAssertEqual(nav.place, .decide)
        XCTAssertEqual(nav.decidePath, [])
        await whole(1)
        map.leave()
        XCTAssertEqual(
            list.state.justDecided,
            DecidedLine(bead: "yd-map", ask: 7, question: "Who is U024BE7LH on slack?", what: "answered: jo")
        )

        // An approval of a run ask, which replaces the line.
        let tidy = await opened("yd-tidy", 9)
        unlock.promptResults = [true]
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.links], decided: [Self.tidyApproved, Self.mapAnswered, Self.greetDeclined]
        )))
        await tidy.approve()
        XCTAssertEqual(calls("ApproveAsk").count, 1)
        await whole(2)
        tidy.leave()
        _ = await waitFor("the approval's line", state: { list.state.justDecided?.bead }) { $0 == "yd-tidy" }
        XCTAssertEqual(list.state.justDecided?.what, "answered")

        // The history opens under its row, and stays open while a card is
        // pushed over the list and left. Leaving Decide shuts it and drops
        // the line; coming back brings neither back.
        list.toggleDecided()
        nav.openDecision(yard: "laptop", bead: "yd-greet", ask: 5)
        nav.closeDecision(yard: "laptop", bead: "yd-greet", ask: 5)
        XCTAssertTrue(list.state.decidedOpen)
        nav.place = .lines
        XCTAssertNil(list.state.justDecided)
        nav.place = .decide
        XCTAssertFalse(list.state.decidedOpen)
        XCTAssertNil(list.state.justDecided)

        // The giving of a secret.
        let login = await opened("yd-login", 34)
        unlock.promptResults = [true]
        await login.give(values: ["INPUT": "the-code"])
        XCTAssertEqual(calls("GiveSecret").count, 1)
        await whole(3)
        login.leave()

        // Later and Decline.
        let links = await opened("yd-links", 3)
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.map], decided: [Self.linksAside, Self.greetDeclined]
        )))
        await links.later()
        XCTAssertEqual(calls("DeferAsk").count, 1)
        await whole(4)
        links.leave()
        _ = await waitFor("the put-aside line", state: { list.state.justDecided?.what }) { $0 == "put aside until 12:00" }

        // Another yard takes the line with it, and it stays gone on the way
        // back.
        list.toggleDecided()
        records.select("south")
        records.select("laptop")
        XCTAssertFalse(list.state.decidedOpen)
        XCTAssertNil(list.state.justDecided)

        let greet = await opened("yd-map", 7)
        greet.declineWords("not now")
        await greet.decline()
        await greet.decline()
        XCTAssertEqual(calls("DeclineAsk").count, 1)
        await whole(5)
        greet.leave()

        // A pick the yard refuses is none of the yard's: nothing is read, and
        // nothing is kept in sight.
        nav.place = .lines
        nav.place = .decide
        let refused = await opened("yd-map", 7)
        refused.choose(2)
        unlock.promptResults = [true]
        fake.nextFor(yard: "laptop", path: "/user/call/AnswerAsk", FakeResponse.json(200, #"{"error": {"code": "error", "message": "that ask is not open"}}"#))
        await refused.pick()
        XCTAssertEqual(refused.state.refusal, "that ask is not open")
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(calls("UserAsks").count, 5)
        XCTAssertNil(mailroom.justDecided)
        refused.leave()

        // An answer that lands after the person left Decide keeps no line for
        // their return.
        let late = await opened("yd-map", 7)
        late.choose(1)
        unlock.holdNextPrompt = true
        let held = Task { @MainActor in await late.pick() }
        await unlock.waitForPrompt()
        nav.place = .chat
        await unlock.resumePrompt(true)
        await held.value
        await whole(6)
        XCTAssertNil(mailroom.justDecided)
        late.leave()
    }

    // Another client decides the open card's ask: the card reads the
    // whole queue once, and its done-line is drawn from the fresh
    // history. A card whose ask stays open reads nothing.
    func testACardWhoseAskLeavesTheOpenListReadsTheWholeQueueOnceForItsDoneLine() async {
        let list = decisions()
        _ = await waitFor("the open asks", state: { list.state }) { $0.open.count == 3 }
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.links, Self.map, Self.tidy], decided: [Self.greetDeclined]
        )))
        await list.read()
        XCTAssertEqual(calls("UserAsks").count, 1)

        // yd-map is answered elsewhere: the noted event's open-only read
        // drops it from the open list, and the open card reads the whole
        // queue once for the history the event does not carry.
        let map = await opened("yd-map", 7)
        XCTAssertNil(map.state.done)
        fake.nextFor(yard: "laptop", path: "/user/call/UserAsks", FakeResponse.json(200, Self.asks(
            open: [Self.links, Self.tidy], decided: [Self.mapAnswered, Self.greetDeclined]
        )))
        await noted(152, "yd-map", open: [Self.links, Self.tidy])
        let answered = await waitFor("yd-map answered elsewhere", state: { map.state }) { $0.done != nil }
        XCTAssertEqual(answered.done, "answered: jo")
        XCTAssertEqual(calls("UserAsks").count, 2)
        XCTAssertFalse(list.state.open.contains { $0.bead == "yd-map" })
        XCTAssertEqual(list.state.decided.first { $0.bead == "yd-map" }?.what, "answered: jo")
        XCTAssertNil(list.state.justDecided, "decided on another device: not this phone's")
        map.leave()

        // yd-links stays open through its note: its card reads nothing,
        // though the open-only read went.
        let links = await opened("yd-links", 3)
        await noted(153, "yd-tidy", open: [Self.links, Self.map])
        _ = await waitFor("the open-only read to leave this card open", state: { list.state }) {
            $0.open.map(\.bead) == ["yd-map", "yd-links"]
        }
        await Task.yield()
        XCTAssertEqual(calls("UserOpenAsks").count, 3)
        XCTAssertEqual(calls("UserAsks").count, 2)
        XCTAssertNil(links.state.done)
        links.leave()
    }

    func testTheAskLineAndTheContextAreOnTheCardFromTheReadAndEveryAskHasItsOwn() async {
        // Nothing is tapped to show them: the first state that reads the
        // card has the context, as desktop's card draws it always, and over
        // the question the line that names the bead and the ask, who asks and
        // how long ago (the clock is 11:30, the ask is from 09:30).
        let card = await opened("yd-links", 3)
        let first = card.state
        XCTAssertEqual(first.askLine, "yd-links · ask 3 · yardmaster · asked 2h")
        XCTAssertEqual(first.context, ["The links file declares the new source; 64 links still point at the old one."])
        XCTAssertEqual(first.knownBeads, ["yd-links", "yd-train"])

        // The next ask has its own, as the first had, and so has this
        // one when it is opened again after it.
        nav.showDecision(yard: "laptop", bead: "yd-map", ask: 7)
        card.open(yard: "laptop", bead: "yd-map", ask: 7)
        let next = await waitFor("the next ask", state: { card.state }) { $0.read && $0.ask == 7 }
        XCTAssertEqual(next.askLine, "yd-map · ask 7 · yardmaster · asked 2h")
        XCTAssertEqual(next.context, ["a delivery arrived from U024BE7LH in C1, who maps to nobody."])
        XCTAssertEqual(next.knownBeads, ["yd-map"], "an ask about nothing still chips its own bead")
        nav.showDecision(yard: "laptop", bead: "yd-links", ask: 3)
        card.open(yard: "laptop", bead: "yd-links", ask: 3)
        let again = await waitFor("the first ask again", state: { card.state }) { $0.read && $0.ask == 3 }
        XCTAssertEqual(again.askLine, first.askLine)
        XCTAssertEqual(again.context, first.context)

        // A part the yard gave no word for is left out of the line, and the
        // age is the desktop's: now, minutes, hours, days.
        let now = fixedNow
        XCTAssertEqual(askLine(bead: "yd-a", ask: 3, asker: "", since: "garbled", now: now), "yd-a · ask 3")
        XCTAssertEqual(askLine(bead: "yd-a", ask: 3, asker: "jo", since: "", now: now), "yd-a · ask 3 · jo")
        XCTAssertEqual(askLine(bead: "yd-a", ask: 3, asker: "jo", since: "2026-10-08T11:30:00Z", now: now), "yd-a · ask 3 · jo · asked now")
        XCTAssertEqual(askLine(bead: "yd-a", ask: 3, asker: "jo", since: "2026-10-08T11:25:00Z", now: now), "yd-a · ask 3 · jo · asked 5m")
        XCTAssertEqual(askLine(bead: "yd-a", ask: 3, asker: "jo", since: "2026-10-05T11:30:00Z", now: now), "yd-a · ask 3 · jo · asked 3d")
    }

    // The card's Copy: the question, each context line as written and what the
    // card draws after them, a blank line between the parts, and none of the
    // other lines of the card or what is typed on it.
    func testTheCardsCopyIsItsQuestionItsContextAndWhatItDraws() {
        let picking = DecisionState(
            weighty: ["WEIGHTY · trust: lets another yard in"],
            question: "Which checks should run?",
            defaultLine: "No answer by 20:23: takes 1 · Unit",
            context: ["The checks run **before** the release.", "Run `yardr bead show yd-shed`."],
            options: [
                Choice(number: 1, label: "Unit", consequence: "run the unit suite", defaulted: true),
                Choice(number: 2, label: "Lint", consequence: "run lint", recommended: true, why: "lint is fast"),
                Choice(number: 3, label: "You decide", consequence: ""),
            ],
            words: "typed so far"
        )
        XCTAssertEqual(cardText(picking), """
            Which checks should run?

            The checks run **before** the release.

            Run `yardr bead show yd-shed`.

            1. Unit: run the unit suite
            2. Lint: run lint (recommended)
            3. You decide
            """)

        // A card that is approved, not picked, has what it proposes in the
        // options' place, an invisible character marked as the card draws it;
        // one the yard refused to approve draws it all the same.
        var run = DecisionState(
            question: "Remove the merged worktrees now?",
            context: ["12 worktrees belong to landed beads."],
            options: [Choice(number: 1, label: "Drawn on no run card", consequence: "")],
            proposes: ["yardr depot tidy --merged", "removes the worktrees of landed\u{200B} beads"],
            approvable: true
        )
        let proposed = """
            Remove the merged worktrees now?

            12 worktrees belong to landed beads.

            yardr depot tidy --merged
            removes the worktrees of landedU+200B beads
            """
        XCTAssertEqual(cardText(run), proposed)
        run.approvable = false
        run.options = []
        XCTAssertEqual(cardText(run), proposed)

        // A code card's value is the reader's alone.
        let code = DecisionState(
            shownCode: .value(LoginCode(value: "K7QM-2XPD")),
            question: "Copy the link to page weekly-summary",
            context: ["Anyone who has it can read the page."],
            options: [Choice(number: 1, label: "Done", consequence: "the yard forgets the address")],
            typed: "35"
        )
        XCTAssertEqual(cardText(code), """
            Copy the link to page weekly-summary

            Anyone who has it can read the page.

            1. Done: the yard forgets the address
            """)
    }

    // About is the card's own bead's description and the beads the ask is
    // about, each a page of its description and notes, read once when its page
    // opens; Activity is the own bead's notes, newest first, with their count.
    // The card's read holds the own bead whole, so neither sheet calls
    // anything for it. A sheet is one model value, which a button or a chip
    // opens, one at a time.
    func testAboutHoldsTheBeadsBodyAndTheBeadsTheAskIsAboutAndActivityItsNotesNewestFirst() async throws {
        // The card's own bead has two notes, the second carrying a picture the
        // yard holds and a text file; the bead the ask is about carries a
        // different picture which the yard holds only after a retry.
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3])
        let shot = sha256Hex(png)
        let otherPNG = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 4, 5, 6])
        let otherHash = sha256Hex(otherPNG)
        fake.setBlob(yardName: "laptop", hash: shot, bytes: png)
        let canned = try XCTUnwrap(Canned.replies["Bead"])
        let ownFiles = #"[{"hash": "\#(shot)", "type": "image/png", "bytes": 11, "name": "links.png"}, {"hash": "\#(String(repeating: "ab", count: 32))", "type": "text/plain", "bytes": 4, "name": "notes.txt"}]"#
        let own = canned
            .replacingOccurrences(
                of: #""notes": [{"seq": 2,"#,
                with: #""notes": [{"seq": 1, "kind": "note", "author": "builder", "text": "Started on the links.", "at": "2026-10-08T08:00:00Z"}, {"seq": 2,"#
            )
            .replacingOccurrences(
                of: #""at": "2026-10-08T09:30:00Z"}], "asks""#,
                with: #""at": "2026-10-08T09:30:00Z", "files": \#(ownFiles)}], "asks""#
            )
        XCTAssertNotEqual(own, canned)
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, own))
        let card = await opened("yd-links", 3)
        // The card's own bead stands first and the bead the ask is about
        // second, nothing of it read before its page opens.
        let first = card.state
        XCTAssertEqual(first.details.map(\.id), ["yd-links", "yd-train"])
        XCTAssertEqual(first.details.map(\.title), ["Move the links", "Release train"])
        XCTAssertEqual(first.details.map(\.stage), ["new", "new"])
        XCTAssertEqual(first.details.map(\.head), ["About yd-links · Move the links", "About yd-train · Release train"])
        XCTAssertEqual(first.details.map(\.line), ["yd-links · Move the links · new", "yd-train · Release train · new"])
        XCTAssertEqual(first.details[1].notes, [], "nothing of the bead the ask is about is read before its page opens")
        XCTAssertNil(first.details[1].body)
        XCTAssertNil(first.sheet)

        // About: the own bead's description is from the read that drew the card.
        XCTAssertEqual(first.details[0].body, "The links file declares the new source.")
        XCTAssertTrue(first.hasAbout)
        XCTAssertFalse(first.details[0].loading)
        XCTAssertNil(first.details[0].error)
        // Activity: its notes, newest first, with their count; the picture of
        // the second is asked for as the card is read and drawn once it has
        // come, the text file is a line with its name.
        XCTAssertEqual(first.activity.map(\.author), ["yardmaster", "builder"])
        XCTAssertEqual(first.activity.map(\.text), ["the test passed on a copy", "Started on the links."])
        XCTAssertEqual(first.activity.map(\.at), ["09:30", "08:00"])
        let pictured = await waitFor("the own note's picture", state: { card.state.activity }) {
            $0.first?.images.first?.bytes != nil
        }
        XCTAssertEqual(pictured[0].images, [ShownImage(hash: shot, name: "links.png", bytes: png)])
        XCTAssertEqual(pictured[0].files, ["notes.txt"])

        // A sheet is one value of the model: Activity over the card, About at
        // the own bead, and a chip naming the bead the ask is about opens
        // About at that one. A second sheet replaces the first; a bead the
        // card does not name opens nothing; nothing is called for any.
        let reads = calls("Bead").count
        card.show(.activity)
        XCTAssertEqual(card.state.sheet, .activity)
        card.show(.about("yd-links"))
        XCTAssertEqual(card.state.sheet, .about("yd-links"), "one sheet at a time")
        card.show(.about("yd-train"))
        XCTAssertEqual(card.state.sheet, .about("yd-train"), "a chip opens About at its bead")
        card.show(.about("yd-nowhere"))
        XCTAssertEqual(card.state.sheet, .about("yd-train"), "a bead the card does not name opens nothing")
        XCTAssertEqual(DecisionSheet.about("yd-train").id, DecisionSheet.about("yd-links").id, "About is one sheet whichever bead it is at")
        XCTAssertNotEqual(DecisionSheet.about("yd-links").id, DecisionSheet.activity.id)
        card.closeSheet()
        XCTAssertNil(card.state.sheet)
        await card.readAbout("yd-links")
        await card.readAbout("yd-nowhere")
        XCTAssertEqual(calls("Bead").count, reads, "the own bead is the card's read, and a bead the card does not name is none")

        // The bead the ask is about is read when its page opens. The yard serves
        // its notes out of order: the page stands them newest first, as
        // Activity does, each with the time it was written.
        let body = "The release train leaves nightly. See https://example.com/train for the timetable."
        let notes = #"[{"seq": 2, "kind": "note", "author": "reviewer", "text": "Checked the timetable at https://example.com/timetable.", "at": "2026-10-08T10:00:00Z", "files": [{"hash": "\#(otherHash)", "type": "image/png", "bytes": 11, "name": "timetable.png"}]}, {"seq": 1, "kind": "note", "author": "builder", "text": "Started on the train.", "at": "2026-10-08T09:30:00Z"}]"#
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, #"{"result": {"id": "yd-train", "title": "Release train", "body": "\#(body)", "stage": "new", "labels": [], "notes": \#(notes), "asks": []}}"#))
        await card.readAbout("yd-train")
        let page = card.state.details
        XCTAssertFalse(page[1].loading)
        XCTAssertNil(page[1].error)
        XCTAssertEqual(page[1].body, body)
        XCTAssertEqual(page[1].notes.map(\.author), ["reviewer", "builder"])
        XCTAssertEqual(page[1].notes.map(\.text), ["Checked the timetable at https://example.com/timetable.", "Started on the train."])
        XCTAssertEqual(page[1].notes.map(\.at), ["10:00", "09:30"])
        XCTAssertEqual(calls("Bead").filter { $0["bead"] as? String == "yd-train" }.count, 1)
        // The picture misses on its first read. The page asked for again
        // asks again for it without reading the bead again.
        let missed = await waitFor("the second page's missing picture", state: { card.state.details[1].notes }) {
            $0.first?.images.first?.missed == true
        }
        XCTAssertEqual(missed[0].images, [ShownImage(hash: otherHash, name: "timetable.png", missed: true)])
        fake.setBlob(yardName: "laptop", hash: otherHash, bytes: otherPNG)
        await card.readAbout("yd-train")
        let drawn = await waitFor("the second page's picture", state: { card.state.details[1].notes }) {
            $0.first?.images.first?.bytes != nil
        }
        XCTAssertEqual(drawn[0].images, [ShownImage(hash: otherHash, name: "timetable.png", bytes: otherPNG)])
        XCTAssertEqual(drawn[1], CardNote(author: "builder", at: "09:30", text: "Started on the train."))
        XCTAssertEqual(fake.allRequests.filter { $0.path == "/user/blobs/\(shot)" }.count, 1)
        XCTAssertEqual(fake.allRequests.filter { $0.path == "/user/blobs/\(otherHash)" }.count, 2)
        // The web address in the description is a link, as the context's are,
        // and so is the one in a note.
        XCTAssertEqual(linked(body).runs.compactMap { $0.link }, [try XCTUnwrap(URL(string: "https://example.com/train"))])
        XCTAssertEqual(linked(drawn[0].text).runs.compactMap { $0.link }, [try XCTUnwrap(URL(string: "https://example.com/timetable"))])
        // The description and notes are read once: the page opened again, and
        // the sheet shut and opened, call nothing more.
        card.show(.about("yd-train"))
        card.closeSheet()
        await card.readAbout("yd-train")
        XCTAssertEqual(card.state.details[1].body, body)
        XCTAssertEqual(card.state.details[1].notes.map(\.author), ["reviewer", "builder"])
        XCTAssertEqual(calls("Bead").filter { $0["bead"] as? String == "yd-train" }.count, 1, "the description and notes are read once")

        // Pick still works with a sheet open: the ask carries no weight, so no
        // unlock stands in the way.
        card.show(.activity)
        card.choose(1)
        await card.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 1)
        XCTAssertEqual(calls("AnswerAsk")[0]["option"] as? Int, 1)
        XCTAssertEqual(nav.decidePath, [])
    }

    func testAnAboutPageWhoseReadFailsShowsItsErrorAndLeavesTheCardUsable() async {
        let card = await opened("yd-links", 3)
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, #"{"error": {"code": "error", "message": "the yard is tired"}}"#))
        await card.readAbout("yd-train")
        let failed = card.state.details
        XCTAssertFalse(failed[1].loading)
        XCTAssertNil(failed[1].body)
        XCTAssertEqual(failed[1].notes, [])
        XCTAssertEqual(failed[1].error, "the yard is tired")
        XCTAssertNil(card.state.error, "the card itself shows no error")
        // The card's own bead is made of the card's read, which did not
        // fail: the other page's failure leaves it whole.
        XCTAssertEqual(failed[0].id, "yd-links")
        XCTAssertNil(failed[0].error)
        XCTAssertEqual(failed[0].body, "The links file declares the new source.")

        // The page that opens again reads anew, and forgets the error as it does.
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", FakeResponse.json(200, #"{"result": {"id": "yd-train", "title": "Release train", "body": "The train leaves nightly.", "stage": "new", "labels": [], "notes": [], "asks": []}}"#))
        await card.readAbout("yd-train")
        XCTAssertNil(card.state.details[1].error)
        XCTAssertEqual(card.state.details[1].body, "The train leaves nightly.")
        XCTAssertEqual(calls("Bead").filter { $0["bead"] as? String == "yd-train" }.count, 2)

        // The card still picks with the failed page read.
        card.choose(3)
        await card.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 1)
        XCTAssertEqual(nav.decidePath, [])
    }

    func testAnOldAboutReadCannotClearTheReopenedCardsLoadingRead() async {
        let followed = FakeFollowed()
        followed.beads["yd-links"] = Bead(id: "yd-links", asks: [
            BeadAsk(
                ask: 3, question: "Move the links?",
                options: [AskOption(label: "Move")],
                about: [AboutBead(id: "yd-train", title: "Release train", stage: "new")]
            ),
        ])
        followed.beads["yd-train"] = Bead(
            id: "yd-train", body: "The train leaves nightly.",
            notes: [BeadNote(seq: 1, kind: "note", author: "builder", text: "Started.", at: "2026-10-08T09:30:00Z")]
        )
        let heldMailroom = Mailroom()
        heldMailroom.setFollowers(["laptop": followed])
        let now = fixedNow
        let heldModel = DecisionModel(
            mailroom: heldMailroom, records: records, nav: Nav(place: .decide), conversation: conversation, unlock: unlock,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        heldModel.open(yard: "laptop", bead: "yd-links", ask: 3)
        _ = await waitFor("the held card", state: { heldModel.state }) { $0.read }

        followed.holdBeadReads("yd-train", count: 2)
        heldModel.show(.about("yd-train"))
        let oldRead = Task { @MainActor in await heldModel.readAbout("yd-train") }
        _ = await waitFor("the first bead read", state: { followed.pendingBeadReadCount("yd-train") }) { $0 == 1 }
        XCTAssertTrue(heldModel.state.details[1].loading)

        // Leaving the card shuts its sheet and drops the read it was waiting on.
        heldModel.leave()
        XCTAssertNil(heldModel.state.sheet)
        XCTAssertFalse(heldModel.state.details[1].loading)
        heldModel.open(yard: "laptop", bead: "yd-links", ask: 3)
        XCTAssertNil(heldModel.state.sheet)

        let currentRead = Task { @MainActor in await heldModel.readAbout("yd-train") }
        _ = await waitFor("the reopened card's bead read", state: { followed.pendingBeadReadCount("yd-train") }) { $0 == 2 }
        XCTAssertTrue(heldModel.state.details[1].loading)

        followed.releaseBeadRead("yd-train")
        await oldRead.value
        XCTAssertTrue(heldModel.state.details[1].loading, "the stale read cannot clear the current read")
        XCTAssertNil(heldModel.state.details[1].body, "the stale read keeps nothing")
        XCTAssertEqual(heldModel.state.details[1].notes, [])

        followed.releaseBeadRead("yd-train")
        await currentRead.value
        XCTAssertFalse(heldModel.state.details[1].loading)
        XCTAssertEqual(heldModel.state.details[1].body, "The train leaves nightly.")
        XCTAssertEqual(heldModel.state.details[1].notes.map(\.author), ["builder"])
    }

    // Every card has its own bead whatever its kind, and a button stands only
    // where its sheet has something to say: About for a description of words
    // or a bead the ask is about, Activity for a note. The sheet a card had
    // open is gone when another card opens.
    func testEveryCardHasItsOwnBeadAndAButtonStandsOnlyWhereItsSheetHasSomething() async {
        // None of these asks names a bead it is about, as most do not, and none
        // has a description or a note: a weighty pick, a run, a login's code
        // and an answer in words. The last has both, and a bead it is about.
        let cards: [(bead: String, ask: Int64, title: String, about: Bool, notes: Int)] = [
            ("yd-map", 7, "Who wrote in", false, 0),
            ("yd-tidy", 9, "Tidy the sidings", false, 0),
            ("yd-login", 34, "Claude Code sign-in", false, 0),
            ("yd-words", 12, "A words answer", false, 0),
            ("yd-links", 3, "Move the links", true, 1),
        ]
        let card = decision()
        for (bead, ask, title, about, notes) in cards {
            card.open(yard: "laptop", bead: bead, ask: ask)
            let state = await waitFor("the card \(bead)", state: { card.state }) { $0.read && $0.ask == ask }
            XCTAssertEqual(state.details.first?.id, bead)
            XCTAssertEqual(state.details.first?.title, title)
            XCTAssertEqual(state.details.first?.stage, "new")
            XCTAssertNil(state.sheet, "\(bead) starts with no sheet: the card before it had its own")
            XCTAssertEqual(state.hasAbout, about, "\(bead): About stands where there is something to say")
            XCTAssertEqual(state.activity.count, notes, "\(bead): Activity counts the notes")
            // Activity opens only on notes; a chip opens About at the card's own
            // bead where its description is empty too, and says so.
            card.show(.activity)
            XCTAssertEqual(card.state.sheet, notes > 0 ? .activity : nil, bead)
            card.show(.about(bead))
            XCTAssertEqual(card.state.sheet, .about(bead), bead)
        }
        for (bead, _, _, _, _) in cards {
            XCTAssertEqual(calls("Bead").filter { $0["bead"] as? String == bead }.count, 1, "\(bead): the card's read, none for its sheets")
        }
        card.leave()
        XCTAssertNil(card.state.sheet, "leaving the card shuts its sheet")

        // What each sheet would hold is what the button stands on: a
        // description of words, or a bead the ask is about, makes About; a
        // note makes Activity; a blank description and no bead is neither.
        let note = BeadNote(seq: 1, kind: "note", author: "builder", text: "Started.", at: "2026-10-08T09:30:00Z")
        let plain = BeadAsk(ask: 1, question: "Which?", options: [AskOption(label: "This")])
        var named = plain
        named.about = [AboutBead(id: "yd-train", title: "Release train", stage: "new")]
        let (_, nav, held, _) = defaultYard(beads: [
            Bead(id: "yd-body", title: "Body", body: "Words.", stage: "new", asks: [plain]),
            Bead(id: "yd-notes", title: "Notes", stage: "new", notes: [note], asks: [plain]),
            Bead(id: "yd-about", title: "About", stage: "new", asks: [named]),
            Bead(id: "yd-blank", title: "Blank", body: " \n", stage: "new", asks: [plain]),
        ])
        let table: [(bead: String, about: Bool, notes: Int)] = [
            ("yd-body", true, 0), ("yd-notes", false, 1), ("yd-about", true, 0), ("yd-blank", false, 0),
        ]
        for (bead, about, notes) in table {
            let state = await shown(held, nav, bead, 1)
            XCTAssertEqual(state.hasAbout, about, "\(bead): About")
            XCTAssertEqual(state.activity.count, notes, "\(bead): Activity")
        }
        held.leave()
    }

    func testAnAskAboutItsOwnBeadGetsItsOneEntryAndActivityFollowsTheCardsReads() async {
        let started = BeadNote(seq: 1, kind: "note", author: "builder", text: "Started.", at: "2026-10-08T09:30:00Z")
        let ask = BeadAsk(
            ask: 3, question: "Move the links?", options: [AskOption(label: "Move")],
            about: [
                AboutBead(id: "yd-links", title: "Move the links", stage: "new"),
                AboutBead(id: "yd-train", title: "Release train", stage: "new"),
            ]
        )
        let followed = FakeFollowed()
        followed.beads["yd-links"] = Bead(id: "yd-links", title: "Move the links", body: "Move them.", stage: "new", notes: [started], asks: [ask])
        followed.up(loaded())
        let readMailroom = Mailroom()
        readMailroom.setFollowers(["laptop": followed])
        let now = fixedNow
        let card = DecisionModel(
            mailroom: readMailroom, records: records, nav: Nav(place: .decide), conversation: conversation, unlock: unlock,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        defer { card.leave() }
        card.open(yard: "laptop", bead: "yd-links", ask: 3)
        _ = await waitFor("the card", state: { card.state }) { $0.read }

        // The ask names the card's own bead and another: the own bead once
        // and first, from the read, and the other after it.
        XCTAssertEqual(card.state.details.map(\.id), ["yd-links", "yd-train"])
        XCTAssertEqual(card.state.activity.map(\.text), ["Started."])
        card.show(.activity)
        XCTAssertEqual(card.state.sheet, .activity)

        // The bead moves on and the yard says so: the card reads again, and the
        // open sheet shows the stage and the notes of that read, the newest
        // first.
        followed.beads["yd-links"] = Bead(
            id: "yd-links", title: "Move the links", body: "Move them.", stage: "review",
            notes: [started, BeadNote(seq: 2, kind: "note", author: "reviewer", text: "Looks right.", at: "2026-10-08T10:00:00Z")],
            asks: [ask]
        )
        followed.event(Event(seq: 152, kind: "stage", bead: "yd-links"))
        let fresh = await waitFor("the card read again", state: { card.state }) { $0.activity.count == 2 }
        XCTAssertEqual(fresh.details.map(\.id), ["yd-links", "yd-train"])
        XCTAssertEqual(fresh.details[0].stage, "review")
        XCTAssertEqual(fresh.activity.map(\.text), ["Looks right.", "Started."])
        XCTAssertEqual(fresh.sheet, .activity, "an open sheet stays open across the read")
        XCTAssertEqual(followed.beadAsked, ["yd-links", "yd-links"], "two reads of the card, none for its sheets or the other bead")
    }

    func testAskingAboutTheCardOpensTheCoordinatorsConversationWithTheBeadFirst() async {
        let followed = FakeFollowed()
        followed.beads["yd-links"] = Bead(id: "yd-links", asks: [
            BeadAsk(ask: 3, question: "Move the links?", options: [AskOption(label: "Move")]),
        ])
        followed.up(loaded())
        let askMailroom = Mailroom()
        askMailroom.setFollowers(["laptop": followed])
        let askNav = Nav(place: .decide, records: records)
        let now = fixedNow
        let zone: @Sendable () -> TimeZone = { TimeZone(secondsFromGMT: 0)! }
        let asked = ConversationModel(mailroom: askMailroom, now: { now }, zone: zone)
        let card = DecisionModel(
            mailroom: askMailroom, records: records, nav: askNav, conversation: asked, unlock: unlock,
            now: { now }, zone: zone
        )
        defer {
            card.leave()
            asked.leave()
        }

        // No card open: the Ask has nowhere to go.
        card.askCoordinator()
        XCTAssertEqual(records.kept.lastWith, [:])
        XCTAssertEqual(askNav.place, .decide)

        askNav.openDecision(yard: "laptop", bead: "yd-links", ask: 3)
        card.open(yard: "laptop", bead: "yd-links", ask: 3)
        _ = await waitFor("the card", state: { card.state }) { $0.read }
        // An answer without the field opens the yardmaster, and the
        // button says that name.
        XCTAssertEqual(card.coordinatorName(for: "laptop"), "yardmaster")
        card.askCoordinator()
        // Chat stands on the yard's conversation with the yardmaster, kept
        // for that yard; the decision stays pushed for the way back, still
        // open, and nothing was sent.
        XCTAssertEqual(askNav.place, .chat)
        XCTAssertEqual(records.kept.lastWith, ["laptop": "yardmaster"])
        XCTAssertEqual(askNav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-links", ask: 3)])
        XCTAssertNil(card.state.done)
        XCTAssertTrue(followed.answers.isEmpty && followed.defers.isEmpty && followed.declines.isEmpty && followed.sent.isEmpty)
        // The screen's open starts the draft, the bead's id its first
        // words.
        asked.open(yard: "laptop", with: "yardmaster")
        XCTAssertEqual(asked.state.title, "yardmaster")
        XCTAssertEqual(asked.state.draft, "yd-links ")

        // A yard whose coordinator has another name: the Ask opens that
        // crew member's conversation, and the button says that name.
        asked.leave()
        followed.up(loaded(coordinator: "mayor"))
        XCTAssertEqual(card.coordinatorName(for: "laptop"), "mayor")
        askNav.place = .decide
        card.askCoordinator()
        XCTAssertEqual(askNav.place, .chat)
        XCTAssertEqual(records.kept.lastWith, ["laptop": "mayor"])
        asked.open(yard: "laptop", with: "mayor")
        XCTAssertEqual(asked.state.title, "mayor")
        XCTAssertEqual(asked.state.draft, "yd-links ")
    }

    // MARK: an ask's default (yardr-f3fs, footplate-aka2)

    private static let ringOptions = [
        AskOption(label: "Red", consequence: "as loud as a fault"),
        AskOption(label: "Amber", consequence: "late, and not broken"),
        AskOption(label: "You decide", consequence: "leave it to yardmaster"),
    ]
    private static let findOptions = [
        AskOption(label: "The race", consequence: "fix it first"),
        AskOption(label: "The slow test", consequence: "after the release"),
        AskOption(label: "The flake\nthat comes and goes", consequence: "when it fails twice"),
    ]

    /// An open ask the yard takes option 2 of at 13:00 today, one pick.
    private static let ringsOpen = Bead(id: "yd-ring", title: "Rings on the board", stage: "new", asks: [
        BeadAsk(
            ask: 12, question: "Which ring colour for a late train?", context: ["The board shows a ring round a late train."],
            options: ringOptions, recommend: 1, why: "a late train is the first thing to see", state: "open",
            default: [2], defaultAt: "2026-10-08T13:00:00Z"
        ),
    ])
    /// An open ask that takes several picks: the yard takes 1 and 3 tomorrow.
    private static let findOpen = Bead(id: "yd-find", title: "Which findings go first", stage: "new", asks: [
        BeadAsk(
            ask: 13, question: "Which of the findings go first?", options: findOptions, state: "open",
            default: [1, 3], defaultAt: "2026-10-09T09:15:00Z"
        ),
    ])
    /// The ring ask the yard took at 09:23 today, after its 09:20.
    private static let ringsTaken = Bead(id: "yd-ring", title: "Rings on the board", stage: "new", asks: [
        BeadAsk(
            ask: 9, question: "Which ring colour for a late train?", context: ["The board shows a ring round a late train."],
            options: ringOptions, recommend: 1, why: "a late train is the first thing to see", state: "answered", option: 2,
            default: [2], defaultAt: "2026-10-08T09:20:00Z", byDefault: true, answeredAt: "2026-10-08T09:23:00Z"
        ),
    ])
    /// The several ask the yard took on another day.
    private static let findTaken = Bead(id: "yd-find", title: "Which findings go first", stage: "new", asks: [
        BeadAsk(
            ask: 6, question: "Which of the findings go first?", options: findOptions, state: "answered", option: 1, picks: [1, 3],
            default: [1, 3], defaultAt: "2026-10-07T09:00:00Z", byDefault: true, answeredAt: "2026-10-07T16:23:00Z"
        ),
    ])

    private static func ringRow(ask: Int64 = 12, at: String = "2026-10-08T13:00:00Z") -> OpenAsk {
        OpenAsk(
            bead: "yd-ring", beadTitle: "Rings on the board", ask: ask, question: "Which ring colour for a late train?",
            asker: "yardmaster", since: "2026-10-08T09:30:00Z", default: [2], defaultAt: at
        )
    }

    /// A stand-in yard holding `open`, `decided` and `beads`, and a card and a
    /// list over it, with the clock at 11:30 UTC on the day of the fixtures.
    private func defaultYard(
        open: [OpenAsk] = [], decided: [DecidedAsk] = [], beads: [Bead] = []
    ) -> (followed: FakeFollowed, nav: Nav, card: DecisionModel, list: DecisionsModel) {
        let followed = FakeFollowed()
        for bead in beads { followed.beads[bead.id] = bead }
        var state = loaded()
        state.asks = OpenQueue(open: open, decided: decided)
        followed.up(state)
        let room = Mailroom()
        room.setFollowers(["laptop": followed])
        let nav = Nav(place: .decide)
        let now = fixedNow
        let card = DecisionModel(
            mailroom: room, records: records, nav: nav, conversation: conversation, unlock: unlock,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        let list = DecisionsModel(records: records, mailroom: room, nav: nav, now: { now }, zone: { TimeZone(secondsFromGMT: 0)! })
        return (followed, nav, card, list)
    }

    private func shown(_ card: DecisionModel, _ nav: Nav, _ bead: String, _ ask: Int64) async -> DecisionState {
        nav.openDecision(yard: "laptop", bead: bead, ask: ask)
        card.open(yard: "laptop", bead: bead, ask: ask)
        return await waitFor("the card \(bead)", state: { card.state }) { $0.read }
    }

    // What a default says, in the yard's own words: the numbers and then the
    // labels, the clock for today and the day with it for any other, in the
    // person's zone.
    func testADefaultIsSaidWithItsPicksAndTheYardsClock() {
        let now = fixedNow
        let utc = TimeZone(secondsFromGMT: 0)!
        XCTAssertEqual(dayClock("2026-10-08T15:04:00Z", now: now, zone: utc), "15:04")
        XCTAssertEqual(dayClock("2026-10-09T15:04:00Z", now: now, zone: utc), "Fri 9 Oct 15:04")
        XCTAssertEqual(dayClock("2026-10-07T23:59:30.5Z", now: now, zone: utc), "Wed 7 Oct 23:59")
        // The day is the person's: 23:30 UTC is tomorrow at +02:00.
        XCTAssertEqual(dayClock("2026-10-08T23:30:00Z", now: now, zone: TimeZone(secondsFromGMT: 7200)!), "Fri 9 Oct 01:30")
        XCTAssertEqual(dayClock("not a time", now: now, zone: utc), "")
        XCTAssertEqual(dayClock("", now: now, zone: utc), "")

        XCTAssertEqual(pickText([2], labels: ["After Friday"]), "2 · After Friday")
        XCTAssertEqual(pickText([1, 3], labels: ["The race", "The slow test"]), "1, 3 · The race; The slow test")
        XCTAssertEqual(pickText([2], labels: []), "2", "the number alone until a label is known")
        // A label is one line; a number the ask has no option for names none.
        XCTAssertEqual(pickLabels([3, 1], among: ["Red", "Amber", "Two\nlines"]), ["Two lines", "Red"])
        XCTAssertEqual(pickLabels([0, 4, 2], among: ["Red", "Amber"]), ["Amber"])

        let open = Self.ringsOpen.asks[0]
        XCTAssertEqual(defaultLine(open, now: now, zone: utc), "No answer by 13:00: takes 2 · Amber")
        let several = Self.findOpen.asks[0]
        XCTAssertEqual(
            defaultLine(several, now: now, zone: utc),
            "No answer by Fri 9 Oct 09:15: takes 1, 3 · The race; The flake that comes and goes"
        )
        var timeless = open
        timeless.defaultAt = "garbled"
        XCTAssertNil(defaultLine(timeless, now: now, zone: utc), "no line where the time cannot be read")
        var none = open
        none.default = []
        XCTAssertNil(defaultLine(none, now: now, zone: utc))

        // The time of a taken card is the answer's own (`answered_at`), not
        // the ask's: the yard took this one three minutes late.
        XCTAssertEqual(takenLine(Self.ringsTaken.asks[0], now: now, zone: utc), "Taken by default at 09:23: 2 · Amber")
        XCTAssertEqual(
            takenLine(Self.findTaken.asks[0], now: now, zone: utc),
            "Taken by default at Wed 7 Oct 16:23: 1, 3 · The race; The flake that comes and goes"
        )
        var untimed = Self.ringsTaken.asks[0]
        untimed.answeredAt = ""
        XCTAssertEqual(takenLine(untimed, now: now, zone: utc), "Taken by default: 2 · Amber")
        XCTAssertEqual(standingPicks(Self.findTaken.asks[0]), [1, 3])
        XCTAssertEqual(standingPicks(Self.ringsTaken.asks[0]), [2])
    }

    // An open card says what the yard takes and when under its options, and
    // marks the option beside `recommended`; the choice stays the person's
    // (the phone preselects nothing). A card whose ask names none, or whose
    // default the yard dropped (it sends no time), is as it was.
    func testAnOpenCardSaysWhatTheYardTakesAndMarksItAndChoosesNothing() async {
        let (_, nav, card, _) = defaultYard(open: [Self.ringRow()], beads: [Self.ringsOpen])
        let one = await shown(card, nav, "yd-ring", 12)
        XCTAssertEqual(one.defaultLine, "No answer by 13:00: takes 2 · Amber")
        XCTAssertEqual(one.options.map(\.defaulted), [false, true, false])
        XCTAssertEqual(one.options.map(\.recommended), [true, false, false])
        XCTAssertEqual(one.chosen, 0, "the default preselects nothing, and neither does the recommendation")
        XCTAssertNil(one.taken)
        XCTAssertEqual(one.options.map(\.why), ["a late train is the first thing to see", "", ""])
        card.leave()

        // Several picks: every option the yard takes, in card order.
        let several = defaultYard(open: [OpenAsk(
            bead: "yd-find", ask: 13, question: "Which of the findings go first?", asker: "yardmaster",
            since: "2026-10-08T09:30:00Z", default: [1, 3], defaultAt: "2026-10-09T09:15:00Z"
        )], beads: [Self.findOpen])
        let many = await shown(several.card, several.nav, "yd-find", 13)
        XCTAssertEqual(many.defaultLine, "No answer by Fri 9 Oct 09:15: takes 1, 3 · The race; The flake that comes and goes")
        XCTAssertEqual(many.options.map(\.defaulted), [true, false, true])
        XCTAssertEqual(many.chosen, 0)

        // An older yard's card has no default; and one whose default the yard
        // dropped sends no time and no default.
        var older = Self.ringsOpen
        older.asks[0].default = []
        older.asks[0].defaultAt = ""
        let plain = defaultYard(open: [OpenAsk(bead: "yd-ring", ask: 12, question: "Which?", asker: "yardmaster")], beads: [older])
        let dropped = await shown(plain.card, plain.nav, "yd-ring", 12)
        XCTAssertNil(dropped.defaultLine)
        XCTAssertEqual(dropped.options.map(\.defaulted), [false, false, false])
        XCTAssertEqual(dropped.options.map(\.recommended), [true, false, false], "the recommendation is as it was")
    }

    // The why of a recommendation stands on the recommended option alone, under
    // its own row (the desktop's lever); a recommendation no option holds has a
    // line of its own past the options, `recommended: <why>` or the word alone,
    // where there are options to stand past; and no recommendation says no why.
    func testTheWhyStandsOnTheRecommendedOptionAloneAndARecommendationNoOptionHoldsHasALineOfItsOwn() async {
        let options = [AskOption(label: "Red"), AskOption(label: "Amber"), AskOption(label: "You decide")]
        // (the ask's `recommend` and `why`, its options, what each option's why
        // and the line past the options are)
        let table: [(recommend: Int64, why: String, options: [AskOption], whys: [String], line: String?)] = [
            (2, "late is not broken", options, ["", "late is not broken", ""], nil),
            (2, "", options, ["", "", ""], nil),
            (5, "the options held none of it", options, ["", "", ""], "recommended: the options held none of it"),
            (5, "", options, ["", "", ""], "recommended"),
            (0, "a why with nothing recommended", options, ["", "", ""], nil),
            (1, "words alone have no list to stand past", [], [], nil),
        ]
        let (_, nav, card, _) = defaultYard(beads: [
            Bead(id: "yd-rec", title: "Recommend", stage: "new", asks: table.enumerated().map { index, row in
                BeadAsk(ask: Int64(index + 1), question: "Which?", options: row.options, recommend: row.recommend, why: row.why)
            }),
        ])
        for (index, row) in table.enumerated() {
            let state = await shown(card, nav, "yd-rec", Int64(index + 1))
            XCTAssertEqual(state.options.map(\.why), row.whys, "ask \(index + 1)")
            XCTAssertEqual(state.recommendedLine, row.line, "ask \(index + 1)")
            XCTAssertEqual(
                state.options.map(\.recommended), (1...3).map { Int64($0) == row.recommend }.prefix(row.options.count).map { $0 },
                "ask \(index + 1): the mark is as it was"
            )
            card.leave()
        }
        XCTAssertEqual(recommendedLine(why: ""), "recommended")
        XCTAssertEqual(recommendedLine(why: "because"), "recommended: because")
    }

    // A card the yard took says so with the time it was taken, offers Change,
    // which opens the options with the standing pick chosen (not the
    // recommended one) and sends a pick as Pick does; the yard records it as
    // the person's, so the card goes back to the list.
    func testACardTheYardTookByDefaultOffersChangeWhichPostsAPick() async {
        let taken = DecidedAsk(
            bead: "yd-ring", beadTitle: "Rings on the board", ask: 9, question: "Which ring colour for a late train?", state: "answered",
            option: 2, optionLabel: "Amber", default: [2], defaultAt: "2026-10-08T09:20:00Z", byDefault: true, answeredAt: "2026-10-08T09:23:00Z"
        )
        let (followed, nav, card, _) = defaultYard(decided: [taken], beads: [Self.ringsTaken])
        let state = await shown(card, nav, "yd-ring", 9)
        XCTAssertEqual(state.taken, TakenDefault(line: "Taken by default at 09:23: 2 · Amber", changeable: true, changing: false))
        XCTAssertNil(state.defaultLine, "the open card's line gives way to the taken one")
        XCTAssertEqual(state.chosen, 0)
        XCTAssertEqual(state.options.map(\.defaulted), [false, true, false], "the marks stay for the options Change opens")
        XCTAssertEqual(state.standing, [], "a card the yard took keeps its own look: no circles of an answered card")

        // Pick sends nothing until Change has opened the options.
        card.choose(1)
        await card.pick()
        XCTAssertTrue(followed.answers.isEmpty)

        card.toggleChange()
        let changing = card.state
        XCTAssertEqual(changing.taken?.changing, true)
        XCTAssertEqual(changing.chosen, 2, "the standing pick is chosen, not the recommended 1")
        XCTAssertEqual(changing.standing, [], "the options Change opens mark what the person chooses")
        card.toggleChange()
        XCTAssertEqual(card.state.taken?.changing, false)
        XCTAssertEqual(card.state.chosen, 0, "Change shut again chooses nothing")
        card.toggleChange()
        card.choose(1)
        card.words("red after all")
        await card.pick()
        XCTAssertEqual(followed.answers.count, 1)
        XCTAssertEqual(followed.answers[0].0, "yd-ring")
        XCTAssertEqual(followed.answers[0].1, 9)
        XCTAssertEqual(followed.answers[0].2, 1)
        XCTAssertEqual(followed.answers[0].3, "red after all")
        XCTAssertFalse(followed.answers[0].4, "a routine pick goes with no `weighed`")
        XCTAssertEqual(nav.decidePath, [], "the card goes back to the list")
        _ = await waitFor("the whole queue read", state: { followed.wholeAskReads }) { $0 == 1 }
        card.leave()

        // The standing pick itself is sent as it stands: the person agrees.
        let again = defaultYard(decided: [taken], beads: [Self.ringsTaken])
        _ = await shown(again.card, again.nav, "yd-ring", 9)
        again.card.toggleChange()
        await again.card.pick()
        XCTAssertEqual(again.followed.answers.map(\.2), [2])

        // A standing pick that needs words waits for them, as on an open card.
        var needing = Self.ringsTaken
        needing.asks[0].options[1].noteRequired = true
        let worded = defaultYard(decided: [taken], beads: [needing])
        _ = await shown(worded.card, worded.nav, "yd-ring", 9)
        worded.card.toggleChange()
        XCTAssertTrue(worded.card.state.needsWords)
        await worded.card.pick()
        XCTAssertTrue(worded.followed.answers.isEmpty)
        worded.card.words("amber it is")
        await worded.card.pick()
        XCTAssertEqual(worded.followed.answers.map(\.3), ["amber it is"])

        // Several picks: the line names each, and when the ask has `several`
        // set, Change starts with every standing pick ticked and sends them all.
        let manyTaken = DecidedAsk(
            bead: "yd-find", ask: 6, question: "Which of the findings go first?", state: "answered", option: 1,
            picks: [1, 3], pickLabels: ["The race", "The flake"], default: [1, 3], byDefault: true, answeredAt: "2026-10-07T16:23:00Z"
        )
        let several = defaultYard(decided: [manyTaken], beads: [Self.findTaken])
        let many = await shown(several.card, several.nav, "yd-find", 6)
        XCTAssertEqual(many.taken?.line, "Taken by default at Wed 7 Oct 16:23: 1, 3 · The race; The flake that comes and goes")
        XCTAssertEqual(many.options.map(\.defaulted), [true, false, true])
        several.card.toggleChange()
        XCTAssertEqual(several.card.state.chosen, 1)

        var findSeveralTaken = Self.findTaken
        findSeveralTaken.asks[0].several = true
        let severalChange = defaultYard(decided: [manyTaken], beads: [findSeveralTaken])
        _ = await shown(severalChange.card, severalChange.nav, "yd-find", 6)
        XCTAssertEqual(severalChange.card.state.ticked, [], "nothing ticked while Change is shut")
        severalChange.card.toggleChange()
        XCTAssertEqual(severalChange.card.state.ticked, [1, 3], "Change starts with every standing pick ticked")
        XCTAssertEqual(severalChange.card.state.chosen, 0)
        await severalChange.card.pick()
        XCTAssertEqual(severalChange.followed.answersPicks, [[1, 3]])
        XCTAssertEqual(severalChange.followed.answers.map(\.2), [0])
        severalChange.card.leave()

        // An answer a person gave (the yard's mark is gone) is a plain decided
        // card, as it was.
        var theirs = Self.ringsTaken
        theirs.asks[0].byDefault = false
        theirs.asks[0].answeredAt = ""
        let person = defaultYard(beads: [theirs])
        let plain = await shown(person.card, person.nav, "yd-ring", 9)
        XCTAssertNil(plain.taken)
        person.card.toggleChange()
        XCTAssertEqual(person.card.state.chosen, 0, "there is no Change on a card the person answered")
        XCTAssertEqual(plain.options.map(\.recommended), [true, false, false], "the recommendation stays on its option")
        XCTAssertEqual(plain.standing, [2], "what stands is marked, not the recommended 1")
        person.card.choose(3)
        XCTAssertEqual((1...3).map { person.card.state.isOn($0) }, [false, true, false], "the mark is the ask's, not the choice's")
        person.card.leave()

        // Every other ask open no more: what stands, and the words that went
        // with it, each once. A several-picks card's boxes are ticked as
        // recommended and marked as answered; a declined or aside one and one
        // taken back mark no option.
        let four = [AskOption(label: "A"), AskOption(label: "B"), AskOption(label: "C"), AskOption(label: "D")]
        // (the ask, what stands, the words under the done-line, the done-line)
        let ended: [(ask: BeadAsk, standing: [Int64], words: String, done: String)] = [
            (
                BeadAsk(
                    ask: 1, question: "Which?", options: four, recommend: 1, several: true, recommended: [1, 2],
                    state: "answered", option: 3, words: "the two late ones", picks: [3, 4]
                ),
                [3, 4], "the two late ones", "answered: 3, 4 · C; D"
            ),
            (
                BeadAsk(ask: 2, question: "Which?", options: four, state: "answered", option: 2, words: "B, but after Friday"),
                [2], "B, but after Friday", "answered: B"
            ),
            // An answer in words alone is the line itself: not said twice.
            (BeadAsk(ask: 3, question: "Which?", options: four, state: "answered", words: "none of them"), [], "", "answered: none of them"),
            (BeadAsk(ask: 4, question: "Which?", options: four, recommend: 1, state: "declined", words: "not this week"), [], "not this week", "declined"),
            (BeadAsk(ask: 5, question: "Which?", options: four, state: "taken back", words: "the cache is gone", by: "yardmaster"), [], "the cache is gone", "taken back by yardmaster"),
            (BeadAsk(ask: 6, question: "Which?", options: four, state: "put aside", returnAt: "2026-10-08T12:00:00Z"), [], "", "put aside until 12:00"),
        ]
        let over = defaultYard(beads: [Bead(id: "yd-done", title: "Ended", stage: "new", asks: ended.map { $0.ask })])
        for row in ended {
            let state = await shown(over.card, over.nav, "yd-done", row.ask.ask)
            XCTAssertEqual(state.standing, row.standing, "ask \(row.ask.ask)")
            XCTAssertEqual(state.decidedWords, row.words, "ask \(row.ask.ask)")
            XCTAssertEqual(state.done, row.done, "ask \(row.ask.ask)")
            if !row.standing.isEmpty {
                XCTAssertEqual((1...4).map { state.isOn($0) }, (1...4).map { row.standing.contains($0) }, "ask \(row.ask.ask)")
            }
            over.card.leave()
        }
    }

    // On a closed bead a pick is refused and the default stands: the card
    // says so, with no Change. The yard says a bead's status only once
    // yardr-zkec lands, so the card knows it from the status when sent and
    // from the yard's refusal of a Change when not, and either way reads the
    // bead and the queue again.
    func testOnAClosedBeadTheTakenCardHasNoChange() async {
        var closed = Self.ringsTaken
        closed.status = "closed"
        let (followed, nav, card, _) = defaultYard(beads: [closed])
        let state = await shown(card, nav, "yd-ring", 9)
        XCTAssertEqual(state.taken, TakenDefault(line: "Taken by default at 09:23: 2 · Amber", changeable: false, changing: false))
        XCTAssertEqual(defaultStands, "The bead is closed, so the default stands.")
        card.toggleChange()
        XCTAssertEqual(card.state.taken?.changing, false)
        card.choose(1)
        await card.pick()
        XCTAssertTrue(followed.answers.isEmpty)
        card.leave()

        // No status from the yard: Change is offered, the yard refuses it in
        // its own words, and the card is read again as the yard has it.
        let open = defaultYard(beads: [Self.ringsTaken])
        _ = await shown(open.card, open.nav, "yd-ring", 9)
        XCTAssertEqual(open.card.state.taken?.changeable, true)
        open.followed.answerRefuse = .refused(code: "error", message: "bead yd-ring is closed: the default stands")
        open.card.toggleChange()
        let asked = open.followed.beadAsked.count
        let wholeReads = open.followed.wholeAskReads
        await open.card.pick()
        let refused = open.card.state
        XCTAssertEqual(refused.taken, TakenDefault(line: "Taken by default at 09:23: 2 · Amber", changeable: false, changing: false))
        XCTAssertNil(refused.error, "the card says the default stands, and not the refusal")
        XCTAssertNil(refused.elsewhere, "there is no command that would answer it on the yard's machine")
        XCTAssertEqual(refused.chosen, 0)
        XCTAssertTrue(open.followed.answers.isEmpty)
        _ = await waitFor("the bead and the queue read again", state: { (open.followed.beadAsked.count, open.followed.wholeAskReads) }) {
            $0.0 > asked && $0.1 == wholeReads + 1
        }
        XCTAssertEqual(open.nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-ring", ask: 9)], "the card stays")
        open.card.toggleChange()
        XCTAssertEqual(open.card.state.taken?.changing, false, "no Change on a card the yard says is closed")
        open.card.leave()

        // Any other refusal is said in the yard's words, the options stay open
        // with the pick chosen, and the card is read again as well.
        let other = defaultYard(beads: [Self.ringsTaken])
        _ = await shown(other.card, other.nav, "yd-ring", 9)
        other.followed.answerRefuse = .refused(code: "error", message: "ask 9 is not yours to change")
        other.card.toggleChange()
        other.card.choose(3)
        let otherAsked = other.followed.beadAsked.count
        await other.card.pick()
        let said = other.card.state
        XCTAssertEqual(said.error, "Not answered: ask 9 is not yours to change")
        XCTAssertEqual(said.taken?.changeable, true)
        XCTAssertEqual(said.taken?.changing, true)
        XCTAssertEqual(said.chosen, 3)
        XCTAssertNil(said.elsewhere)
        _ = await waitFor("the bead read again", state: { other.followed.beadAsked.count }) { $0 > otherAsked }
    }

    // The yard takes the default while its card is open: the card reads the
    // queue and the bead again and becomes the taken card, with no reload.
    func testAnOpenCardWhoseDefaultTheYardTakesBecomesTheTakenCard() async {
        let (followed, nav, card, list) = defaultYard(open: [Self.ringRow()], beads: [Self.ringsOpen])
        let open = await shown(card, nav, "yd-ring", 12)
        XCTAssertNil(open.taken)
        XCTAssertEqual(list.state.defaulting.map(\.ask), [12])

        var took = Self.ringsOpen
        took.asks[0].state = "answered"
        took.asks[0].option = 2
        took.asks[0].byDefault = true
        took.asks[0].answeredAt = "2026-10-08T11:31:00Z"
        followed.beads["yd-ring"] = took
        followed.openAsksAgain = OpenQueue(open: [])
        followed.asksAgain = Asks(open: [], decided: [DecidedAsk(
            bead: "yd-ring", beadTitle: "Rings on the board", ask: 12, question: "Which ring colour for a late train?", state: "answered",
            option: 2, optionLabel: "Amber", default: [2], defaultAt: "2026-10-08T13:00:00Z", byDefault: true, answeredAt: "2026-10-08T11:31:00Z"
        )])
        followed.event(Event(seq: 152, kind: "noted", actor: "yard", at: "2026-10-08T11:31:00Z", bead: "yd-ring", data: [:]))
        let taken = await waitFor("the taken card", state: { card.state }) { $0.taken != nil }
        XCTAssertEqual(taken.taken?.line, "Taken by default at 11:31: 2 · Amber")
        XCTAssertNil(taken.defaultLine)
        let whole = await waitFor("the group", state: { list.state }) { !$0.defaulted.isEmpty }
        XCTAssertEqual(whole.defaulting, [])
        XCTAssertEqual(whole.defaulted.map(\.what), ["took 2 · Amber"])
    }

    // The yard takes an ask's default while the list is in front
    // (footplate-ios-kddj): the ask leaves "Will take their default" with the
    // open-only read the noted event makes, and the history, as the last whole
    // read left it, does not have it yet. The list's key moves, so the place
    // reads the whole queue once and the row is under "Taken by default" at
    // once, not at the next whole read the place makes. An ask gone while the
    // place is elsewhere, one the open list still holds (it lost its default)
    // and one the history already holds (a whole read moved both halves)
    // move no key.
    func testAnAskTheYardTakesWhileTheListIsInFrontJoinsTakenByDefaultWithOneWholeRead() async {
        let rows = (12...16).map { Self.ringRow(ask: Int64($0)) }
        let bead = Bead(
            id: "yd-ring", title: "Rings on the board", stage: "new",
            asks: rows.map { row in
                BeadAsk(
                    ask: row.ask, question: row.question, options: Self.ringOptions,
                    state: "open", default: row.default, defaultAt: row.defaultAt
                )
            }
        )
        let (followed, nav, card, list) = defaultYard(open: rows, beads: [bead])
        var open = rows
        var history: [DecidedAsk] = []
        /// The yard took `ask`'s default at `at`: the history has it, and the
        /// open asks the noted event reads do not.
        func took(_ ask: Int64, at: String) {
            open.removeAll { $0.ask == ask }
            history.insert(DecidedAsk(
                bead: "yd-ring", beadTitle: "Rings on the board", ask: ask, question: "Which ring colour for a late train?",
                state: "answered", option: 2, optionLabel: "Amber", default: [2], defaultAt: "2026-10-08T13:00:00Z",
                byDefault: true, answeredAt: at
            ), at: 0)
            followed.openAsksAgain = OpenQueue(open: open)
            followed.asksAgain = Asks(open: open, decided: history)
        }
        func yardNotes(_ seq: Int64) {
            followed.event(Event(seq: seq, kind: "noted", actor: "yard", at: "2026-10-08T11:31:00Z", bead: "yd-ring", data: [:]))
        }

        // The place appears: its one whole read, under the key it reads by.
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1))
        await list.read()
        XCTAssertEqual(followed.wholeAskReads, 1)
        XCTAssertEqual(list.state.defaulting.map(\.ask), [12, 13, 14, 15, 16])
        XCTAssertEqual(list.state.defaulted, [])

        // The yard takes ask 12. The row has left the first group, and no
        // history has it yet: the key moved, and no whole read was made.
        took(12, at: "2026-10-08T11:31:00Z")
        yardNotes(152)
        _ = await waitFor("ask 12 gone from the open asks", state: { list.state.defaulting.map(\.ask) }) { $0 == [13, 14, 15, 16] }
        XCTAssertEqual(list.state.defaulted, [], "in neither group until the history is read")
        XCTAssertEqual(followed.wholeAskReads, 1, "a noted event alone reads no history")
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1, gone: 1))

        // The place reads on its key, once: the row is under the second group.
        await list.read()
        XCTAssertEqual(followed.wholeAskReads, 2)
        XCTAssertEqual(list.state.defaulted.map(\.ask), [12])
        XCTAssertEqual(list.state.defaulted.map(\.what), ["took 2 · Amber"])
        XCTAssertEqual(list.state.defaulting.map(\.ask), [13, 14, 15, 16])
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1, gone: 1), "the read moves nothing of the key")

        // With Decide elsewhere nothing counts: the place's appearing reads.
        nav.place = .chat
        took(13, at: "2026-10-08T11:32:00Z")
        yardNotes(153)
        _ = await waitFor("ask 13 gone from the open asks", state: { list.state.defaulting.map(\.ask) }) { $0 == [14, 15, 16] }
        XCTAssertNil(list.reading)
        nav.place = .decide
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1, gone: 1), "the appearing is a change of the key already")
        await list.read()
        XCTAssertEqual(followed.wholeAskReads, 3)
        XCTAssertEqual(list.state.defaulted.map(\.ask), [13, 12], "newest first")

        // An ask the open list still holds is not gone: the yard drops ask 14's
        // default, which leaves a plain wait, and no history is wanted.
        let plain = OpenAsk(bead: "yd-ring", ask: 14, question: "Which ring colour for a late train?", asker: "yardmaster", since: "2026-10-08T09:30:00Z")
        open = open.map { $0.ask == 14 ? plain : $0 }
        followed.openAsksAgain = OpenQueue(open: open)
        followed.asksAgain = Asks(open: open, decided: history)
        yardNotes(154)
        _ = await waitFor("ask 14 a wait", state: { list.state.open.map(\.ask) }) { $0 == [14] }
        XCTAssertEqual(list.state.defaulting.map(\.ask), [15, 16])
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1, gone: 1))

        // The card over Decide reads the whole queue itself when its ask
        // leaves. It moves the row without a second list-triggered read.
        _ = await shown(card, nav, "yd-ring", 15)
        XCTAssertEqual(followed.wholeAskReads, 3, "opening a card does not read the list's history")
        took(15, at: "2026-10-08T11:33:00Z")
        yardNotes(155)
        _ = await waitFor("the open card's whole read", state: { followed.wholeAskReads }) { $0 == 4 }
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1, gone: 1), "the card's read covers its own route")
        XCTAssertEqual(list.state.defaulted.map(\.ask), [15, 13, 12])
        card.leave()
        nav.closeDecision(yard: "laptop", bead: "yd-ring", ask: 15)

        // A whole read that finds ask 16 taken moves the open list and the
        // history together: the ask is placed, and asks for no read.
        took(16, at: "2026-10-08T11:34:00Z")
        await list.read()
        XCTAssertEqual(followed.wholeAskReads, 5)
        XCTAssertEqual(list.state.defaulting.map(\.ask), [])
        XCTAssertEqual(list.state.defaulted.map(\.ask), [16, 15, 13, 12])
        XCTAssertEqual(list.reading, DecisionsReading(yard: "laptop", generation: 1, gone: 1))
    }

    // The list keeps the asks that name a default in two quiet groups under
    // the cards: those the yard will take, soonest first, and those it took in
    // the last three days, newest first by the time each was taken. They are
    // no card and no part of the list's count, which is the asks that wait.
    func testTheListKeepsTwoQuietGroupsApartFromTheWaitsAndCountsOnlyTheWaits() async {
        func decided(_ bead: String, _ ask: Int64, answered: String?, picks: [Int64] = [], labels: [String] = [], label: String = "Amber") -> DecidedAsk {
            DecidedAsk(
                bead: bead, beadTitle: bead, ask: ask, question: "Question \(ask)?", asker: "yardmaster", state: "answered",
                option: picks.first ?? 2, optionLabel: label, picks: picks, pickLabels: labels, default: [2],
                defaultAt: "2026-10-01T00:00:00Z", byDefault: answered != nil, answeredAt: answered ?? ""
            )
        }
        func quiet(_ bead: String, _ ask: Int64, _ picks: [Int64], at: String) -> OpenAsk {
            OpenAsk(bead: bead, ask: ask, question: "Open \(ask)?\nSecond line.", asker: "yardmaster", since: "2026-10-08T09:30:00Z", default: picks, defaultAt: at)
        }
        let open = [
            OpenAsk(bead: "yd-links", beadTitle: "Move the links", ask: 3, question: "Move the links?", asker: "yardmaster", since: "2026-10-08T09:30:00Z"),
            quiet("yd-ring", 12, [2], at: "2026-10-08T14:00:00Z"),
            quiet("yd-find", 13, [1, 3], at: "2026-10-08T12:30:00Z"),
            quiet("yd-late", 14, [1], at: "2026-10-09T09:15:00Z"),
            // A default with no time is not one the yard will take: a wait.
            OpenAsk(bead: "yd-odd", ask: 15, question: "Odd?", asker: "yardmaster", since: "2026-10-08T09:40:00Z", default: [1]),
        ]
        let history = [
            decided("yd-find", 6, answered: "2026-10-07T11:30:00Z", picks: [1, 3], labels: ["The race", "The flake"]),
            decided("yd-ring", 9, answered: "2026-10-08T10:30:00Z"),
            // A person answered this one after the yard took it: it has left.
            decided("yd-ring", 8, answered: nil, label: "Red"),
            // Exactly three days back is kept, a second more is not.
            decided("yd-edge", 5, answered: "2026-10-05T11:30:00Z"),
            decided("yd-old", 4, answered: "2026-10-05T11:29:59Z"),
            DecidedAsk(bead: "yd-greet", ask: 2, question: "Greet?", state: "declined"),
        ]
        let beads = [
            Bead(id: "yd-ring", title: "Rings", asks: [BeadAsk(ask: 12, options: Self.ringOptions, state: "open")]),
            Bead(id: "yd-find", title: "Findings", asks: [BeadAsk(ask: 13, options: Self.findOptions, state: "open")]),
            Bead(id: "yd-late", title: "Late", asks: [BeadAsk(ask: 14, options: [AskOption(label: "Now"), AskOption(label: "Later")], state: "open")]),
        ]
        let (followed, nav, _, list) = defaultYard(open: open, decided: history, beads: beads)
        let state = list.state
        // The waits: the plain ask and the one whose default has no time. The
        // count is theirs alone: it is what it was before any default.
        XCTAssertEqual(state.open.map(\.ask), [15, 3], "newest first: yd-odd asked after yd-links")
        XCTAssertEqual(state.open.count, 2)
        // Soonest first, whatever the order the yard lists them in; the time
        // at the right is today's clock, and the day with it for another.
        XCTAssertEqual(state.defaulting.map(\.ask), [13, 12, 14])
        XCTAssertEqual(state.defaulting.map(\.when), ["12:30", "14:00", "Fri 9 Oct 09:15"])
        XCTAssertEqual(state.defaulting.map(\.question), ["Open 13?", "Open 12?", "Open 14?"], "the question's first line")
        XCTAssertEqual(state.defaulting.map(\.what), ["takes 1, 3", "takes 2", "takes 1"], "the numbers alone until the beads are read")
        // Newest first by the time taken, the window three days, and a
        // person's own answer is no longer the yard's.
        XCTAssertEqual(state.defaulted.map(\.ask), [9, 6, 5])
        XCTAssertEqual(state.defaulted.map(\.what), ["took 2 · Amber", "took 1, 3 · The race; The flake", "took 2 · Amber"])
        XCTAssertEqual(state.defaulted.map(\.when), ["1 h ago", "1 day ago", "3 days ago"])
        XCTAssertEqual(state.decided.count, 6, "the history lists every decided ask, as it did")

        // The beads are read once each, for the labels of the rows.
        XCTAssertEqual(Set(list.unlabelled.map(\.bead)), ["yd-ring", "yd-find", "yd-late"])
        await list.readLabels()
        XCTAssertEqual(Set(followed.beadAsked), ["yd-ring", "yd-find", "yd-late"])
        XCTAssertEqual(list.unlabelled, [])
        XCTAssertEqual(
            list.state.defaulting.map(\.what),
            ["takes 1, 3 · The race; The flake that comes and goes", "takes 2 · Amber", "takes 1 · Now"]
        )
        await list.readLabels()
        XCTAssertEqual(followed.beadAsked.count, 3, "an ask whose labels are read is not read again")
        XCTAssertEqual(list.state.open.map(\.ask), [15, 3], "reading labels counts nothing")

        // A row opens its card, as a card of the list does, and so does a line
        // of the history.
        list.open(list.state.defaulted[1])
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "laptop", bead: "yd-find", ask: 6)])
        list.open(list.state.defaulting[0])
        XCTAssertEqual(nav.decidePath.last, DecisionRoute(yard: "laptop", bead: "yd-find", ask: 13))
        list.open(list.state.decided[5])
        XCTAssertEqual(nav.decidePath.last, DecisionRoute(yard: "laptop", bead: "yd-greet", ask: 2))
    }

    // The list stands the asks that wait as the desktop's Decide column does:
    // the beads newest first by their newest ask, and each bead's own asks in
    // the order they were asked, so that a bead still opens on its first card.
    // The yard serves them oldest first, the board keeps that order for what
    // counts and tells of them, and an ask that names a default is no wait, so
    // it takes no part in the order.
    func testTheListStandsTheBeadsNewestFirstAndEachBeadsAsksInTheOrderTheyWereAsked() async {
        func ask(_ bead: String, _ number: Int64) -> OpenAsk {
            OpenAsk(bead: bead, beadTitle: bead, ask: number, question: "Question \(number)?", asker: "yardmaster", since: "2026-10-08T09:30:00Z")
        }
        // As served: a1, b4, a2, c7, b5, and the last of all is no wait.
        let open = [
            ask("yd-a", 1), ask("yd-b", 4), ask("yd-a", 2), ask("yd-c", 7), ask("yd-b", 5),
            OpenAsk(
                bead: "yd-q", beadTitle: "yd-q", ask: 9, question: "Quiet?", asker: "yardmaster",
                since: "2026-10-08T09:30:00Z", default: [1], defaultAt: "2026-10-09T09:15:00Z"
            ),
        ]
        var board = Board(me: "jo", head: 151)
        board.open = open
        XCTAssertEqual(board.waitingAsks.map(\.ask), [1, 4, 2, 7, 5], "the board keeps the order the yard serves")
        XCTAssertEqual(decideOrder(board.waitingAsks).map(\.ask), [4, 5, 7, 1, 2])
        XCTAssertEqual(decideOrder([]), [])

        let (_, _, _, list) = defaultYard(open: open)
        let state = list.state
        XCTAssertEqual(state.open.map { "\($0.bead) \($0.ask)" }, ["yd-b 4", "yd-b 5", "yd-c 7", "yd-a 1", "yd-a 2"])
        XCTAssertEqual(state.defaulting.map(\.ask), [9], "the ask with a default stands in its own group")
    }

    // An older yard sends none of the fields: its list is the cards and the
    // decided as it was, with no group, and no bead is read for labels.
    func testAnOlderYardsListHasNoQuietGroupAndReadsNoBead() async {
        let (followed, _, _, list) = defaultYard(
            open: [OpenAsk(bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster", since: "2026-10-08T09:30:00Z")],
            decided: [DecidedAsk(bead: "yd-greet", ask: 5, question: "Greet?", state: "answered", option: 1, optionLabel: "Warm")]
        )
        let state = list.state
        XCTAssertEqual(state.open.map(\.ask), [3])
        XCTAssertEqual(state.defaulting, [])
        XCTAssertEqual(state.defaulted, [])
        XCTAssertEqual(state.decided.map(\.what), ["answered: Warm"])
        XCTAssertEqual(list.unlabelled, [])
        await list.readLabels()
        XCTAssertEqual(followed.beadAsked, [])
    }

    // An ask that takes several picks (`several`): every recommended option
    // starts ticked and marked recommended, the why stands once under the
    // first, You decide clears the others and another clears You decide,
    // nothing ticked sends nothing, 2+ picks go as `picks` without `option`,
    // one pick goes as `option` without `picks`, and a decided row names every
    // pick with its label.
    func testASeveralAskTicksItsRecommendedBoxesAndAnswersWithPicks() async {
        let card = await opened("yd-several", 51)
        let state = card.state
        XCTAssertTrue(state.several)
        XCTAssertEqual(state.chosen, 0)
        XCTAssertEqual(state.ticked, [1, 3])
        XCTAssertEqual(state.options.map(\.recommended), [true, false, true, false, false])
        XCTAssertEqual(
            state.options.map(\.why), ["both affect the release", "", "", "", ""],
            "the why stands once, under the first recommended option"
        )

        // Pick straight away answers with picks [1, 3] and no option.
        await card.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 1)
        XCTAssertEqual(calls("AnswerAsk")[0]["picks"] as? [Int], [1, 3])
        XCTAssertNil(calls("AnswerAsk")[0]["option"], "option is left out beside picks")
        card.leave()

        // Toggling: You decide (5) clears the others; ticking another (2) clears
        // You decide; unticking all leaves nothing ticked and Pick sends nothing,
        // even after a re-read of the bead; one tick sends `option` and no `picks`.
        let again = await opened("yd-several", 51)
        again.choose(5)
        XCTAssertEqual(again.state.ticked, [5], "You decide clears the others")
        again.choose(2)
        XCTAssertEqual(again.state.ticked, [2], "another option clears You decide")
        again.choose(2)
        XCTAssertEqual(again.state.ticked, [], "unticking the last leaves nothing ticked")
        await again.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 1, "nothing ticked sends nothing")
        await noted(152, "yd-several", open: [Self.links])
        XCTAssertEqual(again.state.ticked, [], "a re-read keeps the person's empty set")
        again.choose(2)
        await again.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 2)
        XCTAssertEqual(calls("AnswerAsk")[1]["option"] as? Int, 2)
        XCTAssertNil(calls("AnswerAsk")[1]["picks"], "one tick sends option alone")
        again.leave()

        // A weighty several ask passes the gate and sends weighed with picks.
        let weightyJSON = #"{"result": {"id": "yd-several-w", "title": "Weighty several", "body": "", "stage": "new", "labels": [], "notes": [], "asks": [{"ask": 52, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": "Which?", "context": [], "options": [{"label": "First"}, {"label": "Second"}, {"label": "You decide"}], "several": true, "recommend": 1, "recommended": [1, 2], "state": "open", "weight": [{"class": "trust", "line": "changes trust"}]}]}}"#
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", .json(200, weightyJSON))
        unlock.promptResults = [false, true]
        let gated = await opened("yd-several-w", 52)
        await gated.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 2, "cancelled unlock sends nothing")
        XCTAssertEqual(unlock.reasons.last, "pick First, Second in laptop")
        await gated.pick()
        XCTAssertEqual(calls("AnswerAsk").count, 3)
        XCTAssertEqual(calls("AnswerAsk")[2]["picks"] as? [Int], [1, 2])
        XCTAssertNil(calls("AnswerAsk")[2]["option"])
        XCTAssertEqual(calls("AnswerAsk")[2]["weighed"] as? Bool, true)
        gated.leave()

        // A decided row names every pick with its label; a one-pick row stays
        // as it was.
        let both = DecidedAsk(
            bead: "yd-several", ask: 51, question: "Which findings should we fix before the release?",
            state: "answered", option: 1, optionLabel: "The race in the queue",
            picks: [1, 3], pickLabels: ["The race in the queue", "The stale cache"]
        )
        let one = DecidedAsk(
            bead: "yd-links", ask: 3, question: "Move them?",
            state: "answered", option: 1, optionLabel: "Move them now"
        )
        let listYard = defaultYard(decided: [both, one])
        XCTAssertEqual(
            listYard.list.state.decided.map(\.what),
            ["answered: 1, 3 · The race in the queue; The stale cache", "answered: Move them now"]
        )
    }

    // An ask's files: kinds (picture, text, link), 64 KiB text cut on a UTF-8
    // boundary with control/direction stripping while keeping newlines and tabs,
    // invalid UTF-8 falling back to a file row, lowercase-hex hash gating that
    // fetches nothing for bad hashes, layout selection (tiles, texts, rows),
    // saving a file row / cut text, and opening an option picture without
    // changing the choice (single or several).
    func testAnAsksFilesClassifyTruncateGuardHashesAndOpenPicturesWithoutChoosing() async throws {
        let lowerHash = String(repeating: "a", count: 64)
        let upperHash = String(repeating: "A", count: 64)

        // Classification by MIME type and lowercase-hex hash.
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "image/png")), .picture)
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "image/jpeg")), .picture)
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "text/plain; charset=utf-8")), .text)
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "application/pdf")), .link)
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "text/html; charset=utf-8")), .link)
        // An MP4 is a film, by its type and never its name, and no other video.
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "video/mp4")), .film)
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "video/quicktime", name: "scene.mp4")), .link)
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "audio/mp4")), .link)
        XCTAssertEqual(askFileKind(BlobRef(hash: upperHash, kind: "video/mp4")), .link)
        XCTAssertEqual(askFileKind(BlobRef(hash: "..", kind: "video/mp4")), .link)
        XCTAssertEqual(askFileKind(BlobRef(hash: lowerHash, kind: "text/plain; charset=latin1")), .link)
        XCTAssertEqual(askFileKind(BlobRef(hash: upperHash, kind: "image/png")), .link, "uppercase hex is no ask blob hash")
        XCTAssertEqual(askFileKind(BlobRef(hash: "abc", kind: "text/plain; charset=utf-8")), .link)

        // Text decoding: keeps newlines and tabs, strips control chars and direction marks.
        let clean = readAskText(Data("line 1\n\tline 2\u{0000}\u{0007}\u{202E}\u{2066}\r!".utf8))
        XCTAssertTrue(clean.valid)
        XCTAssertFalse(clean.cut)
        XCTAssertEqual(clean.words, "line 1\n\tline 2!")

        // Text over 64 KiB is cut at 64 KiB, and a multi-byte character straddling
        // the boundary is dropped cleanly without corrupting UTF-8.
        let overASCII = readAskText(Data(repeating: 0x78, count: askTextMax + 1))
        XCTAssertTrue(overASCII.valid)
        XCTAssertTrue(overASCII.cut)
        XCTAssertEqual(overASCII.words.utf8.count, askTextMax)

        var straddle = Data(repeating: 0x61, count: askTextMax - 1)
        straddle.append(contentsOf: [0xE2, 0x82, 0xAC]) // '€' (3 bytes across 65535..65537)
        let cutMulti = readAskText(straddle)
        XCTAssertTrue(cutMulti.valid)
        XCTAssertTrue(cutMulti.cut)
        XCTAssertEqual(cutMulti.words.utf8.count, askTextMax - 1)

        // Invalid UTF-8 becomes invalid so the model falls back to a file row.
        let invalidUTF8 = readAskText(Data([0xC3, 0x28]))
        XCTAssertFalse(invalidUTF8.valid)

        // Layout selection: tiles when every writer option has a picture (with
        // or without You decide), texts when any has a text, rows otherwise.
        let picItem = AskFile(ref: BlobRef(hash: lowerHash, kind: "image/png"), kind: .picture, openable: true)
        let txtItem = AskFile(ref: BlobRef(hash: lowerHash, kind: "text/plain; charset=utf-8"), kind: .text, openable: true)
        let pdfItem = AskFile(ref: BlobRef(hash: lowerHash, kind: "application/pdf"), kind: .link, openable: true)
        let filmItem = AskFile(ref: BlobRef(hash: lowerHash, kind: "video/mp4"), kind: .film, openable: true)
        XCTAssertEqual(askOptionsLayout([
            Choice(number: 1, label: "A", consequence: "", file: picItem),
            Choice(number: 2, label: "B", consequence: "", file: filmItem),
        ]), .rows, "a film is laid out as a link is")
        XCTAssertEqual(askOptionsLayout([
            Choice(number: 1, label: "A", consequence: "", file: picItem),
            Choice(number: 2, label: "B", consequence: "", file: picItem),
            Choice(number: 3, label: youDecide, consequence: ""),
        ]), .tiles)
        XCTAssertEqual(askOptionsLayout([
            Choice(number: 1, label: "A", consequence: "", file: picItem),
            Choice(number: 2, label: "B", consequence: "", file: picItem),
        ]), .tiles)
        XCTAssertEqual(askOptionsLayout([
            Choice(number: 1, label: "A", consequence: "", file: picItem),
            Choice(number: 2, label: "B", consequence: "", file: txtItem),
            Choice(number: 3, label: youDecide, consequence: ""),
        ]), .texts)
        XCTAssertEqual(askOptionsLayout([
            Choice(number: 1, label: "A", consequence: "", file: picItem),
            Choice(number: 2, label: "B", consequence: "", file: pdfItem),
            Choice(number: 3, label: youDecide, consequence: ""),
        ]), .rows)
        XCTAssertEqual(askOptionsLayout([
            Choice(number: 1, label: "A", consequence: ""),
            Choice(number: 2, label: "B", consequence: ""),
        ]), .rows)

        // Live model: bad hash fetches nothing, valid picture opens full screen
        // without changing choice, PDF stays a savable link and isn't fetched
        // until saved, invalid UTF-8 text falls back to a file row.
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01])
        let pngHash = sha256Hex(png)
        let pdf = Data("%PDF-1.4\n".utf8)
        let pdfHash = sha256Hex(pdf)
        let badTextBytes = Data([0xC3, 0x28])
        let badTextHash = sha256Hex(badTextBytes)
        fake.setBlob(yardName: "laptop", hash: pngHash, bytes: png)
        fake.setBlob(yardName: "laptop", hash: pdfHash, bytes: pdf)
        fake.setBlob(yardName: "laptop", hash: badTextHash, bytes: badTextBytes)

        let savesDir = FileManager.default.temporaryDirectory.appendingPathComponent("ask-saves-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: savesDir) }

        let beadJSON = #"""
        {"result": {"id": "yd-pic", "title": "Pick a look", "body": "", "stage": "new", "labels": [], "notes": [],
          "asks": [{"ask": 61, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": "Which?",
            "files": [
              {"hash": "\#(upperHash)", "type": "image/png", "bytes": 10, "name": "bad.png"},
              {"hash": "\#(pdfHash)", "type": "application/pdf", "bytes": \#(pdf.count), "name": "brief.pdf"},
              {"hash": "\#(badTextHash)", "type": "text/plain; charset=utf-8", "bytes": 2, "name": "broken.txt"}
            ],
            "options": [
              {"label": "One", "file": {"hash": "\#(pngHash)", "type": "image/png", "bytes": \#(png.count), "name": "one.png"}},
              {"label": "You decide"}
            ]}]}}
        """#
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", .json(200, beadJSON))
        let fixed = fixedNow
        let card = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: unlock,
            notePictures: NotePictures(pictures: Pictures(directory: picturesDir)),
            saves: savesDir, now: { fixed }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        _ = await opened("yd-pic", 61, as: card)
        let loaded = await waitFor("the option picture and fallback text", state: { card.state }) {
            $0.options.first?.file?.picture?.bytes != nil && $0.contextFiles.last?.kind == .link
        }
        XCTAssertEqual(loaded.optionsLayout, .tiles)
        XCTAssertEqual(loaded.contextFiles[0].kind, .link)
        XCTAssertFalse(loaded.contextFiles[0].openable, "bad hash row opens nothing")
        XCTAssertEqual(loaded.contextFiles[1].kind, .link)
        XCTAssertTrue(loaded.contextFiles[1].openable)
        XCTAssertEqual(loaded.contextFiles[2].kind, .link, "invalid UTF-8 text falls back to a file row")
        XCTAssertTrue(loaded.contextFiles[2].openable)
        // Bad hash fetched nothing (neither uppercase nor lowercase), PDF was not eagerly fetched.
        XCTAssertEqual(fake.allRequests.filter { $0.path == "/user/blobs/\(upperHash)" }.count, 0)
        XCTAssertEqual(fake.allRequests.filter { $0.path == "/user/blobs/\(lowerHash)" }.count, 0)
        XCTAssertEqual(fake.allRequests.filter { $0.path == "/user/blobs/\(pdfHash)" }.count, 0)
        // Saving a bad hash does nothing and fetches nothing.
        let badSaved = await card.saveAskFile(upperHash)
        XCTAssertNil(badSaved)
        XCTAssertEqual(fake.allRequests.filter { $0.path == "/user/blobs/\(upperHash)" }.count, 0)
        // Saving the PDF fetches it and writes it under savesDir.
        let savedResult = await card.saveAskFile(pdfHash)
        let savedURL = try XCTUnwrap(savedResult)
        XCTAssertEqual(try Data(contentsOf: savedURL), pdf)
        card.discardSavedAskFile(hash: pdfHash)
        XCTAssertFalse(FileManager.default.fileExists(atPath: savedURL.path))

        // Tapping an option's picture opens it full screen and leaves the choice unchanged.
        XCTAssertEqual(card.state.chosen, 0)
        card.openPicture(pngHash)
        XCTAssertEqual(card.state.fullPicture?.hash, pngHash)
        XCTAssertEqual(card.state.chosen, 0)
        card.closePicture()
        XCTAssertNil(card.state.fullPicture)
        card.choose(1)
        card.openPicture(pngHash)
        XCTAssertEqual(card.state.fullPicture?.hash, pngHash)
        XCTAssertEqual(card.state.chosen, 1)
        card.leave()

        // Text option over 64 KiB is cut with `cut == true` and saves whole;
        // on a several ask opening a picture leaves `ticked` unchanged.
        let bigText = Data(repeating: 0x41, count: askTextMax + 50)
        let bigHash = sha256Hex(bigText)
        fake.setBlob(yardName: "laptop", hash: bigHash, bytes: bigText)
        let textBeadJSON = #"""
        {"result": {"id": "yd-txt", "title": "Pick a copy", "body": "", "stage": "new", "labels": [], "notes": [],
          "asks": [{"ask": 62, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": "Which copy?",
            "several": true, "recommend": 1, "recommended": [1],
            "options": [
              {"label": "Long draft", "file": {"hash": "\#(bigHash)", "type": "text/plain; charset=utf-8", "bytes": \#(bigText.count), "name": "long.txt"}},
              {"label": "Diagram", "file": {"hash": "\#(pngHash)", "type": "image/png", "bytes": \#(png.count), "name": "diag.png"}},
              {"label": "You decide"}
            ]}]}}
        """#
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", .json(200, textBeadJSON))
        _ = await opened("yd-txt", 62, as: card)
        let textState = await waitFor("the cut text option", state: { card.state }) {
            $0.options.first?.file?.cut == true && $0.options[1].file?.picture?.bytes != nil
        }
        XCTAssertEqual(textState.optionsLayout, .texts)
        XCTAssertEqual(textState.options[0].file?.kind, .text)
        XCTAssertEqual(textState.options[0].file?.text.utf8.count, askTextMax)
        XCTAssertEqual(textState.ticked, [1])
        card.openPicture(pngHash)
        XCTAssertEqual(card.state.fullPicture?.hash, pngHash)
        XCTAssertEqual(card.state.ticked, [1], "opening an option's picture leaves several ticks unchanged")
        let wholeResult = await card.saveAskFile(bigHash)
        let wholeURL = try XCTUnwrap(wholeResult)
        XCTAssertEqual(try Data(contentsOf: wholeURL), bigText)
        card.discardSavedAskFile(hash: bigHash)
        card.leave()
    }

    // The films and then the pictures of an ask stand over its question, each
    // in the ask's order, and its texts and other files under the context, as
    // `DecisionScreen` draws the two lists (`renderAskFileScreens` measures the
    // drawn card). The viewer opened at a picture of the question swipes through
    // all of them, a file that stands twice once; an option's opens alone.
    // Nothing of a film is fetched.
    func testAFilmAndPicturesStandOverTheQuestionAndTheRestUnderTheContext() async throws {
        func hash(_ letter: Character) -> String { String(repeating: letter, count: 64) }
        let own: [(hash: String, type: String)] = [
            (hash("1"), "text/plain; charset=utf-8"), (hash("a"), "image/png"), (hash("f"), "video/mp4"),
            (hash("2"), "application/pdf"), (hash("b"), "image/jpeg"), (hash("e"), "video/mp4"),
            (hash("a"), "image/png"), (hash("C"), "image/png"),
        ]
        let files = own.map { #"{"hash": "\#($0.hash)", "type": "\#($0.type)", "bytes": 9, "name": "x"}"# }.joined(separator: ",")
        fake.nextFor(yard: "laptop", path: "/user/call/Bead", .json(200, #"""
        {"result": {"id": "yd-film", "title": "A film", "stage": "decide", "asks": [
          {"ask": 63, "to": "jo", "question": "Show it?", "context": ["Twelve seconds."], "files": [\#(files)],
           "options": [{"label": "One", "file": {"hash": "\#(hash("a"))", "type": "image/png", "bytes": 9, "name": "a"}}]}]}}
        """#))
        let card = DecisionModel(
            mailroom: mailroom, records: records, nav: nav, conversation: conversation, unlock: unlock,
            notePictures: NotePictures(pictures: Pictures(directory: picturesDir))
        )
        let state = await opened("yd-film", 63, as: card).state
        XCTAssertEqual(state.filesOverQuestion.map(\.ref.hash), ["f", "e", "a", "b", "a"].map(hash))
        XCTAssertEqual(state.filesOverQuestion.map(\.kind), [.film, .film, .picture, .picture, .picture])
        // An image whose hash names no blob is a file row like any other.
        XCTAssertEqual(state.filesUnderContext.map(\.ref.hash), ["1", "2", "C"].map(hash))

        card.openPicture(hash("b"), fromContext: true)
        let opened = try XCTUnwrap(card.state.fullPicture)
        XCTAssertEqual(card.state.pictures(openedAt: opened).map(\.id), ["a", "b"].map(hash))
        // The option reuses a context picture's content hash, but its tap
        // still opens just that option's picture.
        card.openPicture(hash("a"))
        let options = try XCTUnwrap(card.state.fullPicture)
        XCTAssertEqual(card.state.pictures(openedAt: options).map(\.id), [hash("a")])
        card.openPicture(hash("f"))
        XCTAssertEqual(card.state.fullPicture?.hash, hash("a"), "a film is no picture to open")
        XCTAssertFalse(fake.allRequests.contains { $0.path.hasSuffix(hash("f")) || $0.path.hasSuffix(hash("e")) })
        card.leave()
    }

    /// `depot_push`, `shows_code`, `by` and `return_at` decode from wire JSON,
    /// on the queue's row and on a bead's ask.
    func testAskWireFieldsDecodeCleanly() throws {
        let decoder = JSONDecoder()
        let openJSON = #"""
        {"bead": "yd-push", "ask": 10, "question": "Enable push?", "asker": "yardmaster",
         "depot_push": {"depot": "footplate", "off": false, "does": ["enables push"], "back": "yardr depot push off", "back_by": "operator"},
         "shows_code": true}
        """#
        let decodedOpen = try decoder.decode(OpenAsk.self, from: Data(openJSON.utf8))
        XCTAssertEqual(decodedOpen.depotPush?.depot, "footplate")
        XCTAssertEqual(decodedOpen.depotPush?.backBy, "operator")
        XCTAssertTrue(decodedOpen.showsCode)

        let beadAskJSON = #"""
        {"ask": 11, "question": "Rework?", "state": "taken back", "by": "yardmaster", "return_at": "2026-10-08T13:00:00Z",
         "depot_push": {"depot": "footplate"}, "shows_code": true}
        """#
        let decodedBeadAsk = try decoder.decode(BeadAsk.self, from: Data(beadAskJSON.utf8))
        XCTAssertEqual(decodedBeadAsk.by, "yardmaster")
        XCTAssertEqual(decodedBeadAsk.returnAt, "2026-10-08T13:00:00Z")
        XCTAssertEqual(decodedBeadAsk.depotPush?.depot, "footplate")
        XCTAssertTrue(decodedBeadAsk.showsCode)
        XCTAssertEqual(became(decodedBeadAsk, now: fixedNow, zone: TimeZone(secondsFromGMT: 0)!), "taken back by yardmaster")

        // An option says when its pick needs words; a yard from before the
        // field says nothing of it, which is false.
        let optionsJSON = #"[{"label": "Send back", "note_required": true}, {"label": "Try again"}]"#
        let options = try decoder.decode([AskOption].self, from: Data(optionsJSON.utf8))
        XCTAssertEqual(options.map(\.noteRequired), [true, false])
    }

    private func loaded(coordinator: String = "yardmaster") -> Loaded {
        Loaded(
            me: Me(user: "jo", saidBy: "pixel", yard: "laptop", yardmaster: coordinator),
            head: 151,
            settings: Settings(),
            user: User(name: "jo"),
            crew: [],
            users: [],
            inbox: Inbox(),
            notifications: Notifications(),
            asks: OpenQueue()
        )
    }

    private static func asks(open: [String], decided: [String]) -> String {
        #"{"result": {"open": [\#(open.joined(separator: ","))], "decided": [\#(decided.joined(separator: ","))]}}"#
    }

    /// What `UserOpenAsks` answers: the open asks and no `decided` key.
    private static func openAsks(open: [String]) -> String {
        #"{"result": {"open": [\#(open.joined(separator: ","))]}}"#
    }

    /// A code card as the yard writes it (a page link's): an open ask with
    /// `shows_code`, whose one option is `Done`, and its row in the queue.
    private static func codeBead(state: String = "open", question: String = "Copy the link to page p-3") -> String {
        #"{"result": {"id": "yd-code", "title": "Copy the link", "stage": "decide", "asks": [{"ask": 41, "to": "jo", "asker": "yard", "since": "2026-10-08T09:30:00Z", "question": "\#(question)", "context": ["Anyone who has it can read the page until 15 Oct 2026."], "options": [{"label": "Done", "consequence": "the yard forgets the address"}], "state": "\#(state)", "shows_code": true}]}}"#
    }

    private static let codeRow = #"{"bead": "yd-code", "bead_title": "Copy the link", "ask": 41, "question": "Copy the link to page p-3", "asker": "yard", "since": "2026-10-08T09:30:00Z", "shows_code": true}"#

    private static let map = #"{"bead": "yd-map", "bead_title": "Who wrote in", "ask": 7, "question": "Who is U024BE7LH on slack?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "identity": {"source": "slack", "sender": "U024BE7LH"}, "weight": [{"class": "as-user", "line": "writes who a sender is"}]}"#
    private static let tidy = #"{"bead": "yd-tidy", "bead_title": "Tidy the sidings", "ask": 9, "question": "Remove the merged worktrees now?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "run": {"command": "yardr depot tidy --merged"}}"#
    private static let links = #"{"bead": "yd-links", "bead_title": "Move the links", "ask": 3, "question": "Move this yard's links to the declared source now?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z"}"#
    private static let login = #"{"bead": "yd-login", "bead_title": "Claude Code sign-in", "ask": 34, "question": "Paste what Claude Code's sign-in page gave you", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "secret": {"source": "", "env": ["INPUT"], "login": "claude-ab12", "line": "a secret: INPUT, for the waiting login claude-ab12"}, "weight": [{"class": "credential", "line": "INPUT, for the waiting login claude-ab12"}]}"#
    private static let token = #"{"bead": "yd-token", "bead_title": "The callback token", "ask": 18, "question": "What is the callback token?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "secret": {"source": "crm", "env": ["CRM_UPDATE_TOKEN"], "line": "the token the yard calls back with"}, "weight": [{"class": "credential", "line": "gives a credential or an address to the yard"}]}"#
    private static let linksAside = #"{"bead": "yd-links", "bead_title": "Move the links", "ask": 3, "question": "Move this yard's links to the declared source now?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "state": "put aside", "return_at": "2026-10-08T12:00:00Z"}"#
    private static let mapAnswered = #"{"bead": "yd-map", "bead_title": "Who wrote in", "ask": 7, "question": "Who is U024BE7LH on slack?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "state": "answered", "option": 1, "option_label": "jo"}"#
    private static let mapDeclined = #"{"bead": "yd-map", "bead_title": "Who wrote in", "ask": 7, "question": "Who is U024BE7LH on slack?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "state": "declined", "words": "ask me on Monday", "identity": {"source": "slack", "sender": "U024BE7LH"}, "weight": [{"class": "as-user", "line": "writes who a sender is"}]}"#
    private static let tokenDeclined = #"{"bead": "yd-token", "bead_title": "The callback token", "ask": 18, "question": "What is the callback token?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "state": "declined", "secret": {"source": "crm", "env": ["CRM_UPDATE_TOKEN"], "line": "the token the yard calls back with"}, "weight": [{"class": "credential", "line": "gives a credential or an address to the yard"}]}"#
    private static let tidyApproved = #"{"bead": "yd-tidy", "bead_title": "Tidy the sidings", "ask": 9, "question": "Remove the merged worktrees now?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "state": "answered"}"#
    private static let greetDeclined = #"{"bead": "yd-greet", "bead_title": "The greeting", "ask": 5, "question": "What should the tone of the greeting be?", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "state": "declined", "words": "the greeting can wait"}"#

    /// A source add as a yard writes it (docs/api.md, `asks[].run`), with
    /// `files` as its `run.files` (left out where nil), and with what older
    /// yards still send beside them: the sentences, the back command and a
    /// source's carried declarations. None of those is the phone's to read.
    private static func sourceCard(files: [RunFile]?, question: String = "Add the source ledger?") -> String {
        var run: [String: Any] = [
            "argv": ["source", "add", "ledger.yaml"],
            "command": "yardr source add ledger.yaml",
            "description": "Add a source to the yard",
            "does": ["adds the source ledger."],
            "back": "yardr source rm ledger",
            "back_by": "the operator",
            "carried": [["name": "ledger", "text": "name: ledger\n", "files": [[String: Any]]()] as [String: Any]],
        ]
        if let files { run["files"] = files.map { ["name": $0.name, "text": $0.text] } }
        let ask: [String: Any] = [
            "ask": 21, "to": "jo", "asker": "yardmaster", "since": "2026-10-08T09:30:00Z", "question": question,
            "context": [String](), "options": [Any](), "state": "open", "run": run,
        ]
        let bead: [String: Any] = [
            "id": "yd-source", "title": "Add the ledger source", "body": "", "stage": "new",
            "labels": [String](), "notes": [Any](), "asks": [ask],
        ]
        let data = try! JSONSerialization.data(withJSONObject: ["result": bead], options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    /// The queue's row (`UserOpenAsks`) of the ask a canned bead carries,
    /// made from it so the two cannot drift: the ask's own fields, its
    /// `follows` and `weight` among them, under the bead's id and title; the
    /// weight the test gives in place of the bead's, where it gives one.
    private static func row(of bead: String, weight: [[String: Any]]? = nil, follows: [[String: Any]]? = nil) -> String {
        let whole = try! JSONSerialization.jsonObject(with: Data(Canned.beads[bead]!.utf8)) as! [String: Any]
        let card = whole["result"] as! [String: Any]
        let ask = (card["asks"] as! [[String: Any]])[0]
        var row: [String: Any] = ["bead": bead, "bead_title": card["title"] as! String]
        for key in ["ask", "question", "asker", "since", "run", "follows", "weight"] {
            row[key] = ask[key]
        }
        if let weight { row["weight"] = weight }
        if let follows { row["follows"] = follows }
        return String(decoding: try! JSONSerialization.data(withJSONObject: row, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
    }

    /// What approving `yd-chain` answers (docs/api.md's `ApproveAsk`): the
    /// card's own command, and what its follow-ons did, as the yard words it:
    /// `ran` of them each as the answer is, the asks that wait, and why the
    /// first was refused. Each is left out where empty, as the yard leaves it.
    private static func approved(ran: Int, wait: [Int64], refused: String) -> String {
        let one: [String: Any] = [
            "bead": "yd-chain", "ask": 32, "asker": "yardmaster", "argv": ["group", "set", "pr-reviewers", "model=opus"],
            "does": [String](), "result": "group pr-reviewers: model opus",
        ]
        var follows: [String: Any] = [:]
        if ran > 0 { follows["ran"] = Array(repeating: one, count: ran) }
        if !wait.isEmpty { follows["wait"] = wait }
        if !refused.isEmpty { follows["refused"] = refused }
        let result: [String: Any] = [
            "bead": "yd-chain", "ask": 31, "asker": "yardmaster", "argv": ["line", "apply", "yardr-packs"], "does": [String](),
            "result": "line yardr-packs applied", "command": "yardr line apply yardr-packs", "follows": follows,
        ]
        return String(decoding: try! JSONSerialization.data(withJSONObject: ["result": result], options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
    }

    /// What a source credential's value reaches, in the yard's words (the
    /// crm lines of docs/api.md at yardr a9100140c).
    private static let crmReach = [
        "lands in: the source's env_file, or sources/crm.env in the yard's home when it has none",
        "read by: declared calls (yardr call crm ...) and the source's check, from the file at each call",
        "not reached: thread commands (yardr reply, thread open, thread state), which read the speaker's own file; a crew member's is given with --for-crew",
        "mint: where the source mints, these names are its inputs; a static token beside them is left as it is, and not used while they are set",
    ]
}

/// The unlock the tests drive: the gate they set, and the prompt
/// answering as they queued, with its reasons recorded.
final class FakeUnlock: UnlockPrompt, @unchecked Sendable {
    var gateValue: UnlockGate = .prompt
    var promptResults: [Bool] = []
    var reasons: [String] = []
    var holdNextPrompt = false
    private let heldPrompt = HeldPrompt()
    /// How many times the phone was asked for its gate.
    var gateReads = 0

    func gate() -> UnlockGate {
        gateReads += 1
        return gateValue
    }

    func prompt(reason: String) async -> Bool {
        reasons.append(reason)
        if holdNextPrompt {
            holdNextPrompt = false
            return await heldPrompt.wait()
        }
        return promptResults.isEmpty ? true : promptResults.removeFirst()
    }

    func waitForPrompt() async {
        await heldPrompt.waitUntilStarted()
    }

    func resumePrompt(_ passed: Bool) async {
        await heldPrompt.resume(passed)
    }
}

private actor HeldPrompt {
    private var started = false
    private var startedWaiter: CheckedContinuation<Void, Never>?
    private var answer: CheckedContinuation<Bool, Never>?

    func wait() async -> Bool {
        started = true
        startedWaiter?.resume()
        startedWaiter = nil
        return await withCheckedContinuation { answer = $0 }
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { startedWaiter = $0 }
    }

    func resume(_ passed: Bool) {
        answer?.resume(returning: passed)
        answer = nil
    }
}
