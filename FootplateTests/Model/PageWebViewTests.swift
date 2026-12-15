@testable import Footplate
import WebKit
import XCTest

@MainActor
final class PageWebViewTests: XCTestCase {
    func testOnlyTheInitialDocumentAndTappedWebLinksAreAllowed() throws {
        let blank = try XCTUnwrap(URL(string: "about:blank"))
        let page = try XCTUnwrap(URL(string: "footplate-page://abc123/"))
        XCTAssertEqual(navigate(url: page, linkActivated: false, first: true, pageURL: page), .allow)
        XCTAssertEqual(navigate(url: page, linkActivated: false, first: false, pageURL: page), .cancel)
        XCTAssertEqual(navigate(url: page, linkActivated: true, first: true, pageURL: page), .cancel)
        XCTAssertEqual(navigate(url: blank, linkActivated: false, first: false), .cancel)
        XCTAssertEqual(navigate(url: blank, linkActivated: true, first: true), .cancel)
        for address in ["https://example.invalid/path", "http://example.invalid/path"] {
            let url = try XCTUnwrap(URL(string: address))
            XCTAssertEqual(navigate(url: url, linkActivated: true, first: false, pageURL: page), .browse(url))
            XCTAssertEqual(navigate(url: url, linkActivated: false, first: false, pageURL: page), .cancel)
            XCTAssertEqual(navigate(url: url, linkActivated: false, first: true, pageURL: page), .cancel)
        }
        for address in ["file:///tmp/a", "data:text/html,body", "javascript:0", "tel:01234",
                        "yardr:page", "about:blank#fragment", "https:path"] {
            let url = try XCTUnwrap(URL(string: address))
            for activated in [false, true] {
                XCTAssertEqual(navigate(url: url, linkActivated: activated, first: true), .cancel, address)
            }
        }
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
