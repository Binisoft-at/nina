#if os(iOS)
import SwiftUI
import NinaCore

// Round 10, "Nina calls you": the check-in screen's parts – the Start panel of a link, the
// captions, the microphone's level, Nina's suggestion as a short review (Add keeps each food's meal;
// Change opens the full review) and what went wrong with what helps.

/// A link's Start screen: nothing listens before Start.
struct CallStartPanel: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: NinaSpace.l) {
            NinaBuddyAvatar(size: typeSize.isAccessibilitySize ? 96 : 140, state: .idle, shape: .circle)
                .accessibilityHidden(true)
            Text("Tell Nina about your day")
                .font(NinaFont.cardTitle)
                .multilineTextAlignment(.center)
            Text("Say what you ate, like you'd tell a friend. Nina reads it back, and nothing is added until you say yes or tap Add.")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // One text with the lock inline, so every line of it is centred like the text above.
            Text("\(Image(systemName: "lock.fill")) Your voice becomes text on this device. Only the text goes to the AI.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Your voice becomes text on this device. Only the text goes to the AI.")
        }
        .frame(maxWidth: .infinity)
    }
}

/// Nina's line and the person's words.
struct CallCaptions: View {
    let model: CallModel

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            if let line = model.ninaLine {
                let caption = shownCaption(line)
                Text(caption)
                    .font(NinaFont.row)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .ninaCard()
                    .accessibilityLabel("Nina: \(caption)")
            }
            let live = model.flow.transcript
            let words = live.isEmpty ? model.lastSaid : live
            if !words.isEmpty {
                HStack {
                    Spacer(minLength: NinaSpace.xxl)
                    Text(words)
                        .font(NinaFont.row)
                        .foregroundStyle(NinaColor.accentInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(NinaSpace.m)
                        .background(NinaColor.accent.opacity(0.12), in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
                        .accessibilityLabel("You: \(words)")
                }
            }
        }
    }

    /// The review card right below lists the foods with their exact total: the readback's caption
    /// is then only the question (Nina still says it all, with the sums rounded).
    private func shownCaption(_ line: CallLine) -> String {
        guard model.flow.hasReview, model.review != nil, let short = line.shortCaption else { return line.caption }
        return short
    }
}

/// The microphone's level: five bars.
struct CallLevel: View {
    let level: Double
    let reduceMotion: Bool

    var body: some View {
        HStack(spacing: NinaSpace.xs) {
            ForEach(0..<5, id: \.self) { index in
                Capsule()
                    .fill(NinaColor.accent)
                    .frame(width: 6, height: height(index))
            }
        }
        .frame(height: 32)
        .animation(reduceMotion ? nil : NinaMotion.snappy, value: level)
        .accessibilityLabel("Listening")
    }

    private func height(_ index: Int) -> CGFloat {
        let shape: [Double] = [0.5, 0.8, 1, 0.8, 0.5]
        return CGFloat(6 + 26 * level * shape[index])
    }
}

