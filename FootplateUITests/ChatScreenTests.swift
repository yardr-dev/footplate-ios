import UIKit
import XCTest

// Run by hand, outside .yardr/test, like every FootplateUITests suite; the
// attachments record the simulator's appearance:
//   .yardr/ui-test ChatScreenTests/testChatStandsOnAConversationAndTheCrewSheetSwitchesIt
//   .yardr/ui-test ChatScreenTests/testAskAboutThisLandsOnChatWithTheDraft
//   .yardr/ui-test ChatScreenTests/testAPictureOnTheClipboardIsPastedFromThePlus
// On a simulator with no yard paired, in the demo, which needs no stand-in.
//
// The first tab is Chat (footplate-ios-ky81): its root is a conversation, the
// yard's coordinator on a first visit, with the crew member's name and state
// in the header and, at the header's end, the crew button alone, which opens the
// crew sheet from the right, with Watch screen first. A row of its list makes
// that conversation Chat's root and shuts the sheet, and the root stays when another tab is visited and
// Chat is come back to. These are the things the models' tests cannot say of
// the real tab view: whether the root's screen is shown again, and its
// letters and field with it, on the tab's return.
final class ChatScreenTests: XCTestCase {

    @MainActor
    func testChatStandsOnAConversationAndTheCrewSheetSwitchesIt() {
        let app = demo()

        // A first visit: the coordinator's conversation, named in the header,
        // with the word of where it stands beside the name, and under the
        // name the yard.
        XCTAssertTrue(app.tabBars.buttons["Chat"].isSelected)
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))
        XCTAssertEqual(app.placeWord.label, "waiting on you")
        XCTAssertTrue(app.yardLine.label.hasPrefix("demo"), app.yardLine.label)
        let field = app.descendants(matching: .any)["conversation-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertEqual(
            app.crewButton.value as? String, "Unread mail in other conversations",
            "the yard's notices are unread, in other conversations than the yardmaster's"
        )
        attach(app, "Chat on a first visit")

        // The crew sheet comes from the right with the crew in it, and a tap
        // on a row makes that conversation Chat's root and shuts the sheet.
        app.openCrewSheet()
        XCTAssertTrue(app.crewRow("yardmaster").exists)
        XCTAssertTrue(app.crewRow("shunter").exists)
        XCTAssertEqual(app.crewSheet.frame.maxX, app.frame.maxX, accuracy: 2, "the panel stands at the right edge")
        XCTAssertLessThan(app.crewSheet.frame.width, app.frame.width, "and leaves the scrim a strip at the left")
        attach(app, "The crew sheet")
        let signalman = app.crewRow("signalman")
        XCTAssertTrue(signalman.waitForExistence(timeout: 5))
        signalman.tap()
        XCTAssertTrue(waitFor { !app.crewSheet.exists }, "a row's tap shuts the sheet")
        XCTAssertTrue(app.placeTitle("signalman").waitForExistence(timeout: 10))
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertFalse(app.placeTitle("yardmaster").exists)
        attach(app, "Chat on the signalman's conversation")

        // Another tab and back: Chat stands where it was.
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(app.placeTitle("Decide").waitForExistence(timeout: 10))
        app.tabBars.buttons["Chat"].tap()
        XCTAssertTrue(app.placeTitle("signalman").waitForExistence(timeout: 10))
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        // A tap on the scrim shuts the sheet, and so does a swipe on the panel
        // toward its edge; neither changes the root.
        app.openCrewSheet()
        app.closeCrewSheetByScrim()
        XCTAssertTrue(waitFor { !app.crewSheet.exists }, "a tap on the scrim shuts the sheet")
        XCTAssertTrue(app.placeTitle("signalman").exists)
        app.openCrewSheet()
        app.closeCrewSheetBySwipe()
        XCTAssertTrue(waitFor { !app.crewSheet.exists }, "a swipe toward the edge shuts the sheet")
        XCTAssertTrue(app.placeTitle("signalman").exists)
        // Nor is it a press of a row it begins on: another crew member's, and
        // Chat stays on the signalman's conversation.
        app.openCrewSheet()
        let shunter = app.crewRow("shunter")
        XCTAssertTrue(shunter.waitForExistence(timeout: 5))
        let row = shunter.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
        row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: 220, dy: 0)))
        XCTAssertTrue(waitFor { !app.crewSheet.exists }, "a swipe toward the edge shuts the sheet")
        XCTAssertFalse(app.placeTitle("shunter").waitForExistence(timeout: 2), "the swipe pressed the shunter's row")
        XCTAssertTrue(app.placeTitle("signalman").exists)
        // Nor of Watch screen, the list's first row: no Screen opens.
        app.openCrewSheet()
        let watch = app.buttons["watch-screen"]
        XCTAssertTrue(watch.waitForExistence(timeout: 5))
        let first = watch.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
        first.press(forDuration: 0.05, thenDragTo: first.withOffset(CGVector(dx: 220, dy: 0)))
        XCTAssertTrue(waitFor { !app.crewSheet.exists }, "a swipe toward the edge shuts the sheet")
        XCTAssertFalse(app.descendants(matching: .any)["pane"].waitForExistence(timeout: 2), "the swipe pressed Watch screen")
        XCTAssertTrue(app.placeTitle("signalman").exists)

        // The yardmaster's row brings the first conversation back.
        app.openConversation("yardmaster")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        attach(app, "Chat on the yardmaster's conversation again")

        // The burger opens the yard drawer over Chat, and a tap on its scrim
        // leaves Chat where it was.
        app.openDrawer()
        XCTAssertTrue(app.staticTexts["Yards"].exists)
        app.closeDrawerByScrim()
        XCTAssertTrue(waitFor { !app.drawer.exists })
        XCTAssertTrue(app.placeTitle("yardmaster").exists)
    }

    /// Ask about this on a decision's card writes to the coordinator on Chat,
    /// the bead's id the first words of the field, where Chat stood on another
    /// crew member's conversation before; the decision stays pushed on Decide.
    @MainActor
    func testAskAboutThisLandsOnChatWithTheDraft() {
        let app = demo()
        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10))
        app.openConversation("signalman")

        app.tabBars.buttons["Decide"].tap()
        let question = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Land the departures cache'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        question.tap()
        let ask = app.buttons["decision-ask"]
        XCTAssertTrue(ask.waitForExistence(timeout: 10))
        ask.tap()

        XCTAssertTrue(app.placeTitle("yardmaster").waitForExistence(timeout: 10), "the coordinator's conversation")
        XCTAssertTrue(app.tabBars.buttons["Chat"].isSelected)
        let field = app.descendants(matching: .any)["conversation-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(waitFor { ((field.value as? String) ?? "").hasPrefix("yd-4k2m ") }, "the draft starts with the bead's id: \(field.value ?? "")")
        // The thread is read with it: the yardmaster's newest letter stands
        // over the field, not the signalman's.
        let newest = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'is with a builder now'")).firstMatch
        XCTAssertTrue(newest.waitForExistence(timeout: 10), "the yardmaster's letters are read")
        XCTAssertFalse(app.staticTexts["The nightly checks passed on every line."].exists)
        attach(app, "Ask about this on Chat")

        // The decision stays pushed for the way back, and its ask stays open.
        app.tabBars.buttons["Decide"].tap()
        XCTAssertTrue(app.buttons["decision-ask"].waitForExistence(timeout: 10))
    }

    /// The plus's Paste picture (footplate-ios-0kb9): there while the
    /// clipboard holds a picture, asked as the menu opens, so one copied while
    /// the app stands in front is offered at the next opening. Its tap puts the
    /// clipboard's pictures in the row, each with its cross. The system asks
    /// whether footplate may paste what another app copied, this runner here:
    /// a no attaches nothing and says nothing.
    @MainActor
    func testAPictureOnTheClipboardIsPastedFromThePlus() {
        UIPasteboard.general.string = "words alone"
        defer { UIPasteboard.general.items = [] }
        let app = demo()
        let plus = app.buttons["Attach a picture"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        let photos = app.buttons["Photos"]
        let paste = app.buttons["Paste picture"]
        plus.tap()
        XCTAssertTrue(photos.waitForExistence(timeout: 5))
        XCTAssertFalse(paste.exists, "words are no picture")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        XCTAssertTrue(waitFor { !photos.exists })

        // The person's no.
        UIPasteboard.general.images = [picture(.systemRed, "1"), picture(.systemBlue, "2")]
        plus.tap()
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "the menu asked as it opened")
        attach(app, "The plus's menu with Paste picture")
        paste.tap()
        answerPaste("Don’t Allow Paste")
        let removes = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove pasted picture'"))
        XCTAssertFalse(removes.firstMatch.waitForExistence(timeout: 3), "nothing is attached")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'cannot read'")).firstMatch.exists, "and nothing is said")

        // Their yes, to a clipboard copied anew.
        UIPasteboard.general.images = [picture(.systemRed, "1"), picture(.systemBlue, "2")]
        plus.tap()
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        answerPaste("Allow Paste")
        XCTAssertTrue(waitFor { removes.count == 2 })
        XCTAssertTrue(app.buttons["Send"].isEnabled)
        attach(app, "The composer with two pasted pictures")
        app.buttons["Remove pasted picture 1.jpg"].tap()
        XCTAssertTrue(waitFor { removes.count == 1 })
        app.buttons["Remove pasted picture 2.jpg"].tap()
        XCTAssertTrue(waitFor { removes.count == 0 })
        XCTAssertFalse(app.buttons["Send"].isEnabled)
    }

    /// The system's paste prompt, answered.
    @MainActor
    private func answerPaste(_ button: String) {
        let answer = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons[button]
        XCTAssertTrue(answer.waitForExistence(timeout: 10), "the system asks whether footplate may paste")
        answer.tap()
    }

    private func picture(_ color: UIColor, _ words: String) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 320, height: 240)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
            words.draw(
                at: CGPoint(x: 120, y: 40),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 140), .foregroundColor: UIColor.white]
            )
        }
    }

    /// The demo yard, from a fresh launch.
    @MainActor
    private func demo() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // A launch that finds the last test's demo still open in the app's
        // memory starts there, not at the first screen.
        app.terminate()
        app.launch()
        let demo = app.buttons["Try a demo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10), "run on a simulator with no yard paired")
        demo.tap()
        XCTAssertTrue(app.tabBars.buttons["Chat"].waitForExistence(timeout: 10))
        return app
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

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
