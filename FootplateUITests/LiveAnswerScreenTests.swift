import XCTest

// Run by hand, outside .yardr/test: `.yardr/ui-test LiveAnswerScreenTests`. In
// the demo, on an app with no yard paired: its yardmaster answers each letter
// live, with a tool run in the middle, some fifteen seconds in all. A reader at
// the foot is at the foot from the first word to the letter, and one who
// scrolled up stays on the letter they were reading (footplate-ios-fqqy). The
// hosted test of the same (CrewScreenshotTests) writes the scroll view's offset
// itself; here the scrolling is a finger's.
final class LiveAnswerScreenTests: XCTestCase {
    /// The answer's last words: in the tree once the letter has come, since a
    /// screen reader is told nothing of the words before.
    private let last = "In a yard of your own they would."

    @MainActor
    func testAReaderAtTheFootStaysAtTheFoot() {
        let app = enterTheDemo()
        send("How is the yard?", in: app)
        let state = app.descendants(matching: .any)["live-state"]
        XCTAssertTrue(state.waitForExistence(timeout: 10), "the answer begins")
        let composer = app.descendants(matching: .any)["conversation-field"]
        var seen: Set<String> = []
        var lowest: CGFloat = 0, highest = CGFloat.greatestFiniteMagnitude
        let letter = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", last)).firstMatch
        while !letter.exists {
            // One reading of both: the state may go between two.
            guard let now = try? state.snapshot() else { continue }
            XCTAssertTrue(letter.exists || now.frame.maxY < composer.frame.minY, "what is said stands over the composer")
            seen.insert(now.label)
            // From the first words on: the letter just sent has risen by then.
            if seen.contains("Writing") { (lowest, highest) = (max(lowest, now.frame.minY), min(highest, now.frame.minY)) }
            if seen.count == 2, shots.insert(now.label).inserted { shoot(app, "live-\(now.label)") }
        }
        XCTAssertEqual(seen.subtracting([""]), ["Writing", "Working"])
        XCTAssertEqual(lowest, highest, accuracy: 2, "what is said stays where it is as the words grow over it")
        XCTAssertTrue(letter.isHittable)
        XCTAssertLessThan(letter.frame.maxY, composer.frame.minY, "the letter's foot is over the composer")
        shoot(app, "live-letter")
    }

    @MainActor
    func testAReaderWhoScrolledUpStaysWhereTheyAre() {
        let app = enterTheDemo()
        send("How is the yard?", in: app)
        let letter = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", last))
        XCTAssertTrue(letter.firstMatch.waitForExistence(timeout: 40), "the first answer")
        send("And the lamps?", in: app)
        let state = app.descendants(matching: .any)["live-state"]
        XCTAssertTrue(state.waitForExistence(timeout: 10), "the second answer begins")
        // Held at its end, so that nothing is flung.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)),
            withVelocity: .fast, thenHoldForDuration: 0.3
        )
        let reading = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Your letter is here")).firstMatch
        XCTAssertTrue(app.eventually { reading.isHittable }, "the first answer is in view")
        let at = reading.frame.minY
        XCTAssertTrue(state.exists, "it is still being written")
        shoot(app, "live-scrolled-up")
        while letter.count < 2, state.exists {
            XCTAssertEqual(reading.frame.minY, at, accuracy: 1, "as the answer grows")
        }
        XCTAssertTrue(app.eventually { letter.count == 2 }, "the second letter")
        // Past the time a letter is scrolled to.
        XCTAssertFalse(app.eventually(timeout: 2) { abs(reading.frame.minY - at) > 1 }, "as the letter comes")
        shoot(app, "live-scrolled-up-letter")
    }

    private var shots: Set<String> = []

    @MainActor
    private func enterTheDemo() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func send(_ words: String, in app: XCUIApplication) {
        let field = app.descendants(matching: .any)["conversation-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(words)
        app.buttons["Send"].tap()
    }

    @MainActor
    private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
