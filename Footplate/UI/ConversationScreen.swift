import PhotosUI
import SwiftUI
import UIKit

/// The foot of a conversation, which it follows: the last letter, the last row
/// (a card may stand under the letter) and whether that row is a card drawn
/// whole, which grows from its preview once its bead is read.
struct ConversationFoot: Equatable {
    var letter: Int64?
    var row: ConversationRow.ID?
    var drawn = false
    var mine = false

    init(_ state: ConversationState, rows: [ConversationRow]) {
        letter = state.letters.last?.seq
        row = rows.last?.id
        mine = rows.last?.mine ?? false
        drawn = switch rows.last {
        case .letter(let shown): shown.asks.last?.cardState != nil
        case .ask(let ask): ask.cardState != nil
        case nil: false
        }
    }
}

struct ConversationScrollEdges: Equatable {
    var atTop: Bool
    var atFoot: Bool
    var hasOlder: Bool
}

/// Remembers where the conversation is before a new letter arrives, and
/// asks for an older page only when the person returns to the top after
/// moving away from it.
struct ConversationScrollTracking: Equatable {
    private(set) var atFoot = true
    private var movedAwayFromTop = false

    mutating func reset() {
        atFoot = true
        movedAwayFromTop = false
    }

    mutating func update(_ edges: ConversationScrollEdges) -> Bool {
        atFoot = edges.atFoot
        guard !edges.atTop else {
            guard movedAwayFromTop else { return false }
            movedAwayFromTop = false
            return edges.hasOlder
        }
        movedAwayFromTop = true
        return false
    }

    func follows(mine: Bool) -> Bool {
        mine || atFoot
    }
}

/// Keeps the reader on their letters when an older page lands above them
/// (footplate-ios-sc5e). The offset stays where it was, which would leave them
/// at the top of the page just put over them, so it moves down by what the
/// content grew. It is moved on the UIScrollView, and only once that knows the
/// new size. A finger is often still dragging then: SwiftUI's `ScrollPosition`
/// was written over by the drag, and an offset moved ahead of the size was
/// pulled back by UIKit's pan. Keyed on the oldest letter, not the first row: a
/// card standing first by itself can move under an older letter that names it.
private struct KeepingPlace: UIViewRepresentable {
    var oldest: Int64?

    func makeUIView(context: Context) -> Keeper {
        let keeper = Keeper()
        keeper.isUserInteractionEnabled = false
        return keeper
    }

    func updateUIView(_ keeper: Keeper, context: Context) {
        keeper.oldest = oldest
    }

    final class Keeper: UIView {
        /// Set by the update that brings an older page in, ahead of its layout.
        var oldest: Int64? {
            didSet {
                if let was = oldValue, let oldest, oldest < was { pageAbove = true }
            }
        }
        private var pageAbove = false
        private var observation: NSKeyValueObservation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            var above = superview
            while let view = above, !(view is UIScrollView) { above = view.superview }
            observation = (above as? UIScrollView)?.observe(\.contentSize, options: [.old, .new]) { [weak self] scroll, change in
                MainActor.assumeIsolated {
                    guard let self, self.pageAbove, let was = change.oldValue?.height, let now = change.newValue?.height, now > was else { return }
                    self.pageAbove = false
                    scroll.contentOffset.y += now - was
                }
            }
        }
    }
}

