import CryptoKit
import Foundation

// The demo yard (Try a demo): a made-up yard that lives in the app, so a
// person with no yard to pair can go through every screen. It is plain
// state, as `Board` is: `DemoTransport` serves it as a yard's calls and
// stream, and the app's own follower, models and screens read it as they
// read any yard. Its crew, mail, beads and its one question are invented.
// They hold no web address, and the question is a routine one, so nothing
// on a card asks for the unlock or for a secret.
//
// A write changes this value alone and leaves its event, so the board, the
// decisions and the line move as they do on a real yard. Nothing here is
// kept past the value: a demo left is a demo gone.

struct DemoYard: Sendable {
    /// The user every call is made as.
    static let user = "guest"
    /// The yard's name, in the head line and in `/user/me`.
    static let yard = "demo"
    /// Whom the bead card's Ask writes to.
    static let coordinator = "yardmaster"

    /// The seq of the newest event.
    private(set) var head: Int64 = 295
    /// The events since the demo opened, oldest first. What happened
    /// before it is in the state the follower reads.
    private(set) var events: [Event] = []

    private let clock: @Sendable () -> Date
    private(set) var crew: [CrewMember]
    private var letters: [Letter]
    private var cursor: Int64 = 293
    private var notices: [Notification]
    private var noticeCursor: Int64 = 2
    private var open: [OpenAsk]
    private var decided: [DecidedAsk]
    private var beads: [String: Bead]
    let pages: [PageRow]
    /// The outside links that stand, first made first: one on the demo's page.
    private var links: [OutsideLink]
    /// How many links were made, so that each new one has its own id and token.
    private var linksMade = 0
    private var board: Flows
    private var blobs: [String: Data] = [:]
    private var refs: [String: BlobRef] = [:]
    /// The switches that stand on: general cards alone, as every yard starts.
    /// The demo files no card of either kind and mails of no release; the
    /// switches are the rows' to turn.
    private var switchesOn: Set<SettingSwitch> = [.generalCards]
    private var providerSteps: [String: ProviderStepResult] = [:]
    /// The card the yardmaster asked for a command's permission on: they ask
    /// once.
    private var permission: Int64?
    /// Where that card is filed, as the yard files a permission.
    private static let journal = "\(coordinator)-journal"

