import XCTest

// Run by hand, outside .yardr/test: `.yardr/ui-test FilmScreenTests`. In the
// demo, on an app with no yard paired, with this folder's neighbour's film
// (FootplateTests/Model/film.mp4, twelve seconds with sound) on a letter and a
// note (DEMO_FILM). Play opens the system's player over the screen, playing;
// it turns with the phone, and its Close comes back to where the row was: the
// letter up the thread, and the note in its sheet over the card. An ask that
// carries the film has it in a box over its question, over its three pictures,
// one of which opens the viewer on them all (footplate-ios-taak). The demo's
// page has it in a player of its own, which opens the system's player too
// (footplate-ios-7syp).
final class FilmScreenTests: XCTestCase {
    @MainActor
    func testAFilmPlaysFromALetterAndFromANoteAndComesBack() throws {
        let app = try enterTheDemo()

        // The letter stands above today's: scrolled to, and off the foot.
        let play = app.buttons["Play departures.mp4"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 20))
        // Held at its end, so that the thread is not flung past the row.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65)),
            withVelocity: .default, thenHoldForDuration: 0.3
        )
        XCTAssertTrue(app.eventually { play.isHittable })
        XCTAssertTrue(app.buttons["Save departures.mp4"].exists)
        shoot("film-letter-row")
        watch(app, from: play, named: "film-letter")

        // A note's, in the Activity sheet of the card that waits.
        app.tabBars.buttons["Decide"].tap()
        let ask = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Land the departures cache today")).firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 10))
        ask.tap()
        let activity = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Activity")).firstMatch
        XCTAssertTrue(activity.waitForExistence(timeout: 10))
        activity.tap()
        XCTAssertTrue(app.eventually { play.exists && play.isHittable })
        XCTAssertFalse(app.buttons["Save departures.mp4"].isHittable, "a note's film has no Save")
        shoot("film-note-row")
        watch(app, from: play, named: "film-note")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Activity ·")).firstMatch.exists, "the sheet still stands")
    }

    @MainActor
    func testAnAsksFilmAndPicturesStandOverItsQuestionAndOpen() throws {
        let app = try enterTheDemo()
        app.tabBars.buttons["Decide"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Show this film at the gate?")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()

        // From the top: the film, the pictures, the question, the context, the text.
        let play = app.buttons["Play departures.mp4"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        let second = app.buttons["scene-2.png"]
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        let question = app.staticTexts["Show this film at the gate?"]
        let context = app.staticTexts["It runs twelve seconds."]
        let text = app.staticTexts["The night train leaves platform two."]
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        let tops = [play, app.buttons["scene-1.png"], question, context, text].map(\.frame.minY)
        XCTAssertEqual(tops, tops.sorted(), "film, picture, question, context, text")
        XCTAssertEqual(play.frame.width / play.frame.height, 16 / 9, accuracy: 0.02)
        shoot("film-ask")
        watch(app, from: play, named: "film-ask")
        XCTAssertTrue(question.exists, "back on the card")

        // The second of the three shows at the row's edge, and opens as such.
        XCTAssertTrue(second.isHittable)
        second.tap()
        let place = app.staticTexts["media-place"]
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        XCTAssertEqual(place.label, "2 of 3")
        shoot("film-ask-picture")
        app.swipeLeft()
        XCTAssertTrue(app.eventually { place.label == "3 of 3" }, place.label)
        app.buttons["media-close"].tap()
        XCTAssertTrue(app.eventually { !place.exists && play.isHittable }, "back on the card")
    }

    @MainActor
    func testAPagesFilmPlaysFromItsPage() throws {
        let app = try enterTheDemo()
        app.tabBars.buttons["Pages"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Weekend timetable")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        // The page's own player, which tells no length before its film is read.
        let player = app.webViews.otherElements["indefinite time"]
        XCTAssertTrue(player.waitForExistence(timeout: 20))
        shoot("page-film-player")

        player.tap()
        let shut = app.buttons["Close Button"]
        // The controls go by themselves while the film plays; a tap off their
        // buttons has them back.
        let aside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        if !shut.waitForExistence(timeout: 3) { aside.tap() }
        XCTAssertTrue(shut.waitForExistence(timeout: 10), "the system's player: \(app.debugDescription)")
        XCTAssertEqual(app.buttons["Play/Pause"].label, "Pause", "it plays at once")
        let elapsed = app.staticTexts["Elapsed Time"]
        XCTAssertTrue(app.eventually { elapsed.exists && !elapsed.label.hasPrefix("0:00") }, "it plays on")
        shoot("page-film-playing")
        if !shut.isHittable { aside.tap() }
        XCTAssertTrue(app.eventually { shut.isHittable })
        shut.tap()
        XCTAssertTrue(app.eventually { !shut.exists && app.buttons["page-films"].isHittable }, "back at the page")
        shoot("page-film-after")
    }

    /// The demo with the film, on Chat.
    @MainActor
    private func enterTheDemo() throws -> XCUIApplication {
        continueAfterFailure = false
        // A simulator's test reads the Mac's files.
        let film = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../FootplateTests/Model/film.mp4").standardizedFileURL
        let app = XCUIApplication()
        app.terminate()
        app.launchEnvironment["DEMO_FILM"] = try Data(contentsOf: film).base64EncodedString()
        app.launch()
        // Not a defer, which a failing test never runs: the simulator is shared.
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        let demo = app.buttons["Try a demo"]
        try XCTSkipUnless(demo.waitForExistence(timeout: 10), "a yard is paired: run this test by itself")
        demo.tap()
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))
        return app
    }

    /// A tap on `play`, the player seen to play on, upright and turned, and its
    /// own Close, which finds the row where it stood.
    @MainActor
    private func watch(_ app: XCUIApplication, from play: XCUIElement, named name: String) {
        let stood = play.frame.minY
        play.tap()
        let shut = app.buttons["Close Button"]
        XCTAssertTrue(shut.waitForExistence(timeout: 10), "the player's own Close")
        XCTAssertEqual(app.buttons["Play/Pause"].label, "Pause", "it plays at once")
        let elapsed = app.staticTexts["Elapsed Time"]
        XCTAssertTrue(app.eventually { elapsed.exists && !elapsed.label.hasPrefix("0:00") }, "it plays on")
        shoot("\(name)-upright")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.eventually { app.frame.width > app.frame.height })
        shoot("\(name)-turned")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.eventually { app.frame.width < app.frame.height })
        // The controls go by themselves while the film plays; a tap has them back.
        if !shut.isHittable { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        XCTAssertTrue(app.eventually { shut.isHittable })
        shut.tap()
        XCTAssertTrue(app.eventually { !shut.exists && play.isHittable }, "back at the row")
        XCTAssertEqual(play.frame.minY, stood, accuracy: 2, "the row stands where it did")
    }

    /// The whole screen and not the app's: on a turned phone the app's own
    /// shot is cut to the upright frame.
    @MainActor
    private func shoot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
