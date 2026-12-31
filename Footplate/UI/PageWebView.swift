import SwiftUI
import WebKit
import CryptoKit

enum PageNavigation: Equatable {
    case allow
    case browse(URL)
    /// A link of the page to a file of its own, by the file's name: the page's
    /// address is made up, so nothing is there to open.
    case file(String)
    case cancel
}

func navigate(url: URL, linkActivated: Bool, first: inout Bool, pageURL: URL? = nil) -> PageNavigation {
    if let pageURL, first, !linkActivated, url == pageURL {
        first = false
        return .allow
    }
    guard linkActivated else { return .cancel }
    if let pageURL, let name = ownFileName(url, page: pageURL) { return .file(name) }
    guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
          let host = url.host, !host.isEmpty else { return .cancel }
    return .browse(url)
}

/// The name of the page's own file that `url` names, as a relative link to it
/// resolves: the last element of the path on the page's scheme and host,
/// percent-decoded, without query or fragment. Nil for any other address, the
/// page's own among them.
private func ownFileName(_ url: URL, page: URL) -> String? {
    guard url.scheme?.lowercased() == page.scheme?.lowercased(),
          url.host?.lowercased() == page.host?.lowercased(),
          let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let last = parts.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false).last,
          !last.isEmpty else { return nil }
    return String(last).removingPercentEncoding ?? String(last)
}

let pageContentRules = """
[{"trigger":{"url-filter":".*"},"action":{"type":"block"}},{"trigger":{"url-filter":"^data:"},"action":{"type":"ignore-previous-rules"}},{"trigger":{"url-filter":"^footplate-page:"},"action":{"type":"ignore-previous-rules"}}]
"""

// The yard's pagePolicy and Android's PAGE_POLICY. The sandbox and
// frame-ancestors directives are unavailable in a meta policy.
let pagePolicy = "default-src 'none'; script-src 'none'; connect-src 'none'; frame-src 'none'; child-src 'none'; object-src 'none'; font-src 'none'; media-src 'none'; img-src data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"
let pageHeaderPolicy = "sandbox allow-top-navigation-by-user-activation; " + pagePolicy + "; frame-ancestors 'none'"
let pageResponseHeaders = [
    "Content-Type": "text/html; charset=utf-8",
    "Content-Security-Policy": pageHeaderPolicy,
    "Connection-Allowlist": "(response-origin)",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "Cache-Control": "no-store",
]

func pageResponse(for url: URL, scriptedPolicy: String = "") -> HTTPURLResponse {
    let policy = scriptedPolicy.isEmpty ? pageHeaderPolicy : scriptedPolicy
    var headers = pageResponseHeaders
    headers["Content-Security-Policy"] = policy
    return HTTPURLResponse(
        url: url,
        statusCode: 200,
        httpVersion: "HTTP/1.1",
        headerFields: headers
    )!
}

private func pageLength(_ value: String) -> Data {
    var length = UInt32(value.utf8.count).bigEndian
    return withUnsafeBytes(of: &length) { Data($0) } + Data(value.utf8)
}

func pageKey(origin: String, name: String, bead: String) -> String {
    var bytes = Data()
    bytes.append(pageLength(origin))
    bytes.append(pageLength(name))
    bytes.append(pageLength(bead))
    return SHA256.hash(data: bytes).prefix(16).map { String(format: "%02x", $0) }.joined()
}

func pageURL(origin: String, name: String, bead: String) -> URL {
    URL(string: "footplate-page://" + pageKey(origin: origin, name: name, bead: bead) + "/")!
}

/// The page's address at the element `anchor` names, where there is one: WebKit
/// scrolls to it as it loads, with no script.
func pageLocation(_ url: URL, at anchor: String?) -> URL {
    guard let anchor, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
    parts.fragment = anchor
    return parts.url ?? url
}

final class PageSchemeHandler: NSObject, WKURLSchemeHandler {
    let url: URL
    let html: Data
    let scriptedPolicy: String

