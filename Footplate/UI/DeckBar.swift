import SwiftUI
import UIKit
import WebKit

// A deck's page in the page view (yardr's design yardr-mpps, 3.2): the bar
// under it and Present over it. The app reads no HTML and calls no page
// script. It scrolls its own web view by one band, the height of that view,
// which is what a slide's `100dvh` comes to here: the view draws to its edges,
// with no inset (`contentInsetAdjustmentBehavior` is `.never`).

/// The number of slides: the content's height in bands, 0 while either is not
/// known.
func deckCount(content: CGFloat, band: CGFloat) -> Int {
    guard band > 0, content > 0 else { return 0 }
    return Int((content / band).rounded())
}

/// The slide in view, from 1: the offset in bands, held to the deck; 0 while
/// there is none.
func deckSlide(offset: CGFloat, band: CGFloat, count: Int) -> Int {
    guard band > 0, count > 0 else { return 0 }
    return min(max(Int((offset / band).rounded()) + 1, 1), count)
}

/// What a touch on a presented slide asks.
enum DeckTouch: Equatable {
    case back, forward, middle
}

/// A tap in the left third goes back, in the right third forward, and in the
/// middle third shows the small bar or hides it. A swipe left or up goes
/// forward and right or down back, however far it goes.
func deckTouch(from start: CGPoint, to end: CGPoint, width: CGFloat) -> DeckTouch {
    let across = end.x - start.x
    let down = end.y - start.y
    if hypot(across, down) < 16 {
        if start.x < width / 3 { return .back }
        return start.x > width * 2 / 3 ? .forward : .middle
    }
    return (abs(across) > abs(down) ? across : down) < 0 ? .forward : .back
}

/// A deck's page as it is shown: the slide in view, of how many, and whether it
/// is presented. It holds the web view weakly and watches its scroll view's
/// offset, content size and bounds; the scroll view's delegate stays WebKit's.
@MainActor
@Observable
final class Deck {
    /// Slides in the deck, 0 until the content's height is known.
    private(set) var count = 0
    /// The slide in view, from 1; 0 while there is none.
    private(set) var slide = 0
    private(set) var presenting = false
    /// Whether the small bar shows while presented.
    var barShown = false
    /// Save as PDF made none.
    var pdfFailed = false

    @ObservationIgnored private(set) weak var web: WKWebView?
    /// The scene Present turned, and how it stood before, to turn it back even
    /// after the page has left the window.
    @ObservationIgnored private weak var turned: UIWindowScene?
    @ObservationIgnored private var before = UIInterfaceOrientation.unknown
    @ObservationIgnored private var watches: [NSKeyValueObservation] = []
    /// The height of a slide here: the scroll view's.
    @ObservationIgnored private var band: CGFloat = 0
    /// The slide to put back while a new band is laid out, a turn or Present.
    @ObservationIgnored private(set) var held: Int?
    /// When the band last changed: the hold ends two seconds later at most.
    @ObservationIgnored private var bandSince = ContinuousClock.now
    @ObservationIgnored private var settling: Task<Void, Never>?

