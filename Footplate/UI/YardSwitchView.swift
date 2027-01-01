import SwiftUI

// The yard drawer (the one-header design, 3.3), which `SidePanel` carries over
// the places. Its head says `Yards` and how many are paired, or in a demo how
// many are the demo's. Under it stands each paired yard by its name (the name
// the person gave it, else the account's own by the yard's own, a yard of its
// own by its address's host and port) with its waiting count as words or its
// follow's word, the selected one marked by the rust yard line at its left; an
// unreachable yard stays selectable. A row's second line says the user and,
// where the yard's calls go sealed, how its key came to stand (`sealed (in
// place)` with the line that lasts under it), or that it could not be sealed.
// The selected yard's row has a chevron and opens a menu of Rename this yard
// and Forget this yard; the demo's has neither, since it is nothing to rename
// or forget. Pair another yard, which in a demo is Pair a real yard, is the
// list's last row.
// Under the list, on the sunken surface, stands the selected yard's own: its
// name, and for the device that is its operator's the Providers entry and the
// yard's switches, for any other one line that says whose they are. It is
// pinned to the panel's foot where that leaves the list room; elsewhere, on a
// small phone or at a large text size, it follows the rows in their scroll, so
// the rows are never pushed out.
struct YardSwitchView: View {
    var state: InboxState
    var onSelect: (String) -> Void = { _ in }
    var onPairAnother: () -> Void = {}
    var onPairAgainByQR: () -> Void = {}
    var onRename: () -> Void = {}
    var onForget: () -> Void = {}
    var onSwitch: (SettingSwitch, Bool) -> Void = { _, _ in }
    var onProviders: () -> Void = {}
    /// Every button and switch here takes its press through this: the drawer's
    /// swipe may begin on one.
    @Environment(\.panelPress) private var press
    /// What a pinned foot leaves the list at the least: two yards of 64 and
    /// Pair another yard's 48, as tall as the person's text makes them.
    @ScaledMetric private var listRoom: CGFloat = 176