// One conversation (design 3.5), the root of the Chat tab: the name and its
// state word stand in the place's header (`ChatScreen`), over the tabs; the
// letters oldest first with the newest at the foot, the correspondent's the
// width of the screen on no surface and the person's own in a bubble at the
// right, each drawn by its Markdown (`MessageText`); its images under its
// text, opened full on tap, and its other files as rows, each with its size
// and a Save that offers the file to the system's Files dialog
// (footplate-ios-6frj); the composer, one box, holding the field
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
// there, but opened on the Pages place. A card stands under the first letter
// that names it, or by itself between the letters at the time it was asked, as
// Decide's own card, answered here (`InlineAskCard`): a run card's file, and
// the QR of a pairing approved here, each open in a sheet over the
// conversation. A secret, a sign-in code, an identity and a mapping ask alone
// are a preview, the head faint, the question's first line and one Open card,
// which opens the card in Decide.
struct ConversationScreen: View {
    @Bindable var model: ConversationModel
    @Bindable var line: LineModel
    var yard: String
    var with: String
    /// A chip tapped: its bead opens in a sheet over the conversation.
    var openBead: (String) -> Void = { _ in }
    /// A preview's Open card: the bead's ask opens as a card in Decide,
    /// with the bead and the ask's number.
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
    @State private var scrollTracking = ConversationScrollTracking()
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

    /// Links in a letter: a chip opens its bead whole, a kept page's address
    /// opens the page, and any other web address opens as before.
    private var letterLinks: OpenURLAction {
        proseLinks(openBead: openBead, pages: pageLinks)
    }

