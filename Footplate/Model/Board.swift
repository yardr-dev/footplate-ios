import Foundation
import os

// What one yard's inbox holds, as footplate's model has it, in plain
// functions (after Android's model/Board.kt): read from the state a
// follower loaded, and moved on by each event after it. The Mailroom
// keeps one per followed yard; the screens' models read the rows and
// the letters from it.

/// What an event asks to be read again, since it carries less than
/// what changed.
enum Reread: Hashable, Sendable {
    case crew, notices, asks
}

/// One row of the inbox: a correspondent, or the yard's own.
struct Row: Equatable, Sendable {
    /// Whom the conversation is with; `yardRow` for the yard's row.
    var name: String
    /// The first line of the newest letter or notice, empty when
    /// none is.
    var line: String = ""
    /// When the newest letter came, in meta.
    var time: String = ""
    /// How many letters or notices are unread, or nil when none is.
    var unread: Int? = nil
    /// A crew member's state word under the name, `notes to self` on the
    /// person's own row; nil for anyone else.
    var state: String? = nil
    /// The state word is `waiting on you`, drawn in the accent.
    var waiting: Bool = false

    var isYard: Bool { name == yardRow }

    /// The state word as the Crew list says it: every one but `idle`, which is
    /// the usual and goes unsaid there. The header says it still.
    var listWord: String? { state == "idle" ? nil : state }
}

/// The yard's row: its notices, not a conversation.
let yardRow = "yard"

/// The state word of a crew member who has asked the person something.
let waitingOnYou = "waiting on you"

/// The state word of the person's own row, their conversation with themselves.
let notesToSelf = "notes to self"

/// One group of the Crew list, under its head.
struct CrewGroup: Equatable, Sendable {
    /// The head's words, the desktop chat list's.
    var title: String
    var rows: [Row]
    /// The list draws it behind one row that opens and shuts it, in place of
    /// its head: the linked yards', which stand shut.
    var folds: Bool = false

    /// The unread of its rows together, or nil when none is: what a shut group
    /// says, so that the crew button's dot does not lead to a list that shows
    /// none.
    var unread: Int? {
        let sum = rows.compactMap(\.unread).reduce(0, +)
        return sum > 0 ? sum : nil
    }
}

/// The inbox's rows in the groups the Crew list draws them in, as the
/// desktop's chat list has them (`Footplate::list_chat`): this yard's crew,
/// the linked yards' people and this yard's people, each under its head (the
/// linked yards' behind a row that opens and shuts them, `CrewGroup.folds`),
/// and under the list, on a foot of their own, the person's notes and the
/// yard's row. Within a group the rows come newest letter first, those with
/// no letter after them in the order the crew and the users have them.
struct CrewSections: Equatable, Sendable {
    var crew: [Row] = []
    /// Parties of linked yards, `name@peer`. A row stands once a letter names
    /// its party: the phone does not read the linked yards' rosters.
    var linked: [Row] = []
    /// This yard's users who are no crew member, and any other party a
    /// letter names that holds no `@`, less the person.
    var people: [Row] = []
    /// The person's own conversation: nil where the yard names them no user
    /// and no letter is to themselves.
    var notes: Row? = nil
    /// The yard's row, always last whatever its unread. Nil only in the
    /// sections of a yard not read, which are empty.
    var yard: Row? = nil

    /// The groups the list draws, each under its head; one with no row
    /// stands without it.
    var groups: [CrewGroup] {
        [
            CrewGroup(title: "This yard's crew", rows: crew),
            CrewGroup(title: "Linked yards", rows: linked, folds: true),
            CrewGroup(title: "People", rows: people),
        ].filter { !$0.rows.isEmpty }
    }

    /// The rows under the list: the notes, then the yard's.
    var foot: [Row] { [notes, yard].compactMap { $0 } }

    /// Every row in the order they are drawn.
    var rows: [Row] { crew + linked + people + foot }
}

