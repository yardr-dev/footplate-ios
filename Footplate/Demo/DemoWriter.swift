import Foundation
import os

// What the demo's yardmaster writes back to a letter, and how it comes to be
// written (after Android's demo/DemoWriter.kt): a word about to look, a tool
// that runs, and then the answer, word by word, before it is posted as the
// letter it is. It says what the demo is, since it is the same whatever was
// asked. In the first of them they stop to ask for a command's permission, and
// go on once the card is decided.

/// Writes the answers one after another. `say` is told each line of the answer
/// to a letter and `post` the whole of it; `ask` files the card that answer
/// waits for and says its number, nil where it asks for none; `wait` lets the
/// time between two lines go by.
final class DemoWriter: Sendable {
    static let first = "Let me look at the yard first."

    static let answer = """
    Your letter is here, and this is how an answer comes: it grows **as it is written**, and then it is a letter like any other.

    - The yardmaster reads what you wrote
    - looks at the beads it is about
    - and writes back while you watch

    This yard is made up, so nobody starts work on it. In a yard of your own they would.
    """

    /// The answer being written: what ends it, and what it is told of the
    /// cards decided.
    private struct Turn {
        var letter: Int64
        var task: Task<Void, Error>
        var decided: AsyncStream<Int64>.Continuation
    }

    private let letters: AsyncStream<Int64>.Continuation
    private let writing: Task<Void, Never>
    private let turn: OSAllocatedUnfairLock<Turn?>

    init(
        wait: @escaping @Sendable (Duration) async throws -> Void,
        say: @escaping @Sendable (Int64, WritingLine) -> Void,
        ask: @escaping @Sendable (Int64) -> Int64? = { _ in nil },
        post: @escaping @Sendable (Int64, String) -> Void
    ) {
        let (waiting, letters) = AsyncStream<Int64>.makeStream()
        self.letters = letters
        let turn = OSAllocatedUnfairLock<Turn?>(initialState: nil)
        self.turn = turn
        writing = Task {
            @Sendable func write(_ message: String, to letter: Int64) async throws {
                say(letter, WritingLine(state: "writing", answers: letter, text: ""))
                // Each word with the white space after it.
                for word in message.matches(of: /\S+\s*/) {
                    say(letter, WritingLine(more: String(word.output)))
                    try await wait(.milliseconds(110))
                }
            }
            @Sendable func answer(_ letter: Int64, decided: AsyncStream<Int64>) async throws {
                say(letter, Self.opening(letter))
                try await wait(.milliseconds(1200))
                try await write(Self.first, to: letter)
                say(letter, WritingLine(state: "working", tool: "Bash"))
                if let card = ask(letter) {
                    say(letter, WritingLine(state: "asking", tool: "Bash", ask: card))
                    // Until it is decided, or the turn is stopped, which ends
                    // the stream.
                    for await told in decided where told == card { break }
                    try Task.checkCancellation()
                    say(letter, WritingLine(state: "working", tool: "Bash"))
                }
                try await wait(.milliseconds(1800))
                try await write(Self.answer, to: letter)
                say(letter, WritingLine(state: "ready"))
                try await wait(.milliseconds(300))
                post(letter, Self.answer)
            }
            for await letter in waiting {
                // A task of its own, so that a stop ends this answer alone.
                let (decided, told) = AsyncStream<Int64>.makeStream()
                let one = Task { try await answer(letter, decided: decided) }
                turn.withLock { $0 = Turn(letter: letter, task: one, decided: told) }
                // The demo left ends it too.
                await withTaskCancellationHandler { _ = await one.result } onCancel: { one.cancel() }
                turn.withLock { $0 = nil }
            }
        }
    }

    /// The line an answer to `letter` begins with.
    static func opening(_ letter: Int64) -> WritingLine {
        WritingLine(state: "working", answers: letter, text: "")
    }

    func answer(_ letter: Int64) {
        letters.yield(letter)
    }

    /// The card `ask` is decided: the answer that waits for it goes on.
    func decided(_ ask: Int64) {
        turn.withLock { _ = $0?.decided.yield(ask) }
    }

    /// Ends the answer being written and says which letter it was to; nil where
    /// none is.
    func stop() -> Int64? {
        turn.withLock { turn in
            turn?.task.cancel()
            return turn?.letter
        }
    }

    func close() {
        letters.finish()
        writing.cancel()
    }
}
