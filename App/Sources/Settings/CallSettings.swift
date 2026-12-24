#if os(iOS)
import SwiftUI
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): Settings → Check-ins with Nina, on iPhone and iPad.
// Everything here belongs to this device (UserDefaults `nina.call.*`, NinaCore `CallSettings`;
// never synced): the evening check-in (off until switched on), its time, "When little is logged",
// quiet hours, the spoken language and Nina's voice – the device's or ElevenLabs on the shared
// Binisoft key, with ElevenLabs' own consent (off; a key another app saved is no consent), the
// account's voices and speech models, and a preview. Nothing is ever added without a spoken yes or
// a tap: "Ask before adding" is shown as Always, not as a switch.

struct CallSettingsView: View {
    var showsDone = false

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var settings = CallSettings()
    @State private var consented = false
    @State private var hasKey = false
    @State private var keyText = ""
    @State private var keyProblem: String?
    @State private var speechReady = false
    @State private var settingUp = false
    @State private var confirmsRemove = false
    @State private var account = CallVoiceAccount()
    @State private var preview: CallVoice?
    @State private var loaded = false

    private var isDemo: Bool { app.launch.isDemo || app.isSandbox }

    /// The demo keeps its own values: screenshots never touch this device's settings.
    private var defaults: UserDefaults {
        isDemo ? (UserDefaults(suiteName: "at.binisoft.nina.demo.call") ?? .standard) : .standard
    }

    private var language: CallLanguage { settings.language(food: app.settings.language) }

