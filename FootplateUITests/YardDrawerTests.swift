import XCTest

// Run by hand, outside .yardr/test; attachments record the simulator's appearance.
// After AAPairForHand against scripts/fake-edge (or a real yard paired): the
// one header's burger opens the yard drawer on the first tap in a place
// visited for the first time, tapped straight after the tab change, in each of
// the four places (the sheet it replaced did not, footplate-ios-k22y), and a
// tap on the scrim or a swipe on the panel toward its edge shuts it, where
// nothing opens it from the screen's edge. Escape, and the accessibility
// escape, are not driven here: XCUITest's typeKey does not reach the scrim's
// keyboard shortcut on the simulator (tried, and the drawer stayed), and it
// cannot perform an accessibility action. The current yard's row is a
// menu: Rename this yard asks for a name after the drawer shuts, and the name
// stands in the header and the row until an empty one clears it; and Forget
// this yard still asks its confirmation after the drawer shuts, kept here so
// the pairing stands for what runs next. Pair another yard opens the Pair
// cover; a yard of another account's, paired through it, is the member's:
// choosing a yard selects it, shuts the drawer and keeps the place, and the
// member's foot has the one line in place of Providers and the yard's
// switches. The gate never runs them.
final class YardDrawerTests: XCTestCase {
    private let memberLine = "Providers and Shell cards are the operator's"

