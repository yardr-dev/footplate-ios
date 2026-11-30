@testable import Footplate
import XCTest

// Registering for wakes (design 8787 section 3.2) against the fake
// edge: each edge yard by a fresh voucher asked inside its channel
// (design 2026-11-05 3.3), on rotation and on launch, never for a
// yard of its own, and undone as a yard is forgotten. Where the
// system does not let footplate notify, nothing is registered and a
// launch undoes the rows an earlier one made. A yard paired
// plainly has no voucher to give, and the router refuses its token:
// no row stands for it. A row once made stands: a publish of the
// records that pairs no yard sends nothing.
@MainActor
final class PushRegisterTests: XCTestCase {
    private let fake = FakeYard()
    private var records: Records!
    private var registrar: PushRegistrar!
    private var secret: MemoryShelf!
    /// What the app does with each publish of the records (the
    /// observer in FootplateApp): the registrar is told the yards
    /// changed, on a task of its own. The tasks are kept, to be waited on.
    private var told: [Task<Void, Never>] = []
    /// Whether the system lets footplate notify, as the observer reads
    /// it at each publish (`canNotify`).
    private var allowed = true

    override func setUp() async throws {
        try await super.setUp()
        records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        records.keepSession(account: fake.email, session: fake.session())
        secret = MemoryShelf()
        registrar = PushRegistrar(edge: try fake.edge(), records: records, secret: secret)
    }

    /// A yard kept sealed, as the pairer keeps one from a QR with
    /// a channel key: its device key made here and pinned at the
    /// fake yard, its yard key the fake's.
    private func sealed(_ name: String, _ yard: String, _ user: String, _ device: String) -> PairedYard {
        let key = try! makeDeviceKey()
        fake.pin(yardName: name, devicePublic: channelPublicString(key.devicePublic))
        return PairedYard(
            name: name, yard: yard, user: user, device: device, token: fake.token(yardName: name),
            channelPrivate: key.devicePrivate,
            yardChannelPublic: try! parseChannelPublic(fake.channelPublic(yardName: name)),
            sealedHow: "paired"
        )
    }

    private func pairLaptop() {
        records.keepYard(sealed("laptop", "laptop", "jo", "pixel"))
    }

    private func pairHome() {
        records.keepYard(sealed("", "south", "jo", "phone"))
    }

    /// A pairing of alice's yard, with a device token of its own.
    private func lab() -> PairedYard {
        sealed("alice/lab", "lab", "joe", "phone")
    }

    private func registerRequests() -> [RecordedRequest] {
        fake.allRequests.filter { $0.path == "/user/push/register" }
    }

    /// The yard each register call was for, in order: its name at the
    /// edge, empty for the account's own.
    private func registeredYards() -> [String] {
        registerRequests().map { $0.header("X-Edge-Yard") ?? "" }
    }

    /// The yard each unregister call was for, in order, named as above.
    private func unregisteredYards() -> [String] {
        fake.allRequests.filter { $0.path == "/user/push/unregister" }.map { $0.header("X-Edge-Yard") ?? "" }
    }

    private func wireTheObserver() {
        let registrar = self.registrar!
        _ = records.observe { [weak self] _ in
            // What the system says as the records are published, where
            // the app asks it on the task it starts: the same answer,
            // held still against the order the tasks run in.
            let allowed = self?.allowed ?? true
            self?.told.append(Task { await registrar.yardsChanged(allowed: allowed) })
        }
    }

    /// Waits for the registrar to be through with what the publishes told it.
    private func settle() async {
        for task in told { await task.value }
        told.removeAll()
    }

