import Foundation

// The rules of a provider's usage windows, as footplate-android's Limits.kt
// reads them, which are the yard's own `Window`'s. What a provider does not
// say is left out: a window with nothing to measure draws no bar.

extension UsageWindow {
    /// Whether nothing is left of the window: the used share is at least 100,
    /// or the count has reached a limit above zero. A reset that has already
    /// passed does not clear it.
    var usedUp: Bool {
        if let usedPercent, usedPercent >= 100 { return true }
        if let used, let limit, limit > 0 { return used >= limit }
        return false
    }

    /// Whether the window is burned past the share of it that has passed. A
    /// missing target is not over pace, and equal to the target is not over.
    /// Where the provider said a percent, that is the share; a count reads
    /// the same in two numbers.
    var overTarget: Bool {
        guard let targetPercent else { return false }
        if let usedPercent { return usedPercent > targetPercent }
        guard let used, let limit, limit > 0 else { return false }
        return used * 100 / limit > targetPercent
    }

    /// The label, and the model after it where the window counts for one model
    /// alone and the label does not end with it already: the yard sends
    /// `Weekly Fable` with `model` `Fable`, and it is named once.
    var name: String {
        let label = self.label.trimmingCharacters(in: .whitespaces)
        let model = self.model.trimmingCharacters(in: .whitespaces)
        if model.isEmpty { return label }
        let words = label.lowercased()
        if words == model.lowercased() || words.hasSuffix(" " + model.lowercased()) { return label }
        return label.isEmpty ? model : "\(label) \(model)"
    }

    /// How far the window is used: a whole percent where the provider said
    /// one, else the count of its limit. Never 100 for a window that is not at
    /// least 100, which 99.6 is not. Empty where the provider said neither.
    var amount: String {
        if let usedPercent { return "\(wholePercent(usedPercent))%" }
        if let used, let limit, limit > 0 { return "\(counted(used)) of \(counted(limit))" }
        return ""
    }

    /// How much of the bar is filled, from 0 to 1: all of it while used up.
    var filled: Double {
        if usedUp { return 1 }
        if let usedPercent { return Double(min(wholePercent(usedPercent), 100)) / 100 }
        if let used, let limit, limit > 0 { return min(max(used / limit, 0), 1) }
        return 0
    }

    /// Where the pace tick stands, from 0 to 1, where the provider said one.
    var tick: Double? {
        targetPercent.map { min(max($0.rounded(), 0), 100) / 100 }
    }

    /// A window with nothing to measure draws no bar.
    var hasBar: Bool {
        usedPercent != nil || targetPercent != nil || (used != nil && (limit ?? 0) > 0)
    }

    /// When the window resets, as a duration from `now`: `resets in 2h 10m`.
    /// The two largest units, a zero part left out, and a minute at least while
    /// any of it remains. Nothing once it has passed, or where the provider
    /// named no reset.
    func resets(at now: Date) -> String {
        guard let then = parseInstant(resetsAt) else { return "" }
        let seconds = Int(then.timeIntervalSince(now))
        if seconds <= 0 { return "" }
        let total = max(seconds / 60, 1)
        let days = total / (24 * 60)
        let hours = total % (24 * 60) / 60
        let minutes = total % 60
        let span = switch (days, hours, minutes) {
        case let (days, hours, _) where days > 0 && hours > 0: "\(days)d \(hours)h"
        case let (days, _, _) where days > 0: "\(days)d"
        case let (_, hours, minutes) where hours > 0 && minutes > 0: "\(hours)h \(minutes)m"
        case let (_, hours, _) where hours > 0: "\(hours)h"
        default: "\(minutes)m"
        }
        return "resets in \(span)"
    }

    /// The yard may send any number, and one that no `Int` holds must not trap.
    private func wholePercent(_ percent: Double) -> Int {
        let whole = Int(min(max(percent.rounded(), 0), 1_000_000))
        return percent < 100 ? min(whole, 99) : whole
    }

    private func counted(_ value: Double) -> String {
        value == value.rounded() && abs(value) < 1e15 ? String(Int64(value)) : String(value)
    }
}

/// When the yard last told of a row's windows: `as of 5m ago`, `as of now`.
/// Nothing for a time that cannot be read. A time still to come is `as of now`.
func asOf(_ at: String, now: Date) -> String {
    guard let then = parseInstant(at) else { return "" }
    let minutes = Int(now.timeIntervalSince(then) / 60)
    if minutes < 1 { return "as of now" }
    if minutes < 60 { return "as of \(minutes)m ago" }
    if minutes < 24 * 60 { return "as of \(minutes / 60)h ago" }
    return "as of \(minutes / (24 * 60))d ago"
}
