import Foundation

// A crew member's answer in the conversation as it is written
// (footplate-ios-fqqy, after Android's model/Writing.kt). The yard streams what
// a member writes (`Followed.writing`); `WritingFollower` keeps what the stream
// last said, and `growing` says what of it stands in the thread, from that and
// the letters drawn, so that the live letter goes in the pass that draws the
// finished one. The answer itself comes as mail, as ever: nothing here is kept
// or told of.

/// How long a finished text stands with no letter come for it.
let letterLate: Duration = .seconds(20)

/// What a crew member is doing, as the stream says it.
enum WritingState: String, Sendable {
    case writing
    /// A tool runs.
    case working
    /// It waits for a yes, on a card or at its own chat.
    case asking
    /// The message is written, or none is.
    case ready
}

/// What the stream of one conversation's member last said.
struct Written: Equatable, Sendable {
    var route: ConversationRoute
    var state: WritingState
    var text: String
    /// The seq of the mail that `text` answers, 0 where it answers none.
    var answers: Int64
    /// The seq of the card it waits for, 0 where the stream names none.
    var ask: Int64 = 0
    /// `text` is not to be shown, any more or at all: it was written before the
    /// stream was followed, or its letter did not come.
    var over: Bool = false
}

// What a crew member writes is mail: no log holds it.
extension Written: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "Written(\(state), answers: \(answers), over: \(over))" }

    var debugDescription: String { description }

    var customMirror: Mirror {
        Mirror(self, children: [:])
    }
}

/// What stands after `line` of the stream of `route`, where `before` stood.
func standing(_ before: Written?, then line: WritingLine, route: ConversationRoute) -> Written? {
    // A line without a state, or with one this app does not know, leaves it.
    guard let state = WritingState(rawValue: line.state) ?? before?.state else { return before }
    // A line with a state says the card too: one that names none names none.
    let ask = line.state.isEmpty ? before?.ask ?? 0 : line.ask
    if let text = line.text {
        // A finished text that nothing was seen of before is no answer being
        // written: its letter has come, or comes by itself.
        let seen = before.map { !$0.over && $0.answers == line.answers } ?? false
        return Written(route: route, state: state, text: text, answers: line.answers, ask: ask, over: state == .ready && !seen)
    }
    guard var after = before else { return nil }
    after.state = state
    after.ask = ask
    after.text += line.more
    return after
}

/// The words under a live letter: what its member is doing.
enum Doing: String, Sendable {
    case writing = "Writing"
    case working = "Working"
    /// It waits for a yes that cannot be given here.
    case asksAtItsChat = "Asks at its own chat"
    case waitingOnYou = "Waiting on you"
    /// It waits on a card that is the operator's, on another person's phone.
    case waitsForOperator = "Waits for the operator"

    /// It goes on by itself: nobody has to do anything.
    var moves: Bool { self == .writing || self == .working }
}

/// The answer that grows as the last letter of the thread.
struct LiveLetter: Equatable, Sendable {
    /// The seq of the person's letter that it answers.
    var answers: Int64
    /// As far as it is written, in Markdown; empty where only `doing` stands.
    var text: String
    /// Nil where there is nothing to say: it is written and its letter on the
    /// way, or the yard is away.
    var doing: Doing?
}

extension LiveLetter: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "LiveLetter(answers: \(answers), \(doing?.rawValue ?? "nothing said"))" }

    var debugDescription: String { description }

    var customMirror: Mirror {
        Mirror(self, children: [:])
    }
}

/// What of the stream stands in a conversation.
struct Growing: Equatable, Sendable {
    var letter: LiveLetter? = nil
    /// The thread's own line of the member at work does not speak: the stream
    /// says what they do, and knows it sooner.
    var quiet = false
}

/// What of `written` stands under `letters`, the thread's, oldest first. Only an
/// answer to a letter of the person's among them does: the stream is the
/// member's and not the conversation's, and what they write to someone else, or
/// to nobody, would grow here and never become a letter here. Once a letter of
/// the member's answers the same one, the answer is that letter. While the yard
/// is `away` the words stand, and nothing is said of who is at them.
func growing(_ written: Written?, under letters: [Shown], board: Board?, away: Bool) -> Growing {
    guard let written else { return Growing() }
    let asked = written.answers != 0 && letters.contains { $0.mine && $0.seq == written.answers }
    let come = asked && letters.contains { !$0.mine && $0.answered == written.answers }
    let ready = written.state == .ready
    var letter: LiveLetter? = nil
    if asked, !come, !written.over, !(ready && written.text.allSatisfy(\.isWhitespace)) {
        letter = LiveLetter(answers: written.answers, text: written.text, doing: away ? nil : doing(written, board: board))
    }
    // The letter can come a moment before the stream says that it is written.
    return Growing(letter: letter, quiet: letter != nil || ready || (come && written.state == .writing))
}

