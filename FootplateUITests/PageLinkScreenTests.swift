import XCTest

// Run by hand, outside .yardr/test, like every FootplateUITests suite
// (footplate-ios-az6p). The demo's one page is given a host the way
// PageScreenTests gives it one (DEMO_PAGE_HOST), a letter to the yardmaster
// holds that page's address, and a tap on the address opens the page on the
// Pages tab, in the page view, with the tab bar hidden and back going to the
// list, where the browser asked for a sign-in the app already has. The
// address of the page's version 1 (`/v/1/`) opens it too. Shots of the letter
// and of the page it opened land in PAGE_LINK_SHOTS_DIR when the runner is
// given TEST_RUNNER_PAGE_LINK_SHOTS_DIR, and stay as the run's attachments.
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

    /// The address in a letter: a link of the letter's text where the system
    /// shows one, else the text itself, whose words are the address alone.
    @MainActor
    private func linkElement(_ app: XCUIApplication, _ address: String) -> XCUIElement {
        let link = app.links[address].firstMatch
        if link.waitForExistence(timeout: 3) { return link }
        return app.staticTexts[address].firstMatch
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
        if let dir = ProcessInfo.processInfo.environment["PAGE_LINK_SHOTS_DIR"] {
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
