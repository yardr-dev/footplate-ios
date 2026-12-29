@testable import Footplate
import XCTest

// The rules of a usage window, as footplate-android's LimitsTest has them
// (used up, over pace, the amount, the label and the time words), how the
// windows of `ProviderStatus` stand under the accounts of `Providers`, and
// the two answers as they come off the wire.
final class LimitsTests: XCTestCase {
    private let now = parseInstant("2026-10-08T12:00:00Z")!

    func testAWindowIsUsedUpAndOverPaceAsTheYardsIs() {
        XCTAssertTrue(UsageWindow(usedPercent: 100).usedUp)
        XCTAssertTrue(UsageWindow(usedPercent: 120).usedUp)
        XCTAssertFalse(UsageWindow(usedPercent: 99.9).usedUp)
        XCTAssertTrue(UsageWindow(used: 100, limit: 100).usedUp)
        XCTAssertTrue(UsageWindow(used: 10, limit: 10).usedUp)
        XCTAssertFalse(UsageWindow(used: 10, limit: 0).usedUp)
        XCTAssertFalse(UsageWindow(used: 0, limit: 0).usedUp)
        XCTAssertFalse(UsageWindow(label: "5h").usedUp)
        // A reset that has passed does not clear it.
        XCTAssertTrue(UsageWindow(usedPercent: 100, resetsAt: "2020-01-01T00:00:00Z").usedUp)

        XCTAssertFalse(UsageWindow(usedPercent: 80).overTarget)
        XCTAssertFalse(UsageWindow(usedPercent: 50, targetPercent: 50).overTarget)
        XCTAssertTrue(UsageWindow(usedPercent: 72, targetPercent: 50).overTarget)
        XCTAssertFalse(UsageWindow(targetPercent: 40, used: 40, limit: 100).overTarget)
        XCTAssertTrue(UsageWindow(targetPercent: 40, used: 41, limit: 100).overTarget)
        XCTAssertFalse(UsageWindow(used: 41, limit: 100).overTarget)
        XCTAssertTrue(UsageWindow(usedPercent: 100, targetPercent: 40).usedUp)
        XCTAssertTrue(UsageWindow(usedPercent: 100, targetPercent: 40).overTarget)
    }

    func testAWindowSaysItsAmountNameBarAndTimes() {
        XCTAssertEqual(UsageWindow(usedPercent: 46.2).amount, "46%")
        XCTAssertEqual(UsageWindow(usedPercent: 99.6).amount, "99%")
        XCTAssertEqual(UsageWindow(usedPercent: 100).amount, "100%")
        XCTAssertEqual(UsageWindow(used: 38, limit: 100).amount, "38 of 100")
        XCTAssertEqual(UsageWindow(used: 1.5, limit: 4).amount, "1.5 of 4")
        XCTAssertEqual(UsageWindow(label: "5h").amount, "")
        XCTAssertEqual(UsageWindow(usedPercent: 1e300).amount, "1000000%", "a number no Int holds does not trap")

        XCTAssertEqual(UsageWindow(label: "weekly", model: "Fable").name, "weekly Fable")
        XCTAssertEqual(UsageWindow(label: "5h").name, "5h")
        XCTAssertEqual(UsageWindow(label: "Weekly Fable", model: "Fable").name, "Weekly Fable")
        XCTAssertEqual(UsageWindow(label: "weekly", model: " Fable ").name, "weekly Fable")

        XCTAssertEqual(UsageWindow(usedPercent: 46).filled, 0.46, accuracy: 0.001)
        XCTAssertEqual(UsageWindow(used: 1, limit: 4).filled, 0.25, accuracy: 0.001)
        XCTAssertEqual(UsageWindow(used: 9, limit: 10).filled, 0.9, accuracy: 0.001)
        XCTAssertEqual(UsageWindow(usedPercent: 120).filled, 1)
        XCTAssertEqual(UsageWindow(label: "5h").filled, 0)
        XCTAssertEqual(UsageWindow(targetPercent: 38).tick, 0.38)
        XCTAssertEqual(UsageWindow(targetPercent: 120).tick, 1)
        XCTAssertNil(UsageWindow(usedPercent: 5).tick)
        XCTAssertFalse(UsageWindow(label: "5h").hasBar)
        XCTAssertFalse(UsageWindow(used: 3, limit: 0).hasBar)
        XCTAssertTrue(UsageWindow(targetPercent: 40).hasBar)
        XCTAssertTrue(UsageWindow(used: 3, limit: 9).hasBar)

        func resets(_ at: String) -> String { UsageWindow(resetsAt: at).resets(at: now) }
        XCTAssertEqual(resets("2026-10-08T14:10:00Z"), "resets in 2h 10m")
        XCTAssertEqual(resets("2026-10-08T14:00:00Z"), "resets in 2h")
        XCTAssertEqual(resets("2026-10-08T12:00:30Z"), "resets in 1m")
        XCTAssertEqual(resets("2026-10-11T16:00:00Z"), "resets in 3d 4h")
        XCTAssertEqual(resets("2026-10-09T12:00:00Z"), "resets in 1d")
        XCTAssertEqual(resets("2026-10-08T11:00:00Z"), "", "a reset that has passed says nothing")
        XCTAssertEqual(resets(""), "")
        XCTAssertEqual(resets("soon"), "")

        XCTAssertEqual(asOf("2026-10-08T11:55:00Z", now: now), "as of 5m ago")
        XCTAssertEqual(asOf("2026-10-08T11:59:40Z", now: now), "as of now")
        XCTAssertEqual(asOf("2026-10-08T07:00:00Z", now: now), "as of 5h ago")
        XCTAssertEqual(asOf("2026-10-05T12:00:00Z", now: now), "as of 3d ago")
        XCTAssertEqual(asOf("2026-10-08T12:05:00Z", now: now), "as of now")
        XCTAssertEqual(asOf("", now: now), "")
        XCTAssertEqual(asOf("long ago", now: now), "")
    }

