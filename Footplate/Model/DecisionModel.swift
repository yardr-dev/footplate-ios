import Foundation

/// The session's telling of a refusal, under a name the model's own
/// `words` field does not shadow.
private func refusalWords(_ error: ApiError) -> String { words(error) }

// One decision (design 3.5, after Android's model/DecisionModel.kt),
// read with `Bead`: the weighty lines first, the ask line (the bead, the
// ask, who asks and how long ago), the question, its context (always, as
// desktop draws it), its own bead and the beads it is about, a button each
// away (About and Activity: two sheets over the card, `DecisionSheet`),
// the options with what each costs and the recommended one, which says why
// under its own row, the words, and Pick, Later and Decline, with Ask
// about this under them: the coordinator's conversation, its draft
// started with the bead's id, as the bead card's Ask does. A pick that
// passes the gate (3.4) goes with `weighed` only after the unlock was
// passed, or the ask's number typed back where the phone has no screen
// lock; a cancelled unlock sends nothing and keeps the choice. A card
// the edge cannot approve shows the command that answers it instead of
// Pick. A run ask is approved with Approve, always behind the gate, with
// `weighed`; an approval the yard refuses shows the yard's sentence with
// the per-type command instead, and is not made again.
// A secret card the phone offers shows one field per asked name that
// does not echo and Give instead: the login's code anywhere, any other
// secret where the yard is reached sealed, always behind the gate, with
// `weighed`; a giving the yard refuses is shown as an approval it
// refused, and every other secret card shows that command. Decline asks
// why in a field and sends at the next
// press; on a secret card it sends at the first, with no words and no
// field, since the yard takes none there. What was sent leaves the card;
// the list moves it to Decided when the yard's `noted` event comes.
// A run card is its command as typed, its help line and a row for each
// file the ask carries (`run.files`), in the yard's order; a row opens
// that file's whole text over the card, read from the ask the yard
// already sent. The sentences an older yard still sends (`does`, `back`)
// and a depot pack's plan are read by no card. Approving it is the run
// card's, and a strong one is refused from a device by the yard, not here.
// A card may carry follow-on commands (`follows`: run asks the yard filed to
// follow it, which run with it): each is drawn whole and numbered, in the
// order they run, with what it does and what it weighs, below a run card's
// command or under the option of a question whose pick runs it. An approval
// or a pick says how many were drawn (`shown`), which the yard holds it to:
// it refuses a card whose commands were not all shown, in its own words,
// drawn as any other refusal. The count is read where the person presses,
// from what the card draws, and kept through the unlock, never read again
// after it. An approval whose answer says what the follow-ons did keeps the
// card, which says so in its done line, `Ran it, then 2 more; 1 wait: <why>`;
// the ones that wait are cards of their own. Any other approval, and every
// pick, leaves.
// A code card (an open ask with `shows_code`) shows the value `LoginCode`
// reads, asked once for each visit of the card (from `open` where the ask is
// read already, else after the read that finds it open) and never by the reads
// that follow the queue. It is held on the card (`AnswerCard`) alone, dropped
// when the card is left and by a read that finds the ask open no more, and
// printed by nothing (`LoginCode`). Where the yard refuses, its sentence stands
// in the value's place, and where no answer came, `codeUnanswered`. `Done` is
// the ask's own option, picked as any option is.
// A card of an ask open no more offers no answer, but for one the yard took by
// default, which keeps its Change. Where a person answered it, its options are
// marked with what stands (`DecisionState.standing`), and under its done-line
// stand the words that went with it (`decidedWords`), from the ask as read.
// Who picked and when is not said: the yard sends neither for a person's
// answer.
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
    /// Marked `default`, quietly, beside `recommended`: the option the yard
    /// takes if nobody answers by its time, or took.
    var defaulted: Bool = false
    /// Why it is recommended, in the asker's words, under its consequence:
    /// on the recommended option alone, and empty where the asker gave none.
    var why: String = ""
    /// The yard takes a pick of it only with words.
    var noteRequired: Bool = false
    /// One file attached to this option, nil where it has none (including
    /// `You decide`).
    var file: AskFile? = nil
}

/// How much of an ask's plain-text file a card shows inline before offering
/// "open the whole".
let askTextMax = 64 * 1024

/// How one file of an ask is drawn on the card: a picture, a film in a box
/// that plays it, plain UTF-8 text, or a file row that opens/saves it (and
/// opens nothing for a bad hash).
enum AskFileKind: Equatable, Sendable {
    case picture
    case film
    case text
    case link
}

/// How a card lays its options out, by what their files are: tiles where every
/// option but `You decide` has a picture, texts one under the other where any
/// option has a text, and rows otherwise.
enum AskOptionsLayout: Equatable, Sendable {
    case rows
    case tiles
    case texts
}

/// One file of an ask as the card draws it: a context file, over the question
/// or under the context, or an option's own file inside its row.
struct AskFile: Equatable, Sendable {
    var ref: BlobRef
    var kind: AskFileKind
    var text: String = ""
    var cut: Bool = false
    var picture: ShownImage? = nil
    var shown: ShownFile? = nil
    /// Whether the hash is a lowercase SHA-256 digest the yard's blob route
    /// accepts; any other hash is never fetched and opens nothing.
    var openable: Bool
}

/// The decoded plain text of a `text/plain; charset=utf-8` ask file: at most
/// `askTextMax` bytes as plain letters (keeping newlines and tabs, dropping
/// control characters and direction marks), whether it was cut, and whether
/// the whole file was valid UTF-8.
struct AskTextResult: Equatable, Sendable {
    var words: String = ""
    var cut: Bool = false
    var valid: Bool = true
}

/// The kind an ask file ref takes before its bytes are read: a picture for
/// PNG/JPEG, a film for an MP4, a text for `text/plain; charset=utf-8`, and a
/// link for anything else or for any hash that is not 64 lowercase hex
/// characters.
func askFileKind(_ ref: BlobRef) -> AskFileKind {
    guard isLowerSHA256Hash(ref.hash) else { return .link }
    if isImage(ref) { return .picture }
    if isFilm(ref.kind) { return .film }
    if ref.kind == "text/plain; charset=utf-8" { return .text }
    return .link
}

/// Decodes an ask's text blob: valid UTF-8 whole, truncated to at most
/// `askTextMax` bytes on a UTF-8 scalar boundary, with control characters and
/// direction marks removed while keeping newlines and tabs. Invalid UTF-8
/// answers `valid: false`, so the card draws it as a file row instead.
func readAskText(_ bytes: Data) -> AskTextResult {
    guard let whole = String(data: bytes, encoding: .utf8) else {
        return AskTextResult(words: "", cut: false, valid: false)
    }
    let cut = bytes.count > askTextMax
    let slice: String
    if cut {
        // `bytes` is valid UTF-8, so backing off while `bytes[end]` is a
        // continuation byte (10xxxxxx) lands cleanly on a scalar boundary at
        // or before `askTextMax`.
        var end = askTextMax
        while end > 0 && (bytes[bytes.startIndex + end] & 0xC0) == 0x80 {
            end -= 1
        }
        slice = String(data: bytes.prefix(end), encoding: .utf8) ?? ""
    } else {
        slice = whole
    }
    var plain = ""
    plain.unicodeScalars.reserveCapacity(slice.unicodeScalars.count)
    for scalar in slice.unicodeScalars {
        if scalar.value == 0x000A || (!isMarkedScalar(scalar) && !scalar.properties.isBidiControl) {
            plain.unicodeScalars.append(scalar)
        }
    }
    return AskTextResult(words: plain, cut: cut, valid: true)
}

