import XCTest

// Run by hand, outside .yardr/test; attachments record the simulator's appearance.
final class PairScreenTests: XCTestCase {
    @MainActor
    func testPairScreen() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["footplate"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Scan"].isHittable)
        XCTAssertTrue(app.buttons["Type the code"].isHittable)
        // The first screen of a phone with no yard offers the demo.
        XCTAssertTrue(app.buttons["Try a demo"].isHittable)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Pair screen"
        shot.lifetime = .keepAlways
        add(shot)

        // Continue through the same pairing path for its typed-code and
        // sign-in states, keeping the screenshots with this journey.
        XCTAssertTrue(app.buttons["Type the code"].waitForExistence(timeout: 5))
        app.buttons["Type the code"].tap()
        let yard = app.textFields["yard"]
        XCTAssertTrue(yard.waitForExistence(timeout: 5))
        yard.tap()
        yard.typeText("laptop")
        let code = app.textFields["code"]
        code.tap()
        code.typeText("K7QM-2XPD")
        app.buttons["Read"].tap()
        // The typed-code result: the parsed address, yard and code rows.
        XCTAssertTrue(app.staticTexts["K7QM-2XPD"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["laptop"].exists)
        let typed = XCTAttachment(screenshot: app.screenshot())
        typed.name = "Typed code"
        typed.lifetime = .keepAlways
        add(typed)

        // A code typed for another account's yard says, before Pair, that it
        // came through the yard's web page; the account's own yard's, read
        // above, says nothing. The member's is the one paired below. A
        // string subscript holds 128 characters at most, which the sentence
        // exceeds, so it is matched on its label by a predicate.
        let pageLine = app.staticTexts.matching(NSPredicate(
            format: "label == %@",
            "This code came through the yard's web page, which the edge carries, so the edge could read it. The pairing is as private as that page."
        )).firstMatch
        XCTAssertFalse(pageLine.exists)
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Type the code"].waitForExistence(timeout: 5))
        app.buttons["Type the code"].tap()
        let member = app.textFields["yard"]
        XCTAssertTrue(member.waitForExistence(timeout: 5))
        member.tap()
        member.typeText("alice/lab")
        let memberCode = app.textFields["code"]
        memberCode.tap()
        memberCode.typeText("R2VH-6NQD")
        app.buttons["Read"].tap()
        XCTAssertTrue(app.staticTexts["R2VH-6NQD"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["alice/lab"].exists)
        XCTAssertTrue(pageLine.exists)
        let memberShot = XCTAttachment(screenshot: app.screenshot())
        memberShot.name = "Typed member code"
        memberShot.lifetime = .keepAlways
        add(memberShot)
        // Pair with no session kept asks to sign in first.
        app.buttons["Pair"].tap()
        XCTAssertTrue(app.staticTexts["Sign in"].waitForExistence(timeout: 5))
        let signIn = XCTAttachment(screenshot: app.screenshot())
        signIn.name = "Sign in screen"
        signIn.lifetime = .keepAlways
        add(signIn)
    }
}
