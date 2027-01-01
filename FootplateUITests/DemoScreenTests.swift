import XCTest

// Run by hand, outside .yardr/test; attachments record the simulator's appearance.
// On a fresh install with no yard paired, as PairScreenTests wants, and with no
// stand-in edge: the demo answers in the app. From the first screen a person
// with no yard sees, Try a demo opens the demo yard under its banner with no
// permission asked; the yard drawer, opened by the header's burger, counts
// the demo and offers the way out in place of pairing another yard, with the
// Providers entry and the yard's switches in its foot, Shell cards off,
// which a simulator with no screen lock cannot turn on (its row says so and
// the switch stays off), on the first tap in a place visited for the first
// time too; Chat, the first tab, standing on the yardmaster's conversation
// with the crew button's sheet listing the crew;
// a thumb given to the yardmaster's newest letter and taken back;
// the crew's mail, the composer's box (its arrow dim while the field is
// empty, its plus's menu, three pictures picked at once from the library,
// each with its own cross, enabling the arrow on their own, taken back
// one by one, and a letter of three sent with its pictures in their
// tiles),
// a letter sent, a fenced one whose Copy puts its code
// alone on the pasteboard, the one question's card copied and answered
// and the line are walked; and Pair a real yard leaves for the first screen with
// no place of the tabs left, to enter a demo as new, its question open again,
// and leave by the yard drawer. The gate never runs it.
final class DemoScreenTests: XCTestCase {
    @MainActor
    func testTheDemoFromTheFirstScreenAndBack() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A launch that finds another test's demo still open in the
        // app's memory starts there, not at the first screen.
        app.terminate()
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        XCTAssertTrue(app.buttons["Scan"].isHittable)
        XCTAssertTrue(app.buttons["Type the code"].isHittable)
        XCTAssertTrue(demo.isHittable)
        attach(app, "First screen")

