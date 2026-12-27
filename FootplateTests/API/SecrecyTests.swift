@testable import Footplate
import XCTest

// Nothing of the API group that holds a token prints it, and no
// error's message or description holds a token or the password
// (design 3.2).

final class SecrecyTests: XCTestCase {
    private let fake = FakeYard()

    func testNoErrorAndNoDescriptionHoldsATokenOrThePassword() async throws {
        let edge = try fake.edge()
        let signedIn = try await edge.signIn(email: fake.email, password: fake.password)
        let session = signedIn.session
        let paired = try await edge.pair(code: "M4TR-9KWE", session: session, yard: "laptop")
        let yard = try edge.yard(device: paired.token, session: session, name: "laptop")
        let secrets = [session, paired.token, fake.password]

        var said: [String] = [
            String(describing: signedIn),
            String(describing: paired),
            String(describing: yard),
            String(describing: try edge.yardDirect(device: paired.token)),
        ]
        // Every error, as the fake makes it with the tokens in the
        // request.
        let refusals: [FakeResponse] = [
            .signedOut(), .notLetIn(), .noDevice(), .away(), .busy(), .notReady(),
            .badGateway(), .edgeDown(), .slow(),
            .json(200, #"{"error": {"code": "error", "message": "no"}}"#),
            .json(200, "not json"),
        ]
        for response in refusals {
            fake.next("/user/call/Head", response)
            let error = await raisedApiError { _ = try await yard.head() }
            said.append(String(describing: error))
            said.append(error.message)
        }
        fake.next("/user/events", .streamsFull())
        let streamError = await raisedApiError {
            for try await _ in yard.events(after: 0) {}
        }
        said.append(String(describing: streamError))
        said.append(streamError.message)
        let signInError = await raisedApiError {
            _ = try await edge.signIn(email: self.fake.email, password: self.fake.password + "x")
        }
        said.append(String(describing: signInError))
        said.append(signInError.message)
        let pairError = await raisedApiError {
            _ = try await edge.pair(code: "AAAA-BBBB", session: session, yard: "laptop")
        }
        said.append(String(describing: pairError))
        said.append(pairError.message)
        // And a typed code's run: its refusals name no token either.
        let device = try makeDeviceKey()
        let runError = await raisedApiError {
            _ = try await edge.pairPAKE(code: "AAAA-BBBB", session: session, yard: "laptop", devicePrivate: device.devicePrivate)
        }
        said.append(String(describing: runError))
        said.append(runError.message)
        fake.next("/user/pair", FakeResponse(status: 400, text: "Bad Request\n"))
        let noRunError = await raisedApiError {
            _ = try await edge.pairPAKE(code: "M4TR-9KWE", session: session, yard: "laptop", devicePrivate: device.devicePrivate)
        }
        said.append(String(describing: noRunError))
        said.append(noRunError.message)
        // A token refused before any request names no value either.
        let yardError = await raised(InvalidValueError.self) {
            _ = try await edge.yard(device: paired.token + "\n", session: session).head()
        }
        said.append(String(describing: yardError))
        let logoutError = await raised(InvalidValueError.self) {
            try await edge.logout(session: session + " x")
        }
        said.append(String(describing: logoutError))
        // And the errors made without a request.
        let made: [ApiError] = [
            .notSignedIn, .notLetIn, .noDevice, .nameKept(title: "x"), .away,
            .busy(retryAfter: .seconds(5)), .notReady(why: "x"), .edgeDown(why: "x"), .slow,
            .refused(code: "c", message: "m"), .down(why: "x"), .protocol(what: "x"),
        ]
        for error in made {
            said.append(String(describing: error))
            said.append(error.message)
        }
        try await edge.logout(session: session)
        let afterLogout = await raisedApiError { _ = try await yard.head() }
        said.append(String(describing: afterLogout))
        said.append(afterLogout.message)
        let secondLogout = await raisedApiError { try await edge.logout(session: session) }
        said.append(String(describing: secondLogout))
        said.append(secondLogout.message)

        for text in said {
            for secret in secrets {
                XCTAssertFalse(text.contains(secret), "\(text) holds a secret")
            }
        }
    }

    // The pairing an approval answers is the call's return alone and the
    // yard reads it back to no one: nothing of ours prints its code or its
    // QR, whether it is described, shown for debugging or dumped.
    func testAnApprovalsPairingIsInNoDescriptionDebugTextOrDump() {
        let pairing = Pairing(
            user: "jo", device: "watch", code: "K7QM-2XPD", address: "https://mac.example.net",
            expires: Date(timeIntervalSince1970: 4_000_000_000), qr: "https://mac.example.net#K7QM-2XPD"
        )
        var said = [String(describing: pairing), String(reflecting: pairing), "\(pairing)", "\(Optional(pairing) as Any)"]
        var dumped = ""
        dump(pairing, to: &dumped)
        said.append(dumped)
        said.append(String(describing: PairingScreen(user: "jo", device: "watch", phase: .showing(pairing))))
        said.append(String(reflecting: [pairing]))
        // What an approval answers holds it beside what its follow-ons did,
        // and prints it no more than it is printed alone.
        let approved = Approved(pairing: pairing, follows: FollowsRan(ran: 1, wait: [33], refused: "ask 33 is stale"))
        said.append(contentsOf: [String(describing: approved), String(reflecting: approved), "\(approved)", "\(Optional(approved) as Any)"])
        var dumpedApproval = ""
        dump(approved, to: &dumpedApproval)
        said.append(dumpedApproval)
        for text in said {
            XCTAssertFalse(text.contains("K7QM"), "\(text) holds the code")
            XCTAssertFalse(text.contains("2XPD"), "\(text) holds the code")
            XCTAssertFalse(text.contains("mac.example.net#"), "\(text) holds the QR")
        }
        XCTAssertTrue(String(describing: pairing).contains("jo"), "the screen's own names stay")
    }

    // A code card's value is the call's return alone: nothing of ours prints
    // it, and no error of the call holds it, the answer that is not what
    // docs/api.md says among them.
    func testACodeCardsValueIsInNoDescriptionDebugTextDumpOrErrorOfTheCall() async throws {
        let code = LoginCode(value: "https://p-7.example.net/K7QM-2XPD")
        var said = [String(describing: code), String(reflecting: code), "\(code)", "\(Optional(code) as Any)"]
        var dumped = ""
        dump(code, to: &dumped)
        said.append(dumped)
        said.append(String(describing: ShownCode.value(code)))
        said.append(String(reflecting: [ShownCode.value(code)]))
        var dumpedShown = ""
        dump(ShownCode.value(code), to: &dumpedShown)
        said.append(dumpedShown)

        let session = fake.session()
        let yard = try fake.edge().yard(device: fake.token(yardName: "laptop"), session: session, name: "laptop")
        fake.next("/user/call/LoginCode", .json(200, #"{"result": {"code": "K7QM-2XPD"}}"#))
        let answered = try await yard.loginCode(bead: "yd-code", ask: 41, actor: "jo")
        XCTAssertEqual(answered.value, "K7QM-2XPD")
        said.append(String(describing: answered))
        // Each answer that holds no code is the protocol's failure, the value
        // beside it or not; a refusal is the yard's sentence alone.
        let unread = [
            #"{}"#,
            #"{"result": {}}"#,
            #"{"result": {"code": ""}}"#,
            #"{"result": {"code": "  \n"}, "value": "K7QM-2XPD"}"#,
            #"{"result": {"code": 7, "url": "K7QM-2XPD"}}"#,
            "not json K7QM-2XPD",
        ]
        for body in unread {
            fake.next("/user/call/LoginCode", .json(200, body))
            let error = await raisedApiError { _ = try await yard.loginCode(bead: "yd-code", ask: 41, actor: "jo") }
            XCTAssertEqual(error.caseName, "Protocol", body)
            said.append(String(describing: error))
            said.append(error.message)
        }
        fake.next("/user/call/LoginCode", .json(200, #"{"error": {"code": "error", "message": "no"}, "result": {"code": "K7QM-2XPD"}}"#))
        let refused = await raisedApiError { _ = try await yard.loginCode(bead: "yd-code", ask: 41, actor: "jo") }
        XCTAssertEqual(refused, .refused(code: "error", message: "no"))
        said.append(String(describing: refused))

        for text in said {
            XCTAssertFalse(text.contains("K7QM"), "\(text) holds the value")
            XCTAssertFalse(text.contains("2XPD"), "\(text) holds the value")
        }
    }

    // An outside link's address: nothing of ours prints it, of the link made or
    // of a listed one, and no error of the two calls that answer it holds it,
    // the answers that are not what docs/api.md says among them.
    func testAnOutsideLinksAddressIsInNoDescriptionDebugTextDumpOrErrorOfTheCall() async throws {
        let address = "https://s-41.preview.example.net/Zk3vQ9x_7hTnP2mWc4aLr8dEs5jYg1oUqB6fNi0XkCe"
        let link = OutsideLink(id: "3f9a1c02", page: "yd-report", by: "jo", address: address)
        let made = MadeOutsideLink(link: link, address: address)
        var said = [String(describing: made), String(reflecting: made), "\(made)", "\(Optional(made) as Any)", String(reflecting: [made])]
        said += [String(describing: link), String(reflecting: link), "\(link)", "\(Optional(link) as Any)", String(reflecting: [link])]
        var dumped = ""
        dump(made, to: &dumped)
        dump([link], to: &dumped)
        said.append(dumped)

        let session = fake.session()
        let yard = try fake.edge().yard(device: fake.token(yardName: "laptop"), session: session, name: "laptop")
        func make() async throws -> MadeOutsideLink {
            try await yard.makePageLink(page: "yd-report", version: 0, days: 7, actor: "jo")
        }
        fake.next("/user/call/MakePageLink", .json(200, #"{"result": {"id": "3f9a1c02", "address": "\#(address)"}}"#))
        let answered = try await make()
        XCTAssertEqual(answered.address, address)
        said.append(String(describing: answered))
        // Each answer that holds no address is the protocol's failure, the
        // address beside it or not; a refusal is the yard's sentence alone.
        let unread = [
            #"{}"#,
            #"{"result": {}}"#,
            #"{"result": {"address": ""}}"#,
            #"{"result": {"address": "  \n"}, "url": "\#(address)"}"#,
            #"{"result": {"address": 7, "url": "\#(address)"}}"#,
            #"{"result": ["\#(address)"]}"#,
            "not json \(address)",
        ]
        for body in unread {
            fake.next("/user/call/MakePageLink", .json(200, body))
            let error = await raisedApiError { _ = try await make() }
            XCTAssertEqual(error.caseName, "Protocol", body)
            said.append(String(describing: error))
            said.append(error.message)
        }
        fake.next("/user/call/MakePageLink",
                  .json(200, #"{"error": {"code": "error", "message": "no"}, "result": {"address": "\#(address)"}}"#))
        let refused = await raisedApiError { _ = try await make() }
        XCTAssertEqual(refused, .refused(code: "error", message: "no"))
        said.append(String(describing: refused))

        // The list tells the addresses too.
        func list() async throws -> [OutsideLink] {
            try await yard.linksOfPage(page: "yd-report", actor: "jo")
        }
        fake.next("/user/call/LinksOfPage", .json(200, #"{"result": [{"id": "3f9a1c02", "address": "\#(address)"}]}"#))
        let listed = try await list()
        XCTAssertEqual(listed.first?.address, address)
        said.append(String(describing: listed))
        // An answer that is no list of links is the protocol's failure, the
        // address in it or not.
        let noList = [
            #"{"result": {"address": "\#(address)"}}"#,
            #"{"result": ["\#(address)"]}"#,
            #"{"result": "\#(address)"}"#,
            "not json \(address)",
        ]
        for body in noList {
            fake.next("/user/call/LinksOfPage", .json(200, body))
            let error = await raisedApiError { _ = try await list() }
            XCTAssertEqual(error.caseName, "Protocol", body)
            said.append(String(describing: error))
            said.append(error.message)
        }
        fake.next("/user/call/LinksOfPage",
                  .json(200, #"{"error": {"code": "error", "message": "no"}, "result": [{"address": "\#(address)"}]}"#))
        let unlisted = await raisedApiError { _ = try await list() }
        XCTAssertEqual(unlisted, .refused(code: "error", message: "no"))
        said.append(String(describing: unlisted))

        for text in said {
            XCTAssertFalse(text.contains("Zk3vQ9x"), "\(text) holds the address")
            XCTAssertFalse(text.contains("preview.example"), "\(text) holds the address")
        }
    }

    func testTheAppsTransportKeepsNoCacheAndNoCookies() {
        let configuration = URLSessionTransport.configuration()
        XCTAssertNil(configuration.urlCache)
        XCTAssertEqual(configuration.requestCachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertNil(configuration.httpCookieStorage)
        XCTAssertFalse(configuration.httpShouldSetCookies)
        XCTAssertEqual(configuration.httpCookieAcceptPolicy, .never)
        XCTAssertNil(configuration.urlCredentialStorage)
    }
}