    var body: some View {
        // The thread alone: what typing writes is read by the composer, a
        // view of its own, so that a keystroke redraws no letter and no card
        // (footplate-ios-v8xe).
        let state = model.thread
        // One save goes at a time: while one fetches, every Save waits.
        let saving = state.letters.contains { letter in
            letter.files.contains { $0.state == .fetching }
        } || state.asks.contains { ask in
            guard case .card(_, _, let card) = ask else { return false }
            return askIsSaving(card)
        }
        let rows = state.rows
        let foot = ConversationFoot(state, rows: rows)
        ZStack {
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
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(rows) { row in
                                // The beads of the one reading above, not
                                // a reading per bubble: `state` rebuilds
                                // every letter's row, so a reading here
                                // paid it once per letter on screen
                                // (footplate-ios-g0jx).
                                switch row {
                                case .letter(let letter):
                                    letterBubble(letter, beads: state.knownBeads, saving: saving)
                                case .ask(let ask):
                                    askView(ask, beads: state.knownBeads, saving: saving, inBubble: false)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                        .background(alignment: .top) {
                            KeepingPlace(oldest: state.letters.first?.seq).frame(width: 0, height: 0)
                        }
                    }
                    // The foot is where a conversation stands when it
                    // opens (footplate-ios-g0jx): the scrolls to it wait
                    // for the stack's first layout, when every letter
                    // of the page stands in it to be named.
                    .onAppear {
                        scrollTracking.reset()
                        if let last = foot.row {
                            scrollToFoot(proxy, last, animated: false)
                        }
                    }
                    .onChange(of: foot) { before, foot in
                        // The first page to land opens at the foot,
                        // whatever the geometry of the empty screen
                        // said a moment before; a later letter or card is
                        // followed only as the tracking allows.
                        guard let last = foot.row else { return }
                        if before.row == nil {
                            scrollToFoot(proxy, last, animated: false)
                        } else if scrollTracking.follows(mine: foot.mine && foot.letter != before.letter) {
                            scrollToFoot(proxy, last, animated: true)
                        }
                    }
                    .onScrollGeometryChange(for: ConversationScrollEdges.self) { geometry in
                        let top = -geometry.contentInsets.top
                        let bottom = max(top, geometry.contentSize.height - geometry.containerSize.height + geometry.contentInsets.bottom)
                        return ConversationScrollEdges(
                            atTop: geometry.contentOffset.y <= top + 1,
                            atFoot: geometry.contentOffset.y >= bottom - 64,
                            hasOlder: state.more
                        )
                    } action: { _, edges in
                        // Written only where the edges changed, so a
                        // geometry pass that changes nothing redraws
                        // nothing (footplate-ios-g0jx).
                        var tracked = scrollTracking
                        let older = tracked.update(edges)
                        if tracked != scrollTracking { scrollTracking = tracked }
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
            // The picture opened full, over the conversation: a
            // tap shuts it, as the back control does.
            if let full = state.full {
                FullPicture(image: full) { model.closePicture() }
                    .id(full.hash)
            }
            // Two sheets on one view fight for the presentation, so each of
            // these stands on a view of its own, apart from the chain below.
            Color.clear
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
                .sheet(item: Binding(get: { model.textShown }, set: { if $0 == nil { model.closeText() } })) { text in
                    PackTextScreen(text: text)
                }
            Color.clear
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
                .sheet(item: Binding(get: { model.pairingShown }, set: { if $0 == nil { model.closePairing() } })) { pairing in
                    pairingSheet(pairing.screen)
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(ThemeColor.textPrimary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .onAppear {
            model.open(yard: yard, with: with)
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
        .sheet(item: sheetBinding, onDismiss: beadSheetDismissed) { route in
            NavigationStack {
                VStack(spacing: 0) {
                    if line.card(for: route)?.details.page == true {
                        // The bead is only known for a page once it is read,
                        // so the sheet is open when it hands the page off.
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .task { openPage(PageRoute(yard: route.yard, bead: route.bead)) }
                    } else {
                        // A chip in the sheet's card hands off to the line,
                        // as Open on the line does: the sheet is no place to
                        // push another card behind.
                        BeadCardScreen(
                            model: line, route: route,
                            openBead: { openOnLine(BeadRoute(yard: route.yard, bead: $0)) },
                            openAsk: { bead, ask in
                                model.closeBeadSheet()
                                openAsk(bead, ask)
                            }
                        )
                        Button("Open on the line") {
                            openOnLine(route)
                        }
                        .buttonStyle(FootplateButtonStyle(primary: false))
                        .accessibilityIdentifier("bead-open-on-line")
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                    }
                }
            }
            .presentationDetents([.medium, .large])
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
    private func scrollToFoot(_ proxy: ScrollViewProxy, _ row: ConversationRow.ID, animated: Bool) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            if animated {
                withAnimation { proxy.scrollTo(row, anchor: .bottom) }
            } else {
                proxy.scrollTo(row, anchor: .bottom)
            }
        }
    }

    /// The QR of a pairing whose card was approved here. Done or a swipe down
    /// drops the code, as leaving its card in Decide does.
    private func pairingSheet(_ screen: PairingScreen) -> some View {
        NavigationStack {
            ScrollView {
                ApprovedPairingView(screen: screen) {
                    Task { await model.endPairing() }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { model.closePairing() }
                        .accessibilityIdentifier("pairing-done")
                }
            }
        }
    }

    /// The chip's bead as a sheet, shut on a swipe down.
    private var sheetBinding: Binding<BeadRoute?> {
        Binding(get: { model.sheetShown }, set: { if $0 == nil { model.closeBeadSheet() } })
    }

    /// The person's own letter is a bubble on the right, kept 60 points
    /// from the left; any other (the crew's, the yard's notices) is
    /// drawn the width of the conversation on no surface.
    private func letterBubble(_ letter: Shown, beads: Set<String>, saving: Bool) -> some View {
        let bubble = RoundedRectangle(cornerRadius: 8)
        return VStack(alignment: letter.mine ? .trailing : .leading, spacing: letter.mine ? 2 : 6) {
            VStack(alignment: .leading, spacing: 4) {
                if let copy = copyableMessage(letter) {
                    // Equatable, so a letter whose words and beads are
                    // unchanged is not read into blocks again when
                    // another letter arrives or a card moves
                    // (footplate-ios-g0jx).
                    MessageText(text: letter.text, beads: beads)
                        .equatable()
                        .environment(\.openURL, letterLinks)
                        .contextMenu {
                            Button("Copy message") {
                                UIPasteboard.general.string = copy
                            }
                        }
                }
                // By place, not by hash: a letter may carry one file twice.
                ForEach(placedImages(letter)) { placed in
                    pictureRow(placed.image, textAbove: !letter.text.isEmpty)
                }
                // By place, not by hash: a letter may carry one file twice.
                ForEach(Array(letter.files.enumerated()), id: \.offset) { _, file in
                    fileRow(file, saving: saving)
                }
                ForEach(letter.asks) { ask in
                    askView(ask, beads: beads, saving: saving, inBubble: letter.mine)
                }
            }
            .frame(maxWidth: letter.mine ? nil : .infinity, alignment: .leading)
            .padding(.horizontal, letter.mine ? 12 : 0)
            .padding(.vertical, letter.mine ? 8 : 0)
            .background(letter.mine ? ThemeColor.surfaceRaised.color : Color.clear, in: bubble)
            .overlay { if letter.mine { bubble.strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1) } }
            if !letter.time.isEmpty {
                Text(letter.time)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .padding(.horizontal, letter.mine ? 12 : 0)
            }
        }
        .padding(.leading, letter.mine ? 60 : 0)
        .frame(maxWidth: .infinity, alignment: letter.mine ? .trailing : .leading)
    }

    /// One card of the conversation: Decide's, or a preview with Open card.
    @ViewBuilder
    private func askView(_ ask: LetterAsk, beads: Set<String>, saving: Bool, inBubble: Bool) -> some View {
        switch ask {
        case .preview(let preview):
            AskPreviewView(ask: preview, openAsk: openAsk)
        case .card(let bead, let number, let card):
            InlineAskCard(
                bead: bead,
                state: card,
                saving: saving,
                beads: beads,
                inBubble: inBubble,
                choose: { model.chooseInline(bead: bead, ask: number, option: $0) },
                pick: { Task { await model.pickInline(bead: bead, ask: number) } },
                approve: { Task { await model.approveInline(bead: bead, ask: number) } },
                words: Binding(
                    get: { model.wordsShown(bead: bead, ask: number) },
                    set: { model.wordsInline(bead: bead, ask: number, $0) }
                ),
                typed: Binding(
                    get: { model.typedShown(bead: bead, ask: number) },
                    set: { model.typedInline(bead: bead, ask: number, $0) }
                ),
                openPicture: { model.openPicture($0) },
                saveFile: { save($0) },
                openText: { model.openText(bead: bead, ask: number, index: $0) },
                openInDecide: { openAsk(bead, number) },
                openBead: openBead
            )
        }
    }

    /// One file of a letter that is no image: what it is and its size, and a
    /// Save, which fetches it from the yard and offers it to the Files
    /// dialog. While it is fetched the Save gives way to its progress and no
    /// other Save goes; where it failed, the reason stands under the row in
    /// the error colour and a tap tries again. A row whose hash names no
    /// file has no Save. The name is the sender's, so an invisible character
    /// in it shows as its mark, as a card's file does.
    private func fileRow(_ file: ShownFile, saving: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                markedText(markedSpans(of: file.words), base: .textPrimary)
                    .themeType(.meta)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("file-row-\(file.hash)")
                if file.state == .fetching {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Fetching…")
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                    .frame(minHeight: 48)
                } else if file.savable {
                    Button("Save") { save(file.hash) }
                        .buttonStyle(SaveButtonStyle())
                        .disabled(saving)
                        .accessibilityLabel("Save \(file.name.isEmpty ? "file" : file.name)")
                        .accessibilityIdentifier("file-save-\(file.hash)")
                }
            }
            if case .failed(let why) = file.state {
                Text(why)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textError.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("file-error-\(file.hash)")
            }
        }
    }

    /// One image of a letter under its text, at no more than its
    /// natural size: a small picture stands small, and a large one
    /// shrinks aspect-fit into the 320-point ceiling; a tap opens
    /// it full. A placeholder box while asked for, and with the
    /// file's name where missed.
    private func pictureRow(_ image: ShownImage, textAbove: Bool) -> some View {
        let decoded = image.bytes.flatMap { UIImage(data: $0) }
        return Group {
            if let decoded {
                Image(uiImage: decoded)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: decoded.size.width, maxHeight: min(decoded.size.height, 320))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .onTapGesture { model.openPicture(image.hash) }
                    .accessibilityLabel(image.name.isEmpty ? "Picture" : image.name)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(ThemeColor.surfaceSunken.color)
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
                    .overlay {
                        // Asked and answered with nothing (or with
                        // bytes no picture): the file's name. While
                        // asked for, the box alone.
                        if image.missed || image.bytes != nil {
                            Text(image.name.isEmpty ? "Picture" : image.name)
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                                .padding(.horizontal, 12)
                        }
                    }
            }
        }
        .padding(.top, textAbove ? 8 : 0)
    }
}

/// What stands under the letters: why a page or a letter did not go, what
/// dictation says, and the composer. A view of its own, reading the model's
/// `composing`, so that a keystroke draws this again and neither a letter nor
/// a card (footplate-ios-v8xe).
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
                // While picked pictures are prepared, the word for them; the
                // pictures themselves stand inside the composer's box.
                if let preparing = attachingWords(state.attaching) {
                    Text(preparing)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 4)
                }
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
            if !state.attached.isEmpty {
                attachedRow(state.attached)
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
                    if draft.isEmpty { field = "" }
                }
                // The words heard are written to the draft by the model, and
                // the field, which keeps its own text, takes them from it.
                .onChange(of: state.dictation.written) { _, _ in
                    field = model.draftText
                }
            HStack(spacing: 0) {
                if let recording = state.dictation.recording {
                    recordingStrip(recording)
                } else {
                    Menu {
                        if canPhoto {
                            Button("Camera") {
                                cameraVisit = model.attachmentVisit(yard: yard, with: with)
                                showCamera = cameraVisit != nil
                            }
                        }
                        Button("Photos") { showGallery = true }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20))
                            .foregroundStyle(ThemeColor.textPrimary.color)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel("Attach a picture")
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
    /// a row of thumbnails that scrolls sideways, each with its own cross.
    private func attachedRow(_ attached: [Attached]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attached, id: \.id) { picture in
                    attachedThumb(picture)
                }
            }
            // Inside the composer's box: the first thumbnail stands on the
            // field's own inset.
            .padding(.horizontal, 16)
        }
        .padding(.top, 12)
    }

    /// One picked picture's thumbnail with the cross that takes it back,
    /// over its corner. The cross is drawn small, on a solid dot of the
    /// app's ground that the thumbnail holds whole (so it shows on any
    /// picture, light or dark), while its button keeps the 48 point target;
    /// the thumbnail takes no tap of its own.
    private func attachedThumb(_ attached: Attached) -> some View {
        ZStack(alignment: .topTrailing) {
            if let decoded = attached.bytes.isEmpty ? nil : UIImage(data: attached.bytes) {
                Image(uiImage: decoded)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel(attached.name)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(ThemeColor.surfaceSunken.color)
                    .frame(width: 64, height: 64)
                    .overlay {
                        Text(attached.name)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                            .lineLimit(2)
                            .padding(4)
                    }
            }
            Button {
                model.removeAttach(id: attached.id)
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
            .accessibilityLabel("Remove \(attached.name)")
        }
        .frame(width: 64, height: 64)
    }
}

/// The file `saveFile` wrote, which the Files dialog is offered, and the hash
/// that names its directory.
private struct SavedFile {
    var url: URL
    var hash: String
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

/// One picture full screen, over the conversation or, as a note's
/// opens it, over the screen: pinch to zoom, a tap shuts it. A pager
/// around it, a bead's Media, has the swipe while the picture is at its
/// own size and `zoomed` says when it is not.
struct FullPicture: View {
    var image: ShownImage
    var zoomed: Binding<Bool> = .constant(false)
    var onClose: () -> Void
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero

    var body: some View {
        ZStack {
            ThemeColor.surfaceApp.color.ignoresSafeArea()
            if let decoded = image.bytes.flatMap({ UIImage(data: $0) }) {
                Image(uiImage: decoded)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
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
            } else {
                Text(image.name.isEmpty ? "Picture" : image.name)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .padding(24)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onClose() }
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
