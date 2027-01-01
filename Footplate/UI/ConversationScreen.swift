import PhotosUI
import SwiftUI
import UIKit

/// The foot of a conversation, which it follows: the last letter and the last
/// row, where an ask may stand under the letter or by itself after it. What
/// stands under them, `ConversationTail`, is followed by itself.
struct ConversationFoot: Equatable {
    var letter: Int64?
    var row: ConversationRow.ID?
    var mine = false

    init(_ state: ConversationState, rows: [ConversationRow]) {
        letter = state.letters.last?.seq
        row = rows.last?.id
        mine = rows.last?.mine ?? false
    }
}

struct ConversationScrollEdges: Equatable {
    var atTop: Bool
    var atFoot: Bool
    var hasOlder: Bool
    /// The thread's room, which a turn of the phone, the keyboard and a
    /// composer that grows change.
    var container: CGSize = .zero
    /// The thread's height, which what arrives in it adds to.
    var height: CGFloat = 0
}

/// Remembers where the conversation is before a new letter arrives or its
/// room changes, and asks for an older page only when the person returns to
/// the top after moving away from it.
struct ConversationScrollTracking: Equatable {
    private(set) var atFoot = true
    /// The thread grew under a reader at the foot in the last pass. The pass
    /// that lays a new letter out comes before `onChange` asks `follows`, and
    /// finds the old offset short of the new foot (footplate-ios-w0sw).
    private var grewUnderReader = false
    private var movedAwayFromTop = false

    mutating func reset() {
        atFoot = true
        grewUnderReader = false
        movedAwayFromTop = false
    }

    /// True where the room changed size under a reader at the foot, who stays
    /// there: the screen is to scroll to it. The first size, after none, is no
    /// change. Asked before `update` writes down the pass that brought it.
    func staysAtFoot(from old: CGSize, to new: CGSize) -> Bool {
        atFoot && old != .zero && old != new
    }

    /// Writes down a pass. `staying` keeps the reader at the foot, whatever
    /// the pass makes of the old offset in the new room; `grew` says the
    /// thread got taller in it.
    mutating func update(_ edges: ConversationScrollEdges, staying: Bool = false, grew: Bool = false) -> Bool {
        grewUnderReader = grew && atFoot
        atFoot = staying || edges.atFoot
        guard !edges.atTop else {
            guard movedAwayFromTop else { return false }
            movedAwayFromTop = false
            return edges.hasOlder
        }
        movedAwayFromTop = true
        return false
    }

    func follows(mine: Bool) -> Bool {
        mine || atFoot || grewUnderReader
    }
}

/// Where a scroll to the foot goes: to what stands under the last row, at the
/// bottom. A letter the person sent while an answer was being written stands
/// over that answer, which can be taller than the room, so where that letter
/// and all under it do not `fit`, the thread goes no further than to its top
/// (footplate-ios-a38p).
func footScroll(letters: [Shown], live: LiveLetter?, fits: (Int64) -> Bool) -> (id: ConversationRow.ID, anchor: UnitPoint) {
    guard let live, let newest = letters.last, newest.mine, newest.seq > live.answers, !fits(newest.seq) else {
        return (.tail, .bottom)
    }
    return (.letter(newest.seq), .top)
}

/// What the scrolling tracks, by reference: nearly every pass writes it while
/// a live letter grows, and none of them is to draw the thread again.
private final class ScrollTracker {
    var tracking = ConversationScrollTracking()
    /// The top of each letter and the end of what stands under the last row,
    /// in the thread, and the height of its room: what says whether a letter
    /// fits on the screen with all that stands under it.
    var tops: [Int64: CGFloat] = [:]
    var end: CGFloat = 0
    var room: CGFloat = 0

    /// A letter not laid out yet is not known to fit.
    func fits(_ seq: Int64) -> Bool {
        tops[seq].map { end - $0 <= room } ?? false
    }
}

/// The thread's coordinates, which a scroll does not move.
private let threadSpace = "conversation-thread"

/// Keeps the reader on their letters when an older page lands above them
/// (footplate-ios-sc5e). The offset stays where it was, which would leave them
/// at the top of the page just put over them, so it moves down by what the
/// content grew. It is moved on the UIScrollView, and only once that knows the
/// new size. A finger is often still dragging then: SwiftUI's `ScrollPosition`
/// was written over by the drag, and an offset moved ahead of the size was
/// pulled back by UIKit's pan. Keyed on the oldest letter, not the first row: a
/// row standing first by itself can move under an older letter that names it.
///
/// It keeps a reader at the foot there too while the live letter grows, and as
/// the finished one takes its place (footplate-ios-fqqy), in the pass that
/// brings the new height: they stay as far from the foot as they were, so a
/// finger that drags them up is not held back. One higher up is not moved.
private struct KeepingPlace: UIViewRepresentable {
    var oldest: Int64?
    var newest: Int64?
    /// Whether the live letter stands under the letters this was made with.
    var lives: () -> Bool

    func makeUIView(context: Context) -> Keeper {
        let keeper = Keeper()
        keeper.isUserInteractionEnabled = false
        return keeper
    }

    func updateUIView(_ keeper: Keeper, context: Context) {
        keeper.oldest = oldest
        keeper.stands(newest: newest, lives: lives)
    }

    final class Keeper: UIView {
        /// Set by the update that brings an older page in, ahead of its layout.
        var oldest: Int64? {
            didSet {
                if let was = oldValue, let oldest, oldest < was { pageAbove = true }
            }
        }
        private var pageAbove = false
        private var newest: Int64?
        private var lives: () -> Bool = { false }
        /// A letter came where the live one stood, and is not laid out yet.
        private var replaced = false
        /// The offset before the height changed. Under a height that shrinks,
        /// as where a new message takes the last one's place, UIKit has moved
        /// it by the time the change is told.
        private var offset: CGFloat = 0
        private var observation: NSKeyValueObservation?

        func stands(newest: Int64?, lives: @escaping () -> Bool) {
            if newest != self.newest, self.lives() {
                replaced = true
                // The layout of this update is done by then.
                DispatchQueue.main.async { [weak self] in self?.replaced = false }
            }
            (self.newest, self.lives) = (newest, lives)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            var above = superview
            while let view = above, !(view is UIScrollView) { above = view.superview }
            observation = (above as? UIScrollView)?.observe(\.contentSize, options: [.old, .new, .prior]) { [weak self] scroll, change in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard !change.isPrior else {
                        self.offset = scroll.contentOffset.y
                        return
                    }
                    guard let was = change.oldValue?.height, let now = change.newValue?.height, now != was else { return }
                    if self.pageAbove, now > was {
                        self.pageAbove = false
                        scroll.contentOffset.y += now - was
                    } else if self.replaced || self.lives() {
                        self.keepFoot(scroll, from: was, to: now)
                    }
                }
            }
        }