    /// The yard as it stands when the person opens it: the times of its
    /// mail, notices and cards run back from `now`. `demoAsks` is the extra
    /// cards a test or a measure has (`DEMO_ASKS`): `1` or `many`; a
    /// person's demo has none. `demoPictures` is the pictures a measure has
    /// (`DEMO_PICTURES`): `large`, or none. `demoFilm` is the MP4 a UI test
    /// plays (`DEMO_FILM`), in base64, or none.
    init(
        now: @escaping @Sendable () -> Date = { Date() },
        demoAsks: String = ProcessInfo.processInfo.environment["DEMO_ASKS"] ?? "",
        demoPictures: String = ProcessInfo.processInfo.environment["DEMO_PICTURES"] ?? "",
        demoFilm: String = ProcessInfo.processInfo.environment["DEMO_FILM"] ?? ""
    ) {
        clock = now
        let start = now()
        let minute: TimeInterval = 60
        let hour = 60 * minute
        func ago(_ seconds: TimeInterval) -> String {
            stamped(start.addingTimeInterval(-seconds))
        }

        crew = [
            CrewMember(name: "yardmaster", enabled: true, state: "running", status: "working"),
            CrewMember(name: "signalman", enabled: true, state: "running", status: "idle"),
            CrewMember(name: "shunter", enabled: true, state: "stopped"),
        ]
        // The long thread with the yardmaster (footplate-ios-g0jx): a
        // few hundred older letters before the five above, long ones
        // with code blocks, lists and pictures among them, so opening
        // the conversation, scrolling through it and a letter arriving
        // in it can be felt and measured as they are on a real yard.
        // They are all read. Their words name no bead but ones this
        // yard holds and no web address, as the rest of the demo does
        // not.
        let boardPicture = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEklEQVR4nGP4z8CAFWEXHbQSACj/P8Fu7N9hAAAAAElFTkSuQmCC")!
        let boardRef = BlobRef(
            hash: sha256Hex(boardPicture), kind: "image/png", bytes: Int64(boardPicture.count), name: "board.png"
        )
        let longWords = """
        ## Overnight notes

        The run finished **clean** and the board held through the night watch.

        - first watch item with `prime` in code
        - second watch item with **bold** words inside
          the same item goes on here
        1. open the shed
        2. read the board
        3. sign the sheet

        ```sh
        yardr bead show yd-9w1x
        yardr prime --bead yd-9w1x
        ```

        Words at the end with *italic* and `code` mixed in.
        """
        let listWords = """
        Watch report for the yard

        - gates shut
        - lamps lit
        - sheet signed

        All quiet on the west road and the north gate.
        """
        var history: [Letter] = []
        for seq in 1...290 {
            let mine = seq % 3 == 0
            let words = switch seq % 4 {
            case 0: longWords
            case 1: listWords
            case 2: "All quiet through the night watch. The board is read and the sheet is signed."
            default: "The night run went through each road in turn and left word at every gate. Nothing waited at the shed and nothing was left unsigned on the sheet by the door."
            }
            history.append(Letter(
                seq: Int64(seq),
                at: stamped(start.addingTimeInterval(-30 * 24 * 3600 + TimeInterval(seq) * 3600)),
                from: mine ? Self.user : "yardmaster",
                to: mine ? "yardmaster" : Self.user,
                text: words,
                read: true,
                files: seq % 29 == 0 ? [boardRef] : []
            ))
        }
        letters = history + [
            Letter(seq: 291, at: ago(7 * hour), from: Self.user, to: "yardmaster", text: "How did the overnight run go?"),
            Letter(
                seq: 292, at: ago(7 * hour - 2 * minute), from: "yardmaster", to: Self.user,
                text: "Clean. yd-9w1x landed and nothing is blocked.", read: true
            ),
            Letter(
                seq: 293, at: ago(4 * hour), from: "signalman", to: Self.user,
                text: "The nightly checks passed on every line.", read: true
            ),
            Letter(
                seq: 294, at: ago(90 * minute), from: "yardmaster", to: Self.user,
                text: "yd-4k2m passed review. It is ready to land, and I need your word first: it is waiting under Decide."
            ),
            Letter(
                seq: 295, at: ago(85 * minute), from: "yardmaster", to: Self.user,
                text: "yd-7h9q is with a builder now and should be done within the hour."
            ),
        ]
        notices = [
            Notification(
                seq: 1, at: ago(5 * hour), kind: "created", bead: "yd-2c5d",
                text: "yd-2c5d created by yardmaster stage=backlog title=\"Add the night service to the timetable\" type=task",
                read: true
            ),
            Notification(
                seq: 2, at: ago(3 * hour), kind: "noted", bead: "yd-7h9q",
                text: "yd-7h9q noted by builder-1 note=1 on \"Fix the platform number on printed timetables\"",
                read: true
            ),
            Notification(
                seq: 3, at: ago(2 * hour), kind: "noted", bead: "yd-4k2m",
                text: "yd-4k2m noted by yardmaster note=3 on \"Cache the departures board\""
            ),
        ]

        let question = "Land the departures cache today, or after Friday's release?"
        open = [
            OpenAsk(
                bead: "yd-4k2m", beadTitle: "Cache the departures board", ask: 3,
                question: question, asker: "yardmaster", since: ago(2 * hour)
            ),
        ]
        decided = [
            DecidedAsk(
                bead: "yd-9w1x", beadTitle: "Show delays on the departures board", ask: 2,
                question: "Show delays in minutes or in words?", asker: "yardmaster", since: ago(26 * hour),
                state: "answered", option: 1, optionLabel: "In minutes", by: Self.user
            ),
        ]
        let timetable = Data("""
        <!doctype html>
        <html lang="en">
        <head>
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <style>
            :root { color-scheme: light dark; }
            body { margin: 20px; font: 16px/1.5 system-ui; }
            h1 { font-size: 1.4rem; }
            table { width: 100%; border-collapse: collapse; text-align: left; }
            th, td { padding: 8px 0; border-bottom: 1px solid currentColor; }
          </style>
        </head>
        <body>
          <h1>Friday and Saturday</h1>
          <p>The night service leaves from platforms 2 and 3.</p>
          <table>
            <tr><th>Departure</th><th>Platform</th></tr>
            <tr><td>23:40</td><td>2</td></tr>
            <tr><td>00:25</td><td>3</td></tr>
          </table>
        </body>
        </html>
        """.utf8)
        let timetableRef = BlobRef(hash: sha256Hex(timetable), kind: "text/html; charset=utf-8",
                                   bytes: Int64(timetable.count))
        let publication = BeadNote(seq: 4, kind: "note", author: "yardmaster", at: ago(hour), files: [timetableRef])
        let page = Bead(id: "yd-weekend", title: "Weekend timetable", stage: "page",
                        notes: [publication], pageFrom: "yd-2c5d")
        let host = ProcessInfo.processInfo.environment["DEMO_PAGE_HOST"] ?? ""
        pages = [PageRow(id: page.id, title: page.title, originator: Self.user, version: 1,
                         publishedAt: publication.at, author: publication.author, host: host)]
        links = [OutsideLink(id: "3f9a1c02", page: page.id, expires: stamped(start.addingTimeInterval(6 * 24 * hour)),
                             by: Self.user, at: ago(hour),
                             address: Self.linkAddress(sha256Hex(Data("demo link 0".utf8))))]
        beads = [
            page.id: page,
            "yd-4k2m": Bead(
                id: "yd-4k2m", title: "Cache the departures board",
                body: "Keep the last departures answer for ten seconds, so the board stops asking the timetable on every screen.",
                stage: "decide", labels: ["performance"],
                notes: [
                    BeadNote(seq: 1, kind: "note", author: "builder-1", text: "The cache holds for ten seconds. The tests pass on a copy of the board.", at: ago(5 * hour)),
                    BeadNote(seq: 2, kind: "note", author: "reviewer-1", text: "Reviewed. Nothing to change.", at: ago(3 * hour)),
                ],
                asks: [
                    BeadAsk(
                        ask: 3, to: Self.user, asker: "yardmaster", since: ago(2 * hour), question: question,
                        context: [
                            "The cache passed review and its tests.",
                            "The bead behind it on the line waits for it to land.",
                        ],
                        options: [
                            AskOption(label: "Land it today", consequence: "the cache reaches main tonight"),
                            AskOption(label: "After Friday", consequence: "it waits in the yard until the release is out"),
                            AskOption(label: "You decide", consequence: "leave it to yardmaster"),
                        ],
                        recommend: 1, why: "review found nothing to change",
                        about: [AboutBead(id: "yd-7h9q", title: "Fix the platform number on printed timetables", stage: "new")],
                        state: "open"
                    ),
                ]
            ),
            "yd-7h9q": Bead(
                id: "yd-7h9q", title: "Fix the platform number on printed timetables",
                body: "The printed page shows platform 1 for every service. Read the number from the service instead.",
                stage: "new", labels: [],
                notes: [BeadNote(seq: 1, kind: "note", author: "builder-1", text: "Started. The fix is in the print template.", at: ago(40 * minute))]
            ),
            "yd-2c5d": Bead(
                id: "yd-2c5d", title: "Add the night service to the timetable",
                body: "Add the 23:40 and 00:25 services to the Friday and Saturday timetables.",
                stage: "backlog"
            ),
            "yd-9w1x": Bead(
                id: "yd-9w1x", title: "Show delays on the departures board",
                body: "Show how late a service is beside its time.",
                stage: "merged", labels: ["departures"],
                notes: [BeadNote(seq: 3, kind: "note", author: "yardmaster", text: "Landed.", at: ago(5 * hour))],
                asks: [
                    BeadAsk(
                        ask: 2, to: Self.user, asker: "yardmaster", since: ago(26 * hour),
                        question: "Show delays in minutes or in words?",
                        options: [
                            AskOption(label: "In minutes", consequence: "a late service reads +4 min"),
                            AskOption(label: "In words", consequence: "a late service reads four minutes late"),
                            AskOption(label: "You decide", consequence: "leave it to yardmaster"),
                        ],
                        recommend: 1, state: "answered", option: 1
                    ),
                ],
                status: "closed"
            ),
        ]
        board = Flows(
            travelling: 2,
            depots: [
                FlowDepot(
                    name: "timetable", kind: "git", travelling: 2,
                    flows: [
                        DepotFlow(
                            name: "default", source: "store",
                            stages: [
                                FlowStage(
                                    stage: "backlog",
                                    beads: [FlowBead(bead: "yd-2c5d", title: "Add the night service to the timetable")]
                                ),
                                FlowStage(
                                    stage: "new", group: "builders", limit: 2, taken: 1,
                                    beads: [
                                        FlowBead(
                                            bead: "yd-7h9q", title: "Fix the platform number on printed timetables",
                                            expected: "10–25m", working: true, worker: "builder-1",
                                            group: "builders", kind: "claude", model: "sonnet",
                                            enteredStageAt: ago(40 * minute)
                                        ),
                                    ]
                                ),
                                FlowStage(stage: "review", group: "reviewers", limit: 1, taken: 0),
                                FlowStage(
                                    stage: "decide", group: Self.user, human: true, lamp: "turn", limit: 1, taken: 0,
                                    beads: [
                                        FlowBead(
                                            bead: "yd-4k2m", title: "Cache the departures board",
                                            remark: "waits for \(Self.user)", tone: "amber",
                                            enteredStageAt: ago(2 * hour)
                                        ),
                                    ]
                                ),
                                FlowStage(stage: "merged", terminal: true),
                            ],
                            landings: [
                                FlowLanding(bead: "yd-9w1x", title: "Show delays on the departures board", landedAt: ago(5 * hour)),
                            ]
                        ),
                    ]
                ),
            ]
        )
        blobs[boardRef.hash] = boardPicture
        refs[boardRef.hash] = boardRef
        blobs[timetableRef.hash] = timetable
        if demoAsks == "1" {
            for (id, title, ask) in Self.testAsks(since: ago) {
                beads[id] = Bead(id: id, title: title, stage: "decide", asks: [ask])
                open.append(OpenAsk(
                    bead: id, beadTitle: title, ask: ask.ask, question: ask.question, asker: ask.asker,
                    since: ask.since, secret: ask.secret, run: ask.run, identity: ask.identity,
                    weight: ask.weight, follows: ask.follows, showsCode: ask.showsCode
                ))
            }
        }
        if demoAsks == "many" {
            addManyAsks(history: history.count)
        }
        if demoPictures == "large" {
            addLargePictures(history: history.count)
        }
        if let film = Data(base64Encoded: demoFilm), !film.isEmpty {
            addFilm(film, history: history.count)
        }
    }

