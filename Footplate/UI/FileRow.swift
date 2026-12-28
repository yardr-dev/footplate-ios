import SwiftUI

/// One file as a row, of a letter or of a note: what it is and its size, with
/// a Play where it is a film (footplate-ios-8wtq) and a Save where the place
/// has one, which fetches the file from the yard and offers it to the Files
/// dialog. While the file is fetched the buttons give way to its progress and
/// no other row's go; where it failed, the reason stands under the row in the
/// error colour and a tap tries again. A row whose hash names no file has no
/// button. The name is the sender's, so an invisible character in it shows as
/// its mark, as a card's file does. A film a card carries is `boxed`: its Play
/// is a box over the row, 16 to 9, and not a button in it.
struct FileRow: View {
    var file: ShownFile
    /// The yard that holds the file.
    var yard: String
    /// A Save goes, of this row or another: every button waits.
    var saving = false
    /// The film's Play is a box over the row.
    var boxed = false
    var save: (() -> Void)? = nil
    @Environment(Films.self) private var films: Films?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var playing: Task<Void, Never>? = nil
    @State private var anchor = ShareAnchor()

    var body: some View {
        let film = films?.states[file.hash]
        let play = file.playable && films != nil
        // Two buttons leave the words no room beside them at a large size.
        let stacked = dynamicTypeSize.isAccessibilitySize && play && !boxed && save != nil
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 12))
        VStack(alignment: .leading, spacing: 0) {
            if boxed { box(film, play: play) }
            layout {
                markedText(markedSpans(of: file.words), base: .textPrimary)
                    .themeType(.meta)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("file-row-\(file.hash)")
                if file.state == .fetching || (film == .fetching && !boxed) {
                    fetching
                        .frame(minHeight: 48)
                } else if file.savable {
                    HStack(spacing: 8) {
                        if play, !boxed {
                            Button(action: startFilm) {
                                HStack(spacing: 6) {
                                    Image(systemName: "play.fill").imageScale(.small)
                                    Text("Play")
                                }
                            }
                            .accessibilityLabel(playLabel)
                            .accessibilityIdentifier("file-play-\(file.hash)")
                        }
                        if let save {
                            Button("Save", action: save)
                                .accessibilityLabel("Save \(file.name.isEmpty ? "file" : file.name)")
                                .accessibilityIdentifier("file-save-\(file.hash)")
                        }
                    }
                    .buttonStyle(SaveButtonStyle())
                    .disabled(saving || films?.fetching == true)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            why(file.state, id: "file-error-\(file.hash)")
            why(film, id: "film-error-\(file.hash)")
        }
        .background { ShareAnchorView(anchor: anchor) }
        // A film whose row went while it came opens over nothing.
        .onDisappear {
            playing?.cancel()
            films?.rest(file.hash)
        }
    }

    private var playLabel: String { "Play \(file.name.isEmpty ? "film" : file.name)" }

    private var fetching: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Fetching…")
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
        }
    }

    /// The film's box, all of it one Play, which gives way to the film's
    /// progress as the row's does.
    @ViewBuilder
    private func box(_ film: FileState?, play: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        let ground = shape
            .fill(ThemeColor.surfaceRaised.color)
            .strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1)
            .aspectRatio(16 / 9, contentMode: .fit)
            .frame(maxWidth: .infinity)
        if film == .fetching {
            ground.overlay { fetching }
        } else {
            Button(action: startFilm) {
                ground
                    .overlay {
                        Image(systemName: "play.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(ThemeColor.textAccent.color)
                            .frame(width: 72, height: 72)
                            .overlay { Circle().strokeBorder(ThemeColor.borderStrong.color, lineWidth: 1) }
                    }
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .disabled(!play || saving || films?.fetching == true)
            .accessibilityLabel(playLabel)
            .accessibilityIdentifier("file-play-\(file.hash)")
        }
    }

    @ViewBuilder
    private func why(_ state: FileState?, id: String) -> some View {
        if case .failed(let why) = state {
            Text(why)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textError.color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(id)
        }
    }

    private func startFilm() {
        guard let films, playing == nil else { return }
        playing = Task {
            defer { playing = nil }
            await films.play(file, yard: yard) { presentFilm($0, over: anchor.view, ended: $1) }
        }
    }
}
