import XCTest

// Run by hand, outside .yardr/test, like every FootplateUITests suite.
// Uses the built-in Demo yard (no paired yard or stand-in edge needed), whose
// Chat opens on the yardmaster's conversation. The demo's own ask, `ask 3` on
// yd-4k2m, is named by no letter: it stands between the letters by itself,
// is picked there, and Decide shows it answered. With DEMO_ASKS=1 the demo also
// holds a run, a weighty question, a secret, a sign-in code, an identity and a
// mapping ask: the first two are answered in the conversation once their
// confirm passes and not before, and the next four keep Open card. In
// `DEMO_ASKS=many`, ask 104 is answered in words on its card. The confirm
// is the system's own prompt where the simulator offers it (it takes any
// passcode), and the ask's number typed back where it does not; the demo
// refuses an approval or a weighty pick sent without it.
final class InlineAskScreenTests: XCTestCase {
    @MainActor
    private func demoChat(asks: Bool = false, manyAsks: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.terminate()
        if asks { app.launchEnvironment["DEMO_ASKS"] = "1" }
        if manyAsks { app.launchEnvironment["DEMO_ASKS"] = "many" }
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

    /// Presses `button` on the card `key` (`bead-ask`), sees that nothing is
    /// answered before the confirm, passes it, and waits for the answer.
    @MainActor
    private func confirm(_ button: XCUIElement, card key: String, number: String, in app: XCUIApplication) {
        let done = app.staticTexts["inline-ask-done-\(key)"]
        let back = app.descendants(matching: .any)["inline-ask-typeback-\(key)"]
        let typesBack = back.exists
        bring(button, in: app)
        button.tap()
        if typesBack {
            XCTAssertTrue(app.staticTexts["inline-ask-error-\(key)"].waitForExistence(timeout: 5))
            XCTAssertTrue(button.exists, "held: nothing was sent")
            XCTAssertFalse(done.exists)
            keep("held-\(key)")
            bring(back, in: app)
            back.tap()
            back.typeText(number)
            bring(button, in: app)
            button.tap()
        } else {
            let prompt = XCUIApplication(bundleIdentifier: "com.apple.springboard").secureTextFields.firstMatch
            XCTAssertTrue(prompt.waitForExistence(timeout: 10), "the system's prompt")
            XCTAssertTrue(button.exists, "held: nothing was sent")
            XCTAssertFalse(button.isEnabled, "one unlock at a time")
            XCTAssertFalse(done.exists)
            keep("held-\(key)")
            prompt.typeText("1\n")
        }
        XCTAssertTrue(done.waitForExistence(timeout: 10), "answered once the confirm passed")
        XCTAssertFalse(button.exists)
    }

    @MainActor
    func testAnsweringACardNoLetterNamesInConversationUpdatesDecideToo() {
        let app = demoChat()
        // Nobody wrote `ask 3`: the card is put at its time, once.
        let pickButton = app.buttons["inline-ask-pick-yd-4k2m-3"]
        bring(pickButton, in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "inline-ask-pick-yd-4k2m-3").count, 1)
        XCTAssertFalse(pickButton.isEnabled, "Pick stays disabled until an option is chosen")
        keep("put-card")

        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Land it today'")).firstMatch
        bring(option, in: app)
        option.tap()
        bring(pickButton, in: app)
        XCTAssertTrue(pickButton.isEnabled)
        pickButton.tap()

        // Once answered, the inline card shows its answered state and takes no pick.
        let doneLabel = app.staticTexts["inline-ask-done-yd-4k2m-3"]
        XCTAssertTrue(doneLabel.waitForExistence(timeout: 10), "inline card should show answered state")
        XCTAssertEqual(doneLabel.label, "answered: Land it today")
        XCTAssertFalse(pickButton.exists)

        // Navigating to Decide shows the same ask answered and no longer waiting.
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(app.staticTexts["answered: Land it today"].waitForExistence(timeout: 10))
        let waitingCard = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Land the departures cache'")).firstMatch
        XCTAssertFalse(waitingCard.exists)
    }

    /// A card with no options is answered in words: its button waits for
    /// them, and what is typed on the card is what the yard gets.
    @MainActor
    func testACardAnsweredInWordsSendsWhatWasTypedOnIt() {
        let app = demoChat(manyAsks: true)
        let words = app.descendants(matching: .any)["inline-ask-words-yd-n3-104"]
        let answer = app.buttons["inline-ask-pick-yd-n3-104"]
        bring(words, in: app)
        XCTAssertFalse(answer.isEnabled, "nothing to send yet")
        words.tap()
        words.typeText("Harbour road")
        bring(answer, in: app)
        XCTAssertTrue(answer.isEnabled)
        keep("words-card")
        answer.tap()
        let done = app.staticTexts["inline-ask-done-yd-n3-104"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertEqual(done.label, "answered: Harbour road")
    }

    @MainActor
    func testARunCardIsApprovedInConversationAfterItsConfirm() {
        let app = demoChat(asks: true)
        let approve = app.buttons["inline-ask-approve-yd-run1-11"]
        bring(approve, in: app)
        keep("run-card")

        // Its file opens whole over the conversation.
        let file = app.buttons["inline-yd-run1-11-text/0"]
        bring(file, in: app)
        file.tap()
        XCTAssertTrue(app.buttons["text-done"].waitForExistence(timeout: 5))
        app.buttons["text-done"].tap()

        confirm(approve, card: "yd-run1-11", number: "11", in: app)
        bring(app.staticTexts["inline-ask-done-yd-run1-11"], in: app)
        keep("run-card-approved")
    }

    @MainActor
    func testAWeightyCardIsHeldUntilItsGatePasses() {
        let app = demoChat(asks: true)
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read only'")).firstMatch
        bring(option, in: app)
        option.tap()
        let pick = app.buttons["inline-ask-pick-yd-wgt1-12"]
        bring(pick, in: app)
        keep("weighty-card")
        confirm(pick, card: "yd-wgt1-12", number: "12", in: app)
        XCTAssertEqual(app.staticTexts["inline-ask-done-yd-wgt1-12"].label, "answered: Read only")
    }

    @MainActor
    func testTheFourKindsAnsweredInDecideKeepOpenCard() {
        let app = demoChat(asks: true)
        for (bead, ask) in [("yd-sec1", 13), ("yd-code1", 14), ("yd-who1", 15), ("yd-map1", 16)] {
            XCTAssertTrue(app.buttons["open-card-\(bead)-\(ask)"].waitForExistence(timeout: 10), bead)
            XCTAssertFalse(app.buttons["inline-ask-pick-\(bead)-\(ask)"].exists, bead)
            XCTAssertFalse(app.descendants(matching: .any)["inline-ask-words-\(bead)-\(ask)"].exists, bead)
        }
        let secret = app.buttons["open-card-yd-sec1-13"]
        bring(secret, in: app)
        keep("previews")
        secret.tap()
        XCTAssertTrue(app.staticTexts["What is the callback token?"].waitForExistence(timeout: 10), "Decide has the card")
    }
}