    /// The thread with the yardmaster with large pictures near its foot
    /// (`DEMO_PICTURES=large`), for measuring how it opens and scrolls with
    /// them (footplate-ios-m8fs): each of the six letters just above today's
    /// carries a picture as large as a phone's screenshot, drawn at launch and
    /// no two alike. Their words are as they were, and no letter is added.
    private mutating func addLargePictures(history: Int) {
        for number in 0..<6 {
            let picture = demoScreenshot(number)
            let ref = BlobRef(
                hash: sha256Hex(picture), kind: "image/png", bytes: Int64(picture.count),
                name: "screen-\(number + 1).png"
            )
            blobs[ref.hash] = picture
            refs[ref.hash] = ref
            // A letter's place in `letters` is its seq less one.
            letters[history - 6 + number].files = [ref]
        }
    }

    /// The film a UI test brings (`DEMO_FILM`, footplate-ios-8wtq), on the
    /// yardmaster's letter just above today's, on the first note of the bead
    /// whose ask waits, and on an ask of its own among three pictures and a
    /// text (footplate-ios-taak).
    private mutating func addFilm(_ film: Data, history: Int) {
        let ref = BlobRef(hash: sha256Hex(film), kind: "video/mp4", bytes: Int64(film.count), name: "departures.mp4")
        blobs[ref.hash] = film
        refs[ref.hash] = ref
        // And on the demo's page, whose own player plays it.
        if let file = beads["yd-weekend"]?.notes[0].files.first, let html = blobs[file.hash] {
            let player = "<video controls style=\"width:100%\" src=\"departures.mp4\"></video></body>"
            let page = Data(String(decoding: html, as: UTF8.self)
                .replacingOccurrences(of: "</body>", with: player).utf8)
            let pageRef = BlobRef(hash: sha256Hex(page), kind: file.kind, bytes: Int64(page.count))
            blobs[pageRef.hash] = page
            beads["yd-weekend"]?.notes[0].files = [pageRef, ref]
        }
        // A letter's place in `letters` is its seq less one.
        letters[history - 1].files.append(ref)
        beads["yd-4k2m"]?.notes[0].files.append(ref)

        func kept(_ bytes: Data, _ kind: String, _ name: String) -> BlobRef {
            let ref = BlobRef(hash: sha256Hex(bytes), kind: kind, bytes: Int64(bytes.count), name: name)
            blobs[ref.hash] = bytes
            refs[ref.hash] = ref
            return ref
        }
        let pictures = (1...3).map { kept(demoScreenshot($0), "image/png", "scene-\($0).png") }
        let script = kept(Data("The night train leaves platform two.".utf8), "text/plain; charset=utf-8", "script.txt")
        let ask = BeadAsk(
            ask: 31, to: Self.user, asker: Self.coordinator, since: stamped(clock().addingTimeInterval(-600)),
            question: "Show this film at the gate?", context: ["It runs twelve seconds."],
            options: [AskOption(label: "Show it"), AskOption(label: "Change it")],
            state: "open", files: [script, pictures[0], ref, pictures[1], pictures[2]]
        )
        beads["yd-film"] = Bead(id: "yd-film", title: "A film for the gate", stage: "decide", asks: [ask])
        open.append(OpenAsk(
            bead: "yd-film", beadTitle: "A film for the gate", ask: ask.ask, question: ask.question,
            asker: ask.asker, since: ask.since, options: ask.options, files: ask.files
        ))
    }

