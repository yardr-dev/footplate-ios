import Foundation

// One conversation (design 3.5, after Android's
// model/ConversationModel.kt): read a page at a time from its newest
// end, older pages on scroll up while the yard says `more`; written
// to with `Mail`, the letter appearing once its `mail` event comes,
// never before and never twice; acknowledged as it is shown, through
// the Mailroom. The yard's row opens the same screen over its
// notices. A letter's images are drawn under its text; its other
// files are rows, each with its size and a Save that fetches the file and
// offers it to the system's Files dialog (footplate-ios-6frj). A chip
// tapped opens its bead as a sheet over the conversation. A letter that
// names an ask (`ask 3`, `ask 3 on yd-x`) draws it under the letter: a plain
// open option ask as Decide's own card to answer inline (folding past
// `inlineOptionFold` behind Open into Decide), an ask open no more as its
// decided state with no live pick, and any other open ask (run, secret, depot
// push, mapping, code, follow-on, weighty or words-only) as the preview with
// Open into Decide. An ask the yard does not list stays plain words. The
// composer's microphone writes what the person says into the draft, heard
// on the phone (footplate-ios-tedd): a recording is the model's, from the
// tap to its stop, its cross, a send, a call, the app leaving or the screen
// leaving, and the recognizer and the microphone stand behind `Dictation`.

/// One letter as the conversation shows it.
struct Shown: Equatable, Sendable {
    var seq: Int64
    /// The person's own: drawn in a bubble at the right. Any other is
    /// drawn the width of the conversation on no surface.
    var mine: Bool
    var text: String
    var time: String
    /// The letter's files that are no image, one row each.
    var files: [ShownFile] = []
    /// The letter's images, drawn under its text.
    var images: [ShownImage] = []
    /// The asks the letter names, in the order its words name them, each as
    /// either Decide's inline card or a preview with Open into Decide.
    var asks: [LetterAsk] = []
}

/// The whole text a long-press on the letter offers to copy, or nil
/// where the letter has none (an image alone). The copy is the
/// letter's words entire, never one link of them.
func copyableMessage(_ letter: Shown) -> String? {
    letter.text.isEmpty ? nil : letter.text
}

/// One image of a letter or of a bead's note: drawn under its text,
/// opened full on tap.
struct ShownImage: Equatable, Sendable {
    var hash: String
    var name: String
    /// The bytes, once fetched; nil while asked for, or missed.
    var bytes: Data? = nil
    /// Asked and missed: drawn as a placeholder with `name`.
    var missed: Bool = false
}

/// One image of a letter with its place in the letter, which keys the row
/// it is drawn in. The hash is no key: a letter may carry one file twice
/// (the same bytes picked twice), and two rows under one id draw a
/// warning from SwiftUI, which may reuse one row's view for both.
struct PlacedImage: Equatable, Sendable, Identifiable {
    var id: Int
    var image: ShownImage
}

/// The letter's images in the order they are drawn, each with its place.
func placedImages(_ letter: Shown) -> [PlacedImage] {
    letter.images.enumerated().map { PlacedImage(id: $0.offset, image: $0.element) }
}

/// Key for one inline ask in a conversation, by its bead and ask number.
struct InlineAskKey: Hashable, Sendable {
    var bead: String
    var ask: Int64
}

/// One ask drawn under a letter: either Decide's own `DecisionState` card
/// (for a plain open option ask or a decided ask), or a preview with Open
/// into Decide (for run, secret, depot-push, mapping, code, follow-on,
/// weighty, words-only, or not-yet-read open asks).
enum LetterAsk: Equatable, Sendable, Identifiable {
    case preview(AskPreview)
    case card(bead: String, ask: Int64, state: DecisionState)

    var id: String {
        switch self {
        case .preview(let preview): preview.id
        case .card(let bead, let ask, _): "\(bead) \(ask)"
        }
    }

    var bead: String {
        switch self {
        case .preview(let preview): preview.bead
        case .card(let bead, _, _): bead
        }
    }

    var ask: Int64 {
        switch self {
        case .preview(let preview): preview.ask
        case .card(_, let ask, _): ask
        }
    }

    var preview: AskPreview? {
        if case .preview(let preview) = self { return preview }
        return nil
    }

    var cardState: DecisionState? {
        if case .card(_, _, let state) = self { return state }
        return nil
    }
}

/// One ask the yard's board lists, either open or decided.
enum ListedAsk: Equatable, Sendable {
    case open(OpenAsk)
    case decided(DecidedAsk)

    var bead: String {
        switch self {
        case .open(let ask): ask.bead
        case .decided(let ask): ask.bead
        }
    }

    var ask: Int64 {
        switch self {
        case .open(let ask): ask.ask
        case .decided(let ask): ask.ask
        }
    }
}

/// An open ask a letter names, as the preview under the letter shows it
/// (footplate's `AskPreview`): that it waits on the person, which ask and
/// how long, and the question's first line; or, for an ask the yard will take
/// the default of, which is no wait, what the yard will do. Kept for asks
/// that stay in Decide (run, secret, depot-push, mapping, code, follow-on,
/// weighty, words-only) and while a plain open ask's bead is loading.
struct AskPreview: Equatable, Sendable, Identifiable {
    var bead: String
    var ask: Int64
    /// What the head calls it: `ask`, `run ask` or `secret ask`.
    var kind: String
    /// The question's first line, in plain words.
    var question: String
    /// How long it has waited: `now`, `5m`, `2h`, `3d`; empty where the
    /// yard's time cannot be read.
    var waits: String
    /// What the yard will do if nobody answers, as the open card says it
    /// (`No answer by 15:04: takes 2`), drawn between the head and the
    /// question: empty where the ask waits on the person
    /// (`OpenAsk.waitsOnPerson`), and where the time cannot be read.
    var defaultLine: String = ""

    var id: String { "\(bead) \(ask)" }

