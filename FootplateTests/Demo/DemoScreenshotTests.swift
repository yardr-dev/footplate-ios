@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// Try a demo rendered in the simulator (the bead's screenshots): the Pair
// screen a person with no yard sees, with the button, and the demo's tabs
// under their banner with the data the yard makes up, Chat on the
// coordinator's conversation with the crew sheet and the yard drawer over it,
// in the system's dark and light, at phone and pad size, the Pair screen at the
// largest text size too. Hand-run for the bead note; the gate
// runs it too, and it asserts that each screen renders non-empty, that the
// demo has data to draw, that the question's card opened from Chat draws
// as the one over Decide's list, that the banner and the header are
// lower at a large text size where the height is compact, and that the
// banner's fill runs to the sides of a phone held sideways. PNGs land in
// `TEST_RUNNER_DEMO_SHOTS_DIR`, or the temporary directory's `demo-shots`
// where that names none.
@MainActor
final class DemoScreenshotTests: XCTestCase {
    private let phone = CGSize(width: 402, height: 874)
    private let pad = CGSize(width: 834, height: 1194)

    private func scene() throws -> UIWindowScene {
        try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
    }

    private func shots() throws -> URL {
        let dir = ProcessInfo.processInfo.environment["DEMO_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("demo-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testTheFirstScreenOffersTheDemo() async throws {
        let scene = try scene()
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        let pair = PairModel(pairer: Pairer(edge: try fake.edge(), records: records), records: records, nav: Nav())
        XCTAssertEqual(records.kept.yards, [])
        XCTAssertEqual(pair.state.step, .choose)
        let dir = try shots()
        // The camera is there on a phone, so the screen is drawn as a
        // phone's: Scan, Type the code and Try a demo.
        let screen = PairScreen(model: pair, scannerAvailable: true, onDemo: {})
        // The sentence a new person reads first stands whole, at the default
        // text size and at the largest (footplate-ios-hkkt). It is read off the
        // picture, punctuation aside: OCR reads a quote mark its own way.
        let sentence = "Pair this phone with a yard In footplate on your computer choose Pair a phone and scan the code"
        for (text, tag) in [(DynamicTypeSize.large, ""), (.accessibility5, "-ax5")] {
            for (style, word) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
                let shot = try await renderScreenshot(
                    screen.environment(\.dynamicTypeSize, text), scene: scene, size: phone, style: style,
                    to: dir.appendingPathComponent("first\(tag)-iphone-\(word).png")
                )
                let read = try words(in: shot).filter { $0.isLetter || $0.isWhitespace }
                    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
                XCTAssertTrue(read.contains(sentence), "the sentence is not whole in \(word) at \(text): \(read)")
            }
        }
        try await render(screen, scene: scene, size: pad, style: .dark, to: dir.appendingPathComponent("first-ipad-dark.png"))
    }

    func testTheDemoTabsRender() async throws {
        let scene = try scene()
        let demo = Demo()
        defer { demo.close() }
        let deadline = ContinuousClock.now + .seconds(10)
        while demo.inbox.state.rows.isEmpty || demo.decisions.state.open.isEmpty, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(demo.inbox.state.rows.isEmpty)
        XCTAssertEqual(demo.decisions.state.open.count, 1)
        demo.line.open(yard: "demo")
        defer { demo.line.leave() }
        while !demo.line.state.read, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(demo.line.state.read)
        let dir = try shots()
        func tabs() -> DemoTabs {
            DemoTabs(demo: demo, onLeave: {})
        }

        // Chat on a first visit is the coordinator's conversation, kept for
        // no yard until one is opened, under the header with the crew
        // member's state word and the crew button, whose dot says the yard's
        // notices are unread. The crew sheet comes from the right over it.
        demo.nav.place = .chat
        let first = try XCTUnwrap(demo.inbox.state.chat)
        XCTAssertEqual(first.route, ConversationRoute(yard: "demo", with: "yardmaster"))
        XCTAssertEqual(first.state, "waiting on you")
        XCTAssertTrue(demo.inbox.state.otherUnread)
        XCTAssertEqual(demo.records.kept.lastWith, [:])
        demo.conversation.open(yard: "demo", with: "yardmaster")
        defer { demo.conversation.leave() }
        while demo.conversation.state.letters.count < 30, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(demo.conversation.state.letters.count, 30)
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("chat-iphone-dark.png"))
        try await render(tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("chat-iphone-light.png"))
        try await render(tabs(), scene: scene, size: pad, style: .dark, to: dir.appendingPathComponent("chat-ipad-dark.png"))
        demo.nav.showCrew()
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("crew-sheet-iphone-dark.png"))
        try await render(tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("crew-sheet-iphone-light.png"))
        demo.nav.crewShown = false
        demo.nav.place = .decide
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("decide-iphone-dark.png"))
        demo.nav.place = .lines
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("lines-iphone-dark.png"))
        // The line pushed as its route map, and a bead as its card: no
        // page to open in a browser.
        demo.nav.openLine(yard: "demo", depot: "timetable", flow: "default")
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("route-iphone-dark.png"))
        demo.line.openBead("yd-7h9q")
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("bead-iphone-dark.png"))
        demo.nav.linesPath = []

        // The yard drawer over the demo's tabs (the one-header design, 3.7):
        // the demo yard counted as a demo, since it is not paired, with no
        // chevron and nothing to rename or forget, the way out in place of
        // pairing another yard, and the operator's foot. The banner stands
        // above the header and the drawer.
        XCTAssertTrue(demo.inbox.state.demo)
        XCTAssertEqual(demo.inbox.state.yardsCount, "1 demo")
        demo.nav.place = .chat
        demo.nav.showYards()
        try await render(tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent("drawer-iphone-dark.png"))
        try await render(tabs(), scene: scene, size: phone, style: .light, to: dir.appendingPathComponent("drawer-iphone-light.png"))
        demo.nav.yardListShown = false

        // A row of the crew sheet is Chat on it.
        demo.nav.openConversation(yard: "demo", with: "signalman")
        XCTAssertEqual(demo.nav.place, .chat)
        XCTAssertEqual(demo.records.kept.lastWith, ["demo": "signalman"])
        XCTAssertEqual(demo.inbox.state.chat?.route, ConversationRoute(yard: "demo", with: "signalman"))

        // The question's card, opened as a notification's tap opens it, in a
        // window on Chat, whose Decide was never shown, and in one standing on
        // Decide's list: one picture. A stack built with the card already on
        // its path has no inline title to take after the list's, and drew a
        // large "Decision" over the card's first line (footplate-ios-xnv8).
        defer { demo.decision.leave() }
        func card(openedFrom place: Place, to name: String) async throws -> UIImage {
            demo.nav.decidePath = []
            demo.nav.place = place
            return try await renderScreenshot(
                tabs(), scene: scene, size: phone, style: .dark, to: dir.appendingPathComponent(name)
            ) { _ in
                // The place stands before the card is opened from it.
                try await Task.sleep(for: .milliseconds(700))
                demo.nav.showDecision(yard: "demo", bead: "yd-4k2m", ask: 3)
                let read = ContinuousClock.now + .seconds(10)
                while !demo.decision.state.read, ContinuousClock.now <= read {
                    try await Task.sleep(for: .milliseconds(10))
                }
                XCTAssertTrue(demo.decision.state.read)
                // The push and its bar settle.
                try await Task.sleep(for: .milliseconds(1200))
            }
        }
        let cold = try await card(openedFrom: .chat, to: "decision-iphone-dark.png")
        let warm = try await card(openedFrom: .decide, to: "decision-over-list-iphone-dark.png")
        let over = try words(in: warm)
        XCTAssertTrue(over.contains("Ask about this"), "the card does not stand over the list: \(over)")
        XCTAssertLessThanOrEqual(
            try largestStep(from: cold, to: warm), 2,
            "the card opened from Chat is not drawn as the card over the list: compare the two in \(dir.path)"
        )
    }

    /// The largest step, of 255, in any channel between two drawn pictures of
    /// one size. The bytes are not the test: the glass of the back button comes
    /// out a level apart, in a few pixels, from one window to the next.
    private func largestStep(from one: UIImage, to other: UIImage) throws -> Int {
        let row = Int(one.size.width * one.scale) * 4
        let a = try bytes(of: one)
        let b = try bytes(of: other)
        var step = 0
        // Only the rows that differ are walked byte by byte: all of two such
        // pictures takes seconds in a debug build.
        for start in stride(from: 0, to: a.count, by: row) where a[start..<start + row] != b[start..<start + row] {
            for i in start..<start + row {
                step = max(step, abs(Int(a[i]) - Int(b[i])))
            }
        }
        return step
    }

    /// A drawn picture's pixels as 8-bit RGBA, row by row from the top,
    /// whatever depth it was drawn at.
    private func bytes(of image: UIImage) throws -> Data {
        let bitmap = try XCTUnwrap(image.cgImage, "nothing drawn")
        let row = bitmap.width * 4
        let context = try XCTUnwrap(CGContext(
            data: nil, width: bitmap.width, height: bitmap.height, bitsPerComponent: 8, bytesPerRow: row,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(bitmap, in: CGRect(x: 0, y: 0, width: bitmap.width, height: bitmap.height))
        return Data(bytes: try XCTUnwrap(context.data), count: row * bitmap.height)
    }

    /// The colour of a drawn picture at a point of the window.
    private func colour(of image: UIImage, at point: CGPoint) throws -> [UInt8] {
        let row = Int(image.size.width * image.scale)
        let start = (Int(point.y * image.scale) * row + Int(point.x * image.scale)) * 4
        return Array(try bytes(of: image)[start..<start + 4])
    }

    func testTheDemoProvidersListAndCardRender() async throws {
        let scene = try scene()
        let demo = Demo()
        defer { demo.close() }
        let deadline = ContinuousClock.now + .seconds(10)
        while demo.inbox.state.rows.isEmpty, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let dir = try shots()

        demo.inbox.providersModel.open()
        defer { demo.inbox.providersModel.leave() }
        while demo.inbox.providersModel.state.rows == nil || demo.inbox.providersModel.state.usageReading,
              ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(demo.inbox.providersModel.state.rows?.count, 4)
        XCTAssertEqual(demo.inbox.providersModel.state.usage.count, 3)
        // As a phone shows it, and whole, in a window tall enough for all of it.
        let whole = CGSize(width: phone.width, height: 1400)
        for (style, look) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
            for (size, name) in [(phone, "providers-iphone"), (whole, "providers-whole")] {
                try await render(
                    ProvidersScreen(model: demo.inbox.providersModel, onClose: {}),
                    scene: scene, size: size, style: style,
                    to: dir.appendingPathComponent("\(name)-\(look).png")
                )
            }
        }
        // At the largest text size a window's name, amount and `Used up` do not
        // fit one row, and no word of them is broken to make them. Read off
        // the picture, down at the second account.
        let large = try await renderScreenshot(
            ProvidersScreen(model: demo.inbox.providersModel, onClose: {})
                .environment(\.dynamicTypeSize, .accessibility5),
            scene: scene, size: whole, style: .dark,
            to: dir.appendingPathComponent("providers-ax5-dark.png")
        ) { view in
            try await Task.sleep(for: .milliseconds(700))
            let scroll = try XCTUnwrap(verticalScroll(in: view))
            scroll.contentOffset.y = scroll.contentSize.height * 0.25
            try await Task.sleep(for: .milliseconds(300))
        }
        let read = try words(in: large)
        XCTAssertTrue(read.contains("Weekly") && read.contains("Used up"), "a word is broken or gone: \(read)")

        let edge = try Edge(origin: DemoTransport.origin, transport: demo.transport)
        let client = try edge.yardDirect(device: "demo")
        let step = try await client.providerStep(kind: "claude", step: "sign_in", actor: "guest")
        demo.nav.showDecision(yard: "demo", bead: step.bead, ask: step.ask)
        demo.decision.open(yard: "demo", bead: step.bead, ask: step.ask)
        defer { demo.decision.leave() }
        while !demo.decision.state.read, ContinuousClock.now <= deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(demo.decision.state.read)
        try await render(
            DemoTabs(demo: demo, onLeave: {}),
            scene: scene, size: phone, style: .dark,
            to: dir.appendingPathComponent("provider-card-iphone-dark.png")
        )
    }

    // Held sideways a phone is wide enough for large text side by side and too
    // low to stand one thing over another: the demo's banner, and a place's
    // header with a word beside its name, are lower where the height is compact
    // (footplate-ios-9yj0). At the default size they are a row either way.
    func testLargeTextStandsInARowWhereTheHeightIsCompact() {
        func height(_ view: some View, _ text: DynamicTypeSize, _ heightClass: UserInterfaceSizeClass, width: CGFloat = 750) -> CGFloat {
            UIHostingController(
                rootView: view.environment(\.dynamicTypeSize, text).environment(\.verticalSizeClass, heightClass)
            ).sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)).height
        }
        let header = PlaceHeader(
            state: InboxState(head: "demo · guest"), title: "yardmaster", word: "waiting on you", waiting: true,
            onYards: {}, onAct: {}
        ) { CrewButton(unread: true, action: {}) }
        for (name, view) in [("banner", AnyView(DemoBanner(onLeave: {}))), ("header", AnyView(header))] {
            XCTAssertLessThan(height(view, .accessibility2, .compact), height(view, .accessibility2, .regular), name)
            XCTAssertEqual(height(view, .large, .compact), height(view, .large, .regular), name)
        }
        // Upright, at the largest size, the banner leaves the screen under it
        // room: it is at most a quarter of an iPhone 17 Pro's height, at that
        // phone's width (footplate-ios-1xnn).
        XCTAssertLessThanOrEqual(
            height(DemoBanner(onLeave: {}), .accessibility5, .regular, width: phone.width), 218
        )
    }

    // Held sideways a phone has safe area at its sides, and the banner's raised
    // fill runs through it to both edges of the screen, as the header's ground
    // under it does (footplate-ios-r0wt). The words and the button stay inside
    // the safe area, so a point just inside it is clear of them.
    func testTheBannersFillRunsToTheSidesOfAPhoneHeldSideways() async throws {
        let scene = try scene()
        let dir = try shots()
        let size = CGSize(width: 874, height: 402)
        // The banner at the top of the window over a ground of another colour,
        // which shows where the fill stops: the window's own is as white as
        // the fill in light.
        let banner = DemoBanner(onLeave: {})
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.red.ignoresSafeArea())
        for (style, word) in [(UIUserInterfaceStyle.dark, "dark"), (.light, "light")] {
            var safe = UIEdgeInsets.zero
            let shot = try await renderScreenshot(
                banner, scene: scene, size: size, style: style,
                extraSafeArea: UIEdgeInsets(top: 0, left: 62, bottom: 0, right: 62),
                to: dir.appendingPathComponent("banner-sideways-\(word).png")
            ) { view in
                try await waitFor("the window's side safe area") {
                    view.safeAreaInsets.left >= 62 && view.safeAreaInsets.right >= 62
                }
                safe = view.safeAreaInsets
            }
            XCTAssertGreaterThanOrEqual(min(safe.left, safe.right), 62, "\(word): the window has its sides")
            // A height among the banner's own rows.
            let y = safe.top + 10
            let fill = try colour(of: shot, at: CGPoint(x: safe.left + 5, y: y))
            let ground = try colour(of: shot, at: CGPoint(x: safe.left + 5, y: size.height - 20))
            XCTAssertNotEqual(fill, ground, "\(word): the height is inside the banner's fill")
            XCTAssertEqual(try colour(of: shot, at: CGPoint(x: 5, y: y)), fill, "\(word): the left side")
            XCTAssertEqual(try colour(of: shot, at: CGPoint(x: size.width - 5, y: y)), fill, "\(word): the right side")
        }
    }

    // Held sideways a phone has too little height for the banner, the header,
    // the composer, the keyboard and a line of the conversation, so while the
    // keyboard is up there the banner and the header are left out, and come
    // back when it shuts (yd-896k). The thread stays the view it was, so a
    // reader at its foot stays there and one up it is not moved. Where the
    // height is not compact they stay. What stands is read off the drawn view:
    // the banner's button, and the header's yard line.
    func testTheBannerAndTheHeaderAreLeftOutWhileTypingSideways() async throws {
        let scene = try scene()
        let demo = Demo()
        defer { demo.close() }
        demo.nav.place = .chat
        let chrome: Set = ["Pair a real yard", "guest"]
        let shows = UIResponder.keyboardWillShowNotification
        let hides = UIResponder.keyboardWillHideNotification
        let dir = try shots()
        for (name, height, typing) in [("compact", UserInterfaceSizeClass.compact, Set<String>()), ("regular", .regular, chrome)] {
            try await renderScreenshot(
                DemoTabs(demo: demo, onLeave: {}).environment(\.verticalSizeClass, height),
                scene: scene, size: CGSize(width: 874, height: 402), style: .dark,
                to: dir.appendingPathComponent("sideways-\(name).png")
            ) { view in
                @MainActor func stands(_ expected: Set<String>, _ when: String) async throws {
                    let deadline = ContinuousClock.now + .seconds(10)
                    var read = ""
                    repeat {
                        try await Task.sleep(for: .milliseconds(100))
                        read = try words(in: UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
                            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
                        })
                    } while (chrome.filter { read.contains($0) } != expected || !read.contains("Write back"))
                        && ContinuousClock.now <= deadline
                    XCTAssertEqual(chrome.filter { read.contains($0) }, expected, "\(name) height, \(when): \(read)")
                    XCTAssertTrue(read.contains("Write back"), "\(name) height, \(when), the field stands: \(read)")
                }
                // The keyboard comes or goes. The wait is past the thread's
                // 300 ms scroll to its foot, and gives a change that is not to
                // happen the time to show.
                @MainActor func keyboard(_ change: NSNotification.Name, _ expected: Set<String>, _ when: String) async throws {
                    NotificationCenter.default.post(name: change, object: nil)
                    try await Task.sleep(for: .milliseconds(700))
                    try await stands(expected, when)
                }
                try await stands(chrome, "before the keyboard")
                guard typing.isEmpty else {
                    try await keyboard(shows, typing, "the keyboard up")
                    try await keyboard(hides, chrome, "the keyboard shut")
                    return
                }
                // Of any height: the thread is low in this window, which keeps
                // a portrait phone's safe areas.
                let thread = try XCTUnwrap(verticalScroll(in: view, tallerThan: 0), "the thread")
                func foot() -> CGFloat {
                    thread.contentSize.height - thread.bounds.height + thread.adjustedContentInset.bottom
                }
                // Where the reader is in the content, whatever the insets: the
                // thread reaches under the safe area once the header is gone.
                func place() -> CGFloat {
                    thread.contentOffset.y + thread.adjustedContentInset.top
                }
                for up in [false, true] {
                    let reader = up ? "a reader up the thread" : "a reader at the foot"
                    if up {
                        thread.contentOffset.y = 200 - thread.adjustedContentInset.top
                        try await Task.sleep(for: .milliseconds(500))
                    } else {
                        try await waitFor("the thread at its foot") {
                            thread.contentSize.height > thread.bounds.height && thread.contentOffset.y >= foot() - 64
                        }
                    }
                    let was = place()
                    for (change, expected) in [(shows, typing), (hides, chrome)] {
                        try await keyboard(change, expected, reader)
                        XCTAssertTrue(verticalScroll(in: view, tallerThan: 0) === thread, "\(reader): the same thread")
                        if up {
                            XCTAssertEqual(place(), was, accuracy: 1, "\(reader) is not moved")
                        } else {
                            XCTAssertGreaterThanOrEqual(thread.contentOffset.y, foot() - 64, "\(reader) stays there")
                        }
                    }
                }
            }
        }
    }

    private func render(
        _ view: some View, scene: UIWindowScene, size: CGSize, style: UIUserInterfaceStyle, to file: URL
    ) async throws {
        try await renderScreenshot(view, scene: scene, size: size, style: style, to: file)
    }
}