    /// The thread with the yardmaster full of asks (`DEMO_ASKS=many`), for
    /// measuring how it opens, scrolls and takes typing against the plain one
    /// (footplate-ios-v8xe). No letter is added: 30 older letters of the
    /// thread name an ask each, newest pages first (ten of them open, three
    /// asks to a bead over ten beads), and 100 decided asks no letter names stand
    /// between the letters at the times they were asked. Every bead a letter's
    /// ask is on is held, so its row opens a whole card; the unnamed ones have
    /// no bead here.
    private mutating func addManyAsks(history: Int) {
        // A letter's place in `letters` is its seq less one.
        func asked(_ seq: Int, after seconds: TimeInterval) -> String {
            stamped(parseInstant(letters[seq - 1].at)!.addingTimeInterval(seconds))
        }
        let yardmaster = Self.coordinator
        var openNamed: [OpenAsk] = []
        var decidedNamed: [DecidedAsk] = []
        var held: [String: [BeadAsk]] = [:]
        for index in 0..<30 {
            let seq = history - 1 - 3 * index
            let number = Int64(101 + index)
            let id = "yd-n\(index % 10)"
            let kind = index == 3 ? 4 : index % 4
            let ask = Self.manyAsk(number, kind: kind, since: asked(seq, after: -60))
            letters[seq - 1].text += " See ask \(number)."
            if index % 3 == 0 {
                held[id, default: []].append(ask)
                openNamed.append(OpenAsk(
                    bead: id, beadTitle: "Siding work \(index % 10)", ask: number, question: ask.question,
                    asker: yardmaster, since: ask.since, run: ask.run, weight: ask.weight, follows: ask.follows,
                    several: ask.several, recommended: ask.recommended, options: ask.options
                ))
            } else {
                var answered = ask
                answered.state = "answered"
                answered.option = 1
                held[id, default: []].append(answered)
                decidedNamed.append(DecidedAsk(
                    bead: id, beadTitle: "Siding work \(index % 10)", ask: number, question: ask.question,
                    asker: yardmaster, since: ask.since, state: "answered", option: 1, optionLabel: "Today",
                    by: Self.user
                ))
            }
        }
        for (id, beadAsks) in held {
            beads[id] = Bead(id: id, title: "Siding work \(id.dropFirst(4))", stage: "decide", asks: beadAsks)
        }
        var unnamed: [DecidedAsk] = []
        for index in 0..<100 {
            // Spread over the whole thread, newest first: each half an hour
            // after a letter, down to the sixth.
            let seq: Int = history - index * (history - 3) / 100
            unnamed.append(DecidedAsk(
                bead: "yd-d\(index % 20)", beadTitle: "Old siding \(index % 20)", ask: Int64(201 + index),
                question: "Run the night service over the old bridge this week?", asker: yardmaster,
                since: asked(seq, after: 1800), state: "answered", option: 1, optionLabel: "Yes, this week",
                by: Self.user
            ))
        }
        open = (open + openNamed).sorted { $0.since < $1.since }
        decided = (decided + decidedNamed + unnamed).sorted { $0.since > $1.since }
    }

    /// One of the named asks: a question with three options, one that takes
    /// several, a run card, a weighty one and a words-only answer.
    private static func manyAsk(_ number: Int64, kind: Int, since: String) -> BeadAsk {
        var ask = BeadAsk(
            ask: number, to: user, asker: coordinator, since: since,
            question: "Land the siding work today, or after Friday's release?",
            context: [
                "The work passed **review** and its tests on `main`.",
                "The bead behind it on the line waits for it to land.",
            ],
            state: "open"
        )
        ask.options = [
            AskOption(label: "Today", consequence: "it reaches main tonight"),
            AskOption(label: "After Friday", consequence: "it waits in the yard until the release is out"),
            AskOption(label: "You decide", consequence: "leave it to yardmaster"),
        ]
        ask.recommend = 1
        ask.why = "review found nothing to change"
        switch kind {
        case 1:
            ask.several = true
            ask.recommended = [1]
        case 2:
            ask.options = []
            ask.recommend = 0
            ask.why = ""
            ask.run = Run(
                argv: ["depot", "tidy", "--merged"], command: "yardr depot tidy --merged",
                description: "Remove the worktrees of merged beads", files: [RunFile(name: "tidy.yaml", text: "keep: 2\n")]
            )
        case 3:
            ask.weight = [AskWeight(kind: "trust", line: "lets another yard in")]
        case 4:
            ask.options = []
            ask.recommend = 0
            ask.why = ""
        default:
            break
        }
        return ask
    }

    /// Asks a UI test has the demo hold beside its one (`DEMO_ASKS`): a run, a
    /// weighty question, a secret, a sign-in code, an identity and a mapping
    /// ask. A person's demo has none of them.
    private static func testAsks(since ago: (TimeInterval) -> String) -> [(String, String, BeadAsk)] {
        func ask(_ number: Int64, _ minutes: Double, _ question: String, _ change: (inout BeadAsk) -> Void) -> BeadAsk {
            var ask = BeadAsk(
                ask: number, to: user, asker: coordinator, since: ago(minutes * 60), question: question, state: "open"
            )
            change(&ask)
            return ask
        }
        return [
            ("yd-run1", "Tidy the sidings", ask(11, 60, "Remove the merged worktrees?") {
                $0.context = ["Three beads landed this week."]
                $0.run = Run(
                    argv: ["depot", "tidy", "--merged"], command: "yardr depot tidy --merged",
                    description: "Remove the worktrees of merged beads",
                    files: [RunFile(name: "tidy.yaml", text: "keep: 2\n")]
                )
                $0.follows = [Follow(ask: 21, command: "yardr doctor", does: ["checks the yard"])]
            }),
            ("yd-wgt1", "Trust the north link", ask(12, 50, "How far do we trust the north yard?") {
                $0.options = [
                    AskOption(label: "Read only", consequence: "it sees the board"),
                    AskOption(label: "Send mail", consequence: "its crew writes to ours"),
                ]
                $0.weight = [AskWeight(kind: "trust", line: "lets another yard in")]
            }),
            ("yd-sec1", "The callback token", ask(13, 40, "What is the callback token?") {
                $0.secret = Secret(source: "crm", env: ["CRM_TOKEN"], line: "the token the yard calls back with")
            }),
            ("yd-code1", "Pair a tablet", ask(14, 35, "Type the pairing code on your tablet") {
                $0.showsCode = true
                $0.options = [AskOption(label: "Done", consequence: "the yard forgets the code")]
            }),
            ("yd-who1", "Who wrote in", ask(15, 30, "Who is T1 on talk?") {
                $0.identity = Identity(source: "talk", sender: "T1")
                $0.options = [AskOption(label: user)]
            }),
            ("yd-map1", "Map a sender", ask(16, 25, "Is U024 on slack guest?") {
                $0.identity = Identity(source: "slack", sender: "U024", channel: "C1")
                $0.weight = [AskWeight(kind: "as-user", line: "writes who a sender is")]
                $0.options = [AskOption(label: "Yes"), AskOption(label: "No")]
            }),
        ]
    }

