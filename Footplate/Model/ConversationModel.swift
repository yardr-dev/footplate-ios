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
// tapped opens its bead as a sheet over the conversation. An ask stands
// once, as a row that opens its card in Decide: under the first letter shown
// that names it (`ask 3`, `ask 3 on yd-x`), else at the time it was asked in
// its asker's conversation (`placement`, footplate-ios-317k). Open or
// decided, its row is made from the queue's row alone (footplate-ios-x2y5):
// nothing is answered at a row and no bead is read for one. An ask the yard
// does not list stays plain words. The one exception is the card a member
// waits for while their answer grows (footplate-ios-81sz): it is answered
// under the words, and its bead is read for that (`LiveTurn`).
// The composer's microphone writes what the person says into the draft, heard
// on the phone (footplate-ios-tedd): a recording is the model's, from the tap
// to its stop, its cross, a send, a call, the app leaving or the screen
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
    /// The asks the letter is the first shown to name, in the order its words
    /// name them, each a row that opens its card.
    var asks: [AskPreview] = []
    /// The emoji on the letter, one a party.
    var reactions: [Reaction] = []
    /// The person's own of them.
    var ownReaction: String? = nil
    /// The seq of the letter it answers, 0 where it answers none.
    var answered: Int64 = 0
}

/// The whole text the letter's Copy takes, or nil where the letter has
/// none (an image alone), which has no Copy. The copy is the letter's
/// words entire, never one link of them.
func copyableMessage(_ letter: Shown) -> String? {
    letter.text.isEmpty ? nil : letter.text
}

/// What the two thumbs under a letter give.
let thumbUp = "👍"
let thumbDown = "👎"

/// What stands in the row under a letter.
struct LetterRow: Equatable, Sendable {
    /// What Copy takes; nil for a letter that has no Copy.
    var copy: String?
    /// A thumb up and a thumb down.
    var thumbs: Bool = false
    /// The thumb the person gave, drawn chosen: nil where they gave neither,
    /// or no thumb is drawn.
    var chosen: String? = nil
    /// The time, then each emoji that no thumb says.
    var after: String = ""
}