        private func keepFoot(_ scroll: UIScrollView, from was: CGFloat, to now: CGFloat) {
            let insets = scroll.adjustedContentInset
            func foot(_ height: CGFloat) -> CGFloat { max(-insets.top, height - scroll.bounds.height + insets.bottom) }
            let short = max(0, foot(was) - offset)
            guard short <= footSlop else { return }
            scroll.contentOffset.y = max(-insets.top, foot(now) - short)
        }
    }
}

/// How far from the foot a reader still stands at it.
private let footSlop: CGFloat = 64

// One conversation (design 3.5), the root of the Chat tab: the name and its
// state word stand in the place's header (`ChatScreen`), over the tabs; the
// letters oldest first with the newest at the foot, the correspondent's the
// width of the screen on no surface and the person's own in a bubble at the
// right, each drawn by its Markdown (`MessageText`), its words selected by
// the system's own hold, and under it a Copy of the whole letter beside its
// time (`LetterFoot`, footplate-ios-j9p8); its images under its
// text, opened full on tap, and its other files as rows, each with its size
// and a Save that offers the file to the system's Files dialog
// (footplate-ios-6frj), an MP4's with a Play too (`FileRow`); the composer, one box, holding the field
// with the pictures picked for the letter above it, a row of thumbnails
// each with its own cross, and, under them, the plus (a menu: Camera,
// Photos), the microphone where the phone hears on the device, and the
// round arrow that sends. A recording puts a strip in the place of the plus
// and the microphone: a cross that drops it, the sound, and a stop that
// keeps its words in the field (footplate-ios-tedd).
// Scrolling to the oldest letter reads the page before it, which stands above
// the letters on screen, leaving the reader on them. The
// yard's notices are drawn the same way, with no field. A chip
// tapped opens its bead as a sheet over the conversation, with an
// Open on the line under the card; a bead that is a page is not shown
// there, but opened on the Pages place. An ask stands under the first letter
// that names it, between the letter's words (or bubble) and its foot, or by
// itself between the letters at the time it was asked, as a card (`AskRow`):
// the question, then which ask and how long, or the answer once it is decided.
// A tap anywhere on it opens the card in Decide, where it is answered
// (footplate-ios-x2y5).
struct ConversationScreen: View {
    @Bindable var model: ConversationModel
    @Bindable var line: LineModel
    var yard: String
    var with: String
    /// Whether Chat, and no place or panel over it, is in front.
    var workLineVisible = true
    /// The conversation Chat stands on, asked as the screen appears, so
    /// that one shown late does not open its own (`ConversationModel.open`).
    /// Not asked in `body`, where it would redraw the thread with the inbox.
    var standing: () -> ConversationRoute? = { nil }
    /// A chip tapped: its bead opens in a sheet over the conversation.
    var openBead: (String) -> Void = { _ in }
    /// A row's tap, and a bead card preview's Open card: the bead's ask opens
    /// as a card in Decide, with the bead and the ask's number.
    var openAsk: (String, Int64) -> Void = { _, _ in }
    /// The sheet's Open on the line: the bead's card opens on the
    /// Lines place, as a chip's tap did before the sheet.
    var openOnLine: (BeadRoute) -> Void = { _ in }
    /// A chip whose bead is a page: the page opens on the Pages place,
    /// and the sheet shuts for it.
    var openPage: (PageRoute) -> Void = { _ in }
    /// The preview releases its line observer when it closes; the
    /// Lines place keeps it when Open on the line hands off there.
    var beadSheetDismissed: () -> Void = {}
    @State private var field: String = ""
    @State private var scroll = ScrollTracker()
    /// The reader stands at the foot: the one thing of `scroll` that is drawn.
    @State private var atFoot = true
    @State private var showGallery = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var cameraVisit: Int? = nil
    /// The Save tapped, until the file it fetches is offered or it fails.
    @State private var saveTask: Task<Void, Never>? = nil
    /// The file the Files dialog is offered, and whether it stands.
    @State private var saved: SavedFile? = nil
    @State private var moving = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pageLinks) private var pageLinks
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The room left of the person's bubble (footplate-ios-43jb). A phone's is
    /// small, which leaves the bubble about 87% of the screen held upright. An
    /// iPad's conversation is the whole screen, where only the wider room keeps
    /// the bubble near 90%.
    private var bubbleRoom: CGFloat {
        widthClass == .regular && heightClass == .regular ? 60 : 20
    }

    /// Links in a letter: a chip opens its bead whole, a kept page's address
    /// opens the page, and any other web address opens as before.
    private var letterLinks: OpenURLAction {
        proseLinks(openBead: openBead, pages: pageLinks)
    }

    var body: some View {
        // The thread alone: what typing writes is read by the composer, a
        // view of its own, so that a keystroke redraws no letter and no row
        // (footplate-ios-v8xe).
        let state = model.thread
        // One save goes at a time: while one fetches, every Save waits.
        let saving = state.letters.contains { letter in
            letter.files.contains { $0.state == .fetching }
        }
        let rows = state.rows
        let foot = ConversationFoot(state, rows: rows)
        // A card right under another stands closer than the letters do.
        let stacked = stackedCards(rows)
        // The letters that come up from the composer: none where less motion
        // is asked for.
        let sent = reduceMotion ? [] : model.sentLetters
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    // Not lazy (footplate-ios-g0jx): a lazy stack
                    // registers a letter only once it has been laid
                    // out near the reader, so no scroll could name
                    // the foot before it was reached. The letters
                    // arrive a page at a time and an unchanged one
                    // is not read again (MessageText above), so
                    // laying out the pages read costs the parse of
                    // each letter once.
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: letterRoom) {
                            ForEach(rows) { row in
                                // The beads of the one reading above, not
                                // a reading per bubble: `state` rebuilds
                                // every letter's row, so a reading here
                                // paid it once per letter on screen
                                // (footplate-ios-g0jx).
                                switch row {
                                case .letter(let letter):
                                    letterBubble(letter, beads: state.knownBeads, saving: saving, opened: state.openedAsk, reactable: state.reactable)
                                        .modifier(GrowFromComposer(grows: sent.contains(letter.seq)))
                                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(threadSpace)).minY }
                                            action: { scroll.tops[letter.seq] = $0 }
                                case .ask(let ask):
                                    AskRow(ask: ask, opened: ask.id == state.openedAsk, openAsk: openAsk)
                                        .padding(.top, stacked.contains(ask.id) ? cardRoom - letterRoom : 0)
                                }
                            }
                        }
                        ConversationTail(
                            letters: state.letters, work: state.work, yard: yard, name: with, model: model,
                            beads: state.knownBeads, reactable: state.reactable, links: letterLinks, openAsk: openAsk,
                            isVisible: workLineVisible && atFoot && !showGallery && !showCamera && !moving
                        ) {
                            if scroll.tracking.follows(mine: false) { scrollToFoot(proxy, animated: true) }
                        }
                        .id(ConversationRow.ID.tail)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(threadSpace)).maxY }
                            action: { scroll.end = $0 }
                    }
                    .coordinateSpace(.named(threadSpace))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                    .background(alignment: .top) {
                        KeepingPlace(
                            oldest: state.letters.first?.seq, newest: state.letters.last?.seq,
                            lives: { [model, letters = state.letters] in model.growing(under: letters).letter != nil }
                        )
                        .frame(width: 0, height: 0)
                    }
                }
                // Over the empty thread, which takes no touch from it.
                .overlay { if state.loading { Loading(says: "Reading the conversation…").allowsHitTesting(false) } }
                // SwiftUI's default shuts no keyboard here: a drag from
                // the thread down into it does, which is how the banner and
                // the header come back on a phone held sideways (yd-896k).
                .scrollDismissesKeyboard(.interactively)
                // The foot is where a conversation stands when it
                // opens (footplate-ios-g0jx): the scrolls to it wait
                // for the stack's first layout, when every letter
                // of the page stands in it to be named.
                .onAppear {
                    scroll.tracking.reset()
                    atFoot = true
                    scrollToFoot(proxy, animated: false)
                }
                .onChange(of: foot) { before, foot in
                    // The first page to land opens at the foot,
                    // whatever the geometry of the empty screen
                    // said a moment before; a later letter or ask is
                    // followed only as the tracking allows.
                    guard foot.row != nil else { return }
                    if before.row == nil {
                        scrollToFoot(proxy, animated: false)
                    } else if foot.letter != before.letter, tookLivePlace(state.letters) {
                        // It stands where the live one stood, and whoever
                        // read that at the foot is at the foot of this.
                        return
                    } else if scroll.tracking.follows(mine: foot.mine && foot.letter != before.letter) {
                        // A letter just sent is scrolled to at once, so
                        // that it is seen to grow; the scroll below, which
                        // waits, then has nothing left to do.
                        if let letter = foot.letter, letter != before.letter, !reduceMotion, model.sentLetters.contains(letter) {
                            Task { @MainActor in
                                withAnimation(.easeOut(duration: sentMotion)) { goToFoot(proxy) }
                            }
                        }
                        scrollToFoot(proxy, animated: true)
                    }
                }
                .onScrollGeometryChange(for: ConversationScrollEdges.self) { geometry in
                    let top = -geometry.contentInsets.top
                    // The container's size leaves both insets out, so of
                    // the two only the top one is taken off the content.
                    let bottom = max(top, geometry.contentSize.height - geometry.containerSize.height - geometry.contentInsets.top)
                    return ConversationScrollEdges(
                        atTop: geometry.contentOffset.y <= top + 1,
                        atFoot: geometry.contentOffset.y >= bottom - footSlop,
                        hasOlder: state.more,
                        container: geometry.containerSize,
                        height: geometry.contentSize.height
                    )
                } action: { old, edges in
                    // Written only where the edges changed, so a
                    // geometry pass that changes nothing redraws
                    // nothing (footplate-ios-g0jx).
                    // A turn, the keyboard or a composer that grew
                    // changes the room: a reader at its foot stays
                    // there (footplate-ios-w0sw).
                    let stays = scroll.tracking.staysAtFoot(from: old.container, to: edges.container)
                    let grew = edges.height > old.height
                    // Kept there by `KeepingPlace` as the live letter
                    // grows, whichever of height and offset is told first.
                    let kept = grew && scroll.tracking.atFoot && model.growing(under: state.letters).letter != nil
                    let older = scroll.tracking.update(edges, staying: stays || kept, grew: grew)
                    scroll.room = edges.container.height
                    if atFoot != scroll.tracking.atFoot { atFoot = scroll.tracking.atFoot }
                    if stays { scrollToFoot(proxy, animated: false) }
                    if older {
                        Task { await model.older() }
                    }
                }
            }
            ConversationComposer(
                model: model, yard: yard, with: with, writable: state.writable,
                field: $field, showGallery: $showGallery, showCamera: $showCamera, cameraVisit: $cameraVisit
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(ThemeColor.textPrimary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .onAppear {
            model.open(yard: yard, with: with, standing: standing())
            // The model's draft is the field's: one kept across a leave,
            // or one the bead card's Ask started with the bead's id.
            field = model.draftText
            // The microphone is drawn from what the phone says now, never
            // from an earlier launch's reading.
            model.readDictationGate()
        }
        .onDisappear {
            saveTask?.cancel()
            // Only its own conversation: Chat's next one may have opened.
            model.leave(yard: yard, with: with)
        }
        // A crew member alone has a state word. Not ended on `.inactive`, which
        // a swipe for Control Center is too.
        .task(id: WritingVisit(
            yard: yard, with: with,
            follows: workLineVisible && state.state != nil && scenePhase != .background
        )) {
            guard workLineVisible, state.state != nil, scenePhase != .background else { return }
            await model.followWriting(yard: yard, with: with)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                model.backgrounded()
            case .active:
                // A consent given in Settings, or a model downloaded, while
                // the app was away.
                model.readDictationGate()
            default:
                break
            }
        }
        .photosPicker(isPresented: $showGallery, selection: $pickerItems, maxSelectionCount: maxAttached, selectionBehavior: .ordered, matching: .images)
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            pickerItems = []
            guard let visit = model.attachmentVisit(yard: yard, with: with) else { return }
            // In the order the picker numbered them, so that the row keeps
            // that order. Reserve all their places before
            // their asynchronous reads begin; Send joins those reads, and a
            // late read after navigation is rejected by its visit. A pick is
            // named by its number so a failure says which it was.
            for (number, item) in items.enumerated() {
                model.attach(
                    load: { try? await item.loadTransferable(type: Data.self) },
                    name: "photo \(number + 1)", yard: yard, with: with, visit: visit
                )
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { data in
                if let data, let cameraVisit {
                    model.attach(bytes: data, name: "photo.jpg", yard: yard, with: with, visit: cameraVisit)
                }
            }
            .ignoresSafeArea()
        }
        // The picture opened, over the screen, from which a swipe goes to the
        // conversation's others.
        .fullScreenCover(isPresented: Binding(get: { model.shownPicture != nil }, set: { if !$0 { model.closePicture() } })) {
            ConversationPictures(model: model)
        }
        .sheet(item: sheetBinding, onDismiss: beadSheetDismissed) { route in
            BeadSheet(
                line: line, route: route,
                openOnLine: openOnLine,
                openAsk: { bead, ask in
                    model.closeBeadSheet()
                    openAsk(bead, ask)
                },
                openPage: openPage
            )
        }
        // The file a Save fetched, offered to the system's Files dialog, which
        // asks where to put it and moves it there: no copy of it is staged, as
        // an exporter's is, to be left behind by a dialog that is shut. A
        // refusal of the dialog is said under the row; whichever way the
        // dialog ends, the file's directory goes.
        .fileMover(
            isPresented: $moving, file: saved?.url,
            onCompletion: { result in
                if case .failure(let error) = result, let done = saved {
                    model.notSaved(hash: done.hash, because: error)
                }
            },
            onCancellation: {}
        )
        .onChange(of: moving) { _, shown in
            guard !shown, let done = saved else { return }
            model.discardSaved(hash: done.hash)
            saved = nil
        }
    }

    /// Save on a file's row: the file is fetched, and the Files dialog is
    /// offered it once it is written. A tap while a save goes does nothing. A
    /// screen that goes meanwhile takes the task with it, and the file with
    /// the task.
    private func save(_ hash: String) {
        guard saveTask == nil else { return }
        saveTask = Task {
            defer { saveTask = nil }
            guard let url = await model.saveFile(hash) else { return }
            guard !Task.isCancelled else {
                model.discardSaved(hash: hash)
                return
            }
            saved = SavedFile(url: url, hash: hash)
            moving = true
        }
    }

    /// A scroll to the foot, deferred past the stack's first layout:
    /// named before it, a scroll finds no letter to go to and is lost
    /// (footplate-ios-g0jx). The opening scroll jumps: animated over
    /// the whole thread it crawls, where a followed letter's is short.
    /// What stands at the foot is read when the scroll runs, not when it is
    /// asked for: sending several lines empties the field, which changes the
    /// room, and the letter may reach the thread before the scroll that
    /// change asked for has run (footplate-ios-w0sw).
    private func scrollToFoot(_ proxy: ScrollViewProxy, animated: Bool) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            if animated {
                withAnimation { goToFoot(proxy) }
            } else {
                goToFoot(proxy)
            }
        }
    }

    /// The scroll itself, of every scroll to the foot: where `footScroll` says
    /// of the thread as it stands now, so that none of them undoes another.
    private func goToFoot(_ proxy: ScrollViewProxy) {
        let letters = model.thread.letters
        let to = footScroll(letters: letters, live: model.growing(under: letters).letter, fits: scroll.fits)
        proxy.scrollTo(to.id, anchor: to.anchor)
    }

    /// Whether the last of `letters` is the one that the live letter became:
    /// without it that one would stand.
    private func tookLivePlace(_ letters: [Shown]) -> Bool {
        guard let last = letters.last, !last.mine, last.answered != 0 else { return false }
        return model.growing(under: letters.dropLast()).letter?.answers == last.answered
    }

    /// The chip's bead as a sheet, shut on a swipe down.
    private var sheetBinding: Binding<BeadRoute?> {
        Binding(get: { model.sheetShown }, set: { if $0 == nil { model.closeBeadSheet() } })
    }

    /// The person's own letter is a bubble on the right, as wide as its
    /// words and no wider than the conversation less `bubbleRoom` at the left;
    /// any other (the crew's, the yard's notices) is drawn the width of the
    /// conversation on no surface. Its words are selected by the system's own
    /// hold, and under it stands `LetterFoot`, the Copy of the whole letter,
    /// another's thumbs and the time. The cards of the asks it names stand
    /// under it and over that foot, the width of the conversation whoever wrote
    /// it, for a box inside the bubble would be a box in a box.
    private func letterBubble(_ letter: Shown, beads: Set<String>, saving: Bool, opened: String?, reactable: Bool) -> some View {
        let bubble = RoundedRectangle(cornerRadius: 8)
        // The room is the bubble's and the foot's: a card takes it too.
        let room: CGFloat = letter.mine ? bubbleRoom : 0
        return VStack(alignment: letter.mine ? .trailing : .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                if !letter.text.isEmpty {
                    // Equatable, so a letter whose words and beads are
                    // unchanged is not read into blocks again when
                    // another letter arrives or a row moves
                    // (footplate-ios-g0jx).
                    MessageText(text: letter.text, beads: beads)
                        .equatable()
                        .environment(\.openURL, letterLinks)
                        .textSelection(.enabled)
                }
                if !letter.images.isEmpty {
                    pictureTiles(letter)
                }
                // By place, not by hash: a letter may carry one file twice.
                ForEach(Array(letter.files.enumerated()), id: \.offset) { _, file in
                    FileRow(file: file, yard: yard, saving: saving) { save(file.hash) }
                }
            }
            .frame(maxWidth: letter.mine ? nil : .infinity, alignment: .leading)
            .padding(.horizontal, letter.mine ? 12 : 0)
            .padding(.vertical, letter.mine ? 8 : 0)
            .background(letter.mine ? ThemeColor.surfaceRaised.color : Color.clear, in: bubble)
            .overlay { if letter.mine { bubble.strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1) } }
            .padding(.leading, room)
            if !letter.asks.isEmpty {
                VStack(spacing: cardRoom) {
                    ForEach(letter.asks) { ask in
                        AskRow(ask: ask, opened: ask.id == opened, openAsk: openAsk)
                    }
                }
                .padding(.top, cardRoom)
            }
            LetterFoot(row: letterRow(letter, reactable: reactable), mine: letter.mine) { emoji in
                Task { await model.react(seq: letter.seq, emoji: emoji) }
            }
            .padding(.leading, room)
        }
        .frame(maxWidth: .infinity, alignment: letter.mine ? .trailing : .leading)
    }

    /// A letter's pictures under its text, as square tiles of one size in
    /// rows that wrap (footplate-ios-dh7w). By place, not by hash: a letter
    /// may carry one file twice. A tap opens a picture full.
    private func pictureTiles(_ letter: Shown) -> some View {
        FlowLayout(spacing: 6, rowSpacing: 6, hugs: true) {
            ForEach(placedImages(letter)) { placed in
                PictureTile(bytes: placed.image.bytes, key: placed.image.hash, name: placed.image.name, side: letterTileSide, missed: placed.image.missed) {
                    model.openPicture(ViewedPicture.id(seq: letter.seq, place: placed.id))
                }
            }
        }
        .padding(.top, letter.text.isEmpty ? 0 : 8)
    }
}

