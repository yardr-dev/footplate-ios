import XCTest

// Run by hand, outside .yardr/test, after AAPairForHand against
// scripts/fake-edge, whose yd-gate carries three pictures over two notes
// (a builder's one, then a reviewer's two) and whose other beads carry
// none. The gate never runs them. The gate's LineScreenshotTests draws the
// same screens; this drives them with touches: yd-gate's card says
// Media · 3 under its labels and pushes the grid, the reviewer's two
// first; a tap opens one full size, where a swipe goes to the next and the
// previous with the note's author under it, and a pinch in keeps the swipe
// for the picture until it is pinched out again; Close and the back return
// to the card. A bead whose notes carry no picture has no row. A
// conversation's picture is the same viewer: its test enters the demo, so
// it wants an app with no yard paired and skips where one is.
final class MediaScreenTests: XCTestCase {
    @MainActor
    func testTheMediaGridOpensEachPictureToSwipeThrough() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let lines = app.tabBars.buttons["Lines"]
        XCTAssertTrue(lines.waitForExistence(timeout: 10), "pair the simulator with the stand-in first")
        lines.tap()
        let gate = app.buttons["bead-id/yd-gate"]
        XCTAssertTrue(gate.waitForExistence(timeout: 30))
        gate.tap()
        XCTAssertTrue(app.navigationBars["yd-gate"].waitForExistence(timeout: 5))

        // The row stands under the labels once the bead is read.
        let row = app.buttons["bead-media"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertEqual(row.label, "Media · 3")
        shoot(app, "bead-card-media")

        // The grid: three pictures, the newest note's two first, the
        // system's back over it and the tab bar gone.
        row.tap()
        let pictures = app.buttons.matching(identifier: "media-picture")
        XCTAssertTrue(pictures.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(waitFor { pictures.count == 3 })
        XCTAssertTrue(app.navigationBars["Media"].exists)
        XCTAssertFalse(app.tabBars.buttons["Lines"].isHittable)
        XCTAssertTrue(pictures.element(boundBy: 0).label.hasPrefix("platform.png, reviewer"), pictures.element(boundBy: 0).label)
        XCTAssertTrue(pictures.element(boundBy: 1).label.hasPrefix("ballast.png, reviewer"), pictures.element(boundBy: 1).label)
        XCTAssertTrue(pictures.element(boundBy: 2).label.hasPrefix("first-pass.png, builder"), pictures.element(boundBy: 2).label)
        shoot(app, "media-grid")

        // A tap opens the first full size; a swipe goes to the next and
        // the previous, each saying its place and who attached it.
        pictures.element(boundBy: 0).tap()
        let place = app.staticTexts["media-place"]
        let caption = app.descendants(matching: .any)["media-caption"]
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        XCTAssertEqual(place.label, "1 of 3")
        XCTAssertTrue(caption.label.contains("reviewer"), caption.label)
        shoot(app, "media-viewer-1")
        app.swipeLeft()
        XCTAssertTrue(waitFor { place.label == "2 of 3" }, place.label)
        XCTAssertTrue(caption.label.contains("reviewer"), caption.label)
        shoot(app, "media-viewer-2")
        app.swipeLeft()
        XCTAssertTrue(waitFor { place.label == "3 of 3" }, place.label)
        XCTAssertTrue(caption.label.contains("builder"), caption.label)
        shoot(app, "media-viewer-3")
        // The last has no next: the swipe leaves it where it is.
        app.swipeLeft()
        XCTAssertEqual(place.label, "3 of 3")
        app.swipeRight()
        XCTAssertTrue(waitFor { place.label == "2 of 3" }, place.label)

        // Pinched in, the picture has the swipe; pinched out, the pager.
        let shown = app.images["ballast.png"]
        XCTAssertTrue(shown.waitForExistence(timeout: 5))
        shown.pinch(withScale: 3, velocity: 2)
        shoot(app, "media-viewer-zoomed")
        app.swipeLeft()
        XCTAssertEqual(place.label, "2 of 3", "a zoomed picture is panned, not paged")
        shown.pinch(withScale: 0.3, velocity: -2)
        app.swipeRight()
        XCTAssertTrue(waitFor { place.label == "1 of 3" }, place.label)

        // Close returns to the grid, the back to the card, the back
        // again to the overview.
        app.buttons["media-close"].tap()
        XCTAssertTrue(pictures.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(place.exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["filter-all"].waitForExistence(timeout: 5))
    }

    // A conversation's picture opens over the screen, swipes to the next and
    // the previous picture of its letters, saying its place, sender and time,
    // and shuts by Close and by a tap. Share opens the system's sheet, whose
    // Save Image puts it in Photos without ending the app. In the demo with
    // large pictures on six letters near the foot (DEMO_PICTURES=large).
    @MainActor
    func testADemoConversationsPicturesSwipeShareAndShut() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A launch that finds another test's demo still open in the app's
        // memory starts there, not at the first screen.
        app.terminate()
        app.launchEnvironment["DEMO_PICTURES"] = "large"
        app.launch()
        let demo = app.buttons["Try a demo"]
        try XCTSkipUnless(demo.waitForExistence(timeout: 10), "a yard is paired: run this test by itself")
        demo.tap()
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))

