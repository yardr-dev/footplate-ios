import Foundation

// The decisions list (design 3.5, after Android's
// model/DecisionsModel.kt): the selected yard's open asks as cards, the
// beads newest first as the desktop's Decide column stands them
// (`decideOrder`), the weighty lines first on each, and the decided under
// them, folded into one row, each as the yard last listed them. The row is
// shut each time the place comes into front, and under it, while it is shut,
// stands the ask this phone decided last (`Mailroom.justDecided`) until the
// place is left or another yard selected. The open cards move when the `noted` event's
// open-only re-read says so, never before: a pick, a Later or a Decline is
// the yard's to record. The decided are read whole (`UserAsks`) when the
// place appears or reloads in front, after the person's own decision, when
// an open card's ask leaves the open list, and when an ask that named a
// default leaves it while the place is in front (footplate-ios-kddj). A noted
// event alone never reads the whole history again.
// An ask that names a default is no wait (`OpenAsk.waitsOnPerson`): it is
// no card and is in no count that calls the person. Two quiet groups of
// rows stand under the cards for these, as the web's Decide list has them
// (yardr-f3fs): the open asks the yard will take the default of, soonest
// first, and the asks it took in the last three days, newest first, which
// a person's own pick since takes out. A group with no row is left out. The
// yard taking a default while the list is in front moves its row from the
// first group to the second at once: the open list says it is gone, and the
// one whole read the departure causes says what became of it.

/// One open ask that waits on the person as the Decisions list draws it, a
/// card.
struct Card: Equatable, Sendable {
    var bead: String
    var ask: Int64
    /// The bead's title, in meta.
    var title: String
    var question: String
    /// Who asks and how long it has waited: `yardmaster · 2 h`.
    var meta: String
    /// The `WEIGHTY · <class>: <line>` lines, first on the card.
    var weighty: [String] = []
}

/// One ask the yard will take the default of, or took it, as a quiet row
/// of its own under the cards: not a card, since it calls no one.
struct DefaultRow: Equatable, Sendable {
    var bead: String
    var ask: Int64
    /// The question's first line.
    var question: String
    /// What the yard takes or took: `takes 2 · Let it go`, `took 1, 3 · The
    /// race; The slow test`. A "takes" row says the numbers alone until its
    /// bead's options are read.
    var what: String
    /// When: the clock the yard takes it at, on another day with the day
    /// before it, or how long ago it took it: `2 h ago`.
    var when: String
}

/// One ask open no more, one line under `Decided`.
struct DecidedLine: Equatable, Sendable {
    var bead: String
    var ask: Int64
    var question: String
    /// What became of it: `answered: Land it`, `declined`, …
    var what: String
}

struct DecisionsState: Equatable, Sendable {
    /// The open asks that wait on the person, the beads newest first and each
    /// bead's asks in the order they were asked (`decideOrder`): what the
    /// list counts.
    var open: [Card] = []
    /// The open asks the yard will take the default of, the soonest first.
    var defaulting: [DefaultRow] = []
    /// The asks the yard took by default in the last three days, newest
    /// first.
    var defaulted: [DefaultRow] = []
    /// The decided, newest first, as the yard lists them.
    var decided: [DecidedLine] = []
    /// The decided lines stand under their row: it is shut until tapped.
    var decidedOpen: Bool = false
    /// The ask this phone decided last, one of `decided`, so that it says
    /// what the yard recorded: it stands under the row while that is shut.
    var justDecided: DecidedLine? = nil
}

/// How many days back "Taken by default" keeps an ask the yard took: the
/// last days, so that a person who was away finds each one.
let takenDays = 3

/// What the Decide place reads whole: the yard it is in front of, how
/// many of its loads have applied, and how many asks that named a default
/// have been seen leaving the open list under it (`DecisionsModel.gone`). A
/// change of any is the reason to read, so a yard change, a reload and a
/// default the yard took share the one trigger path and its dedupe.
struct DecisionsReading: Equatable, Sendable {
    var yard: String
    var generation: Int
    var gone: Int = 0
}

