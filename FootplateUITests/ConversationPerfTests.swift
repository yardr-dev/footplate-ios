import XCTest

// Run by hand, outside .yardr/test, like every FootplateUITests suite.
//
// How a long conversation feels on the screen (footplate-ios-g0jx): the
// demo yard's thread with the yardmaster holds a few hundred letters, so
// opening it, flinging through it, typing into its field and a letter
// arriving while the reader is away from the foot can be measured as the
// person meets them, not summed from the model's parts. Opening, flinging
// and typing are measured twice, on the plain thread and on the same one
// full of asks (`DEMO_ASKS=many`, footplate-ios-v8xe), which should
// read about alike. Opening and flinging are measured a third time with
// large pictures near the foot (`DEMO_PICTURES=large`, footplate-ios-m8fs):
// opening also reports the app's memory (`Memory Peak Physical`), and its
// clock ends where the foot stands, which with pictures is after they were
// first made (the demo's first screen is this thread), so it measures a
// thread opened again. A measure's clock holds XCUITest's own reading of the
// element tree, which is larger where there are more cards, so a ratio of
// two clocks overstates what the person meets. The measures below print their averages
// in the test log (`measured [Clock, seconds] average: …`); they carry no
// bound, because a simulator's numbers move with the Mac it runs on and
// are not a phone's. The steady bound on the cost these measures found
// lives in FootplateTests' `testReadingALongConversationStateStaysCheap`.
// Run on the booted simulator the gate uses:
//   xcodebuild test -project Footplate.xcodeproj -scheme Footplate \
//     -destination 'platform=iOS Simulator,id=7EC91353-EDF5-4E93-B644-46A44BA6CFCB' \
//     -only-testing:FootplateUITests/ConversationPerfTests
final class ConversationPerfTests: XCTestCase {

    /// Opening the long conversation: from the crew sheet's row tap until the
    /// foot of the thread stands in the window, as the screen draws it.
    @MainActor
    func testOpeningTheLongConversation() {
        measureOpening(cards: false)
    }

    @MainActor
    func testOpeningTheConversationFullOfCards() {
        measureOpening(cards: true)
    }

    @MainActor
    func testOpeningTheConversationFullOfPictures() {
        measureOpening(pictures: true)
    }

