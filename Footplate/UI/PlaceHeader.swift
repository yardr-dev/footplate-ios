import SwiftUI

// The one header of a place (the one-header design, 3.2): the burger at the
// leading end, the place's name beside it in the title role, one meta line
// under it for the yard, and a hairline. Chat's title is the crew member, with
// their state word beside it in meta and the crew button at the trailing end
// (3.4). It is drawn here and not by the navigation bar, since a system bar
// cannot hold a left-aligned title over a meta line, draws its buttons on glass
// on iOS 26, and shows its hairline only while content scrolls under it.

extension View {
    /// In an iPad window the system's red, yellow and green controls stand over
    /// the top-left corner of the app, and a tap there is theirs. A row of the
    /// app's own that reaches into it, with no system bar to step aside for it,
    /// takes this; at full screen and below iOS 26 nothing moves. A view that
    /// starts inside the corner, as a scrolled form does, takes `.top`.
    /// (`SwiftUI.Edge` by name, since the edge has an `Edge` of its own.)
    @ViewBuilder
    func clearOfWindowControls(_ edge: SwiftUI.Edge.Set = .leading) -> some View {
        if #available(iOS 26, *) {
            containerCornerOffset(edge, sizeToFit: true)
        } else {
            self
        }
    }
}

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

/// The crew button, at the trailing end of Chat's header: the crew's glyph in
/// its 48 point target, labelled `Crew`, with the accent's dot where mail is
/// unread in another conversation (Android's, `CrewButton`).
struct CrewButton: View {
    var unread: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "person.2")
                .font(.system(size: 20))
                .foregroundStyle(ThemeColor.textPrimary.color)
                .frame(width: 48, height: 48)
                .overlay(alignment: .topTrailing) {
                    if unread {
                        Circle()
                            .fill(ThemeColor.accent.color)
                            .frame(width: 8, height: 8)
                            .padding(.top, 10)
                            .padding(.trailing, 10)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Crew")
        .accessibilityValue(unread ? "Unread mail in other conversations" : "")
        .accessibilityIdentifier("crew-button")
    }
}

/// The search button, at the trailing end of the header of Decide, Lines and
/// Pages: the magnifier in its 48 point target, labelled `Search`. Chat's header
/// has the crew button there instead.
struct SearchButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20))
                .foregroundStyle(ThemeColor.textPrimary.color)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search")
        .accessibilityIdentifier("search-button")
    }
}

struct PlaceHeader<Trailing: View>: View {
    var state: InboxState
    var title: String
    /// A word beside the title, quiet: Chat's crew member's state, drawn in
    /// the accent where `waiting`.
    var word: String?
    var waiting: Bool
    var onYards: () -> Void
    /// What the follow's word does, where it does anything.
    var onAct: () -> Void
    /// The icon button at the trailing end.
    private var trailing: Trailing
    /// How far in from the screen's edge the row ends: the screens' own 20
    /// points where nothing is at the end, and 6 where a button's 48 point
    /// target is, whose glyph is centred in it.
    private var edge: CGFloat
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    init(
        state: InboxState, title: String, word: String? = nil, waiting: Bool = false, edge: CGFloat = 6,
        onYards: @escaping () -> Void, onAct: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.state = state
        self.title = title
        self.word = word
        self.waiting = waiting
        self.edge = edge
        self.onYards = onYards
        self.onAct = onAct
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                BurgerButton(action: onYards)
                VStack(alignment: .leading, spacing: 0) {
                    titleRow
                    yardLine
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            // The glyph, centred in its target, stands where the screens'
            // own 20 point margin is.
            .padding(.leading, 5)
            .padding(.trailing, edge)
            .frame(minHeight: 56)
            .clearOfWindowControls()
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
        }
        // No ground of its own: the place's is under it, and not every place
        // draws the app surface (Decide and Lines stand on the system's).
    }

    /// The place's name, and the word beside it where there is one. The name
    /// gives way to the end first, as the design page draws it; at an
    /// accessibility size the word stands under it, since the title never
    /// wraps, unless the height is compact: a phone held sideways is wide
    /// enough for both and too low for a third line. The word shrinks before
    /// it cuts, since its end says whom the crew member waits on.
    private var titleRow: some View {
        let layout = dynamicTypeSize.isAccessibilitySize && verticalSizeClass != .compact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            Text(title)
                .themeType(.title)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("place-title")
            if let word {
                Text(word)
                    .themeType(.meta)
                    .foregroundStyle(waiting ? ThemeColor.textAccent.color : ThemeColor.textSecondary.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
                    .accessibilityIdentifier("place-word")
            }
        }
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
