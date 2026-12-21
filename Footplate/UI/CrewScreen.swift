import SwiftUI

// The crew place (design 3.5): the inbox's rows in the groups the desktop's
// chat list has them, each under its head, newest letter first with unread
// as words, in the place's own stack; the person's notes and the yard's row
// stand under the list on a foot of their own. Tapping a row pushes its
// conversation.
struct CrewScreen: View {
    @Bindable var model: InboxModel
    @Bindable var nav: Nav
    @Bindable var conversation: ConversationModel
    @Bindable var line: LineModel
    @Bindable var notifier: Notifier

    var body: some View {
        NavigationStack(path: $nav.crewPath) {
            VStack(spacing: 0) {
                if notifier.muted {
                    Text("notifications off")
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 4)
                }
                content(model.state)
            }
            .yardPlace(inbox: model, nav: nav, title: "Crew")
            // The list's ground, under the heads and the gaps between the
            // groups too, as the other screens have it: the foot is the side
            // ground, one step below it.
            .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
            .navigationDestination(for: ConversationRoute.self) { route in
                // A chip tapped: the yard's line is read, the bead's
                // card is read for the sheet, and the sheet opens
                // over the conversation, leaving the tab alone.
                ConversationScreen(model: conversation, line: line, yard: route.yard, with: route.with, openBead: { id in
                    line.open(yard: route.yard)
                    line.peekBead(id)
                    conversation.openBead(id)
                }, openAsk: { bead, ask in
                    // A preview's Open card: the card is Decide's, opened
                    // as a notification's tap opens it.
                    nav.showDecision(yard: route.yard, bead: bead, ask: ask)
                }, openOnLine: { bead in
                    // The sheet's Open on the line: what a chip's tap
                    // did before the sheet.
                    conversation.closeBeadSheet()
                    line.openBead(bead.bead)
                    nav.place = .lines
                }, openPage: { page in
                    // A chip for a page: the page is the Pages place's, and
                    // the sheet shuts for it as it does for an ask.
                    conversation.closeBeadSheet()
                    nav.showPage(yard: page.yard, bead: page.bead)
                }, beadSheetDismissed: {
                    // The sheet's line observer has no LinesScreen to
                    // leave after a swipe down. The button handoff has
                    // already selected Lines, whose screen owns it. A
                    // page's handoff selects Pages, which has none.
                    if nav.place != .lines { line.leave() }
                })
            }
        }
    }

    @ViewBuilder
    private func content(_ state: InboxState) -> some View {
        if let nothing = state.nothing {
            Text(nothing)
                .themeType(.body)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
            Spacer()
        } else if state.rows.isEmpty {
            Text("No letters yet.")
                .themeType(.body)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
            Spacer()
        } else {
            List {
                ForEach(state.sections.groups, id: \.title) { group in
                    Section {
                        ForEach(group.rows, id: \.name) { row in
                            inboxButton(row)
                                .listRowBackground(ThemeColor.surfaceApp.color)
                                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                                .listRowSeparatorTint(ThemeColor.borderSubtle.color)
                        }
                    } header: {
                        groupHead(group)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            // The foot stands outside the list's scroll, as the desktop's
            // does, so that the notes and the yard's row stay in view
            // however long the list is.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                foot(state.sections.foot)
            }
        }
    }

    /// A group's head: its title and how many rows it holds, quiet at the
    /// meta size so that it reads apart from the names under it.
    private func groupHead(_ group: CrewGroup) -> some View {
        HStack(spacing: 8) {
            Text(group.title)
            Text("\(group.rows.count)")
        }
        .themeType(.meta)
        .foregroundStyle(ThemeColor.textSecondary.color)
        .textCase(nil)
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The person's notes and the yard's row, with no head, on the side
    /// ground under a hairline.
    private func foot(_ rows: [Row]) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
            ForEach(rows, id: \.name) { row in
                inboxButton(row)
                    .padding(.horizontal, 20)
            }
        }
        .background(ThemeColor.surfaceSunken.color)
    }

    private func inboxButton(_ row: Row) -> some View {
        Button {
            model.open(row.name)
        } label: {
            inboxRow(row)
        }
        .buttonStyle(.plain)
    }

    private func inboxRow(_ row: Row) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(row.name)
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                        .lineLimit(1)
                    if let state = row.state {
                        Text(state)
                            .themeType(.meta)
                            .foregroundStyle(row.waiting ? ThemeColor.textAccent.color : ThemeColor.textSecondary.color)
                            .lineLimit(1)
                    }
                }
                if !row.line.isEmpty {
                    Text(row.line)
                        .themeType(.body)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .lineLimit(1)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if !row.time.isEmpty {
                    Text(row.time)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                }
                if let unread = row.unread {
                    Text(unread)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                }
            }
        }
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }
}
