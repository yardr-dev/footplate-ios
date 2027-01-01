import Foundation
@preconcurrency import UserNotifications

// How a telling is shown: a local notification through
// `UNUserNotificationCenter`, threaded per yard and row, and the tap
// that opens the app on that yard and there. Two Android shapes have
// no iOS counterpart and are not faked: there are no per-kind
// channels, the system's per-app settings being the only control, and
// there is no public lock-screen version — what the lock screen shows
// follows the person's own preview setting (design Q4, decided).

/// Whether a notification would show: the system lets the app, with
/// the alert allowed.
func canNotify(center: UNUserNotificationCenter = .current()) async -> Bool {
    let settings = await center.notificationSettings()
    return (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
        && settings.alertSetting == .enabled
}

/// Shows one telling the system's way: its two lines, now.
func show(_ telling: Telling, center: UNUserNotificationCenter = .current()) async {
    try? await center.add(notificationRequest(telling))
}

/// The request a telling is told with: its two lines, threaded per
/// yard and row, and carrying where a tap leads.
func notificationRequest(_ telling: Telling) -> UNNotificationRequest {
    let content = UNMutableNotificationContent()
    content.title = telling.title
    content.body = telling.body
    content.threadIdentifier = threadOf(telling)
    content.userInfo = userInfoOf(telling)
    content.sound = .default
    return UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
}

/// A notification's tap: the app on that yard, and on that
/// conversation or decision. A yard paired no more is left where the
/// app opens.
@MainActor
func applyNotifyTap(yard: String, target: Target, records: Records, nav: Nav) {
    guard records.kept.yards.contains(where: { $0.name == yard }) else { return }
    records.select(yard)
    switch target {
    case .conversation(let with):
        nav.openConversation(yard: yard, with: with)
    case .decision(let bead, let ask):
        nav.showDecision(yard: yard, bead: bead, ask: ask)
    }
}

/// A wake's tap: where the phone saved the wake landing — on its
/// yard and row, on the sign-in-again shape where the door closed,
/// or on the yard list where the yard is gone. Where no landing was
/// saved the boards are fetched again and judged for `kind` — nil
/// where the tap names none, a link — and the tap lands where that
/// resolves, the yard list where nothing does.
@MainActor
func applyWakeTap(wakeId: String, kind: Kind?, engine: WakeEngine, records: Records, nav: Nav) async {
    let landing: WakeLanding
    if let saved = engine.targets.landing(wakeId: wakeId) {
        landing = saved
    } else {
        landing = await engine.resolveTap(wakeId: wakeId, kind: kind)
    }
    switch resolveWake(landing, yards: records.kept.yards.map(\.name)) {
    case .target(let yard, let target):
        applyNotifyTap(yard: yard, target: target, records: records, nav: nav)
    case .signInAgain:
        nav.showSignIn(again: true)
    case .yardList:
        nav.showYardList()
    }
}

/// A custom wake URL is only a hint. A malformed one opens the
/// paired-yards list without selecting a yard or fetching from an
/// unpaired address; one that names a wake lands where its tap
/// would, fetching again where nothing was saved.
@MainActor
func applyWakeLink(_ url: URL, engine: WakeEngine, records: Records, nav: Nav) async {
    guard url.scheme == wakeScheme else { return }
    guard let wakeId = wakeIdOf(url) else {
        nav.showYardList()
        return
    }
    await applyWakeTap(wakeId: wakeId, kind: nil, engine: engine, records: records, nav: nav)
}

/// Whether a delivered notification is the migrated yard's stale one:
/// its tap carries the yard's old name `""`, read through `targetOf`,
/// so only ours with a target. Checked where the records report a
/// migration, when every delivered `""` notification is necessarily
/// the migrated yard's or a forgotten yard's.
func isStaleMigrated(_ request: UNNotificationRequest) -> Bool {
    guard let (yard, _) = targetOf(request.content.userInfo) else { return false }
    return yard.isEmpty
}

/// The delivered requests to remove for that migration. Keeping the
/// selection separate makes the identifiers passed to the system a
/// plain, testable result of the same tap parser.
func staleMigratedNotificationIDs(_ requests: [UNNotificationRequest]) -> [String] {
    requests.filter(isStaleMigrated).map(\.identifier)
}

/// Clears the migrated yard's stale delivered notifications, once, at
/// app start where the records report a migration. Nothing is
/// re-added: a rewritten request would be presented again, and the
/// conversation the stale one told of is still in the app.
func clearStaleMigratedNotifications(center: UNUserNotificationCenter = .current()) {
    center.getDeliveredNotifications { notifications in
        let stale = staleMigratedNotificationIDs(notifications.map(\.request))
        guard !stale.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: stale)
    }
}

