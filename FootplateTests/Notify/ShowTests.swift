@testable import Footplate
import UserNotifications
import XCTest

// How a telling is shown (design 3.5): the request's two lines, its
// thread per yard and row, whether one that comes while the app is open
// shows as a banner, and the tap that opens the app on that yard and
// there. The banner itself, and the tap on a device, are checked by
// hand.
@MainActor
final class ShowTests: XCTestCase {
    func testARequestCarriesTheTwoLinesThreadAndTap() {
        let telling = Telling(
            title: "yardmaster", body: "The shed is painted.",
            yard: "laptop", target: .conversation(with: "yardmaster")
        )
        let request = notificationRequest(telling)
        XCTAssertEqual("yardmaster", request.content.title)
        XCTAssertEqual("The shed is painted.", request.content.body)
        XCTAssertEqual("mail/laptop/yardmaster", request.content.threadIdentifier)
        XCTAssertEqual(UNNotificationSound.default, request.content.sound)
        XCTAssertNil(request.trigger, "told now")
        let tap = targetOf(request.content.userInfo)
        XCTAssertEqual("laptop", tap?.0)
        XCTAssertEqual(.conversation(with: "yardmaster"), tap?.1)
    }

    func testADecisionThreadsPerYardAndCard() {
        let telling = Telling(
            title: "A decision from yardmaster", body: "Shall I land it?",
            yard: "", target: .decision(bead: "footplate-1", ask: 2)
        )
        let request = notificationRequest(telling)
        XCTAssertEqual("decision//footplate-1/2", request.content.threadIdentifier)
        let tap = targetOf(request.content.userInfo)
        XCTAssertEqual("", tap?.0)
        XCTAssertEqual(.decision(bead: "footplate-1", ask: 2), tap?.1)
    }

