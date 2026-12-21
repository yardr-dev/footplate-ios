import XCTest

// What the by-hand UI tests share of the one header (footplate-ios-dvqk): the
// burger that opens the yard drawer, the drawer's ways shut, and a place's
// name, which stands in the header now that the root of a place has no
// navigation bar (`navigationBars["Lines"]` finds a pushed view's bar only).
// Chat's name is the crew member's, with their state word beside it, and the
// crew button at the other end opens the crew sheet from the right, whose row
// is the one way these tests open a conversation (footplate-ios-ky81).
extension XCUIApplication {
    /// The burger, named for what it opens.
    var burger: XCUIElement { buttons["Yards"] }

    /// The yard drawer's panel.
    var drawer: XCUIElement { descendants(matching: .any)["side-panel"] }

    /// A place's name in its header.
    func placeTitle(_ name: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: "place-title")
            .matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    /// The header's name, whatever it says: Chat's is the crew member's.
    var anyPlaceTitle: XCUIElement { descendants(matching: .any)["place-title"] }

    /// The word beside Chat's name: the crew member's state.
    var placeWord: XCUIElement { descendants(matching: .any)["place-word"] }

    /// The header's second line: the yard and the user, or the yard and the
    /// word of where the follow stands.
    var yardLine: XCUIElement { descendants(matching: .any)["yard-line"] }

    /// Chat's crew button, named for what it opens; its value says when mail
    /// is unread in another conversation.
    var crewButton: XCUIElement { buttons["Crew"] }

    /// The crew sheet's panel: the same side panel as the drawer's, which
    /// never stands together with it.
    var crewSheet: XCUIElement { descendants(matching: .any)["side-panel"] }

    /// The crew sheet's row whose words begin with `name`.
    func crewRow(_ name: String) -> XCUIElement {
        crewSheet.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// Taps the crew button and waits for the sheet.
    @MainActor
    func openCrewSheet(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(crewButton.waitForExistence(timeout: 10), "Chat's crew button", file: file, line: line)
        crewButton.tap()
        XCTAssertTrue(crewSheet.waitForExistence(timeout: 5), "the crew button opens the crew sheet", file: file, line: line)
    }

    /// Shuts the crew sheet by a swipe on the panel toward its edge, the right.
    @MainActor
    func closeCrewSheetBySwipe() {
        crewSheet.swipeRight()
    }

    /// Shuts the crew sheet by a tap on the scrim: the strip the panel leaves,
    /// its 85 per cent taken, at the left.
    @MainActor
    func closeCrewSheetByScrim() {
        coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
    }

    /// Chat on the conversation with `name`: where it stands on it already
    /// nothing is tapped (the demo opens on the yardmaster's), else the crew
    /// sheet's row is, and the sheet shuts with it.
    @MainActor
    func openConversation(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        if placeTitle(name).waitForExistence(timeout: 3) { return }
        openCrewSheet(file: file, line: line)
        let row = crewRow(name)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(name)'s row in the crew sheet", file: file, line: line)
        row.tap()
        XCTAssertTrue(eventually { !self.crewSheet.exists }, "a row's tap shuts the crew sheet", file: file, line: line)
        XCTAssertTrue(placeTitle(name).waitForExistence(timeout: 10), "\(name) is Chat's conversation", file: file, line: line)
    }

    /// Taps the burger and waits for the drawer.
    @MainActor
    func openDrawer(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(burger.waitForExistence(timeout: 10), "the header's burger", file: file, line: line)
        burger.tap()
        XCTAssertTrue(drawer.waitForExistence(timeout: 5), "the burger opens the drawer", file: file, line: line)
    }

    /// Shuts the drawer by a swipe on the panel toward its edge.
    @MainActor
    func closeDrawerBySwipe() {
        drawer.swipeLeft()
    }

    /// Shuts the drawer by a tap on the scrim: the strip the panel leaves,
    /// its 85 per cent taken, at the right.
    @MainActor
    func closeDrawerByScrim() {
        coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    }

    /// Whether `condition` holds within a few seconds, or the `timeout`.
    @MainActor
    func eventually(timeout: TimeInterval = 5, _ condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }
}

extension XCUIElement {
    /// A Toggle's element is its whole row, and neither its label nor the gap
    /// between the label and the switch takes a tap: the switch is at the
    /// trailing edge, where this taps. A plain `tap()` takes the row's middle
    /// where the row stands pinned and not in a scroll view, as the drawer's
    /// foot does (it did, in the sheet it replaced, which scrolled).
    @MainActor
    func tapTheSwitch() {
        coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }
}
