@testable import Footplate
import WebKit
import XCTest

@MainActor
final class PageWebViewTests: XCTestCase {
    func testOnlyTheInitialDocumentAndTappedWebLinksAreAllowed() throws {
        let blank = try XCTUnwrap(URL(string: "about:blank"))
        XCTAssertEqual(navigate(url: blank, linkActivated: false, first: true), .allow)
        XCTAssertEqual(navigate(url: blank, linkActivated: false, first: false), .cancel)
        XCTAssertEqual(navigate(url: blank, linkActivated: true, first: true), .cancel)
        for address in ["https://example.invalid/path", "http://example.invalid/path"] {
            let url = try XCTUnwrap(URL(string: address))
            XCTAssertEqual(navigate(url: url, linkActivated: true, first: false), .browse(url))
            XCTAssertEqual(navigate(url: url, linkActivated: false, first: false), .cancel)
            XCTAssertEqual(navigate(url: url, linkActivated: false, first: true), .cancel)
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
        let meta = #"<meta http-equiv="Content-Security-Policy" content="\#(pagePolicy)">"#
        let head = "<head>" + meta + "</head>"
        let cases = [
            ("<!doctype html><html><head>", "<title>Timetable</title></head></html>", meta),
            ("\u{FEFF}<!DOCTYPE HTML>\n<HTML lang='en'><HEAD data-note='a > b'>", "<title>Été</title></HEAD>", meta),
            ("<!-- Report --><!doctype html><html><!-- Notes --><head>", "<title>Timetable</title></head>", meta),
            ("<!doctype html><html>", "<body>Timetable</body></html>", head),
            ("", "<p>Timetable</p>", head),
            ("", "", head),
            ("", "<!-- <head> --><body>Timetable</body>", head),
            ("", #"<html id=x" ><head>Timetable"#, head),
            ("", "<!doctype html PUBLIC 'malformed><head>Timetable", head),
            ("", "\u{00A0}<head>Timetable", head),
        ]
        for (prefix, suffix, policy) in cases {
            XCTAssertEqual(withPolicy(prefix + suffix), prefix + policy + suffix)
        }
    }
}