    init(url: URL, html: Data, scriptedPolicy: String = "") {
        self.url = url
        self.html = html
        self.scriptedPolicy = scriptedPolicy
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        // The page's own address, at an element of it or not.
        let asked = urlSchemeTask.request.url
        var whole = asked.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        whole?.fragment = nil
        guard let asked, whole?.url == url,
              urlSchemeTask.request.httpMethod == nil || urlSchemeTask.request.httpMethod == "GET" else {
            urlSchemeTask.didFailWithError(URLError(.unsupportedURL))
            return
        }
        urlSchemeTask.didReceive(pageResponse(for: asked, scriptedPolicy: scriptedPolicy))
        urlSchemeTask.didReceive(html)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}

struct PageHTML: View {
    let file: BlobRef
    var origin: String = ""
    var name: String = ""
    var bead: String = ""
    var scriptedPolicy: String = ""
    /// The page fills the screen under the bar. A caller that leaves this
    /// false keeps the fixed height.
    var fill: Bool = false
    /// The deck the page is, nil for any other page.
    var deck: Deck? = nil
    /// The id of the element the page opens at, where it is marked.
    var anchor: String? = nil
    /// What a pull at the top of a page that fills the screen asks for, which
    /// the spinner waits on; nil where there is nothing to pull for.
    var pull: (@MainActor () async -> Void)? = nil
    /// A link of the page to a file of its own was tapped, by its name.
    var openFile: (String) -> Void = { _ in }
    let read: () async -> String?

    @State private var content: (html: String, rules: WKContentRuleList)?
    @State private var failed = false

    var body: some View {
        Group {
            if let content {
                if fill {
                    PageWebView(html: content.html, rules: content.rules,
                                pageURL: pageURL(origin: origin, name: name, bead: bead),
                                scriptedPolicy: scriptedPolicy, deck: deck,
                                board: file.pageKind == "board", anchor: anchor, pull: pull,
                                openFile: openFile)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else {
                    PageWebView(html: content.html, rules: content.rules,
                                pageURL: pageURL(origin: origin, name: name, bead: bead),
                                scriptedPolicy: scriptedPolicy, openFile: openFile)
                        .frame(maxWidth: .infinity)
                        .frame(height: 400)
                        .clipped()
                }
            } else if failed {
                VStack(alignment: .leading, spacing: 4) {
                    // A published page's file has no name, so the line says
                    // what it is.
                    Text(fileLine(file)).themeType(.label)
                    Text("This page cannot be shown here").themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                }
            } else {
                ProgressView().accessibilityLabel("Loading page")
            }
        }
        .task {
            guard content == nil, !failed else { return }
            // Older WebKit can preconnect or prefetch DNS past the content
            // rules (WebKit bug 289572, fixed on the Safari 18.6 branch).
            if #available(iOS 18.6, *),
               let html = await read(), !Task.isCancelled,
               let store = WKContentRuleListStore.default(),
               let rules = try? await store.compileContentRuleList(
                   forIdentifier: "footplate-page-v1", encodedContentRuleList: pageContentRules
               ), !Task.isCancelled {
                content = (html, rules)
            } else if !Task.isCancelled {
                failed = true
            }
        }
    }
}

struct PageWebView: View {
    let html: String
    let rules: WKContentRuleList
    let pageURL: URL
    let scriptedPolicy: String
    var deck: Deck? = nil
    var board = false
    var anchor: String? = nil
    var pull: (@MainActor () async -> Void)? = nil
    var openFile: (String) -> Void = { _ in }
    @State private var terminated = false
    @State private var reloadID = UUID()
    @State private var link: URL?
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            PageKitView(html: html, rules: rules, pageURL: pageURL,
                        reloadID: reloadID, scriptedPolicy: scriptedPolicy, deck: deck,
                        board: board, anchor: anchor,
                        // A presented deck is its slides alone.
                        pull: deck?.presenting == true ? nil : pull,
                        openFile: openFile, terminated: $terminated, link: $link)
            if terminated {
                VStack(spacing: 12) {
                    Text("This page stopped.")
                    Button("Reload") {
                        terminated = false
                        reloadID = UUID()
                    }
                }
                .padding(20)
                .background(.regularMaterial)
            }
        }
        .confirmationDialog(
            link?.host.flatMap { $0.isEmpty ? nil : $0 } ?? "Open link",
            isPresented: Binding(get: { link != nil }, set: { if !$0 { link = nil } })
        ) {
            Button("Open") {
                if let link { openURL(link) }
                link = nil
            }
            Button("Cancel", role: .cancel) { link = nil }
        } message: {
            if let link {
                Text(link.absoluteString)
            }
        }
    }
}

