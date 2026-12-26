import SwiftUI
import BinisoftKit
import NinaCore

/// Settings → AI (iPhone and iPad: a row in Settings; the Mac: the AI tab): "Use AI in Nina", the
/// kit's key, model, depth, consent and usage, and Nina's own switches – "Share Apple Health
/// values" (this device, off), "Evening summary with AI" (all devices, off), "Let Nina add foods
/// it can't find" (Log Food's quick log, all devices, on), "Review before adding" (round 10: Nina's
/// suggestions wait for Add, all devices, on) – and Delete Chat History. The API key
/// never shows in full: the kit shows "sk-ant-…xyz4".
struct AISettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var confirmDelete = false
    /// This device only, off until turned on (never synced: Health values stay on the device).
    @AppStorage(AskNina.shareHealthKey) private var shareHealth = false
    /// A switch just flipped: shown at once, until the settings read after the save catch up.
    @State private var flippedOn: Bool?
    @State private var flippedEvening: Bool?
    @State private var flippedQuickLog: Bool?
    @State private var flippedReview: Bool?
    /// Screenshot demo `ai-memory`: What Nina Remembers is open over these settings.
    @MainActor static var demoOpensMemory = false
    @State private var showsMemory = AISettingsView.demoOpensMemory

    var body: some View {
        // The real settings, also from the tour's practice page; only the screenshot demo shows
        // its own (no key there, and nothing it does reaches the owner's choices).
        let ask = app.launch.isDemo ? AskNina.demo : AskNina.live
        let notes = app.launch.isDemo ? AIDayNotes.demo : AIDayNotes.live
        let isOn = flippedOn ?? AskNina.isOn(app)
        Form {
            Section {
                Toggle("Use AI in Nina", isOn: Binding(get: { isOn }, set: { on in
                    flippedOn = on
                    app.store.updateSyncedSettings { $0.aiEnabled = on }
                    if !on { ask.stop() }
                }))
            } footer: {
                Text(isOn ? Self.onFooter : Self.offFooter)
            }
            .ninaRowSurface()
            if isOn {
                AISettingsSection(service: ask.service, appName: AIAssistant.appName, sent: AIAssistant.sent, notSent: AIAssistant.notSent) {
                    Toggle("Share Apple Health values", isOn: $shareHealth)
                        .disabled(ask.isDemo)
                    Toggle("Evening summary with AI", isOn: Binding(get: { flippedEvening ?? app.settings.synced.aiEveningSummary }, set: { on in
                        flippedEvening = on
                        app.store.updateSyncedSettings { $0.aiEveningSummary = on }
                    }))
                }
                .ninaRowSurface()
                Section {
                    Toggle("Let Nina add foods it can't find", isOn: Binding(get: { flippedQuickLog ?? app.settings.synced.aiQuickLog }, set: { on in
                        flippedQuickLog = on
                        app.store.updateSyncedSettings { $0.aiQuickLog = on }
                    }))
                    Toggle("Review before adding", isOn: Binding(get: { reviewsFirst }, set: { on in
                        flippedReview = on
                        app.store.updateSyncedSettings { $0.aiReview = on }
                    }))
                } header: {
                    Text("Log Food")
                } footer: {
                    Text(reviewsFirst ? Self.quickLogFooter : Self.quickLogAtOnceFooter)
                }
                .ninaRowSurface()
                Section {
                    // Build 85: the notes Ask Nina keeps between chats (their own list, kept when the
                    // chats are deleted).
                    NavigationLink {
                        AIMemoryList(ask: ask)
                    } label: {
                        LabeledContent {
                            Text(ask.memory.isEmpty ? "None" : "\(ask.memory.notes.count)")
                        } label: {
                            Label("What Nina Remembers", systemImage: "brain")
                        }
                    }
                    let canDelete = !(ask.chats.isEmpty && ask.chat.isEmpty && notes.notes.isEmpty)
                    Button("Delete Chat History", role: .destructive) { confirmDelete = true }
                        .disabled(!canDelete)
                        #if os(macOS)
                        // The Mac's bordered button ignores a destructive role and a foreground
                        // style: its label takes the tint (the window's green made it look like
                        // the main action). Red there too, like the iPhone's row; grey while disabled.
                        .tint(canDelete ? NinaColor.alertInk : Color.secondary)
                        .foregroundStyle(canDelete ? NinaColor.alertInk : Color.secondary)
                        #endif
                } header: {
                    Text("Chats")
                } footer: {
                    Text(Self.chatsFooter)
                }
                .ninaRowSurface()
                // Explains the two switches, which the kit shows only once there is a key.
                if ask.service.hasKey {
                    Section {
                        Text(Self.healthNote)
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                    }
                    .ninaRowSurface()
                }
            }
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle("AI")
        .navigationDestination(isPresented: $showsMemory) { AIMemoryList(ask: ask) }
        .confirmationDialog("Delete all chats?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Chat History", role: .destructive) {
                ask.deleteAll()
                notes.deleteAll()
                app.toasts.show("Chat history deleted", symbol: "trash")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every Ask Nina chat and evening summary on this \(AIPackageText.device) goes for good. What you confirmed in a chat stays in your diary, and so do the notes in What Nina Remembers.")
        }
        .onAppear {
            ask.service.reload()
            ask.loadIfNeeded(today: app.today)
        }
        .onChange(of: app.settings.synced.aiEnabled) { _, _ in flippedOn = nil }
        .onChange(of: app.settings.synced.aiEveningSummary) { _, _ in flippedEvening = nil }
        .onChange(of: app.settings.synced.aiQuickLog) { _, _ in flippedQuickLog = nil }
        .onChange(of: app.settings.synced.aiReview) { _, _ in flippedReview = nil }
    }

    /// "Review before adding" (round 10): Nina's suggestions wait for Add.
    private var reviewsFirst: Bool { flippedReview ?? app.settings.synced.aiReview }

    static let onFooter = "Ask Nina answers questions about your diary, your plan and your progress, and plans meals – with your own Anthropic API key. In the chat, nothing changes in Nina until you confirm it."
    static let offFooter = "Ask Nina is hidden on all your devices and nothing is sent to Anthropic. Your chats stay on this device until you delete them."
    /// Not only Log Food: Today's field and meal photos use the same review. No meal names (they
    /// can be renamed and added); "click" on the Mac, "tap" on iPhone and iPad.
    static var quickLogFooter: String {
        "When something you type isn't in your foods or the built-in foods, Nina estimates its values and shows you her suggestion first: change amounts, values or the meal, then Add – or add it all to another meal with one \(TodayInfo.tap). One Undo takes it all back."
    }
    static let quickLogAtOnceFooter = "When something you type isn't in your foods or the built-in foods, Nina estimates its values, logs it at once and tells you what was added. One Undo takes it all back."
    static let chatsFooter = "Chats, evening summaries and what Nina remembers are kept on this device only – not in iCloud and not in device backups. A long chat sends Nina a short record of its start instead of every message, so later questions stay quick."
    static let healthNote = "“Share Apple Health values” adds weigh-ins and active energy read from Apple Health to what Ask Nina sees. Off, Ask Nina only sees what you typed or said into Nina. Progress photos are never sent; a meal photo only when you send one, without its location or other photo data. “Evening summary with AI” has Ask Nina write the “Your day” card once each evening after 7 pm – one short request with that day's numbers, your markers and your plan. When you log more, tap Update for a new one."
}