    @MainActor
    private func measureOpening(cards: Bool = false, pictures: Bool = false) {
        continueAfterFailure = false
        let app = openDemo(app: XCUIApplication(), cards: cards, pictures: pictures)
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTClockMetric(), XCTMemoryMetric(application: app)], options: options) {
            app.openCrewSheet()
            app.crewRow("yardmaster").tap()
            // The field stands under the letters from the first draw;
            // waiting for it lets the page land before the foot is read.
            XCTAssertTrue(app.descendants(matching: .any)["conversation-field"].waitForExistence(timeout: 10))
            let landed = waitFor { self.footShown(app) }
            if !landed {
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.lifetime = .keepAlways
                add(shot)
            }
            XCTAssertTrue(landed, "the conversation opens at its foot")
            // Chat on another conversation, so that the next round opens it afresh.
            app.openCrewSheet()
            app.crewRow("signalman").tap()
            XCTAssertTrue(app.placeTitle("signalman").waitForExistence(timeout: 10))
        }
    }

    /// A fling through the long conversation: drags from the foot up
    /// through the older pages, as the scroll signposts and the clock
    /// see them. The older-page path is exercised, not just the first
    /// page: drags continue past the top of the first page, and the
    /// foot must be found again below every page the fling loaded
    /// (the older page's arrival itself is asserted in
    /// `testScrollingLoadsAnOlderPage`). The letters stand in an
    /// eager stack over the pages loaded (a lazy stack's placement
    /// cost more than it saved on these rows; see the bead's notes),
    /// and the rounds of this measure print their clock per round in
    /// the test log as the pages accumulate.
    /// Traversal of all 290 older letters by drags alone would take
    /// hundreds of drags; the model's `older()` loop to all 300
    /// letters is driven steadily in FootplateTests instead.
    @MainActor
    func testFlingThroughTheLongConversation() {
        measureFlinging(cards: false)
    }

    @MainActor
    func testFlingThroughTheConversationFullOfCards() {
        measureFlinging(cards: true)
    }

    @MainActor
    func testFlingThroughTheConversationFullOfPictures() {
        measureFlinging(pictures: true)
    }

    @MainActor
    private func measureFlinging(cards: Bool = false, pictures: Bool = false) {
        continueAfterFailure = false
        let app = openDemo(app: XCUIApplication(), cards: cards, pictures: pictures)
        openConversation(app)
        XCTAssertTrue(footShown(app), "the conversation opens at its foot")
        let options = XCTMeasureOptions()
        options.iterationCount = 2
        measure(metrics: [XCTClockMetric(), XCTOSSignpostMetric.scrollDecelerationMetric], options: options) {
            // Back at the foot before each fling, then up past the
            // first page so each round loads an older page too. The
            // drags inside the measure are blind: a foot query per
            // drag costs seconds of harness time and measures the
            // harness, not the scroll.
            for _ in 0..<14 { dragToFoot(app) }
            for _ in 0..<12 { dragToOlder(app) }
        }
        XCTAssertTrue(waitFor { !self.footShown(app) }, "the fling leaves the foot behind")
        // Back over every page the fling loaded, to the foot again.
        for _ in 0..<20 { dragToFoot(app) }
        XCTAssertTrue(waitFor { self.footShown(app) }, "the foot is found again below the older pages")
    }

    /// Scrolling to the top of the first page reads the page before
    /// it: past where the first page ended, more drags still bring
    /// new letters into the window, and the foot is found again below
    /// the loaded pages. At the top of the first page alone the extra
    /// drags would only bounce on the same letters.
    @MainActor
    func testScrollingLoadsAnOlderPage() {
        continueAfterFailure = false
        let app = openDemo(app: XCUIApplication())
        openConversation(app)
        XCTAssertTrue(footShown(app), "the conversation opens at its foot")
        // Every loaded letter stands in the tree, so the tree grows
        // by a page when an older page loads: that growth, not the
        // reader's place alone, is the older-page path's sign.
        let firstPage = app.staticTexts.count
        for _ in 0..<16 { dragToOlder(app) }
        XCTAssertTrue(waitFor { !self.footShown(app) }, "the reader is above the first page")
        XCTAssertTrue(waitFor { app.staticTexts.count > firstPage }, "an older page loads above the first page")
        for _ in 0..<30 { dragToFoot(app) }
        XCTAssertTrue(waitFor { self.footShown(app) }, "the foot is found again below the older pages")
    }

    /// A letter arriving while the reader is away from the foot: the
    /// reader is scrolled up the thread, a letter is sent, and the time
    /// until it stands at the foot is the arrival's cost on the screen.
    /// One's own letter is followed to the foot, as it must be.
    @MainActor
    func testArrivalWhileReadingAwayFromTheFoot() {
        continueAfterFailure = false
        let app = openDemo(app: XCUIApplication())
        openConversation(app)
        let field = app.descendants(matching: .any)["conversation-field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        // The demo's yardmaster asks for a command in the first answer of a
        // run, and the card stands under every letter sent until it is
        // answered. So it is answered first, and the letters timed below
        // arrive as in any conversation.
        field.tap()
        field.typeText("Before the probes")
        app.buttons["Send"].tap()
        let allow = app.buttons["live-answer-1"]
        XCTAssertTrue(allow.waitForExistence(timeout: 20))
        // A button takes a tap once it has stood still for half a second.
        Thread.sleep(forTimeInterval: 1)
        allow.tap()
        XCTAssertTrue(allow.waitForNonExistence(timeout: 10))
        for _ in 0..<5 { dragToOlder(app) }
        XCTAssertTrue(waitFor { !self.footShown(app) }, "the reader is away from the foot")
        // Timed by hand, three times: the send's own typing is not the
        // arrival, so the clock starts at Send and stops when the letter
        // stands at the foot. The times print in the test log.
        for sent in 1...3 {
            let words = "Arrival probe \(sent) on the long thread"
            field.tap()
            field.typeText(words)
            let start = ContinuousClock.now
            app.buttons["Send"].tap()
            let arrived = app.staticTexts.matching(NSPredicate(format: "label == %@", words)).firstMatch
            XCTAssertTrue(arrived.waitForExistence(timeout: 10))
            XCTAssertTrue(arrived.isHittable, "one's own letter is followed to the foot")
            print("arrival \(sent): \(start.duration(to: .now))")
            // Away from the foot again for the next arrival.
            for _ in 0..<5 { dragToOlder(app) }
            XCTAssertTrue(waitFor { !self.footShown(app) }, "the reader is away from the foot")
        }
    }

    /// Typing into the field at the foot of the long conversation: forty
    /// characters, one call each and each waited for, as a person types (the
    /// whole string in one call is taken in a burst that the screen draws
    /// only a few times), timed from the first to the app idle with the last.
    @MainActor
    func testTypingInTheLongConversation() {
        measureTyping(cards: false)
    }

    @MainActor
    func testTypingInTheConversationFullOfCards() {
        measureTyping(cards: true)
    }

    @MainActor
    private func measureTyping(cards: Bool) {
        continueAfterFailure = false
        let app = openDemo(app: XCUIApplication(), cards: cards)
        openConversation(app)
        let field = app.descendants(matching: .any)["conversation-field"].firstMatch
        field.tap()
        let words = "The night service moves to platform two."
        XCTAssertEqual(words.count, 40)
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        options.invocationOptions = [.manuallyStop]
        measure(metrics: [XCTClockMetric()], options: options) {
            // Typed through the application, not the field, so that the
            // clock does not hold a search of the element tree.
            for letter in words { app.typeText(String(letter)) }
            stopMeasuring()
            XCTAssertEqual(field.value as? String, words)
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: words.count))
        }
    }

    /// One drag toward the older letters: from the foot, a drag down
    /// the screen. (A swipe on the app or on the first scroll view
    /// lands on a code block's own sideways scroll and never moves
    /// the conversation.)
    @MainActor
    private func dragToOlder(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    /// One drag back toward the foot. It starts above the composer, whose box
    /// reaches up to 0.8 of the window over the tab bar: a drag begun there
    /// moves nothing.
    @MainActor
    private func dragToFoot(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    /// Whether the foot letter stands in the window: it is in the
    /// tree only near where the reader is, and an element laid out
    /// outside the window has no hittable point to ask for.
    @MainActor
    private func footShown(_ app: XCUIApplication) -> Bool {
        let letter = foot(app)
        guard letter.exists else { return false }
        return letter.frame.intersects(app.frame)
    }

    /// Whether `condition` holds within a few seconds.
    @MainActor
    private func waitFor(_ condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return condition()
    }

    /// The demo yard open on Chat, from a fresh launch, standing on another
    /// conversation than the yardmaster's, which the tests open. `cards`
    /// fills the yardmaster's with asks, `pictures` gives it large pictures.
    @MainActor
    private func openDemo(app: XCUIApplication, cards: Bool = false, pictures: Bool = false) -> XCUIApplication {
        // A launch that finds the last test's demo still open in the
        // app's memory starts there, not at the first screen.
        app.terminate()
        if cards { app.launchEnvironment["DEMO_ASKS"] = "many" }
        if pictures { app.launchEnvironment["DEMO_PICTURES"] = "large" }
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))
        // A measure of pictures that draws none measures nothing.
        if pictures {
            XCTAssertTrue(app.images["screen-6.png"].waitForExistence(timeout: 20), "the large pictures stand near the foot")
        }
        app.openConversation("signalman")
        return app
    }

    /// The yardmaster's conversation open at its foot.
    @MainActor
    private func openConversation(_ app: XCUIApplication) {
        app.openConversation("yardmaster")
        XCTAssertTrue(app.descendants(matching: .any)["conversation-field"].waitForExistence(timeout: 20))
        XCTAssertTrue(waitFor { self.footShown(app) }, "the conversation opens at its foot")
    }

    /// Every element carrying the foot letter's words: the conversation's
    /// own letter while it stands in the tree, and the crew sheet's row
    /// preview while that stands.
    @MainActor
    private func footWords(_ app: XCUIApplication) -> XCUIElementQuery {
        // The letter's words carry yd-7h9q as a chip, so they stand as
        // more than one element; the words after the chip serve.
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'is with a builder now'"))
    }

    /// The newest letter of the demo thread, at the conversation's foot.
    @MainActor
    private func foot(_ app: XCUIApplication) -> XCUIElement {
        // The crew sheet's row preview carries the same words while the
        // sheet stands, so the last match serves: the conversation's own
        // letter stands after it in the tree.
        let words = footWords(app)
        return words.element(boundBy: words.count - 1)
    }
}
