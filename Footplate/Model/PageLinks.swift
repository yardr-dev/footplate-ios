import Foundation
import UIKit

// A kept page's address tapped in prose (footplate-ios-az6p, the twin of
// footplate-android-0r4z). The edge serves a kept page on a host of its own
// behind the edge's login, so a letter that names one sent the person to the
// browser to sign in again where the app was signed in already. An address
// that a paired yard lists, in the pages it keeps for this phone's user, opens
// in the page view instead; any other address, a stranger's page on the same
// domain among them, opens in the browser as it always did. The rows' own
// `host` is the one thing a match is made on, never the domain.

/// What an address names where it could be a kept page's: its host, in
/// lower case, and the version `/v/<n>/` names, nil for the current one.
struct PageAddress: Equatable, Sendable {
    var host: String
    var version: Int?
}

/// Where a kept page's address opens: the paired yard (by its name at the
/// edge) whose pages list it, the page's id, and the version the address
/// names, nil for the current one.
struct PageHit: Equatable, Sendable {
    var yard: String
    var id: String
    var version: Int?
}

/// `url` as a kept page's address, before any yard is asked: https in any
/// letter case, a host, no user name or password, no port but 443, and a path
/// of `/` or nothing (the current version) or `/v/<n>/` (version n), which is
/// what the host serves and all it serves
/// (yardr docs/design/2026-12-14-yardr-2az5-page-hosts.md, 3.3). A query or a
/// fragment changes nothing. Any other shape is none, and its tap goes to the
/// system at once with no yard asked.
func pageAddress(_ url: URL) -> PageAddress? {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          parts.scheme?.lowercased() == "https",
          let host = parts.host, !host.isEmpty,
          parts.user == nil, parts.password == nil,
          parts.port == nil || parts.port == 443
    else { return nil }
    if parts.path.isEmpty || parts.path == "/" {
        return PageAddress(host: host.lowercased(), version: nil)
    }
    guard let version = versionNamed(by: parts.path) else { return nil }
    return PageAddress(host: host.lowercased(), version: version)
}

/// The n of a path `/v/<n>/`, read as the yard reads it (`keptPageVersion`):
/// the trailing slash stands, and n is a number above 0 written without a
/// leading zero.
private func versionNamed(by path: String) -> Int? {
    let rest = path.dropFirst()
    guard rest.hasPrefix("v/"), rest.hasSuffix("/") else { return nil }
    let number = rest.dropFirst(2).dropLast()
    guard !number.isEmpty, number.allSatisfy({ ("0"..."9").contains($0) }),
          let version = Int(number), version > 0, String(version) == number
    else { return nil }
    return version
}

/// The paired yards' kept pages that a web address may open. A tap on an
/// address of a kept page's shape asks every followed yard for its `Pages`
/// together, as this device's user (the yard says which rows it holds for
/// them: the operator's, and a member's own and shared ones), and opens the
/// page of the row whose `host` is the address's host. No list is kept: the
/// letter that names a page comes right after it was published, which a list
/// asked for earlier would not hold.
///
/// An address no yard lists, a yard that fails and a wait past `wait` (the
/// answers that did not come in time are dropped) all end in the browser, the
/// system's `open`, so that a yard that is away delays a link by that wait at
/// most. A row with no host (a page the edge gave none yet, and the demo's)
/// never matches.
///
/// A page that opens shuts what stands over the tab it leaves (`closeSheets`)
/// and, through the tap's `closing`, what the tapping screen holds itself,
/// where `closeSheets` cannot reach: a sheet kept in that screen's own state.
/// An address that ends in the browser shuts neither.
@MainActor
final class PageLinks {
    /// The followed yards by name at the edge; set by the app once its
    /// services stand, since the followers are rebuilt with them.
    var followers: @MainActor () -> [String: any Followed]
    private let records: Records
    private let nav: Nav
    private let clock: any Clock
    private let wait: Duration
    private let closeSheets: @MainActor () -> Void
    private let external: @MainActor (URL) -> Void
    /// The addresses being looked for: a second tap on one waits for the
    /// first, which opens it once.
    private var looking: Set<URL> = []