/// What stands under a letter (footplate-ios-j9p8), as `letterRow` has it: its
/// icons, the Copy of the whole letter where it has text and the thumbs under
/// another's (footplate-ios-sdkk); then the time and the emoji beside them, or,
/// where both do not fit, as at large text, on a line of their own. The row is
/// 40 points high and holds the room around it, so no more stands over it. A
/// letter with no icon has them alone, in the room the time had. At the left of
/// another's letter the icons are pulled over the margin, so that the first
/// glyph and the words share an edge; at the person's right the row ends where
/// the bubble's words do.
struct LetterFoot: View {
    var row: LetterRow
    /// The person's own, at the right.
    var mine: Bool
    /// A thumb's tap, with what it gives.
    var react: (String) -> Void

    var body: some View {
        if row.copy != nil || row.thumbs {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    icons
                    after
                }
                VStack(alignment: mine ? .trailing : .leading, spacing: 0) {
                    icons
                    after
                }
            }
            .padding(.trailing, mine ? 12 : 0)
        } else if !row.after.isEmpty {
            after
                .padding(.horizontal, mine ? 12 : 0)
                .padding(.top, mine ? 2 : 6)
        }
    }

    private var icons: some View {
        HStack(spacing: 0) {
            if let copy = row.copy {
                CopyIcon(text: copy, label: "Copy message", underLetter: true)
                    .accessibilityIdentifier("letter-copy")
            }
            if row.thumbs {
                ThumbIcon(symbol: "hand.thumbsup", label: "Good", chosen: row.chosen == thumbUp) { react(thumbUp) }
                    .accessibilityIdentifier("letter-good")
                ThumbIcon(symbol: "hand.thumbsdown", label: "Not good", chosen: row.chosen == thumbDown) { react(thumbDown) }
                    .accessibilityIdentifier("letter-not-good")
            }
        }
        .padding(.leading, mine ? 0 : -(row.copy == nil ? ThumbIcon.glyphInset : CopyIcon.underLetterInset))
    }

    @ViewBuilder private var after: some View {
        if !row.after.isEmpty {
            Text(row.after)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
        }
    }
}

