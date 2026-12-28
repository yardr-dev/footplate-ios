import SwiftUI
import UIKit

// The decide place and one decision (design 3.5): the open asks newest
// first (the beads by their newest ask, each bead's asks in the order they
// were asked), each a card — the only cards in the app — the weighty lines
// first; where none waits, a mark over "Nothing waits for you." stands there
// instead; then the two quiet groups (below); and last the decided, folded
// into one row, `Decided` with its count, which opens them in place, one line
// each, with the ask this phone decided last in sight under it while it is
// shut. A decided line opens its card, which marks the options that stand and
// says, under what became of the ask, the words that went with it; it offers
// no answer (one the yard took keeps its Change, below). A yard not read yet
// says so in place of the list, since the mark is for a yard that was read and
// holds no question. One decision is pushed onto the
// place's stack: the weighty lines first, the ask line (the bead and the
// ask, who asks, how long ago), the question, its context (always, its lines
// in place), then About and Activity, two buttons that open its own bead in
// sheets (its description, with the beads it is about each a page of theirs,
// and its notes newest first), the options with what each costs and the
// recommended one, which says why under its own row, the words, and Pick,
// Later and Decline, with Ask about this under them while the ask is open. A run
// ask is approved with Approve behind the unlock. A card the edge
// cannot approve shows what it proposes and the command that answers
// it on the yard's machine, with Copy, in place of Pick or Approve. A
// secret it offers takes one field per asked name that does not echo
// and Give behind the unlock: the login's code anywhere, any other
// where the yard is reached sealed; the web addresses in a card's
// question and context, the sign-in page among them, are links. A run
// card is its command as typed and its help line, then a row for each
// file the ask carries, in the yard's order; a row opens that file's
// whole text in a sheet over the card, under its name. The invisible
// characters of the lines a card proposes (a run's command and help
// line, a secret's lines), of a file's name and of its text are marked.
// A pairing card says, under its weight, the door its approval crosses;
// once approved, the QR screen of its pairing stands in the card's place
// until the person leaves.
// A code card (a page link's address, or a harness's sign-in code) draws its
// value under the context, with Copy and Share (`AskCodeView`), and is then
// answered with its own option, `Done`.
// A card that carries follow-on commands draws each whole, numbered in the
// order they run, with what it does and what it weighs: under a run card's
// command after `then, on approval:`, and on a question under the option
// whose pick runs it. The invisible characters of those lines are marked as a
// run card's command is. An approval that answers what they did keeps the
// card, which says in place of its buttons how many ran and how many wait.
// An ask that names a default is no wait: its card says under the options
// what the yard takes and when, and marks that option `default` quietly beside
// `recommended`; the list draws it in a quiet group of rows under the cards.
// A card the yard took says so in place of the answer, with Change, which
// opens the options with the standing pick chosen and sends it with Pick, or
// on a closed bead that the default stands.

