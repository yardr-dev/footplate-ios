import SwiftUI

struct StillPosition: Equatable {
    var card: DecisionRoute
    var frame: CGRect
}

/// Buttons take a tap only once they have stood still on the screen for half a
/// second (footplate-ios-81sz, after Android's ui/StillGate.kt): the words over
/// them grow, and a tap meant for something else must not allow a command.
@MainActor
final class StillGate {
    static let hold: Duration = .milliseconds(500)

    private let now: () -> ContinuousClock.Instant
    private var card: DecisionRoute? = nil
    private var place: CGRect? = nil
    private var since: ContinuousClock.Instant? = nil

    init(now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now }) {
        self.now = now
    }

    /// Where the buttons of `card` stand now, in the window's space.
    func stands(for card: DecisionRoute, at place: CGRect) {
        if self.card != card {
            self.card = card
            self.place = nil
            since = nil
        }
        guard place != self.place else { return }
        self.place = place
        since = now()
    }

    /// The question went away: another visit must stand for its own half second.
    func reset() {
        card = nil
        place = nil
        since = nil
    }

    /// Runs `action` where the buttons have stood where they are long enough.
    func tap(_ action: () -> Void) {
        guard let since, now() - since >= StillGate.hold else { return }
        action()
    }
}
