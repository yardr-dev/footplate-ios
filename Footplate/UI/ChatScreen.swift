import SwiftUI

// The Chat place (the one-header design, 3.4; Android's section of the same
// name): the first tab's root is one conversation, the yard's last
// correspondent or, on a first visit, its coordinator (`InboxState.chat`).
// Its header has the burger, the crew member's name with their state word
// beside it, the yard under them and, at the end, the crew button, which opens
// the crew list from the right (`CrewScreen`); before it, for the yard's
// operator, stands the one that opens a crew member's Screen. A conversation opened from a
// notification, a decision's ask preview or a bead card's Ask is Chat on it
// (`Nav.openConversation`), with no back arrow: the way back is another tab.
// While the yard is not read and none was opened, the place says so, as the
// Crew list does (the indicator while nothing says why), and opens no
// conversation.
struct ChatScreen: View {
    @Bindable var inbox: InboxModel
    @Bindable var nav: Nav
    @Bindable var conversation: ConversationModel
    @Bindable var line: LineModel
    @Environment(ScreenModel.self) private var screens: ScreenModel?

    var body: some View {
        let state = inbox.state
        // Tab overlays keep their content mounted, so the work-line task
        // needs the same visibility boundary as the screen itself.
        let workLineVisible = nav.place == .chat
            && !nav.yardListShown && !nav.crewShown && !nav.providersShown && !nav.searchShown
            && !nav.pairing && nav.signIn == nil && !nav.confirmingForget && !nav.renaming && nav.notice == nil
        NavigationStack {
            content(state, workLineVisible: workLineVisible)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .yardPlace(
                    inbox: inbox, nav: nav, title: state.chat?.route.with ?? "Chat",
                    word: state.chat?.state, waiting: state.chat?.waiting ?? false
                ) {
                    if let chat = state.chat, chat.screen, let screens {
                        ScreenButton { screens.open(yard: chat.route.yard, session: chat.route.with, crew: true) }
                    }
                    CrewButton(unread: state.otherUnread) { nav.showCrew() }
                }
                // The conversation's ground, as the other places have theirs.
                .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        }
    }

    @ViewBuilder
    private func content(_ state: InboxState, workLineVisible: Bool) -> some View {
        if let route = state.chat?.route {
            // A conversation of its own for each route: its scroll, its field
            // and its sheets are the conversation's, not the next one's.
            ConversationScreen(
                model: conversation, line: line, yard: route.yard, with: route.with,
                workLineVisible: workLineVisible,
                standing: { inbox.chat },
                openBead: { id in
                    // A chip tapped: the yard's line is read, the bead's
                    // card is read for the sheet, and the sheet opens
                    // over the conversation, leaving the tab alone.
                    line.open(yard: route.yard)
                    line.peekBead(id)
                    conversation.openBead(id)
                },
                openAsk: { bead, ask in
                    // A card's tap, or a preview's Open card: the card is
                    // Decide's, opened as a notification's tap opens it. Its
                    // card here is drawn selected on the way back.
                    conversation.askOpened(bead: bead, ask: ask)
                    nav.showDecision(yard: route.yard, bead: bead, ask: ask)
                },
                openOnLine: { bead in
                    // The sheet's Open on the line: what a chip's tap
                    // did before the sheet.
                    conversation.closeBeadSheet()
                    line.openBead(bead.bead)
                    nav.place = .lines
                },
                openPage: { page in
                    // A chip for a page: the page is the Pages place's, and
                    // the sheet shuts for it as it does for an ask.
                    conversation.closeBeadSheet()
                    nav.showPage(yard: page.yard, bead: page.bead)
                },
                beadSheetDismissed: {
                    // The sheet's line observer has no LinesScreen to
                    // leave after a swipe down. The button handoff has
                    // already selected Lines, whose screen owns it. A
                    // page's handoff selects Pages, which has none.
                    if nav.place != .lines { line.leave() }
                }
            )
            .id(route)
        } else if let nothing = state.nothing {
            if state.loading {
                Loading(says: nothing)
            } else {
                Text(nothing)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                Spacer()
            }
        }
    }
}
