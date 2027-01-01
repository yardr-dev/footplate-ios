import Foundation

// What the person may do about a crew member's turn while its answer grows
// (footplate-ios-81sz, after Android's model/LiveTurn.kt): answer the card it
// waits for, where the whole of it fits under the words, and stop it.
// `WritingFollower` keeps what the stream last said, and `LiveTurn` what the
// yard was asked about that.

/// A card's question as it stands under the growing words, with its two
/// options, which the yard numbers 1 and 2.
struct LiveQuestion: Equatable, Sendable {
    var card: DecisionRoute
    var question: String
    /// The card's context lines, but for yardr's own on "You decide".
    var context: [String]
    var options: [String]
    /// A pick is on its way, or went: the buttons take no other.
    var sending = false
    /// Why the yard did not take the last pick.
    var refusal: String? = nil
}

/// The Stop at the end of the state's words.
struct LiveStop: Equatable, Sendable {
    /// It was tapped, and the state it was tapped in still stands.
    var off = false
    /// Why the yard did not stop the turn.
    var refusal: String? = nil
}

/// yardr's line on a permission card about the option it adds, which the
/// thread does not offer.
private let youDecideCounts = "\"\(youDecide)\" counts as No."

/// The question of `open`, the card as the queue has it, as `read`, the same
/// card on its bead, where two buttons answer the whole of it: two options
/// beside yardr's "You decide", one pick, no words needed with either, and
/// nothing else that has to be seen or weighed first (a file, a weight, a run,
/// a secret, a follow-on, an identity, a depot push or a code). Any other card
/// stands as its row.
func quickQuestion(_ card: DecisionRoute, open: OpenAsk, read: BeadAsk) -> LiveQuestion? {
    // The queue may be behind a decision made elsewhere. The bead is the
    // current card, and only its word `open` offers an answer here:
    // `BeadAsk.isOpen` takes an empty state too, and a state this app does not
    // know is not safe to answer.
    guard read.state == "open" else { return nil }
    var options = read.options
    while options.last?.label == youDecide { options.removeLast() }
    let plain = open.run == nil && read.run == nil && open.secret == nil && read.secret == nil
        && open.identity == nil && read.identity == nil && open.depotPush == nil && read.depotPush == nil
        && open.weight.isEmpty && read.weight.isEmpty && open.follows.isEmpty && read.follows.isEmpty
        && open.files.isEmpty && read.files.isEmpty && !open.several && !read.several
        && !open.showsCode && !read.showsCode
        && (open.options + read.options).allSatisfy { $0.file == nil && !$0.noteRequired }
    guard plain, options.count == 2 else { return nil }
    return LiveQuestion(
        card: card, question: read.question, context: read.context.filter { $0 != youDecideCounts },
        options: options.map(\.label)
    )
}

/// What was read of a card's bead.
enum QuestionRead: Equatable, Sendable {
    case reading
    case failed
    case got(BeadAsk)
}

/// The pick of a card: on its way or gone (`sending`), or why the yard did not
/// take it.
struct SentPick: Equatable, Sendable {
    var sending: Bool
    var refusal: String? = nil
}

/// A Stop tapped in the conversation `route` while the stream stood in the
/// state spell `spell` (`WritingFollower.spell`).
struct Halt: Equatable, Sendable {
    var route: ConversationRoute
    var spell: Int
    var off: Bool
    var refusal: String? = nil
}

/// Reads the cards that live answers wait for, and sends what the person taps.
@MainActor
@Observable
final class LiveTurn {
    /// What was read of each card: once a card, however often its
    /// conversation is opened.
    private(set) var cards: [DecisionRoute: QuestionRead] = [:]
    private(set) var picks: [DecisionRoute: SentPick] = [:]
    private(set) var halt: Halt? = nil
    /// The yards that answered `InterruptSession` as a method they do not
    /// have, which show no Stop: held in memory alone, as `noReact` is.
    private(set) var noStop: Set<String> = []
    /// Changes as the conversation is left or another opened, so that a late
    /// refusal is not said to a later visit.
    @ObservationIgnored private var visit = 0

    /// The conversation is left, or another opened: what was refused is not
    /// said again, and a card whose read failed is read anew. A pick on its way
    /// stays on its way, and one that went stays gone.
    func newVisit() {
        visit += 1
        let kept = cards.filter { $0.value != .failed }
        if kept != cards { cards = kept }
        let gone = picks.filter { $0.value.sending }
        if gone != picks { picks = gone }
        if halt != nil { halt = nil }
    }

    /// Reads the bead of `card` for its buttons, once.
    func read(_ card: DecisionRoute, from followed: any Followed) {
        guard cards[card] == nil else { return }
        cards[card] = .reading
        // A read that a leave overtakes still lands.
        Task {
            let ask = (try? await followed.bead(card.bead))?.asks.first { $0.ask == card.ask }
            cards[card] = ask.map(QuestionRead.got) ?? .failed
        }
    }

    /// The question of `open` under the growing words, where the bead that was
    /// read says that two buttons answer it, with what has become of a pick.
    func question(_ card: DecisionRoute, open: OpenAsk) -> LiveQuestion? {
        guard case .got(let read) = cards[card], var question = quickQuestion(card, open: open, read: read) else { return nil }
        if let pick = picks[card] {
            question.sending = pick.sending
            question.refusal = pick.refusal
        }
        return question
    }

    /// Whether the card `ask` of `yard` was on show or answered here: it waited
    /// once, so one the queue holds open no more is decided.
    func knows(yard: String, ask: Int64) -> Bool {
        cards.keys.contains { $0.yard == yard && $0.ask == ask } || picks.keys.contains { $0.yard == yard && $0.ask == ask }
    }

    /// Picks option `option` of `card` on the person's tap, once, with no words,
    /// as Decide's pick is sent: nothing weighty is ever offered here.
    /// `answered` runs once the yard took it.
    func pick(_ card: DecisionRoute, option: Int64, on followed: any Followed, answered: () async -> Void) async {
        guard picks[card]?.sending != true else { return }
        let own = visit
        picks[card] = SentPick(sending: true)
        do {
            try await followed.answer(
                bead: card.bead, ask: card.ask, option: option, words: "", weighed: false, shown: 0, picks: []
            )
        } catch {
            let why = "Not answered: \(words(downError(error)))"
            picks[card] = own == visit ? SentPick(sending: false, refusal: why) : nil
            return
        }
        await answered()
    }

    /// The Stop of the conversation `route`, while its stream stands in `spell`.
    func stopShown(_ route: ConversationRoute, spell: Int) -> LiveStop {
        guard let halt, halt.route == route, halt.spell == spell else { return LiveStop() }
        return LiveStop(off: halt.off, refusal: halt.refusal)
    }

    /// Stops the turn of the member of `route`, at once, with no second
    /// question, and once: it is off until the state changes or the call fails.
    /// A yard from before the call loses its Stop and says nothing.
    func stop(_ route: ConversationRoute, spell: Int, on followed: any Followed) async {
        guard !stopShown(route, spell: spell).off else { return }
        halt = Halt(route: route, spell: spell, off: true)
        do {
            try await followed.interrupt(session: route.with)
        } catch let error as ApiError where error.isNoSuchMethod("InterruptSession") {
            noStop.insert(route.yard)
        } catch {
            // A tap since waits for its own answer, and a visit since is told
            // nothing.
            guard halt?.route == route, halt?.spell == spell else { return }
            halt = Halt(route: route, spell: spell, off: false, refusal: "Not stopped: \(words(downError(error)))")
        }
    }
}
