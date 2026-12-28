import Foundation

// The answers a card takes (Pick, Approve, Give, End of a pairing) and the
// confirm in front of each, for the card the decision screen shows
// (`DecisionModel`). There is one copy of the gate and of the calls, apart
// from the screen's model, so what a card is held to stands in one place; what
// the screen does once the yard has taken an answer is its own (`CardKeeper`).

/// The session's telling of a refusal, under a name no local `words` hides.
private func refusalWords(_ error: ApiError) -> String { words(error) }

/// One card, by its yard, bead and ask number.
struct CardRef: Hashable, Sendable {
    var yard: String
    var bead: String
    var ask: Int64
}

/// One card as a person answers it: what was read of it, and what they have
/// chosen, typed and been told on it. Each card has its own, so the number
/// typed back on one, or its choice, is never another's.
@MainActor
@Observable
final class AnswerCard {
    let ref: CardRef
    /// The ask as its bead's last read gave it.
    var read: BeadAsk? = nil
    /// The board the card stands on, as a signature: moved by every change
    /// of it, so a gate passed on an older one is told from the current.
    var readKey: String? = nil
    /// The card is on the screen.
    private(set) var active = false
    /// Invalidates work that finishes after this card leaves the screen,
    /// including when the same card is opened again.
    private(set) var visit = UUID()

    var chosen: Int64 = 0
    /// The boxes ticked on a several ask once the person has touched them or
    /// opened Change; nil while untouched, so an open several ask starts with
    /// its recommended options ticked and never snaps back after an untick.
    var ticked: Set<Int64>? = nil
    var words: String = ""
    var typed: String = ""
    var unlocking: String? = nil
    var sending: Bool = false
    /// An answer was refused: the card shows the command instead.
    var refused: Bool = false
    var refusal: String? = nil
    var error: String? = nil
    /// What the last read of the card's bead said, where it did not bring the
    /// ask: a read that does takes it off the card again, and leaves what an
    /// answer said.
    var readFailed: String? = nil
    /// Change was tapped on a card the yard took by default: its options are
    /// open, the standing pick chosen.
    var changing: Bool = false
    /// The card's bead is closed, as its last read says (`Bead.status`), or as
    /// the yard's refusal of a Change said: a pick on a closed bead is
    /// refused and the default stands, so the card offers no Change.
    var readClosed: Bool = false
    var refusedClosed: Bool = false
    /// The pairing an approval of this card opened, for the QR screen:
    /// the one place the code and the QR are held. Dropped as the card
    /// leaves the screen, at the time the code runs out and by End.
    fileprivate(set) var sitting: PairingScreen? = nil
    /// Drops the pairing at its time. Holds the instant and no code.
    fileprivate var expiry: Task<Void, Never>? = nil
    /// What an approval said of the card's follow-ons, standing in the card's
    /// done line until the card is left.
    fileprivate(set) var ran: String? = nil
    /// What stands where a code card's value would, nil where this visit has
    /// asked for none. The value is held here and nowhere else, as the
    /// pairing is: `leave` drops it, and so does a read that finds the ask
    /// open no more (`dropCode`).
    private(set) var shownCode: ShownCode? = nil
    /// The read of that value the card waits on: an answer to any other, as
    /// to one of an earlier visit, changes nothing.
    private var codeRead: UUID? = nil

    init(_ ref: CardRef) {
        self.ref = ref
    }

    var closed: Bool { readClosed || refusedClosed }

    /// The card is shown, for the first time or again.
    func enter() {
        visit = UUID()
        active = true
    }

    /// The card is no longer on the screen: a prompt or a call still out
    /// changes nothing on it, and the pairing and the value it showed are
    /// dropped.
    func leave() {
        visit = UUID()
        active = false
        unlocking = nil
        ran = nil
        dropSitting()
        dropCode()
    }

    func dropSitting() {
        expiry?.cancel()
        expiry = nil
        sitting = nil
    }

    /// Takes the one read of a code card's value this visit makes: nil where
    /// it is taken already or the card is off the screen, else what the
    /// answer must name (`codeSaid`), and the card says it asks.
    func takeCodeRead() -> UUID? {
        guard active, shownCode == nil else { return nil }
        let read = UUID()
        codeRead = read
        shownCode = .asking
        return read
    }

