import Foundation
import UniformTypeIdentifiers

// The files of a letter that are no image (footplate-ios-6frj, after
// footplate's file rows and Android's model/Files.kt): each is a row under
// the letter's words, with its size and a Save. Save asks the yard for the
// bytes, checks them against the hash the file is named by, and writes them
// under `savesFolder` as `<hash>/<name>`, for the system's Files dialog to
// move where the person says; the dialog's end takes the directory away, and
// a launch empties the folder of what an end without the dialog's left. An MP4
// has a Play too, on a note as on a letter (footplate-ios-8wtq, `Films`), whose
// file goes when the player is shut. The phone opens and previews no other.

/// What is being done to a file the person tapped Save or Play on, by hash:
/// none for a file at rest.
enum FileState: Equatable, Sendable {
    /// Asked of the yard: the row shows its progress and every other waits,
    /// as one goes at a time.
    case fetching
    /// It did not come or could not be kept: the words stand under the row.
    case failed(String)
}

/// One file of a letter that is no image, or a film of a note, as its row
/// draws it.
struct ShownFile: Equatable, Sendable {
    var hash: String
    var name: String
    var kind: String
    var bytes: Int64
    /// What the row says: the file's name, or what it is where the sender
    /// gave none, and its size (`figures.pdf, 900 bytes`).
    var words: String
    var state: FileState? = nil

    init(_ file: BlobRef, state: FileState? = nil) {
        hash = file.hash
        name = file.name
        kind = file.kind
        bytes = file.bytes
        words = "\(fileLine(file)), \(sizeWords(file.bytes))"
        self.state = state
    }

    /// A hash the yard's blob call takes: a row whose hash is no digest
    /// names no file and has no Save.
    var savable: Bool { isSHA256Hash(hash) }

    /// A film with a hash the yard's blob call takes: its row has a Play.
    var playable: Bool { savable && isFilm(kind) }
}

/// Whether `kind` is a film the app plays: an MP4, and no other video.
func isFilm(_ kind: String) -> Bool {
    mediaType(kind) == "video/mp4"
}

/// Why a file did not come to one on the phone, in the desktop's words: they
/// are said under the row after what was not done (`not saved: …`).
struct FileTrouble: Error, Equatable {
    var why: String

    static let gone = FileTrouble(why: "the yard no longer holds this file")
    static let notIt = FileTrouble(why: "what the yard sent is not this file")
    static let notKept = FileTrouble(why: "this phone could not keep the file")
}

/// Asks `followed` for `file`, checks what came against its hash, since the
/// yard's word for a hash is no proof of it, and writes it with `writeSaved`:
/// the file's URL. Throws a `FileTrouble` where there is none, and
/// `CancellationError` where the task was cancelled, which is no failure to
/// tell and leaves no file.
@MainActor
func stageFile(_ file: BlobRef, from followed: any Followed, under root: URL) async throws -> URL {
    let answer: Result<Data?, FileTrouble>
    do {
        answer = .success(try await followed.blob(hash: file.hash))
    } catch {
        answer = .failure(FileTrouble(why: words(error as? ApiError ?? .down(why: "an unexpected error"))))
    }
    try Task.checkCancellation()
    guard let bytes = try answer.get() else { throw FileTrouble.gone }
    guard holds(file.hash, bytes) else { throw FileTrouble.notIt }
    let written = await Task.detached { try? writeSaved(bytes, of: file, under: root) }.value
    if Task.isCancelled {
        written.map(discardStaged)
        throw CancellationError()
    }
    guard let url = written else { throw FileTrouble.notKept }
    return url
}

/// A number of bytes for a person, as the desktop says a file's size:
/// `70 bytes`, `812 KiB`, `8.5 MiB`.
func sizeWords(_ bytes: Int64) -> String {
    let kib: Int64 = 1024
    let mib = kib * 1024
    switch bytes {
    case ..<2: return bytes == 1 ? "1 byte" : "0 bytes"
    case ..<kib: return "\(bytes) bytes"
    case ..<mib: return "\(bytes / kib) KiB"
    default: return String(format: "%.1f MiB", Double(bytes) / Double(mib))
    }
}

