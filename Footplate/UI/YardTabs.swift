import SwiftUI
import UIKit
import UserNotifications

// The four places as tabs (design 3.5): Chat, Decide with the waiting
// count as its badge, Lines and Pages, each a NavigationStack. The yard
// drawer is one `SidePanel` over the tabs, bars and all, on the one flag the
// burgers and a wake with no target set, with Forget's confirmation and
// Rename's prompt after it; the crew list is another from the trailing edge,
// which Chat's crew button opens; Pair another yard and Sign in are covers
// over the tabs; the notification permission is asked once the tabs
// open.
struct TabsView: View {
    @Bindable var nav: Nav
    @Bindable var inbox: InboxModel
    @Bindable var records: Records
    @Bindable var conversation: ConversationModel
    @Bindable var decisions: DecisionsModel
    @Bindable var decision: DecisionModel
    @Bindable var line: LineModel
    @Bindable var pair: PairModel
    @Bindable var signIn: SignInModel
    @Bindable var notifier: Notifier
    /// The kept pages a web address in prose may open (footplate-ios-az6p):
    /// every screen under the tabs draws its words with it. None leaves each
    /// address to the system.
    var links: PageLinks? = nil
    /// The Screen a crew member's conversation or a bead card opens; without
    /// it neither offers one.
    var screens: ScreenModel? = nil
    /// What plays a film of a letter or a note; without it no row has a Play.
    var films: Films? = nil
    @State private var askingNotifications = false
    /// What the rename prompt's field holds: the name given so far, then
    /// whatever is typed.
    @State private var newName = ""

