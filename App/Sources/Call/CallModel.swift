#if os(iOS)
import SwiftUI
import UIKit
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): one check-in on iPhone or iPad. NinaCore's `CallFlow`
// decides every step; this model does what it asks – Nina speaks (`CallVoice`), the microphone
// listens (`CallListener`), the words go to Nina (`CallRequest`), her suggestion waits as a review
// (package A's `QuickLog`) and is added only on a spoken yes or a tap on Add: one batch, one Undo.
// The screen stays awake while it runs. The last check-in's words stay on this device
// (`CallTranscriptFile`); the App Log gets counts only.

@MainActor
@Observable
final class CallModel {
    private(set) var flow: CallFlow
    /// The review on screen (a `QuickLog` job waiting for Add).
    private(set) var reviewID: UUID?
    /// The microphone's level, 0…1.
    private(set) var level: Double = 0
    /// Change: the review sheet (`LogReviewSheet`) over the check-in.
    var isEditing = false
    /// The keyboard field is shown.
    private(set) var keyboardShown = false
    var typed = ""
    /// Nina's line on screen: what she says now, or said last.
    private(set) var ninaLine: CallLine?
    /// What the person said or typed in the last finished turn (the live words are `flow.transcript`).
    private(set) var lastSaid = ""
    /// The check-in is over: the screen closes.
    private(set) var isClosed = false

    @ObservationIgnored let app: AppModel
    @ObservationIgnored let isDemo: Bool
    @ObservationIgnored private let demo: CallDemo?
    @ObservationIgnored private let callSettings: CallSettings
    @ObservationIgnored private let audio = CallAudio()
    @ObservationIgnored private let hearing: CallHearing
    @ObservationIgnored private let voice = CallVoice()
    @ObservationIgnored private let ai = CallRequest()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var transcript: CallTranscript
    @ObservationIgnored private var hints: [String] = []
    @ObservationIgnored private var appeared = false
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var queue: [CallFlow.Event] = []
    @ObservationIgnored private var handling = false
    /// Build 85: a question only Ask Nina can answer – it opens there once this screen has closed.
    @ObservationIgnored private var handOver: (words: String, talking: Bool)?

    init(app: AppModel, reason: String?, origin: CallFlow.Origin, demo: CallDemo?) {
        self.app = app
        self.demo = demo
        isDemo = app.launch.isDemo || app.isSandbox
        let stored = isDemo ? CallSettings() : CallDiaryReads.settings()
        callSettings = stored
        let language = stored.language(food: app.settings.language)
        var choice = CallVoiceChoice.device
        var key: String?
        // The Keychain is read only when ElevenLabs was picked (and never in the demo).
        if !isDemo, stored.usesElevenLabs {
            key = ElevenLabsKeychain.read()
            // The consent counts only for the version asked now (an Int; 1.9.0 stored true = 1).
            let consented = CallVoiceChoice.isConsented(UserDefaults.standard.object(forKey: CallVoiceChoice.consentKey))
            choice = CallVoiceChoice.choice(stored, consented: consented, hasKey: !(key ?? "").isEmpty)
        }
        flow = CallFlow(origin: origin, language: language, usesSystemVoice: choice == .device,
                        reason: CallPlan.Reason(rawValue: reason ?? ""))
        transcript = CallTranscript(started: Date(), language: language)
        hearing = isDemo ? SilentHearing() : SpeechHearing()
        voice.configure(choice, key: key)
        if !isDemo { Task.detached(priority: .utility) { CallVoice.sweepCache() } }
        voice.onFinished = { [weak self] in self?.send(.finishedSpeaking) }
        voice.onVoiceFailed = { [weak self] in self?.send(.voiceFailed) }
        hearing.onHeard = { [weak self] text, isFinal in self?.send(.heard(text, isFinal: isFinal)) }
        hearing.onLevel = { [weak self] level in self?.level = level }
        hearing.onFailed = { [weak self] problem in self?.send(.listenFailed(problem)) }
        audio.onInterrupted = { [weak self] in self?.send(.endTapped) }
    }

    var language: CallLanguage { flow.language }

    /// The review on screen, as it is now.
    var review: LogReview? {
        reviewID.flatMap { QuickLog.current(app).review(for: $0) }
    }