@MainActor
@Observable
final class DecisionsModel {
    private let records: Records
    private let mailroom: Mailroom
    private let nav: Nav
    private let now: @Sendable () -> Date
    private let zone: @Sendable () -> TimeZone
    /// The labels of every option of the asks the yard will take the default
    /// of, as their beads said them: the open queue carries the numbers
    /// alone. An ask's options are written once, so a label kept stays true.
    private var optionLabels: [DecisionRoute: [String]] = [:]
    /// The open asks that name a default, in every yard's board, as the last
    /// board change left them (`boardChanged`): one that is here and that the
    /// board's open list no longer holds is one the yard took, or another
    /// client decided, since the history was last read.
    private var seenDefaulting: Set<DecisionRoute> = []
    /// How many times an ask that named a default was seen leaving the open
    /// list with the place in front and the history not holding it: part of
    /// `reading`, so that the place's one trigger reads the whole queue once
    /// more and the ask's row moves to "Taken by default" at once, not at the
    /// next whole read (footplate-ios-kddj).
    private(set) var gone = 0
    /// The list's history row is open (`toggleDecided`); shut again when the
    /// place leaves the front, so it is shut each time the place comes back,
    /// and as it was while a card is pushed over the list and left.
    private var decidedOpen = false
    /// The yard the records had selected at their last change.
    private var selectedYard: String?

    init(
        records: Records,
        mailroom: Mailroom,
        nav: Nav,
        now: @escaping @Sendable () -> Date = { Date() },
        zone: @escaping @Sendable () -> TimeZone = { .current }
    ) {
        self.records = records
        self.mailroom = mailroom
        self.nav = nav
        self.now = now
        self.zone = zone
        seenDefaulting = openDefaults()
        selectedYard = records.kept.selected
        _ = mailroom.observeBoards { [weak self] in
            self?.boardChanged()
        }
        _ = records.observe { [weak self] kept in
            self?.selectionChanged(kept.selected)
        }
        _ = nav.observePlace { [weak self] place in
            if place != .decide { self?.endVisit() }
        }
    }

    /// Opens the history under its row, or shuts it.
    func toggleDecided() {
        decidedOpen.toggle()
    }

    /// The records moved. What the place kept for the yard before is none of
    /// another's.
    private func selectionChanged(_ yard: String?) {
        guard yard != selectedYard else { return }
        selectedYard = yard
        endVisit()
    }

    /// The place left the front, or another yard stands in it: the history is
    /// folded, and the line of the last decision goes.
    private func endVisit() {
        decidedOpen = false
        mailroom.justDecided = nil
    }

    var state: DecisionsState {
        decisions(yard: records.kept.selected, board: records.kept.selected.flatMap { mailroom.boards[$0] })
    }

    /// The asks of the selected yard the yard will take the default of whose
    /// beads have not been read for the labels of their options: a change of
    /// it is the reason to read them (`readLabels`).
    var unlabelled: [DecisionRoute] {
        guard let yard = records.kept.selected, let board = mailroom.boards[yard] else { return [] }
        return board.open
            .filter { !$0.waitsOnPerson }
            .map { DecisionRoute(yard: yard, bead: $0.bead, ask: $0.ask) }
            .filter { optionLabels[$0] == nil }
    }

    /// Reads the bead of each ask in `unlabelled`, once, so its row can say
    /// `takes 2 · Let it go` and not the number alone. A bead that cannot be
    /// read leaves its row as it is, and is asked for again the next time
    /// the list is in front.
    func readLabels() async {
        for route in unlabelled {
            guard !Task.isCancelled, let followed = mailroom.followed(route.yard) else { return }
            guard let bead = try? await followed.bead(route.bead),
                  let ask = bead.asks.first(where: { $0.ask == route.ask })
            else { continue }
            optionLabels[route] = ask.options.map(\.label)
        }
    }