/// Nina's suggestion in the check-in: the meals with their foods and kcal, the total, what is left
/// after it; Add (each food stays in its meal), Change (the full review) and Cancel.
struct CallReviewCard: View {
    let model: CallModel
    let review: LogReview

    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            ForEach(LogReviewGroup.groups(review, meals: app.settings.meals)) { group in
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    Text(title(group))
                        .font(NinaFont.label)
                        .foregroundStyle(.secondary)
                    ForEach(group.items) { item in
                        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                            let name = CallReview.spokenName(item)
                            nameText(name, estimate: item.showsEstimate)
                                .font(NinaFont.row)
                                .accessibilityLabel(item.showsEstimate ? "\(name), estimate" : name)
                            Spacer(minLength: NinaSpace.s)
                            Text(Fmt.energy(item.nutrients.energy))
                                .font(NinaFont.rowDetail)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Divider()
            HStack(alignment: .firstTextBaseline) {
                Text("Total")
                    .font(NinaFont.label)
                Spacer()
                Text(Fmt.energy(review.totals.energy))
                    .font(NinaFont.metricS)
            }
            if let left = review.left(on: app.today) {
                Text(LogReview.leftText(left, energy: { Fmt.energy($0) }, number: { Fmt.number($0) }))
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(left.energy < 0 ? NinaColor.outsideInk : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            buttons
        }
        .ninaCard()
    }

    /// The food's name, with ✦ after its last word for an estimate: one text, so a wrapped name
    /// keeps the mark at its end (a no-break space: never alone on a line).
    private func nameText(_ name: String, estimate: Bool) -> Text {
        guard estimate else { return Text(name) }
        let mark = Text(Image(systemName: "sparkles")).font(NinaFont.micro).foregroundStyle(NinaColor.accentInk)
        return Text("\(name)\u{00A0}\(mark)")
    }

    /// "🍳 Breakfast", "🍝 Dinner · Yesterday".
    private func title(_ group: LogReviewGroup) -> String {
        let slot = app.settings.meal(group.meal)
        let name = "\(slot.emoji) \(slot.name)"
        guard group.day != app.today else { return name }
        return name + " \u{00B7} " + Fmt.dayTitle(group.day, today: app.today, calendar: app.store.calendar)
    }

    private var buttons: some View {
        let flow = model.flow
        let busy = flow.phase == .adding
        return VStack(spacing: NinaSpace.s) {
            Button {
                model.send(.addTapped)
            } label: {
                NinaButtonLabel("Add \u{00B7} \(Fmt.energy(review.totals.energy))", symbol: "plus", isWorking: busy)
                    .frame(maxWidth: .infinity)
            }
            .ninaPrimaryAction()
            .disabled(busy)
            HStack(spacing: NinaSpace.s) {
                Button {
                    model.send(.editTapped)
                } label: {
                    Text("Change")
                        .frame(maxWidth: .infinity)
                }
                .ninaSecondaryAction()
                Button(role: .cancel) {
                    model.send(.cancelTapped)
                } label: {
                    Text("Cancel")
                        .frame(maxWidth: .infinity)
                }
                .ninaSecondaryAction()
            }
            .disabled(busy)
        }
        .padding(.top, NinaSpace.xs)
    }
}

/// What went wrong, and what helps: Try Again, Settings, the keyboard.
struct CallProblemCard: View {
    let model: CallModel
    let problem: CallFlow.Problem

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            Label(problem.title, systemImage: "exclamationmark.bubble")
                .font(NinaFont.cardTitle)
            Text(CallScreenText.help(problem))
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: NinaSpace.s) {
                if problem.canTryAgain {
                    Button {
                        model.send(.retryTapped)
                    } label: {
                        NinaButtonLabel("Try Again", symbol: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .ninaPrimaryAction()
                }
                if problem.offersKeyboard {
                    Button {
                        model.chooseKeyboard()
                    } label: {
                        NinaButtonLabel("Type Instead", symbol: "keyboard")
                            .frame(maxWidth: .infinity)
                    }
                    .ninaSecondaryAction()
                }
                if problem.opensSettings {
                    Button {
                        model.openSettings(for: problem)
                    } label: {
                        NinaButtonLabel(CallScreenText.settingsTitle(problem), symbol: "gear")
                            .frame(maxWidth: .infinity)
                    }
                    .ninaSecondaryAction()
                }
            }
        }
        .ninaCard()
    }
}

extension CallScreenText {
    /// What helps, in plain words.
    static func help(_ problem: CallFlow.Problem) -> String {
        switch problem {
        case .noMicrophone:
            "Allow the microphone for Nina in the Settings app → Nina. Or type what you ate – Nina works it out the same way."
        case .noSpeechRecognition:
            "Allow Speech Recognition for Nina in the Settings app → Nina, and turn on Dictation for your language in Settings → General → Keyboard. Or type instead."
        case .aiNotReady:
            "Logging by voice uses the AI you set up in Nina: add your key and choose a model in Settings → AI. "
                + "You can still ask what's left today – tap Talk or type a question."
        case .keyRejected:
            "Check your key and its credit in Settings → AI. You can still ask what's left today – tap Talk or type a question."
        case .offline:
            "Nina needs a connection to work out your meals. Nothing was added."
        case .timedOut:
            "Nothing was added. Try again, or say less at once."
        case .nothingHeard:
            "Tap Talk and tell Nina what you ate – or type it."
        case .couldntWorkOut:
            "Nothing was added. Try again, or say it a little differently."
        case .busy:
            "The AI is busy right now. Nothing was added – try again in a moment."
        case .saveFailed:
            "Nothing was added. Try again."
        }
    }

    static func settingsTitle(_ problem: CallFlow.Problem) -> String {
        switch problem {
        case .noMicrophone, .noSpeechRecognition: "Open Settings"
        default: "Open Settings → AI"
        }
    }
}
#endif