    // MARK: Starting

    /// The screen is there: Nina's opening line from the diary and the goals (never Health),
    /// whether the ring is still needed, and what stops talking already.
    func appear() {
        guard !appeared else { return }
        appeared = true
        let store = app.store
        let settings = app.settings
        let today = app.today
        let now = app.now
        let input = CallDiaryReads.scriptInput(store, settings: settings, language: language, today: today, now: now)
        let day = CallDiary.day(today, entries: CallDiaryReads.entries(store, on: today),
                                energyGoal: settings.targets(for: today, calendar: store.calendar).energy)
        let stillNeeded = CallPlan.stillNeeded(day, at: ClockTime.minutes(of: now, calendar: store.calendar), meals: settings.meals,
                                               dayStartHour: settings.dayStartHour, littleLogged: callSettings.ringsWhenLittleLogged)
        hints = Self.hints(app)
        AppLog.notice("Check-in: opened (\(flow.origin.rawValue), \(language.rawValue), \(flow.usesSystemVoice ? "device" : "ElevenLabs") voice)",
                      category: "call")
        send(.appeared(opening: CallScript.opening(input), stillNeeded: stillNeeded, problem: startProblem()))
        if demo != nil {
            runDemo()
        } else {
            startTicker()
        }
    }

    /// What stops the check-in before it starts: no AI, no microphone, no speech recognition here.
    private func startProblem() -> CallFlow.Problem? {
        if isDemo {
            switch demo {
            case .error: return .noMicrophone
            // Build 85: the fallback check-in – Ask Nina isn't set up, questions still get answers.
            case .question: return .aiNotReady
            default: return nil
            }
        }
        guard CallRequest.canWorkOutMeals(app) else { return .aiNotReady }
        if let problem = CallPermissions.problem { return problem }
        if !SpeechHearing.canHear(language) { return .noSpeechRecognition }
        return nil
    }

    /// The person's own foods and recent ones: names the recognizer should know.
    static func hints(_ app: AppModel) -> [String] {
        let language = app.settings.language
        let own = app.library.records.filter { $0.ref.kind == .food || $0.ref.kind == .recipe }.prefix(200)
            .map { $0.displayName(language) }
        let recent = app.library.recents(limit: 60).map { $0.displayName(language) }
        return CallWords.recognitionHints(own: Array(own), recent: recent)
    }

