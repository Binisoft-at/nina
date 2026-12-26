import SwiftUI
import BinisoftKit
import NinaCore

/// Ask Nina, the chat: iPhone and iPad as a sheet (`AppSheet.aiChat`: Today's ✦ or Nina,
/// `nina://ask`), the Mac as the sidebar's "Ask Nina" page (⌘J). New chat: Nina's hello (buddy
/// presence compact or full; quiet: what it can do) and four questions to start with. Then the
/// questions, the answers as they stream in (Markdown), a calm "Thinking…" row (with Nina thinking
/// while a request runs), chips for what it looked at, and preview cards to confirm – Nina nods
/// once beside a preview right after its Confirm saved it. Stop while it answers; Try Again or
/// Continue when a turn didn't finish. Chats are listed under the clock button (this device only).
///
/// Until the key, the consent and a model are there, the kit's setup card asks for the next step
/// right here. With "Use AI in Nina" off, the page says so and nothing is sent.
///
/// Build 85: one screen to type or talk – on iPhone and iPad the 🎙 next to the field turns voice
/// mode on (`AskNinaVoice`), and Talk to Nina opens this screen in voice mode; a check-in's opening
/// line is Nina's first message here. The Mac has no voice mode.
struct AIChatView: View {
    /// In a sheet: a Close button (the Mac's page has none).
    var inSheet = true

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @FocusState private var fieldFocused: Bool
    @State private var showsHistory = false

    private var ask: AskNina { AskNina.current(app) }

    var body: some View {
        let ask = self.ask
        Group {
            if AskNina.isOn(app) {
                chat(ask)
            } else {
                offPage
            }
        }
        .background(NinaColor.screen)
        .navigationTitle("Ask Nina")
        .inlineNavigationTitle()
        .toolbar { toolbar(ask) }
        .sheet(isPresented: $showsHistory) {
            AIChatHistory(ask: ask)
        }
        .sensoryFeedback(NinaHaptic.success, trigger: ask.confirmations)
        .onAppear {
            ask.service.reload()
            ask.loadIfNeeded(today: app.today)
            if !ask.draft.isEmpty, !AIChatVoiceHooks.isTalking(app) { fieldFocused = true }
        }
        .onChange(of: ask.focusRequest) { _, _ in fieldFocused = true }
        .onChange(of: scenePhase) { _, phase in
            // Another Binisoft app may have added or removed the key meanwhile.
            if phase == .active { ask.service.reload() }
        }
        .modifier(AIChatVoiceHooks(ask: ask, fieldFocused: fieldFocused))
    }

    // MARK: The chat

    private func chat(_ ask: AskNina) -> some View {
        let lines = ask.lines(today: app.today)
        let needsSetup = !ask.isDemo && ask.service.readiness != .ready
        let presence = BuddyPresence.current(app)
        return ScrollViewReader { proxy in
            ScrollView {
                // A plain stack: chats are short, and a lazy one at the bottom anchor showed an empty
                // page at the large text sizes (and opened the Mac's page mid-conversation).
                VStack(alignment: .leading, spacing: NinaSpace.l) {
                    let lead = AIChatVoiceHooks.lead(app, chat: ask.chat)
                    if lines.isEmpty, !ask.isRunning, !needsSetup, lead == nil {
                        // Nina greets a new chat (compact or full; quiet: the plain heading).
                        // Round 10: the coach card's question first (`AskNinaLead`).
                        AIChatWelcome(presence: presence, isListening: fieldFocused,
                                      lead: AskNinaLead.shared.suggestion(today: app.today)) { text in
                            AskNinaLead.shared.clear()
                            ask.send(text, app: app)
                        }
                    }
                    if let lead {
                        // Build 85: the check-in's opening, said aloud – Nina's first message.
                        AIAnswerText(text: lead.caption)
                    }
                    ForEach(lines) { line in
                        AIChatRow(line: line, ask: ask)
                    }
                    if ask.isRunning {
                        // While a request runs, Nina thinks in the "Thinking…" row.
                        AIChatLiveRows(live: ask.live, showsBuddy: presence.showsFigure)
                    }
                    if let ending = ask.ending, !ask.isRunning {
                        AIChatEnding(ending: ending, ask: ask, openSettings: openAISettings)
                    }
                    if needsSetup {
                        AISetupView(service: ask.service, appName: AIAssistant.appName, sent: AIAssistant.sent, notSent: AIAssistant.notSent)
                    }
                    Color.clear
                        .frame(height: 1)
                        .id(Self.endID)
                }
                .padding(.horizontal, NinaSpace.l)
                .padding(.vertical, NinaSpace.l)
                .readableWidth(NinaSpace.diaryWidth)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                proxy.scrollTo(Self.endID, anchor: .bottom)
            }
            .onChange(of: ask.revision) { _, _ in
                proxy.scrollTo(Self.endID, anchor: .bottom)
            }
            .modifier(AIChatInputPlacement(bar: AIChatInputBar(ask: ask, isDisabled: needsSetup, focus: $fieldFocused)))
        }
    }