/// A thumb under another's letter, drawn as the Copy beside it: a 14-point
/// glyph in a button 48 wide and 40 high whose target reaches 44. The one the
/// person gave is filled, in the words' colour, on a quiet ground of 28
/// points, and says it is selected.
private struct ThumbIcon: View {
    /// How far the button reaches past its glyph on each side, for a row that
    /// starts with a thumb.
    static let glyphInset: CGFloat = 16.5

    /// The SF symbol; its `.fill` draws the chosen one.
    var symbol: String
    var label: String
    var chosen: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: chosen ? "\(symbol).fill" : symbol)
                .font(.system(size: 14))
                .foregroundStyle((chosen ? ThemeColor.textPrimary : ThemeColor.textSecondary).color)
                .frame(width: 28, height: 28)
                .background(chosen ? ThemeColor.surfaceHover.color : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                .frame(width: 48, height: 40)
                .contentShape(Rectangle().size(width: 48, height: 44))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The conversation's pictures over the screen, read from the model as they
/// stand, so that one a letter brings meanwhile joins them at the end.
private struct ConversationPictures: View {
    var model: ConversationModel

    var body: some View {
        PictureViewer(pictures: model.thread.pictures, shown: model.shownPicture ?? "") { model.closePicture() }
    }
}

/// The room between two letters, and between a card and a letter.
private let letterRoom: CGFloat = 20
/// The room between two cards, and between a letter's words (or its bubble)
/// and its first card.
private let cardRoom: CGFloat = 12

/// The ids of the asks that stand right under another card: each by itself,
/// after one that does too.
private func stackedCards(_ rows: [ConversationRow]) -> Set<String> {
    Set(zip(rows, rows.dropFirst()).compactMap { above, row -> String? in
        if case .ask = above, case .ask(let ask) = row { return ask.id }
        return nil
    })
}

/// How long a sent letter takes to grow into its place.
private let sentMotion = 0.18

/// A letter the person just sent comes up from the composer and grows to its
/// place and size (footplate-ios-ks1s), easing out with no bounce; nothing
/// waits for it. Any other letter stands where it is. It starts small at the
/// foot of what is shown, right above the composer, however short the thread.
private struct GrowFromComposer: ViewModifier {
    var grows: Bool
    @State private var arrived = false

    func body(content: Content) -> some View {
        if grows {
            let small = !arrived
            content
                .visualEffect { effect, proxy in
                    // The room between the letter and the composer.
                    let room = proxy.bounds(of: .scrollView).map { max(0, $0.maxY - proxy.size.height) } ?? 0
                    return effect
                        .scaleEffect(small ? 0.6 : 1, anchor: .bottomTrailing)
                        .offset(y: small ? room + 24 : 0)
                        .opacity(small ? 0.4 : 1)
                }
                .onAppear {
                    withAnimation(.easeOut(duration: sentMotion)) { arrived = true }
                }
        } else {
            content
        }
    }
}

/// What stands under the last row of a conversation: the answer its member is
/// writing, where the yard streams it, with the card they wait for and the Stop
/// of their turn, or else the line that says they are at work, or nothing. A
/// view of its own, which alone reads what the stream says, so that a line of
/// it draws this and no letter above.
private struct ConversationTail: View {
    /// The thread's, as they are drawn over this.
    var letters: [Shown]
    var work: CrewWork?
    var yard: String
    var name: String
    var model: ConversationModel
    var beads: Set<String>
    var reactable: Bool
    var links: OpenURLAction
    /// Opens the card of a question under the live letter, as a card's row does.
    var openAsk: (String, Int64) -> Void
    /// Whether the line of work is in sight.
    var isVisible: Bool
    /// The line of work came or went.
    var workMoved: () -> Void

    var body: some View {
        let route = ConversationRoute(yard: yard, with: name)
        let growing = model.growing(under: letters)
        let working = growing.letter == nil && !growing.quiet ? work : nil
        VStack(alignment: .leading, spacing: 0) {
            if let letter = growing.letter {
                LiveLetterView(
                    letter: letter, route: route,
                    member: name, beads: beads, reactable: reactable, links: links,
                    answer: { card, option in
                        Task { await model.answerLive(card, option: option, in: route) }
                    },
                    openCard: { openAsk($0.bead, $0.ask) },
                    stop: { route, spell in Task { await model.stopTurn(in: route, spell: spell) } }
                )
                .padding(.top, letterRoom)
            } else if let working {
                CrewWorkLine(work: working, yard: yard, name: name, model: model, isVisible: isVisible)
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: working != nil) { if growing.letter == nil { workMoved() } }
    }
}

/// What the following of a member's writing lasts as long as.
private struct WritingVisit: Equatable {
    var yard: String
    var with: String
    var follows: Bool
}

/// Three dots that move while somebody is at work, still where the system asks
/// for less motion.
struct WorkingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "ellipsis")
            .font(.system(.body, weight: .bold))
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !reduceMotion)
            .accessibilityHidden(true)
    }
}

