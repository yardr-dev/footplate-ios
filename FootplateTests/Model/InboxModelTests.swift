@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// The inbox and conversation models against plain state (design
// 3.5): followers of our own over a YardState the test writes, as
// the session would, and the calls a screen makes recorded. The rows in
// their groups (the crew, linked yards, people, the notes and the yard's
// row), newest letter first in each, unread counted and cleared by an
// acknowledgement, the events moving them, a conversation read a
// page at a time and written to, the head row's words, the yard
// switch, and a yard of another account's labelled with its owner and
// forgotten, with one sentence, once the owner removed the account.
@MainActor
final class InboxModelTests: XCTestCase {
    private var fake: FakeYard!
    private var secret: MemoryShelf!
    private var plain: MemoryShelf!
    private var records: Records!
    private var nav: Nav!
    private var home: FakeFollowed!
    private var laptop: FakeFollowed!
    private var mailroom: Mailroom!
    private var pairer: Pairer!
    private var picturesDir: URL!

    private let fixedNow = parseInstant("2026-10-08T12:00:00Z")!

    override func setUp() async throws {
        try await super.setUp()
        fake = FakeYard()
        secret = MemoryShelf()
        plain = MemoryShelf()
        records = makeRecords()
        nav = Nav(records: records)
        home = FakeFollowed()
        laptop = FakeFollowed()
        mailroom = Mailroom()
        mailroom.setFollowers(["": home, "laptop": laptop])
        pairer = Pairer(edge: try fake.edge(), records: records)
        picturesDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pictures-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        if let picturesDir {
            try? FileManager.default.removeItem(at: picturesDir)
        }
        try await super.tearDown()
    }

    private func makeRecords() -> Records {
        let made = Records(secret: secret, plain: plain, origin: fake.origin)
        if made.kept.account == nil {
            made.keepSession(account: fake.email, session: fake.session())
            made.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
            made.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"))
        }
        return made
    }

    private func inbox(records: Records? = nil, unlock: any UnlockPrompt = FakeUnlock()) -> InboxModel {
        let now = fixedNow
        return InboxModel(
            pairer: pairer, records: records ?? self.records,
            followers: { ["": self.home, "laptop": self.laptop] },
            mailroom: mailroom, nav: nav, unlock: unlock,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
    }

    private func conversation(
        shrink: @escaping @Sendable (Data) async -> Data? = { $0 }, dictation: (any Dictation)? = nil
    ) -> ConversationModel {
        let now = fixedNow
        return ConversationModel(
            mailroom: mailroom, pictures: Pictures(directory: picturesDir), shrink: shrink,
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }, dictation: dictation
        )
    }