    var body: some View {
        TabView(selection: $nav.place) {
            Tab("Chat", systemImage: "message", value: Place.chat) {
                ChatScreen(inbox: inbox, nav: nav, conversation: conversation, line: line)
            }
            Tab("Decide", systemImage: "checkmark.circle", value: Place.decide) {
                DecisionsScreen(inbox: inbox, model: decisions, decision: decision, nav: nav)
            }
            .badge(badge)
            Tab("Lines", systemImage: "list.bullet", value: Place.lines) {
                LinesScreen(inbox: inbox, records: records, model: line, nav: nav)
            }
            Tab("Pages", systemImage: "doc.text", value: Place.pages) {
                PagesScreen(inbox: inbox, records: records, line: line, nav: nav)
            }
        }
        // On the tabs, not on `openURL`: a page's Open in browser and a card's
        // web view call that one, and must reach the browser.
        .environment(\.pageLinks, links)
        .environment(screens)
        .environment(films)
        // The Pages tab lists the selected yard's pages: one pushed for the
        // yard before is none of this one's, from whichever tab the switch
        // was made, and whether or not Pages was ever shown.
        .onChange(of: records.kept.selected) { _, name in
            if let name { nav.closePages { $0.yard != name } }
            // A search is of one yard: another one selected ends it.
            nav.searchShown = false
        }
        .fullScreenCover(isPresented: $nav.pairing, onDismiss: {
            pair.close()
        }) {
            PairScreen(model: pair, canGoBack: true, onBack: {
                if !pair.back() {
                    pair.close()
                    nav.pairing = false
                }
            })
            .fullScreenCover(isPresented: pairSignIn) {
                signInScreen
            }
        }
        .fullScreenCover(isPresented: tabsSignIn) {
            signInScreen
        }
        .screenCover(screens)
        .overlay {
            SidePanel(edge: .leading, isPresented: $nav.yardListShown) {
                YardSwitchView(
                    state: inbox.state,
                    onSelect: { name in
                        inbox.select(name)
                        nav.yardListShown = false
                    },
                    onPairAnother: {
                        nav.yardListShown = false
                        inbox.pairAnother()
                    },
                    onPairAgainByQR: {
                        nav.yardListShown = false
                        inbox.pairAnother()
                    },
                    onRename: {
                        nav.yardListShown = false
                        newName = inbox.renaming()?.given ?? ""
                        nav.renaming = true
                    },
                    onForget: {
                        nav.yardListShown = false
                        nav.confirmingForget = true
                    },
                    // The drawer stays: the row says how the change came out.
                    onSwitch: { turned, on in
                        Task { await inbox.turn(turned, on: on) }
                    },
                    onProviders: {
                        nav.yardListShown = false
                        nav.providersShown = true
                    }
                )
            }
        }
        .overlay {
            // A row's tap opens its conversation as Chat and shuts the sheet
            // (`Nav.openConversation`).
            SidePanel(edge: .trailing, isPresented: $nav.crewShown) {
                CrewScreen(model: inbox, notifier: notifier, watch: watch)
            }
        }
        .sheet(isPresented: $nav.providersShown) {
            ProvidersScreen(model: inbox.providersModel, onClose: {
                nav.providersShown = false
            })
        }
        .sheet(isPresented: $nav.searchShown, onDismiss: {
            // The line is followed for a found bead's sheet, as for a
            // chip's in a conversation; only the Lines place keeps it.
            if nav.place != .lines { line.leave() }
        }) {
            SearchScreen(
                model: SearchModel(
                    yard: records.kept.selected ?? "", followers: inbox.followers, nav: nav, line: line
                ),
                line: line,
                onCancel: { nav.searchShown = false }
            )
            // The sheet stands outside what the tabs set in the environment:
            // a found bead's card opens its page links, its Screen and its
            // films too.
            .environment(\.pageLinks, links)
            .environment(screens)
            .environment(films)
        }
        .alert("Rename this yard", isPresented: $nav.renaming) {
            // The yard's own name stands in the field while none is
            // given, and is what an empty field brings back.
            TextField(inbox.renaming()?.original ?? "", text: $newName)
            Button("Rename") { inbox.rename(newName) }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let original = inbox.renaming()?.original {
                Text("The name stays on this phone. Leave it empty to bring back \(original)")
            }
        }
        .alert("Forget this yard", isPresented: $nav.confirmingForget) {
            Button("Keep", role: .cancel) {}
            Button("Forget", role: .destructive) {
                Task { await inbox.forget() }
            }
        } message: {
            if let sentence = inbox.forgetting() {
                Text(sentence)
            }
        }
        .alert("Notifications", isPresented: $askingNotifications) {
            Button("Continue") {
                records.noteNotificationsAsked()
                Task {
                    let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
                    if granted {
                        // The system gives the push token from here:
                        // the registrar registers it through the edge.
                        UIApplication.shared.registerForRemoteNotifications()
                    }
                    await notifier.refresh()
                }
            }
        } message: {
            Text("footplate tells you of letters and decisions while it is open, if you allow it.")
        }
        .onAppear {
            if !records.notificationsAsked {
                askingNotifications = true
            }
        }
    }

    /// What the crew sheet's Watch screen does: the sheet shuts and the Screen
    /// of the crew member opens over the tabs; nil where there is no Screen.
    private var watch: (@MainActor (ConversationRoute) -> Void)? {
        guard let screens else { return nil }
        return { route in
            nav.crewShown = false
            screens.open(yard: route.yard, session: route.with, crew: true)
        }
    }

    /// The Decide tab's badge: the waiting count, else none.
    private var badge: Text? {
        let waiting = inbox.state.waiting
        return waiting > 0 ? Text("\(waiting)") : nil
    }

    private var signInScreen: some View {
        SignInScreen(model: signIn, again: nav.signIn?.again ?? false, onBack: {
            nav.signIn = nil
        })
    }

    /// Sign in over the tabs; not while the Pair cover shows it.
    private var tabsSignIn: Binding<Bool> {
        Binding(
            get: { nav.signIn != nil && !nav.pairing },
            set: { if !$0 { nav.signIn = nil } }
        )
    }

    /// Sign in over the Pair cover.
    private var pairSignIn: Binding<Bool> {
        Binding(
            get: { nav.signIn != nil },
            set: { if !$0 { nav.signIn = nil } }
        )
    }
}
