import AVFoundation
import Foundation

// The films of letters, notes and cards (footplate-ios-8wtq, the twin of
// footplate-android-a2ps): an MP4 plays inside the app, full screen, in one
// tap on its row's Play. The file comes whole from the yard, is checked
// against its hash and is written for the player alone, and goes when the
// player is shut. One of these serves every row, as one film is fetched or
// played at a time; a Save keeps its own state (`ConversationModel.saveFile`).

/// What the row says of a film that came and does not play.
let filmDoesNotPlay = "The film does not play on this phone."

/// Where a film stands while it plays: in the saves folder, so that a launch
/// empties it, and apart from what a Save stages there by the same hash.
let filmsFolder = savesFolder.appendingPathComponent("films", isDirectory: true)

/// The film at `url` as the check below and the player open it: a file that
/// names media elsewhere, at an address or on the phone, reaches none of it.
func filmAsset(_ url: URL) -> AVURLAsset {
    AVURLAsset(url: url, options: [
        AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue,
    ])
}

/// Whether the phone plays the film at `url`: a file it can open, with a
/// picture it can decode. Without the second, one of an unknown codec opens
/// to a black screen.
func filmPlays(_ url: URL) async -> Bool {
    let asset = filmAsset(url)
    guard (try? await asset.load(.isPlayable)) == true,
          let tracks = try? await asset.loadTracks(withMediaType: .video) else { return false }
    for track in tracks where (try? await track.load(.isDecodable)) == true { return true }
    return false
}

@MainActor
@Observable
final class Films {
    /// Opens the player on a file and answers what shuts it, nil where it
    /// could not open. It says once that the player is gone, whatever shut it,
    /// and whether the film played.
    typealias Show = @MainActor (URL, @escaping @MainActor (Bool) -> Void) -> (@MainActor () -> Void)?

    /// What is said under each row, by the file's hash.
    private(set) var states: [String: FileState] = [:]
    /// The followed yards by name, set by the app once its services stand.
    @ObservationIgnored var followers: @MainActor () -> [String: any Followed]
    /// Ends a recording: dictation and a film each set the one audio session.
    @ObservationIgnored private let endRecording: @MainActor () -> Void
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let plays: @Sendable (URL) async -> Bool
    /// Shuts the player that stands.
    @ObservationIgnored private var shut: (@MainActor () -> Void)?

    init(
        followers: @escaping @MainActor () -> [String: any Followed] = { [:] },
        endRecording: @escaping @MainActor () -> Void = {},
        folder: URL = filmsFolder,
        plays: @escaping @Sendable (URL) async -> Bool = { await filmPlays($0) }
    ) {
        self.followers = followers
        self.endRecording = endRecording
        self.folder = folder
        self.plays = plays
    }

    /// One goes at a time: while a film is fetched every other Play waits.
    var fetching: Bool { states.values.contains(.fetching) }

    /// Play on a row: the film is asked of `yard`, checked, written and shown.
    /// The row says why where it does not come (`not played: …`) or does not
    /// play. A cancelled task (the row went) opens nothing and says nothing.
    func play(_ film: ShownFile, yard: String, show: Show) async {
        let hash = film.hash
        guard film.playable, !fetching, shut == nil else { return }
        guard let followed = followers()[yard] else {
            states[hash] = .failed("not played: \(words(ApiError.down(why: "the yard is not followed")))")
            return
        }
        states[hash] = .fetching
        let url: URL
        do {
            // With no name of the sender's it goes under its hash and its
            // type's extension, which is what AVFoundation reads the type by.
            url = try await stageFile(BlobRef(hash: hash, kind: film.kind), from: followed, under: folder)
        } catch {
            states[hash] = (error as? FileTrouble).map { .failed("not played: \($0.why)") }
            return
        }
        let good = await plays(url)
        guard good, !Task.isCancelled else {
            discardStaged(url)
            states[hash] = Task.isCancelled ? nil : .failed(filmDoesNotPlay)
            return
        }
        states[hash] = nil
        // Now and not at the tap: a recording can begin while the film comes.
        endRecording()
        shut = show(url) { [weak self] played in
            discardStaged(url)
            self?.shut = nil
            if !played { self?.states[hash] = .failed(filmDoesNotPlay) }
        }
        if shut == nil { discardStaged(url) }
    }

    /// The row went: why its film did not play is told once.
    func rest(_ hash: String) {
        if case .failed = states[hash] { states[hash] = nil }
    }

    /// Shuts the player, for what is opened under it.
    func close() {
        shut?()
    }
}
