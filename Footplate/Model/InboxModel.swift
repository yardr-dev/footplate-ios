import Foundation

// The inbox's model (design 3.5, after Android's model/InboxModel.kt): the
// head line with the selected yard's follow, the selected yard's rows from its
// `Board` (the crew sheet's list), the conversation Chat stands on and what is
// said of it (its header, the sheet's Watch screen), and the yard drawer's
// rows, each with its waiting count or its follow's word, with Pair another
// yard, Rename this yard and Forget this yard, and on its foot, for a device
// that is the yard's operator's, the Providers entry and the rows of the yard's
// switches (yardr-dstz, yardr-06wz). The selection is the records', so the app
// opens on it.

/// What tapping the head line's word does, where it does anything.
enum HeadAction: Equatable, Sendable {
    case signInAgain, pairAgain
}

/// One row of the yard drawer.
struct YardRow: Equatable, Sendable {
    var name: String
    var title: String
    var user: String
    var device: String
    var selected: Bool
    /// The follow's word where it is not up, else nil.
    var word: String?
    /// `2 to decide` where the yard has asks that wait on the person and its
    /// follow is up; an ask the yard will take the default of is none.
    var waiting: String? = nil
    /// What the yard's channel is, as its calls are: `sealed (paired)`
    /// or `sealed (in place)` where they go sealed, `could not be
    /// sealed` where the yard refused this phone's key, and nil where
    /// they go plain, a key still waiting for its registration among
    /// them (`PairedYard.channelNote`).
    var channelNote: String? = nil
    /// The line that lasts beside `sealed (in place)` and beside no
    /// other word (`PairedYard.channelCaveat`).
    var channelCaveat: String? = nil
    /// An in-place migration has completed, so the person can choose
    /// to pair again by QR and replace the migration's trust-on-first-use.
    var canPairAgainByQR: Bool = false
}

/// One switch of the yard's in the yard drawer's foot, which only the yard's
/// operator turns on or off.
struct SwitchRow: Equatable, Sendable {
    /// Which switch it is: its words and what turning it on takes.
    var of: SettingSwitch
    /// Whether the switch stands on, as the yard told it. A change that was
    /// refused or not made leaves it as it was.
    var on: Bool
    /// The change underway, from the unlock to the yard's answer: `true`
    /// for turning on, `false` for off.
    var turning: Bool? = nil
    /// Why the last change was not made, in the yard's words or the
    /// app's; nil where it was made, was cancelled or none was tried.
    var said: String? = nil
}

extension SettingSwitch {
    /// The words of a refused change of the switch: a yard from before the
    /// call in the app's, with the command that turns it on there; anything
    /// else as the session says a refusal, the yard's own words among them.
    func refusal(_ error: ApiError) -> String {
        error.isNoSuchMethod("SetSwitch") ? tooOld : words(error)
    }
}

/// What Chat's header says of the conversation it stands on.
struct ChatHead: Equatable, Sendable {
    /// Whom it is with, in which yard.
    var route: ConversationRoute
    /// A crew member's state word, in meta beside the name; nil for anyone who
    /// is no crew member.
    var state: String? = nil
    /// The state word is `waiting on you`, drawn in the accent.
    var waiting: Bool = false
    /// Their Screen may be watched, from the crew sheet's first row
    /// (`Board.opensScreen`).
    var screen: Bool = false
}