    @MainActor
    func testTheBurgerOpensTheDrawerInEachPlaceAndScrimAndSwipeShutIt() {
        let app = launched()
        // Each place reads its own name beside the burger, with the yard line
        // under it, and shuts the drawer another way. The first visit of each
        // taps the burger straight after the tab change.
        // Chat's name is the crew member it stands on, so it is read as any.
        let ways: [(place: String, title: String?, close: @MainActor (XCUIApplication) -> Void, said: String)] = [
            ("Chat", nil, { $0.closeDrawerByScrim() }, "a tap on the scrim"),
            ("Decide", "Decide", { $0.closeDrawerBySwipe() }, "a swipe toward the edge"),
            ("Lines", "Lines", { $0.closeDrawerBySwipe() }, "a swipe toward the edge"),
            ("Pages", "Pages", { $0.closeDrawerByScrim() }, "a tap on the scrim"),
        ]
        for way in ways {
            app.tabBars.buttons[way.place].tap()
            let title = way.title.map { app.placeTitle($0) } ?? app.anyPlaceTitle
            XCTAssertTrue(title.waitForExistence(timeout: 10), "\(way.place) reads its name in the header")
            XCTAssertTrue(app.yardLine.waitForExistence(timeout: 10), "the yard line stands under the name")
            XCTAssertTrue(app.yardLine.label.hasPrefix("south"), "the line names the yard: \(app.yardLine.label)")
            app.openDrawer()
            attach(app, "Drawer open in first-visited \(way.place)")
            XCTAssertTrue(app.staticTexts["Yards"].exists)
            XCTAssertTrue(app.buttons["Pair another yard"].exists)
            way.close(app)
            XCTAssertTrue(app.eventually { !app.drawer.exists }, "\(way.said) shuts the drawer in \(way.place)")
            XCTAssertTrue(title.exists, "the place stands where it was")
        }

        // Nothing opens it from the screen's edge. Use Pages because a drag
        // across Chat can begin and end on one of its full-width crew rows.
        app.tabBars.buttons["Pages"].tap()
        let pagesTitle = app.placeTitle("Pages")
        XCTAssertTrue(pagesTitle.waitForExistence(timeout: 10))
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: middle)
        XCTAssertFalse(app.eventually { app.drawer.exists }, "an edge swipe does not open the drawer")
        XCTAssertTrue(pagesTitle.exists)
    }

    @MainActor
    func testRenameAndForgetAreTheCurrentRowsMenuAndAskAfterTheDrawerShuts() {
        let app = launched()
        // Rename asks for a name after the drawer shuts, as Forget does; the
        // name it takes stands in the header and in the row, and an empty one
        // brings the old name back.
        let rename = app.alerts["Rename this yard"]
        app.openDrawer()
        let current = yardRow(app, "south")
        XCTAssertTrue(current.waitForExistence(timeout: 5), "the current yard's row")
        // It is a menu: a tap shows the two.
        current.tap()
        XCTAssertTrue(app.buttons["Rename this yard"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Forget this yard"].exists)
        attach(app, "The current yard's menu")
        app.buttons["Rename this yard"].tap()
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        XCTAssertTrue(app.eventually { !app.drawer.exists }, "the drawer shuts before the name is asked")
        rename.textFields.firstMatch.typeText("Back shed")
        attach(app, "Rename asks")
        rename.buttons["Rename"].tap()
        XCTAssertTrue(app.eventually { !rename.exists })
        XCTAssertTrue(
            app.eventually { app.yardLine.label.hasPrefix("Back shed") },
            "the header calls the yard by the name given: \(app.yardLine.label)"
        )
        app.openDrawer()
        XCTAssertTrue(yardRow(app, "Back shed").waitForExistence(timeout: 5))
        XCTAssertFalse(yardRow(app, "south").exists)
        attach(app, "Drawer with a renamed yard")
        yardRow(app, "Back shed").tap()
        app.buttons["Rename this yard"].tap()
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        rename.textFields.firstMatch.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Back shed".count))
        rename.buttons["Rename"].tap()
        XCTAssertTrue(app.eventually { !rename.exists })
        XCTAssertTrue(app.eventually { app.yardLine.label.hasPrefix("south") }, "an empty name brings the old one back")

        // Forget still asks after the drawer shuts.
        app.openDrawer()
        yardRow(app, "south").tap()
        app.buttons["Forget this yard"].tap()
        let alert = app.alerts["Forget this yard"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(app.eventually { !app.drawer.exists }, "the drawer shuts before Forget asks")
        XCTAssertTrue(alert.buttons["Keep"].exists)
        XCTAssertTrue(alert.buttons["Forget"].exists)
        attach(app, "Forget asks")
        alert.buttons["Keep"].tap()
        XCTAssertTrue(app.eventually { !alert.exists })
        XCTAssertTrue(app.tabBars.buttons["Chat"].exists)
    }

    @MainActor
    func testPairAnotherYardPairsAMembersYardAndItsFootHasTheOperatorsLineAlone() {
        let app = launched()
        forgetTheMembersYard(app)

        // The operator's foot: the Providers entry and the yard's switches,
        // under the one yard's row, with the count in the head.
        app.openDrawer()
        XCTAssertTrue(app.staticTexts["1 paired"].exists)
        XCTAssertTrue(app.buttons["Providers"].exists)
        for name in ["Shell cards", "General cards", "Upgrade notices"] {
            XCTAssertTrue(app.switches[name].exists, name)
        }
        XCTAssertFalse(app.staticTexts[memberLine].exists)
        attach(app, "Drawer with one yard")

        // Pair another yard opens the Pair cover and shuts the drawer; the
        // cover's Back comes back to the place.
        app.buttons["Pair another yard"].tap()
        XCTAssertTrue(app.buttons["Type the code"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.eventually { !app.drawer.exists }, "the drawer shuts under the cover")
        attach(app, "Pair another yard")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.anyPlaceTitle.waitForExistence(timeout: 10))

        // Another account's yard, typed as the Pair screen takes it.
        app.openDrawer()
        app.buttons["Pair another yard"].tap()
        XCTAssertTrue(app.buttons["Type the code"].waitForExistence(timeout: 10))
        app.buttons["Type the code"].tap()
        let yard = app.textFields["yard"]
        XCTAssertTrue(yard.waitForExistence(timeout: 5))
        yard.tap()
        yard.typeText("alice/lab")
        let code = app.textFields["code"]
        code.tap()
        code.typeText("K7QM-2XPD")
        app.buttons["Read"].tap()
        XCTAssertTrue(app.staticTexts["K7QM-2XPD"].waitForExistence(timeout: 5))
        app.buttons["Pair"].tap()
        // The tabs stand under the cover all the while: the pairing is over
        // when the cover is gone.
        XCTAssertTrue(
            app.eventually(timeout: 30) { !app.buttons["Pair"].exists && !app.buttons["Type the code"].exists },
            "the pairing ends on the places"
        )

        // Two yards now; the member's is the one with the line.
        app.openDrawer()
        XCTAssertTrue(app.staticTexts["2 paired"].waitForExistence(timeout: 5))
        let members = yardRow(app, "lab")
        XCTAssertTrue(members.waitForExistence(timeout: 5), "the member's yard has its row")
        // Choosing a yard selects it and shuts the drawer, and the place
        // stays; the member's foot says whose Providers and Shell cards are.
        if !members.isSelected {
            members.tap()
            XCTAssertTrue(app.eventually { !app.drawer.exists }, "a choice shuts the drawer")
            app.openDrawer()
        }
        XCTAssertTrue(app.staticTexts[memberLine].waitForExistence(timeout: 10), "the member's foot is the one line")
        XCTAssertFalse(app.buttons["Providers"].exists, "a member has no Providers")
        XCTAssertFalse(app.switches.firstMatch.exists, "a member has no switch")
        attach(app, "Drawer with a member's yard")
        app.closeDrawerBySwipe()
        XCTAssertTrue(app.eventually { !app.drawer.exists })

        // Back to the first yard from another place: the drawer shuts and
        // the place is the one the person was in.
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(app.placeTitle("Decide").waitForExistence(timeout: 10))
        app.openDrawer()
        yardRow(app, "south").tap()
        XCTAssertTrue(app.eventually { !app.drawer.exists }, "a choice shuts the drawer")
        XCTAssertTrue(app.placeTitle("Decide").exists, "the place is kept")
        XCTAssertTrue(app.eventually { app.yardLine.label.hasPrefix("south") })
        app.openDrawer()
        XCTAssertTrue(app.buttons["Providers"].waitForExistence(timeout: 10), "the operator's foot is back")
        XCTAssertTrue(app.switches["Shell cards"].exists)
        XCTAssertFalse(app.staticTexts[memberLine].exists)
        app.closeDrawerBySwipe()
        XCTAssertTrue(app.eventually { !app.drawer.exists })

        // Leave as found: the member's yard forgotten, through the menu and
        // the confirmation.
        forgetTheMembersYard(app)
        app.openDrawer()
        XCTAssertTrue(app.staticTexts["1 paired"].waitForExistence(timeout: 5))
        app.closeDrawerBySwipe()
    }

    /// The app on a paired simulator, in Chat.
    @MainActor
    private func launched() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Chat"].waitForExistence(timeout: 10), "pair the simulator with a yard first")
        app.tabBars.buttons["Chat"].tap()
        return app
    }

    /// The row whose words begin with `name`: the current yard's is a menu,
    /// the others' are buttons, and both read as buttons.
    @MainActor
    private func yardRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// Takes the member's yard out through its menu and Forget's
    /// confirmation, where an earlier run left it: the drawer selects it
    /// first, since only the current yard's row has the menu.
    @MainActor
    private func forgetTheMembersYard(_ app: XCUIApplication) {
        app.openDrawer()
        let members = yardRow(app, "lab")
        guard members.waitForExistence(timeout: 2) else {
            app.closeDrawerBySwipe()
            XCTAssertTrue(app.eventually { !app.drawer.exists })
            return
        }
        members.tap()
        // A tap on the current yard's row shows its menu; on another's it
        // chooses it, and the drawer shuts to be opened again.
        if !app.buttons["Forget this yard"].waitForExistence(timeout: 2) {
            XCTAssertTrue(app.eventually { !app.drawer.exists })
            app.openDrawer()
            yardRow(app, "lab").tap()
        }
        app.buttons["Forget this yard"].tap()
        let alert = app.alerts["Forget this yard"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Forget"].tap()
        XCTAssertTrue(app.eventually { !alert.exists })
        XCTAssertTrue(app.tabBars.buttons["Chat"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