extension OpenAsk {
    /// Whether the ask waits on the person. One whose `default` and
    /// `default_at` the yard sends is taken by the yard if nobody answers by
    /// then, and the agent that asked goes on with what it takes: it calls no
    /// one, so it is in no number that calls the person, tells of nothing and
    /// is drawn quietly beside the waits. A person may still answer it. An ask
    /// with neither (an older yard's, or one whose default the yard dropped)
    /// is a plain wait.
    var waitsOnPerson: Bool { `default`.isEmpty || defaultAt.isEmpty }
}

struct Board: Equatable, Sendable {
    /// The user every call is made as.
    var me: String
    /// The seq the state was read at.
    var head: Int64
    var crew: [CrewMember] = []
    var users: [String] = []
    /// Every letter known to or from the user, by seq: the inbox's,
    /// then the events'.
    var letters: [Int64: Letter] = [:]
    /// Reactions changed by stream events, including letters only in
    /// a conversation page and not in the inbox.
    var reactionChanges: [Int64: [String: String]] = [:]
    /// The user's unread letters: seq to sender.
    var unread: [Int64: String] = [:]
    /// The unread the person was shown: they count no more, also
    /// while the yard has them unread still.
    var seen: Set<Int64> = []
    /// How far the user's mail is acknowledged.
    var cursor: Int64 = 0
    /// The yard's notices to the user, oldest first.
    var notices: [Notification] = []
    /// How far the notices are acknowledged.
    var noticeCursor: Int64 = 0
    /// The person's open asks, oldest first.
    var open: [OpenAsk] = []
    /// What became of the asks open no more, newest first, as the last
    /// whole read of the queue left it: the Decide place reads the history,
    /// and an open-only answer leaves it as it was.
    var decided: [DecidedAsk] = []
    /// The latest stream event for each bead, so its open card can be
    /// re-read even when the user's ask queue did not change.
    var beadEvents: [String: Int64] = [:]
    /// When each crew member's spell of work began, by name: the `at` of the
    /// `crew_status` event that turned them to working from anything but
    /// working or blocked, a wait at a prompt being part of the spell. None for
    /// a member whose spell began before an event told. Held in memory: a load
    /// says nothing of it, so the Mailroom carries it over to the next board.
    var workingFrom: [String: String] = [:]
    /// The seq of the last event applied.
    var applied: Int64
    /// The yard's switches and whether each stands on, as the yard last said
    /// it, for a device that is the yard's operator's; empty for any other,
    /// whom the yard tells nothing of them and who is offered no row. An
    /// operator's device always has Shell cards, off where its yard sends no
    /// `shell_cards` (one from before the key, or that never set it), as
    /// footplate reads it; any other switch its yard does not tell is not
    /// here, since that yard is from before the switch and refuses it.
    var switches: [SettingSwitch: Bool] = [:]
    /// The device is the yard's operator's.
    var isOperators: Bool { switches[.shellCards] != nil }

    /// Whether `name`'s Screen may be opened from here: a member of this
    /// yard's crew, on the operator's device.
    func opensScreen(of name: String) -> Bool {
        isOperators && crew.contains { $0.name == name }
    }

    init(me: String, head: Int64) {
        self.me = me
        self.head = head
        self.applied = head
    }

