import XCTest

// Run by hand, outside .yardr/test: `.yardr/ui-test ComposerScreenTests`. In
// the demo, on an app with no yard paired and a simulator with no hardware
// keyboard connected, whose software keyboard's keys are tapped one by one:
// `typeText` goes round the keyboard's own work, and the keyboard's work is
// what is tried here (footplate-ios-v23h). The demo holds the letter's
// answer, so that the comma lands before it.
final class ComposerScreenTests: XCTestCase {

    /// A word taken from the suggestion bar comes with a space behind it, which
    /// the keyboard takes away where a comma follows: the letter that went and
    /// the field then differ at that space, and nothing of the letter may stay.
    @MainActor
    func testASuggestedWordAndACommaWhileTheLetterGoesLeaveTheCommaAlone() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["DEMO_MAIL_HELD"] = "8000"
        // A simulator that has seen a hardware keyboard, as the gate's has,
        // keeps the software one off the screen. These say it has not, to the
        // app alone.
        app.launchArguments += ["-AutomaticMinimizationEnabled", "NO", "-HardwareKeyboardLastSeen", "NO"]
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()
        // Nobody answers the signalman, so nothing else moves the screen.
        app.openCrewSheet()
        app.crewRow("signalman").tap()
        XCTAssertTrue(app.placeTitle("signalman").waitForExistence(timeout: 10))
        let field = app.descendants(matching: .any)["conversation-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        // It slides up from under the screen: no key takes a tap until it has.
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(
            keyboard.waitForExistence(timeout: 10) && app.eventually { keyboard.frame.maxY <= app.frame.maxY },
            "the software keyboard did not come up"
        )
        // The tip a new keyboard draws over itself.
        if app.buttons["Continue"].exists { app.buttons["Continue"].tap() }

        type("The shed is pai", app)
        let offered = app.otherElements["Typing Predictions"].otherElements
            .matching(NSPredicate(format: "label != '' AND NOT (label BEGINSWITH %@)", "\u{201C}")).firstMatch
        XCTAssertTrue(offered.waitForExistence(timeout: 5), "a word to take")
        offered.tap()
        XCTAssertTrue(app.eventually { (field.value as? String)?.hasSuffix(" ") == true }, "the word came with its space")

        app.buttons["Send"].tap()
        app.keys["more"].tap()
        app.keys[","].tap()
        let held = field.value as? String ?? ""
        XCTAssertTrue(held.lowercased().hasPrefix("the shed is") && held.hasSuffix(",") && !held.hasSuffix(" ,"), "the keyboard took the space: \(held)")

        XCTAssertTrue(app.eventually(timeout: 20) { field.value as? String == "," }, "nothing of the letter stays: \(field.value ?? "")")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "composer-comma-alone"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Taps `text` on the keyboard, one key after another.
    @MainActor
    private func type(_ text: String, _ app: XCUIApplication) {
        for character in text {
            let key = app.keys[character == " " ? "space" : String(character)]
            XCTAssertTrue(key.waitForExistence(timeout: 5), "the key \(character)")
            key.tap()
        }
    }
}