/// What the member of `written` is doing, in words. The card is the program's
/// word, so the person is called only where the yard's own queue has it, from
/// this member and waiting on them.
private func doing(_ written: Written, board: Board?) -> Doing? {
    switch written.state {
    case .writing: return .writing
    case .working: return .working
    case .ready: return nil
    case .asking:
        guard written.ask != 0, let board else { return .asksAtItsChat }
        if board.waitingAsks.contains(where: { $0.ask == written.ask && $0.asker == written.route.with }) { return .waitingOnYou }
        return board.isOperators ? .asksAtItsChat : .waitsForOperator
    }
}

/// Follows what a crew member writes while their conversation is on the screen.
@MainActor
@Observable
final class WritingFollower {
    private(set) var written: Written? = nil {
        didSet { awaitLetter() }
    }

    /// Each follow's own number: one that another took over from writes nothing.
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var late: Task<Void, Never>? = nil
    /// How many letters went to the member: each asks again for a stream that
    /// was refused.
    @ObservationIgnored private var letters = 0
    @ObservationIgnored private var refused: AsyncStream<Void>.Continuation? = nil
    @ObservationIgnored private let wait: @Sendable (Duration) async throws -> Void

    init(wait: @escaping @Sendable (Duration) async throws -> Void) {
        self.wait = wait
    }

    /// A letter went to the member.
    func sent() {
        letters += 1
        refused?.finish()
    }

    /// The conversation is left, or another is opened.
    func forget() {
        // Set only where it changes: a set, even to the same, draws again.
        if written != nil { written = nil }
    }

    /// Follows the member of `route` until its task is cancelled, with one
    /// stream at a time. One that was cut, and a yard not reached, are asked
    /// again as a session's Screen is, what was written standing meanwhile. The
    /// yard's own no is an answer, said nowhere: it is asked again only once a
    /// letter is sent, or by whoever calls this again.
    func follow(_ route: ConversationRoute, on yard: @MainActor () -> (any Followed)?) async {
        turn += 1
        let own = turn
        defer { if own == turn { late?.cancel() } }
        if written?.route != route { forget() }
        awaitLetter()
        while !Task.isCancelled, own == turn {
            let before = letters
            let again = await ask(route, yard(), own)
            guard !Task.isCancelled, own == turn else { return }
            if let again {
                do { try await wait(again) } catch { return }
            } else {
                forget()
                if letters == before { await nextLetter() }
            }
        }
    }

    /// Follows one stream to its end, and says in how long to ask for the next:
    /// nil where the yard said no.
    private func ask(_ route: ConversationRoute, _ yard: (any Followed)?, _ own: Int) async -> Duration? {
        guard let yard else { return screenAgain }
        let lines: AsyncThrowingStream<WritingLine, Error>
        do {
            lines = try await yard.writing(member: route.with)
        } catch {
            let error = downError(error)
            if case .busy(let retryAfter) = error { return retryAfter }
            return error.notReached ? screenAgain : nil
        }
        do {
            for try await line in lines {
                guard !Task.isCancelled, own == turn else { return nil }
                let after = line.ended == nil ? standing(written, then: line, route: route) : nil
                // The beat changes nothing, and is not to draw anything.
                if after != written { written = after }
            }
        } catch {
            // Cut: what was written stands until the next stream's first line.
            if case .busy(let retryAfter) = downError(error) { return retryAfter }
        }
        return screenAgain
    }

    /// Counts `letterLate` from where a text that stands is finished, anew at
    /// each change: after it the words go, where the letter has not come.
    private func awaitLetter() {
        late?.cancel()
        late = nil
        guard let finished = written, finished.state == .ready, !finished.over else { return }
        late = Task { [weak self, wait] in
            do { try await wait(letterLate) } catch { return }
            guard let self, !Task.isCancelled, written == finished else { return }
            written?.over = true
        }
    }

    private func nextLetter() async {
        let (sent, sender) = AsyncStream<Void>.makeStream()
        refused = sender
        for await _ in sent {}
    }
}