/// The row under `letter`, after footplate-android's `letterRow`: Copy where it
/// has text, the thumbs under another party's letter in a conversation that
/// takes reactions (`reactable`: not the yard's notices, not an old yard's),
/// then the time and the emoji. The person's own chosen thumb is said by the
/// thumb alone, and their own letter shows the other party's emoji alone.
func letterRow(_ letter: Shown, reactable: Bool) -> LetterRow {
    let thumbs = reactable && !letter.mine
    let chosen = letter.ownReaction.flatMap { thumbs && ($0 == thumbUp || $0 == thumbDown) ? $0 : nil }
    var emoji = letter.reactions.map(\.emoji)
    // Once: the other party may have given the same one.
    if let said = chosen ?? (letter.mine ? letter.ownReaction : nil), let at = emoji.firstIndex(of: said) {
        emoji.remove(at: at)
    }
    return LetterRow(
        copy: copyableMessage(letter),
        thumbs: thumbs,
        chosen: chosen,
        after: ([letter.time].filter { !$0.isEmpty } + emoji).joined(separator: " ")
    )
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

/// One picture the viewer shows full size, wherever it was opened from.
struct ViewedPicture: Equatable, Sendable, Identifiable {
    var id: String
    var image: ShownImage
    /// Who sent or attached it and when, said under it; empty where there is
    /// nothing to say.
    var author: String = ""
    var at: String = ""

    /// The id a letter's picture is opened by: the letter and the picture's
    /// place in it, as one file may stand twice.
    static func id(seq: Int64, place: Int) -> String { "\(seq) \(place)" }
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

/// One ask, by its bead and ask number.
struct AskKey: Hashable, Sendable {
    var bead: String
    var ask: Int64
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

/// An ask as a conversation and a bead's card show it, without the card
/// (footplate's `AskPreview`): that it waits on the person, which ask and how
/// long, and the question's first line; or, for an ask the yard will take the
/// default of, which is no wait, what the yard will do; or what became of an
/// ask open no more. A tap opens the card in Decide, and nothing is answered
/// where it stands. A bead's card draws `head` over the question; a
/// conversation's card leads with `lead` over `about`.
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
    /// (`No answer by 15:04: takes 2`): empty where the ask waits on the person
    /// (`OpenAsk.waitsOnPerson`), where the time cannot be read, and for a
    /// decided ask.
    var defaultLine: String = ""
    /// What became of an ask open no more, in the words its card says it
    /// (`answered: Land it today`), on one line; nil for an open one.
    var became: String? = nil
    /// The yard says it was answered, by a person or by default: its card
    /// leads with the answer behind a tick.
    var answered: Bool = false

    var id: String { AskPreview.id(bead: bead, ask: ask) }

    static func id(bead: String, ask: Int64) -> String { "\(bead) \(ask)" }

    /// The words that say an ask waits on the person.
    static let waitingWords = "Waiting on you"

    /// Open, and no default the yard will take: a wait.
    var isWait: Bool { defaultLine.isEmpty && became == nil }

    /// What stands over the question, in the desktop's words:
    /// `Waiting on you · ask 3 · asked 7m`, a part without a word left out.
    /// An ask the yard will take is no wait, so it is not said to be one:
    /// `ask 3 · asked 7m`, with its line under it. A decided ask is no wait
    /// either, and what became of it ends the head.
    var head: String {
        [
            isWait ? AskPreview.waitingWords : "",
            "\(kind) \(ask)",
            waits.isEmpty ? "" : "asked \(waits)",
            became ?? "",
        ]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
    }

    /// The first line of a conversation's card (footplate-ios-712j): the
    /// question, or which ask where it has none; for an ask open no more, what
    /// became of it, an answer without the `answered: ` in front of it. A
    /// default the yard took keeps its whole line, so that it is not read as
    /// the person's own answer.
    var lead: String {
        guard let became else { return question.isEmpty ? "\(kind) \(ask)" : question }
        let own = "answered: "
        return answered && became.hasPrefix(own) ? String(became.dropFirst(own.count)) : became
    }

    /// The second line of a conversation's card: the head for a wait; for an
    /// ask the yard will take, which ask and what the yard will do; for one
    /// open no more, which ask and what it asked.
    var about: String {
        if isWait { return head }
        return ["\(kind) \(ask)", became == nil ? defaultLine : question]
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

/// One pick as the composer's row draws it, a tile from the moment it is
/// picked.
struct ComposerTile: Equatable, Sendable, Identifiable {
    var id: UUID
    var name: String
    /// The picture, once it is prepared.
    var bytes: Data? = nil
    /// Being prepared, or on its way to the yard: the tile shows it.
    var busy: Bool = false
    /// False once a send has begun to upload it: the letter carries it
    /// then, whatever a cross would say.
    var removable: Bool = true
}

/// One pick of the letter's row: its picture once it is prepared, and its
/// task while it is being read from Photos or shrunk.
private struct Pick {
    var id: UUID
    var name: String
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
}

/// One recording of the open conversation, from the tap to its end.
private struct Sitting {
    var token = UUID()
    var phase: Recording = .starting
    /// The draft as it stood at the tap, less what a letter then on its way
    /// has since carried off: the words heard are written after it, and a
    /// cancel puts it back.
    var base: String
    var run: (any DictationRun)? = nil
    /// Reads what the run says.
    var hearing: Task<Void, Never>? = nil
    /// The bound on waiting for the final words after a stop.
    var settling: Task<Void, Never>? = nil
    /// Ends the recording that hears no words for a while.
    var quiet: Task<Void, Never>? = nil
}

/// An ask no letter shown names, at the time it was asked.
struct PutAsk: Equatable, Sendable {
    var ask: AskPreview
    /// The seq of the first letter later than the ask; nil at the foot.
    var before: Int64? = nil
}

/// One row of a conversation: a letter with the asks it names, or an ask that
/// stands by itself.
enum ConversationRow: Equatable, Sendable, Identifiable {
    case letter(Shown)
    case ask(AskPreview)

    enum ID: Hashable, Sendable {
        case letter(Int64)
        case ask(String)
        /// What stands under the last row, the live letter or the line that
        /// says the member is at work, which is no row of the thread's own but
        /// is scrolled to as one.
        case tail
    }

    var id: ID {
        switch self {
        case .letter(let letter): .letter(letter.seq)
        case .ask(let ask): .ask(ask.id)
        }
    }

    /// The person's own letter: the conversation follows it to the foot.
    var mine: Bool {
        if case .letter(let letter) = self { return letter.mine }
        return false
    }
}

struct ConversationState: Equatable, Sendable {
    /// Whom it is with, or `yard` for the yard's notices.
    var title: String = ""
    /// A crew member's state word, in meta beside the name.
    var state: String? = nil
    var waiting: Bool = false
    /// What the member is at work on, said under the last letter once the
    /// first page is read: nil for anyone who is no crew member, and for one
    /// who is neither working nor blocked.
    var work: CrewWork? = nil
    /// Oldest first, the newest at the foot.
    var letters: [Shown] = []
    /// The asks no letter shown names, oldest first.
    var put: [PutAsk] = []
    /// The `id` of the ask last opened from this conversation, whose card is
    /// drawn selected while the ask is open: nil until one is opened.
    var openedAsk: String? = nil
    /// Older letters wait, read on scroll up.
    var more: Bool = false
    /// A page is being read.
    var reading: Bool = false
    /// Nothing is drawn yet because it is on its way: the first page, or the
    /// yard's first read, which the first page waits for.
    var loading: Bool = false
    /// The bead ids that chip in the letters: the open and decided asks'
    /// beads, the beads the stream named, and those the yard confirmed
    /// when mail named them.
    var knownBeads: Set<String> = []
    /// The notices are read, not answered: no field.
    var writable: Bool = true
    /// Its letters take the person's thumbs: not the yard's notices, and not
    /// a yard from before `React`.
    var reactable: Bool = false
    var draft: String = ""
    var sending: Bool = false
    /// The pictures picked for the letter, in the order they were picked,
    /// drawn above the field.
    var attached: [Attached] = []
    /// How many picked pictures are being prepared.
    var attaching: Int = 0
    /// The picked pictures as they are drawn, in the order picked.
    var tiles: [ComposerTile] = []
    /// Why a page or a letter did not go, under the field.
    var error: String? = nil
    /// The picture opened full over the conversation, by its
    /// `ViewedPicture.id`: the swipes go on from it.
    var shownPicture: String? = nil
    /// A chip's bead, drawn as a sheet over the conversation.
    var sheet: BeadRoute? = nil
    /// The microphone, its strip and its lines.
    var dictation: DictationShown = DictationShown()

    /// The letters with the rows between them, as they are drawn.
    var rows: [ConversationRow] {
        var rows: [ConversationRow] = []
        rows.reserveCapacity(letters.count + put.count)
        var next = put.startIndex
        for letter in letters {
            while next < put.endIndex, put[next].before == letter.seq {
                rows.append(.ask(put[next].ask))
                next += 1
            }
            rows.append(.letter(letter))
        }
        rows += put[next...].map { .ask($0.ask) }
        return rows
    }

    /// Every ask drawn, under a letter or by itself.
    var asks: [AskPreview] { letters.flatMap(\.asks) + put.map(\.ask) }

    /// Every picture of the letters shown, in the order they stand on the
    /// screen, oldest first: what a swipe in the viewer goes through.
    var pictures: [ViewedPicture] {
        letters.flatMap { letter in
            placedImages(letter).map { placed in
                // Every letter here that is not the person's own is from whom
                // the conversation is with.
                ViewedPicture(
                    id: ViewedPicture.id(seq: letter.seq, place: placed.id), image: placed.image,
                    author: letter.mine ? "" : title, at: letter.time
                )
            }
        }
    }
}

/// The composer's half of a conversation's state: what typing, a picked
/// picture and dictation write. Apart from the letters and rows
/// (`thread`), so that a keystroke redraws neither (footplate-ios-v8xe).
struct ComposerShown: Equatable, Sendable {
    var draft: String = ""
    /// Moves each time the model writes the draft for the field to take (words
    /// heard, the draft a cancel puts back, what a sent letter leaves), so
    /// that the field, which keeps its own text, follows it.
    var written: Int = 0
    /// The words of the letter that went, where the last write took them off
    /// the front of the draft, else nil. The field takes them off its own text,
    /// which may hold a key the draft has not heard of.
    var went: String? = nil
    var sending: Bool = false
    var attached: [Attached] = []
    var attaching: Int = 0
    /// The picked pictures as they are drawn, in the order picked.
    var tiles: [ComposerTile] = []
    var error: String? = nil
    var dictation: DictationShown = DictationShown()
}

/// Where a conversation's asks stand, each once.
private struct Placement {
    /// By the seq of the letter that names them first.
    var named: [Int64: [ListedAsk]] = [:]
    var put: [(ask: ListedAsk, before: Int64?)] = []
    /// How many asks the letters name, and whether the board lists every one.
    var refs = 0
    var unresolved = false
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

/// `text` without `went`, the words of a letter that has gone, and the white
/// space that then leads; a text rewritten since keeps all of it.
func unsent(_ text: String, went: String) -> String {
    text.hasPrefix(went) ? String(text.dropFirst(went.count).drop(while: \.isWhitespace)) : text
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

/// What a head calls an ask. A secret ask shows its question as the yard sent
/// it and says what it is here: the queue holds no value to leak. A run ask is
/// named before a secret one, as the desktop has it.
private func askKind(run: Run?, secret: Secret?) -> String {
    run != nil ? "run ask" : secret != nil ? "secret ask" : "ask"
}

/// The preview for one open ask of the queue.
func askPreview(of ask: OpenAsk, now: Date, zone: TimeZone) -> AskPreview {
    let line = ask.waitsOnPerson
        ? nil : defaultLine(picks: ask.default, at: ask.defaultAt, among: [], now: now, zone: zone)
    return AskPreview(
        bead: ask.bead,
        ask: ask.ask,
        kind: askKind(run: ask.run, secret: ask.secret),
        question: questionLine(ask.question),
        waits: waits(ask.since, now: now),
        defaultLine: line ?? ""
    )
}

/// The same preview of an ask open no more, from the queue's row: what became
/// of it, in the words its card says it, on one line.
func askPreview(of ask: DecidedAsk, now: Date, zone: TimeZone) -> AskPreview {
    AskPreview(
        bead: ask.bead,
        ask: ask.ask,
        kind: askKind(run: ask.run, secret: ask.secret),
        question: questionLine(ask.question),
        waits: waits(ask.since, now: now),
        became: oneLine(ask.byDefault ? takenLine(ask, now: now, zone: zone) : became(ask, now: now, zone: zone)),
        answered: ask.state == "answered"
    )
}

/// The preview of one ask the board lists, open or decided.
func askPreview(of listed: ListedAsk, now: Date, zone: TimeZone) -> AskPreview {
    switch listed {
    case .open(let ask): askPreview(of: ask, now: now, zone: zone)
    case .decided(let ask): askPreview(of: ask, now: now, zone: zone)
    }
}

/// The same preview from a bead read, whose options also name the default's labels.
func askPreview(of ask: BeadAsk, bead: String, now: Date, zone: TimeZone) -> AskPreview {
    AskPreview(
        bead: bead,
        ask: ask.ask,
        kind: askKind(run: ask.run, secret: ask.secret),
        question: questionLine(ask.question),
        waits: waits(ask.since, now: now),
        defaultLine: defaultLine(ask, now: now, zone: zone) ?? ""
    )
}

/// The open or decided ask `named` names. `ask 3` resolves only when exactly
/// one ask on the board (across open and decided) has that number; `ask 3 on
/// yd-x` resolves that bead's ask alone. Anything unlisted or ambiguous stays
/// plain.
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

/// How long before a spell of work an act may have been done and still be of
/// it: the yard sees a member's status some seconds after the member began.
private let actBeforeSpell: TimeInterval = 30

/// How long after an answer the line of work asks again what its member did
/// last: the yard reads a file for each, as the desktop's footplate asks it.
private let actAgain: Duration = .seconds(10)

/// What the line of work says of what a crew member's session did last: none
/// where the yard told no words, or where it was done more than
/// `actBeforeSpell` before their spell of work began (`Board.workingFrom`), as
/// one of an earlier spell. Both times are the yard's, never the phone's: where
/// either is missing, or cannot be read, the words are said.
func actWords(_ act: SessionAction, spellBegan: String?) -> String? {
    if act.text.isEmpty { return nil }
    if let done = parseInstant(act.at), let began = spellBegan.flatMap(parseInstant),
       began.timeIntervalSince(done) > actBeforeSpell {
        return nil
    }
    return act.text
}

/// Whether `error` ends the asking of a yard until it is read anew: the yard
/// says no, as one from before `SessionAction` does, or the session or the
/// device is let in no more. A `not-found` is a session that ended under a
/// board not read again yet, so it is no answer, like a call that got none.
func endsAskingActs(_ error: any Error) -> Bool {
    switch error as? ApiError {
    case .refused(let code, _)?: code != "not-found"
    case .notSignedIn?, .notLetIn?, .noDevice?: true
    default: false
    }
}

/// What the line of work ends with, and the line it was asked for: the
/// conversation, and the spell its seconds count.
struct CrewAct: Equatable, Sendable {
    var yard: String
    var with: String
    var since: Date
    var words: String
}

/// A yard that said no to `SessionAction`: the follower asked, and the loads it
/// had been read by then. It is not asked again while both stand: a yard read
/// anew, or followed anew, may answer.
private struct ActRefusal {
    weak var followed: (any Followed)?
    var load: Int
}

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
    private var draftWrites = 0
    /// `ComposerShown.went`, as the last write left it.
    private var draftWent: String?
    private(set) var reading: Bool = false
    private(set) var sendError: String? = nil
    /// The letter's row of pictures, in the order they were picked. A pick
    /// has its place from the moment it is picked, so a shrink that ends
    /// before an earlier pick's does not move ahead of it.
    private var picks: [Pick] = []
    /// The picks a send under way is uploading or has uploaded, and those not
    /// yet put at the yard.
    private var carrying: Set<UUID> = []
    private var uploading: Set<UUID> = []
    /// The sends whose letter has not come back yet, oldest first: for each,
    /// the newest event applied when it was begun. The yard answers a send
    /// with no seq of its letter.
    private var awaitedSends: [(id: UUID, after: Int64, text: String, files: [MailFile])] = []
    /// The yards that answered `React` as a method they do not have, whose
    /// letters show no thumbs: held in memory alone, as footplate-android
    /// holds them.
    private var noReact: Set<String> = []
    /// The person's own letters that came back from a send made on the
    /// conversation as it stands, which come up from the composer.
    private(set) var sentLetters: Set<Int64> = []
    private var fetched: [String: Picture] = [:]
    /// What was done to each file tapped Save on, by hash; none at rest.
    private var fileStates: [String: FileState] = [:]
    /// Where a file waiting for the Files dialog is written, under its hash.
    private let saves: URL
    /// The picture opened full, by its `ViewedPicture.id`.
    private(set) var shownPicture: String? = nil
    private var sheetBead: BeadRoute? = nil
    /// The ask last opened from the open conversation (`AskPreview.id`), kept
    /// across a leave and a return and let go for another conversation; not
    /// kept across a restart.
    private var openedAsk: String? = nil
    /// The bead card's Ask, waiting for the open of the conversation
    /// it names.
    private var pendingAsk: (key: ConversationKey, bead: String)? = nil
    /// What the yard last answered the line of work its member did (`followAct`),
    /// with the line it was asked for. Apart from `thread`, so that a new answer
    /// draws the line and no letter (footplate-ios-v8xe).
    private(set) var crewAct: CrewAct? = nil
    /// What the member of the open conversation is writing. Apart from
    /// `thread`, so that a line of the stream draws the live letter and no
    /// other (footplate-ios-fqqy).
    @ObservationIgnored private let writing: WritingFollower
    /// What the person may do about the turn on show: answer the card it waits
    /// for, and stop it.
    @ObservationIgnored private let liveTurn = LiveTurn()
    /// The yards that said no to `SessionAction`, by name.
    private var actRefusals: [String: ActRefusal] = [:]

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
    /// Sends that wait for a recording to end.
    private var recordingWaiters: [CheckedContinuation<Void, Never>] = []

    private let mailroom: Mailroom
    private let pictures: Pictures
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
    /// What each letter's words name, by its seq, with the words it was read
    /// from: reading them parses the letter, and each placement and each
    /// drawing of the thread reads them all (footplate-ios-v8xe).
    @ObservationIgnored private var namedRefs: [Int64: (words: String, refs: [AskRef])] = [:]
    /// Timestamps read for the current conversation. A yard can name as many
    /// unique timestamps as it sends, so the cache leaves with its letters.
    @ObservationIgnored private var instants: [String: Date?] = [:]
    /// Open asks last seen in this conversation, so an ask leaving
    /// the open list triggers a whole queue read for its decided state.
    private var seenOpenAsks: Set<AskKey> = []
    private var lastWholeRead: [String: String] = [:]

    init(
        mailroom: Mailroom,
        pictures: Pictures? = nil,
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
        self.pictures = pictures ?? Pictures.live()
        self.saves = saves
        self.shrink = shrink
        self.now = now
        self.zone = zone
        self.dictation = dictation ?? SpeechDictation()
        self.finalWait = finalWait
        self.quietWait = quietWait
        self.wait = wait
        writing = WritingFollower(wait: wait)
        writing.askedCardChanged = { [weak self] in self?.readAskedCard() }
        boardsObserver = mailroom.observeBoards { [weak self] in
            self?.boardChanged()
        }
    }

    /// The conversation whole: `thread`, with the composer's fields. The
    /// screen reads these apart.
    var state: ConversationState {
        var state = thread
        let composing = composing
        state.draft = composing.draft
        state.sending = composing.sending
        state.attached = composing.attached
        state.attaching = composing.attaching
        state.tiles = composing.tiles
        state.error = composing.error
        state.dictation = composing.dictation
        return state
    }

    /// The composer's half of `state`.
    var composing: ComposerShown {
        guard let with = openedWith, let yard = openedYard else { return ComposerShown() }
        if with == yardRow { return ComposerShown(draft: draftText, error: sendError) }
        return ComposerShown(
            draft: draftText,
            written: draftWrites,
            went: draftWent,
            sending: sending.contains(ConversationKey(yard: yard, with: with)),
            attached: picks.compactMap(\.picture),
            attaching: picks.filter { $0.picture == nil }.count,
            tiles: picks.map { pick in
                ComposerTile(
                    id: pick.id, name: pick.name, bytes: pick.picture?.bytes,
                    busy: pick.picture == nil || uploading.contains(pick.id),
                    removable: !carrying.contains(pick.id)
                )
            },
            error: sendError,
            dictation: dictationShown
        )
    }

    /// The chip's bead shown as a sheet over the conversation. The screen's
    /// sheet asks for this, not for `thread`, which draws every letter and row.
    var sheetShown: BeadRoute? {
        openedWith == nil || openedYard == nil ? nil : sheetBead
    }

    /// The letters, the asks and what stands over them: `state` with the
    /// composer's fields at rest, which is what the screen draws the
    /// conversation from. It reads nothing that typing, picking a picture or
    /// dictating writes, so those redraw none of it (footplate-ios-v8xe).
    var thread: ConversationState {
        guard let with = openedWith, let yard = openedYard else { return ConversationState() }
        let board = mailroom.boards[yard]
        let now = now()
        let zone = zone()
        if with == yardRow {
            return ConversationState(
                title: yardRow,
                letters: (board?.notices ?? []).sorted { $0.seq < $1.seq }.map {
                    Shown(seq: $0.seq, mine: false, text: $0.text, time: stamp(instant($0.at), now: now, zone: zone))
                },
                loading: board == nil && starting(yard),
                knownBeads: knownBeads(board: board, yard: yard, looked: looked),
                writable: false,
                sheet: sheetShown
            )
        }
        let stateWord = board?.stateOf(with)
        let merged = mergedLetters(board)
        let placed = board.map { placement(merged, board: $0, with: with) } ?? Placement()
        var put = placed.put.map { PutAsk(ask: askPreview(of: $0.ask, now: now, zone: zone), before: $0.before) }
        var letters = merged.map { letter in
            let images = letter.files.filter(isImage)
            let others = letter.files.filter { !isImage($0) }
            return Shown(
                seq: letter.seq,
                mine: board.map { letter.from == $0.me } ?? false,
                text: letter.text,
                time: stamp(instant(letter.at), now: now, zone: zone),
                files: others.map { ShownFile($0, state: fileStates[$0.hash]) },
                images: images.map { file in
                    switch fetched[file.hash] {
                    case .got(let bytes): return ShownImage(hash: file.hash, name: file.name, bytes: bytes)
                    case .missed: return ShownImage(hash: file.hash, name: file.name, missed: true)
                    case nil: return ShownImage(hash: file.hash, name: file.name)
                    }
                },
                asks: (placed.named[letter.seq] ?? []).map { askPreview(of: $0, now: now, zone: zone) },
                reactions: letter.reactions,
                ownReaction: board.flatMap { board in letter.reactions.first { $0.from == board.me }?.emoji },
                answered: letter.answered
            )
        }
        // A card that is answered under the live letter has no row of its own.
        // Only here: `readWholeQueueIfNeeded` reads `placement` too, and would
        // take an ask missing there for a decided one.
        if let card = question(under: letters)?.card {
            let id = AskPreview.id(bead: card.bead, ask: card.ask)
            for at in letters.indices { letters[at].asks.removeAll { $0.id == id } }
            put.removeAll { $0.ask.id == id }
        }
        return ConversationState(
            title: with,
            state: stateWord,
            waiting: stateWord == waitingOnYou,
            // Under the letters only once they are read, else it would stand
            // at the top of an empty thread and be pushed down.
            work: pageRead ? mailroom.work[yard]?[with] : nil,
            letters: letters,
            put: put,
            openedAsk: openedAsk,
            more: pageMore,
            reading: reading,
            // The yard is asked last, so that a thread that is drawn does not
            // follow its state too.
            loading: !pageRead && letters.isEmpty && put.isEmpty && (reading || starting(yard)),
            knownBeads: knownBeads(board: board, yard: yard, looked: looked),
            reactable: !noReact.contains(yard),
            shownPicture: shownPicture,
            sheet: sheetShown
        )
    }

    /// Nothing has answered for `yard` yet, neither with its state nor with a
    /// word for why not: its first read is on its way.
    private func starting(_ yard: String) -> Bool {
        mailroom.followed(yard)?.state.status == .starting
    }

    /// The microphone's gate, its recording and its lines as the composer
    /// draws them. A refusal's line is the gate's and stands while the
    /// consent is refused; the first tap's stands from the tap. The unheard
    /// line is told once per open and stands while the gate is unheard,
    /// after a recording's own line.
    private var dictationShown: DictationShown {
        var shown = DictationShown(recording: sitting?.phase)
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
    /// as it is shown. A screen gives `standing`, the conversation Chat
    /// stands on, and one for another is refused before anything moves:
    /// when the tab comes back to a new conversation, the old one's screen
    /// can appear once more after its successor, and then go. Opened, it
    /// would take the model back, and its leave would leave the successor
    /// with nothing read.
    func open(yard: String, with: String, standing: ConversationRoute? = nil) {
        if let standing, standing != ConversationRoute(yard: yard, with: with) { return }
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
        liveTurn.newVisit()
        concludeRecording()
        readTask?.cancel()
        readTask = nil
        activeRead = nil
        reading = false
        dropPreparing()
        // The thread is drawn anew, so nothing on it comes up again.
        awaitedSends = []
        sentLetters = []
        // A new open is told the unheard line again, once.
        unheardTold = false
        unheardLine = nil
        if !same {
            pageLetters = []
            pageMore = false
            pageRead = false
            namedRefs.removeAll(keepingCapacity: false)
            instants.removeAll(keepingCapacity: false)
            draftText = ""
            draftWent = nil
            sendError = nil
            picks = []
            seenOpenAsks = []
            openedAsk = nil
            writing.forget()
        }
        // What was missed is asked for again; what is here stays.
        fetched = fetched.filter { _, picture in
            if case .got = picture { return true }
            return false
        }
        shownPicture = nil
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
        readWholeQueueIfNeeded()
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
        liveTurn.newVisit()
        // The microphone is shut with the screen; the words heard stand in
        // the draft the conversation keeps.
        concludeRecording()
        readTask?.cancel()
        readTask = nil
        activeRead = nil
        reading = false
        dropPreparing()
        awaitedSends = []
        sentLetters = []
        shownPicture = nil
        sheetBead = nil
        for task in fetching.values { task.cancel() }
        writing.forget()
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

    /// The clipboard's pictures join the row in its order, named by their
    /// place in it, each as a Photos pick does: the ten, a picture that
    /// cannot be read and a visit that has ended are that road's own.
    func paste(_ pictures: [@MainActor () async -> Data?], yard: String, with: String, visit: Int) {
        for (number, load) in pictures.enumerated() {
            attach(load: load, name: "pasted picture \(number + 1)", yard: yard, with: with, visit: visit)
        }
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
        picks.append(Pick(id: id, name: named, task: task))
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

    /// The picture `id` (`ViewedPicture.id`) is opened full over the
    /// conversation, until `closePicture`. One no letter shown carries opens
    /// nothing.
    func openPicture(_ id: String) {
        guard thread.pictures.contains(where: { $0.id == id }) else { return }
        shownPicture = id
    }

    /// The full picture shuts.
    func closePicture() {
        shownPicture = nil
    }

    /// A chip tapped: its bead opens as a sheet over the
    /// conversation, leaving the tab alone, until `closeBeadSheet`.
    func openBead(_ id: String) {
        guard let yard = openedYard else { return }
        sheetBead = BeadRoute(yard: yard, bead: id)
    }

    /// The chip's sheet shuts: swiped down, or opened on the line.
    func closeBeadSheet() {
        sheetBead = nil
    }

    /// An ask was opened in Decide from the open conversation: once the person
    /// is back, its card is the one drawn selected.
    func askOpened(bead: String, ask: Int64) {
        openedAsk = AskPreview.id(bead: bead, ask: ask)
    }

    /// Follows what `with` writes, while the task of the screen that shows
    /// their conversation stands. Any member of the crew is asked for, on any
    /// person's phone: the yard decides who may read.
    func followWriting(yard: String, with: String) async {
        guard active, openedYard == yard, openedWith == with else { return }
        await writing.follow(ConversationRoute(yard: yard, with: with)) { [mailroom] in mailroom.followed(yard) }
    }

    /// What of the member's writing stands under `letters`, the thread's as it
    /// is drawn. It is given them, and reads no `thread`: each line of the
    /// stream asks this again.
    func growing(under letters: [Shown]) -> Growing {
        guard let written = writing.written, let yard = openedYard, let with = openedWith,
              written.route == ConversationRoute(yard: yard, with: with) else { return Growing() }
        let board = mailroom.boards[yard]
        var growing = Footplate.growing(
            written, under: letters, board: board, away: mailroom.followed(yard)?.state.status != .up,
            decided: written.ask != 0 && liveTurn.knows(yard: yard, ask: written.ask)
        )
        guard let letter = growing.letter else { return growing }
        growing.letter?.spell = writing.spell
        growing.letter?.question = question(under: letters)
        // Stop is the operator's, and none stands where nothing is said of the
        // turn, as while the yard is away.
        if letter.doing != nil, board?.isOperators == true, !liveTurn.noStop.contains(yard) {
            growing.letter?.stop = liveTurn.stopShown(written.route, spell: writing.spell)
        }
        return growing
    }

    /// The question that stands under the live letter among `letters`: the card
    /// the member waits for, where the queue has it open from them and its bead
    /// says that two buttons answer it. It reads no `written`, as `thread`
    /// takes the card's row out by it.
    private func question(under letters: [Shown]) -> LiveQuestion? {
        guard let asked = writing.askedCard, asked.route.yard == openedYard, asked.route.with == openedWith,
              liveStands(answers: asked.answers, over: false, under: letters),
              let open = openCard(asked) else { return nil }
        return liveTurn.question(DecisionRoute(yard: asked.route.yard, bead: open.bead, ask: open.ask), open: open)
    }

    /// The open card of `asked` in its yard's queue, from that member: the
    /// stream names a number and no asker.
    private func openCard(_ asked: AskedCard) -> OpenAsk? {
        mailroom.boards[asked.route.yard]?.open.first { $0.ask == asked.ask && $0.asker == asked.route.with }
    }

    /// Reads the bead of the card the member waits for, once the queue has it
    /// from them: its buttons are drawn from it.
    private func readAskedCard() {
        guard active, let asked = writing.askedCard, asked.route.yard == openedYard, asked.route.with == openedWith,
              let open = openCard(asked), let followed = mailroom.followed(asked.route.yard) else { return }
        liveTurn.read(DecisionRoute(yard: asked.route.yard, bead: open.bead, ask: open.ask), from: followed)
    }

    /// The person's tap on an option of the question under the live letter.
    func answerLive(_ card: DecisionRoute, option: Int64, in route: ConversationRoute) async {
        guard active, route.yard == card.yard, openedYard == route.yard, openedWith == route.with,
              let asked = writing.askedCard, asked.route == route, asked.ask == card.ask,
              let open = openCard(asked), open.bead == card.bead,
              let question = liveTurn.question(card, open: open), !question.sending,
              option > 0, option <= Int64(question.options.count),
              let followed = mailroom.followed(card.yard) else { return }
        let mailroom = self.mailroom
        await liveTurn.pick(card, option: option, on: followed) {
            // Decided, so the whole queue is read now, as after Decide's pick.
            await mailroom.fetchWhole(card.yard)
        }
    }

    /// The person's tap on Stop under the live letter.
    func stopTurn(in route: ConversationRoute, spell: Int) async {
        guard active, openedYard == route.yard, openedWith == route.with,
              writing.written?.route == route, writing.spell == spell,
              writing.written?.state != .ready,
              mailroom.boards[route.yard]?.isOperators == true,
              !liveTurn.noStop.contains(route.yard), let followed = mailroom.followed(route.yard),
              followed.state.status == .up else { return }
        await liveTurn.stop(route, spell: spell, on: followed)
    }

    /// The words the line of work of `with` in `yard`, counting from `since`,
    /// ends with: none where what is held was asked for another line, or where
    /// this device may no longer ask for `with`'s Screen, which the words are.
    func act(yard: String, with: String, since: Date) -> String? {
        guard let held = crewAct, held.yard == yard, held.with == with, held.since == since,
              mailroom.boards[yard]?.opensScreen(of: with) == true else { return nil }
        return held.words
    }

    /// Asks the yard what the member of that line did last: at once, and then
    /// `actAgain` after each answer, so never two calls at a time, until its
    /// task is cancelled, as the line goes. No event says when it changes, so
    /// it is asked. A call goes only while the line stands on this screen, for
    /// a member of this yard's crew on the operator's device, and not of a yard
    /// that said no until it is read anew. None goes while nobody can see the
    /// line: under the picture viewer or a bead's sheet, which the conversation
    /// stays behind, or where `covered` knows of something over it.
    func followAct(yard: String, with: String, since: Date, covered: @MainActor () -> Bool = { false }) async {
        crewAct = nil
        while !Task.isCancelled {
            if shownPicture == nil, sheetBead == nil, !covered() {
                await askAct(yard: yard, with: with, since: since)
            }
            do { try await wait(actAgain) } catch { return }
        }
    }

    /// Whether that line of work still stands and may be asked: looked at before
    /// each call, and again once it is answered.
    private func asksAct(yard: String, with: String, since: Date) -> Bool {
        active && openedYard == yard && openedWith == with
            && mailroom.work[yard]?[with] == .working(since: since)
            && mailroom.boards[yard]?.opensScreen(of: with) == true
    }

    private func askAct(yard: String, with: String, since: Date) async {
        guard asksAct(yard: yard, with: with, since: since), let followed = mailroom.followed(yard) else { return }
        let load = mailroom.loadGeneration(of: yard)
        if let refusal = actRefusals[yard], refusal.followed === followed, refusal.load == load { return }
        var answered: SessionAction? = nil
        do {
            answered = try await followed.sessionAction(session: with)
        } catch {
            if endsAskingActs(error) { actRefusals[yard] = ActRefusal(followed: followed, load: load) }
        }
        // An answer that comes once the line went or changed says nothing.
        guard !Task.isCancelled, asksAct(yard: yard, with: with, since: since) else { return }
        let words = answered.flatMap { actWords($0, spellBegan: mailroom.boards[yard]?.workingFrom[with]) }
        crewAct = words.map { CrewAct(yard: yard, with: with, since: since, words: $0) }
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

    /// The app went to the background, the phone's call or another app took
    /// the microphone, or a film is about to play (`Films`): the recording
    /// ends where it stands, the words heard staying in the field.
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

    /// The draft is written by the model, and the field takes it; `went` is
    /// what a sent letter took off its front.
    private func write(_ text: String, went: String? = nil) {
        guard text != draftText else { return }
        draftText = text
        draftWrites &+= 1
        draftWent = went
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
    /// conversation's draft and row still stand. What was typed or dictated
    /// while it went stays, without the words that went; a draft rewritten
    /// meanwhile stays whole. A refusal is said whatever was typed or
    /// dictated meanwhile, else nothing says the letter did not go; a screen
    /// left, or another conversation open, says nothing of it. A recording
    /// that stands ends first, as Android's send does: it stops, its words
    /// are inserted, and the letter goes with them.
    func send() async {
        guard active, let yard = openedYard, let with = openedWith, with != yardRow else { return }
        let key = ConversationKey(yard: yard, with: with)
        guard !sending.contains(key) else { return }
        if sitting != nil {
            let visit = generation
            await finishRecording()
            guard active, visit == generation, openedYard == yard, openedWith == with, !sending.contains(key) else { return }
        }
        let typed = draftText
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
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
            let sent = Set(attached.map(\.id))
            carrying.formUnion(sent)
            uploading.formUnion(sent)
            // Whatever ends the send: the tiles come back to rest.
            defer {
                carrying.subtract(sent)
                uploading.subtract(sent)
            }
            for picture in attached {
                let blob = try await followed.putBlob(picture.bytes)
                files.append(MailFile(hash: blob.hash, name: picture.name))
                uploading.remove(picture.id)
            }
            let awaited = UUID()
            if visit == generation {
                awaitedSends.append((awaited, mailroom.boards[yard]?.applied ?? 0, text, files))
            }
            do {
                try await followed.mail(to: with, text: text, files: files)
            } catch {
                awaitedSends.removeAll { $0.id == awaited }
                throw error
            }
            if openedYard == yard, openedWith == with { writing.sent() }
            for (picture, file) in zip(attached, files) {
                await pictures.keep(hash: file.hash, bytes: picture.bytes)
            }
            // The letter went: what it carried is cleared wherever the same
            // conversation's kept state still stands, the screen left or not.
            // A conversation opened meanwhile already cleared through open(),
            // so its new draft and row are untouched.
            guard openedYard == yard, openedWith == with else { return }
            // What was sent leaves the front of a text, and what came after
            // it stays; a text rewritten meanwhile stays whole. The white
            // space at the end of what was sent is not held against it: the
            // keyboard takes the space behind a word away where punctuation
            // follows. The field loses the words, and so does the draft a
            // recording begun meanwhile holds from its tap, else the
            // recording's next words, or its cross, write them back.
            let went = String(typed.reversed().drop(while: \.isWhitespace).reversed())
            write(unsent(draftText, went: went), went: went)
            if let base = sitting?.base { sitting?.base = unsent(base, went: went) }
            picks.removeAll { sent.contains($0.id) }
        } catch let error as ApiError {
            guard active, visit == generation, openedYard == yard, openedWith == with else { return }
            sendError = "\(what): \(words(error))"
        } catch {
            guard active, visit == generation, openedYard == yard, openedWith == with else { return }
            sendError = "\(what): \(words(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// A thumb's tap: puts `emoji` on the letter `seq`, or takes it back where
    /// it is the person's own already. Nothing is drawn before the yard's
    /// `reaction` event comes. A yard from before `React` loses its thumbs and
    /// says nothing; any other refusal is said under the field of the
    /// conversation the tap was made in, never of one opened since
    /// (footplate-android-78jj).
    func react(seq: Int64, emoji: String) async {
        guard active, let yard = openedYard, let with = openedWith, with != yardRow,
              !noReact.contains(yard), let followed = mailroom.followed(yard) else { return }
        let board = mailroom.boards[yard]
        let own = mergedLetters(board).first { $0.seq == seq }?.reactions.first { $0.from == board?.me }?.emoji
        sendError = nil
        do {
            try await followed.react(seq: seq, emoji: own == emoji ? "" : emoji)
        } catch let error as ApiError where error.isNoSuchMethod("React") {
            noReact.insert(yard)
        } catch {
            guard openedYard == yard, openedWith == with else { return }
            sendError = "The reaction did not go: \(words(error as? ApiError ?? .down(why: "an unexpected error")))"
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

    /// The file `hash` of the open conversation's letters that is no image:
    /// what a Save names. A file is named by its hash alone, so a letter that
    /// carries one file under two names saves it under the first.
    private func shownFile(_ hash: String) -> BlobRef? {
        guard let yard = openedYard, let with = openedWith, with != yardRow else { return nil }
        for letter in mergedLetters(mailroom.boards[yard]) {
            if let file = letter.files.first(where: { $0.hash == hash && !isImage($0) }) { return file }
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
        do {
            let url = try await stageFile(file, from: followed, under: saves)
            fileStates[hash] = nil
            return url
        } catch {
            // A screen that left meanwhile wants neither the file nor words.
            fileStates[hash] = (error as? FileTrouble).map { .failed("not saved: \($0.why)") }
            return nil
        }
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
        readAskedCard()
        markSent()
        showVisible()
        fetchShown()
        lookupShown()
        readWholeQueueIfNeeded()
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

    /// Marks the letters that came back from a send begun on this screen:
    /// each of the person's own, newer than its send and with its words and
    /// files, answers that send. The yard's `Mail` answer has no letter seq,
    /// so matching the payload keeps another device's different letter still.
    private func markSent() {
        guard !awaitedSends.isEmpty, pageRead, let yard = openedYard, let board = mailroom.boards[yard] else { return }
        for letter in mergedLetters(board) where letter.from == board.me && !sentLetters.contains(letter.seq) {
            let files = letter.files.map { MailFile(hash: $0.hash, name: $0.name) }
            guard let matching = awaitedSends.firstIndex(where: {
                letter.seq > $0.after && letter.text == $0.text && files == $0.files
            }) else { continue }
            awaitedSends.remove(at: matching)
            sentLetters.insert(letter.seq)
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
        for letter in newer { bySeq[letter.seq] = letter }
        // The events' reactions over every letter, the pages' too: the board
        // holds no letter of the person's own from before it was read, only
        // the changes to it.
        return bySeq.values.sorted { $0.seq < $1.seq }.map { letter in
            var copy = letter
            copy.reactions = board.reactionsFor(letter)
            return copy
        }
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
            markSent()
            showVisible()
            fetchShown()
            lookupShown()
            readWholeQueueIfNeeded()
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

    private func refs(of letter: Letter) -> [AskRef] {
        if let known = namedRefs[letter.seq], known.words == letter.text { return known.refs }
        let refs = askRefs(letter.text)
        namedRefs[letter.seq] = (letter.text, refs)
        return refs
    }

    private func instant(_ text: String) -> Date? {
        if let known = instants[text] { return known }
        let read = parseInstant(text)
        instants[text] = .some(read)
        return read
    }

    /// Where each ask of the conversation stands: under the first of
    /// `letters` that names it, else, in its asker's conversation, at its
    /// `since` between them. Nothing is put before the first page is read,
    /// which may name it; and while older pages wait, an ask asked before the
    /// oldest letter here waits for its page. A time that cannot be read
    /// stands at the foot.
    private func placement(_ letters: [Letter], board: Board, with: String) -> Placement {
        var placed = Placement()
        var seen: Set<AskKey> = []
        for letter in letters {
            for ref in refs(of: letter) {
                placed.refs += 1
                guard let ask = namedAsk(ref, in: board) else {
                    placed.unresolved = true
                    continue
                }
                if seen.insert(AskKey(bead: ask.bead, ask: ask.ask)).inserted {
                    placed.named[letter.seq, default: []].append(ask)
                }
            }
        }
        guard pageRead else { return placed }
        let oldest = pageMore ? letters.first.flatMap { instant($0.at) } : nil
        let listed = board.open.filter { $0.asker == with }.map { ($0.since, ListedAsk.open($0)) }
            + board.decided.filter { $0.asker == with }.map { ($0.since, ListedAsk.decided($0)) }
        let put = listed
            .filter { seen.insert(AskKey(bead: $0.1.bead, ask: $0.1.ask)).inserted }
            .map { (at: instant($0.0) ?? .distantFuture, ask: $0.1) }
            .filter { item in oldest.map { item.at >= $0 } ?? true }
            .sorted { ($0.at, $0.ask.ask) < ($1.at, $1.ask.ask) }
        guard !put.isEmpty else { return placed }
        var index = letters.startIndex
        for item in put {
            while index < letters.endIndex, (instant(letters[index].at) ?? .distantPast) <= item.at { index += 1 }
            placed.put.append((item.ask, index < letters.endIndex ? letters[index].seq : nil))
        }
        return placed
    }

    /// Reads the whole queue, the decided with it, where a row here needs it:
    /// an open ask shown here left the open list, or a letter names an ask the
    /// board does not list, which may be one already decided. Once for each
    /// board and set of names, so that an ask the yard never lists is not asked
    /// about again and again. No bead is read: the queue's rows draw the asks.
    private func readWholeQueueIfNeeded() {
        guard active, let yard = openedYard, let with = openedWith, with != yardRow,
              mailroom.followed(yard) != nil, let board = mailroom.boards[yard]
        else { return }
        let placed = placement(mergedLetters(board), board: board, with: with)
        let shown = placed.named.values.flatMap { $0 } + placed.put.map(\.ask)
        let open = Set(shown.compactMap { item -> AskKey? in
            if case .open(let ask) = item { return AskKey(bead: ask.bead, ask: ask.ask) }
            return nil
        })
        let departed = !seenOpenAsks.subtracting(open).isEmpty
        seenOpenAsks = open
        guard departed || placed.unresolved else { return }
        let wholeKey = "\(yard)|\(board.head)|\(board.applied)|\(board.open.count)|\(placed.refs)"
        if lastWholeRead[yard] != wholeKey {
            lastWholeRead[yard] = wholeKey
            let mailroom = self.mailroom
            Task { @MainActor in await mailroom.fetchWhole(yard) }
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