    private static let endID = "ask-nina-end"

    private var offPage: some View {
        ContentUnavailableView {
            Label("Ask Nina Is Off", systemImage: "sparkles")
        } description: {
            Text("Turn on “Use AI in Nina” in Settings → AI to ask about your diary and plan meals.")
        } actions: {
            Button("Open Settings → AI", action: openAISettings)
                .ninaCardAction()
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private func toolbar(_ ask: AskNina) -> some ToolbarContent {
        if inSheet {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                if ask.chats.isEmpty {
                    Text("No chats yet")
                } else {
                    ForEach(ask.chats.prefix(8), id: \.id) { summary in
                        Button(summary.title.isEmpty ? "Chat" : summary.title) { ask.open(summary.id) }
                    }
                    Divider()
                    Button("All Chats…", systemImage: "list.bullet") { showsHistory = true }
                }
            } label: {
                Label("Chats", systemImage: "clock")
            }
            .help("Your chats on this device")
            .disabled(!AskNina.isOn(app))
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                newChat(ask)
            } label: {
                Label("New Chat", systemImage: "square.and.pencil")
            }
            .help("New chat")
            .disabled(!AskNina.isOn(app) || (ask.chat.isEmpty && !ask.isRunning))
        }
    }

    private func newChat(_ ask: AskNina) {
        ask.newChat()
        fieldFocused = true
    }

    /// Settings → AI: the iPhone and iPad open it in place of the chat, the Mac in its Settings
    /// window on the AI tab.
    private func openAISettings() {
        #if os(macOS)
        MacSettingsTab.select(.ai)
        openSettings()
        #else
        if inSheet {
            app.present(.aiSettings)
        } else {
            app.sheet = .aiSettings
        }
        #endif
    }
}

/// The question field and the send / stop button, floating at the bottom of the chat.
struct AIChatInputBar: View {
    let ask: AskNina
    let isDisabled: Bool
    var focus: FocusState<Bool>.Binding

    @Environment(AppModel.self) private var app

    var body: some View {
        let draft = ask.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(spacing: NinaSpace.s) {
            #if os(iOS)
            AIVoiceStrip()
            #endif
            row(draft)
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.vertical, NinaSpace.s)
        .readableWidth(NinaSpace.diaryWidth)
    }