    /// The yard whose whole queue the place reads, how many of its loads
    /// have applied and how many defaults were seen leaving its open list:
    /// the selected one, while Decide is the place in front and the yard has
    /// a board to put the history on. A change of it is the reason to read:
    /// the place appearing, the selected yard changing under it, the yard's
    /// first board arriving while it is in front, the yard reloading under it
    /// (one whole read per foreground with Decide in front, the same order as
    /// the appear trigger), or an ask that named a default leaving the open
    /// list under it. A card pushed over the list changes none, so coming back
    /// from it reads nothing.
    var reading: DecisionsReading? {
        guard nav.place == .decide, let yard = records.kept.selected, mailroom.boards[yard] != nil else { return nil }
        return DecisionsReading(yard: yard, generation: mailroom.loadGeneration(of: yard), gone: gone)
    }

    /// A board moved. An ask that named a default and is gone from the open
    /// list while the place is in front was taken by the yard, or decided
    /// elsewhere, and is in no group until the history says what became of
    /// it: `gone` moves, so the place reads the whole queue once (as an open
    /// card does where its ask leaves, `DecisionModel.boardChanged`). Not
    /// counted: an ask the open list still holds (one that lost its default
    /// is a plain wait), the card on top of Decide's stack (its own model reads
    /// the history), and one the history already holds (a whole read moved both
    /// halves at once, so the ask is placed). Asks gone while the place is
    /// elsewhere need no count: its appearing reads.
    private func boardChanged() {
        let before = seenDefaulting
        seenDefaulting = openDefaults()
        let departed = before.subtracting(seenDefaulting)
        guard !departed.isEmpty, let yard = reading?.yard, let board = mailroom.boards[yard] else { return }
        let card = nav.decidePath.last
        let unplaced = departed.contains { route in
            route.yard == yard
                && route != card
                && !board.open.contains { $0.bead == route.bead && $0.ask == route.ask }
                && !board.decided.contains { $0.bead == route.bead && $0.ask == route.ask }
        }
        if unplaced { gone += 1 }
    }

    /// The routes of the open asks that name a default, in every yard's board.
    private func openDefaults() -> Set<DecisionRoute> {
        var routes: Set<DecisionRoute> = []
        for (yard, board) in mailroom.boards {
            for ask in board.open where !ask.waitsOnPerson {
                routes.insert(DecisionRoute(yard: yard, bead: ask.bead, ask: ask.ask))
            }
        }
        return routes
    }

    /// Reads the whole queue of the yard the place is in front of, the
    /// decided history with the open asks.
    func read() async {
        guard let yard = reading?.yard else { return }
        await mailroom.fetchWhole(yard)
    }

    /// Opens one decision's card, pushed onto the decide stack.
    func open(_ card: Card) {
        guard let yard = records.kept.selected else { return }
        nav.openDecision(yard: yard, bead: card.bead, ask: card.ask)
    }

    /// Opens the card of a row of either quiet group.
    func open(_ row: DefaultRow) {
        guard let yard = records.kept.selected else { return }
        nav.openDecision(yard: yard, bead: row.bead, ask: row.ask)
    }

    /// Opens the card of a line under `Decided`, or of the one kept in sight
    /// under its shut row.
    func open(_ line: DecidedLine) {
        guard let yard = records.kept.selected else { return }
        nav.openDecision(yard: yard, bead: line.bead, ask: line.ask)
    }

    private func decisions(yard: String?, board: Board?) -> DecisionsState {
        guard let yard, let board else { return DecisionsState() }
        let now = now()
        let zone = zone()
        let decided = board.decided.map {
            DecidedLine(bead: $0.bead, ask: $0.ask, question: $0.question, what: became($0, now: now, zone: zone))
        }
        return DecisionsState(
            open: decideOrder(board.waitingAsks).map { card($0, now: now) },
            defaulting: defaultingRows(board.open, yard: yard, now: now, zone: zone),
            defaulted: defaultedRows(board.decided, now: now, zone: zone),
            decided: decided,
            decidedOpen: decidedOpen,
            justDecided: mailroom.justDecided.flatMap { last in
                last.yard == yard ? decided.first { $0.bead == last.bead && $0.ask == last.ask } : nil
            }
        )
    }