    func testATokenRegistersEveryEdgeYardThroughTheEdge() async throws {
        pairLaptop()
        pairHome()
        await registrar.tokenReceived("apns-token-1")
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: "laptop"))
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: ""))
        // Each call went through the edge as a device call, with the
        // platform and token in its body alone.
        let registers = registerRequests()
        XCTAssertEqual(2, registers.count)
        for request in registers {
            XCTAssertEqual("POST", request.method)
            XCTAssertEqual(fake.allRequests.first { $0.path == "/user/push/register" }?.header("X-Edge-Token"), request.header("X-Edge-Token"))
            assertBody(request, #"{"platform":"apns","token":"apns-token-1"}"#)
            XCTAssertTrue(request.header("Authorization")?.hasPrefix("Bearer yardr-voucher-") == true)
        }
        // The token is kept on the secret shelf, beside no other.
        XCTAssertEqual("apns-token-1", secret.map["push-token"])
    }

    func testTheSameTokenAgainRegistersNothingAndARotationRegistersWithoutPairing() async throws {
        pairLaptop()
        pairHome()
        await registrar.tokenReceived("apns-token-1")
        let afterFirst = fake.requestCount
        await registrar.tokenReceived("apns-token-1")
        XCTAssertEqual(afterFirst, fake.requestCount, "the row stands")
        // A rotation is no row's token: every yard is told it.
        await registrar.tokenReceived("apns-token-2")
        XCTAssertEqual("apns-token-2", fake.pushToken(yardName: "laptop"))
        XCTAssertEqual("apns-token-2", fake.pushToken(yardName: ""))
        XCTAssertEqual(["laptop", "", "laptop", ""], registeredYards())
        // Nothing paired: no /user/pair was sent for the rotation.
        XCTAssertTrue(fake.allRequests.allSatisfy { $0.path != "/user/pair" }, "\(fake.allRequests.map(\.path))")
    }

    func testEveryLaunchRegistersAgainWhereTheSystemAllowsAndUndoesTheRowsWhereItDoesNot() async throws {
        pairLaptop()
        pairHome()
        // No token was ever given, so no row can stand at the relay: a
        // launch where the system does not allow asks it nothing.
        await registrar.launch(allowed: false)
        XCTAssertTrue(fake.allRequests.isEmpty, "\(fake.allRequests.map(\.path))")

        await registrar.tokenReceived("apns-token-1")
        // The relay's store is the router's alone; a launch tells it
        // again, as a restored relay holds no row: every yard's, though
        // the rows this run made stand in its memory.
        let before = registerRequests().count
        await registrar.launch(allowed: true)
        XCTAssertEqual(before + 2, registerRequests().count)
        XCTAssertEqual(["laptop", "", "laptop", ""], registeredYards())

        // Notifications switched off, and the app launched again: a push
        // alerts no one, so nothing is registered, and every yard's row
        // is undone, though this run remembers none of them.
        await registrar.launch(allowed: false)
        XCTAssertNil(fake.pushToken(yardName: "laptop"))
        XCTAssertNil(fake.pushToken(yardName: ""))
        XCTAssertEqual(["laptop", "", "laptop", ""], registeredYards(), "nothing was registered")
        XCTAssertEqual(["laptop", ""], unregisteredYards())

        // The token stays on the shelf, and switched on again, the next
        // launch registers both anew.
        XCTAssertEqual("apns-token-1", secret.map["push-token"])
        await registrar.launch(allowed: true)
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: "laptop"))
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: ""))
        XCTAssertEqual(["laptop", "", "laptop", "", "laptop", ""], registeredYards())
        XCTAssertEqual(["laptop", ""], unregisteredYards(), "and none undone")
    }

    func testPickingAYardSendsNoRegistrationAndPairingAYardSendsOneForIt() async throws {
        wireTheObserver()
        pairLaptop()
        pairHome()
        // Paired before any token: the publishes find nothing to send.
        await settle()
        await registrar.tokenReceived("apns-token-1")
        XCTAssertEqual(["laptop", ""], registeredYards())

        // A pick publishes the records, and so does keeping a session
        // again: the rows stand, and nothing goes to the relay.
        records.select("laptop")
        records.select("")
        records.keepSession(account: fake.email, session: fake.session())
        await settle()
        XCTAssertEqual(["laptop", ""], registeredYards())

        // A third yard is kept as the pairing keeps it, twice, the
        // second while the first call may be in flight: one call, for it.
        let lab = lab()
        records.keepYard(lab)
        records.keepYard(lab)
        await settle()
        XCTAssertEqual(["laptop", "", "alice/lab"], registeredYards())
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: "alice/lab"))

        // And a pick among three still sends nothing.
        records.select("alice/lab")
        await settle()
        XCTAssertEqual(["laptop", "", "alice/lab"], registeredYards())

        // Notifications switched off while the app runs: the next change
        // undoes the three rows this run made, and registers nothing.
        allowed = false
        records.select("laptop")
        await settle()
        XCTAssertEqual(["laptop", "", "alice/lab"], unregisteredYards())
        for name in ["laptop", "", "alice/lab"] {
            XCTAssertNil(fake.pushToken(yardName: name), "the row of \"\(name)\" is undone")
        }
        XCTAssertEqual(["laptop", "", "alice/lab"], registeredYards())

        // A yard paired meanwhile is not registered, and has no row to
        // undo: the third is paired again as a new device, the fake
        // yard having no fourth. A pick after it sends nothing either,
        // the rows being undone.
        let again = self.lab()
        records.keepYard(again)
        records.keepYard(again)
        records.select("alice/lab")
        await settle()
        XCTAssertEqual(["laptop", "", "alice/lab"], registeredYards(), "none was made for it")
        XCTAssertEqual(["laptop", "", "alice/lab"], unregisteredYards(), "and none undone")

        // Switched on again, the next change registers all three.
        allowed = true
        records.select("laptop")
        await settle()
        XCTAssertEqual(["laptop", "", "alice/lab", "laptop", "", "alice/lab"], registeredYards())
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: "alice/lab"))
    }

    func testAYardForgottenAndPairedAgainIsRegisteredAnew() async throws {
        wireTheObserver()
        let laptop = sealed("laptop", "laptop", "jo", "pixel")
        records.keepYard(laptop)
        await settle()
        await registrar.tokenReceived("apns-token-1")
        XCTAssertEqual(["laptop"], registeredYards())

        // Forgotten as the pairer forgets it: the row undone while the
        // credentials stand, then the record deleted. Nothing is
        // registered by that, and nothing of the row is remembered:
        // the very same record kept again is told the token.
        await registrar.unregister(yard: laptop)
        records.forgetYard("laptop")
        await settle()
        XCTAssertNil(fake.pushToken(yardName: "laptop"))
        XCTAssertEqual(["laptop"], registeredYards())
        records.keepYard(laptop)
        await settle()
        XCTAssertEqual(["laptop", "laptop"], registeredYards())
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: "laptop"))

        // Paired again with no forgetting between, as the pairer lets a
        // yard be: a new device, which has no row of its own yet.
        pairLaptop()
        await settle()
        XCTAssertEqual(["laptop", "laptop", "laptop"], registeredYards())
        // The device token itself never stands in the call: the
        // yard's voucher does, asked inside the channel each time.
        XCTAssertTrue(registerRequests().last?.header("Authorization")?.hasPrefix("Bearer yardr-voucher-") == true)
        XCTAssertTrue(fake.allRequests.filter { $0.path == "/user/push/register" }.allSatisfy { !($0.header("Authorization") ?? "").contains(records.kept.yards[0].token) })
    }

    func testARefusedRegistrationIsTriedAgainAtTheNextChange() async throws {
        wireTheObserver()
        fake.nextFor(yard: "laptop", path: "/user/push/register", FakeResponse(status: 500, text: "try again\n"))
        pairLaptop()
        pairHome()
        await settle()
        await registrar.tokenReceived("apns-token-1")
        // The laptop's call was refused and left no row; the other
        // landed.
        XCTAssertNil(fake.pushToken(yardName: "laptop"))
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: ""))
        XCTAssertEqual(["laptop", ""], registeredYards())

        // The next change that is no pairing tries the laptop again,
        // and only it.
        records.select("laptop")
        await settle()
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: "laptop"))
        XCTAssertEqual(["laptop", "", "laptop"], registeredYards())
    }

    func testAYardOfItsOwnIsNeverRegistered() async throws {
        records.keepYard(PairedYard(
            name: "yard.example.net", yard: "south", user: "jo", device: "phone",
            token: "yardr-dev-south-9", origin: "https://yard.example.net"
        ))
        await registrar.tokenReceived("apns-token-1")
        XCTAssertTrue(fake.allRequests.isEmpty, "no router stands in front of it")
    }

    func testForgettingAYardUndoesItsRowWhileItsCredentialsStand() async throws {
        pairLaptop()
        await registrar.tokenReceived("apns-token-1")
        XCTAssertEqual("apns-token-1", fake.pushToken(yardName: "laptop"))
        let laptop = records.kept.yards[0]
        await registrar.unregister(yard: laptop)
        XCTAssertNil(fake.pushToken(yardName: "laptop"))
        let last = fake.allRequests.last
        XCTAssertEqual("/user/push/unregister", last?.path)
        XCTAssertEqual("POST", last?.method)
    }

    func testAYardPairedPlainlyIsNotRegisteredBeforeMigration() async throws {
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: fake.token(yardName: "laptop")))
        await registrar.tokenReceived("apns-token-1")
        // A plain yard cannot issue a voucher, so no registration is
        // attempted and its device token never reaches the router.
        XCTAssertNil(fake.pushToken(yardName: "laptop"))
        XCTAssertTrue(registerRequests().isEmpty)
    }

    func testTheTokenIsHexAsTheSystemGivesIt() {
        XCTAssertEqual("00ff10", apnsTokenHex(Data([0x00, 0xff, 0x10])))
        XCTAssertEqual("", apnsTokenHex(Data()))
    }
}
