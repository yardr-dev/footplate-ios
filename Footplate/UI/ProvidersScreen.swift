import SwiftUI

struct ProvidersScreen: View {
    @Bindable var model: ProvidersModel
    var onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    usage
                    signIns
                    if nothingOffered {
                        Text("Providers are not offered by this yard")
                            .themeType(.body)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .refreshable {
                await model.refresh()
            }
            .background(ThemeColor.surfaceApp.color)
            .navigationTitle("Providers")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", action: onClose)
                }
            }
        }
        .onAppear { model.open() }
        .onDisappear { model.leave() }
    }

    private var nothingOffered: Bool {
        let state = model.state
        return state.usage.isEmpty && !state.usageReading && state.usageError == nil
            && state.rows == nil && !state.reading && state.error == nil
    }

    /// Each account's allowance, above the Sign-ins. The clock moves on by the
    /// minute, so that `resets in` stays true while the sheet stands.
    @ViewBuilder private var usage: some View {
        let sections = model.state.usage
        if let error = model.state.usageError {
            refused(error)
        }
        if !sections.isEmpty {
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                let now = Date()
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(sections) { section in
                        UsageSectionView(section: section, now: now)
                        Rectangle()
                            .fill(ThemeColor.borderSubtle.color)
                            .frame(height: 1)
                    }
                }
            }
        }
        if model.state.usageReading {
            Loading(says: "Reading usage")
        }
    }

    @ViewBuilder private var signIns: some View {
        let state = model.state
        if state.rows != nil || state.reading || state.error != nil {
            Text("Sign-ins")
                .themeType(.section)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .accessibilityAddTraits(.isHeader)
            if let error = state.error {
                refused(error)
            }
            if state.reading, state.rows == nil {
                Loading(says: "Reading sign-ins")
            }
            ForEach(state.rows ?? []) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.label)
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                    if let word = row.word {
                        Text(providerWord(word))
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                    if let action = row.action {
                        Button(actionText(action)) {
                            model.signIn(row)
                        }
                        .buttonStyle(FootplateButtonStyle(primary: false))
                        .disabled(row.busy)
                    }
                    if let refusal = row.refusal {
                        refused(refusal)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            }
        }
    }

    private func refused(_ words: String) -> some View {
        Text(words)
            .themeType(.body)
            .foregroundStyle(ThemeColor.textError.color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func providerWord(_ word: ProviderWord) -> String {
        switch word {
        case .signedIn: "Signed in"
        case .lost: "Sign-in lost"
        case .notSignedIn: "Not signed in"
        case .notInstalled: "Not installed"
        }
    }

    private func actionText(_ action: ProviderAction) -> String {
        switch action {
        case .signIn: "Sign in"
        case .signInAgain: "Sign in again…"
        case .inDecide: "In Decide →"
        }
    }
}

/// One account's allowance, or one provider's where no account claims its rows.
private struct UsageSectionView: View {
    var section: UsageSection
    var now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(section.title)
                .themeType(.section)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            quiet([section.plan, asOf(section.at, now: now)].filter { !$0.isEmpty }.joined(separator: " · "))
            quiet(section.runs)
            if section.lost {
                Text("Sign-in lost")
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textError.color)
            }
            ForEach(Array(section.windows.enumerated()), id: \.offset) { _, window in
                UsageWindowView(window: window, now: now)
                    .padding(.top, 8)
            }
            ForEach(Array(section.reasons.enumerated()), id: \.offset) { _, reason in
                Text(reason)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func quiet(_ words: String) -> some View {
        if !words.isEmpty {
            Text(words)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One usage window: its name and amount, `Used up` where it is, a bar with the
/// pace tick, and when it resets.
private struct UsageWindowView: View {
    var window: UsageWindow
    var now: Date

    var body: some View {
        let spent = window.usedUp
        let over = !spent && window.overTarget
        let resets = window.resets(at: now)
        VStack(alignment: .leading, spacing: 4) {
            // The amount goes under the name where the two do not fit one row,
            // as at a large text size, rather than break their words.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    name
                    Spacer(minLength: 0)
                    figures(spent: spent, over: over)
                }
                VStack(alignment: .leading, spacing: 4) {
                    name
                    HStack(alignment: .firstTextBaseline, spacing: 8) { figures(spent: spent, over: over) }
                }
            }
            if window.hasBar {
                UsageBar(filled: window.filled, tick: window.tick)
            }
            if !resets.isEmpty {
                Text(resets)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(window.name)
            .themeType(.label)
            .foregroundStyle(ThemeColor.textPrimary.color)
    }

    /// The amount, and `Used up` after it.
    @ViewBuilder private func figures(spent: Bool, over: Bool) -> some View {
        if !window.amount.isEmpty {
            Text(window.amount)
                .themeType(.code)
                .foregroundStyle(over ? ThemeColor.textAccent.color : ThemeColor.textPrimary.color)
                .accessibilityLabel(over ? "\(window.amount), over pace" : window.amount)
        }
        if spent {
            Text("Used up")
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textError.color)
        }
    }
}

/// A thin track filled by what is used, with a tick at the pace. It stays in
/// the ink: used up is said in the error colour, and over pace tints the amount.
private struct UsageBar: View {
    var filled: Double
    var tick: Double?

    var body: some View {
        Canvas { context, size in
            let track = CGRect(x: 0, y: (size.height - 4) / 2, width: size.width, height: 4)
            context.fill(Path(roundedRect: track, cornerRadius: 2), with: .color(ThemeColor.borderStrong.color))
            if filled > 0 {
                var used = track
                used.size.width *= CGFloat(filled)
                context.fill(Path(roundedRect: used, cornerRadius: 2), with: .color(ThemeColor.textPrimary.color.opacity(0.45)))
            }
            if let tick {
                let x = min(max(size.width * CGFloat(tick) - 1, 0), max(size.width - 2, 0))
                let mark = CGRect(x: x, y: 0, width: 2, height: size.height)
                context.fill(Path(roundedRect: mark, cornerRadius: 1), with: .color(ThemeColor.textPrimary.color))
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}
