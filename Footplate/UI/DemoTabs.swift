import SwiftUI

// The tabs over the demo yard (Try a demo): the same four places, under a
// banner on every screen that says plainly the yard is made up, with the
// way out to pairing beside it. The banner stands above the places' headers
// and above the yard drawer too, which opens over the tabs alone. A phone held
// sideways leaves it out, with the header, while its keyboard is up.
struct DemoTabs: View {
    var demo: Demo
    var onLeave: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DemoBanner(onLeave: onLeave)
                .modifier(LeftOutWhileTypingSideways())
            TabsView(
                nav: demo.nav, inbox: demo.inbox, records: demo.records, conversation: demo.conversation,
                decisions: demo.decisions, decision: demo.decision, line: demo.line, pair: demo.pair,
                signIn: demo.signIn, notifier: demo.notifier, links: demo.links, screens: demo.screens,
                films: demo.films
            )
        }
    }
}

/// What the demo says of itself: one quiet row above the places, a
/// hairline under it, and **Pair a real yard** to leave.
struct DemoBanner: View {
    private static let sentence = "Demo yard: the crew, mail and beads are made up, and nothing leaves this phone"

    var onLeave: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        // The words and the button side by side, and one over the other
        // where the text is too large for both to have room, unless the
        // height is compact: a phone held sideways is wide enough for both
        // and too low to stack them. Where the two are stacked the words are
        // the short ones, since the whole sentence takes nearly half the
        // screen at the largest size; VoiceOver still reads the sentence.
        let stacked = dynamicTypeSize.isAccessibilitySize && verticalSizeClass != .compact
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        VStack(spacing: 0) {
            layout {
                Text(stacked ? "Demo yard: made up" : Self.sentence)
                    .accessibilityLabel(Self.sentence)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Pair a real yard", action: onLeave)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textAccent.color)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("demo-leave")
                    // In the row it keeps its one line, and the words wrap.
                    .layoutPriority(1)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
            .clearOfWindowControls()
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
        }
        .background(ThemeColor.surfaceRaised.color.ignoresSafeArea(edges: [.top, .horizontal]))
        .accessibilityElement(children: .contain)
    }
}
