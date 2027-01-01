import Foundation

// Telling a person of what arrives while the screen does not show it: a
// notification for mail to them and for a new decision, while the app is
// open (design 3.5), as footplate's notify has it. The rules are plain
// functions, tested on the simulator: what arrived (`arrived`), what of
// it is told of (`wanted`), and that a burst is one notification
// (`Burst`). How one is shown is the system's (Show.swift).

/// What a notification tells of: mail to the person, or a new decision.
/// A notice of the yard is not told of: it shows on the yard's row.
enum Kind: Equatable, Sendable {
    case mail, decision
}

/// Where a notification leads, in its yard.
enum Target: Equatable, Sendable {
    /// The conversation with `with`.
    case conversation(with: String)
    /// The ask `ask` on `bead`.
    case decision(bead: String, ask: Int64)
}

/// One arrival: mail to the person, or a new open ask. `yard` is the
/// yard's name at the edge, empty for the account's own; the title it
/// is shown under is resolved where the notification is made, so a tap
/// still finds the yard by its name.
struct News: Equatable, Sendable {
    var yard: String
    /// A mail's sender, an ask's asker.
    var from: String
    /// The mail's text, the ask's question.
    var text: String
    /// The row it belongs to, which says its kind.
    var target: Target

    var kind: Kind {
        switch target {
        case .conversation: return .mail
        case .decision: return .decision
        }
    }
}

/// What the screen shows, as far as a notification cares: the open
/// conversation, the decisions list of one yard, or anything else.
enum ScreenShown: Equatable, Sendable {
    case conversation(yard: String, with: String)
    case decisions(yard: String)
    case decision(yard: String, bead: String, ask: Int64)
    case elsewhere
}

/// What the tabs show over the yard named `selected`: Chat's conversation, a
/// pushed decision, the decide place's list of the selected yard's asks, or
/// anything else. `chat` is the conversation Chat stands on, nil while the
/// yard is not read and none was opened; it names its own yard, which is the
/// selected one's, a tap having selected it.
func shownOf(place: Place, chat: ConversationRoute?, decidePath: [DecisionRoute], selected: String?) -> ScreenShown {
    if place == .chat, let route = chat {
        return .conversation(yard: route.yard, with: route.with)
    }
    if place == .decide, let route = decidePath.last {
        return .decision(yard: route.yard, bead: route.bead, ask: route.ask)
    }
    if place == .decide, let selected {
        return .decisions(yard: selected)
    }
    return .elsewhere
}

/// Whether `target` of `yard` is what `shown` has on the screen: the
/// open conversation, or for an ask the decisions list or its card. A
/// row of a yard that is not shown is never on the screen.
func onScreen(yard: String, target: Target, shown: ScreenShown) -> Bool {
    switch target {
    case .conversation(let with):
        return shown == .conversation(yard: yard, with: with)
    case .decision(let bead, let ask):
        return shown == .decisions(yard: yard)
            || shown == .decision(yard: yard, bead: bead, ask: ask)
    }
}

/// Whether `news` is told of with `shown` on the screen: mail to the
/// person and a new open ask are, but neither when it arrives on the
/// screen being shown.
func wanted(_ news: News, shown: ScreenShown) -> Bool {
    !onScreen(yard: news.yard, target: news.target, shown: shown)
}

