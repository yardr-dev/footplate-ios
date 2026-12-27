@testable import Footplate
import UserNotifications
import XCTest

// The plain pieces of a letter's file rows (footplate-ios-6frj): the size a
// row says, the name a saved file goes under (the sender's string, which
// becomes a path), the file written for the Files dialog and the folder it
// is staged in, which a launch empties. What a Save does through the model
// is held in ConversationModelTests.
final class FilesTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        super.setUp()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("files-\(UUID().uuidString)")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        super.tearDown()
    }

    private let digest = String(repeating: "ab", count: 32)

    private func file(_ name: String, kind: String = "application/pdf") -> BlobRef {
        BlobRef(hash: digest, kind: kind, bytes: 3, name: name)
    }

    /// The desktop's `size`: bytes under a KiB, whole KiB under a MiB, a
    /// tenth of a MiB above; one byte is not many.
    func testASizeIsSaidAsTheDesktopSaysIt() {
        let rows: [(Int64, String)] = [
            (-5, "0 bytes"), (0, "0 bytes"), (1, "1 byte"), (2, "2 bytes"), (900, "900 bytes"),
            (1023, "1023 bytes"), (1024, "1 KiB"), (1536, "1 KiB"), (41 * 1024, "41 KiB"),
            (1_048_575, "1023 KiB"), (1_048_576, "1.0 MiB"), (2_990_000, "2.9 MiB"), (8_912_896, "8.5 MiB"),
        ]
        for (bytes, words) in rows {
            XCTAssertEqual(sizeWords(bytes), words, "\(bytes)")
        }
    }

    /// The sender's name is kept where it is one plain file name. Any other
    /// is the hash with the extension the kind names, `bin` where it names
    /// none: nothing of the yard's can name a place outside the file's own
    /// directory, hide behind an override or run past a file name's length.
    /// A shared picture's extension follows its bytes.
    func testAFileKeepsAPlainNameAndOtherwiseGoesUnderItsHash() {
        let plain = ["figures.pdf", "signal.mp4", "my notes (2).txt", "räkenskaper.pdf", ".env", "a b", String(repeating: "x", count: 255)]
        for name in plain {
            XCTAssertEqual(savedFileName(file(name)), name, name)
        }
        let rows: [(name: String, kind: String, saved: String)] = [
            ("", "application/pdf", "\(digest).pdf"),
            ("", "text/html", "\(digest).html"),
            ("", "text/html; charset=utf-8", "\(digest).html"),
            ("", "video/mp4", "\(digest).mp4"),
            ("", "application/octet-stream", "\(digest).bin"),
            ("", "", "\(digest).bin"),
            ("   ", "application/pdf", "\(digest).pdf"),
            (".", "application/pdf", "\(digest).pdf"),
            ("..", "application/pdf", "\(digest).pdf"),
            ("../../etc/passwd", "application/pdf", "\(digest).pdf"),
            ("dir/figures.pdf", "application/pdf", "\(digest).pdf"),
            ("figures\u{202E}fdp.exe", "application/pdf", "\(digest).pdf"),
            ("fig\u{0}ures.pdf", "application/pdf", "\(digest).pdf"),
            ("fig\nures.pdf", "application/pdf", "\(digest).pdf"),
            ("zero\u{200B}width.pdf", "application/pdf", "\(digest).pdf"),
            (String(repeating: "x", count: 256), "application/pdf", "\(digest).pdf"),
            (String(repeating: "é", count: 128), "application/pdf", "\(digest).pdf"),
        ]
        for row in rows {
            XCTAssertEqual(savedFileName(file(row.name, kind: row.kind)), row.saved, "\(row.name.debugDescription) \(row.kind)")
        }
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0])
        let pictures: [(name: String, bytes: Data, saved: String)] = [
            ("shed.png", png, "shed.png"),
            ("Shed.PNG", png, "Shed.PNG"),
            ("photo 1.jpg", jpeg, "photo 1.jpg"),
            ("photo.jpeg", jpeg, "photo.jpeg"),
            ("shot", png, "shot.png"),
            ("notes.txt", png, "notes.txt.png"),
            ("shed.jpg", png, "shed.jpg.png"),
            ("shed.png", jpeg, "shed.png.jpg"),
            ("", png, "\(sha256Hex(png)).png"),
            ("", jpeg, "\(sha256Hex(jpeg)).jpeg"),
            ("../../x.png", png, "\(sha256Hex(png)).png"),
        ]
        for row in pictures {
            let picture = pictureFile(row.name, bytes: row.bytes)
            XCTAssertEqual(picture.hash, sha256Hex(row.bytes))
            XCTAssertEqual(savedFileName(picture), row.saved, row.name.debugDescription)
        }
    }

    /// The file is written as `<root>/<hash>/<name>`, the app's alone, and a
    /// second write of the same hash replaces what the first left. A hash
    /// that is no digest writes nothing: it could name a place. A name the
    /// file system refuses is no reason to keep the file from the person: it
    /// is written under its hash.
    func testAFileIsWrittenUnderItsHashAndNothingLeavesTheRoot() throws {
        let bytes = Data([1, 2, 3])
        let url = try writeSaved(bytes, of: file("figures.pdf"), under: root)
        XCTAssertEqual(url, root.appendingPathComponent(digest).appendingPathComponent("figures.pdf"))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        func mode(_ path: String) throws -> Int {
            try XCTUnwrap(FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber).intValue
        }
        XCTAssertEqual(try mode(url.path), 0o600)
        XCTAssertEqual(try mode(url.deletingLastPathComponent().path), 0o700)
        // Another name for the same hash leaves one file, not two.
        let again = try writeSaved(Data([4]), of: file("copy.pdf"), under: root)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: again.deletingLastPathComponent().path), ["copy.pdf"])
        for bad in ["", "..", "../x", String(repeating: "a", count: 63), String(repeating: "g", count: 64), String(repeating: "5\u{0301}", count: 64)] {
            var named = file("figures.pdf")
            named.hash = bad
            XCTAssertThrowsError(try writeSaved(bytes, of: named, under: root), bad)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [digest])
        // 63 of U+1D162 are 252 bytes, which `savedFileName` keeps, but a path
        // spells each as three scalars, and 756 bytes are past a file name's
        // length: the file system refuses the name.
        let refused = String(repeating: "\u{1D162}", count: 63)
        XCTAssertEqual(savedFileName(file(refused)), refused)
        let hashed = try writeSaved(bytes, of: file(refused), under: root)
        XCTAssertEqual(hashed, root.appendingPathComponent(digest).appendingPathComponent("\(digest).pdf"))
        XCTAssertEqual(try Data(contentsOf: hashed), bytes)
        XCTAssertEqual(try mode(hashed.path), 0o600)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: hashed.deletingLastPathComponent().path), ["\(digest).pdf"])
    }

    /// A launch empties the staging folder, a file's directory and the file
    /// in it with the rest; one that is not there is no failure, and the next
    /// Save writes the folder again.
    func testTheSavesFolderIsSweptAndWrittenAgain() throws {
        sweepSaves(root)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        let url = try writeSaved(Data([1]), of: file("figures.pdf"), under: root)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        sweepSaves(root)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        let again = try writeSaved(Data([2]), of: file("figures.pdf"), under: root)
        XCTAssertEqual(try Data(contentsOf: again), Data([2]))
    }

    /// The app does it as it starts: what an earlier run left in the staging
    /// folder is gone before a conversation can stage another file.
    @MainActor
    func testALaunchEmptiesTheFilesDialogsStagingFolder() throws {
        let left = savesFolder.appendingPathComponent(digest, isDirectory: true)
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data([1]).write(to: left.appendingPathComponent("figures.pdf"))

        let fake = FakeYard()
        let records = Records(secret: MemoryShelf(), plain: MemoryShelf(), origin: fake.origin)
        let previousDelegate = UNUserNotificationCenter.current().delegate
        let services = AppServices(edge: try fake.edge(), records: records, secret: MemoryShelf(), checkpoints: MemoryCheckpointStore())
        addTeardownBlock { @MainActor in
            UNUserNotificationCenter.current().delegate = previousDelegate
        }

        withExtendedLifetime(services) {
            XCTAssertFalse(FileManager.default.fileExists(atPath: savesFolder.path))
        }
    }
}