    var body: some View {
        Form {
            checkInSection
            quietSection
            languageSection
            voiceSection
            if settings.usesElevenLabs {
                elevenLabsSection
            }
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle("Check-ins with Nina")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .ninaConfirmTint()
                }
            }
        }
        .confirmationDialog("Remove the ElevenLabs key?", isPresented: $confirmsRemove, titleVisibility: .visible) {
            Button("Remove Key", role: .destructive) { removeKey() }
        } message: {
            Text("Your other Binisoft apps use the same key – it goes for all of them, on all your devices.")
        }
        .onAppear(perform: load)
        .onDisappear { preview?.stop() }
    }

    // MARK: The evening check-in

    private var checkInSection: some View {
        Section {
            Toggle("Evening check-in", isOn: Binding(get: { settings.ring }, set: { on in
                change { $0.ring = on }
                if on { setUp() }
            }))
            if settings.ring {
                DatePicker("Time", selection: minutes(\.minutes), displayedComponents: .hourAndMinute)
                Toggle("When little is logged", isOn: Binding(get: { settings.ringsWhenLittleLogged }, set: { on in
                    change { $0.ringsWhenLittleLogged = on }
                }))
                LabeledContent("Listening") {
                    if settingUp {
                        ProgressView()
                    } else {
                        // A status, not a control: secondary like the other values (green means tappable).
                        Text(speechReady ? "Ready on this device" : "Not set up yet")
                            .foregroundStyle(.secondary)
                    }
                }
                if !speechReady, !settingUp {
                    Button("Set Up Listening") { setUp() }
                        .ninaLink()
                }
            }
            // Every check-in reads back first and adds only after a yes or Add – not a choice
            // (yet): the row says so where the other check-in settings are.
            LabeledContent("Ask before adding", value: "Always")
        } footer: {
            Text(Self.checkInFooter(settings, speechReady: speechReady))
        }
        .ninaRowSurface()
    }

    static func checkInFooter(_ settings: CallSettings, speechReady: Bool) -> String {
        guard settings.ring else {
            return "Nina asks about your day once in the evening when your main meals are still open – you tell her, she reads it back, and nothing is added until you say yes. Only on this device."
        }
        var text = "Nina checks in when your main meals are still open"
        text += settings.ringsWhenLittleLogged ? ", or when less than half of today's target is logged." : "."
        text += " Never before your meals' usual times, never during quiet hours, at most once a day."
        if !speechReady {
            text += " Listening needs speech recognition on this device in your language: allow it when asked, and turn on Dictation for the language in the Settings app → General → Keyboard. You can always type instead."
        }
        return text
    }

    private var quietSection: some View {
        Section {
            DatePicker("From", selection: minutes(\.quietStart), displayedComponents: .hourAndMinute)
            DatePicker("To", selection: minutes(\.quietEnd), displayedComponents: .hourAndMinute)
        } header: {
            Text("Quiet hours")
        } footer: {
            Text(settings.timeIsQuiet
                 ? "The check-in's time falls into the quiet hours, so Nina stays quiet then – choose an earlier time."
                 : "No check-in comes during quiet hours.")
        }
        .ninaRowSurface()
    }

    private var languageSection: some View {
        Section {
            Picker("Spoken language", selection: Binding(get: { settings.spokenLanguage?.rawValue ?? "" }, set: { raw in
                change { $0.spokenLanguage = CallLanguage(rawValue: raw) }
                speechReady = settings.speechReady == language
            })) {
                // Short, so the menu stays on the row; the footer says what Automatic is now.
                Text("Automatic").tag("")
                Text("English").tag(CallLanguage.english.rawValue)
                Text("German").tag(CallLanguage.german.rawValue)
            }
        } footer: {
            Text("The language Nina speaks and listens in. Automatic follows Food names – now \(Self.name(CallLanguage(app.settings.language))). Buttons and labels stay English.")
        }
        .ninaRowSurface()
    }

    static func name(_ language: CallLanguage) -> String {
        language == .german ? "German" : "English"
    }

    // MARK: Nina's voice

    private var voiceSection: some View {
        Section {
            Picker("Voice", selection: Binding(get: { settings.usesElevenLabs }, set: { on in
                change { $0.usesElevenLabs = on }
                if on { refreshAccount() } else if !isDemo { CallVoice.clearCache() }
            })) {
                Text("This device's voice").tag(false)
                Text("ElevenLabs").tag(true)
            }
            Button {
                playPreview()
            } label: {
                Label("Hear Nina", systemImage: "play.circle")
            }
            .ninaLink()
        } header: {
            Text("Nina's voice")
        } footer: {
            let note = CallVoiceChoice.note(settings, consented: consented, hasKey: hasKey)
            Text(note.isEmpty ? (settings.usesElevenLabs
                                 ? "ElevenLabs speaks Nina's sentences. If it can't answer in time, this device's voice says the line."
                                 : "Free, and nothing leaves this device for Nina's voice.")
                              : note)
        }
        .ninaRowSurface()
    }

    @ViewBuilder
    private var elevenLabsSection: some View {
        Section {
            Toggle("Send Nina's sentences to ElevenLabs", isOn: Binding(get: { consented }, set: { on in
                consented = on
                defaults.set(on, forKey: CallVoiceChoice.consentKey)
                if on { refreshAccount() } else if !isDemo { CallVoice.clearCache() }
            }))
            if hasKey {
                LabeledContent("Key", value: "Saved")
                Button("Remove Key", role: .destructive) { confirmsRemove = true }
            } else {
                SecureField("Paste your ElevenLabs key", text: $keyText)
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("Save Key") { saveKey() }
                    .disabled(keyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let keyProblem {
                    Text(keyProblem)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(NinaColor.alertInk)
                }
            }
            if consented, hasKey {
                accountRows
            }
        } header: {
            Text("ElevenLabs")
        } footer: {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text("Sent to ElevenLabs: " + ElevenLabsVoice.sent.joined(separator: "; ") + ".")
                Text("Never sent: " + ElevenLabsVoice.notSent.joined(separator: "; ") + ".")
                Text("The key is shared with your other Binisoft apps. A key saved by another app doesn't turn this on – only this switch does.")
            }
        }
        .ninaRowSurface()
    }

    @ViewBuilder
    private var accountRows: some View {
        if account.isLoading {
            LabeledContent("Voices") { ProgressView() }
        } else if let problem = account.problem {
            Text(problem)
                .font(NinaFont.rowDetail)
                .foregroundStyle(NinaColor.alertInk)
            Button("Try Again") { refreshAccount() }
                .ninaLink()
        } else {
            Picker("Voice", selection: Binding(get: { settings.voiceID }, set: { id in change { $0.voiceID = id } })) {
                if settings.voiceID.isEmpty { Text("Choose").tag("") }
                ForEach(account.voices) { voice in
                    Text(voice.detail.isEmpty ? voice.name : "\(voice.name) · \(voice.detail)").tag(voice.id)
                }
            }
            Picker("Speech model", selection: Binding(get: { settings.modelID }, set: { id in change { $0.modelID = id } })) {
                if settings.modelID.isEmpty { Text("Choose").tag("") }
                ForEach(ElevenLabsVoice.speechModels(account.models, for: language)) { model in
                    Text(model.name).tag(model.id)
                }
            }
        }
    }

    // MARK: Doing

    private func load() {
        guard !loaded else { return }
        loaded = true
        if isDemo {
            settings = CallSettings(ring: true)
            speechReady = true
            return
        }
        settings = CallDiaryReads.settings(defaults)
        consented = defaults.bool(forKey: CallVoiceChoice.consentKey)
        hasKey = ElevenLabsKeychain.hasKey()
        speechReady = settings.speechReady == language
        if settings.usesElevenLabs, consented, hasKey { refreshAccount() }
    }

    /// Changes, stores and reschedules (the demo stores in its own place and schedules nothing).
    private func change(_ edit: (inout CallSettings) -> Void) {
        edit(&settings)
        CallDiaryReads.save(settings, defaults)
        guard !isDemo else { return }
        NotificationScheduler.shared.reschedule(context: app.container.mainContext, settings: app.settings)
    }

    private func minutes(_ path: WritableKeyPath<CallSettings, Int>) -> Binding<Date> {
        Binding(
            get: { DayKey.today().date(minutes: settings[keyPath: path]) },
            set: { date in change { $0[keyPath: path] = ClockTime.minutes(of: date) } }
        )
    }

    /// Switched on: notifications, the microphone and speech recognition are asked for, and
    /// whether this device can listen in the language on its own is checked.
    private func setUp() {
        guard !isDemo else { return }
        settingUp = true
        let language = self.language
        Task { @MainActor in
            _ = await NotificationScheduler.shared.requestAuthorization()
            let answers = await CallPermissions.ask()
            let ready = answers.microphone == .granted && answers.speech == .granted && SpeechHearing.canHear(language)
            change { $0.speechReady = ready ? language : nil }
            speechReady = ready
            settingUp = false
            AppLog.info("Check-ins: listening \(ready ? "ready" : "not ready") (\(language.rawValue))", category: "call")
        }
    }

    private func saveKey() {
        let key = keyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !isDemo else { return }
        do {
            try ElevenLabsKeychain.save(key)
            keyText = ""
            keyProblem = nil
            hasKey = true
            refreshAccount()
        } catch let error as ElevenLabsKeychain.SaveError {
            keyProblem = error.message
        } catch {
            keyProblem = "The key couldn't be saved. Try again."
        }
    }

    /// Removes the key for every Binisoft app – with Undo (it is put back).
    private func removeKey() {
        guard !isDemo else { return }
        let old = ElevenLabsKeychain.read()
        ElevenLabsKeychain.delete()
        CallVoice.clearCache()
        hasKey = false
        account = CallVoiceAccount()
        app.toasts.show("ElevenLabs key removed", symbol: "key") {
            guard let old, !old.isEmpty else { return }
            if (try? ElevenLabsKeychain.save(old)) != nil { hasKey = true }
        }
    }

    /// The account's voices and models (only with the consent and a key).
    private func refreshAccount() {
        guard !isDemo, consented, settings.usesElevenLabs, let key = ElevenLabsKeychain.read(), !key.isEmpty else { return }
        account.isLoading = true
        account.problem = nil
        let language = self.language
        Task { @MainActor in
            let result = await CallVoiceAccount.load(key: key)
            account = result
            guard result.problem == nil else { return }
            // The voice and model picked before stay while they still exist; else the first fitting ones.
            let voice = ElevenLabsVoice.voice(picked: settings.voiceID.isEmpty ? nil : settings.voiceID, from: result.voices)
            let model = ElevenLabsVoice.model(picked: settings.modelID.isEmpty ? nil : settings.modelID, from: result.models, for: language)
            if voice?.id != settings.voiceID || model?.id != settings.modelID {
                change {
                    $0.voiceID = voice?.id ?? ""
                    $0.modelID = model?.id ?? ""
                }
            }
        }
    }

    /// "Done – it's in your diary." in the voice a check-in would use now.
    private func playPreview() {
        preview?.stop()
        let voice = CallVoice()
        var choice = CallVoiceChoice.device
        var key: String?
        if !isDemo, settings.usesElevenLabs {
            key = ElevenLabsKeychain.read()
            choice = CallVoiceChoice.choice(settings, consented: consented, hasKey: !(key ?? "").isEmpty)
        }
        voice.configure(choice, key: key)
        voice.onVoiceFailed = { [weak voice] in
            voice?.useDeviceVoice()
            voice?.speak(CallScript.line(.done, language: language))
        }
        preview = voice
        voice.speak(CallScript.line(.done, language: language))
    }
}