    func testTheDelegateAnswersTheSystemsCalls() async throws {
        // The app's own delegate, which asks the app's own notifier
        // what is on the screen. No session is kept, so the launch
        // follows nothing and asks nothing.
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        let previousDelegate = UNUserNotificationCenter.current().delegate
        let services = AppServices(edge: try fake.edge(), records: records, secret: MemoryShelf(), checkpoints: MemoryCheckpointStore())
        addTeardownBlock { @MainActor in
            UNUserNotificationCenter.current().delegate = previousDelegate
        }
        let delegate = try XCTUnwrap(UNUserNotificationCenter.current().delegate as? NotifyDelegate)
        // The names the system calls: a near-miss compiles but is
        // never called, and neither the banner nor the tap happens.
        XCTAssertTrue(delegate.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:))))
        XCTAssertTrue(delegate.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:))))

        // `willPresent` completes once, with what the screen at that
        // moment makes of what the notification carries.
        let letter = userInfoOf(Telling(title: "yardmaster", body: "b", yard: "laptop", target: .conversation(with: "yardmaster")))
        services.notifier.show(.conversation(yard: "laptop", with: "yardmaster"))
        let onIt = await presented(delegate, letter)
        XCTAssertEqual([[]], onIt)
        services.notifier.show(.elsewhere)
        let away = await presented(delegate, letter)
        XCTAssertEqual([[.banner, .list, .sound]], away)
        withExtendedLifetime(services) {}
    }

    /// Every completion the delegate answers `willPresent` with.
    private func presented(_ delegate: NotifyDelegate, _ userInfo: [AnyHashable: Any]) async -> [UNNotificationPresentationOptions] {
        let done = expectation(description: "willPresent completes")
        var completed: [UNNotificationPresentationOptions] = []
        delegate.present(userInfo) { options in
            completed.append(options)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 10)
        return completed
    }

    func testWhatIsOnTheScreenShowsNoBannerAndNorDoesABareWake() {
        let all: UNNotificationPresentationOptions = [.banner, .list, .sound]
        // As the app's own notification carries it, and as the
        // extension leaves a push it filled: the wake id beside.
        func own(_ yard: String, _ target: Target) -> [AnyHashable: Any] {
            notificationRequest(Telling(title: "t", body: "b", yard: yard, target: target)).content.userInfo
        }
        func filled(_ yard: String, _ target: Target) -> [AnyHashable: Any] {
            var info = own(yard, target)
            info["id"] = "w-1"
            return info
        }
        // A wake as the relay sends it, left as it is where the
        // extension cannot fill it: "A letter", "A decision waits".
        func bare(_ kind: Kind) -> [AnyHashable: Any] {
            ["aps": ["alert": genericLine(kind)], "id": "w-1", "kind": kind.wakeWord, "count": 1]
        }
        let letter = Target.conversation(with: "yardmaster")
        let ask = Target.decision(bead: "footplate-1", ask: 2)
        let open = ScreenShown.conversation(yard: "laptop", with: "yardmaster")
        let rows: [(String, [AnyHashable: Any], ScreenShown, UNNotificationPresentationOptions)] = [
            ("the open conversation's letter", filled("laptop", letter), open, []),
            ("the app's own notification of it", own("laptop", letter), open, []),
            ("another conversation's", filled("laptop", .conversation(with: "signalman")), open, all),
            ("the same name in another yard", filled("", letter), open, all),
            ("a letter over the decisions list", own("laptop", letter), .decisions(yard: "laptop"), all),
            ("a decision over its list", filled("laptop", ask), .decisions(yard: "laptop"), []),
            ("a decision over its card", own("laptop", ask), .decision(yard: "laptop", bead: "footplate-1", ask: 2), []),
            ("a decision over another card", filled("laptop", ask), .decision(yard: "laptop", bead: "footplate-1", ask: 3), all),
            ("a decision over another yard's list", filled("", ask), .decisions(yard: "laptop"), all),
            ("a letter's bare wake", bare(.mail), .elsewhere, []),
            ("a decision's bare wake", bare(.decision), open, []),
            ("nobody's", ["aps": ["alert": "Hello"]], open, all),
        ]
        for (what, userInfo, shown, options) in rows {
            XCTAssertEqual(options, presentationOf(userInfo, shown: shown), what)
        }
    }

    func testATapCarryingNoneOfOursLeadsNowhere() {
        XCTAssertNil(targetOf([:]))
        XCTAssertNil(targetOf(["yard": "laptop"]), "no row")
        XCTAssertNil(targetOf(["yard": 1, "with": "yardmaster"]), "no yard")
        XCTAssertNil(targetOf(["yard": "laptop", "bead": "footplate-1"]), "no ask")
        XCTAssertNil(targetOf(["yard": "laptop", "bead": "footplate-1", "ask": -1]), "no ask")
    }

    private func records() -> Records {
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: "https://my.yardr.dev")
        records.keepSession(account: "jo@example.com", session: "session")
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        records.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        records.select("")
        return records
    }

    private func board(letters: [Letter] = [], open: [OpenAsk] = []) -> Board {
        var board = Board(me: "jo", head: 10)
        board.cursor = 10
        board.letters = Dictionary(uniqueKeysWithValues: letters.map { ($0.seq, $0) })
        board.open = open
        return board
    }

    private func letter(_ seq: Int64, from: String = "yardmaster", text: String = "The shed is painted.") -> Letter {
        Letter(seq: seq, from: from, to: "jo", text: text)
    }

    /// A wake engine over stand-in boards, with the checkpoints and
    /// landings the tap reads. A yard with no board answers nothing
    /// answers: where the tap must not refetch, that fetch would
    /// overwrite the saved landing the test asserts on.
    private func engine(
        yards: [WakeYard] = [WakeYard(name: "laptop", title: "laptop"), WakeYard(name: "", title: "south")],
        boards: [String: Board] = [:],
        checkpoints: MemoryCheckpointStore = MemoryCheckpointStore(),
        targets: MemoryWakeTargetStore
    ) -> WakeEngine {
        WakeEngine(
            yards: yards,
            fetch: { name in
                guard let board = boards[name] else { throw ApiError.down(why: "no yard of that name") }
                return board
            },
            checkpoints: checkpoints,
            targets: targets,
            canSuppress: false
        )
    }

    /// Saves the pre-event checkpoint of `before` for `yard`, as the
    /// foreground's last read of it left it.
    private func save(_ store: MemoryCheckpointStore, yard: String = "laptop", _ before: Board) {
        store.transaction { $0.save(yard: yard, YardCheckpoint(before)) }
    }

    func testATapOpensTheConversationOnItsYard() {
        let records = records()
        let nav = Nav(records: records)
        nav.place = .lines
        // The crew sheet stands over the tabs as the banner is tapped.
        nav.crewShown = true
        applyNotifyTap(yard: "laptop", target: .conversation(with: "yardmaster"), records: records, nav: nav)
        XCTAssertEqual("laptop", records.kept.selected)
        // Chat on it, with nothing over the tabs: it is Chat's root, and the
        // last conversation kept for the yard, which a launch finds again.
        XCTAssertEqual(.chat, nav.place)
        XCTAssertFalse(nav.crewShown)
        XCTAssertEqual(["laptop": "yardmaster"], records.kept.lastWith)
    }

    func testATapOpensTheDecisionOnItsYard() {
        let records = records()
        let nav = Nav()
        nav.place = .lines
        // A system tap can return while the crew sheet stands over the tabs.
        nav.crewShown = true
        applyNotifyTap(yard: "", target: .decision(bead: "footplate-1", ask: 2), records: records, nav: nav)
        XCTAssertEqual("", records.kept.selected)
        XCTAssertEqual(.decide, nav.place)
        XCTAssertFalse(nav.crewShown)
        XCTAssertFalse(nav.yardListShown)
        XCTAssertEqual([DecisionRoute(yard: "", bead: "footplate-1", ask: 2)], nav.decidePath)

        // A yard of its own, migrated from "" to its address's name,
        // opens under that name.
        let secret = MemoryShelf()
        let plain = MemoryShelf()
        Records(secret: secret, plain: plain, origin: "https://my.yardr.dev").keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1", origin: "https://yard.example.net"))
        let migrated = Records(secret: secret, plain: plain, origin: "https://my.yardr.dev")
        XCTAssertEqual(["yard.example.net"], migrated.kept.yards.map(\.name))
        let movedNav = Nav()
        movedNav.yardListShown = true
        applyNotifyTap(yard: "yard.example.net", target: .decision(bead: "footplate-1", ask: 2), records: migrated, nav: movedNav)
        XCTAssertEqual("yard.example.net", migrated.kept.selected)
        XCTAssertEqual(.decide, movedNav.place)
        XCTAssertFalse(movedNav.yardListShown)
        XCTAssertEqual([DecisionRoute(yard: "yard.example.net", bead: "footplate-1", ask: 2)], movedNav.decidePath)
    }

    /// A preview's Open card in a conversation (footplate-ios-rsgt) goes
    /// where a decision's notification does: the tab switches and the card
    /// is pushed on Decide's stack, while the conversation stays Chat's,
    /// where the way back to the tab finds it.
    func testAConversationOpensADecisionAndKeepsItsPlace() {
        let records = records()
        let nav = Nav(records: records)
        nav.openConversation(yard: "laptop", with: "yardmaster")
        // A tab keeps its own stack when another tab is selected. The
        // preview opens from the Decide list even if an older card was left
        // on that stack.
        nav.decidePath = [DecisionRoute(yard: "laptop", bead: "footplate-0", ask: 1)]
        nav.showDecision(yard: "laptop", bead: "footplate-1", ask: 2)
        XCTAssertEqual(.decide, nav.place)
        XCTAssertEqual([DecisionRoute(yard: "laptop", bead: "footplate-1", ask: 2)], nav.decidePath)
        XCTAssertEqual(["laptop": "yardmaster"], records.kept.lastWith)
        // The same card again is pushed once.
        nav.place = .chat
        nav.showDecision(yard: "laptop", bead: "footplate-1", ask: 2)
        XCTAssertEqual(.decide, nav.place)
        XCTAssertEqual(1, nav.decidePath.count)
    }

    func testTheMigrationSelectsOnlyEmptyYardNotificationIDsForRemoval() {
        let staleMail = notificationRequest(Telling(title: "yardmaster", body: "The shed is painted.", yard: "", target: .conversation(with: "yardmaster")))
        let staleAsk = notificationRequest(Telling(title: "A decision waits", body: "Shall I land it?", yard: "", target: .decision(bead: "footplate-1", ask: 2)))
        // Another yard's notification stays, and so does a payload
        // carrying none of ours, even under "".
        let other = notificationRequest(Telling(title: "yardmaster", body: "The shed is painted.", yard: "laptop", target: .conversation(with: "yardmaster")))
        let foreignContent = UNMutableNotificationContent()
        foreignContent.userInfo = ["yard": ""]
        let foreign = UNNotificationRequest(identifier: "foreign", content: foreignContent, trigger: nil)

        XCTAssertEqual(
            [staleMail.identifier, staleAsk.identifier],
            staleMigratedNotificationIDs([staleMail, staleAsk, other, foreign])
        )
    }

    func testAWakeTapOpensItsSavedRow() async {
        let records = records()
        let nav = Nav(records: records)
        nav.place = .lines
        let targets = MemoryWakeTargetStore()
        targets.save(wakeId: "w-1", .target(yard: "laptop", .conversation(with: "yardmaster")))
        await applyWakeTap(wakeId: "w-1", kind: .mail, engine: engine(targets: targets), records: records, nav: nav)
        XCTAssertEqual("laptop", records.kept.selected)
        XCTAssertEqual(.chat, nav.place)
        XCTAssertEqual(["laptop": "yardmaster"], records.kept.lastWith)
    }

    func testAWakeTapOnARemovedYardOpensTheYardList() async {
        let records = records()
        let nav = Nav(records: records)
        nav.place = .lines
        // One panel at a time: the crew sheet gives way to the drawer.
        nav.crewShown = true
        let targets = MemoryWakeTargetStore()
        targets.save(wakeId: "w-1", .target(yard: "north", .conversation(with: "yardmaster")))
        await applyWakeTap(wakeId: "w-1", kind: .mail, engine: engine(targets: targets), records: records, nav: nav)
        // The yard list: no selection moved, no row opened.
        XCTAssertEqual("", records.kept.selected)
        XCTAssertEqual(.chat, nav.place)
        XCTAssertTrue(nav.yardListShown)
        XCTAssertFalse(nav.crewShown)
        XCTAssertTrue(records.kept.lastWith.isEmpty)
        XCTAssertTrue(nav.decidePath.isEmpty)
        // And one with nothing saved at all: the boards are fetched
        // again, and with nothing still-new the yard list opens.
        let checkpoints = MemoryCheckpointStore()
        save(checkpoints, yard: "laptop", board(letters: [letter(11)]))
        save(checkpoints, yard: "", board(letters: [letter(11)]))
        let refetch = engine(
            boards: ["laptop": board(letters: [letter(11)]), "": board(letters: [letter(11)])],
            checkpoints: checkpoints, targets: targets
        )
        nav.yardListShown = false
        await applyWakeTap(wakeId: "w-unknown", kind: .mail, engine: refetch, records: records, nav: nav)
        XCTAssertEqual(.chat, nav.place)
        XCTAssertTrue(nav.yardListShown)
        XCTAssertEqual(.yardList, targets.landing(wakeId: "w-unknown"))
        nav.yardListShown = false
        nav.place = .lines
        await applyWakeLink(URL(string: "yardr-footplate://open/wake/")!, engine: engine(targets: targets), records: records, nav: nav)
        XCTAssertEqual(.chat, nav.place)
        XCTAssertTrue(nav.yardListShown)

        nav.yardListShown = false
        nav.place = .lines
        await applyWakeLink(URL(string: "https://example.org/open/wake/w-1")!, engine: engine(targets: targets), records: records, nav: nav)
        XCTAssertEqual(.lines, nav.place)
        XCTAssertFalse(nav.yardListShown)
    }

    func testAWakeTapWhereTheDoorClosedAsksForTheSignInAgain() async {
        let records = records()
        let nav = Nav()
        let targets = MemoryWakeTargetStore()
        targets.save(wakeId: "w-1", .signInAgain)
        await applyWakeTap(wakeId: "w-1", kind: .decision, engine: engine(targets: targets), records: records, nav: nav)
        XCTAssertEqual(SignInRequest(again: true), nav.signIn)
    }

    func testAWakeTapWithNoSavedLandingOpensTheFirstStillNewConversation() async {
        let records = records()
        let nav = Nav(records: records)
        nav.place = .lines
        let targets = MemoryWakeTargetStore()
        let checkpoints = MemoryCheckpointStore()
        save(checkpoints, yard: "laptop", board())
        save(checkpoints, yard: "", board())
        let refetch = engine(
            boards: [
                "laptop": board(letters: [letter(11, text: "First.")]),
                "": board(letters: [letter(11, from: "signalman", text: "Second.")]),
            ],
            checkpoints: checkpoints, targets: targets
        )
        await applyWakeTap(wakeId: "w-tap", kind: .mail, engine: refetch, records: records, nav: nav)
        // Led by the first arrival across yards.
        XCTAssertEqual("laptop", records.kept.selected)
        XCTAssertEqual(.chat, nav.place)
        XCTAssertEqual(["laptop": "yardmaster"], records.kept.lastWith)
        XCTAssertEqual(.target(yard: "laptop", .conversation(with: "yardmaster")), targets.landing(wakeId: "w-tap"))
    }

    func testAWakeTapWithNoSavedLandingAndADoorClosedAsksForTheSignInAgain() async {
        let records = records()
        let nav = Nav()
        nav.place = .lines
        let targets = MemoryWakeTargetStore()
        let refused = WakeEngine(
            yards: [WakeYard(name: "laptop", title: "laptop"), WakeYard(name: "", title: "south")],
            fetch: { _ in throw ApiError.notSignedIn },
            checkpoints: MemoryCheckpointStore(), targets: targets, canSuppress: false
        )
        await applyWakeTap(wakeId: "w-tap", kind: .mail, engine: refused, records: records, nav: nav)
        XCTAssertEqual(SignInRequest(again: true), nav.signIn)
        XCTAssertEqual(.signInAgain, targets.landing(wakeId: "w-tap"))
    }

    func testAWakeLinkWithNoSavedLandingOpensTheFirstStillNewItem() async {
        let records = records()
        let nav = Nav(records: records)
        nav.place = .lines
        let targets = MemoryWakeTargetStore()
        let checkpoints = MemoryCheckpointStore()
        save(checkpoints, yard: "laptop", board())
        save(checkpoints, yard: "", board())
        let ask = OpenAsk(bead: "footplate-1", ask: 2, question: "Move this yard's links?", asker: "yardmaster")
        let refetch = engine(
            boards: ["laptop": board(letters: [letter(11)], open: [ask]), "": board()],
            checkpoints: checkpoints, targets: targets
        )
        // A link names no kind: mail first.
        await applyWakeLink(URL(string: "yardr-footplate://open/wake/w-link")!, engine: refetch, records: records, nav: nav)
        XCTAssertEqual("laptop", records.kept.selected)
        XCTAssertEqual(.chat, nav.place)
        XCTAssertEqual(["laptop": "yardmaster"], records.kept.lastWith)
        XCTAssertEqual(.target(yard: "laptop", .conversation(with: "yardmaster")), targets.landing(wakeId: "w-link"))

        // And where mail holds nothing, the decision.
        let held = MemoryCheckpointStore()
        save(held, yard: "laptop", board())
        save(held, yard: "", board())
        let asks = engine(
            boards: ["laptop": board(open: [ask]), "": board()],
            checkpoints: held, targets: targets
        )
        nav.place = .lines
        await applyWakeLink(URL(string: "yardr-footplate://open/wake/w-ask")!, engine: asks, records: records, nav: nav)
        XCTAssertEqual("laptop", records.kept.selected)
        XCTAssertEqual(.decide, nav.place)
        XCTAssertEqual([DecisionRoute(yard: "laptop", bead: "footplate-1", ask: 2)], nav.decidePath)
        XCTAssertEqual(.target(yard: "laptop", .decision(bead: "footplate-1", ask: 2)), targets.landing(wakeId: "w-ask"))
    }

    func testATapOnAYardPairedNoMoreLeavesTheAppWhereItOpens() {
        let records = records()
        let nav = Nav(records: records)
        nav.place = .lines
        applyNotifyTap(yard: "north", target: .conversation(with: "yardmaster"), records: records, nav: nav)
        XCTAssertEqual("", records.kept.selected)
        XCTAssertEqual(.lines, nav.place)
        XCTAssertTrue(records.kept.lastWith.isEmpty)
        XCTAssertTrue(nav.decidePath.isEmpty)
    }
}
