import SwiftUI
import UIKit

// The chrome the places share (the one-header design, 3.2): `PlaceHeader`, the
// burger that opens the yard drawer, the place's name and the yard line, over
// the notice and the forget error, in place of the navigation bar. Chat's has
// the crew member's state word beside the name and the crew button at the end;
// the others have the magnifier at the end.
// The drawer, the crew sheet, the search, Forget's alert and Rename's prompt
// stand once over the tabs, not here. The tab bar is the system's own, and so is the back
// button of what a place pushes: the root keeps its title for the pushed
// screen's back button to name, and hides its bar. A phone held sideways leaves
// the header out while its keyboard is up (`LeftOutWhileTypingSideways`).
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
            .modifier(LeftOutWhileTypingSideways())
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

/// Leaves its content out while the on-screen keyboard is up and the height is
/// compact: a phone held sideways is too low for the demo's banner, a place's
/// header, the composer, the keyboard and a line of the conversation at once, so
/// the first two give up their room until the keyboard shuts or the phone is
/// turned upright (yd-896k). The stack stays while its content is out, so that
/// it goes on hearing of the keyboard and what stands beside it keeps its
/// identity, the composer's field its focus.
struct LeftOutWhileTypingSideways: ViewModifier {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var keyboardUp = false

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if !keyboardUp || verticalSizeClass != .compact {
                content
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
    }
}

extension View {
    /// The header of Decide, Lines and Pages: the title, and the magnifier at
    /// the end.
    func yardPlace(inbox: InboxModel, nav: Nav, title: String) -> some View {
        yardPlace(inbox: inbox, nav: nav, title: title, word: nil, waiting: false) {
            SearchButton { nav.searchShown = true }
        }
    }

    /// The header with a button of its own at the end, and the state word beside
    /// the title where there is one: Chat's, the crew member's name.
    func yardPlace<Trailing: View>(
        inbox: InboxModel, nav: Nav, title: String, word: String?, waiting: Bool,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) -> some View {
        modifier(YardPlace(inbox: inbox, nav: nav, title: title, word: word, waiting: waiting, edge: 6, trailing: trailing))
    }
}