/// Settings' row for Check-ins with Nina: On or Off as this device has it – it follows the
/// switch at once (read from UserDefaults, not once when Settings opened).
struct CallSettingsRow: View {
    @AppStorage(CallSettings.Key.ring) private var ring = false

    var body: some View {
        SettingsTileRow("Check-ins with Nina", symbol: "phone.bubble.fill", hue: .app, value: ring ? "On" : "Off")
    }
}

/// The ElevenLabs account's voices and speech models, as Settings shows them.
struct CallVoiceAccount {
    var voices: [ElevenLabsVoice.Voice] = []
    var models: [ElevenLabsVoice.Model] = []
    var isLoading = false
    var problem: String?

    static func load(key: String) async -> CallVoiceAccount {
        var account = CallVoiceAccount()
        guard let voicesRequest = ElevenLabsVoice.voicesRequest(apiKey: key),
              let modelsRequest = ElevenLabsVoice.modelsRequest(apiKey: key) else {
            account.problem = ElevenLabsVoice.Problem.noKey.text
            return account
        }
        do {
            let (voiceData, voiceStatus) = try await CallVoice.send(voicesRequest)
            if let problem = ElevenLabsVoice.Problem.from(status: voiceStatus, body: voiceData) {
                account.problem = problem.text
                return account
            }
            let (modelData, modelStatus) = try await CallVoice.send(modelsRequest)
            if let problem = ElevenLabsVoice.Problem.from(status: modelStatus, body: modelData) {
                account.problem = problem.text
                return account
            }
            account.voices = ElevenLabsVoice.voices(voiceData) ?? []
            account.models = ElevenLabsVoice.models(modelData) ?? []
            if account.voices.isEmpty { account.problem = ElevenLabsVoice.Problem.noVoice.text }
        } catch {
            account.problem = ElevenLabsVoice.Problem.offline.text
        }
        return account
    }
}
#endif