    /// Moves the board on by one event of the stream, and says what
    /// is to be read again. An event of a kind the inbox does not know
    /// changes no inbox rows (docs/api.md: a client passes over what
    /// it does not know); its bead sequence can still refresh an open
    /// `Bead` card.
    func apply(_ event: Event) -> (board: Board, rereads: Set<Reread>) {
        if event.seq <= applied { return (self, []) }
        var moved = self
        moved.applied = event.seq
        if !event.bead.isEmpty {
            moved.beadEvents[event.bead] = event.seq
        }
        var rereads: Set<Reread> = []
        if case .object(let notified) = event.data["notified"], notified[me] != nil {
            rereads.insert(.notices)
        }
        let board: Board
        if event.kind == "mail" {
            board = moved.mail(event)
        } else if event.kind == "mail_read", event.text("reader") == me {
            board = moved.read(event.number("through"))
        } else if event.kind == "notifications_read", event.text("reader") == me {
            board = moved.noticesRead(event.number("through"))
        } else if event.kind == "crew_status" {
            let name = event.text("crew")
            let status = event.text("status")
            if let member = moved.crew.first(where: { $0.name == name }) {
                if status == "working", member.status != "working", member.status != "blocked" {
                    moved.workingFrom[name] = event.at
                }
            } else {
                rereads.insert(.crew)
            }
            board = moved.withCrewStatus(name: name, status: status)
        } else if event.kind.hasPrefix("crew_") {
            rereads.insert(.crew)
            board = moved
        } else if event.kind == "noted" {
            rereads.insert(.asks)
            board = moved
        } else if event.kind == "reaction" {
            board = moved.react(event)
        } else if event.kind == "setting_changed", let turned = SettingSwitch(rawValue: event.text("key")), !event.text("value").isEmpty {
            // The switch moved, here or on the yard's machine: the yard
            // tells its value to the operator's devices alone, so there is
            // nothing to move on any other, and no value says nothing.
            if moved.switches[turned] != nil { moved.switches[turned] = turned.isOn(event.text("value")) }
            board = moved
        } else {
            board = moved
        }
        return (board, rereads)
    }

    /// Lets go of the held decided that the board has open. The yard's
    /// queue lists an ask once, open or decided, so one a read found open
    /// that the history still holds (a put-aside ask that came back, an
    /// answer the yard did not take) is held stale, and a whole read would
    /// not list it.
    mutating func dropStaleDecided() {
        decided.removeAll { held in open.contains { $0.bead == held.bead && $0.ask == held.ask } }
    }

    private func withCrewStatus(name: String, status: String) -> Board {
        var copy = self
        copy.crew = crew.map { $0.name == name ? CrewMember(name: $0.name, enabled: $0.enabled, state: $0.state, status: status, loginScreen: $0.loginScreen) : $0 }
        return copy
    }

    /// A letter to or from the user; any other mail is not this
    /// inbox's. Mail to a party of a linked yard has `to_peer`: the
    /// user's own is kept as a letter to `<to>@<to_peer>`, the address
    /// of the conversation with that party, so an open conversation
    /// shows it at once; anyone else's is not this inbox's. A party's
    /// letter back arrives as mail to the user from `<name>@<peer>`.
    /// How far a letter to a linked yard has gone (queued, delivered)
    /// the phone does not say.
    private func mail(_ event: Event) -> Board {
        var to = event.text("to")
        var toMe = false
        let peer = event.text("to_peer")
        if !peer.isEmpty {
            if event.actor != me { return self }
            to = "\(to)@\(peer)"
        } else if to == me, case .bool(let isUser) = event.data["to_user"] {
            toMe = isUser
        }
        if !toMe, event.actor != me { return self }
        let letter = Letter(
            seq: event.seq, at: event.at, from: event.actor, to: to,
            text: event.text("text"), read: false, reactions: [], files: blobRefs(event.data["files"]),
            answered: event.number("answered")
        )
        var copy = self
        copy.letters[event.seq] = letter
        if toMe, event.seq > cursor {
            copy.unread[event.seq] = event.actor
        }
        return copy
    }

    /// A reaction put on a letter, or taken away: the letter's
    /// reactions gain the actor's, or lose them where the emoji is
    /// empty. Per party the last reaction wins; a letter not held
    /// changes nothing, and its read carries them. No reread: the
    /// event says all of what changed.
    private func react(_ event: Event) -> Board {
        let seq = event.number("seq")
        var changes = reactionChanges[seq] ?? [:]
        changes[event.actor] = event.text("emoji")
        var copy = self
        copy.reactionChanges[seq] = changes
        if let letter = letters[seq] {
            var moved = letter
            moved.reactions = withReactionChanges(letter.reactions, changes)
            copy.letters[seq] = moved
        }
        return copy
    }

    /// Applies stream changes over a conversation page's snapshot.
    func reactionsFor(_ letter: Letter) -> [Reaction] {
        withReactionChanges(letter.reactions, reactionChanges[letter.seq] ?? [:])
    }