    /// What the preview says over the question, in the desktop's words:
    /// `Waiting on you · ask 3 · asked 7m`, a part without a word left out.
    /// An ask the yard will take is no wait, so it is not said to be one:
    /// `ask 3 · asked 7m`, with its line under it.
    var head: String {
        [defaultLine.isEmpty ? "Waiting on you" : "", "\(kind) \(ask)", waits.isEmpty ? "" : "asked \(waits)"]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

/// A picture picked for the letter: the shrunk JPEG and the name it
/// goes under. `id` tells one pick from the next: a pick is taken back by
/// it, and a send clears only the picks it sent.
struct Attached: Equatable, Sendable {
    var id: UUID = UUID()
    var bytes: Data
    var name: String
}

/// How many pictures one letter carries from the phone. Each is held,
/// shrunk to 700 KB at most, until the letter goes, so the bound is what
/// the phone's memory allows, far under the yard's own (64 files a mail).
let maxAttached = 10

/// The word under the letters while `count` picked pictures are prepared,
/// none where none does.
func attachingWords(_ count: Int) -> String? {
    switch count {
    case ...0: return nil
    case 1: return "Preparing the picture…"
    default: return "Preparing \(count) pictures…"
    }
}

/// One pick of the letter's row: its picture once it is prepared, and its
/// task while it is being read from Photos or shrunk.
private struct Pick {
    var id: UUID
    var picture: Attached? = nil
    var task: Task<Void, Never>? = nil
}

/// What the composer draws of dictation (footplate-ios-tedd).
struct DictationShown: Equatable, Sendable {
    /// The microphone stands in the icon row: the phone hears the locale on
    /// the device, no consent is refused, and no recording stands.
    var microphone: Bool = false
    /// Where a recording stands; the strip takes the place of the plus and
    /// the microphone.
    var recording: Recording? = nil
    /// The line over the composer: the first tap's, or a refusal's.
    var line: String? = nil
    /// The line is a refusal: a link to Settings stands beside it.
    var settings: Bool = false
    /// Moves each time the model writes the draft for the field to take
    /// (words heard, the draft a cancel puts back), so that the field,
    /// which keeps its own text, follows it.
    var written: Int = 0
}

/// One recording of the open conversation, from the tap to its end.
private struct Sitting {
    var token = UUID()
    var phase: Recording = .starting
    /// The draft as it stood at the tap: the words heard are written after
    /// it, and a cancel puts it back.
    var base: String
    var run: (any DictationRun)? = nil
    /// Reads what the run says.
    var hearing: Task<Void, Never>? = nil
    /// The bound on waiting for the final words after a stop.
    var settling: Task<Void, Never>? = nil
    /// Ends the recording that hears no words for a while.
    var quiet: Task<Void, Never>? = nil
}

struct ConversationState: Equatable, Sendable {
    /// Whom it is with, or `yard` for the yard's notices.
    var title: String = ""
    /// A crew member's state word, in meta beside the name.
    var state: String? = nil
    var waiting: Bool = false
    /// Oldest first, the newest at the foot.
    var letters: [Shown] = []
    /// Older letters wait, read on scroll up.
    var more: Bool = false
    /// A page is being read.
    var reading: Bool = false
    /// The bead ids that chip in the letters: the open and decided asks'
    /// beads, the beads the stream named, and those the yard confirmed
    /// when mail named them.
    var knownBeads: Set<String> = []
    /// The notices are read, not answered: no field.
    var writable: Bool = true
    var draft: String = ""
    var sending: Bool = false
    /// The pictures picked for the letter, in the order they were picked,
    /// drawn above the field.
    var attached: [Attached] = []
    /// How many picked pictures are being prepared.
    var attaching: Int = 0
    /// Why a page or a letter did not go, under the field.
    var error: String? = nil
    /// The picture opened full, drawn over the conversation.
    var full: ShownImage? = nil
    /// A chip's bead, drawn as a sheet over the conversation.
    var sheet: BeadRoute? = nil
    /// The microphone, its strip and its lines.
    var dictation: DictationShown = DictationShown()
}

private struct ConversationKey: Hashable {
    var yard: String
    var with: String
}

/// What asking for a picture answered: the bytes, or that there
/// are none. A bead's notes keep their pictures' answers the same way.
enum Picture: Equatable {
    case got(Data)
    case missed
}

/// How many letters a page is.
let conversationPage: Int64 = 30

/// The crew member a bead card's Ask writes to where the yard names
/// none of its own: a yard older than /user/me's `yardmaster` field.
let yardmaster = "yardmaster"

/// The crew member an Ask about a bead of `followed`'s yard writes to,
/// and names: what /user/me answered, or the yardmaster where the yard
/// answers none or is not read yet.
@MainActor
func coordinator(of followed: (any Followed)?) -> String {
    let named = followed?.state.loaded?.me.yardmaster ?? ""
    return named.isEmpty ? yardmaster : named
}

/// The draft with `bead` as its first words, keeping what is there.
func askDraft(_ draft: String, bead: String) -> String {
    if draft.hasPrefix("\(bead) ") { return draft }
    if draft == bead { return "\(bead) " }
    return "\(bead) \(draft)"
}

/// One id the yard was asked about, in one yard's mail.
struct AskedBead: Hashable, Sendable {
    var yard: String
    var bead: String
}

/// The bead ids that chip in `yard`'s mail: the open and decided asks'
/// beads, the beads the stream named, and those the yard confirmed when
/// mail named them (`looked`, by yard and id), a closed bead among them.
/// Only these chip: any other id-shaped word stays plain text.
func knownBeads(board: Board?, yard: String?, looked: [AskedBead: Bool]) -> Set<String> {
    var known: Set<String> = []
    if let board {
        known.formUnion(board.open.map(\.bead))
        known.formUnion(board.decided.map(\.bead))
        known.formUnion(board.beadEvents.keys)
    }
    for (asked, confirmed) in looked where confirmed && asked.yard == yard {
        known.insert(asked.bead)
    }
    return known
}

/// The asks `text` names that `board` lists (open or decided), each once in
/// the order `text` names them. `ask 3` resolves only when exactly one ask on
/// the board (across open and decided) has that number; `ask 3 on yd-x`
/// resolves that bead's ask alone. Anything unlisted or ambiguous stays plain.
func listedAsks(in text: String, board: Board) -> [ListedAsk] {
    guard !board.open.isEmpty || !board.decided.isEmpty else { return [] }
    var out: [ListedAsk] = []
    for named in askRefs(text) {
        guard let ask = namedAsk(named, in: board),
              !out.contains(where: { $0.bead == ask.bead && $0.ask == ask.ask }) else { continue }
        out.append(ask)
    }
    return out
}

/// The preview for one open ask of the queue.
func askPreview(of ask: OpenAsk, now: Date, zone: TimeZone) -> AskPreview {
    let line = ask.waitsOnPerson
        ? nil : defaultLine(picks: ask.default, at: ask.defaultAt, among: [], now: now, zone: zone)
    return AskPreview(
        bead: ask.bead,
        ask: ask.ask,
        kind: ask.run != nil ? "run ask" : ask.secret != nil ? "secret ask" : "ask",
        question: questionLine(ask.question),
        waits: waits(ask.since, now: now),
        defaultLine: line ?? ""
    )
}

/// The same preview from a bead read, whose options also name the default's labels.
func askPreview(of ask: BeadAsk, bead: String, now: Date, zone: TimeZone) -> AskPreview {
    AskPreview(
        bead: bead,
        ask: ask.ask,
        kind: ask.run != nil ? "run ask" : ask.secret != nil ? "secret ask" : "ask",
        question: questionLine(ask.question),
        waits: waits(ask.since, now: now),
        defaultLine: defaultLine(ask, now: now, zone: zone) ?? ""
    )
}

/// The open asks `text` names, one preview each in the order its words name
/// them, as footplate's `entry_refs` has it for a mail.
func askPreviews(in text: String, board: Board, now: Date, zone: TimeZone) -> [AskPreview] {
    listedAsks(in: text, board: board).compactMap { listed in
        guard case .open(let ask) = listed else { return nil }
        return askPreview(of: ask, now: now, zone: zone)
    }
}

/// The open or decided ask `named` names, where it names one uniquely.
func namedAsk(_ named: AskRef, in board: Board) -> ListedAsk? {
    if let bead = named.bead {
        if let open = board.open.first(where: { $0.bead == bead && $0.ask == named.ask }) {
            return .open(open)
        }
        if let decided = board.decided.first(where: { $0.bead == bead && $0.ask == named.ask }) {
            return .decided(decided)
        }
        return nil
    }
    let open = board.open.filter { $0.ask == named.ask }
    let decided = board.decided.filter { $0.ask == named.ask }
    guard open.count + decided.count == 1 else { return nil }
    if let first = open.first { return .open(first) }
    if let first = decided.first { return .decided(first) }
    return nil
}

/// A question's first line that says something, as footplate's `row_head`
/// has it: lines end at a line feed, a carriage return, a vertical tab, a
/// form feed, a next line and the Unicode line and paragraph separators,
/// and each is read as plain words with its edges trimmed. The preview
/// shows the first, whole; the card has the rest.
func questionLine(_ question: String) -> String {
    for line in question.unicodeScalars.split(whereSeparator: { lineBreaks.contains($0) }) {
        let said = plain(String(line)).trimmingCharacters(in: .whitespacesAndNewlines)
        if !said.isEmpty { return said }
    }
    return ""
}

private let lineBreaks: Set<Unicode.Scalar> = ["\n", "\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"]

@MainActor
@Observable
final class ConversationModel {
    private var openedYard: String? = nil
    private var openedWith: String? = nil
    private var pageLetters: [Letter] = []
    private var pageMore: Bool = false
    private var pageRead: Bool = false
    private(set) var draftText: String = ""
    private var sending: Set<ConversationKey> = []
    private var draftRevision: UInt64 = 0
    private(set) var reading: Bool = false
    private(set) var sendError: String? = nil
    /// The letter's row of pictures, in the order they were picked. A pick
    /// has its place from the moment it is picked, so a shrink that ends
    /// before an earlier pick's does not move ahead of it.
    private var picks: [Pick] = []
    private var fetched: [String: Picture] = [:]
    /// What was done to each file tapped Save on, by hash; none at rest.
    private var fileStates: [String: FileState] = [:]
    /// Where a file waiting for the Files dialog is written, under its hash.
    private let saves: URL
    private var fullHash: String? = nil
    private var sheetBead: BeadRoute? = nil
    /// The bead card's Ask, waiting for the open of the conversation
    /// it names.
    private var pendingAsk: (key: ConversationKey, bead: String)? = nil

    /// The phone's recognizer and microphone. Nothing of it is asked
    /// before the composer appears, and the engine only at a tap.
    private let dictation: any Dictation
    /// How long a stop waits for the recognizer's final words before the
    /// words that stand are taken as final.
    private let finalWait: Duration
    /// How long a recording stands with no new words before it ends by
    /// itself, as Android's does (footplate-android-tfq3): it goes through
    /// every pause, and this keeps a microphone from staying open on a
    /// phone put down, or writing down what is said near it.
    private let quietWait: Duration
    /// The model's timers, a seam for the tests: a test that waited on the
    /// clock would race it.
    private let wait: @Sendable (Duration) async throws -> Void
    /// The gate as last read: as the composer appears, as the app comes
    /// forward and at each tap. Never kept past the model.
    private var gate: DictationGate = .absent
    /// The unheard line, told once per conversation open: set by the open's
    /// read of the gate, never on a later read, and taken away where the
    /// gate leaves the unheard one.
    private var unheardTold = false
    private var unheardLine: String? = nil
    /// The first tap's line, standing from the tap until its recording ends.
    private var disclosure: String? = nil
    private var sitting: Sitting? = nil
    /// What the microphone hears lately, for the strip's bars. Apart from
    /// `state` so that its many changes redraw the bars and not the letters.
    private(set) var levels: [Float] = []
    private var dictatedWrites = 0
    /// Sends that wait for a recording to end.
    private var recordingWaiters: [CheckedContinuation<Void, Never>] = []

    private let mailroom: Mailroom
    private let pictures: Pictures
    private let notePictures: NotePictures
    private let shrink: @Sendable (Data) async -> Data?
    private let now: @Sendable () -> Date
    private let zone: @Sendable () -> TimeZone
    private var active = false
    private var generation = 0
    private var lastHead: Int64? = nil
    private var boardsObserver: UUID? = nil
    private var readTask: Task<Void, Never>? = nil
    private var activeRead: UUID? = nil
    /// A fetch in flight, by hash: one letter's image is asked
    /// for once.
    private var fetching: [String: Task<Void, Never>] = [:]
    /// What the yard answered for the ids shown mail named, by yard and
    /// id: a closed bead among the confirmed.
    private var looked: [AskedBead: Bool] = [:]
    /// The ids asked about and not yet answered, by yard and id: each is
    /// asked once.
    private var looking: Set<AskedBead> = []
    /// Beads read for inline ask cards, keyed by yard and bead, with the
    /// board signature each was last read at so board changes refresh them.
    private var readBeads: [AskedBead: Bead] = [:]
    private var readBeadKeys: [AskedBead: String] = [:]
    private var readingBeads: Set<AskedBead> = []
    /// Plain texts fetched for inline ask files, by lowercase SHA-256 hash.
    private var askTexts: [String: AskTextResult] = [:]
    private var fetchingAskTexts: Set<String> = []
    /// Per-inline-ask selections, in-flight sends, and errors, keyed by
    /// bead and ask number.
    private var inlineChosen: [InlineAskKey: Int64] = [:]
    private var inlineTicked: [InlineAskKey: Set<Int64>] = [:]
    private var inlineSending: Set<InlineAskKey> = []
    private var inlineErrors: [InlineAskKey: String] = [:]
    /// Open asks last seen in this conversation's letters, so an ask leaving
    /// the open list triggers a whole queue read for its decided state.
    private var seenOpenInlineAsks: Set<InlineAskKey> = []
    private var lastWholeRead: [String: String] = [:]

    init(
        mailroom: Mailroom,
        pictures: Pictures? = nil,
        notePictures: NotePictures? = nil,
        saves: URL = savesFolder,
        shrink: @escaping @Sendable (Data) async -> Data? = { downscaleForLetter($0) },
        now: @escaping @Sendable () -> Date = { Date() },
        zone: @escaping @Sendable () -> TimeZone = { .current },
        dictation: (any Dictation)? = nil,
        finalWait: Duration = .seconds(3),
        quietWait: Duration = .seconds(60),
        wait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.mailroom = mailroom
        let pictures = pictures ?? Pictures.live()
        self.pictures = pictures
        self.notePictures = notePictures ?? NotePictures(pictures: pictures)
        self.saves = saves
        self.shrink = shrink
        self.now = now
        self.zone = zone
        self.dictation = dictation ?? SpeechDictation()
        self.finalWait = finalWait
        self.quietWait = quietWait
        self.wait = wait
        boardsObserver = mailroom.observeBoards { [weak self] in
            self?.boardChanged()
        }
    }

    var state: ConversationState {
        guard let with = openedWith, let yard = openedYard else { return ConversationState() }
        let board = mailroom.boards[yard]
        let now = now()
        let zone = zone()
        if with == yardRow {
            return ConversationState(
                title: yardRow,
                letters: (board?.notices ?? []).sorted { $0.seq < $1.seq }.map {
                    Shown(seq: $0.seq, mine: false, text: $0.text, time: stamp($0.at, now: now, zone: zone))
                },
                knownBeads: knownBeads(board: board, yard: yard, looked: looked),
                writable: false,
                draft: draftText,
                error: sendError,
                sheet: sheetBead
            )
        }
        let stateWord = board?.stateOf(with)
        var builtAsks: [InlineAskKey: LetterAsk] = [:]
        let letters = mergedLetters(board).map { letter in
            let images = letter.files.filter(isImage)
            let others = letter.files.filter { !isImage($0) }
            let letterAsks: [LetterAsk] = board.map { board in
                listedAsks(in: letter.text, board: board).map { listed in
                    let key = InlineAskKey(bead: listed.bead, ask: listed.ask)
                    if let cached = builtAsks[key] { return cached }
                    let built = buildLetterAsk(listed, yard: yard, board: board, now: now, zone: zone)
                    builtAsks[key] = built
                    return built
                }
            } ?? []
            return Shown(
                seq: letter.seq,
                mine: board.map { letter.from == $0.me } ?? false,
                text: letter.text,
                time: stamp(letter.at, now: now, zone: zone),
                files: others.map { ShownFile($0, state: fileStates[$0.hash]) },
                images: images.map { file in
                    switch fetched[file.hash] {
                    case .got(let bytes): return ShownImage(hash: file.hash, name: file.name, bytes: bytes)
                    case .missed: return ShownImage(hash: file.hash, name: file.name, missed: true)
                    case nil: return ShownImage(hash: file.hash, name: file.name)
                    }
                },
                asks: letterAsks
            )
        }
        let fullImage: ShownImage? = fullHash.flatMap { hash in
            if let letterImg = letters.flatMap(\.images).first(where: { $0.hash == hash }) {
                return letterImg
            }
            for ask in builtAsks.values {
                guard case .card(_, _, let card) = ask else { continue }
                if let img = (card.contextFiles + card.options.compactMap(\.file))
                    .compactMap(\.picture)
                    .first(where: { $0.hash == hash }) {
                    return img
                }
            }
            return nil
        }
        return ConversationState(
            title: with,
            state: stateWord,
            waiting: stateWord == waitingOnYou,
            letters: letters,
            more: pageMore,
            reading: reading,
            knownBeads: knownBeads(board: board, yard: yard, looked: looked),
            draft: draftText,
            sending: sending.contains(ConversationKey(yard: yard, with: with)),
            attached: picks.compactMap(\.picture),
            attaching: picks.filter { $0.picture == nil }.count,
            error: sendError,
            full: fullImage,
            sheet: sheetBead,
            dictation: dictationShown
        )
    }

    /// The microphone's gate, its recording and its lines as the composer
    /// draws them. A refusal's line is the gate's and stands while the
    /// consent is refused; the first tap's stands from the tap. The unheard
    /// line is told once per open and stands while the gate is unheard,
    /// after a recording's own line.
    private var dictationShown: DictationShown {
        var shown = DictationShown(recording: sitting?.phase, written: dictatedWrites)
        switch gate {
        case .absent: break
        // No microphone; the line is told once per open below, where the
        // gate stands unheard.
        case .unheard: break
        case .offered: shown.microphone = true
        case .refused(let refusal):
            shown.line = refusalWords(refusal)
            shown.settings = true
        }
        if shown.line == nil { shown.line = disclosure }
        if shown.line == nil, case .unheard = gate { shown.line = unheardLine }
        return shown
    }

    /// The conversation `yard`/`with` is shown: read from its newest
    /// end, again whenever its yard is read again, and acknowledged
    /// as it is shown.
    func open(yard: String, with: String) {
        let same = openedYard == yard && openedWith == with
        // Any open takes the Ask, and only the conversation it names
        // keeps it.
        let ask = pendingAsk.flatMap { $0.key == ConversationKey(yard: yard, with: with) ? $0.bead : nil }
        pendingAsk = nil
        if same, active {
            if let ask { draft(askDraft(draftText, bead: ask)) }
            return
        }
        generation += 1
        concludeRecording()
        readTask?.cancel()
        readTask = nil
        activeRead = nil
        reading = false
        dropPreparing()
        // A new open is told the unheard line again, once.
        unheardTold = false
        unheardLine = nil
        if !same {
            pageLetters = []
            pageMore = false
            pageRead = false
            draftRevision &+= 1
            draftText = ""
            sendError = nil
            picks = []
            inlineChosen = [:]
            inlineTicked = [:]
            inlineErrors = [:]
            seenOpenInlineAsks = []
        }
        askTexts = askTexts.filter { $0.value.valid }
        // What was missed is asked for again; what is here stays.
        fetched = fetched.filter { _, picture in
            if case .got = picture { return true }
            return false
        }
        fullHash = nil
        sheetBead = nil
        // A save that failed is told once: the rows come back at rest.
        fileStates = [:]
        if let ask { draft(askDraft(draftText, bead: ask)) }
        // A conversation that comes back on screen reads its newest page
        // again, even when the follower's head has not changed.
        lastHead = nil
        openedYard = yard
        openedWith = with
        active = true
        showVisible()
        boardChanged()
        fetchShown()
        lookupShown()
        readInlineAsks()
    }

    /// The screen of `yard`'s conversation with `with` is gone: it leaves, unless
    /// another conversation has opened since. Chat's root is replaced by the
    /// next conversation in place, and a screen that disappears after its
    /// successor appeared must not close it.
    func leave(yard: String, with: String) {
        guard openedYard == yard, openedWith == with else { return }
        leave()
    }

    /// The conversation is no longer on the screen.
    func leave() {
        active = false
        generation += 1
        // The microphone is shut with the screen; the words heard stand in
        // the draft the conversation keeps.
        concludeRecording()
        readTask?.cancel()
        readTask = nil
        activeRead = nil
        reading = false
        dropPreparing()
        fullHash = nil
        sheetBead = nil
        for task in fetching.values { task.cancel() }
        mailroom.show(nil)
    }

    /// The person scrolled to the oldest letter shown: the page
    /// before it, while the yard has one.
    func older() async {
        guard active, pageMore, !reading, let oldest = pageLetters.first?.seq,
              let yard = openedYard, let with = openedWith, with != yardRow else { return }
        await read(yard: yard, with: with, before: oldest)
    }

    func draft(_ text: String) {
        // The person's own edit while a recording stands ends it: the words
        // heard so far are in the text they edited, and a recording that
        // went on would write over it.
        if sitting != nil, text != draftText { concludeRecording() }
        draftRevision &+= 1
        draftText = text
        sendError = nil
    }

    /// The bead card's Ask: the next open of `yard`'s conversation with
    /// the coordinator named `with` starts its draft with `bead` as the
    /// first words. Taken before the screen is shown, as `open` clears
    /// the draft of a conversation it was not showing.
    func askAbout(yard: String, bead: String, with: String = yardmaster) {
        pendingAsk = (ConversationKey(yard: yard, with: with), bead)
    }

    /// The open visit that may accept a picture after Photos has read it.
    /// A conversation can be left and reopened with the same names while a
    /// library read is still in flight, so its yard and correspondent alone
    /// do not identify the visit that launched the read.
    func attachmentVisit(yard: String, with: String) -> Int? {
        guard active, openedYard == yard, openedWith == with, with != yardRow else { return nil }
        return generation
    }

    /// Bytes already read join the row on the visit that opened the picker
    /// or camera. A failed read names the picture and takes no place.
    @discardableResult
    func attach(bytes: Data?, name: String, yard: String, with: String) -> (id: UUID, task: Task<Void, Never>)? {
        guard let visit = attachmentVisit(yard: yard, with: with) else { return nil }
        return attach(bytes: bytes, name: name, yard: yard, with: with, visit: visit)
    }

    /// Bytes already read join the row on the visit that opened the picker
    /// or camera. The visit prevents a late answer from an earlier screen
    /// from joining a later visit to this same conversation.
    @discardableResult
    func attach(bytes: Data?, name: String, yard: String, with: String, visit: Int) -> (id: UUID, task: Task<Void, Never>)? {
        let named = jpegName(name)
        guard let bytes else {
            guard isCurrentAttachmentVisit(visit, yard: yard, with: with) else { return nil }
            sendError = "The phone cannot read \(named)."
            return nil
        }
        return attach(load: { bytes }, name: name, yard: yard, with: with, visit: visit)
    }

    /// Reserve a row position before an asynchronous Photos read starts.
    /// Send joins this task, so a slow original cannot be left for the next
    /// letter merely because its bytes have not reached the model yet.
    @discardableResult
    func attach(
        load: @escaping @MainActor () async -> Data?,
        name: String,
        yard: String,
        with: String,
        visit: Int
    ) -> (id: UUID, task: Task<Void, Never>)? {
        guard isCurrentAttachmentVisit(visit, yard: yard, with: with) else { return nil }
        guard picks.count < maxAttached else {
            sendError = "A letter carries at most \(maxAttached) pictures."
            return nil
        }
        let named = jpegName(name)
        let id = UUID()
        let shrink = self.shrink
        let task = Task { @MainActor [weak self] in
            guard let bytes = await load() else {
                self?.landed(nil, id: id, named: named)
                return
            }
            guard !Task.isCancelled else { return }
            let worker = Task.detached { await shrink(bytes) }
            let shrunk = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled else { return }
            self?.landed(shrunk, id: id, named: named)
        }
        picks.append(Pick(id: id, task: task))
        return (id, task)
    }

    private func isCurrentAttachmentVisit(_ visit: Int, yard: String, with: String) -> Bool {
        active && openedYard == yard && openedWith == with && generation == visit && with != yardRow
    }

    /// A shrink ended: its picture takes its place in the row, or its pick
    /// is skipped with words naming it. A pick taken back, or dropped with
    /// its conversation, has no place any more, and what ended after it
    /// lands nowhere: whoever holds the pick's place owns it.
    private func landed(_ shrunk: Data?, id: UUID, named: String) {
        guard let index = picks.firstIndex(where: { $0.id == id }) else { return }
        if let shrunk {
            picks[index].picture = Attached(id: id, bytes: shrunk, name: named)
            picks[index].task = nil
        } else {
            picks.remove(at: index)
            sendError = "The phone cannot read \(named)."
        }
    }

    /// Every read or shrink in flight is cancelled and its pick dropped, so
    /// it never lands; the pictures already prepared stay.
    private func dropPreparing() {
        for pick in picks { pick.task?.cancel() }
        picks.removeAll { $0.picture == nil }
    }

    /// The picked picture `id` is taken back: a read or shrink in flight is
    /// cancelled and never lands, a prepared one leaves the row.
    func removeAttach(id: UUID) {
        guard let index = picks.firstIndex(where: { $0.id == id }) else { return }
        picks[index].task?.cancel()
        picks.remove(at: index)
    }

    /// The picture `hash` is opened full, drawn over the
    /// conversation until `closePicture`. One no letter shown
    /// carries opens nothing.
    func openPicture(_ hash: String) {
        fullHash = hash
    }

    /// The full picture shuts.
    func closePicture() {
        fullHash = nil
    }

    /// A chip tapped: its bead opens as a sheet over the
    /// conversation, leaving the tab alone, until `closeBeadSheet`.
    func openBead(_ id: String) {
        guard let yard = openedYard else { return }
        sheetBead = BeadRoute(yard: yard, bead: id)
    }

    /// Chooses or toggles option `option` on an open plain ask drawn inline
    /// under a letter. Options past `inlineOptionFold` cannot be selected
    /// inline: the person opens Decide for those.
    func chooseInline(bead: String, ask askNumber: Int64, option: Int64) {
        guard active, let yard = openedYard, let board = mailroom.boards[yard] else { return }
        let key = InlineAskKey(bead: bead, ask: askNumber)
        guard !inlineSending.contains(key),
              let open = board.open.first(where: { $0.bead == bead && $0.ask == askNumber }),
              !isExcludedFromInline(open),
              let beadAsk = inlineBeadAsk(yard: yard, board: board, open: open)
        else { return }
        let weight = weightOf(board: board, bead: bead, askNumber: askNumber, ask: beadAsk)
        let follows = followsOf(board: board, bead: bead, askNumber: askNumber, ask: beadAsk)
        guard beadAsk.isOpen, canAnswerInline(beadAsk, weight: weight, follows: follows) else { return }
        let visibleLimit = Int64(min(beadAsk.options.count, inlineOptionFold))
        guard option >= 1, option <= visibleLimit else { return }
        if beadAsk.several {
            let current = resolvedTicks(of: beadAsk, ticked: inlineTicked[key], visibleOptionLimit: inlineOptionFold)
            inlineTicked[key] = toggleTick(current, option: option, youDecide: youDecideNumber(in: beadAsk.options))
        } else {
            inlineChosen[key] = option
        }
        inlineErrors[key] = nil
    }

    /// Sends Decide's answer call for an open plain option ask drawn inline
    /// under a letter, then refreshes the queue and bead so both Decide and
    /// this conversation show it answered.
    func pickInline(bead: String, ask askNumber: Int64) async {
        guard active, let yard = openedYard, let followed = mailroom.followed(yard),
              let board = mailroom.boards[yard]
        else { return }
        let key = InlineAskKey(bead: bead, ask: askNumber)
        guard !inlineSending.contains(key),
              let open = board.open.first(where: { $0.bead == bead && $0.ask == askNumber }),
              !isExcludedFromInline(open),
              let beadAsk = inlineBeadAsk(yard: yard, board: board, open: open)
        else { return }
        let weight = weightOf(board: board, bead: bead, askNumber: askNumber, ask: beadAsk)
        let follows = followsOf(board: board, bead: bead, askNumber: askNumber, ask: beadAsk)
        guard beadAsk.isOpen, canAnswerInline(beadAsk, weight: weight, follows: follows) else { return }
        let visibleLimit = Int64(min(beadAsk.options.count, inlineOptionFold))
        let option: Int64
        let picks: [Int64]
        if beadAsk.several {
            let sorted = resolvedTicks(of: beadAsk, ticked: inlineTicked[key], visibleOptionLimit: inlineOptionFold).sorted()
            guard !sorted.isEmpty else { return }
            option = sorted.count == 1 ? sorted[0] : 0
            picks = sorted.count >= 2 ? sorted : []
        } else {
            let chosen = inlineChosen[key] ?? 0
            guard chosen >= 1, chosen <= visibleLimit else { return }
            option = chosen
            picks = []
        }
        inlineSending.insert(key)
        inlineErrors[key] = nil
        defer { inlineSending.remove(key) }
        do {
            try await followed.answer(
                bead: bead, ask: askNumber, option: option, words: "", weighed: false, shown: 0, picks: picks
            )
            inlineChosen[key] = nil
            inlineTicked[key] = nil
            await mailroom.fetchWhole(yard)
            if let fresh = try? await followed.bead(bead) {
                let askedBead = AskedBead(yard: yard, bead: bead)
                readBeads[askedBead] = fresh
                if let latestBoard = mailroom.boards[yard] {
                    readBeadKeys[askedBead] = inlineBeadKey(bead, in: latestBoard)
                }
            }
        } catch let error as ApiError {
            inlineErrors[key] = "Not answered: \(words(error))"
        } catch {
            inlineErrors[key] = "Not answered: \(words(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// The chip's sheet shuts: swiped down, or opened on the line.
    func closeBeadSheet() {
        sheetBead = nil
    }

    /// The microphone's gate, read from the phone now: as the composer
    /// appears and as the app comes forward, for the phone's answer changes
    /// where the person is not looking (a consent given in Settings, a model
    /// downloaded). The microphone shows only where this says so.
    func readDictationGate() {
        gate = dictationGate(dictation.standing())
        // Told once per open: the open's read names the unheard language,
        // and no later read names it again. Told leaves with its gate: the
        // microphone or a refusal takes the line away.
        if case .unheard(let language) = gate {
            if !unheardTold {
                unheardTold = true
                unheardLine = unheardWords(language)
            }
        } else {
            unheardLine = nil
        }
    }

    /// The microphone's tap. The gate is read again first, so that a tap on
    /// an icon that a later read would have taken away records nothing. At
    /// a tap that has a consent to ask for, the line says what is heard and
    /// where it goes, then the two prompts come, speech first, then the
    /// recording begins. A refusal hides the microphone, and the gate's
    /// line says which consent it was. The engine is started here and
    /// nowhere else.
    func dictate() async {
        guard active, sitting == nil, let with = openedWith, with != yardRow else { return }
        var standing = dictation.standing()
        gate = dictationGate(standing)
        guard gate == .offered else { return }
        let made = Sitting(base: draftText)
        let token = made.token
        sitting = made
        sendError = nil
        levels = []
        if dictationAsks(standing) {
            disclosure = dictationLine
            standing = await dictation.authorize()
            gate = dictationGate(standing)
            // The recording ended while the prompts stood (the screen was
            // left, the app went away, the cross was tapped): nothing starts.
            guard sitting?.token == token else { return }
            guard gate == .offered else {
                sitting = nil
                disclosure = nil
                return
            }
        }
        do {
            let run = try dictation.begin()
            sitting?.run = run
            sitting?.phase = .listening
            armQuiet(token)
            let events = run.events
            sitting?.hearing = Task { @MainActor [weak self] in
                for await event in events { self?.hear(event, token: token) }
                self?.runEnded(token: token)
            }
        } catch {
            sitting = nil
            disclosure = nil
            // The recognizer refused where the gate had allowed: the gate is
            // read again, and the microphone goes if the phone no longer hears.
            gate = dictationGate(dictation.standing())
            sendError = (error as? DictationFailure ?? .couldNotStart).words
        }
    }

    /// The strip's stop: the microphone is shut, the recognizer settles what
    /// it heard, and the words stand in the field.
    func stopDictation() async {
        guard sitting?.phase == .listening else { return }
        await finishRecording()
    }

    /// The strip's cross: what was heard is dropped, and the draft is as it
    /// was at the tap.
    func cancelDictation() {
        concludeRecording(restoring: true)
    }

    /// The app went to the background, or the phone's call or another app
    /// took the microphone: the recording ends where it stands, the words
    /// heard staying in the field.
    func backgrounded() {
        concludeRecording()
    }

    /// What a run says reaches the model by its recording's token: a
    /// recording that has ended is nobody's to write to.
    private func hear(_ event: DictationEvent, token: UUID) {
        guard let current = sitting, current.token == token else { return }
        switch event {
        case .level(let level):
            if current.phase == .listening { levels = entering(level, in: levels) }
        case .words(let text, let final):
            // Words with nothing in them leave what stands: a partial that has
            // heard nothing yet, or a final of silence after words were shown.
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                write(dictated(current.base, text))
                if !final, current.phase == .listening { armQuiet(token) }
            }
            if final { concludeRecording() }
        case .interrupted:
            concludeRecording()
        case .failed(let failure):
            concludeRecording(failure: failure)
        }
    }

    /// The run's stream ended with no word of how: the recording is over
    /// with the words that stand.
    private func runEnded(token: UUID) {
        guard sitting?.token == token else { return }
        concludeRecording()
    }

    /// The draft is written by the model, and the field takes it.
    private func write(_ text: String) {
        guard text != draftText else { return }
        draftRevision &+= 1
        draftText = text
        dictatedWrites &+= 1
    }

    /// A recording ends, whatever ended it. Its run is cancelled, so that
    /// the microphone is shut and the audio session given back where the
    /// recognizer has not already done it, and the words heard stand in the
    /// draft unless `restoring` puts back the draft as it was at the tap. A
    /// failure is said under the field; silence says nothing.
    private func concludeRecording(failure: DictationFailure? = nil, restoring: Bool = false) {
        guard let current = sitting else { return }
        sitting = nil
        current.hearing?.cancel()
        current.settling?.cancel()
        current.quiet?.cancel()
        current.run?.cancel()
        disclosure = nil
        levels = []
        if restoring { write(current.base) }
        if let words = failure?.words { sendError = words }
        for waiter in recordingWaiters { waiter.resume() }
        recordingWaiters = []
    }

    /// A stop: the microphone is shut and the recognizer settles what it
    /// heard, then the words it ends with stand and the recording is over.
    /// Waits for that, as a send needs the draft whole before it takes it.
    /// The wait has a bound, for a recognizer that never says it is done:
    /// the words that stand are then the words.
    private func finishRecording() async {
        guard let current = sitting else { return }
        switch current.phase {
        case .starting:
            // The prompts stand, or the microphone is opening: nothing is
            // heard yet to settle.
            concludeRecording()
            return
        case .listening:
            sitting?.phase = .finishing
            sitting?.quiet?.cancel()
            current.run?.finish()
            let token = current.token
            let wait = self.wait
            let bound = finalWait
            sitting?.settling = Task { @MainActor [weak self] in
                do { try await wait(bound) } catch { return }
                self?.settled(token)
            }
        case .finishing:
            break
        }
        guard sitting != nil else { return }
        await withCheckedContinuation { recordingWaiters.append($0) }
    }

    /// The final words did not come in the bound.
    private func settled(_ token: UUID) {
        guard sitting?.token == token else { return }
        concludeRecording()
    }

    /// The quiet timer starts again: the recording has heard words.
    private func armQuiet(_ token: UUID) {
        guard sitting?.token == token else { return }
        sitting?.quiet?.cancel()
        let wait = self.wait
        let quiet = quietWait
        sitting?.quiet = Task { @MainActor [weak self] in
            do { try await wait(quiet) } catch { return }
            self?.quieted(token)
        }
    }

    /// No words came for the quiet time: the microphone is shut, and the
    /// words that stand are kept, as at a stop. Nothing is said of it.
    private func quieted(_ token: UUID) {
        guard sitting?.token == token, sitting?.phase == .listening else { return }
        concludeRecording()
    }

    /// Sends the draft with `Mail`, carrying the picked pictures: each
    /// blob is put first, in the row's order, then one mail names their
    /// hashes, and the bytes are kept, once the mail has gone, so the
    /// letter draws the pictures at once. The letter is shown when its
    /// event comes, so it is shown once. The text may be empty with
    /// pictures; without any, the mail goes as before. Pictures still
    /// being read or shrunk are waited for, and a letter goes only with
    /// every picture it set out with: one taken back, one that will not
    /// shrink or a screen left meanwhile stops it, the draft and row as they were.
    /// Only the pictures sent leave the row: one picked after the send
    /// began is for the next letter. What the letter carried is cleared
    /// even when the screen was left while it went, where the same
    /// conversation's draft and row still stand. A recording that stands
    /// ends first, as Android's send does: it stops, its words are
    /// inserted, and the letter goes with them.
    func send() async {
        guard active, let yard = openedYard, let with = openedWith, with != yardRow else { return }
        let key = ConversationKey(yard: yard, with: with)
        guard !sending.contains(key) else { return }
        if sitting != nil {
            let visit = generation
            await finishRecording()
            guard active, visit == generation, openedYard == yard, openedWith == with, !sending.contains(key) else { return }
        }
        let text = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        let revision = draftRevision
        let carried = picks.map(\.id)
        guard !text.isEmpty || !carried.isEmpty, let followed = mailroom.followed(yard) else { return }
        let visit = generation
        sending.insert(key)
        defer { sending.remove(key) }
        sendError = nil
        for task in picks.compactMap(\.task) { await task.value }
        let attached = carried.compactMap { id in picks.first { $0.id == id }?.picture }
        guard attached.count == carried.count, visit == generation else { return }
        let what = switch attached.count {
        case 0: "The letter did not go"
        case 1: "The picture did not go"
        default: "The pictures did not go"
        }
        do {
            var files: [MailFile] = []
            for picture in attached {
                let blob = try await followed.putBlob(picture.bytes)
                files.append(MailFile(hash: blob.hash, name: picture.name))
            }
            try await followed.mail(to: with, text: text, files: files)
            for (picture, file) in zip(attached, files) {
                await pictures.keep(hash: file.hash, bytes: picture.bytes)
            }
            // The letter went: what it carried is cleared wherever the same
            // conversation's kept state still stands, the screen left or not.
            // A conversation opened meanwhile already cleared through open(),
            // so its new draft and row are untouched.
            guard openedYard == yard, openedWith == with else { return }
            if draftRevision == revision {
                draftText = ""
                draftRevision &+= 1
            }
            let sent = Set(attached.map(\.id))
            picks.removeAll { sent.contains($0.id) }
        } catch let error as ApiError {
            guard active, openedYard == yard, openedWith == with, draftRevision == revision else { return }
            sendError = "\(what): \(words(error))"
        } catch {
            guard active, openedYard == yard, openedWith == with, draftRevision == revision else { return }
            sendError = "\(what): \(words(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// Asks for every shown image not yet answered, once each:
    /// the fetch answers the state, which asks for what is still
    /// missing, until nothing is.
    private func fetchShown() {
        guard active, let yard = openedYard, let with = openedWith, with != yardRow,
              let followed = mailroom.followed(yard) else { return }
        let board = mailroom.boards[yard]
        for letter in mergedLetters(board) {
            for file in letter.files where isImage(file) {
                fetch(followed: followed, hash: file.hash)
            }
        }
    }

    /// Asks for `hash` once while its request is active: a
    /// cancelled request may be replaced, and a miss is a
    /// placeholder, not an error.
    private func fetch(followed: any Followed, hash: String) {
        if fetched[hash] != nil { return }
        if let current = fetching[hash], !current.isCancelled { return }
        let pictures = self.pictures
        let task = Task { @MainActor in
            let bytes: Data?
            do {
                bytes = try await pictures.bytes(hash: hash) { try await followed.blob(hash: hash) }
            } catch is ApiError {
                bytes = nil
            } catch {
                bytes = nil
            }
            if Task.isCancelled { return }
            // Only the fetch still registered for this hash may
            // answer: a cancelled one replaced on reopen does not.
            guard self.fetching[hash] != nil else { return }
            self.fetching.removeValue(forKey: hash)
            self.fetched[hash] = bytes.map { .got($0) } ?? .missed
        }
        fetching[hash] = task
    }

    /// The file `hash` of the open conversation's letters or inline asks that
    /// is no image: what a Save or "open the whole" names. A file is named by
    /// its hash alone, so a letter that carries one file under two names saves
    /// it under the first.
    private func shownFile(_ hash: String) -> BlobRef? {
        guard let yard = openedYard, let with = openedWith, with != yardRow else { return nil }
        for letter in mergedLetters(mailroom.boards[yard]) {
            if let file = letter.files.first(where: { $0.hash == hash && !isImage($0) }) { return file }
        }
        for (askedBead, bead) in readBeads where askedBead.yard == yard {
            for ask in bead.asks {
                let refs = ask.files + ask.options.compactMap(\.file)
                if let ref = refs.first(where: { $0.hash == hash && !isImage($0) && isLowerSHA256Hash($0.hash) }) {
                    return ref
                }
            }
        }
        return nil
    }

    /// Save on a row: the file `hash` is asked of the yard, checked against
    /// its hash and written as `<saves>/<hash>/<name>`, whose URL is the file
    /// the system's Files dialog is offered. Nil where there is none: the row
    /// then says why (`not saved: …`), unless the Save was turned away (one
    /// goes already, or the conversation shows no such file) or its task was
    /// cancelled (the screen leaving), which say nothing. The caller ends with
    /// `discardSaved(hash:)`, whichever way the dialog ends.
    func saveFile(_ hash: String) async -> URL? {
        guard active, let yard = openedYard, let followed = mailroom.followed(yard),
              isSHA256Hash(hash), let file = shownFile(hash),
              !fileStates.values.contains(.fetching) else { return nil }
        fileStates[hash] = .fetching
        let bytes: Data?
        do {
            bytes = try await followed.blob(hash: hash)
        } catch let error as ApiError {
            return saveFailed(hash, "not saved: \(words(error))")
        } catch {
            return saveFailed(hash, "not saved: \(words(ApiError.down(why: "an unexpected error")))")
        }
        // A screen that left meanwhile wants neither the file nor its words.
        guard !Task.isCancelled else {
            fileStates[hash] = nil
            return nil
        }
        guard let bytes else { return saveFailed(hash, fileGone) }
        // The yard's word for a hash is no proof of it: only the file its
        // own digest names is written.
        guard holds(hash, bytes) else { return saveFailed(hash, fileNotIt) }
        let root = saves
        let written = await Task.detached { try? writeSaved(bytes, of: file, under: root) }.value
        guard let url = written else { return saveFailed(hash, fileNotKept) }
        if Task.isCancelled {
            discardSaved(hash: hash)
            fileStates[hash] = nil
            return nil
        }
        fileStates[hash] = nil
        return url
    }

    /// A save that did not come to a file: the row says why, unless the task
    /// was cancelled, which is no failure to tell.
    private func saveFailed(_ hash: String, _ words: String) -> URL? {
        fileStates[hash] = Task.isCancelled ? nil : .failed(words)
        return nil
    }

    /// The Files dialog could not take the file: the row says why.
    func notSaved(hash: String, because error: Error) {
        guard isSHA256Hash(hash) else { return }
        fileStates[hash] = .failed("not saved: \(error.localizedDescription)")
    }

    /// The file `saveFile` wrote is no longer wanted: the dialog moved it
    /// away, or was shut. Its directory goes.
    func discardSaved(hash: String) {
        guard isSHA256Hash(hash) else { return }
        try? FileManager.default.removeItem(at: saves.appendingPathComponent(hash, isDirectory: true))
    }

    /// Asks the yard which of the ids the shown mail names are beads, of
    /// those the app does not know: a bead that closed falls out of every
    /// list, and its id in old mail would stand plain. Each id once per
    /// yard, through the `Bead` call, which answers for a closed bead too:
    /// what the yard answered is kept, and what it did not answer for want
    /// of a link is asked again when mail next comes into view. An id a
    /// list holds stays a bead after it leaves the list.
    private func lookupShown() {
        guard active, let yard = openedYard, let with = openedWith,
              let followed = mailroom.followed(yard) else { return }
        let board = mailroom.boards[yard]
        let texts = with == yardRow
            ? board?.notices.map(\.text) ?? []
            : mergedLetters(board).map(\.text)
        let known = knownBeads(board: board, yard: yard, looked: looked)
        var seen: Set<String> = []
        let named = texts.flatMap(beadIds).filter { seen.insert($0).inserted }
        for id in named where known.contains(id) && looked[AskedBead(yard: yard, bead: id)] != true {
            looked[AskedBead(yard: yard, bead: id)] = true
        }
        var wanted: [String] = []
        for id in named where !known.contains(id) && looked[AskedBead(yard: yard, bead: id)] == nil {
            if looking.insert(AskedBead(yard: yard, bead: id)).inserted { wanted.append(id) }
        }
        guard !wanted.isEmpty else { return }
        Task { @MainActor [weak self] in
            for id in wanted {
                let found: String?
                do {
                    found = try await followed.bead(id).id
                } catch ApiError.refused {
                    found = nil
                } catch is ApiError {
                    // The link says nothing of the id: asked again when
                    // mail next comes into view.
                    continue
                } catch {
                    continue
                }
                self?.looked[AskedBead(yard: yard, bead: id)] = (found == id)
            }
            for id in wanted { self?.looking.remove(AskedBead(yard: yard, bead: id)) }
        }
    }

    private func boardChanged() {
        guard active, let yard = openedYard, let with = openedWith else { return }
        // The notices name beads too, and read no pages.
        if with == yardRow {
            lookupShown()
            return
        }
        guard let board = mailroom.boards[yard] else { return }
        pageLetters = withEvents(board.lettersWith(with))
        showVisible()
        fetchShown()
        lookupShown()
        readInlineAsks()
        if board.head != lastHead {
            lastHead = board.head
            let gen = generation
            readTask?.cancel()
            readTask = Task { @MainActor in
                guard gen == self.generation else { return }
                await self.read(yard: yard, with: with, before: 0)
            }
        }
    }

    /// The pages read with the letters `since` the events brought:
    /// those newer than the oldest read, so no gap opens where an
    /// older page is unread. Nothing before the first page is read.
    private func withEvents(_ since: [Letter]) -> [Letter] {
        if !pageRead { return pageLetters }
        let board = openedYard.flatMap { mailroom.boards[$0] }
        let overlaid = since.map { letter in
            var copy = letter
            copy.reactions = board?.reactionsFor(letter) ?? letter.reactions
            return copy
        }
        let oldest = pageLetters.first?.seq ?? 0
        let newer = overlaid.filter { !pageMore || $0.seq >= oldest }
        if newer.allSatisfy({ candidate in pageLetters.contains(candidate) }) { return pageLetters }
        var bySeq: [Int64: Letter] = [:]
        for letter in pageLetters { bySeq[letter.seq] = letter }
        for letter in newer { bySeq[letter.seq] = letter }
        return bySeq.values.sorted { $0.seq < $1.seq }
    }

    private func mergedLetters(_ board: Board?) -> [Letter] {
        guard let board, let with = openedWith else { return pageLetters }
        let since = board.lettersWith(with)
        if !pageRead { return pageLetters }
        let oldest = pageLetters.first?.seq ?? 0
        let newer = since.filter { !pageMore || $0.seq >= oldest }
        var bySeq: [Int64: Letter] = [:]
        for letter in pageLetters { bySeq[letter.seq] = letter }
        for letter in newer {
            var copy = letter
            copy.reactions = board.reactionsFor(letter)
            bySeq[letter.seq] = copy
        }
        return bySeq.values.sorted { $0.seq < $1.seq }
    }

    /// Reads the page before `before` (0: the newest) into the pages,
    /// by seq, so a page read again adds only what is new.
    private func read(yard: String, with: String, before: Int64) async {
        guard let followed = mailroom.followed(yard) else { return }
        let gen = generation
        let request = UUID()
        activeRead = request
        reading = true
        do {
            let page = try await followed.conversation(with: with, limit: conversationPage, before: before)
            guard gen == generation, request == activeRead, active, openedYard == yard, openedWith == with else { return }
            var bySeq: [Int64: Letter] = [:]
            for letter in pageLetters { bySeq[letter.seq] = letter }
            for letter in page.letters { bySeq[letter.seq] = letter }
            // The newest page read again says nothing of what is
            // older than it; an older page says whether more is
            // older still.
            pageMore = before == 0 && pageRead ? pageMore : page.more
            pageLetters = bySeq.values.sorted { $0.seq < $1.seq }
            pageRead = true
            reading = false
            activeRead = nil
            showVisible()
            fetchShown()
            lookupShown()
            readInlineAsks()
        } catch let error as ApiError {
            guard gen == generation, request == activeRead else { return }
            reading = false
            activeRead = nil
            sendError = words(error)
        } catch {
            guard gen == generation, request == activeRead else { return }
            reading = false
            activeRead = nil
        }
    }

    /// Builds the `LetterAsk` for one ask listed on `board`, using Decide's
    /// `buildDecisionState` for plain open option asks and decided asks, and
    /// `AskPreview` for excluded or not-yet-read open asks.
    private func buildLetterAsk(
        _ listed: ListedAsk, yard: String, board: Board, now: Date, zone: TimeZone
    ) -> LetterAsk {
        let key = InlineAskKey(bead: listed.bead, ask: listed.ask)
        let readBead = readBeads[AskedBead(yard: yard, bead: listed.bead)]
        let readAsk = readBead?.asks.first { $0.ask == listed.ask }
        let askFileBuilder: (BlobRef) -> AskFile = { [notePictures, askTexts, fileStates] ref in
            makeAskFile(ref, pictures: notePictures, texts: askTexts, fileStates: fileStates)
        }
        switch listed {
        case .decided(let decided):
            let ask = readAsk ?? beadAsk(from: decided)
            let state = buildDecisionState(DecisionStateInput(
                bead: decided.bead,
                askNumber: decided.ask,
                ask: ask,
                board: board,
                closed: readBead?.status == "closed",
                visibleOptionLimit: inlineOptionFold,
                askFile: askFileBuilder,
                now: now,
                zone: zone
            ))
            return .card(bead: decided.bead, ask: decided.ask, state: state)
        case .open(let open):
            if isExcludedFromInline(open) {
                return .preview(askPreview(of: open, now: now, zone: zone))
            }
            guard let ask = inlineBeadAsk(yard: yard, board: board, open: open) else {
                return .preview(askPreview(of: open, now: now, zone: zone))
            }
            let weight = weightOf(board: board, bead: open.bead, askNumber: open.ask, ask: ask)
            let follows = followsOf(board: board, bead: open.bead, askNumber: open.ask, ask: ask)
            guard canAnswerInline(ask, weight: weight, follows: follows) else {
                return .preview(askPreview(of: open, now: now, zone: zone))
            }
            let state = buildDecisionState(DecisionStateInput(
                bead: open.bead,
                askNumber: open.ask,
                ask: ask,
                board: board,
                chosen: inlineChosen[key] ?? 0,
                ticked: inlineTicked[key],
                sending: inlineSending.contains(key),
                error: inlineErrors[key],
                closed: readBead?.status == "closed",
                visibleOptionLimit: inlineOptionFold,
                askFile: askFileBuilder,
                now: now,
                zone: zone
            ))
            return .card(bead: open.bead, ask: open.ask, state: state)
        }
    }

    /// The `BeadAsk` for an open ask in the conversation: the bead's own read
    /// once fetched, else synthesized from the open queue row where it already
    /// carries options.
    private func inlineBeadAsk(yard: String, board: Board, open: OpenAsk) -> BeadAsk? {
        let askedBead = AskedBead(yard: yard, bead: open.bead)
        if readBeadKeys[askedBead] == inlineBeadKey(open.bead, in: board),
           let read = readBeads[askedBead]?.asks.first(where: { $0.ask == open.ask }) {
            return read
        }
        return open.options.isEmpty ? nil : beadAsk(from: open)
    }

    /// Reads the beads of asks named in visible letters and refreshes them
    /// whenever the board moves for those beads. Also triggers a whole queue
    /// read when a visible ask leaves the open list or an ask ref is not in
    /// the open list yet so decided asks show their state inline.
    private func readInlineAsks() {
        guard active, let yard = openedYard, let with = openedWith, with != yardRow,
              let followed = mailroom.followed(yard), let board = mailroom.boards[yard]
        else { return }
        let letters = mergedLetters(board)
        let refs = letters.flatMap { askRefs($0.text) }
        guard !refs.isEmpty else {
            seenOpenInlineAsks = []
            return
        }
        var listed: [ListedAsk] = []
        var unresolved = false
        for ref in refs {
            if let found = namedAsk(ref, in: board) {
                if !listed.contains(where: { $0.bead == found.bead && $0.ask == found.ask }) {
                    listed.append(found)
                }
            } else {
                unresolved = true
            }
        }
        let currentOpen = Set(listed.compactMap { item -> InlineAskKey? in
            if case .open(let ask) = item { return InlineAskKey(bead: ask.bead, ask: ask.ask) }
            return nil
        })
        let departed = !seenOpenInlineAsks.subtracting(currentOpen).isEmpty
        seenOpenInlineAsks = currentOpen
        if departed || unresolved {
            let wholeKey = "\(yard)|\(board.head)|\(board.applied)|\(board.open.count)|\(refs.count)"
            if lastWholeRead[yard] != wholeKey {
                lastWholeRead[yard] = wholeKey
                let mailroom = self.mailroom
                Task { @MainActor in await mailroom.fetchWhole(yard) }
            }
        }
        for item in listed {
            if case .open(let open) = item, isExcludedFromInline(open) {
                continue
            }
            if case .open(let open) = item, !open.options.isEmpty || !open.files.isEmpty {
                fetchInlineAskFiles(beadAsk(from: open), from: followed)
            }
            let askedBead = AskedBead(yard: yard, bead: item.bead)
            let key = inlineBeadKey(item.bead, in: board)
            if readBeadKeys[askedBead] == key,
               let cached = readBeads[askedBead], let found = cached.asks.first(where: { $0.ask == item.ask }) {
                fetchInlineAskFiles(found, from: followed)
            }
            guard readBeadKeys[askedBead] != key, readingBeads.insert(askedBead).inserted else { continue }
            let beadID = item.bead
            let askNumber = item.ask
            Task { @MainActor [weak self] in
                let bead: Bead
                do {
                    bead = try await followed.bead(beadID)
                } catch ApiError.refused {
                    guard let self else { return }
                    self.readingBeads.remove(askedBead)
                    if !self.retryInlineBeadReadIfBoardMoved(beadID, yard: yard, key: key) {
                        self.readBeadKeys[askedBead] = key
                    }
                    return
                } catch {
                    // A transient failure retries on the next open or board change.
                    guard let self else { return }
                    self.readingBeads.remove(askedBead)
                    _ = self.retryInlineBeadReadIfBoardMoved(beadID, yard: yard, key: key)
                    return
                }
                guard let self else { return }
                self.readingBeads.remove(askedBead)
                guard !self.retryInlineBeadReadIfBoardMoved(beadID, yard: yard, key: key) else { return }
                self.readBeads[askedBead] = bead
                self.readBeadKeys[askedBead] = key
                self.looked[askedBead] = true
                if let found = bead.asks.first(where: { $0.ask == askNumber }) {
                    self.fetchInlineAskFiles(found, from: followed)
                }
            }
        }
    }

    /// A board change while `Bead` was in flight makes its answer stale.
    /// Leave the newer signature unread and fetch it again for the visible
    /// asks, rather than letting the old options stay tappable.
    private func retryInlineBeadReadIfBoardMoved(_ bead: String, yard: String, key: String) -> Bool {
        guard let board = mailroom.boards[yard], inlineBeadKey(bead, in: board) != key else { return false }
        if active, openedYard == yard { readInlineAsks() }
        return true
    }

    private func inlineBeadKey(_ bead: String, in board: Board) -> String {
        let openSig = board.open
            .filter { $0.bead == bead }
            .map { "\($0.ask):\($0.defaultAt):\($0.weight.count):\($0.follows.count)" }
            .joined(separator: ",")
        let decidedSig = board.decided
            .filter { $0.bead == bead }
            .map { "\($0.ask):\($0.state):\($0.byDefault):\($0.option):\($0.picks)" }
            .joined(separator: ",")
        return "\(board.head)|\(board.beadEvents[bead].map(String.init) ?? "-")|\(openSig)|\(decidedSig)"
    }

    /// Fetches pictures and UTF-8 plain-text files carried by an inline ask,
    /// using the same hash guards and text decoder as `DecisionModel`.
    private func fetchInlineAskFiles(_ ask: BeadAsk, from followed: any Followed) {
        let refs = ask.files + ask.options.compactMap(\.file)
        notePictures.fetchRefs(refs, from: followed)
        for ref in refs where ref.kind == "text/plain; charset=utf-8" && isLowerSHA256Hash(ref.hash) {
            let hash = ref.hash
            if askTexts[hash] != nil { continue }
            guard fetchingAskTexts.insert(hash).inserted else { continue }
            Task { @MainActor [weak self] in
                defer { self?.fetchingAskTexts.remove(hash) }
                let bytes: Data?
                do {
                    bytes = try await followed.blob(hash: hash)
                } catch {
                    bytes = nil
                }
                guard let self else { return }
                if let bytes, holds(hash, bytes) {
                    self.askTexts[hash] = readAskText(bytes)
                } else {
                    self.askTexts[hash] = AskTextResult(words: "", cut: false, valid: false)
                }
            }
        }
    }

    /// Only letters in the pages shown by this screen can move the
    /// shared inbox acknowledgement cursor. Older unread letters wait
    /// for their page, even when they are from the same correspondent.
    private func showVisible() {
        guard active, let yard = openedYard, let with = openedWith else { return }
        if with == yardRow {
            mailroom.show(OnScreen(yard: yard, party: yardRow, visible: []))
            return
        }
        let shown = mergedLetters(mailroom.boards[yard])
        mailroom.show(OnScreen(yard: yard, party: with, visible: Set(shown.map(\.seq))))
    }
}
