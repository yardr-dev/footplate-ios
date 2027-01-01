@testable import Footplate
import Foundation
import XCTest

// The calls of design 3.1 against the fake yard: what each sends (its
// path, its arguments by name and the headers of 3.1), what it reads
// of the answer, and each refusal of the table as its error.

final class YardClientTests: XCTestCase {
    private let fake = FakeYard()

    private struct Fixtures {
        let session: String
        let laptopToken: String
        let homeToken: String
        let laptop: YardClient
        let home: YardClient
    }

    private func fixtures() throws -> Fixtures {
        let session = fake.session()
        let laptopToken = fake.token(yardName: "laptop")
        let homeToken = fake.token(yardName: "")
        let edge = try fake.edge()
        return Fixtures(
            session: session,
            laptopToken: laptopToken,
            homeToken: homeToken,
            laptop: try edge.yard(device: laptopToken, session: session, name: "laptop"),
            home: try edge.yard(device: homeToken, session: session)
        )
    }

    func testEachCallSendsItsPathArgumentsAndHeaders() async throws {
        let f = try fixtures()
        let laptop = f.laptop
        // Each call, the arguments it sends, and a check of its answer.
        let calls: [(String, String, () async throws -> Void)] = [
            ("Pages", "{}", {
                let pages = try await laptop.pages()
                XCTAssertEqual(pages.first?.id, "yd-report")
                XCTAssertEqual(pages.first?.version, 2)
                XCTAssertEqual(pages.first?.originator, "jo")
                XCTAssertEqual(pages.first?.publishedAt, "2026-10-08T09:30:00Z")
                XCTAssertEqual(pages.first?.shared, true)
                XCTAssertEqual(pages.first?.host, "yard.example")
                let bare = try JSONDecoder().decode(PageRow.self, from: Data(#"{"id":"yd-private"}"#.utf8))
                XCTAssertFalse(bare.shared)
                XCTAssertEqual(bare.originator, "")
                XCTAssertEqual(bare.host, "")
                let bead = try JSONDecoder().decode(Bead.self, from: Data(#"{"page_from":"yd-source"}"#.utf8))
                XCTAssertEqual(bead.pageFrom, "yd-source")
                XCTAssertEqual(Bead().pageFrom, "")
                let scripted = #"{"scripted_policy":"sandbox allow-scripts; default-src 'none'"}"#
                let withPolicy = try JSONDecoder().decode(Bead.self, from: Data(scripted.utf8))
                XCTAssertEqual(withPolicy.scriptedPolicy, "sandbox allow-scripts; default-src 'none'")
                let camel = try JSONDecoder().decode(Bead.self, from: Data(#"{"scriptedPolicy":"sandbox allow-scripts"}"#.utf8))
                XCTAssertEqual(camel.scriptedPolicy, "sandbox allow-scripts")
                // A deck's slides and a board's frames, and where a comment
                // points; a note's `at` is its time.
                let marked = try JSONDecoder().decode(Bead.self, from: Data(#"""
                {"notes": [
                  {"seq": 79, "files": [{"hash": "a1", "type": "text/html", "page_kind": "deck",
                    "anchors": [{"id": "total", "heading": "The total"}, {"id": "s2"}], "anchors_total": 201}]},
                  {"seq": 81, "text": "last week's", "at": "2026-10-08T09:30:00Z",
                   "on": {"hash": "a1", "id": "total", "heading": "The total", "version": 1}}
                ]}
                """#.utf8))
                XCTAssertEqual(marked.notes.first?.files.first?.anchors,
                               [PageAnchor(id: "total", heading: "The total"), PageAnchor(id: "s2")])
                XCTAssertEqual(marked.notes.first?.files.first?.anchorsTotal, 201)
                XCTAssertNil(marked.notes.first?.on)
                XCTAssertEqual(marked.notes.last?.on, PageAt(hash: "a1", id: "total", heading: "The total", version: 1))
                XCTAssertEqual(marked.notes.last?.at, "2026-10-08T09:30:00Z")
                XCTAssertEqual(marked.notes.last?.on?.says, "on The total, version 1")
                XCTAssertEqual(PageAt(id: "s2", version: 2).says, "on s2, version 2")
            }),
            ("AddNote", #"{"bead":"yd-report","text":"Keep the night run.","actor":"jo"}"#, {
                try await laptop.addNote(bead: "yd-report", text: "Keep the night run.", actor: "jo")
            }),
            ("CommentPage", #"{"bead":"yd-report","text":"The total is last week's.","at":"a5685988#total","actor":"jo"}"#, {
                try await laptop.commentPage(bead: "yd-report", text: "The total is last week's.", at: "a5685988#total", actor: "jo")
            }),
            ("Head", "{}", { let head = try await laptop.head(); XCTAssertEqual(head, 151) }),
            ("Settings", "{}", {
                let settings = try await laptop.settings()
                XCTAssertEqual(settings.operator, "jo")
                XCTAssertEqual(settings.shellCards, "false")
                XCTAssertEqual(settings.generalCards, "true")
                XCTAssertEqual(settings.autoUpgrade, "off")
                // Empty where the yard sends none: a device that is no
                // operator's is told nothing of it, and nor is a yard from
                // before the key tell anyone.
                let bare = try JSONDecoder().decode(Settings.self, from: Data(#"{"operator": "jo"}"#.utf8))
                XCTAssertEqual(SettingSwitch.allCases.map { bare.value(of: $0) }, ["", "", ""])
            }),
            ("GetUser", #"{"name":"jo"}"#, {
                let user = try await laptop.getUser(name: "jo")
                XCTAssertEqual(user.cursor, 12)
                XCTAssertEqual(user.notificationCursor, 10)
            }),
            ("Crew", "{}", {
                let crew = try await laptop.crew()
                XCTAssertEqual(crew.map(\.name), ["signalman", "yardmaster"])
                XCTAssertTrue(crew[0].loginScreen)
                XCTAssertEqual(crew[1].status, "working")
            }),
            ("Users", "{}", {
                let users = try await laptop.users()
                XCTAssertEqual(users.map(\.name), ["jo"])
            }),
            ("UserInbox", #"{"name":"jo","limit":20}"#, {
                let inbox = try await laptop.userInbox(name: "jo", limit: 20)
                XCTAssertEqual(inbox.mail.map(\.seq), [13, 51])
                XCTAssertEqual(inbox.unread, 2)
                XCTAssertEqual(inbox.last, 51)
                XCTAssertEqual(inbox.mail[0].files.count, 1)
                // Null where a list is promised is the empty list.
                XCTAssertEqual(inbox.mail[1].files.count, 0)
            }),
            ("Conversation", #"{"a":"jo","b":"yardmaster","limit":30,"before":152}"#, {
                let page = try await laptop.conversation(a: "jo", b: "yardmaster", limit: 30, before: 152)
                XCTAssertEqual(page.letters.map(\.seq), [13, 36])
                XCTAssertTrue(page.more)
            }),
            ("Conversation", #"{"a":"jo","b":"yardmaster","limit":30}"#, {
                let page = try await laptop.conversation(a: "jo", b: "yardmaster", limit: 30)
                XCTAssertEqual(page.letters.count, 2)
            }),
            ("PutBlob", #"{"data":"aGk="}"#, {
                let blob = try await laptop.putBlob(Data("hi".utf8))
                XCTAssertEqual(blob.hash, "497790947d4666760ce38f3c00e852c71fdb66cae849bae8e9ede352719e1581")
                XCTAssertEqual(blob.kind, "image/jpeg")
                XCTAssertEqual(blob.bytes, 11)
            }),
            ("Mail", #"{"to":"yardmaster","text":"Thanks. Land it.","actor":"jo"}"#, {
                try await laptop.mail(to: "yardmaster", text: "Thanks. Land it.", actor: "jo")
            }),
            ("Mail", #"{"to":"yardmaster","text":"The yard, painted.","actor":"jo","files":[{"hash":"497790947d4666760ce38f3c00e852c71fdb66cae849bae8e9ede352719e1581","name":"yard.jpg"}]}"#, {
                try await laptop.mail(
                    to: "yardmaster", text: "The yard, painted.", actor: "jo",
                    files: [MailFile(hash: "497790947d4666760ce38f3c00e852c71fdb66cae849bae8e9ede352719e1581", name: "yard.jpg")]
                )
            }),
            // Several pictures in one letter: each file by its hash and name, in
            // the order given.
            ("Mail", #"{"to":"yardmaster","text":"","actor":"jo","files":[{"hash":"497790947d4666760ce38f3c00e852c71fdb66cae849bae8e9ede352719e1581","name":"photo 1.jpg"},{"hash":"2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824","name":"photo 2.jpg"}]}"#, {
                try await laptop.mail(
                    to: "yardmaster", text: "", actor: "jo",
                    files: [
                        MailFile(hash: "497790947d4666760ce38f3c00e852c71fdb66cae849bae8e9ede352719e1581", name: "photo 1.jpg"),
                        MailFile(hash: "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", name: "photo 2.jpg"),
                    ]
                )
            }),
            ("MailPeer", #"{"to":"clerk","peer":"north","text":"Is the ledger closed?","actor":"jo"}"#, {
                try await laptop.mailPeer(to: "clerk", peer: "north", text: "Is the ledger closed?", actor: "jo")
            }),
            ("MailPeer", #"{"to":"clerk","peer":"north","text":"The ledger, closed.","actor":"jo","files":[{"hash":"497790947d4666760ce38f3c00e852c71fdb66cae849bae8e9ede352719e1581","name":"ledger.jpg"}]}"#, {
                try await laptop.mailPeer(
                    to: "clerk", peer: "north", text: "The ledger, closed.", actor: "jo",
                    files: [MailFile(hash: "497790947d4666760ce38f3c00e852c71fdb66cae849bae8e9ede352719e1581", name: "ledger.jpg")]
                )
            }),
            // A reaction on a letter, and the empty one that takes it away.
            ("React", #"{"seq":13,"emoji":"👍","actor":"jo"}"#, {
                try await laptop.react(seq: 13, emoji: "👍", actor: "jo")
            }),
            ("React", #"{"seq":13,"emoji":"","actor":"jo"}"#, {
                try await laptop.react(seq: 13, emoji: "", actor: "jo")
            }),
            ("AckUserInbox", #"{"name":"jo","through":51}"#, {
                try await laptop.ackUserInbox(name: "jo", through: 51)
            }),
            ("UserNotifications", #"{"name":"jo","limit":0}"#, {
                let notes = try await laptop.userNotifications(name: "jo", limit: 0)
                XCTAssertEqual(notes.notifications.map(\.seq), [10, 11])
                XCTAssertEqual(notes.last, 11)
            }),
            ("AckUserNotifications", #"{"name":"jo","through":11}"#, {
                try await laptop.ackUserNotifications(name: "jo", through: 11)
            }),
            ("UserAsks", #"{"name":"jo"}"#, {
                let asks = try await laptop.userAsks(name: "jo")
                XCTAssertEqual(asks.open.map(\.ask), [3, 7, 9])
                XCTAssertTrue(asks.open[0].weight.isEmpty)
                XCTAssertEqual(asks.open[1].weight.map(\.kind), ["as-user"])
                XCTAssertEqual(asks.open[1].identity?.sender, "U024BE7LH")
                XCTAssertEqual(asks.open[2].run?.command, "yardr depot tidy --merged")
                XCTAssertEqual(asks.decided.map(\.state), ["declined"])
                // An older yard's rows carry none of the default fields: each
                // reads as a plain wait and a plain decision.
                XCTAssertTrue(asks.open.allSatisfy { $0.default.isEmpty && $0.defaultAt.isEmpty && $0.waitsOnPerson })
                XCTAssertEqual(asks.decided.map(\.byDefault), [false])
                XCTAssertEqual(asks.decided.map(\.answeredAt), [""])
            }),
            // The open asks alone: the rows UserAsks has, and no decided key,
            // so nothing of the history is read or told of.
            ("UserOpenAsks", #"{"name":"jo"}"#, {
                let queue = try await laptop.userOpenAsks(name: "jo")
                XCTAssertEqual(queue.open.map(\.ask), [3, 7, 9])
                XCTAssertEqual(queue.open[1].weight.map(\.kind), ["as-user"])
                XCTAssertEqual(queue.open[2].run?.command, "yardr depot tidy --merged")
                XCTAssertNil(queue.decided, "the open-only path says nothing of the history")
            }),
            // No viewer is sent: the yard reads a device's viewer from its
            // token.
            ("Flows", "{}", {
                let flows = try await laptop.flows()
                XCTAssertEqual(flows.travelling, 7)
                XCTAssertEqual(flows.depots.map(\.name), ["yard", "drafts"])
                let stages = flows.depots[0].flows[0].stages
                let new = stages.first { $0.stage == "new" }!
                XCTAssertEqual(new.lamp, "fault")
                XCTAssertEqual(new.limit, 4)
                XCTAssertEqual(new.taken, 2)
                let train = new.beads.first { $0.working }!
                XCTAssertEqual(train.worker, "herdr train-new")
                XCTAssertEqual(train.group, "muse-builders")
                XCTAssertEqual(train.kind, "claude")
                XCTAssertEqual(train.model, "opus")
                XCTAssertEqual(new.beads.first { !$0.working }?.remark, "blocked by yd-train")
                // The backlog serves no group and no seats.
                let backlog = stages.first { $0.stage == "backlog" }!
                XCTAssertEqual(backlog.beads.count, 12)
                XCTAssertEqual(backlog.group, "")
                XCTAssertNil(backlog.limit)
                XCTAssertNil(backlog.taken)
                XCTAssertEqual(flows.depots[0].elsewhere.map(\.bead), ["yd-fence"])
                XCTAssertEqual(flows.unassigned.map(\.bead), ["yd-crm"])
            }),
            ("Search", #"{"words":"links","full":true,"all":false}"#, {
                let found = try await laptop.search(words: "links", full: true, all: false)
                XCTAssertEqual(found.beads.map(\.id), ["yd-links", "yd-notes"])
                XCTAssertEqual(found.beads.map(\.inside), ["note", ""])
                XCTAssertEqual(found.beads.map(\.status), ["open", "closed"])
                XCTAssertEqual(found.depots, [FoundName(name: "yard")])
                XCTAssertEqual(found.lines, [FoundLine(name: "default", depot: "yard")])
                XCTAssertEqual(found.crew, [FoundName(name: "yardmaster")])
                XCTAssertEqual(found.more, 3)
                XCTAssertTrue(found.cut)
            }),
            // One depot's line, whole: its flows with their stages, who
            // serves each, the stage files and the prompts.
            ("Line", #"{"depot":"yard"}"#, {
                let line = try await laptop.line(depot: "yard")
                XCTAssertEqual(line.depot, "yard")
                XCTAssertEqual(line.kind, "git")
                XCTAssertEqual(line.flows.count, 2)
                XCTAssertEqual(line.flows[1].type, "release")
                // A dir depot's directory flow names its directory
                // beside its source; the canned depot is git, so its
                // flows carry none, and a fragment pins the key.
                XCTAssertEqual(line.flows[0].directory, "")
                let dirFlow = try JSONDecoder().decode(
                    DepotLineFlow.self,
                    from: Data(#"{"name": "default", "source": "repo (directory)", "directory": "flows", "stages": []}"#.utf8)
                )
                XCTAssertEqual(dirFlow.directory, "flows")
                XCTAssertEqual(line.flows[0].warnings, ["bead yd-stray: it is not routed and waits until someone advances it (yardr bead advance yd-stray --to <stage>)"])
                let stages = line.flows[0].stages
                XCTAssertEqual(stages.map(\.stage), ["new", "review", "merged"])
                XCTAssertEqual(stages[0].next, ["review"])
                XCTAssertEqual(stages[0].open, 2)
                XCTAssertEqual(stages[0].warnings, [])
                XCTAssertEqual(stages[0].route?.id, "yard default new")
                XCTAssertEqual(stages[0].route?.scope, "this depot's own")
                XCTAssertEqual(stages[0].route?.filters, DepotLineFilters())
                XCTAssertEqual(stages[0].route?.limit, 4)
                XCTAssertEqual(
                    stages[0].otherRoutes,
                    [DepotLineOtherRoute(
                        id: "yard P0 new",
                        scope: "yard-wide",
                        filters: DepotLineFilters(type: "task", labels: ["topic:trains"], priority: "P0", originator: "jo"),
                        group: "muse-builders"
                    )]
                )
                XCTAssertEqual(stages[0].stageFile?.path, "flows/default/new.md")
                XCTAssertEqual(stages[0].stageFile?.text, "A builder implements the bead here.")
                let builders = stages[0].route?.chain.first
                XCTAssertEqual(builders?.condition, "Weekly<80")
                XCTAssertEqual(builders?.runner, "herdr")
                XCTAssertEqual(builders?.kind, "claude")
                XCTAssertEqual(builders?.model, "opus")
                XCTAssertEqual(builders?.prompt?.source, "depot")
                XCTAssertEqual(builders?.prompt?.found, "roles/builder.9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08.md")
                XCTAssertEqual(builders?.prompt?.commit, "da39a3ee5e6b4b0d3255bfef95601890afd80709")
                XCTAssertEqual(builders?.prompt?.digest, "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08")
                XCTAssertEqual(builders?.prompt?.carriable, true)
                XCTAssertEqual(builders?.prompt?.why, "")
                XCTAssertEqual(stages[1].next, ["new", "merged"])
                XCTAssertEqual(stages[1].open, 1)
                XCTAssertEqual(
                    stages[1].outcomes,
                    [
                        DepotLineOutcome(name: "done", to: "merged"),
                        DepotLineOutcome(name: "changes", to: "new", max: 3, then: "merged"),
                    ]
                )
                XCTAssertEqual(stages[1].route?.chain.first?.prompt?.error, "open roles/reviewer.md: no such file")
                XCTAssertEqual(stages[1].route?.chain.first?.prompt?.tried.count, 2)
                XCTAssertTrue(stages[2].terminal)
                XCTAssertEqual(line.flows[1].stages[0].route?.chain.first?.members, ["mckean"])
                XCTAssertEqual(line.crew.map(\.name), ["yardmaster", "signalman"])
                XCTAssertEqual(line.crew[0].prompt?.text, "You keep the yard.")
                XCTAssertEqual(line.crew[0].prompt?.found, "/home/jo/.yardr/prompts/yardmaster.md")
                XCTAssertEqual(line.crew[0].prompt?.carriable, false)
                XCTAssertEqual(line.crew[0].prompt?.why, "it is a relative path, read against each depot")
                XCTAssertNil(line.crew[1].prompt)
            }),
            ("Bead", #"{"bead":"yd-links"}"#, {
                let bead = try await laptop.bead("yd-links")
                let ask = bead.asks[0]
                XCTAssertEqual(ask.options.map(\.label), ["Move them now", "After Friday", "You decide"])
                XCTAssertEqual(ask.recommend, 1)
                XCTAssertEqual(ask.why, "the test passed")
                XCTAssertEqual(ask.state, "open")
                XCTAssertEqual(ask.about.map(\.id), ["yd-train"])
                XCTAssertEqual(ask.about.map(\.title), ["Release train"])
                XCTAssertEqual(ask.about.map(\.stage), ["new"])
                // An older yard says nothing of a default or of the bead's
                // status: no default, and an open bead. Nor does a card with
                // no follow-on command say any.
                XCTAssertEqual(ask.default, [])
                XCTAssertEqual(ask.defaultAt, "")
                XCTAssertFalse(ask.byDefault)
                XCTAssertEqual(ask.picks, [])
                XCTAssertEqual(ask.follows, [])
                XCTAssertFalse(ask.several)
                XCTAssertEqual(ask.recommended, [])
                XCTAssertEqual(bead.status, "")
            }),
            // An ask that takes several picks (`several`, `recommended`, beside
            // `recommend`, which stays the first).
            ("Bead", #"{"bead":"yd-several"}"#, {
                let ask = try await laptop.bead("yd-several").asks[0]
                XCTAssertTrue(ask.several)
                XCTAssertEqual(ask.recommend, 1)
                XCTAssertEqual(ask.recommended, [1, 3])
                XCTAssertEqual(ask.why, "both affect the release")
                XCTAssertEqual(ask.options.count, 5)
            }),
            // A run card's follow-on commands (`follows`, beside `run`): each
            // its ask, its command whole and its argv, what it does and its own
            // weight, in the order they run, and under a run ask no option.
            // The card's own weight holds every class of theirs.
            ("Bead", #"{"bead":"yd-chain"}"#, {
                let ask = try await laptop.bead("yd-chain").asks[0]
                XCTAssertEqual(ask.follows.map(\.ask), [32, 33])
                XCTAssertEqual(ask.follows.map(\.option), [0, 0])
                XCTAssertEqual(ask.follows[0].command, "yardr group set pr-reviewers model=opus")
                XCTAssertEqual(ask.follows[0].argv, ["group", "set", "pr-reviewers", "model=opus"])
                XCTAssertEqual(ask.follows[0].does, ["sets the model of the group pr-reviewers to opus"])
                XCTAssertEqual(ask.follows[0].weight, [])
                XCTAssertEqual(ask.follows[1].weight, [AskWeight(kind: "trust", line: "widens who the yard listens to: the group pr-reviewers may call the source github")])
                XCTAssertEqual(ask.weight.map(\.kind), ["trust"])
            }),
            // A question's: under the option whose pick runs it.
            ("Bead", #"{"bead":"yd-land"}"#, {
                let ask = try await laptop.bead("yd-land").asks[0]
                XCTAssertEqual(ask.follows.map(\.option), [1])
                XCTAssertEqual(ask.follows.map(\.command), ["yardr depot tidy --merged"])
                XCTAssertEqual(ask.follows[0].does, ["removes the worktrees of landed beads"])
            }),
            // A note's files are read as a letter's are: a note without any
            // reads as ever, another keeps each file's hash, kind, size and
            // name, and the name a file has none of reads empty.
            ("Bead", #"{"bead":"yd-shots"}"#, {
                let notes = try await laptop.bead("yd-shots").notes
                XCTAssertEqual(notes.map(\.author), ["builder", "builder"])
                XCTAssertEqual(notes[0].files, [])
                XCTAssertEqual(notes[1].text, "The shot.")
                XCTAssertEqual(notes[1].files, [
                    BlobRef(hash: Canned.shotHash, kind: "image/png", bytes: 4160, name: "shot.png"),
                    BlobRef(hash: Canned.pageHash, kind: "text/html; charset=utf-8", bytes: 900, name: "page.html"),
                    BlobRef(hash: Canned.bareHash, kind: "application/octet-stream", bytes: 12, name: ""),
                ])
            }),
            // A run ask's files (`run.files`): each text the ask carries
            // beside its command, in the yard's order, its name and its
            // whole text. What an older yard sends beside them, the
            // sentences, the back command and the carried declarations, is
            // read by no one.
            ("Bead", #"{"bead":"yd-source"}"#, {
                let run = try await laptop.bead("yd-source").asks[0].run
                XCTAssertEqual(run?.command, "yardr source add ledger.yaml")
                XCTAssertEqual(run?.description, "Add a source to the yard")
                XCTAssertEqual(run?.files, [
                    RunFile(name: "ledger.yaml", text: "name: ledger\nabout: The ledger service\ncalls:\n  read:\n    about: Read an entry\n    in: {}\n    out: {}\n"),
                    RunFile(name: "ping", text: "exec curl --fail --silent \"$LEDGER_BASE/ping\"\n"),
                    RunFile(name: "limits", text: "exec curl --fail --silent \"$LEDGER_BASE/limits\"\n"),
                ])
            }),
            // A card that carries none: `files` left out is none, and so is
            // null.
            ("Bead", #"{"bead":"yd-tidy"}"#, {
                let run = try await laptop.bead("yd-tidy").asks[0].run
                XCTAssertEqual(run?.command, "yardr depot tidy --merged")
                XCTAssertEqual(run?.files, [])
                let null = try JSONDecoder().decode(Run.self, from: Data(#"{"command":"yardr doctor","files":null}"#.utf8))
                XCTAssertEqual(null.files, [])
            }),
            // The marks of a secret ask: the login a code goes to, the
            // harness an API key is for, the user whose own login it is.
            ("Bead", #"{"bead":"yd-login"}"#, {
                let secret = try await laptop.bead("yd-login").asks[0].secret
                XCTAssertEqual(secret?.env, ["INPUT"])
                XCTAssertEqual(secret?.login, "claude-ab12")
                XCTAssertEqual(secret?.harness, "")
                XCTAssertEqual(secret?.as, "")
            }),
            ("Bead", #"{"bead":"yd-key"}"#, {
                let secret = try await laptop.bead("yd-key").asks[0].secret
                XCTAssertEqual(secret?.harness, "claude")
                XCTAssertEqual(secret?.crew, "yardmaster")
                XCTAssertEqual(secret?.login, "")
            }),
            ("Bead", #"{"bead":"yd-own"}"#, {
                let secret = try await laptop.bead("yd-own").asks[0].secret
                XCTAssertEqual(secret?.login, "claude-ab13")
                XCTAssertEqual(secret?.as, "hal")
            }),
            ("AnswerAsk", #"{"bead":"yd-links","ask":3,"option":1,"words":"move them tonight","actor":"jo"}"#, {
                try await laptop.answerAsk(bead: "yd-links", ask: 3, option: 1, words: "move them tonight", actor: "jo")
            }),
            // Weighed goes only where it is true, and words only
            // where said.
            ("AnswerAsk", #"{"bead":"yd-map","ask":7,"option":2,"actor":"jo","weighed":true}"#, {
                try await laptop.answerAsk(bead: "yd-map", ask: 7, option: 2, words: "", actor: "jo", weighed: true)
            }),
            // Run approvals carry weighed and no run.ask values.
            ("ApproveAsk", #"{"bead":"yd-tidy","ask":9,"actor":"jo","weighed":true}"#, {
                // No other approval answers a pairing.
                let pairing = try await laptop.approveAsk(bead: "yd-tidy", ask: 9, actor: "jo", weighed: true)
                XCTAssertNil(pairing)
            }),
            ("ApproveAsk", #"{"bead":"yd-tidy","ask":9,"actor":"jo"}"#, {
                try await laptop.approveAsk(bead: "yd-tidy", ask: 9, actor: "jo")
            }),
            // A card with follow-on commands says how many the screen drew,
            // an approval and a pick alike, and only above 0.
            ("ApproveAsk", #"{"bead":"yd-chain","ask":31,"actor":"jo","weighed":true,"shown":2}"#, {
                try await laptop.approveAsk(bead: "yd-chain", ask: 31, actor: "jo", weighed: true, shown: 2)
            }),
            ("AnswerAsk", #"{"bead":"yd-land","ask":41,"option":1,"actor":"jo","shown":1}"#, {
                try await laptop.answerAsk(bead: "yd-land", ask: 41, option: 1, words: "", actor: "jo", shown: 1)
            }),
            ("AnswerAsk", #"{"bead":"yd-map","ask":7,"option":2,"words":"hal","actor":"jo","weighed":true,"shown":3}"#, {
                try await laptop.answerAsk(bead: "yd-map", ask: 7, option: 2, words: "hal", actor: "jo", weighed: true, shown: 3)
            }),
            // Several picks send `picks` without `option` when 2 or more, and
            // `option` alone without `picks` for one (so an older yard takes it).
            ("AnswerAsk", #"{"bead":"yd-several","ask":51,"picks":[1,3],"actor":"jo"}"#, {
                try await laptop.answerAsk(bead: "yd-several", ask: 51, option: 0, words: "", actor: "jo", picks: [1, 3])
            }),
            ("AnswerAsk", #"{"bead":"yd-several","ask":51,"option":2,"actor":"jo"}"#, {
                try await laptop.answerAsk(bead: "yd-several", ask: 51, option: 0, words: "", actor: "jo", picks: [2])
            }),
            ("ApproveAsk", #"{"bead":"yd-tidy","ask":9,"actor":"jo","weighed":true}"#, {
                try await laptop.approveAsk(bead: "yd-tidy", ask: 9, actor: "jo", weighed: true, shown: 0)
            }),
            // A pairing card's approval answers the pairing it opened, once,
            // as the call's return: the QR string as the yard made it, whole.
            ("ApproveAsk", #"{"bead":"yd-pair","ask":65,"actor":"jo","weighed":true}"#, {
                let key = channelPublicString(Data(repeating: 0x2A, count: 32))
                let qr = "https://my.yardr.dev#K7QM-2XPD#laptop#\(key)"
                self.fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, Canned.pairingApproved(
                    address: "https://my.yardr.dev", expires: "2026-10-08T09:30:00Z", qr: qr, yard: "laptop", channelKey: key
                )))
                let pairing = try await laptop.approveAsk(bead: "yd-pair", ask: 65, actor: "jo", weighed: true)
                XCTAssertEqual(pairing, Pairing(
                    user: "jo", device: "watch", code: "K7QM-2XPD", address: "https://my.yardr.dev", yard: "laptop",
                    expires: parseInstant("2026-10-08T09:30:00Z")!, channelKey: key, qr: qr
                ))
            }),
            // End names the user and nothing else: the device's own.
            ("DevicePairCloseSelf", #"{"user":"jo"}"#, {
                try await laptop.devicePairCloseSelf(user: "jo")
            }),
            // The phone sends each value under the name the ask asks for,
            // with weighed where it is true.
            ("GiveSecret", #"{"bead":"yd-login","ask":34,"values":{"INPUT":"the-code"},"actor":"jo","weighed":true}"#, {
                try await laptop.giveSecret(bead: "yd-login", ask: 34, values: ["INPUT": "the-code"], actor: "jo", weighed: true)
            }),
            ("GiveSecret", #"{"bead":"yd-two","ask":71,"values":{"PROOF_ONE":"synthetic-id","PROOF_TWO":"synthetic-secret"},"actor":"jo","weighed":true}"#, {
                try await laptop.giveSecret(bead: "yd-two", ask: 71, values: ["PROOF_ONE": "synthetic-id", "PROOF_TWO": "synthetic-secret"], actor: "jo", weighed: true)
            }),
            ("GiveSecret", #"{"bead":"yd-login","ask":34,"values":{"INPUT":"the-code"},"actor":"jo"}"#, {
                try await laptop.giveSecret(bead: "yd-login", ask: 34, values: ["INPUT": "the-code"], actor: "jo")
            }),
            // A code card's value, which the yard holds in memory, read by
            // bead and ask as the user the card is to: the call's return,
            // white space around it left out.
            ("LoginCode", #"{"bead":"yd-code","ask":41,"actor":"jo"}"#, {
                self.fake.nextFor(yard: "laptop", path: "/user/call/LoginCode", .json(200, #"{"result": {"code": " ABCD-1234\n"}}"#))
                let code = try await laptop.loginCode(bead: "yd-code", ask: 41, actor: "jo")
                XCTAssertEqual(code, LoginCode(value: "ABCD-1234"))
            }),
            // A page's outside links, listed, made and ended, and a link that
            // follows the current version has none named. A link is listed with
            // its address where the yard tells it, but for white space around
            // it: none where the yard tells none, a blank one or no string.
            ("LinksOfPage", #"{"page":"yd-report","actor":"jo"}"#, {
                self.fake.nextFor(yard: "laptop", path: "/user/call/LinksOfPage", .json(200, #"""
                {"result": [
                  {"id": "5d3a9f12", "page": "yd-report", "version": 1, "expires": "2026-10-08T09:30:00Z", "by": "jo", "at": "2026-10-01T09:30:00Z",
                   "address": " https://s-41.preview.example.net/Zk3vQ9x\n"},
                  {"id": "3f9a1c02", "page": "yd-report", "expires": "2026-10-08T09:30:00Z", "by": "jo", "at": "2026-10-01T09:30:00Z"},
                  {"id": "8be40d67", "page": "yd-report", "address": "  \n"},
                  {"id": "17c6e0b4", "page": "yd-report", "address": 7}
                ]}
                """#))
                let links = try await laptop.linksOfPage(page: "yd-report", actor: "jo")
                XCTAssertEqual(links, [
                    OutsideLink(id: "5d3a9f12", page: "yd-report", version: 1, expires: "2026-10-08T09:30:00Z",
                                by: "jo", at: "2026-10-01T09:30:00Z", address: "https://s-41.preview.example.net/Zk3vQ9x"),
                    OutsideLink(id: "3f9a1c02", page: "yd-report", expires: "2026-10-08T09:30:00Z",
                                by: "jo", at: "2026-10-01T09:30:00Z"),
                    OutsideLink(id: "8be40d67", page: "yd-report"),
                    OutsideLink(id: "17c6e0b4", page: "yd-report"),
                ])
            }),
            ("MakePageLink", #"{"page":"yd-report","version":0,"days":7,"actor":"jo"}"#, {
                self.fake.nextFor(yard: "laptop", path: "/user/call/MakePageLink", .json(200, #"""
                {"result": {"id": "3f9a1c02", "page": "yd-report", "expires": "2026-10-08T09:30:00Z", "by": "jo",
                  "at": "2026-10-01T09:30:00Z", "address": "https://s-41.preview.example.net/Zk3vQ9x"}}
                """#))
                let made = try await laptop.makePageLink(page: "yd-report", version: 0, days: 7, actor: "jo")
                XCTAssertEqual(made.address, "https://s-41.preview.example.net/Zk3vQ9x")
                XCTAssertEqual(made.link, OutsideLink(id: "3f9a1c02", page: "yd-report", expires: "2026-10-08T09:30:00Z",
                                                      by: "jo", at: "2026-10-01T09:30:00Z", address: made.address))
            }),
            ("EndPageLink", #"{"page":"yd-report","link":"8be40d67","actor":"jo"}"#, {
                self.fake.nextFor(yard: "laptop", path: "/user/call/EndPageLink",
                                  .json(200, #"{"result": {"id": "8be40d67", "page": "yd-report", "version": 1}}"#))
                let ended = try await laptop.endPageLink(page: "yd-report", link: "8be40d67", actor: "jo")
                XCTAssertEqual(ended, OutsideLink(id: "8be40d67", page: "yd-report", version: 1))
            }),
            ("DeferAsk",#"{"bead":"yd-links","ask":4,"actor":"jo"}"#, {
                try await laptop.deferAsk(bead: "yd-links", ask: 4, actor: "jo")
            }),
            ("DeclineAsk", #"{"bead":"yd-greet","ask":5,"words":"the greeting can wait","actor":"jo"}"#, {
                try await laptop.declineAsk(bead: "yd-greet", ask: 5, words: "the greeting can wait", actor: "jo")
            }),
            // A switch goes on with weighed, and only on: an off sends none
            // (the yard's takes none), whatever the caller says of it, and an
            // on not weighed sends none either, for the yard to refuse.
            ("SetSwitch", #"{"key":"shell_cards","on":true,"actor":"jo","weighed":true}"#, {
                let change = try await laptop.setSwitch(key: "shell_cards", on: true, actor: "jo", weighed: true)
                XCTAssertEqual(change, SwitchChange(key: "shell_cards", was: false, now: true))
            }),
            ("SetSwitch", #"{"key":"shell_cards","on":false,"actor":"jo"}"#, {
                _ = try await laptop.setSwitch(key: "shell_cards", on: false, actor: "jo")
            }),
            ("SetSwitch", #"{"key":"shell_cards","on":false,"actor":"jo"}"#, {
                _ = try await laptop.setSwitch(key: "shell_cards", on: false, actor: "jo", weighed: true)
            }),
            ("SetSwitch", #"{"key":"shell_cards","on":true,"actor":"jo"}"#, {
                _ = try await laptop.setSwitch(key: "shell_cards", on: true, actor: "jo")
            }),
            // What a session's agent did last, its words and when; `{}`, where
            // the yard has nothing to say, is neither.
            ("SessionAction", #"{"session":"yardmaster"}"#, {
                let act = try await laptop.sessionAction(session: "yardmaster")
                XCTAssertEqual(act, SessionAction(text: "Reading window.rs", at: "2026-10-08T09:30:00Z"))
            }),
            ("SessionAction", #"{"session":"relief"}"#, {
                self.fake.nextFor(yard: "laptop", path: "/user/call/SessionAction", .json(200, #"{"result": {}}"#))
                let none = try await laptop.sessionAction(session: "relief")
                XCTAssertEqual(none, SessionAction())
            }),
        ]
        for (method, args, run) in calls {
            try await run()
            let request = fake.taken()
            XCTAssertEqual(request.method, "POST", method)
            XCTAssertEqual(request.path, "/user/call/\(method)", method)
            assertBody(request, args)
            assertHeaders(request, token: f.laptopToken, yard: "laptop", session: f.session)
        }
        // A yard from before yardr v0.15.0 takes no argument on Flows and
        // refuses a name it does not know (`argument "viewer": Flows has
        // none of that name (it takes none)`): the board is still read.
        fake.setTakes(yardName: "laptop", method: "Flows", [])
        let older = try await laptop.flows()
        XCTAssertEqual(older.depots.map(\.name), ["yard", "drafts"])
        assertBody(fake.taken(), "{}")
    }

    // An ask's default as docs/api.md has it (yardr-mxa8), read from the queue
    // and from the bead: the numbers the yard takes and when, and on an answer
    // that stands the yard's, when it took it and every pick of an ask that
    // took several. A row without them reads as none, and a bead says its
    // status only when the yard does (yardr-zkec).
    func testAnAsksDefaultIsReadFromTheQueueAndTheBead() throws {
        let asks = try JSONDecoder().decode(Asks.self, from: Data(#"""
        {"open": [
          {"bead": "yd-links", "bead_title": "Move the links", "ask": 73, "question": "Which name does the new tool take?",
           "asker": "yardmaster", "since": "2026-10-08T09:00:00Z", "default": [1, 3], "default_at": "2026-10-08T09:30:00Z",
           "several": true, "recommended": [1, 3]},
          {"bead": "yd-links", "ask": 74, "question": "Plain?", "asker": "yardmaster", "since": "2026-10-08T09:00:00Z"}
        ], "decided": [
          {"bead": "yd-links", "ask": 72, "question": "Which flag?", "state": "answered", "option": 1, "option_label": "retain",
           "picks": [1, 2], "pick_labels": ["retain", "drop"], "default": [1, 2], "default_at": "2026-10-08T09:30:00Z",
           "by_default": true, "answered_at": "2026-10-08T09:45:00Z"},
          {"bead": "yd-links", "ask": 70, "question": "Which look?", "state": "answered", "option": 1, "option_label": "Dark",
           "default": [2], "default_at": "2026-10-08T09:30:00Z"}
        ]}
        """#.utf8))
        XCTAssertEqual(asks.open.map(\.default), [[1, 3], []])
        XCTAssertEqual(asks.open.map(\.defaultAt), ["2026-10-08T09:30:00Z", ""])
        XCTAssertEqual(asks.open.map(\.several), [true, false])
        XCTAssertEqual(asks.open.map(\.recommended), [[1, 3], []])
        XCTAssertEqual(asks.open.map(\.waitsOnPerson), [false, true])
        XCTAssertEqual(asks.decided.map(\.byDefault), [true, false])
        XCTAssertEqual(asks.decided[0].answeredAt, "2026-10-08T09:45:00Z")
        XCTAssertEqual(asks.decided[0].picks, [1, 2])
        XCTAssertEqual(asks.decided[0].pickLabels, ["retain", "drop"])
        XCTAssertEqual(asks.decided[1].picks, [])
        XCTAssertEqual(asks.decided[1].pickLabels, [])
        XCTAssertEqual(asks.decided[1].default, [2], "a person answered first: the default is the ask's own, taken by nobody")
        XCTAssertEqual(asks.decided[1].answeredAt, "")

        let bead = try JSONDecoder().decode(Bead.self, from: Data(#"""
        {"id": "yd-links", "title": "Move the links", "stage": "merged", "status": "closed", "asks": [
          {"ask": 72, "options": [{"label": "retain"}, {"label": "drop"}], "several": true, "recommend": 1, "recommended": [1, 2],
           "state": "answered", "option": 1, "picks": [1, 2],
           "default": [1, 2], "default_at": "2026-10-08T09:30:00Z", "by_default": true, "answered_at": "2026-10-08T09:45:00Z"}
        ]}
        """#.utf8))
        XCTAssertEqual(bead.status, "closed")
        let ask = bead.asks[0]
        XCTAssertTrue(ask.several)
        XCTAssertEqual(ask.recommended, [1, 2])
        XCTAssertEqual([ask.default, ask.picks], [[1, 2], [1, 2]])
        XCTAssertEqual([ask.defaultAt, ask.answeredAt], ["2026-10-08T09:30:00Z", "2026-10-08T09:45:00Z"])
        XCTAssertTrue(ask.byDefault)
        XCTAssertTrue(ask.takenByDefault)
        XCTAssertTrue(ask.files.isEmpty, "an ask without files decodes as empty")
        XCTAssertTrue(ask.options.allSatisfy { $0.file == nil }, "options without file decode as nil")

        // An ask carrying context files and per-option files decodes them as
        // BlobRefs on both BeadAsk and OpenAsk; absent fields stay empty/nil.
        let picHash = String(repeating: "a", count: 64)
        let txtHash = String(repeating: "b", count: 64)
        let pdfHash = String(repeating: "c", count: 64)
        let withFiles = try JSONDecoder().decode(BeadAsk.self, from: Data(#"""
        {"ask": 88, "question": "Which draft?",
         "files": [{"hash": "\#(picHash)", "type": "image/png", "bytes": 420, "name": "before.png"},
                   {"hash": "\#(txtHash)", "type": "text/html; charset=utf-8", "bytes": 900, "page_kind": "deck"}],
         "options": [
           {"label": "Draft A", "consequence": "shorter", "file": {"hash": "\#(txtHash)", "type": "text/plain; charset=utf-8", "bytes": 128, "name": "a.txt"}},
           {"label": "Draft B", "file": {"hash": "\#(pdfHash)", "type": "application/pdf", "bytes": 2048}},
           {"label": "You decide"}
         ]}
        """#.utf8))
        // A page's file says what the page is; any other file says nothing.
        XCTAssertEqual(withFiles.files, [
            BlobRef(hash: picHash, kind: "image/png", bytes: 420, name: "before.png"),
            BlobRef(hash: txtHash, kind: "text/html; charset=utf-8", bytes: 900, pageKind: "deck"),
        ])
        XCTAssertEqual(blobRefs(.array([.object(["hash": .string(txtHash), "page_kind": .string("board")])])).first?.pageKind, "board", "a mail event's files too")
        XCTAssertEqual(withFiles.options[0].file, BlobRef(hash: txtHash, kind: "text/plain; charset=utf-8", bytes: 128, name: "a.txt"))
        XCTAssertEqual(withFiles.options[1].file, BlobRef(hash: pdfHash, kind: "application/pdf", bytes: 2048, name: ""))
        XCTAssertNil(withFiles.options[2].file)

        let openWithFiles = try JSONDecoder().decode(OpenAsk.self, from: Data(#"""
        {"bead": "yd-files", "ask": 88,
         "files": [{"hash": "\#(pdfHash)", "type": "application/pdf", "bytes": 2048, "name": "brief.pdf"}],
         "options": [{"label": "One", "file": {"hash": "\#(picHash)", "type": "image/jpeg", "bytes": 99, "name": "one.jpg"}}]}
        """#.utf8))
        XCTAssertEqual(openWithFiles.files.map(\.name), ["brief.pdf"])
        XCTAssertEqual(openWithFiles.options.first?.file?.kind, "image/jpeg")

        try checkFollowOnIsReadFromTheQueueAndWhatIsMissingReadsAsNothing()
    }

    // The open asks are read alone, and the whole queue only from a yard
    // that answers UserOpenAsks as a call it does not have, in the yard's
    // whole words; any other refusal is the caller's, with no second read.
    func testTheOpenQueueFallsBackToTheWholeOneOnTheOldYardsWordsAlone() async throws {
        let f = try fixtures()
        let laptop = f.laptop
        let path = "/user/call/UserOpenAsks"

        // A current yard: one call, the open asks, no history, and the
        // same cards a whole read lists.
        let current = try await laptop.userOpenAsks(name: "jo")
        let whole = try await laptop.userAsks(name: "jo")
        XCTAssertEqual(fake.allRequests.map(\.path), [path, "/user/call/UserAsks"])
        XCTAssertNil(current.decided)
        XCTAssertEqual(current.open, whole.open, "open cards match a full read")
        try await checkCardWithFollowOnsAndItsApprovalAreReadAsYardrServesThem()

        // An old yard, which remembers nothing between reads: each read is
        // the small refusal and then the whole queue, applied whole.
        let beforeFallback = fake.allRequests.count
        fake.setAlways(yard: "laptop", path: path) { .refused("no such method UserOpenAsks") }
        for _ in 0..<2 {
            let old = try await laptop.userOpenAsks(name: "jo")
            XCTAssertEqual(old.open, whole.open)
            XCTAssertEqual(old.decided, whole.decided)
            XCTAssertEqual(old.decided?.map(\.state), ["declined"])
        }
        XCTAssertEqual(
            fake.allRequests.dropFirst(beforeFallback).map(\.path),
            [path, "/user/call/UserAsks", path, "/user/call/UserAsks"]
        )
        for request in fake.allRequests.dropFirst(beforeFallback) {
            assertBody(request, #"{"name":"jo"}"#)
        }

        // Anything else the yard says comes back as it stands, from the one
        // call: another code, the words with more after them, another
        // call's words, a plain refusal, and a yard that is not there.
        let others: [(FakeResponse, ApiError)] = [
            (.refused("no such method UserOpenAsks", code: "not_found"), .refused(code: "not_found", message: "no such method UserOpenAsks")),
            (.refused("no such method UserOpenAsks (try UserAsks)"), .refused(code: "error", message: "no such method UserOpenAsks (try UserAsks)")),
            (.refused("no such method UserAsks"), .refused(code: "error", message: "no such method UserAsks")),
            (.refused("the yard is busy"), .refused(code: "error", message: "the yard is busy")),
            (.away(), .away),
        ]
        for (answer, expected) in others {
            fake.setAlways(yard: "laptop", path: path) { answer }
            let before = fake.allRequests.count
            let error = await raisedApiError { _ = try await laptop.userOpenAsks(name: "jo") }
            XCTAssertEqual(error, expected)
            XCTAssertEqual(fake.allRequests.dropFirst(before).map(\.path), [path], "\(expected): no second read")
        }
    }

    // A yard from before SetSwitch refuses the call as a method it does not
    // have, in the whole words the Shell cards row reads for the old-yard
    // sentence; any other refusal of the call is the yard's own words.
    func testAYardFromBeforeSetSwitchRefusesItAsAMethodItDoesNotHave() async throws {
        let f = try fixtures()
        let path = "/user/call/SetSwitch"
        fake.setAlways(yard: "laptop", path: path) { .refused("no such method SetSwitch") }
        let old = await raisedApiError { _ = try await f.laptop.setSwitch(key: "shell_cards", on: true, actor: "jo", weighed: true) }
        XCTAssertEqual(old, .refused(code: "error", message: "no such method SetSwitch"))
        XCTAssertTrue(old.isNoSuchMethod("SetSwitch"))
        XCTAssertEqual(SettingSwitch.shellCards.refusal(old), SettingSwitch.shellCards.tooOld)
        // One call, made once: an old yard has nothing to fall back to.
        XCTAssertEqual(fake.allRequests.map(\.path), [path])

        fake.setAlways(yard: "laptop", path: path) { .refused("turning shell_cards on is weighty code: it takes weighed") }
        let refused = await raisedApiError { _ = try await f.laptop.setSwitch(key: "shell_cards", on: true, actor: "jo") }
        XCTAssertFalse(refused.isNoSuchMethod("SetSwitch"))
        XCTAssertEqual(SettingSwitch.shellCards.refusal(refused), "turning shell_cards on is weighty code: it takes weighed")
    }

    // An answer whose pairing cannot be shown (no code, no QR or no time it
    // ends) is no pairing: the approval stands, since the yard ran it, and
    // nothing is drawn for a code with no end.
    func testAnApprovalsPairingThatCannotBeShownIsNone() async throws {
        let f = try fixtures()
        for pairing in [
            #""code": "K7QM-2XPD", "qr": "https://x#K7QM-2XPD", "expires": "soon""#,
            #""code": "K7QM-2XPD", "expires": "2026-10-08T09:30:00Z""#,
            #""qr": "https://x#K7QM-2XPD", "expires": "2026-10-08T09:30:00Z""#,
            #""code": 7, "qr": "https://x", "expires": "2026-10-08T09:30:00Z""#,
            #""code": "K7QM-2XPD", "address": "https://x", "expires": "2026-10-08T09:30:00Z", "qr": "https://y#K7QM-2XPD""#,
            #""code": "AAAA-BBBB", "address": "https://x", "expires": "2026-10-08T09:30:00Z", "qr": "https://x#K7QM-2XPD""#,
            #""code": "K7QM-2XPD", "address": "https://x", "yard": "jo", "expires": "2026-10-08T09:30:00Z", "qr": "https://x#K7QM-2XPD#hal""#,
            #""code": "K7QM-2XPD", "address": "https://x", "channel_key": "abc", "expires": "2026-10-08T09:30:00Z", "qr": "https://x#K7QM-2XPD""#,
        ] {
            fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, #"{"result": {"pairing": {\#(pairing)}}}"#))
            let none = try await f.laptop.approveAsk(bead: "yd-pair", ask: 65, actor: "jo", weighed: true)
            XCTAssertNil(none, pairing)
        }
        // Nor does a pairing a yard names with the user or the device left
        // out stop it being shown: the card names them, and the screen
        // takes the card's.
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, #"{"result": {"pairing": {"code": "K7QM-2XPD", "address": "https://x", "qr": "https://x#K7QM-2XPD", "expires": "2026-10-08T09:30:00.250Z"}}}"#))
        let bare = try await f.laptop.approveAsk(bead: "yd-pair", ask: 65, actor: "jo", weighed: true)
        XCTAssertEqual(bare?.code, "K7QM-2XPD")
        XCTAssertEqual(bare?.user, "")
        XCTAssertEqual(bare?.expires, parseInstant("2026-10-08T09:30:00.250Z"))
        try await checkAnApprovalAnswersWhatItsFollowOnsDid(laptop: f.laptop)
    }

    // A card's follow-on commands are read from the queue's rows as from the
    // bead's: a row with none, or with null, reads none; a follow-on's missing
    // fields read as nothing; and what the yard sends beside them that no card
    // draws (`back`, `back_by`) is passed over, as it is on a run.
    private func checkFollowOnIsReadFromTheQueueAndWhatIsMissingReadsAsNothing() throws {
        let asks = try JSONDecoder().decode(Asks.self, from: Data(#"""
        {"open": [
          {"bead": "yd-chain", "ask": 31, "question": "Apply?", "run": {"command": "yardr line apply yardr-packs"},
           "follows": [
             {"ask": 32, "command": "yardr group set pr-reviewers model=opus", "argv": ["group", "set", "pr-reviewers", "model=opus"],
              "does": ["sets the model"], "back": "yardr group set pr-reviewers model=sonnet", "back_by": "the operator"},
             {"ask": 33, "option": 2, "command": "yardr source grant github read", "argv": null, "does": null,
              "weight": [{"class": "trust", "line": "widens who the yard listens to"}]}
           ]},
          {"bead": "yd-tidy", "ask": 9, "question": "Tidy?", "follows": null},
          {"bead": "yd-links", "ask": 3, "question": "Move?"}
        ]}
        """#.utf8))
        XCTAssertEqual(asks.open[0].follows, [
            Follow(ask: 32, command: "yardr group set pr-reviewers model=opus", argv: ["group", "set", "pr-reviewers", "model=opus"], does: ["sets the model"]),
            Follow(ask: 33, option: 2, command: "yardr source grant github read", weight: [AskWeight(kind: "trust", line: "widens who the yard listens to")]),
        ])
        XCTAssertEqual(asks.open[1].follows, [])
        XCTAssertEqual(asks.open[2].follows, [])
    }

    // An approval answers what the card's follow-ons did, beside its pairing:
    // how many ran, which asks wait, and why the first was refused, in the
    // yard's words. `approveAsk` still answers the pairing alone; a card with
    // no follow-ons answers none, and an answer that cannot be read as one
    // answers none, with the approval standing.
    private func checkAnApprovalAnswersWhatItsFollowOnsDid(laptop: YardClient) async throws {
        func approved(_ answer: String) async throws -> Approved {
            fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, answer))
            return try await laptop.approval(bead: "yd-chain", ask: 31, actor: "jo", weighed: true, shown: 2)
        }
        let waiting = #"{"result": {"bead": "yd-chain", "ask": 31, "asker": "yardmaster", "argv": ["line", "apply"], "does": [], "result": "applied", "follows": {"ran": [{"bead": "yd-chain", "ask": 32, "argv": ["group", "set"], "result": "done"}], "wait": [33, 34], "refused": "ask 33 is stale"}}}"#
        let stopped = try await approved(waiting)
        XCTAssertEqual(stopped, Approved(pairing: nil, follows: FollowsRan(ran: 1, wait: [33, 34], refused: "ask 33 is stale")))
        // `approveAsk` is the same call, reading the pairing alone.
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, waiting))
        let pairing = try await laptop.approveAsk(bead: "yd-chain", ask: 31, actor: "jo", weighed: true, shown: 2)
        XCTAssertNil(pairing)
        // The yard leaves out what is empty: all of them ran.
        let all = try await approved(#"{"result": {"follows": {"ran": [{}, {}]}}}"#)
        XCTAssertEqual(all.follows, FollowsRan(ran: 2, wait: [], refused: ""))
        // A card with none answers none, and so does what is no object.
        for none in [#"{"result": {"bead": "yd-tidy", "ask": 9}}"#, #"{"result": {"follows": null}}"#, #"{"result": {"follows": "ran"}}"#, "{}"] {
            let answered = try await approved(none)
            XCTAssertNil(answered.follows, none)
            XCTAssertNil(answered.pairing, none)
        }
        // A pairing and follow-ons in one answer are both answered.
        let both = try await approved(#"{"result": {"pairing": {"user": "jo", "device": "watch", "code": "K7QM-2XPD", "address": "https://x", "expires": "2026-10-08T09:30:00Z", "qr": "https://x#K7QM-2XPD"}, "follows": {"ran": [{}]}}}"#)
        XCTAssertEqual(both.pairing?.code, "K7QM-2XPD")
        XCTAssertEqual(both.follows, FollowsRan(ran: 1, wait: [], refused: ""))
    }

    // What yardr serves of a card with follow-on commands and of the approval of
    // one, as it was served: captured from an isolated yard built from yardr
    // 697274c10 (main after f18a9fdaf, yardr-tcvw), `UserOpenAsks` and the two
    // answers of `ApproveAsk`, one where every command ran and one where the
    // first follow-on had gone stale, with the yard's words for why. Nothing is
    // cut but the bead's notes; the follow-ons stand under the lead as the
    // queue lists them, and are no rows of their own.
    private func checkCardWithFollowOnsAndItsApprovalAreReadAsYardrServesThem() async throws {
        let f = try fixtures()
        let weight = AskWeight(kind: "trust", line: "widens who the yard listens to: the yardmaster may run more of the operator's commands without asking: mail")
        fake.nextFor(yard: "laptop", path: "/user/call/UserOpenAsks", .json(200, #"{"result": {"open": [{"bead": "notes-1nn2", "bead_title": "Give the review stage its reviewers", "topic": "", "ask": 1, "question": "Raise the session limit?", "asker": "yardmaster", "since": "2026-12-09T06:41:51.212832Z", "turn": 0, "run": {"argv": ["settings", "set", "max_sessions", "4"], "command": "yardr settings set max_sessions 4", "description": "Change a setting, as the operator; an empty value unsets it", "does": ["setting max_sessions becomes 4 (now: unset)."], "back": "yardr settings set max_sessions \"\"", "back_by": "only the operator"}, "weight": [{"class": "trust", "line": "widens who the yard listens to: the yardmaster may run more of the operator's commands without asking: mail"}], "follows": [{"ask": 2, "command": "yardr settings set operator_style show", "argv": ["settings", "set", "operator_style", "show"], "does": ["setting operator_style becomes show (now: unset)."]}, {"ask": 3, "command": "yardr settings set yardmaster_delegation mail", "argv": ["settings", "set", "yardmaster_delegation", "mail"], "does": ["setting yardmaster_delegation becomes mail (now: unset)."], "weight": [{"class": "trust", "line": "widens who the yard listens to: the yardmaster may run more of the operator's commands without asking: mail"}]}]}]}}"#))
        let queue = try await f.laptop.userOpenAsks(name: "jo")
        XCTAssertEqual(queue.open.map(\.ask), [1], "the follow-ons are no cards of their own while their lead waits")
        XCTAssertEqual(queue.open[0].weight, [weight], "the card's weight holds the class of the weighty follow-on")
        XCTAssertEqual(queue.open[0].follows, [
            Follow(
                ask: 2, command: "yardr settings set operator_style show", argv: ["settings", "set", "operator_style", "show"],
                does: ["setting operator_style becomes show (now: unset)."]
            ),
            Follow(
                ask: 3, command: "yardr settings set yardmaster_delegation mail", argv: ["settings", "set", "yardmaster_delegation", "mail"],
                does: ["setting yardmaster_delegation becomes mail (now: unset)."], weight: [weight]
            ),
        ])
        XCTAssertEqual(queue.open[0].run?.command, "yardr settings set max_sessions 4")

        // A question's follow-on names the option whose pick runs it.
        fake.nextFor(yard: "laptop", path: "/user/call/UserOpenAsks", .json(200, #"{"result": {"open": [{"bead": "notes-4fyr", "bead_title": "A question with a follow-on", "topic": "", "ask": 11, "question": "Raise the session limit, or leave it?", "asker": "yardmaster", "since": "2026-12-09T06:44:30.1Z", "turn": 0, "follows": [{"ask": 12, "option": 1, "command": "yardr settings set max_sessions 8", "argv": ["settings", "set", "max_sessions", "8"], "does": ["setting max_sessions becomes 8 (now: 6)."]}]}]}}"#))
        let question = try await f.laptop.userOpenAsks(name: "jo")
        XCTAssertEqual(question.open[0].follows.map(\.option), [1])
        XCTAssertEqual(question.open[0].follows.map(\.ask), [12])

        // Every command ran: `ran` holds the lead's follow-ons each as its own
        // approval answers, and the yard leaves `wait` and `refused` out.
        let ran = #"{"result": {"bead": "notes-1nn2", "ask": 1, "asker": "yardmaster", "argv": ["settings", "set", "max_sessions", "4"], "does": ["setting max_sessions becomes 4 (now: unset)."], "result": "max_sessions = 4", "command": "yardr settings set max_sessions 4", "follows": {"ran": [{"bead": "notes-1nn2", "ask": 2, "asker": "yardmaster", "argv": ["settings", "set", "operator_style", "show"], "does": ["setting operator_style becomes show (now: unset)."], "result": "operator_style = show", "command": "yardr settings set operator_style show"}, {"bead": "notes-1nn2", "ask": 3, "asker": "yardmaster", "argv": ["settings", "set", "yardmaster_delegation", "mail"], "does": ["setting yardmaster_delegation becomes mail (now: unset)."], "result": "yardmaster_delegation = mail", "command": "yardr settings set yardmaster_delegation mail"}]}}}"#
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, ran))
        let all = try await f.laptop.approval(bead: "notes-1nn2", ask: 1, actor: "jo", weighed: true, shown: 2)
        XCTAssertEqual(all, Approved(pairing: nil, follows: FollowsRan(ran: 2, wait: [], refused: "")))
        XCTAssertEqual(all.follows.map(ranLine), "Ran it, then 2 more")
        XCTAssertEqual(fake.allRequests.last?.bodyObject()["shown"] as? Int, 2)

        // The first follow-on had gone stale: the lead ran, nothing after it did,
        // and it and the next wait, as cards of their own, with the yard's words.
        let why = "ask 8 was written when setting yardmaster_delegation was another: it was changed since (setting_changed, 9 Dec 07:43, by ada). Nothing ran. Decline it; it is asked again if it is still wanted."
        let stale = #"{"result": {"bead": "notes-vvwh", "ask": 7, "asker": "yardmaster", "argv": ["settings", "set", "max_sessions", "6"], "does": ["setting max_sessions becomes 6 (now: 4)."], "result": "max_sessions = 6", "command": "yardr settings set max_sessions 6", "follows": {"wait": [8, 9], "refused": "\#(why)"}}}"#
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .json(200, stale))
        let stopped = try await f.laptop.approval(bead: "notes-vvwh", ask: 7, actor: "jo", weighed: true, shown: 2)
        XCTAssertEqual(stopped.follows, FollowsRan(ran: 0, wait: [8, 9], refused: why))
        XCTAssertEqual(stopped.follows.map(ranLine), "Ran it; 2 wait: \(why)")
    }

    func testAYardOfItsOwnCarriesTheDeviceTokenAlone() async throws {
        let f = try fixtures()
        let edge = try fake.edge()
        let direct = try edge.yardDirect(device: f.homeToken)
        let head = try await direct.head()
        XCTAssertEqual(head, 151)
        let call = fake.taken()
        XCTAssertEqual(call.path, "/user/call/Head")
        XCTAssertEqual(call.header("Authorization"), "Bearer \(f.homeToken)")
        XCTAssertNil(call.header("X-Edge-Token"))
        XCTAssertNil(call.header("X-Edge-Yard"))
        XCTAssertTrue((call.header("X-Yardr-Client") ?? "").hasPrefix("footplate-ios/"))
        // A yard of its own has no name at the edge.
        let named = await raised(InvalidValueError.self) {
            _ = try edge.yard(device: f.homeToken, session: "", name: "laptop")
        }
        XCTAssertTrue(String(describing: named).contains("no name at the edge"), String(describing: named))
        // The stream too, and a token the yard refuses is pair again,
        // with no edge in it.
        fake.stream(lines: [#"{"seq": 152, "kind": "mail"}"#])
        var seqs: [Int64] = []
        for try await event in direct.events(after: 151) {
            seqs.append(event.seq)
        }
        XCTAssertEqual(seqs, [152])
        let stream = fake.taken()
        XCTAssertEqual(stream.path, "/user/events?after=151")
        XCTAssertEqual(stream.header("Authorization"), "Bearer \(f.homeToken)")
        XCTAssertNil(stream.header("X-Edge-Token"))
        XCTAssertNil(stream.header("X-Edge-Yard"))
        let refused = await raisedApiError {
            _ = try await edge.yardDirect(device: "yardr-dev-unknown").head()
        }
        XCTAssertEqual(refused, .notLetIn)
    }

    func testTheAccountsOwnYardIsCalledWithoutXEdgeYard() async throws {
        let f = try fixtures()
        let head = try await f.home.head()
        XCTAssertEqual(head, 151)
        assertHeaders(fake.taken(), token: f.homeToken, yard: nil, session: f.session)
        let me = try await f.home.me()
        XCTAssertEqual(me, Me(user: "jo", saidBy: "phone", yard: "south"))
        let meRequest = fake.taken()
        XCTAssertEqual(meRequest.method, "GET")
        XCTAssertEqual(meRequest.path, "/user/me")
        assertHeaders(meRequest, token: f.homeToken, yard: nil, session: f.session)
        let laptopMe = try await f.laptop.me()
        XCTAssertEqual(laptopMe.yard, "laptop")
        assertHeaders(fake.taken(), token: f.laptopToken, yard: "laptop", session: f.session)
        // The yard names its coordinator, whose conversation the Ask
        // opens; a yard older than the field answers none, and the Ask
        // goes to the yardmaster.
        fake.setCoordinator(yardName: "laptop", coordinator: "mayor")
        let renamed = try await f.laptop.me()
        XCTAssertEqual(renamed.yardmaster, "mayor")
        _ = fake.taken()
        fake.setCoordinator(yardName: "", coordinator: nil)
        let older = try await f.home.me()
        XCTAssertEqual(older, Me(user: "jo", saidBy: "phone", yard: "south"))
        _ = fake.taken()
    }

    func testABlobIsFetchedByHashAndAnsweredWhole() async throws {
        let f = try fixtures()
        let hash = "497790947d4666760ce38f3c00e852c71fdb66cae849bae8e9ede352719e1581"
        // Bytes no text: the magic and every byte value, read as
        // none.
        var bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        bytes.append(contentsOf: (0...255).map { UInt8($0) })
        fake.setBlob(yardName: "laptop", hash: hash, bytes: bytes)
        let fetched = try await f.laptop.blob(hash: hash)
        XCTAssertEqual(fetched, bytes)
        let request = fake.taken()
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.path, "/user/blobs/\(hash)")
        assertHeaders(request, token: f.laptopToken, yard: "laptop", session: f.session)
        let missing = try await f.home.blob(hash: hash)
        XCTAssertNil(missing)
        assertHeaders(fake.taken(), token: f.homeToken, yard: nil, session: f.session)
    }

    func testAHashTheYardHoldsNoMoreIsNoneAndOneThatIsNotSha256HexIsNeverSent() async throws {
        let f = try fixtures()
        let missing = try await f.laptop.blob(hash: String(repeating: "00", count: 32))
        XCTAssertNil(missing)
        _ = fake.taken()
        let sent = fake.requestCount
        for bad in ["", "../tokens", "zz", String(repeating: "a", count: 63), String(repeating: "a", count: 65), String(repeating: "١", count: 64)] {
            let refused = try await f.laptop.blob(hash: bad)
            XCTAssertNil(refused, bad)
        }
        XCTAssertEqual(fake.requestCount, sent)
    }

    /// A digest is exactly 64 ASCII hex characters, read by byte: a Character
    /// is a grapheme cluster, so a digit or a letter with a combining mark
    /// after it is one Character and 64 of them are not 64 hex characters.
    func testASha256HashIsExactlySixtyFourAsciiHexCharacters() {
        for hash in [String(repeating: "0123456789abcdef", count: 4), String(repeating: "0123456789ABCDEF", count: 4)] {
            XCTAssertTrue(isSHA256Hash(hash), hash)
        }
        XCTAssertTrue(isLowerSHA256Hash(String(repeating: "0123456789abcdef", count: 4)))
        XCTAssertFalse(isLowerSHA256Hash(String(repeating: "0123456789ABCDEF", count: 4)), "uppercase hex is rejected for ask files")
        let bad: [(why: String, hash: String)] = [
            ("5 and a combining mark", String(repeating: "5\u{0301}", count: 64)),
            ("e and a combining mark", String(repeating: "e\u{0338}", count: 64)),
            ("63 characters", String(repeating: "a", count: 63)),
            ("65 characters", String(repeating: "a", count: 65)),
            ("g", String(repeating: "g", count: 64)),
        ]
        for row in bad {
            XCTAssertFalse(isSHA256Hash(row.hash), row.why)
            XCTAssertFalse(isLowerSHA256Hash(row.hash), row.why)
        }
    }

    func testABlobRefusedIsItsError() async throws {
        let f = try fixtures()
        let hash = String(repeating: "ab", count: 32)
        fake.next("/user/blobs/\(hash)", .signedOut())
        var error = await raisedApiError { _ = try await f.laptop.blob(hash: hash) }
        XCTAssertEqual(error, .notSignedIn)
        fake.next("/user/blobs/\(hash)", .away())
        error = await raisedApiError { _ = try await f.laptop.blob(hash: hash) }
        XCTAssertEqual(error, .away)
        fake.next("/user/blobs/\(hash)", .notLetIn())
        error = await raisedApiError { _ = try await f.laptop.blob(hash: hash) }
        XCTAssertEqual(error, .notLetIn)
    }

    func testEachRefusalBecomesItsError() async throws {
        let f = try fixtures()
        let rows: [(FakeResponse, (ApiError) -> Bool, String)] = [
            (.signedOut(), { $0 == .notSignedIn }, "signedOut"),
            (.notLetIn(), { $0 == .notLetIn }, "notLetIn"),
            (.noDevice(), { $0 == .noDevice }, "noDevice"),
            (.away(), { $0 == .away }, "away"),
            (.busy(), { $0 == .busy(retryAfter: .seconds(5)) }, "busy"),
            (.notReady(), { $0 == .notReady(why: "the yard is building") }, "notReady"),
            (.badGateway(), { $0 == .away }, "badGateway"),
            (.edgeDown(), {
                if case .edgeDown = $0 { return true }
                return false
            }, "edgeDown"),
            (.slow(), { $0 == .slow }, "slow"),
        ]
        for (response, expect, what) in rows {
            fake.next("/user/call/Head", response)
            let error = await raisedApiError { _ = try await f.laptop.head() }
            XCTAssertTrue(expect(error), "\(what): \(error)")
            _ = fake.taken()
        }
        // And on /user/me.
        fake.next("/user/me", .signedOut())
        let meError = await raisedApiError { _ = try await f.laptop.me() }
        XCTAssertEqual(meError, .notSignedIn)
    }

    func testADeviceTheYardDoesNotKnowIsNotLetIn() async throws {
        let f = try fixtures()
        let edge = try fake.edge()
        // The fake's own gate, as the yard's: a token of the other
        // yard.
        let wrongYard = try edge.yard(device: f.homeToken, session: f.session, name: "laptop")
        var error = await raisedApiError { _ = try await wrongYard.head() }
        XCTAssertEqual(error, .notLetIn)
        let nowhere = try edge.yard(device: f.homeToken, session: f.session, name: "nowhere")
        error = await raisedApiError { _ = try await nowhere.head() }
        guard case .notReady = error else {
            return XCTFail("expected notReady, got \(error)")
        }
    }

    func testReplacingIsMadeAgainAndThenAnswered() async throws {
        let f = try fixtures()
        fake.next("/user/call/Head", .replacing(), .replacing())
        let head = try await f.laptop.head()
        XCTAssertEqual(head, 151)
        XCTAssertEqual(fake.requestCount, 3)
    }

    // A yard from before yardr v0.15.0 takes no `weighed` and refuses it in
    // yardr's words (v0.14.0's lists of what each call takes). The call is
    // made once more without it and answered; that client sends none from
    // then on, on any call; and a client that has not met the refusal sends
    // it first, as one does after a restart. A current yard is the table of
    // the first test: weighed, once, on every call.
    func testAYardThatTakesNoWeighedIsAnsweredWithoutItAndToldNoMoreOfIt() async throws {
        let f = try fixtures()
        let edge = try fake.edge()
        func client() throws -> YardClient {
            try edge.yard(device: f.laptopToken, session: f.session, name: "laptop")
        }
        let calls: [(method: String, takes: [String], call: (YardClient) async throws -> Void)] = [
            ("AnswerAsk", ["bead", "ask", "option", "words", "actor"], {
                try await $0.answerAsk(bead: "yd-map", ask: 7, option: 2, words: "", actor: "jo", weighed: true)
            }),
            ("ApproveAsk", ["bead", "ask", "actor"], {
                try await $0.approveAsk(bead: "yd-tidy", ask: 9, actor: "jo", weighed: true)
            }),
            ("GiveSecret", ["bead", "ask", "values", "actor"], {
                try await $0.giveSecret(bead: "yd-login", ask: 34, values: ["INPUT": "the-code"], actor: "jo", weighed: true)
            }),
        ]
        for (method, takes, _) in calls {
            fake.setTakes(yardName: "laptop", method: method, takes)
        }
        func made(_ method: String) -> [[String: Any]] {
            fake.allRequests.filter { $0.path == "/user/call/\(method)" }.map { $0.bodyObject() }
        }
        for (method, _, call) in calls {
            // A new client for each, so that none has heard of it already.
            let fresh = try client()
            try await call(fresh)
            var bodies = made(method)
            XCTAssertEqual(bodies.map { $0["weighed"] as? Bool }, [true, nil], "\(method): tried, refused, tried again")
            if bodies.count == 2 {
                var asked = bodies[0]
                asked["weighed"] = nil
                XCTAssertEqual(NSDictionary(dictionary: asked), NSDictionary(dictionary: bodies[1]), "\(method): the same call less weighed")
            }
            try await call(fresh)
            bodies = made(method)
            XCTAssertEqual(bodies.map { $0["weighed"] as? Bool }, [true, nil, nil], "\(method): told no more of it")
        }
        // What one call taught the client holds for the others, a pick too.
        let taught = try client()
        try await calls[1].call(taught)
        let sent = fake.requestCount
        for (method, _, call) in calls where method != "ApproveAsk" {
            try await call(taught)
            XCTAssertNil(made(method).last?["weighed"], method)
        }
        XCTAssertEqual(fake.requestCount - sent, 2, "one request each, with nothing left to learn")

        // The count of follow-ons is no word to leave out with weighed: the call
        // made again keeps it, as it keeps every name but the one refused.
        fake.setTakes(yardName: "laptop", method: "ApproveAsk", ["bead", "ask", "actor", "shown"])
        fake.setTakes(yardName: "laptop", method: "AnswerAsk", ["bead", "ask", "option", "words", "actor", "shown"])
        try await client().approveAsk(bead: "yd-chain", ask: 31, actor: "jo", weighed: true, shown: 2)
        try await client().answerAsk(bead: "yd-land", ask: 41, option: 1, words: "", actor: "jo", weighed: true, shown: 1)
        XCTAssertEqual(made("ApproveAsk").suffix(2).map { $0["weighed"] as? Bool }, [true, nil], "tried, refused, tried again")
        XCTAssertEqual(made("ApproveAsk").suffix(2).map { $0["shown"] as? Int }, [2, 2])
        XCTAssertEqual(made("AnswerAsk").suffix(2).map { $0["weighed"] as? Bool }, [true, nil])
        XCTAssertEqual(made("AnswerAsk").suffix(2).map { $0["shown"] as? Int }, [1, 1])
    }

    // Only a yard saying it takes no `weighed` has the call made again
    // without it. Any other refusal is the caller's, once, and teaches the
    // client nothing; and so is a second one, the yard's sentence about
    // `weighed` included: there is no third call.
    func testAnyOtherRefusalOfAWeighedCallIsTheCallersAndNotMadeAgain() async throws {
        let f = try fixtures()
        let edge = try fake.edge()
        func made() -> [[String: Any]] {
            fake.allRequests.filter { $0.path == "/user/call/ApproveAsk" }.map { $0.bodyObject() }
        }
        func approve(_ client: YardClient) async throws {
            try await client.approveAsk(bead: "yd-tidy", ask: 9, actor: "jo", weighed: true)
        }
        // A current yard refusing a weighty card, in words that name weighed.
        let weighty = #"ask 9 is weighty (trust): approve it where its weight is shown; a client sends "weighed": true once its person has passed its gate"#
        fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .refused(weighty))
        let refused = await raisedApiError { try await approve(f.laptop) }
        XCTAssertEqual(refused, .refused(code: "error", message: weighty))
        XCTAssertEqual(made().map { $0["weighed"] as? Bool }, [true], "not made again")
        try await approve(f.laptop)
        XCTAssertEqual(made().map { $0["weighed"] as? Bool }, [true, true], "and nothing learned from it")

        // Refused again once it is left out, in whatever words. A client
        // for each, since one that has heard of it leaves weighed out first.
        let old = "an argument: ApproveAsk has none of that name (it takes bead, ask, actor)"
        let other = "this approval is the yard's own to make"
        for second in [old, other] {
            let fresh = try edge.yard(device: f.laptopToken, session: f.session, name: "laptop")
            let before = made().count
            fake.nextFor(yard: "laptop", path: "/user/call/ApproveAsk", .refused(old), .refused(second))
            let error = await raisedApiError { try await approve(fresh) }
            XCTAssertEqual(error, .refused(code: "error", message: second))
            XCTAssertEqual(made().count - before, 2, "tried, refused, tried again, refused: \(second)")
            XCTAssertNil(made().last?["weighed"], second)
        }
    }

    // `Providers` is asked with `skip_models`, so that the yard runs no model
    // list. A yard from before the argument refuses it in yardr's words, in
    // either form, and is asked again without it; any other refusal is the
    // caller's.
    func testProvidersIsAskedWithoutSkipModelsOfAYardThatTakesNone() async throws {
        let f = try fixtures()
        let board = #"{"result": {"kinds": [{"kind": "claude", "label": "Claude", "installed": true, "ways": [], "signed_in": ""}]}}"#
        func made() -> [[String: Any]] {
            fake.allRequests.filter { $0.path == "/user/call/Providers" }.map { $0.bodyObject() }
        }
        fake.nextFor(yard: "laptop", path: "/user/call/Providers", .json(200, board))
        let answered = try await f.laptop.providers()
        XCTAssertEqual(answered.kinds.map(\.kind), ["claude"])
        XCTAssertNil(answered.accounts)
        XCTAssertEqual(made().map { $0["skip_models"] as? Bool }, [true], "asked once")

        for refusal in [
            "an argument: Providers has none of that name (it takes none)",
            #"argument "skip_models": Providers has none of that name (it takes none)"#,
        ] {
            let before = made().count
            fake.nextFor(yard: "laptop", path: "/user/call/Providers", .refused(refusal), .json(200, board))
            let again = try await f.laptop.providers()
            XCTAssertEqual(again.kinds.map(\.kind), ["claude"], refusal)
            XCTAssertEqual(made().dropFirst(before).map { $0["skip_models"] as? Bool }, [true, nil], refusal)
        }

        for refusal in ["no such method Providers", "an argument: Providers has none of that name (it takes skip_models, kind)"] {
            let before = made().count
            fake.nextFor(yard: "laptop", path: "/user/call/Providers", .refused(refusal))
            let error = await raisedApiError { _ = try await f.laptop.providers() }
            XCTAssertEqual(error, .refused(code: "error", message: refusal))
            XCTAssertEqual(made().count - before, 1, "not asked again: \(refusal)")
        }
    }

    func testTheYardsBusyStreamIsBusyNotEdgeDown() async throws {
        let f = try fixtures()
        for header in ["5", nil, "soon"] as [String?] {
            fake.next("/user/events", .streamsFull(retryAfter: header))
            let error = await raisedApiError {
                for try await _ in f.laptop.events(after: 0) {}
            }
            XCTAssertEqual(error, .busy(retryAfter: .seconds(5)), "Retry-After \(String(describing: header))")
        }
        fake.next("/user/events", .streamsFull(retryAfter: "8"))
        let eight = await raisedApiError {
            for try await _ in f.laptop.events(after: 0) {}
        }
        XCTAssertEqual(eight, .busy(retryAfter: .seconds(8)))
        // The edge's own 503 is the edge down, on the stream as on a
        // call.
        fake.next("/user/events", .edgeDown())
        let down = await raisedApiError {
            for try await _ in f.laptop.events(after: 0) {}
        }
        guard case .edgeDown = down else {
            return XCTFail("expected edgeDown, got \(down)")
        }
        // And the yard replacing itself is not the edge down either.
        fake.next("/user/events", .replacing())
        let replacing = await raisedApiError {
            for try await _ in f.laptop.events(after: 0) {}
        }
        guard case .down = replacing else {
            return XCTFail("expected down, got \(replacing)")
        }
    }

    func testHeartbeatsBetweenTwoEventsGiveTheTwoEvents() async throws {
        let f = try fixtures()
        fake.stream(lines: [
            #"{"seq": 152, "kind": "mail", "actor": "yardmaster", "data": {"text": "The shed is painted.", "to": "jo", "to_user": true, "files": null}, "at": "2026-10-08T09:30:00Z"}"#,
            "",
            "   ",
            "",
            #"{"seq": 153, "kind": "noted", "actor": "yardmaster", "bead": "yd-shed", "data": {"note": 1}, "new_field": 1}"#,
        ])
        var events: [Event] = []
        for try await event in f.laptop.events(after: 151) {
            events.append(event)
        }
        XCTAssertEqual(events.map(\.seq), [152, 153])
        XCTAssertEqual(events[0].text("text"), "The shed is painted.")
        XCTAssertEqual(events[1].number("note"), 1)
        let request = fake.taken()
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.path, "/user/events?after=151")
        XCTAssertEqual(request.header("Accept"), "application/x-ndjson")
        assertHeaders(request, token: f.laptopToken, yard: "laptop", session: f.session)
    }

    func testAStreamSilentPastItsTimeoutEndsWithDown() async throws {
        let f = try fixtures()
        fake.stream(lines: [#"{"seq": 152, "kind": "mail"}"#], hang: true)
        var seen: [Int64] = []
        let error = await raisedApiError {
            for try await event in f.laptop.events(after: 151, quiet: .milliseconds(200)) {
                seen.append(event.seq)
            }
        }
        XCTAssertEqual(seen, [152])
        guard case .down(let why) = error else {
            return XCTFail("expected down, got \(error)")
        }
        XCTAssertTrue(why.contains("said nothing"), why)
    }

    /// A pane's stream: its session named in the query, a first line of 70,000
    /// characters read whole, the beat and the end beside the frames.
    func testAPanesStreamGivesItsLines() async throws {
        let f = try fixtures()
        let whole = Data(repeating: 0x61, count: 52_000)
        fake.stream(lines: [
            #"{"at":0,"cols":400,"rows":120,"full":true,"frame":"\#(whole.base64EncodedString())"}"#,
            #"{"at":412,"frame":"aGk="}"#, #"{"at":5000}"#, #"{"ended":"the pane closed"}"#,
        ])
        var lines: [ScreenLine] = []
        for try await line in try await f.laptop.screen(session: "exec pid 1&2+3") { lines.append(line) }
        XCTAssertEqual(lines, [
            ScreenLine(at: 0, frame: whole, full: true, cols: 400, rows: 120),
            ScreenLine(at: 412, frame: Data("hi".utf8)), ScreenLine(at: 5000), ScreenLine(ended: "the pane closed"),
        ])
        let request = fake.taken()
        XCTAssertEqual(request.path, "/user/screen?session=exec%20pid%201%262%2B3")
        assertHeaders(request, token: f.laptopToken, yard: "laptop", session: f.session)
        // A crew member's text is the same stream asked for by another name:
        // each field read, the beat beside them, and nothing of it printed.
        fake.stream(lines: [
            #"{"at":0,"state":"writing","answers":4711,"text":"The three beads"}"#, #"{"at":110,"more":" that wait are"}"#,
            #"{"at":900,"state":"working","tool":"Bash"}"#, #"{"at":1500,"state":"asking","ask":5230}"#, #"{"at":5000}"#,
            #"{"at":7300,"state":"ready","answers":4711,"text":""}"#, #"{"ended":"the crew member's session ended"}"#,
        ])
        var written: [WritingLine] = []
        for try await line in try await f.laptop.writing(member: "yardmaster") { written.append(line) }
        XCTAssertEqual(written, [
            WritingLine(at: 0, state: "writing", answers: 4711, text: "The three beads"),
            WritingLine(at: 110, more: " that wait are"), WritingLine(at: 900, state: "working", tool: "Bash"),
            WritingLine(at: 1500, state: "asking", ask: 5230), WritingLine(at: 5000),
            WritingLine(at: 7300, state: "ready", answers: 4711, text: ""), WritingLine(ended: "the crew member's session ended"),
        ])
        XCTAssertEqual(fake.taken().path, "/user/screen?text=yardmaster")
        var dumped = "\(written) \(String(reflecting: written))"
        dump(written, to: &dumped)
        XCTAssertFalse(dumped.contains("beads") || dumped.contains("that wait"), dumped)
        // A line whose frame is unreadable is an error, not a frame lost.
        fake.stream(lines: [#"{"at":0,"full":true,"frame":"%%"}"#])
        let error = await raisedApiError {
            for try await _ in try await f.laptop.screen(session: "yardmaster") {}
        }
        guard case .protocol = error else { return XCTFail("expected protocol, got \(error)") }
    }

    /// What stands in the way of a pane's stream is thrown before any line, a
    /// yard that does not answer among it, and one let go is closed.
    func testAPanesStreamIsRefusedTimedOutAndClosed() async throws {
        let f = try fixtures()
        for (response, wants) in [
            (FakeResponse.noDevice(), ApiError.noDevice),
            (FakeResponse(status: 409, text: "no pane to watch\n"), .refused(code: "stream", message: "no pane to watch")),
            (.streamsFull(), .busy(retryAfter: .seconds(5))),
        ] {
            fake.next("/user/screen", response)
            let error = await raisedApiError { _ = try await f.laptop.screen(session: "yardmaster") }
            XCTAssertEqual(error, wants)
        }
        fake.stream(lines: [#"{"at":0}"#], hang: true)
        var lines: AsyncThrowingStream<ScreenLine, Error>? = try await f.laptop.screen(session: "yardmaster", quiet: .milliseconds(200))
        var seen = 0
        let error = await raisedApiError { for try await _ in lines! { seen += 1 } }
        XCTAssertEqual(seen, 1)
        guard case .down(let why) = error else { return XCTFail("expected down, got \(error)") }
        XCTAssertTrue(why.contains("said nothing"), why)
        lines = nil
        try await waitForOpenStreams(fake, 0)
        // The task that reads it ends, and the stream with it.
        fake.stream(lines: [#"{"at":0}"#], hang: true)
        let reading = Task { for try await _ in try await f.laptop.screen(session: "yardmaster") {} }
        try await waitForOpenStreams(fake, 1)
        reading.cancel()
        _ = await reading.result
        try await waitForOpenStreams(fake, 0)
    }

    func testCancellingTheCollectorClosesTheStream() async throws {
        let f = try fixtures()
        fake.stream(lines: [#"{"seq": 152, "kind": "mail"}"#], hang: true)
        let seen = SeenBox()
        let collecting = Task {
            do {
                for try await event in f.laptop.events(after: 151) {
                    seen.append(event.seq)
                }
            } catch {
                // The cancel lands here; what matters is that it lands.
            }
        }
        // Wait on the effect: the first event read.
        var waited: Duration = .zero
        while seen.values.isEmpty && waited < .seconds(2) {
            try await Task.sleep(for: .milliseconds(20))
            waited += .milliseconds(20)
        }
        XCTAssertEqual(seen.values, [152])
        collecting.cancel()
        // The read blocks on a stream silent with 75 s to wait; the
        // cancel ends it at once.
        let finished = await withTimeout(.seconds(2)) {
            await collecting.value
            return true
        }
        XCTAssertTrue(finished, "cancelling the collector did not close the stream")
    }

    func testAStreamTheFarEndClosesCompletes() async throws {
        let f = try fixtures()
        var events: [Event] = []
        for try await event in f.laptop.events(after: 151) {
            events.append(event)
        }
        XCTAssertEqual(events, [])
        XCTAssertEqual(fake.taken().path, "/user/events?after=151")
    }

    // What a call answers reaches the model byte for byte: a leading
    // BOM survives the front door and the re-serialize to the typed
    // decode, whole numbers stay whole, and anything but a dict is no
    // answer. The byte-exact rows go through the calls, never the
    // demo's transport, which stays lossy.
    func testCallsReadTheirAnswersByteForByte() async throws {
        let f = try fixtures()
        let bom = "\u{FEFF}"
        // A leading BOM in a letter's text, nested in the result,
        // reaches the page; a second and an inner one are unchanged,
        // and a null reads as its fallback. The more flag beside them
        // reads false.
        fake.nextFor(yard: "laptop", path: "/user/call/Conversation", .json(200, """
            {"result": [
              {"seq": 13, "text": "\(bom)# T"},
              {"seq": 14, "text": "\(bom)\(bom)# T"},
              {"seq": 15, "text": "a\(bom)b"},
              {"seq": 16, "text": null, "files": null}
            ], "more": false}
            """))
        let page = try await f.laptop.conversation(a: "jo", b: "yardmaster", limit: 30)
        XCTAssertEqual(page.letters.map(\.text), ["\(bom)# T", "\(bom)\(bom)# T", "a\(bom)b", ""])
        XCTAssertEqual(Array(page.letters[0].text.utf8.prefix(3)), [0xEF, 0xBB, 0xBF])
        XCTAssertEqual(page.letters[3].files, [])
        XCTAssertFalse(page.more)
        _ = fake.taken()
        // ... and true where the yard says so.
        fake.nextFor(yard: "laptop", path: "/user/call/Conversation", .json(200, #"{"result": [], "more": true}"#))
        let headed = try await f.laptop.conversation(a: "jo", b: "yardmaster", limit: 30)
        XCTAssertTrue(headed.more)
        _ = fake.taken()
        // A bare string result keeps its BOM to the typed decode, in
        // the bytes the terminal keeps: no call answers a bare string,
        // so this row drives the chain the calls share — answer, front
        // door, re-serialize, typed decode — on exact wire bytes.
        let wire = Data("{\"result\": \"\(bom)# T\"}".utf8)
        let answer = Answer(status: 200, head: HTTPHead(status: 200, headers: [:]), data: wire)
        let bytes = try f.laptop.resultData(YardClient.Reply(whole: try XCTUnwrap(jsonObject(answer.body))))
        XCTAssertEqual(bytes, Data([0x22, 0xEF, 0xBB, 0xBF, 0x23, 0x20, 0x54, 0x22]))
        XCTAssertEqual(try f.laptop.decode("a string result", String.self, from: bytes), "\(bom)# T")
        // The int64 edge goes whole through the re-serialize to the
        // typed Int64, exact past 2^53. (A small int's row stands in
        // the first test's Head call.)
        fake.nextFor(yard: "laptop", path: "/user/call/Head", .json(200, #"{"result": 9007199254740993}"#))
        let edge = try await f.laptop.head()
        XCTAssertEqual(edge, 9007199254740993)
        _ = fake.taken()
        // A fractional re-serializes as it stands: no call answers a
        // bare fractional, so this row drives the shared chain on
        // exact wire bytes, as the string row does.
        let fractional = try f.laptop.resultData(YardClient.Reply(whole: try XCTUnwrap(jsonObject("{\"result\": 1.5}"))))
        XCTAssertEqual(String(data: fractional, encoding: .utf8), "1.5")
        XCTAssertEqual(try f.laptop.decode("a fractional", Double.self, from: fractional), 1.5)
        // A nested null re-serializes as null, never dropped.
        for (nullWire, expected) in [
            ("{\"result\": {\"a\": null}}", #"{"a":null}"#),
            ("{\"result\": [null]}", "[null]"),
        ] {
            let chained = try XCTUnwrap(jsonObject(nullWire))
            XCTAssertEqual(
                String(data: try f.laptop.resultData(YardClient.Reply(whole: chained)), encoding: .utf8),
                expected, nullWire
            )
        }
        // A bool through the re-serialize: the crew's login screen,
        // false where the yard says false. (True stands in the first
        // test's Crew call.)
        fake.nextFor(yard: "laptop", path: "/user/call/Crew", .json(200, #"{"result": [{"name": "signalman", "login_screen": false}]}"#))
        let crew = try await f.laptop.crew()
        XCTAssertEqual(crew.map(\.loginScreen), [false])
        _ = fake.taken()
        // Duplicate keys read as they did: the first wins. (The bead
        // pinned last-wins, Go's reading, but both Apple parsers keep
        // the first — verified by running swift — so parity wins, and
        // the yard's encoder never writes a key twice.)
        fake.nextFor(yard: "laptop", path: "/user/call/Head", .json(200, #"{"result": 1, "result": 2}"#))
        let first = try await f.laptop.head()
        XCTAssertEqual(first, 1)
        _ = fake.taken()
        // Anything but a dict is no answer.
        for top in ["[1, 2]", "\"s\"", "123"] {
            fake.nextFor(yard: "laptop", path: "/user/call/Head", .json(200, top))
            let error = await raisedApiError { _ = try await f.laptop.head() }
            XCTAssertEqual(error, .protocol(what: "Head: status 200, and no JSON object"), top)
            _ = fake.taken()
        }
    }
}

/// Events read by a collecting task, for the cancellation test.
private final class SeenBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int64] = []

    var values: [Int64] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func append(_ seq: Int64) {
        lock.lock()
        storage.append(seq)
        lock.unlock()
    }
}

/// Runs `operation` on a task and reports whether it finished
/// within `limit`; a hung operation is abandoned, not waited out.
private func withTimeout(_ limit: Duration, operation: @escaping @Sendable () async -> Bool) async -> Bool {
    await withTaskGroup(of: Bool.self) { group in
        group.addTask { await operation() }
        group.addTask {
            try? await Task.sleep(for: limit)
            return false
        }
        let first = await group.next() ?? false
        group.cancelAll()
        return first
    }
}
