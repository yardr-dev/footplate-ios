import SwiftUI
import WebKit

enum PageNavigation: Equatable {
    case allow
    case browse(URL)
    case cancel
}

func navigate(url: URL, linkActivated: Bool, first: Bool) -> PageNavigation {
    if first, !linkActivated, url.absoluteString == "about:blank" { return .allow }
    guard linkActivated, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
          let host = url.host, !host.isEmpty else { return .cancel }
    return .browse(url)
}

let pageContentRules = """
[{"trigger":{"url-filter":".*"},"action":{"type":"block"}},{"trigger":{"url-filter":"^data:"},"action":{"type":"ignore-previous-rules"}}]
"""

// The yard's pagePolicy and Android's PAGE_POLICY. The sandbox and
// frame-ancestors directives are unavailable in a meta policy.
let pagePolicy = "default-src 'none'; script-src 'none'; connect-src 'none'; frame-src 'none'; child-src 'none'; object-src 'none'; font-src 'none'; media-src 'none'; img-src data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"

// Recognize a head only within a well-formed opening prefix. A later
// match could be inside an attribute, a comment or the document body.
private let htmlSpace = #"[\t\n\f\r ]"#
private let htmlGap = #"(?:\#(htmlSpace)++|<!--[^>]*?-->)*+"#
private let htmlAttributeValue = #"(?:"[^"]*+"|'[^']*+'|[^\t\n\f\r "'=<>`]+)"#
private let htmlAttributes = #"(?:\#(htmlSpace)++[a-zA-Z_:][a-zA-Z0-9_.:-]*+(?:\#(htmlSpace)*+=\#(htmlSpace)*+\#(htmlAttributeValue))?)*+\#(htmlSpace)*/?>"#

func withPolicy(_ html: String) -> String {
    let meta = #"<meta http-equiv="Content-Security-Policy" content="\#(pagePolicy)">"#
    let prefix = #"\A\uFEFF?\#(htmlGap)(?:<!doctype\#(htmlSpace)+html\#(htmlSpace)*>\#(htmlGap))?(?:<html\#(htmlAttributes)\#(htmlGap))?"#
    if let head = html.range(of: prefix + "<head" + htmlAttributes, options: [.regularExpression, .caseInsensitive]) {
        return String(html[..<head.upperBound]) + meta + html[head.upperBound...]
    }
    let at = html.range(of: prefix, options: [.regularExpression, .caseInsensitive])?.upperBound ?? html.startIndex
    return String(html[..<at]) + "<head>" + meta + "</head>" + html[at...]
}

struct PageHTML: View {
    let file: BlobRef
    /// The page fills the screen under the bar. A caller that leaves this
    /// false keeps the fixed height.
    var fill: Bool = false
    let read: () async -> String?

    @State private var content: (html: String, rules: WKContentRuleList)?
    @State private var failed = false

    var body: some View {
        Group {
            if let content {
                if fill {
                    PageWebView(html: content.html, rules: content.rules)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else {
                    PageWebView(html: content.html, rules: content.rules)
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

private struct PageWebView: UIViewRepresentable {
    let html: String
    let rules: WKContentRuleList
    @Environment(\.openURL) private var openURL

    func makeCoordinator() -> Coordinator {
        Coordinator(openURL: openURL)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.websiteDataStore = .nonPersistent()
        configuration.dataDetectorTypes = []
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.allowsInlineMediaPlayback = false
        configuration.userContentController.add(rules)

        let view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsLinkPreview = false
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.loadHTMLString(withPolicy(html), baseURL: nil)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.openURL = openURL
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.navigationDelegate = nil
        view.uiDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var openURL: OpenURLAction
        private var first = true

        init(openURL: OpenURLAction) {
            self.openURL = openURL
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            switch navigate(
                url: url,
                linkActivated: action.sourceFrame.isMainFrame && action.navigationType == .linkActivated,
                first: first && action.targetFrame?.isMainFrame == true
            ) {
            case .allow:
                first = false
                return .allow
            case .browse(let url):
                openURL(url)
                return .cancel
            case .cancel:
                return .cancel
            }
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            nil
        }
    }
}
