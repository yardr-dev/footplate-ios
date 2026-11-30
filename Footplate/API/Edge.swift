import Foundation

// One origin every request through it goes to (design 3.2): the edge
// the app was built for, with Kratos's sign-in, logout and session
// identity lookup, the pairing, and through
// `yard(device:session:name:)` every /user/* call and the stream; or a
// yard of its own, at the address typed, with `pairDirect` and
// `yardDirect` and no edge's headers. Nothing scanned changes it, and
// no redirect is followed, so the password and the tokens reach this
// origin alone.

let clientHeaderName = "X-Yardr-Client"
let edgeTokenHeader = "X-Edge-Token"
let edgeYardHeader = "X-Edge-Yard"
let edgeRefusalHeader = "X-Edge-Refusal"
let jsonContentType = "application/json"

/// An answer read whole: its status, the headers 3.1 reads, its body.
struct Answer: Sendable {
    let status: Int
    let edgeRefusal: String?
    let retryAfter: String?
    let data: Data

    var body: String {
        String(data: data, encoding: .utf8) ?? ""
    }

    init(status: Int, head: HTTPHead, data: Data) {
        self.status = status
        self.edgeRefusal = head.header(edgeRefusalHeader)
        self.retryAfter = head.header("Retry-After")
        self.data = data
    }
}

func jsonBody(_ object: [String: Any]) throws -> Data {
    do {
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    } catch {
        throw ApiError.protocol(what: "a request that cannot be written")
    }
}

/// A value in base64url without padding, as the channel's
/// writings travel (a handshake message in a pair call's body, a
/// call id in its header).
func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

/// What `base64URL` wrote, read back; nil for words it did not.
func dataFromBase64URL(_ text: String) -> Data? {
    var base64 = text.replacingOccurrences(of: "-", with: "+")
        .replacingOccurrences(of: "_", with: "/")
    while base64.count % 4 != 0 { base64 += "=" }
    guard let data = Data(base64Encoded: base64),
          base64URL(data) == text else { return nil }
    return data
}

/// A JSON value of any shape, read losslessly: `JSONSerialization`
/// strips exactly one leading U+FEFF of a string value, where
/// `JSONDecoder` keeps every scalar, so the front door decodes
/// through this. The order is `JSONValue`'s: null reads as `NSNull`,
/// never omitted, and Int before Double keeps whole numbers whole
/// for `resultData`'s re-serialize to the typed decode.
private struct AnyDecodable: Decodable {
    var value: Any

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = NSNull()
        } else if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyDecodable].self) {
            value = array.map(\.value)
        } else if let object = try? container.decode([String: AnyDecodable].self) {
            value = object.mapValues(\.value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "a JSON value of no shape")
        }
    }
}

func jsonObject(_ body: String) -> [String: Any]? {
    guard let data = body.data(using: .utf8),
          let decoded = try? JSONDecoder().decode([String: AnyDecodable].self, from: data) else {
        return nil
    }
    return decoded.mapValues(\.value)
}

final class Edge: Sendable {
    let base: URL
    /// The origin, as `https://host[:port]`, for a sentence.
    let origin: String
    let transport: any HTTPTransport
    /// The `X-Yardr-Client` value on every request.
    let client: String

    init(origin: String, transport: any HTTPTransport, version: String? = nil) throws {
        base = try originURL(origin)
        var text = base.absoluteString
        if text.hasSuffix("/") { text.removeLast() }
        self.origin = text
        self.transport = transport
        let resolved = version
            ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            ?? "0"
        client = "footplate-ios/\(resolved)"
    }

    /// The app's edge: the one place an origin is built from, read from
    /// the built `EDGE_URL`. No other code builds a URL from an origin.
    static func live(transport: any HTTPTransport = URLSessionTransport()) throws -> Edge {
        let origin = (Bundle.main.object(forInfoDictionaryKey: "EDGE_URL") as? String) ?? "https://my.yardr.dev"
        return try Edge(origin: origin, transport: transport)
    }