    private func waitFor(_ what: String, match: (InboxState) -> Bool) async -> InboxState {
        let model = inbox()
        return await waitFor(what, state: { model.state }, match: match)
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

    private func waitAcks(_ fake: FakeFollowed, _ count: Int) async -> [Int64] {
        let deadline = ContinuousClock.now + .seconds(10)
        while fake.acks.count < count {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(count) acks; saw \(fake.acks)")
                break
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return fake.acks
    }

    func testRowsOrderedByNewestLetterAndUnreadCounted() async throws {
        home.up(loaded())
        let model = inbox()
        let state = await waitFor("the rows", state: { model.state }) { !$0.rows.isEmpty }
        XCTAssertEqual(state.head, "south · jo")
        // signalman wrote last (40), then yardmaster (14); relief has no
        // letter, and keeps the crew's order. Every user is crew or the
        // person, so no one stands under People, and no letter names a
        // linked yard's party. jo is the person: the notes, at the foot,
        // with the yard's row after them, last although it has unread
        // notices.
        let sections = state.sections
        XCTAssertEqual(sections.crew.map(\.name), ["signalman", "yardmaster", "relief"])
        XCTAssertEqual(sections.linked, [])
        XCTAssertEqual(sections.people, [])
        XCTAssertEqual(sections.groups.map(\.title), ["This yard's crew"])
        XCTAssertEqual(sections.notes?.name, "jo")
        XCTAssertEqual(sections.notes?.state, "notes to self")
        XCTAssertEqual(state.rows.map(\.name), ["signalman", "yardmaster", "relief", "jo", "yard"])
        let yard = try XCTUnwrap(sections.yard)
        XCTAssertEqual(yard.line, "yd-shed noted (all) by yardmaster note=1")
        XCTAssertEqual(yard.unread, 1)
        let signalman = sections.crew[0]
        XCTAssertEqual(signalman.line, "Read the diff when you can.")
        XCTAssertNil(signalman.unread)
        XCTAssertEqual(signalman.state, "not logged in")
        let yardmaster = sections.crew[1]
        XCTAssertEqual(yardmaster.line, "Or after Friday?")
        XCTAssertEqual(yardmaster.time, "09:30")
        XCTAssertEqual(yardmaster.unread, 2)
        XCTAssertEqual(yardmaster.state, waitingOnYou)
        XCTAssertTrue(yardmaster.waiting)
        XCTAssertFalse(try XCTUnwrap(sections.notes).waiting)
        // The list says each state word but `idle`, which goes unsaid there
        // while the header says it still.
        XCTAssertEqual(sections.crew.map(\.listWord), ["not logged in", waitingOnYou, nil])
        XCTAssertEqual(sections.notes?.listWord, "notes to self")
        XCTAssertEqual(sections.crew[2].state, "idle")
        model.open("relief")
        XCTAssertEqual(model.state.chat?.state, "idle")
    }

    func testLinkedYardsPartiesAndThisYardsPeopleStandUnderHeadsOfTheirOwn() {
        var board = Board.of(loaded())
        // relief is a user as well as crew, and stands once, as crew; ann
        // and bea are this yard's users and no crew member; locum is no
        // user, but wrote; clerk@north is a party of a linked yard.
        board.users = ["jo", "relief", "ann", "bea"]
        for mail in [
            letter(41, "clerk@north", "jo", "The ledger closes at noon."),
            letter(42, "bea", "jo", "Are you in?"),
            letter(43, "locum", "jo", "Left the keys."),
        ] {
            board.letters[mail.seq] = mail
        }
        let sections = board.sections { _ in "" }
        XCTAssertEqual(sections.crew.map(\.name), ["signalman", "yardmaster", "relief"])
        // A party of a linked yard is no one of this yard's people, though a
        // letter names it, and carries no state word.
        XCTAssertEqual(sections.linked.map(\.name), ["clerk@north"])
        XCTAssertEqual(sections.linked.first?.line, "The ledger closes at noon.")
        XCTAssertNil(sections.linked.first?.state)
        // The people come newest letter first (locum's, then bea's), then
        // ann, who has none, in the users' order.
        XCTAssertEqual(sections.people.map(\.name), ["locum", "bea", "ann"])
        XCTAssertEqual(sections.notes?.name, "jo")
        XCTAssertEqual(sections.groups.map(\.title), ["This yard's crew", "Linked yards", "People"])
        XCTAssertEqual(sections.groups.map { $0.rows.map(\.name) }, [
            ["signalman", "yardmaster", "relief"], ["clerk@north"], ["locum", "bea", "ann"],
        ])
        XCTAssertEqual(
            sections.rows.map(\.name),
            ["signalman", "yardmaster", "relief", "clerk@north", "locum", "bea", "ann", "jo", "yard"]
        )
        // The linked yards alone fold behind a row, which says their unread
        // together while it is shut, and nothing where there is none.
        XCTAssertEqual(sections.groups.map(\.folds), [false, true, false])
        XCTAssertNil(sections.groups[1].unread)
        for (seq, from) in [(41, "clerk@north"), (44, "yardmaster@north"), (45, "yardmaster@north")] {
            board.letters[Int64(seq)] = letter(Int64(seq), from, "jo", "Unread.")
            board.unread[Int64(seq)] = from
        }
        let unread = board.sections { _ in "" }
        XCTAssertEqual(unread.groups[1].rows.map(\.unread), [2, 1])
        XCTAssertEqual(unread.groups[1].unread, 3)
    }

    func testAGroupWithNoRowsStandsWithoutItsHead() {
        // Crew alone: no letter names a linked yard's party, and every user
        // is crew or the person.
        let crewOnly = Board.of(loaded()).sections { _ in "" }
        XCTAssertEqual(crewOnly.groups.map(\.title), ["This yard's crew"])

        // No crew and no letter: People alone has a head, and the notes and
        // the yard's row stand under the list, where no head is.
        var people = Board.of(loaded())
        people.crew = []
        people.letters = [:]
        people.users = ["jo", "ann"]
        let peopleOnly = people.sections { _ in "" }
        XCTAssertEqual(peopleOnly.groups.map(\.title), ["People"])
        XCTAssertEqual(peopleOnly.people.map(\.name), ["ann"])
        XCTAssertEqual(peopleOnly.foot.map(\.name), ["jo", "yard"])

        // The person alone: no head at all, and the foot stands.
        people.users = ["jo"]
        let alone = people.sections { _ in "" }
        XCTAssertEqual(alone.groups, [])
        XCTAssertEqual(alone.foot.map(\.name), ["jo", "yard"])

        // A yard that names the person no user, and no letter to themselves:
        // no notes, and the yard's row stands alone.
        people.users = []
        let unnamed = people.sections { _ in "" }
        XCTAssertEqual(unnamed.groups, [])
        XCTAssertNil(unnamed.notes)
        XCTAssertEqual(unnamed.foot.map(\.name), ["yard"])

        // A letter to themselves is the notes all the same.
        people.letters[50] = letter(50, "jo", "jo", "Buy ballast.")
        let notes = people.sections { _ in "" }
        XCTAssertEqual(notes.groups, [])
        XCTAssertEqual(notes.notes?.name, "jo")
        XCTAssertEqual(notes.notes?.line, "Buy ballast.")
        XCTAssertEqual(notes.notes?.state, "notes to self")
        XCTAssertEqual(notes.foot.map(\.name), ["jo", "yard"])
    }

    func testUnreadClearedByAnAcknowledgementThroughNewestShown() async {
        home.up(loaded())
        let model = inbox()
        _ = await waitFor("the rows", state: { model.state }) { !$0.rows.isEmpty }
        // A row's tap is Chat on that conversation, kept for the yard.
        nav.place = .decide
        nav.crewShown = true
        model.open("yardmaster")
        XCTAssertEqual(nav.place, .chat)
        XCTAssertFalse(nav.crewShown, "the sheet shuts with the tap")
        XCTAssertEqual(records.kept.lastWith, ["": "yardmaster"])
        XCTAssertEqual(model.state.chat?.route, ConversationRoute(yard: "", with: "yardmaster"))
        // Opening what is open changes nothing.
        model.open("yardmaster")
        XCTAssertEqual(records.kept.lastWith, ["": "yardmaster"])
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        // Opening the conversation acknowledges what it shows.
        let acks = await waitAcks(home, 1)
        XCTAssertEqual(acks, [14])
        let rows = await waitFor("the unread cleared", state: { model.state }) {
            $0.rows.first { $0.name == "yardmaster" }?.unread == nil
        }
        XCTAssertNil(rows.rows.first { $0.name == "yardmaster" }?.unread)
        // Another client's acknowledgement clears the rest.
        home.event(event(160, "mail", "signalman", ["to": .string("jo"), "to_user": .bool(true), "text": .string("One more.")]))
        _ = await waitFor("signalman unread", state: { model.state }) {
            $0.rows.first { $0.name == "signalman" }?.unread == 1
        }
        home.event(event(161, "mail_read", "jo", ["reader": .string("jo"), "through": .int(160)]))
        _ = await waitFor("signalman read", state: { model.state }) {
            $0.rows.first { $0.name == "signalman" }?.unread == nil
        }
        conversation.leave()
    }

    /// Chat's root on a first visit is the yard's coordinator, which only a
    /// yard that is read names; until then it awaits, and opens nothing.
    func testChatAwaitsTheYardThenOpensOnItsCoordinator() async {
        // No board yet: no conversation, the head says the yard is not read, and
        // the notifier is told of none.
        let model = inbox()
        XCTAssertNil(model.state.chat)
        XCTAssertNil(model.chat)
        XCTAssertEqual(model.state.nothing, "Nothing from south yet")
        // Nothing says why, so the places show the indicator there.
        XCTAssertTrue(model.state.loading)
        XCTAssertFalse(model.state.otherUnread)

        home.up(loaded())
        let state = await waitFor("chat", state: { model.state }) { $0.chat != nil }
        XCTAssertFalse(state.loading)
        XCTAssertEqual(state.chat?.route, ConversationRoute(yard: "", with: "yardmaster"))
        XCTAssertEqual(model.chat, ConversationRoute(yard: "", with: "yardmaster"))
        // Nothing is kept for a visit that chose nothing: the next launch
        // opens on whoever the yard names then.
        XCTAssertEqual(records.kept.lastWith, [:])
        XCTAssertNil(state.nothing)
    }

    /// The coordinator is the one the yard names, `yardmaster` for a yard that
    /// names none.
    func testChatsFirstVisitIsTheCoordinatorTheYardNames() async {
        var yard = loaded()
        yard.me.yardmaster = "mayor"
        home.up(yard)
        let model = inbox()
        let state = await waitFor("chat", state: { model.state }) { $0.chat != nil }
        XCTAssertEqual(state.chat?.route, ConversationRoute(yard: "", with: "mayor"))

        var unnamed = loaded()
        unnamed.me.yardmaster = ""
        home.up(unnamed)
        let again = await waitFor("chat", state: { model.state }) { $0.chat?.route.with == "yardmaster" }
        XCTAssertEqual(again.chat?.route, ConversationRoute(yard: "", with: "yardmaster"))
    }

    /// What was opened last in a yard is what Chat opens on there, whatever the
    /// coordinator is, and the header's word is that member's state.
    func testChatOpensOnTheLastConversationKeptForTheYard() async {
        home.up(loaded())
        let model = inbox()
        _ = await waitFor("the rows", state: { model.state }) { !$0.rows.isEmpty }
        model.open("relief")
        let state = model.state
        XCTAssertEqual(state.chat?.route, ConversationRoute(yard: "", with: "relief"))
        XCTAssertEqual(state.chat?.state, "idle")
        XCTAssertEqual(state.chat?.waiting, false)
        // The word is the member's own, as the list says it.
        model.open("signalman")
        XCTAssertEqual(model.state.chat?.state, "not logged in")
        XCTAssertEqual(model.state.chat?.waiting, false)
        // The yard's own row and a person's notes are conversations as well.
        model.open(yardRow)
        XCTAssertEqual(model.state.chat?.route, ConversationRoute(yard: "", with: yardRow))
        XCTAssertNil(model.state.chat?.state, "no word for what is no crew member")
        // A relaunch: new records over the same shelves, and a new model.
        let again = inbox(records: makeRecords())
        XCTAssertEqual(again.state.chat?.route, ConversationRoute(yard: "", with: yardRow))
    }

    /// The header says `waiting on you` of a crew member the yard waits on, in
    /// the accent's place (`waiting`), and nothing of a letter's sender who is
    /// no crew.
    func testChatsHeaderSaysWhenTheMemberWaitsOnYou() async {
        home.up(loaded())
        let model = inbox()
        let state = await waitFor("chat", state: { model.state }) { $0.chat != nil }
        XCTAssertEqual(state.chat?.route.with, "yardmaster")
        XCTAssertEqual(state.chat?.state, "waiting on you")
        XCTAssertEqual(state.chat?.waiting, true)
    }

    /// Switching yards shows that yard's conversation: its own last one, even
    /// before it is read, else its coordinator once it is, else it awaits.
    func testSwitchingYardsShowsThatYardsConversation() async {
        home.up(loaded())
        records.rememberConversation(yard: "laptop", with: "relief")
        let model = inbox()
        let south = await waitFor("south's chat", state: { model.state }) { $0.chat != nil }
        XCTAssertEqual(south.chat?.route, ConversationRoute(yard: "", with: "yardmaster"))

        // laptop is not read, and its last conversation stands all the same.
        model.select("laptop")
        let there = model.state
        XCTAssertEqual(there.head, "laptop · jo")
        XCTAssertEqual(there.chat?.route, ConversationRoute(yard: "laptop", with: "relief"))
        XCTAssertNil(there.chat?.state, "its crew is not read yet")
        XCTAssertEqual(model.chat, ConversationRoute(yard: "laptop", with: "relief"))

        // A yard none was opened in, not read, awaits.
        records.forgetYard("laptop")
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        records.select("laptop")
        XCTAssertNil(inbox().state.chat)
        XCTAssertNil(inbox().chat)

        // Back where it is read.
        model.select("")
        XCTAssertEqual(model.state.chat?.route, ConversationRoute(yard: "", with: "yardmaster"))
    }

    /// The crew button's dot is mail unread in a conversation other than the
    /// one Chat stands on (Android's `hasOtherUnread`), the yard's notices
    /// among them.
    func testTheCrewButtonsDotIsUnreadMailElsewhere() async {
        home.up(loaded(unreadFromSignalman: true, notices: false))
        let model = inbox()
        // On the yardmaster, whose two letters are unread, signalman's is too.
        let state = await waitFor("chat", state: { model.state }) { $0.chat != nil }
        XCTAssertEqual(state.chat?.route.with, "yardmaster")
        XCTAssertTrue(state.otherUnread, "signalman has an unread letter")

        // Opened, yardmaster's are read; signalman's remain, so open them too.
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitFor("yardmaster read", state: { model.state }) {
            $0.rows.first { $0.name == "yardmaster" }?.unread == nil
        }
        XCTAssertTrue(model.state.otherUnread)
        model.open("signalman")
        conversation.open(yard: "", with: "signalman")
        let read = await waitFor("all read", state: { model.state }) { $0.rows.allSatisfy { $0.unread == nil } }
        XCTAssertFalse(read.otherUnread)
        // The screen goes away, so that what comes is not acknowledged: the
        // unread of the conversation Chat stands on is not elsewhere's.
        conversation.leave()
        home.event(event(170, "mail", "signalman", ["to": .string("jo"), "to_user": .bool(true), "text": .string("More.")]))
        _ = await waitFor("signalman unread", state: { model.state }) {
            $0.rows.first { $0.name == "signalman" }?.unread != nil
        }
        XCTAssertFalse(model.state.otherUnread)
        home.event(event(171, "mail", "relief", ["to": .string("jo"), "to_user": .bool(true), "text": .string("Hi.")]))
        let other = await waitFor("relief unread", state: { model.state }) { $0.otherUnread }
        XCTAssertTrue(other.otherUnread)
    }

    /// Chat's root is replaced in place by the next conversation, and the
    /// screen that goes away can go after its successor came: its leave closes
    /// the conversation only if that one is still the one open, so the
    /// successor stays on screen and goes on being acknowledged.
    func testAScreenGoneLeavesOnlyItsOwnConversation() async {
        home.up(loaded())
        let model = inbox()
        _ = await waitFor("the rows", state: { model.state }) { !$0.rows.isEmpty }
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitAcks(home, 1)
        // The next conversation opens first, the old screen goes after it.
        conversation.open(yard: "", with: "signalman")
        conversation.leave(yard: "", with: "yardmaster")
        home.event(event(160, "mail", "signalman", ["to": .string("jo"), "to_user": .bool(true), "text": .string("One more.")]))
        _ = await waitFor("signalman's letter acknowledged", state: { self.home.acks }) { $0.contains(160) }
        // Its own screen going closes it: what comes after is not acknowledged.
        conversation.leave(yard: "", with: "signalman")
        home.event(event(161, "mail", "signalman", ["to": .string("jo"), "to_user": .bool(true), "text": .string("After.")]))
        _ = await waitFor("signalman unread", state: { model.state }) {
            $0.rows.first { $0.name == "signalman" }?.unread == 1
        }
        XCTAssertFalse(home.acks.contains(161))
    }

    /// The other order: Chat's old screen appears once more after the new
    /// one did, as the tab comes back to it, and then goes. It names a
    /// conversation Chat no longer stands on, so it opens nothing and takes
    /// neither the Ask, the read nor the draft from the new one.
    func testAScreenShownLateOpensOnlyWhatChatStandsOn() async {
        home.pages["yardmaster|0"] = Page(letters: [letter(13, "yardmaster", "jo", "Thirteen.")], more: false)
        home.up(loaded())
        let model = inbox()
        _ = await waitFor("the rows", state: { model.state }) { !$0.rows.isEmpty }
        let conversation = conversation()
        // Ask about this: the Ask waits, and Chat stands on the yardmaster.
        conversation.askAbout(yard: "", bead: "yd-map")
        nav.openConversation(yard: "", with: "yardmaster")
        let standing = model.chat
        // Shown ahead of the new one instead, the old screen leaves the Ask:
        // any open that goes through takes it.
        conversation.open(yard: "", with: "signalman", standing: standing)
        conversation.open(yard: "", with: "yardmaster", standing: standing)
        conversation.open(yard: "", with: "signalman", standing: standing)
        conversation.leave(yard: "", with: "signalman")
        // Nor the same name's in another yard.
        conversation.open(yard: "laptop", with: "yardmaster", standing: standing)
        conversation.leave(yard: "laptop", with: "yardmaster")

        let state = await waitFor("the yardmaster's letters", state: { conversation.state }) {
            $0.title == "yardmaster" && !$0.letters.isEmpty && !$0.reading
        }
        XCTAssertEqual(state.letters.map(\.seq), [13, 14])
        XCTAssertEqual(state.draft, "yd-map ")
        home.event(event(160, "mail", "yardmaster", ["to": .string("jo"), "to_user": .bool(true), "text": .string("One more.")]))
        _ = await waitFor("its letter acknowledged", state: { self.home.acks }) { $0.contains(160) }
        conversation.leave()
    }

    func testAcknowledgementStopsShortOfAnUnreadLetterNotShown() async {
        // One position stands for every sender: shown yardmaster's
        // 14, the acknowledgement may not pass signalman's unread 11.
        home.up(loaded(unreadFromSignalman: true))
        let model = inbox()
        _ = await waitFor("the rows", state: { model.state }) { !$0.rows.isEmpty }
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        let rows = await waitFor("yardmaster seen", state: { model.state }) {
            $0.rows.first { $0.name == "yardmaster" }?.unread == nil
        }
        XCTAssertEqual(rows.rows.first { $0.name == "signalman" }?.unread, 1)
        XCTAssertEqual(home.acks, [])
        conversation.open(yard: "", with: "signalman")
        let acks = await waitAcks(home, 1)
        XCTAssertEqual(acks, [14])
        conversation.leave()
    }

    func testMailEventMovesItsRowToTheTop() async throws {
        home.up(loaded(notices: false))
        let model = inbox()
        _ = await waitFor("the rows", state: { model.state }) { !$0.rows.isEmpty }
        // A row moves to the top of its own group: the crew's here.
        home.event(event(155, "mail", "relief", ["to": .string("jo"), "to_user": .bool(true), "text": .string("Back at four.\nThe fence after.")]))
        let state = await waitFor("relief on top", state: { model.state }) { $0.sections.crew.first?.name == "relief" }
        XCTAssertEqual(state.sections.crew.map(\.name), ["relief", "signalman", "yardmaster"])
        XCTAssertEqual(state.sections.crew[0].line, "Back at four.")
        XCTAssertEqual(state.sections.crew[0].unread, 1)
        // A letter the person sent moves its row too, and counts no
        // unread.
        home.event(event(156, "mail", "jo", ["to": .string("yardmaster"), "text": .string("Land it.")]))
        let again = await waitFor("yardmaster on top", state: { model.state }) { $0.sections.crew.first?.name == "yardmaster" }
        XCTAssertEqual(again.sections.crew.map(\.name), ["yardmaster", "relief", "signalman"])
        XCTAssertEqual(again.sections.crew[0].line, "Land it.")
        XCTAssertEqual(again.sections.crew[0].unread, 2)

        // Mail to a party of a linked yard has `to_peer`. Another's is
        // none of this inbox's: no letter, no row.
        let lettersBefore = mailroom.boards[""]?.letters
        home.event(event(157, "mail", "relief", ["to": .string("yardmaster"), "to_peer": .string("yardr"), "text": .string("Not the person's.")]))
        XCTAssertEqual(mailroom.boards[""]?.applied, 157)
        XCTAssertEqual(mailroom.boards[""]?.letters, lettersBefore)
        XCTAssertEqual(model.state.rows.map(\.name), again.rows.map(\.name))
        // The person's own is a letter of the conversation with
        // <to>@<to_peer>, a row of its own, and not the yardmaster's
        // of this yard nor an unread. It stands under Linked yards, at the
        // top of that group though its letter is the newest of all, and
        // moves no row of the crew.
        home.event(event(158, "mail", "jo", ["to": .string("yardmaster"), "to_peer": .string("yardr"), "text": .string("Land it on your side."), "id": .string("m-1")]))
        let peer = await waitFor("the linked yard's party on top", state: { model.state }) { $0.sections.linked.first?.name == "yardmaster@yardr" }
        XCTAssertEqual(peer.rows.map(\.name), ["yardmaster", "relief", "signalman", "yardmaster@yardr", "jo", "yard"])
        let party = peer.sections.linked[0]
        XCTAssertEqual(party.line, "Land it on your side.")
        XCTAssertEqual(party.time, "11:00")
        XCTAssertNil(party.unread)
        XCTAssertNil(party.state)
        XCTAssertEqual(peer.sections.crew[0].line, "Land it.")
        XCTAssertEqual(peer.sections.crew[0].unread, 2)
        let board = try XCTUnwrap(mailroom.boards[""])
        XCTAssertEqual(board.lettersWith("yardmaster@yardr").map { "\($0.seq)|\($0.from)|\($0.to)" }, ["158|jo|yardmaster@yardr"])
        XCTAssertEqual(board.lettersWith("yardmaster").map(\.seq), [13, 14, 156])
        XCTAssertEqual(board.unread.keys.sorted(), [13, 14, 155])

        // Open, the conversation with that address shows the person's
        // next letter to it at once, with no page read to bring it.
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster@yardr")
        let opened = await waitFor("the conversation with the party", state: { conversation.state }) { !$0.letters.isEmpty }
        XCTAssertEqual(opened.title, "yardmaster@yardr")
        XCTAssertEqual(opened.letters.map(\.seq), [158])
        XCTAssertEqual(opened.letters.map(\.mine), [true])
        home.event(event(159, "mail", "jo", ["to": .string("yardmaster"), "to_peer": .string("yardr"), "text": .string("And the fence.")]))
        let shown = await waitFor("the next letter", state: { conversation.state }) { $0.letters.count == 2 }
        XCTAssertEqual(shown.letters.map(\.seq), [158, 159])
        XCTAssertEqual(shown.letters.map(\.mine), [true, true])
        XCTAssertEqual(home.asked.map { "\($0.0)|\($0.1)" }, ["yardmaster@yardr|0"])
        conversation.leave()
    }

    func testOlderPageReadOnScrollUpWhileYardHasMore() async {
        var scroll = ConversationScrollTracking()
        XCTAssertFalse(scroll.update(ConversationScrollEdges(atTop: true, atFoot: true, hasOlder: true)))
        XCTAssertFalse(scroll.update(ConversationScrollEdges(atTop: false, atFoot: false, hasOlder: true)))
        XCTAssertTrue(scroll.update(ConversationScrollEdges(atTop: true, atFoot: false, hasOlder: true)))
        XCTAssertFalse(scroll.update(ConversationScrollEdges(atTop: true, atFoot: false, hasOlder: true)))
        XCTAssertFalse(scroll.follows(mine: false), "new mail does not pull a person away from older letters")
        XCTAssertTrue(scroll.follows(mine: true), "a letter sent from another position follows the newest end")

        // The thread's room changes with a turn of the phone, in its width, and
        // with the keyboard, in its height: a reader at the foot stays there,
        // whatever the pass that brings the change makes of the old offset, and
        // one up the thread is left where they are (footplate-ios-w0sw).
        let room = CGSize(width: 402, height: 677)
        for changed in [CGSize(width: 874, height: 677), CGSize(width: 402, height: 341)] {
            var reader = ConversationScrollTracking()
            XCTAssertTrue(reader.staysAtFoot(from: room, to: changed), "\(changed)")
            _ = reader.update(ConversationScrollEdges(atTop: false, atFoot: false, hasOlder: true, container: changed), staying: true)
            XCTAssertTrue(reader.follows(mine: false), "at the foot still, \(changed)")
            XCTAssertFalse(scroll.staysAtFoot(from: room, to: changed), "up the thread, \(changed)")
        }
        XCTAssertFalse(ConversationScrollTracking().staysAtFoot(from: room, to: room), "the same room")
        XCTAssertFalse(ConversationScrollTracking().staysAtFoot(from: .zero, to: room), "the first layout")

        // The pass that lays a new letter out under a reader at the foot finds
        // them short of the new one: it is followed all the same, and only it.
        let short = ConversationScrollEdges(atTop: false, atFoot: false, hasOlder: false)
        var arriving = ConversationScrollTracking()
        _ = arriving.update(short, grew: true)
        XCTAssertTrue(arriving.follows(mine: false), "what grew the thread is followed")
        _ = arriving.update(short)
        XCTAssertFalse(arriving.follows(mine: false), "a pass that adds nothing tells where they are")
        _ = scroll.update(short, grew: true)
        XCTAssertFalse(scroll.follows(mine: false), "a letter arriving moves a reader up the thread nowhere")

        // A scroll to the foot goes no further than the top of a letter the
        // person sent while an answer was being written, where that does not
        // fit with the answer under it (footplate-ios-a38p).
        func shown(_ seq: Int64, mine: Bool) -> Shown { Shown(seq: seq, mine: mine, text: "", time: "") }
        let (asked, mine, theirs) = (shown(20, mine: true), shown(22, mine: true), shown(23, mine: false))
        let live = LiveLetter(answers: asked.seq, text: "", doing: .writing)
        let cases: [(String, [Shown], LiveLetter?, Bool, ConversationRow.ID)] = [
            ("no live letter", [asked, mine], nil, false, .tail),
            ("the one being answered", [asked], live, false, .tail),
            ("a newer one of theirs", [asked, mine], live, false, .letter(mine.seq)),
            ("and it fits", [asked, mine], live, true, .tail),
            ("a newer one of another's", [asked, mine, theirs], live, false, .tail),
        ]
        for (name, letters, live, fits, to) in cases {
            let found = footScroll(letters: letters, live: live) { _ in fits }
            XCTAssertEqual(found.id, to, name)
            XCTAssertEqual(found.anchor, to == .tail ? .bottom : .top, name)
        }

        home.up(loaded())
        home.pages["yardmaster|0"] = Page(letters: [letter(40, "yardmaster", "jo", "Forty."), letter(41, "jo", "yardmaster", "Forty-one.")], more: true)
        home.pages["yardmaster|40"] = Page(letters: [letter(13, "yardmaster", "jo", "Thirteen."), letter(14, "yardmaster", "jo", "Fourteen.")], more: false)
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        let first = await waitFor("the newest page", state: { conversation.state }) { !$0.letters.isEmpty }
        XCTAssertEqual(first.letters.map(\.seq), [40, 41])
        XCTAssertTrue(first.more)
        XCTAssertEqual(first.letters.map(\.mine), [false, true])
        XCTAssertEqual(first.state, waitingOnYou)
        XCTAssertTrue(first.waiting)
        // The unread mail is on the older page: merely opening the
        // row cannot acknowledge it before that page is shown.
        XCTAssertEqual(home.acks, [])
        await conversation.older()
        let older = await waitFor("the older page", state: { conversation.state }) { $0.letters.count == 4 }
        XCTAssertEqual(older.letters.map(\.seq), [13, 14, 40, 41])
        XCTAssertFalse(older.more)
        XCTAssertEqual(home.asked.map { "\($0.0)|\($0.1)" }, ["yardmaster|0", "yardmaster|40"])
        let acks = await waitAcks(home, 1)
        XCTAssertEqual(acks, [14])
        // Nothing older: scrolling up again asks nothing.
        await conversation.older()
        XCTAssertEqual(home.asked.count, 2)

        // A read from a conversation that left the screen cannot clear
        // the loading state of the same conversation when it comes back.
        // Reopening reads the newest page again even at the same head.
        home.holdPageCalls([3, 4])
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitFor("the third page call", state: { self.home.asked.count }) { $0 >= 3 }
        XCTAssertTrue(conversation.state.reading)
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitFor("the fourth page call", state: { self.home.asked.count }) { $0 >= 4 }
        XCTAssertTrue(conversation.state.reading)
        home.releasePageCall(3)
        _ = await waitFor("the stale page call to finish", state: { self.home.completedPageCalls.count }) { $0 >= 3 }
        for _ in 0..<3 { await Task.yield() }
        XCTAssertTrue(conversation.state.reading)
        home.releasePageCall(4)
        _ = await waitFor("the current page call to finish", state: { conversation.state }) { !$0.reading }
        conversation.leave()
    }

    func testLetterSentAppearsOnceWhenItsEventComes() async {
        home.up(loaded())
        home.pages["yardmaster|0"] = Page(letters: [letter(13, "yardmaster", "jo", "Thirteen."), letter(14, "yardmaster", "jo", "Fourteen.")], more: false)
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitFor("the page", state: { conversation.state }) { !$0.letters.isEmpty }
        conversation.draft("Land it.")
        home.holdNextMail = true
        let sending = Task { await conversation.send() }
        _ = await waitFor("the mail call", state: { self.home.mailCalls }) { $0 == 1 }
        conversation.leave()
        conversation.open(yard: "", with: "signalman")
        conversation.draft("Land it.")
        home.releaseMail()
        await sending.value
        XCTAssertEqual(home.sent.map { "\($0.0)|\($0.1)" }, ["yardmaster|Land it."])
        XCTAssertEqual(conversation.state.draft, "Land it.", "a send in another conversation leaves this draft alone")
        XCTAssertFalse(conversation.state.sending)
        XCTAssertNil(conversation.state.error)
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitFor("the reopened page", state: { conversation.state }) { !$0.letters.isEmpty }
        let sent = await waitFor("the field emptied", state: { conversation.state }) { $0.draft.isEmpty && !$0.sending }
        // Not shown before the yard says it is a letter.
        XCTAssertEqual(sent.letters.map(\.seq), [13, 14])
        home.event(event(170, "mail", "jo", ["to": .string("yardmaster"), "text": .string("Land it.")]))
        let shown = await waitFor("the letter", state: { conversation.state }) { $0.letters.count == 3 }
        XCTAssertEqual(shown.letters.map(\.seq), [13, 14, 170])
        XCTAssertTrue(shown.letters[2].mine)
        // The yard read again after the app came back has it in its
        // page too: it is still shown once.
        home.pages["yardmaster|0"] = Page(letters: [letter(14, "yardmaster", "jo", "Fourteen."), letter(170, "jo", "yardmaster", "Land it.")], more: false)
        home.up(loaded(head: 170))
        let deadline = ContinuousClock.now + .seconds(10)
        while home.asked.count < 2, ContinuousClock.now <= deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertGreaterThanOrEqual(home.asked.count, 2)
        let again = await waitFor("read again", state: { conversation.state }) { !$0.reading }
        XCTAssertEqual(again.letters.map(\.seq), [13, 14, 170])
        // The thread was opened anew, so nothing on it comes up from the
        // composer (footplate-ios-ks1s).
        XCTAssertEqual(conversation.sentLetters, [])

        // A letter sent from the thread as it stands is in it as soon as its
        // event comes, and is the one that comes up from the composer; a
        // letter that arrives stands where it is.
        conversation.draft("And push.")
        await conversation.send()
        home.event(event(171, "mail", "yardmaster", ["to": .string("jo"), "text": .string("Landed."), "to_user": .bool(true)]))
        XCTAssertEqual(conversation.sentLetters, [])
        // A different letter from another device can arrive while Mail's
        // event is in flight; it does not answer this send.
        home.event(event(172, "mail", "jo", ["to": .string("yardmaster"), "text": .string("From another device.")]))
        XCTAssertEqual(conversation.sentLetters, [])
        home.event(event(173, "mail", "jo", ["to": .string("yardmaster"), "text": .string("And push.")]))
        XCTAssertEqual(conversation.state.letters.map(\.seq), [13, 14, 170, 171, 172, 173])
        XCTAssertEqual(conversation.sentLetters, [173])
        // Nor the person's own letter from elsewhere, with no send awaited,
        // one the yard refused among them.
        home.event(event(174, "mail", "jo", ["to": .string("yardmaster"), "text": .string("From the desk.")]))
        conversation.draft("Not sent.")
        home.mailRefuse = .away
        await conversation.send()
        home.mailRefuse = nil
        home.event(event(175, "mail", "jo", ["to": .string("yardmaster"), "text": .string("From the desk again.")]))
        XCTAssertEqual(conversation.sentLetters, [173])
        conversation.leave()
        XCTAssertEqual(conversation.sentLetters, [])
    }

    func testAskingTheYardmasterStartsTheDraftWithTheBead() async {
        home.up(loaded())
        home.pages["yardmaster|0"] = Page(letters: [letter(13, "yardmaster", "jo", "Thirteen.")], more: false)
        let conversation = conversation()
        // The card's Ask is taken before the screen is shown: the open
        // that follows starts the draft with the bead.
        conversation.askAbout(yard: "", bead: "yd-train")
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "yd-train ")
        // Written on, left, and asked again about the same bead: the
        // bead stays the first words, once.
        conversation.draft("yd-train when is it green?")
        conversation.leave()
        conversation.askAbout(yard: "", bead: "yd-train")
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "yd-train when is it green?")
        // Asked about another bead with words already there: its id goes
        // first, keeping what is there.
        conversation.leave()
        conversation.askAbout(yard: "", bead: "yd-shed")
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "yd-shed yd-train when is it green?")
        // An Ask for another conversation is not this one's draft, and
        // the next open takes it: none is held for a later one.
        conversation.leave()
        conversation.askAbout(yard: "", bead: "yd-gate")
        conversation.open(yard: "", with: "signalman")
        XCTAssertEqual(conversation.state.draft, "")
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "")
        // Nor is another yard's.
        conversation.leave()
        conversation.askAbout(yard: "laptop", bead: "yd-gate")
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "")
        // Asked while the conversation is shown already: the draft takes
        // it at once, for no open comes.
        conversation.askAbout(yard: "", bead: "yd-gate")
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "yd-gate ")
        conversation.leave()

        XCTAssertEqual(askDraft("yd-train", bead: "yd-train"), "yd-train ")
        XCTAssertEqual(askDraft("yd-train when?", bead: "yd-train"), "yd-train when?")
        XCTAssertEqual(askDraft("yd-trainer", bead: "yd-train"), "yd-train yd-trainer")
        XCTAssertEqual(askDraft("hello", bead: "yd-shed"), "yd-shed hello")
        XCTAssertEqual(askDraft("", bead: "yd-shed"), "yd-shed ")
    }

    func testYardRowOpensItsNoticesWithNoFieldAndAcknowledgesThem() async {
        home.up(loaded())
        let conversation = conversation()
        conversation.open(yard: "", with: yardRow)
        let state = await waitFor("the notices", state: { conversation.state }) { !$0.letters.isEmpty }
        XCTAssertEqual(state.letters.map(\.seq), [10, 11])
        XCTAssertFalse(state.writable)
        let deadline = ContinuousClock.now + .seconds(10)
        while home.noticeAcks.count < 1, ContinuousClock.now <= deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(home.noticeAcks, [11])
        conversation.leave()
    }

    func testHeadRowSaysTheFollowsStateInWords() async {
        let model = inbox()
        let words: [(FollowStatus, String?, HeadAction?)] = [
            (.starting, nil, nil),
            (.up, nil, nil),
            (.down(words: "The yard is away: the edge cannot reach it.", short: "yard away"), "yard away", nil),
            (.down(words: "The yard is busy.", short: "yard busy"), "yard busy", nil),
            (.down(words: "The yard is not ready.", short: "yard not ready"), "yard not ready", nil),
            (.down(words: "The edge is down.", short: "edge down"), "edge down", nil),
            (.down(words: "Nothing answers.", short: "nothing answers"), "nothing answers", nil),
            (.pairAgain(words: "Pair it again."), "pair again", .pairAgain),
            (.signInAgain(words: "Sign in again."), "sign in again", .signInAgain),
        ]
        for (status, word, action) in words {
            home.state.status = status
            let state = await waitFor("\(status)", state: { model.state }) { $0.word == word }
            XCTAssertEqual(state.action, action, "\(status)")
            // The header's yard line takes the word in the user's place; the
            // yard and the user are the model's, and stay whatever the word.
            XCTAssertEqual(state.headYard, "south", "\(status)")
            XCTAssertEqual(state.headUser, "jo", "\(status)")
        }
        // Where no row is selected the whole head is the yard.
        XCTAssertEqual(InboxState(head: "laptop · jo").headYard, "laptop · jo")
        XCTAssertNil(InboxState(head: "laptop · jo").headUser)
    }

    func testAYardOfItsOwnIsNeverSignedOut() {
        // No account kept: the edge yard asks to sign in, the direct
        // yard has no session to run out of.
        let secret = MemoryShelf()
        let plain = MemoryShelf()
        let direct = Records(secret: secret, plain: plain, origin: fake.origin)
        direct.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        direct.keepYard(PairedYard(name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1", origin: "https://yard.example.net"))
        laptop.state.status = .up
        home.state.status = .up
        let model = inbox(records: direct)
        let state = model.state
        XCTAssertEqual(state.head, "south · jo")
        XCTAssertNil(state.word)
        XCTAssertNil(state.action)
        let rows = Dictionary(uniqueKeysWithValues: state.yards.map { ($0.name, $0) })
        XCTAssertEqual(rows["laptop"]?.word, "sign in again")
        XCTAssertNil(rows[""]?.word)
    }

    func testTheDemoYardsSwitchLeavesInPlaceOfPairingAnother() {
        // The demo's model is made with its way out: the switch offers
        // that, and pairing another yard is leaving for the Pair screen.
        var left = 0
        let now = fixedNow
        let demo = InboxModel(
            pairer: pairer, records: records,
            followers: { ["": self.home, "laptop": self.laptop] },
            mailroom: mailroom, nav: nav, leave: { left += 1 },
            now: { now }, zone: { TimeZone(secondsFromGMT: 0)! }
        )
        XCTAssertTrue(demo.state.demo)
        demo.pairAnother()
        XCTAssertEqual(left, 1)
        XCTAssertFalse(nav.pairing)
        // The app's own model pairs another yard, as ever.
        let live = inbox()
        XCTAssertFalse(live.state.demo)
        live.pairAnother()
        XCTAssertTrue(nav.pairing)
        XCTAssertEqual(left, 1)
    }

    func testSwitchSaysWhatWaitsAndForgettingClearsOnlyThatYardsRoutes() async throws {
        // Each row says how its yard's calls go: sealed, by how the key
        // came to stand, and nothing where they are plain, a key still
        // waiting for its registration among them; a yard that refused
        // its key says so on its own row, as many as did. The in-place
        // one carries the line that lasts, and the offer to pair again
        // by QR is for it alone; a newly paired device has no migration
        // to replace.
        let channelRecords = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        channelRecords.keepSession(account: fake.email, session: fake.session())
        channelRecords.keepYard(PairedYard(
            name: "migrated", yard: "migrated", user: "jo", device: "phone", token: "migration-token",
            channelPrivate: Data(repeating: 0x11, count: 32),
            yardChannelPublic: Data(repeating: 0x22, count: 32), sealedHow: "in place"
        ))
        channelRecords.keepYard(PairedYard(
            name: "new-pair", yard: "new-pair", user: "jo", device: "phone", token: "paired-token",
            channelPrivate: Data(repeating: 0x33, count: 32),
            yardChannelPublic: Data(repeating: 0x44, count: 32), sealedHow: "paired"
        ))
        channelRecords.keepYard(PairedYard(name: "plain", yard: "plain", user: "jo", device: "phone", token: "plain-token"))
        for (name, key) in [("waiting", 0x55), ("refused-a", 0x66), ("refused-b", 0x77)] {
            channelRecords.keepYard(PairedYard(
                name: name, yard: name, user: "jo", device: "phone", token: "\(name)-token",
                channelPrivate: Data(repeating: UInt8(key), count: 32), sealedHow: "in place"
            ))
        }
        for name in ["refused-a", "refused-b"] {
            channelRecords.noteKeyRefused(channelRecords.kept.yards.first { $0.name == name }!)
        }
        let channelRows = Dictionary(uniqueKeysWithValues: inbox(records: channelRecords).state.yards.map { ($0.name, $0) })
        XCTAssertEqual(channelRows["migrated"]?.channelNote, "sealed (in place)")
        XCTAssertEqual(
            channelRows["migrated"]?.channelCaveat,
            "An edge that cheated when this phone registered its key could read its calls. Pairing again by QR gives full protection."
        )
        XCTAssertTrue(channelRows["migrated"]?.canPairAgainByQR == true)
        XCTAssertEqual(channelRows["new-pair"]?.channelNote, "sealed (paired)")
        XCTAssertNil(channelRows["new-pair"]?.channelCaveat)
        XCTAssertFalse(channelRows["new-pair"]?.canPairAgainByQR ?? true)
        for name in ["plain", "waiting"] {
            XCTAssertNil(channelRows[name]?.channelNote, name)
            XCTAssertNil(channelRows[name]?.channelCaveat, name)
            XCTAssertFalse(channelRows[name]?.canPairAgainByQR ?? true, name)
        }
        for name in ["refused-a", "refused-b"] {
            XCTAssertEqual(channelRows[name]?.channelNote, "could not be sealed", name)
            XCTAssertNil(channelRows[name]?.channelCaveat, name)
            XCTAssertFalse(channelRows[name]?.canPairAgainByQR ?? true, name)
        }

        home.up(loaded())
        laptop.state.status = .down(words: "The yard is away: the edge cannot reach it.", short: "yard away")
        let model = inbox()
        // The yard drawer and Forget's confirmation stand open.
        XCTAssertFalse(nav.yardListShown)
        XCTAssertFalse(nav.confirmingForget)
        nav.yardListShown = true
        nav.confirmingForget = true
        let state = await waitFor("the switch", state: { model.state }) { s in s.yards.contains { $0.waiting != nil } }
        let south = state.yards.first { $0.name == "" }!
        XCTAssertEqual(south.waiting, "2 to decide")
        XCTAssertEqual(state.waiting, 2)
        // The drawer's head counts the yards paired.
        XCTAssertEqual(state.yardsCount, "2 paired")
        // An ask the yard will take the default of is no wait: beside the two
        // that wait it changes no count and calls no one, and its asker is not
        // `waiting on you` for it. Where the yard drops the default it is the
        // plain wait it has become, and does all of that.
        var defaulting = loaded()
        defaulting.asks.open.append(OpenAsk(bead: "yd-train", ask: 11, question: "Which ring?", asker: "signalman", default: [2], defaultAt: "2026-10-08T14:00:00Z"))
        home.up(defaulting)
        _ = await waitFor("the default ask", state: { self.mailroom.boards[""]?.open.count }) { $0 == 3 }
        let quiet = await waitFor("the quiet board", state: { model.state }) { !$0.rows.isEmpty }
        XCTAssertEqual(quiet.waiting, 2)
        XCTAssertEqual(quiet.yards.first { $0.name == "" }?.waiting, "2 to decide")
        XCTAssertEqual(quiet.rows.first { $0.name == "signalman" }?.state, "not logged in")
        defaulting.asks.open[2].default = []
        defaulting.asks.open[2].defaultAt = ""
        home.up(defaulting)
        let dropped = await waitFor("the dropped default", state: { model.state }) { $0.waiting == 3 }
        XCTAssertEqual(dropped.yards.first { $0.name == "" }?.waiting, "3 to decide")
        XCTAssertEqual(dropped.rows.first { $0.name == "signalman" }?.state, waitingOnYou)
        home.up(loaded())
        _ = await waitFor("the first board again", state: { model.state }) { $0.waiting == 2 }
        XCTAssertNil(south.word)
        XCTAssertTrue(south.selected)
        let away = state.yards.first { $0.name == "laptop" }!
        XCTAssertEqual(away.word, "yard away")
        XCTAssertNil(away.waiting)
        model.select("laptop")
        let selected = await waitFor("laptop selected", state: { model.state }) { $0.head == "laptop · jo" }
        XCTAssertEqual(selected.word, "yard away")
        XCTAssertEqual(selected.nothing, "Nothing from laptop yet: yard away")
        XCTAssertFalse(selected.loading, "the sentence says why, so it stands")
        XCTAssertEqual(selected.rows, [])
        XCTAssertEqual(selected.waiting, 0)

        // Each yard keeps the conversation Chat last opened on in it, and the
        // forgotten one's goes with it.
        records.rememberConversation(yard: "laptop", with: "yardmaster")
        records.rememberConversation(yard: "", with: "signalman")
        nav.decidePath = [DecisionRoute(yard: "", bead: "yd-map", ask: 7)]
        nav.linesPath = [
            .line(LineRoute(yard: "laptop", depot: "yard", flow: "default")),
            .bead(BeadRoute(yard: "laptop", bead: "yd-train")),
        ]
        nav.pagesPath = [.page(PageRoute(yard: "laptop", bead: "yd-report"))]
        await model.forget()
        XCTAssertEqual(records.kept.lastWith, ["": "signalman"])
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "", bead: "yd-map", ask: 7)])
        XCTAssertEqual(nav.linesPath, [])
        XCTAssertEqual(nav.pagesPath, [])
        XCTAssertEqual(records.kept.yards.map(\.name), [""])
        XCTAssertEqual(model.state.yardsCount, "1 paired")
        // Yards stand: the drawer and its confirmation are untouched.
        XCTAssertTrue(nav.yardListShown)
        XCTAssertTrue(nav.confirmingForget)

        // The last yard forgotten clears every stack for the Pair root,
        // and a logout the edge does not answer is said in the words
        // Sign out says it in, with the records gone all the same.
        nav.linesPath = [.bead(BeadRoute(yard: "", bead: "yd-train"))]
        nav.pagesPath = [.page(PageRoute(yard: "", bead: "yd-report"))]
        let accountSession = try XCTUnwrap(records.kept.account).session
        fake.next("/kratos/self-service/logout/api", .edgeDown())
        await model.forget()
        XCTAssertEqual(nav.decidePath, [])
        XCTAssertEqual(nav.linesPath, [])
        XCTAssertEqual(nav.pagesPath, [])
        XCTAssertEqual(records.kept.yards.map(\.name), [])
        XCTAssertEqual(
            model.state.error,
            "The edge did not end the session: The edge is down: the account service did not answer."
        )
        XCTAssertNil(records.kept.account)
        // The tabs go with it: the drawer and its confirmation shut.
        XCTAssertFalse(nav.yardListShown)
        XCTAssertFalse(nav.confirmingForget)

        // Re-keep the same session after the scripted edge refusal, end it
        // at the fake, then forget the only yard. Kratos answers the second
        // logout with its own 403, as the real edge does for a session it
        // does not know (footplate-ios-1ta7): ended already, so nothing is
        // said (footplate-ios-9yef) and the records are gone all the same.
        records.keepSession(account: fake.email, session: accountSession)
        records.keepYard(PairedYard(
            name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"
        ))
        try await fake.edge().logout(session: accountSession)
        await model.forget()
        XCTAssertNil(model.forgetError)
        XCTAssertNil(records.kept.account)

        // Any other answer in no shape of the edge's (a 500 here) is told
        // by its status alone, so the sentence is said once
        // (footplate-ios-snnv).
        records.keepSession(account: fake.email, session: accountSession)
        records.keepYard(PairedYard(
            name: "", yard: "south", user: "jo", device: "phone", token: "yardr-dev-south-1"
        ))
        fake.next("/kratos/self-service/logout/api", FakeResponse(status: 500, text: "internal error\n"))
        await model.forget()
        XCTAssertEqual(model.forgetError, "The edge did not end the session: status 500.")
        XCTAssertNil(records.kept.account)
    }

    func testAMemberYardSaysWhoseYardItIsInTheHeadLineAndTheSwitch() {
        // The account's own yards read as they did; a yard of another
        // account's has its owner beside its name, and the user the device
        // calls as after it.
        records.keepYard(PairedYard(name: "alice/lab", yard: "lab", user: "joe", device: "phone", token: "yardr-dev-lab-1"))
        let model = inbox()
        var state = model.state
        XCTAssertEqual(state.head, "lab — member of alice's yard · joe")
        XCTAssertEqual(state.yards.map(\.title), ["laptop", "south", "lab — member of alice's yard"])
        XCTAssertEqual(state.yards.map(\.user), ["jo", "jo", "joe"])
        XCTAssertEqual(state.yards.map(\.selected), [false, false, true])
        // The name the person gives it stands in place of the yard's own,
        // with the note beside it; clearing it brings the yard's own back.
        XCTAssertEqual(model.renaming()?.given, "")
        XCTAssertEqual(model.renaming()?.original, "lab")
        model.rename("Bench")
        state = model.state
        XCTAssertEqual(state.head, "Bench — member of alice's yard · joe")
        XCTAssertEqual(state.yards.map(\.title), ["laptop", "south", "Bench — member of alice's yard"])
        XCTAssertEqual(model.renaming()?.given, "Bench")
        XCTAssertEqual(model.renaming()?.original, "lab")
        model.rename("  ")
        XCTAssertEqual(model.state.head, "lab — member of alice's yard · joe")
        XCTAssertEqual(model.renaming()?.given, "")
        model.select("")
        state = model.state
        XCTAssertEqual(state.head, "south · jo")
        model.select("laptop")
        XCTAssertEqual(model.state.head, "laptop · jo")
    }

    /// A crew member's Screen is watched from the crew sheet on the operator's
    /// device alone, and no one but a member of this yard's crew has one.
    func testAScreenIsOfferedForACrewMemberOnTheOperatorsDevice() {
        let model = inbox()
        for (operatorName, with, offered) in [
            ("jo", "yardmaster", true), ("alice", "yardmaster", false), ("", "yardmaster", false),
            ("jo", "jo", false), ("jo", "mia/yardmaster", false), ("jo", "yardmaster@north", false),
        ] {
            home.up(loaded(operator: operatorName))
            model.open(with)
            XCTAssertEqual(model.state.chat?.route.with, with)
            XCTAssertEqual(model.state.chat?.screen, offered, "\(operatorName), \(with)")
        }
    }

    // The Shell cards row of the yard drawer (yardr-dstz): offered to the
    // device that is the yard's operator's and to no other; off while the
    // yard says nothing of it; and turned on only after the phone's unlock,
    // with `weighed`, once; off at once, with none. A change that does not
    // happen says why under the row and leaves the switch where it stood.
    func testTheShellCardsRowIsTheOperatorsAndOnTakesTheUnlockWhileOffTakesNone() async {
        let unlock = FakeUnlock()
        let model = inbox(unlock: unlock)
        model.select("laptop")
        // A yard not read has no row; nor has one whose operator is another
        // user (a member's device), or that names none, whatever it sends.
        XCTAssertNil(model.state.row(.shellCards))
        // The drawer's foot says nothing of whose they are until the yard is
        // read: an operator's device cannot be told from a member's before.
        XCTAssertFalse(model.state.notOperator)
        laptop.up(loaded(operator: "alice", shellCards: "true"))
        XCTAssertNil(model.state.row(.shellCards), "a member's device is offered none")
        XCTAssertFalse(model.state.providers)
        XCTAssertTrue(model.state.notOperator, "the foot says whose they are")
        laptop.up(loaded(operator: "", shellCards: "true"))
        XCTAssertNil(model.state.row(.shellCards), "a yard with no operator has no operator's device")
        XCTAssertFalse(model.state.providers)
        XCTAssertTrue(model.state.notOperator)
        // A member's device is told no moves of it either, and sends nothing.
        laptop.up(loaded(operator: "alice"))
        laptop.event(event(152, "setting_changed", "alice", ["key": .string("shell_cards"), "value": .string("true")]))
        XCTAssertNil(model.state.row(.shellCards))
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(laptop.switches.count, 0)
        XCTAssertEqual(unlock.reasons, [])

        // The operator's device: off where the yard says false, and where a
        // yard from before the key says nothing.
        laptop.up(loaded(operator: "jo", shellCards: "false"))
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))
        XCTAssertTrue(model.state.providers)
        XCTAssertFalse(model.state.notOperator, "the operator's foot has the entries, not the line")
        laptop.up(loaded(operator: "jo"))
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))
        laptop.up(loaded(operator: "jo", shellCards: "false"))

        // A failed prompt sends nothing, says nothing and leaves it off.
        unlock.promptResults = [false]
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(unlock.reasons, ["turn on shell cards in laptop"])
        XCTAssertEqual(laptop.switches.count, 0)
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))

        // A phone with no screen lock cannot pass one: nothing is asked or
        // sent, and the row says why.
        unlock.gateValue = .typeBack
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(unlock.reasons.count, 1)
        XCTAssertEqual(laptop.switches.count, 0)
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false, said: SettingSwitch.shellCards.noLock))
        unlock.gateValue = .prompt

        // A passed prompt sends once, with weighed, and the row stands on
        // as the yard answered, before its event is heard.
        unlock.promptResults = [true]
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(unlock.reasons.count, 2)
        XCTAssertEqual(laptop.switches.map { $0.0 }, ["shell_cards"])
        XCTAssertEqual(laptop.switches.map { $0.1 }, [true])
        XCTAssertEqual(laptop.switches.map { $0.2 }, [true])
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: true))
        // On already: nothing more is sent, and nothing asked.
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(laptop.switches.count, 1)
        XCTAssertEqual(unlock.reasons.count, 2)

        // Off goes at once: no prompt, and no weighed.
        await model.turn(.shellCards, on: false)
        XCTAssertEqual(unlock.reasons.count, 2)
        XCTAssertEqual(laptop.switches.map { $0.1 }, [true, false])
        XCTAssertEqual(laptop.switches.map { $0.2 }, [true, false])
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))
        await model.turn(.shellCards, on: false)
        XCTAssertEqual(laptop.switches.count, 2, "off is not sent again")

        // It moves where the yard says it moved, on its machine or from
        // another device, and an event that carries no value moves nothing.
        laptop.event(event(153, "setting_changed", "jo", ["key": .string("shell_cards"), "value": .string("true")]))
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: true))
        laptop.event(event(154, "setting_changed", "jo", ["key": .string("shell_cards")]))
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: true))
        laptop.event(event(155, "setting_changed", "jo", ["key": .string("max_sessions"), "value": .string("false")]))
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: true))
        laptop.event(event(156, "setting_changed", "jo", ["key": .string("shell_cards"), "value": .string("false")]))
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))
        // Another yard's row is its own.
        home.up(loaded(operator: "jo", shellCards: "true"))
        model.select("")
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: true))
        model.select("laptop")
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))

        await exerciseTheSwitchesUnderShellCards()
    }

    // A refused change is said under the row in the yard's words, and for a
    // yard from before the call in footplate's, with the command that turns
    // it on on the yard's machine; the switch stays where it stood, and the
    // next try goes out again. While a change is underway the row says so,
    // and a second press is none.
    func testAShellCardsChangeTheYardRefusesIsSaidUnderTheRowAndTheSwitchStays() async {
        let unlock = FakeUnlock()
        let model = inbox(unlock: unlock)
        model.select("laptop")
        laptop.up(loaded(operator: "jo", shellCards: "false"))

        laptop.switchRefuse = .refused(code: "error", message: "no such method SetSwitch")
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(laptop.switches.count, 1, "the call went out once, with the unlock passed")
        XCTAssertEqual(
            model.state.row(.shellCards),
            SwitchRow(
                of: .shellCards, on: false,
                said: "this yard is from before the switch: turn it on on the yard's machine with yardr settings set shell_cards true"
            )
        )

        // Any other refusal is the yard's own words, and a try again clears
        // what was said before.
        laptop.switchRefuse = .refused(code: "error", message: "only the operator turns this on")
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(laptop.switches.count, 2)
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false, said: "only the operator turns this on"))
        // A yard that is not reached says so as every refusal does.
        laptop.switchRefuse = .away
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false, said: "The yard is away: the edge cannot reach it."))
        // And one that is on stays on where turning it off is refused.
        laptop.switchRefuse = nil
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: true))
        laptop.switchRefuse = .refused(code: "error", message: "only the operator turns this off")
        await model.turn(.shellCards, on: false)
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: true, said: "only the operator turns this off"))
        // What was said stays with its yard, not another's.
        home.up(loaded(operator: "jo", shellCards: "false"))
        model.select("")
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))
        model.select("laptop")

        // While the unlock stands the row is turning, and a press is none.
        laptop.switchRefuse = nil
        await model.turn(.shellCards, on: false)
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false))
        let before = laptop.switches.count
        unlock.holdNextPrompt = true
        let turning = Task { await model.turn(.shellCards, on: true) }
        await unlock.waitForPrompt()
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: false, turning: true))
        await model.turn(.shellCards, on: true)
        XCTAssertEqual(laptop.switches.count, before, "a second press while it stands is none")
        XCTAssertEqual(Array(unlock.reasons.suffix(1)), ["turn on shell cards in laptop"])
        await unlock.resumePrompt(true)
        await turning.value
        XCTAssertEqual(laptop.switches.count, before + 1)
        XCTAssertEqual(model.state.row(.shellCards), SwitchRow(of: .shellCards, on: true))
    }

    // These steps extend the Shell cards row test above with the two rows
    // under it: each reads its own on value, General cards takes the unlock
    // as Shell cards does, and Upgrade notices takes none either way.
    private func exerciseTheSwitchesUnderShellCards() async {
        // This shared step used to be a separate test with a fresh follower.
        laptop.switches.removeAll()
        let unlock = FakeUnlock()
        let model = inbox(unlock: unlock)
        model.select("laptop")
        func on() -> [SettingSwitch: Bool] {
            Dictionary(uniqueKeysWithValues: model.state.switches.map { ($0.of, $0.on) })
        }

        // A yard that tells neither key is from before them and has neither
        // row, whatever its stream says; and a member's device has none.
        laptop.up(loaded(operator: "jo", shellCards: "true"))
        laptop.event(event(152, "setting_changed", "jo", ["key": .string("general_cards"), "value": .string("true")]))
        XCTAssertEqual(on(), [.shellCards: true])
        await model.turn(.generalCards, on: true)
        await model.turn(.upgradeNotices, on: true)
        laptop.up(loaded(operator: "alice", shellCards: "true", generalCards: "true", autoUpgrade: "notify"))
        laptop.event(event(152, "setting_changed", "alice", ["key": .string("auto_upgrade"), "value": .string("notify")]))
        XCTAssertEqual(model.state.switches, [])
        XCTAssertTrue(model.state.notOperator)
        await model.turn(.upgradeNotices, on: false)
        XCTAssertEqual(laptop.switches.count, 0)

        // Each reads its own on value, and stands in the drawer's order.
        for (general, upgrade, stands) in [
            ("true", "off", [true, false]), ("false", "notify", [false, true]), ("notify", "true", [false, false]),
        ] {
            laptop.up(loaded(operator: "jo", shellCards: "false", generalCards: general, autoUpgrade: upgrade))
            XCTAssertEqual(model.state.switches.map(\.of), [.shellCards, .generalCards, .upgradeNotices])
            XCTAssertEqual(model.state.switches.map(\.on), [false] + stands, "\(general), \(upgrade)")
        }

        // General cards on: nothing goes on a cancelled unlock, nor on a phone
        // with no screen lock, which is said of this switch by its name.
        unlock.promptResults = [false, true]
        await model.turn(.generalCards, on: true)
        XCTAssertEqual(unlock.reasons, ["turn on general cards in laptop"])
        XCTAssertEqual(model.state.row(.generalCards), SwitchRow(of: .generalCards, on: false))
        unlock.gateValue = .typeBack
        await model.turn(.generalCards, on: true)
        XCTAssertEqual(
            model.state.row(.generalCards)?.said,
            "This phone has no screen lock, and turning general cards on takes its unlock: set a passcode in Settings first."
        )
        XCTAssertNil(model.state.row(.shellCards)?.said, "what was said stands under its own switch")
        XCTAssertEqual(laptop.switches.count, 0)

        // Upgrade notices goes at once both ways, on such a phone too, with no
        // weighed, and leaves what General cards said.
        await model.turn(.upgradeNotices, on: true)
        XCTAssertEqual(model.state.row(.upgradeNotices), SwitchRow(of: .upgradeNotices, on: true))
        await model.turn(.upgradeNotices, on: false)
        XCTAssertEqual(model.state.row(.upgradeNotices), SwitchRow(of: .upgradeNotices, on: false))
        XCTAssertEqual(laptop.switches.map { $0.0 }, ["auto_upgrade", "auto_upgrade"])
        XCTAssertEqual(laptop.switches.map { $0.1 }, [true, false])
        XCTAssertEqual(laptop.switches.map { $0.2 }, [false, false])
        XCTAssertEqual(unlock.reasons.count, 1)
        XCTAssertNotNil(model.state.row(.generalCards)?.said)

        // A passed unlock sends General cards on with weighed; another switch
        // turns while that unlock stands. Off takes no unlock.
        unlock.gateValue = .prompt
        unlock.holdNextPrompt = true
        let turning = Task { await model.turn(.generalCards, on: true) }
        await unlock.waitForPrompt()
        XCTAssertEqual(model.state.row(.generalCards), SwitchRow(of: .generalCards, on: false, turning: true))
        XCTAssertNil(model.state.row(.upgradeNotices)?.turning)
        await model.turn(.upgradeNotices, on: true)
        XCTAssertEqual(laptop.switches.count, 3)
        await unlock.resumePrompt(true)
        await turning.value
        XCTAssertEqual(laptop.switches.last?.0, "general_cards")
        XCTAssertEqual(laptop.switches.last?.2, true)
        XCTAssertEqual(on(), [.shellCards: false, .generalCards: true, .upgradeNotices: true])
        await model.turn(.generalCards, on: false)
        XCTAssertEqual(laptop.switches.last?.2, false)
        XCTAssertEqual(unlock.reasons.count, 2)

        // The stream moves each by the setting's own value.
        for (seq, key, value, stands) in [
            (153, "auto_upgrade", "off", [false, false, false]), (154, "auto_upgrade", "notify", [false, false, true]),
            (155, "general_cards", "true", [false, true, true]), (156, "general_cards", "false", [false, false, true]),
        ] as [(Int64, String, String, [Bool])] {
            laptop.event(event(seq, "setting_changed", "jo", ["key": .string(key), "value": .string(value)]))
            XCTAssertEqual(model.state.switches.map(\.on), stands, "\(key) \(value)")
        }
    }

    func testProvidersListLostStateOpenCardAndRefusal() async throws {
        let model = inbox()
        model.select("laptop")
        laptop.up(loaded(operator: "jo", shellCards: "false"))
        laptop.providersAnswer = ProvidersBoard(kinds: [
            ProviderKind(kind: "claude", label: "Claude", installed: true, ways: ["Claude subscription"], signedIn: "account"),
            ProviderKind(kind: "codex", label: "Codex", installed: true, ways: ["ChatGPT"], signedIn: ""),
            ProviderKind(kind: "pi", label: "Pi", installed: true, ways: ["Browser"], signedIn: ""),
            ProviderKind(kind: "kimi", label: "Kimi", installed: false),
        ])
        laptop.providerStatusAnswer = ProviderStatusBoard(signedOut: [SignedOutKind(kind: "codex")], limits: [
            ProviderLimits(source: "aiquokka", provider: "claude", login: "ambient", windows: [UsageWindow(label: "5h", usedPercent: 46)]),
            ProviderLimits(source: "aiquokka", provider: "claude", login: "env:7c1a44d0", windows: [UsageWindow(label: "weekly", usedPercent: 12)]),
        ])

        let providers = model.providersModel
        providers.open()
        let state = await waitFor("provider rows", state: { providers.state }) { $0.rows?.count == 4 }
        XCTAssertEqual(state.rows?[0].word, .signedIn)
        XCTAssertEqual(state.rows?[1].word, .lost)
        XCTAssertEqual(state.rows?[1].action, .signInAgain)
        XCTAssertEqual(state.rows?[2].word, .notSignedIn)
        XCTAssertEqual(state.rows?[2].action, .signIn)
        XCTAssertEqual(state.rows?[3].word, .notInstalled)
        XCTAssertNil(state.rows?[3].action)
        // A yard that tells no accounts keeps those words, and its windows
        // stand under their providers, no login's digest among them.
        XCTAssertEqual(state.usage.map(\.title), ["claude", "claude"])
        XCTAssertEqual(state.usage.map { $0.windows.map(\.label) }, [["5h"], ["weekly"]])
        assertNoDigest(state.usage)

        laptop.providerStepAnswer = ProviderStepResult(bead: "yd-4k2m", ask: 3)
        nav.providersShown = true
        providers.signIn(state.rows![0])
        _ = await waitFor("open provider card", state: { providers.state }) {
            $0.rows?[0].action == .inDecide && !nav.providersShown
        }
        XCTAssertEqual(laptop.providerStepCalls.count, 1)
        XCTAssertEqual(laptop.providerStepCalls[0].0, "claude")
        XCTAssertEqual(laptop.providerStepCalls[0].1, "sign_in")
        XCTAssertEqual(nav.decidePath.last, DecisionRoute(yard: "laptop", bead: "yd-4k2m", ask: 3))
        XCTAssertFalse(nav.providersShown, "the sheet closes so the opened card is visible")

        nav.providersShown = true
        providers.signIn(providers.state.rows![0])
        XCTAssertEqual(laptop.providerStepCalls.count, 1, "an open card is reopened, not filed again")
        XCTAssertFalse(nav.providersShown)

        providers.leave()
        providers.open()
        let reopened = await waitFor("reopened provider rows", state: { providers.state }) { $0.rows?.count == 4 }
        XCTAssertEqual(reopened.rows?.first { $0.kind == "claude" }?.action, .inDecide)

        laptop.providerStepAnswer = ProviderStepResult(bead: "yd-5p7q", ask: 4)
        nav.providersShown = true
        providers.signIn(reopened.rows!.first { $0.kind == "pi" }!)
        _ = await waitFor("new sign-in card", state: { providers.state }) {
            $0.rows?.first { $0.kind == "pi" }?.action == .inDecide && !nav.providersShown
        }
        XCTAssertEqual(laptop.providerStepCalls.count, 2)
        XCTAssertEqual(laptop.providerStepCalls[1].0, "pi")
        XCTAssertEqual(laptop.providerStepCalls[1].1, "sign_in")
        XCTAssertFalse(nav.providersShown)

        laptop.asksAgain = Asks(open: [], decided: [
            DecidedAsk(bead: "yd-4k2m", ask: 3, state: "answered"),
            DecidedAsk(bead: "yd-5p7q", ask: 4, state: "answered"),
        ])
        await mailroom.fetchWhole("laptop")
        XCTAssertEqual(providers.state.rows?.first { $0.kind == "claude" }?.action, .signInAgain)
        XCTAssertEqual(providers.state.rows?.first { $0.kind == "pi" }?.action, .signIn)

        laptop.providerStepRefuse = .refused(code: "error", message: "Claude sign-in needs the yard's current login.")
        providers.signIn(ProviderRow(kind: "codex", label: "Codex", action: .signInAgain))
        let refused = await waitFor("provider refusal", state: { providers.state }) {
            $0.rows?.first { $0.kind == "codex" }?.refusal != nil
        }
        XCTAssertEqual(
            refused.rows?.first { $0.kind == "codex" }?.refusal,
            "Claude sign-in needs the yard's current login."
        )

        laptop.providerStatusRefuse = .refused(code: "error", message: "Provider status is not available.")
        await providers.refresh()
        // A refusal stands in its own part, and the other part is drawn.
        XCTAssertEqual(providers.state.usageError, "Provider status is not available.")
        XCTAssertNil(providers.state.error)
        XCTAssertEqual(providers.state.rows?.count, 4)
        XCTAssertEqual(providers.state.usage, [])
        laptop.providerStatusRefuse = nil

        // A yard that tells its accounts words the rows by them, not by
        // `signed_out`: the harness's own login, else the yard's key file.
        func account(
            _ kind: String, _ way: String, _ signedIn: String, _ name: String,
            login: String = "ambient", provider: String = "claude", label: String = "Anthropic"
        ) -> ProviderAccount {
            ProviderAccount(
                provider: provider, label: label, kind: kind, login: login, name: name,
                way: way, signedIn: signedIn, sources: ["aiquokka"]
            )
        }
        let accounts = ProvidersBoard(
            kinds: laptop.providersAnswer.kinds + [
                ProviderKind(kind: "grok", label: "Grok", installed: true, ways: ["Browser"]),
                // Signed in, as the yard says it, with no account to speak for it.
                ProviderKind(kind: "amp", label: "Amp", installed: true, ways: ["Browser"], signedIn: "login"),
            ],
            accounts: [
                account("claude", "program", "yes", "jo@example.com"),
                account("claude", "env_file", "lost", "env file of nightshift", login: "env:7c1a44d0"),
                account("claude", "key", "lost", "your key"),
                account("codex", "program", "lost", "your sign-in", provider: "codex", label: "OpenAI"),
                account("pi", "key", "yes", "your key", provider: "pi", label: "Pi"),
                account("kimi", "program", "lost", "your sign-in", provider: "kimi", label: "Moonshot"),
            ]
        )
        laptop.providersAnswer = accounts
        laptop.providerStatusAnswer.signedOut = [SignedOutKind(kind: "claude")]
        laptop.providerStatusAnswer.limits.append(
            ProviderLimits(source: "aiquokka", provider: "moonshot", login: "ambient", windows: [UsageWindow(label: "5h")])
        )
        await providers.refresh()
        XCTAssertEqual(providers.state.rows?.map(\.word), [.signedIn, .lost, .signedIn, .notInstalled, nil, nil])
        XCTAssertEqual(providers.state.rows?.map(\.action), [.signInAgain, .signInAgain, .signInAgain, nil, .signIn, .signInAgain])
        XCTAssertEqual(providers.state.usage.map(\.title), [
            "Anthropic · jo@example.com", "Anthropic · env file of nightshift", "Anthropic · your key",
            "OpenAI · your sign-in", "Pi · your key", "Moonshot · your sign-in", "moonshot",
        ])
        // An account's lost sign-in is said by its kind's row, or else by it.
        XCTAssertEqual(providers.state.usage.map(\.lost), [false, true, true, false, false, true, false])
        XCTAssertEqual(providers.state.usage[0].windows.map(\.label), ["5h"])
        XCTAssertEqual(providers.state.usage[1].windows.map(\.label), ["weekly"])
        assertNoDigest(providers.state.usage)

        // The usage does not wait for `Providers`, whose accounts it takes on
        // when they come.
        laptop.holdNextProviders = true
        let listing = Task { await providers.refresh() }
        let usageFirst = await waitFor("usage before the list", state: { providers.state }) { $0.reading && !$0.usageReading }
        XCTAssertTrue(laptop.providersHeld)
        XCTAssertNil(usageFirst.rows)
        XCTAssertEqual(usageFirst.usage.map(\.title), ["claude", "claude", "moonshot"])
        laptop.releaseProviders()
        await listing.value
        XCTAssertEqual(providers.state.usage.count, 7)

        // Nor do the rows wait for the usage.
        laptop.holdNextProviderStatus = true
        let reading = Task { await providers.refresh() }
        let listFirst = await waitFor("rows before the usage", state: { providers.state }) { !$0.reading && $0.usageReading }
        XCTAssertTrue(laptop.providerStatusHeld)
        XCTAssertEqual(listFirst.rows?.count, 6)
        XCTAssertEqual(listFirst.usage.map(\.windows), Array(repeating: [], count: 6))
        laptop.releaseProviderStatus()
        await reading.value
        XCTAssertFalse(providers.state.usageReading)

        // Without accounts they do: their word is `signed_out`'s.
        laptop.providersAnswer = ProvidersBoard(kinds: accounts.kinds)
        laptop.holdNextProviderStatus = true
        let listed = laptop.providerReads
        let older = Task { await providers.refresh() }
        _ = await waitFor("the list read", state: { self.laptop.providerReads }) { $0 > listed }
        XCTAssertTrue(laptop.providerStatusHeld)
        XCTAssertNil(providers.state.rows)
        XCTAssertTrue(providers.state.reading)
        laptop.releaseProviderStatus()
        await older.value
        XCTAssertEqual(providers.state.rows?.first?.word, .lost)

        // A yard with neither call is said so, and nothing else.
        laptop.providersRefuse = .refused(code: "error", message: "no such method Providers")
        await providers.refresh()
        XCTAssertNil(providers.state.rows)
        XCTAssertNil(providers.state.error)
        XCTAssertFalse(providers.state.usage.isEmpty, "the usage stands where only the list is missing")
        laptop.providerStatusRefuse = .refused(code: "error", message: "no such method ProviderStatus")
        await providers.refresh()
        XCTAssertEqual(providers.state, ProvidersState())
    }

    func testAMemberYardTheOwnerRemovedLeavesWithOneSentence() async throws {
        let sentence = removedWords(owner: "alice", yard: "lab")
        XCTAssertEqual(sentence, "alice removed your access to lab.")
        records.keepYard(PairedYard(name: "alice/lab", yard: "lab", user: "joe", device: "phone", token: fake.token(yardName: "alice/lab")))
        records.rememberConversation(yard: "alice/lab", with: "yardmaster")
        records.rememberConversation(yard: "", with: "signalman")
        nav.decidePath = [DecisionRoute(yard: "", bead: "yd-map", ask: 7)]
        let model = inbox()
        let requests = fake.requestCount

        await model.removed("alice/lab", sentence)
        // The yard has left the switch and its screens, and the other
        // yards stand; the session stays for them, and is not asked about.
        XCTAssertEqual(model.state.yards.map(\.name), ["laptop", ""])
        XCTAssertEqual(records.kept.yards.map(\.name), ["laptop", ""])
        XCTAssertNil(secret.map["yard:alice/lab"])
        XCTAssertEqual(model.state.head, "laptop · jo")
        XCTAssertEqual(records.kept.lastWith, ["": "signalman"], "what was kept for the yard that left goes with it")
        XCTAssertEqual(nav.decidePath, [DecisionRoute(yard: "", bead: "yd-map", ask: 7)])
        XCTAssertEqual(fake.requestCount, requests)
        // With the one sentence, which the person puts away.
        XCTAssertEqual(model.state.notice, sentence)
        // A second refusal from a yard that left says nothing more.
        model.dismissNotice()
        await model.removed("alice/lab", sentence)
        XCTAssertNil(model.state.notice)
        // Picking another yard puts it away too, and so does pairing one.
        await model.removed("laptop", "x")
        XCTAssertEqual(model.state.notice, "x")
        model.select("")
        XCTAssertNil(model.state.notice)
        nav.notice = "y"
        nav.didPair()
        XCTAssertNil(nav.notice)

        // Where it was the last yard, the session ends with it, as it
        // does when the last yard is forgotten, and the Pair screen says
        // the sentence where the tabs were.
        let lone = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        let session = fake.session()
        lone.keepSession(account: fake.email, session: session)
        lone.keepYard(PairedYard(name: "alice/lab", yard: "lab", user: "joe", device: "phone", token: fake.token(yardName: "alice/lab")))
        let loneNav = Nav()
        let lonePairer = Pairer(edge: try fake.edge(), records: lone)
        let loneModel = InboxModel(pairer: lonePairer, records: lone, followers: { [:] }, mailroom: Mailroom(), nav: loneNav)
        let pair = PairModel(pairer: lonePairer, records: lone, nav: loneNav)
        let before = fake.requestCount
        await loneModel.removed("alice/lab", sentence)
        XCTAssertEqual(lone.kept, Kept())
        let sent = Array(fake.allRequests[before...])
        XCTAssertEqual(sent.map(\.path), ["/kratos/self-service/logout/api"])
        XCTAssertEqual(sent.first?.bodyObject()["session_token"] as? String, session)
        XCTAssertEqual(pair.notice, sentence)
        pair.dismissNotice()
        XCTAssertNil(pair.notice)
    }

    func testSelectionSurvivesARestartOfTheModel() async {
        inbox().select("laptop")
        // The process again: the records read anew from the same
        // shelves, and a new model.
        let again = inbox(records: makeRecords())
        XCTAssertEqual(again.state.head, "laptop · jo")
        XCTAssertTrue(again.state.yards.first { $0.name == "laptop" }!.selected)

        // So does the name the person gave a yard: the head line, the
        // switch's rows and the sentences that name the yard call it so.
        again.rename("Back shed")
        let renamed = inbox(records: makeRecords())
        let state = renamed.state
        XCTAssertEqual(state.head, "Back shed · jo")
        XCTAssertEqual(state.yards.first { $0.name == "laptop" }?.title, "Back shed")
        XCTAssertEqual(state.yards.first { $0.name == "" }?.title, "south")
        XCTAssertEqual(state.nothing, "Nothing from Back shed yet")
        XCTAssertEqual(
            renamed.forgetting(),
            "footplate forgets Back shed. The device stays at the yard until its operator runs yardr user device rm jo pixel"
        )
    }

    func testCrewEventChangesTheStateWord() async {
        home.up(loaded())
        let model = inbox()
        _ = await waitFor("the rows", state: { model.state }) { !$0.rows.isEmpty }
        home.event(event(158, "crew_status", "", ["crew": .string("relief"), "status": .string("working")]))
        _ = await waitFor("relief working", state: { model.state }) {
            $0.rows.first { $0.name == "relief" }?.state == "working"
        }
        // One that says less than what changed reads the crew again.
        home.crewAgain = [CrewMember(name: "relief", enabled: true, state: "stopped", status: "", loginScreen: false)]
        home.holdNextCrewRead = true
        home.event(event(159, "crew_stopped", "", ["crew": .string("relief")]))
        _ = await waitFor("the crew reread", state: { self.home.crewReadCount }) { $0 == 1 }

        // A read from a follower removed while it was waiting cannot
        // overwrite a replacement yard with the same edge name.
        let replacement = FakeFollowed()
        var replacementLoaded = loaded()
        replacementLoaded.crew = replacementLoaded.crew.map { member in
            member.name == "relief"
                ? CrewMember(name: member.name, enabled: member.enabled, state: member.state, status: "working", loginScreen: member.loginScreen)
                : member
        }
        replacement.up(replacementLoaded)
        mailroom.setFollowers(["": replacement, "laptop": laptop])
        home.releaseCrewRead()
        _ = await waitFor("the removed follower's read", state: { self.home.completedCrewReads }) { $0 == 1 }
        for _ in 0..<3 { await Task.yield() }
        XCTAssertEqual(mailroom.boards[""]?.stateOf("relief"), "working")
    }

    /// The line under a crew member's conversation follows the status the
    /// yard serves (footplate-ios-rpk6): working, counted from the first
    /// sight of it and kept while it stays, blocked, and nothing for any
    /// other state, for anyone who is no crew member, before the first page
    /// is read, while the yard is away or after the app was in the back.
    func testTheLineOfWorkFollowsTheMembersStatus() async {
        home.up(loaded())
        home.holdPageCalls([1])
        let conversation = conversation()
        conversation.open(yard: "", with: "relief")
        _ = await waitFor("the page asked", state: { self.home.asked.count }) { $0 == 1 }
        let start = Date()
        home.event(event(158, "crew_status", "", ["crew": .string("relief"), "status": .string("working")]))
        _ = await waitFor("relief working", state: { conversation.state }) { $0.state == "working" }
        XCTAssertNil(conversation.state.work, "not ahead of the letters")
        home.releasePageCall(1)
        let working = await waitFor("the line", state: { conversation.state }) { $0.work != nil }
        guard case .working(let since) = working.work else { return XCTFail("no count: \(String(describing: working.work))") }
        XCTAssertGreaterThanOrEqual(since, start)

        // Said again, or moved by anything else: the same count goes on.
        home.event(event(159, "crew_status", "", ["crew": .string("relief"), "status": .string("working")]))
        home.event(event(160, "mail", "relief", ["to": .string("jo"), "text": .string("Nearly there."), "to_user": .bool(true)]))
        _ = await waitFor("the letter", state: { conversation.state }) { $0.letters.count == 1 }
        XCTAssertEqual(conversation.state.work, .working(since: since))

        // Blocked stands still; idle, unknown and no status at all say
        // nothing, and working again counts from anew.
        var seq: Int64 = 160
        func status(_ said: String) {
            seq += 1
            home.event(event(seq, "crew_status", "", ["crew": .string("relief"), "status": .string(said)]))
        }
        status("blocked")
        _ = await waitFor("blocked", state: { conversation.state }) { $0.work == .blocked }
        for said in ["idle", "unknown", ""] {
            status("working")
            _ = await waitFor("working before \(said)", state: { conversation.state }) { $0.work != nil }
            status(said)
            _ = await waitFor("nothing for \(said)", state: { conversation.state }) { $0.work == nil }
        }
        status("working")
        let again = await waitFor("working again", state: { conversation.state }) { $0.work != nil }
        guard case .working(let later) = again.work else { return XCTFail("no count") }
        XCTAssertGreaterThan(later, since)

        // A yard that is away says nothing, and one heard again counts anew.
        home.state.status = .down(words: "The yard is away", short: "away")
        _ = await waitFor("away", state: { conversation.state }) { $0.work == nil }
        home.state.status = .up
        _ = await waitFor("heard again", state: { conversation.state }) { $0.work != nil }

        // The app in the back follows nothing, so no count goes over it.
        mailroom.forgetWork()
        XCTAssertNil(conversation.state.work)
        status("working")
        _ = await waitFor("seen again", state: { conversation.state }) { $0.work != nil }

        // A stopped member says nothing, nor does one at a login screen.
        var stopped = loaded(head: 302)
        stopped.crew = [
            CrewMember(name: "relief", enabled: true, state: "stopped", status: "working"),
            CrewMember(name: "signalman", enabled: true, state: "running", status: "working", loginScreen: true),
        ]
        home.up(stopped)
        _ = await waitFor("stopped", state: { conversation.state }) { $0.work == nil }
        for name in ["signalman", "jo"] {
            conversation.open(yard: "", with: name)
            _ = await waitFor("the page of \(name)", state: { conversation.state }) { !$0.reading }
            XCTAssertNil(conversation.state.work, name)
        }
        conversation.leave()
    }

    func testFilesInALetterAreRowsOfTheirNameAndSize() async {
        home.up(loaded())
        let notes = BlobRef(hash: String(repeating: "bb", count: 32), kind: "text/plain", bytes: 4, name: "notes.txt")
        let pdf = BlobRef(hash: String(repeating: "dd", count: 32), kind: "application/pdf", bytes: 900, name: "figures.pdf")
        let page = BlobRef(hash: String(repeating: "ee", count: 32), kind: "text/html", bytes: 41 * 1024, name: "")
        let video = BlobRef(hash: String(repeating: "ff", count: 32), kind: "video/mp4", bytes: 2_990_000, name: "signal.mp4")
        let bare = BlobRef(hash: String(repeating: "99", count: 32), kind: "application/octet-stream", bytes: 1, name: "")
        home.pages["yardmaster|0"] = Page(letters: [
            letter(70, "yardmaster", "jo", "Seventy.", files: [notes]),
            letter(71, "yardmaster", "jo", "Seventy-one.", files: [BlobRef(hash: String(repeating: "cc", count: 32), kind: "image/jpeg", bytes: 70, name: "gone.jpg")]),
            letter(72, "yardmaster", "jo", "Seventy-two.", files: [pdf, page, video, bare]),
        ], more: false)
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        let shown = await waitFor("the lines", state: { conversation.state }) {
            $0.letters.count >= 3 && $0.letters.first { $0.seq == 71 }?.images.first?.missed == true
        }
        let text = shown.letters.first { $0.seq == 70 }
        XCTAssertEqual(text?.files, [ShownFile(notes)])
        XCTAssertEqual(text?.files.map(\.words), ["notes.txt, 4 bytes"])
        XCTAssertTrue(text?.images.isEmpty ?? false)
        // A row is its name and its size, in the desktop's words for one;
        // where the sender gave no name, what it is.
        let several = shown.letters.first { $0.seq == 72 }
        XCTAssertEqual(several?.files.map(\.words), [
            "figures.pdf, 900 bytes", "Page, 41 KiB", "signal.mp4, 2.9 MiB", "File, 1 byte",
        ])
        XCTAssertEqual(several?.files.map(\.hash), [pdf.hash, page.hash, video.hash, bare.hash])
        XCTAssertEqual(several?.files.map(\.kind), ["application/pdf", "text/html", "video/mp4", "application/octet-stream"])
        let sizes: [Int64] = [900, 41 * 1024, 2_990_000, 1]
        XCTAssertEqual(several?.files.map(\.bytes), sizes)
        XCTAssertTrue(several?.files.allSatisfy { $0.state == nil && $0.savable } ?? false)
        // An image is drawn, not lined: the yard holds it no more,
        // so it stands missed with its name.
        let missed = shown.letters.first { $0.seq == 71 }
        XCTAssertEqual(missed?.files, [])
        XCTAssertEqual(missed?.images.first?.name, "gone.jpg")
        XCTAssertEqual(missed?.images.first?.missed, true)
        XCTAssertNil(missed?.images.first?.bytes)
        XCTAssertEqual(home.blobAsked, [String(repeating: "cc", count: 32)])
        // Opened again, what was missed is asked for again.
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitFor("the missed picture asked again", state: { conversation.state }) {
            $0.letters.first { $0.seq == 71 }?.images.first?.missed == true && home.blobAsked.count == 2
        }
        XCTAssertEqual(home.blobAsked, [String(repeating: "cc", count: 32), String(repeating: "cc", count: 32)])
        conversation.leave()
    }

    func testImageFileIsDrawnUnderItsLetterAndOpensFull() async throws {
        home.up(loaded())
        let bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3])
        let hash = sha256Hex(bytes)
        // The person's own letter carries one picture twice; another letter
        // one the yard no longer holds, and one after it.
        let own = testPNG(2)
        let last = testPNG(3)
        let gone = String(repeating: "cc", count: 32)
        home.blobs[hash] = bytes
        home.blobs[sha256Hex(own)] = own
        home.blobs[sha256Hex(last)] = last
        func picture(_ hash: String, _ name: String) -> BlobRef {
            BlobRef(hash: hash, kind: "image/png", bytes: 9, name: name)
        }
        home.pages["yardmaster|0"] = Page(letters: [
            letter(70, "yardmaster", "jo", "Seventy.", files: [picture(hash, "shed.png")]),
            letter(71, "jo", "yardmaster", "Twice.", files: [picture(sha256Hex(own), "one.png"), picture(sha256Hex(own), "again.png")]),
            letter(72, "yardmaster", "jo", "Gone, then here.", files: [picture(gone, "gone.png"), picture(sha256Hex(last), "last.png")]),
        ], more: false)
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        let shown = await waitFor("the pictures", state: { conversation.state }) {
            $0.pictures.count == 5 && $0.pictures.allSatisfy { $0.image.bytes != nil || $0.image.missed }
        }
        let image = shown.letters.first { $0.seq == 70 }?.images.first
        XCTAssertEqual(image?.hash, hash)
        XCTAssertEqual(image?.name, "shed.png")
        XCTAssertEqual(image?.bytes, bytes)
        XCTAssertEqual(image?.missed, false)
        XCTAssertEqual(shown.letters.first { $0.seq == 70 }?.files, [])
        // The viewer's list: the letters' pictures in the order they stand,
        // each by its letter and place, a missed one keeping its place; the
        // sender under theirs, the time alone under the person's own.
        XCTAssertEqual(shown.pictures.map(\.id), ["70 0", "71 0", "71 1", "72 0", "72 1"])
        XCTAssertEqual(shown.pictures.map(\.image.name), ["shed.png", "one.png", "again.png", "gone.png", "last.png"])
        XCTAssertEqual(shown.pictures.map(\.image.bytes), [bytes, own, own, nil, last])
        XCTAssertEqual(shown.pictures.map(\.image.missed), [false, false, false, true, false])
        XCTAssertEqual(shown.pictures.map(\.author), ["yardmaster", "", "", "yardmaster", "yardmaster"])
        let times = try [70, 71, 71, 72, 72].map { seq in try XCTUnwrap(shown.letters.first { $0.seq == seq }).time }
        XCTAssertEqual(shown.pictures.map(\.at), times)
        XCTAssertFalse(times.contains(""))
        XCTAssertNil(shown.shownPicture)
        XCTAssertEqual(Set(home.blobAsked), [hash, sha256Hex(own), gone, sha256Hex(last)])
        XCTAssertEqual(home.blobAsked.count, 4)

        conversation.openPicture("71 1")
        XCTAssertEqual(conversation.state.shownPicture, "71 1")
        // A letter that comes meanwhile joins at the end, and the one shown stays.
        home.event(event(160, "mail", "yardmaster", [
            "to": .string("jo"), "to_user": .bool(true), "text": .string("Another."),
            "files": .array([.object(["hash": .string(hash), "type": .string("image/png"), "name": .string("later.png")])]),
        ]))
        let more = await waitFor("the letter that came", state: { conversation.state }) { $0.pictures.count == 6 }
        XCTAssertEqual(more.pictures.prefix(5).map(\.id), ["70 0", "71 0", "71 1", "72 0", "72 1"])
        XCTAssertEqual(more.pictures.last?.id, "160 0")
        XCTAssertEqual(more.shownPicture, "71 1")

        conversation.closePicture()
        XCTAssertNil(conversation.state.shownPicture)
        // One no letter carries opens nothing.
        conversation.openPicture("71 2")
        conversation.openPicture("99 0")
        XCTAssertNil(conversation.state.shownPicture)
        // Opened again, a picture is here without asking the yard; only what
        // was missed is asked for again.
        conversation.openPicture("70 0")
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertNil(conversation.state.shownPicture, "leaving shuts the picture")
        _ = await waitFor("the pictures again", state: { conversation.state }) {
            $0.letters.first { $0.seq == 70 }?.images.first?.bytes != nil && home.blobAsked.count == 5
        }
        XCTAssertEqual(home.blobAsked.filter { $0 == gone }.count, 2)
        conversation.leave()
    }

    func testPickedPicturesAreSentWithTheLetterInOneMailAndDrawnAtOnce() async {
        let (shed, yard, signal) = (testJPEG(1), testJPEG(2), testJPEG(3))
        home.up(loaded())
        home.pages["yardmaster|0"] = Page(letters: [letter(13, "yardmaster", "jo", "Thirteen.")], more: false)
        // The shrink answers each pick's own JPEG, told by its last byte.
        let conversation = conversation(shrink: { testJPEG($0.last ?? 0) })
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitFor("the page", state: { conversation.state }) { !$0.letters.isEmpty }
        for number in 1...3 {
            conversation.attach(bytes: testPNG(UInt8(number)), name: "photo \(number)", yard: "", with: "yardmaster")
        }
        let picked = await waitFor("three pictures picked", state: { conversation.state }) { $0.attached.count == 3 }
        // Shrunk, renamed for the JPEG each became, and in the order picked.
        XCTAssertEqual(picked.attached.map(\.bytes), [shed, yard, signal])
        XCTAssertEqual(picked.attached.map(\.name), ["photo 1.jpg", "photo 2.jpg", "photo 3.jpg"])
        // Each is taken back by itself: the middle one goes, the others stay.
        conversation.removeAttach(id: picked.attached[1].id)
        XCTAssertEqual(conversation.state.attached.map(\.bytes), [shed, signal])
        conversation.draft("The yard, painted.")
        await conversation.send()
        // One blob a picture put first, in the row's order, then one mail
        // naming both hashes.
        XCTAssertEqual(home.put, [shed, signal])
        XCTAssertEqual(home.sent.map { "\($0.0)|\($0.1)" }, ["yardmaster|The yard, painted."])
        XCTAssertEqual(home.sentFiles, [[
            MailFile(hash: sha256Hex(shed), name: "photo 1.jpg"),
            MailFile(hash: sha256Hex(signal), name: "photo 3.jpg"),
        ]])
        _ = await waitFor("the field emptied", state: { conversation.state }) {
            $0.attached.isEmpty && $0.draft.isEmpty && !$0.sending
        }
        // A same-words letter from another device without these pictures is
        // not the letter that answered this send.
        home.event(event(169, "mail", "jo", ["to": .string("yardmaster"), "text": .string("The yard, painted.")]))
        XCTAssertEqual(conversation.sentLetters, [])
        // The letter arrives with its files: drawn at once, from the kept
        // bytes, with nothing asked of the yard.
        home.pages["yardmaster|0"] = Page(letters: [
            letter(170, "jo", "yardmaster", "The yard, painted.", files: [
                BlobRef(hash: sha256Hex(shed), kind: "image/jpeg", bytes: Int64(shed.count), name: "photo 1.jpg"),
                BlobRef(hash: sha256Hex(signal), kind: "image/jpeg", bytes: Int64(signal.count), name: "photo 3.jpg"),
            ]),
        ], more: false)
        home.up(loaded(head: 170))
        let shown = await waitFor("the pictures drawn", state: { conversation.state }) {
            $0.letters.first { $0.seq == 170 }?.images.count == 2
                && $0.letters.first { $0.seq == 170 }?.images.allSatisfy { $0.bytes != nil } == true
        }
        XCTAssertEqual(shown.letters.first { $0.seq == 170 }?.images.map(\.bytes), [shed, signal])
        XCTAssertTrue(home.blobAsked.isEmpty)
        XCTAssertEqual(conversation.sentLetters, [170])
        conversation.leave()

        // A Photos read that finishes after leaving and reopening the same
        // conversation belongs to the old visit, despite the same names.
        conversation.open(yard: "", with: "yardmaster")
        let oldVisit = conversation.attachmentVisit(yard: "", with: "yardmaster")!
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        let late = conversation.attach(bytes: testPNG(1), name: "photo 1", yard: "", with: "yardmaster", visit: oldVisit)
        XCTAssertNil(late)
        XCTAssertTrue(conversation.state.attached.isEmpty)
        conversation.leave()

        // A late read also cannot move to a different conversation.
        conversation.open(yard: "", with: "signalman")
        XCTAssertNil(conversation.attach(bytes: testPNG(1), name: "photo 1", yard: "", with: "yardmaster"))
        XCTAssertTrue(conversation.state.attached.isEmpty)
        conversation.leave()
    }

    func testPicturesAloneAreSentWithEmptyText() async {
        let pictures = [testJPEG(1), testJPEG(2), testJPEG(3)]
        home.up(loaded())
        home.pages["yardmaster|0"] = Page(letters: [letter(13, "yardmaster", "jo", "Thirteen.")], more: false)
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        _ = await waitFor("the page", state: { conversation.state }) { !$0.letters.isEmpty }
        for (number, bytes) in pictures.enumerated() {
            conversation.attach(bytes: bytes, name: "photo \(number + 1)", yard: "", with: "yardmaster")
        }
        _ = await waitFor("the pictures picked", state: { conversation.state }) { $0.attached.count == 3 }
        await conversation.send()
        // The three go as one letter with no words.
        XCTAssertEqual(home.put, pictures)
        XCTAssertEqual(home.sent.map { "\($0.0)|\($0.1)" }, ["yardmaster|"])
        XCTAssertEqual(home.sentFiles, [pictures.enumerated().map { MailFile(hash: sha256Hex($1), name: "photo \($0 + 1).jpg") }])
        XCTAssertTrue(conversation.state.attached.isEmpty)
        conversation.leave()
    }

    func testPictureThePhoneCannotReadSaysSoAndTheRestStand() async {
        let (good, other, unshrinkable) = (testJPEG(1), testJPEG(2), testJPEG(9))
        home.up(loaded())
        // A shrink that fails for the one picture it cannot read.
        let conversation = conversation(shrink: { $0 == unshrinkable ? nil : $0 })
        conversation.open(yard: "", with: "yardmaster")
        conversation.attach(bytes: unshrinkable, name: "yard.png", yard: "", with: "yardmaster")
        let state = await waitFor("the refusal", state: { conversation.state }) { $0.error != nil }
        XCTAssertEqual(state.error, "The phone cannot read yard.jpg.")
        XCTAssertTrue(state.attached.isEmpty)
        XCTAssertEqual(state.attaching, 0)

        // In a batch the library would not read one (no bytes) and another
        // will not shrink: each is skipped with words naming it, and the
        // pictures picked after the first failure do not wipe its words.
        conversation.draft("")
        let visit = conversation.attachmentVisit(yard: "", with: "yardmaster")!
        XCTAssertNotNil(conversation.attach(load: { nil }, name: "photo 1", yard: "", with: "yardmaster", visit: visit))
        let unreadable = await waitFor("the library's unreadable pick", state: { conversation.state }) {
            $0.error == "The phone cannot read photo 1.jpg." && $0.attaching == 0
        }
        XCTAssertEqual(unreadable.error, "The phone cannot read photo 1.jpg.")
        conversation.attach(bytes: good, name: "photo 2", yard: "", with: "yardmaster")
        conversation.attach(bytes: other, name: "photo 3", yard: "", with: "yardmaster")
        let stands = await waitFor("the rest stand", state: { conversation.state }) { $0.attached.count == 2 }
        XCTAssertEqual(stands.attached.map(\.bytes), [good, other])
        XCTAssertEqual(stands.error, "The phone cannot read photo 1.jpg.")
        conversation.attach(bytes: unshrinkable, name: "photo 4", yard: "", with: "yardmaster")
        let skipped = await waitFor("the shrink's refusal", state: { conversation.state }) {
            $0.error == "The phone cannot read photo 4.jpg." && $0.attaching == 0
        }
        XCTAssertEqual(skipped.attached.map(\.bytes), [good, other])
        conversation.leave()
    }

    func testLetterOrPicturesThatDoNotGoSayWhyAndKeepTheDraftAndTheRowAndTheCacheClean() async {
        let (shed, yard) = (testJPEG(1), testJPEG(2))
        home.up(loaded())
        home.refuse = .away
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        conversation.draft("Land it.")
        await conversation.send()
        let state = await waitFor("the refusal", state: { conversation.state }) { $0.error != nil }
        XCTAssertEqual(state.draft, "Land it.")
        XCTAssertEqual(state.error, "The letter did not go: The yard is away: the edge cannot reach it.")
        // The same refusal keeps the one picked JPEG and says the picture
        // did not go.
        home.refuse = nil
        conversation.attach(bytes: shed, name: "yard.png", yard: "", with: "yardmaster")
        _ = await waitFor("the picture picked", state: { conversation.state }) { $0.attached.count == 1 }
        home.refuse = .away
        await conversation.send()
        let failed = await waitFor("the picture refusal", state: { conversation.state }) {
            $0.error != nil && $0.attached.count == 1 && !$0.sending
        }
        XCTAssertEqual(failed.error, "The picture did not go: The yard is away: the edge cannot reach it.")
        XCTAssertEqual(failed.attached.map(\.bytes), [shed])
        // Its tile is at rest again, with its cross.
        XCTAssertEqual(failed.tiles.map(\.busy), [false])
        XCTAssertEqual(failed.tiles.map(\.removable), [true])
        // Two pictures, refused at the upload and again at the mail, with the
        // blobs put: the row stays whole, the words are the plural's, and no
        // picture entered the cache for a letter that did not go.
        home.refuse = nil
        conversation.attach(bytes: yard, name: "photo 2", yard: "", with: "yardmaster")
        _ = await waitFor("the second picture picked", state: { conversation.state }) { $0.attached.count == 2 }
        home.refuse = .away
        await conversation.send()
        XCTAssertEqual(conversation.state.error, "The pictures did not go: The yard is away: the edge cannot reach it.")
        home.refuse = nil
        home.mailRefuse = .away
        await conversation.send()
        XCTAssertEqual(home.put, [shed, yard])
        let refused = conversation.state
        XCTAssertEqual(refused.error, "The pictures did not go: The yard is away: the edge cannot reach it.")
        XCTAssertEqual(refused.attached.map(\.bytes), [shed, yard])
        XCTAssertEqual(refused.tiles.map(\.busy), [false, false])
        XCTAssertEqual(refused.tiles.map(\.removable), [true, true])
        XCTAssertEqual(refused.draft, "Land it.")
        XCTAssertFalse(kept(shed) || kept(yard))
        // Sent at last, the pictures are kept for the letter to draw.
        home.mailRefuse = nil
        await conversation.send()
        XCTAssertEqual(home.sentFiles.last?.count, 2)
        XCTAssertTrue(kept(shed) && kept(yard))
        XCTAssertTrue(conversation.state.attached.isEmpty)
        conversation.leave()
    }

    func testSeveralPicturesKeepThePickOrderWhateverOrderTheyShrinkIn() async {
        let (first, second, third) = (testJPEG(1), testJPEG(2), testJPEG(3))
        let gate = ShrinkGate()
        home.up(loaded())
        let conversation = conversation(shrink: { bytes in await gate.hold(bytes); return bytes })
        conversation.open(yard: "", with: "yardmaster")
        let picks = [first, second, third].enumerated().map { number, bytes in
            conversation.attach(bytes: bytes, name: "photo \(number + 1)", yard: "", with: "yardmaster")!
        }
        // Every pick shrinks on its own: a tile apiece in the order picked,
        // each showing that it is being prepared, and no picture yet.
        XCTAssertEqual(conversation.state.attaching, 3)
        XCTAssertEqual(conversation.state.tiles.map(\.name), ["photo 1.jpg", "photo 2.jpg", "photo 3.jpg"])
        XCTAssertEqual(conversation.state.tiles.map(\.busy), [true, true, true])
        XCTAssertEqual(conversation.state.tiles.map(\.removable), [true, true, true])
        XCTAssertEqual(conversation.state.tiles.map(\.bytes), [nil, nil, nil])
        XCTAssertTrue(conversation.state.attached.isEmpty)
        // The last shrinks first, then the first, then the middle one; the
        // middle one lands between them, where it was picked.
        await gate.release(third)
        await picks[2].task.value
        XCTAssertEqual(conversation.state.attached.map(\.bytes), [third])
        XCTAssertEqual(conversation.state.attaching, 2)
        await gate.release(first)
        await picks[0].task.value
        XCTAssertEqual(conversation.state.attached.map(\.bytes), [first, third])
        // One left: its tile alone still says it is being prepared.
        XCTAssertEqual(conversation.state.tiles.map(\.busy), [false, true, false])
        XCTAssertEqual(conversation.state.tiles.map(\.bytes), [first, nil, third])
        await gate.release(second)
        await picks[1].task.value
        let landed = conversation.state
        XCTAssertEqual(landed.attached.map(\.bytes), [first, second, third])
        XCTAssertEqual(landed.attached.map(\.name), ["photo 1.jpg", "photo 2.jpg", "photo 3.jpg"])
        XCTAssertEqual(landed.attaching, 0)
        XCTAssertEqual(landed.tiles.map(\.busy), [false, false, false])

        // Pasted pictures keep the clipboard's order the same way, named by
        // their place in it, whatever order their shrinks end in.
        for id in landed.attached.map(\.id) { conversation.removeAttach(id: id) }
        let (fourth, fifth) = (testJPEG(4), testJPEG(5))
        let visit = conversation.attachmentVisit(yard: "", with: "yardmaster")!
        conversation.paste([{ fourth }, { fifth }], yard: "", with: "yardmaster", visit: visit)
        await gate.release(fifth)
        let half = await waitFor("the second pasted first", state: { conversation.state }) { $0.attaching == 1 }
        XCTAssertEqual(half.tiles.map(\.bytes), [nil, fifth])
        await gate.release(fourth)
        let pasted = await waitFor("the pasted pictures", state: { conversation.state }) { $0.attached.count == 2 }
        XCTAssertEqual(pasted.attached.map(\.bytes), [fourth, fifth])
        XCTAssertEqual(pasted.attached.map(\.name), ["pasted picture 1.jpg", "pasted picture 2.jpg"])
        conversation.leave()
    }

    func testAPicturePastTenIsRefusedWithWordsWhetherTheOthersShrinkOrHaveLanded() async {
        let gate = ShrinkGate()
        home.up(loaded())
        let conversation = conversation(shrink: { bytes in await gate.hold(bytes); return bytes })
        conversation.open(yard: "", with: "yardmaster")
        let picks = (1...maxAttached).map { number in
            conversation.attach(bytes: testJPEG(UInt8(number)), name: "photo \(number)", yard: "", with: "yardmaster")!
        }
        // Ten still shrinking fill the row: the eleventh, from the camera or
        // the library, is refused with words and takes no place.
        let refused = conversation.attach(bytes: testJPEG(11), name: "photo.jpg", yard: "", with: "yardmaster")
        XCTAssertNil(refused)
        XCTAssertEqual(conversation.state.error, "A letter carries at most 10 pictures.")
        XCTAssertEqual(conversation.state.attaching, 10)
        for number in 1...maxAttached { await gate.release(testJPEG(UInt8(number))) }
        for pick in picks { await pick.task.value }
        XCTAssertEqual(conversation.state.attached.count, 10)
        XCTAssertNil(conversation.attach(bytes: testJPEG(12), name: "photo.jpg", yard: "", with: "yardmaster"))
        XCTAssertEqual(conversation.state.attached.count, 10)
        // A picture taken back makes room for one more.
        conversation.removeAttach(id: conversation.state.attached[0].id)
        await gate.release(testJPEG(13))
        await conversation.attach(bytes: testJPEG(13), name: "photo.jpg", yard: "", with: "yardmaster")?.task.value
        XCTAssertEqual(conversation.state.attached.count, 10)
        XCTAssertEqual(conversation.state.attached.last?.bytes, testJPEG(13))

        // Pasted pictures count against the same ten: of three pasted into a
        // row with room for one, one joins and the words say why.
        conversation.removeAttach(id: conversation.state.attached[0].id)
        conversation.draft("")
        let visit = conversation.attachmentVisit(yard: "", with: "yardmaster")!
        let loads: [@MainActor () async -> Data?] = (14...16).map { number in { testJPEG(UInt8(number)) } }
        conversation.paste(loads, yard: "", with: "yardmaster", visit: visit)
        XCTAssertEqual(conversation.state.error, "A letter carries at most 10 pictures.")
        XCTAssertEqual(conversation.state.tiles.count, 10)
        await gate.release(testJPEG(14))
        let full = await waitFor("the pasted one", state: { conversation.state }) { $0.attaching == 0 }
        XCTAssertEqual(full.attached.count, 10)
        XCTAssertEqual(full.attached.last?.name, "pasted picture 1.jpg")
        conversation.leave()
    }

    func testAPickTakenBackWhileItShrinksNeverLandsAndNeitherDoesOneOfAConversationLeft() async {
        let (first, second, third, fourth) = (testJPEG(1), testJPEG(2), testJPEG(3), testJPEG(4))
        let gate = ShrinkGate()
        home.up(loaded())
        let conversation = conversation(shrink: { bytes in await gate.hold(bytes); return bytes })
        conversation.open(yard: "", with: "yardmaster")
        let removed = conversation.attach(bytes: first, name: "photo 1", yard: "", with: "yardmaster")!
        let stays = conversation.attach(bytes: second, name: "photo 2", yard: "", with: "yardmaster")!
        await gate.waitUntilHeld(first)
        conversation.removeAttach(id: removed.id)
        // Cancelled, and no longer counted; the other shrink goes on.
        XCTAssertTrue(removed.task.isCancelled)
        XCTAssertFalse(stays.task.isCancelled)
        XCTAssertEqual(conversation.state.attaching, 1)
        await gate.release(first)
        await removed.task.value
        let shrinkStopped = await gate.wasCancelled(first)
        XCTAssertTrue(shrinkStopped, "taking a picture back cancels its detached shrink")
        XCTAssertTrue(conversation.state.attached.isEmpty, "a pick taken back lands nowhere")
        XCTAssertEqual(conversation.state.attaching, 1)
        await gate.release(second)
        await stays.task.value
        XCTAssertEqual(conversation.state.attached.map(\.bytes), [second])
        // A landed picture is taken back by the same call.
        conversation.removeAttach(id: conversation.state.attached[0].id)
        XCTAssertTrue(conversation.state.attached.isEmpty)

        // A pick still shrinking when its screen is left never lands, not on
        // the screen when it is opened again nor on another conversation.
        let left = conversation.attach(bytes: third, name: "photo 3", yard: "", with: "yardmaster")!
        conversation.leave()
        XCTAssertTrue(left.task.isCancelled)
        await gate.release(third)
        await left.task.value
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertTrue(conversation.state.attached.isEmpty)
        XCTAssertEqual(conversation.state.attaching, 0)
        let moved = conversation.attach(bytes: fourth, name: "photo 4", yard: "", with: "yardmaster")!
        conversation.open(yard: "", with: "signalman")
        await gate.release(fourth)
        await moved.task.value
        XCTAssertTrue(conversation.state.attached.isEmpty)
        XCTAssertEqual(conversation.state.attaching, 0)
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertTrue(conversation.state.attached.isEmpty)

        // Pasted pictures are dropped the same way: one still shrinking when
        // the screen is left never lands, and a clipboard read for an earlier
        // visit brings nothing.
        let fifth = testJPEG(5)
        let visit = conversation.attachmentVisit(yard: "", with: "yardmaster")!
        conversation.paste([{ fifth }], yard: "", with: "yardmaster", visit: visit)
        await gate.waitUntilHeld(fifth)
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        await gate.release(fifth)
        XCTAssertEqual(conversation.state.attaching, 0)
        conversation.paste([{ fifth }], yard: "", with: "yardmaster", visit: visit)
        XCTAssertEqual(conversation.state.attaching, 0)
        XCTAssertTrue(conversation.state.attached.isEmpty)
        conversation.leave()
    }

    func testSendWaitsForTheShrinksAndStopsWhereAPictureIsTakenBackOrFailsOrTheScreenIsLeft() async {
        let (first, second, third) = (testJPEG(1), testJPEG(2), testJPEG(3))
        let unshrinkable = testJPEG(9)
        let gate = ShrinkGate()
        home.up(loaded())
        let conversation = conversation(shrink: { bytes in
            await gate.hold(bytes)
            return bytes == unshrinkable ? nil : bytes
        })
        conversation.open(yard: "", with: "yardmaster")
        /// A send begun, with its pictures still shrinking: it is waiting once its sending shows.
        func startSend() async -> Task<Void, Never> {
            let sending = Task { await conversation.send() }
            _ = await waitFor("the send waiting", state: { conversation.state }) { $0.sending }
            return sending
        }
        // The first pick is picked before the second, shrinks after it, and
        // is carried before it: the letter waits for it, then goes in the
        // order picked.
        conversation.attach(bytes: first, name: "photo 1", yard: "", with: "yardmaster")
        await gate.release(second)
        await conversation.attach(bytes: second, name: "photo 2", yard: "", with: "yardmaster")!.task.value
        conversation.draft("Both.")
        var sending = await startSend()
        XCTAssertEqual(home.mailCalls, 0)
        home.holdPut = 2
        await gate.release(first)
        _ = await waitFor("the second upload", state: { self.home.putHeld }) { $0 }
        // The first is at the yard and the second on its way: the letter
        // carries both now, so neither has a cross, and only the second
        // says it is being sent.
        XCTAssertEqual(conversation.state.tiles.map(\.busy), [false, true])
        XCTAssertEqual(conversation.state.tiles.map(\.removable), [false, false])
        home.releasePut()
        await sending.value
        XCTAssertTrue(conversation.state.tiles.isEmpty)
        XCTAssertEqual(home.put, [first, second])
        XCTAssertEqual(home.sentFiles, [[MailFile(hash: sha256Hex(first), name: "photo 1.jpg"), MailFile(hash: sha256Hex(second), name: "photo 2.jpg")]])
        XCTAssertEqual(conversation.state.draft, "")

        // A Photos original can take time to read. It already has a row
        // place, and a Send tapped meanwhile waits for it instead of sending
        // only the words and leaving the picture for the next letter.
        let readGate = ShrinkGate()
        let readable = testJPEG(6)
        let visit = conversation.attachmentVisit(yard: "", with: "yardmaster")!
        let reading = conversation.attach(
            load: { await readGate.hold(readable); return readable },
            name: "photo 6", yard: "", with: "yardmaster", visit: visit
        )!
        XCTAssertEqual(conversation.state.attaching, 1)
        XCTAssertEqual(conversation.state.tiles.map(\.name), ["photo 6.jpg"])
        XCTAssertEqual(conversation.state.tiles.map(\.busy), [true])
        conversation.draft("From Photos.")
        sending = await startSend()
        XCTAssertEqual(home.mailCalls, 1)
        await readGate.release(readable)
        // Once read, the same pick is shrunk on the detached worker.
        await gate.release(readable)
        await reading.task.value
        await sending.value
        XCTAssertEqual(home.put, [first, second, readable])
        XCTAssertEqual(home.sentFiles.last, [MailFile(hash: sha256Hex(readable), name: "photo 6.jpg")])
        XCTAssertEqual(conversation.state.draft, "")

        // A picture taken back while the letter waits stops it: the draft
        // and what stays of the row are as they were, and nothing went.
        conversation.draft("Again.")
        let pending = conversation.attach(bytes: third, name: "photo 3", yard: "", with: "yardmaster")!
        sending = await startSend()
        conversation.removeAttach(id: pending.id)
        await gate.release(third)
        await sending.value
        XCTAssertEqual(home.mailCalls, 2)
        XCTAssertEqual(conversation.state.draft, "Again.")
        XCTAssertTrue(conversation.state.attached.isEmpty)
        XCTAssertNil(conversation.state.error)
        XCTAssertFalse(conversation.state.sending)

        // So does a picture that will not shrink, its words naming it.
        _ = conversation.attach(bytes: unshrinkable, name: "photo 4", yard: "", with: "yardmaster")!
        sending = await startSend()
        await gate.release(unshrinkable)
        await sending.value
        XCTAssertEqual(home.mailCalls, 2)
        XCTAssertEqual(conversation.state.error, "The phone cannot read photo 4.jpg.")
        XCTAssertEqual(conversation.state.draft, "Again.")

        // And so does leaving the screen: coming back, the draft is there
        // and the picture that was shrinking is not.
        let gone = testJPEG(5)
        _ = conversation.attach(bytes: gone, name: "photo 5", yard: "", with: "yardmaster")!
        sending = await startSend()
        conversation.leave()
        await gate.release(gone)
        await sending.value
        XCTAssertEqual(home.mailCalls, 2)
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "Again.")
        XCTAssertTrue(conversation.state.attached.isEmpty)
        XCTAssertFalse(conversation.state.sending)
        conversation.leave()
    }

    func testSendClearsOnlyThePicturesItCarried() async {
        let (first, second, newer) = (testJPEG(1), testJPEG(2), testJPEG(3))
        home.up(loaded())
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        conversation.attach(bytes: first, name: "photo 1", yard: "", with: "yardmaster")
        conversation.attach(bytes: second, name: "photo 2", yard: "", with: "yardmaster")
        _ = await waitFor("the pictures picked", state: { conversation.state }) { $0.attached.count == 2 }
        home.holdNextMail = true
        let sending = Task { await conversation.send() }
        _ = await waitFor("the mail held", state: { self.home.mailCalls }) { $0 == 1 }
        // A picture picked while the letter goes is for the next one.
        await conversation.attach(bytes: newer, name: "photo 3", yard: "", with: "yardmaster")?.task.value
        home.releaseMail()
        await sending.value
        XCTAssertEqual(home.sentFiles, [[MailFile(hash: sha256Hex(first), name: "photo 1.jpg"), MailFile(hash: sha256Hex(second), name: "photo 2.jpg")]])
        XCTAssertEqual(conversation.state.attached.map(\.bytes), [newer])
        conversation.leave()
    }

    func testSendWhileAwayClearsWhatTheLetterCarried() async {
        let photo = testJPEG(1)
        home.up(loaded())
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        conversation.draft("Land it.")
        conversation.attach(bytes: photo, name: "photo 1", yard: "", with: "yardmaster")
        _ = await waitFor("the picture picked", state: { conversation.state }) { $0.attached.count == 1 }
        home.holdNextMail = true
        let sending = Task { await conversation.send() }
        _ = await waitFor("the mail held", state: { self.home.mailCalls }) { $0 == 1 }
        conversation.leave()
        home.releaseMail()
        await sending.value
        XCTAssertEqual(home.sent.map { "\($0.0)|\($0.1)" }, ["yardmaster|Land it."])
        XCTAssertTrue(conversation.state.draft.isEmpty, "a letter that went while away clears its draft, not on the return")
        XCTAssertTrue(conversation.state.attached.isEmpty, "a letter that went while away clears its pictures, not on the return")
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertTrue(conversation.state.draft.isEmpty, "no standing draft waits to send the letter a second time")
        XCTAssertTrue(conversation.state.attached.isEmpty, "no standing pictures wait to send the letter a second time")
        XCTAssertFalse(conversation.state.sending)
        XCTAssertNil(conversation.state.error)
        conversation.leave()
    }

    func testReturnWithNoSendKeepsTheDraftAndPictures() async {
        let photo = testJPEG(2)
        home.up(loaded())
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        conversation.draft("Not yet.")
        conversation.attach(bytes: photo, name: "photo 2", yard: "", with: "yardmaster")
        _ = await waitFor("the picture picked", state: { conversation.state }) { $0.attached.count == 1 }
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        XCTAssertEqual(conversation.state.draft, "Not yet.")
        XCTAssertEqual(conversation.state.attached.map(\.bytes), [photo])
        conversation.leave()
    }

    func testSendMeanwhileInAnotherConversationKeepsTheNewState() async {
        let photo = testJPEG(3)
        home.up(loaded())
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")
        conversation.draft("Land it.")
        conversation.attach(bytes: photo, name: "photo 3", yard: "", with: "yardmaster")
        _ = await waitFor("the picture picked", state: { conversation.state }) { $0.attached.count == 1 }
        home.holdNextMail = true
        let sending = Task { await conversation.send() }
        _ = await waitFor("the mail held", state: { self.home.mailCalls }) { $0 == 1 }
        conversation.leave()
        conversation.open(yard: "", with: "signalman")
        conversation.draft("Half a mo.")
        conversation.attach(bytes: photo, name: "photo 4", yard: "", with: "signalman")
        _ = await waitFor("the other picture picked", state: { conversation.state }) { $0.attached.count == 1 }
        home.releaseMail()
        await sending.value
        XCTAssertEqual(home.sent.map { "\($0.0)|\($0.1)" }, ["yardmaster|Land it."])
        XCTAssertEqual(conversation.state.draft, "Half a mo.", "a send in another conversation leaves this draft alone")
        XCTAssertEqual(conversation.state.attached.map(\.name), ["photo 4.jpg"], "a send in another conversation leaves this row alone")
        XCTAssertFalse(conversation.state.sending)
        XCTAssertNil(conversation.state.error)

        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        conversation.draft("First visit.")
        home.holdNextMail = true
        let calls = home.mailCalls
        let refused = Task { await conversation.send() }
        _ = await waitFor("the refused mail held", state: { self.home.mailCalls }) { $0 == calls + 1 }
        conversation.leave()
        conversation.open(yard: "", with: "yardmaster")
        conversation.draft("Back again.")
        home.mailRefuse = .away
        home.releaseMail()
        await refused.value
        home.mailRefuse = nil
        XCTAssertEqual(conversation.state.draft, "Back again.", "a refusal from a previous visit leaves the new draft alone")
        XCTAssertNil(conversation.state.error, "a refusal from a previous visit is not said here")
        conversation.leave()
    }

    func testTypedOnWhileALetterGoesOnlyTheNewWordsStay() async {
        home.up(loaded())
        let conversation = conversation()
        conversation.open(yard: "", with: "yardmaster")

        /// A letter of `draft`, held while the field moves on to `meanwhile`,
        /// then taken by the yard, or refused.
        func send(_ draft: String, meanwhile: String, refused: Bool = false) async {
            conversation.draft(draft)
            home.holdNextMail = true
            let calls = home.mailCalls
            let sending = Task { await conversation.send() }
            _ = await waitFor("the mail held", state: { self.home.mailCalls }) { $0 == calls + 1 }
            conversation.draft(meanwhile)
            home.mailRefuse = refused ? .away : nil
            home.releaseMail()
            await sending.value
            home.mailRefuse = nil
        }

        await send("Land it. ", meanwhile: "Land it. \nThen push.")
        XCTAssertEqual(conversation.state.draft, "Then push.", "the words that went leave the field with the space before what came after")
        await conversation.send()
        XCTAssertEqual(home.sent.map(\.1), ["Land it.", "Then push."], "the next letter carries the new words alone")
        XCTAssertEqual(conversation.state.draft, "")

        await send("Half a mo.", meanwhile: "Never mind.")
        XCTAssertEqual(conversation.state.draft, "Never mind.", "a draft rewritten meanwhile stays whole")

        await send("Once more.", meanwhile: "Once more. And more.", refused: true)
        XCTAssertEqual(conversation.state.draft, "Once more. And more.", "a letter refused leaves all of it")
        XCTAssertEqual(conversation.state.error, "The letter did not go: The yard is away: the edge cannot reach it.", "a refusal is said though the draft was typed on")
        XCTAssertEqual(home.sent.map(\.1), ["Land it.", "Then push.", "Half a mo."])

        // The keyboard takes away the space behind a word it offered where
        // punctuation follows.
        await send("Land it. ", meanwhile: "Land it., then push.")
        XCTAssertEqual(conversation.state.draft, ", then push.", "the letter leaves the field though the space behind it did not stay")
        conversation.leave()
    }

    /// The same through the composer's field, which keeps its own text: what
    /// went leaves it, and what is typed next goes behind what stayed. A key
    /// that lands before the field has drawn the cut stays, alone.
    func testTheFieldLosesWhatWentAndKeepsTheCursorBehindTheRest() async throws {
        home.up(loaded())
        let dictation = FakeDictation()
        let conversation = conversation(dictation: dictation)
        let line = LineModel(
            followers: { ["": self.home] }, records: records, pairer: pairer, nav: nav,
            conversation: conversation, origins: { _ in "" }
        )
        let host = UIHostingController(rootView: ConversationScreen(model: conversation, line: line, yard: "", with: "yardmaster"))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            conversation.leave()
        }
        _ = await waitFor("the conversation", state: { conversation.state.title }) { $0 == "yardmaster" }
        let found = await waitFor("the field", state: { self.editableTextViews(in: host.view).first }) { $0 != nil }
        let field = try XCTUnwrap(found)
        XCTAssertTrue(field.becomeFirstResponder())

        field.insertText("Land it.")
        _ = await waitFor("the words", state: { conversation.state.draft }) { $0 == "Land it." }
        home.holdNextMail = true
        let sending = Task { await conversation.send() }
        _ = await waitFor("the mail held", state: { self.home.mailCalls }) { $0 == 1 }
        field.insertText(" Then push.")
        _ = await waitFor("the words typed on", state: { conversation.state.draft }) { $0 == "Land it. Then push." }
        home.releaseMail()
        await sending.value
        _ = await waitFor("the sent words gone from the field", state: { field.text ?? "" }) { $0 == "Then push." }
        field.insertText(" Now.")
        _ = await waitFor("the words behind the rest", state: { conversation.state.draft }) { $0 == "Then push. Now." }
        XCTAssertEqual(field.text, "Then push. Now.")

        /// What the field holds and what the model's draft is, side by side.
        func both() -> String { "\(field.text ?? "")|\(conversation.state.draft)" }

        await conversation.send()
        _ = await waitFor("the field empty", state: both) { $0 == "|" }
        field.insertText("Land it.")
        _ = await waitFor("the words", state: both) { $0 == "Land it.|Land it." }
        home.holdNextMail = true
        let calls = home.mailCalls
        let releasing = Task {
            _ = await waitFor("the mail held", state: { self.home.mailCalls }) { $0 == calls + 1 }
            home.releaseMail()
        }
        // Sent from here, not from a task of its own, so that the cut and the
        // key are in one turn of the run loop, with nothing drawn between.
        await conversation.send()
        XCTAssertEqual(field.text, "Land it.", "the field has not drawn the cut yet")
        field.insertText(",")
        _ = await waitFor("the key alone", state: both) { $0 == ",|," }
        await releasing.value

        field.deleteBackward()
        _ = await waitFor("the field empty", state: both) { $0 == "|" }
        field.insertText("Land it.")
        _ = await waitFor("the same words again", state: both) { $0 == "Land it.|Land it." }
        // Words heard are the model's writing, which the field takes whole.
        await conversation.dictate()
        dictation.run.say("Land it.")
        _ = await waitFor("the words heard", state: both) { $0 == "Land it. Land it.|Land it. Land it." }

        // The screen left while a letter went, and come back to: the field,
        // given the draft again as it appears, is not cut a second time.
        conversation.cancelDictation()
        await conversation.send()
        _ = await waitFor("the field empty", state: both) { $0 == "|" }
        field.insertText("go")
        _ = await waitFor("the words", state: both) { $0 == "go|go" }
        home.holdNextMail = true
        let last = home.mailCalls
        let away = Task { await conversation.send() }
        _ = await waitFor("the mail held", state: { self.home.mailCalls }) { $0 == last + 1 }
        field.insertText(" go")
        _ = await waitFor("the words typed on", state: both) { $0 == "go go|go go" }
        let cover = UIViewController()
        cover.modalPresentationStyle = .fullScreen
        host.present(cover, animated: false)
        _ = await waitFor("the screen left", state: { conversation.attachmentVisit(yard: "", with: "yardmaster") }) { $0 == nil }
        home.releaseMail()
        await away.value
        host.dismiss(animated: false)
        _ = await waitFor("the screen back", state: { conversation.attachmentVisit(yard: "", with: "yardmaster") }) { $0 != nil }
        _ = await waitFor("the words left", state: both) { $0 == "go|go" }
        field.insertText("!")
        _ = await waitFor("the words behind them", state: both) { $0 == "go!|go!" }
    }

    /// The text views of `view` a person types into: the composer's field.
    private func editableTextViews(in view: UIView) -> [UITextView] {
        ((view as? UITextView).map { $0.isEditable ? [$0] : [] } ?? []) + view.subviews.flatMap { editableTextViews(in: $0) }
    }

    /// Whether the picture cache holds a file for `bytes` on disk.
    private func kept(_ bytes: Data) -> Bool {
        FileManager.default.fileExists(atPath: picturesDir.appendingPathComponent(sha256Hex(bytes)).path)
    }

    // MARK: - Fixtures

    private func letter(_ seq: Int64, _ from: String, _ to: String, _ text: String, read: Bool = false, files: [BlobRef] = []) -> Letter {
        Letter(seq: seq, at: "2026-10-08T09:30:00Z", from: from, to: to, text: text, read: read, reactions: [], files: files)
    }

    /// A yard read at `head`: jo's mail read through 12; two unread
    /// of yardmaster's, a read one of signalman's (or an unread one,
    /// with `unreadFromSignalman`); a notice unread; yardmaster
    /// asking.
    private func loaded(
        head: Int64 = 151, unreadFromSignalman: Bool = false, notices: Bool = true,
        operator operatorName: String = "", shellCards: String = "", generalCards: String = "", autoUpgrade: String = ""
    ) -> Loaded {
        var mail = [
            letter(13, "yardmaster", "jo", "The shed is painted. Shall I land it?"),
            letter(14, "yardmaster", "jo", "Or after Friday?\nEither."),
        ]
        if unreadFromSignalman {
            mail.append(letter(11, "signalman", "jo", "An old one."))
        } else {
            mail.append(letter(40, "signalman", "jo", "Read the diff when you can.", read: true))
        }
        return Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "south"),
            head: head,
            settings: Settings(
                operator: operatorName, shellCards: shellCards, generalCards: generalCards, autoUpgrade: autoUpgrade
            ),
            user: User(name: "jo", cursor: unreadFromSignalman ? 10 : 12, notificationCursor: 10),
            crew: [
                CrewMember(name: "signalman", enabled: true, state: "running", status: "idle", loginScreen: true),
                CrewMember(name: "yardmaster", enabled: true, state: "running", status: "working", loginScreen: false),
                CrewMember(name: "relief", enabled: true, state: "running", status: "idle", loginScreen: false),
            ],
            users: [User(name: "jo")],
            inbox: Inbox(mail: mail, unread: Int64(mail.filter { !$0.read }.count), last: 0, from: []),
            notifications: notices
                ? Notifications(notifications: [
                    Notification(seq: 10, at: "2026-10-08T09:30:00Z", kind: "created", bead: "yd-shed", text: "yd-shed created (all) by yardmaster", read: true),
                    Notification(seq: 11, at: "2026-10-08T09:31:00Z", kind: "noted", bead: "yd-shed", text: "yd-shed noted (all) by yardmaster note=1", read: false),
                ], unread: 1, last: 11)
                : Notifications(),
            asks: OpenQueue(open: [
                OpenAsk(bead: "yd-links", ask: 3, question: "Move the links?", asker: "yardmaster"),
                OpenAsk(bead: "yd-map", ask: 7, question: "Who is U024BE7LH?", asker: "yardmaster"),
            ], decided: [])
        )
    }

    private func event(_ seq: Int64, _ kind: String, _ actor: String, _ data: [String: JSONValue]) -> Event {
        Event(seq: seq, kind: kind, actor: actor, at: "2026-10-08T11:00:00Z", bead: "", data: data)
    }
}