/// The line under a crew member's last letter (footplate-ios-rpk6): while
/// their session works, three dots that move, the word, the seconds since the
/// app first saw them working and, on the operator's device, what they did last
/// (`ConversationModel.followAct`, asked while the line stands), as the
/// desktop's footplate has it; while it waits at a prompt only a person in its
/// pane can answer, a still dot and that they are blocked. The dots are still
/// where the system asks for less motion. One line: a long act is cut at its
/// end, the word and the seconds never. A view of its own, so that each second,
/// and each new act, draws the line and no letter.
private struct CrewWorkLine: View {
    var work: CrewWork
    var yard: String
    var name: String
    /// Read for the act alone, which is no part of the thread.
    var model: ConversationModel
    var isVisible: Bool
    /// The session's Screen, which stands over the line while it is open.
    @Environment(ScreenModel.self) private var screens: ScreenModel?

    /// What the asking for the act lasts as long as: one visible line's count.
    private struct Count: Equatable {
        var yard: String
        var name: String
        var since: Date
        var visible: Bool
    }

    var body: some View {
        let actVisible = isVisible && model.shownPicture == nil && model.sheetShown == nil && screens?.route == nil
        Group {
            switch work {
            case .working(let since):
                let act = model.act(yard: yard, with: name, since: since)
                HStack(spacing: 8) {
                    WorkingDots()
                    TimelineView(.periodic(from: since, by: 1)) { context in
                        HStack(spacing: 0) {
                            // The word and the seconds stand whole: the act alone is cut.
                            Text("Working \(max(0, Int(context.date.timeIntervalSince(since))))s")
                                .monospacedDigit()
                                .fixedSize()
                            if let act {
                                Text(verbatim: " · \(act)")
                                    .lineLimit(1)
                                    .accessibilityLabel(Text(verbatim: act))
                            }
                        }
                    }
                }
                .foregroundStyle(ThemeColor.textSecondary.color)
                .accessibilityAddTraits(.updatesFrequently)
                .task(id: Count(yard: yard, name: name, since: since, visible: actVisible)) {
                    guard actVisible else { return }
                    await model.followAct(yard: yard, with: name, since: since) { screens?.route != nil }
                }
            case .blocked:
                HStack(spacing: 8) {
                    Circle()
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text("\(name) is blocked")
                }
                .foregroundStyle(ThemeColor.textAccent.color)
            }
        }
        .themeType(.meta)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("conversation-work")
    }
}

