import SwiftUI

// The chrome the places share (the one-header design, 3.2): `PlaceHeader`, the
// burger that opens the yard drawer, the place's name and the yard line, over
// the notice and the forget error, in place of the navigation bar. Chat's has
// the crew member's state word beside the name and the crew button at the end.
// The drawer, the crew sheet, Forget's alert and Rename's prompt stand once
// over the tabs, not here. The tab bar is the system's own, and so is the back
// button of what a place pushes: the root keeps its title for the pushed
// screen's back button to name, and hides its bar.
struct YardPlace<Trailing: View>: ViewModifier {
    @Bindable var inbox: InboxModel
    @Bindable var nav: Nav
    var title: String
    var word: String?
    var waiting: Bool
    /// How far in from the edge the header ends (`PlaceHeader.edge`).
    var edge: CGFloat
    @ViewBuilder var trailing: () -> Trailing

    func body(content: Content) -> some View {
        let state = inbox.state
        VStack(spacing: 0) {
            PlaceHeader(
                state: state, title: title, word: word, waiting: waiting, edge: edge,
                onYards: { nav.showYards() },
                onAct: { inbox.act() },
                trailing: trailing
            )
            if let notice = state.notice {
                NoticeRow(text: notice) { inbox.dismissNotice() }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 4)
            }
            if let error = state.error {
                Text(error)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textError.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
            content
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
    }
}

extension View {
    func yardPlace(inbox: InboxModel, nav: Nav, title: String) -> some View {
        modifier(YardPlace(inbox: inbox, nav: nav, title: title, word: nil, waiting: false, edge: 20, trailing: { EmptyView() }))
    }

    /// Chat's header: the crew member's name with their state word beside it,
    /// and `trailing` at the end.
    func yardPlace<Trailing: View>(
        inbox: InboxModel, nav: Nav, title: String, word: String?, waiting: Bool,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) -> some View {
        modifier(YardPlace(inbox: inbox, nav: nav, title: title, word: word, waiting: waiting, edge: 6, trailing: trailing))
    }
}
