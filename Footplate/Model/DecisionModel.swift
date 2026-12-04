import Foundation

/// The session's telling of a refusal, under a name the model's own
/// `words` field does not shadow.
private func refusalWords(_ error: ApiError) -> String { words(error) }

// One decision (design 3.5, after Android's model/DecisionModel.kt),
// read with `Bead`: the weighty lines first, the question, its context
// (always, as desktop draws it), its own bead and the beads it is about,
// each one row away from its description and notes (the own bead's from
// the read that drew the card), the options with what each costs and
// the recommended one, the words, and Pick, Later and Decline, with Ask
// about this under them: the coordinator's conversation, its draft
// started with the bead's id, as the bead card's Ask does. A pick that
// passes the gate (3.4) goes with `weighed` only after the unlock was
// passed, or the ask's number typed back where the phone has no screen
// lock; a cancelled unlock sends nothing and keeps the choice. A card
// the edge cannot approve shows the command that answers it instead of
// Pick. A run or setup ask is approved with Approve, always behind the
// gate, with `weighed`; an approval the yard refuses shows the yard's
// sentence with the per-type command instead, and is not made again.
// A secret card the phone offers shows one field per asked name that
// does not echo and Give instead: the login's code anywhere, any other
// secret where the yard is reached sealed, always behind the gate, with
// `weighed`; a giving the yard refuses is shown as an approval it
// refused, and every other secret card shows that command. Decline asks
// why in a field and sends at the next
// press; on a secret card it sends at the first, with no words and no
// field, since the yard takes none there. What was sent leaves the card;
// the list moves it to Decided when the yard's `noted` event comes.
// A depot pack too large to read whole is a summary card (yardr design
// y6gp 3.3): its sentences, which are `run.does`, are the first screen,
// and each file's line opens that file's whole text over the card, read
// from the ask the yard already sent. Approving it is the run card's,
// and a strong one is refused from a device by the yard, not here.
// A `user device pair` card says the door its approval crosses under its
// weight, sealed or plain, before the approval is sent; approving it
// answers the pairing it opened, once, and the card gives way to its QR
// screen (yardr-6maq 3.4): the QR for the new device to scan, the code
// for one with no camera, the minutes left and End. The pairing is held
// in this model's memory alone, never in `state` past the sitting: it is
// dropped when the card leaves the screen or another opens, when its
// time runs out and when End ends it, and nothing writes or prints it.

/// One option of a card, numbered from 1, `you decide` last.
struct Choice: Equatable, Sendable {
    var number: Int64
    var label: String
    /// What it costs, in body, secondary, under the label.
    var consequence: String
    /// Marked `recommended` in the accent at its right.
    var recommended: Bool = false
}

/// One bead a details row opens, with the row's state: shut until
/// tapped, then the bead's description and its notes. The card's own
/// bead is the first row, from the read that drew the card, so it has
/// no loading or error of its own: a read that fails fails the card.
/// Each bead the ask is about has a row after it, read once with the
/// whole-bead call when first opened.
struct AboutDetail: Equatable, Sendable {
    var id: String
    var title: String
    var stage: String
    /// The row is open: the description and notes, their loading or
    /// their error shows.
    var expanded: Bool = false
    /// The bead's description. An about-bead's is read once and kept
    /// while the card is open; the card's own is replaced by every read
    /// of the card.
    var body: String? = nil
    /// The bead's notes, newest last, read with the description.
    var notes: [CardNote] = []
    var loading: Bool = false
    /// Why the description was not read; the card stays usable.
    var error: String? = nil
}

/// A text behind a summary card's sentences: a file of the plan the
/// import writes, or a source it adds.
struct PackEntry: Equatable, Hashable, Sendable {
    enum Kind: Hashable, Sendable { case file, source }
    var kind: Kind
    var name: String
    /// What the import does with it, in the yard's word: `create` or
    /// `change` of a file, `added` of a source.
    var action: String
}

/// A file's SHA-256 as the copy that stands has it and as the import
/// writes it, whole. The old is empty on a create.
struct PackHashes: Equatable, Sendable {
    var old: String
    var new: String
}

/// One part of an opened text: a diff or a text, with the SHA-256 the
/// yard gave it where it gave one (a command file's).
struct PackPart: Equatable, Sendable {
    var title: String
    var body: String
    var diff: Bool = false
    var sha256: String = ""
}

/// One span of a marked line: plain text, or a `U+XXXX` mark standing for
/// one invisible character the file holds. A literal `U+XXXX` the file
/// holds is plain, so it draws as its neighbours do and only a true mark
/// takes the accent.
struct MarkedSpan: Equatable, Sendable {
    var text: String
    var mark: Bool = false
}

/// Whether the scalar shows as a `U+XXXX` mark in a summary card's file
/// texts: Go's Bidi_Control, every Cc but the tab, the line and paragraph
/// separators, and the zero-width characters. The tab stays literal: it is
/// visible spacing, as the yard's Letters keeps it. The split swallows
/// 000A/000B/000C/000D/0085 and 2028/2029 before they reach a line, so in a
/// line they show as structure; in a name, which has no split, they mark.
func isMarkedScalar(_ scalar: Unicode.Scalar) -> Bool {
    let v = scalar.value
    switch v {
    case 0x061C, 0x200E, 0x200F,
        0x202A, 0x202B, 0x202C, 0x202D, 0x202E,
        0x2066, 0x2067, 0x2068, 0x2069,
        0x2028, 0x2029,
        0x200B, 0x200C, 0x200D, 0xFEFF:
        return true
    case 0x0000...0x001F, 0x007F...0x009F:
        return v != 0x0009
    default:
        return false
    }
}

/// The marked reading of `raw`: each marked scalar as its uppercase
/// `U+XXXX`, every other scalar as it stands. Plain neighbours join one
/// span; each mark is its own, so the UI colors exactly the marks.
func markedSpans(of raw: String) -> [MarkedSpan] {
    var spans: [MarkedSpan] = []
    var plain = ""
    for scalar in raw.unicodeScalars {
        if isMarkedScalar(scalar) {
            if !plain.isEmpty {
                spans.append(MarkedSpan(text: plain))
                plain = ""
            }
            spans.append(MarkedSpan(text: String(format: "U+%04X", scalar.value), mark: true))
        } else {
            plain.unicodeScalars.append(scalar)
        }
    }
    if !plain.isEmpty || spans.isEmpty {
        spans.append(MarkedSpan(text: plain))
    }
    return spans
}

