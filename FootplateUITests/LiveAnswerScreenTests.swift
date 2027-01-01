import XCTest

// Run by hand, outside .yardr/test: `.yardr/ui-test LiveAnswerScreenTests`. In
// the demo, on an app with no yard paired: its yardmaster answers each letter
// live, with a tool run in the middle, some fifteen seconds in all, and in the
// first of those answers asks for a command. A reader at the foot is at the
// foot from the first word to the letter, and one who scrolled up stays on the
// letter they were reading (footplate-ios-fqqy). The question stands under the
// words with its two buttons, and Stop ends the turn (footplate-ios-81sz). The
// hosted test of the same (CrewScreenshotTests) writes the scroll view's offset
// itself; here the scrolling and the taps are a finger's.
// A letter sent while an answer stands is on the screen, with the keyboard up,
// at the default and a large text size (footplate-ios-a38p).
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
        var allowed = false
        while !letter.exists {
            // One reading of both: the state may go between two.
            guard let now = try? state.snapshot() else { continue }
            XCTAssertTrue(letter.exists || now.frame.maxY < composer.frame.minY, "what is said stands over the composer")
            seen.insert(now.label)
            // From the first words on: the letter just sent has risen by then.
            // By its middle: the line is taller with the dots that move than with
            // the still one of a wait, about the same words.
            if seen.contains("Writing") { (lowest, highest) = (max(lowest, now.frame.midY), min(highest, now.frame.midY)) }
            if seen.count == 2, shots.insert(now.label).inserted { shoot(app, "live-\(now.label)") }
            if now.label == "Waiting on you", !allowed {
                allowed = true
                allow(in: app)
            }
        }
        XCTAssertEqual(seen.subtracting([""]), ["Writing", "Working", "Waiting on you"])
        XCTAssertEqual(lowest, highest, accuracy: 2, "what is said stays where it is as the words grow over it")
        XCTAssertTrue(letter.isHittable)
        XCTAssertLessThan(letter.frame.maxY, composer.frame.minY, "the letter's foot is over the composer")
        shoot(app, "live-letter")
    }

    @MainActor
    func testAReaderWhoScrolledUpStaysWhereTheyAre() {
        let app = enterTheDemo()
        send("How is the yard?", in: app)
        allow(in: app)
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

    @MainActor
    func testTheQuestionOpensTheCardAndStopEndsTheTurn() {
        let app = enterTheDemo()
        send("How is the yard?", in: app)
        let allow = app.buttons["live-answer-1"]
        XCTAssertTrue(allow.waitForExistence(timeout: 20), "the question")
        XCTAssertEqual(allow.label, "Answer yardmaster: Allow once")
        XCTAssertEqual(app.buttons["live-answer-2"].label, "Answer yardmaster: No")
        let stop = app.buttons["live-stop"]
        XCTAssertEqual(stop.label, "Stop yardmaster")
        shoot(app, "live-question")
        // A tap beside the buttons opens the card in Decide.
        app.descendants(matching: .any)["live-question"].tap()
        XCTAssertTrue(app.navigationBars["Decision"].waitForExistence(timeout: 10))
        // The card's screen has no tabs: back, and over to Chat.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Chat"].tap()
        XCTAssertTrue(allow.waitForExistence(timeout: 10), "still asked")
        stop.tap()
        let stopped = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "This turn was stopped before it ended.")
        ).firstMatch
        XCTAssertTrue(stopped.waitForExistence(timeout: 10), "what was written is posted, saying so")
        XCTAssertFalse(allow.exists)
        XCTAssertFalse(stop.exists)
        shoot(app, "live-stopped")
    }

    /// The largest text under the accessibility sizes, at which the demo's
    /// banner and header still leave the thread a room with the keyboard up.
    private let textSizes = [("default", "UICTContentSizeCategoryL"), ("large", "UICTContentSizeCategoryXXXL")]

    /// The demo's answer holds at its question, so nothing grows meanwhile.
    @MainActor
    func testALetterSentUnderAQuestionStaysOnTheScreen() {
        for (word, size) in textSizes {
            let app = enterTheDemo(textSize: size)
            send("How is the yard?", in: app)
            XCTAssertTrue(app.buttons["live-answer-1"].waitForExistence(timeout: 20), "the question")
            send("And the lamps?", in: app)
            let letter = app.staticTexts["And the lamps?"]
            assertStandsOnScreen(letter, in: app, word)
            XCTAssertTrue(app.keyboards.firstMatch.exists, "\(word): with the keyboard up")
            shoot(app, "sent-under-question-\(word)")
        }
    }

    /// The second answer asks nothing and is written for some eight seconds: at
    /// the large text size it is taller than the room long before it is done.
    @MainActor
    func testALetterSentUnderAGrowingAnswerStaysPut() {
        let app = enterTheDemo(textSize: textSizes[1].1)
        send("How is the yard?", in: app)
        allow(in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", last)).firstMatch.waitForExistence(timeout: 40), "the first answer")
        send("And the lamps?", in: app)
        let second = app.staticTexts["And the lamps?"]
        let state = app.descendants(matching: .any)["live-state"]
        let field = app.descendants(matching: .any)["conversation-field"]
        let title = app.placeTitle("yardmaster")
        field.tap()
        field.typeText("And the sidings?")
        XCTAssertTrue(
            app.eventually(timeout: 20) { state.exists && state.frame.minY - second.frame.maxY > field.frame.minY - title.frame.maxY },
            "an answer taller than the room"
        )
        app.buttons["Send"].tap()
        let third = app.staticTexts["And the sidings?"]
        XCTAssertTrue(app.eventually { third.isHittable && third.frame.minY >= title.frame.maxY }, "the letter sent is on the screen")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(state.exists, "the answer is still being written")
        let (at, foot) = (third.frame.minY, state.frame.minY)
        XCTAssertFalse(app.eventually(timeout: 2) { abs(third.frame.minY - at) > 1 }, "and stays there as the answer grows")
        XCTAssertGreaterThan(state.frame.minY, foot, "which it did")
        shoot(app, "sent-under-growing-answer")
    }

    /// Where the letter and the answer under it fit, the foot is as ever. The
    /// letter is typed while the answer holds at its question and sent as soon
    /// as it goes on, while it is still short.
    @MainActor
    func testALetterSentUnderAShortAnswerLooksAsEver() {
        for (word, size) in textSizes {
            let app = enterTheDemo(textSize: size)
            send("How is the yard?", in: app)
            let allow = app.buttons["live-answer-1"]
            XCTAssertTrue(allow.waitForExistence(timeout: 20), "the question")
            let state = app.descendants(matching: .any)["live-state"]
            let field = app.descendants(matching: .any)["conversation-field"]
            field.tap()
            field.typeText("Ok?")
            // Long enough for the buttons to take a tap.
            Thread.sleep(forTimeInterval: 1)
            let rests = field.frame.minY - state.frame.maxY
            allow.tap()
            XCTAssertTrue(
                app.eventually(timeout: 5) { state.label == "Working" },
                "\(word): the answer goes on before it grows"
            )
            app.buttons["Send"].tap()
            let letter = app.staticTexts["Ok?"]
            XCTAssertTrue(app.eventually { letter.isHittable }, "\(word): the letter sent is on the screen")
            shoot(app, "sent-under-short-answer-\(word)")
            XCTAssertFalse(allow.exists, "\(word): under an answer that goes on")
            XCTAssertEqual(field.frame.minY - state.frame.maxY, rests, accuracy: 2, "\(word): which rests where it did")
        }
    }

    /// `letter` stands whole between the header and the composer, and goes on
    /// standing there.
    @MainActor
    private func assertStandsOnScreen(_ letter: XCUIElement, in app: XCUIApplication, _ word: String) {
        let title = app.placeTitle("yardmaster")
        let field = app.descendants(matching: .any)["conversation-field"]
        XCTAssertTrue(
            app.eventually { letter.isHittable && letter.frame.minY >= title.frame.maxY && letter.frame.maxY < field.frame.minY },
            "\(word): the letter sent is on the screen"
        )
        // Past the scroll that waits.
        Thread.sleep(forTimeInterval: 1)
        let at = letter.frame.minY
        XCTAssertFalse(app.eventually(timeout: 2) { abs(letter.frame.minY - at) > 1 }, "\(word): and stays there")
    }

    private var shots: Set<String> = []

    /// Picks `Allow once` on the question under the live letter, once it has
    /// stood still long enough to take a tap.
    @MainActor
    private func allow(in app: XCUIApplication) {
        let button = app.buttons["live-answer-1"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "the question")
        Thread.sleep(forTimeInterval: 1)
        shoot(app, "live-question")
        button.tap()
        XCTAssertTrue(app.eventually { !button.exists }, "the question goes once it is answered")
    }

    @MainActor
    private func enterTheDemo(textSize: String? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        if let textSize { app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize] }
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
