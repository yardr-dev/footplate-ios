import Foundation

// What the demo's yardmaster writes back to a letter, and how it comes to be
// written (after Android's demo/DemoWriter.kt): a word about to look, a tool
// that runs, and then the answer, word by word, before it is posted as the
// letter it is. It says what the demo is, since it is the same whatever was
// asked.

/// Writes the answers one after another. `say` is told each line of the stream
/// and `post` the letter an answer is to and the whole of it; `wait` lets the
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

    private let letters: AsyncStream<Int64>.Continuation
    private let writing: Task<Void, Never>

    init(
        wait: @escaping @Sendable (Duration) async throws -> Void,
        say: @escaping @Sendable (WritingLine) -> Void,
        post: @escaping @Sendable (Int64, String) -> Void
    ) {
        let (waiting, letters) = AsyncStream<Int64>.makeStream()
        self.letters = letters
        writing = Task {
            @Sendable func write(_ message: String, to letter: Int64) async throws {
                say(WritingLine(state: "writing", answers: letter, text: ""))
                // Each word with the white space after it.
                for word in message.matches(of: /\S+\s*/) {
                    say(WritingLine(more: String(word.output)))
                    try await wait(.milliseconds(110))
                }
            }
            for await letter in waiting {
                do {
                    say(Self.opening(letter))
                    try await wait(.milliseconds(1200))
                    try await write(Self.first, to: letter)
                    say(WritingLine(state: "working", tool: "Bash"))
                    try await wait(.milliseconds(1800))
                    try await write(Self.answer, to: letter)
                    say(WritingLine(state: "ready"))
                    try await wait(.milliseconds(300))
                    post(letter, Self.answer)
                } catch {
                    // The demo is left.
                    return
                }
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

    func close() {
        letters.finish()
        writing.cancel()
    }
}