/// A picture's bytes as a JPEG and as a PNG, told apart by the last
/// byte: a shrink the tests give answers the JPEG of a PNG's last byte, so
/// a pick's bytes tell which went where.
private func testJPEG(_ last: UInt8) -> Data {
    Data([0xFF, 0xD8, 0xFF, 0xE0, last])
}

private func testPNG(_ last: UInt8) -> Data {
    Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, last])
}

/// Holds a shrink until the test lets it go, by the bytes it was given
/// (one shrink at a time for each): a continuation waits, not a thread, so
/// ten held shrinks starve nothing. A release before the hold is kept.
private actor ShrinkGate {
    private var released: Set<Data> = []
    private var held: [Data: CheckedContinuation<Void, Never>] = [:]
    private var holdWaiters: [Data: [CheckedContinuation<Void, Never>]] = [:]
    private var cancelled: Set<Data> = []

    func hold(_ bytes: Data) async {
        if released.contains(bytes) { return }
        await withCheckedContinuation { continuation in
            held[bytes] = continuation
            holdWaiters.removeValue(forKey: bytes)?.forEach { $0.resume() }
        }
        if Task.isCancelled { cancelled.insert(bytes) }
    }

    func waitUntilHeld(_ bytes: Data) async {
        if held[bytes] != nil { return }
        await withCheckedContinuation { holdWaiters[bytes, default: []].append($0) }
    }

    func wasCancelled(_ bytes: Data) -> Bool { cancelled.contains(bytes) }

    func release(_ bytes: Data) {
        released.insert(bytes)
        held.removeValue(forKey: bytes)?.resume()
    }
}