/// The side of a letter's picture tile, and of the smaller one in the
/// composer.
private let letterTileSide: CGFloat = 100
private let attachedTileSide: CGFloat = 64

/// The pixels of the preview of a tile `side` points wide.
private func previewPixels(_ side: CGFloat, scale: CGFloat) -> Int {
    Int((side * scale).rounded())
}

/// One picture in a square tile (footplate-ios-dh7w): fitted whole in it and
/// centred, never made larger than it is, on a quiet ground with rounded
/// corners. It stands a few points in from the edge, so that a square one
/// keeps its own corners. Its name stands for a picture that cannot be had,
/// and a spinner over one being prepared or sent. What it draws is a preview
/// the tile's size, made off the main actor and kept (`PicturePreviews`), so
/// that one seen before stands in the first frame; while one is made the
/// ground stands alone (footplate-ios-m8fs).
private struct PictureTile: View {
    var bytes: Data?
    /// What its preview is kept under: the picture's hash, or the pick's id.
    var key: String
    var name: String
    var side: CGFloat
    /// Asked of the yard and not answered with one.
    var missed = false
    var busy = false
    /// A tap on a tile whose picture stands; nil for one that takes no tap.
    var open: (() -> Void)? = nil
    @Environment(\.displayScale) private var displayScale
    /// What this tile made of its bytes, held here so that the cache letting
    /// it go blanks nothing on screen.
    @State private var made: Made? = nil

    private struct Request: Equatable {
        var key: String
        var pixels: Int
    }

    private struct Made {
        var request: Request
        /// Nil where the bytes are no picture.
        var preview: PicturePreview?
    }

    var body: some View {
        let pixels = previewPixels(side, scale: displayScale)
        let request = Request(key: key, pixels: pixels)
        let current = made?.request == request ? made : nil
        let preview = current?.preview ?? PicturePreviews.cached(key, pixels: pixels)
        let label = name.isEmpty ? "Picture" : name
        let tile = ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(ThemeColor.surfaceSunken.color)
            if let preview {
                Image(uiImage: preview.image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: min(preview.size.width, side - 8), maxHeight: min(preview.size.height, side - 8))
                    .accessibilityLabel(label)
            } else if !busy, missed || current != nil {
                // Asked and answered with nothing, or with bytes that are no
                // picture: the file's name. While asked for or made, the
                // ground alone.
                Text(label)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .truncationMode(.middle)
                    .padding(6)
            }
            if busy {
                ProgressView()
                    .controlSize(.small)
                    .padding(4)
                    .background(ThemeColor.surfaceApp.color, in: Circle())
                    .accessibilityLabel(bytes == nil ? "Preparing \(label)" : "Sending \(label)")
            }
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
        .task(id: bytes == nil ? nil : request) {
            guard let bytes, made?.request != request else { return }
            let preview = await PicturePreviews.preview(of: bytes, key: key, pixels: pixels)
            if !Task.isCancelled { made = Made(request: request, preview: preview) }
        }
        if let open {
            tile.onTapGesture { if preview != nil { open() } }
        } else {
            tile
        }
    }
}

/// What stands under the letters: why a page or a letter did not go, what
/// dictation says, and the composer. A view of its own, reading the model's
/// `composing`, so that a keystroke draws this again and neither a letter nor
/// a row (footplate-ios-v8xe).
private struct ConversationComposer: View {
    var model: ConversationModel
    var yard: String
    var with: String
    /// False on the yard's notices, which have no field.
    var writable: Bool
    /// The field's words and what its plus opens, the screen's own.
    @Binding var field: String
    @Binding var showGallery: Bool
    @Binding var showCamera: Bool
    @Binding var cameraVisit: Int?