private struct PageKitView: UIViewRepresentable {
    let html: String
    let rules: WKContentRuleList
    let pageURL: URL
    let reloadID: UUID
    let scriptedPolicy: String
    let deck: Deck?
    let board: Bool
    let anchor: String?
    let pull: (@MainActor () async -> Void)?
    let openFile: (String) -> Void
    @Binding var terminated: Bool
    @Binding var link: URL?
    @Environment(\.openURL) private var openURL

    /// The address loaded: the page's own, at the marked element.
    private var address: URL { pageLocation(pageURL, at: anchor) }

    func makeCoordinator() -> Coordinator {
        Coordinator(openURL: openURL, openFile: openFile, pageURL: address, reloadID: reloadID,
                    terminated: $terminated, link: $link)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = !scriptedPolicy.isEmpty
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.websiteDataStore = .nonPersistent()
        configuration.dataDetectorTypes = []
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.allowsInlineMediaPlayback = false
        // A board is read zoomed, whatever its own viewport line allows.
        configuration.ignoresViewportScaleLimits = board
        configuration.userContentController.add(rules)
        let handler = PageSchemeHandler(url: pageURL, html: Data(html.utf8),
                                        scriptedPolicy: scriptedPolicy)
        context.coordinator.handler = handler
        configuration.setURLSchemeHandler(handler, forURLScheme: "footplate-page")

        let view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsLinkPreview = false
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        deck?.attach(view)
        if board {
            context.coordinator.fit = BoardFit()
            context.coordinator.fit?.attach(view)
        }
        context.coordinator.offer(pull, on: view)
        view.load(URLRequest(url: address))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.openURL = openURL
        context.coordinator.openFile = openFile
        context.coordinator.offer(pull, on: view)
        if context.coordinator.reloadID != reloadID {
            context.coordinator.reloadID = reloadID
            context.coordinator.first = true
            context.coordinator.fit?.reset()
            view.load(URLRequest(url: address))
        }
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.navigationDelegate = nil
        view.uiDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var openURL: OpenURLAction
        var openFile: (String) -> Void
        var handler: PageSchemeHandler?
        var fit: BoardFit?
        private var pull: (@MainActor () async -> Void)?
        let pageURL: URL
        var reloadID: UUID
        var first = true
        @Binding var terminated: Bool
        @Binding var link: URL?

        init(openURL: OpenURLAction, openFile: @escaping (String) -> Void, pageURL: URL, reloadID: UUID,
             terminated: Binding<Bool>, link: Binding<URL?>) {
            self.openURL = openURL
            self.openFile = openFile
            self.pageURL = pageURL
            self.reloadID = reloadID
            self._terminated = terminated
            self._link = link
        }

        /// Puts the pull at the top of `view`'s page, or takes it away where
        /// there is nothing to pull for. The spinner stands until `pull`
        /// returns.
        func offer(_ pull: (@MainActor () async -> Void)?, on view: WKWebView) {
            self.pull = pull
            let scroll = view.scrollView
            guard pull != nil else {
                if scroll.refreshControl != nil { scroll.refreshControl = nil }
                return
            }
            // A page shorter than the view is pulled too.
            scroll.alwaysBounceVertical = true
            guard scroll.refreshControl == nil else { return }
            let control = UIRefreshControl()
            control.addAction(UIAction { [weak self, weak control] _ in
                Task { @MainActor in
                    await self?.pull?()
                    control?.endRefreshing()
                }
            }, for: .valueChanged)
            scroll.refreshControl = control
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            let mainFrameTarget = action.targetFrame == nil || action.targetFrame?.isMainFrame == true
            let isFirstMainFrameLoad = first && mainFrameTarget
            var firstForNavigation = isFirstMainFrameLoad
            let navigation = navigate(
                url: url,
                linkActivated: action.sourceFrame.isMainFrame && action.navigationType == .linkActivated,
                first: &firstForNavigation,
                pageURL: pageURL
            )
            if isFirstMainFrameLoad { first = firstForNavigation }
            switch navigation {
            case .allow:
                return .allow
            case .browse(let url):
                link = url
                return .cancel
            case .file(let name):
                openFile(name)
                return .cancel
            case .cancel:
                return .cancel
            }
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            first = false
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            terminated = true
        }
    }
}