    /// The page's web view, before it loads. Its scroll view takes no inset,
    /// so that the band is the whole view.
    func attach(_ web: WKWebView) {
        self.web = web
        band = 0
        held = nil
        settling?.cancel()
        let scroll = web.scrollView
        scroll.contentInsetAdjustmentBehavior = .never
        watches = [
            scroll.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.measure() } },
            scroll.observe(\.contentSize) { [weak self] _, _ in MainActor.assumeIsolated { self?.measure() } },
            scroll.observe(\.bounds) { [weak self] _, _ in MainActor.assumeIsolated { self?.measure() } },
        ]
        // A view made again over the same deck has nothing to say yet, and
        // its view update is not the place to say it.
        Task { @MainActor [weak self] in self?.measure() }
    }

    /// Scrolls to the slide `by` slides on, held between the first and the last.
    func step(_ by: Int) {
        go(to: (held ?? slide) + by)
    }

    /// The slides alone, the screen turned to landscape and kept lit.
    func present() {
        barShown = false
        presenting = true
        turned = web?.window?.windowScene
        before = turned?.effectiveGeometry.interfaceOrientation ?? .unknown
        turn(to: .landscape)
    }

    /// Puts back all that Present changed.
    func leave() {
        guard presenting else { return }
        presenting = false
        barShown = false
        // The turn the screen had: allowing every turn again would leave it in
        // landscape until the phone moves.
        turn(to: before == .unknown ? PushAppDelegate.orientations : UIInterfaceOrientationMask(rawValue: 1 << before.rawValue))
    }

    private func turn(to orientations: UIInterfaceOrientationMask) {
        UIApplication.shared.isIdleTimerDisabled = presenting
        PushAppDelegate.landscapeOnly = presenting
        guard let turned else { return }
        turned.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        // An iPad may ignore it: the frame letterboxes the slide either way.
        turned.requestGeometryUpdate(.iOS(interfaceOrientations: orientations))
    }

    /// Writes the deck as a PDF named after the page, a slide and its notes
    /// each on a page, and opens the share sheet on it. The file goes when the
    /// sheet closes, and a launch empties its folder of one that did not.
    func savePDF(title: String) {
        guard let web, var top = web.window?.rootViewController, let pdf = deckPDF(web),
              let file = try? writeSaved(
                  pdf, of: BlobRef(hash: sha256Hex(pdf), kind: "application/pdf", name: deckPDFName(title)), under: savesFolder
              )
        else {
            pdfFailed = true
            return
        }
        while let presented = top.presentedViewController { top = presented }
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
        // An iPad shows it as a popover, over the middle of the page.
        sheet.popoverPresentationController?.sourceView = web
        sheet.popoverPresentationController?.sourceRect = CGRect(x: web.bounds.midX, y: web.bounds.midY, width: 0, height: 0)
        sheet.popoverPresentationController?.permittedArrowDirections = []
        top.present(sheet, animated: true)
    }

    private func go(to wanted: Int) {
        guard let scroll = web?.scrollView, count > 0 else { return }
        let target = min(max(wanted, 1), count)
        if held != nil { held = target }
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: CGFloat(target - 1) * band), animated: false)
        if slide != target { slide = target }
    }

    /// Reads the band, the count and the slide from the scroll view.
    private func measure() {
        guard let scroll = web?.scrollView else { return }
        if scroll.bounds.height != band {
            // What was showing is put back once the new band is laid out.
            if band > 0, held == nil, slide > 0 { held = slide }
            band = scroll.bounds.height
            bandSince = .now
        }
        if held != nil {
            // Not past the deadline: a page that is never quiet is let go too.
            if ContinuousClock.now - bandSince < .seconds(2) { settle() }
            return
        }
        let count = deckCount(content: scroll.contentSize.height, band: band)
        if self.count != count { self.count = count }
        let slide = deckSlide(offset: scroll.contentOffset.y, band: band, count: count)
        if self.slide != slide { self.slide = slide }
    }

    /// After a new band WebKit lays the page out and then moves the offset,
    /// more than once, and may rest on another slide. So the slide is held
    /// until the view has been quiet for a moment, then put back: the offset it
    /// reports in between is nothing to go by.
    private func settle() {
        settling?.cancel()
        settling = Task { @MainActor [weak self] in
            repeat {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
            } while self?.release() == false
        }
    }

    /// Puts the held slide back, once the content is a whole number of bands
    /// again. A page whose slides do not follow the view's height never is, and
    /// is let go at the deadline.
    private func release() -> Bool {
        guard let slide = held, let scroll = web?.scrollView else { return true }
        let count = deckCount(content: scroll.contentSize.height, band: band)
        let laidOut = count > 0 && abs(scroll.contentSize.height - CGFloat(count) * band) < 1
        guard laidOut || ContinuousClock.now - bandSince >= .seconds(2) else { return false }
        held = nil
        if self.count != count { self.count = count }
        go(to: slide)
        return true
    }
}

/// Prints a page a slide, 1280 by 720 points, through the page's own print
/// style, which breaks after each slide, sets its notes on the next page and
/// prints light.
private final class SlidePrinter: UIPrintPageRenderer {
    static let page = CGRect(x: 0, y: 0, width: 1280, height: 720)
    override var paperRect: CGRect { Self.page }
    override var printableRect: CGRect { Self.page }
}

/// The page as a PDF, nil where the printer gives no page.
@MainActor
func deckPDF(_ web: WKWebView) -> Data? {
    let printer = SlidePrinter()
    printer.addPrintFormatter(web.viewPrintFormatter(), startingAtPageAt: 0)
    let pages = printer.numberOfPages
    guard pages > 0 else { return nil }
    return UIGraphicsPDFRenderer(bounds: SlidePrinter.page).pdfData { context in
        printer.prepare(forDrawingPages: NSRange(location: 0, length: pages))
        for index in 0..<pages {
            context.beginPage()
            printer.drawPage(at: index, in: context.pdfContextBounds)
        }
    }
}

/// The name a deck's PDF goes under: the page's title, whose slash would be a
/// path. `savedFileName` refuses what else is no file name.
func deckPDFName(_ title: String) -> String {
    title.replacingOccurrences(of: "/", with: "-") + ".pdf"
}