struct InboxState: Equatable, Sendable {
    /// The selected yard and the user: `laptop · mckean`.
    var head: String = ""
    /// The selected yard's follow, where it is not up.
    var word: String? = nil
    var action: HeadAction? = nil
    var yards: [YardRow] = []
    /// The selected yard's rows in the groups the crew sheet's list draws them
    /// in.
    var sections = CrewSections()
    /// Every row of the sections in the order they are drawn: the crew, the
    /// linked yards, the people, the notes, the yard's.
    var rows: [Row] { sections.rows }
    /// The conversation Chat stands on in the selected yard: the last one
    /// opened there (`Kept.lastWith`), else the yard's coordinator once the
    /// yard is read. Nil while the yard is not read and none was opened, when
    /// `nothing` says so (Android's `awaitingCoordinator`), and where no yard
    /// is selected.
    var chat: ChatHead? = nil
    /// Mail is unread in a conversation other than Chat's: the crew button's
    /// dot (Android's `hasOtherUnread`). The yard's row and the person's notes
    /// are rows of the list as any other.
    var otherUnread: Bool = false
    /// In place of the rows, for a yard not read yet since the app
    /// came to the front: `Nothing from laptop yet: yard away`.
    var nothing: String? = nil
    /// That yard has no word that says why: it is on its way, so the places
    /// show the indicator where the sentence would stand, and say the
    /// sentence to a screen reader.
    var loading: Bool = false
    /// Why the last forgetting said something, under the drawer's rows.
    var error: String? = nil
    /// The one sentence of a yard that left on its own: its owner
    /// removed the account's access.
    var notice: String? = nil
    /// The selected yard's asks that wait on the person, the Decide tab's
    /// count; an ask the yard will take the default of is not one.
    var waiting: Int = 0
    /// The yard is the demo's: the drawer offers the way out in place of
    /// pairing another yard, and nothing to rename or forget.
    var demo: Bool = false
    /// The selected yard's switches, in the order they are drawn; empty
    /// where the device is no operator's (a member's) or the yard is not
    /// read, and the drawer draws none.
    var switches: [SwitchRow] = []
    /// The selected yard offers the operator's Providers entry, which no
    /// member's device is offered (`Board.isOperators`).
    var providers: Bool = false
    /// The selected yard is read and the device is no operator's there: the
    /// drawer's foot says what the operator has, in place of the Providers
    /// row and the switches. A yard not read yet says nothing,
    /// since its operator's device cannot be told from a member's before the
    /// yard's settings are in.
    var notOperator: Bool = false

    /// The selected yard as its row names it, the head line's first part;
    /// the whole head where no row is selected.
    var headYard: String { yards.first(where: \.selected)?.title ?? head }
    /// The user of the head line's second part, nil where no row is selected.
    var headUser: String? { yards.first(where: \.selected)?.user }
    /// What the drawer's head says beside `Yards`: how many are paired, or in
    /// a demo that the one yard is the demo's, which is not paired.
    var yardsCount: String { "\(yards.count) \(demo ? "demo" : "paired")" }
}

/// A change of one switch, underway or refused, as its row says it.
private struct SwitchTurn {
    var turning: Bool? = nil
    var said: String? = nil
}

@MainActor
@Observable
final class InboxModel {
    private(set) var forgetError: String? = nil
    /// The last change of each switch where it is underway or was refused,
    /// by the yard it was made in: that switch's row in that yard alone
    /// shows it, and none waits for another's.
    private var turns: [String: [SettingSwitch: SwitchTurn]] = [:]
    private(set) var providersModel: ProvidersModel

    private let pairer: Pairer
    private let records: Records
    /// The followed yards by name at the edge; set by the app once
    /// its services stand, since the followers are rebuilt with them.
    var followers: @MainActor () -> [String: any Followed]
    private let mailroom: Mailroom
    private let nav: Nav
    /// The way out of a demo yard, which pairs nothing: set by the demo
    /// alone, and then the model is the demo's.
    private let leave: (@MainActor () -> Void)?
    /// The phone's unlock, which turning on a switch that lets cards run
    /// commands asks for as an approval does.
    private let unlock: any UnlockPrompt
    private let now: @Sendable () -> Date
    private let zone: @Sendable () -> TimeZone

    init(
        pairer: Pairer,
        records: Records,
        followers: @escaping @MainActor () -> [String: any Followed],
        mailroom: Mailroom,
        nav: Nav,
        leave: (@MainActor () -> Void)? = nil,
        unlock: any UnlockPrompt = LAUnlockPrompt(),
        now: @escaping @Sendable () -> Date = { Date() },
        zone: @escaping @Sendable () -> TimeZone = { .current }
    ) {
        self.pairer = pairer
        self.records = records
        self.followers = followers
        self.mailroom = mailroom
        self.nav = nav
        self.leave = leave
        self.unlock = unlock
        self.now = now
        self.zone = zone
        self.providersModel = ProvidersModel(
            followers: followers,
            records: records,
            mailroom: mailroom,
            nav: nav
        )
    }

    var state: InboxState {
        inbox(kept: records.kept)
    }

    func select(_ name: String) {
        nav.notice = nil
        records.select(name)
    }

    /// The sentence of a yard that left is put away.
    func dismissNotice() {
        nav.notice = nil
    }