    /// The open asks that name a default the yard will take, the soonest
    /// first (an ask whose time cannot be read last, then by bead and ask),
    /// each at the time it is taken.
    private func defaultingRows(_ open: [OpenAsk], yard: String, now: Date, zone: TimeZone) -> [DefaultRow] {
        open.filter { !$0.waitsOnPerson }
            .sorted { (moment($0.defaultAt), $0.bead, $0.ask) < (moment($1.defaultAt), $1.bead, $1.ask) }
            .map { ask in
                let labels = optionLabels[DecisionRoute(yard: yard, bead: ask.bead, ask: ask.ask)] ?? []
                return DefaultRow(
                    bead: ask.bead, ask: ask.ask, question: rowQuestion(ask.question),
                    what: "takes " + pickText(ask.default, labels: pickLabels(ask.default, among: labels)),
                    when: dayClock(ask.defaultAt, now: now, zone: zone)
                )
            }
    }
}

/// The asks that wait on the person in the order Decide stands them, as the
/// desktop's `decide_cards` does: the beads by their newest ask, newest first,
/// and each bead's own asks in the order they were asked, so that what came in
/// last is at the top and a bead still opens on its first card. The yard
/// serves them oldest first, and `Board.open` keeps that, for what counts
/// them or tells of them.
func decideOrder(_ asks: [OpenAsk]) -> [OpenAsk] {
    var beads: [String] = []
    for ask in asks.reversed() where !beads.contains(ask.bead) {
        beads.append(ask.bead)
    }
    return beads.flatMap { bead in asks.filter { $0.bead == bead } }
}

/// A time the yard gave as a moment to order by; one that cannot be read
/// stands last.
private func moment(_ at: String) -> Double {
    parseInstant(at)?.timeIntervalSince1970 ?? .infinity
}

/// The asks the yard took by default in the last `takenDays`, newest first by
/// the time each was taken (`answered_at`, which the yard says on the row
/// alone). A row whose answer a person has since replaced has no
/// `by_default` any more, and is none of them.
func defaultedRows(_ decided: [DecidedAsk], now: Date, zone: TimeZone) -> [DefaultRow] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    guard let cutoff = calendar.date(byAdding: .day, value: -takenDays, to: now) else { return [] }
    return decided.enumerated()
        .compactMap { index, ask -> (at: Date, index: Int, ask: DecidedAsk)? in
            guard ask.byDefault, let at = parseInstant(ask.answeredAt), at >= cutoff else { return nil }
            return (at, index, ask)
        }
        .sorted { $0.at != $1.at ? $0.at > $1.at : $0.index < $1.index }
        .map { taken in
            let ask = taken.ask
            let picks = ask.picks.isEmpty ? (ask.option > 0 ? [ask.option] : []) : ask.picks
            let labels = ask.pickLabels.isEmpty ? (ask.optionLabel.isEmpty ? [] : [ask.optionLabel]) : ask.pickLabels
            return DefaultRow(
                bead: ask.bead, ask: ask.ask, question: rowQuestion(ask.question),
                what: "took " + pickText(picks, labels: labels.map(oneLine)),
                when: (waited(ask.answeredAt, now: now).map { "\($0) ago" }) ?? ""
            )
        }
}

/// A question as a row of a list says it: its first line.
private func rowQuestion(_ question: String) -> String {
    let line = questionLine(question)
    return line.isEmpty ? question : line
}

/// An open ask as its card on the list.
func card(_ ask: OpenAsk, now: Date) -> Card {
    Card(
        bead: ask.bead,
        ask: ask.ask,
        title: ask.beadTitle.isEmpty ? ask.bead : ask.beadTitle,
        question: ask.question,
        meta: [ask.asker.isEmpty ? nil : ask.asker, waited(ask.since, now: now)].compactMap { $0 }.joined(separator: " · "),
        weighty: ask.weight.map(weightLine)
    )
}

/// One class of a weighty card's weight, as `yardr bead ask` prints it.
func weightLine(_ weight: AskWeight) -> String {
    "WEIGHTY · \(weight.kind): \(weight.line)"
}

