import UIKit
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

    /// The demo page's outside links (footplate-ios-aad0), which the gate's
    /// render draws without the menu and the system's sheet: the menu has the
    /// item after Information, the sheet the standing link with its Copy and,
    /// once it is taken back, none; a link made shows its address, and its row's
    /// Copy puts it on the pasteboard, as a paste into a comment shows; Share
    /// opens the system's sheet and closing it leaves the address. It is there
    /// while the page is and gone once the page is left. In light and dark,
    /// then once at the largest text size, with shots in PAGE_SHOTS_DIR.
    @MainActor
    func testTheDemoPagesOutsideLinks() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let previous = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = previous }
        for (style, word) in [(XCUIDevice.Appearance.light, "light"), (.dark, "dark")] {
            XCUIDevice.shared.appearance = style
            openThePage(app)
            openTheLinks(app, shot: "links-menu-\(word)")
            XCTAssertTrue(app.staticTexts["Follows the current version"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.buttons["link-copy"].label, "Copy", "the demo's link tells its address")
            shoot(app, "links-standing-\(word)")
            app.buttons["Take back"].tap()
            XCTAssertTrue(app.staticTexts["No link stands."].waitForExistence(timeout: 5))
            shoot(app, "links-none-\(word)")

            tap(app.buttons["Make a link"], in: app)
            let address = app.staticTexts["made-link-value"]
            XCTAssertTrue(address.waitForExistence(timeout: 10))
            XCTAssertTrue(waitFor { address.isHittable }, "the sheet shows the address just made")
            let made = address.label
            XCTAssertTrue(made.hasPrefix("https://s-41.preview.example.invalid/"), made)
            shoot(app, "links-made-\(word)")
            XCTAssertFalse(app.staticTexts["It is shown this once. Copy it now."].exists, "the list tells it again")
            // The new link's row copies its address, and says so for a moment.
            UIPasteboard.general.string = "nothing copied"
            let rowCopy = app.buttons["link-copy"]
            tap(rowCopy, in: app)
            XCTAssertTrue(waitFor { rowCopy.label == "Copied" })
            shoot(app, "links-copied-\(word)")
            XCTAssertTrue(waitFor { rowCopy.label == "Copy" })
            app.buttons["sheet-done"].tap()
            app.buttons["page-comments"].tap()
            let hint = "Comment on this page…"
            XCTAssertTrue(waitFor { app.textFields[hint].exists || app.textViews[hint].exists })
            let comment = app.textFields[hint].exists ? app.textFields[hint] : app.textViews[hint]
            comment.tap()
            comment.press(forDuration: 1.2)
            app.menuItems["Paste"].tap()
            // Found by what it holds: a field of many lines can be told as a
            // text view once it has words.
            let pasted = app.descendants(matching: .any).matching(NSPredicate(format: "value == %@", made)).firstMatch
            XCTAssertTrue(pasted.waitForExistence(timeout: 5), "the row's Copy took the address")
            shoot(app, "links-pasted-\(word)")
            app.buttons["sheet-done"].tap()
            openTheLinks(app)
            tap(app.buttons["made-link-share"], in: app)
            let shareSheet = app.otherElements["ActivityListView"]
            XCTAssertTrue(shareSheet.waitForExistence(timeout: 10), "the system's share sheet")
            shoot(app, "links-share-\(word)")
            // The share sheet is a popover over the links sheet, with no button
            // to close it, and each has its own dismiss region: a tap above the
            // popover closes it alone.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
            XCTAssertTrue(waitFor { !shareSheet.exists }, "the share sheet closed")
            XCTAssertTrue(address.waitForExistence(timeout: 5))
            XCTAssertEqual(address.label, made, "closing the share sheet leaves the address")
            tap(app.buttons["made-link-copy"], in: app)

            app.buttons["sheet-done"].tap()
            openTheLinks(app)
            XCTAssertEqual(app.staticTexts["made-link-value"].label, made, "the page still stands")
            app.buttons["sheet-done"].tap()
            app.navigationBars["Weekend timetable"].buttons.element(boundBy: 0).tap()
            app.staticTexts["Weekend timetable"].tap()
            XCTAssertTrue(app.navigationBars["Weekend timetable"].waitForExistence(timeout: 10))
            openTheLinks(app)
            XCTAssertTrue(app.staticTexts["Follows the current version"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts["made-link-value"].exists, "the address left with the page")
            shoot(app, "links-again-\(word)")
        }

        XCUIDevice.shared.appearance = .light
        let large = XCUIApplication()
        large.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        openThePage(large)
        openTheLinks(large, shot: "links-menu-largest")
        raise(large, under: "Outside links")
        tap(large.buttons["Make a link"], in: large)
        XCTAssertTrue(large.staticTexts["made-link-value"].waitForExistence(timeout: 10))
        shoot(large, "links-made-largest-top")
        for button in ["made-link-copy", "made-link-share", "link-copy", "link-take-back", "link-make"] {
            let found = large.buttons.matching(identifier: button).firstMatch
            reach(found, in: large)
            shoot(large, "links-made-largest-\(button)")
            XCTAssertTrue(found.isHittable, button)
        }
    }

    /// The page's menu, its Outside links item and the sheet it opens.
    @MainActor
    private func openTheLinks(_ app: XCUIApplication, shot: String? = nil) {
        app.buttons["page-menu"].tap()
        let item = app.buttons["Outside links"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        if let shot { shoot(app, shot) }
        item.tap()
        XCTAssertTrue(app.navigationBars["Outside links"].waitForExistence(timeout: 5))
    }

    /// The sheet drawn up to its full height, by its bar. At the largest text
    /// a tap on a half up sheet can grow it as it lands, and is lost.
    @MainActor
    private func raise(_ app: XCUIApplication, under title: String) {
        let bar = app.navigationBars[title]
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
    }

    /// Brought into sight, then tapped.
    @MainActor
    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        reach(element, in: app)
        element.tap()
    }

    /// Short, slow drags up the sheet, which opens half up, until the element
    /// can be pressed: a swipe's momentum carries a button past at the
    /// largest text.
    @MainActor
    private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        for _ in 0..<24 where !element.isHittable {
            low.press(forDuration: 0.05, thenDragTo: high, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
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