/// The marked reading of `raw` joined: for the nav title, which takes no
/// accent.
func markedReading(of raw: String) -> String {
    markedSpans(of: raw).map(\.text).joined()
}

/// One line of a part's body, and whether it is quiet: a diff's header,
/// the file names and the hunk markers, drawn quieter than the lines it
/// frames. The text is the marked reading, marks included: what is drawn
/// and copied.
struct PackLine: Equatable, Sendable {
    var spans: [MarkedSpan]
    var quiet: Bool = false
    var text: String { spans.map(\.text).joined() }
    init(text: String, quiet: Bool = false) {
        self.spans = [MarkedSpan(text: text)]
        self.quiet = quiet
    }
    init(spans: [MarkedSpan], quiet: Bool = false) {
        self.spans = spans.isEmpty ? [MarkedSpan(text: "")] : spans
        self.quiet = quiet
    }
}

extension PackPart {
    /// The body as its lines. The newline that ends the last one is not a
    /// line of its own. In a diff, what comes before the first hunk and
    /// each hunk's marker are quiet; the lines of a hunk are not, whatever
    /// they begin with. Each line is the marked reading of its raw: the
    /// body stays untouched, and an ordinary text reads exactly as before.
    var lines: [PackLine] {
        var split = body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        if split.last?.isEmpty == true { split.removeLast() }
        var inHunk = false
        return split.map { raw in
            let spans = markedSpans(of: raw)
            guard diff else { return PackLine(spans: spans) }
            if raw.hasPrefix("@@") { inHunk = true }
            return PackLine(spans: spans, quiet: !inHunk || raw.hasPrefix("@@"))
        }
    }
}

/// A text opened over a summary card, headed by its name, its action and
/// its hashes as the card's line gives them.
struct PackText: Equatable, Identifiable, Sendable {
    var entry: PackEntry
    /// A file's hashes; nil of a source, whose command files carry theirs.
    var hashes: PackHashes? = nil
    var parts: [PackPart]

    var id: String { "\(entry.kind)/\(entry.name)" }
}

/// What a summary card opens behind its sentences.
struct PackSummary: Equatable, Sendable {
    /// The lines of `proposes` that open a file, by their index there.
    var opens: [Int: PackEntry] = [:]
    /// What the sentences give no line of its own: the files the closing
    /// count folded in, then the sources the import adds. None of it hides
    /// behind a count.
    var more: [PackEntry] = []
    /// The text open over the card; nil while none is.
    var text: PackText? = nil
}

struct DecisionState: Equatable, Sendable {
    /// The bead was read: the card can be drawn.
    var read: Bool = false
    /// The ask's number: what is typed back where there is no screen lock.
    var ask: Int64 = 0
    /// The `WEIGHTY` lines, first on the card.
    var weighty: [String] = []
    /// What a pairing card says of the door its approval crosses, under
    /// its weight; nil on every other card, and once it is approved.
    var door: String? = nil
    /// The QR screen of an approved pairing, in place of the card while
    /// it stands.
    var pairing: PairingScreen? = nil
    var question: String = ""
    var context: [String] = []
    /// One details row for the card's own bead, first, then one for each
    /// bead the ask is about but for the card's own.
    var details: [AboutDetail] = []
    /// The bead ids that chip in the context and the details: the rows'
    /// own, each opening its row.
    var knownBeads: Set<String> = []
    var options: [Choice] = []
    /// Why the recommended option, under the list.
    var why: String = ""
    /// The option chosen, 0 while none is: Pick is enabled once one is.
    var chosen: Int64 = 0
    var signIn: [String] = []
    var chosenSignIn: String? = nil
    var accountCandidates: [SetupCandidate] = []
    var chosenAccount: String? = nil
    var accountTypingOffered: Bool = false
    var accountTyping: Bool = false
    var accountNames: [String] = []
    var words: String = ""
    /// What a card the edge cannot approve proposes, line by line.
    var proposes: [String] = []
    /// What a summary card opens behind those lines; nil on every other
    /// card, a whole pack card among them.
    var pack: PackSummary? = nil
    /// The card is approved with Approve behind the gate, not picked: a
    /// run or setup ask the yard has not refused.
    var approvable: Bool = false
    /// The command that answers it on the yard's machine, in place of
    /// Pick, Approve or Give: a secret ask, or an answer the yard
    /// refused. Nil on a card the phone answers on.
    var elsewhere: String? = nil
    /// The yard's sentence when it refused an approval, a pick or a
    /// giving.
    var refusal: String? = nil
    /// The card asks for a secret: it is given or answered on the yard's
    /// machine, and never picked or answered in words.
    var secret: Bool = false
    /// Only a secret card the edge cannot carry has the line that a
    /// secret never crosses the edge.
    var secretElsewhere: Bool = false
    /// The card offers its secret's fields on the phone (`offersSecrets`):
    /// one field per name that does not echo, and Give, in place of Pick,
    /// until the yard refuses the giving. False on every other card.
    var givable: Bool = false
    /// The names a givable card offers fields for, in the ask's order;
    /// empty on any other card.
    var secretNames: [String] = []
    /// The card is the ask for a harness login's one-time code: its one
    /// field is headed as the sign-in code, not by its name.
    var codeAsk: Bool = false
    /// The ask's number is to be typed back before the pick: the phone
    /// has no screen lock and the chosen pick passes the gate.
    var typeBack: Bool = false
    var typed: String = ""
    /// The prompt's reason while the unlock is asked.
    var unlocking: String? = nil
    /// Decline opened its field for why.
    var declining: Bool = false
    var declineWords: String = ""
    var sending: Bool = false
    /// What became of the ask, once it is open no more.
    var done: String? = nil
    /// Why the card was not read or a call did not go.
    var error: String? = nil
}