        // The thread opens at its foot; the last of the six stands above
        // today's letters.
        let tile = app.images["screen-6.png"].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 20))
        tile.tap()
        let place = app.staticTexts["media-place"]
        let caption = app.descendants(matching: .any)["media-caption"]
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        XCTAssertEqual(place.label, "6 of 6")
        XCTAssertTrue(waitFor { pictureShown(app, "screen-6.png") != nil }, "the picture the place names")
        XCTAssertTrue(caption.label.hasPrefix("yardmaster"), caption.label)
        shoot(app, "conversation-picture")
        // Zoomed in, a swipe pans and the page stays; pinched back, it turns.
        // The pinch is the picture's own: the app's starts wider than it.
        let sixth = try XCTUnwrap(pictureShown(app, "screen-6.png"))
        sixth.pinch(withScale: 3, velocity: 2)
        app.swipeRight()
        XCTAssertEqual(place.label, "6 of 6")
        sixth.pinch(withScale: 0.3, velocity: -2)
        // The last has no next; back two, the fourth is the person's own,
        // which says the time alone.
        app.swipeLeft()
        XCTAssertEqual(place.label, "6 of 6")
        app.swipeRight()
        XCTAssertTrue(waitFor { place.label == "5 of 6" }, place.label)
        app.swipeRight()
        XCTAssertTrue(waitFor { place.label == "4 of 6" }, place.label)
        XCTAssertTrue(waitFor { pictureShown(app, "screen-4.png") != nil })
        XCTAssertFalse(caption.label.contains("yardmaster"), caption.label)
        // Zoomed in, turned sideways and back: the same picture stands, at its
        // own size again, and a swipe turns the page.
        try XCTUnwrap(pictureShown(app, "screen-4.png")).pinch(withScale: 3, velocity: 2)
        // Not a defer, which a failing test never runs: the simulator is
        // shared, and left sideways it fails the next run's layout tests.
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitFor {
            app.frame.width > app.frame.height && place.label == "4 of 6" && pictureShown(app, "screen-4.png") != nil
        })
        // The safe areas are at the sides here: each drag still lands a
        // picture across the middle, not between two.
        drag(app, from: 0.75, to: 0.25)
        XCTAssertTrue(waitFor { place.label == "5 of 6" && pictureShown(app, "screen-5.png") != nil }, place.label)
        drag(app, from: 0.25, to: 0.75)
        XCTAssertTrue(waitFor { place.label == "4 of 6" && pictureShown(app, "screen-4.png") != nil }, place.label)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(waitFor {
            app.frame.width < app.frame.height && place.label == "4 of 6" && pictureShown(app, "screen-4.png") != nil
        })
        app.swipeLeft()
        XCTAssertTrue(waitFor { place.label == "5 of 6" }, place.label)

        // The system's sheet on the file offers to keep, to copy and to
        // share; Save Image asks once to add to Photos, and the app stays.
        app.buttons["Share picture"].tap()
        let save = sheetAction(app, "Save Image")
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertTrue(sheetAction(app, "Copy").exists)
        shoot(app, "picture-share-sheet")
        save.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(save.waitForNonExistence(timeout: 20))
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(place.waitForExistence(timeout: 5))

        // Close returns to the thread; so does a tap on the picture.
        app.buttons["media-close"].tap()
        XCTAssertTrue(waitFor { !place.exists })
        XCTAssertTrue(app.descendants(matching: .any)["conversation-field"].waitForExistence(timeout: 5))
        tile.tap()
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        // The middle of the screen is the picture: the tile behind has its
        // name too.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(waitFor { !place.exists })
    }

    /// The picture of that name across the middle of the screen, as the one
    /// shown is: the tile behind it has the name too, and is small.
    @MainActor
    private func pictureShown(_ app: XCUIApplication, _ name: String) -> XCUIElement? {
        app.images.matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex.first {
            $0.frame.height > app.frame.height / 2 && abs($0.frame.midX - app.frame.midX) < 10
        }
    }

    /// A drag across the screen as it now stands, from one share of its width
    /// to another. After a turn `swipeLeft` keeps the portrait's axis, runs up
    /// the screen and turns no page.
    @MainActor
    private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5)))
    }

    /// One of the share sheet's actions, by its words.
    @MainActor
    private func sheetAction(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    // The tap on a picture shuts it too, as a conversation's does.
    @MainActor
    func testATapOnTheFullPictureShutsIt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let lines = app.tabBars.buttons["Lines"]
        XCTAssertTrue(lines.waitForExistence(timeout: 10), "pair the simulator with the stand-in first")
        lines.tap()
        let gate = app.buttons["bead-id/yd-gate"]
        XCTAssertTrue(gate.waitForExistence(timeout: 30))
        gate.tap()
        let row = app.buttons["bead-media"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        let pictures = app.buttons.matching(identifier: "media-picture")
        XCTAssertTrue(pictures.firstMatch.waitForExistence(timeout: 5))
        pictures.element(boundBy: 1).tap()
        let place = app.staticTexts["media-place"]
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        XCTAssertEqual(place.label, "2 of 3")
        app.images["ballast.png"].tap()
        XCTAssertTrue(waitFor { !place.exists })
        XCTAssertTrue(pictures.firstMatch.exists)
    }

    // A bead whose notes carry no picture has no Media row.
    @MainActor
    func testABeadWithNoPicturesHasNoMediaRow() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let lines = app.tabBars.buttons["Lines"]
        XCTAssertTrue(lines.waitForExistence(timeout: 10), "pair the simulator with the stand-in first")
        lines.tap()
        let held = app.buttons["bead-row/yd-fence"]
        XCTAssertTrue(held.waitForExistence(timeout: 30))
        held.tap()
        XCTAssertTrue(app.navigationBars["yd-fence"].waitForExistence(timeout: 5))
        // Read: its description is in, and still no row.
        XCTAssertTrue(app.staticTexts["bead-body"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["bead-media"].exists)
        shoot(app, "bead-card-no-media")
    }

    /// Where the screen answers the touch a moment later.
    @MainActor
    private func waitFor(_ match: @MainActor () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while !match() {
            if Date() > deadline { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return true
    }

    /// The screen, kept in the result bundle as the other tests keep theirs
    /// and, where `MEDIA_SHOTS_DIR` names a folder (the runner takes it as
    /// `TEST_RUNNER_MEDIA_SHOTS_DIR`), written there as a PNG.
    @MainActor
    private func shoot(_ app: XCUIApplication, _ name: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["MEDIA_SHOTS_DIR"] {
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
