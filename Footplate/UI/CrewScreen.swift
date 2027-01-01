import SwiftUI

// The crew sheet (the one-header design, 3.4), which `SidePanel` carries from
// the trailing edge over Chat: first Watch screen, where Chat stands on a crew
// member whose Screen may be watched, then the inbox's rows in the groups the
// desktop's chat list has them, each under its head but the linked yards', which
// stand behind a row that opens and shuts them, newest letter first with the
// unread as a number; the person's notes and the yard's row stand under the list
// on a foot of their own. At the accessibility text sizes a row of the list
// stands as one column, so that a sheet no wider than 360 points says the whole
// name, state word and date; the foot's rows keep two columns at every size, as
// the foot stands outside the list's scroll and taller rows there would take the
// list's room. Tapping a row opens its conversation as Chat, and the sheet
// shuts with it (`InboxModel.open`). It was the Crew tab's root before Chat.
struct CrewScreen: View {
    @Bindable var model: InboxModel
    @Bindable var notifier: Notifier
    /// Watches the Screen of the crew member Chat stands on, shutting the sheet;
    /// nil where there is none to open. The sheet stands outside what the tabs
    /// set in the environment, so the act is handed in (`TabsView`).
    var watch: (@MainActor (ConversationRoute) -> Void)? = nil
    /// Whether the linked yards stand open: shut each time the sheet opens, as
    /// the panel drops its content when it shuts.
    @State private var linkedOpen = false
    /// A row takes its press through this: the sheet's swipe may begin on one.
    @Environment(\.panelPress) private var press
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            head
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
        // The list's ground, under the heads and the gaps between the
        // groups too, as the other screens have it: the foot is the side
        // ground, one step below it.
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
    }

    /// `Crew` in the section role over a hairline, as the yard drawer's head
    /// stands.
    private var head: some View {
        VStack(spacing: 0) {
            Text("Crew")
                .themeType(.section)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 8)
            Rectangle()
                .fill(ThemeColor.borderSubtle.color)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private func content(_ state: InboxState) -> some View {
        if let nothing = state.nothing {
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
                if let watch, let chat = state.chat, chat.screen {
                    listRow(watchRow(chat.route, watch))
                }
                ForEach(state.sections.groups, id: \.title) { group in
                    if group.folds {
                        Section {
                            listRow(foldRow(group))
                            if linkedOpen { rows(group) }
                        }
                    } else {
                        Section {
                            rows(group)
                        } header: {
                            groupHead(group)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { await model.refresh() }
            // The foot stands outside the list's scroll, as the desktop's
            // does, so that the notes and the yard's row stay in view
            // however long the list is.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                foot(state.sections.foot)
            }
        }
    }

    private func rows(_ group: CrewGroup) -> some View {
        ForEach(group.rows, id: \.name) { row in
            listRow(inboxButton(row, mayStack: true))
        }
    }

    /// A row of the list on its ground, at the screen's margin, with a hairline.
    private func listRow(_ row: some View) -> some View {
        row
            .listRowBackground(ThemeColor.surfaceApp.color)
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
            .listRowSeparatorTint(ThemeColor.borderSubtle.color)
    }

    /// Watch screen, the list's first item: the terminal's glyph, the words over
    /// the member's name and a chevron.
    private func watchRow(_ route: ConversationRoute, _ watch: @escaping @MainActor (ConversationRoute) -> Void) -> some View {
        Button {
            press { watch(route) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "terminal")
                    .font(.system(size: 20))
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Watch screen")
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                    Text(route.with)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The hairline under it starts at the margin as every other row's, not
        // at the words past the glyph, where the list would start it.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityHint("Shows what their session shows")
        .accessibilityIdentifier("watch-screen")
    }

    /// The linked yards' one row, in place of a head: their title and how many
    /// they are, the unread among them while it is shut, and a chevron that
    /// turns as it opens.
    private func foldRow(_ group: CrewGroup) -> some View {
        Button {
            press { linkedOpen.toggle() }
        } label: {
            HStack(spacing: 8) {
                Text(group.title)
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                Text("\(group.rows.count)")
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                Spacer()
                if !linkedOpen, let unread = group.unread {
                    unreadCount(unread)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .rotationEffect(.degrees(linkedOpen ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(linkedOpen ? "expanded" : "collapsed")
        .accessibilityIdentifier("crew-linked")
    }

    /// Unread as a number alone, which VoiceOver says with its word.
    private func unreadCount(_ count: Int) -> some View {
        Text(String(count))
            .themeType(.meta)
            .foregroundStyle(ThemeColor.textPrimary.color)
            .accessibilityLabel("\(count) unread")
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
                inboxButton(row, mayStack: false)
                    .padding(.horizontal, 20)
            }
        }
        // Under the home indicator too: the sheet is over the tabs, bars and
        // all, as the drawer is.
        .background(ThemeColor.surfaceSunken.color.ignoresSafeArea(edges: .bottom))
    }

    private func inboxButton(_ row: Row, mayStack: Bool) -> some View {
        Button {
            press { model.open(row.name) }
        } label: {
            inboxRow(row, mayStack: mayStack)
        }
        .buttonStyle(.plain)
    }

    /// The name and state word over the letter's first line, the time over the
    /// unread at the right; one column where the row may stack and the text is
    /// at an accessibility size, the name and state word on as many lines as
    /// they need and the time and unread under the letter.
    private func inboxRow(_ row: Row, mayStack: Bool) -> some View {
        let name = Text(row.name)
            .themeType(.label)
            .foregroundStyle(ThemeColor.textPrimary.color)
        let word = row.listWord.map {
            Text($0)
                .themeType(.meta)
                .foregroundStyle(row.waiting ? ThemeColor.textAccent.color : ThemeColor.textSecondary.color)
        }
        let line = Group {
            if !row.line.isEmpty {
                Text(row.line)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .lineLimit(1)
            }
        }
        let time = Group {
            if !row.time.isEmpty {
                Text(row.time)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
        }
        let unread = row.unread.map { unreadCount($0) }
        return Group {
            if mayStack && dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    word
                    line
                    if !row.time.isEmpty || row.unread != nil {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            time
                            Spacer()
                            unread
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            } else {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .lastTextBaseline, spacing: 8) {
                            name
                            word
                        }
                        .lineLimit(1)
                        line
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        time
                        unread
                    }
                }
            }
        }
        // A row with no letter is no taller than it must be.
        .frame(minHeight: row.line.isEmpty ? 48 : 64)
        .contentShape(Rectangle())
    }
}
