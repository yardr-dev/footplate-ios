import SwiftUI

// A crew member's answer at the foot of their conversation as they write it
// (footplate-ios-fqqy, after Android's ui/GrowingLetter.kt), with the question
// of the card they wait for and the Stop of their turn (footplate-ios-81sz).

/// The live `letter`, drawn as the letter it becomes: its words stand where that
/// one's do, and what its member is doing stands in the room that one's
/// `LetterFoot` takes, so that nothing moves as the one takes the other's place.
/// It has no Copy, no thumbs and no time. VoiceOver passes over the words, which
/// it reads once they are a letter. The question of a card that two buttons
/// answer stands under the words, and the Stop at the end of the foot's line.
struct LiveLetterView: View {
    var letter: LiveLetter
    var route: ConversationRoute
    /// Whom the buttons answer and Stop stops, said to VoiceOver.
    var member: String
    /// The bead ids that chip, as in a letter.
    var beads: Set<String>
    /// The letter to come has thumbs.
    var reactable: Bool
    var links: OpenURLAction
    var answer: (DecisionRoute, Int64) -> Void
    var openCard: (DecisionRoute) -> Void
    var stop: (ConversationRoute, Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !letter.text.isEmpty {
                MessageText(text: letter.text, beads: beads)
                    .equatable()
                    .environment(\.openURL, links)
                    .accessibilityHidden(true)
            }
            if let question = letter.question {
                LiveQuestionView(
                    question: question, member: member, beads: beads,
                    answer: { answer(question.card, $0) }, open: { openCard(question.card) }
                )
                .environment(\.openURL, links)
                .padding(.top, 8)
            }
            // The foot to come, for its room alone: at a large text size it is
            // two lines high. The state's words and Stop are drawn over that
            // room and no taller than it, the words smaller where they must
            // be, so that nothing moves as the letter takes its place.
            LetterFoot(row: LetterRow(copy: "-", thumbs: reactable, after: "00:00"), mine: false) { _ in }
                .hidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    HStack(spacing: 8) {
                        if let doing = letter.doing {
                            DoingLine(doing: doing)
                                .minimumScaleFactor(0.5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if let state = letter.stop {
                            StopButton(off: state.off, member: member) { stop(route, letter.spell) }
                        }
                    }
                }
            if let refusal = letter.stop?.refusal {
                Refused(words: refusal)
                    .accessibilityIdentifier("live-stop-refusal")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The question of the card a member waits for, under the words they write:
/// what they ask, the card's lines, and its two options as buttons with the
/// card's own labels, in the box of a decision. A tap beside the buttons opens
/// the card in Decide. Nothing here is weighed first: a card that needs that
/// stands as its row (`quickQuestion`).
private struct LiveQuestionView: View {
    var question: LiveQuestion
    var member: String
    var beads: Set<String>
    var answer: (Int64) -> Void
    var open: () -> Void
    @State private var still = StillGate()
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let box = RoundedRectangle(cornerRadius: 8)
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(question.question)
                    .themeType(.label)
                    .foregroundStyle(ThemeColor.textPrimary.color)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(Array(question.context.enumerated()), id: \.offset) { _, line in
                    MessageText(text: line, beads: beads, prose: .meta)
                        .equatable()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Open card", open)
            .accessibilityIdentifier("live-question")
            buttons
            if let refusal = question.refusal {
                Refused(words: refusal)
                    .accessibilityIdentifier("live-question-refusal")
            }
        }
        .padding(12)
        .background(ThemeColor.surfaceRaised.color, in: box)
        .overlay { box.strokeBorder(ThemeColor.borderSubtle.color, lineWidth: 1) }
        .contentShape(box)
        .onTapGesture(perform: open)
        .onDisappear { still.reset() }
    }

    /// The two options side by side, one under the other where the text is too
    /// large for that.
    private var buttons: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach(Array(question.options.enumerated()), id: \.offset) { at, label in
                Button(label) { still.tap { answer(Int64(at + 1)) } }
                    .buttonStyle(FootplateButtonStyle(primary: false, slim: true))
                    .disabled(question.sending)
                    // Else a tap on a button that is off opens the card.
                    .onTapGesture {}
                    .accessibilityLabel("Answer \(member): \(label)")
                    .accessibilityIdentifier("live-answer-\(at + 1)")
            }
        }
        .onGeometryChange(for: StillPosition.self) {
            StillPosition(card: question.card, frame: $0.frame(in: .global))
        } action: { still.stands(for: $0.card, at: $0.frame) }
    }
}

/// The Stop at the end of the state's words: a quiet word in the accent, off
/// until the state changes once it is tapped. Its target reaches past the word
/// to 48 points high and more wide, and adds no height to the foot.
private struct StopButton: View {
    var off: Bool
    var member: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Stop")
                .themeType(.label)
                .foregroundStyle((off ? ThemeColor.textDisabled : ThemeColor.textAccent).color)
                .frame(minWidth: 48, alignment: .trailing)
                .contentShape(Rectangle().inset(by: -14))
        }
        .buttonStyle(.plain)
        .disabled(off)
        .accessibilityLabel("Stop \(member)")
        .accessibilityIdentifier("live-stop")
    }
}

/// Why the yard did not take what was tapped, in its words.
private struct Refused: View {
    var words: String

    var body: some View {
        Text(words)
            .themeType(.meta)
            .foregroundStyle(ThemeColor.textError.color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// What the member is doing, in the look of the thread's own line of them at
/// work: dots that move while they go on by themselves, a still one where they
/// wait for somebody, in the accent but where that is another person.
private struct DoingLine: View {
    var doing: Doing

    var body: some View {
        HStack(spacing: 8) {
            if doing.moves {
                WorkingDots()
            } else {
                Circle()
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
            }
            Text(doing.rawValue)
        }
        .themeType(.meta)
        .foregroundStyle((doing.moves || doing == .waitsForOperator ? ThemeColor.textSecondary : ThemeColor.textAccent).color)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("live-state")
    }
}
