import SwiftUI

// A bead's card in a sheet over what is under it: the one a letter's chip opens
// over a conversation, and the one a bead found by the search opens over its
// results. A chip in the card, and Open on the line, hand off to the line, as
// the sheet is no place to push another card behind; a bead that is a page
// hands off to the page. A session's Screen stands over the sheet.
struct BeadSheet: View {
    var line: LineModel
    var route: BeadRoute
    /// The card opens on the Lines place.
    var openOnLine: (BeadRoute) -> Void
    /// The bead's ask opens as a card in Decide.
    var openAsk: (String, Int64) -> Void
    /// The page the bead is, opened in place of the card.
    var openPage: (PageRoute) -> Void
    @Environment(ScreenModel.self) private var screens: ScreenModel?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if line.card(for: route)?.details.page == true {
                    // The bead is only known for a page once it is read,
                    // so the sheet is open when it hands the page off.
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .task { openPage(PageRoute(yard: route.yard, bead: route.bead)) }
                } else {
                    BeadCardScreen(
                        model: line, route: route,
                        openBead: { openOnLine(BeadRoute(yard: route.yard, bead: $0)) },
                        openAsk: openAsk
                    )
                    Button("Open on the line") {
                        openOnLine(route)
                    }
                    .buttonStyle(FootplateButtonStyle(primary: false))
                    .accessibilityIdentifier("bead-open-on-line")
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .screenCover(screens, overSheet: true)
    }
}
