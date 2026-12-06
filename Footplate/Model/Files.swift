import Foundation
import UniformTypeIdentifiers

// The files of a letter that are no image (footplate-ios-6frj, after
// footplate's file rows and Android's model/Files.kt): each is a row under
// the letter's words, with its size and a Save. Save asks the yard for the
// bytes, checks them against the hash the file is named by, and writes them
// under the app's temporary directory as `<hash>/<name>`, for the system's
// Files dialog to move where the person says; the dialog's end takes the
// directory away. The phone plays and previews nothing.

/// What is being done to a file the person tapped Save on, by hash: none
/// for a file at rest.
enum FileState: Equatable, Sendable {
    /// Asked of the yard: the row shows its progress and every Save waits,
    /// as one save goes at a time.
    case fetching
    /// It did not come or could not be kept: the words stand under the row.
    case failed(String)
}

/// One file of a letter that is no image, as its row draws it.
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
}

/// Why a save did not come to a file, said under the row in the desktop's
/// words (`not saved: …`).
let fileGone = "not saved: the yard no longer holds this file"
let fileNotIt = "not saved: what the yard sent is not this file"
let fileNotKept = "not saved: this phone could not keep the file"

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
/// file name may be. Any other is the file's hash, with the extension its
/// kind names (`pdf`, `mp4`, `html`) so that the phone knows what it is, and
/// `bin` where the kind names none, as the desktop's does.
func savedFileName(_ file: BlobRef) -> String {
    let name = file.name
    let plain = name.utf8.count <= 255
        && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && name != "." && name != ".."
        && !name.unicodeScalars.contains { $0 == "/" || isMarkedScalar($0) }
    if plain { return name }
    let mime = file.kind.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
    let ext = UTType(mimeType: mime)?.preferredFilenameExtension ?? "bin"
    return "\(file.hash).\(ext)"
}

/// `bytes` of `file` written as `root/<hash>/<name>`, the directory and the
/// file the app's alone, and the file's URL. What an earlier tap left of the
/// same file is replaced. The hash names the directory, so it must be a
/// digest: nothing the yard says can leave `root`.
func writeSaved(_ bytes: Data, of file: BlobRef, under root: URL) throws -> URL {
    guard isSHA256Hash(file.hash) else { throw CocoaError(.fileWriteInvalidFileName) }
    let manager = FileManager.default
    let directory = root.appendingPathComponent(file.hash, isDirectory: true)
    try? manager.removeItem(at: directory)
    try manager.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
    )
    let url = directory.appendingPathComponent(savedFileName(file), isDirectory: false)
    try bytes.write(to: url, options: .atomic)
    try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    return url
}
