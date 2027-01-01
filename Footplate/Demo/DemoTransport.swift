import Foundation

// The demo yard's transport (Try a demo): an `HTTPTransport` compiled into
// the app, so the app's own client, follower and screens read a yard that
// is a `DemoYard` in memory. It answers what a paired device asks of a
// yard (`/user/me`, `/user/call/<Method>`, `/user/events`, `/user/screen`,
// `/user/blobs/`) in the shapes docs/api.md has, and nothing else: it opens no socket and
// holds no `URLSession`, so no request leaves the phone. A write changes
// the yard and leaves its event on every open stream, as a real yard's
// stream tells every device of it. The yardmaster answers each letter, live
// (`DemoWriter`), asks for a command's permission in the first of those
// answers, and can be stopped.

final class DemoTransport: HTTPTransport, @unchecked Sendable {
    /// The origin the demo's edge is made with. `.invalid` is reserved to
    /// name no host (RFC 2606), so a request that ever reached the network
    /// would find nothing to send it to.
    static let origin = "https://demo.invalid"

    /// How often an open stream is told it is alive, as the edge's empty
    /// line does every 30 seconds: the follower ends a stream that says
    /// nothing for 75.
    static let heartbeat: Duration = .seconds(25)

    private let lock = NSLock()
    private var yard: DemoYard
    private var listeners: [UUID: AsyncThrowingStream<UInt8, Error>.Continuation] = [:]
    private var served: [String] = []
    private let heartbeat: Duration
    /// How long a letter waits for its answer, which a UI test sets in
    /// milliseconds (`DEMO_MAIL_HELD`); not at all where unset.
    private let mailHeld = Duration.milliseconds(Int(ProcessInfo.processInfo.environment["DEMO_MAIL_HELD"] ?? "") ?? 0)
    /// What the yardmaster's live text holds, whole: none before the first
    /// letter to them.
    private var written: WritingLine?
    /// The letters whose answers were stopped, of which nothing more is told.
    private var stopped: Set<Int64> = []
    /// Who follows it, and since when.
    private var readers: [UUID: (told: AsyncThrowingStream<UInt8, Error>.Continuation, since: ContinuousClock.Instant)] = [:]
    private var writer: DemoWriter!

    /// `demoAsks` is the extra cards of `DemoYard`, its own reading of the
    /// launch environment where nil. `wait` is what the yardmaster takes to
    /// write.
    init(
        heartbeat: Duration = DemoTransport.heartbeat, now: @escaping @Sendable () -> Date = { Date() }, demoAsks: String? = nil,
        wait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.heartbeat = heartbeat
        yard = demoAsks.map { DemoYard(now: now, demoAsks: $0) } ?? DemoYard(now: now)
        writer = DemoWriter(
            wait: wait,
            say: { [weak self] letter, line in self?.say(line, of: letter) },
            ask: { [weak self] letter in self?.askPermission(for: letter) },
            post: { [weak self] letter, text in self?.post(text, to: letter) }
        )
    }

    deinit { writer.close() }

    /// The demo is left: nothing more is written.
    func close() {
        writer.close()
    }

    /// Every request this transport answered, as `POST /user/call/Mail`,
    /// oldest first: what the tests read to say what a demo asked for.
    var requests: [String] {
        lock.withLock { served }
    }

    /// How many streams are open now: none once the demo is left.
    var streams: Int {
        lock.withLock { listeners.count + readers.count }
    }

    // MARK: - HTTPTransport

    func data(for request: URLRequest) async throws -> (Data, HTTPHead) {
        if mailHeld > .zero, request.url?.path == "/user/call/Mail" { try await Task.sleep(for: mailHeld) }
        let reply = serve(request)
        return (reply.body, reply.head)
    }

