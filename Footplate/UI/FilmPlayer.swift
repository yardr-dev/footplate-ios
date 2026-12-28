import AVKit
import UIKit

/// Opens the system's player on the film at `url`, full screen over whatever
/// is shown in `view`'s window, a sheet included, and plays it at once.
/// Presented by UIKit, as the share sheet is: the player has its own Close
/// only where it is itself what is presented, and not inside a SwiftUI cover.
/// `view` is the row's: it is put back where it stood as the player goes.
/// Answers what shuts it, or nil where `view` stands in no window. `ended` is
/// told once, whatever took the player away, whether the film played.
///
/// The audio session is a film's while the player stands, so that it sounds
/// with the ring switch off, and is given back after.
@MainActor
func presentFilm(
    _ url: URL, over view: UIView?, ended: @escaping @MainActor (Bool) -> Void
) -> (@MainActor () -> Void)? {
    guard let view, var top = view.window?.rootViewController else { return nil }
    while let presented = top.presentedViewController { top = presented }
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .moviePlayback)
    try? session.setActive(true)
    let item = AVPlayerItem(asset: filmAsset(url))
    let player = AVPlayer(playerItem: item)
    let controller = AVPlayerViewController()
    controller.player = player
    controller.allowsPictureInPicturePlayback = false
    // Over the screen and not in its place: a conversation that disappears is
    // left, and would open again at its foot.
    controller.modalPresentationStyle = .overFullScreen
    let watch = FilmWatch()
    watch.putBack = keepingPlace(of: view)
    controller.delegate = watch
    watch.gone = { [weak controller] in
        // Out of the window under something else is not gone.
        guard controller?.presentingViewController == nil else { return false }
        player.pause()
        controller?.player = nil
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        ended(item.status != .failed)
        return true
    }
    controller.contentOverlayView?.addSubview(watch)
    top.present(controller, animated: true)
    player.play()
    return { [weak controller] in controller?.presentingViewController?.dismiss(animated: false) }
}

/// What puts `view` back at the height it stands at now in the scroll view
/// around it. A phone turned under the player lays the screen below out anew,
/// and the offset it keeps is another place once it is turned back. Where the
/// room is another, as a player shut while the phone lies on its side, the
/// row is at least in sight.
@MainActor
private func keepingPlace(of view: UIView) -> @MainActor () -> Void {
    var above = view.superview
    while let one = above, !(one is UIScrollView) { above = one.superview }
    guard let scroll = above as? UIScrollView else { return {} }
    let stood = view.convert(view.bounds, to: scroll).minY - scroll.bounds.minY
    return { [weak view, weak scroll] in
        guard let view, let scroll, view.isDescendant(of: scroll) else { return }
        scroll.layoutIfNeeded()
        let row = view.convert(view.bounds, to: scroll)
        let top = -scroll.adjustedContentInset.top
        let foot = max(top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.contentOffset.y = min(max(row.minY - stood, top), foot)
        scroll.scrollRectToVisible(row, animated: false)
    }
}

/// Lies in the player and says when it is gone. The player's delegate is told
/// of its own Close alone, and not of a screen under it that is taken away
/// with everything it presents.
private final class FilmWatch: UIView, @preconcurrency AVPlayerViewControllerDelegate {
    /// Whether the player is gone, asked each time this leaves the window.
    var gone: (@MainActor () -> Bool)?
    /// Puts the row back under the player, as its Close begins.
    var putBack: (@MainActor () -> Void)?

    func playerViewController(
        _ playerViewController: AVPlayerViewController,
        willEndFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator
    ) {
        putBack?()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window == nil else { return }
        // A turn later, when UIKit has let the player go.
        Task { @MainActor in
            if window == nil, let gone, gone() { self.gone = nil }
        }
    }
}