    // An account takes the rows of its sources that name its provider and its
    // login, and two accounts may take one. A row no account takes stands after
    // them under its provider alone, and no login is in any text.
    func testTheWindowsGoToTheAccountBySourceProviderAndLogin() {
        func account(_ kind: String, _ login: String, _ name: String, sources: [String] = ["aiquokka"]) -> ProviderAccount {
            ProviderAccount(provider: "claude", label: "Anthropic", kind: kind, login: login, name: name, sources: sources)
        }
        func row(_ source: String, _ provider: String, _ login: String, _ label: String, at: String = "", plan: String = "", unknown: String = "") -> ProviderLimits {
            ProviderLimits(
                source: source, provider: provider, login: login, at: at, plan: plan,
                windows: unknown.isEmpty ? [UsageWindow(label: label)] : [], unknown: unknown
            )
        }
        var groups = account("claude", "ambient", "jo@example.com")
        groups.groups = ["builders", "reviewers"]
        groups.crew = ["yardmaster"]
        var night = account("claude", "env:7c1a44d0", "own sign-in of nightshift", sources: ["aiquokka", "other"])
        night.groups = ["nightshift"]
        var mirror = account("opencode", "ambient", "your sign-in")
        mirror.crew = ["porter", "shaper"]
        let lost = account("codex", "unknown:porter", "not known", sources: [])
        let sections = usageSections(
            accounts: [groups, night, mirror, lost],
            limits: [
                row("aiquokka", "claude", "ambient", "5h", at: "2026-10-08T11:00:00Z", plan: "Max"),
                row("aiquokka", "claude", "env:7c1a44d0", "weekly", at: "2026-10-08T11:30:00Z", unknown: "source aiquokka: not logged in"),
                row("other", "claude", "env:7c1a44d0", "daily", at: "2026-10-08T09:00:00Z", plan: "Pro"),
                row("another", "claude", "ambient", "a source none of them is"),
                row("aiquokka", "moonshot", "ambient", "another provider"),
                row("aiquokka", "claude", "env:99", "another login"),
            ]
        ) { $0.name == "not known" }

        XCTAssertEqual(sections.map(\.title), [
            "Anthropic · jo@example.com", "Anthropic · own sign-in of nightshift", "Anthropic · your sign-in",
            "Anthropic · not known", "claude", "moonshot", "claude",
        ])
        XCTAssertEqual(sections.map { $0.windows.map(\.label) }, [
            ["5h"], ["daily"], ["5h"], [], ["a source none of them is"], ["another provider"], ["another login"],
        ])
        XCTAssertEqual(sections.map(\.runs), [
            "groups builders, reviewers · crew yardmaster", "group nightshift", "crew porter, shaper", "", "", "", "",
        ])
        XCTAssertEqual(sections.map(\.plan), ["Max", "Pro", "Max", "", "", "", ""])
        // The oldest time of the rows, so that none of the windows is older.
        XCTAssertEqual(sections[1].at, "2026-10-08T09:00:00Z")
        // A window stands, so the other source's failure says nothing.
        XCTAssertEqual(sections.map(\.reasons), Array(repeating: [], count: 7))
        XCTAssertEqual(sections.map(\.lost), [false, false, false, true, false, false, false])
        XCTAssertEqual(sections.map(\.id), Array(0..<7))
        assertNoDigest(sections)

        // An account with no windows says the yard's reason where a row has one.
        let failed = usageSections(
            accounts: [account("claude", "ambient", "your sign-in")],
            limits: [row("aiquokka", "claude", "ambient", "", unknown: "source aiquokka: not logged in")]
        ) { _ in false }
        XCTAssertEqual(failed.map(\.reasons), [["source aiquokka: not logged in"]])
        XCTAssertEqual(failed.map(\.windows), [[]])
        XCTAssertEqual(usageSections(accounts: [account("claude", "ambient", "x")], limits: []) { _ in false }.map(\.reasons), [[]])
    }