    func bytes(for request: URLRequest) async throws -> (AsyncThrowingStream<UInt8, Error>, HTTPHead) {
        let query = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems
        if request.url?.path == "/user/screen" {
            note("\(request.httpMethod ?? "GET") /user/screen")
            if let member = query?.first(where: { $0.name == "text" })?.value { return writing(of: member) }
            let session = query?.first { $0.name == "session" }?.value ?? ""
            guard withYard({ $0.runs(session) }) else {
                let refused = Reply(status: 409, headers: ["Content-Type": "text/plain"], body: Data("\(noSession(session))\n".utf8))
                return (finite(refused.body), refused.head)
            }
            return (screen(), HTTPHead(status: 200, headers: ["Content-Type": "application/x-ndjson"]))
        }
        guard request.url?.path == "/user/events" else {
            let reply = serve(request)
            return (finite(reply.body), reply.head)
        }
        note("\(request.httpMethod ?? "GET") /user/events")
        let after = query?.first { $0.name == "after" }?.value.flatMap { Int64($0) } ?? 0
        let stream = AsyncThrowingStream<UInt8, Error> { continuation in
            let id = UUID()
            // The listener stands and the backlog is told in one hold of
            // the lock, so an event written meanwhile follows it and none
            // is told twice or out of order.
            lock.withLock {
                for event in yard.events where event.seq > after {
                    tell(event, to: continuation)
                }
                listeners[id] = continuation
            }
            let beat = Task { [self, heartbeat] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: heartbeat)
                    if Task.isCancelled { return }
                    // Whole under the lock, as an event is, so it never
                    // falls inside a line.
                    lock.withLock { _ = continuation.yield(0x0A) }
                }
            }
            continuation.onTermination = { [weak self] _ in
                beat.cancel()
                self?.lock.withLock { _ = self?.listeners.removeValue(forKey: id) }
            }
        }
        return (stream, HTTPHead(status: 200, headers: ["Content-Type": "application/x-ndjson"]))
    }

    /// A session's screen stream: the recorded screen whole, and then the
    /// beat, until its reader lets go of it.
    private func screen() -> AsyncThrowingStream<UInt8, Error> {
        AsyncThrowingStream { continuation in
            func tell(_ line: String) {
                for byte in (line + "\n").utf8 { continuation.yield(byte) }
            }
            tell(#"{"at":0,"cols":400,"rows":120,"full":true,"frame":"\#(DemoScreen.frame.base64EncodedString())"}"#)
            let beat = Task {
                for beats in 1... {
                    try? await Task.sleep(for: .seconds(5))
                    if Task.isCancelled { return }
                    tell(#"{"at":\#(beats * 5000)}"#)
                }
            }
            continuation.onTermination = { _ in beat.cancel() }
        }
    }

    /// What `member` writes, as the yard streams it: the whole of it, then what
    /// is new, and the beat. The yardmaster alone has a live text.
    private func writing(of member: String) -> (AsyncThrowingStream<UInt8, Error>, HTTPHead) {
        guard member == DemoYard.coordinator, lock.withLock({ written != nil }) else {
            return (
                finite(Data("no crew member of that name has a live text\n".utf8)),
                HTTPHead(status: 404, headers: ["Content-Type": "text/plain"])
            )
        }
        let stream = AsyncThrowingStream<UInt8, Error> { continuation in
            let id = UUID()
            // In one hold of the lock, so that no line falls between the whole
            // and what is told after it.
            lock.withLock {
                readers[id] = (continuation, .now)
                if let written { tell(written, to: id) }
            }
            let beat = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    if Task.isCancelled { return }
                    self?.lock.withLock { self?.tell(WritingLine(), to: id) }
                }
            }
            continuation.onTermination = { [weak self] _ in
                beat.cancel()
                self?.lock.withLock { _ = self?.readers.removeValue(forKey: id) }
            }
        }
        return (stream, HTTPHead(status: 200, headers: ["Content-Type": "application/x-ndjson"]))
    }

    // What is stopped says no more: the check and the telling are one hold of
    // the lock, as the stop is.

    private func say(_ line: WritingLine, of letter: Int64) {
        lock.withLock {
            if !stopped.contains(letter) { said(line) }
        }
    }

    private func post(_ text: String, to letter: Int64) {
        lock.withLock {
            if !stopped.contains(letter) { changed { $0.answer(letter: letter, text: text) } }
        }
    }

    private func askPermission(for letter: Int64) -> Int64? {
        lock.withLock {
            stopped.contains(letter) ? nil : changed { $0.askPermission() }
        }
    }

    /// The yardmaster wrote on: told to who follows, and kept whole for who
    /// comes. Called with the lock held.
    private func said(_ line: WritingLine) {
        var whole = written ?? WritingLine()
        if !line.state.isEmpty { (whole.state, whole.tool, whole.ask) = (line.state, line.tool, line.ask) }
        if let text = line.text { (whole.text, whole.answers) = (text, line.answers) }
        whole.text = (whole.text ?? "") + line.more
        written = whole
        for id in readers.keys { tell(line, to: id) }
    }

    /// What the yard says of a turn that was stopped.
    static let stoppedWords = "(This turn was stopped before it ended.)"

    /// Stops the answer `member` is writing, as the yard stops a turn: its card
    /// is taken back, and what there is of it comes as the letter that says it
    /// was stopped. False where they write none.
    private func stopTurn(of member: String) -> Bool {
        lock.withLock {
            guard member == DemoYard.coordinator, let stands = written, stands.state != "ready",
                  let letter = writer.stop()
            else { return false }
            stopped.insert(letter)
            changed { $0.takeBackPermission() }
            let begun = stands.answers == letter ? (stands.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let text = [begun, Self.stoppedWords].filter { !$0.isEmpty }.joined(separator: "\n\n")
            said(WritingLine(state: "ready", answers: letter, text: text))
            changed { $0.answer(letter: letter, text: text) }
            return true
        }
    }

    /// One line of the live text, with its time. Called with the lock held.
    private func tell(_ line: WritingLine, to id: UUID) {
        guard let reader = readers[id] else { return }
        var line = line
        line.at = Int64((.now - reader.since) / .milliseconds(1))
        for byte in encoded(line) + [0x0A] {
            reader.told.yield(byte)
        }
    }

    private func noSession(_ name: String) -> String {
        "No session runs as \(name)."
    }

    // MARK: - The routes

    private struct Reply {
        var status: Int = 200
        var headers: [String: String] = ["Content-Type": "application/json"]
        var body: Data

        var head: HTTPHead { HTTPHead(status: status, headers: headers) }
    }

    private func serve(_ request: URLRequest) -> Reply {
        let path = request.url?.path ?? ""
        let method = request.httpMethod ?? "GET"
        note("\(method) \(path)")
        if method == "GET", path == "/user/me" {
            return Reply(body: encoded(withYard { $0.me }))
        }
        if method == "GET", path.hasPrefix("/user/blobs/") {
            let hash = String(path.dropFirst("/user/blobs/".count))
            guard let bytes = withYard({ $0.blob(hash: hash) }) else {
                return Reply(status: 404, headers: ["Content-Type": "text/plain"], body: Data("not found\n".utf8))
            }
            return Reply(headers: ["Content-Type": "application/octet-stream"], body: bytes)
        }
        if method == "POST", path.hasPrefix("/user/call/") {
            let args = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]) ?? [:]
            return call(String(path.dropFirst("/user/call/".count)), args)
        }
        // A path no device asks of a yard: nothing is hidden behind it.
        return Reply(status: 404, headers: ["Content-Type": "text/plain"], body: Data("404 page not found\n".utf8))
    }

    private func call(_ method: String, _ args: [String: Any]) -> Reply {
        switch method {
        case "Head":
            return result(withYard { $0.head })
        case "Settings":
            return result(withYard { $0.settings })
        case "GetUser":
            return result(withYard { $0.user(args.text("name")) })
        case "Crew":
            return result(withYard { $0.crew })
        case "Users":
            return result(withYard { $0.users })
        case "UserInbox":
            return result(withYard { $0.inbox(limit: args.number("limit")) })
        case "Conversation":
            let page = withYard {
                $0.conversation(a: args.text("a"), b: args.text("b"), limit: args.number("limit"), before: args.number("before"))
            }
            return result(page.letters, more: page.more)
        case "Mail":
            let files = (args["files"] as? [[String: Any]] ?? []).map {
                MailFile(hash: $0.text("hash"), name: $0.text("name"))
            }
            let to = args.text("to")
            let letter = withYard { yard in
                yard.mail(to: to, text: args.text("text"), files: files)
                return yard.head
            }
            if to == DemoYard.coordinator {
                // It stands before the call is answered, so that who asks for
                // it then is not refused.
                lock.withLock { if written == nil { written = DemoWriter.opening(letter) } }
                writer.answer(letter)
            }
            return done
        case "React":
            return withYard({ $0.react(seq: args.number("seq"), emoji: args.text("emoji")) })
                ? done : refused("not-found", "The demo yard holds no letter \(args.number("seq")).")
        case "AckUserInbox":
            withYard { $0.ackInbox(through: args.number("through")) }
            return done
        case "UserNotifications":
            return result(withYard { $0.notifications })
        case "AckUserNotifications":
            withYard { $0.ackNotifications(through: args.number("through")) }
            return done
        case "UserAsks":
            return result(withYard { $0.asks })
        case "UserOpenAsks":
            return result(withYard { OpenAsksAnswer(open: $0.asks.open) })
        case "SessionScreen":
            let session = args.text("session")
            return withYard { $0.runs(session) }
                ? result(["screen": DemoScreen.text]) : refused("error", noSession(session))
        case "SessionAction":
            let session = args.text("session")
            return withYard { $0.runs(session) }
                ? result(withYard { $0.action(of: session) }) : refused("not-found", noSession(session))
        case "Pages":
            return result(withYard { $0.pages })
        case "LinksOfPage":
            guard let links = withYard({ $0.links(of: args.text("page")) }) else {
                return refused("not-found", "This page is missing.")
            }
            return result(links)
        case "MakePageLink":
            guard let made = withYard({
                $0.makeLink(of: args.text("page"), version: args.number("version"), days: args.number("days"))
            }) else {
                return refused("not-found", "This page is missing.")
            }
            return result(made.link)
        case "EndPageLink":
            guard let ended = withYard({ $0.endLink(of: args.text("page"), link: args.text("link")) }) else {
                return refused("not-found", "No link of that id stands.")
            }
            return result(ended)
        case "AddNote":
            return withYard({ $0.comment(on: args.text("bead"), text: args.text("text")) })
                ? done : refused("not-found", "This page is missing.")
        case "Bead":
            let id = args.text("bead")
            guard let bead = withYard({ $0.bead(id) }) else {
                return refused("no_bead", "The demo yard holds no bead \(id).")
            }
            return result(bead)
        case "Flows":
            return result(withYard { $0.flows })
        case "Line":
            return result(withYard { $0.line(args.text("depot")) })
        case "Search":
            return result(withYard { $0.search(args.text("words")) })
        case "Providers":
            return result(withYard { $0.providers() })
        case "ProviderStatus":
            return result(withYard { $0.providerStatus() })
        case "ProviderStep":
            guard args.text("step") == "sign_in" else {
                return refused("error", "The demo yard supports only ProviderStep sign_in.")
            }
            guard let stepResult = withYard({ $0.providerStep(kind: args.text("kind"), step: args.text("step")) }) else {
                return refused("error", "That harness is not installed or has no sign-in way.")
            }
            return result(stepResult)
        case "AnswerAsk":
            let (bead, ask) = (args.text("bead"), args.number("ask"))
            let option = args.number("option")
            let picks = args.numbers("picks")
            if option != 0, !picks.isEmpty {
                return refused("invalid", "An answer takes option or picks, not both.")
            }
            // As the yard holds a weighty card: a pick goes only with `weighed`.
            if let asked = withYard({ $0.openAsk(bead: bead, ask: ask) }), !asked.weight.isEmpty, args["weighed"] as? Bool != true {
                return refused("weighty", "ask \(ask) is weighty: it takes weighed")
            }
            return decided(ask, withYard({ $0.answer(bead: bead, ask: ask, option: option, picks: picks, words: args.text("words")) }))
        case "ApproveAsk":
            // The demo's own card is no command; the ones that are come with
            // `DEMO_ASKS`. Held as the yard holds them: `weighed`, and every
            // follow-on drawn.
            let (bead, ask) = (args.text("bead"), args.number("ask"))
            guard let asked = withYard({ $0.openAsk(bead: bead, ask: ask) }), asked.run != nil else {
                return refused("not_in_demo", "The demo yard does not take that call.")
            }
            guard args["weighed"] as? Bool == true, args.number("shown") == Int64(asked.follows.count) else {
                return refused("weighty", "ask \(ask) takes weighed and shows \(asked.follows.count) follow-ons")
            }
            return withYard({ $0.answer(bead: bead, ask: ask, option: 0, words: "") }) ? done : notOpen
        case "DeferAsk":
            return decided(args.number("ask"), withYard({ $0.putAside(bead: args.text("bead"), ask: args.number("ask")) }))
        case "DeclineAsk":
            return decided(
                args.number("ask"),
                withYard({ $0.decline(bead: args.text("bead"), ask: args.number("ask"), words: args.text("words")) })
            )
        case "InterruptSession":
            let session = args.text("session")
            return stopTurn(of: session)
                ? result(["sent": true])
                : refused("error", "\(session) was sent no interrupt: its agent is not working.")
        case "PutBlob":
            guard let bytes = Data(base64Encoded: args.text("data")) else {
                return refused("no_data", "That file could not be read.")
            }
            return result(withYard { $0.putBlob(bytes) })
        case "LoginCode":
            // As the yard holds it: an open code card's value, to the user
            // the card is to. It is made up, and the same at every read.
            let (bead, ask) = (args.text("bead"), args.number("ask"))
            guard let asked = withYard({ $0.openAsk(bead: bead, ask: ask) }), asked.showsCode, args.text("actor") == asked.to else {
                return refused("error", "The yard no longer holds what this card showed.")
            }
            return result(["code": "DEMO-K7QM"])
        case "SetSwitch":
            // As the yard takes it: the switches it has, and a weighty one on
            // only with `weighed`, refused before anything is written.
            guard let turned = SettingSwitch(rawValue: args.text("key")) else {
                let there = SettingSwitch.allCases.map(\.key).joined(separator: ", ")
                return refused("error", "no switch \"\(args.text("key"))\"; there is: \(there)")
            }
            let on = args["on"] as? Bool ?? false
            if on, turned.onTakesUnlock, args["weighed"] as? Bool != true {
                return refused("error", "turning \(turned.key) on is weighty code: it takes weighed")
            }
            return result(withYard { $0.set(turned, on: on) })
        default:
            // The cards that ask for a secret or a command are not in
            // this yard, so these are never asked.
            return refused("not_in_demo", "The demo yard does not take that call.")
        }
    }

    // MARK: - Answers

    private var done: Reply { Reply(body: Data("{}".utf8)) }

    private var notOpen: Reply {
        refused("not_open", "That question is not open any more.")
    }

    /// The answer to a call that decides the card `ask`, which `took` says was
    /// open: what waits for it goes on.
    private func decided(_ ask: Int64, _ took: Bool) -> Reply {
        guard took else { return notOpen }
        writer.decided(ask)
        return done
    }

    /// The yard's refusal, `{"error": {"code", "message"}}`, which the
    /// client reads whatever the status.
    private func refused(_ code: String, _ message: String) -> Reply {
        Reply(status: 400, body: encoded(["error": ["code": code, "message": message]]))
    }

    /// `{"result": value}`, with `more` beside it where a page says it.
    private func result<T: Encodable>(_ value: T, more: Bool? = nil) -> Reply {
        var body = Data("{\"result\":".utf8)
        body.append(encoded(value))
        if let more {
            body.append(Data(",\"more\":\(more)".utf8))
        }
        body.append(Data("}".utf8))
        return Reply(body: body)
    }

    private func encoded<T: Encodable>(_ value: T) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(value)) ?? Data("null".utf8)
    }

    private func finite(_ data: Data) -> AsyncThrowingStream<UInt8, Error> {
        AsyncThrowingStream { continuation in
            for byte in data {
                continuation.yield(byte)
            }
            continuation.finish()
        }
    }

    // MARK: - The yard, and its stream

    private func note(_ request: String) {
        lock.withLock { served.append(request) }
    }

    /// Runs `body` on the yard, and tells every open stream the events it
    /// left, whole and in order, before another call can touch the yard.
    @discardableResult
    private func withYard<T>(_ body: (inout DemoYard) -> T) -> T {
        lock.withLock { changed(body) }
    }

    /// `withYard` with the lock held already.
    @discardableResult
    private func changed<T>(_ body: (inout DemoYard) -> T) -> T {
        let before = yard.events.count
        let result = body(&yard)
        for event in yard.events[before...] {
            for continuation in listeners.values {
                tell(event, to: continuation)
            }
        }
        return result
    }

    /// One event as a line. Called with the lock held.
    private func tell(_ event: Event, to continuation: AsyncThrowingStream<UInt8, Error>.Continuation) {
        for byte in encoded(event) + [0x0A] {
            continuation.yield(byte)
        }
    }
}

/// What `UserOpenAsks` answers: the open asks, and no `decided` key.
private struct OpenAsksAnswer: Encodable {
    var open: [OpenAsk]
}

private extension Dictionary where Key == String, Value == Any {
    func text(_ key: String) -> String {
        self[key] as? String ?? ""
    }

    func number(_ key: String) -> Int64 {
        (self[key] as? NSNumber)?.int64Value ?? 0
    }

    func numbers(_ key: String) -> [Int64] {
        (self[key] as? [Any])?.compactMap { ($0 as? NSNumber)?.int64Value } ?? []
    }
}
