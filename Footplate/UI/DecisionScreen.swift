import SwiftUI
import UIKit

// The decide place and one decision (design 3.5): the open asks newest
// first (the beads by their newest ask, each bead's asks in the order they
// were asked), each a card — the only cards in the app — the weighty lines
// first; then Decided, one line each. One decision is pushed onto the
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
            list(model.state)
                .yardPlace(inbox: inbox, nav: nav, title: "Decide")
                .navigationDestination(for: DecisionRoute.self) { route in
                    DecisionScreen(model: decision, yard: route.yard, bead: route.bead, ask: route.ask)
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

    @ViewBuilder
    private func list(_ state: DecisionsState) -> some View {
        if state.open.isEmpty, state.defaulting.isEmpty, state.defaulted.isEmpty, state.decided.isEmpty {
            nothingWaits
                .padding(.horizontal, 20)
                .padding(.vertical, 20)
            Spacer()
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // The asks the yard will take the default of are no wait,
                    // so with only those the list says so first.
                    if state.open.isEmpty, !state.defaulting.isEmpty || !state.defaulted.isEmpty {
                        nothingWaits
                            .padding(.horizontal, 4)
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
                        Text("Decided")
                            .themeType(.section)
                            .foregroundStyle(ThemeColor.textPrimary.color)
                            .padding(.top, 12)
                            .padding(.leading, 4)
                        ForEach(Array(state.decided.enumerated()), id: \.offset) { _, line in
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
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
        }
    }

    private var nothingWaits: some View {
        Text("Nothing waits on you.")
            .themeType(.body)
            .foregroundStyle(ThemeColor.textSecondary.color)
            .frame(maxWidth: .infinity, alignment: .leading)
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
    @State private var wordsField: String = ""
    @State private var typedField: String = ""
    @State private var declineField: String = ""
    /// What is typed for the card's secrets, by name: the model's call
    /// takes them as its argument, and they are kept nowhere else.
    @State private var secretValues: [String: String] = [:]
    @State private var saveTask: Task<Void, Never>? = nil
    @State private var saved: SavedAskFile? = nil
    @State private var moving: Bool = false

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
        // The bead's About and Activity, one at a time over the card, shut by
        // Done or a swipe down. On the scroll view and not beside the file's
        // sheet below, which stands on the card's outer chain: two sheets on
        // one view fight for the presentation.
        .sheet(item: Binding(get: { model.state.sheet }, set: { if $0 == nil { model.closeSheet() } })) { sheet in
            switch sheet {
            case .about(let id):
                AboutSheet(model: model, start: id)
            case .activity:
                ActivitySheet(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(ThemeColor.textPrimary.color)
        .background(ThemeColor.surfaceApp.color.ignoresSafeArea())
        .navigationTitle("Decision")
        .toolbar(.hidden, for: .tabBar)
        .onAppear { model.open(yard: yard, bead: bead, ask: ask) }
        .onDisappear {
            saveTask?.cancel()
            model.leave()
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
            FullPicture(image: image) { model.closePicture() }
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
        // Which ask this is, to select and copy whole: the words to answer it by.
        if !state.askLine.isEmpty {
            Text(state.askLine)
                .themeType(.meta)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .textSelection(.enabled)
                .accessibilityIdentifier("decision-ask-line")
        }
        linkedText(state.question)
            .themeType(.title)
            .foregroundStyle(ThemeColor.textPrimary.color)
        if !state.context.isEmpty {
            contextLines(state)
        }
        if !state.contextFiles.isEmpty {
            contextFiles(state)
        }
        sheetButtons(state)
        let taken = state.taken
        let picking = state.elsewhere == nil && !state.approvable && !state.givable && state.done == nil && taken == nil
        let approving = state.approvable && state.done == nil
        let canChoose = state.unlocking == nil && !state.sending
        // The person approves these lines whole, so an invisible character in
        // one (an override, an isolate, a zero-width space) shows as its mark.
        ForEach(Array(state.proposes.enumerated()), id: \.offset) { _, line in
            markedText(markedSpans(of: line), base: .textPrimary)
                .themeType(.code)
        }
        ForEach(Array(state.files.enumerated()), id: \.offset) { index, name in
            textRow(index) {
                markedText(markedSpans(of: name), base: .textPrimary)
                    .themeType(.code)
            }
        }
        // What runs after the command once it is approved, each whole: the
        // person approves them with it, and the yard holds the approval to
        // how many were drawn here.
        let below = state.followsBelowCommand
        if !below.isEmpty {
            Text("then, on approval:")
                .themeType(.label)
                .foregroundStyle(ThemeColor.textSecondary.color)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            followRows(below)
                .padding(.bottom, 8)
        }
        // A card the yard took by default shows its options only once Change
        // opens them, under its line.
        if !state.approvable, taken == nil {
            options(state, enabled: picking && canChoose)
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
        } else {
            if let command = state.elsewhere {
                elsewhere(command, state: state)
            }
            if state.givable {
                // One field per asked name, each headed by its name but for
                // the login's code; none echoes.
                ForEach(state.secretNames, id: \.self) { name in
                    secretField(state.codeAsk ? "The code the page gave you" : name, text: secretBinding(name))
                }
                if state.typeBack {
                    field("No screen lock: type \(state.ask) back to give", text: $typedField, mono: true) { model.typed($0) }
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
                field(wordsOnly ? "Your answer" : "Words to go with it", text: $wordsField) { model.words($0) }
                if state.typeBack {
                    field("No screen lock: type \(state.ask) back to pick", text: $typedField, mono: true) { model.typed($0) }
                }
                let ready = wordsOnly
                    ? !wordsField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    : (state.several ? !state.ticked.isEmpty : state.chosen != 0)
                Button(pickTitle(state, wordsOnly: wordsOnly)) {
                    Task { await model.pick() }
                }
                .buttonStyle(FootplateButtonStyle(primary: true))
                .disabled(!ready || state.sending || state.unlocking != nil)
            }
            if approving {
                if state.typeBack {
                    field("No screen lock: type \(state.ask) back to approve", text: $typedField, mono: true) { model.typed($0) }
                }
                // Approve is a tap alone: no field's return goes to it.
                Button("Approve") {
                    Task { await model.approve() }
                }
                .buttonStyle(FootplateButtonStyle(primary: true))
                .disabled(state.sending || state.unlocking != nil)
            }
            if state.declining {
                field("Why not decide it", text: $declineField) { model.declineWords($0) }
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
        Text(taken.line)
            .themeType(.label)
            .foregroundStyle(ThemeColor.textPrimary.color)
            .padding(.top, 8)
        if taken.changeable {
            Button {
                model.toggleChange()
            } label: {
                HStack(spacing: 8) {
                    Text("Change")
                    Image(systemName: taken.changing ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                }
            }
            .buttonStyle(FootplateButtonStyle(primary: false))
            .disabled(state.sending || state.unlocking != nil)
            .accessibilityValue(taken.changing ? "Open" : "Shut")
            .accessibilityIdentifier("decision-change")
            if taken.changing {
                options(state, enabled: canChoose)
                field("Words to go with it", text: $wordsField) { model.words($0) }
                if state.typeBack {
                    field("No screen lock: type \(state.ask) back to pick", text: $typedField, mono: true) { model.typed($0) }
                }
                let ready = state.several ? !state.ticked.isEmpty : state.chosen != 0
                Button(pickTitle(state)) {
                    Task { await model.pick() }
                }
                .buttonStyle(FootplateButtonStyle(primary: true))
                .disabled(!ready || state.sending || state.unlocking != nil)
            }
        } else {
            Text(defaultStands)
                .themeType(.body)
                .foregroundStyle(ThemeColor.textSecondary.color)
        }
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
    /// letter's words are, selectable with a copy of it as written.
    private func contextLines(_ state: DecisionState) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(state.context.enumerated()), id: \.offset) { _, line in
                MessageText(text: line, beads: state.knownBeads)
                    .environment(\.openURL, detailLinks)
                    .textSelection(.enabled)
                    .contextMenu {
                        if let copy = copyableProse(line) {
                            Button("Copy line") {
                                UIPasteboard.general.string = copy
                            }
                        }
                    }
            }
        }
    }

    /// Links in the context: a chip opens About at its bead, and a web
    /// address opens as before.
    private var detailLinks: OpenURLAction {
        proseLinks(openBead: openAbout)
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

    /// A row of a run card that opens a file, by its place among the
    /// ask's: its name, and the chevron every row that opens something has.
    private func textRow<Label: View>(_ index: Int, @ViewBuilder label: () -> Label) -> some View {
        Button {
            model.openText(index)
        } label: {
            HStack(spacing: 8) {
                label()
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ThemeColor.textSecondary.color)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the whole text")
        .accessibilityIdentifier("text/\(index)")
    }

    private func elsewhere(_ command: String, state: DecisionState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if state.secretElsewhere {
                Text("This is answered on the yard's machine: a secret never crosses the edge")
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .padding(.top, 8)
            } else if let refusal = state.refusal {
                Text("\(state.secret ? "Not given" : "Not approved"): \(refusal)")
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textError.color)
                    .padding(.top, 8)
            }
            HStack(alignment: .center, spacing: 12) {
                Text(command)
                    .themeType(.code)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Copy") {
                    UIPasteboard.general.string = command
                }
                .buttonStyle(FootplateButtonStyle(primary: false))
                .frame(width: 96)
            }
        }
    }

    /// The Pick button's label: `Answer` on a words-only ask, `Pick 1, 3` on an
    /// ask that takes several with boxes ticked, and `Pick` otherwise.
    private func pickTitle(_ state: DecisionState, wordsOnly: Bool = false) -> String {
        if wordsOnly { return "Answer" }
        if state.several, !state.ticked.isEmpty {
            return "Pick \(state.ticked.sorted().map(String.init).joined(separator: ", "))"
        }
        return "Pick"
    }

    private func options(_ state: DecisionState, enabled: Bool) -> some View {
        let saving = isSaving(state)
        return VStack(alignment: .leading, spacing: 0) {
            if !state.options.isEmpty {
                Spacer().frame(height: 4)
            }
            if state.several, !state.options.isEmpty, state.done == nil {
                Text("Pick one or more")
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier("decision-several-hint")
            }
            if state.optionsLayout == .tiles {
                let hasYouDecide = state.options.last?.label == youDecide
                let tileOptions = hasYouDecide ? Array(state.options.dropLast()) : state.options
                let trailingYouDecide = hasYouDecide ? state.options.last : nil
                let columns = [
                    GridItem(.flexible(), spacing: 8, alignment: .top),
                    GridItem(.flexible(), spacing: 8, alignment: .top),
                ]
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(tileOptions, id: \.number) { option in
                        optionTile(option, state: state, enabled: enabled, saving: saving)
                    }
                }
                .padding(.vertical, 4)
                ForEach(tileOptions, id: \.number) { option in
                    let under = state.follows(under: option.number)
                    if !under.isEmpty {
                        followRows(under)
                            .padding(.top, 4)
                            .padding(.bottom, 8)
                    }
                }
                if let trailingYouDecide {
                    optionRow(trailingYouDecide, state: state, enabled: enabled, saving: saving)
                }
            } else {
                ForEach(Array(state.options.enumerated()), id: \.offset) { _, option in
                    optionRow(option, state: state, enabled: enabled, saving: saving)
                }
            }
            // A recommendation none of the options holds stands past them, as
            // nothing else names it.
            if let line = state.recommendedLine {
                Text(line)
                    .themeType(.meta)
                    .foregroundStyle(ThemeColor.textSecondary.color)
                    .padding(.leading, enabled ? 60 : 0)
                    .padding(.top, 4)
                    .accessibilityIdentifier("decision-recommended")
            }
        }
    }

    /// Context files above the options: pictures drawn, texts shown as plain
    /// letters, anything else a file row that opens/saves it.
    private func contextFiles(_ state: DecisionState) -> some View {
        let saving = isSaving(state)
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(state.contextFiles.enumerated()), id: \.offset) { _, file in
                askFileView(file, saving: saving)
            }
        }
        .padding(.top, 4)
    }

    /// One option row: radio/checkbox, label, consequence, why, recommended and
    /// default marks, with the option's file under its label where it carries
    /// one and its follow-ons below.
    @ViewBuilder
    private func optionRow(_ option: Choice, state: DecisionState, enabled: Bool, saving: Bool) -> some View {
        let selected = state.several ? state.ticked.contains(option.number) : state.chosen == option.number
        let icon = state.several
            ? (selected ? "checkmark.square.fill" : "square")
            : (selected ? "largecircle.fill.circle" : "circle")
        let header = Button {
            model.choose(option.number)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                if enabled {
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundStyle(ThemeColor.textAccent.color)
                        .frame(width: 48, height: 48)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label)
                        .themeType(.label)
                        .foregroundStyle(ThemeColor.textPrimary.color)
                    if !option.consequence.isEmpty {
                        Text(option.consequence)
                            .themeType(.body)
                            .foregroundStyle(ThemeColor.textSecondary.color)
                    }
                    // The recommended option's reason, inside its own row.
                    if !option.why.isEmpty {
                        whyLine(option.why)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // `recommended` calls in the accent; `default`, which
                // calls no one, is quiet beside it.
                if option.recommended || option.defaulted {
                    VStack(alignment: .trailing, spacing: 2) {
                        if option.recommended {
                            Text("recommended")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textAccent.color)
                        }
                        if option.defaulted {
                            Text("default")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                    }
                    .padding(.leading, 12)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)

        if let file = option.file {
            VStack(alignment: .leading, spacing: 6) {
                header
                askFileView(file, saving: saving)
                    .padding(.leading, enabled ? 60 : 0)
                    .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background {
                selectionBackground(for: option, enabled: enabled)
            }
        } else {
            header
        }
        // What this option's pick runs after it stands under it, as a
        // run card's follow-ons are drawn, in line with its words.
        let under = state.follows(under: option.number)
        if !under.isEmpty {
            followRows(under)
                .padding(.leading, enabled ? 60 : 0)
                .padding(.top, 4)
                .padding(.bottom, 8)
        }
    }

    /// One option tile in the 2-column picture-tile grid: radio/checkbox and
    /// label at the top, its picture beneath. Tapping the picture opens it
    /// full screen without changing the choice; tapping elsewhere on the tile
    /// chooses or ticks it.
    private func optionTile(_ option: Choice, state: DecisionState, enabled: Bool, saving: Bool) -> some View {
        let selected = state.several ? state.ticked.contains(option.number) : state.chosen == option.number
        let icon = state.several
            ? (selected ? "checkmark.square.fill" : "square")
            : (selected ? "largecircle.fill.circle" : "circle")
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                model.choose(option.number)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    if enabled {
                        Image(systemName: icon)
                            .font(.system(size: 20))
                            .foregroundStyle(ThemeColor.textAccent.color)
                            .frame(width: 24, height: 24)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(option.label)
                            .themeType(.label)
                            .foregroundStyle(ThemeColor.textPrimary.color)
                        if !option.consequence.isEmpty {
                            Text(option.consequence)
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        if option.recommended {
                            Text("recommended")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textAccent.color)
                        }
                        if option.defaulted {
                            Text("default")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        if !option.why.isEmpty {
                            whyLine(option.why)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 48, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            Spacer(minLength: 0)
            if let file = option.file {
                askFileView(file, saving: saving, inTile: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            selectionBackground(for: option, enabled: enabled)
        }
        .background(ThemeColor.surfaceRaised.color, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder((selected && enabled ? ThemeColor.accent : ThemeColor.borderSubtle).color, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }

    /// A selection target behind an option's content. The labels and empty
    /// space choose the option, while the picture and Save buttons above it
    /// keep their own actions without also choosing or toggling the option.
    private func selectionBackground(for option: Choice, enabled: Bool) -> some View {
        Button {
            model.choose(option.number)
        } label: {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityHidden(true)
    }

    /// One file attached to an ask's context or to an option: a picture
    /// thumbnail (tapping opens it full screen), plain UTF-8 text (with "open
    /// the whole" where cut at 64 KiB), or a file row with Save (and no action
    /// for a bad hash).
    @ViewBuilder
    private func askFileView(_ file: AskFile, saving: Bool, inTile: Bool = false) -> some View {
        switch file.kind {
        case .picture:
            let image = file.picture ?? ShownImage(hash: file.ref.hash, name: file.ref.name)
            let name = image.name.isEmpty ? "Picture" : image.name
            if let decoded = image.bytes.flatMap({ UIImage(data: $0) }) {
                Button {
                    model.openPicture(image.hash)
                } label: {
                    let radius: CGFloat = inTile ? 6 : 8
                    Image(uiImage: decoded)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: radius))
                        .overlay {
                            RoundedRectangle(cornerRadius: radius)
                                .strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1)
                        }
                        .frame(maxWidth: .infinity, maxHeight: inTile ? 180 : 240, alignment: inTile ? .bottom : .leading)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityHint("Opens the picture full size")
                .accessibilityIdentifier("ask-picture-\(image.hash)")
            } else {
                RoundedRectangle(cornerRadius: inTile ? 6 : 8)
                    .fill(ThemeColor.surfaceSunken.color)
                    .frame(maxWidth: .infinity)
                    .frame(height: inTile ? 120 : 160)
                    .overlay {
                        if image.missed || image.bytes != nil {
                            Text(name)
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                                .padding(.horizontal, 12)
                        }
                    }
            }
        case .text:
            VStack(alignment: .leading, spacing: 6) {
                if !file.ref.name.isEmpty {
                    markedText(markedSpans(of: file.ref.name), base: .textSecondary)
                        .themeType(.meta)
                }
                Text(file.text)
                    .themeType(.body)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                if file.cut {
                    if file.shown?.state == .fetching {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Fetching…")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        .frame(minHeight: 48)
                    } else if file.openable {
                        Button("open the whole") {
                            save(file.ref.hash)
                        }
                        .buttonStyle(.plain)
                        .themeType(.meta)
                        .foregroundStyle(ThemeColor.textAccent.color)
                        .frame(minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                        .disabled(saving)
                        .accessibilityIdentifier("ask-open-whole-\(file.ref.hash)")
                    }
                    if case .failed(let why) = file.shown?.state {
                        Text(why)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textError.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ThemeColor.surfaceRaised.color, in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1)
            }
        case .link:
            if let shown = file.shown {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        markedText(markedSpans(of: shown.words), base: .textPrimary)
                            .themeType(.meta)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("ask-file-\(shown.hash)")
                        if shown.state == .fetching {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Fetching…")
                                    .themeType(.meta)
                                    .foregroundStyle(ThemeColor.textSecondary.color)
                            }
                            .frame(minHeight: 48)
                        } else if file.openable {
                            Button("Save") { save(file.ref.hash) }
                                .buttonStyle(SaveButtonStyle())
                                .disabled(saving)
                                .accessibilityLabel("Save \(shown.name.isEmpty ? "file" : shown.name)")
                                .accessibilityIdentifier("ask-file-save-\(shown.hash)")
                        }
                    }
                    if case .failed(let why) = shown.state {
                        Text(why)
                            .themeType(.meta)
                            .foregroundStyle(ThemeColor.textError.color)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("ask-file-error-\(shown.hash)")
                    }
                }
            }
        }
    }

    private func isSaving(_ state: DecisionState) -> Bool {
        saveTask != nil
            || state.contextFiles.contains { $0.shown?.state == .fetching }
            || state.options.contains { $0.file?.shown?.state == .fetching }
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

    /// `why` in the accent, two spaces, then the reason: the desktop's
    /// `why_text`, at the meta size.
    private func whyLine(_ why: String) -> some View {
        (Text("why").foregroundStyle(ThemeColor.textAccent.color)
            + Text("  \(why)").foregroundStyle(ThemeColor.textPrimary.color))
            .themeType(.meta)
            // Apart from the option under it: the row has no gap of its own.
            .padding(.top, 2)
            .padding(.bottom, 6)
            .accessibilityIdentifier("decision-why")
    }

    /// Follow-on commands, each numbered, with "When option N is picked:"
    /// where it names an option, the command whole in code type, what it does
    /// and what it weighs. The yard's bytes: an invisible character in any
    /// line shows as its mark, as in the command of the run card above them.
    private func followRows(_ rows: [FollowRow]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows, id: \.number) { row in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(row.number).")
                        .themeType(.code)
                        .foregroundStyle(ThemeColor.textSecondary.color)
                    VStack(alignment: .leading, spacing: 4) {
                        if row.option > 0 {
                            Text("When option \(row.option) is picked:")
                                .themeType(.meta)
                                .foregroundStyle(ThemeColor.textSecondary.color)
                        }
                        markedText(markedSpans(of: row.command), base: .textPrimary)
                            .themeType(.code)
                        ForEach(Array(row.does.enumerated()), id: \.offset) { _, line in
                            markedText(markedSpans(of: line), base: .textSecondary)
                                .themeType(.body)
                        }
                        ForEach(Array(row.weighty.enumerated()), id: \.offset) { _, line in
                            markedText(markedSpans(of: line), base: .textPrimary)
                                .themeType(.label)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // One command, read as one: its number, the command, what it
                // does and what it weighs.
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("follow/\(row.number)")
            }
        }
    }

    private func field(_ label: String, text: Binding<String>, mono: Bool = false, onChange: @escaping (String) -> Void) -> some View {
        TextField(label, text: text, axis: .vertical)
            .lineLimit(1...5)
            .themeType(mono ? .code : .body)
            .fieldBox()
            .onChange(of: text.wrappedValue) { _, value in onChange(value) }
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
