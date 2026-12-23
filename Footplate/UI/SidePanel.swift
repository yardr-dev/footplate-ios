import SwiftUI
import UIKit

// A panel that comes in from a side of the screen over the places (the
// one-header design, 3.3): the yard drawer from the leading edge, and the crew
// sheet from the trailing edge when Crew becomes Chat. SwiftUI has no drawer,
// and a sheet is a card that covers no bars, so this is one overlay on the
// tabs, with the panel at 85 per cent of the width and at most 360 points over
// a scrim.
//
// The caller's flag opens it: the burger, or a wake with no target. A tap on
// the scrim, the Escape key, the accessibility escape, a swipe toward the edge
// the panel came from, or a choice the content makes by clearing the flag
// closes it. Nothing opens it from the screen's edge: the left edge swipe is
// the system's back inside a place's stack. The swipe that closes it presses
// nothing it began on: what it shows takes each press by `PanelPress`.
struct SidePanel<Content: View>: View {
    /// The edge it comes from, and goes back to.
    var edge: HorizontalEdge
    @Binding var isPresented: Bool
    @ViewBuilder var content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: edge == .leading ? .leading : .trailing) {
                if isPresented {
                    scrim
                        .transition(.opacity)
                    panel
                        .frame(width: Self.width(in: geometry.size.width))
                        .transition(.move(edge: edge == .leading ? .leading : .trailing))
                }
            }
            .frame(
                width: geometry.size.width, height: geometry.size.height,
                alignment: edge == .leading ? .leading : .trailing
            )
        }
        // Nothing of an empty overlay is touched; a tap goes through to the
        // tabs under it.
        .allowsHitTesting(isPresented)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isPresented)
    }

    /// The dim over the places: the design page's, darker on the dark theme.
    /// It is a button, so the Escape key can close it as the scrim's tap does.
    private var scrim: some View {
        Button(action: close) {
            Color.black.opacity(colorScheme == .dark ? 0.55 : 0.32)
                .ignoresSafeArea()
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.escape, modifiers: [])
        // The panel is modal for VoiceOver, which closes it by the escape
        // gesture below; the scrim is for the eyes and the fingers.
        .accessibilityLabel("Close")
        .accessibilityIdentifier("side-panel-scrim")
    }

    private var panel: some View {
        content()
            .environment(\.panelPress, PanelPress { isPresented })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
            // The hairline on the panel's inner edge, as the design page
            // draws it.
            .overlay(alignment: edge == .leading ? .trailing : .leading) {
                Rectangle()
                    .fill(ThemeColor.borderStrong.color)
                    .frame(width: 1)
                    .ignoresSafeArea()
            }
            // A drag beside a scroll or a switch inside is told by where it
            // goes, so the panel's own gesture runs with theirs.
            .simultaneousGesture(
                DragGesture(minimumDistance: 20).onEnded { drag in
                    if Self.closes(translation: drag.translation, predicted: drag.predictedEndTranslation, edge: edge) {
                        close()
                    }
                }
            )
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, close)
            .accessibilityIdentifier("side-panel")
            .onAppear {
                // VoiceOver moves into the panel, as it does into a sheet.
                UIAccessibility.post(notification: .screenChanged, argument: nil)
            }
    }

    private func close() {
        isPresented = false
    }

    /// Its width: 85 per cent of what the screen offers, and no more than
    /// 360 points, so an iPad's panel is a phone's.
    static func width(in available: CGFloat) -> CGFloat {
        min(available * 0.85, 360)
    }

    /// Whether a drag that has ended closes a panel that came from `edge`: it
    /// went toward that edge, more along the screen than up or down, either
    /// far enough or fast enough that it would have. A scroll's drag, and a
    /// switch thumb's short one, are neither.
    static func closes(translation: CGSize, predicted: CGSize, edge: HorizontalEdge) -> Bool {
        let toward: CGFloat = edge == .leading ? -1 : 1
        guard abs(translation.width) > abs(translation.height) else { return false }
        return translation.width * toward > 60 || predicted.width * toward > 160
    }
}

/// How what a side panel shows takes a press: a row, a button or a switch. The
/// swipe that shuts the panel may begin on one, which takes the same touch for a
/// press of its own, as the panel's drag runs beside theirs. So the action waits
/// until the touch is over, by when that swipe has shut the panel, and then does
/// nothing. Cancelling the press while the finger moves would not do instead: of
/// the ways tried only `disabled` cancels a button's, which greys the rows, and
/// a switch still turns.
struct PanelPress {
    /// Whether the panel is still shown; outside a panel, always.
    var shown: @MainActor () -> Bool = { true }

    @MainActor
    func callAsFunction(_ action: @escaping @MainActor () -> Void) {
        Task {
            guard shown() else { return }
            action()
        }
    }
}

private struct PanelPressKey: EnvironmentKey {
    static var defaultValue: PanelPress { PanelPress() }
}

extension EnvironmentValues {
    /// The press of the side panel a view stands in, which the panel sets.
    var panelPress: PanelPress {
        get { self[PanelPressKey.self] }
        set { self[PanelPressKey.self] = newValue }
    }
}