    private func row(_ draft: String) -> some View {
        HStack(alignment: .bottom, spacing: NinaSpace.s) {
            TextField("Ask Nina…", text: Binding(get: { ask.draft }, set: { typed($0) }), axis: .vertical)
                .lineLimit(1...6)
                .textFieldStyle(.plain)
                .font(NinaFont.row)
                .focused(focus)
                .submitLabel(.send)
                .onSubmit(send)
                .disabled(isDisabled)
                .padding(.horizontal, NinaSpace.l)
                // One line is the send button's height (44 pt), as in the log composer.
                .padding(.vertical, NinaSpace.s + 3)
                .frame(minHeight: NinaSpace.hitTarget)
                .ninaGlass(in: .rect(cornerRadius: NinaRadius.card, style: .continuous), interactive: true)
                .accessibilityLabel("Question for Nina")
            if ask.isRunning {
                Button { ask.stop() } label: {
                    roundLabel("stop.fill", isOff: false)
                }
                .ninaPressable()
                .accessibilityLabel("Stop")
                .keyboardShortcut(".", modifiers: .command)
            } else if showsMic(draft) {
                #if os(iOS)
                micButton
                #endif
            } else {
                let isOff = draft.isEmpty || isDisabled
                Button(action: send) {
                    roundLabel("arrow.up", isOff: isOff)
                }
                .ninaPressable()
                .disabled(isOff)
                .accessibilityLabel("Send")
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
    }

    /// The person's own edits (never the words voice mode puts in): voice mode makes way.
    private func typed(_ text: String) {
        guard text != ask.draft else { return }
        #if os(iOS)
        AskNinaVoice.current(app).typing()
        #endif
        ask.draft = text
    }

    /// The 🎙 instead of Send while the field is empty (iPhone, iPad), and while voice mode runs.
    private func showsMic(_ draft: String) -> Bool {
        #if os(iOS)
        guard !isDisabled, ask.isDemo || ask.canSend else { return false }
        let flow = AskNinaVoice.current(app).flow
        return draft.isEmpty || flow.isOn || flow.phase == .ready
        #else
        return false
        #endif
    }

    #if os(iOS)
    /// Talk: starts voice mode; while Nina speaks it stops her and listens; while she listens it
    /// sends what was said (nothing said: voice mode ends).
    private var micButton: some View {
        let voice = AskNinaVoice.current(app)
        let label: String
        if voice.flow.isListening {
            label = voice.flow.transcript.isEmpty ? "Stop listening" : "Send what you said"
        } else if voice.flow.speaking != nil {
            label = "Talk now"
        } else {
            label = "Talk to Nina"
        }
        return Button {
            focus.wrappedValue = false
            voice.micTapped(ask: ask, app: app)
        } label: {
            roundLabel(voice.flow.isListening ? "waveform" : "mic.fill", isOff: false)
        }
        .ninaPressable()
        .accessibilityLabel(label)
        .sensoryFeedback(NinaHaptic.selection, trigger: voice.flow.isListening)
    }
    #endif

    /// Send and Stop: white on a plain `actionFill` circle the field's height, as the log composer's
    /// send button (the glass button's own padding made it 12 pt taller than the field); faded
    /// while there is nothing to send.
    private func roundLabel(_ symbol: String, isOff: Bool) -> some View {
        ZStack {
            Circle()
                .fill(NinaColor.actionFill)
            Image(systemName: symbol)
                .font(NinaFont.row.weight(.semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
        .opacity(isOff ? 0.4 : 1)
        .contentShape(.circle)
    }

    private func send() {
        guard !ask.isRunning, !isDisabled else { return }
        ask.send(app: app)
    }
}

/// iOS: the input floats over the chat (`safeAreaBar`, the soft scroll edge); the Mac: a footer
/// with its own full-width background, so the chat doesn't show around the field.
private struct AIChatInputPlacement: ViewModifier {
    let bar: AIChatInputBar

    func body(content: Content) -> some View {
        #if os(macOS)
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            // A hairline on top, as Today's footer (`TodayLogBarHost`).
            VStack(spacing: 0) {
                Divider()
                bar
            }
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
        #else
        content.safeAreaBar(edge: .bottom) { bar }
        #endif
    }
}

/// `AppSheet.aiChat`: the chat in its own navigation stack.
struct AIChatSheet: View {
    var body: some View {
        NavigationStack {
            AIChatView(inSheet: true)
        }
        .sheetFrame(minWidth: 620, minHeight: 640)
    }
}

/// `AppSheet.aiSettings`: Settings → AI on its own (from the chat's "Open Settings → AI").
struct AISettingsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AISettingsView()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            .ninaConfirmTint()
                    }
                }
        }
        .sheetFrame(minWidth: 560, minHeight: 600)
    }
}