    /// The user's mail is read through `through`, here or by another
    /// client.
    func read(_ through: Int64) -> Board {
        if through <= cursor { return self }
        var copy = self
        copy.cursor = through
        copy.unread = unread.filter { $0.key > through }
        copy.seen = seen.filter { $0 > through }
        copy.letters = Dictionary(uniqueKeysWithValues: letters.map { (seq, letter) in
            if seq <= through, letter.to == me {
                var read = letter
                read.read = true
                return (seq, read)
            }
            return (seq, letter)
        })
        return copy
    }

    func noticesRead(_ through: Int64) -> Board {
        if through <= noticeCursor { return self }
        var copy = self
        copy.noticeCursor = through
        copy.notices = notices.map {
            if $0.seq <= through {
                var read = $0
                read.read = true
                return read
            }
            return $0
        }
        return copy
    }

    /// The notices read again: what is read stays read.
    func notices(_ fresh: [Notification]) -> Board {
        var copy = self
        copy.notices = fresh.map {
            if $0.seq <= noticeCursor {
                var read = $0
                read.read = true
                return read
            }
            return $0
        }
        return copy
    }

    /// The person was shown these letters: their unread count no more.
    func shown(_ seqs: Set<Int64>) -> Board {
        var copy = self
        copy.seen.formUnion(unread.keys.filter { seqs.contains($0) })
        return copy
    }

    /// Where the acknowledgement may go: through the newest letter
    /// shown, but not past an unread letter that was not, since one
    /// position stands for every sender and would mark that one read
    /// unseen. Never behind `cursor`.
    func ackThrough() -> Int64 {
        guard let shown = seen.max() else { return cursor }
        let unseen = unread.keys.filter { !seen.contains($0) }.min()
        let through = unseen.map { min(shown, $0 - 1) } ?? shown
        return max(cursor, through)
    }

    /// The newest notice, the one the yard's row acknowledges through.
    var newestNotice: Int64 {
        notices.map(\.seq).max() ?? 0
    }

    /// How many of `party`'s letters the person has not been shown.
    func unreadOf(_ party: String) -> Int {
        unread.count { (seq, from) in from == party && !seen.contains(seq) }
    }

    /// The letters of the conversation with `party`, oldest first.
    func lettersWith(_ party: String) -> [Letter] {
        letters.values.filter { partyOf($0) == party }.sorted { $0.seq < $1.seq }
    }

    /// Whom a letter's conversation is with: the other party, or the
    /// user for a note to self.
    func partyOf(_ letter: Letter) -> String {
        letter.from == me ? letter.to : letter.from
    }

    /// The open asks that wait on the person: the ones that call them, and
    /// the ones every count of waiting is made of.
    var waitingAsks: [OpenAsk] { open.filter(\.waitsOnPerson) }

    /// A crew member's state word, `waiting on you` where they asked
    /// the person something that waits; nil for anyone who is no crew
    /// member. An ask the yard will take the default of is no wait: its asker
    /// has gone on.
    func stateOf(_ name: String) -> String? {
        guard let member = crew.first(where: { $0.name == name }) else { return nil }
        if waitingAsks.contains(where: { $0.asker == name }) { return waitingOnYou }
        return stateWord(member)
    }