/// What a follower of our own holds: the state the test writes, as
/// the session would, and the calls it was asked.
@MainActor
final class FakeFollowed: Followed {
    var state: YardState = YardState() {
        didSet {
            for observer in observers.values { observer(state) }
        }
    }
    var origin: String = ""
    var name: String = ""

    /// The Screen streams asked for, by session, and what each is answered
    /// with in turn: past the last, a yard that has no such route.
    var screenAsked: [String] = []
    var screenAnswers: [Result<AsyncThrowingStream<ScreenLine, Error>, ApiError>] = []
    /// The Screen reads asked for, and what each is answered with in turn: the
    /// last goes on being the answer.
    var screenReads: [String] = []
    var screenTexts: [Result<String, ApiError>] = []

    func screen(session: String) async throws -> AsyncThrowingStream<ScreenLine, Error> {
        screenAsked.append(session)
        guard !screenAnswers.isEmpty else { throw ApiError.noDevice }
        return try screenAnswers.removeFirst().get()
    }

    /// The live texts asked for, by member, and what each is answered with in
    /// turn: past the last, a yard that has none.
    var writingAsked: [String] = []
    var writingAnswers: [Result<AsyncThrowingStream<WritingLine, Error>, ApiError>] = []
    /// Answers in their place, where set: a client's own stream.
    var writes: ((String) async throws -> AsyncThrowingStream<WritingLine, Error>)? = nil