@MainActor
@Observable
final class DecisionModel {
    private var openedYard: String? = nil
    private var openedBead: String? = nil
    private var openedAsk: Int64 = 0
    private var readAsk: BeadAsk? = nil
    /// The card's own bead as its last read gave it, ready to be the
    /// first details row: its title, stage, description and notes. Set
    /// with `readAsk` and replaced by every read, since the read brings
    /// them whether or not the row is open, so an open row shows the
    /// notes of the latest read. Whether the row is open stays in
    /// `expandedDetails`, as for the others, and it starts shut.
    private var readOwn: AboutDetail? = nil
    private var chosen: Int64 = 0
    private var chosenSignIn: String? = nil
    private var chosenAccount: String? = nil
    private var wordsText: String = ""
    private var typedText: String = ""
    private var unlocking: String? = nil
    private var declining: Bool = false
    private var declineWordsText: String = ""
    private var sending: Bool = false
    /// The details rows open, the descriptions and notes read and their
    /// errors, by the bead each row is about. A read description and
    /// its notes are kept while the card is open; a failed row's error
    /// is forgotten when the row shuts, so opening it again reads anew.
    private var expandedDetails: Set<String> = []
    /// The text of a summary card open over it. Per ask and kept nowhere,
    /// like the rows above.
    private var shownText: PackEntry? = nil
    private var detailBodies: [String: String] = [:]
    /// Read with the body, so a bead with a body has its notes.
    private var detailNotes: [String: [CardNote]] = [:]
    /// Identifies the read that owns each loading row, so a stale read
    /// cannot clear a newer read for the same bead.
    private var detailReads: [String: UUID] = [:]
    private var detailErrors: [String: String] = [:]
    /// An answer was refused: the card shows the command instead.
    private var refused: Bool = false
    private var refusal: String? = nil
    private var errorText: String? = nil
    /// The pairing an approval of this card opened, for the QR screen:
    /// the one place the code and the QR are held. Dropped by `leave`,
    /// by another card opening, at the time the code runs out and by End.
    private var sitting: Sitting? = nil
    /// Drops the pairing at its time. Holds the instant and no code.
    private var expiry: Task<Void, Never>? = nil

    private struct Sitting {
        var target: ScreenRef
        var screen: PairingScreen
    }

    private let mailroom: Mailroom
    private let records: Records
    private let nav: Nav
    private let conversation: ConversationModel
    private let unlock: any UnlockPrompt
    /// The pictures the details rows' notes carry, asked for as each
    /// bead is read.
    private let notePictures: NotePictures
    private let now: @Sendable () -> Date
    private let zone: @Sendable () -> TimeZone
    /// How the pairing waits for its time to run out: the app sleeps, and
    /// the tests drive it.
    private let sleep: @Sendable (Duration) async throws -> Void
    private var boardsObserver: UUID? = nil
    private var readTask: Task<Void, Never>? = nil
    private var lastReadKey: String? = nil
    /// Whether the opened ask was last seen in the board's open, nil
    /// where no board has been seen for this card yet: an ask seen open
    /// and then gone was decided elsewhere, and its history is read.
    private var lastSeenOpen: Bool? = nil
    /// The card whose departure a whole read already covers: the person's
    /// own decision reads the queue, so the ask leaving the open list
    /// after it reads nothing more. Cleared when the card is left.
    private var answered: ScreenRef? = nil
    private var active = false
    /// Invalidates work that finishes after this card leaves the screen,
    /// including when the same card is opened again.
    private var activation = 0

    init(
        mailroom: Mailroom,
        records: Records,
        nav: Nav,
        conversation: ConversationModel,
        unlock: any UnlockPrompt,
        notePictures: NotePictures? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        zone: @escaping @Sendable () -> TimeZone = { .current },
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.mailroom = mailroom
        self.records = records
        self.nav = nav
        self.conversation = conversation
        self.unlock = unlock
        self.notePictures = notePictures ?? NotePictures()
        self.now = now
        self.zone = zone
        self.sleep = sleep
        boardsObserver = mailroom.observeBoards { [weak self] in
            self?.boardChanged()
        }
    }

    var state: DecisionState {
        guard let yard = openedYard, let bead = openedBead else { return DecisionState() }
        let board = mailroom.boards[yard]
        guard let ask = readAsk else { return DecisionState(error: errorText) }
        let weight = weightOf(board: board, bead: bead, askNumber: openedAsk, ask: ask)
        let done = board?.decided.first { $0.bead == bead && $0.ask == openedAsk }
            .flatMap { decided in
                board?.open.contains { $0.bead == bead && $0.ask == openedAsk } == false
                    ? became(decided, now: now(), zone: zone())
                    : nil
            }
        let approvable = approvable(ask)
        let sealed = isSealed(yard)
        let givable = givable(ask, sealed: sealed)
        let takesAccount = ask.setup.map { $0.given != true || !$0.missing.isEmpty } ?? false
        let typingOffered = approvable && offersAccount(ask.setup, sealed: sealed)
        // An approval always passes the gate: a run wants nothing
        // picked, a setup its preset. So does the giving of secrets.
        let gated = approvable
            ? ask.run != nil || chosen > 0
            : givable || (chosen > 0 && needsGate(weight: weight, identity: ask.identity, options: ask.options, option: chosen))
        let details = detailRows(of: ask, bead: bead)
        let pairs = ask.run.map(isDevicePairRun) ?? false
        return DecisionState(
            read: true,
            ask: openedAsk,
            weighty: weight.map(weightLine),
            door: pairs && approvable && done == nil ? pairDoor(sealed: sealed) : nil,
            pairing: pairingScreen(),
            question: ask.question,
            context: ask.context,
            details: details,
            knownBeads: Set(details.map(\.id)),
            options: ask.options.enumerated().map { index, option in
                Choice(number: Int64(index + 1), label: option.label, consequence: option.consequence, recommended: ask.recommend == Int64(index + 1))
            },
            why: ask.recommend > 0 ? ask.why : "",
            chosen: chosen,
            signIn: ask.setup?.signIn ?? [],
            chosenSignIn: chosenSignIn,
            accountCandidates: takesAccount ? ask.setup?.candidates ?? [] : [],
            chosenAccount: chosenAccount,
            accountTypingOffered: typingOffered,
            accountTyping: typingOffered && chosenAccount == nil,
            accountNames: typingOffered ? accountNames(ask.setup) : [],
            words: wordsText,
            proposes: proposes(ask),
            pack: packSummary(ask, shown: shownText),
            approvable: approvable,
            elsewhere: elsewhereCommand(bead: bead, ask: ask, chosen: chosen, refused: refused, sealed: sealed, signIn: chosenSignIn, account: chosenAccount),
            refusal: refusal,
            secret: ask.secret != nil,
            secretElsewhere: answeredElsewhere(ask.secret, sealed: sealed),
            givable: givable,
            secretNames: givable ? ask.secret?.env ?? [] : [],
            codeAsk: givesLoginCode(ask.secret),
            typeBack: gated && unlock.gate() == .typeBack,
            typed: typedText,
            unlocking: unlocking,
            declining: declining,
            declineWords: declineWordsText,
            sending: sending,
            done: done,
            error: errorText
        )
    }

