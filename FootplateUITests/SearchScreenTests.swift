import XCTest

// Run by hand, outside .yardr/test, like every FootplateUITests suite; the
// attachments record the simulator's appearance:
//   .yardr/ui-test SearchScreenTests
// On a simulator with no yard paired, in the demo, which needs no stand-in.
//
// The yard's search (footplate-ios-rjx0): the magnifier in the header of
// Decide, Lines and Pages opens it, and Chat's header has none. These are the
// things the models' tests cannot say of the real sheet: that the field has the
// keyboard as it opens, that a found bead's sheet stands over the results and
// leaves them when it shuts, and that a found line and crew member shut the
// search and stand on their places.
final class SearchScreenTests: XCTestCase {

    @MainActor
    func testTheMagnifierSearchesTheYardAndOpensWhatIsFound() {
        let app = demo()
        let magnifier = app.buttons["search-button"]
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))
        XCTAssertFalse(magnifier.exists, "Chat's header has no magnifier")
        for place in ["Lines", "Pages", "Decide"] {
            app.tabBars.buttons[place].tap()
            XCTAssertTrue(app.placeTitle(place).waitForExistence(timeout: 10))
            XCTAssertTrue(magnifier.waitForExistence(timeout: 5), "\(place) has the magnifier")
        }
        attach(app, "Decide with its magnifier")

        // One Cancel, the field's own, and it shuts the sheet.
        magnifier.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let cancel = app.buttons.matching(NSPredicate(format: "label ==[c] 'Cancel' OR label ==[c] 'Close'"))
        XCTAssertTrue(cancel.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(cancel.count, 1)
        attach(app, "The search as it opens")
        cancel.firstMatch.tap()
        XCTAssertTrue(waitFor { !field.exists }, "Cancel shuts the search")
        XCTAssertTrue(app.placeTitle("Decide").exists)

        // The field has the keyboard as the search opens: a typing into one
        // without it fails.
        magnifier.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // Return shuts the keyboard, so that no row stands behind it.
        field.typeText("departures\n")
        let results = app.scrollViews["search-results"]
        let bead = results.buttons.matching(NSPredicate(format: "label CONTAINS %@", "yd-4k2m")).firstMatch
        XCTAssertTrue(bead.waitForExistence(timeout: 10))
        attach(app, "Search results for departures")

        // A bead opens in the chip's sheet over the results, which stand as
        // they were when it shuts.
        bead.tap()
        XCTAssertTrue(app.buttons["bead-open-on-line"].waitForExistence(timeout: 10), "the bead's sheet")
        attach(app, "A found bead's sheet")
        shutSheet(of: "yd-4k2m", in: app)
        XCTAssertTrue(waitFor { !app.buttons["bead-open-on-line"].exists }, "the sheet shuts")
        XCTAssertTrue(bead.exists, "the results stand")

        // The card of a bead a session works opens that session's Screen over
        // the sheet, which stands again when it shuts.
        clear(field)
        field.typeText("timetable\n")
        let worked = results.buttons.matching(NSPredicate(format: "label CONTAINS %@", "yd-7h9q")).firstMatch
        XCTAssertTrue(worked.waitForExistence(timeout: 10))
        worked.tap()
        let screen = app.buttons["bead-screen"]
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "the card's Screen button")
        screen.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pane"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["screen-session"].label, "builder-1")
        app.buttons["screen-close"].tap()
        XCTAssertTrue(screen.waitForExistence(timeout: 5), "the bead sheet stands")
        shutSheet(of: "yd-7h9q", in: app)
        XCTAssertTrue(waitFor { !app.buttons["bead-open-on-line"].exists }, "the sheet shuts")

        // A line found shuts the search and opens on the Lines place.
        let line = results.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "default")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        attach(app, "Search results for timetable")
        line.tap()
        XCTAssertTrue(app.navigationBars["timetable · default"].waitForExistence(timeout: 10), "the line's route map")
        XCTAssertFalse(field.exists, "the search is shut")

        // The route map hides the tab bar: what is under it is the Lines tab.
        app.navigationBars["timetable · default"].buttons.firstMatch.tap()
        XCTAssertTrue(magnifier.waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Lines"].isSelected)

        // A crew member found opens Chat.
        magnifier.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("signalman\n")
        let member = results.buttons["signalman"]
        XCTAssertTrue(member.waitForExistence(timeout: 10))
        member.tap()
        XCTAssertTrue(app.placeTitle("signalman").waitForExistence(timeout: 10), "Chat on the signalman")
        XCTAssertTrue(app.tabBars.buttons["Chat"].isSelected)
        XCTAssertFalse(field.exists)

        // The sheet's Open on the line shuts the search with it, and the card
        // stands on the Lines place.
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(magnifier.waitForExistence(timeout: 10))
        magnifier.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("departures\n")
        XCTAssertTrue(bead.waitForExistence(timeout: 10))
        bead.tap()
        let onLine = app.buttons["bead-open-on-line"]
        XCTAssertTrue(onLine.waitForExistence(timeout: 10))
        onLine.tap()
        XCTAssertTrue(app.navigationBars["yd-4k2m"].waitForExistence(timeout: 10), "the card on Lines")
        XCTAssertTrue(waitFor { !field.exists && !onLine.exists }, "both sheets shut")
        app.navigationBars["yd-4k2m"].buttons.firstMatch.tap()
        XCTAssertTrue(magnifier.waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Lines"].isSelected)
    }

    /// Shuts a bead's sheet by a drag from its bar to the foot of the screen: a
    /// swipe on the bar alone is too short to shut it.
    @MainActor
    private func shutSheet(of bead: String, in app: XCUIApplication) {
        let bar = app.navigationBars[bead].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        bar.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
    }

    /// Empties the search field with its own clear button.
    @MainActor
    private func clear(_ field: XCUIElement) {
        field.buttons["Clear text"].tap()
    }

    /// The demo yard, from a fresh launch.
    @MainActor
    private func demo() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A launch that finds the last test's demo still open in the app's
        // memory starts there, not at the first screen.
        app.terminate()
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()
        XCTAssertTrue(app.tabBars.buttons["Chat"].waitForExistence(timeout: 10))
        return app
    }

    /// Whether `condition` holds within a few seconds.
    @MainActor
    private func waitFor(_ condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