        demo.tap()
        let banner = app.staticTexts["Demo yard: the crew, mail and beads are made up, and nothing leaves this phone"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Pair a real yard"].isHittable)
        XCTAssertTrue(app.tabBars.buttons["Chat"].exists)
        XCTAssertFalse(app.tabBars.buttons["Crew"].exists, "the first tab is Chat; the crew is a sheet")
        XCTAssertFalse(app.buttons["Try a demo"].exists)
        // A demo is no pairing: no permission is asked in it.
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2))
        // Chat stands on the yard's coordinator on a first visit, the crew
        // member's name in the header with their state word beside it.
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))
        XCTAssertEqual(app.placeWord.label, "waiting on you")
        XCTAssertTrue(app.descendants(matching: .any)["conversation-field"].waitForExistence(timeout: 10))
        attach(app, "Demo chat")
        // Two thumbs stand under each of the yardmaster's letters: a tap gives
        // one, drawn filled and selected once the yard's event is back, and a
        // second tap takes it back.
        let goods = app.buttons.matching(identifier: "letter-good")
        XCTAssertTrue(goods.firstMatch.waitForExistence(timeout: 10))
        let good = goods.element(boundBy: goods.count - 1)
        XCTAssertEqual(good.label, "Good")
        XCTAssertFalse(good.isSelected)
        XCTAssertTrue(app.buttons.matching(identifier: "letter-not-good").firstMatch.exists)
        good.tap()
        XCTAssertTrue(waitFor { good.isSelected })
        attach(app, "Demo thumb given")
        good.tap()
        XCTAssertTrue(waitFor { !good.isSelected })
        // The crew button's sheet lists the crew; the yard's notices are
        // unread, so the button says there is unread mail in another
        // conversation.
        XCTAssertEqual(app.crewButton.value as? String, "Unread mail in other conversations")
        app.openCrewSheet()
        XCTAssertTrue(app.crewRow("yardmaster").exists)
        XCTAssertTrue(app.crewRow("signalman").exists)
        XCTAssertTrue(app.crewRow("shunter").exists)
        attach(app, "Demo crew sheet")
        app.closeCrewSheetBySwipe()
        XCTAssertTrue(waitFor { !app.crewSheet.exists })

        // The yard drawer: the demo yard, counted as a demo, and the way out,
        // and nothing to pair another yard with, to rename or to forget.
        XCTAssertTrue(app.placeTitle("yardmaster").exists)
        XCTAssertTrue(app.yardLine.label.hasPrefix("demo"))
        app.openDrawer()
        XCTAssertTrue(yardSwitchLeave(app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 demo"].exists)
        XCTAssertFalse(app.buttons["Pair another yard"].exists)
        XCTAssertFalse(app.buttons["Rename this yard"].exists)
        XCTAssertFalse(app.buttons["Forget this yard"].exists)
        attach(app, "Demo yard drawer")
        // The demo's device is its yard's operator, so the foot has the
        // Providers entry and the yard's three switches, Shell cards off, with
        // the app's own sentence. Turning it on takes the phone's unlock: a simulator with no screen lock
        // cannot give it, and the row says so; one that has one asks in the
        // system's own prompt, which the row waits on with the switch still
        // off, and an unlock cancelled (the system cancels it when the app
        // leaves the front) leaves the row as it was, with nothing said.
        let shellCards = app.switches["Shell cards"]
        XCTAssertTrue(shellCards.waitForExistence(timeout: 5))
        XCTAssertEqual(shellCards.value as? String, "0")
        // A query by text takes 128 characters at most: the sentence is longer.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'The yardmaster may ask you to run a shell command'")).firstMatch.exists)
        let noLock = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This phone has no screen lock'")).firstMatch
        let turning = app.staticTexts["Turning on…"]
        shellCards.tapTheSwitch()
        XCTAssertTrue(waitFor { noLock.exists || turning.exists })
        XCTAssertEqual(shellCards.value as? String, "0")
        // The whole screen, the system's prompt with it where there is one.
        let unlocking = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        unlocking.name = "Demo yard drawer, Shell cards: tapped"
        unlocking.lifetime = .keepAlways
        add(unlocking)
        if turning.exists {
            XCUIDevice.shared.press(.home)
            app.activate()
            XCTAssertTrue(shellCards.waitForExistence(timeout: 10))
            XCTAssertTrue(waitFor { !turning.exists })
            XCTAssertFalse(noLock.exists, "a cancelled unlock says nothing")
        }
        XCTAssertEqual(shellCards.value as? String, "0")
        XCTAssertTrue(shellCards.isEnabled)
        // General cards stands on, as a yard starts, and Upgrade notices off,
        // which turns on at once with no unlock.
        XCTAssertEqual(app.switches["General cards"].value as? String, "1")
        let notices = app.switches["Upgrade notices"]
        XCTAssertEqual(notices.value as? String, "0")
        notices.tapTheSwitch()
        XCTAssertTrue(waitFor { notices.value as? String == "1" }, "no unlock stands in front of it")
        attach(app, "Demo yard drawer, Shell cards after the unlock")
        // A swipe that shuts the drawer is no press of the switch it begins
        // on, which runs its own touch beside the panel's: Upgrade notices
        // stands on when the drawer is opened again.
        let thumb = notices.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
        thumb.press(forDuration: 0.05, thenDragTo: thumb.withOffset(CGVector(dx: -220, dy: 0)))
        XCTAssertTrue(waitFor { !self.yardSwitchLeave(app).exists })
        app.openDrawer()
        XCTAssertTrue(notices.waitForExistence(timeout: 5))
        XCTAssertEqual(notices.value as? String, "1", "the swipe that shut the drawer turned the switch")
        // Nor is it a press of a row it begins on: the Providers sheet does
        // not come up as the drawer shuts.
        let providers = app.buttons["Providers"]
        XCTAssertTrue(providers.waitForExistence(timeout: 5))
        let row = providers.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
        row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: -220, dy: 0)))
        XCTAssertTrue(waitFor { !self.yardSwitchLeave(app).exists })
        XCTAssertFalse(app.navigationBars["Providers"].waitForExistence(timeout: 2), "the swipe that shut the drawer pressed Providers")

        // The drawer opens on the first tap in a place visited for the
        // first time too, tapped straight after the tab change.
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(app.placeTitle("Decide").waitForExistence(timeout: 10))
        app.openDrawer()
        XCTAssertTrue(yardSwitchLeave(app).waitForExistence(timeout: 5))
        attach(app, "Demo drawer in first-visited Decide")
        app.closeDrawerBySwipe()
        XCTAssertTrue(waitFor { !self.yardSwitchLeave(app).exists })
        app.tabBars.buttons["Chat"].tap()
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))

        // A letter to the yardmaster appears in the conversation once sent:
        // Chat's root, which no back button leaves.
        let field = app.descendants(matching: .any)["conversation-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        assertTinyDemoPicture(app)
        // The composer is one box: its arrow is dim while the field is
        // empty, and its plus opens the menu that adds a picture (a
        // simulator has no camera, so Photos alone).
        let send = app.buttons["Send"]
        XCTAssertTrue(send.exists)
        XCTAssertFalse(send.isEnabled)
        attach(app, "Demo composer empty")
        app.buttons["Attach a picture"].tap()
        let photos = app.descendants(matching: .any)["Photos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 5))
        attach(app, "Demo composer menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        XCTAssertTrue(waitFor { !photos.exists })
        // The plus's Photos entry picks pictures through the system's
        // picker, several at once (a tap on a photo selects it, Add returns
        // the selection): the field still empty, a thumbnail with its own
        // cross stands for each, and the arrow stands enabled on the
        // pictures alone. Each is taken back by its cross, the last one
        // dims the arrow again, and the flow below stands as before. Run on
        // a simulator whose library holds three photos (`xcrun simctl
        // addmedia` seeds them).
        let removes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove photo'"))
        pickThreePhotos(app, shot: "Demo photo picker with three selected")
        XCTAssertTrue(removes.firstMatch.waitForExistence(timeout: 10), "run on a simulator whose library holds three photos")
        XCTAssertTrue(waitFor { removes.count == 3 })
        // A tile has its cross while its picture is still being prepared.
        XCTAssertTrue(waitFor { send.isEnabled })
        attach(app, "Demo composer with three pictures")
        removes.element(boundBy: 1).tap()
        XCTAssertTrue(waitFor { removes.count == 2 })
        XCTAssertTrue(send.isEnabled)
        attach(app, "Demo composer with two pictures")
        removes.element(boundBy: 0).tap()
        XCTAssertTrue(waitFor { removes.count == 1 })
        removes.element(boundBy: 0).tap()
        XCTAssertTrue(waitFor { removes.count == 0 })
        XCTAssertFalse(send.isEnabled)
        // Three again, sent with words: one letter, its pictures drawn under
        // its words, the composer emptied.
        pickThreePhotos(app)
        XCTAssertTrue(waitFor { removes.count == 3 })
        XCTAssertTrue(waitFor { send.isEnabled })
        field.tap()
        field.typeText("Three from the library")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Three from the library"].waitForExistence(timeout: 10))
        XCTAssertTrue(waitFor { removes.count == 0 })
        let sentPictures = app.images.matching(NSPredicate(format: "label ENDSWITH '.jpg'"))
        XCTAssertTrue(sentPictures.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(waitFor { sentPictures.count == 3 })
        for index in 0..<sentPictures.count {
            let frame = sentPictures.element(boundBy: index).frame
            XCTAssertLessThanOrEqual(frame.height, 101, "a sent picture stands in its tile")
            XCTAssertLessThanOrEqual(frame.width, app.frame.width, "a sent picture stands within the window")
        }
        attach(app, "Demo conversation with a letter of three pictures")
        field.tap()
        field.typeText("Land it today if it is green")
        XCTAssertTrue(send.isEnabled)
        attach(app, "Demo composer with words")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Land it today if it is green"].waitForExistence(timeout: 10))
        attach(app, "Demo conversation")
        // A fenced letter draws its code in a block of its own, and the
        // block's Copy puts the code alone on the pasteboard: pasted into
        // the field it stands without its fences.
        field.tap()
        field.typeText("Run this:\n```\nselect 1;\nselect 2;\n```")
        app.buttons["Send"].tap()
        // Every letter of the thread stands in the tree now, each
        // fenced one with its Copy: the one on the screen serves.
        let copy = app.buttons.matching(NSPredicate(format: "identifier == 'code-copy'"))
            .allElementsBoundByIndex.last { $0.frame.intersects(app.frame) } ?? app.buttons["code-copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        XCTAssertEqual(copy.label, "Copy code")
        attach(app, "Demo conversation with a code block")
        copy.tap()
        XCTAssertEqual(copy.label, "Copied")
        field.press(forDuration: 1.2)
        app.menuItems["Paste"].tap()
        XCTAssertEqual(field.value as? String, "select 1;\nselect 2;")
        attach(app, "Demo code pasted")
        // A hold on a letter's words is the system's (footplate-ios-j9p8):
        // its Copy, of the paragraph held, and no menu of the app's own.
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "select 1;\nselect 2;".count))
        let words = app.staticTexts.matching(NSPredicate(format: "label == 'Run this:'")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        words.press(forDuration: 1.2)
        XCTAssertTrue(app.menuItems["Copy"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.collectionViews.buttons["Copy message"].exists, "no hold menu of the app's")
        attach(app, "Demo system menu over a letter")
        app.menuItems["Copy"].tap()
        field.press(forDuration: 1.2)
        app.menuItems["Paste"].tap()
        XCTAssertEqual(field.value as? String, "Run this:")
        // Under each letter stands its own Copy, which takes the whole of it,
        // fences and all: the newest letter's is the last.
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Run this:".count))
        let copies = app.buttons.matching(identifier: "letter-copy")
        XCTAssertTrue(copies.firstMatch.waitForExistence(timeout: 10))
        let letterCopy = copies.element(boundBy: copies.count - 1)
        XCTAssertEqual(letterCopy.label, "Copy message")
        attach(app, "Demo letter with its copy icon")
        letterCopy.tap()
        XCTAssertEqual(letterCopy.label, "Copied")
        field.press(forDuration: 1.2)
        app.menuItems["Paste"].tap()
        XCTAssertEqual(field.value as? String, "Run this:\n```\nselect 1;\nselect 2;\n```")

        // The same ask opens in Decide from the chat's bead sheet and
        // the Lines card. Neither place answers it; Lines keeps its stack.
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("yd-4k2m")
        app.buttons["Send"].tap()
        let link = app.links["yd-4k2m"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let openAsk = app.buttons["open-card-yd-4k2m-3"]
        XCTAssertTrue(openAsk.waitForExistence(timeout: 10))
        attach(app, "Demo bead sheet with an open ask")
        openAsk.tap()
        XCTAssertTrue(app.navigationBars["Decision"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["decision-ask-line"].label.contains("ask 3"))
        XCTAssertFalse(app.buttons["bead-open-on-line"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Chat"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["bead-open-on-line"].exists, "the sheet closed before opening Decide")
        app.tabBars.buttons["Lines"].tap()
        let waitingBead = app.buttons["bead-id/yd-4k2m"]
        XCTAssertTrue(waitingBead.waitForExistence(timeout: 10))
        waitingBead.tap()
        XCTAssertTrue(openAsk.waitForExistence(timeout: 10))
        attach(app, "Demo Lines bead card with an open ask")
        openAsk.tap()
        XCTAssertTrue(app.navigationBars["Decision"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["decision-ask-line"].label.contains("ask 3"))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["Lines"].tap()
        XCTAssertTrue(openAsk.waitForExistence(timeout: 10), "Lines kept the bead card on its stack")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Their answer to the first letter stopped to ask for a command, which
        // is answered under the words it was writing.
        app.tabBars.buttons["Chat"].tap()
        let allow = app.buttons["live-answer-1"]
        XCTAssertTrue(allow.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        attach(app, "Demo question under the live answer")
        allow.tap()
        XCTAssertTrue(waitFor { !allow.exists })

        // The one question: opened, a pick made, answered and gone from
        // the waiting, kept in sight under the folded Decided row, which
        // opens to the one decided before it. Each of those lines opens its
        // card.
        app.tabBars.buttons["Decide"].tap()
        // Its card among the waiting, not its line once it is decided.
        let question = app.buttons.matching(
            NSPredicate(format: "label CONTAINS 'Land the departures cache' AND NOT label CONTAINS 'answered:'")
        ).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        attach(app, "Demo decide")
        question.tap()
        let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Land it today'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10))
        attach(app, "Demo decision")
        // The card's one Copy, at the right of the line over the question,
        // says that it did.
        let copyCard = app.buttons["decision-copy"]
        XCTAssertEqual(copyCard.label, "Copy card")
        copyCard.tap()
        XCTAssertEqual(copyCard.label, "Copied")
        option.tap()
        app.buttons["Pick"].tap()
        let picked = decidedLine(app, "answered: Land it today")
        XCTAssertTrue(picked.waitForExistence(timeout: 10))
        XCTAssertFalse(question.exists)
        XCTAssertTrue(app.staticTexts["Nothing waits for you."].exists)
        let older = decidedLine(app, "answered: In minutes")
        XCTAssertFalse(older.exists, "the history is folded")
        attach(app, "Demo decide with nothing waiting")
        XCTAssertGreaterThanOrEqual(picked.frame.height, 48)
        picked.tap()
        readAnsweredCard(app, done: "answered: Land it today", picked: "Land it today", other: "After Friday")
        let decided = app.buttons["decide-decided"]
        XCTAssertTrue(decided.waitForExistence(timeout: 10))
        XCTAssertEqual(decided.value as? String, "collapsed")
        decided.tap()
        XCTAssertTrue(older.waitForExistence(timeout: 10))
        XCTAssertTrue(picked.exists)
        XCTAssertEqual(decided.value as? String, "expanded")
        attach(app, "Demo decide with the history open")
        older.tap()
        readAnsweredCard(app, done: "answered: In minutes", picked: "In minutes", other: "In words")
        // Back finds the list as it was left, still open.
        XCTAssertTrue(older.waitForExistence(timeout: 10))
        XCTAssertEqual(decided.value as? String, "expanded")
        // Leaving Decide folds it again, and the last pick goes with it.
        app.tabBars.buttons["Lines"].tap()
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(app.staticTexts["Nothing waits for you."].waitForExistence(timeout: 10))
        XCTAssertEqual(decided.value as? String, "collapsed")
        XCTAssertFalse(picked.exists)

        // The line, and a bead's card with no page to open in a browser.
        app.tabBars.buttons["Lines"].tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'line/'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        attach(app, "Demo lines")
        card.tap()
        let bead = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bead/'")).firstMatch
        XCTAssertTrue(bead.waitForExistence(timeout: 5))
        attach(app, "Demo route map")
        bead.tap()
        XCTAssertTrue(app.buttons["bead-ask"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["bead-open-web"].exists)
        attach(app, "Demo bead")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Out by the banner: the first screen, with no place of the tabs left.
        app.buttons["demo-leave"].tap()
        XCTAssertTrue(app.buttons["Try a demo"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.buttons["Chat"].exists)
        XCTAssertFalse(banner.exists)
        attach(app, "First screen again")

        // The yard drawer's way out leaves as well.
        app.buttons["Try a demo"].tap()
        app.openDrawer()
        XCTAssertTrue(yardSwitchLeave(app).waitForExistence(timeout: 5))
        yardSwitchLeave(app).tap()
        XCTAssertTrue(app.buttons["Try a demo"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.buttons["Chat"].exists)

        // A demo entered again is new: its question is open again.
        app.buttons["Try a demo"].tap()
        XCTAssertTrue(app.tabBars.buttons["Decide"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        app.buttons["demo-leave"].tap()
        XCTAssertTrue(app.buttons["Try a demo"].waitForExistence(timeout: 10))
    }

    /// The demo conversation's tiny board stands in its tile, which is what a
    /// tap or VoiceOver lands on, centred in the reader's window. That it is
    /// drawn at its own size is the window test's to see
    /// (`CrewScreenshotTests`).
    @MainActor
    private func assertTinyDemoPicture(_ app: XCUIApplication) {
        var found: XCUIElement?
        for _ in 0..<20 {
            found = app.images.matching(NSPredicate(format: "label == 'board.png'"))
                .allElementsBoundByIndex.first { $0.frame.intersects(app.frame) }
            if found != nil { break }
            dragToOlder(app)
        }
        guard found != nil else {
            XCTFail("a board.png letter stands near the foot")
            return
        }
        // Centre the picture in the band the reader sees, between
        // the chrome above and the composer below (the letters run
        // under both): a full drag while far, a nudge while near,
        // for the capture below.
        let field = app.descendants(matching: .any)["conversation-field"]
        let top = app.frame.minY + 240
        let bottom = field.frame.minY - 20
        let middle = (top + bottom) / 2
        for _ in 0..<20 {
            guard let near = nearestBoard(app, to: middle) else { break }
            let mid = near.frame.midY
            if mid >= top && mid <= bottom { break }
            let far = abs(mid - middle) > 300
            if mid < middle {
                drag(app, from: far ? 0.3 : 0.5, to: far ? 0.8 : 0.55)
            } else {
                drag(app, from: far ? 0.8 : 0.5, to: far ? 0.3 : 0.45)
            }
        }
        guard let board = nearestBoard(app, to: middle) else {
            XCTFail("a board.png picture stands in the window")
            return
        }
        attach(app, "Demo board.png letter")
        XCTAssertEqual(board.frame.width, 100, accuracy: 1, "the tiny picture's tile is as wide as any")
        XCTAssertEqual(board.frame.height, 100, accuracy: 1, "the tiny picture's tile is as tall as any")

        // A tap opens it full, and a tap shuts it.
        func openedFull() -> Bool {
            app.images.matching(NSPredicate(format: "label == 'board.png'"))
                .allElementsBoundByIndex.contains { $0.frame.width > 300 }
        }
        board.tap()
        XCTAssertTrue(waitFor { openedFull() }, "the tap opens the picture")
        attach(app, "Demo board.png opened")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(waitFor { !openedFull() }, "a tap shuts it")
    }

    /// A line under `Decided`: one button, its question and then `what`.
    @MainActor
    private func decidedLine(_ app: XCUIApplication, _ what: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", what)).firstMatch
    }

    /// The card a decided line opened: it says `done`, has the row `picked`
    /// selected and nothing to answer with, and a tap on the row `other`
    /// changes nothing. Then Back, to the list it came from.
    @MainActor
    private func readAnsweredCard(_ app: XCUIApplication, done: String, picked: String, other: String) {
        XCTAssertTrue(app.navigationBars["Decision"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[done].waitForExistence(timeout: 10))
        let pickedRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", picked)).firstMatch
        let otherRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", other)).firstMatch
        XCTAssertTrue(pickedRow.isSelected, picked)
        XCTAssertFalse(otherRow.isSelected, other)
        XCTAssertFalse(otherRow.isEnabled, other)
        otherRow.tap()
        XCTAssertTrue(pickedRow.isSelected, picked)
        XCTAssertFalse(otherRow.isSelected, other)
        for answer in ["Pick", "Later", "Decline", "decision-ask"] {
            XCTAssertFalse(app.buttons[answer].exists, answer)
        }
        attach(app, "Demo answered card, \(picked)")
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// The yard drawer's way out, apart from the banner's.
    @MainActor
    private func yardSwitchLeave(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == 'Pair a real yard' AND identifier != 'demo-leave'")).firstMatch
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

    /// One drag toward the older letters: from the foot, a drag down
    /// the screen. (A swipe on the app or on the first scroll view
    /// lands on a code block's own sideways scroll and never moves
    /// the conversation.)
    @MainActor
    private func dragToOlder(_ app: XCUIApplication) {
        drag(app, from: 0.3, to: 0.8)
    }

    /// One vertical drag down the middle of the window, from `start`
    /// to `end` in normalized height.
    @MainActor
    private func drag(_ app: XCUIApplication, from start: CGFloat, to end: CGFloat) {
        let begin = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start))
        let finish = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end))
        begin.press(forDuration: 0.05, thenDragTo: finish)
    }

    /// The board.png picture nearest the height `y`, where one
    /// stands in the tree and intersects the window.
    @MainActor
    private func nearestBoard(_ app: XCUIApplication, to y: CGFloat) -> XCUIElement? {
        app.images.matching(NSPredicate(format: "label == 'board.png'"))
            .allElementsBoundByIndex.filter { $0.frame.intersects(app.frame) }
            .min { abs($0.frame.midY - y) < abs($1.frame.midY - y) }
    }

    /// The plus's Photos entry, three photos of the library tapped in the
    /// picker (it numbers them in the order picked: the third cell first, so
    /// the row can be read against the library's own order) and Add. `shot`
    /// names a capture of the picker with its numbers.
    @MainActor
    private func pickThreePhotos(_ app: XCUIApplication, shot: String? = nil) {
        app.buttons["Attach a picture"].tap()
        let photos = app.descendants(matching: .any)["Photos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 5))
        photos.tap()
        let grid = app.scrollViews["photosView_content_scroll_view"]
        XCTAssertTrue(grid.waitForExistence(timeout: 10))
        let cells = grid.images.matching(identifier: "PXGGridLayout-Info")
        XCTAssertGreaterThanOrEqual(cells.count, 3, "run on a simulator whose library holds three photos")
        for index in [2, 0, 1] {
            cells.element(boundBy: index).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        if let shot { attach(app, shot) }
        app.buttons["Add"].tap()
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