/// How the card lays `options` out: tiles where every option but a trailing
/// `You decide` has a picture, texts where any has a text, and rows otherwise.
func askOptionsLayout(_ options: [Choice]) -> AskOptionsLayout {
    var writers = 0
    var images = 0
    var texts = 0
    for (index, option) in options.enumerated() {
        if index == options.count - 1 && option.label == youDecide {
            continue
        }
        writers += 1
        switch option.file?.kind {
        case .picture: images += 1
        case .text: texts += 1
        case .film, .link, nil: break
        }
    }
    if writers > 0 && images == writers { return .tiles }
    if texts > 0 { return .texts }
    return .rows
}

/// A card whose ask the yard took by default: what it says in place of the
/// answer, and whether a pick can still change it.
struct TakenDefault: Equatable, Sendable {
    /// `Taken by default at 16:23: 2 · Amber`.
    var line: String
    /// The bead is open, so a pick stands as the person's change and the card
    /// offers Change. On a closed bead a pick is refused and the default
    /// stands (`defaultStands`).
    var changeable: Bool
    /// Change was tapped: the options are open with the standing pick chosen.
    var changing: Bool
}

/// What a code card draws where its value stands.
enum ShownCode: Equatable, Sendable {
    /// The yard is asked.
    case asking
    /// The value it holds, to read, copy or share.
    case value(LoginCode)
    /// The line in the value's place: the yard's refusal, or
    /// `codeUnanswered` where it did not answer.
    case line(String)
}

/// What a code card says in the value's place where the call for it got no
/// answer the card can read. It is asked again when the card is opened again,
/// and not before.
let codeUnanswered = "The yard did not answer. Open this card again to ask again."

extension BeadAsk {
    /// The ask is open. A yard says `open`; one that says no state is read as
    /// the card always took it.
    var isOpen: Bool { state == "open" || state.isEmpty }

    /// The answer that stands is the yard's, taken by default and no person's.
    var takenByDefault: Bool { byDefault && state == "answered" }
}

/// One bead the card's sheets draw, with what is read of it: the
/// description and the notes. The card's own bead is the first, from the read
/// that drew the card, so it has no loading or error of its own: a read that
/// fails fails the card. Each bead the ask is about has one after it, read
/// once with the whole-bead call when its page in the About sheet opens
/// (`readAbout`).
struct AboutDetail: Equatable, Sendable {
    var id: String
    var title: String
    var stage: String
    /// The bead's description. An about-bead's is read once and kept
    /// while the card is open; the card's own is replaced by every read
    /// of the card.
    var body: String? = nil
    /// The bead's notes, newest first (`activityNotes`), read with the
    /// description.
    var notes: [CardNote] = []
    var loading: Bool = false
    /// Why the description was not read; the card stays usable.
    var error: String? = nil