    /// The card of `yard`/`bead`/`ask` is shown: its bead is read, and
    /// read again as the yard's queue moves.
    func open(yard: String, bead: String, ask: Int64) {
        let same = openedYard == yard && openedBead == bead && openedAsk == ask
        if same, active { return }
        activation += 1
        readTask?.cancel()
        if !same {
            dropSitting()
            openedYard = yard
            openedBead = bead
            openedAsk = ask
            readAsk = nil
            readOwn = nil
            chosen = 0
            chosenSignIn = nil
            chosenAccount = nil
            wordsText = ""
            typedText = ""
            unlocking = nil
            declining = false
            declineWordsText = ""
            sending = false
            expandedDetails = []
            shownText = nil
            detailBodies = [:]
            detailNotes = [:]
            detailReads = [:]
            detailErrors = [:]
            refused = false
            refusal = nil
            errorText = nil
            lastReadKey = nil
            lastSeenOpen = nil
            answered = nil
        }
        active = true
        boardChanged()
        if readAsk == nil {
            startRead()
        }
    }

    /// The card is no longer on the screen.
    func leave() {
        activation += 1
        active = false
        readTask?.cancel()
        readTask = nil
        // Any departure the ask makes from now on is another client's:
        // what the person decided here is covered already. What the card
        // last saw of the open list stays, so reopening it still sees the
        // departure.
        answered = nil
        unlocking = nil
        shownText = nil
        dropSitting()
        // A read finishing off-screen is discarded. Shut its empty row
        // so reopening the card offers a fresh tap instead of a blank one.
        for id in detailReads.keys where detailBodies[id] == nil {
            expandedDetails.remove(id)
        }
        detailReads = [:]
    }

    /// Chooses option `number`; a prompt asked for another is forgotten.
    func choose(_ number: Int64) {
        guard unlocking == nil, !sending else { return }
        chosen = number
        errorText = nil
    }

    func chooseSignIn(_ choice: String) {
        guard unlocking == nil, !sending, readAsk?.setup?.signIn.contains(choice) == true else { return }
        chosenSignIn = choice
        errorText = nil
    }

    /// Nil chooses typing, only where the sealed card offers it.
    func chooseAccount(_ source: String?) {
        guard unlocking == nil, !sending, let setup = readAsk?.setup,
              setup.given != true || !setup.missing.isEmpty else { return }
        if let source {
            guard setup.candidates.contains(where: { $0.source == source }) else { return }
        } else {
            guard let yard = openedYard, offersAccount(setup, sealed: isSealed(yard)) else { return }
        }
        chosenAccount = source
        errorText = nil
    }

    func words(_ text: String) {
        wordsText = text
    }

    func typed(_ text: String) {
        typedText = text
        errorText = nil
    }

    func declineWords(_ text: String) {
        declineWordsText = text
    }

    /// A line of a summary card tapped: the whole text of its file, or of
    /// a source the import adds, opens over the card. It is read from the
    /// ask already read, so nothing is called; the text shown is whatever
    /// the card holds when it is drawn, and none once the card no longer
    /// holds it.
    func openText(_ entry: PackEntry) {
        guard readAsk != nil else { return }
        shownText = entry
    }

    /// The text shut: the card as it was.
    func closeText() {
        shownText = nil
    }

    /// A details row tapped: shut where open, and where shut opened
    /// with the bead's description and notes, read once with the
    /// whole-bead call. A bead that fails to read shows its error on the
    /// row and the card stays usable; shutting the row forgets the
    /// error, so opening it again reads anew. A read description is kept
    /// with its notes while the card is open: opening the row again
    /// reads nothing more. The card's own bead is the one row with no
    /// call: it opens on what the card's read holds, which every read of
    /// the card replaces.
    func toggleDetails(_ id: String) async {
        guard let target = screen(), let ask = readAsk else { return }
        let own = id == target.bead
        guard own || ask.about.contains(where: { $0.id == id }) else { return }
        if expandedDetails.contains(id) {
            expandedDetails.remove(id)
            detailErrors.removeValue(forKey: id)
            return
        }
        expandedDetails.insert(id)
        if own {
            if let followed = mailroom.followed(target.yard), let readOwn {
                notePictures.fetch(readOwn.notes.flatMap(\.images), from: followed)
            }
            return
        }
        if detailBodies[id] != nil {
            if let followed = mailroom.followed(target.yard) {
                notePictures.fetch((detailNotes[id] ?? []).flatMap(\.images), from: followed)
            }
            return
        }
        if detailReads[id] != nil { return }
        guard let followed = mailroom.followed(target.yard) else {
            expandedDetails.remove(id)
            return
        }
        let activation = self.activation
        let read = UUID()
        detailReads[id] = read
        detailErrors.removeValue(forKey: id)
        defer {
            if detailReads[id] == read {
                detailReads.removeValue(forKey: id)
            }
        }
        do {
            let bead = try await followed.bead(id)
            guard active, self.activation == activation, screen() == target else { return }
            detailBodies[id] = bead.body
            // The notes in the bead card's order, by seq with ties as
            // served; their stamps are the card's and are not drawn here.
            detailNotes[id] = cardDetails(bead, error: nil, now: now(), zone: zone()).notes
            notePictures.fetch(bead.notes, from: followed)
        } catch let error as ApiError {
            guard active, self.activation == activation, screen() == target else { return }
            detailErrors[id] = refusalWords(error)
        } catch {
            guard active, self.activation == activation, screen() == target else { return }
            detailErrors[id] = refusalWords(ApiError.down(why: "an unexpected error"))
        }
    }