/// A deck's page: it stands above its bar, or, presented, fills the screen
/// with nothing else on it. The page is the same view either way, so it is not
/// loaded again.
struct DeckPage<Page: View>: View {
    @Bindable var deck: Deck
    /// Whether the bar draws the number: with scripts on the page draws its own.
    let numbered: Bool
    @ViewBuilder let page: Page

    var body: some View {
        VStack(spacing: 0) {
            page.overlay { if deck.presenting { DeckOverlay(deck: deck) } }
            if !deck.presenting { DeckBar(deck: deck, numbered: numbered) }
        }
        .ignoresSafeArea(edges: deck.presenting ? .all : [])
        .statusBarHidden(deck.presenting)
        .persistentSystemOverlays(deck.presenting ? .hidden : .automatic)
        .toolbar(deck.presenting ? .hidden : .automatic, for: .navigationBar)
        // Not only for the look: with no back button, a swipe steps a slide
        // and does not leave the page.
        .navigationBarBackButtonHidden(deck.presenting)
        .onDisappear { deck.leave() }
        .alert("This deck could not be saved as a PDF.", isPresented: $deck.pdfFailed) {}
    }
}

/// The bar under a deck's page: previous, the number, next and Present. With
/// scripts on the page draws the number, so the bar keeps its place and says
/// it to screen readers, which do not hear the page's.
struct DeckBar: View {
    let deck: Deck
    let numbered: Bool

    var body: some View {
        HStack(spacing: 8) {
            DeckArrow(deck: deck, by: -1)
            Text(deck.count == 0 ? "" : "\(deck.slide) / \(deck.count)")
                .themeType(.label)
                .monospacedDigit()
                .foregroundStyle(numbered ? ThemeColor.textSecondary.color : Color.clear)
                .frame(minWidth: 56)
                .accessibilityElement()
                .accessibilityValue("Slide \(deck.slide) of \(deck.count)")
                .accessibilityIdentifier("deck-number")
                .accessibilityHidden(deck.count == 0)
            DeckArrow(deck: deck, by: 1)
            Spacer(minLength: 8)
            Button("Present") { deck.present() }
                .buttonStyle(FootplateButtonStyle(primary: false))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(deck.count == 0)
                .accessibilityIdentifier("deck-present")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Rectangle().fill(ThemeColor.borderSubtle.color).frame(height: 1) }
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea(edges: .bottom))
    }
}

/// Previous or next, the same in the bar and in Present's small bar.
private struct DeckArrow: View {
    let deck: Deck
    let by: Int

    var body: some View {
        Button { deck.step(by) } label: {
            Image(systemName: by < 0 ? "chevron.left" : "chevron.right")
                .foregroundStyle(deck.count == 0 ? ThemeColor.textDisabled.color : ThemeColor.textPrimary.color)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(deck.count == 0)
        .accessibilityLabel(by < 0 ? "Previous slide" : "Next slide")
        .accessibilityIdentifier(by < 0 ? "deck-previous" : "deck-next")
    }
}

/// Present's clear sheet over the whole page. It takes every touch, so nothing
/// on a slide opens and no drag scrolls; a touch steps by `deckTouch`.
struct DeckOverlay: View {
    let deck: Deck

    var body: some View {
        GeometryReader { space in
            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { touch in
                    switch deckTouch(from: touch.startLocation, to: touch.location, width: space.size.width) {
                    case .back: deck.step(-1)
                    case .forward: deck.step(1)
                    case .middle: deck.barShown.toggle()
                    }
                })
                .accessibilityElement()
                .accessibilityLabel("Presentation")
                .accessibilityValue("Slide \(deck.slide) of \(deck.count)")
                .accessibilityAction(named: "Next slide") { deck.step(1) }
                .accessibilityAction(named: "Previous slide") { deck.step(-1) }
                .accessibilityAction(named: "Close presentation") { deck.leave() }
                .accessibilityAction(.escape) { deck.leave() }
                .accessibilityIdentifier("deck-overlay")
        }
        .overlay(alignment: .bottom) {
            if deck.barShown {
                HStack(spacing: 8) {
                    DeckArrow(deck: deck, by: -1)
                    DeckArrow(deck: deck, by: 1)
                    Button("Close") { deck.leave() }
                        .buttonStyle(FootplateButtonStyle(primary: false))
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityIdentifier("deck-close")
                }
                .padding(8)
                .background(ThemeColor.surfaceRaised.color, in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(ThemeColor.borderSubtle.color) }
                .padding(.bottom, 24)
            }
        }
    }
}