    /// Signs the account in with Kratos's API flow for native clients:
    /// one flow is opened, and the password method answers it. A flow
    /// the edge forgot meanwhile (410) is opened once more; one
    /// forgotten twice is said, not tried a third time. The password is
    /// in the request's body and in nothing else: no error, no log, no
    /// field kept.
    func signIn(email: String, password: String) async throws -> SignedIn {
        let flow = try await loginFlow()
        do {
            return try await submitLogin(flow: flow, email: email, password: password)
        } catch is ExpiredFlow {
            do {
                return try await submitLogin(flow: try await loginFlow(), email: email, password: password)
            } catch is ExpiredFlow {
                throw ApiError.refused(
                    code: "bad_sign_in",
                    message: "The sign-in expired before it was sent. Sign in again."
                )
            }
        }
    }

    /// Ends the session at Kratos: the token is no longer known to the
    /// edge, and every call carrying it is refused from then on. A token
    /// Kratos did not know is ended already (`.notSignedIn`), told by the
    /// shape of its 403 and not by Ory's words, which Ory may reword.
    func logout(session: String) async throws {
        try requireToken(session)
        var request = makeRequest(path: "/kratos/self-service/logout/api")
        request.httpMethod = "DELETE"
        request.setValue(jsonContentType, forHTTPHeaderField: "Accept")
        request.setValue(jsonContentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = try jsonBody(["session_token": session])
        let answer = try await exchange(request)
        if answer.status == 204 { return }
        // Kratos's own 403 for a session token it does not know (footplate-ios-1ta7).
        if answer.status == 403, answer.edgeRefusal == nil, case .yard = bodyShape(answer.body) {
            throw ApiError.notSignedIn
        }
        throw edgeOr(answer) {
            // The cause alone: the callers lead with "The edge did not end
            // the session" (`sessionNotEnded`), so a lead-in here would be
            // read twice.
            ApiError.refused(code: "no_logout", message: "status \(answer.status).")
        }
    }

    /// The handle of an already-kept session, for accounts saved before
    /// the app began keeping it beside the display name. The token goes
    /// only to this edge, as it does on every /user call.
    func accountHandle(session: String) async throws -> String {
        try requireToken(session)
        var request = makeRequest(path: "/kratos/sessions/whoami")
        request.httpMethod = "GET"
        request.setValue(jsonContentType, forHTTPHeaderField: "Accept")
        request.setValue(session, forHTTPHeaderField: edgeTokenHeader)
        let answer = try await exchange(request)
        guard answer.status == 200 else {
            throw edgeOr(answer) {
                ApiError.refused(code: "no_account_handle", message: "The edge did not identify the account.")
            }
        }
        guard let identity = jsonObject(answer.body)?["identity"] as? [String: Any],
              let traits = identity["traits"] as? [String: Any],
              let raw = traits["handle"] as? String
        else {
            throw ApiError.protocol(what: "the edge's account identity has no handle")
        }
        let handle = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .first.map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !handle.isEmpty else {
            throw ApiError.protocol(what: "the edge's account identity has no handle")
        }
        return handle
    }

    /// Redeems a pairing code at the yard named `yard` (empty: the
    /// account's own yard, as the edge reads a call without
    /// `X-Edge-Yard`), with the session beside it and no device token.
    /// The code goes as it was typed; the yard reads it without its dash
    /// and in either case.
    func pair(code: String, session: String, yard: String = "") async throws -> Paired {
        try requireToken(session)
        try requireName(yard)
        var request = makeRequest(path: "/user/pair")
        request.httpMethod = "POST"
        request.setValue(session, forHTTPHeaderField: edgeTokenHeader)
        if !yard.isEmpty {
            request.setValue(yard, forHTTPHeaderField: edgeYardHeader)
        }
        request.setValue(jsonContentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = try jsonBody(["code": code])
        let answer = try await exchange(request)
        // The edge's answers first, by its header and then its body's
        // shape: the edge's 403 is a yard not ready, never a wrong code,
        // but for the two it gives a code it will not pass on.
        if answer.edgeRefusal != nil || isEdgeShape(answer.body) {
            if let gifted = giftedPairing(answer) {
                throw gifted
            }
            throw refusal(status: answer.status, edgeRefusal: answer.edgeRefusal, retryAfterHeader: answer.retryAfter, body: answer.body)
                ?? ApiError.protocol(what: "the pairing: status \(answer.status)")
        }
        return try paired(answer)
    }

    /// Redeems a pairing code at a yard of its own, with no edge: the
    /// code to `<address>/user/pair`, with neither a session nor a
    /// yard's name beside it, and no device token. What refuses speaks
    /// of the yard, as the yard's answers do.
    func pairDirect(code: String) async throws -> Paired {
        var request = makeRequest(path: "/user/pair")
        request.httpMethod = "POST"
        request.setValue(jsonContentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = try jsonBody(["code": code])
        let answer = try await exchange(request)
        // No edge stands in front: the yard's `refused` and its
        // statuses alone, and an `error` object of its own elsewhere.
        if let refused = pairRefused(answer.body) {
            throw pairingRefused(refused)
        }
        switch answer.status {
        case 200:
            return try decodePaired(answer.data)
        case 400:
            throw pairingRefused("no_code")
        case 409:
            throw pairingRefused("not_added")
        case 401, 404:
            throw pairingRefused("no_pairing")
        default:
            if case .yard(let yardCode, let message) = bodyShape(answer.body) {
                throw ApiError.refused(code: yardCode, message: message)
            }
            throw ApiError.down(why: "status \(answer.status)")
        }
    }

    /// Redeems a pairing code sealed, where the QR the code came
    /// from held the yard's channel public key: the code as the
    /// payload of a Noise handshake's first message to that key
    /// (the bound library's, Channel.swift), its device static
    /// sealed inside it, and the answer opened with the device
    /// private key alone. Neither the code nor the token crosses
    /// readable. A refusal of the code is answered as a plain
    /// redemption's is, in the clear of its status and reason.
    func pairSealed(code: String, session: String, yard: String = "", devicePrivate: Data, yardPublic: Data) async throws -> Paired {
        try requireToken(session)
        try requireName(yard)
        let opening = try sealedOpening(code: code, devicePrivate: devicePrivate, yardPublic: yardPublic)
        var request = makeRequest(path: "/user/pair")
        request.httpMethod = "POST"
        request.setValue(session, forHTTPHeaderField: edgeTokenHeader)
        if !yard.isEmpty {
            request.setValue(yard, forHTTPHeaderField: edgeYardHeader)
        }
        request.setValue(jsonContentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = try jsonBody(["sealed": base64URL(opening.first)])
        let answer = try await exchange(request)
        if answer.edgeRefusal != nil || isEdgeShape(answer.body) {
            if let gifted = giftedPairing(answer) {
                throw gifted
            }
            throw refusal(status: answer.status, edgeRefusal: answer.edgeRefusal, retryAfterHeader: answer.retryAfter, body: answer.body)
                ?? ApiError.protocol(what: "the pairing: status \(answer.status)")
        }
        return try sealedPaired(answer, opening: opening)
    }

    /// Redeems a pairing code sealed at a yard of its own, with no
    /// edge: as `pairSealed`, with neither a session nor a yard's
    /// name beside it.
    func pairSealedDirect(code: String, devicePrivate: Data, yardPublic: Data) async throws -> Paired {
        let opening = try sealedOpening(code: code, devicePrivate: devicePrivate, yardPublic: yardPublic)
        var request = makeRequest(path: "/user/pair")
        request.httpMethod = "POST"
        request.setValue(jsonContentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = try jsonBody(["sealed": base64URL(opening.first)])
        let answer = try await exchange(request)
        if let refused = pairRefused(answer.body) {
            throw pairingRefused(refused)
        }
        switch answer.status {
        case 200:
            return try sealedPaired(answer, opening: opening)
        case 400:
            throw pairingRefused("no_code")
        case 409:
            throw pairingRefused("not_added")
        case 401, 404:
            throw pairingRefused("no_pairing")
        default:
            if case .yard(let yardCode, let message) = bodyShape(answer.body) {
                throw ApiError.refused(code: yardCode, message: message)
            }
            throw ApiError.down(why: "status \(answer.status)")
        }
    }

    /// A sealed redemption's first message, by the bound library:
    /// its failure is the pairing's, said as the client words it.
    private func sealedOpening(code: String, devicePrivate: Data, yardPublic: Data) throws -> PairingOpening {
        do {
            return try PairingOpening(devicePrivate: devicePrivate, yardPublic: yardPublic, code: code)
        } catch let failure as ChannelFailure {
            throw ApiError.protocol(what: "the sealed pairing: \(failure.description)")
        }
    }

    /// A sealed pairing's answer read: the second handshake
    /// message opened, then as a plain answer's is, with its
    /// voucher beside the token where the yard signed one.
    private func sealedPaired(_ answer: Answer, opening: PairingOpening) throws -> Paired {
        if let refused = pairRefused(answer.body) {
            throw pairingRefused(refused)
        }
        switch answer.status {
        case 200:
            guard let sealed = jsonObject(answer.body)?["sealed"] as? String,
                  let reply = dataFromBase64URL(sealed)
            else {
                throw ApiError.protocol(what: "the sealed pairing: no sealed answer")
            }
            let payload: Data
            do {
                payload = try opening.openAnswer(reply)
            } catch let failure as ChannelFailure {
                throw ApiError.protocol(what: "the sealed pairing: \(failure.description)")
            }
            let paired = try decodePaired(payload)
            return paired
        case 400:
            throw pairingRefused("no_code")
        case 409:
            throw pairingRefused("not_added")
        case 401, 404:
            throw pairingRefused("no_pairing")
        default:
            throw refusal(status: answer.status, edgeRefusal: nil, retryAfterHeader: answer.retryAfter, body: answer.body)
                ?? ApiError.protocol(what: "the pairing: status \(answer.status)")
        }
    }

    /// Redeems a pairing code that was typed or read aloud, through a
    /// PAKE (docs/users.md in the yardr repository, "By a typed code,
    /// through a PAKE"): where no QR gave the device the yard's key,
    /// the device and the yard run SPAKE2 on the code in three posts
    /// of `/user/pair` (`start`, `confirm`, `finish`) and exchange
    /// their channel keys under the key the run derives. The edge
    /// that relays them reads no code, no token and no key, gets one
    /// online guess at the code a run, and has no recorded run to
    /// test candidate codes against. That holds only where the code
    /// itself never crossed the edge: a code it handed out, as it
    /// does a member's, is known to it, which can then sit in the run
    /// as either end. The device sends nothing that holds its key
    /// until the yard's confirmation has held, and no plain
    /// redemption follows a refusal: a yard that takes no run is
    /// said so, with the code unspent, since an edge that could
    /// turn a refusal into a plain code would have the code and
    /// the token. The yard's channel key, which the sealed answer
    /// carries beside the token, is the one the device pins as a
    /// QR's is pinned.
    func pairPAKE(code: String, session: String, yard: String = "", devicePrivate: Data) async throws -> (paired: Paired, yardPublic: Data) {
        try requireToken(session)
        try requireName(yard)
        // A code that is no code is refused before anything is sent,
        // and it is still good.
        let opening = try deviceStep { try PairingPAKEOpening(devicePrivate: devicePrivate, code: code) }
        let exchange = try await pakeStep(
            ["step": "start", "msg": base64URL(opening.first)],
            expecting: "exchange", session: session, yard: yard
        )
        guard !exchange.session.isEmpty, let second = dataFromBase64URL(exchange.msg) else {
            throw ApiError.protocol(what: "the pairing: a message of no shape")
        }
        let confirmation = try deviceStep { try opening.finish(second) }
        let confirmed = try await pakeStep(
            ["step": "confirm", "session": exchange.session, "confirm": base64URL(confirmation)],
            expecting: "confirmed", session: session, yard: yard
        )
        guard let yardConfirmation = dataFromBase64URL(confirmed.confirm) else {
            throw ApiError.protocol(what: "the pairing: a message of no shape")
        }
        // From here the yard has shown it holds the code, or nothing
        // more is sent.
        try deviceStep { try opening.verify(yardConfirmation) }
        let sealedKey = try deviceStep { try opening.sealKey() }
        let done = try await pakeStep(
            ["step": "finish", "session": exchange.session, "key": base64URL(sealedKey)],
            expecting: "done", session: session, yard: yard
        )
        guard let sealedAnswer = dataFromBase64URL(done.answer) else {
            throw ApiError.protocol(what: "the pairing: a message of no shape")
        }
        let plain = try deviceStep { try opening.openAnswer(sealedAnswer) }
        let paired = try decodePaired(plain)
        guard let published = jsonObject(String(decoding: plain, as: UTF8.self))?["channel_key"] as? String,
              let yardPublic = try? parseChannelPublic(published)
        else {
            throw ApiError.protocol(what: "the pairing: no channel key of the yard's in the answer")
        }
        return (paired, yardPublic)
    }

    /// One step of a PAKE run: its post, with the edge's session and
    /// the yard's name beside it as any pairing's, and the yard's
    /// answer read as the step `expected`. A refusal reads in the
    /// words of any redemption's, but for a 400, which this form
    /// gives its own: at the start it is a yard that takes no run (no
    /// channel key to exchange, or older than the PAKE), and after
    /// it a run that is no longer live (ran out, or another began),
    /// and neither spends the code or counts a try.
    private func pakeStep(_ step: [String: String], expecting expected: String, session: String, yard: String) async throws -> PAKEStep {
        var request = makeRequest(path: "/user/pair")
        request.httpMethod = "POST"
        request.setValue(session, forHTTPHeaderField: edgeTokenHeader)
        if !yard.isEmpty {
            request.setValue(yard, forHTTPHeaderField: edgeYardHeader)
        }
        request.setValue(jsonContentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = try jsonBody(["pake": step])
        let answer = try await exchange(request)
        if answer.edgeRefusal != nil || isEdgeShape(answer.body) {
            if let gifted = giftedPairing(answer) {
                throw gifted
            }
            throw refusal(status: answer.status, edgeRefusal: answer.edgeRefusal, retryAfterHeader: answer.retryAfter, body: answer.body)
                ?? ApiError.protocol(what: "the pairing: status \(answer.status)")
        }
        if let refused = pairRefused(answer.body) {
            throw pairingRefused(refused)
        }
        switch answer.status {
        case 200:
            guard let said = jsonObject(answer.body)?["pake"] as? [String: Any],
                  let named = said["step"] as? String
            else {
                throw ApiError.protocol(what: "the pairing: no step in the answer")
            }
            guard named == expected else {
                throw ApiError.protocol(what: "the pairing: a step \"\(named)\" where \"\(expected)\" was due")
            }
            func field(_ name: String) -> String { said[name] as? String ?? "" }
            return PAKEStep(session: field("session"), msg: field("msg"), confirm: field("confirm"), answer: field("answer"))
        case 400 where expected == "exchange":
            throw pairingRefused("no_pake")
        case 400:
            throw pairingRefused("pake_over")
        case 409:
            throw pairingRefused("not_added")
        case 401, 404:
            throw pairingRefused("no_pairing")
        default:
            throw refusal(status: answer.status, edgeRefusal: nil, retryAfterHeader: answer.retryAfter, body: answer.body)
                ?? ApiError.protocol(what: "the pairing: status \(answer.status)")
        }
    }

    /// What a failed step of the device's half of a run is said as:
    /// no code, a yard that did not show it holds the code, or a
    /// message of no shape. The binding's sentence for the last is
    /// for the log's reader, never the person's.
    private func deviceStep<T>(_ step: () throws -> T) throws -> T {
        do {
            return try step()
        } catch let failure as ChannelFailure {
            if failure.unconfirmed {
                throw pairingRefused("unconfirmed")
            }
            if failure.description.contains("no pairing code") {
                throw pairingRefused("no_code")
            }
            throw ApiError.protocol(what: "the pairing: \(failure.description)")
        }
    }

    /// The calls of one paired yard, as its device: `device` is the
    /// token the pairing answered, `session` the edge's, `name` the
    /// yard's name at the edge (empty: the account's own yard, and no
    /// `X-Edge-Yard` is sent). With `channel`, every call is sealed
    /// inside it and no device token crosses on one.
    func yard(device: String, session: String, name: String = "", channel: ChannelKeys? = nil) throws -> YardClient {
        try YardClient(edge: self, device: device, session: session, name: name, channel: channel)
    }

    /// The calls of one paired yard of its own, as its device:
    /// `device` the token the pairing answered, carried alone, with
    /// no edge's headers.
    func yardDirect(device: String) throws -> YardClient {
        try YardClient(edge: self, device: device, session: "", name: "")
    }

    /// The edge's two refusals of a pairing code it will not pass on, both
    /// its 403 (the router's `giftedPairing`): the code was opened for
    /// another account and is spent, or is not open for this yard. They
    /// are about the code, not a yard that is not ready, so they are said
    /// in the edge's words. Matched by those sentences alone: any other
    /// 403 of the pairing keeps the table's reading, and the header still
    /// decides first, as there.
    private func giftedPairing(_ answer: Answer) -> ApiError? {
        guard answer.edgeRefusal == nil, answer.status == 403,
              case .edge(let why) = bodyShape(answer.body)
        else { return nil }
        switch why {
        case "that pairing code was opened for another account; it is spent — open a new pairing":
            return .refused(code: "pairing_spent", message: why)
        case "that pairing code is not open for this yard":
            return .refused(code: "pairing_not_open", message: why)
        default:
            return nil
        }
    }

    /// A pairing's answer read, past the edge's answers: the yard's
    /// `refused`, its four statuses, and anywhere else the table.
    private func paired(_ answer: Answer) throws -> Paired {
        if let refused = pairRefused(answer.body) {
            throw pairingRefused(refused)
        }
        switch answer.status {
        case 200:
            return try decodePaired(answer.data)
        case 400:
            throw pairingRefused("no_code")
        case 409:
            throw pairingRefused("not_added")
        case 401, 404:
            throw pairingRefused("no_pairing")
        default:
            throw refusal(status: answer.status, edgeRefusal: nil, retryAfterHeader: answer.retryAfter, body: answer.body)
                ?? ApiError.protocol(what: "the pairing: status \(answer.status)")
        }
    }

    private func pairRefused(_ body: String) -> String? {
        jsonObject(body)?["refused"] as? String
    }

    private func decodePaired(_ data: Data) throws -> Paired {
        let paired: Paired
        do {
            paired = try JSONDecoder().decode(Paired.self, from: data)
        } catch {
            throw ApiError.protocol(what: "the pairing: \(String(describing: type(of: error)))")
        }
        guard isToken(paired.token) else {
            throw ApiError.protocol(what: "the pairing: no token in the answer")
        }
        return paired
    }

    /// A request to `path` under the origin, with the client's name.
    func makeRequest(path: String) -> URLRequest {
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        components.path = path
        var request = URLRequest(url: components.url!)
        request.setValue(client, forHTTPHeaderField: clientHeaderName)
        return request
    }

    /// Sends one request and reads its answer whole. Cancelling the
    /// caller cancels the request.
    func exchange(_ request: URLRequest) async throws -> Answer {
        let (data, head) = try await transport.data(for: request)
        return Answer(status: head.status, head: head, data: data)
    }

    private struct ExpiredFlow: Error {}

    private func loginFlow() async throws -> String {
        var request = makeRequest(path: "/kratos/self-service/login/api")
        request.httpMethod = "GET"
        request.setValue(jsonContentType, forHTTPHeaderField: "Accept")
        let answer = try await exchange(request)
        if answer.status != 200 {
            throw edgeOr(answer) { noSignIn("status \(answer.status)") }
        }
        let id = jsonObject(answer.body)?["id"] as? String
        guard let id, isToken(id) else {
            throw noSignIn("an answer with no flow")
        }
        return id
    }

    private func submitLogin(flow: String, email: String, password: String) async throws -> SignedIn {
        // The flow's own action names the same URL by the edge's shape,
        // and is not read for where to send the password.
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        components.path = "/kratos/self-service/login"
        components.queryItems = [URLQueryItem(name: "flow", value: flow)]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue(client, forHTTPHeaderField: clientHeaderName)
        request.setValue(jsonContentType, forHTTPHeaderField: "Accept")
        request.setValue(jsonContentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = try jsonBody([
            "method": "password",
            "identifier": email,
            "password": password,
        ])
        let answer = try await exchange(request)
        switch answer.status {
        case 200:
            return try signedIn(body: answer.body, email: email)
        case 400:
            let why = kratosErrors(answer.body).first ?? "the edge refused it with no reason"
            throw ApiError.refused(
                code: "bad_sign_in",
                message: "The sign-in failed: \(why). Check the email and password, and sign in again."
            )
        case 410:
            throw ExpiredFlow()
        default:
            throw edgeOr(answer) { noSignIn("status \(answer.status)") }
        }
    }

    private func signedIn(body: String, email: String) throws -> SignedIn {
        guard let answered = jsonObject(body) else {
            throw noSignIn("an answer that cannot be read")
        }
        guard let session = answered["session_token"] as? String, isToken(session) else {
            throw noSignIn("an answer with no session token")
        }
        let traits = ((answered["session"] as? [String: Any])?["identity"] as? [String: Any])?["traits"] as? [String: Any]
        // A trait's first line, trimmed; empty where it is no string or says nothing.
        func trait(_ key: String) -> String {
            guard let raw = traits?[key] as? String else { return "" }
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .first.map(String.init)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        // The account is named by its email, else its handle, else what
        // was typed; the handle is kept apart too, since the edge names
        // the account's own yard by it.
        let handle = trait("handle")
        let account = [trait("email"), handle].first { !$0.isEmpty } ?? email
        return SignedIn(session: session, account: account, handle: handle)
    }

    private func noSignIn(_ why: String) -> ApiError {
        ApiError.refused(
            code: "no_sign_in",
            message: "No sign-in answers at \(origin): \(why). Sign in again."
        )
    }
}

/// A step of a PAKE redemption as the yard answers it: the fields each
/// step names, base64url without padding, and nothing else.
private struct PAKEStep {
    var session: String
    var msg: String
    var confirm: String
    var answer: String
}

/// Whether the body's shape is the edge's (`{"error": "edge: …"}`).
func isEdgeShape(_ body: String) -> Bool {
    if case .edge = bodyShape(body) { return true }
    return false
}

/// The edge's own refusal where the answer is one (its header, or its
/// body's shape), else `otherwise`: Kratos's answers have shapes of
/// their own, so only the edge's are read by 3.1's table.
func edgeOr(_ answer: Answer, otherwise: () -> ApiError) -> ApiError {
    if answer.edgeRefusal != nil || isEdgeShape(answer.body) {
        return refusal(status: answer.status, edgeRefusal: answer.edgeRefusal, retryAfterHeader: answer.retryAfter, body: answer.body) ?? otherwise()
    }
    return otherwise()
}

/// The pairing's own sentences, by the yard's `refused`.
func pairingRefused(_ code: String) -> ApiError {
    let message: String
    switch code {
    case "wrong_code":
        message = "That is not the code. The yard counts a wrong one, and the fifth ends the pairing."
    case "not_added":
        message = "The code was right and is used up, but the yard could not add the device. Its operator opens another pairing."
    case "no_code":
        message = "That is no code: a code is eight letters and digits, as the yard printed them."
    case "no_pairing":
        message = "No pairing is open at this yard: none was opened, or the code was used, ran out or was ended. Its operator opens one: yardr user device pair <user> <device>"
    case "member_code":
        message = "A code typed for another account's yard cannot seal this phone: the edge hands a member's code out, so it can read it. Ask the yard's operator to open a pairing QR on the yard's own screen, and scan that. Nothing was sent, and the code is still good."
    case "no_pake":
        message = "This yard takes no typed code sealed: it holds no channel key, or is older than that. Update yardr on the yard, or scan the pairing QR its operator opens on the yard's own screen. Nothing was spent, and the code is still good."
    case "pake_over":
        message = "The run to pair this phone ran out, or another began, before it finished. Nothing was spent: try the code again."
    case "unconfirmed":
        message = "The answer did not show it came from the yard that holds the code. Nothing was sent on, and the code is not spent. Check the connection, then try the code again."
    default:
        message = "The yard refused the pairing: \(code)."
    }
    return .refused(code: code, message: message)
}

/// What a refused login flow says: its messages, then each field's, in
/// Kratos's words.
func kratosErrors(_ body: String) -> [String] {
    guard let ui = jsonObject(body)?["ui"] as? [String: Any] else { return [] }
    func texts(_ value: Any?) -> [String] {
        guard let messages = value as? [[String: Any]] else { return [] }
        return messages.compactMap { ($0["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
    var result = texts(ui["messages"])
    if let nodes = ui["nodes"] as? [[String: Any]] {
        for node in nodes {
            result += texts(node["messages"])
        }
    }
    return result
}