/// How a notification that comes while the app is open is shown: a
/// banner, unless what it tells of is on the screen. The extension
/// fills a push in as if the app were elsewhere, and cannot know
/// better, so the app asks here. A wake the extension did not fill
/// names nothing, and is not shown either: the app follows its yards,
/// and its own notifier tells of what is not on the screen. Nothing
/// shown is an empty set: no banner, no sound, nothing in the list.
func presentationOf(_ userInfo: [AnyHashable: Any], shown: ScreenShown) -> UNNotificationPresentationOptions {
    let banner: UNNotificationPresentationOptions = [.banner, .list, .sound]
    if let (yard, target) = targetOf(userInfo) {
        return onScreen(yard: yard, target: target, shown: shown) ? [] : banner
    }
    return wakePayloadOf(userInfo) == nil ? banner : []
}

/// A completion the system waits for, called from the main actor
/// once the tap has opened where it leads. The system takes it from
/// any thread, so calling it there races with nothing.
private struct TapCompletion: @unchecked Sendable {
    let completionHandler: () -> Void

    init(_ completionHandler: @escaping () -> Void) {
        self.completionHandler = completionHandler
    }

    func call() {
        completionHandler()
    }
}

/// The same for a notification that came while the app is open: the
/// system's completion and what the notification carries, which
/// nothing writes to after, taken to the main actor, where what is on
/// the screen is asked.
private struct PresentCompletion: @unchecked Sendable {
    let userInfo: [AnyHashable: Any]
    let completionHandler: (UNNotificationPresentationOptions) -> Void

    func call(shown: ScreenShown) {
        completionHandler(presentationOf(userInfo, shown: shown))
    }
}

/// The center's delegate for the app's notifications: one that comes
/// while the app is open shows as a banner where what it tells of is
/// not on the screen (`presentationOf`), and a tap opens the app on
/// that yard and there. What is on the screen is asked, and a tap
/// runs, on the main actor; nothing else here touches shared state.
final class NotifyDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    /// What the screen shows now, as the notifier holds it.
    private let shown: @MainActor () -> ScreenShown
    private let onTap: @MainActor (String, Target) -> Void
    /// A tap on a wake the extension could not fill in: it carries
    /// the wake id and kind, and lands where the saved landing says,
    /// fetching the boards again where none was saved.
    private let onWakeTap: @MainActor (String, Kind) async -> Void

    init(
        shown: @escaping @MainActor () -> ScreenShown,
        onTap: @escaping @MainActor (String, Target) -> Void,
        onWakeTap: @escaping @MainActor (String, Kind) async -> Void = { _, _ in }
    ) {
        self.shown = shown
        self.onTap = onTap
        self.onWakeTap = onWakeTap
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        present(notification.request.content.userInfo, completionHandler: completionHandler)
    }

    /// `willPresent`, over what the notification carries: a
    /// `UNNotification` is the system's alone to make, so a test
    /// comes in here.
    func present(
        _ userInfo: [AnyHashable: Any],
        completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let ask = shown
        let done = PresentCompletion(userInfo: userInfo, completionHandler: completionHandler)
        Task { @MainActor in done.call(shown: ask()) }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let (yard, target) = targetOf(response.notification.request.content.userInfo) {
            let tap = onTap
            let done = TapCompletion(completionHandler)
            Task { @MainActor in
                tap(yard, target)
                done.call()
            }
            return
        }
        // No row of ours: a wake's generic line, whose tap carries
        // the wake id and kind. The completion fires at once; where
        // no landing was saved the tap fetches again, and lands when
        // that resolves.
        if let wake = wakePayloadOf(response.notification.request.content.userInfo) {
            let tap = onWakeTap
            let done = TapCompletion(completionHandler)
            Task { @MainActor in
                done.call()
                await tap(wake.id, wake.kind)
            }
            return
        }
        completionHandler()
    }
}