/// The decisions list, in the place's own stack.
struct DecisionsScreen: View {
    @Bindable var inbox: InboxModel
    @Bindable var model: DecisionsModel
    @Bindable var decision: DecisionModel
    @Bindable var nav: Nav
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack(path: $nav.decidePath) {
            content
                .yardPlace(inbox: inbox, nav: nav, title: "Decide")
                .navigationDestination(for: DecisionRoute.self) { route in
                    // A screen of its own for each card: SwiftUI keeps one
                    // whose value only changed, as when a notification's tap
                    // replaces the path under a card on the screen, and a kept
                    // screen does not appear again, so the new card would never
                    // be opened. The fields are the card's too.
                    DecisionScreen(model: decision, yard: route.yard, bead: route.bead, ask: route.ask)
                        .id(route)
                }
        }
        // The Decided lines are the whole queue's: read when the place
        // appears, when the yard changes under it, when the yard
        // reloads under it and when an ask that named a default leaves its
        // open list (the yard took it), not on each return from a card
        // (`DecisionsModel.reading`).
        .onChange(of: model.reading, initial: true) {
            Task { await model.read() }
        }
        // A row of "Will take their default" says `takes 2` until its bead's
        // options are read: once for each ask, as it comes in.
        .task(id: model.unlabelled) {
            await model.readLabels()
        }
    }

    /// The list, or for a yard not read yet its sentence, as the other places
    /// say it (the indicator while nothing says why): the list's mark is for a
    /// yard that was read. One view in each case, so the header and the path
    /// are put on it once.
    @ViewBuilder
    private var content: some View {
        let state = inbox.state
        if let nothing = state.nothing {
            if state.loading {
                Loading(says: nothing)
            } else {
                Text(nothing)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 20)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        } else {
            list(model.state)
        }
    }

    private func list(_ state: DecisionsState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // The asks the yard will take the default of are no wait, so
                // with only those the list says so first, as with none at all.
                if state.open.isEmpty {
                    nothingWaits
                }
                ForEach(Array(state.open.enumerated()), id: \.offset) { _, card in
                    Button {
                        model.open(card)
                    } label: {
                        decisionCard(card)
                    }
                    .buttonStyle(.plain)
                }
                quietGroup("Will take their default", state.defaulting)
                quietGroup("Taken by default", state.defaulted)
                if !state.decided.isEmpty {
                    decidedRow(state)
                    if state.decidedOpen {
                        ForEach(Array(state.decided.enumerated()), id: \.offset) { _, line in
                            decidedLine(line)
                        }
                    } else if let line = state.justDecided {
                        decidedLine(line)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .refreshable { await model.read() }
    }

    /// The mark over its sentence, centred, with room round it: one thing to
    /// VoiceOver.
    private var nothingWaits: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 32))
                .accessibilityHidden(true)
            Text("Nothing waits for you.")
                .themeType(.body)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(ThemeColor.textSecondary.color)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .accessibilityElement(children: .combine)
    }

    /// The history, folded to its name and its count, with the chevron turned
    /// while its lines stand under it.
    private func decidedRow(_ state: DecisionsState) -> some View {
        Button {
            model.toggleDecided()
        } label: {
            HStack(spacing: 8) {
                Text("Decided")
                    .themeType(.section)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(state.decided.count)")
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .rotationEffect(.degrees(state.decidedOpen ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 4)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(state.decidedOpen ? "expanded" : "collapsed")
        .accessibilityIdentifier("decide-decided")
    }

    /// A decided ask: its question over what became of it, the whole line a
    /// button onto its card.
    private func decidedLine(_ line: DecidedLine) -> some View {
        Button {
            model.open(line)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.question)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .lineLimit(1)
                Text(line.what)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// A group of asks that name a default, quiet beside the waiting cards:
    /// hairline rows, not cards, with no count and no accent, since nothing in
    /// them calls the person. A group with no row is left out.
    @ViewBuilder
    private func quietGroup(_ title: String, _ rows: [DefaultRow]) -> some View {
        if !rows.isEmpty {
            Text(title)
                .themeType(.section)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 {
                        Rectangle().fill(ThemeColor.borderSubtle.color).frame(height: 1)
                    }
                    Button {
                        model.open(row)
                    } label: {
                        quietRow(row)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    /// The question, then the bead and what the yard takes or took, with the
    /// time at the right, or under them where the text is too large for both
    /// to have room.
    private func quietRow(_ row: DefaultRow) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.question)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .lineLimit(large ? nil : 2)
                Text("\(row.bead) · \(row.what)")
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .lineLimit(large ? nil : 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !row.when.isEmpty {
                Text(row.when)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .fixedSize(horizontal: !large, vertical: true)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }

    private func decisionCard(_ card: Card) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(card.weighty.enumerated()), id: \.offset) { _, line in
                markedText(markedSpans(of: line), base: .textPrimary)
                    .themeType(.label)
            }
            Text(card.title)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .lineLimit(1)
            Text(card.question)
                .themeType(.body)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !card.meta.isEmpty {
                Text(card.meta)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ThemeColor.surfaceRaised.color, in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1) }
        .contentShape(Rectangle())
    }
}

/// One decision, pushed onto the decide stack.
struct DecisionScreen: View {
    @Bindable var model: DecisionModel
    var yard: String
    var bead: String
    var ask: Int64
    /// What is typed for the card's secrets, by name: the model's call
    /// takes them as its argument, and they are kept nowhere else.
    @State private var secretValues: [String: String] = [:]
    @State private var saveTask: Task<Void, Never>? = nil
    @State private var saved: SavedAskFile? = nil
    @State private var moving: Bool = false
    @Environment(\.pageLinks) private var pageLinks

    var body: some View {
        let state = model.state
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let pairing = state.pairing {
                    ApprovedPairingView(screen: pairing) {
                        Task { await model.endPairing() }
                    }
                    if let done = state.done {
                        Text(done)
                            .themeType(.label)
                            .foregroundStyle(ThemeColor.textPrimary.color)
                            .padding(.top, 8)
                    }
                } else if state.read {
                    card(state)
                }
                if let error = state.error {
                    Text(error)
                        .themeType(.body)
                        .foregroundStyle(ThemeColor.textError.color)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        // On the scroll view and under the sheets below, which take no pull
        // from it.
        .refreshable { await model.refresh() }
        // Until the card is read, or says why not.
        .overlay {
            if !state.read, state.error == nil, state.pairing == nil {
                Loading(says: "Reading the decision…")
            }
        }
        // The bead's About and Activity, one at a time over the card, shut by
        // Done or a swipe down. On the scroll view and not beside the file's
        // sheet below, which stands on the card's outer chain: two sheets on
        // one view fight for the presentation.
        .sheet(item: Binding(get: { model.state.sheet }, set: { if $0 == nil { model.closeSheet() } })) { sheet in
            switch sheet {
            case .about(let id):
                AboutSheet(model: model, yard: yard, start: id)
            case .activity:
                ActivitySheet(model: model, yard: yard)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(ThemeColor.textPrimary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .navigationTitle("Decision")
        // Said here, not left to the list's: a stack built with the card
        // already on its path (`Nav.showDecision` before Decide was ever
        // shown) has none to take after, and its large title lands on the
        // card's first line.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { model.open(yard: yard, bead: bead, ask: ask) }
        .onDisappear {
            saveTask?.cancel()
            model.leave(yard: yard, bead: bead, ask: ask)
        }
        // Secrets the yard refused are not kept in the fields, and none
        // typed for another card's names is kept for this one.
        .onChange(of: state.givable) { _, gives in
            if !gives { secretValues = [:] }
        }
        .onChange(of: state.secretNames) { _, names in
            secretValues = secretValues.filter { names.contains($0.key) }
        }
        // A file the ask carries: shut on a swipe down, and gone once the
        // card no longer holds it.
        .sheet(item: Binding(get: { model.state.text }, set: { if $0 == nil { model.closeText() } })) { text in
            PackTextScreen(text: text)
        }
        // A picture of the ask's context or options opened full screen; a
        // note's picture opens inside its own sheet instead.
        .fullScreenCover(item: Binding(
            get: { model.state.sheet == nil ? model.state.fullPicture : nil },
            set: { if $0 == nil { model.closePicture() } }
        )) { image in
            PictureViewer(pictures: model.state.pictures(openedAt: image), shown: image.hash) { model.closePicture() }
        }
        // A non-image or cut-text file of the ask, staged and handed to the
        // system's Files dialog; its staging folder goes when the dialog ends.
        .fileMover(
            isPresented: $moving, file: saved?.url,
            onCompletion: { result in
                if case .failure(let error) = result, let done = saved {
                    model.notSavedAskFile(hash: done.hash, because: error)
                }
            },
            onCancellation: {}
        )
        .onChange(of: moving) { _, shown in
            guard !shown, let done = saved else { return }
            model.discardSavedAskFile(hash: done.hash)
            saved = nil
        }
    }

    @ViewBuilder
    private func card(_ state: DecisionState) -> some View {
        ForEach(Array(state.weighty.enumerated()), id: \.offset) { _, line in
            markedText(markedSpans(of: line), base: .textPrimary)
                .themeType(.label)
        }
        if let door = state.door {
            Text(door)
                .themeType(.body)
                .foregroundStyle(ThemeColor.textAccent.color)
                .accessibilityIdentifier("decision-door")
        }
        // Which ask this is, to select and copy whole: the words to answer it
        // by; at its end, the Copy of the whole card. The line and the question
        // stand with no card spacing between them, as the icon's 48 points
        // leave room enough under the line; the line keeps 8 of its own above
        // and below for when it wraps and is the taller of the two. The ask's
        // films and pictures stand between them.
        VStack(alignment: .leading, spacing: 0) {
            if !state.askLine.isEmpty {
                HStack(spacing: 8) {
                    Text(state.askLine)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("decision-ask-line")
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    CopyIcon(text: cardText(state), label: "Copy card")
                        .accessibilityIdentifier("decision-copy")
                        .padding(.trailing, -CopyIcon.glyphInset)
                }
            }
            if !state.filesOverQuestion.isEmpty {
                contextFiles(state, state.filesOverQuestion)
                    .padding(.bottom, 12)
            }
            linkedText(state.question)
                .themeType(.title)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .textSelection(.enabled)
                .environment(\.openURL, detailLinks)
        }
        if !state.context.isEmpty {
            contextLines(state)
        }
        if !state.filesUnderContext.isEmpty {
            contextFiles(state, state.filesUnderContext)
        }
        // A code card's value, which `Done` below then answers as any option.
        if let shownCode = state.shownCode {
            AskCodeView(shown: shownCode)
                .padding(.top, 4)
        }
        sheetButtons(state)
        let taken = state.taken
        let picking = state.elsewhere == nil && !state.approvable && !state.givable && state.done == nil && taken == nil
        let approving = state.approvable && state.done == nil
        let canChoose = state.unlocking == nil && !state.sending
        AskProposalView(state: state) { model.openText($0) }
        // A card the yard took by default shows its options only once Change
        // opens them, under its line.
        if !state.approvable, taken == nil {
            AskOptionsView(
                state: state,
                yard: yard,
                enabled: picking && canChoose,
                saving: isSaving(state),
                choose: { model.choose($0) },
                openPicture: { model.openPicture($0) },
                saveFile: { save($0) }
            )
        }
        // What the yard takes if nobody answers, over the answer.
        if let line = state.defaultLine {
            Text(line)
                .themeType(.body)
                .foregroundStyle(ThemeColor.textSecondary.color)
        }
        if let taken {
            takenBlock(state, taken: taken, canChoose: canChoose)
        } else if let done = state.done {
            Text(done)
                .themeType(.label)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .padding(.top, 8)
            if !state.decidedWords.isEmpty {
                Text(state.decidedWords)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .textSelection(.enabled)
            }
        } else {
            if let command = state.elsewhere {
                AskElsewhereView(command: command, state: state)
            }
            if state.givable {
                // One field per asked name, each headed by its name but for
                // the login's code; none echoes.
                ForEach(state.secretNames, id: \.self) { name in
                    secretField(state.codeAsk ? "The code the page gave you" : name, text: secretBinding(name))
                }
                if state.typeBack {
                    field("No screen lock: type \(state.ask) back to give", state.typed, mono: true) { model.typed($0) }
                }
                // Give is a tap alone: the fields' returns go to nothing.
                Button("Give") {
                    Task { await model.give(values: secretValues) }
                }
                .buttonStyle(FootplateButtonStyle(primary: true))
                .disabled(!secretsReady(state) || state.sending || state.unlocking != nil)
            }
            if picking {
                let wordsOnly = state.options.isEmpty
                field(wordsOnly ? "Your answer" : wordsLabel(state), state.words) { model.words($0) }
                if state.typeBack {
                    field("No screen lock: type \(state.ask) back to pick", state.typed, mono: true) { model.typed($0) }
                }
                let ready = wordsOnly ? hasWords(state) : pickReady(state)
                Button(askPickTitle(state, wordsOnly: wordsOnly)) {
                    Task { await model.pick() }
                }
                .buttonStyle(FootplateButtonStyle(primary: true))
                .disabled(!ready || state.sending || state.unlocking != nil)
            }
            if approving {
                if state.typeBack {
                    field("No screen lock: type \(state.ask) back to approve", state.typed, mono: true) { model.typed($0) }
                }
                // Approve is a tap alone: no field's return goes to it.
                Button("Approve") {
                    Task { await model.approve() }
                }
                .buttonStyle(FootplateButtonStyle(primary: true))
                .disabled(state.sending || state.unlocking != nil)
            }
            if state.declining {
                field("Why not decide it", state.declineWords) { model.declineWords($0) }
            }
            HStack(spacing: 12) {
                Button("Later") {
                    Task { await model.later() }
                }
                .buttonStyle(FootplateButtonStyle(primary: false))
                .disabled(state.sending || state.unlocking != nil)
                Button("Decline") {
                    Task { await model.decline() }
                }
                .buttonStyle(FootplateButtonStyle(primary: false))
                .disabled(state.sending || state.unlocking != nil)
            }
            askButton(state)
        }
    }

    /// A card the yard took by default: its line in place of the answer, and
    /// Change, which opens the options with the standing pick chosen, the
    /// words and Pick; or, where the bead is closed and the default stands,
    /// the sentence that says so. It has no Later, Decline or Ask about this:
    /// the yard refuses them on an answered ask.
    @ViewBuilder
    private func takenBlock(_ state: DecisionState, taken: TakenDefault, canChoose: Bool) -> some View {
        AskTakenView(
            state: state,
            yard: yard,
            taken: taken,
            canChoose: canChoose,
            saving: isSaving(state),
            toggleChange: { model.toggleChange() },
            choose: { model.choose($0) },
            openPicture: { model.openPicture($0) },
            saveFile: { save($0) }
        ) {
            field(wordsLabel(state), state.words) { model.words($0) }
            if state.typeBack {
                field("No screen lock: type \(state.ask) back to pick", state.typed, mono: true) { model.typed($0) }
            }
            Button(askPickTitle(state)) {
                Task { await model.pick() }
            }
            .buttonStyle(FootplateButtonStyle(primary: true))
            .disabled(!pickReady(state) || state.sending || state.unlocking != nil)
        }
    }

    /// The words field's label, which says where the pick waits for words.
    private func wordsLabel(_ state: DecisionState) -> String {
        state.needsWords ? "Words needed with this pick" : "Words to go with it"
    }

    /// The words field holds more than white space.
    private func hasWords(_ state: DecisionState) -> Bool {
        !state.words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Whether Pick can go on a card with options: something is picked, and
    /// the words are there where the pick needs them.
    private func pickReady(_ state: DecisionState) -> Bool {
        state.several ? !state.ticked.isEmpty : state.chosen != 0 && (!state.needsWords || hasWords(state))
    }

    /// Ask about this, secondary like Later: the coordinator's
    /// conversation, its draft started with the bead's id. On a row of
    /// its own, as a third button in the row above leaves its label
    /// about 80 points at 402 and it wraps.
    private func askButton(_ state: DecisionState) -> some View {
        let coordinator = model.coordinatorName(for: yard)
        return Button("Ask about this") {
            model.askCoordinator()
        }
        .buttonStyle(FootplateButtonStyle(primary: false))
        .disabled(state.sending || state.unlocking != nil)
        .accessibilityHint("Writes to \(coordinator) about this bead")
        .accessibilityIdentifier("decision-ask")
    }

    /// The ask's context: its lines in place, always, each drawn as a
    /// letter's words are, and selectable.
    private func contextLines(_ state: DecisionState) -> some View {
        AskContextView(lines: state.context, beads: state.knownBeads)
            .environment(\.openURL, detailLinks)
    }

    /// The ask's own `files`, of those over the question or under the context.
    private func contextFiles(_ state: DecisionState, _ files: [AskFile]) -> some View {
        AskContextFilesView(
            files: files,
            yard: yard,
            saving: isSaving(state),
            openPicture: { model.openPicture($0, fromContext: true) },
            saveFile: { save($0) }
        )
    }

    /// Links in the question and the context: a chip opens About at its bead,
    /// a kept page's address opens the page, and any other web address opens
    /// as before.
    private var detailLinks: OpenURLAction {
        proseLinks(openBead: openAbout, pages: pageLinks)
    }

    /// A chip tapped: the About sheet opens at its bead, where the card names
    /// it (`DecisionModel.show`).
    private func openAbout(_ id: String) {
        model.show(.about(id))
    }

    /// About and Activity, secondary like Later and Decline and in one row,
    /// after the context, where the bead's rows folded open: each opens the
    /// card's own bead in a sheet, and is left out where its sheet would be
    /// empty.
    @ViewBuilder
    private func sheetButtons(_ state: DecisionState) -> some View {
        let notes = state.activity.count
        if state.hasAbout || notes > 0 {
            HStack(spacing: 12) {
                if state.hasAbout {
                    Button("About") {
                        model.show(.about(bead))
                    }
                    .buttonStyle(FootplateButtonStyle(primary: false))
                    .accessibilityHint("Opens the bead's description and the beads it is about")
                    .accessibilityIdentifier("decision-about")
                }
                if notes > 0 {
                    Button("Activity · \(notes)") {
                        model.show(.activity)
                    }
                    .buttonStyle(FootplateButtonStyle(primary: false))
                    .accessibilityHint("Opens the bead's notes, the newest first")
                    .accessibilityIdentifier("decision-activity")
                }
            }
            .padding(.top, 4)
        }
    }

    private func isSaving(_ state: DecisionState) -> Bool {
        saveTask != nil || askIsSaving(state)
    }

    private func save(_ hash: String) {
        guard saveTask == nil else { return }
        saveTask = Task {
            defer { saveTask = nil }
            guard let url = await model.saveAskFile(hash) else { return }
            guard !Task.isCancelled else {
                model.discardSavedAskFile(hash: hash)
                return
            }
            saved = SavedAskFile(url: url, hash: hash)
            moving = true
        }
    }

    /// A field drawn from what the card holds, so a card opened again shows
    /// what it will send. The same text written back is not passed on:
    /// `typed(_:)` would clear an error not yet read.
    private func field(_ label: String, _ value: String, mono: Bool = false, set: @escaping (String) -> Void) -> some View {
        AskField(label: label, text: Binding(get: { value }, set: { if $0 != value { set($0) } }), mono: mono)
    }

    /// A field that does not echo: what is typed in it is a secret, and
    /// goes to the model only as the call's argument.
    private func secretField(_ label: String, text: Binding<String>) -> some View {
        SecureField(label, text: text)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .themeType(.body)
            .fieldBox()
    }

    /// The binding of one secret field, by its name.
    private func secretBinding(_ name: String) -> Binding<String> {
        Binding(get: { secretValues[name] ?? "" }, set: { secretValues[name] = $0 })
    }

    /// Every offered name has something typed.
    private func secretsReady(_ state: DecisionState) -> Bool {
        !state.secretNames.isEmpty
            && state.secretNames.allSatisfy { !(secretValues[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

/// The ask file `saveAskFile` wrote, which the Files dialog is offered, and
/// the hash that names its staging directory.
private struct SavedAskFile {
    var url: URL
    var hash: String
}

/// A file a run card carries, read whole over the card: its name, then
/// its text. Both are the yard's bytes, so each shows its invisible
/// characters as `U+XXXX` marks in the accent. The lines are drawn lazily,
/// since a file can run to thousands.
struct PackTextScreen: View {
    var text: PackText
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        self.row(row)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .foregroundStyle(ThemeColor.textPrimary.color)
            .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    markedText(markedSpans(of: String(text.name.split(separator: "/").last ?? "")), base: .textPrimary)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("text-done")
                }
            }
        }
        .presentationDetents([.large])
    }

    private var header: some View {
        markedText(markedSpans(of: text.name), base: .textPrimary)
            .themeType(.title)
            .textSelection(.enabled)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 16)
    }

    private func hash(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
            Text(value)
                .themeType(.code)
                .foregroundStyle(ThemeColor.textPrimary.color)
                .textSelection(.enabled)
        }
        .padding(.top, 12)
    }

    /// What the parts of the text are drawn as, one row to a line under one
    /// ForEach: a ForEach of ForEachs, in a LazyVStack in a sheet, left the
    /// lines of a short second part unbuilt (a part of three drew its title
    /// and nothing under it).
    private enum Row {
        case title(String)
        case hash(String)
        case line(PackLine)
        case empty
    }

    private var rows: [Row] {
        text.parts.flatMap { part -> [Row] in
            var rows: [Row] = part.title.isEmpty ? [] : [.title(part.title)]
            if !part.sha256.isEmpty { rows.append(.hash(part.sha256)) }
            return rows + (part.body.isEmpty ? [.empty] : part.lines.map(Row.line))
        }
    }

    @ViewBuilder
    private func row(_ row: Row) -> some View {
        switch row {
        case .title(let title):
            markedText(markedSpans(of: title), base: .textPrimary)
                .themeType(.section)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 24)
                .padding(.bottom, 4)
        case .hash(let sha256):
            hash("SHA-256", sha256)
                .padding(.bottom, 8)
        case .line(let line):
            // An empty line has no height: a space keeps the gap.
            lineText(line)
                .themeType(.code)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        case .empty:
            Text("Empty")
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
        }
    }

    /// One marked line drawn: plain spans in the line's own colour, each
    /// `U+XXXX` mark in the accent. The string is the marked reading, so a
    /// copy carries the marks.
    private func lineText(_ line: PackLine) -> Text {
        if line.text.isEmpty {
            return Text(" ").foregroundStyle((line.quiet ? ThemeColor.textSecondary : ThemeColor.textPrimary).color)
        }
        return markedText(line.spans, base: line.quiet ? .textSecondary : .textPrimary)
    }
}

/// Marked spans drawn: plain spans in `base`, each `U+XXXX` mark in the
/// accent.
func markedText(_ spans: [MarkedSpan], base: ThemeColor) -> Text {
    spans.reduce(Text("")) { acc, span in
        acc + Text(span.text).foregroundStyle((span.mark ? ThemeColor.textAccent : base).color)
    }
}
