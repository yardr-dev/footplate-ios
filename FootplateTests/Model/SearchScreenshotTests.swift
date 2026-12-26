@testable import Footplate
import SwiftUI
import UIKit
import XCTest

// The yard's search rendered in the simulator against a fake-followed yard (the
// bead's screenshots): rows of all four kinds with what is said under them and
// the row that looks further, nothing found, and a yard too old to search, in
// light and dark, and the rows at the largest text size. Hand-run for the bead
// note; the gate runs it too, and it only asserts that the screens render
// non-empty at phone size. The PNGs land in `TEST_RUNNER_SEARCH_SHOTS_DIR`, or
// the temporary directory's `search-shots` where that names none.
@MainActor
final class SearchScreenshotTests: XCTestCase {
    func testSearchScreenRenders() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "no window scene to render in"
        )
        let yard = FakeFollowed()
        yard.up(Loaded(
            me: Me(user: "jo", saidBy: "phone", yard: "laptop"), head: 1, settings: Settings(),
            user: User(name: "jo"), crew: [], users: [], inbox: Inbox(), notifications: Notifications(),
            asks: OpenQueue()
        ))
        yard.found = ["release": Found(
            beads: [
                FoundBead(id: "yd-4k2m", title: "Publish the release notes for the autumn timetable", depot: "yard", stage: "decide", status: "open"),
                FoundBead(id: "yd-7h9q", title: "Announce a release train", depot: "yard", stage: "new", status: "open", inside: "note"),
                FoundBead(id: "yd-9w1x", title: "Cut the release branch", depot: "yard", stage: "merged", status: "closed", inside: "text"),
            ],
            depots: [FoundName(name: "release-tools")],
            lines: [FoundLine(name: "release", depot: "yard")],
            crew: [FoundName(name: "release-manager")],
            more: 4, cut: true
        )]
        let followers: [String: any Followed] = ["laptop": yard]
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: "https://edge.example")
        records.keepSession(account: "jo@example.com", handle: "jo", session: "ory_st_search")
        records.keepYard(PairedYard(name: "laptop", yard: "laptop", user: "jo", device: "pixel", token: "yardr-dev-laptop-1"))
        let nav = Nav(place: .decide, records: records)
        let mailroom = Mailroom()
        mailroom.setFollowers(followers)
        let line = LineModel(
            followers: { followers }, records: records,
            pairer: Pairer(edge: try FakeYard().edge(), records: records), nav: nav,
            conversation: ConversationModel(mailroom: mailroom), origins: { _ in "https://edge.example" }
        )
        let dir = ProcessInfo.processInfo.environment["SEARCH_SHOTS_DIR"]
            .map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("search-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let phone = CGSize(width: 402, height: 874)

        /// The search as it stands with `words` asked: answered, or refused
        /// with `refusal`, drawn once the answer is in.
        func draw(
            _ name: String, words: String, refusal: ApiError? = nil,
            style: UIUserInterfaceStyle, text: DynamicTypeSize = .large
        ) async throws {
            yard.searchRefuse = refusal
            let answered = yard.searchesAnswered
            let model = SearchModel(yard: "laptop", followers: { followers }, nav: nav, line: line)
            model.query = words
            model.search()
            try await waitFor("the answer") { yard.searchesAnswered > answered }
            try await renderScreenshot(
                SearchScreen(model: model, line: line, onCancel: {}).environment(\.dynamicTypeSize, text),
                scene: scene, size: phone, style: style, to: dir.appendingPathComponent("\(name).png")
            )
        }

        for (style, word) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
            try await draw("results-\(word)", words: "release", style: style)
            try await draw("nothing-\(word)", words: "zeppelin", style: style)
            try await draw("too-old-\(word)", words: "release", refusal: .refused(code: "error", message: "no such method Search"), style: style)
            try await draw("results-ax5-\(word)", words: "release", style: style, text: .accessibility5)
        }
    }
}
