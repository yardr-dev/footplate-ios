import XCTest

// Run by hand, outside .yardr/test, like every FootplateUITests suite.
// Uses the built-in Demo yard (no paired yard or stand-in edge needed):
// opens the yardmaster conversation, sends a letter naming the demo's open
// ask (`ask 3 on yd-4k2m`), verifies Decide's options draw inline under the
// letter, picks an option there, verifies the inline card switches to
// `answered: Land it today` with no Pick button, and checks that Decide shows
// the same ask answered and no longer waiting.
final class InlineAskScreenTests: XCTestCase {
    @MainActor
    func testAnsweringAnOpenAskInlineInConversationUpdatesDecideToo() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.terminate()
        app.launch()

        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()

        let yardmaster = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'yardmaster'")).firstMatch
        XCTAssertTrue(yardmaster.waitForExistence(timeout: 10))
        yardmaster.tap()

        let field = app.descendants(matching: .any)["conversation-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Weighing in on ask 3 on yd-4k2m")
        app.buttons["Send"].tap()

        // The inline card for ask 3 on yd-4k2m draws its options under the letter.
        let pickButton = app.buttons["inline-ask-pick-yd-4k2m-3"]
        XCTAssertTrue(pickButton.waitForExistence(timeout: 10), "inline card Pick button should appear")
        XCTAssertFalse(pickButton.isEnabled, "Pick stays disabled until an option is chosen")

        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Land it today'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        option.tap()
        XCTAssertTrue(pickButton.isEnabled)
        pickButton.tap()

        // Once answered, the inline card shows its answered state and takes no pick.
        let doneLabel = app.staticTexts["inline-ask-done-yd-4k2m-3"]
        XCTAssertTrue(doneLabel.waitForExistence(timeout: 10), "inline card should show answered state")
        XCTAssertEqual(doneLabel.label, "answered: Land it today")
        XCTAssertFalse(pickButton.exists)

        // Navigating to Decide shows the same ask answered and no longer waiting.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(app.staticTexts["answered: Land it today"].waitForExistence(timeout: 10))
        let waitingCard = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Land the departures cache'")).firstMatch
        XCTAssertFalse(waitingCard.exists)
    }
}