    /// What the yard said to the read `read`, dropped unless the card waits
    /// on it still.
    func codeSaid(_ said: ShownCode, to read: UUID) {
        guard codeRead == read else { return }
        codeRead = nil
        shownCode = said
    }

    /// The value, or what stood in its place, is let go of.
    func dropCode() {
        codeRead = nil
        shownCode = nil
    }
}

/// The place a card stands in, told what became of an answer.
@MainActor
protocol CardKeeper: AnyObject {
    /// The yard took the person's answer to `card`, which may have left the
    /// screen meanwhile.
    func took(_ card: AnswerCard)
    /// The answered card is still shown and has nothing left to say.
    func answered(_ card: AnswerCard)
    /// The yard refused a Change of `card`: its bead and queue are read again.
    func readAgain(_ card: AnswerCard)
}

@MainActor
final class CardAnswers {
    private let mailroom: Mailroom
    private let unlock: any UnlockPrompt
    /// The yard's name as the person knows it, for the prompt's reason.
    private let title: (String) -> String
    private let now: @Sendable () -> Date
    /// How a pairing waits for its time to run out: the app sleeps, and
    /// the tests drive it.
    private let sleep: @Sendable (Duration) async throws -> Void
    weak var keeper: (any CardKeeper)? = nil

    init(
        mailroom: Mailroom,
        unlock: any UnlockPrompt,
        title: @escaping (String) -> String,
        now: @escaping @Sendable () -> Date,
        sleep: @escaping @Sendable (Duration) async throws -> Void
    ) {
        self.mailroom = mailroom
        self.unlock = unlock
        self.title = title
        self.now = now
        self.sleep = sleep
    }

    /// The phone has no screen lock, so a gated card asks its number back.
    var typesBack: Bool { unlock.gate() == .typeBack }

    /// Pick: straight to the yard where the pick passes no gate; else
    /// the unlock is asked first, or the ask's number typed back is
    /// checked, and only then is the pick sent with `weighed`. It says how
    /// many follow-on commands the card draws, taken here and kept through
    /// the unlock.
    func pick(_ card: AnswerCard) async {
        guard let ask = card.read else { return }
        if card.sending || card.unlocking != nil { return }
        let ref = card.ref
        let shown = shownCount(card, ask)
        let sortedTicks = ticks(of: card, ask).sorted()
        // A card the yard took by default is picked from its open Change,
        // and from no card whose bead is closed.
        if ask.takenByDefault, !card.changing || card.closed { return }
        if elsewhereCommand(bead: ref.bead, ask: ask, chosen: card.chosen, picks: sortedTicks, refused: card.refused, sealed: isSealed(ref.yard)) != nil { return }
        // A run ask is approved, not picked, even where the yard refused
        // the approval and the card shows the command.
        if ask.run != nil { return }
        // A secret ask is given, never picked or answered in words: the
        // yard refuses both, and the words field is no place for a secret.
        // What the phone offers is given on the phone (`give`), every
        // other secret on the yard's machine.
        if ask.secret != nil { return }
        // An ask with no options is answered as option 0 with words:
        // an answer, not a pick, so it needs words but no weight gate.
        if ask.options.isEmpty {
            if card.words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
            await send(card, option: 0, picks: [], weighed: false, shown: shown)
            return
        }
        let board = mailroom.boards[ref.yard]
        let weight = weightOf(board: board, bead: ref.bead, askNumber: ref.ask, ask: ask)
        if ask.several {
            guard !sortedTicks.isEmpty else { return }
            let option: Int64 = sortedTicks.count == 1 ? sortedTicks[0] : 0
            let picks: [Int64] = sortedTicks.count >= 2 ? sortedTicks : []
            if !sortedTicks.contains(where: { needsGate(weight: weight, identity: ask.identity, options: ask.options, option: $0) }) {
                await send(card, option: option, picks: picks, weighed: false, shown: shown)
                return
            }
            let label = pickLabels(sortedTicks, among: ask.options.map(\.label)).joined(separator: ", ")
            await passingTheGate(card, ask: ask, reason: pickReason(option: label, yard: title(ref.yard))) {
                await send(card, option: option, picks: picks, weighed: true, shown: shown)
            }
            return
        }
        if card.chosen == 0 { return }
        let option = card.chosen
        let picked = ask.options.indices.contains(Int(option - 1)) ? ask.options[Int(option - 1)] : nil
        // No unlock is asked for a pick that cannot go.
        if picked?.noteRequired == true,
           card.words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        if !needsGate(weight: weight, identity: ask.identity, options: ask.options, option: option) {
            await send(card, option: option, picks: [], weighed: false, shown: shown)
            return
        }
        let label = picked?.label ?? ""
        await passingTheGate(card, ask: ask, reason: pickReason(option: label, yard: title(ref.yard))) {
            await send(card, option: option, picks: [], weighed: true, shown: shown)
        }
    }