/// How long an ask has waited, from its `since` to now: `5 min`, `2 h`,
/// `1 day`, `3 days`. A wait under a minute reads a minute; a time the
/// yard wrote that cannot be read says nothing.
func waited(_ since: String, now: Date) -> String? {
    guard let then = parseInstant(since) else { return nil }
    let minutes = max(1, Int(now.timeIntervalSince(then)) / 60)
    switch minutes {
    case ..<60: return "\(minutes) min"
    case ..<(24 * 60): return "\(minutes / 60) h"
    case ..<(48 * 60): return "1 day"
    default: return "\(minutes / (24 * 60)) days"
    }
}

/// How long an ask has waited as the preview under a letter says it, in
/// the desktop's words (`waits`): `now`, `5m`, `2h`, `3d`. A time the yard
/// wrote that cannot be read says nothing. The cards keep `waited`'s.
func waits(_ since: String, now: Date) -> String {
    guard let then = parseInstant(since) else { return "" }
    // In whole seconds each, as the desktop's timestamps are.
    let seconds = Int(now.timeIntervalSince1970.rounded(.down)) - Int(then.timeIntervalSince1970.rounded(.down))
    let minutes = seconds / 60
    switch minutes {
    case ..<1: return "now"
    case ..<60: return "\(minutes)m"
    case ..<(24 * 60): return "\(minutes / 60)h"
    default: return "\(minutes / (24 * 60))d"
    }
}

/// What became of an ask open no more, in one line.
func became(_ ask: DecidedAsk, now: Date, zone: TimeZone) -> String {
    switch ask.state {
    case "answered":
        if ask.picks.count > 1 {
            return "answered: \(pickText(ask.picks, labels: ask.pickLabels.map(oneLine)))"
        }
        if ask.option == 0, !ask.words.isEmpty { return "answered: \(ask.words)" }
        if !ask.optionLabel.isEmpty { return "answered: \(ask.optionLabel)" }
        return "answered"
    case "put aside":
        let until = stamp(ask.returnAt, now: now, zone: zone)
        return until.isEmpty ? "put aside" : "put aside until \(until)"
    case "declined":
        return "declined"
    case "taken back":
        return ask.by.isEmpty ? "taken back" : "taken back by \(ask.by)"
    default:
        return ask.state
    }
}

/// What became of a bead's ask that is open no more, in the same line
/// `became(_:now:zone:)` produces from the queue's decided row.
func became(_ ask: BeadAsk, now: Date, zone: TimeZone) -> String {
    switch ask.state {
    case "answered":
        let picks = standingPicks(ask)
        let labels = pickLabels(picks, among: ask.options.map(\.label))
        if picks.count > 1 {
            return "answered: \(pickText(picks, labels: labels))"
        }
        if ask.option == 0, !ask.words.isEmpty { return "answered: \(ask.words)" }
        if let first = labels.first { return "answered: \(first)" }
        return "answered"
    case "put aside":
        let until = stamp(ask.returnAt, now: now, zone: zone)
        return until.isEmpty ? "put aside" : "put aside until \(until)"
    case "declined":
        return "declined"
    case "taken back":
        return ask.by.isEmpty ? "taken back" : "taken back by \(ask.by)"
    default:
        return ask.state
    }
}

/// What a card says where the bead is closed and the yard took the ask's
/// default: a pick on a closed bead is refused, so the default stands.
let defaultStands = "The bead is closed, so the default stands."

/// The yard's refusal of a pick on an ask that names a default, once its bead
/// is closed (`bead <id> is closed: the default stands`). The yard's own
/// `Bead` answer does not say a bead's status yet (yardr-zkec), so this is
/// how a Change is known to be refused for that, as `isNoSuchMethod` knows an
/// old yard: by the words, which carry the bead's id between.
func refusesClosedDefault(_ error: ApiError) -> Bool {
    guard case .refused(_, let message) = error else { return false }
    return message.contains("is closed: the default stands")
}