    /// Pick: straight to the yard where the pick passes no gate; else
    /// the unlock is asked first, or the ask's number typed back is
    /// checked, and only then is the pick sent with `weighed`.
    func pick() async {
        guard let screen = screen(), let ask = readAsk else { return }
        if sending || unlocking != nil { return }
        if elsewhereCommand(bead: screen.bead, ask: ask, chosen: chosen, refused: refused, sealed: isSealed(screen.yard)) != nil { return }
        // A run or setup ask is approved, not picked, even where the
        // yard refused the approval and the card shows the command.
        if ask.run != nil || ask.setup != nil { return }
        // A secret ask is given, never picked or answered in words: the
        // yard refuses both, and the words field is no place for a secret.
        // What the phone offers is given on the phone (`give`), every
        // other secret on the yard's machine.
        if ask.secret != nil { return }
        // An ask with no options is answered as option 0 with words:
        // an answer, not a pick, so it needs words but no weight gate.
        if ask.options.isEmpty {
            if wordsText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
            await send(target: screen, weighed: false)
            return
        }
        if chosen == 0 { return }
        let board = mailroom.boards[screen.yard]
        let weight = weightOf(board: board, bead: screen.bead, askNumber: screen.ask, ask: ask)
        if !needsGate(weight: weight, identity: ask.identity, options: ask.options, option: chosen) {
            await send(target: screen, weighed: false)
            return
        }
        let label = ask.options.indices.contains(Int(chosen - 1)) ? ask.options[Int(chosen - 1)].label : ""
        await passingTheGate(screen, ask: ask, reason: pickReason(option: label, yard: title(screen.yard))) {
            await send(target: screen, weighed: true)
        }
    }

    /// Approve: a run or setup ask, always behind the gate, with
    /// `weighed`. A setup wants its preset and any offered account settled
    /// first; typed values are trimmed and held only by this call. Where the
    /// phone has no screen lock the ask's number typed back stands for
    /// the unlock, as a pick's.
    func approve(values: [String: String] = [:]) async {
        guard let screen = screen(), let ask = readAsk else { return }
        // A pairing's QR screen stands where the card was: what it opened
        // is approved already, and a second approval would be refused.
        if sending || unlocking != nil || sitting != nil || !approvable(ask) { return }
        if ask.setup != nil, chosen == 0 { return }
        var accountValues: [String: String]? = nil
        if let setup = ask.setup, setup.given != true || !setup.missing.isEmpty {
            if let chosenAccount {
                guard setup.candidates.contains(where: { $0.source == chosenAccount }) else { return }
            } else if offersAccount(setup, sealed: isSealed(screen.yard)) {
                var trimmed: [String: String] = [:]
                for name in accountNames(setup) {
                    guard let value = values[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return }
                    trimmed[name] = value
                }
                accountValues = trimmed
            } else if !setup.candidates.isEmpty {
                return
            }
        }
        await passingTheGate(screen, ask: ask, reason: approveReason(what: approvalOf(ask), yard: title(screen.yard))) {
            await sendApproval(target: screen, ask: ask, values: accountValues)
        }
    }

    /// Give: the secrets of a card that offers them, each under its name,
    /// as the person typed them. Only on a card that offers them
    /// (`offersSecrets`): a secret the phone does not offer is answered on
    /// the yard's machine, so no path leads here from it. Always behind the
    /// gate, with `weighed`; where the phone has no screen lock the ask's
    /// number typed back stands for the unlock. Nothing is asked until every
    /// name has something typed. The values are held nowhere but in the
    /// call: the fields are the view's.
    func give(values: [String: String]) async {
        guard let screen = screen(), let ask = readAsk, let secret = ask.secret else { return }
        let sealed = isSealed(screen.yard)
        if sending || unlocking != nil || !givable(ask, sealed: sealed) { return }
        var trimmed: [String: String] = [:]
        for name in secret.env {
            guard let value = values[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return }
            trimmed[name] = value
        }
        guard !trimmed.isEmpty else { return }
        let codeAsk = givesLoginCode(secret)
        let what = codeAsk ? "the sign-in code"
            : secret.env.count == 1 ? "the secret" : "the secrets"
        await passingTheGate(screen, ask: ask, reason: giveReason(what, yard: title(screen.yard))) {
            await sendSecrets(target: screen, values: trimmed)
        }
    }

    /// Later: the ask is put aside.
    func later() async {
        guard let screen = screen(), !sending, unlocking == nil else { return }
        await call(target: screen, failed: "Not put aside") { followed in
            try await followed.later(bead: screen.bead, ask: screen.ask)
        }
    }

    /// Decline: the first press opens the field for why, the next sends.
    /// A secret ask takes no words in a decline (the yard refuses any, as
    /// they may be the secret), so its first press sends with none, and no
    /// field opens.
    func decline() async {
        guard let screen = screen(), !sending, unlocking == nil else { return }
        let why: String
        if readAsk?.secret != nil {
            why = ""
        } else {
            if !declining {
                declining = true
                return
            }
            why = declineWordsText.trimmingCharacters(in: .whitespacesAndNewlines)
            if why.isEmpty { return }
        }
        await call(target: screen, failed: "Not declined") { followed in
            try await followed.decline(bead: screen.bead, ask: screen.ask, words: why)
        }
    }

