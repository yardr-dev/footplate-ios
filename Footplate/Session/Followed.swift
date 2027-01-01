import Foundation

// One followed yard as the models see it: its state, and the calls a
// screen makes, each as the user `/user/me` answered (design 3.5,
// after Android's session/Followed.kt). `Follower` is the app's; the
// model tests give one of their own, over plain state.

@MainActor
protocol Followed: AnyObject {
    var state: YardState { get }
    var origin: String { get }
    var name: String { get }

    /// Whether its calls are sealed inside the yard's channel: the door an
    /// approval crosses.
    var sealed: Bool { get }

    func observe(_ observer: @escaping @MainActor (YardState) -> Void) -> UUID
    func removeObserver(_ id: UUID)

    /// Tries now a yard that stopped; on a live stream it only opens the
    /// stream again (`Follower.retry`).
    func retry()

    /// The newest `limit` letters with `with` older than the seq
    /// `before` (0: the newest of all), oldest first.
    func conversation(with: String, limit: Int64, before: Int64) async throws -> Page

    /// Sends a letter, carrying the files `files` names by the
    /// hash `putBlob` answered; nothing answers, and its `mail`
    /// event follows.
    func mail(to: String, text: String, files: [MailFile]) async throws

    /// Puts `emoji` on the letter `seq`, or takes the user's reaction away
    /// where it is empty; nothing answers, and its `reaction` event follows.
    func react(seq: Int64, emoji: String) async throws

    /// Gives the yard a file, so a letter can carry it.
    func putBlob(_ bytes: Data) async throws -> BlobRef

    /// The bytes the yard holds under `hash`: nil for a hash it
    /// holds no more, and for one that is not a 64-character ASCII
    /// SHA-256 hex digest.
    func blob(hash: String) async throws -> Data?

    /// Marks the user's mail read through `through`.
    func ackInbox(through: Int64) async throws

    /// The yard's notices to the user, all the yard keeps.
    func notifications() async throws -> Notifications

    func ackNotifications(through: Int64) async throws

    /// The crew again, on an event that says less than what changed.
    func crew() async throws -> [CrewMember]

    /// The user's open decisions again, on a `noted` event and at a
    /// put-aside ask's return: the open asks, and the decided only where
    /// the yard answered the whole queue (a yard from before
    /// `UserOpenAsks`).
    func openAsks() async throws -> OpenQueue

    /// The user's whole queue, the decided history with the open asks:
    /// read where the Decide place shows it (`Mailroom.fetchWhole`).
    func asks() async throws -> Asks

    /// One bead whole, with its asks' options, recommendation and state.
    func pages() async throws -> [PageRow]
    func addNote(bead: String, text: String) async throws
    /// A comment on a slide or a frame of a page, `at` its `<file hash>#<id>`.
    func commentPage(bead: String, text: String, at: String) async throws

    /// The links that show a page to someone outside, first made first: the
    /// yard decides who may read them. Their addresses are the caller's to hold
    /// in a screen's memory and nowhere else.
    func linksOfPage(_ page: String) async throws -> [OutsideLink]
    /// Makes such a link, `version` 0 following the current one, and answers
    /// its address, which the caller holds in a screen's memory and nowhere
    /// else.
    func makePageLink(page: String, version: Int64, days: Int) async throws -> MadeOutsideLink
    /// Ends one link of a page.
    func endPageLink(page: String, link: String) async throws

    func bead(_ bead: String) async throws -> Bead

    /// The flows view, read-only: the depots as lines with the open
    /// beads on each, as the device's user may see them.
    func flows() async throws -> Flows

    /// The yard's beads, depots, lines and crew that carry the words;
    /// `full` and `all` look further (`YardClient.search`).
    func search(words: String, full: Bool, all: Bool) async throws -> Found

    /// One depot's line, whole: its flows with their stages, who serves
    /// each stage, the stage files and the prompts. The operator's to
    /// read, and the yard's own words where it is not.
    func line(depot: String) async throws -> DepotLine

    /// The operator's provider kinds and sign-in ways.
    func providers() async throws -> ProvidersBoard

    /// The operator's provider status, including kinds whose sign-in was lost.
    func providerStatus() async throws -> ProviderStatusBoard

    /// Files a provider step, for example a harness sign-in.
    func providerStep(kind: String, step: String) async throws -> ProviderStepResult

    /// What a session's pane shows as it changes, open once the yard has
    /// answered: anything else is thrown. The operator's to watch.
    func screen(session: String) async throws -> AsyncThrowingStream<ScreenLine, Error>

    /// What a crew member writes as they write it, open once the yard has
    /// answered: anything else is thrown, a yard with no live text among it.
    func writing(member: String) async throws -> AsyncThrowingStream<WritingLine, Error>

    /// What a session shows now, read once.
    func sessionScreen(session: String) async throws -> SessionScreen

    /// What the agent of a session did last, in its own words. The
    /// operator's to read.
    func sessionAction(session: String) async throws -> SessionAction

    /// Cancels the turn a running agent is in, the operator's to call. An
    /// answer says that the interrupt was sent, not that the turn has ended.
    func interrupt(session: String) async throws

    /// Picks `option`, or every option in `picks` on an ask that takes several
    /// (`picks` sent only when two or more are picked, and `option` alone for
    /// one), with `words` beside it; `weighed` only after a passed gate on a
    /// weighty pick. `shown` is how many of the card's follow-on commands the
    /// screen drew when the person picked: the yard holds a pick to the card's
    /// count.
    func answer(bead: String, ask: Int64, option: Int64, words: String, weighed: Bool, shown: Int, picks: [Int64]) async throws

    /// Approves a run ask, with `weighed` after a passed gate, and `shown`
    /// as `answer` has it. Where the ask was a `user device pair` card,
    /// answers the pairing it opened: the approval's one answer, which the
    /// yard reads back to no one, so the caller holds it in a screen's
    /// memory and nowhere else. Where it carried follow-ons, answers which
    /// of them ran and which wait.
    @discardableResult
    func approve(bead: String, ask: Int64, weighed: Bool, shown: Int) async throws -> Approved

    /// Ends the open pairing of the user this device is, as the screen
    /// that shows an approved pairing's code ends it.
    func endPairing() async throws

    /// Gives the secrets of a card the phone offers, each name of the
    /// ask's `secret.env` to what was typed, with `weighed` after a
    /// passed gate: the login's code anywhere, any other where the yard
    /// is reached sealed.
    func give(bead: String, ask: Int64, values: [String: String], weighed: Bool) async throws

    /// The value a code card shows, read from the yard as the user the card
    /// is to: the one place it comes from, and to be held in a screen's
    /// memory and nowhere else.
    func loginCode(bead: String, ask: Int64) async throws -> LoginCode

    /// Later: the ask is put aside.
    func later(bead: String, ask: Int64) async throws

    /// Decline: the ask ends with no option picked.
    func decline(bead: String, ask: Int64, words: String) async throws

    /// Turns the yard's switch `key` on or off, and answers where it stands
    /// now. `weighed` only after a passed gate on an on; an off sends none.
    func setSwitch(key: String, on: Bool, weighed: Bool) async throws -> SwitchChange
}

extension Followed {
    func writing(member: String) async throws -> AsyncThrowingStream<WritingLine, Error> { throw ApiError.noDevice }
    func providers() async throws -> ProvidersBoard { ProvidersBoard() }
    func providerStatus() async throws -> ProviderStatusBoard { ProviderStatusBoard() }
    func providerStep(kind: String, step: String) async throws -> ProviderStepResult { ProviderStepResult() }
}