/// Picks as a card says them: the numbers, then the labels of the options
/// they name, `2 · After Friday`, and `1, 3 · The race; The slow test` for
/// several. The numbers alone where no label is known.
func pickText(_ picks: [Int64], labels: [String]) -> String {
    let numbers = picks.map(String.init).joined(separator: ", ")
    return labels.isEmpty ? numbers : "\(numbers) · \(labels.joined(separator: "; "))"
}

/// The labels of the options `picks` name among an ask's option labels, in
/// the order of `picks` and each on one line. A number the ask has no option
/// for names none.
func pickLabels(_ picks: [Int64], among labels: [String]) -> [String] {
    picks.compactMap { $0 >= 1 && $0 <= labels.count ? oneLine(labels[Int($0) - 1]) : nil }
}

/// A yard's short field where one line stands for it: its line breaks are
/// spaces, as a card says an option in a line.
func oneLine(_ text: String) -> String {
    plain(text)
        .split(whereSeparator: \.isNewline)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
        .joined(separator: " ")
}

/// The options the answer that stands picked, in card order: every pick where
/// there are several, else the one. A number the ask has no option for is
/// left out.
func standingPicks(_ ask: BeadAsk) -> [Int64] {
    let picks = ask.picks.isEmpty ? (ask.option > 0 ? [ask.option] : []) : ask.picks
    return picks.filter { $0 >= 1 && $0 <= Int64(ask.options.count) }
}

/// What an open card says of its ask's default, over the answer:
/// `No answer by Tue 9 Dec 15:04: takes 2 · After Friday`. Nil where the ask
/// names none, and where the time the yard gave cannot be read.
func defaultLine(_ ask: BeadAsk, now: Date, zone: TimeZone) -> String? {
    defaultLine(picks: ask.default, at: ask.defaultAt, among: ask.options.map(\.label), now: now, zone: zone)
}

/// The same line from the pieces an ask carries, for where the options'
/// labels are not read: the open queue names the picks and the time alone, so
/// a letter's preview of such an ask says `No answer by 15:04: takes 2`, the
/// numbers alone as the Decide row does until its labels arrive.
func defaultLine(picks: [Int64], at: String, among labels: [String], now: Date, zone: TimeZone) -> String? {
    let by = dayClock(at, now: now, zone: zone)
    guard !picks.isEmpty, !by.isEmpty else { return nil }
    return "No answer by \(by): takes \(pickText(picks, labels: pickLabels(picks, among: labels)))"
}

/// What a card the yard took by default says in place of its answer:
/// `Taken by default at 15:04: 2 · After Friday`, the time being the answer's
/// own (`answered_at`), which is later than the ask's where the yard was not
/// running at it. Said without the time where the yard gave none.
func takenLine(_ ask: BeadAsk, now: Date, zone: TimeZone) -> String {
    var line = "Taken by default"
    let at = dayClock(ask.answeredAt, now: now, zone: zone)
    if !at.isEmpty { line += " at \(at)" }
    let picks = standingPicks(ask)
    if !picks.isEmpty {
        line += ": " + pickText(picks, labels: pickLabels(picks, among: ask.options.map(\.label)))
    }
    return line
}

/// The same line from a decided queue row, before its bead is read.
func takenLine(_ ask: DecidedAsk, now: Date, zone: TimeZone) -> String {
    var line = "Taken by default"
    let at = dayClock(ask.answeredAt, now: now, zone: zone)
    if !at.isEmpty { line += " at \(at)" }
    let picks = ask.picks.isEmpty ? (ask.option > 0 ? [ask.option] : []) : ask.picks
    let labels = ask.pickLabels.isEmpty ? (ask.optionLabel.isEmpty ? [] : [ask.optionLabel]) : ask.pickLabels
    if !picks.isEmpty {
        line += ": " + pickText(picks, labels: labels.map(oneLine))
    }
    return line
}

/// The one name a login's input is asked for (`loginInputName` in yardr).
let loginInputName = "INPUT"