    private var canPhoto: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        let state = model.composing
        VStack(spacing: 0) {
            if let error = state.error {
                Text(error)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textError.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 4)
            }
            if writable {
                Divider().overlay(ThemeColor.borderSubtle.color)
                // What is heard and where it goes, at the first tap; or
                // the consent that is refused, with its way to Settings.
                if let line = state.dictation.line {
                    dictationLineView(line, settings: state.dictation.settings)
                }
                composer(state)
            }
        }
    }

    /// The composer (footplate-ios-xb4g, as Android's since
    /// footplate-android-vhzg): one rounded box holding the picked
    /// pictures' row, the field with no border of its own and, under them,
    /// the icon row: the plus at the left, a menu that adds a picture, the
    /// microphone beside the round arrow at the right that sends
    /// (footplate-ios-tedd). While a recording stands the plus and the
    /// microphone give way to its strip. The box wears the field's old
    /// surface and hairline. The arrow is dim by the rule the Send button it
    /// replaces was disabled by, and stays lit while a recording stands, as
    /// Android's does: a send ends the recording and sends what it heard.
    private func composer(_ state: ComposerShown) -> some View {
        let nothingToSend = (field.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && state.attached.isEmpty && state.dictation.recording == nil) || state.sending || state.attaching > 0
        let box = RoundedRectangle(cornerRadius: 8)
        return VStack(alignment: .leading, spacing: 0) {
            if !state.tiles.isEmpty {
                attachedRow(state.tiles)
            }
            TextField("Write back", text: $field, axis: .vertical)
                .lineLimit(1...5)
                .accessibilityIdentifier("conversation-field")
                .themeType(.body)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .onChange(of: field) { _, text in
                    if text != model.draftText { model.draft(text) }
                }
                .onChange(of: state.draft) { _, draft in
                    // Not what a sent letter left, which is taken off below.
                    if draft.isEmpty, state.went == nil { field = "" }
                }
                // What the model writes to the draft (words heard), the field,
                // which keeps its own text, takes from it. A sent letter's
                // words it takes off its own text instead: a key may have
                // landed in it that the draft has not heard of yet, and neither
                // the draft without that key nor the old text with the words
                // may stand. Once only: a field that holds the draft already (a
                // screen come back to is given it as it appears), or that
                // missed a write, takes the draft.
                .onChange(of: state.written) { before, now in
                    if let went = state.went, now == before &+ 1, field != state.draft {
                        field = unsent(field, went: went)
                    } else {
                        field = model.draftText
                    }
                }
            HStack(spacing: 0) {
                if let recording = state.dictation.recording {
                    recordingStrip(recording)
                } else {
                    PlusMenu(
                        camera: canPhoto ? {
                            cameraVisit = model.attachmentVisit(yard: yard, with: with)
                            showCamera = cameraVisit != nil
                        } : nil,
                        photos: { showGallery = true },
                        paste: pastePictures
                    )
                    .frame(width: 48, height: 48)
                    Spacer(minLength: 0)
                    if state.dictation.microphone {
                        Button {
                            Task { await model.dictate() }
                        } label: {
                            Image(systemName: "mic")
                                .font(.system(size: 20))
                                .foregroundStyle(ThemeColor.textPrimary.color)
                                .frame(width: 48, height: 48)
                        }
                        .accessibilityLabel("Dictate")
                        .accessibilityIdentifier("conversation-dictate")
                    }
                }
                Button {
                    Task { await model.send() }
                } label: {
                    sendArrowGlyph(dim: nothingToSend)
                }
                .buttonStyle(SendArrowStyle(dim: nothingToSend))
                .disabled(nothingToSend)
                .accessibilityLabel("Send")
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .background(ThemeColor.surfaceRaised.color, in: box)
        .overlay { box.strokeBorder(ThemeColor.borderStrong.color, lineWidth: 1) }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    /// The clipboard's pictures into the row. The visit is taken before the
    /// read, which waits on the person where the pictures are another app's.
    private func pastePictures() {
        guard let visit = model.attachmentVisit(yard: yard, with: with) else { return }
        Task { model.paste(await clipboardPictures(), yard: yard, with: with, visit: visit) }
    }

    /// The two fixed glyph layers avoid reconfiguring a system symbol as
    /// the arrow changes between its disabled and sendable states.
    private func sendArrowGlyph(dim: Bool) -> some View {
        ZStack {
            Image(systemName: "arrow.up")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(ThemeColor.textDisabled.color)
                .opacity(dim ? 1 : 0)
            Image(systemName: "arrow.up")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(ThemeColor.textOnAccent.color)
                .opacity(dim ? 0 : 1)
        }
        .accessibilityHidden(true)
    }

    /// What a recording puts in the place of the plus and the microphone, as
    /// Android's strip does: the cross that drops the recording, the sound
    /// between, and the stop that keeps its words. The stop waits until the
    /// microphone is open, and for no second stop after it.
    private func recordingStrip(_ recording: Recording) -> some View {
        HStack(spacing: 0) {
            Button {
                model.cancelDictation()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 20))
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel("Cancel")
            .accessibilityIdentifier("conversation-dictate-cancel")
            SoundBars(model: model)
                .padding(.horizontal, 8)
                .accessibilityElement()
                .accessibilityLabel(recording == .listening ? "Listening" : "")
            Button {
                Task { await model.stopDictation() }
            } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 18))
                    .foregroundStyle((recording == .listening ? ThemeColor.textPrimary : ThemeColor.textDisabled).color)
                    .frame(width: 48, height: 48)
            }
            .disabled(recording != .listening)
            .accessibilityLabel("Stop")
            .accessibilityIdentifier("conversation-dictate-stop")
        }
        .frame(maxWidth: .infinity)
    }

    /// The line over the composer for the microphone: the first tap's words,
    /// or the refusal that hid it, with the link that opens this app's page
    /// in Settings, where the consent is given back.
    private func dictationLineView(_ line: String, settings: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(line)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("conversation-dictation-line")
            if settings, let url = URL(string: UIApplication.openSettingsURLString) {
                Link(destination: url) {
                    Text("Open Settings")
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textAccent.color)
                        .frame(minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("dictation-open-settings")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
    }

    /// The pictures picked for the letter, in the order they were picked:
    /// the letters' tiles, smaller, in a row that scrolls sideways, each with
    /// its own cross.
    private func attachedRow(_ tiles: [ComposerTile]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tiles) { tile in
                    attachedTile(tile)
                }
            }
            // Inside the composer's box: the first tile stands on the field's
            // own inset.
            .padding(.horizontal, 16)
        }
        .padding(.top, 12)
    }

    /// One picked picture's tile with the cross that takes it back, over its
    /// corner. The cross is drawn small, on a solid dot of the app's ground
    /// that the tile holds whole (so it shows on any picture, light or dark),
    /// while its button keeps the 48 point target; the tile takes no tap of
    /// its own. A picture the send under way carries has no cross.
    private func attachedTile(_ tile: ComposerTile) -> some View {
        ZStack(alignment: .topTrailing) {
            PictureTile(bytes: tile.bytes, key: tile.id.uuidString, name: tile.name, side: attachedTileSide, busy: tile.busy)
            if tile.removable {
                Button {
                    model.removeAttach(id: tile.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(ThemeColor.textPrimary.color)
                        .frame(width: 24, height: 24)
                        .background(ThemeColor.surfaceApp.color, in: Circle())
                        .padding(4)
                        .frame(width: 48, height: 48, alignment: .topTrailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(tile.name)")
            }
        }
        .frame(width: attachedTileSide, height: attachedTileSide)
    }

}

/// The file `saveFile` wrote, which the Files dialog is offered, and the hash
/// that names its directory.
private struct SavedFile {
    var url: URL
    var hash: String
}

/// The composer's plus, whose menu adds pictures. UIKit's button, for its
/// menu is made as it opens: whether the clipboard holds a picture is asked
/// then (footplate-ios-0kb9), and SwiftUI's `Menu` says nothing of opening.
/// Asking shows no prompt; taking the pictures may.
private struct PlusMenu: UIViewRepresentable {
    /// Nil where the phone has no camera.
    var camera: (() -> Void)?
    var photos: () -> Void
    var paste: () -> Void

    func makeUIView(context: Context) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20))
        configuration.baseForegroundColor = UIColor(named: ThemeColor.textPrimary.rawValue)
        let button = UIButton(configuration: configuration)
        button.accessibilityLabel = "Attach a picture"
        button.showsMenuAsPrimaryAction = true
        // Top to bottom as listed, wherever the menu opens: the camera nearest
        // the plus.
        button.preferredMenuElementOrder = .fixed
        let coordinator = context.coordinator
        button.menu = UIMenu(children: [UIDeferredMenuElement.uncached { $0(coordinator.items()) }])
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.menu = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    /// Holds the screen's latest closures for the menu that is made later.
    @MainActor
    final class Coordinator {
        var menu: PlusMenu
        init(_ menu: PlusMenu) { self.menu = menu }

        func items() -> [UIMenuElement] {
            func item(_ title: String, _ act: @escaping () -> Void) -> UIAction {
                UIAction(title: title) { _ in act() }
            }
            var items = [item("Photos", menu.photos)]
            if UIPasteboard.general.hasImages { items.append(item("Paste picture", menu.paste)) }
            if let camera = menu.camera { items.append(item("Camera", camera)) }
            return items
        }
    }
}

