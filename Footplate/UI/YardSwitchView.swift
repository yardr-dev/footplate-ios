import SwiftUI

// The yard switch (design 3.5): each paired yard by its name (the name
// the person gave it, else the account's own by the yard's own, a yard
// of its own by its address's host and port) with its waiting count as
// words or its follow's word, the selected one marked by the rust yard
// line at its left; an unreachable yard stays selectable. A row's second
// line says the user and, where the yard's calls go sealed, how its key
// came to stand (`sealed (in place)` with the line that lasts under it),
// or that it could not be sealed. Pair another yard, Rename this yard
// and Forget this yard stand under the rows, and under them the Shell
// cards switch of the selected yard, for the device that is its operator's.
struct YardSwitchView: View {
    var state: InboxState
    var onSelect: (String) -> Void = { _ in }
    var onPairAnother: () -> Void = {}
    var onPairAgainByQR: () -> Void = {}
    var onRename: () -> Void = {}
    var onPages: () -> Void = {}
    var onForget: () -> Void = {}
    var onShellCards: (Bool) -> Void = { _ in }
    var onProviders: () -> Void = {}

    // The rows and the buttons under them scroll together: a person with
    // a dozen yards has more rows than the sheet is tall, and the buttons
    // would stand below its edge.
    var body: some View {
        ScrollView {
            content
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .foregroundStyle(ThemeColor.textPrimary.color)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(state.yards, id: \.name) { yard in
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        onSelect(yard.name)
                    } label: {
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(yard.selected ? ThemeColor.accent.color : ThemeColor.surfaceApp.color)
                                .frame(width: 3)
                            VStack(alignment: .leading, spacing: 2) {
                                // A yard of its own is called by its address,
                                // and a long host loses its middle, not the
                                // port that tells two on one host apart.
                                Text(yard.title)
                                    .themeType(.label)
                                    .foregroundStyle(ThemeColor.textPrimary.color)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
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
                        // At least 64, and as tall as its two lines need. The
                        // yard line takes any height it is offered, so the
                        // row is fixed to its own height, not left a share
                        // of the screen.
                        .frame(minHeight: 64)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
                        Button("Pair again by QR", action: onPairAgainByQR)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textAccent.color)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                            .padding(.leading, 20)
                            .buttonStyle(.plain)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                // The demo yard is nothing to rename or forget, and
                // pairing is what leaving it is for.
                if state.demo {
                    Button("Pair a real yard") { onPairAnother() }
                        .buttonStyle(FootplateButtonStyle(primary: false))
                } else {
                    Button("Pair another yard") { onPairAnother() }
                        .buttonStyle(FootplateButtonStyle(primary: false))
                    Button("Rename this yard") { onRename() }
                        .buttonStyle(FootplateButtonStyle(primary: false))
                    Button("Forget this yard") { onForget() }
                        .buttonStyle(FootplateButtonStyle(primary: false))
                }
                Button("Pages", action: onPages)
                    .buttonStyle(FootplateButtonStyle(primary: false))
                if let row = state.shellCards {
                    ShellCardsSwitch(row: row, onChange: onShellCards)
                }
                if state.providers {
                    Button("Providers", action: onProviders)
                        .buttonStyle(FootplateButtonStyle(primary: false))
                }
                if let error = state.error {
                    Text(error)
                        .themeType(.body)
                        .foregroundStyle(ThemeColor.textError.color)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The Shell cards switch (yardr-dstz): the platform's switch in yardr's
/// accent, rust when on as the design's Switch is, with its label and the
/// app's own sentence under it. It stands as the model says: a press that
/// the unlock cancels or the yard refuses leaves it off, since only the
/// yard's answer turns it.
private struct ShellCardsSwitch: View {
    var row: ShellCardsRow
    var onChange: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
                .padding(.bottom, 8)
            Toggle(isOn: Binding(get: { row.on }, set: { onChange($0) })) {
                Text("Shell cards")
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textPrimary.color)
            }
            .tint(ThemeColor.accent.color)
            .frame(minHeight: 48)
            .disabled(row.turning != nil)
            // A person with VoiceOver hears the sentence the others read
            // under the switch before they turn it on.
            .accessibilityHint(shellCardsSentence)
            Text(shellCardsSentence)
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