    /// The inbox's rows in the groups the Crew list draws: one per
    /// correspondent, under the first group that fits it. A name in `crew` is
    /// crew; the person's own is the notes; a party named `name@peer` of a
    /// linked yard is linked; any other is a person. Within a group the
    /// newest letter comes first, those with no letter after them in the
    /// order the crew and the users have them. The yard's row is last
    /// whatever its unread notices, which its row says.
    func sections(stamp: (String) -> String) -> CrewSections {
        var names: [String] = []
        func add(_ name: String) {
            if !names.contains(name) { names.append(name) }
        }
        for member in crew { add(member.name) }
        for user in users { add(user) }
        for letter in letters.values.sorted(by: { $0.seq < $1.seq }) { add(partyOf(letter)) }
        var newest: [String: Letter] = [:]
        for letter in letters.values {
            let party = partyOf(letter)
            if newest[party].map({ letter.seq > $0.seq }) ?? true {
                newest[party] = letter
            }
        }
        let ordered = names.enumerated().map { (index, name) -> (index: Int, row: Row) in
            let letter = newest[name]
            let state = stateOf(name)
            let count = unreadOf(name)
            return (index, Row(
                name: name,
                line: letter.map { firstLine($0.text, $0.files.count) } ?? "",
                time: letter.map { stamp($0.at) } ?? "",
                unread: count > 0 ? count : nil,
                state: state,
                waiting: state == waitingOnYou
            ))
        }.sorted { a, b in
            let aSeq = newest[a.row.name]?.seq ?? 0
            let bSeq = newest[b.row.name]?.seq ?? 0
            if aSeq != bSeq { return aSeq > bSeq }
            return a.index < b.index
        }.map(\.row)
        let crewNames = Set(crew.map(\.name))
        var sections = CrewSections()
        for var row in ordered {
            if crewNames.contains(row.name) {
                sections.crew.append(row)
            } else if row.name == me {
                row.state = notesToSelf
                sections.notes = row
            } else if row.name.contains("@") {
                sections.linked.append(row)
            } else {
                sections.people.append(row)
            }
        }
        let notice = notices.max { $0.seq < $1.seq }
        let unreadNotices = notices.count { !$0.read && $0.seq > noticeCursor }
        sections.yard = Row(
            name: yardRow,
            line: notice.map { firstLine($0.text, 0) } ?? "",
            time: notice.map { stamp($0.at) } ?? "",
            unread: unreadNotices > 0 ? unreadNotices : nil
        )
        return sections
    }

    /// The board of a state just read: the inbox's letters, unread
    /// those the yard has unread, and nothing applied past the head.
    static func of(_ loaded: Loaded) -> Board {
        let me = loaded.me.user
        let cursor = loaded.user.cursor
        var board = Board(me: me, head: loaded.head)
        board.crew = loaded.crew
        board.users = loaded.users.map(\.name)
        board.letters = Dictionary(uniqueKeysWithValues: loaded.inbox.mail.map { ($0.seq, $0) })
        board.unread = Dictionary(uniqueKeysWithValues: loaded.inbox.mail.filter { !$0.read && $0.seq > cursor }.map { ($0.seq, $0.from) })
        board.cursor = cursor
        board.noticeCursor = loaded.user.notificationCursor
        board.open = loaded.asks.open
        // None where the load read the open asks alone: the history is
        // unread, and the Mailroom keeps what it held of it.
        board.decided = loaded.asks.decided ?? []
        if loaded.isOperators {
            for one in SettingSwitch.allCases {
                let value = loaded.settings.value(of: one)
                if one == .shellCards || !value.isEmpty { board.switches[one] = one.isOn(value) }
            }
        }
        return board.notices(loaded.notifications.notifications)
    }
}

private func withReactionChanges(_ reactions: [Reaction], _ changes: [String: String]) -> [Reaction] {
    if changes.isEmpty { return reactions }
    var byParty: [String: Reaction] = [:]
    for reaction in reactions { byParty[reaction.from] = reaction }
    for (party, emoji) in changes {
        if emoji.isEmpty {
            byParty.removeValue(forKey: party)
        } else {
            byParty[party] = Reaction(from: party, emoji: emoji)
        }
    }
    return byParty.values.sorted { $0.from < $1.from }
}

/// The files of a mail event's data, as the wire has them.
func blobRefs(_ value: JSONValue?) -> [BlobRef] {
    guard case .array(let items) = value else { return [] }
    return items.map { item in
        guard case .object(let fields) = item else { return BlobRef() }
        return BlobRef(
            hash: fields["hash"]?.text ?? "",
            kind: fields["type"]?.text ?? "",
            bytes: fields["bytes"]?.number ?? 0,
            name: fields["name"]?.text ?? "",
            pageKind: fields["page_kind"]?.text ?? ""
        )
    }
}

