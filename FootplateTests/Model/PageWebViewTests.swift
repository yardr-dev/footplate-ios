@testable import Footplate
import AVFoundation
import Darwin
import SwiftUI
import WebKit
import XCTest

private final class PageProbeStandIn {
    /// A setup call of the stand-in that failed, and the errno it left: with
    /// both, a port another program holds can be told from any other cause.
    private struct SetupError: Error, CustomStringConvertible {
        /// First, so that the errno is read before the call's name is built.
        var code: Int32
        var call: String
        var description: String { "\(call) failed: errno \(code) (\(String(cString: strerror(code))))" }
    }

    private let queue = DispatchQueue(label: "FootplateTests.PageProbeStandIn")
    private var tcpSocket: Int32 = -1
    private var udpSocket: Int32 = -1
    private var dnsSocket: Int32 = -1
    private var tcpSource: DispatchSourceRead?
    private var dnsSource: DispatchSourceRead?
    private let lock = NSLock()
    private var tcpConnections = 0
    private var udpDatagrams = 0
    private var dnsQueries = 0
    private var dnsNames: [String] = []
    private var dnsProbeName: String?
    private var tcpPaths: [String: Int] = [:]

    private(set) var port = 0
    private(set) var udpPort = 0

    /// Binds `descriptor` to a port the kernel picks on 127.0.0.1 and says
    /// which. TCP and UDP have a port space each, so a number free for one need
    /// not be free for the other: each socket takes its own.
    private static func bindLoopback(_ descriptor: Int32, _ name: String) throws -> Int {
        var address = sockaddr_in()
        address.sin_len = __uint8_t(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        inet_pton(AF_INET, "127.0.0.1", &address.sin_addr)
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else { throw SetupError(code: errno, call: "bind \(name)") }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let named = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        guard named == 0 else { throw SetupError(code: errno, call: "getsockname \(name)") }
        return Int(UInt16(bigEndian: address.sin_port))
    }

    init() throws {
        tcpSocket = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard tcpSocket >= 0 else { throw SetupError(code: errno, call: "socket TCP") }
        var reuse = 1
        setsockopt(tcpSocket, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int>.size))
        port = try Self.bindLoopback(tcpSocket, "TCP")
        guard listen(tcpSocket, 32) == 0 else { throw SetupError(code: errno, call: "listen TCP") }
        let tcpFlags = fcntl(tcpSocket, F_GETFL)
        guard tcpFlags >= 0, fcntl(tcpSocket, F_SETFL, tcpFlags | O_NONBLOCK) == 0 else {
            throw SetupError(code: errno, call: "fcntl TCP")
        }

        udpSocket = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard udpSocket >= 0 else { throw SetupError(code: errno, call: "socket UDP") }
        _ = fcntl(udpSocket, F_SETFL, O_NONBLOCK)
        udpPort = try Self.bindLoopback(udpSocket, "UDP")

        tcpSource = DispatchSource.makeReadSource(fileDescriptor: tcpSocket, queue: queue)
        tcpSource?.setEventHandler { [weak self] in
            guard let self else { return }
            while true {
                var peer = sockaddr_in()
                var peerLength = socklen_t(MemoryLayout<sockaddr_in>.size)
                let accepted = withUnsafeMutablePointer(to: &peer) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        accept(self.tcpSocket, $0, &peerLength)
                    }
                }
                if accepted < 0 {
                    if errno == EAGAIN || errno == EWOULDBLOCK { break }
                    continue
                }
                var one = 1
                setsockopt(accepted, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int>.size))
                let acceptedFlags = fcntl(accepted, F_GETFL)
                if acceptedFlags >= 0 {
                    _ = fcntl(accepted, F_SETFL, acceptedFlags & ~O_NONBLOCK)
                }
                var receiveTimeout = timeval(tv_sec: 1, tv_usec: 0)
                setsockopt(accepted, SOL_SOCKET, SO_RCVTIMEO, &receiveTimeout,
                           socklen_t(MemoryLayout<timeval>.size))
                var request = [UInt8](repeating: 0, count: 4096)
                let received = request.withUnsafeMutableBytes { bytes in
                    recv(accepted, bytes.baseAddress, bytes.count, 0)
                }
                if received > 0 {
                    let text = String(bytes: request.prefix(received), encoding: .utf8) ?? ""
                    if let path = text.split(whereSeparator: { $0 == "\n" }).first?
                        .split(separator: " ").dropFirst().first {
                        let value = String(path)
                        self.lock.lock()
                        self.tcpPaths[value, default: 0] += 1
                        self.lock.unlock()
                    }
                }
                self.lock.lock()
                self.tcpConnections += 1
                self.lock.unlock()
                let response = Array("HTTP/1.1 200 OK\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\nContent-Type: text/plain\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
                if received > 0 {
                    response.withUnsafeBytes { bytes in
                        _ = send(accepted, bytes.baseAddress, bytes.count, 0)
                    }
                }
                close(accepted)
            }
        }

        tcpSource?.resume()

        dnsSocket = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard dnsSocket >= 0 else { throw SetupError(code: errno, call: "socket mDNS") }
        var reuseDNS = 1
        setsockopt(dnsSocket, SOL_SOCKET, SO_REUSEADDR, &reuseDNS, socklen_t(MemoryLayout<Int>.size))
        setsockopt(dnsSocket, SOL_SOCKET, SO_REUSEPORT, &reuseDNS, socklen_t(MemoryLayout<Int>.size))
        var dnsAddress = sockaddr_in()
        dnsAddress.sin_len = __uint8_t(MemoryLayout<sockaddr_in>.size)
        dnsAddress.sin_family = sa_family_t(AF_INET)
        dnsAddress.sin_port = UInt16(5353).bigEndian
        inet_pton(AF_INET, "0.0.0.0", &dnsAddress.sin_addr)
        try withUnsafePointer(to: &dnsAddress) { pointer in
            guard pointer.withMemoryRebound(to: sockaddr.self, capacity: 1, { bind(dnsSocket, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }) == 0 else {
                throw SetupError(code: errno, call: "bind mDNS 5353")
            }
        }
        var membership = ip_mreq()
        inet_pton(AF_INET, "224.0.0.251", &membership.imr_multiaddr)
        membership.imr_interface.s_addr = INADDR_ANY
        guard setsockopt(dnsSocket, IPPROTO_IP, IP_ADD_MEMBERSHIP,
                         &membership, socklen_t(MemoryLayout<ip_mreq>.size)) == 0 else {
            throw SetupError(code: errno, call: "join 224.0.0.251")
        }
        let dnsFlags = fcntl(dnsSocket, F_GETFL)
        guard dnsFlags >= 0, fcntl(dnsSocket, F_SETFL, dnsFlags | O_NONBLOCK) == 0 else {
            throw SetupError(code: errno, call: "fcntl mDNS")
        }
        dnsSource = DispatchSource.makeReadSource(fileDescriptor: dnsSocket, queue: queue)
        dnsSource?.setEventHandler { [weak self] in
            guard let self else { return }
            while true {
                var peer = sockaddr_in()
                var peerLength = socklen_t(MemoryLayout<sockaddr_in>.size)
                var packet = [UInt8](repeating: 0, count: 4096)
                let received = packet.withUnsafeMutableBytes { bytes in
                    withUnsafeMutablePointer(to: &peer) { peerPointer in
                        peerPointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { addressPointer in
                            recvfrom(self.dnsSocket, bytes.baseAddress, bytes.count, 0,
                                     addressPointer, &peerLength)
                        }
                    }
                }
                if received <= 0 {
                    if errno == EAGAIN || errno == EWOULDBLOCK { break }
                    continue
                }
                let names = Self.dnsQuestionNames(Array(packet.prefix(received)))
                self.lock.lock()
                for name in names {
                    self.dnsNames.append(name)
                    if let dnsProbeName = self.dnsProbeName,
                       name.lowercased() == dnsProbeName.lowercased() {
                        self.dnsQueries += 1
                    }
                }
                self.lock.unlock()
            }
        }
        dnsSource?.resume()
    }

    private static func dnsQuestionNames(_ packet: [UInt8]) -> [String] {
        guard packet.count >= 12 else { return [] }
        let questionCount = (Int(packet[4]) << 8) | Int(packet[5])
        var offset = 12
        var names: [String] = []

        for _ in 0..<questionCount {
            var labels: [String] = []
            var cursor = offset
            var nameComplete = false
            while cursor < packet.count {
                let length = Int(packet[cursor])
                cursor += 1
                if length == 0 {
                    nameComplete = true
                    break
                }
                if length & 0xc0 == 0xc0 {
                    guard cursor < packet.count else { break }
                    cursor += 1
                    nameComplete = true
                    break
                }
                guard length > 0, cursor + length <= packet.count else { break }
                if let label = String(bytes: packet[cursor..<cursor + length], encoding: .utf8) {
                    labels.append(label)
                }
                cursor += length
            }
            guard nameComplete, cursor + 4 <= packet.count else { break }
            offset = cursor + 4
            if !labels.isEmpty {
                names.append(labels.joined(separator: "."))
            }
        }
        return names
    }

    deinit {
        tcpSource?.cancel()
        dnsSource?.cancel()
        if tcpSocket >= 0 { close(tcpSocket) }
        if udpSocket >= 0 { close(udpSocket) }
        if dnsSocket >= 0 { close(dnsSocket) }
    }

    func reset() {
        lock.lock()
        tcpConnections = 0
        udpDatagrams = 0
        dnsQueries = 0
        dnsNames.removeAll()
        tcpPaths.removeAll()
        lock.unlock()
    }

    func tcpCount(for path: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return tcpPaths[path, default: 0]
    }

    func snapshot() -> (tcp: Int, udp: Int, dns: Int, names: [String]) {
        if udpSocket >= 0 {
            var buffer = [UInt8](repeating: 0, count: 2048)
            while true {
                let received = buffer.withUnsafeMutableBytes { bytes in
                    recv(udpSocket, bytes.baseAddress, bytes.count, 0)
                }
                if received <= 0 { break }
                lock.lock()
                udpDatagrams += 1
                lock.unlock()
            }
        }
        lock.lock()
        defer { lock.unlock() }
        return (tcpConnections, udpDatagrams, dnsQueries, dnsNames)
    }

    func positiveTCP() async throws {
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/control"))
        _ = try await URLSession.shared.data(from: url)
    }

    func positiveUDP() throws {
        let sent = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sent >= 0 else { throw URLError(.cannotCreateFile) }
        defer { close(sent) }
        var address = sockaddr_in()
        address.sin_len = __uint8_t(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(udpPort).bigEndian
        inet_pton(AF_INET, "127.0.0.1", &address.sin_addr)
        let bytes = Array("known-good".utf8)
        let count = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { target in
                bytes.withUnsafeBytes { body in
                    sendto(sent, body.baseAddress, body.count, 0, target,
                           socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard count == bytes.count else { throw URLError(.cannotWriteToFile) }
    }

    func positiveDNS(_ name: String) throws {
        lock.lock()
        dnsProbeName = name
        lock.unlock()
        let sent = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sent >= 0 else { throw URLError(.cannotCreateFile) }
        defer { close(sent) }
        var address = sockaddr_in()
        address.sin_len = __uint8_t(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(5353).bigEndian
        inet_pton(AF_INET, "224.0.0.251", &address.sin_addr)
        var packet = [UInt8](repeating: 0, count: 12)
        packet[5] = 1
        for label in name.split(separator: ".", omittingEmptySubsequences: false) {
            packet.append(UInt8(label.utf8.count))
            packet.append(contentsOf: label.utf8)
        }
        packet.append(0)
        packet.append(contentsOf: [0, 1, 0, 1])
        let count = packet.withUnsafeBytes { bytes in
            withUnsafePointer(to: &address) { target in
                target.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    sendto(sent, bytes.baseAddress, bytes.count, 0,
                           sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard count == packet.count else { throw URLError(.cannotWriteToFile) }
    }
}

private final class PageProbeNavigationDelegate: NSObject, WKNavigationDelegate, WKUIDelegate {
    let pageURL: URL
    private(set) var blockedNavigations: [URL] = []
    private(set) var alertCount = 0

    init(pageURL: URL) {
        self.pageURL = pageURL
    }

    @MainActor
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else {
            decisionHandler(.cancel)
            return
        }
        if url == pageURL || url.scheme == "about" {
            decisionHandler(.allow)
        } else {
            blockedNavigations.append(url)
            decisionHandler(.cancel)
        }
    }

    @MainActor
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable () -> Void) {
        alertCount += 1
        completionHandler()
    }

    @MainActor
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        return nil
    }
}

/// What a handler said to a request of WebKit's.
private final class SchemeTask: NSObject, WKURLSchemeTask {
    let request: URLRequest
    private(set) var calls = 0
    private(set) var response: HTTPURLResponse?
    private(set) var body = Data()
    private(set) var finished = false
    private(set) var failure: Error?

    init(_ address: String, range: String? = nil, method: String = "GET") {
        var request = URLRequest(url: URL(string: address)!)
        request.httpMethod = method
        if let range { request.setValue(range, forHTTPHeaderField: "Range") }
        self.request = request
    }

    func didReceive(_ response: URLResponse) {
        calls += 1
        self.response = response as? HTTPURLResponse
    }

    func didReceive(_ data: Data) {
        calls += 1
        body.append(data)
    }

    func didFinish() {
        calls += 1
        finished = true
    }

    func didFailWithError(_ error: any Error) {
        calls += 1
        failure = error
    }
}

private let filmPage = URL(string: "footplate-page://abc123/")!

/// Films of `yard`'s, fetched as the app fetches them.
@MainActor
private func filmsOf(_ yard: FakeFollowed, _ films: [(name: String, bytes: Data)]) -> PageFilms {
    PageFilms(films: films.map {
        ShownFile(BlobRef(hash: sha256Hex($0.bytes), kind: "video/mp4", bytes: Int64($0.bytes.count), name: $0.name))
    }) { film, folder in
        try await stageFile(BlobRef(hash: film.hash, kind: film.kind), from: yard, under: folder)
    }
}

private func mp4Box(_ type: String, _ payload: Data) -> Data {
    withUnsafeBytes(of: UInt32(payload.count + 8).bigEndian) { Data($0) } + Data(type.utf8) + payload
}

/// `film` with its samples said to stand at `address`, for its own `dref`s.
private func referencing(_ film: Data, to address: String) -> Data {
    func rewrite(_ data: Data) -> Data {
        var out = Data()
        var at = 0
        while at + 8 <= data.count {
            let size = data[at..<at + 4].reduce(0) { $0 << 8 | Int($1) }
            let type = String(decoding: data[at + 4..<at + 8], as: UTF8.self)
            if ["moov", "trak", "mdia", "minf", "dinf"].contains(type) {
                out += mp4Box(type, rewrite(Data(data[at + 8..<at + size])))
            } else if type == "dref" {
                let entry = mp4Box("url ", Data([0, 0, 0, 0]) + Data(address.utf8) + Data([0]))
                out += mp4Box("dref", Data([0, 0, 0, 0, 0, 0, 0, 1]) + entry)
            } else {
                out += data[at..<at + size]
            }
            at += size
        }
        return out
    }
    return rewrite(film)
}

/// A reference movie: an MP4 that is nothing but the address of another.
private func referenceMovie(to address: String) -> Data {
    let string = Data(address.utf8) + Data([0])
    let length = withUnsafeBytes(of: UInt32(string.count).bigEndian) { Data($0) }
    let reference = Data([0, 0, 0, 0]) + Data("url ".utf8) + length + string
    return mp4Box("ftyp", Data("mp42".utf8) + Data([0, 0, 0, 0]) + Data("mp42isom".utf8))
        + mp4Box("moov", mp4Box("rmra", mp4Box("rmda", mp4Box("rdrf", reference))))
}

@MainActor
final class PageWebViewTests: XCTestCase {
    /// The page in the page view's own web view, in a window of a phone's size.
    private func shown(_ html: String, films: PageFilms) async throws -> (UIWindow, WKWebView) {
        let file = BlobRef(hash: sha256Hex(Data(html.utf8)), kind: "text/html")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = UIHostingController(rootView: AnyView(PageHTML(file: file, films: films) { html }))
        window.makeKeyAndVisible()
        func web(in view: UIView) -> WKWebView? {
            (view as? WKWebView) ?? view.subviews.lazy.compactMap(web(in:)).first
        }
        try await waitFor("the page's web view") { web(in: window) != nil }
        let found = try XCTUnwrap(web(in: window))
        try await eventually("the page is read") {
            (try? await found.evaluateJavaScript("document.readyState === 'complete' && document.title === 'Walk'") as? Bool) == true
        }
        return (window, found)
    }

    private func eventually(_ what: String, _ met: @MainActor () async -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(20)
        while !(await met()) {
            if ContinuousClock.now > deadline {
                XCTFail("timed out waiting for \(what)")
                throw TestTimeout(what: what)
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    private func callJavaScript(_ source: String, on web: WKWebView,
                               arguments: [String: Any] = [:]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            web.callAsyncJavaScript(source, arguments: arguments, in: nil, in: .page) { result in
                switch result {
                case .success(let value):
                    guard let text = value as? String else {
                        continuation.resume(throwing: URLError(.cannotDecodeContentData))
                        return
                    }
                    continuation.resume(returning: text)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func waitForDocument(_ web: WKWebView, timeout: Duration = .seconds(10)) async throws {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if let state = try? await web.evaluateJavaScript("document.readyState") as? String,
               state == "complete" { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("Probe document did not become ready")
    }

    func testScriptedPageProbe() async throws {
        let standIn = try PageProbeStandIn()
        try await standIn.positiveTCP()
        try standIn.positiveUDP()
        let dnsName = "footplate-\(UUID().uuidString.lowercased()).probe.local"
        try standIn.positiveDNS(dnsName)
        let controlDeadline = ContinuousClock.now + .seconds(2)
        var controls = standIn.snapshot()
        while ContinuousClock.now < controlDeadline, controls.tcp == 0 || controls.udp == 0 || controls.dns == 0 {
            try await Task.sleep(for: .milliseconds(20))
            controls = standIn.snapshot()
        }
        XCTAssertGreaterThan(controls.tcp, 0, "TCP positive control reached no stand-in")
        XCTAssertGreaterThan(controls.udp, 0, "UDP positive control reached no stand-in")
        XCTAssertGreaterThan(controls.dns, 0, "The mDNS listener heard no lookup from its own positive control")
        standIn.reset()

        let bundle = Bundle(for: PageWebViewTests.self)
        let resource = try XCTUnwrap(bundle.url(forResource: "page-probe", withExtension: "html"))
        var html = try String(contentsOf: resource, encoding: .utf8)
        html = html.replacingOccurrences(of: "__TCP_PORT__", with: String(standIn.port))
        html = html.replacingOccurrences(of: "__UDP_PORT__", with: String(standIn.udpPort))
        html = html.replacingOccurrences(of: "__DNS_NAME__", with: dnsName)

        let store = try XCTUnwrap(WKContentRuleListStore.default())
        let compiled = try await store.compileContentRuleList(
            forIdentifier: "footplate-page-probe",
            encodedContentRuleList: pageContentRules
        )
        let rules = try XCTUnwrap(compiled)
        let page = try XCTUnwrap(URL(string: "footplate-page://probe/"))
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.websiteDataStore = .nonPersistent()
        configuration.dataDetectorTypes = []
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.allowsInlineMediaPlayback = false
        configuration.userContentController.add(rules)
        let scriptedPolicy = "sandbox allow-scripts; default-src 'none'; script-src 'unsafe-inline'; connect-src 'none'; frame-src 'none'; child-src 'none'; worker-src 'none'; webrtc 'block'; object-src 'none'; font-src 'none'; media-src 'none'; img-src data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
        let handler = PageSchemeHandler(url: page, html: Data(html.utf8),
                                        scriptedPolicy: scriptedPolicy)
        configuration.setURLSchemeHandler(handler, forURLScheme: "footplate-page")

        let web = WKWebView(frame: .zero, configuration: configuration)
        web.allowsLinkPreview = false
        let delegate = PageProbeNavigationDelegate(pageURL: page)
        web.navigationDelegate = delegate
        web.uiDelegate = delegate
        web.load(URLRequest(url: page))

        let loadDeadline = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < loadDeadline {
            if web.url == page, !web.isLoading, web.estimatedProgress == 1 {
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(web.url, page)
        try await waitForDocument(web)
        let rawRows = try await callJavaScript(
            """
            const rows = await window.pageProbe();
            document.getElementById("probe-tap").click();
            rows["tap"] = document.getElementById("probe-count").textContent;
            return JSON.stringify(rows);
            """,
            on: web
        )
        var rows = try JSONDecoder().decode([String: String].self, from: Data(rawRows.utf8))

        let navigationURL = try XCTUnwrap(URL(string: "http://127.0.0.1:\(standIn.port)/script-navigation"))
        let navigationDeadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < navigationDeadline,
              !delegate.blockedNavigations.contains(navigationURL), web.url == page {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(web.url, page, "Script navigation left the probe page")
        rows["script-navigation"] = web.url == page ? "cancelled" : "sent"
        XCTAssertEqual(rows["script-click"], "attempted")

        let counts = standIn.snapshot()
        // WebKit can fire frame and form load events even when it blocks them.
        rows["frame"] = standIn.tcpCount(for: "/frame") == 0 ? "blocked" : "sent"
        rows["form"] = standIn.tcpCount(for: "/form") == 0 ? "blocked" : "sent"
        let linkActivationTCP = standIn.tcpCount(for: "/script-click")
        rows["script-click"] = linkActivationTCP == 0 ? "cancelled" : "connected"
        let gatedTCP = counts.tcp - linkActivationTCP
        rows["dns"] = counts.dns == 0 ? "blocked" : "sent"
        print("Page probe iOS=\(UIDevice.current.systemVersion) DNS=\(dnsName) DNS queries=\(counts.dns) DNS names=\(counts.names) TCP=\(counts.tcp) link-click-TCP=\(linkActivationTCP) UDP=\(counts.udp)")
        print("Page probe rows=\(rows)")
        XCTAssertEqual(counts.dns, 0, "The page looked up its run label over mDNS")

        let expected: [String: String] = [
            "runs": "ran",
            "origin": "null",
            "local-storage": "SecurityError",
            "indexeddb": "SecurityError",
            "own-fetch": "blocked",
            "fetch": "blocked",
            "xhr": "blocked",
            "websocket": "blocked",
            "eventsource": "blocked",
            "beacon": "blocked",
            "image": "blocked",
            "data-image": "onload 1x1",
            "frame": "blocked",
            "blank-frame": "blocked",
            "service-worker": "refused",
            "form": "blocked",
            "preconnect": "added",
            "script-navigation": "cancelled",
            "window": "null",
            "modal": "suppressed",
            "bridge": "none",
            "tap": "1",
        ]
        for (row, answer) in expected {
            XCTAssertEqual(rows[row], answer, "Page probe row \(row)")
        }
        XCTAssertTrue(["SecurityError", "refused"].contains(rows["cookie"] ?? ""),
                      "The page could read or write cookies")
        XCTAssertTrue(["SecurityError", "refused"].contains(rows["worker-data"] ?? ""),
                      "A data worker was allowed")
        XCTAssertTrue(["SecurityError", "refused"].contains(rows["worker-blob"] ?? ""),
                      "A blob worker was allowed")
        XCTAssertEqual(delegate.alertCount, 0, "The sandbox showed a script alert")
        XCTAssertNotNil(rows["script-click"], "The link-activation row did not run")
        XCTAssertEqual(gatedTCP, 0, "A gated TCP path reached the stand-in")
        for path in ["/fetch", "/xhr", "/websocket", "/eventsource", "/beacon", "/image",
                     "/frame", "/blank-frame", "/form", "/script-navigation", "/window"] {
            XCTAssertEqual(standIn.tcpCount(for: path), 0, "Gating TCP row \(path) leaked")
        }
        XCTAssertNotNil(rows["webrtc"], "WebRTC row did not run")
        print("Page probe WebRTC UDP datagrams=\(counts.udp)")
        print("Page probe link-activation TCP connections=\(linkActivationTCP)")
    }

    func testOnlyTheInitialDocumentAndTappedWebLinksAreAllowed() throws {
        let blank = try XCTUnwrap(URL(string: "about:blank"))
        let page = try XCTUnwrap(URL(string: "footplate-page://abc123/"))
        var firstLoad = true
        XCTAssertEqual(navigate(url: page, linkActivated: false, first: &firstLoad, pageURL: page), .allow)
        XCTAssertFalse(firstLoad, "The initial allowance is consumed as soon as the page URL is accepted")
        XCTAssertEqual(navigate(url: page, linkActivated: false, first: &firstLoad, pageURL: page), .cancel)
        XCTAssertEqual(navigate(url: page, linkActivated: true, first: &firstLoad, pageURL: page), .cancel)
        var notFirst = false
        XCTAssertEqual(navigate(url: blank, linkActivated: false, first: &notFirst, pageURL: page), .cancel)
        var unusedFirst = true
        XCTAssertEqual(navigate(url: blank, linkActivated: true, first: &unusedFirst, pageURL: page), .cancel)
        // A marked element's address is the page's own with a fragment, and
        // that is the one the first load is allowed.
        let marked = pageLocation(page, at: "a\"b")
        XCTAssertEqual(marked.absoluteString, "footplate-page://abc123/#a%22b")
        XCTAssertEqual(pageLocation(page, at: nil), page)
        var opening = true
        XCTAssertEqual(navigate(url: marked, linkActivated: false, first: &opening, pageURL: marked), .allow)
        for address in ["https://example.invalid/path", "http://example.invalid/path"] {
            let url = try XCTUnwrap(URL(string: address))
            var tapped = false
            XCTAssertEqual(navigate(url: url, linkActivated: true, first: &tapped, pageURL: page), .browse(url))
            var notTapped = false
            XCTAssertEqual(navigate(url: url, linkActivated: false, first: &notTapped, pageURL: page), .cancel)
            var redirect = true
            XCTAssertEqual(navigate(url: url, linkActivated: false, first: &redirect, pageURL: page), .cancel)
            XCTAssertTrue(redirect, "A refused redirect does not consume the initial-load allowance")
        }
        // A relative link to one of the page's own files names it: the page's
        // address is made up, so there is nothing to browse to.
        for (link, name) in [("day.mp4", "day.mp4"), ("night%20service.mp4", "night service.mp4"),
                             ("films/day+night.mp4?x=1#t=2", "day+night.mp4"), ("100%.mp4", "100%.mp4")] {
            let url = try XCTUnwrap(URL(string: link, relativeTo: marked)?.absoluteURL)
            var tapped = false
            XCTAssertEqual(navigate(url: url, linkActivated: true, first: &tapped, pageURL: marked), .file(name), link)
            var notTapped = false
            XCTAssertEqual(navigate(url: url, linkActivated: false, first: &notTapped, pageURL: marked), .cancel, link)
        }
        let mixedCaseHost = try XCTUnwrap(URL(string: "FOOTPLATE-PAGE://ABC123/night%20service.mp4"))
        var tappedMixedCaseHost = false
        XCTAssertEqual(
            navigate(url: mixedCaseHost, linkActivated: true, first: &tappedMixedCaseHost, pageURL: page),
            .file("night service.mp4")
        )
        // The page itself, a folder of it and another host of its scheme name
        // none.
        for link in ["#part", "?x=1", "./", "films/", "footplate-page://other/day.mp4"] {
            let url = try XCTUnwrap(URL(string: link, relativeTo: page)?.absoluteURL)
            var tapped = false
            XCTAssertEqual(navigate(url: url, linkActivated: true, first: &tapped, pageURL: page), .cancel, link)
        }
        // An outside address still browses, whatever its path ends in.
        let outside = try XCTUnwrap(URL(string: "https://example.invalid/day.mp4"))
        var tappedOutside = false
        XCTAssertEqual(navigate(url: outside, linkActivated: true, first: &tappedOutside, pageURL: page), .browse(outside))
        for address in ["file:///tmp/a", "data:text/html,body", "javascript:0", "tel:01234",
                        "yardr:page", "about:blank#fragment", "https:path"] {
            let url = try XCTUnwrap(URL(string: address))
            for activated in [false, true] {
                var first = true
                XCTAssertEqual(navigate(url: url, linkActivated: activated, first: &first), .cancel, address)
            }
        }
    }

    /// A mark outlines its own element whatever its id holds, and nothing in
    /// the id ends the rule or the element (footplate-ios-wcqx).
    func testTheMarkOutlinesItsElementWhateverItsIDHolds() async throws {
        XCTAssertTrue(pageMarkStyle("s-2", board: false).contains("[id=\"s\\2d 2\"]{outline:4px "))
        let id = "a\"]{}</style><b>x</b>é\\"
        let attribute = id.replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "<", with: "&lt;")
        let html = "<!doctype html><html><head></head><body><div id=\"\(attribute)\">one</div><div id=\"b\">two</div></body></html>"
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
        web.loadHTMLString(html + pageMarkStyle(id, board: true), baseURL: nil)
        // The blank document before it is complete already, so the wait is for
        // the page's own two elements.
        let deadline = ContinuousClock.now + .seconds(10)
        var loaded = ""
        while ContinuousClock.now < deadline, loaded != "2" {
            loaded = (try? await callJavaScript("return String(document.querySelectorAll('div').length)", on: web)) ?? ""
            if loaded != "2" { try await Task.sleep(for: .milliseconds(20)) }
        }
        let seen = try await callJavaScript("""
            const [a, b] = document.querySelectorAll('div');
            return [getComputedStyle(a).outlineStyle, getComputedStyle(a).outlineWidth, getComputedStyle(b).outlineStyle,
                    document.querySelectorAll('style').length, document.querySelectorAll('b').length].join(' ');
            """, on: web)
        XCTAssertEqual(seen, "solid 12px none 1 0")
    }

    func testDataOnlyContentRuleCompiles() async throws {
        let store = try XCTUnwrap(WKContentRuleListStore.default())
        let id = "footplate-page-test"
        _ = try await store.compileContentRuleList(forIdentifier: id, encodedContentRuleList: pageContentRules)
        try await store.removeContentRuleList(forIdentifier: id)
    }

    func testPolicyPrecedesPageContent() {
        XCTAssertTrue(pageHeaderPolicy.hasPrefix("sandbox allow-top-navigation-by-user-activation; "))
        XCTAssertTrue(pageHeaderPolicy.contains("frame-ancestors 'none'"))
        XCTAssertFalse(pageHeaderPolicy.contains("allow-scripts"))
        XCTAssertFalse(pageHeaderPolicy.contains("allow-same-origin"))
        XCTAssertTrue(pageContentRules.contains("^footplate-page:"))
        let page = URL(string: "footplate-page://abc123/")!
        let response = pageResponse(for: page)
        XCTAssertEqual(response.url, page)
        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(response.value(forHTTPHeaderField: "Content-Type"), "text/html; charset=utf-8")
        XCTAssertEqual(response.value(forHTTPHeaderField: "Content-Security-Policy"), pageHeaderPolicy)
        XCTAssertEqual(response.value(forHTTPHeaderField: "Connection-Allowlist"), "(response-origin)")
        XCTAssertEqual(response.value(forHTTPHeaderField: "Cross-Origin-Resource-Policy"), "same-origin")
        XCTAssertEqual(response.value(forHTTPHeaderField: "Referrer-Policy"), "no-referrer")
        XCTAssertEqual(response.value(forHTTPHeaderField: "X-Content-Type-Options"), "nosniff")
        XCTAssertEqual(response.value(forHTTPHeaderField: "Cache-Control"), "no-store")
        let scripted = "sandbox allow-scripts; default-src 'none'; script-src 'unsafe-inline'; connect-src 'none'; frame-src 'none'; child-src 'none'; worker-src 'none'; webrtc 'block'; object-src 'none'; font-src 'none'; media-src 'none'; img-src data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
        let running = pageResponse(for: page, scriptedPolicy: scripted)
        XCTAssertEqual(running.value(forHTTPHeaderField: "Content-Security-Policy"), scripted)
        // With films the players are let at the page's address. The inert
        // page's sandbox runs scripts then, which `script-src` still refuses
        // (footplate-ios-7syp); the yard's policy differs in `media-src` alone.
        let films = pageResponse(for: page, films: true)
        XCTAssertEqual(films.value(forHTTPHeaderField: "Content-Security-Policy"), pageHeaderPolicy
            .replacingOccurrences(of: "media-src 'none'", with: "media-src 'self'")
            .replacingOccurrences(of: "sandbox allow-top-navigation", with: "sandbox allow-scripts allow-top-navigation"))
        XCTAssertTrue(films.value(forHTTPHeaderField: "Content-Security-Policy")?.contains("script-src 'none'; ") == true)
        XCTAssertFalse(films.value(forHTTPHeaderField: "Content-Security-Policy")?.contains("allow-same-origin") == true)
        XCTAssertEqual(pageResponse(for: page, scriptedPolicy: scripted, films: true)
            .value(forHTTPHeaderField: "Content-Security-Policy"),
            scripted.replacingOccurrences(of: "media-src 'none'", with: "media-src 'self'"))
        var others = films.allHeaderFields as NSDictionary as? [String: String]
        others?["Content-Security-Policy"] = pageHeaderPolicy
        XCTAssertEqual(others, response.allHeaderFields as NSDictionary as? [String: String])
    }

    func testAVideoHoldsItsFilmUntilItsPlay() {
        for (page, held) in [
            ("<video src=a.mp4>", "<video preload=none  src=a.mp4>"),
            ("<VIDEO autoplay>", "<VIDEO preload=none  autoplay>"),
            ("<video>", "<video preload=none >"),
            ("<video/src=a.mp4>", "<video preload=none /src=a.mp4>"),
            ("<video\n preload=auto>", "<video preload=none \n preload=auto>"),
            ("<video-player> <videos> video", "<video-player> <videos> video"),
        ] {
            XCTAssertEqual(withFilmsHeld(page), held)
        }
    }

    func testAFilmIsAnsweredByItsNameOnThePagesOwnHost() async throws {
        let yard = FakeFollowed()
        let walk = Data("walk".utf8), night = Data("night service".utf8), other = Data("other".utf8)
        yard.blobs = [sha256Hex(walk): walk, sha256Hex(night): night, sha256Hex(other): other]
        // The first of two with one name is meant.
        let films = filmsOf(yard, [("walk.mp4", walk), ("night service.mp4", night), ("walk.mp4", other)])
        let handler = PageSchemeHandler(url: filmPage, html: Data(), films: films)
        defer { handler.close() }
        let web = WKWebView()
        for (address, bytes) in [
            ("footplate-page://abc123/walk.mp4", walk),
            ("footplate-page://abc123/night%20service.mp4", night),
            ("footplate-page://ABC123/films/walk.mp4?t=1#t=2", walk),
        ] {
            let task = SchemeTask(address)
            handler.webView(web, start: task)
            try await waitFor(address) { task.finished }
            XCTAssertEqual(task.response?.statusCode, 200, address)
            XCTAssertEqual(task.body, bytes, address)
        }
        let posted = SchemeTask("footplate-page://abc123/walk.mp4", method: "POST")
        let refused = ["footplate-page://abc123/day.mp4", "footplate-page://abc123/WALK.mp4",
                       "footplate-page://abc123/walk.mp4/", "footplate-page://other/walk.mp4",
                       "footplate-page://other/", "footplate-page://abc123/night+service.mp4"]
        for task in refused.map({ SchemeTask($0) }) + [posted] {
            handler.webView(web, start: task)
            XCTAssertNotNil(task.failure, task.request.url?.absoluteString ?? "")
            XCTAssertNil(task.response)
        }
        // A page whose version has no film is answered at its own address alone.
        let plain = PageSchemeHandler(url: filmPage, html: Data("<video src=walk.mp4>".utf8))
        let whole = SchemeTask("footplate-page://abc123/"), none = SchemeTask("footplate-page://abc123/walk.mp4")
        plain.webView(web, start: whole)
        plain.webView(web, start: none)
        XCTAssertEqual(whole.body, Data("<video src=walk.mp4>".utf8))
        XCTAssertEqual(whole.response?.value(forHTTPHeaderField: "Content-Security-Policy"), pageHeaderPolicy)
        XCTAssertNotNil(none.failure)
    }

    func testAFilmsRangeIsAnsweredWithItsBytesAlone() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("0123456789".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let url = try XCTUnwrap(URL(string: "footplate-page://abc123/walk.mp4"))
        let cases: [(String?, Int, String?, String)] = [
            (nil, 200, nil, "0123456789"),
            ("bytes=0-9", 206, "bytes 0-9/10", "0123456789"),
            ("bytes=3-6", 206, "bytes 3-6/10", "3456"),
            ("bytes=0-1", 206, "bytes 0-1/10", "01"),
            ("bytes=4-", 206, "bytes 4-9/10", "456789"),
            ("bytes=-3", 206, "bytes 7-9/10", "789"),
            ("bytes=8-99", 206, "bytes 8-9/10", "89"),
            ("bytes=10-", 416, "bytes */10", ""),
            ("bytes=12-20", 416, "bytes */10", ""),
            ("bytes=-0", 416, "bytes */10", ""),
            // What is no single range of bytes is answered whole.
            ("bytes=5-2", 200, nil, "0123456789"),
            ("bytes=0-1,4-5", 200, nil, "0123456789"),
            ("bytes=a-", 200, nil, "0123456789"),
            ("items=0-1", 200, nil, "0123456789"),
        ]
        for (range, status, contentRange, body) in cases {
            let answer = try filmAnswer(file, kind: "video/mp4", range: range, at: url)
            let said = range ?? "no range"
            XCTAssertEqual(answer.response.statusCode, status, said)
            XCTAssertEqual(answer.body, Data(body.utf8), said)
            XCTAssertEqual(answer.response.value(forHTTPHeaderField: "Content-Range"), contentRange, said)
            XCTAssertEqual(answer.response.value(forHTTPHeaderField: "Content-Length"), String(body.utf8.count), said)
            XCTAssertEqual(answer.response.value(forHTTPHeaderField: "Content-Type"), "video/mp4", said)
            XCTAssertEqual(answer.response.value(forHTTPHeaderField: "X-Content-Type-Options"), "nosniff", said)
            XCTAssertEqual(answer.response.value(forHTTPHeaderField: "Cache-Control"), "no-store", said)
            XCTAssertNil(answer.response.value(forHTTPHeaderField: "Access-Control-Allow-Origin"), said)
        }
    }

    func testAStoppedFilmRequestIsAnsweredNothing() async throws {
        let yard = FakeFollowed()
        let walk = Data("walk".utf8)
        yard.holdNextBlob = true
        let handler = PageSchemeHandler(url: filmPage, html: Data(), films: filmsOf(yard, [("walk.mp4", walk)]))
        defer { handler.close() }
        let web = WKWebView()
        let stopped = SchemeTask("footplate-page://abc123/walk.mp4")
        handler.webView(web, start: stopped)
        try await waitFor("the film is asked for") { yard.blobHeld }
        handler.webView(web, stop: stopped)
        // A second request waits for the same fetch, and is answered.
        let standing = SchemeTask("footplate-page://abc123/walk.mp4")
        handler.webView(web, start: standing)
        yard.releaseBlob(walk)
        try await waitFor("the second is answered") { standing.finished }
        // Long enough for the first one's answer, were it given.
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(stopped.calls, 0)
        XCTAssertEqual(standing.body, walk)
    }

    func testAViewFetchesAFilmOnceAndRemovesItWhenItGoes() async throws {
        let yard = FakeFollowed()
        let walk = Data("walk".utf8)
        yard.blobs = [sha256Hex(walk): walk]
        let handler = PageSchemeHandler(url: filmPage, html: Data(), films: filmsOf(yard, [
            ("walk.mp4", walk), ("again.mp4", walk), ("gone.mp4", Data("gone".utf8)),
        ]))
        let web = WKWebView()
        for (name, range) in [("walk.mp4", "bytes=0-1"), ("walk.mp4", "bytes=2-"), ("again.mp4", nil),
                              ("gone.mp4", nil), ("gone.mp4", nil)] {
            let task = SchemeTask("footplate-page://abc123/" + name, range: range)
            handler.webView(web, start: task)
            try await waitFor(name) { task.finished || task.failure != nil }
            XCTAssertEqual(task.failure != nil, name == "gone.mp4", name)
        }
        // One fetch a film, by its hash, a failed one too.
        XCTAssertEqual(yard.blobAsked, [sha256Hex(walk), sha256Hex(Data("gone".utf8))])
        XCTAssertTrue(handler.folder.path.hasPrefix(savesFolder.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: handler.folder.path))
        handler.close()
        XCTAssertFalse(FileManager.default.fileExists(atPath: handler.folder.path))
        let late = SchemeTask("footplate-page://abc123/walk.mp4")
        handler.webView(web, start: late)
        XCTAssertNotNil(late.failure)
    }

    /// In the page view's own web view, on a page with no scripts, a film is
    /// fetched at its play and not before, and plays; nothing else of the page
    /// starts to run (footplate-ios-7syp).
    func testAPagesFilmPlaysOnlyOncePlayed() async throws {
        let film = try Data(contentsOf: try XCTUnwrap(Bundle(for: Self.self).url(forResource: "film", withExtension: "mp4")))
        let yard = FakeFollowed()
        yard.blobs = [sha256Hex(film): film]
        var folder: URL?
        var films = filmsOf(yard, [("walk.mp4", film)])
        let fetch = films.fetch
        films.fetch = { folder = $1; return try await fetch($0, $1) }
        // Everything that could play, run or go by itself, scripts apart.
        let html = """
        <!doctype html><html><head><title>Walk</title>
        <meta http-equiv="refresh" content="0;url=walk.mp4">
        </head><body>
        <video id="walk" controls autoplay muted preload="auto" src="walk.mp4"></video>
        <video/src=walk.mp4 id="slash"></video>
        <video id="other" controls src="other.mp4"></video>
        <img src="nothing" onerror="document.title='handler ran'">
        <script>document.title='script ran'</script>
        </body></html>
        """
        let (window, web) = try await shown(html, films: films)
        defer { window.isHidden = true }
        let address = web.url
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(yard.blobAsked, [], "nothing fetched before a play")
        XCTAssertEqual(web.url, address, "the refresh went nowhere")
        let state = try await callJavaScript("""
            const walk = document.getElementById('walk'), slash = document.getElementById('slash');
            return [document.title, walk.preload, slash.preload, slash.getAttribute('src'), walk.currentTime].join(' ')
            """, on: web)
        XCTAssertEqual(state, "Walk none none walk.mp4 0")

        let other = try await callJavaScript(
            "return await document.getElementById('other').play().then(() => 'played', e => e.name)", on: web)
        XCTAssertEqual(other, "NotSupportedError", "a video naming no film of the version")
        _ = try await web.evaluateJavaScript("document.getElementById('walk').play(); true")
        try await eventually("the film's time moves on") {
            let time = try? await web.evaluateJavaScript("document.getElementById('walk').currentTime") as? Double
            return (time ?? 0) > 0.5
        }
        XCTAssertEqual(yard.blobAsked, [sha256Hex(film)], "fetched once, though the player asks for many ranges")
        _ = try await web.evaluateJavaScript(
            "const film = document.getElementById('walk'); film.pause(); film.webkitExitFullscreen(); true")
        try await eventually("the player is shut") {
            (try? await web.evaluateJavaScript("document.getElementById('walk').webkitDisplayingFullscreen") as? Bool) == false
        }

        // The view goes, and its films with it.
        let written = try XCTUnwrap(folder)
        XCTAssertTrue(FileManager.default.fileExists(atPath: written.path))
        (window.rootViewController as? UIHostingController<AnyView>)?.rootView = AnyView(EmptyView())
        try await waitFor("the folder is removed") { !FileManager.default.fileExists(atPath: written.path) }

        // The page's policy holds its script by itself, were the app's switch
        // for a page's scripts on. No delegate here to stop the refresh, which
        // the sandbox that runs scripts lets through, so it goes.
        let unrefreshed = html.replacingOccurrences(of: "http-equiv", with: "name")
        let configuration = WKWebViewConfiguration()
        let handler = PageSchemeHandler(url: filmPage, html: Data(unrefreshed.utf8), films: films)
        configuration.setURLSchemeHandler(handler, forURLScheme: "footplate-page")
        let unswitched = WKWebView(frame: .zero, configuration: configuration)
        defer { handler.close() }
        unswitched.load(URLRequest(url: filmPage))
        try await eventually("the page is read") {
            (try? await unswitched.evaluateJavaScript("document.readyState === 'complete' && !!document.getElementById('walk')") as? Bool) == true
        }
        try await Task.sleep(for: .milliseconds(500))
        let title = try await unswitched.evaluateJavaScript("document.title") as? String
        XCTAssertEqual(title, "Walk")
    }

    /// An MP4 can name media elsewhere, by a track's data reference or as a
    /// reference movie. In the page view neither reaches the address.
    func testAFilmThatNamesMediaElsewhereReachesNothing() async throws {
        let standIn = try PageProbeStandIn()
        let base = "http://127.0.0.1:\(standIn.port)"
        let film = try Data(contentsOf: try XCTUnwrap(Bundle(for: Self.self).url(forResource: "film", withExtension: "mp4")))
        let media = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        try film.write(to: media)
        defer { try? FileManager.default.removeItem(at: media) }
        /// The frame `movie` shows to a player that restricts no reference.
        func unrestricted(_ movie: Data) async throws -> CGImage {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
            try movie.write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let asset = AVURLAsset(url: file, options: [AVURLAssetReferenceRestrictionsKey: NSNumber(value: 0)])
            return try await AVAssetImageGenerator(asset: asset)
                .image(at: CMTime(seconds: 1, preferredTimescale: 600)).image
        }
        // Both are references a player follows: to a file, each draws its frame.
        for movie in [referencing(film, to: media.absoluteString), referenceMovie(to: media.absoluteString)] {
            let width = try await unrestricted(movie).width
            XCTAssertEqual(width, 320)
        }
        // And a reference movie is followed to an address, where nothing stops it.
        _ = try? await unrestricted(referenceMovie(to: base + "/followed.mp4"))
        try await waitFor("the address is reached") { standIn.tcpCount(for: "/followed.mp4") > 0 }

        for (path, naming) in [("/data.mp4", referencing(film, to: base + "/data.mp4")),
                               ("/movie.mp4", referenceMovie(to: base + "/movie.mp4"))] {
            let yard = FakeFollowed()
            yard.blobs = [sha256Hex(naming): naming]
            let (window, web) = try await shown(
                "<!doctype html><title>Walk</title><video id=walk controls src=walk.mp4></video>",
                films: filmsOf(yard, [("walk.mp4", naming)]))
            defer { window.isHidden = true }
            let played = try await callJavaScript(
                "return await document.getElementById('walk').play().then(() => 'played', e => e.name)", on: web)
            XCTAssertEqual(yard.blobAsked, [sha256Hex(naming)], "the film itself was read")
            XCTAssertEqual(played, "NotSupportedError", path)
            try await Task.sleep(for: .seconds(2))
            XCTAssertEqual(standIn.tcpCount(for: path), 0, path)
        }
    }

    func testPageKeyVectors() {
        let cases = [
            ("https://yard.example.net", "yard.example.net", "yd-hqz1", "c3cb3963df95f1618d02d140051c40e1"),
            ("https://yard.example.net", "yard-example.net", "yd-hqz1", "c6e31ec11ddf0f26c4cec198368d39dc"),
            ("https://other.example.net", "yard.example.net", "yd-hqz1", "0d316db726bc6793c88dfd91edce84c9"),
            ("https://yard.example.net", "yard.example.net", "yd-xf7j", "496972d2d577e05e2e388232f727ef0b"),
        ]
        for (origin, name, bead, key) in cases {
            XCTAssertEqual(pageKey(origin: origin, name: name, bead: bead), key)
        }
    }
}
