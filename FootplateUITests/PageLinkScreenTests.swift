import XCTest

// Run by hand, outside .yardr/test, like every FootplateUITests suite
// (footplate-ios-az6p, footplate-ios-qy2y). The demo's one page is given a
// host the way PageScreenTests gives it one (DEMO_PAGE_HOST). A letter to the
// yardmaster holds that page's address, and a tap on the address opens the
// page on the Pages tab, in the page view, with the tab bar hidden and back
// going to the list, where the browser asked for a sign-in the app already
// has. The address of the page's version 1 (`/v/1/`) opens it too. A comment on
// the page holds the address as well, and a tap on it in the Comments sheet
// shuts that sheet, which is the page view's own state, and leaves the page
// standing: the page's own address changes nothing under it, the address of
// version 1 opens that version. An address no yard lists opens in the browser
// and leaves the sheet up. Shots of the letter, the comments and the page
// they opened land in PAGE_LINK_SHOTS_DIR when the runner is given
// TEST_RUNNER_PAGE_LINK_SHOTS_DIR, and stay as the run's attachments.
// The gate never runs it.
final class PageLinkScreenTests: XCTestCase {
    private let host = "p-41.yardr.page"

    @MainActor
    func testAKeptPagesAddressInALetterOpensThePageView() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["DEMO_PAGE_HOST"] = host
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

        for (address, word) in [("https://\(host)/", "current"), ("https://\(host)/v/1/", "version")] {
            field.tap()
            field.typeText(address)
            app.buttons["Send"].tap()
            let link = linkElement(app, address)
            XCTAssertTrue(link.waitForExistence(timeout: 10), "the letter shows \(address)")
            shoot(app, "letter-\(word)")

            link.tap()
            let title = app.navigationBars["Weekend timetable"]
            XCTAssertTrue(title.waitForExistence(timeout: 10), "the address opens the page, not the browser")
            XCTAssertEqual(app.state, .runningForeground, "the browser did not open")
            XCTAssertTrue(app.descendants(matching: .any)["page-html"].waitForExistence(timeout: 15))
            XCTAssertTrue(waitFor { !app.tabBars.firstMatch.exists }, "inside a page the tab bar is hidden")
            shoot(app, "page-\(word)")

            // Back is the Pages list, on the Pages tab; the conversation stays on Crew.
            title.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars["Pages"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.tabBars.buttons["Pages"].isSelected)
            app.tabBars.buttons["Crew"].tap()
            XCTAssertTrue(field.waitForExistence(timeout: 5), "the conversation stands where it was")
        }
    }

    /// The page opened from its list, a comment on it that holds the page's own
    /// address, and again for one that holds the address of its version 1. Each
    /// is tapped in the Comments sheet, which shuts, with no browser: the page
    /// stands where it is, and one step back is the list, so the tap left no
    /// second page under the first. An address no paired yard lists goes to the
    /// browser, as it did, and the sheet stays up.
    @MainActor
    func testAKeptPagesAddressInACommentShutsTheCommentsSheet() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["DEMO_PAGE_HOST"] = host
        app.terminate()
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()
        let pages = app.tabBars.buttons["Pages"]
        XCTAssertTrue(pages.waitForExistence(timeout: 10))
        pages.tap()
        XCTAssertTrue(app.navigationBars["Pages"].waitForExistence(timeout: 5))
        let title = app.navigationBars["Weekend timetable"]
        let html = app.descendants(matching: .any)["page-html"]

        for (address, word) in [("https://\(host)/", "own"), ("https://\(host)/v/1/", "version")] {
            openThePage(app)
            comment(app, address)
            let link = linkElement(app, address)
            XCTAssertTrue(link.waitForExistence(timeout: 10), "the comments show \(address)")
            shoot(app, "comments-\(word)")

            link.tap()
            XCTAssertTrue(waitFor { !app.buttons["sheet-done"].exists }, "the address shuts the Comments sheet")
            XCTAssertEqual(app.state, .runningForeground, "the browser did not open")
            XCTAssertTrue(title.waitForExistence(timeout: 10), "the page stands, on the Pages tab")
            XCTAssertTrue(html.waitForExistence(timeout: 15))
            XCTAssertTrue(waitFor { !app.tabBars.firstMatch.exists }, "inside a page the tab bar is hidden")
            shoot(app, "comments-page-\(word)")

            title.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars["Pages"].waitForExistence(timeout: 5), "one step back is the list")
            XCTAssertTrue(app.tabBars.buttons["Pages"].isSelected)
        }

        // No yard lists this host (and `.invalid` never resolves): the browser
        // opens, and back in the app the sheet is where it was.
        let stranger = "https://p-99.yardr.invalid/"
        openThePage(app)
        comment(app, stranger)
        let link = linkElement(app, stranger)
        XCTAssertTrue(link.waitForExistence(timeout: 10), "the comments show \(stranger)")
        link.tap()
        XCTAssertTrue(waitFor(timeout: 20) { app.state != .runningForeground }, "the address opens in the browser")
        app.activate()
        XCTAssertTrue(app.buttons["sheet-done"].waitForExistence(timeout: 10), "the sheet stays up")
        XCTAssertTrue(app.navigationBars["Comments"].exists)
        shoot(app, "comments-stranger")
    }

    /// From the Pages list, the demo's page, filling the screen.
    @MainActor
    private func openThePage(_ app: XCUIApplication) {
        let row = app.staticTexts["Weekend timetable"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars["Weekend timetable"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["page-html"].waitForExistence(timeout: 15))
    }

    /// Opens the Comments sheet and sends `text` as a comment.
    @MainActor
    private func comment(_ app: XCUIApplication, _ text: String) {
        app.buttons["page-comments"].tap()
        let box = commentBox(app)
        XCTAssertTrue(box.waitForExistence(timeout: 10), "the Comments sheet is open")
        box.tap()
        box.typeText(text)
        app.buttons["Send comment"].tap()
    }

    /// The address in a letter or a comment: a link of its text where the
    /// system shows one, else the text itself, whose words are the address
    /// alone.
    @MainActor
    private func linkElement(_ app: XCUIApplication, _ address: String) -> XCUIElement {
        let link = app.links[address].firstMatch
        if link.waitForExistence(timeout: 3) { return link }
        return app.staticTexts[address].firstMatch
    }

    /// The comment field of the Comments sheet, a text field or a text view
    /// as the system draws a field that grows.
    @MainActor
    private func commentBox(_ app: XCUIApplication) -> XCUIElement {
        let field = app.textFields["Comment on this page…"]
        if field.waitForExistence(timeout: 3) { return field }
        return app.textViews["Comment on this page…"]
    }

    @MainActor
    private func waitFor(timeout: TimeInterval = 5, _ match: @MainActor () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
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
        if let dir = ProcessInfo.processInfo.environment["PAGE_LINK_SHOTS_DIR"] {
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
