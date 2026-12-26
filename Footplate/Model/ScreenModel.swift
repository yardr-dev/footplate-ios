import Foundation

// A session's Screen, open over the app, read only (the live pane design,
// footplate-fjwn, after footplate's `window/screen.rs`). The stream is asked
// for first, each time the Screen is opened or refreshed; on any answer but
// 200 the pane is read every two seconds in its place, so no yard's version is
// asked after. A stream that was followed and cut is asked for again, and so
// is one of a crew member's whose session ended: they start again under the
// same name. One task does whatever is underway, a stream, a read or a wait:
// shutting the Screen, the app going to the back and Refresh all end it, and
// with it the stream.

/// How long an answered screen stands before it is read again, counted from
/// the answer, and how long until a stream is asked for again.
let screenAgain: Duration = .seconds(2)

/// How much later than the best of its stream a line may come before the
/// stream is let go for another: what a slow link holds back is shown only
/// after all before it, and a new stream begins with the screen as it is now.
let screenBehind: Duration = .seconds(2)

/// The session `session` of the yard named `yard`: a session's agent or a crew
/// member's name, as `SessionScreen` takes it.
struct ScreenRoute: Hashable, Identifiable, Sendable {
    var yard: String
    var session: String

    var id: Self { self }
}

/// What the head says of the screen shown: how it stands to the pane's now.
enum ScreenStanding: Equatable, Sendable {
    /// No answer yet, or none that brought a screen.
    case unsaid
    /// Each change shows as it happens.
    case live
    /// It is read every two seconds.
    case read
    /// It is not the pane's now, and why, where there is a why.
    case notUpdating(String)
    /// The session is over, in the yard's words.
    case ended(String)

    var words: String? {
        switch self {
        case .unsaid: nil
        case .live: "Watching live. Keys go nowhere"
        case .read: "Read every 2 s"
        case .notUpdating: "Not updating"
        case .ended: "Ended"
        }
    }

    /// Why, which the desktop has under the pointer; a phone has none, so the
    /// head says it after the words.
    var why: String? {
        switch self {
        case .notUpdating(let why), .ended(let why): why.isEmpty ? nil : why
        default: nil
        }
    }
}

/// What there is to draw.
enum PaneShown: Equatable, Sendable {
    /// The yard is asked for it.
    case asked
    case here(PaneScreen)
    /// Why there is none, in a line.
    case not(String)
}

/// How late a stream's lines come, by the yard's clock against the phone's:
/// the least of it is the way they take, and what is over that is waiting.
struct ScreenPace {
    private var best: Duration?

    /// Whether the line the yard sent at `at`, which came `came` after the
    /// stream opened, is behind the best of the stream so far.
    mutating func isBehind(at: Duration, came: Duration) -> Bool {
        let late = came - at
        let best = min(best ?? late, late)
        self.best = best
        return late - best > screenBehind
    }
}

@MainActor
@Observable
final class ScreenModel {
    /// How the open Screen is asked for next.
    private enum Ask {
        /// The stream, as the person opens the Screen or refreshes it. Where
        /// it does not open, whatever the answer, the pane is read.
        case stream
        /// The stream again, after one that was followed was cut or fell
        /// behind: a yard that is not reached is asked again, and one that
        /// refuses has the pane read.
        case again
        /// The stream again, after a crew member's session ended: it answers
        /// once they have started again.
        case restarted
        /// The pane, by the call.
        case read
    }

    /// The Screen open now, and whether it stands over a sheet: the cover hangs
    /// on what is in front, and never on the button that opened it, which goes
    /// with the session (`screenCover`).
    private(set) var route: ScreenRoute?
    private(set) var overSheet = false
    /// Opened as a crew member's, one the yard may have hired since it was read.
    @ObservationIgnored private var crew = false
    private(set) var standing = ScreenStanding.unsaid
    /// The pane by the call, or why there is none; the grid has it while a
    /// stream's frames are what is shown.
    private var said = PaneShown.asked
    private var drawn = false
    /// Kept over a Refresh, for how far its frames have reached: the pane does
    /// not get smaller under its reader until the Screen is opened again.
    private var grid = PaneGrid()

    /// The followed yards by name, set by the app once its services stand.
    @ObservationIgnored var followers: @MainActor () -> [String: any Followed]
    @ObservationIgnored private var ask = Ask.stream
    @ObservationIgnored private var underway: Task<Void, Never>?
    /// What was underway when the app went to the back goes on at its return.
    @ObservationIgnored private var paused = false
    private let clock: any Clock
    private let now: @MainActor () -> ContinuousClock.Instant