    // The rows scroll: a person with a dozen yards has more rows than the
    // panel is tall, and Pair another yard is the last of them. The selected
    // yard's own is pinned below the list where that leaves the list its room,
    // so the operator's entries stay in reach at any scroll. The switches'
    // sentences alone take most of a small phone's panel, and of any phone's
    // at the larger text sizes, where a pinned foot would leave the rows none:
    // there the foot follows them in the one scroll instead, the rows first,
    // then Pair another yard, then the foot.
    var body: some View {
        VStack(spacing: 0) {
            head
            ViewThatFits(in: .vertical) {
                ZStack(alignment: .top) {
                    // What must fit is the list's room over the foot as it
                    // stands with no change underway or refused: a line that
                    // comes under a switch takes from the list, and never
                    // moves the foot the person is pressing in.
                    VStack(spacing: 0) {
                        Color.clear.frame(height: listRoom)
                        foot(settled: true)
                    }
                    .hidden()
                    VStack(spacing: 0) {
                        ScrollView {
                            list
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(idealHeight: 0, maxHeight: .infinity)
                        foot()
                    }
                }
                ScrollView {
                    VStack(spacing: 0) {
                        list
                        foot()
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .foregroundStyle(ThemeColor.textPrimary.color)
    }

    private var hairline: some View {
        Rectangle()
            .fill(ThemeColor.borderSubtle.color)
            .frame(height: 1)
    }

    private var head: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Yards")
                    .themeType(.section)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(state.yardsCount)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 8)
            .clearOfWindowControls()
            hairline
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(state.yards, id: \.name) { yard in
                VStack(alignment: .leading, spacing: 0) {
                    yardButton(yard)
                    // The line that lasts beside `sealed (in place)`, whole:
                    // it is two sentences, so it wraps and is never cut.
                    if let caveat = yard.channelCaveat {
                        Text(caveat)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                    }
                    if yard.canPairAgainByQR {
                        Button("Pair again by QR") { press { onPairAgainByQR() } }
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textAccent.color)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                            .padding(.leading, 20)
                            .buttonStyle(.plain)
                    }
                    hairline
                }
            }
            // The next yard to come. The demo yard is nothing to pair
            // another beside, and pairing a real one is what leaving it is
            // for.
            Button {
                press { onPairAnother() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(ThemeColor.textAccent.color)
                        .accessibilityHidden(true)
                    Text(state.demo ? "Pair a real yard" : "Pair another yard")
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let error = state.error {
                Text(error)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textError.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A tap on a yard selects it, and the drawer shuts; on the selected one
    /// it opens what can be done to it. The demo's is the selected yard of
    /// nothing to do, so it only shuts.
    @ViewBuilder
    private func yardButton(_ yard: YardRow) -> some View {
        if yard.selected, !state.demo {
            Menu {
                Button("Rename this yard") { press { onRename() } }
                Button("Forget this yard", role: .destructive) { press { onForget() } }
            } label: {
                label(of: yard, chevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isSelected)
            .accessibilityHint("Rename or forget this yard")
        } else {
            Button {
                press { onSelect(yard.name) }
            } label: {
                label(of: yard, chevron: false)
            }
            .buttonStyle(.plain)
            // The rust line says which yard is current to the eyes; this
            // says it to VoiceOver, and to the by-hand UI tests.
            .accessibilityAddTraits(yard.selected ? .isSelected : [])
        }
    }

    private func label(of yard: YardRow, chevron: Bool) -> some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(yard.selected ? ThemeColor.accent.color : ThemeColor.surfaceApp.color)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    // A yard of its own is called by its address, and a long
                    // host loses its middle, not the port that tells two on
                    // one host apart.
                    Text(yard.title)
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if chevron {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(ThemeColor.textSecondary.color)
                            .accessibilityHidden(true)
                    }
                }
                Text(yard.channelNote.map { "\(yard.user) · \($0)" } ?? yard.user)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
            .padding(.horizontal, 17)
            Spacer()
            if let waiting = yard.waiting {
                Text(waiting)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textAccent.color)
                    .padding(.trailing, 20)
            } else if let word = yard.word {
                Text(word)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .padding(.trailing, 20)
            }
        }
        // At least 64, and as tall as its two lines need. The yard line takes
        // any height it is offered, so the row is fixed to its own height, not
        // left a share of the screen.
        .frame(minHeight: 64)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
    }

    /// The selected yard's own: nothing where the yard is not read, since
    /// until then its operator's device cannot be told from a member's.
    /// `settled` is the foot without what a change underway or refused says.
    @ViewBuilder
    private func foot(settled: Bool = false) -> some View {
        if state.providers || !state.switches.isEmpty || state.notOperator {
            VStack(alignment: .leading, spacing: 0) {
                Text(state.headYard)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
                if state.providers {
                    Button {
                        press { onProviders() }
                    } label: {
                        HStack(spacing: 8) {
                            Text("Providers")
                                .themeType(.label)
                                .foregroundStyle(ThemeColor.textPrimary.color)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(ThemeColor.textSecondary.color)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                ForEach(state.switches, id: \.of) { row in
                    SwitchRowView(row: settled ? SwitchRow(of: row.of, on: row.on) : row, onChange: { on in press { onSwitch(row.of, on) } })
                        .padding(.bottom, 8)
                }
                if state.notOperator {
                    Text(operatorsOnlyLine)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 12)
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ThemeColor.surfaceSunken.color.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { hairline }
        }
    }
}

/// What the foot says to a device that is no operator's, in place of the
/// entries it is not offered.
let operatorsOnlyLine = "Providers and Shell cards are the operator's"

/// One of the yard's switches (yardr-dstz): the platform's switch in yardr's
/// accent, rust when on as the design's Switch is, with its label and the
/// app's own sentence under it. It stands as the model says: a press that
/// the unlock cancels or the yard refuses leaves it as it was, since only the
/// yard's answer turns it.
private struct SwitchRowView: View {
    var row: SwitchRow
    var onChange: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
                .padding(.bottom, 8)
            Toggle(isOn: Binding(get: { row.on }, set: { onChange($0) })) {
                Text(row.of.label)
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textPrimary.color)
            }
            .tint(ThemeColor.accent.color)
            .frame(minHeight: 48)
            .disabled(row.turning != nil)
            // A person with VoiceOver hears the sentence the others read
            // under the switch before they turn it on.
            .accessibilityHint(row.of.sentence)
            Text(row.of.sentence)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .fixedSize(horizontal: false, vertical: true)
            if let turning = row.turning {
                Text(turning ? "Turning on…" : "Turning off…")
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
            if let said = row.said {
                Text(said)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textError.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