    // MARK: - What a yard answers

    /// Whether a session runs under `name`, which has a screen then: a crew
    /// member's that is up, and one that works a bead.
    func runs(_ name: String) -> Bool {
        crew.contains { $0.name == name && $0.state == "running" }
            || board.depots.flatMap(\.flows).flatMap(\.stages).flatMap(\.beads).contains { $0.working && $0.worker == name }
    }

    /// What `SessionAction` answers for a session that runs: the coordinator,
    /// who works in the demo, is reading a file, a new act at each ask; anyone
    /// else says nothing.
    func action(of session: String) -> [String: String] {
        session == Self.coordinator ? ["text": "Reading export.go", "at": stamped(clock())] : [:]
    }

    var me: Me {
        Me(user: Self.user, saidBy: "phone", yard: Self.yard, yardmaster: Self.coordinator)
    }

    var settings: Settings {
        func value(_ one: SettingSwitch) -> String { one.value(switchesOn.contains(one)) }
        return Settings(
            operator: Self.user, blobMaxBytes: "8388608", filesMax: "64",
            shellCards: value(.shellCards), generalCards: value(.generalCards), autoUpgrade: value(.upgradeNotices)
        )
    }

    var users: [User] {
        [user(Self.user)]
    }

    /// The user and where their mail and notices are read through.
    func user(_ name: String) -> User {
        User(name: name, cursor: cursor, notificationCursor: noticeCursor)
    }

    /// The mail to the user, the unread first, then the read ones newest
    /// first; `limit` 0 is all.
    func inbox(limit: Int64) -> Inbox {
        let mine = letters.filter { $0.to == Self.user }
        let unread = mine.filter { !$0.read }.sorted { $0.seq < $1.seq }
        let read = mine.filter(\.read).sorted { $0.seq > $1.seq }
        let all = unread + read
        var from: [String] = []
        for letter in unread where !from.contains(letter.from) {
            from.append(letter.from)
        }
        return Inbox(
            mail: limit > 0 ? Array(all.prefix(Int(limit))) : all,
            unread: Int64(unread.count),
            last: unread.map(\.seq).max() ?? 0,
            from: from
        )
    }

    /// The newest `limit` letters between `a` and `b` older than the seq
    /// `before` (0: the newest of all), oldest first, and whether older
    /// ones remain.
    func conversation(a: String, b: String, limit: Int64, before: Int64) -> Page {
        let between = letters
            .filter { ($0.from == a && $0.to == b) || ($0.from == b && $0.to == a) }
            .sorted { $0.seq < $1.seq }
        let older = before > 0 ? between.filter { $0.seq < before } : between
        let page = limit > 0 ? Array(older.suffix(Int(limit))) : older
        return Page(letters: page, more: older.count > page.count)
    }

    var notifications: Notifications {
        Notifications(
            notifications: notices,
            unread: Int64(notices.filter { !$0.read }.count),
            last: notices.filter { !$0.read }.map(\.seq).max() ?? 0
        )
    }

    var asks: Asks {
        Asks(open: open, decided: decided)
    }

    /// The bead whole, or nil where the demo yard holds none by that id.
    func bead(_ id: String) -> Bead? {
        beads[id]
    }

    var flows: Flows { board }

    /// The yard's `Search` over the demo's own beads, depots, flows and crew:
    /// every word somewhere in an id, a title or a name. No bead's text is read,
    /// so looking further finds the same.
    func search(_ words: String) -> Found {
        let sought = words.lowercased().split(whereSeparator: \.isWhitespace)
        if sought.isEmpty { return Found() }
        func holds(_ fields: String...) -> Bool {
            sought.allSatisfy { word in fields.contains { $0.lowercased().contains(word) } }
        }
        func depot(of id: String) -> String {
            board.depots.first { depot in
                depot.flows.contains { flow in
                    flow.stages.contains { stage in stage.beads.contains { $0.bead == id } }
                        || flow.landings.contains { $0.bead == id }
                }
            }?.name ?? ""
        }
        // As the yard caps them: twelve beads, the open before the closed, and
        // five of each of the others.
        let matched = beads.values.filter { holds($0.id, $0.title) }
            .sorted { ($0.status == "closed" ? 1 : 0, $0.id) < ($1.status == "closed" ? 1 : 0, $1.id) }
        var lines: [FoundLine] = []
        for depot in board.depots {
            for flow in depot.flows {
                let line = FoundLine(name: flow.name, depot: depot.name)
                if holds(line.name, line.depot), !lines.contains(line) { lines.append(line) }
            }
        }
        return Found(
            beads: matched.prefix(12).map {
                FoundBead(
                    id: $0.id, title: $0.title, depot: depot(of: $0.id), stage: $0.stage,
                    status: $0.status.isEmpty ? "open" : $0.status
                )
            },
            depots: board.depots.filter { holds($0.name) }.prefix(5).map { FoundName(name: $0.name) },
            lines: Array(lines.prefix(5)),
            crew: crew.filter { holds($0.name) }.prefix(5).map { FoundName(name: $0.name) },
            more: Int64(max(matched.count - 12, 0))
        )
    }