    init(
        followers: @escaping @MainActor () -> [String: any Followed] = { [:] },
        clock: any Clock = SystemClock(), now: @escaping @MainActor () -> ContinuousClock.Instant = { .now }
    ) {
        self.followers = followers
        self.clock = clock
        self.now = now
    }

    var shown: PaneShown { drawn ? .here(grid.screen) : said }

    /// Opens the session's Screen, over the bead sheet where `overSheet`.
    func open(yard: String, session: String, crew: Bool = false, overSheet: Bool = false) {
        close()
        grid = PaneGrid()
        self.crew = crew
        self.overSheet = overSheet
        route = ScreenRoute(yard: yard, session: session)
        refresh()
    }

    /// Asks as the person does, whatever stopped: what was shown goes, and the
    /// stream is asked for first, since a yard that gave none may give one now.
    func refresh() {
        guard route != nil else { return }
        (said, drawn, standing, ask) = (.asked, false, .unsaid, .stream)
        start()
    }

    func close() {
        stop()
        paused = false
        route = nil
    }

    /// The app left the screen: whatever is underway ends, the stream with it,
    /// and what is shown is the pane's no longer.
    func wentToBack() {
        guard underway != nil else { return }
        stop()
        paused = true
        if standing == .live || standing == .read { standing = .notUpdating("") }
    }

    /// The app is in front again. A Screen that had stopped by itself stays so.
    func cameToFront() {
        guard paused else { return }
        start()
    }

    private func start() {
        stop()
        paused = false
        underway = Task {
            while await step() {}
            if !Task.isCancelled { underway = nil }
        }
    }

    private func stop() {
        underway?.cancel()
        underway = nil
    }

    /// Asks once, in the way that is next, and stays with what answers until
    /// it is over. Whether to ask again.
    private func step() async -> Bool {
        guard let route else { return false }
        guard let yard = followers()[route.yard] else {
            stand(without: "The yard is not followed.")
            return false
        }
        return ask == .read ? await read(route, yard) : await follow(route, yard)
    }

    private func follow(_ route: ScreenRoute, _ yard: any Followed) async -> Bool {
        let lines: AsyncThrowingStream<ScreenLine, Error>
        do {
            lines = try await yard.screen(session: route.session)
        } catch {
            if Task.isCancelled { return false }
            let error = downError(error)
            switch ask {
            case .restarted: return await pause()
            case .again where error.notReached:
                standing = .notUpdating(words(error))
                return await pause()
            default:
                ask = .read
                return true
            }
        }
        let opened = now()
        var pace = ScreenPace()
        do {
            for try await line in lines {
                if Task.isCancelled { return false }
                if let why = line.ended {
                    standing = .ended(why)
                    // A crew member's session starts again under the same name;
                    // a builder's does not.
                    guard isCrew(route, yard) else { return false }
                    ask = .restarted
                    return await pause()
                }
                if let at = line.at, pace.isBehind(at: .milliseconds(at), came: now() - opened) {
                    ask = .again
                    return true
                }
                guard let frame = line.frame else { continue }
                if line.full {
                    grid.full(columns: line.cols, rows: line.rows, frame)
                } else {
                    grid.frame(frame)
                }
                drawn = true
                if standing != .live { standing = .live }
                ask = .again
            }
            if Task.isCancelled { return false }
            standing = .notUpdating("the yard's stream was cut off")
        } catch {
            if Task.isCancelled { return false }
            standing = .notUpdating(words(downError(error)))
        }
        ask = .again
        return await pause()
    }

    private func read(_ route: ScreenRoute, _ yard: any Followed) async -> Bool {
        do {
            let screen = try await yard.sessionScreen(session: route.session)
            if Task.isCancelled { return false }
            let here = PaneShown.here(paneSnapshot(screen.screen))
            if said != here { said = here }
            drawn = false
            if standing != .read { standing = .read }
        } catch {
            if Task.isCancelled { return false }
            let error = downError(error)
            guard case .here = shown else {
                stand(without: words(error))
                return false
            }
            standing = .notUpdating(words(error))
            switch error {
            // The yard's own no: it would say it again.
            case .refused, .notLetIn, .noDevice, .notSignedIn: return false
            default: break
            }
        }
        return await pause()
    }

    private func stand(without why: String) {
        (said, drawn, standing) = (.not("The screen could not be read: \(why)"), false, .unsaid)
    }

    private func isCrew(_ route: ScreenRoute, _ yard: any Followed) -> Bool {
        crew || yard.state.loaded?.crew.contains { $0.name == route.session } == true
    }

    private func pause() async -> Bool {
        try? await clock.sleep(screenAgain)
        return !Task.isCancelled
    }
}