/// What `after` brings that `before` had not: the mail to the person
/// oldest first, then the newly open asks in the order the queue lists
/// them. A yard read for the first time (`before` nil) brings nothing:
/// what it holds was there before the app opened, and footplate's load
/// tells of nothing either. The person's own letters, letters read
/// already, and an ask open again after anything but being put aside
/// (an answer the yard did not take) are none of them news. Nor is an ask
/// the yard will take the default of: it is no wait and the yard tells nobody
/// of it, so only the asks that wait are read, on both sides, and one whose
/// default the yard drops arrives as the plain wait it has become.
func arrived(yard: String, before: Board?, after: Board) -> [News] {
    guard let before else { return [] }
    let mail = after.letters.values
        .filter { $0.seq > before.cursor && before.letters[$0.seq] == nil && $0.to == after.me && $0.from != after.me }
        .sorted { $0.seq < $1.seq }
        .map { News(yard: yard, from: $0.from, text: $0.text, target: .conversation(with: after.partyOf($0))) }
    let asks = after.waitingAsks
        .filter { ask in !before.waitingAsks.contains { $0.bead == ask.bead && $0.ask == ask.ask } }
        .filter { ask in !before.decided.contains { $0.bead == ask.bead && $0.ask == ask.ask && $0.state != "put aside" } }
        .map { News(yard: yard, from: $0.asker, text: $0.question, target: .decision(bead: $0.bead, ask: $0.ask)) }
    return mail + asks
}

/// The thread a telling groups under: its yard and its row — the
/// conversation for mail, the card for a decision. The extension
/// threads a rewritten wake the same way, so these stand with the
/// rules, not with the system's showing of them.
func threadOf(_ telling: Telling) -> String {
    switch telling.target {
    case .conversation(let with):
        return "mail/\(telling.yard)/\(with)"
    case .decision(let bead, let ask):
        return "decision/\(telling.yard)/\(bead)/\(ask)"
    }
}

private let notifyYardKey = "yard"
private let notifyWithKey = "with"
private let notifyBeadKey = "bead"
private let notifyAskKey = "ask"

/// Where a telling leads, as its tap carries it: the yard by its name
/// at the edge, and the conversation or decision there. The ids live
/// here and in the tap state alone — never in a remote payload or a
/// wake link (Push.swift).
func userInfoOf(_ telling: Telling) -> [AnyHashable: Any] {
    var info: [AnyHashable: Any] = [notifyYardKey: telling.yard]
    switch telling.target {
    case .conversation(let with):
        info[notifyWithKey] = with
    case .decision(let bead, let ask):
        info[notifyBeadKey] = bead
        info[notifyAskKey] = ask
    }
    return info
}

/// Where a tap leads: the yard by its name at the edge, and the
/// conversation or decision there. Nil where the tap carries none of
/// ours.
func targetOf(_ userInfo: [AnyHashable: Any]) -> (String, Target)? {
    guard let yard = userInfo[notifyYardKey] as? String else { return nil }
    if let with = userInfo[notifyWithKey] as? String {
        return (yard, .conversation(with: with))
    }
    guard let bead = userInfo[notifyBeadKey] as? String else { return nil }
    let ask: Int64?
    if let number = userInfo[notifyAskKey] as? NSNumber {
        ask = number.int64Value
    } else {
        ask = userInfo[notifyAskKey] as? Int64
    }
    guard let ask, ask >= 0 else { return nil }
    return (yard, .decision(bead: bead, ask: ask))
}

/// As much of a first line as a notification says (footplate's `LINE`):
/// the system cuts what its banner does not hold, and the list shows
/// more.
let lineLength = 140

/// The first line of `text` that says something, as a notification has
/// it: no control character, and cut with an ellipsis where it is long,
/// as a row of the list cuts a name. Cut by grapheme, so a mark never
/// loses its letter.
func line(_ text: String) -> String {
    let first = plain(text).split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.replacingOccurrences(of: "\t", with: " ").trimmingCharacters(in: .whitespaces) }
        .first { !$0.isEmpty } ?? ""
    if first.count <= lineLength { return first }
    return String(first.prefix(lineLength)).trimmingCharacters(in: .whitespaces) + "…"
}

/// `text` with nothing a notification must not carry: no control
/// character but a newline or a tab, and no Unicode line separator.
func plain(_ text: String) -> String {
    let kept = text.unicodeScalars.filter { scalar in
        scalar.value == 0x0a || scalar.value == 0x09
            || (!CharacterSet.controlCharacters.contains(scalar) && scalar != "\u{2028}" && scalar != "\u{2029}")
    }
    return String(String.UnicodeScalarView(kept))
}
