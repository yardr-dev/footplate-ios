import XCTest

// Run by hand, outside .yardr/test. The demo's unnamed page (Weekend
// timetable) is one tap away on the Pages tab and fills the screen under
// the bar: comments open as a sheet, the menu switches the version and
// opens information, whose chip opens the bead it came from on the Lines
// tab, the page staying where it was on the Pages tab, and back returns to
// the list. The tab bar is hidden inside a page and on the card, and back on
// the list. Shots of the page,
// the comments sheet and the open menu, in light and in dark, land in
// PAGE_SHOTS_DIR when the runner is given TEST_RUNNER_PAGE_SHOTS_DIR.
// A place's root has no navigation bar, its name is in the one header
// (footplate-ios-dvqk): a pushed page or card keeps its bar and back button.
// The gate never runs it.
final class PageScreenTests: XCTestCase {
    @MainActor
    func testTheUnnamedDemoPageFillsTheScreen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        for (style, word) in [(XCUIDevice.Appearance.light, "light"), (.dark, "dark")] {
            XCUIDevice.shared.appearance = style
            openThePage(app)
            let html = app.descendants(matching: .any)["page-html"]
            XCTAssertGreaterThan(html.frame.height, 500, "the HTML fills the screen under the bar")
            shoot(app, "page-\(word)")

            app.buttons["page-comments"].tap()
            XCTAssertTrue(waitFor {
                app.textFields["Comment on this page…"].exists || app.textViews["Comment on this page…"].exists
            })
            XCTAssertTrue(app.navigationBars["Comments"].waitForExistence(timeout: 5))
            shoot(app, "comments-\(word)")
            pullDown(app, under: "Comments")
            app.buttons["sheet-done"].tap()
            XCTAssertTrue(waitFor { !app.buttons["sheet-done"].exists })

            app.buttons["page-menu"].tap()
            let versions = app.buttons["Versions"]
            XCTAssertTrue(versions.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Information"].exists)
            shoot(app, "menu-\(word)")
            versions.tap()
            let shown = app.staticTexts["shown"]
            XCTAssertTrue(shown.waitForExistence(timeout: 5))
            pullDown(app, under: "Versions")
            shown.tap()
            XCTAssertTrue(waitFor { !shown.exists })
            XCTAssertTrue(html.exists)

            app.buttons["page-menu"].tap()
            XCTAssertTrue(app.buttons["Information"].waitForExistence(timeout: 5))
            app.buttons["Information"].tap()
            XCTAssertTrue(app.staticTexts["for guest"].waitForExistence(timeout: 5))
            // The page it came from is a chip, drawn as a button.
            XCTAssertTrue(app.buttons["yd-2c5d"].exists)
            pullDown(app, under: "Information")
            // It opens that bead's card on the Lines tab, which the sheet must
            // not cover. The card is pushed, so it hides the tab bar and the
            // tab it stands on shows in where back goes: the Lines overview.
            // The page stands where it was, one tap on the Pages tab away.
            app.buttons["yd-2c5d"].tap()
            XCTAssertTrue(waitFor { !app.buttons["sheet-done"].exists }, "the sheet closes for the bead")
            XCTAssertTrue(app.navigationBars["yd-2c5d"].waitForExistence(timeout: 5), "the card stands on the Lines tab")
            XCTAssertTrue(waitFor { !app.tabBars.firstMatch.exists }, "a pushed card hides the tab bar")
            app.navigationBars["yd-2c5d"].buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.placeTitle("Lines").waitForExistence(timeout: 5), "back from the card is the Lines overview")
            app.tabBars.buttons["Pages"].tap()
            XCTAssertTrue(app.navigationBars["Weekend timetable"].waitForExistence(timeout: 5), "the page stands where it was")
            XCTAssertTrue(waitFor { !app.tabBars.firstMatch.exists }, "inside a page the tab bar is hidden")

            app.navigationBars["Weekend timetable"].buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.placeTitle("Pages").waitForExistence(timeout: 5))
            XCTAssertTrue(app.tabBars.buttons["Pages"].waitForExistence(timeout: 5), "the list is a root, with the bar")
        }

        let hosted = XCUIApplication()
        hosted.launchEnvironment["DEMO_PAGE_HOST"] = "yard.example"
        openThePage(hosted)
        let pageMenu = hosted.buttons["page-menu"]
        pageMenu.tap()
        XCTAssertTrue(hosted.buttons["Open in browser"].waitForExistence(timeout: 5))
        XCTAssertTrue(hosted.buttons["Copy link"].exists)
        shoot(hosted, "page-menu-host")
        hosted.buttons["Copy link"].tap()
        XCTAssertTrue(pageMenu.label.contains("Copied"))

        let unhosted = XCUIApplication()
        unhosted.launchEnvironment["DEMO_PAGE_HOST"] = ""
        openThePage(unhosted)
        unhosted.buttons["page-menu"].tap()
        XCTAssertTrue(unhosted.buttons["Versions"].waitForExistence(timeout: 5))
        XCTAssertFalse(unhosted.buttons["Open in browser"].exists)
        XCTAssertFalse(unhosted.buttons["Copy link"].exists)
    }

    /// A pull down on the open sheet, under its bar. It reads the page
    /// again and leaves the sheet up: a sheet with no pull of its own takes
    /// this drag as a dismissal.
    @MainActor
    private func pullDown(_ app: XCUIApplication, under title: String) {
        let bar = app.navigationBars[title]
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1))
            .withOffset(CGVector(dx: 0, dy: 60))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 260)))
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "a pull leaves the sheet up")
        XCTAssertTrue(app.buttons["sheet-done"].isHittable, "a pull leaves the sheet up")
    }

    /// Try a demo, tap the Pages tab, and open the unnamed timetable.
    @MainActor
    private func openThePage(_ app: XCUIApplication) {
        app.terminate()
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()
        let pages = app.tabBars.buttons["Pages"]
        XCTAssertTrue(pages.waitForExistence(timeout: 10))
        pages.tap()
        XCTAssertTrue(app.placeTitle("Pages").waitForExistence(timeout: 5))
        let row = app.staticTexts["Weekend timetable"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars["Weekend timetable"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["page-html"].waitForExistence(timeout: 15))
        XCTAssertTrue(waitFor { !app.tabBars.firstMatch.exists }, "inside a page the tab bar is hidden")
    }

    @MainActor
    private func waitFor(_ match: @MainActor () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while !match() {
            if Date() > deadline { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return true
    }

    @MainActor
    private func shoot(_ app: XCUIApplication, _ name: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["PAGE_SHOTS_DIR"] {
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
