import XCTest

// Run by hand, outside .yardr/test, on a fresh install with no yard paired; no
// stand-in edge, since the demo answers in the app. A session's Screen in the
// demo, whose device is its operator's: from Watch screen in the crew sheet of a
// crew member's conversation, upright and turned, scrolled, left for the home
// screen and back, with the draft as it was and the sheet shut once the Screen
// is; then from the bead sheet over that conversation and from the bead's card
// in Lines, each of which stands again once the Screen is shut.
final class SessionScreenTests: XCTestCase {
    @MainActor
    func testASessionsScreenFromEachOfItsEntries() {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        // Not a defer, which a failing test never runs: the next test would start sideways.
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        device.orientation = .portrait
        let app = XCUIApplication()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Try a demo"].waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        app.buttons["Try a demo"].tap()

        // Half a thought in the field, its keyboard shut by a drag down from
        // the thread.
        let field = app.descendants(matching: .any)["conversation-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Half a thought")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(app.eventually { !app.keyboards.firstMatch.exists })

        XCTAssertFalse(app.buttons["screen-button"].exists, "the header has the crew button alone")
        app.openCrewSheet()
        let entry = app.buttons["watch-screen"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        attach(app, "The crew sheet with Watch screen")
        entry.tap()
        let pane = app.descendants(matching: .any)["pane"]
        let standing = app.staticTexts["screen-standing"]
        XCTAssertTrue(pane.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["screen-session"].label, "yardmaster")
        XCTAssertEqual(standing.label, "Watching live. Keys go nowhere")
        XCTAssertTrue(pane.label.contains("Signals at the east junction"))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        attach(app, "Screen upright")
        pane.swipeLeft()
        attach(app, "Screen scrolled to the right")
        pane.swipeRight()
        device.orientation = .landscapeLeft
        let turned = XCTNSPredicateExpectation(
            predicate: NSPredicate { element, _ in
                guard let pane = element as? XCUIElement else { return false }
                return pane.frame.width > pane.frame.height
            },
            object: pane
        )
        XCTAssertEqual(XCTWaiter.wait(for: [turned], timeout: 5), .completed, "the pane should lay out in landscape")
        XCTAssertGreaterThan(pane.frame.width, app.frame.width * 0.75, "the pane should use the landscape width")
        attach(app, "Screen turned")
        device.orientation = .portrait

        // The stream shuts with the app and opens again at its return.
        device.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.activate()
        XCTAssertTrue(standing.waitForExistence(timeout: 10))
        let live = expectation(for: NSPredicate(format: "label BEGINSWITH 'Watching live'"), evaluatedWith: standing)
        wait(for: [live], timeout: 10)
        app.buttons["screen-close"].tap()
        XCTAssertTrue(app.crewButton.waitForExistence(timeout: 5))
        XCTAssertTrue(app.placeTitle("yardmaster").exists)
        XCTAssertTrue(app.eventually { !app.crewSheet.exists }, "the sheet is shut once the Screen is")
        XCTAssertEqual(field.value as? String, "Half a thought", "the draft stands as it was")

        // From the bead sheet over the conversation, which stands after it.
        let link = app.links["yd-7h9q"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let bead = app.buttons["bead-screen"]
        XCTAssertTrue(bead.waitForExistence(timeout: 10))
        attach(app, "Bead sheet with the Screen button")
        bead.tap()
        XCTAssertTrue(pane.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["screen-session"].label, "builder-1")
        app.buttons["screen-close"].tap()
        XCTAssertTrue(bead.waitForExistence(timeout: 5), "the bead sheet stands")
        XCTAssertTrue(bead.isHittable)
        app.swipeDown(velocity: .fast)

        // From the bead's card in Lines.
        app.tabBars.buttons["Lines"].tap()
        let row = app.buttons["bead-id/yd-7h9q"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(bead.waitForExistence(timeout: 10))
        bead.tap()
        XCTAssertTrue(pane.waitForExistence(timeout: 10))
        app.buttons["screen-close"].tap()
        XCTAssertTrue(bead.waitForExistence(timeout: 5))
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