    /// The depot's line, whole: two flows, a stage file, a group
    /// prompt, a crew prompt, and an unreadable prompt with its tried
    /// paths and error. Any other depot reads as one with no flows.
    func line(_ depot: String) -> DepotLine {
        guard depot == "timetable" else { return DepotLine(depot: depot) }
        return DepotLine(
            depot: depot,
            kind: "git",
            flows: [
                DepotLineFlow(
                    name: "default",
                    source: "store",
                    stages: [
                        DepotLineStage(
                            stage: "new",
                            route: DepotLineRoute(
                                id: "timetable default new",
                                scope: "this depot's own",
                                chain: [
                                    DepotLineGroup(
                                        name: "builders",
                                        runner: "herdr",
                                        kind: "claude",
                                        model: "sonnet",
                                        prompt: DepotLinePrompt(
                                            path: "roles/builder.9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08.md",
                                            source: "depot",
                                            text: "You build the bead.",
                                            carriable: true
                                        )
                                    ),
                                ],
                                limit: 2
                            ),
                            stageFile: DepotLineStageFile(
                                path: "flows/default/new.md",
                                text: "A builder implements the bead here."
                            )
                        ),
                        DepotLineStage(
                            stage: "review",
                            route: DepotLineRoute(
                                id: "timetable default review",
                                scope: "this depot's own",
                                chain: [
                                    DepotLineGroup(
                                        name: "reviewers",
                                        runner: "herdr",
                                        kind: "claude",
                                        model: "sonnet",
                                        prompt: DepotLinePrompt(
                                            path: "roles/reviewer.md",
                                            tried: ["roles/reviewer.md", "/home/guest/.yardr/prompts/reviewer.md"],
                                            error: "open roles/reviewer.md: no such file"
                                        )
                                    ),
                                ],
                                limit: 1
                            )
                        ),
                        DepotLineStage(stage: "merged", terminal: true),
                    ]
                ),
                DepotLineFlow(
                    name: "default",
                    type: "release",
                    source: "pack starter",
                    stages: [
                        DepotLineStage(
                            stage: "ship",
                            route: DepotLineRoute(
                                id: "timetable release ship",
                                scope: "yard-wide",
                                chain: [DepotLineGroup(name: "elders", runner: "manual", members: ["guest"])]
                            )
                        ),
                    ]
                ),
            ],
            crew: [
                DepotLineCrew(
                    name: "yardmaster",
                    prompt: DepotLinePrompt(
                        path: "prompts/yardmaster.md",
                        source: "home",
                        text: "You keep the yard.",
                        carriable: true
                    )
                ),
                DepotLineCrew(name: "signalman"),
            ]
        )
    }

    /// The bytes a letter's file names, where this demo was given them.
    func blob(hash: String) -> Data? {
        blobs[hash]
    }

    // MARK: - What a yard does

    /// Mail from the user. The letter is the event: its seq is the
    /// event's, as on a real yard.
    mutating func mail(to: String, text: String, files: [MailFile]) {
        let carried = files.map { file in
            var ref = refs[file.hash] ?? BlobRef(hash: file.hash)
            ref.name = file.name
            return ref
        }
        var data: [String: JSONValue] = [
            "to": .string(to),
            "text": .string(text),
            "to_user": .bool(false),
        ]
        if !carried.isEmpty {
            data["files"] = .array(carried.map { ref in
                .object([
                    "hash": .string(ref.hash),
                    "type": .string(ref.kind),
                    "bytes": .int(ref.bytes),
                    "name": .string(ref.name),
                ])
            })
        }
        let event = emit(kind: "mail", data: data)
        letters.append(Letter(seq: event.seq, at: event.at, from: Self.user, to: to, text: text, files: carried))
    }

    /// The coordinator's answer to the user's letter `letter`, as it comes on a
    /// real yard: mail to the user that says which it answers.
    mutating func answer(letter: Int64, text: String) {
        let event = emit(kind: "mail", by: Self.coordinator, data: [
            "to": .string(Self.user), "text": .string(text), "to_user": .bool(true), "answered": .int(letter),
        ])
        letters.append(Letter(seq: event.seq, at: event.at, from: Self.coordinator, to: Self.user, text: text, answered: letter))
    }

    /// The user's reaction on a letter, taken away where `emoji` is empty: one
    /// party holds one, and the event says what changed. False where the yard
    /// holds no such letter.
    mutating func react(seq: Int64, emoji: String) -> Bool {
        guard let index = letters.firstIndex(where: { $0.seq == seq }) else { return false }
        var reactions = letters[index].reactions.filter { $0.from != Self.user }
        if !emoji.isEmpty { reactions.append(Reaction(from: Self.user, emoji: emoji)) }
        letters[index].reactions = reactions
        emit(kind: "reaction", data: ["seq": .int(seq), "emoji": .string(emoji)])
        return true
    }

    /// The user's mail is read through `through`.
    mutating func ackInbox(through: Int64) {
        guard through > cursor else { return }
        cursor = through
        letters = letters.map { letter in
            var read = letter
            if read.to == Self.user, read.seq <= through { read.read = true }
            return read
        }
        emit(kind: "mail_read", data: ["reader": .string(Self.user), "through": .int(through)])
    }

    /// The user's notices are read through `through`.
    mutating func ackNotifications(through: Int64) {
        guard through > noticeCursor else { return }
        noticeCursor = through
        notices = notices.map { notice in
            var read = notice
            if read.seq <= through { read.read = true }
            return read
        }
        emit(kind: "notifications_read", data: ["reader": .string(Self.user), "through": .int(through)])
    }

    /// Keeps a file for a letter to carry; the name comes with the mail.
    mutating func putBlob(_ bytes: Data) -> BlobRef {
        let hash = sha256Hex(bytes)
        let ref = BlobRef(hash: hash, kind: kind(of: bytes), bytes: Int64(bytes.count))
        blobs[hash] = bytes
        refs[hash] = ref
        return ref
    }

    mutating func comment(on id: String, text: String) -> Bool {
        guard beads[id]?.stage == "page" else { return false }
        let note = emit(kind: "note", bead: id, data: ["text": .string(text)])
        beads[id]?.notes.append(BeadNote(seq: note.seq, kind: note.kind, author: note.actor, text: text, at: note.at))
        return true
    }

    /// Picks `option` (0: none), or every option in `picks` on an ask that
    /// takes several, with `words` beside it. False where the ask is not open.
    mutating func answer(bead: String, ask: Int64, option: Int64, picks: [Int64] = [], words: String) -> Bool {
        decide(bead: bead, ask: ask, state: "answered", option: option, picks: picks, words: words)
    }

