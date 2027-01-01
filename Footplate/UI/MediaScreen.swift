import SwiftUI
import UIKit

// A bead's media (design 3.5): every picture its notes carry in one grid,
// the newest note's first, pushed from the bead card's Media row. A tap
// opens one full size over the screen, to swipe from to the next and the
// previous, with who attached it and when under it. Pages and other files
// are not in it, nor the body's pictures, which a body has none of. The
// viewer (`PictureViewer`) is the one every opened picture is shown by: a
// conversation's, a note's and a Decision card's as well.

/// The grid: square thumbnails of the bead's note pictures, read from the
/// card as it stands, so a picture shows where it arrives. Pull to refresh
/// reads the bead again, which asks once more for the pictures the yard
/// held none of.
struct MediaGridScreen: View {
    @Bindable var model: LineModel
    var route: BeadRoute
    /// The picture opened full size, by its `CardMedia.id`.
    @State private var opened: Int?

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    var body: some View {
        let media = model.card(for: route)?.details.media ?? []
        ScrollView {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(media) { item in
                    cell(item)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .refreshable { await model.refresh() }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(ThemeColor.textPrimary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .navigationTitle("Media")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .fullScreenCover(isPresented: Binding(get: { opened != nil }, set: { if !$0 { opened = nil } })) {
            PictureViewer(pictures: media.map(ViewedPicture.init), shown: opened.map(String.init) ?? "") { opened = nil }
        }
    }

    private func cell(_ item: CardMedia) -> some View {
        let name = item.image.name.isEmpty ? "Picture" : item.image.name
        return Button {
            opened = item.id
        } label: {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { thumbnail(item.image, name: name) }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.caption.isEmpty ? name : "\(name), \(item.caption)")
        .accessibilityHint("Opens the picture full size")
        .accessibilityIdentifier("media-picture")
    }

    /// The picture filling its square, or a box: the file's name where the
    /// yard held none or sent no picture, the box alone while it is asked
    /// for, as a note's own thumbnail has it.
    @ViewBuilder
    private func thumbnail(_ image: ShownImage, name: String) -> some View {
        if let decoded = image.bytes.flatMap({ UIImage(data: $0) }) {
            Image(uiImage: decoded)
                .resizable()
                .scaledToFill()
        } else {
            ThemeColor.surfaceSunken.color
                .overlay {
                    if image.missed || image.bytes != nil {
                        Text(name)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .padding(8)
                    }
                }
        }
    }
}

extension ViewedPicture {
    /// A bead's media as the viewer takes it.
    init(_ media: CardMedia) {
        self.init(id: String(media.id), image: media.image, author: media.author, at: media.at)
    }
}

/// Pictures one at a time and full size, over the screen: a swipe to the next
/// or the previous, Close above and Share at its right, the place (`2 of 3`)
/// where there is more than one, and who sent or attached the one shown and
/// when under it where that is known. A tap on a picture shuts it too. A
/// zoomed picture keeps the swipe for its pan.
struct PictureViewer: View {
    var pictures: [ViewedPicture]
    /// The picture it opens on, by `ViewedPicture.id`: the swipes go on from
    /// there, and a picture named anew is gone to.
    var shown: String
    var onClose: () -> Void
    /// `FullPicture.decode`, for a test to watch.
    var decode: @MainActor (Data) async -> UIImage?
    /// The picture on the screen.
    @State private var page: String?
    /// The picture shown is zoomed in, and has the swipe then.
    @State private var zoomed = false
    /// Where the share sheet is opened over.
    @State private var anchor = ShareAnchor()

    init(
        pictures: [ViewedPicture], shown: String,
        decode: @escaping @MainActor (Data) async -> UIImage? = wholePicture,
        onClose: @escaping () -> Void
    ) {
        self.pictures = pictures
        self.shown = shown
        self.decode = decode
        self.onClose = onClose
        _page = State(initialValue: shown)
    }

    var body: some View {
        let place = pictures.firstIndex { $0.id == page }
        let picture = place.map { pictures[$0] }
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button("Close", action: onClose)
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textAccent.color)
                    .frame(minWidth: 48, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("media-close")
                Spacer()
                if let place, pictures.count > 1 {
                    Text("\(place + 1) of \(pictures.count)")
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .accessibilityIdentifier("media-place")
                }
                // Only where there is a picture to hand on.
                if let image = picture?.image, image.bytes != nil {
                    Button {
                        sharePicture(image, over: anchor.view)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 20))
                            .foregroundStyle(ThemeColor.textPrimary.color)
                            .frame(width: 48, height: 48, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share picture")
                }
            }
            .padding(.horizontal, 20)
            .clearOfWindowControls()
            // A paging stack, not a paged TabView, which leaves a page it has
            // turned from as it was drawn, whatever that page is told after.
            GeometryReader { screen in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(Array(pictures.enumerated()), id: \.element.id) { index, item in
                            // Only the picture shown and those next to it are
                            // drawn in full: a conversation may have dozens, of
                            // 12 MB each decoded.
                            Group {
                                if abs(index - (place ?? 0)) <= 1 {
                                    FullPicture(image: item.image, zoomed: $zoomed, decode: decode, onClose: onClose)
                                } else {
                                    Color.clear
                                }
                            }
                            .containerRelativeFrame(.horizontal)
                        }
                    }
                    .scrollTargetLayout()
                }
                // Snapped picture by picture, not `.paging`: where the screen
                // has safe areas at its sides, as a phone held sideways does,
                // `.paging` steps further than a page and rests off centre.
                .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
                // The page across the middle is the one shown: a swipe changes
                // it halfway, and one let go short of that does not.
                .scrollPosition(id: $page, anchor: .center)
                // scrollPosition neither opens on the page named nor keeps it
                // when the screen turns. So the stack is made anew at each
                // width, its offset at the page shown: that share of the way
                // from the first to the last.
                .defaultScrollAnchor(
                    UnitPoint(x: CGFloat(place ?? 0) / CGFloat(max(pictures.count - 1, 1)), y: 0.5), for: .initialOffset)
                .scrollIndicators(.hidden)
                .scrollDisabled(zoomed)
                // A stack made anew draws its pictures at their own size.
                .onAppear { zoomed = false }
                .id(screen.size.width)
            }
            .background(ShareAnchorView(anchor: anchor))
            if let picture, !picture.author.isEmpty || !picture.at.isEmpty {
                HStack(spacing: 8) {
                    if !picture.author.isEmpty {
                        Text(picture.author)
                            .themeType(.label)
                            .foregroundStyle(ThemeColor.textPrimary.color)
                    }
                    if !picture.at.isEmpty {
                        Text(picture.at)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("media-caption")
            }
        }
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .onChange(of: page) { zoomed = false }
        // Another picture named is gone to; a name of none (the one shown is
        // shutting) moves nothing.
        .onChange(of: shown) {
            if pictures.contains(where: { $0.id == shown }) { page = shown }
        }
    }
}

/// Share on an opened picture: it is written as a file, with the bytes as they
/// came, and the system's sheet opens on it, which has Save Image, Copy and the
/// apps that share it. Nothing where there are no bytes to write.
@MainActor
func sharePicture(_ image: ShownImage, over view: UIView?) {
    guard let view, let bytes = image.bytes,
          let file = try? writeSaved(bytes, of: pictureFile(image.name, bytes: bytes), under: savesFolder)
    else { return }
    presentShareSheet(on: file, over: view)
}