/// The composer's round arrow that sends: the primary button's fill and
/// its pressed one in a circle of 40 points; `dim` (nothing to send) is a
/// grey circle, the grey one step past the hover's so that it shows on the
/// box in the dark too. The glyph is sized and coloured on the label; the
/// style draws the circle. Its target is 48 points, yardr-design's Phone
/// size, as every other control here.
private struct SendArrowStyle: ButtonStyle {
    var dim: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 40, height: 40)
            .background(
                dim
                    ? ThemeColor.surfacePressed.color
                    : (configuration.isPressed ? ThemeColor.buttonPrimaryPressed.color : ThemeColor.buttonPrimary.color),
                in: Circle()
            )
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
    }
}

/// The sound the microphone hears, as bars in a row with the newest at the
/// right, the older going left. A place with no reading yet stands as a
/// short bar in the disabled grey, so the row is a line while no one speaks.
/// It reads the model's `levels` itself, apart from `state`, so that its
/// many changes redraw these bars and nothing else on the screen.
private struct SoundBars: View {
    var model: ConversationModel

    var body: some View {
        let levels = model.levels
        Canvas { context, size in
            let width: CGFloat = 3
            let gap: CGFloat = 3
            let floor: CGFloat = 2
            let room = max(0, Int((size.width + gap) / (width + gap)))
            let heard = Array(levels.suffix(room))
            for place in 0..<room {
                // From the right: place 0 is the newest.
                let level = place < heard.count ? heard[heard.count - 1 - place] : nil
                let height = max(floor, CGFloat(level ?? 0) * size.height)
                let x = size.width - CGFloat(place + 1) * width - CGFloat(place) * gap
                let bar = CGRect(x: x, y: (size.height - height) / 2, width: width, height: height)
                let color = level == nil ? ThemeColor.textDisabled.color : ThemeColor.textAccent.color
                context.fill(Path(roundedRect: bar, cornerRadius: width / 2), with: .color(color))
            }
        }
        .frame(height: 24)
        .frame(maxWidth: .infinity)
    }
}

/// The whole picture of `bytes`, decoded off the main actor for the zoom; nil
/// where they are no picture.
@MainActor
func wholePicture(_ bytes: Data) async -> UIImage? {
    await UIImage(data: bytes)?.byPreparingForDisplay()
}

/// One picture full screen, as `PictureViewer` pages through them: pinch to
/// zoom, a tap shuts it. The pager has the swipe while the picture is at its
/// own size and `zoomed` says when it is not.
struct FullPicture: View {
    var image: ShownImage
    var zoomed: Binding<Bool> = .constant(false)
    /// How the whole picture is decoded, which a test watches.
    var decode: @MainActor (Data) async -> UIImage? = wholePicture
    var onClose: () -> Void
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    /// The whole picture once decoded, off the main actor.
    @State private var whole: Whole? = nil
    @Environment(\.displayScale) private var displayScale

    private struct Whole {
        var hash: String
        /// Nil where the bytes are no picture.
        var image: UIImage?
    }

    var body: some View {
        // The tile's preview, where one was made, at once and in the place the
        // whole picture takes when it is decoded, so that the swap moves
        // nothing and a zoom begun on it stays (footplate-ios-m8fs).
        let preview = PicturePreviews.cached(image.hash, pixels: previewPixels(letterTileSide, scale: displayScale))
        let decoded = whole?.hash == image.hash ? whole : nil
        ZStack {
            ThemeColor.surfaceApp.color.ignoresSafeArea()
            if let shown = decoded?.image ?? preview?.image {
                Image(uiImage: shown)
                    .resizable()
                    .aspectRatio(preview.map { $0.size.width / $0.size.height }, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in scale = min(6, max(1, value.magnification)) }
                            .onEnded { _ in if scale == 1 { offset = .zero } }
                    )
                    // The drag pans a picture zoomed in; at its own size
                    // it is left out, so it cannot take a pager's swipe.
                    .simultaneousGesture(
                        DragGesture().onChanged { value in offset = value.translation },
                        including: scale > 1 ? .all : .subviews
                    )
                    .onChange(of: scale) { _, scale in zoomed.wrappedValue = scale > 1 }
                    .accessibilityLabel(image.name.isEmpty ? "Picture" : image.name)
            } else if image.missed || decoded != nil {
                // The name for a picture the yard missed or bytes that are no
                // picture; while asked for or decoded, the ground alone.
                Text(image.name.isEmpty ? "Picture" : image.name)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .padding(24)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onClose() }
        .task(id: image.bytes == nil ? nil : image.hash) {
            guard let bytes = image.bytes, whole?.hash != image.hash else { return }
            // Not sampled to the screen: the zoom goes to six times.
            let ready = await decode(bytes)
            if !Task.isCancelled { whole = Whole(hash: image.hash, image: ready) }
        }
    }
}

/// The camera, drawn by the system: its picture's JPEG bytes,
/// or nil where the person backed out. The system draws it, so
/// the app holds no capture pipeline of its own.
private struct CameraPicker: UIViewControllerRepresentable {
    var onPick: (Data?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            parent.onPick(image?.jpegData(compressionQuality: 0.95))
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onPick(nil)
            parent.dismiss()
        }
    }
}