    /// The bead has a description to draw: one of words, as About draws it.
    var hasBody: Bool {
        !(body ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Over the bead's page in About, as the desktop's section head says it:
    /// `About yd-links · Move the links`, the title left out where it has none.
    var head: String {
        title.isEmpty ? "About \(id)" : "About \(id) · \(title)"
    }

    /// The bead as a row of `about`: `yd-train · Release train · new`, a part
    /// the yard gave no word for left out.
    var line: String {
        [id, title, stage].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The sheet open over a card. About opens at a bead: the card's own, whose
/// page is the root of the sheet, or one the ask is about, whose page is
/// pushed on it at once, as a chip naming it in the context opens it. Activity
/// is the card's own bead's notes.
enum DecisionSheet: Equatable, Sendable, Identifiable {
    case about(String)
    case activity

    /// One sheet at a time, whichever bead About is at.
    var id: String {
        switch self {
        case .about: "about"
        case .activity: "activity"
        }
    }
}

/// One part of an opened text: a diff or a text, headed by its title and
/// the SHA-256 under it where it has them. A run file's is its text
/// alone.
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

/// Whether the scalar shows as a `U+XXXX` mark in a run file's name and
/// text: Go's Bidi_Control, every Cc but the tab, the line and paragraph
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

/// A file a run card carries, opened whole over the card: its name and
/// its text, both the yard's bytes. The text is one part with no title.
struct PackText: Equatable, Identifiable, Sendable {
    var name: String
    var parts: [PackPart]

    /// Two files of an ask may bear one name, but the card opens one at a
    /// time.
    var id: String { name }

    init(_ file: RunFile) {
        name = file.name
        parts = [PackPart(title: "", body: file.text)]
    }
}

/// One of a card's follow-on commands as the screen draws it.
struct FollowRow: Equatable, Sendable {
    /// Its place among the card's follow-ons, from 1, in the order they run.
    var number: Int
    /// The option whose pick runs it; 0 under a run ask.
    var option: Int64
    /// The command whole, as typed in a terminal: never cut.
    var command: String
    /// What it changes, in the yard's own lines.
    var does: [String]
    /// A line for each class of its own weight, as the card's weighty lines.
    var weighty: [String]
}

/// A card's follow-ons as rows, numbered as the yard sent them, which is the
/// order they run.
func followRows(_ follows: [Follow]) -> [FollowRow] {
    follows.enumerated().map { index, follow in
        FollowRow(
            number: index + 1,
            option: follow.option,
            command: follow.command.isEmpty ? follow.argv.joined(separator: " ") : follow.command,
            does: follow.does,
            weighty: follow.weight.map(weightLine)
        )
    }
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
    /// The value a code card shows, under its context, or what stands in its
    /// place: nil on every other card, and once the ask is open no more.
    var shownCode: ShownCode? = nil
    /// Over the question: the bead and the ask, who asks and how long ago,
    /// `yd-links · ask 3 · yardmaster · asked 2h` (`askLine`).
    var askLine: String = ""
    var question: String = ""
    /// What an open card says of the yard's default, over the answer: `No
    /// answer by 20:23: takes 2 · Let it go`. Nil where the ask names none.
    var defaultLine: String? = nil
    /// The yard took the ask by default: this stands in place of the answer.
    /// Nil on every other card.
    var taken: TakenDefault? = nil
    var context: [String] = []
    /// The ask's own files, in its order: `filesOverQuestion` and
    /// `filesUnderContext` say where each stands. Empty on an ask with none.
    var contextFiles: [AskFile] = []
    /// The card's own bead, first, then one for each bead the ask is about
    /// but for the card's own: what the About and Activity sheets draw.
    var details: [AboutDetail] = []
    /// The bead ids that chip in the context and the sheets: the details',
    /// each opening About at its bead.
    var knownBeads: Set<String> = []
    /// The sheet open over the card; nil while none is.
    var sheet: DecisionSheet? = nil
    /// A picture of the ask's context or options opened full screen; nil while
    /// none is or while a sheet stands over the card.
    var fullPicture: ShownImage? = nil
    /// Whether that picture came from the ask's own files, so an option that
    /// shares its hash still opens alone.
    var pictureFromContext: Bool = false
    var options: [Choice] = []
    /// How the options are laid out by their files: tiles, texts, or rows.
    var optionsLayout: AskOptionsLayout = .rows
    /// What stands past the options where the ask recommends one they do not
    /// hold (`recommendedLine`); nil where one of them is the recommended, or
    /// none is.
    var recommendedLine: String? = nil
    /// True when the ask takes one or more picks (`yardr bead ask --several`):
    /// options draw as boxes, and `ticked` holds the ticked numbers.
    var several: Bool = false
    /// The option chosen on a plain ask, 0 while none is: Pick is enabled once
    /// one is.
    var chosen: Int64 = 0
    /// The options ticked on an ask that takes several: every recommended
    /// option at the start, empty once unticked or on a plain ask.
    var ticked: Set<Int64> = []
    var words: String = ""
    /// What a card the edge cannot approve proposes, line by line: a run's
    /// command whole and its help line.
    var proposes: [String] = []
    /// The commands that follow the card's own, whole and numbered in the
    /// order they run: drawn below a run card's command, and on a question
    /// under the option whose pick runs each. Their count is what an approval
    /// or a pick says it showed.
    var follows: [FollowRow] = []
    /// The name of each file the ask carries (`run.files`), in the yard's
    /// order: a row of the card each, which a tap opens by its place here.
    /// A name may stand twice; empty on a card that carries none.
    var files: [String] = []
    /// The file open over the card, whole; nil while none is.
    var text: PackText? = nil
    /// The card is approved with Approve behind the gate, not picked: a
    /// run ask the yard has not refused.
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
    /// The options the answer that stands picked, on a card of an answered
    /// ask that is open no more: its rows and tiles draw their circles or
    /// boxes, on for these, and none can be pressed. Empty on every other
    /// card, one the yard took by default among them, which marks them
    /// `default`.
    var standing: [Int64] = []
    /// The words that went with what became of the ask, under the done-line:
    /// empty where the line says them, as it does for an answer in words
    /// alone.
    var decidedWords: String = ""
    /// Why the card was not read or a call did not go.
    var error: String? = nil
}

extension DecisionState {
    /// The ask's films, then its pictures, each in the ask's order: they stand
    /// over the question, since a card that carries any is about them.
    var filesOverQuestion: [AskFile] {
        contextFiles.filter { $0.kind == .film } + contextFiles.filter { $0.kind == .picture }
    }

    /// The ask's texts and other files, in its order, under the context.
    var filesUnderContext: [AskFile] {
        contextFiles.filter { $0.kind != .film && $0.kind != .picture }
    }

    /// What the viewer opened at `image` swipes through: the pictures over the
    /// question where it is one of them, each file once, since it is opened by
    /// its hash; and an option's picture alone.
    func pictures(openedAt image: ShownImage) -> [ViewedPicture] {
        guard pictureFromContext else { return [ViewedPicture(id: image.hash, image: image)] }
        var seen: Set<String> = []
        let own = contextFiles.compactMap(\.picture).filter { seen.insert($0.hash).inserted }
        return (seen.contains(image.hash) ? own : [image]).map { ViewedPicture(id: $0.hash, image: $0) }
    }

    /// The About button stands: the card's own bead has a description, or the
    /// ask is about other beads. Left out where its sheet would be empty, as
    /// the desktop leaves its About section out.
    var hasAbout: Bool {
        details.first?.hasBody == true || details.count > 1
    }

    /// The chosen option goes only with words, so Pick waits for them. Never
    /// on an ask that takes several picks, which chooses no one option.
    var needsWords: Bool {
        options.contains { $0.number == chosen && $0.noteRequired }
    }

    /// The card's own bead's notes, newest first: what Activity draws, and
    /// counts in its button. Empty where there are none, and no button stands.
    var activity: [CardNote] {
        details.first?.notes ?? []
    }

    /// The circle or box of option `number` is on: what stands on an answered
    /// card, else what the person has chosen or ticked.
    func isOn(_ number: Int64) -> Bool {
        if !standing.isEmpty { return standing.contains(number) }
        return several ? ticked.contains(number) : chosen == number
    }

    /// The follow-ons drawn under option `number` of a question: the ones its
    /// pick runs.
    func follows(under number: Int64) -> [FollowRow] {
        follows.filter { $0.option == number }
    }

    /// The follow-ons drawn below the card's command: all of a run card's, and
    /// on a question the ones that name no option the card has, so that every
    /// follow-on is drawn once, wherever it stands, and the count an approval
    /// or a pick says it showed is the count drawn.
    var followsBelowCommand: [FollowRow] {
        follows.filter { row in !options.contains { $0.number == row.option } }
    }
}

@MainActor
@Observable
final class DecisionModel {
    /// The card on the screen, with what was read of it and what the person
    /// chose and typed on it: what each answer is given (`CardAnswers`). Kept
    /// past `leave`, so the same card opened again has it still.
    private var card: AnswerCard? = nil
    /// The card's own bead as its last read gave it, ready to be the
    /// first of the details: its title, stage, description and notes. Set
    /// with the card's `read` and replaced by every read, since the read brings
    /// them whether or not a sheet is open, so an open sheet shows the
    /// notes of the latest read.
    private var readOwn: AboutDetail? = nil
    private var declining: Bool = false
    private var declineWordsText: String = ""
    /// The sheet open over the card. Per ask and kept nowhere, like the
    /// choice.
    private var shownSheet: DecisionSheet? = nil
    /// The place in `run.files` of the file open over the card. A place,
    /// not a name: two files of an ask may bear one. Per ask and kept
    /// nowhere, like the sheet above.
    private var shownText: Int? = nil
    /// The hash of an ask file's picture open full screen over the card.
    private var shownPicture: String? = nil
    /// Whether that picture was opened from the ask's own files. An option
    /// can hold the same hash but still opens alone.
    private var shownPictureFromContext = false
    /// Plain texts fetched for ask files, by lowercase SHA-256 hash. Valid
    /// results are content-addressed and kept across reopens; invalid or
    /// missed fetches are cleared on `open` so a transient miss retries.
    private var askTexts: [String: AskTextResult] = [:]
    private var fetchingAskTexts: Set<String> = []
    /// Save progress and errors for ask files opened via the Files dialog.
    private var fileStates: [String: FileState] = [:]
    /// The descriptions, notes and errors of the beads the ask is about, by
    /// bead, as `readAbout` read them. A read description and its notes are
    /// kept while the card is open; a failed read's error is forgotten when
    /// its page asks again.
    private var detailBodies: [String: String] = [:]
    /// Read with the body, so a bead with a body has its notes.
    private var detailNotes: [String: [CardNote]] = [:]
    /// Identifies the read that owns each loading page, so a stale read
    /// cannot clear a newer read for the same bead.
    private var detailReads: [String: UUID] = [:]
    private var detailErrors: [String: String] = [:]
    private let mailroom: Mailroom
    private let records: Records
    private let nav: Nav
    private let conversation: ConversationModel
    private let answers: CardAnswers
    /// The pictures the sheets' notes carry, asked for as each bead is
    /// read.
    private let notePictures: NotePictures
    /// Where `saveAskFile` stages a non-image or cut-text file for the Files
    /// dialog.
    private let saves: URL
    private let now: @Sendable () -> Date
    private let zone: @Sendable () -> TimeZone
    private var boardsObserver: UUID? = nil
    private var readTask: Task<Void, Never>? = nil
    /// Whether the opened ask was last seen in the board's open, nil
    /// where no board has been seen for this card yet: an ask seen open
    /// and then gone was decided elsewhere, and its history is read.
    private var lastSeenOpen: Bool? = nil
    /// The card whose departure a whole read already covers: the person's
    /// own decision reads the queue, so the ask leaving the open list
    /// after it reads nothing more. Cleared when the card is left.
    private var covered: CardRef? = nil

    init(
        mailroom: Mailroom,
        records: Records,
        nav: Nav,
        conversation: ConversationModel,
        unlock: any UnlockPrompt,
        notePictures: NotePictures? = nil,
        saves: URL = savesFolder,
        now: @escaping @Sendable () -> Date = { Date() },
        zone: @escaping @Sendable () -> TimeZone = { .current },
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.mailroom = mailroom
        self.records = records
        self.nav = nav
        self.conversation = conversation
        self.answers = CardAnswers(
            mailroom: mailroom, unlock: unlock,
            title: { [records] yard in records.title(of: yard) }, now: now, sleep: sleep
        )
        self.notePictures = notePictures ?? NotePictures()
        self.saves = saves
        self.now = now
        self.zone = zone
        answers.keeper = self
        boardsObserver = mailroom.observeBoards { [weak self] in
            self?.boardChanged()
        }
    }

    var state: DecisionState {
        guard let card else { return DecisionState() }
        let (yard, bead) = (card.ref.yard, card.ref.bead)
        let board = mailroom.boards[yard]
        guard let ask = card.read else { return DecisionState(error: card.error) }
        return buildDecisionState(DecisionStateInput(
            bead: bead,
            askNumber: card.ref.ask,
            ask: ask,
            board: board,
            chosen: card.chosen,
            ticked: card.ticked,
            words: card.words,
            typed: card.typed,
            unlocking: card.unlocking,
            declining: declining,
            declineWords: declineWordsText,
            sending: card.sending,
            refused: card.refused,
            refusal: card.refusal,
            error: card.error,
            changing: card.changing,
            closed: card.closed,
            sealed: answers.isSealed(yard),
            details: detailRows(of: ask, bead: bead),
            sheet: shownSheet,
            shownText: shownText,
            shownPicture: shownPicture,
            shownPictureFromContext: shownPictureFromContext,
            pairing: answers.pairingScreen(card),
            shownCode: card.shownCode,
            ran: card.ran,
            typeBackGate: answers.typesBack,
            askFile: { self.askFile($0) },
            now: now(),
            zone: zone()
        ))
    }

    /// The card of `yard`/`bead`/`ask` is shown: its bead is read, and
    /// read again as the yard's queue moves. A card the decide path does not
    /// end on is refused before anything moves: the screen of a card another
    /// has replaced can appear once more after its successor's did, and then
    /// go. Opened, it would take the model back, and the successor's screen
    /// would draw it, dead. An empty path refuses nothing.
    func open(yard: String, bead: String, ask: Int64) {
        if let top = nav.decidePath.last, top != DecisionRoute(yard: yard, bead: bead, ask: ask) { return }
        let ref = CardRef(yard: yard, bead: bead, ask: ask)
        let same = card?.ref == ref
        if same, card?.active == true { return }
        readTask?.cancel()
        // A sheet is the card's own, never another's: it was shut with the card
        // that left, and a card that opens has none up.
        shownSheet = nil
        shownPicture = nil
        shownPictureFromContext = false
        askTexts = askTexts.filter { $0.value.valid }
        if !same {
            card?.leave()
            card = AnswerCard(ref)
            readOwn = nil
            declining = false
            declineWordsText = ""
            shownText = nil
            fileStates = [:]
            detailBodies = [:]
            detailNotes = [:]
            detailReads = [:]
            detailErrors = [:]
            lastSeenOpen = nil
            covered = nil
        }
        card?.enter()
        boardChanged()
        // A card opened again keeps its read, and a code card asks for its
        // value from that; a first visit asks once its read is back.
        if card?.read == nil {
            startRead()
        } else {
            askForCode()
        }
    }

    /// The screen of the card `yard`/`bead`/`ask` is gone: it leaves, unless
    /// another card has opened since. A screen that goes after its successor
    /// opened must not close it.
    func leave(yard: String, bead: String, ask: Int64) {
        guard card?.ref == CardRef(yard: yard, bead: bead, ask: ask) else { return }
        leave()
    }

    /// The card is no longer on the screen.
    func leave() {
        card?.leave()
        readTask?.cancel()
        readTask = nil
        // Any departure the ask makes from now on is another client's:
        // what the person decided here is covered already. What the card
        // last saw of the open list stays, so reopening it still sees the
        // departure.
        covered = nil
        shownSheet = nil
        shownText = nil
        shownPicture = nil
        shownPictureFromContext = false
        // A read finishing off-screen is discarded: the page that wanted it
        // asks again where it opens again.
        detailReads = [:]
    }

    /// Chooses option `number` on a plain ask, or toggles its box on an ask
    /// that takes several; a prompt asked for another is forgotten.
    func choose(_ number: Int64) {
        guard let card, card.unlocking == nil, !card.sending else { return }
        if let ask = card.read, ask.several {
            guard number >= 1, number <= Int64(ask.options.count) else { return }
            card.ticked = toggleTick(answers.ticks(of: card, ask), option: number, youDecide: youDecideNumber(in: ask.options))
            card.error = nil
            return
        }
        card.chosen = number
        card.error = nil
    }

    func words(_ text: String) {
        card?.words = text
    }

    func typed(_ text: String) {
        card?.typed = text
        card?.error = nil
    }

    func declineWords(_ text: String) {
        declineWordsText = text
    }

    /// A file's row tapped: the whole text of the file at `index` of the
    /// ask's `run.files` opens over the card. It is read from the ask
    /// already read, so nothing is called; a place the card has no file at
    /// opens nothing.
    func openText(_ index: Int) {
        guard card?.read?.run?.files.indices.contains(index) == true else { return }
        shownText = index
    }

    /// The text shut: the card as it was.
    func closeText() {
        shownText = nil
    }

    /// Opens a picture of the ask's context or options full screen without
    /// changing what is chosen or ticked.
    func openPicture(_ hash: String, fromContext: Bool = false) {
        guard isLowerSHA256Hash(hash), let ask = card?.read else { return }
        let refs = fromContext ? ask.files : ask.options.compactMap(\.file)
        guard refs.contains(where: { $0.hash == hash && isImage($0) }) else { return }
        shownPicture = hash
        shownPictureFromContext = fromContext
    }

    /// Shuts the full-screen picture of an ask file.
    func closePicture() {
        shownPicture = nil
        shownPictureFromContext = false
    }

    /// Fetches a non-image or cut-text file of the open ask, checks its digest,
    /// and stages it under `<saves>/<hash>/<name>` for the Files dialog. A hash
    /// that is not 64 lowercase hex characters fetches nothing and returns nil.
    func saveAskFile(_ hash: String) async -> URL? {
        guard let card, card.active, let followed = mailroom.followed(card.ref.yard),
              isLowerSHA256Hash(hash), let file = askBlobRef(hash),
              !fileStates.values.contains(.fetching)
        else { return nil }
        fileStates[hash] = .fetching
        do {
            let url = try await stageFile(file, from: followed, under: saves)
            fileStates[hash] = nil
            return url
        } catch {
            fileStates[hash] = (error as? FileTrouble).map { .failed("not saved: \($0.why)") }
            return nil
        }
    }

    func notSavedAskFile(hash: String, because error: Error) {
        guard isLowerSHA256Hash(hash) else { return }
        fileStates[hash] = .failed("not saved: \(error.localizedDescription)")
    }

    func discardSavedAskFile(hash: String) {
        guard isLowerSHA256Hash(hash) else { return }
        try? FileManager.default.removeItem(at: saves.appendingPathComponent(hash, isDirectory: true))
    }

    private func askBlobRef(_ hash: String) -> BlobRef? {
        guard let ask = card?.read else { return nil }
        return (ask.files + ask.options.compactMap(\.file)).first { $0.hash == hash }
    }

    /// A button, or a chip in the context, opens a sheet over the card. About
    /// opens at a bead the card names: its own, or one the ask is about (any
    /// other opens nothing); Activity where the card's own bead has notes, and
    /// asks again for the pictures of them it missed. Nothing is called: the
    /// own bead is what the card's read holds, and an about-bead is read by its
    /// page (`readAbout`). One sheet at a time: a second replaces the first.
    func show(_ sheet: DecisionSheet) {
        guard let target = screen(), let ask = card?.read else { return }
        switch sheet {
        case .about(let id):
            guard id == target.bead || ask.about.contains(where: { $0.id == id }) else { return }
        case .activity:
            guard let own = readOwn, !own.notes.isEmpty else { return }
            if let followed = mailroom.followed(target.yard) {
                notePictures.fetch(own.notes.flatMap(\.images), from: followed)
            }
        }
        shownSheet = sheet
    }

    /// The sheet shut, by Done or a swipe down: the card as it was.
    func closeSheet() {
        shownSheet = nil
    }

    /// The page of a bead the ask is about opens in the About sheet: its
    /// description and notes are read once with the whole-bead call, and kept
    /// with the notes while the card is open, so the page opened again reads
    /// nothing more but asks again for the pictures it missed. A bead that
    /// fails to read says so on its page and the card stays usable; the error
    /// is forgotten when the page asks again, so the next opening reads anew.
    /// The card's own bead is the one page with no call: it is what the
    /// card's read holds, which every read of the card replaces.
    func readAbout(_ id: String) async {
        guard let target = screen(), let ask = card?.read, id != target.bead,
              ask.about.contains(where: { $0.id == id }),
              let followed = mailroom.followed(target.yard)
        else { return }
        if detailBodies[id] != nil {
            notePictures.fetch((detailNotes[id] ?? []).flatMap(\.images), from: followed)
            return
        }
        if detailReads[id] != nil { return }
        let visit = card?.visit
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
            guard showing(target, visit) else { return }
            detailBodies[id] = bead.body
            // The notes as Activity stands them, newest first, each with the
            // time it was written.
            detailNotes[id] = activityNotes(bead, now: now(), zone: zone())
            notePictures.fetch(bead.notes, from: followed)
        } catch let error as ApiError {
            guard showing(target, visit) else { return }
            detailErrors[id] = refusalWords(error)
        } catch {
            guard showing(target, visit) else { return }
            detailErrors[id] = refusalWords(ApiError.down(why: "an unexpected error"))
        }
    }

    /// Change: on a card the yard took by default, the options open with the
    /// standing pick chosen (every standing pick ticked on an ask that takes
    /// several), or shut again. Pick sends the pick, as it sends any;
    /// the yard records it as the person's, which takes the mark away. Not
    /// offered where the bead is closed: the default stands.
    func toggleChange() {
        guard let card, let ask = card.read, ask.takenByDefault, !card.closed, !card.sending, card.unlocking == nil else { return }
        card.changing.toggle()
        if ask.several {
            card.ticked = card.changing ? Set(standingPicks(ask)) : nil
            card.chosen = 0
        } else {
            card.chosen = card.changing ? standingPicks(ask).first ?? 0 : 0
        }
        card.error = nil
    }

    /// A pull on the card: its bead is read again, as a move of the yard's
    /// queue reads it, and returns when that read ends. What the person chose
    /// and typed on the card stays.
    func refresh() async {
        guard card?.active == true else { return }
        startRead()
        await readTask?.value
    }

    /// Pick, Approve and Give on the card on the screen, and End of the
    /// pairing it shows: each is `CardAnswers`', which asks the confirm.
    func pick() async {
        guard let card else { return }
        await answers.pick(card)
    }

    func approve() async {
        guard let card else { return }
        await answers.approve(card)
    }

    func give(values: [String: String]) async {
        guard let card else { return }
        await answers.give(card, values: values)
    }

    func endPairing() async {
        guard let card else { return }
        await answers.endPairing(card)
    }

    /// Later: the ask is put aside.
    func later() async {
        guard let screen = screen(), card?.sending == false, card?.unlocking == nil else { return }
        await call(target: screen, failed: "Not put aside") { followed in
            try await followed.later(bead: screen.bead, ask: screen.ask)
        }
    }

    /// Decline: the first press opens the field for why, the next sends.
    /// A secret ask takes no words in a decline (the yard refuses any, as
    /// they may be the secret), so its first press sends with none, and no
    /// field opens.
    func decline() async {
        guard let screen = screen(), card?.sending == false, card?.unlocking == nil else { return }
        let why: String
        if card?.read?.secret != nil {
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

    /// Ask about this: Chat opens on the coordinator's conversation, its draft
    /// starting with the card's bead id, as the bead card's Ask does. The
    /// decision stays pushed on its own stack for the way back; nothing is
    /// sent and the ask stays open.
    func askCoordinator() {
        guard let (yard, bead) = screen().map({ ($0.yard, $0.bead) }) else { return }
        let coordinator = coordinatorName(for: yard)
        conversation.askAbout(yard: yard, bead: bead, with: coordinator)
        nav.openConversation(yard: yard, with: coordinator)
    }

    /// The crew member Ask about this writes to and the button names:
    /// the yard's coordinator, as the bead card's Ask has it.
    func coordinatorName(for yard: String) -> String {
        coordinator(of: mailroom.followed(yard))
    }

    private func screen() -> CardRef? { card?.ref }

    /// The card a call went out for is on the screen still, on the same
    /// visit.
    private func showing(_ target: CardRef, _ visit: UUID?) -> Bool {
        guard let card else { return false }
        return card.active && card.visit == visit && card.ref == target
    }

    /// Makes a call of the card; what went leaves the card for the
    /// list, what did not says why on it.
    private func call(target: CardRef, failed: String, _ body: @escaping @MainActor (any Followed) async throws -> Void) async {
        guard let card, let followed = mailroom.followed(target.yard) else { return }
        let visit = card.visit
        card.sending = true
        card.error = nil
        defer { card.sending = false }
        do {
            try await body(followed)
            readQueue(of: target.yard, covering: target)
            guard showing(target, visit) else { return }
            nav.closeDecision(yard: target.yard, bead: target.bead, ask: target.ask)
        } catch let error as ApiError {
            guard showing(target, visit) else { return }
            card.error = "\(failed): \(refusalWords(error))"
        } catch {
            guard showing(target, visit) else { return }
            card.error = "\(failed): \(refusalWords(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// The yard took the person's decision on `covering`, or another
    /// client decided the open card and `covering` is nil: the yard's
    /// whole queue is read, so the list moves the ask to Decided at once
    /// and the card's done-line is drawn from the fresh history. Left
    /// running, even where the card has left meanwhile: the decision
    /// stands, and nothing the card shows waits on the history. An own
    /// decision marks its card covered, so the ask leaving the open list
    /// after it reads nothing more, and is the one the list keeps in sight
    /// (`Mailroom.justDecided`), where Decide is still in front of its yard:
    /// an answer that comes after the person left is not to surface when
    /// they come back.
    private func readQueue(of yard: String, covering: CardRef? = nil) {
        if let covering {
            covered = covering
            if nav.place == .decide, records.kept.selected == covering.yard {
                mailroom.justDecided = DecisionRoute(yard: covering.yard, bead: covering.bead, ask: covering.ask)
            }
        }
        let mailroom = self.mailroom
        Task { @MainActor in await mailroom.fetchWhole(yard) }
    }

    private func boardChanged() {
        guard let card, card.active else { return }
        let screen = card.ref
        let board = mailroom.boards[screen.yard]
        // The ask was open and is gone: another client decided it while
        // the card stood open, so its whole queue is read once and the
        // fresh decided draws the done-line. An ask the person decided
        // here is covered by that decision's own read; one never seen
        // open needs no read to say it is gone.
        let open = board?.open.contains { $0.bead == screen.bead && $0.ask == screen.ask } == true
        if lastSeenOpen == true, !open, covered != screen {
            readQueue(of: screen.yard)
        }
        lastSeenOpen = open
        let key = [
            board.map { String($0.head) } ?? "-",
            board?.beadEvents[screen.bead].map(String.init) ?? "-",
            board?.open.contains { $0.bead == screen.bead && $0.ask == screen.ask } == true ? "open" : "no",
            board?.decided.contains { $0.bead == screen.bead && $0.ask == screen.ask } == true ? "decided" : "no",
        ].joined(separator: "|")
        if key != card.readKey {
            card.readKey = key
            if card.read != nil {
                startRead()
            }
        }
    }

    private func startRead() {
        guard let card else { return }
        let (target, visit) = (card.ref, card.visit)
        readTask?.cancel()
        readTask = Task { @MainActor in
            await readBead(target: target, visit: visit)
        }
    }

    private func readBead(target: CardRef, visit: UUID) async {
        guard let card, let followed = mailroom.followed(target.yard) else { return }
        do {
            let bead = try await followed.bead(target.bead)
            guard showing(target, visit) else { return }
            if let found = bead.asks.first(where: { $0.ask == target.ask }) {
                // A file open at a place the read has none at is shut for
                // good: one that returns there on a later read does not
                // reopen unasked.
                if let shown = shownText, found.run?.files.indices.contains(shown) != true {
                    shownText = nil
                }
                card.read = found
                card.readClosed = bead.status == "closed"
                // The read holds the bead whole, so its own details are
                // made here, its notes newest first as an about-bead's are,
                // and no call is ever made for them.
                readOwn = AboutDetail(
                    id: target.bead,
                    title: bead.title,
                    stage: bead.stage,
                    body: bead.body,
                    notes: activityNotes(bead, now: now(), zone: zone())
                )
                notePictures.fetch(bead.notes, from: followed)
                fetchAskFiles(found, from: followed)
                if card.readFailed != nil, card.error == card.readFailed { card.error = nil }
                card.readFailed = nil
                if found.isOpen, found.showsCode {
                    askForCode()
                } else {
                    card.dropCode()
                }
            } else {
                readSaid("The yard has no ask \(target.ask) on \(target.bead).", on: card)
                card.dropCode()
            }
        } catch is CancellationError {
            // Replaced by a later read, or the card was left: that one says
            // how the card stands.
        } catch let error as ApiError {
            guard showing(target, visit) else { return }
            readSaid(refusalWords(error), on: card)
        } catch {
            guard showing(target, visit) else { return }
            readSaid(refusalWords(ApiError.down(why: "an unexpected error")), on: card)
        }
    }

    /// Why a read of the card's bead brought no ask, on the card until one
    /// does.
    private func readSaid(_ words: String, on card: AnswerCard) {
        card.error = words
        card.readFailed = words
    }

    /// Asks the yard for the value of the code card on the screen, once for
    /// each visit of it (`AnswerCard.takeCodeRead`): nothing on any other
    /// card, or one whose ask is open no more, so the reads that follow the
    /// yard's queue ask nothing. A yard not read yet names no user to ask
    /// as: its first read moves the board, which reads the card again.
    private func askForCode() {
        guard let card, let ask = card.read, ask.isOpen, ask.showsCode,
              let followed = mailroom.followed(card.ref.yard), followed.state.loaded != nil,
              let read = card.takeCodeRead()
        else { return }
        let ref = card.ref
        Task { @MainActor in
            let said: ShownCode
            do {
                said = .value(try await followed.loginCode(bead: ref.bead, ask: ref.ask))
            } catch ApiError.refused(_, let message) {
                said = .line(message)
            } catch {
                said = .line(codeUnanswered)
            }
            card.codeSaid(said, to: read)
        }
    }

    /// The card's details: its own bead first, from the last read, then the
    /// beads the ask is about, each by what its page has read. An ask that
    /// names its own bead gets that one, built from the read, not a second
    /// one from its about entry.
    private func detailRows(of ask: BeadAsk, bead: String) -> [AboutDetail] {
        var rows: [AboutDetail] = []
        if var own = readOwn {
            own.notes = own.notes.map(notePictures.shown)
            rows.append(own)
        }
        for about in ask.about where about.id != bead {
            rows.append(AboutDetail(
                id: about.id,
                title: about.title,
                stage: about.stage,
                body: detailBodies[about.id],
                notes: (detailNotes[about.id] ?? []).map(notePictures.shown),
                loading: detailReads[about.id] != nil,
                error: detailErrors[about.id]
            ))
        }
        return rows
    }

    /// Asks `followed` for every picture and plain-text file carried by `ask`
    /// whose hash is 64 lowercase hex characters; any other hash fetches
    /// nothing.
    private func fetchAskFiles(_ ask: BeadAsk, from followed: any Followed) {
        let refs = ask.files + ask.options.compactMap(\.file)
        notePictures.fetchRefs(refs, from: followed)
        for ref in refs where ref.kind == "text/plain; charset=utf-8" && isLowerSHA256Hash(ref.hash) {
            let hash = ref.hash
            if askTexts[hash] != nil { continue }
            guard fetchingAskTexts.insert(hash).inserted else { continue }
            Task { @MainActor in
                defer { fetchingAskTexts.remove(hash) }
                let bytes: Data?
                do {
                    bytes = try await followed.blob(hash: hash)
                } catch {
                    bytes = nil
                }
                if let bytes, holds(hash, bytes) {
                    askTexts[hash] = readAskText(bytes)
                } else {
                    askTexts[hash] = AskTextResult(words: "", cut: false, valid: false)
                }
            }
        }
    }

    /// `ref` as the card draws it: picture, plain text (falling back to a file
    /// row when unreadable or invalid UTF-8), or a file row. A hash that is
    /// not 64 lowercase hex characters is always a non-openable file row.
    private func askFile(_ ref: BlobRef) -> AskFile {
        makeAskFile(ref, pictures: notePictures, texts: askTexts, fileStates: fileStates)
    }
}

extension DecisionModel: CardKeeper {
    func took(_ card: AnswerCard) {
        readQueue(of: card.ref.yard, covering: card.ref)
    }

    func answered(_ card: AnswerCard) {
        nav.closeDecision(yard: card.ref.yard, bead: card.ref.bead, ask: card.ref.ask)
    }

    func readAgain(_ card: AnswerCard) {
        if card === self.card { startRead() }
        readQueue(of: card.ref.yard)
    }
}

/// Inputs to `buildDecisionState`.
struct DecisionStateInput {
    var bead: String
    var askNumber: Int64
    var ask: BeadAsk
    var board: Board?
    var chosen: Int64 = 0
    var ticked: Set<Int64>? = nil
    var words: String = ""
    var typed: String = ""
    var unlocking: String? = nil
    var declining: Bool = false
    var declineWords: String = ""
    var sending: Bool = false
    var refused: Bool = false
    var refusal: String? = nil
    var error: String? = nil
    var changing: Bool = false
    var closed: Bool = false
    var sealed: Bool = false
    var details: [AboutDetail] = []
    var sheet: DecisionSheet? = nil
    var shownText: Int? = nil
    var shownPicture: String? = nil
    var shownPictureFromContext: Bool = false
    var pairing: PairingScreen? = nil
    var shownCode: ShownCode? = nil
    var ran: String? = nil
    var typeBackGate: Bool = false
    var askFile: (BlobRef) -> AskFile
    var now: Date
    var zone: TimeZone
}

/// Builds `DecisionState` from one bead's ask and the current board.
func buildDecisionState(_ input: DecisionStateInput) -> DecisionState {
    let ask = input.ask
    let board = input.board
    let bead = input.bead
    let askNumber = input.askNumber
    let weight = weightOf(board: board, bead: bead, askNumber: askNumber, ask: ask)
    let follows = followsOf(board: board, bead: bead, askNumber: askNumber, ask: ask)
    let openInBoard = board?.open.contains { $0.bead == bead && $0.ask == askNumber } == true
    let decidedRow = board?.decided.first { $0.bead == bead && $0.ask == askNumber }
    let takenByDefault = ask.takenByDefault || (!openInBoard && decidedRow?.byDefault == true && decidedRow?.state == "answered")
    let doneFromBoard = openInBoard ? nil : decidedRow.map { became($0, now: input.now, zone: input.zone) }
    let doneFromAsk = (!ask.isOpen && !takenByDefault) ? became(ask, now: input.now, zone: input.zone) : nil
    let done = doneFromBoard ?? doneFromAsk
    // What stands and the words with it are the ask's as read, never the
    // person's choosing on the card, which keeps the recommended boxes ticked.
    let standing = done != nil && ask.state == "answered" && !takenByDefault ? standingPicks(ask) : []
    let saidByDone = ask.state == "answered" && ask.option == 0
    let decidedWords = done != nil && !saidByDone ? ask.words : ""
    let approvable = ask.run != nil && !input.refused
    let givable = offersSecrets(ask.secret, sealed: input.sealed) && !input.refused
    let ticks = resolvedTicks(of: ask, ticked: input.ticked, changing: input.changing)
    let sortedTicks = ticks.sorted()
    // An approval always passes the gate: a run wants nothing
    // picked. So does the giving of secrets.
    let pickNeedsGate = ask.several
        ? sortedTicks.contains { needsGate(weight: weight, identity: ask.identity, options: ask.options, option: $0) }
        : (input.chosen > 0 && needsGate(weight: weight, identity: ask.identity, options: ask.options, option: input.chosen))
    let gated = approvable || givable || pickNeedsGate
    let pairs = ask.run.map(isDevicePairRun) ?? false
    let files = ask.run?.files ?? []
    // The options the yard takes, or took, are marked while the ask is
    // open with a default the yard will take (it sends the time with it)
    // and on a card it took, whose default is the ask's own.
    let defaults: [Int64] = takenByDefault || (ask.isOpen && done == nil && !ask.defaultAt.isEmpty) ? ask.default : []
    let recommended = recommendedOptions(ask)
    let firstRecommended = recommended.first
    // A recommendation past the last option names none of them, and stands
    // as a line of its own past the list (a card of words alone has no list).
    let recommendsUnlisted = !ask.options.isEmpty && recommended.isEmpty
        && (ask.recommend > Int64(ask.options.count) || ask.recommended.contains { $0 > Int64(ask.options.count) })
    let contextFiles = ask.files.map(input.askFile)
    let choices = ask.options.enumerated().map { index, option in
        let number = Int64(index + 1)
        let isRecommended = recommended.contains(number)
        return Choice(
            number: number, label: option.label, consequence: option.consequence,
            recommended: isRecommended, defaulted: defaults.contains(number),
            why: number == firstRecommended ? ask.why : "",
            noteRequired: option.noteRequired,
            file: option.file.map(input.askFile)
        )
    }
    let pictureFiles = input.shownPictureFromContext ? contextFiles : choices.compactMap(\.file)
    let fullPicture: ShownImage? = input.sheet == nil ? input.shownPicture.flatMap { hash in
        pictureFiles.compactMap(\.picture).first { $0.hash == hash }
    } : nil
    let taken: TakenDefault?
    if takenByDefault {
        let line: String
        if ask.takenByDefault && !ask.options.isEmpty {
            line = takenLine(ask, now: input.now, zone: input.zone)
        } else if let decidedRow, decidedRow.byDefault {
            line = takenLine(decidedRow, now: input.now, zone: input.zone)
        } else {
            line = takenLine(ask, now: input.now, zone: input.zone)
        }
        taken = TakenDefault(line: line, changeable: !input.closed, changing: input.changing && !input.closed)
    } else {
        taken = nil
    }
    return DecisionState(
        read: true,
        ask: askNumber,
        weighty: weight.map(weightLine),
        door: pairs && approvable && done == nil ? pairDoor(sealed: input.sealed) : nil,
        pairing: input.pairing,
        shownCode: done == nil ? input.shownCode : nil,
        askLine: askLine(bead: bead, ask: askNumber, asker: ask.asker, since: ask.since, now: input.now),
        question: ask.question,
        defaultLine: takenByDefault || defaults.isEmpty ? nil : defaultLine(ask, now: input.now, zone: input.zone),
        taken: taken,
        context: ask.context,
        contextFiles: contextFiles,
        details: input.details,
        knownBeads: Set(input.details.map(\.id)),
        sheet: input.sheet,
        fullPicture: fullPicture,
        pictureFromContext: input.shownPictureFromContext,
        options: choices,
        optionsLayout: askOptionsLayout(choices),
        recommendedLine: recommendsUnlisted ? recommendedLine(why: ask.why) : nil,
        several: ask.several,
        chosen: input.chosen,
        ticked: ticks,
        words: input.words,
        proposes: proposes(ask),
        follows: followRows(follows),
        files: files.map(\.name),
        text: input.shownText.flatMap { files.indices.contains($0) ? PackText(files[$0]) : nil },
        approvable: approvable,
        elsewhere: elsewhereCommand(bead: bead, ask: ask, chosen: input.chosen, picks: sortedTicks, refused: input.refused, sealed: input.sealed),
        refusal: input.refusal,
        secret: ask.secret != nil,
        secretElsewhere: answeredElsewhere(ask.secret, sealed: input.sealed),
        givable: givable,
        secretNames: givable ? ask.secret?.env ?? [] : [],
        codeAsk: givesLoginCode(ask.secret),
        typeBack: gated && input.typeBackGate,
        typed: input.typed,
        unlocking: input.unlocking,
        declining: input.declining,
        declineWords: input.declineWords,
        sending: input.sending,
        done: input.ran ?? done,
        standing: standing,
        decidedWords: decidedWords,
        error: input.error
    )
}

/// The boxes ticked on `ask`: empty on a plain ask and on a taken ask whose
/// Change is shut; what the person left them as once touched, else every
/// standing pick on a taken ask and every recommended option on an open one.
/// A number past the options is none.
func resolvedTicks(of ask: BeadAsk, ticked: Set<Int64>?, changing: Bool = false) -> Set<Int64> {
    guard ask.several, !ask.options.isEmpty else { return [] }
    if ask.takenByDefault && !changing { return [] }
    let base: Set<Int64>
    if let ticked {
        base = ticked
    } else if ask.takenByDefault {
        base = Set(standingPicks(ask))
    } else {
        base = Set(recommendedOptions(ask))
    }
    let limit = Int64(ask.options.count)
    return base.filter { $0 >= 1 && $0 <= limit }
}

/// `ref` as an ask card draws it: picture, film, plain text (falling back to a
/// file row when unreadable or invalid UTF-8), or a file row. A hash that is
/// not 64 lowercase hex characters is always a non-openable file row.
@MainActor
func makeAskFile(
    _ ref: BlobRef,
    pictures: NotePictures,
    texts: [String: AskTextResult],
    fileStates: [String: FileState]
) -> AskFile {
    let openable = isLowerSHA256Hash(ref.hash)
    let shown = ShownFile(ref, state: openable ? fileStates[ref.hash] : nil)
    guard openable else {
        return AskFile(ref: ref, kind: .link, shown: shown, openable: false)
    }
    let kind = askFileKind(ref)
    switch kind {
    case .picture:
        return AskFile(ref: ref, kind: .picture, picture: pictures.shownImage(ref), shown: shown, openable: true)
    case .text:
        if let result = texts[ref.hash] {
            if result.valid {
                return AskFile(ref: ref, kind: .text, text: result.words, cut: result.cut, shown: shown, openable: true)
            }
            return AskFile(ref: ref, kind: .link, shown: shown, openable: true)
        }
        return AskFile(ref: ref, kind: .text, shown: shown, openable: true)
    case .film, .link:
        return AskFile(ref: ref, kind: kind, shown: shown, openable: true)
    }
}

/// Every recommended option of `ask`, in card order: `recommended` when two or
/// more are recommended, else `recommend` alone, filtered to options the ask
/// actually holds.
func recommendedOptions(_ ask: BeadAsk) -> [Int64] {
    let raw = ask.recommended.isEmpty ? (ask.recommend > 0 ? [ask.recommend] : []) : ask.recommended
    let limit = Int64(ask.options.count)
    return raw.filter { $0 >= 1 && $0 <= limit }
}

/// The number of an ask's `You decide` option, which the yard lists last; nil
/// where the ask has none.
func youDecideNumber(in options: [AskOption]) -> Int64? {
    guard let last = options.last, last.label == youDecide else { return nil }
    return Int64(options.count)
}

/// The boxes of an ask that takes several once `option` is tapped: ticking
/// `You decide` clears the others, ticking another clears `You decide`, and
/// tapping a ticked option unticks it.
func toggleTick(_ ticked: Set<Int64>, option: Int64, youDecide: Int64?) -> Set<Int64> {
    if ticked.contains(option) {
        var next = ticked
        next.remove(option)
        return next
    }
    if let youDecide, option == youDecide {
        return [option]
    }
    var next = ticked
    if let youDecide {
        next.remove(youDecide)
    }
    next.insert(option)
    return next
}

/// The card's weight: the queue's, which is read again with it, else
/// the bead's own.
func weightOf(board: Board?, bead: String, askNumber: Int64, ask: BeadAsk) -> [AskWeight] {
    board?.open.first { $0.bead == bead && $0.ask == askNumber }?.weight
        ?? board?.decided.first { $0.bead == bead && $0.ask == askNumber }?.weight
        ?? ask.weight
}

/// The card's follow-on commands, from the same places as its weight, which
/// holds every class of theirs: the queue's, which is read again with it,
/// else the bead's own. The yard keeps them on a waiting card alone, so a
/// card the queue no longer holds has the bead's, if any.
func followsOf(board: Board?, bead: String, askNumber: Int64, ask: BeadAsk) -> [Follow] {
    board?.open.first { $0.bead == bead && $0.ask == askNumber }?.follows ?? ask.follows
}

/// What a card says over its question of whose ask it is, as the desktop's
/// card says it (`ask_line`, `asked_age`): the bead and the ask, who asks, and
/// how long ago, `yd-links · ask 3 · yardmaster · asked 2h`. A part the yard
/// gave no word for (no asker, a time that cannot be read) is left out.
func askLine(bead: String, ask: Int64, asker: String, since: String, now: Date) -> String {
    let age = waits(since, now: now)
    return ["\(bead) · ask \(ask)", asker, age.isEmpty ? "" : "asked \(age)"]
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
}

/// What a card says past its options of a recommendation they do not hold, as
/// the desktop's `recommended_line`: `recommended: <why>`, or the word alone
/// where the asker gave no why. A recommendation one option holds is marked
/// on that option, with its why under its words.
func recommendedLine(why: String) -> String {
    why.isEmpty ? "recommended" : "recommended: \(why)"
}

/// What a card's Copy takes, a blank line between its parts: the question; each
/// context line as it was written, with its Markdown marks; what a run or a
/// secret card proposes, line by line, its invisible characters marked as the
/// card draws them; and, unless it is approved and not picked, its options,
/// `1. label: consequence`, with `(recommended)` after a recommended one. Never
/// a code card's value, a secret's typed fields or the words typed so far.
/// Android's `cardText`, in the same words.
func cardText(_ state: DecisionState) -> String {
    let options = state.approvable ? [] : state.options.map { option in
        "\(option.number). \(option.label)"
            + (option.consequence.isEmpty ? "" : ": \(option.consequence)")
            + (option.recommended ? " (recommended)" : "")
    }
    let proposes = state.proposes.map(markedReading(of:)).joined(separator: "\n")
    return ([state.question] + state.context + [proposes, options.joined(separator: "\n")])
        .filter { !$0.isEmpty }
        .joined(separator: "\n\n")
}

/// What an approval says of the follow-ons that went with it, in a line:
/// `Ran it, then 2 more; 1 wait: <why the first was refused>`. The ones that
/// wait are cards of their own, which the list shows, and the yard's words
/// say why the first of them was refused.
func ranLine(_ follows: FollowsRan) -> String {
    var line = "Ran it"
    if follows.ran > 0 { line += ", then \(follows.ran) more" }
    if !follows.wait.isEmpty {
        line += "; \(follows.wait.count) wait"
        let why = follows.refused.trimmingCharacters(in: .whitespacesAndNewlines)
        if !why.isEmpty { line += ": \(why)" }
    }
    return line
}

/// What a card the edge cannot approve proposes, as its lines: a run's
/// command whole and its help line (the files it carries are rows of
/// their own, `DecisionState.files`), or what a secret is asked for, what
/// its value reaches, and the names the fields below take values for.
func proposes(_ ask: BeadAsk) -> [String] {
    if let run = ask.run { return runHead(run) }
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

/// The lines a run card opens with: the command whole, then what the
/// command is.
private func runHead(_ run: Run) -> [String] {
    var lines: [String] = []
    let command = run.command.isEmpty ? run.argv.joined(separator: " ") : run.command
    if !command.isEmpty { lines.append(command) }
    if !run.description.isEmpty { lines.append(run.description) }
    return lines
}