    func writing(member: String) async throws -> AsyncThrowingStream<WritingLine, Error> {
        writingAsked.append(member)
        if let writes { return try await writes(member) }
        guard !writingAnswers.isEmpty else { throw ApiError.noDevice }
        return try writingAnswers.removeFirst().get()
    }

    func sessionScreen(session: String) async throws -> SessionScreen {
        screenReads.append(session)
        guard let answer = screenTexts.first else { throw ApiError.refused(code: "error", message: "no such session") }
        if screenTexts.count > 1 { screenTexts.removeFirst() }
        return SessionScreen(screen: try answer.get())
    }

    /// The acts asked for, by session, and what each is answered with in
    /// turn: the last goes on being the answer, and none is the yard's `{}`.
    var actAsked: [String] = []
    var actAnswers: [Result<SessionAction, ApiError>] = []
    /// Holds the next act until `releaseAct`, which answers it.
    var holdNextAct = false
    private var pendingAct: CheckedContinuation<Void, Never>?

    func sessionAction(session: String) async throws -> SessionAction {
        actAsked.append(session)
        let answer = actAnswers.first ?? .success(SessionAction())
        if actAnswers.count > 1 { actAnswers.removeFirst() }
        if holdNextAct {
            holdNextAct = false
            await withCheckedContinuation { pendingAct = $0 }
        }
        return try answer.get()
    }