    /// The links that stand on a page, first made first; nil where `id` names
    /// no page of the demo's.
    func links(of id: String) -> [OutsideLink]? {
        guard beads[id]?.stage == "page" else { return nil }
        return links.filter { $0.page == id }
    }

    /// A demo link's address: made up, on a host that answers nobody.
    private static func linkAddress(_ token: String) -> String {
        "https://s-41.preview.example.invalid/\(token.prefix(43))"
    }

    /// Makes a link as the yard does, for `days` days (0 is 7), `version` 0
    /// following the current one. Nil where `id` names no page.
    mutating func makeLink(of id: String, version: Int64, days: Int64) -> MadeOutsideLink? {
        guard beads[id]?.stage == "page" else { return nil }
        linksMade += 1
        let token = sha256Hex(Data("demo link \(linksMade)".utf8))
        let now = clock()
        let address = Self.linkAddress(token)
        let link = OutsideLink(id: String(token.prefix(8)), page: id, version: version,
                               expires: stamped(now.addingTimeInterval(Double(days == 0 ? 7 : days) * 24 * 3600)),
                               by: Self.user, at: stamped(now), address: address)
        links.append(link)
        return MadeOutsideLink(link: link, address: address)
    }

    /// Ends one link of a page, and answers it; nil where none of that id stands.
    mutating func endLink(of id: String, link: String) -> OutsideLink? {
        guard let index = links.firstIndex(where: { $0.page == id && $0.id == link }) else { return nil }
        return links.remove(at: index)
    }

    /// The open ask `ask` of `bead`, as its bead has it.
    func openAsk(bead: String, ask: Int64) -> BeadAsk? {
        guard open.contains(where: { $0.bead == bead && $0.ask == ask }) else { return nil }
        return beads[bead]?.asks.first { $0.ask == ask }
    }

    /// Puts the ask aside until tomorrow. False where it is not open.
    mutating func putAside(bead: String, ask: Int64) -> Bool {
        decide(bead: bead, ask: ask, state: "put aside", returnAt: stamped(clock().addingTimeInterval(24 * 3600)))
    }

    /// Ends the ask with no option picked. False where it is not open.
    mutating func decline(bead: String, ask: Int64, words: String) -> Bool {
        decide(bead: bead, ask: ask, state: "declined", words: words)
    }

    /// Turns a switch on or off, as the operator's device does, and leaves
    /// the `setting_changed` a real yard's stream tells it by, which has the
    /// setting's own value.
    mutating func set(_ turned: SettingSwitch, on: Bool) -> SwitchChange {
        let was = switchesOn.contains(turned)
        if on { switchesOn.insert(turned) } else { switchesOn.remove(turned) }
        emit(kind: "setting_changed", data: [
            "key": .string(turned.key), "value": .string(turned.value(on)), "via": .string("device"),
        ])
        return SwitchChange(key: turned.key, was: was, now: on)
    }

    /// Two accounts of one harness, the machine's own and a group's env file,
    /// and one whose sign-in is lost.
    func providers() -> ProvidersBoard {
        ProvidersBoard(kinds: [
            ProviderKind(kind: "claude", label: "Claude", installed: true, ways: ["Claude subscription", "API key"], signedIn: "account"),
            ProviderKind(kind: "codex", label: "Codex", installed: true, ways: ["ChatGPT"], signedIn: ""),
            ProviderKind(kind: "pi", label: "Pi", installed: true, ways: ["Browser"], signedIn: ""),
            ProviderKind(kind: "kimi", label: "Kimi", installed: false),
        ], accounts: [
            ProviderAccount(
                provider: "claude", label: "Anthropic", kind: "claude", login: "ambient",
                name: "guest@example.com", way: "program", signedIn: "yes", sources: ["aiquokka"],
                groups: ["builders", "reviewers"], crew: [Self.coordinator, "signalman"]
            ),
            ProviderAccount(
                provider: "claude", label: "Anthropic", kind: "claude", login: "env:7c1a44d0",
                name: "own sign-in of nightshift", way: "env_file", signedIn: "yes", sources: ["aiquokka"],
                groups: ["nightshift"]
            ),
            ProviderAccount(
                provider: "codex", label: "OpenAI", kind: "codex", login: "ambient",
                name: "your sign-in", way: "program", signedIn: "lost", sources: ["aiquokka"],
                groups: ["drafters"]
            ),
        ])
    }

    /// What each account has used, by the clock, so that the resets are always
    /// to come.
    func providerStatus() -> ProviderStatusBoard {
        let now = clock()
        func after(_ seconds: TimeInterval) -> String { stamped(now.addingTimeInterval(seconds)) }
        // Each a little past what the screen says, so that one drawn a moment
        // later still says it.
        let hours: TimeInterval = 7830  // 2h 10m 30s
        let days: TimeInterval = 275_400  // 3d 4h 30m
        return ProviderStatusBoard(signedOut: [
            SignedOutKind(kind: "codex"),
        ], limits: [
            ProviderLimits(
                source: "aiquokka", provider: "claude", login: "ambient", at: after(-300), plan: "Max",
                windows: [
                    UsageWindow(label: "5h", usedPercent: 46, targetPercent: 38, resetsAt: after(hours)),
                    UsageWindow(label: "weekly", usedPercent: 62, targetPercent: 71, resetsAt: after(days)),
                ]
            ),
            ProviderLimits(
                source: "aiquokka", provider: "claude", login: "env:7c1a44d0", at: after(-3600), plan: "Pro",
                windows: [
                    UsageWindow(label: "5h", usedPercent: 12, targetPercent: 38, resetsAt: after(hours)),
                    UsageWindow(label: "Weekly Fable", model: "Fable", usedPercent: 100, resetsAt: after(days)),
                ]
            ),
            ProviderLimits(
                source: "aiquokka", provider: "codex", login: "ambient", at: after(-900),
                unknown: "source aiquokka: not logged in"
            ),
        ])
    }

