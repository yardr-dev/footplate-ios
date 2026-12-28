import XCTest

// Run by hand, outside .yardr/test, like every FootplateUITests suite.
// Uses the built-in Demo yard (no paired yard or stand-in edge needed), whose
// Chat opens on the yardmaster's conversation. The demo's own ask, `ask 3` on
// yd-4k2m, is named by no letter: its row stands between the letters by itself,
// a tap on it opens its card in Decide, and once picked there the row says how
// it was answered. The row last opened is selected while its ask is open.
// With DEMO_ASKS=1 the demo also holds a run, a weighty question, a secret, a
// sign-in code, an identity and a mapping ask: each is a row, and the
// conversation answers none of them.
final class InlineAskScreenTests: XCTestCase {
    @MainActor
    private func demoChat(asks: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.terminate()
        if asks { app.launchEnvironment["DEMO_ASKS"] = "1" }
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()
        app.openConversation("yardmaster")
        XCTAssertTrue(app.descendants(matching: .any)["conversation-field"].waitForExistence(timeout: 10))
        return app
    }

    /// Brings `element` clear of the header, the composer and the keyboard.
    @MainActor
    private func bring(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element)", file: file, line: line)
        let window = app.windows.firstMatch.frame
        for _ in 0..<20 {
            // The thread ends where the composer starts, wherever a keyboard
            // has put it.
            let foot = app.descendants(matching: .any)["conversation-field"].frame.minY - 40
            let top = window.minY + 200
            let y = element.frame.midY
            if y > window.minY + 160, y < foot { return }
            // Half of what is left of the thread at a time, held at the end,
            // so that no fling carries the element past: with a keyboard up
            // there is little.
            let up = y >= foot
            // Stay inside the scroll view: a drag at the screen edge can be
            // claimed by the system without moving the thread.
            let from = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: window.width * 0.5, dy: up ? foot : top))
            let to = from.withOffset(CGVector(dx: 0, dy: (up ? top - foot : foot - top) / 2))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.2)
        }
        XCTFail("\(element) never came into view", file: file, line: line)
    }

    /// Keeps what the screen shows with the run's result.
    @MainActor
    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The line of the pick `Land it today` on the Decide list.
    @MainActor
    private func decidedLine(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'answered: Land it today'")).firstMatch
    }

    /// The card a row opened: Decide's, pushed over its list, for that ask.
    @MainActor
    private func opensTheCard(_ app: XCUIApplication, _ ask: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.navigationBars["Decision"].waitForExistence(timeout: 10), "Decide's card", file: file, line: line)
        let which = app.staticTexts["decision-ask-line"]
        XCTAssertTrue(which.waitForExistence(timeout: 10), file: file, line: line)
        XCTAssertTrue(which.label.contains(ask), which.label, file: file, line: line)
    }

    @MainActor
    func testARowOpensItsCardInDecideAndThenSaysHowItWasAnswered() {
        let app = demoChat()
        // Nobody wrote `ask 3`: the row is put at its time, once.
        let row = app.buttons["ask-row-yd-4k2m-3"]
        bring(row, in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "ask-row-yd-4k2m-3").count, 1)
        XCTAssertTrue(row.label.contains("Waiting on you"), row.label)
        XCTAssertFalse(app.buttons["Pick"].exists, "nothing is answered in the conversation")
        keep("waiting-row")

        row.tap()
        opensTheCard(app, "ask 3")
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Land it today'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        option.tap()
        let pick = app.buttons["Pick"]
        for _ in 0..<5 where !pick.isHittable { app.swipeUp() }
        XCTAssertTrue(pick.isEnabled)
        pick.tap()
        // An answered card goes back to the Decide list, which has the tabs,
        // and the pick's line there is a button.
        XCTAssertTrue(decidedLine(app).waitForExistence(timeout: 10))

        app.tabBars.buttons["Chat"].tap()
        let answered = app.buttons.matching(identifier: "ask-row-yd-4k2m-3").firstMatch
        bring(answered, in: app)
        let says = NSPredicate(format: "label CONTAINS 'answered: Land it today'")
        expectation(for: says, evaluatedWith: answered)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(answered.label.contains("Waiting on you"), answered.label)
        XCTAssertFalse(answered.isSelected, "a decided card is never selected, though it was the last one opened")
        keep("answered-row")

        // A decided row opens its card as an open one does.
        answered.tap()
        opensTheCard(app, "ask 3")
        XCTAssertTrue(app.staticTexts["answered: Land it today"].waitForExistence(timeout: 10))
    }

    /// A card opened from Chat in place of one left pushed on Decide takes its
    /// pick and leaves for the list, which only a live card does: Ask about
    /// this moves the person to Chat with the first card still on the path,
    /// and the next ask's row replaces it while Decide is hidden, where
    /// SwiftUI may run the first screen's appearing and disappearing after the
    /// second's.
    @MainActor
    func testACardOpenedInPlaceOfAnotherTakesItsPick() {
        let app = demoChat(asks: true)
        let secret = app.buttons["ask-row-yd-sec1-13"]
        bring(secret, in: app)
        secret.tap()
        opensTheCard(app, "ask 13")
        let about = app.buttons["decision-ask"]
        XCTAssertTrue(about.waitForExistence(timeout: 10))
        for _ in 0..<5 where !about.isHittable { app.swipeUp() }
        about.tap()

        // Back on Chat with the ask still open, its card is the one selected.
        XCTAssertTrue(app.eventually(timeout: 10) { secret.isSelected }, "the card just opened")
        let other = app.buttons["ask-row-yd-4k2m-3"]
        XCTAssertFalse(other.isSelected)
        bring(secret, in: app)
        keep("selected-card")
        bring(other, in: app)
        other.tap()
        opensTheCard(app, "ask 3")
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Land it today'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        option.tap()
        let pick = app.buttons["Pick"]
        for _ in 0..<5 where !pick.isHittable { app.swipeUp() }
        XCTAssertTrue(pick.isEnabled)
        pick.tap()
        XCTAssertTrue(decidedLine(app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.eventually(timeout: 10) { !app.navigationBars["Decision"].exists }, "the answered card leaves for the list")
    }

    /// A code card shows its value with Copy and Share. Share opens the
    /// system's sheet, and closing it leaves the value on the card, which is
    /// not answered by it.
    @MainActor
    func testACodeCardsShareOpensTheSystemsSheetAndKeepsTheValue() {
        let app = demoChat(asks: true)
        let row = app.buttons["ask-row-yd-code1-14"]
        bring(row, in: app)
        row.tap()
        opensTheCard(app, "ask 14")
        let value = app.staticTexts["code-value"]
        XCTAssertTrue(value.waitForExistence(timeout: 10))
        XCTAssertEqual(value.label, "DEMO-K7QM")
        keep("code-card")

        app.buttons["code-share"].tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "the system's share sheet")
        keep("share-sheet")
        // At this size the sheet is a popover with no button to close it: a
        // tap outside it does.
        app.otherElements["PopoverDismissRegion"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        XCTAssertTrue(app.eventually(timeout: 10) { !sheet.exists }, "the sheet closed")
        XCTAssertTrue(value.waitForExistence(timeout: 10))
        XCTAssertEqual(value.label, "DEMO-K7QM", "closing the sheet leaves the value")
        XCTAssertTrue(app.buttons["Pick"].exists, "sharing answered nothing")
        keep("code-card-after-share")
        app.buttons["code-copy"].tap()
    }

    @MainActor
    func testEveryKindStandsAsARowWithNothingToAnswerInTheConversation() {
        let app = demoChat(asks: true)
        let kinds = [("yd-run1", 11), ("yd-wgt1", 12), ("yd-sec1", 13), ("yd-code1", 14), ("yd-who1", 15), ("yd-map1", 16)]
        for (bead, ask) in kinds {
            XCTAssertTrue(app.buttons["ask-row-\(bead)-\(ask)"].waitForExistence(timeout: 10), bead)
        }
        for button in ["Pick", "Answer", "Approve", "Give"] {
            XCTAssertFalse(app.buttons[button].exists, button)
        }
        let fields = app.textFields.count + app.textViews.count + app.secureTextFields.count
        XCTAssertEqual(fields, 1, "the composer's field alone")

        let secret = app.buttons["ask-row-yd-sec1-13"]
        bring(secret, in: app)
        keep("rows")
        secret.tap()
        XCTAssertTrue(app.staticTexts["What is the callback token?"].waitForExistence(timeout: 10), "Decide has the card")
    }
}