    /// `closeSheets` shuts what stands over the tab the page leaves (a sheet
    /// stays up over a tab that changes beneath it); `external` opens an
    /// address in the browser, as the system does: the tests give their own.
    init(
        followers: @escaping @MainActor () -> [String: any Followed] = { [:] },
        records: Records,
        nav: Nav,
        closeSheets: @escaping @MainActor () -> Void = {},
        external: @escaping @MainActor (URL) -> Void = { UIApplication.shared.open($0) },
        clock: any Clock = SystemClock(),
        wait: Duration = .seconds(3)
    ) {
        self.followers = followers
        self.records = records
        self.nav = nav
        self.closeSheets = closeSheets
        self.external = external
        self.clock = clock
        self.wait = wait
    }

    /// A tap on `url` in prose: true where this takes it over, an address of
    /// a kept page's shape, which is then looked for and opened as a page or
    /// in the browser; false where the system opens it, as it always did.
    /// `closing` shuts what the tapping screen holds itself (a sheet of its own
    /// state): it runs once the page is shown, never for the browser. A second
    /// tap on an address still being looked for is dropped, its `closing` too.
    func open(_ url: URL, closing: @escaping @MainActor () -> Void = {}) -> Bool {
        guard pageAddress(url) != nil else { return false }
        if looking.insert(url).inserted {
            Task {
                await follow(url, closing: closing)
                looking.remove(url)
            }
        }
        return true
    }

    /// Opens `url` as the page view's page where a yard lists it, else in the
    /// browser. `closing` runs only for the page.
    func follow(_ url: URL, closing: @MainActor () -> Void = {}) async {
        if let hit = await resolve(url), show(hit, closing: closing) { return }
        external(url)
    }

    /// The page of a yard whose `Pages` hold a row with the address's host,
    /// or nil: no row, a yard that threw, or `wait` gone. The first yard that
    /// answers with the row decides, whichever of the others is out.
    func resolve(_ url: URL) async -> PageHit? {
        guard let address = pageAddress(url) else { return nil }
        let yards = followers()
        guard !yards.isEmpty else { return nil }
        let (heard, feed) = AsyncStream.makeStream(of: Heard.self)
        let asking = yards.map { name, followed in
            Task {
                do {
                    feed.yield(.listed(name, try await followed.pages()))
                } catch {
                    feed.yield(.failed)
                }
            }
        }
        let clock = self.clock
        let wait = self.wait
        let timer = Task {
            guard (try? await clock.sleep(wait)) != nil else { return }
            feed.yield(.late)
        }
        defer {
            timer.cancel()
            asking.forEach { $0.cancel() }
            feed.finish()
        }
        var waiting = yards.count
        for await event in heard {
            switch event {
            case .listed(let name, let rows):
                if let row = rows.first(where: { !$0.host.isEmpty && $0.host.lowercased() == address.host }) {
                    return PageHit(yard: name, id: row.id, version: address.version)
                }
                waiting -= 1
            case .failed:
                waiting -= 1
            case .late:
                return nil
            }
            if waiting == 0 { return nil }
        }
        return nil
    }

    /// Opens the hit's page on the Pages tab, over its list, at the version
    /// the address named. The yard is selected where another was (as a
    /// notification's tap selects it), and what stands over the tab the person
    /// leaves is shut, then what `closing` shuts. False for a yard paired no
    /// more, which shuts nothing.
    @discardableResult
    func show(_ hit: PageHit, closing: @MainActor () -> Void = {}) -> Bool {
        guard records.kept.yards.contains(where: { $0.name == hit.yard }) else { return false }
        closeSheets()
        closing()
        if records.kept.selected != hit.yard {
            records.select(hit.yard)
        }
        nav.showPage(yard: hit.yard, bead: hit.id, version: hit.version)
        return true
    }
}

/// What a lookup hears: a yard's pages, a yard that failed, or the wait gone.
private enum Heard: Sendable {
    case listed(String, [PageRow])
    case failed
    case late
}