    mutating func providerStep(kind: String, step: String) -> ProviderStepResult? {
        guard step == "sign_in" else { return nil }
        guard let kindRow = providers().kinds.first(where: { $0.kind == kind }),
              kindRow.installed == true,
              !kindRow.ways.isEmpty
        else { return nil }
        if let standing = providerSteps[kind],
           open.contains(where: { $0.bead == standing.bead && $0.ask == standing.ask }) {
            return standing
        }

        let ask = (open.map(\.ask).max() ?? 3) + 1
        let bead = "yard-providers"
        let question = "How should \(kindRow.label) sign in?"
        let options = kindRow.ways.map { AskOption(label: $0) }
        let at = stamped(clock())
        open.append(OpenAsk(
            bead: bead,
            beadTitle: "Provider sign-in",
            ask: ask,
            question: question,
            asker: "yardmaster",
            since: at,
            options: options
        ))
        let card = Bead(
            id: bead,
            title: "Provider sign-in",
            body: "Sign \(kindRow.label) in on this yard.",
            stage: "decide",
            labels: ["providers"],
            asks: [
                BeadAsk(
                    ask: ask,
                    to: Self.user,
                    asker: "yardmaster",
                    since: at,
                    question: question,
                    context: ["requested_by: \(Self.user)", "kind: \(kind)"],
                    options: options,
                    state: "open"
                )
            ]
        )
        beads[bead] = card
        let result = ProviderStepResult(bead: bead, ask: ask)
        providerSteps[kind] = result
        emit(kind: "noted", bead: bead, data: [
            "text": .string(question),
            "provider_kind": .string(kind),
        ])
        return result
    }

    // MARK: - Inside

    @discardableResult
    private mutating func emit(kind: String, by actor: String = Self.user, bead: String = "", data: [String: JSONValue]) -> Event {
        head += 1
        let event = Event(seq: head, kind: kind, actor: actor, at: stamped(clock()), bead: bead, data: data)
        events.append(event)
        return event
    }

    /// Files the card the yardmaster waits for in the middle of an answer, as
    /// the yard files a permission, on their journal; nil once it was filed.
    mutating func askPermission() -> Int64? {
        guard permission == nil else { return nil }
        let ask = (open.map(\.ask).max() ?? 3) + 1
        permission = ask
        let question = "\(Self.coordinator) wants to use Bash, which needs a permission: may it?"
        let options = [
            AskOption(label: "Allow once", consequence: "runs it now, this one time"),
            AskOption(label: "No", consequence: "the agent is told no and goes on"),
            AskOption(label: youDecide, consequence: "leave it to \(Self.coordinator)"),
        ]
        let at = stamped(clock())
        let title = "Journal of \(Self.coordinator)"
        open.append(OpenAsk(
            bead: Self.journal, beadTitle: title, ask: ask, question: question, asker: Self.coordinator,
            since: at, options: options
        ))
        beads[Self.journal] = Bead(
            id: Self.journal, title: title, stage: "journal",
            asks: [BeadAsk(
                ask: ask, to: Self.user, asker: Self.coordinator, since: at, question: question,
                context: [
                    "It is to run: `git push origin login-fix`",
                    "The agent's own words for it: Push the login fix for review.",
                    "\"\(youDecide)\" counts as No.",
                ],
                options: options, state: "open"
            )]
        )
        emit(kind: "noted", by: Self.coordinator, bead: Self.journal, data: ["ask": .int(ask)])
        return ask
    }

    /// Takes back the card of a turn that was stopped, where it still waits.
    mutating func takeBackPermission() {
        if let permission {
            _ = decide(bead: Self.journal, ask: permission, state: "taken back")
        }
    }

    /// Moves an open ask to the decided, as the yard lists it, on the
    /// card and on the line: the bead waits for nobody then.
    private mutating func decide(
        bead id: String, ask: Int64, state: String, option: Int64 = 0, picks: [Int64] = [], words: String = "", returnAt: String = ""
    ) -> Bool {
        guard let index = open.firstIndex(where: { $0.bead == id && $0.ask == ask }) else { return false }
        let asked = open.remove(at: index)
        let card = beads[id]?.asks.first { $0.ask == ask }
        let ordered = picks.isEmpty ? (option > 0 ? [option] : []) : Array(Set(picks)).sorted()
        let firstOption = ordered.first ?? option
        let manyPicks = ordered.count >= 2 ? ordered : []
        let labels = card.map { card in
            manyPicks.compactMap { card.options.indices.contains(Int($0) - 1) ? card.options[Int($0) - 1].label : nil }
        } ?? []
        let label = card.flatMap { card in
            card.options.indices.contains(Int(firstOption) - 1) ? card.options[Int(firstOption) - 1].label : nil
        } ?? ""
        decided.insert(
            DecidedAsk(
                bead: id, beadTitle: asked.beadTitle, topic: asked.topic, ask: ask, question: asked.question,
                asker: asked.asker, since: asked.since, state: state, option: firstOption, optionLabel: label,
                words: words, by: Self.user, returnAt: returnAt, picks: manyPicks, pickLabels: labels
            ),
            at: 0
        )
        if var bead = beads[id], let at = bead.asks.firstIndex(where: { $0.ask == ask }) {
            bead.asks[at].state = state
            bead.asks[at].option = firstOption
            bead.asks[at].picks = manyPicks
            bead.asks[at].words = words
            beads[id] = bead
        }
        board.depots = board.depots.map { depot in
            var depot = depot
            depot.flows = depot.flows.map { flow in
                var flow = flow
                flow.stages = flow.stages.map { stage in
                    var stage = stage
                    stage.beads = stage.beads.map { bead in
                        var bead = bead
                        if bead.bead == id {
                            bead.remark = ""
                            bead.tone = "none"
                        }
                        return bead
                    }
                    return stage
                }
                return flow
            }
            return depot
        }
        emit(kind: "noted", bead: id, data: ["ask": .int(ask)])
        return true
    }
}

/// A time as the yard writes it, in RFC 3339.
private func stamped(_ date: Date) -> String {
    date.formatted(.iso8601)
}

/// What kind of file the bytes are, by their magic, as the yard reads it:
/// the pictures the phone sends are PNG or JPEG.
private func kind(of bytes: Data) -> String {
    guard isPicture(bytes) else { return "application/octet-stream" }
    return bytes.first == 0x89 ? "image/png" : "image/jpeg"
}