    func releaseAct() {
        pendingAct?.resume()
        pendingAct = nil
    }

    private var observers: [UUID: @MainActor (YardState) -> Void] = [:]
    var observerCount: Int { observers.count }
    var pages: [String: Page] = [:]
    var asked: [(String, Int64)] = []
    var completedPageCalls: [Int] = []
    var sent: [(String, String)] = []
    var sentFiles: [[MailFile]] = []
    var mailCalls = 0
    var holdNextMail = false
    var put: [Data] = []
    /// Holds the put of this number, counted from one, until `releasePut`.
    var holdPut = 0
    private var pendingPut: CheckedContinuation<Void, Never>?
    var blobs: [String: Data] = [:]
    var blobAsked: [String] = []
    /// What the blob call throws, where set.
    var blobRefuse: ApiError? = nil
    /// Holds the next blob call until `releaseBlob`, which answers it.
    var holdNextBlob = false
    private var pendingBlob: CheckedContinuation<Data?, Never>?
    var putAnswers: (Data) -> BlobRef = { bytes in
        BlobRef(hash: sha256Hex(bytes), kind: "image/jpeg", bytes: Int64(bytes.count))
    }
    var acks: [Int64] = []
    var noticeAcks: [Int64] = []
    var crewAgain: [CrewMember] = []
    var crewReadCount = 0
    var completedCrewReads = 0
    var beads: [String: Bead] = [:]
    var beadAsked: [String] = []
    var beadCompleted: [String] = []
    private var heldBeadReads: [String: Int] = [:]
    private var pendingBeadReads: [String: [(CheckedContinuation<Bead, Never>, Bead)]] = [:]
    /// The board its `flows` reads serve.
    var board: Flows = Flows()
    /// The searches it was asked for, as `words full all`.
    var searches: [String] = []
    /// What each search answers, by its words: the empty find where none.
    var found: [String: Found] = [:]
    /// What the search call refuses with, where set.
    var searchRefuse: ApiError? = nil
    /// Holds the next search until `releaseSearch`, which answers it as the
    /// words it was asked for are answered then.
    var holdNextSearch = false
    private var pendingSearch: (words: String, continuation: CheckedContinuation<Found, Never>)?
    /// The searches answered or refused.
    var searchesAnswered = 0
    /// The lines its `line` reads serve, by depot.
    var depotLines: [String: DepotLine] = [:]
    var lineCalls: [String] = []
    var flowCalls = 0
    var holdNextFlowRead = false
    private var pendingFlowRead: CheckedContinuation<Flows, Never>?
    var answers: [(String, Int64, Int64, String, Bool)] = []
    var approvals: [(String, Int64, Bool)] = []
    /// How many follow-on commands each of `answers` and `approvals` said
    /// the card drew, in the same order.
    var answersShown: [Int] = []
    /// The `picks` each of `answers` sent, in the same order.
    var answersPicks: [[Int64]] = []
    var approvalsShown: [Int] = []
    /// Whether its calls are sealed inside the yard's channel.
    var sealed = false
    var providersAnswer = ProvidersBoard()
    var providerStatusAnswer = ProviderStatusBoard()
    var providerStepAnswer = ProviderStepResult()
    var providerStepCalls: [(String, String)] = []
    var providersRefuse: ApiError? = nil
    var providerStatusRefuse: ApiError? = nil
    var providerStepRefuse: ApiError? = nil
    /// Holds the next `Providers` or `ProviderStatus` until it is released,
    /// which answers it as it would have been.
    var holdNextProviders = false
    var holdNextProviderStatus = false
    private var pendingProviders: CheckedContinuation<Void, Never>?
    private var pendingProviderStatus: CheckedContinuation<Void, Never>?