/// A crew member's state in a word, as footplate's `state_of` says it.
func stateWord(_ member: CrewMember) -> String {
    if member.state == "failed" { return "failed to start" }
    if member.state == "running", member.loginScreen { return "not logged in" }
    if member.state == "running" {
        switch member.status {
        case "working": return "working"
        case "idle": return "idle"
        case "blocked": return "blocked"
        default: return "running"
        }
    }
    return "not running"
}

/// A letter's first line, for a row; a letter of files alone says how
/// many.
func firstLine(_ text: String, _ files: Int) -> String {
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { return trimmed }
    }
    return filesWords(files) ?? ""
}

/// What a letter's files are called on the phone, which shows none.
func filesWords(_ files: Int) -> String? {
    switch files {
    case 0: return nil
    case 1: return "1 file"
    default: return "\(files) files"
    }
}

/// When a letter came, in meta: the time on the day it is, else the
/// day and the month, and the year where it is another. A time the
/// yard wrote that cannot be read says nothing.
func stamp(_ at: String, now: Date, zone: TimeZone) -> String {
    stamp(parseInstant(at), now: now, zone: zone)
}

/// Stamps an instant already read by a conversation's cache.
func stamp(_ instant: Date?, now: Date, zone: TimeZone) -> String {
    guard let instant else { return "" }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let formatter: DateFormatter
    if calendar.isDate(instant, inSameDayAs: now) {
        formatter = stampTimeFormatter
    } else if calendar.component(.year, from: instant) == calendar.component(.year, from: now) {
        formatter = stampDayFormatter
    } else {
        formatter = stampYearFormatter
    }
    formatter.timeZone = zone
    return formatter.string(from: instant)
}

/// The day of a time, for what ends on one: `9 Dec`, today's too, and the
/// year where it is another than `now`'s. A time the yard wrote that cannot be
/// read says nothing.
func dayOf(_ at: String, now: Date, zone: TimeZone) -> String {
    guard let instant = parseInstant(at) else { return "" }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let sameYear = calendar.component(.year, from: instant) == calendar.component(.year, from: now)
    let formatter = sameYear ? stampDayFormatter : stampYearFormatter
    formatter.timeZone = zone
    return formatter.string(from: instant)
}

/// A time as a person reads it on the day of `now`, as the yard's own clock
/// says it: `15:04`, and with the day for a time that is not today, `Tue 9
/// Dec 15:04`. Both are in `zone`. A time the yard wrote that cannot be read
/// says nothing.
func dayClock(_ at: String, now: Date, zone: TimeZone) -> String {
    guard let instant = parseInstant(at) else { return "" }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let formatter = calendar.isDate(instant, inSameDayAs: now) ? stampTimeFormatter : stampDayClockFormatter
    formatter.timeZone = zone
    return formatter.string(from: instant)
}

/// An RFC 3339 time as the yard writes it, or nil where it is none.
func parseInstant(_ text: String) -> Date? {
    instantFormatterLock.withLock { _ in
        instantWithFraction.date(from: text) ?? instantPlain.date(from: text)
    }
}

// The formatters above stand for the app (footplate-ios-g0jx): making
// one costs more than the reading it does — measured on the simulator
// at about 0.2 ms of a 0.22 ms stamp — and a conversation's state
// reads a stamp per letter on every access, so at a few hundred
// letters the making, not the reading, was the state's whole cost.
// Every caller is a screen model or the Mailroom, all on the main
// actor, so a formatter is never inside two readings at once; the
// zone is set per reading for the same reason, and the two ISO8601
// formatters are `nonisolated(unsafe)` and are used only under
// `parseInstant`'s lock.
private func stampFormatter(_ pattern: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = pattern
    return formatter
}

private let stampTimeFormatter = stampFormatter("HH:mm")
private let stampDayFormatter = stampFormatter("d MMM")
private let stampYearFormatter = stampFormatter("d MMM yyyy")
private let stampDayClockFormatter = stampFormatter("EEE d MMM HH:mm")

nonisolated(unsafe) private let instantWithFraction: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
}()

nonisolated(unsafe) private let instantPlain: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter
}()

private let instantFormatterLock = OSAllocatedUnfairLock(initialState: ())