    private func startTicker() {
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, !self.closed else { return }
                if self.flow.nextDeadline != nil { self.send(.tick) }
            }
        }
    }

    // MARK: Events

    /// One event for the flow; what it asks is done before the next one (events from inside an
    /// effect wait their turn).
    func send(_ event: CallFlow.Event) {
        queue.append(event)
        guard !handling else { return }
        handling = true
        while !queue.isEmpty, !closed {
            let next = queue.removeFirst()
            let heardBefore = flow.transcript
            let effects = flow.handle(next, now: Date())
            record(next, heardBefore: heardBefore)
            perform(effects)
        }
        handling = false
    }

    /// The person's side of the transcript: a turn's words once it ended, typed words as sent.
    private func record(_ event: CallFlow.Event, heardBefore: String) {
        if case .typed(let text) = event {
            let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty else { return }
            lastSaid = words
            transcript.add(.person, words, at: Date())
            return
        }
        guard !heardBefore.isEmpty, flow.transcript.isEmpty else { return }
        lastSaid = heardBefore
        transcript.add(.person, heardBefore, at: Date())
    }

    private func perform(_ effects: [CallFlow.Effect]) {
        for effect in effects {
            switch effect {
            case .speak(let line):
                ninaLine = line
                transcript.add(.nina, line.caption, at: Date())
                guard !isDemo else {
                    // The review screenshot: the readback is "said", the yes is awaited.
                    if demo == .review, line.kind == .readback { queue.append(.finishedSpeaking) }
                    continue
                }
                audio.activate()
                voice.speak(line)
            case .stopSpeaking:
                voice.stop()
            case .listen:
                listen()
            case .stopListening:
                hearing.stop()
                level = 0
            case .sendToNina(let words):
                ai.start(words, app: app, slow: { [weak self] in self?.send(.ninaSlow) },
                         done: { [weak self] outcome in self?.received(outcome) })
            case .cancelNina:
                ai.cancel()
            case .addReview:
                addReview()
            case .discardReview:
                discardReview()
            case .editReview:
                isEditing = true
            case .useSystemVoice:
                voice.useDeviceVoice()
            case .showKeyboard:
                keyboardShown = true
            case .keepAwake(let on):
                if !isDemo { UIApplication.shared.isIdleTimerDisabled = on }
            case .answerQuestion(let words):
                // Build 85: "how many calories do I have left?" is answered from the diary.
                queue.append(.questionAnswered(answer(words)))
            case .openAskNina(let words):
                handOver = (words, !keyboardShown)
            case .end:
                close()
                isClosed = true
                if let handOver, !isDemo {
                    self.handOver = nil
                    app.continueInAskNina(handOver.words, talking: handOver.talking)
                }
            }
        }
    }

    /// Build 85: a question answered from today's diary (NinaCore `CallQuestion`) – kcal and
    /// protein left, what's logged, a meal, what's open; nil when only Ask Nina can answer it.
    private func answer(_ words: String) -> CallLine? {
        let store = app.store
        let today = app.today
        let script = CallDiaryReads.scriptInput(store, settings: app.settings, language: language, today: today, now: app.now)
        let input = CallQuestion.Input(script: script, today: today, entries: CallDiaryReads.entries(store, on: today))
        let line = CallQuestion.answer(words, input: input, calendar: store.calendar)
        AppLog.info("Check-in: a question (\(line == nil ? "for Ask Nina" : "answered from the diary"))", category: "call")
        return line
    }

    // MARK: Listening

    /// The microphone, after the system's questions (asked once, the first time it's needed), and
    /// only while Nina is the active app (NinaCore `CallMicrophone`): right after a notification or
    /// the alarm opened her, or a question was answered, she waits a moment; still not active, the
    /// turn goes to the keyboard, as when she goes to the background.
    private func listen() {
        guard !isDemo else { return }
        Task { [weak self] in
            let answers = await CallPermissions.ask()
            guard let self, !self.closed, self.flow.isListening else { return }
            guard answers.microphone == .granted else { return self.send(.listenFailed(.noMicrophone)) }
            guard answers.speech == .granted else { return self.send(.listenFailed(.noSpeechRecognition)) }
            guard await CallModel.untilActive() else {
                guard !self.closed, self.flow.isListening else { return }
                AppLog.notice("Check-in: Nina wasn't the active app – the keyboard instead of the microphone", category: "call")
                return self.chooseKeyboard()
            }
            guard !self.closed, self.flow.isListening else { return }
            guard self.audio.activate() else { return self.send(.listenFailed(.noMicrophone)) }
            self.hearing.start(language: self.language, hints: self.hints)
        }
    }

    /// Waits until Nina is the active app (`CallMicrophone.activeWait` at most); false when she
    /// still isn't.
    private static func untilActive() async -> Bool {
        let started = Date()
        while !Task.isCancelled {
            switch CallMicrophone.step(appState, waited: Date().timeIntervalSince(started)) {
            case .listen: return true
            case .keyboard: return false
            case .wait: try? await Task.sleep(for: .seconds(CallMicrophone.checkEvery))
            }
        }
        return false
    }

    private static var appState: CallMicrophone.AppState {
        switch UIApplication.shared.applicationState {
        case .active: .active
        case .inactive: .inactive
        default: .background
        }
    }

    // MARK: Nina's answer and the review

    private func received(_ outcome: CallRequest.Outcome) {
        switch outcome {
        case .review(let id, let review):
            reviewID = id
            send(.ninaAnswered(readback: CallReview.line(review, today: app.today, meals: app.settings.meals,
                                                         language: language, calendar: app.store.calendar)))
        case .noFood:
            send(.ninaFoundNoFood)
        case .problem(let problem):
            send(.ninaFailed(problem))
        }
    }

    /// A spoken yes or Add: the review in one batch with one Undo (`QuickLog.add`).
    private func addReview() {
        guard let id = reviewID else { return send(.addFailed) }
        if QuickLog.current(app).add(id, app: app) {
            reviewID = nil
            send(.added)
        } else {
            send(.addFailed)
        }
    }

    /// Cancel takes the suggestion away with a toast and Undo; a change makes way for Nina's new one.
    private func discardReview() {
        guard let id = reviewID else { return }
        reviewID = nil
        let quickLog = QuickLog.current(app)
        if case .working = flow.phase {
            _ = quickLog.dropReview(id)
        } else {
            quickLog.discard(id, app: app)
        }
    }

    /// The Change sheet closed: added there, cancelled there, or back to the check-in's review.
    func editClosed() {
        isEditing = false
        guard let id = reviewID else { return send(.editClosed(added: false)) }
        let quickLog = QuickLog.current(app)
        if quickLog.review(for: id) != nil { return send(.editClosed(added: false)) }
        reviewID = nil
        if quickLog.job(id)?.report != nil {
            send(.editClosed(added: true))
        } else {
            // Cancelled in the sheet (its toast has Undo).
            send(.cancelTapped)
        }
    }

    // MARK: Buttons

    /// The keyboard instead of the microphone: words heard so far in this turn wait in the field,
    /// so nothing said is lost (a readback's "yes" isn't carried over).
    func chooseKeyboard() {
        var heard = ""
        if case .listening(let purpose) = flow.phase, purpose == .meals || purpose == .correction {
            heard = flow.transcript
        }
        send(.keyboardTapped)
        if keyboardShown, typed.isEmpty, !heard.isEmpty { typed = heard }
    }

    /// The app went to the background, where the microphone can't listen: the turn goes to the
    /// keyboard (Talk listens again on return), instead of the recognizer failing as if speech
    /// recognition were missing.
    func leftApp() {
        guard !closed, flow.isListening || flow.speaking != nil else { return }
        chooseKeyboard()
    }

    func submitTyped() {
        let words = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        typed = ""
        send(.typed(words))
    }

    /// Settings for a problem: iOS Settings for the microphone and speech, Settings → AI for the key.
    func openSettings(for problem: CallFlow.Problem) {
        switch problem {
        case .noMicrophone, .noSpeechRecognition:
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        default:
            app.present(.aiSettings)
        }
    }

    /// Everything stops (the check-in ended or its screen closed); a review that waits stays on
    /// Today (its QuickLog row: Review, Add).
    func close() {
        guard !closed else { return }
        closed = true
        ticker?.cancel()
        ai.cancel()
        voice.stop()
        hearing.stop()
        audio.deactivate()
        guard !isDemo else { return }
        UIApplication.shared.isIdleTimerDisabled = false
        CallTranscriptFile.save(transcript)
        AppLog.notice("Check-in: ended (\(Self.logName(flow.phase)), review \(reviewID == nil ? "none" : "waits"))", category: "call")
    }

    static func logName(_ phase: CallFlow.Phase) -> String {
        switch phase {
        case .ended(let ending): ending.rawValue
        case .problem(let problem): "problem " + problem.rawValue
        default: "closed"
        }
    }

    // MARK: The demo (no microphone, no network)

    private func runDemo() {
        guard let demo else { return }
        switch demo {
        case .ready, .error:
            break
        case .listening:
            send(.finishedSpeaking)
            send(.heard(Self.demoPartial(language), isFinal: false))
            level = 0.55
        case .review:
            send(.finishedSpeaking)
            send(.heard(AIQuickLog.demoTranscript(language), isFinal: true))
            send(.doneTapped)
        case .question:
            // Build 85: the owner's question, typed into the check-in without Ask Nina set up.
            send(.finishedSpeaking)
            send(.keyboardTapped)
            send(.typed(Self.demoQuestion(language)))
        }
    }

    /// The `call-question` words.
    static func demoQuestion(_ language: CallLanguage) -> String {
        switch language {
        case .english: "How many calories do I have left?"
        case .german: "Wie viele Kalorien habe ich noch?"
        }
    }

    /// The `call-listening` words, half way through (made up): the answer to "Dinner isn't
    /// logged yet … What did you have?" (`AIQuickLog.demoTranscript`).
    static func demoPartial(_ language: CallLanguage) -> String {
        switch language {
        case .english: "Dinner was a pizza margherita, and an apple"
        case .german: "Am Abend eine Pizza Margherita, und zwischendurch"
        }
    }
}
#endif