    /// How many `Providers` calls have been answered.
    var providerReads = 0
    var providersHeld: Bool { pendingProviders != nil }
    var providerStatusHeld: Bool { pendingProviderStatus != nil }

    func releaseProviders() {
        pendingProviders?.resume()
        pendingProviders = nil
    }

    func releaseProviderStatus() {
        pendingProviderStatus?.resume()
        pendingProviderStatus = nil
    }
    /// What a run approval answers: the pairing a `user device pair`
    /// card opened, nil on any other, and what the card's follow-ons did,
    /// nil on a card that carried none.
    var pairingAnswered: Pairing? = nil
    var followsAnswered: FollowsRan? = nil
    /// How many times End was sent, and what refuses it.
    var endings = 0
    var endRefuse: ApiError? = nil
    var gives: [(String, Int64, [String: String], Bool)] = []
    /// What a code card's value is read as, or what refuses it, and the reads
    /// of it: each that was made, and how many were answered.
    var codeAnswered = LoginCode(value: "")
    var codeRefuse: ApiError? = nil
    var codeReads: [(String, Int64)] = []
    var codeReadsAnswered = 0
    /// Holds the next read of the value until `releaseCode`, which answers it.
    var holdNextCode = false
    private var pendingCode: CheckedContinuation<LoginCode, Never>?

