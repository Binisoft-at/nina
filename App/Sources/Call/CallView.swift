#if os(iOS)
import SwiftUI
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): the check-in screen on iPhone and iPad. Nina in the
// middle, her words as captions under her and the person's live words below, the microphone's
// level while she listens; her suggestion as a short review card with Add, Change and Cancel;
// End, the keyboard and Talk / Done at the bottom. Nothing is added before a spoken yes or a tap
// on Add. The screen stays awake while the check-in runs.

struct CallView: View {
    let reason: String?

    @Environment(AppModel.self) private var app
    @State private var model: CallModel?

    var body: some View {
        NavigationStack {
            ZStack {
                NinaColor.screen.ignoresSafeArea()
                if let model {
                    CallScreen(model: model)
                }
            }
            .navigationTitle("Check-in with Nina")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            if model == nil {
                let launch = CallLaunch.take()
                model = CallModel(app: app, reason: reason, origin: launch.origin, demo: launch.demo)
            }
            model?.appear()
        }
        .onDisappear { model?.close() }
    }
}

/// The check-in itself.
private struct CallScreen: View {
    @Bindable var model: CallModel

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var fieldFocused: Bool

    private var flow: CallFlow { model.flow }

    /// The review card, for scrolling its Add into view.
    private static let reviewCardID = "call-review-card"

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: NinaSpace.l) {
                        if flow.waitsForStart {
                            CallStartPanel()
                        } else {
                            header
                            CallCaptions(model: model)
                            if let review = model.review, flow.hasReview {
                                CallReviewCard(model: model, review: review)
                                    .id(Self.reviewCardID)
                            }
                            if case .problem(let problem) = flow.phase {
                                CallProblemCard(model: model, problem: problem)
                            }
                        }
                    }
                    .padding(.horizontal, NinaSpace.l)
                    .padding(.vertical, NinaSpace.xl)
                    .frame(maxWidth: NinaSpace.formWidth)
                    .frame(maxWidth: .infinity)
                }
                // The Start screen sits in the middle; the check-in itself starts at the top.
                .defaultScrollAnchor(flow.waitsForStart ? UnitPoint.center : UnitPoint.top, for: .alignment)
                .scrollDismissesKeyboard(.interactively)
                .contentShape(.rect)
                // A tap while Nina speaks: she stops, and it's the person's turn.
                .onTapGesture { if flow.speaking != nil { model.send(.tapped) } }
                // Nina's suggestion arrives: its end – Add, Change, Cancel – comes into view, at
                // every text size (the card is taller than the screen at the large ones).
                .task(id: model.reviewID) {
                    guard model.reviewID != nil else { return }
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : NinaMotion.snappy) {
                        proxy.scrollTo(Self.reviewCardID, anchor: .bottom)
                    }
                }
            }
            controls
        }
        .sheet(isPresented: $model.isEditing, onDismiss: { model.editClosed() }) {
            if let id = model.reviewID {
                LogReviewSheet(jobID: id)
                    .environment(app)
            }
        }
        .onChange(of: model.isClosed) { _, closed in
            if closed { dismiss() }
        }
        .onChange(of: model.keyboardShown) { _, shown in
            if shown { fieldFocused = true }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.leftApp() }
        }
        .sensoryFeedback(NinaHaptic.success, trigger: flow.phase == .done) { _, done in done }
    }

    /// End and Not Now: the flow ends the check-in, and its end closes the screen (once).
    private func end() {
        model.send(.endTapped)
        if !model.isClosed { dismiss() }
    }

    // MARK: Nina and the state

    private var header: some View {
        VStack(spacing: NinaSpace.m) {
            NinaBuddyAvatar(size: avatarSize, state: buddyState, shape: .circle)
                .animation(reduceMotion ? nil : NinaMotion.snappy, value: flow.hasReview)
                .accessibilityHidden(true)
            HStack(spacing: NinaSpace.s) {
                if case .working = flow.phase {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(CallScreenText.status(flow))
                    .font(NinaFont.label)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            if flow.isListening {
                CallLevel(level: model.level, reduceMotion: reduceMotion)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Nina makes room while her suggestion is on screen, so the review card and its Add fit.
    private var avatarSize: CGFloat {
        if flow.hasReview { return typeSize.isAccessibilitySize ? 56 : 72 }
        return typeSize.isAccessibilitySize ? 88 : 120
    }

    private var buddyState: NinaBuddyState {
        if flow.speaking != nil, flow.phase != .done { return .explaining }
        switch flow.phase {
        case .ready: return .idle
        case .greeting: return .explaining
        case .listening, .typing: return .listening
        case .working, .adding: return .thinking
        case .review, .editing: return .supportive
        case .done: return .celebrating
        case .problem: return .uncertain
        case .ended: return .resting
        }
    }

    // MARK: The bottom

    @ViewBuilder
    private var controls: some View {
        VStack(spacing: NinaSpace.m) {
            if flow.waitsForStart {
                Button {
                    model.send(.startTapped)
                } label: {
                    NinaButtonLabel("Start", symbol: "mic.fill")
                        .frame(maxWidth: .infinity)
                }
                .ninaPrimaryAction()
                Button("Not Now") { end() }
                    .ninaLink()
            } else {
                if showsField {
                    field
                }
                HStack(spacing: NinaSpace.l) {
                    NinaIconButton("Type instead", symbol: "keyboard") { model.chooseKeyboard() }
                        .disabled(!flow.canType)
                    talkButton
                    NinaIconButton("End check-in", symbol: "phone.down.fill", tint: NinaColor.alertInk) { end() }
                }
            }
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.vertical, NinaSpace.m)
        .frame(maxWidth: NinaSpace.formWidth)
        .frame(maxWidth: .infinity)
        .background(NinaColor.screen)
    }

    /// Done while Nina listens for meals ("that's all"); otherwise Talk – greyed out while it
    /// can't listen (no microphone, the readback's yes already listening, Nina working). Only one
    /// prominent button at a time: while the readback waits, that is the review's Add.
    @ViewBuilder
    private var talkButton: some View {
        if flow.canFinishTurn {
            Button {
                model.send(.doneTapped)
            } label: {
                NinaButtonLabel("Done", symbol: "checkmark")
                    .frame(minWidth: 120)
            }
            .ninaPrimaryAction()
            .accessibilityHint("Nina works out what you said")
        } else {
            Button {
                model.send(.talkTapped)
            } label: {
                NinaButtonLabel("Talk", symbol: "mic.fill")
                    .frame(minWidth: 120)
            }
            .ninaSecondaryAction()
            .disabled(!flow.canTalk)
        }
    }

    private var showsField: Bool {
        model.keyboardShown || flow.phase == .typing
    }

    /// Build 85: without Ask Nina the check-in answers questions only ("How many calories do I
    /// have left?"); food needs the AI.
    private static func placeholder(_ flow: CallFlow) -> String {
        if flow.answersQuestionsOnly { return "Ask what's left today" }
        return flow.hasReview ? "What should change?" : "What did you eat?"
    }

    private var field: some View {
        HStack(alignment: .bottom, spacing: NinaSpace.s) {
            TextField(Self.placeholder(flow), text: $model.typed, axis: .vertical)
                .lineLimit(1...4)
                .focused($fieldFocused)
                .submitLabel(.send)
                .onSubmit { model.submitTyped() }
                .padding(.horizontal, NinaSpace.m)
                .padding(.vertical, NinaSpace.s)
                .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
            NinaIconButton("Send", symbol: "arrow.up.circle.fill") { model.submitTyped() }
                .disabled(model.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

/// What a check-in says on screen about where it is.
enum CallScreenText {
    static func status(_ flow: CallFlow) -> String {
        if flow.speaking != nil, flow.phase != .done, !isWorking(flow) {
            // A tap only stops her: it's an answer only where she listens next (not after a
            // problem, never without the microphone).
            return answersOnTap(flow) ? "Nina is speaking – tap to answer" : "Nina is speaking"
        }
        switch flow.phase {
        case .ready: return "Ready when you are"
        case .greeting: return "Nina is speaking"
        case .listening(.correction): return "Listening – what should change?"
        case .listening: return "Listening…"
        case .typing: return flow.answersQuestionsOnly ? "Type a question" : "Type what you ate"
        case .working(slow: let slow): return slow ? "Still working it out…" : "Nina is working it out…"
        case .review(confirming: true): return "Say yes to add it – or tap Add"
        case .review: return "Tap Add – or tell Nina what to change"
        case .editing: return "Changing Nina's suggestion"
        case .adding: return "Adding…"
        case .done: return "Added to your diary"
        case .problem(let problem): return problem.title
        case .ended: return "Check-in ended"
        }
    }

    private static func isWorking(_ flow: CallFlow) -> Bool {
        if case .working = flow.phase { return true }
        return false
    }

    private static func answersOnTap(_ flow: CallFlow) -> Bool {
        if case .problem = flow.phase { return false }
        return flow.canTalk && flow.listensAfterSpeaking
    }
}
#endif