    /// Opens the row `name` of the selected yard as Chat: its conversation, or
    /// the yard's notices. It is the last one kept for the yard from then on.
    func open(_ name: String) {
        guard let yard = records.kept.selected else { return }
        nav.openConversation(yard: yard, with: name)
    }

    /// A pull on the crew's list: the selected yard is read again
    /// (`Mailroom.refresh`).
    func refresh() async {
        guard let yard = records.kept.selected else { return }
        await mailroom.refresh(yard)
    }

    /// Pair another yard; in a demo, the way out of it to the Pair screen.
    func pairAnother() {
        if let leave {
            leave()
        } else {
            nav.showPair()
        }
    }

    /// What the follow word does: sign in again with the password
    /// alone, or pair the yard again.
    func act() {
        switch state.action {
        case .signInAgain: nav.showSignIn(again: true)
        case .pairAgain: nav.showPair()
        case nil: break
        }
    }

    /// What Rename this yard starts from: the name the person gave the
    /// selected yard (empty where they gave none), and the name clearing
    /// it brings back.
    func renaming() -> (given: String, original: String)? {
        guard let yard = records.kept.selectedYard else { return nil }
        return (yard.localName ?? "", yard.defaultName)
    }

    /// Names the selected yard as the person typed; empty brings its old
    /// name back. The name stays on this phone.
    func rename(_ name: String) {
        guard let selected = records.kept.selected else { return }
        records.renameYard(selected, to: name)
    }

    /// The sentence Forget this yard says first: the device stays at
    /// the yard until its operator removes it.
    func forgetting() -> String? {
        guard let yard = records.kept.selectedYard else { return nil }
        return "footplate forgets \(yard.title). The device stays at the yard until its operator runs yardr user device rm \(yard.user) \(yard.device)"
    }

    /// Forgets the selected yard; the last one forgotten ends the
    /// session too, and the Pair screen is shown.
    func forget() async {
        guard let name = records.kept.selected else { return }
        forgetError = nil
        nav.notice = nil
        do {
            try await pairer.forget(name: name)
        } catch {
            forgetError = sessionNotEnded(error)
        }
        left(name)
    }

    /// A yard of another account whose owner removed the account's
    /// access, which its follower found: forgotten as Forget this yard
    /// forgets one, rather than left standing as a yard that always
    /// fails, and `words` is the one sentence that says why. Where it
    /// was the last yard, the session ends with it and the Pair screen
    /// says the sentence. A logout the edge does not answer changes
    /// nothing: every record is gone either way.
    func removed(_ name: String, _ words: String) async {
        guard records.kept.yards.contains(where: { $0.name == name }) else { return }
        nav.notice = words
        try? await pairer.forget(name: name)
        left(name)
    }

    /// Turns the switch `turned` of the selected yard on or off. Off goes at
    /// once, and so does an on that weighs nothing. An on that lets a line a
    /// card shows run on the yard's machine (`SettingSwitch.onTakesUnlock`)
    /// asks the phone's unlock first and only a pass sends it, with
    /// `weighed`: a cancelled unlock sends nothing and says nothing, and a
    /// phone with no screen lock, which cannot give one, says so. The
    /// switch then stands as the yard answers; a refusal, or no answer, is
    /// said under the row and the switch stays as it was told. Nothing for a
    /// device that is offered no such row, while a change of that switch is
    /// underway, or for the state it is in.
    func turn(_ turned: SettingSwitch, on: Bool) async {
        guard let yard = records.kept.selectedYard,
              let followed = followers()[yard.name],
              let standing = mailroom.boards[yard.name]?.switches[turned],
              standing != on,
              turns[yard.name]?[turned]?.turning == nil
        else { return }
        func keep(_ turn: SwitchTurn?) {
            turns[yard.name, default: [:]][turned] = turn
        }
        keep(SwitchTurn(turning: on))
        let weighed = on && turned.onTakesUnlock
        if weighed {
            guard unlock.gate() == .prompt else {
                keep(SwitchTurn(said: turned.noLock))
                return
            }
            guard await unlock.prompt(reason: turnOnReason(turned.label.lowercased(), yard: yard.title)) else {
                keep(nil)
                return
            }
        }
        do {
            let change = try await followed.setSwitch(key: turned.key, on: on, weighed: weighed)
            mailroom.told(turned, on: change.now, in: yard.name)
            keep(nil)
        } catch let error as ApiError {
            keep(SwitchTurn(said: turned.refusal(error)))
        } catch {
            keep(SwitchTurn(said: turned.refusal(.down(why: "an unexpected error"))))
        }
    }

