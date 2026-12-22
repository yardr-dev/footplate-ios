import UIKit
import WebKit

// A board's page in the page view (yardr's design yardr-mpps, 3.3): it opens
// zoomed out to fit its width, and pans and zooms from there. WebKit alone does
// not do that: it zooms out no further than fills the view's height, which
// leaves a board cut off at the side whatever its viewport line says, and it
// sets that limit again at every layout.

/// The scale at which a page `page` points wide at 1 to 1 fits a view `view`
/// points wide, never past 1; nil while either is not known.
func boardFit(page: CGFloat, view: CGFloat) -> CGFloat? {
    guard page > 0, view > 0 else { return nil }
    return min(1, view / page)
}

/// Fits a board's web view to the board's width as it opens, and keeps the
/// smallest scale low enough to come back to that. It watches the web view's
/// loading and its scroll view's content size, bounds and smallest scale; the
/// scroll view's delegate stays WebKit's.
@MainActor
final class BoardFit {
    private weak var web: WKWebView?
    private var watches: [NSKeyValueObservation] = []
    /// While the page is opening the scale is set to the fit; after that, or
    /// once a finger is on it, the scale is the reader's.
    private(set) var opening = true
    private var queued = false
    private var opened: Task<Void, Never>?
    /// The fit last worked out.
    private var scale: CGFloat?

    func attach(_ web: WKWebView) {
        self.web = web
        reset()
        let scroll = web.scrollView
        watches = [
            web.observe(\.isLoading) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed() } },
            scroll.observe(\.contentSize) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed() } },
            scroll.observe(\.bounds) { [weak self] _, _ in MainActor.assumeIsolated { self?.changed() } },
            scroll.observe(\.minimumZoomScale) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.hold()
                    self?.changed()
                }
            },
        ]
    }

    /// The page is read again from the top, and opens fitted once more.
    func reset() {
        opening = true
        opened?.cancel()
    }

    /// The reader must be able to zoom back out to the whole width. WebKit sets
    /// its own smallest scale again at every layout, those of a pinch among
    /// them, so the fit's goes back at once: a pinch ends at the smallest scale
    /// there is as the finger lifts.
    private func hold() {
        guard let scroll = web?.scrollView, let scale, scroll.minimumZoomScale > scale else { return }
        scroll.minimumZoomScale = scale
    }

    /// WebKit sets several of these in one commit, so they are read once it is
    /// done.
    private func changed() {
        if web?.scrollView.isZooming == true { opening = false }
        guard !queued else { return }
        queued = true
        DispatchQueue.main.async { [weak self] in
            self?.queued = false
            self?.fit()
        }
    }

    private func fit() {
        guard let scroll = web?.scrollView, scroll.zoomScale > 0, !scroll.isZooming else { return }
        if scroll.isTracking { opening = false }
        let inset = scroll.adjustedContentInset
        let view = scroll.bounds.width - inset.left - inset.right
        guard let scale = boardFit(page: scroll.contentSize.width / scroll.zoomScale, view: view) else { return }
        self.scale = scale
        hold()
        guard opening else { return }
        if abs(scroll.zoomScale - scale) > 0.001 { scroll.setZoomScale(scale, animated: false) }
        settle()
    }

    /// The page is open once it has loaded and then been quiet for a moment. Till
    /// then WebKit's own layout commits can set another scale over the fit.
    private func settle() {
        opened?.cancel()
        opened = Task { @MainActor [weak self] in
            repeat {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
            } while self?.web?.isLoading == true
            self?.opening = false
        }
    }
}