    /// Approve: a run ask, always behind the gate, with `weighed`. Where
    /// the phone has no screen lock the ask's number typed back stands for
    /// the unlock, as a pick's. It says how many follow-on commands the card
    /// draws, as a pick does.
    func approve(_ card: AnswerCard) async {
        guard let ask = card.read else { return }
        // A pairing's QR screen stands where the card was, and so does what
        // the follow-ons did: what they went with is approved already, and a
        // second approval would be refused.
        if card.sending || card.unlocking != nil || card.sitting != nil || card.ran != nil || ask.run == nil || card.refused { return }
        let shown = shownCount(card, ask)
        await passingTheGate(card, ask: ask, reason: approveReason(what: approvalOf(ask), yard: title(card.ref.yard))) {
            await sendApproval(card, ask: ask, shown: shown)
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
    func give(_ card: AnswerCard, values: [String: String]) async {
        guard let ask = card.read, let secret = ask.secret else { return }
        let sealed = isSealed(card.ref.yard)
        if card.sending || card.unlocking != nil || card.refused || !offersSecrets(secret, sealed: sealed) { return }
        var trimmed: [String: String] = [:]
        for name in secret.env {
            guard let value = values[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return }
            trimmed[name] = value
        }
        guard !trimmed.isEmpty else { return }
        let codeAsk = givesLoginCode(secret)
        let what = codeAsk ? "the sign-in code"
            : secret.env.count == 1 ? "the secret" : "the secrets"
        await passingTheGate(card, ask: ask, reason: giveReason(what, yard: title(card.ref.yard))) {
            await sendSecrets(card, values: trimmed)
        }
    }

    /// End: the person takes the pairing whose code is on the screen back.
    /// The name sent is the phone's own user's (`Followed.endPairing`),
    /// never one the answer carried. What the yard ends leaves the screen
    /// with no code and no QR; what it refuses is its words on the screen,
    /// and the pairing stands with End to press again.
    func endPairing(_ card: AnswerCard) async {
        guard let current = card.sitting, case .showing = current.phase,
              current.canEnd, !current.ending,
              let followed = mailroom.followed(card.ref.yard)
        else { return }
        let visit = card.visit
        card.sitting?.ending = true
        card.sitting?.refusal = nil
        do {
            try await followed.endPairing()
            guard card.visit == visit, card.sitting != nil else { return }
            ended(card, .ended)
        } catch let error as ApiError {
            guard card.visit == visit, card.sitting != nil else { return }
            card.sitting?.ending = false
            card.sitting?.refusal = "Not ended: \(refusalWords(error))"
        } catch {
            guard card.visit == visit, card.sitting != nil else { return }
            card.sitting?.ending = false
            card.sitting?.refusal = "Not ended: \(refusalWords(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// The QR screen of `card`, as it reads now: a pairing whose
    /// time has passed is drawn as ended even before its timer has
    /// dropped it, so no screen shows a code past its end.
    func pairingScreen(_ card: AnswerCard) -> PairingScreen? {
        guard var shown = card.sitting else { return nil }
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
    func isSealed(_ yard: String) -> Bool {
        mailroom.followed(yard)?.sealed ?? false
    }

    /// The boxes ticked on `ask`: empty on a plain ask and on a taken ask whose
    /// Change is shut; what the person left them as once touched, else every
    /// standing pick on a taken ask and every recommended option on an open one.
    func ticks(of card: AnswerCard, _ ask: BeadAsk) -> Set<Int64> {
        resolvedTicks(of: ask, ticked: card.ticked, changing: card.changing)
    }

    private func follows(of card: AnswerCard, _ ask: BeadAsk) -> [Follow] {
        followsOf(board: mailroom.boards[card.ref.yard], bead: card.ref.bead, askNumber: card.ref.ask, ask: ask)
    }

    /// Passes the gate in front of a weighty call, and only then goes on:
    /// the system's prompt with `reason`, or the ask's number typed back
    /// where the phone has no screen lock. A prompt that is cancelled, a
    /// card that left the screen and a number not typed back send
    /// nothing, and a card that changed while the prompt was open is to
    /// be reviewed again first.
    private func passingTheGate(_ card: AnswerCard, ask: BeadAsk, reason: String, then proceed: () async -> Void) async {
        let visit = card.visit
        let readKey = card.readKey
        switch unlock.gate() {
        case .prompt:
            card.unlocking = reason
            let passed = await unlock.prompt(reason: reason)
            guard card.visit == visit else { return }
            card.unlocking = nil
            guard passed, card.active else { return }
            guard card.readKey == readKey, card.read == ask else {
                card.error = "The card changed while the unlock was open. Review it before answering."
                return
            }
            await proceed()
        case .typeBack:
            guard typedBack(card.typed, card.ref.ask) else {
                card.error = "ask \(card.ref.ask)'s number was not typed back, so nothing was done"
                return
            }
            card.typed = ""
            await proceed()
        }
    }

    private func send(_ card: AnswerCard, option: Int64, picks: [Int64], weighed: Bool, shown: Int) async {
        let words = card.words.trimmingCharacters(in: .whitespacesAndNewlines)
        let ref = card.ref
        await answerCall(card, failed: "Not answered") { followed in
            try await followed.answer(bead: ref.bead, ask: ref.ask, option: option, words: words, weighed: weighed, shown: shown, picks: picks)
            return nil
        }
    }

    private func sendApproval(_ card: AnswerCard, ask: BeadAsk, shown: Int) async {
        guard let run = ask.run else { return }
        let ref = card.ref
        // A pairing card's approval answers the pairing it opened, and the
        // card gives way to its QR screen; one that answers what its
        // follow-ons did stays to say it; any other leaves.
        await answerCall(card, failed: "Not approved", isApproval: true, approving: run) { followed in
            try await followed.approve(bead: ref.bead, ask: ref.ask, weighed: true, shown: shown)
        }
    }

    /// Gives the typed values, each under its name. A call that ends with
    /// no word from the yard may have been taken, so a failure says it was
    /// not confirmed, never that it was not given.
    private func sendSecrets(_ card: AnswerCard, values: [String: String]) async {
        let ref = card.ref
        await answerCall(card, failed: "Not confirmed", isApproval: true) { followed in
            try await followed.give(bead: ref.bead, ask: ref.ask, values: values, weighed: true)
            return nil
        }
    }

    /// Makes an answering call; what went leaves the card. What the yard
    /// refused shows the yard's sentence with the command that answers
    /// it instead, and is not made again; any other failure says why
    /// and keeps what was chosen.
    ///
    /// The approval of a run (`approving`) may answer a pairing:
    /// where the card is a pairing card, or the yard answered a pairing of
    /// any card (its code is shown to this call alone, so a screen that
    /// dropped it would lose it), what it answers, or the lack of it,
    /// takes the card's place as its QR screen and the card stays. Where it
    /// answers what the card's follow-ons did, the card stays too, and says
    /// so in place of its buttons. Any other answered card leaves. An
    /// answer that arrives after the card left the screen is dropped with it.
    private func answerCall(
        _ card: AnswerCard, failed: String, isApproval: Bool = false, approving run: Run? = nil,
        _ body: @escaping @MainActor (any Followed) async throws -> Approved?
    ) async {
        guard let followed = mailroom.followed(card.ref.yard) else { return }
        let visit = card.visit
        card.sending = true
        card.error = nil
        if isApproval { card.refusal = nil }
        defer { card.sending = false }
        do {
            let answer = try await body(followed)
            keeper?.took(card)
            guard card.active, card.visit == visit else { return }
            let opened = answer?.pairing
            let keepsForPairing = run.map { opened != nil || isDevicePairRun($0) } ?? false
            if keepsForPairing, let run {
                seat(opened, of: run, on: card)
            }
            if let follows = answer?.follows {
                card.ran = ranLine(follows)
            } else if !keepsForPairing {
                keeper?.answered(card)
            }
        } catch let error as ApiError {
            guard card.active, card.visit == visit else { return }
            if case .refused = error, card.read?.takenByDefault == true {
                changeRefused(error, of: card, failed: failed)
            } else if case .refused = error,
               let ask = card.read,
               elsewhereCommand(bead: card.ref.bead, ask: ask, chosen: card.chosen, picks: ticks(of: card, ask).sorted(), refused: true, sealed: isSealed(card.ref.yard)) != nil {
                card.refused = true
                card.refusal = refusalWords(error)
                card.error = nil
            } else {
                card.refused = false
                card.refusal = nil
                card.error = "\(failed): \(refusalWords(error))"
            }
        } catch {
            guard card.active, card.visit == visit else { return }
            card.error = "\(failed): \(refusalWords(ApiError.down(why: "an unexpected error")))"
        }
    }

    /// The yard refused a Change. The bead and the queue are read again, so
    /// the card is drawn as the yard has it, taken by default. The refusal
    /// this phone can know is the closed bead's, which the yard words itself
    /// (`refusesClosedDefault`): the card then says the default stands, with
    /// no Change, and says nothing of the refusal. Any other refusal is said
    /// as the yard has it, with the options left open to try again. A pick
    /// made after the yard took the default is no refusal: it lands as the
    /// person's change.
    private func changeRefused(_ error: ApiError, of card: AnswerCard, failed: String) {
        if refusesClosedDefault(error) {
            card.refusedClosed = true
            card.changing = false
            card.chosen = 0
            card.ticked = nil
            card.error = nil
        } else {
            card.error = "\(failed): \(refusalWords(error))"
        }
        keeper?.readAgain(card)
    }

    /// Seats the pairing an approval opened as the card's QR screen, held
    /// on the card and nowhere else, with the time it runs out set to drop
    /// it. A pairing card approved with nothing to show seats the screen that
    /// says so: the approval stands, and a "Not approved" would be false.
    private func seat(_ pairing: Pairing?, of run: Run, on card: AnswerCard) {
        card.expiry?.cancel()
        card.expiry = nil
        // The card names whose pairing it is and for which device; a pairing
        // answered to a card that does not say takes the yard's names.
        let (user, device) = isDevicePairRun(run) ? (run.argv[3], run.argv[4]) : (pairing?.user ?? "", pairing?.device ?? "")
        // End is the user's own: the yard answers no pairing of another's
        // to a device (`DevicePairCloseSelf`), so an operator who approved a
        // member's has none to press, and the screen says where it ends.
        let mine = mailroom.followed(card.ref.yard)?.state.loaded?.me.user
        var screen = PairingScreen(user: user, device: device, phase: .over(.unshown), canEnd: user == mine)
        guard let pairing else {
            card.sitting = screen
            return
        }
        screen.phase = .showing(pairing)
        card.sitting = screen
        // The timer holds the instant and the card, never the code.
        let ends = pairing.expires
        let wait = ends.timeIntervalSince(now())
        let sleep = self.sleep
        card.expiry = Task { @MainActor [weak self, weak card] in
            try? await sleep(.seconds(max(wait, 0)))
            guard !Task.isCancelled, let card else { return }
            self?.ended(card, .ranOut, at: ends)
        }
    }

    /// The pairing shown has ended for `over`: no code and no QR stand
    /// any more. A pairing already over stays as it ended first.
    private func ended(_ card: AnswerCard, _ over: PairingOver, at ends: Date? = nil) {
        guard var current = card.sitting, case .showing(let pairing) = current.phase else { return }
        if let ends, pairing.expires != ends { return }
        current.phase = .over(over)
        current.ending = false
        current.refusal = nil
        card.sitting = current
        card.expiry?.cancel()
        card.expiry = nil
    }

    /// How many follow-on commands the card draws now: what an approval or
    /// a pick says it showed. It comes from the rows the card draws, and is
    /// taken at the press and carried through the unlock: a count read
    /// again at answer time would count a command filed since the card was
    /// drawn, which the yard's refusal of a short count exists to catch.
    private func shownCount(_ card: AnswerCard, _ ask: BeadAsk) -> Int {
        follows(of: card, ask).count
    }

    /// What the prompt names for the approval: the run's command whole.
    private func approvalOf(_ ask: BeadAsk) -> String {
        guard let run = ask.run else { return "" }
        return run.command.isEmpty ? run.argv.joined(separator: " ") : run.command
    }
}