    func testTheAnswersAreReadWithEveryOptionalFieldLeftOut() throws {
        func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
            try JSONDecoder().decode(type, from: Data(json.utf8))
        }
        let bare = try decode(ProviderStatusBoard.self, #"{"limits":[{"provider":"claude","windows":[{"label":"weekly"}]}],"kinds":[],"paused":[],"signed_out":[]}"#)
        XCTAssertEqual(bare.limits, [ProviderLimits(provider: "claude", windows: [UsageWindow(label: "weekly")])])
        XCTAssertEqual(try decode(ProviderStatusBoard.self, #"{"limits":null}"#), ProviderStatusBoard())
        XCTAssertEqual(try decode(ProviderStatusBoard.self, "{}"), ProviderStatusBoard())
        let numbers = try decode(ProviderStatusBoard.self, #"{"limits":[{"windows":[{"label":"5h","used_percent":100,"target_percent":40.5,"used":38,"limit":100,"model":"Fable","resets_at":"2026-10-08T09:30:00Z"}]}]}"#)
        XCTAssertEqual(numbers.limits.first?.windows, [
            UsageWindow(label: "5h", model: "Fable", usedPercent: 100, targetPercent: 40.5, resetsAt: "2026-10-08T09:30:00Z", used: 38, limit: 100),
        ])

        // A yard from before the accounts tells none, which is not an empty list.
        let older = try decode(ProvidersBoard.self, #"{"kinds":[{"kind":"claude","label":"Claude","ways":[],"signed_in":""}]}"#)
        XCTAssertNil(older.accounts)
        XCTAssertEqual(older.kinds.map(\.kind), ["claude"])
        XCTAssertEqual(try decode(ProvidersBoard.self, #"{"kinds":[],"accounts":[]}"#).accounts, [])
        let named = try decode(ProvidersBoard.self, #"""
        {"kinds":[],"accounts":[{"provider":"OpenAI","label":"OpenAI","kind":"codex","login":"ambient","name":"your sign-in",
        "way":"program","signed_in":"lost","lost_at":"2026-10-08T09:30:00Z","address":"","sources":[],"groups":["reviewers"],
        "crew":[],"crew_main":[]}]}
        """#)
        XCTAssertEqual(named.accounts, [
            ProviderAccount(
                provider: "OpenAI", label: "OpenAI", kind: "codex", login: "ambient", name: "your sign-in",
                way: "program", signedIn: "lost", groups: ["reviewers"]
            ),
        ])
    }
}

/// Fails where any text of the sections holds a login's digest.
func assertNoDigest(_ sections: [UsageSection], file: StaticString = #filePath, line: UInt = #line) {
    let texts = sections.flatMap { section in
        [section.title, section.plan, section.runs] + section.reasons
            + section.windows.flatMap { [$0.name, $0.amount] }
    }
    XCTAssertFalse(texts.contains { $0.contains("env:") || $0.contains("unknown:") }, "\(texts)", file: file, line: line)
}
