@testable import Footplate
import AVKit
import UIKit
import XCTest

// The films of letters and notes (footplate-ios-8wtq): which files have a
// Play, what a tap on it fetches, checks and writes, what the row says where
// it does not come or does not play, and the file gone once the player is,
// whatever shut it. The player's own controls are walked by hand
// (FootplateUITests/FilmScreenTests).
@MainActor
final class FilmsTests: XCTestCase {
    private var home: FakeFollowed!
    private var folder: URL!

    override func setUp() async throws {
        try await super.setUp()
        home = FakeFollowed()
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("films-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
        home = nil
        try await super.tearDown()
    }

    private func film(_ bytes: Data) -> ShownFile {
        ShownFile(BlobRef(hash: sha256Hex(bytes), kind: "video/mp4", bytes: Int64(bytes.count), name: "signal.mov"))
    }

    /// The film of this folder: twelve seconds, with sound.
    private func realFilm() throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: "film", withExtension: "mp4"))
    }

    private func makeFilms(endRecording: @escaping @MainActor () -> Void = {}, plays: Bool = true) -> Films {
        let home = self.home!
        return Films(followers: { ["south": home] }, endRecording: endRecording, folder: folder, plays: { _ in plays })
    }

    func testAnMP4AloneHasPlay() {
        let digest = String(repeating: "ab", count: 32)
        let rows: [(hash: String, kind: String, play: Bool)] = [
            (digest, "video/mp4", true),
            (digest, "Video/MP4; codecs=\"avc1\"", true),
            (digest, "video/quicktime", false),
            (digest, "video/webm", false),
            (digest, "audio/mp4", false),
            (digest, "application/pdf", false),
            (digest, "", false),
            ("..", "video/mp4", false),
        ]
        for (hash, kind, play) in rows {
            // The type says it and never the name, which is the sender's.
            XCTAssertEqual(ShownFile(BlobRef(hash: hash, kind: kind, name: "signal.mp4")).playable, play, "\(hash) \(kind)")
        }
    }

    /// The film is written under its type's extension, whatever its sender
    /// called it, a recording ends before the player opens, and the file goes
    /// with the player. One that failed in the player says so.
    func testAFilmIsWrittenForThePlayerAndGoesWithIt() async throws {
        let bytes = Data("a film".utf8)
        let film = film(bytes)
        home.blobs[film.hash] = bytes
        var steps: [String] = []
        let films = makeFilms(endRecording: { steps.append("recording ended") })
        for played in [true, false] {
            var shown: URL?
            var end: (@MainActor (Bool) -> Void)?
            steps = []
            await films.play(film, yard: "south") { url, ended in
                steps.append("shown")
                shown = url
                end = ended
                return { ended(true) }
            }
            let url = try XCTUnwrap(shown)
            XCTAssertEqual(steps, ["recording ended", "shown"])
            XCTAssertEqual(url, folder.appendingPathComponent(film.hash).appendingPathComponent("\(film.hash).mp4"))
            XCTAssertEqual(try Data(contentsOf: url), bytes)
            XCTAssertNil(films.states[film.hash], "the row is at rest under the player")
            await films.play(film, yard: "south") { _, _ in
                XCTFail("one film at a time")
                return nil
            }
            end?(played)
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))
            XCTAssertEqual(films.states[film.hash], played ? nil : .failed("The film does not play on this phone."))
        }
        films.rest(film.hash)
        XCTAssertNil(films.states[film.hash], "told once")

        // What is opened under the player shuts it, and the file goes too.
        await films.play(film, yard: "south") { _, ended in { ended(true) } }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [film.hash])
        films.close()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
        // So it does where the player could not open.
        await films.play(film, yard: "south") { _, _ in nil }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }

    /// Nothing opens and no file is left where the film does not come, is not
    /// its hash or does not play, and the row says which.
    func testAFilmThatDoesNotComeOrPlaySaysWhyAndOpensNothing() async throws {
        let bytes = Data("a film".utf8)
        let film = film(bytes)
        let rows: [(held: Data?, refuse: ApiError?, yard: String, plays: Bool, why: String)] = [
            (Data("another".utf8), nil, "south", true, "not played: what the yard sent is not this file"),
            (nil, nil, "south", true, "not played: the yard no longer holds this file"),
            (bytes, .away, "south", true, "not played: The yard is away: the edge cannot reach it."),
            (bytes, nil, "south", false, "The film does not play on this phone."),
        ]
        for row in rows {
            home.blobs[film.hash] = row.held
            home.blobRefuse = row.refuse
            let films = makeFilms(endRecording: { XCTFail("a recording goes on: \(row.why)") }, plays: row.plays)
            await films.play(film, yard: row.yard) { _, _ in
                XCTFail("shown: \(row.why)")
                return nil
            }
            XCTAssertEqual(films.states[film.hash], .failed(row.why))
            XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [], [], row.why)
        }
        // A yard paired no more is asked nothing.
        let asked = home.blobAsked.count
        let films = makeFilms()
        await films.play(film, yard: "north") { _, _ in nil }
        guard case .failed = films.states[film.hash] else { return XCTFail("the row says nothing") }
        XCTAssertEqual(home.blobAsked.count, asked)
    }

    /// A row that goes while its film comes opens nothing; every other Play
    /// waits meanwhile.
    func testARowThatWentOpensNothing() async throws {
        let bytes = Data("a film".utf8)
        let film = film(bytes)
        let films = makeFilms()
        home.holdNextBlob = true
        let going = Task {
            await films.play(film, yard: "south") { _, _ in
                XCTFail("shown over nothing")
                return nil
            }
        }
        try await waitFor("the fetch") { home.blobHeld }
        XCTAssertEqual(films.states[film.hash], .fetching)
        XCTAssertTrue(films.fetching)
        await films.play(self.film(Data("a second".utf8)), yard: "south") { _, _ in nil }
        XCTAssertEqual(home.blobAsked, [film.hash], "one at a time")
        going.cancel()
        home.releaseBlob(bytes)
        await going.value
        XCTAssertNil(films.states[film.hash], "a cancel is no failure to tell")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    /// AVFoundation's own word for a film, and what is none: words, a film cut
    /// off in its head, a playlist that names a film at an address.
    func testThePhoneSaysWhichFileIsAFilm() async throws {
        let whole = try realFilm()
        let plays = await filmPlays(whole)
        XCTAssertTrue(plays)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let nones: [(String, Data)] = [
            ("words", Data("no film".utf8)),
            ("cut", try Data(contentsOf: whole).prefix(200)),
            ("playlist", Data("#EXTM3U\n#EXT-X-TARGETDURATION:10\n#EXTINF:10,\nhttp://127.0.0.1:9/a.ts\n#EXT-X-ENDLIST\n".utf8)),
        ]
        for (name, bytes) in nones {
            let url = folder.appendingPathComponent("\(name).mp4")
            try bytes.write(to: url)
            let plays = await filmPlays(url)
            XCTAssertFalse(plays, name)
        }
    }

    /// The system's player stands over the screen, playing, and says once that
    /// it is gone, though what took it away was the screen under it.
    func testThePlayerStandsOverTheScreenAndSaysItIsGone() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        XCTAssertNil(presentFilm(try realFilm(), over: UIView()) { _ in XCTFail("nothing opened") })
        for taker in ["the player's own", "the screen under it"] {
            // A sheet stands there already, as a bead's does over a letter.
            let sheet = UIViewController()
            root.present(sheet, animated: false)
            try await waitFor("the sheet") { sheet.viewIfLoaded?.window != nil }
            var ends: [Bool] = []
            let close = try XCTUnwrap(presentFilm(try realFilm(), over: root.view) { ends.append($0) })
            try await waitFor("the player") { sheet.presentedViewController?.viewIfLoaded?.window != nil }
            XCTAssertEqual(AVAudioSession.sharedInstance().category, .playback)
            let player = try XCTUnwrap((sheet.presentedViewController as? AVPlayerViewController)?.player)
            try await waitFor("the film to play on") { player.currentTime().seconds > 0.2 }
            XCTAssertEqual(player.timeControlStatus, .playing)
            XCTAssertFalse(player.isMuted)
            XCTAssertEqual(player.volume, 1)
            XCTAssertEqual(ends, [], taker)
            if taker == "the player's own" { close() } else { root.dismiss(animated: false) }
            try await waitFor("the end by \(taker)") { !ends.isEmpty }
            XCTAssertEqual(ends, [true], taker)
            XCTAssertEqual(player.timeControlStatus, .paused, taker)
            if root.presentedViewController != nil { root.dismiss(animated: false) }
            try await waitFor("the screen") { root.presentedViewController == nil }
        }
    }

    /// Going to the back shuts a film from the paired yard and the demo.
    func testGoingToTheBackShutsTheFilm() async throws {
        let bytes = try Data(contentsOf: realFilm())
        let file = ShownFile(BlobRef(hash: sha256Hex(bytes), kind: "video/mp4", name: "signal.mp4"))
        home.blobs[file.hash] = bytes
        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        let services = AppServices(
            edge: try fake.edge(), records: records, secret: MemoryShelf(), checkpoints: MemoryCheckpointStore()
        )
        services.enterDemo()
        let demo = try XCTUnwrap(services.demo)
        defer { services.leaveDemo() }
        let models = [services.films, demo.films]
        var ended = 0
        var expectedEnded = 0
        for films in models {
            expectedEnded += 1
            films.followers = { ["south": self.home!] }
            await films.play(file, yard: "south") { _, gone in
                { gone(true); ended += 1 }
            }
            services.wentToBack()
            XCTAssertEqual(ended, expectedEnded)
            XCTAssertFalse(FileManager.default.fileExists(atPath: filmsFolder.appendingPathComponent(file.hash).path))
        }
    }
}
