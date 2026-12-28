import SwiftUI

// The crew sheet (the one-header design, 3.4), which `SidePanel` carries from
// the trailing edge over Chat: the inbox's rows in the groups the desktop's
// chat list has them, each under its head, newest letter first with unread as
// words; the person's notes and the yard's row stand under the list on a foot
// of their own. Tapping a row opens its conversation as Chat, and the sheet
// shuts with it (`InboxModel.open`). It was the Crew tab's root before Chat.
struct CrewScreen: View {
    @Bindable var model: InboxModel
    @Bindable var notifier: Notifier
    /// A row takes its press through this: the sheet's swipe may begin on one.
    @Environment(\.panelPress) private var press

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
            .refreshable { await model.refresh() }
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
        // Under the home indicator too: the sheet is over the tabs, bars and
        // all, as the drawer is.
        .background(ThemeColor.surfaceSunken.color.ignoresSafeArea(edges: .bottom))
    }

    private func inboxButton(_ row: Row) -> some View {
        Button {
            press { model.open(row.name) }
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