    /// End: the person takes the pairing whose code is on the screen back.
    /// The name sent is the phone's own user's (`Followed.endPairing`),
    /// never one the answer carried. What the yard ends leaves the screen
    /// with no code and no QR; what it refuses is its words on the screen,
    /// and the pairing stands with End to press again.
    func endPairing() async {
        guard let current = sitting, case .showing = current.screen.phase,
              current.screen.canEnd, !current.screen.ending, current.target == screen(),
              let followed = mailroom.followed(current.target.yard)
        else { return }
        let target = current.target
        let activation = self.activation
        sitting?.screen.ending = true
        sitting?.screen.refusal = nil
        do {
            try await followed.endPairing()
            guard self.activation == activation, sitting?.target == target else { return }
            ended(.ended)
        } catch let error as ApiError {
            guard self.activation == activation, sitting?.target == target else { return }
            sitting?.screen.ending = false
            sitting?.screen.refusal = "Not ended: \(refusalWords(error))"
        } catch {
            guard self.activation == activation, sitting?.target == target else { return }
            sitting?.screen.ending = false
            sitting?.screen.refusal = "Not ended: \(refusalWords(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// Ask about this: the coordinator's conversation is pushed onto the
    /// crew stack, its draft starting with the card's bead id, as the
    /// bead card's Ask does. The decision stays pushed on its own stack
    /// for the way back; nothing is sent and the ask stays open.
    func askCoordinator() {
        guard let yard = openedYard, let bead = openedBead else { return }
        let coordinator = coordinatorName(for: yard)
        conversation.askAbout(yard: yard, bead: bead, with: coordinator)
        nav.place = .crew
        nav.openConversation(yard: yard, with: coordinator)
    }

    /// The crew member Ask about this writes to and the button names:
    /// the yard's coordinator, as the bead card's Ask has it.
    func coordinatorName(for yard: String) -> String {
        coordinator(of: mailroom.followed(yard))
    }

    private struct ScreenRef: Equatable {
        var yard: String
        var bead: String
        var ask: Int64
    }

    private func screen() -> ScreenRef? {
        guard let yard = openedYard, let bead = openedBead else { return nil }
        return ScreenRef(yard: yard, bead: bead, ask: openedAsk)
    }

    /// Passes the gate in front of a weighty call, and only then goes on:
    /// the system's prompt with `reason`, or the ask's number typed back
    /// where the phone has no screen lock. A prompt that is cancelled, a
    /// card that left the screen and a number not typed back send
    /// nothing, and a card that changed while the prompt was open is to
    /// be reviewed again first.
    private func passingTheGate(_ screen: ScreenRef, ask: BeadAsk, reason: String, then proceed: () async -> Void) async {
        let activation = self.activation
        let readKey = lastReadKey
        switch unlock.gate() {
        case .prompt:
            unlocking = reason
            let passed = await unlock.prompt(reason: reason)
            guard self.activation == activation else { return }
            unlocking = nil
            guard passed, active, self.screen() == screen else { return }
            guard lastReadKey == readKey, readAsk == ask else {
                errorText = "The card changed while the unlock was open. Review it before answering."
                return
            }
            await proceed()
        case .typeBack:
            guard typedBack(typedText, screen.ask) else {
                errorText = "ask \(screen.ask)'s number was not typed back, so nothing was done"
                return
            }
            typedText = ""
            await proceed()
        }
    }

    private func send(target: ScreenRef, weighed: Bool) async {
        let option = chosen
        let words = wordsText.trimmingCharacters(in: .whitespacesAndNewlines)
        await answerCall(target: target, failed: "Not answered") { followed in
            try await followed.answer(bead: target.bead, ask: target.ask, option: option, words: words, weighed: weighed)
        }
    }

    private func sendApproval(target: ScreenRef, ask: BeadAsk, values: [String: String]?) async {
        if let run = ask.run {
            // A pairing card's approval answers the pairing it opened, and
            // the card gives way to its QR screen; any other leaves.
            await answerCall(target: target, failed: "Not approved", isApproval: true, approving: run) { followed in
                try await followed.approve(bead: target.bead, ask: target.ask, weighed: true)
            }
        } else {
            let option = chosen
            let signIn = ask.setup?.signIn.isEmpty == false ? chosenSignIn : nil
            let account = ask.setup.map { $0.given != true || !$0.missing.isEmpty } == true ? chosenAccount : nil
            await answerCall(target: target, failed: "Not approved", isApproval: true) { followed in
                try await followed.approveSetup(bead: target.bead, ask: target.ask, option: option, weighed: true, signIn: signIn, values: values, account: account)
            }
        }
    }

    /// Gives the typed values, each under its name. A call that ends with
    /// no word from the yard may have been taken, so a failure says it was
    /// not confirmed, never that it was not given.
    private func sendSecrets(target: ScreenRef, values: [String: String]) async {
        await answerCall(target: target, failed: "Not confirmed", isApproval: true) { followed in
            try await followed.give(bead: target.bead, ask: target.ask, values: values, weighed: true)
        }
    }

    /// Makes an answering call; what went leaves the card. What the yard
    /// refused shows the yard's sentence with the command that answers
    /// it instead, and is not made again; any other failure says why
    /// and keeps what was chosen.
    private func answerCall(target: ScreenRef, failed: String, isApproval: Bool = false, _ body: @escaping @MainActor (any Followed) async throws -> Void) async {
        await answerCall(target: target, failed: failed, isApproval: isApproval, approving: nil) { followed in
            try await body(followed)
            return nil
        }
    }

    /// `answerCall` for the approval of a run, which may answer a pairing:
    /// where the card is a pairing card, or the yard answered a pairing of
    /// any card (its code is shown to this call alone, so a screen that
    /// dropped it would lose it), what it answers, or the lack of it,
    /// takes the card's place as its QR screen and the card stays; any
    /// other answered card leaves. An answer that arrives after the card
    /// left the screen is dropped with it.
    private func answerCall(target: ScreenRef, failed: String, isApproval: Bool = false, approving run: Run?, _ body: @escaping @MainActor (any Followed) async throws -> Pairing?) async {
        guard let followed = mailroom.followed(target.yard) else { return }
        let activation = self.activation
        sending = true
        errorText = nil
        if isApproval { refusal = nil }
        defer { sending = false }
        do {
            let opened = try await body(followed)
            readQueue(of: target.yard, covering: target)
            guard active, self.activation == activation, screen() == target else { return }
            if let run, opened != nil || isDevicePairRun(run) {
                seat(opened, of: run, target: target)
            } else {
                nav.closeDecision(yard: target.yard, bead: target.bead, ask: target.ask)
            }
        } catch let error as ApiError {
            guard active, self.activation == activation, screen() == target else { return }
            if case .refused = error,
               let ask = readAsk,
               elsewhereCommand(bead: target.bead, ask: ask, chosen: chosen, refused: true, sealed: isSealed(target.yard)) != nil {
                refused = true
                refusal = refusalWords(error)
                errorText = nil
            } else {
                refused = false
                refusal = nil
                errorText = "\(failed): \(refusalWords(error))"
            }
        } catch {
            guard active, self.activation == activation, screen() == target else { return }
            errorText = "\(failed): \(refusalWords(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// Makes a call of the card; what went leaves the card for the
    /// list, what did not says why on it.
    private func call(target: ScreenRef, failed: String, _ body: @escaping @MainActor (any Followed) async throws -> Void) async {
        guard let followed = mailroom.followed(target.yard) else { return }
        let activation = self.activation
        sending = true
        errorText = nil
        defer { sending = false }
        do {
            try await body(followed)
            readQueue(of: target.yard, covering: target)
            guard active, self.activation == activation, screen() == target else { return }
            nav.closeDecision(yard: target.yard, bead: target.bead, ask: target.ask)
        } catch let error as ApiError {
            guard active, self.activation == activation, screen() == target else { return }
            errorText = "\(failed): \(refusalWords(error))"
        } catch {
            guard active, self.activation == activation, screen() == target else { return }
            errorText = "\(failed): \(refusalWords(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// The yard took the person's decision on `covering`, or another
    /// client decided the open card and `covering` is nil: the yard's
    /// whole queue is read, so the list moves the ask to Decided at once
    /// and the card's done-line is drawn from the fresh history. Left
    /// running, even where the card has left meanwhile: the decision
    /// stands, and nothing the card shows waits on the history. An own
    /// decision marks its card covered, so the ask leaving the open list
    /// after it reads nothing more.
    private func readQueue(of yard: String, covering: ScreenRef? = nil) {
        if let covering { answered = covering }
        let mailroom = self.mailroom
        Task { @MainActor in await mailroom.fetchWhole(yard) }
    }

    /// Seats the pairing an approval opened as the card's QR screen, held
    /// here and nowhere else, with the time it runs out set to drop it. A
    /// pairing card approved with nothing to show seats the screen that
    /// says so: the approval stands, and a "Not approved" would be false.
    private func seat(_ pairing: Pairing?, of run: Run, target: ScreenRef) {
        expiry?.cancel()
        expiry = nil
        // The card names whose pairing it is and for which device; a pairing
        // answered to a card that does not say takes the yard's names.
        let (user, device) = isDevicePairRun(run) ? (run.argv[3], run.argv[4]) : (pairing?.user ?? "", pairing?.device ?? "")
        // End is the user's own: the yard answers no pairing of another's
        // to a device (`DevicePairCloseSelf`), so an operator who approved a
        // member's has none to press, and the screen says where it ends.
        let mine = mailroom.followed(target.yard)?.state.loaded?.me.user
        let who = PairingScreen(user: user, device: device, phase: .over(.unshown), canEnd: user == mine)
        guard let pairing else {
            sitting = Sitting(target: target, screen: who)
            return
        }
        var screen = who
        screen.phase = .showing(pairing)
        sitting = Sitting(target: target, screen: screen)
        // The timer holds the instant and this model, never the code.
        let ends = pairing.expires
        let wait = ends.timeIntervalSince(now())
        let sleep = self.sleep
        expiry = Task { @MainActor [weak self] in
            try? await sleep(.seconds(max(wait, 0)))
            guard !Task.isCancelled else { return }
            self?.ended(.ranOut, at: ends)
        }
    }

    /// The pairing shown has ended for `over`: no code and no QR stand
    /// any more. A pairing already over stays as it ended first.
    private func ended(_ over: PairingOver, at ends: Date? = nil) {
        guard var current = sitting, case .showing(let pairing) = current.screen.phase else { return }
        if let ends, pairing.expires != ends { return }
        current.screen.phase = .over(over)
        current.screen.ending = false
        current.screen.refusal = nil
        sitting = current
        expiry?.cancel()
        expiry = nil
    }

    private func dropSitting() {
        expiry?.cancel()
        expiry = nil
        sitting = nil
    }

    /// The QR screen of the open card, as it reads now: a pairing whose
    /// time has passed is drawn as ended even before its timer has
    /// dropped it, so no screen shows a code past its end.
    private func pairingScreen() -> PairingScreen? {
        guard let sitting, sitting.target == screen() else { return nil }
        var shown = sitting.screen
        if case .showing(let pairing) = shown.phase, pairing.expires <= now() {
            shown.phase = .over(.ranOut)
            shown.ending = false
            shown.refusal = nil
        }
        return shown
    }

    /// Whether the yard's calls go sealed inside its channel: the client
    /// that will send the approval says, so the card's sentence is the
    /// door it crosses. A yard with no follower is told plain, the
    /// sentence that asks the more of the person.
    private func isSealed(_ yard: String) -> Bool {
        mailroom.followed(yard)?.sealed ?? false
    }

    private func boardChanged() {
        guard active, let screen = screen() else { return }
        let board = mailroom.boards[screen.yard]
        // The ask was open and is gone: another client decided it while
        // the card stood open, so its whole queue is read once and the
        // fresh decided draws the done-line. An ask the person decided
        // here is covered by that decision's own read; one never seen
        // open needs no read to say it is gone.
        let open = board?.open.contains { $0.bead == screen.bead && $0.ask == screen.ask } == true
        if lastSeenOpen == true, !open, answered != screen {
            readQueue(of: screen.yard)
        }
        lastSeenOpen = open
        let key = [
            board.map { String($0.head) } ?? "-",
            board?.beadEvents[screen.bead].map(String.init) ?? "-",
            board?.open.contains { $0.bead == screen.bead && $0.ask == screen.ask } == true ? "open" : "no",
            board?.decided.contains { $0.bead == screen.bead && $0.ask == screen.ask } == true ? "decided" : "no",
        ].joined(separator: "|")
        if key != lastReadKey {
            lastReadKey = key
            if readAsk != nil {
                startRead()
            }
        }
    }

    private func startRead() {
        guard let screen = screen() else { return }
        let activation = self.activation
        readTask?.cancel()
        readTask = Task { @MainActor in
            await readBead(target: screen, activation: activation)
        }
    }

    private func readBead(target: ScreenRef, activation: Int) async {
        guard let followed = mailroom.followed(target.yard) else { return }
        do {
            let bead = try await followed.bead(target.bead)
            guard active, self.activation == activation, screen() == target else { return }
            if let found = bead.asks.first(where: { $0.ask == target.ask }) {
                if !(found.setup?.signIn ?? []).contains(chosenSignIn ?? "") {
                    chosenSignIn = found.setup?.signIn.first
                }
                if readAsk == nil || chosenAccount.map({ source in
                    found.setup?.candidates.contains(where: { $0.source == source }) != true
                }) == true {
                    chosenAccount = found.setup?.candidates.first?.source
                }
                if found.setup?.given == true, found.setup?.missing.isEmpty == true {
                    chosenAccount = nil
                }
                readAsk = found
                // The read holds the bead whole, so its own details row is
                // made here, its notes in the bead card's order as an
                // about-bead's are, and no call is ever made for it.
                readOwn = AboutDetail(
                    id: target.bead,
                    title: bead.title,
                    stage: bead.stage,
                    body: bead.body,
                    notes: cardDetails(bead, error: nil, now: now(), zone: zone()).notes
                )
                notePictures.fetch(bead.notes, from: followed)
                if errorText?.hasPrefix("The yard has no ask") == true { errorText = nil }
            } else {
                errorText = "The yard has no ask \(target.ask) on \(target.bead)."
            }
        } catch let error as ApiError {
            guard active, self.activation == activation, screen() == target else { return }
            errorText = refusalWords(error)
        } catch {
            guard active, self.activation == activation, screen() == target else { return }
            errorText = refusalWords(ApiError.down(why: "an unexpected error"))
        }
    }

    /// The card's details rows: its own bead first, from the last read,
    /// then the beads the ask is about, each by what its row has read.
    /// An ask that names its own bead gets that one row, built from the
    /// read, not a second one from its about entry.
    private func detailRows(of ask: BeadAsk, bead: String) -> [AboutDetail] {
        var rows: [AboutDetail] = []
        if var own = readOwn {
            own.expanded = expandedDetails.contains(own.id)
            own.notes = own.notes.map(notePictures.shown)
            rows.append(own)
        }
        for about in ask.about where about.id != bead {
            rows.append(AboutDetail(
                id: about.id,
                title: about.title,
                stage: about.stage,
                expanded: expandedDetails.contains(about.id),
                body: detailBodies[about.id],
                notes: (detailNotes[about.id] ?? []).map(notePictures.shown),
                loading: detailReads[about.id] != nil,
                error: detailErrors[about.id]
            ))
        }
        return rows
    }

    private func approvable(_ ask: BeadAsk) -> Bool {
        (ask.run != nil || ask.setup != nil) && !refused
    }

    /// The card offers its secret's fields on the phone: it is one
    /// `offersSecrets` offers, and the yard has not refused a giving of it.
    private func givable(_ ask: BeadAsk, sealed: Bool) -> Bool {
        offersSecrets(ask.secret, sealed: sealed) && !refused
    }

    /// What the prompt names for the approval: the run's command whole,
    /// or the setup's pack.
    private func approvalOf(_ ask: BeadAsk) -> String {
        if let run = ask.run {
            return run.command.isEmpty ? run.argv.joined(separator: " ") : run.command
        }
        if let setup = ask.setup {
            return "setup of \(setup.label.isEmpty ? setup.pack : setup.label)"
        }
        return ""
    }

    private func title(_ yard: String) -> String {
        records.kept.yards.first { $0.name == yard }?.title ?? yard
    }
}

/// The card's weight: the queue's, which is read again with it, else
/// the bead's own.
private func weightOf(board: Board?, bead: String, askNumber: Int64, ask: BeadAsk) -> [AskWeight] {
    board?.open.first { $0.bead == bead && $0.ask == askNumber }?.weight
        ?? board?.decided.first { $0.bead == bead && $0.ask == askNumber }?.weight
        ?? ask.weight
}

/// What a card the edge cannot approve proposes, as its lines: the
/// command whole and what it does, the setup's pack and what it does,
/// or what a secret is asked for, what its value reaches, and the
/// names the fields below take values for.
func proposes(_ ask: BeadAsk) -> [String] {
    if let run = ask.run {
        var lines = runHead(run)
        lines += run.does
        if !run.back.isEmpty { lines.append("back: \(run.back)") }
        return lines
    }
    if let setup = ask.setup {
        var lines: [String] = []
        let label = setup.label.isEmpty ? setup.pack : setup.label
        if !label.isEmpty { lines.append("setup of \(label)") }
        lines += setup.does
        if !setup.back.isEmpty { lines.append("back: \(setup.back)") }
        return lines
    }
    if let secret = ask.secret {
        var lines: [String] = []
        if !secret.line.isEmpty { lines.append(secret.line) }
        // The reach stands between what is asked and the names the
        // fields take values for; a card with none (a harness key, a
        // waiting login, an older yard) is the line and the names, as
        // it was.
        lines += secret.reach
        if !secret.env.isEmpty { lines.append(secret.env.joined(separator: ", ")) }
        return lines
    }
    return []
}

/// The lines a run card has before its own sentences: the command whole,
/// then what the command is.
private func runHead(_ run: Run) -> [String] {
    var lines: [String] = []
    let command = run.command.isEmpty ? run.argv.joined(separator: " ") : run.command
    if !command.isEmpty { lines.append(command) }
    if !run.description.isEmpty { lines.append(run.description) }
    return lines
}

/// What a summary card opens behind its sentences, nil on any other card.
/// A file is opened from the line the yard tied it to (`files`, by the
/// index in `does`), never from the line's words; the files with no line
/// of their own, and the sources the import adds, are listed after the
/// lines, so that everything the card's closing count names can be read.
/// `shown` is the text asked for, found again in the ask as it is now.
func packSummary(_ ask: BeadAsk, shown: PackEntry?) -> PackSummary? {
    guard let run = ask.run, let pack = run.pack, pack.summary else { return nil }
    let objects = pack.plan?.objects ?? []
    let head = runHead(run).count
    var summary = PackSummary()
    for file in pack.files {
        guard let object = objects.first(where: { $0.kind == "file" && $0.name == file.name }) else { continue }
        let entry = PackEntry(kind: .file, name: object.name, action: object.action)
        if run.does.indices.contains(file.line) {
            summary.opens[head + file.line] = entry
        } else {
            summary.more.append(entry)
        }
    }
    summary.more += run.carried.map { PackEntry(kind: .source, name: $0.name, action: "added") }
    summary.text = shown.flatMap { packText($0, of: run) }
    return summary
}

/// The text of `entry` as the ask carries it: a create's whole text, a
/// change's diff with its new text behind it, a source's declaration with
/// its command files. Nil where the ask no longer holds it.
private func packText(_ entry: PackEntry, of run: Run) -> PackText? {
    switch entry.kind {
    case .file:
        guard let object = run.pack?.plan?.objects.first(where: { $0.kind == "file" && $0.name == entry.name }) else { return nil }
        let parts = object.action == "change"
            ? [PackPart(title: "Diff", body: object.diff, diff: true), PackPart(title: "New text", body: object.text)]
            : [PackPart(title: "Text", body: object.text)]
        return PackText(
            entry: PackEntry(kind: .file, name: object.name, action: object.action),
            hashes: PackHashes(old: object.oldSHA256, new: object.newSHA256),
            parts: parts
        )
    case .source:
        guard let source = run.carried.first(where: { $0.name == entry.name }) else { return nil }
        let files = source.files.map { PackPart(title: "Command file \($0.program)", body: $0.text, sha256: $0.sha256) }
        return PackText(
            entry: PackEntry(kind: .source, name: source.name, action: "added"),
            parts: [PackPart(title: "Declaration", body: source.text)] + files
        )
    }
}