    /// The screens of a yard no longer paired are put away, and the
    /// Pair screen is the root where none is left.
    private func left(_ name: String) {
        if !records.kept.yards.contains(where: { $0.name == name }) {
            nav.didForgetYard(name)
        }
        if records.kept.yards.isEmpty {
            nav.didForgetAll()
        }
    }

    /// The conversation Chat stands on (`InboxState.chat`), without the rest
    /// of the state: what a notification asks to know of the screen.
    var chat: ConversationRoute? {
        let kept = records.kept
        return chatRoute(kept: kept, follows: followers(), read: kept.selected.map { mailroom.boards[$0] != nil } ?? false)
    }

    /// Android's `Kept.chat`: the last correspondent kept for the selected
    /// yard, else its coordinator, which only a yard that is read names (the
    /// Ask buttons say the yardmaster for one that is not, but a Chat that
    /// opened on a conversation that is not the yard's would show it empty
    /// until the read).
    private func chatRoute(kept: Kept, follows: [String: any Followed], read: Bool) -> ConversationRoute? {
        guard let yard = kept.selected else { return nil }
        if let with = kept.lastWith[yard] { return ConversationRoute(yard: yard, with: with) }
        guard read else { return nil }
        return ConversationRoute(yard: yard, with: coordinator(of: follows[yard]))
    }

    private func inbox(kept: Kept) -> InboxState {
        let selected = kept.selectedYard
        let signedOut = kept.account == nil
        let follows = followers()
        let boards = mailroom.boards
        func followWord(_ yard: PairedYard) -> (String?, HeadAction?) {
            // Only an edge yard is signed out: a yard of its own has
            // no session to run out of.
            if signedOut && yard.origin.isEmpty { return ("sign in again", .signInAgain) }
            switch follows[yard.name]?.state.status {
            case .down(_, let short): return (short, nil)
            case .pairAgain: return ("pair again", .pairAgain)
            case .signInAgain: return ("sign in again", .signInAgain)
            default: return (nil, nil)
            }
        }
        let (word, action) = selected.map { followWord($0) } ?? (nil, nil)
        let board = selected.flatMap { boards[$0.name] }
        let now = now()
        let zone = zone()
        let sections = board?.sections { at in stamp(at, now: now, zone: zone) } ?? CrewSections()
        let route = chatRoute(kept: kept, follows: follows, read: board != nil)
        return InboxState(
            head: selected.map { "\($0.title) · \($0.user)" } ?? "",
            word: word,
            action: action,
            yards: kept.yards.map { yard in
                let said = followWord(yard).0
                let open = boards[yard.name]?.waitingAsks.count ?? 0
                return YardRow(
                    name: yard.name, title: yard.title, user: yard.user, device: yard.device,
                    selected: yard.name == kept.selected,
                    word: said,
                    waiting: said == nil && open > 0 ? "\(open) to decide" : nil,
                    channelNote: yard.channelNote(refused: records.keyRefused(yard)),
                    channelCaveat: yard.channelCaveat,
                    canPairAgainByQR: yard.sealedHow == "in place" && yard.yardChannelPublic != nil
                )
            },
            sections: sections,
            chat: route.map { route in
                let state = board?.stateOf(route.with)
                return ChatHead(
                    route: route, state: state, waiting: state == waitingOnYou,
                    screen: board?.opensScreen(of: route.with) ?? false
                )
            },
            otherUnread: sections.rows.contains { $0.name != route?.with && $0.unread != nil },
            nothing: selected != nil && board == nil
                ? "Nothing from \(selected!.title) yet" + (word.map { ": \($0)" } ?? "")
                : nil,
            loading: selected != nil && board == nil && word == nil,
            error: forgetError,
            notice: nav.notice,
            waiting: board?.waitingAsks.count ?? 0,
            demo: leave != nil,
            switches: SettingSwitch.allCases.compactMap { one in
                guard let yard = selected?.name, let on = board?.switches[one] else { return nil }
                let turn = turns[yard]?[one]
                return SwitchRow(of: one, on: on, turning: turn?.turning, said: turn?.said)
            },
            providers: board?.isOperators == true,
            notOperator: board?.isOperators == false
        )
    }
}