/// Whether the card is the daemon's ask for the one-time code a harness's
/// sign-in page gave (`AskSecret.OperatorLoginInput` in yardr), a `login`
/// asked for the one name `INPUT` with no source, hook, harness, user,
/// crew member or `as` beside it: the one secret the phone gives on a
/// plain channel. An API key (`harness`), a source's credential, a hook's
/// secret, a user's own address or credential and the code of a user's
/// own login (`as`) are not it: on a plain channel the yard refuses each
/// of them down the link, after the edge has seen the value, so the phone
/// asks for none; on a sealed one the phone offers every secret.
func givesLoginCode(_ secret: Secret?) -> Bool {
    guard let secret else { return false }
    return !secret.login.isEmpty
        && secret.env == [loginInputName]
        && secret.source.isEmpty
        && secret.hook.isEmpty
        && secret.harness.isEmpty
        && secret.user.isEmpty
        && secret.crew.isEmpty
        && secret.as.isEmpty
}

/// Whether the card offers its secret's fields on the phone, one per name
/// of `env`, behind the weighed gate. The login's code is offered wherever
/// the yard is reached; every other secret only where it is reached sealed,
/// so the edge carries the typed values unread. A secret that names nothing
/// has no field to offer.
func offersSecrets(_ secret: Secret?, sealed: Bool) -> Bool {
    guard let secret, !secret.env.isEmpty else { return false }
    return givesLoginCode(secret) || sealed
}

/// Whether the card is one the phone cannot answer: a secret ask is
/// answered on the yard's machine alone, but for what `offersSecrets`
/// offers on the phone. A run ask is approved on the phone, behind the
/// unlock.
func answeredElsewhere(_ secret: Secret?, sealed: Bool) -> Bool {
    secret != nil && !offersSecrets(secret, sealed: sealed)
}

/// The command that answers a secret card the phone does not offer on
/// the yard's machine: on a plain channel a secret never crosses the
/// edge but a login's one-time code, and is never typed on the phone
/// otherwise.
func secretCommand(bead: String, ask: Int64) -> String {
    "yardr bead answer \(bead) \(ask) --secret"
}

/// The command that approves a run card on the yard's machine, with a
/// `--value` for each value the card asks for in the clear.
func approveCommand(bead: String, ask: Int64, run: Run?) -> String {
    var command = "yardr bead answer \(bead) \(ask) --approve"
    for name in run?.ask ?? [] {
        command += " --value \(name)=<value>"
    }
    return command
}

/// The command that picks `option` on the yard's machine, with the
/// words beside it where the person wrote any.
func pickCommand(bead: String, ask: Int64, option: Int64) -> String {
    "yardr bead answer \(bead) \(ask) \(option) [words]"
}

/// The command that picks every option in `picks` on the yard's machine.
func picksCommand(bead: String, ask: Int64, picks: [Int64]) -> String {
    let list = picks.map(String.init).joined(separator: ",")
    return "yardr bead answer \(bead) \(ask) \(list) [words]"
}

/// The command that answers a card on the yard's machine, in place of
/// Pick, Approve or Give: a secret ask the phone does not offer, or one
/// the yard refused — a run approval's, a pick's with its option, or a
/// secrets giving. Nil on a card the phone answers on. `sealed` is whether
/// the yard is reached sealed: a sealed secret is given on the phone until
/// the yard refuses it. The bare `yardr bead answer <bead> <ask>` is never
/// shown: the CLI refuses it without a mode.
func elsewhereCommand(bead: String, ask: BeadAsk, chosen: Int64, picks: [Int64] = [], refused: Bool, sealed: Bool) -> String? {
    if answeredElsewhere(ask.secret, sealed: sealed) {
        return secretCommand(bead: bead, ask: ask.ask)
    }
    guard refused else { return nil }
    if ask.secret != nil {
        return secretCommand(bead: bead, ask: ask.ask)
    }
    if ask.run != nil {
        return approveCommand(bead: bead, ask: ask.ask, run: ask.run)
    }
    if !picks.isEmpty {
        return picksCommand(bead: bead, ask: ask.ask, picks: picks)
    }
    if chosen > 0 {
        return pickCommand(bead: bead, ask: ask.ask, option: chosen)
    }
    return nil
}