    func releaseCode(_ code: LoginCode) {
        pendingCode?.resume(returning: code)
        pendingCode = nil
    }
    var defers: [(String, Int64)] = []
    var declines: [(String, Int64, String)] = []
    /// The switch changes it was asked for: the key, on, and weighed.
    var switches: [(String, Bool, Bool)] = []
    /// What the switch call refuses with, where set.
    var switchRefuse: ApiError? = nil
    /// What the queue's reads answer, the loaded state's own where none is
    /// set: the open asks alone for `openAsks`, the whole queue for `asks`.
    var openAsksAgain: OpenQueue? = nil
    var asksAgain: Asks? = nil
    /// How many reads of each width were made.
    var openAskReads = 0
    var wholeAskReads = 0
    /// Holds the next open-only read until `releaseOpenAsksRead`.
    var holdNextOpenAsksRead = false
    private var pendingOpenAsksRead: (continuation: CheckedContinuation<OpenQueue, Never>, answer: OpenQueue)?
    /// Holds the next whole read, with the answer it had when it was made,
    /// until `releaseAsksRead`: a yard with a long history answers a whole
    /// read after an open-only read made later.
    var holdNextAsksRead = false
    private var pendingAsksRead: (continuation: CheckedContinuation<Asks, Never>, answer: Asks)?
    /// Refused to the answering calls alone, so a card can be read
    /// and its answer refused.
    var answerRefuse: ApiError? = nil
    var refuse: ApiError? = nil
    /// Refused to the mail call alone, so a letter's files are put and
    /// the letter is refused.
    var mailRefuse: ApiError? = nil
    /// Refused to the whole-bead call alone, so a board can be read
    /// while a card's details are not.
    var beadRefuse: ApiError? = nil
    /// Refused to the whole-line call alone, so a board can be read
    /// while a depot's line is not.
    var lineRefuse: ApiError? = nil
    /// Refused to the board call alone, so a depot's line is read
    /// again while the board is not.
    var flowRefuse: ApiError? = nil
    /// Thrown by the whole-line call, of whatever kind, so a read
    /// cancelled elsewhere is answered here.
    var lineThrow: (any Error)? = nil
    var holdNextCrewRead = false
    private var heldPageCalls: Set<Int> = []
    private var pendingPageCalls: [Int: CheckedContinuation<Page, Never>] = [:]
    private var pendingCrewRead: CheckedContinuation<[CrewMember], Never>?
    private var pendingMail: CheckedContinuation<Void, Never>?

    func observe(_ observer: @escaping @MainActor (YardState) -> Void) -> UUID {
        let id = UUID()
        observers[id] = observer
        return id
    }

    func removeObserver(_ id: UUID) {
        observers.removeValue(forKey: id)
    }

    /// How many times it was told to try the yard now.
    var retries = 0
    func retry() { retries += 1 }

    func up(_ loaded: Loaded) {
        state = YardState(
            status: .up, loaded: loaded, loadGeneration: state.loadGeneration + 1,
            lastSeq: loaded.head, lastEvent: nil, events: []
        )
    }

    func event(_ event: Event) {
        state.lastSeq = event.seq
        state.lastEvent = event
        state.events = state.events + [event]
    }

    func conversation(with: String, limit: Int64, before: Int64) async throws -> Page {
        let call = asked.count + 1
        asked.append((with, before))
        if let refuse { throw refuse }
        if heldPageCalls.contains(call) {
            let page = await withCheckedContinuation { pendingPageCalls[call] = $0 }
            completedPageCalls.append(call)
            return page
        }
        let page = pages["\(with)|\(before)"] ?? Page(letters: [], more: false)
        completedPageCalls.append(call)
        return page
    }

    func holdPageCalls(_ calls: Set<Int>) {
        heldPageCalls = calls
    }

    func releasePageCall(_ call: Int) {
        guard let continuation = pendingPageCalls.removeValue(forKey: call), asked.indices.contains(call - 1) else { return }
        let request = asked[call - 1]
        let page = pages["\(request.0)|\(request.1)"] ?? Page(letters: [], more: false)
        continuation.resume(returning: page)
    }

    func mail(to: String, text: String, files: [MailFile]) async throws {
        mailCalls += 1
        if let refuse { throw refuse }
        if holdNextMail {
            holdNextMail = false
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                pendingMail = continuation
            }
        }
        // Read when the yard answers, so a held letter can be refused.
        if let mailRefuse { throw mailRefuse }
        sent.append((to, text))
        sentFiles.append(files)
    }

    func releaseMail() {
        pendingMail?.resume()
        pendingMail = nil
    }

    /// The reactions sent, by the letter's seq, and what refuses them.
    var reacted: [(Int64, String)] = []
    var reactRefuse: ApiError? = nil
    /// Holds the next reaction until `releaseReact`, which answers it.
    var holdNextReact = false
    private var pendingReact: CheckedContinuation<Void, Never>?
    var reactHeld: Bool { pendingReact != nil }

    func react(seq: Int64, emoji: String) async throws {
        reacted.append((seq, emoji))
        if holdNextReact {
            holdNextReact = false
            await withCheckedContinuation { pendingReact = $0 }
        }
        if let reactRefuse { throw reactRefuse }
    }

    func releaseReact() {
        pendingReact?.resume()
        pendingReact = nil
    }

    /// The members a Stop was asked for, and what the yard refuses it with.
    var interrupted: [String] = []
    var interruptRefuse: ApiError? = nil
    /// Holds the next interrupt until `releaseInterrupt`, which answers it.
    var holdNextInterrupt = false
    private var pendingInterrupt: CheckedContinuation<Void, Never>?

    func interrupt(session: String) async throws {
        interrupted.append(session)
        if holdNextInterrupt {
            holdNextInterrupt = false
            await withCheckedContinuation { pendingInterrupt = $0 }
        }
        if let interruptRefuse { throw interruptRefuse }
    }

    func releaseInterrupt() {
        pendingInterrupt?.resume()
        pendingInterrupt = nil
    }

    func putBlob(_ bytes: Data) async throws -> BlobRef {
        if let refuse { throw refuse }
        put.append(bytes)
        if put.count == holdPut { await withCheckedContinuation { pendingPut = $0 } }
        return putAnswers(bytes)
    }

    var putHeld: Bool { pendingPut != nil }

    func releasePut() {
        pendingPut?.resume()
        pendingPut = nil
    }

    func blob(hash: String) async throws -> Data? {
        blobAsked.append(hash)
        if let blobRefuse { throw blobRefuse }
        if holdNextBlob {
            holdNextBlob = false
            return await withCheckedContinuation { pendingBlob = $0 }
        }
        return blobs[hash]
    }

    var blobHeld: Bool { pendingBlob != nil }

    func releaseBlob(_ bytes: Data?) {
        pendingBlob?.resume(returning: bytes)
        pendingBlob = nil
    }

    func setSwitch(key: String, on: Bool, weighed: Bool) async throws -> SwitchChange {
        switches.append((key, on, weighed))
        if let switchRefuse { throw switchRefuse }
        return SwitchChange(key: key, was: !on, now: on)
    }

    func providers() async throws -> ProvidersBoard {
        if holdNextProviders {
            holdNextProviders = false
            await withCheckedContinuation { pendingProviders = $0 }
        }
        providerReads += 1
        if let providersRefuse { throw providersRefuse }
        return providersAnswer
    }

    func providerStatus() async throws -> ProviderStatusBoard {
        if holdNextProviderStatus {
            holdNextProviderStatus = false
            await withCheckedContinuation { pendingProviderStatus = $0 }
        }
        if let providerStatusRefuse { throw providerStatusRefuse }
        return providerStatusAnswer
    }

    func providerStep(kind: String, step: String) async throws -> ProviderStepResult {
        providerStepCalls.append((kind, step))
        if let providerStepRefuse { throw providerStepRefuse }
        return providerStepAnswer
    }

    func ackInbox(through: Int64) async throws {
        acks.append(through)
    }

    var noticesAgain = Notifications()

    func notifications() async throws -> Notifications {
        noticesAgain
    }

    func ackNotifications(through: Int64) async throws {
        noticeAcks.append(through)
    }

    func crew() async throws -> [CrewMember] {
        crewReadCount += 1
        if holdNextCrewRead {
            holdNextCrewRead = false
            let result = await withCheckedContinuation { pendingCrewRead = $0 }
            completedCrewReads += 1
            return result
        }
        completedCrewReads += 1
        return crewAgain
    }

    func releaseCrewRead() {
        pendingCrewRead?.resume(returning: crewAgain)
        pendingCrewRead = nil
    }

    func openAsks() async throws -> OpenQueue {
        openAskReads += 1
        let answer = openAsksAgain ?? OpenQueue(open: state.loaded?.asks.open ?? [])
        guard holdNextOpenAsksRead else { return answer }
        holdNextOpenAsksRead = false
        return await withCheckedContinuation { pendingOpenAsksRead = ($0, answer) }
    }

    var openAsksReadHeld: Bool { pendingOpenAsksRead != nil }

    func releaseOpenAsksRead() {
        guard let pending = pendingOpenAsksRead else { return }
        pendingOpenAsksRead = nil
        pending.continuation.resume(returning: pending.answer)
    }

    func asks() async throws -> Asks {
        wholeAskReads += 1
        let answer = asksAgain ?? Asks(open: state.loaded?.asks.open ?? [], decided: state.loaded?.asks.decided ?? [])
        guard holdNextAsksRead else { return answer }
        holdNextAsksRead = false
        return await withCheckedContinuation { pendingAsksRead = ($0, answer) }
    }

    var asksReadHeld: Bool { pendingAsksRead != nil }

    func releaseAsksRead() {
        guard let pending = pendingAsksRead else { return }
        pendingAsksRead = nil
        pending.continuation.resume(returning: pending.answer)
    }

    var publishedPages: [PageRow] = []
    var pagesRefuse: ApiError?
    /// How many `pages` reads were asked; `holdNextPages` holds the next one
    /// until `releasePages`, which answers it with the pages then published.
    var pagesAsked = 0
    var holdNextPages = false
    private var pendingPages: CheckedContinuation<[PageRow], Never>?
    var pagesHeld: Bool { pendingPages != nil }
    var notesAdded: [(String, String)] = []
    var holdNextNote = false
    private var pendingNote: CheckedContinuation<Void, Never>?
    var notePending: Bool { pendingNote != nil }

    func releaseNote() {
        pendingNote?.resume()
        pendingNote = nil
    }

    func pages() async throws -> [PageRow] {
        pagesAsked += 1
        if let pagesRefuse { throw pagesRefuse }
        guard holdNextPages else { return publishedPages }
        holdNextPages = false
        return await withCheckedContinuation { pendingPages = $0 }
    }

    func releasePages() {
        pendingPages?.resume(returning: publishedPages)
        pendingPages = nil
    }

    func addNote(bead: String, text: String) async throws {
        if let refuse { throw refuse }
        notesAdded.append((bead, text))
        if holdNextNote {
            holdNextNote = false
            await withCheckedContinuation { pendingNote = $0 }
        }
        beads[bead]?.notes.append(BeadNote(seq: 100, author: "jo", text: text))
    }

    var commentsAt: [(String, String, String)] = []
    var commentAtRefuses: ApiError?

    func commentPage(bead: String, text: String, at: String) async throws {
        if let refuse { throw refuse }
        if let commentAtRefuses { throw commentAtRefuses }
        commentsAt.append((bead, text, at))
    }

    /// The links its yard holds, what the reads of them refuse with, and each
    /// read's page. `holdNextLinks` holds the next read; the release methods
    /// answer held reads with what stood when each was asked.
    var linksAnswer: [OutsideLink] = []
    var linksRefuse: ApiError?
    var linksAsked: [String] = []
    var holdNextLinks = false
    private var pendingLinks: [(CheckedContinuation<[OutsideLink], Never>, [OutsideLink])] = []
    var linksHeld: Bool { !pendingLinks.isEmpty }
    var linksHeldCount: Int { pendingLinks.count }

    func releaseLinks() {
        for pending in pendingLinks { pending.0.resume(returning: pending.1) }
        pendingLinks = []
    }

    func releaseNextLinks() {
        guard !pendingLinks.isEmpty else { return }
        let pending = pendingLinks.removeFirst()
        pending.0.resume(returning: pending.1)
    }

    func linksOfPage(_ page: String) async throws -> [OutsideLink] {
        linksAsked.append(page)
        if let linksRefuse { throw linksRefuse }
        let answer = linksAnswer
        guard holdNextLinks else { return answer }
        holdNextLinks = false
        return await withCheckedContinuation { pendingLinks.append(($0, answer)) }
    }

    /// The links it was asked to make (page, version, days), what answers the
    /// next, and what refuses them: a made one stands in its yard.
    var linksMade: [(String, Int64, Int)] = []
    var madeAnswered = MadeOutsideLink(link: OutsideLink(), address: "")
    var makeRefuse: ApiError?
    var holdNextMake = false
    private var pendingMake: CheckedContinuation<Void, Never>?
    var makeHeld: Bool { pendingMake != nil }

    func releaseMake() {
        pendingMake?.resume()
        pendingMake = nil
    }

    func makePageLink(page: String, version: Int64, days: Int) async throws -> MadeOutsideLink {
        linksMade.append((page, version, days))
        if holdNextMake {
            holdNextMake = false
            await withCheckedContinuation { pendingMake = $0 }
        }
        if let makeRefuse { throw makeRefuse }
        linksAnswer.append(madeAnswered.link)
        return madeAnswered
    }

    /// The links it was asked to end (page, link), and what refuses them.
    var linksEnded: [(String, String)] = []
    var endLinkRefuse: ApiError?
    var holdNextEnd = false
    private var pendingEnd: CheckedContinuation<Void, Never>?
    var endHeld: Bool { pendingEnd != nil }

    func releaseEnd() {
        pendingEnd?.resume()
        pendingEnd = nil
    }

    func endPageLink(page: String, link: String) async throws {
        linksEnded.append((page, link))
        if holdNextEnd {
            holdNextEnd = false
            await withCheckedContinuation { pendingEnd = $0 }
        }
        if let endLinkRefuse { throw endLinkRefuse }
        linksAnswer.removeAll { $0.id == link }
    }

    func bead(_ bead: String) async throws -> Bead {
        beadAsked.append(bead)
        defer { beadCompleted.append(bead) }
        if let refuse { throw refuse }
        if let beadRefuse { throw beadRefuse }
        let answer = beads[bead] ?? Bead(id: bead)
        if heldBeadReads[bead, default: 0] > 0 {
            heldBeadReads[bead, default: 0] -= 1
            return await withCheckedContinuation { (continuation: CheckedContinuation<Bead, Never>) in
                pendingBeadReads[bead, default: []].append((continuation, answer))
            }
        }
        return answer
    }

    func holdBeadReads(_ bead: String, count: Int) {
        heldBeadReads[bead] = count
    }

    func pendingBeadReadCount(_ bead: String) -> Int {
        pendingBeadReads[bead]?.count ?? 0
    }

    func releaseBeadRead(_ bead: String) {
        guard var pending = pendingBeadReads[bead], !pending.isEmpty else { return }
        let (continuation, answer) = pending.removeFirst()
        pendingBeadReads[bead] = pending.isEmpty ? nil : pending
        continuation.resume(returning: answer)
    }

    func flows() async throws -> Flows {
        flowCalls += 1
        if let refuse { throw refuse }
        if let flowRefuse { throw flowRefuse }
        if holdNextFlowRead {
            holdNextFlowRead = false
            return await withCheckedContinuation { pendingFlowRead = $0 }
        }
        return board
    }

    func search(words: String, full: Bool, all: Bool) async throws -> Found {
        searches.append("\(words) \(full) \(all)")
        defer { searchesAnswered += 1 }
        if let refuse { throw refuse }
        if let searchRefuse { throw searchRefuse }
        if holdNextSearch {
            holdNextSearch = false
            return await withCheckedContinuation { pendingSearch = (words, $0) }
        }
        return found[words] ?? Found()
    }

    func releaseSearch() {
        guard let held = pendingSearch else { return }
        pendingSearch = nil
        held.continuation.resume(returning: found[held.words] ?? Found())
    }

    func line(depot: String) async throws -> DepotLine {
        lineCalls.append(depot)
        if let refuse { throw refuse }
        if let lineRefuse { throw lineRefuse }
        if let lineThrow { throw lineThrow }
        return depotLines[depot] ?? DepotLine(depot: depot)
    }

    var pendingFlowReadCount: Int { pendingFlowRead == nil ? 0 : 1 }

    func releaseFlowRead() {
        pendingFlowRead?.resume(returning: board)
        pendingFlowRead = nil
    }

    /// The picks asked for, answered or not.
    var answerCalls = 0
    /// Holds the next answer until `releaseAnswer`.
    var holdNextAnswer = false
    private var pendingAnswer: CheckedContinuation<Void, Never>?

    func releaseAnswer() {
        pendingAnswer?.resume()
        pendingAnswer = nil
    }

    func answer(bead: String, ask: Int64, option: Int64, words: String, weighed: Bool, shown: Int, picks: [Int64]) async throws {
        answerCalls += 1
        if holdNextAnswer {
            holdNextAnswer = false
            await withCheckedContinuation { pendingAnswer = $0 }
        }
        if let answerRefuse { throw answerRefuse }
        answers.append((bead, ask, option, words, weighed))
        answersShown.append(shown)
        answersPicks.append(picks)
    }

    func approve(bead: String, ask: Int64, weighed: Bool, shown: Int) async throws -> Approved {
        if let answerRefuse { throw answerRefuse }
        approvals.append((bead, ask, weighed))
        approvalsShown.append(shown)
        return Approved(pairing: pairingAnswered, follows: followsAnswered)
    }

    func endPairing() async throws {
        endings += 1
        if let endRefuse { throw endRefuse }
    }

    func give(bead: String, ask: Int64, values: [String: String], weighed: Bool) async throws {
        if let answerRefuse { throw answerRefuse }
        gives.append((bead, ask, values, weighed))
    }

    func loginCode(bead: String, ask: Int64) async throws -> LoginCode {
        codeReads.append((bead, ask))
        if let codeRefuse { throw codeRefuse }
        var code = codeAnswered
        if holdNextCode {
            holdNextCode = false
            code = await withCheckedContinuation { pendingCode = $0 }
        }
        codeReadsAnswered += 1
        return code
    }

    func later(bead: String, ask: Int64) async throws {
        if let answerRefuse { throw answerRefuse }
        defers.append((bead, ask))
    }

    func decline(bead: String, ask: Int64, words: String) async throws {
        if let answerRefuse { throw answerRefuse }
        declines.append((bead, ask, words))
    }
}

extension InboxState {
    /// The row of one of the yard's switches, nil where the drawer has none.
    func row(_ of: SettingSwitch) -> SwitchRow? { switches.first { $0.of == of } }
}