/// The name a saved file goes under. The sender's name is a string of the
/// yard's that becomes a path, so it is kept only where it is one plain file
/// name: not empty, not `.` or `..`, no `/`, none of the characters a card
/// draws as a `U+XXXX` mark (a control, an override), and no longer than a
/// file name may be. Any other is `hashFileName`.
func savedFileName(_ file: BlobRef) -> String {
    let name = file.name
    let plain = name.utf8.count <= 255
        && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && name != "." && name != ".."
        && !name.unicodeScalars.contains { $0 == "/" || isMarkedScalar($0) }
    return plain ? name : hashFileName(file)
}

/// The type a kind names, lower case, with its parameters cut at the
/// semicolon (`text/html; charset=utf-8` is `text/html`). A page's HTML
/// and the word "Page" both read it, and so does a saved file's extension.
func mediaType(_ kind: String) -> String {
    kind.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
}

/// Whether `kind` is HTML. XHTML and SVG are not: a page's view was
/// reviewed for HTML alone.
func isHTML(_ kind: String) -> Bool {
    mediaType(kind) == "text/html"
}

/// The file's hash, with the extension its kind names (`pdf`, `mp4`, `html`)
/// so that the phone knows what it is, and `bin` where the kind names none,
/// as the desktop's does: the name a file goes under where the sender's is
/// not kept.
func hashFileName(_ file: BlobRef) -> String {
    let ext = UTType(mimeType: mediaType(file.kind))?.preferredFilenameExtension ?? "bin"
    return "\(file.hash).\(ext)"
}

/// What an opened picture is shared as: the bytes as they came, under the
/// name it was sent by, ending in what they are, a PNG or a JPEG, so that the
/// system's sheet knows it for a picture.
func pictureFile(_ name: String, bytes: Data) -> BlobRef {
    let png = bytes.starts(with: [0x89, 0x50, 0x4E, 0x47] as [UInt8])
    let type: UTType = png ? .png : .jpeg
    var name = name
    if !name.isEmpty, UTType(filenameExtension: (name as NSString).pathExtension)?.conforms(to: type) != true {
        name += png ? ".png" : ".jpg"
    }
    return BlobRef(hash: sha256Hex(bytes), kind: png ? "image/png" : "image/jpeg", name: name)
}

/// `bytes` of `file` written as `root/<hash>/<name>`, the directory and the
/// file the app's alone, and the file's URL. What an earlier tap left of the
/// same file is replaced. The hash names the directory, so it must be a
/// digest: nothing the yard says can leave `root`. A name the write refuses
/// is written once more as `hashFileName`, and only a refusal of that is
/// thrown: `savedFileName` counts the sender's name as it was sent, but a
/// path spells each character out in full, and one that decomposes (U+1D162
/// is three scalars) can run a name that looks short past a file name's
/// length.
func writeSaved(_ bytes: Data, of file: BlobRef, under root: URL) throws -> URL {
    guard isSHA256Hash(file.hash) else { throw CocoaError(.fileWriteInvalidFileName) }
    let manager = FileManager.default
    let directory = root.appendingPathComponent(file.hash, isDirectory: true)
    try? manager.removeItem(at: directory)
    try manager.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
    )
    let name = savedFileName(file)
    let fallback = hashFileName(file)
    var url = directory.appendingPathComponent(name, isDirectory: false)
    do {
        try bytes.write(to: url, options: .atomic)
    } catch {
        guard name != fallback else { throw error }
        url = directory.appendingPathComponent(fallback, isDirectory: false)
        try bytes.write(to: url, options: .atomic)
    }
    try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    return url
}

/// Takes the file `stageFile` wrote away, with its directory.
func discardStaged(_ url: URL) {
    try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
}

/// The Files dialog's staging folder, where `saveFile` writes unless it is
/// told another: its own, apart from the rest of the temporary directory, so
/// that `sweepSaves` can empty it at each launch.
let savesFolder = FileManager.default.temporaryDirectory.appendingPathComponent("saves", isDirectory: true)

/// A file's directory goes when the Files dialog ends, but not when the app
/// ends with the dialog up, when the screen goes away while it is, or when a
/// write fails after its directory was made: those are left to the launch,
/// which empties the folder. A folder that is not there is no failure, and
/// `writeSaved` makes it again.
func sweepSaves(_ root: URL) {
    try? FileManager.default.removeItem(at: root)
}
