import SwiftUI

// The one header of a place (the one-header design, 3.2): the burger at the
// leading end, the place's name beside it in the title role, one meta line
// under it for the yard, and a hairline. It is drawn here and not by the
// navigation bar, since a system bar cannot hold a left-aligned title over a
// meta line, draws its buttons on glass on iOS 26, and shows its hairline only
// while content scrolls under it.

/// The burger: two strokes, the second shorter, 18 and 12 long and 2 thick,
/// left-aligned with square ends, "6 apart" read as centre to centre, so 4
/// between them as Lucide's `menu` has it. Lucide has no two-stroke glyph, so
/// the app draws its own (`SwiftUI.Shape` by name, since the refusal reading
/// has a `Shape` of its own). It fills the rect it is given from its left
/// edge, centred up and down; at 18 by 8 it is the glyph alone.
struct BurgerShape: SwiftUI.Shape {
    static let long: CGFloat = 18
    static let short: CGFloat = 12
    static let thickness: CGFloat = 2
    /// From the middle of one stroke to the middle of the next.
    static let pitch: CGFloat = 6
    /// The glyph's own size.
    static let size = CGSize(width: long, height: pitch + thickness)

    func path(in rect: CGRect) -> Path {
        let top = rect.minY + (rect.height - Self.size.height) / 2
        var path = Path()
        path.addRect(CGRect(x: rect.minX, y: top, width: Self.long, height: Self.thickness))
        path.addRect(CGRect(x: rect.minX, y: top + Self.pitch, width: Self.short, height: Self.thickness))
        return path
    }
}

/// The burger in its 48 point target, labelled `Yards`.
struct BurgerButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            BurgerShape()
                .fill(ThemeColor.textPrimary.color)
                .frame(width: BurgerShape.size.width, height: BurgerShape.size.height)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Yards")
        .accessibilityIdentifier("burger")
    }
}

struct PlaceHeader: View {
    var state: InboxState
    var title: String
    var onYards: () -> Void
    /// What the follow's word does, where it does anything.
    var onAct: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                BurgerButton(action: onYards)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .themeType(.title)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("place-title")
                    yardLine
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // The glyph, centred in its target, stands where the screens'
            // own 20 point margin is.
            .padding(.leading, 5)
            .padding(.trailing, 20)
            .frame(minHeight: 56)
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
        }
        // No ground of its own: the place's is under it, and not every place
        // draws the app surface (Decide and Lines stand on the system's).
    }

    /// `south · jo`; where the yard is not up its follow's word takes the
    /// user's place, in the accent, and is a button where it does anything.
    /// The yard's name gives way to the end first, never the user or the
    /// word, which are short.
    @ViewBuilder
    private var yardLine: some View {
        if !state.head.isEmpty {
            HStack(spacing: 0) {
                if let word = state.word {
                    Text(state.headYard)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                    Text(" · ")
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .fixedSize()
                        .accessibilityHidden(true)
                    followWord(word)
                } else if let user = state.headUser {
                    Text(state.headYard)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(" · ")
                        .fixedSize()
                        .accessibilityHidden(true)
                    Text(user)
                        .lineLimit(1)
                        .layoutPriority(1)
                } else {
                    Text(state.head)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .themeType(.meta)
            .foregroundStyle(ThemeColor.textSecondary.color)
            // The line is one reading, "south, jo" (the dot between is for
            // the eyes); the word that does something stands apart, as the
            // button it is.
            .accessibilityElement(children: state.action == nil ? .combine : .contain)
            .accessibilityIdentifier("yard-line")
        }
    }

    @ViewBuilder
    private func followWord(_ word: String) -> some View {
        if state.action != nil {
            Button(action: onAct) {
                Text(word)
                    .lineLimit(1)
                    .foregroundStyle(ThemeColor.textAccent.color)
                    // The line is 18 points high: the target reaches up into
                    // the title's row and down to the header's foot, which
                    // makes it 48.
                    .contentShape(FollowTarget())
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
        } else {
            Text(word)
                .lineLimit(1)
                .foregroundStyle(ThemeColor.textAccent.color)
                .layoutPriority(1)
        }
    }
}

/// The reach of the follow word's tap: the line's own frame, taller than the
/// line toward the title and by the header's own padding below it, and wider
/// by a thumb's edge on each side.
private struct FollowTarget: SwiftUI.Shape {
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - 8, y: rect.minY - 25, width: rect.width + 16, height: rect.height + 25 + 5))
    }
}
