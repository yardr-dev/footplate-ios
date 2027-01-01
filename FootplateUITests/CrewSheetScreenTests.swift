import XCTest

// Run by hand, outside .yardr/test, after AAPairForHand against
// scripts/fake-edge, whose inbox holds a letter from a party of a linked yard
// (josephine@north), which the demo has none of:
//   EDGE_URL="$(cat "$edge_dir/url")" .yardr/ui-test AAPairForHand CrewSheetScreenTests
// The linked yards stand behind one row in the crew sheet (footplate-ios-afn1):
// it says which it is and opens and shuts, each opening of the sheet finds it
// shut, and a swipe that begins on it shuts the sheet.
final class CrewSheetScreenTests: XCTestCase {
    @MainActor
    func testTheLinkedYardsStandBehindARowThatOpensAndShuts() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Chat"].waitForExistence(timeout: 10), "pair the simulator with the stand-in first")
        app.tabBars.buttons["Chat"].tap()

        app.openCrewSheet()
        let linked = app.buttons["crew-linked"]
        XCTAssertTrue(linked.waitForExistence(timeout: 10))
        XCTAssertEqual(linked.value as? String, "collapsed")
        let party = app.crewRow("josephine@north")
        XCTAssertFalse(party.exists, "the linked yards stand shut")
        attach(app, "Linked yards shut")
        linked.tap()
        XCTAssertTrue(party.waitForExistence(timeout: 5))
        XCTAssertEqual(linked.value as? String, "expanded")
        attach(app, "Linked yards open")
        linked.tap()
        XCTAssertTrue(app.eventually { !party.exists })
        XCTAssertEqual(linked.value as? String, "collapsed")

        // Left open, it is shut when the sheet opens anew.
        linked.tap()
        XCTAssertTrue(party.waitForExistence(timeout: 5))
        app.closeCrewSheetByScrim()
        XCTAssertTrue(app.eventually { !app.crewSheet.exists })
        app.openCrewSheet()
        XCTAssertEqual(linked.value as? String, "collapsed")
        XCTAssertFalse(party.exists)

        // A swipe that begins on the row shuts the sheet; the row's own press
        // would be of no account, since the sheet drops what it holds.
        let row = linked.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
        row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: 220, dy: 0)))
        XCTAssertTrue(app.eventually { !app.crewSheet.exists }, "a swipe toward the edge shuts the sheet")
        app.openCrewSheet()
        XCTAssertFalse(party.exists)
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
