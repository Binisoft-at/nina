#if os(iOS)
import SwiftUI
import UIKit
import BinisoftKit
import NinaCore

// Build 85, "one screen to talk to Nina": Ask Nina is where you type or talk. The 🎙 next to the
// field turns voice mode on (iPhone and iPad; the Mac has none): the on-device recognizer listens
// (`SpeechHearing`, the check-in's permissions), the words appear in the field, a pause sends them,
// Nina's answer is read out (`CallVoice`: ElevenLabs when it's set up and allowed, else the device's
// voice; `SpokenReply` drops the Markdown) and she listens again – hands-free until Stop, Close,
// typing, a phone call or the background. A preview card is read out with "Shall I add these?":
// a spoken yes confirms it, a no declines it (`CallWords`), exactly as the card's own buttons do.
// NinaCore `VoiceChatFlow` decides every step; this class does what it asks.
//
// Talk to Nina opens this screen too (Today's 🎙, the check-in notification and its alarm,
// nina://call) when Ask Nina is ready; a check-in's opening line (`CallScript`) is Nina's first
// message, said aloud. Without Ask Nina the check-in screen (`CallView`) stays the fallback.
//
// Privacy: the person's voice never leaves the device (on-device recognition, never a recording);
// the words go to Anthropic as a typed message would. ElevenLabs only gets Nina's sentences, under
// the check-in's ElevenLabs consent – and never while Apple Health values may be in the answers
// (Settings → AI → Share Apple Health values): then the device's voice speaks. The App Log gets
// counts and endings only, never words.

/// Ask Nina's voice mode (one per app, like `AskNina`).
@MainActor
@Observable
final class AskNinaVoice {
    static let live = AskNinaVoice(isDemo: false)
    /// The demo and the tour's practice page: hears nothing, says nothing, sends nothing.
    static let demo = AskNinaVoice(isDemo: true)

    static func current(_ app: AppModel) -> AskNinaVoice {
        app.launch.isDemo || app.isSandbox ? demo : live
    }

    /// A check-in's opening, shown as Nina's first message of its chat (never sent as a message:
    /// Ask Nina gets it as a note with the first answer).
    struct Lead: Equatable {
        let chatID: UUID
        let line: CallLine
    }

    /// How voice mode starts once the chat is on screen.
    enum Start {
        /// Talk to Nina: how it was reached (`VoiceChatStart`) – a check-in says its opening first.
        case talk(origin: CallFlow.Origin, reason: String?)
        /// A question handed over from the check-in screen: sent first in a new chat, its answer read out.
        case question(String)
    }

    /// `-DemoScreen ask-voice`: after the opening Nina listens to made-up words (`CallModel.demoPartial`).
    static var demoHears = false

    private(set) var flow = VoiceChatFlow(language: .english)
    /// The microphone's level, 0…1.
    private(set) var level: Double = 0
    private(set) var lead: Lead?

    @ObservationIgnored let isDemo: Bool
    @ObservationIgnored private weak var app: AppModel?
    @ObservationIgnored private weak var ask: AskNina?
    @ObservationIgnored private let audio = CallAudio()
    @ObservationIgnored private let hearing: CallHearing
    @ObservationIgnored private let voice = CallVoice()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    /// Counts listening turns: a late permission answer of an earlier turn starts nothing.
    @ObservationIgnored private var listenTurn = 0
    @ObservationIgnored private var queue: [VoiceChatFlow.Event] = []
    @ObservationIgnored private var handling = false
    @ObservationIgnored private var hints: [String] = []
    @ObservationIgnored private var pending: Start?
    @ObservationIgnored private var isShowing = false
    @ObservationIgnored private var wasRunning = false
    /// The chats that already got the voice note.
    @ObservationIgnored private var noted: Set<UUID> = []
    /// The words voice mode put into the field.
    @ObservationIgnored private var shownWords: String?

    init(isDemo: Bool) {
        self.isDemo = isDemo
        hearing = isDemo ? SilentHearing() : SpeechHearing()
        voice.onFinished = { [weak self] in self?.send(.finishedSpeaking) }
        voice.onVoiceFailed = { [weak self] in self?.send(.voiceFailed) }
        hearing.onHeard = { [weak self] text, isFinal in self?.send(.heard(text, isFinal: isFinal)) }
        hearing.onLevel = { [weak self] level in self?.level = level }
        hearing.onFailed = { [weak self] problem in self?.send(.listenFailed(problem)) }
        audio.onInterrupted = { [weak self] in self?.send(.interrupted) }
    }

    // MARK: State

    /// Ask Nina can take spoken questions here: on, with key, consent and model (the demo: always).
    static func isReady(_ app: AppModel) -> Bool {
        if app.isSandbox { return false }
        if app.launch.isDemo { return true }
        guard AskNina.isOn(app) else { return false }
        let ask = AskNina.live
        ask.service.reload()
        return ask.canSend
    }

    /// The strip above the field.
    var status: String { VoiceChatScript.status(flow) }

    /// Nina's own short line while she says it ("Shall I add these?", "Done – it's in your
    /// diary."); her answers and the opening are in the chat already.
    var caption: String? {
        guard let line = flow.speaking, line.kind != .reply, line.kind != .opening, line.kind != .allDone else { return nil }
        return line.caption
    }

    /// Why the microphone couldn't listen, until the next start or ✕ (the strip says it).
    private(set) var problem: CallFlow.Problem?

    /// Voice mode shows its strip: running, waiting for the 🎙 tap, or a microphone problem.
    var isShown: Bool { flow.isOn || flow.phase == .ready || problem != nil }

    func dismissProblem() { problem = nil }

    /// Talk to Nina waits for the chat to appear.
    var startsSoon: Bool { pending != nil }

    func leadLine(for chat: AIChat) -> CallLine? {
        guard let lead, lead.chatID == chat.id else { return nil }
        return lead.line
    }

    // MARK: Starting

    /// Talk to Nina, routed here: starts now when the chat is on screen, else once it appears.
    func enqueue(_ start: Start, app: AppModel) {
        let ask = AskNina.current(app)
        if isShowing {
            begin(start, ask: ask, app: app)
        } else {
            pending = start
        }
    }

    /// The chat is on screen (`AIChatView.onAppear`, after `loadIfNeeded`): a waiting start runs now.
    func appeared(ask: AskNina, app: AppModel) {
        isShowing = true
        self.ask = ask
        self.app = app
        guard let start = pending else { return }
        // The chat used last first (idempotent): a check-in decides from it whether to start a new one.
        ask.loadIfNeeded(today: app.today)
        pending = nil
        begin(start, ask: ask, app: app)
    }

    /// The chat left the screen: everything stops.
    func disappeared() {
        isShowing = false
        pending = nil
        send(.interrupted)
    }

    /// The 🎙 next to the field.
    func micTapped(ask: AskNina, app: AppModel) {
        self.ask = ask
        self.app = app
        if !flow.isOn, flow.phase != .ready {
            configure(app: app, ask: ask)
            if lead?.chatID != ask.chat.id { lead = nil }
            AppLog.notice("Ask Nina: voice mode on (\(flow.language.rawValue), \(flow.usesSystemVoice ? "device" : "ElevenLabs") voice)",
                          category: "ai")
        }
        send(.micTapped)
        startTicker()
    }

    func stopTapped() { send(.stopTapped) }

    /// The person typed or put the keyboard up: voice mode makes way.
    func typing() {
        guard flow.isOn || flow.phase == .ready else { return }
        send(.typing)
    }

    /// The app went to the background: the microphone can't listen there.
    func leftApp() {
        guard flow.isOn else { return }
        send(.interrupted)
    }

    private func begin(_ start: Start, ask: AskNina, app: AppModel) {
        self.ask = ask
        self.app = app
        if flow.isOn || flow.phase == .ready { send(.interrupted) }
        configure(app: app, ask: ask)
        switch start {
        case .talk(let origin, let reason):
            let event = Self.event(origin: origin, reason: reason, language: flow.language, app: app)
            var opening: CallLine?
            switch event {
            case .start(let line, _): opening = line
            case .prepare(let line): opening = line
            default: opening = nil
            }
            // A check-in is a conversation of its own; the 🎙 alone goes on in the chat on screen.
            if opening != nil, !ask.isRunning, !ask.chat.isEmpty || !ask.chat.pendingNotes.isEmpty { ask.newChat() }
            lead = opening.map { Lead(chatID: ask.chat.id, line: $0) }
            AppLog.notice("Ask Nina: Talk to Nina (\(origin.rawValue), \(opening == nil ? "listens" : "check-in"), "
                          + "\(flow.language.rawValue), \(flow.usesSystemVoice ? "device" : "ElevenLabs") voice)", category: "ai")
            send(event)
            if isDemo, Self.demoHears {
                send(.finishedSpeaking)
                send(.heard(CallModel.demoPartial(flow.language), isFinal: false))
                level = 0.55
            }
        case .question(let words):
            if !ask.isRunning, !ask.chat.isEmpty || !ask.chat.pendingNotes.isEmpty { ask.newChat() }
            lead = nil
            AppLog.notice("Ask Nina: a question from the check-in, by voice", category: "ai")
            send(.start(opening: nil, listens: true))
            sendToNina(words)
            if ask.isRunning { send(.requestStarted) }
        }
        startTicker()
    }

    /// How Talk to Nina starts, from today's diary at this moment (never Health): the opening line
    /// and whether the ring is still needed – the check-in screen's own rules.
    private static func event(origin: CallFlow.Origin, reason: String?, language: CallLanguage, app: AppModel) -> VoiceChatFlow.Event {
        let store = app.store
        let settings = app.settings
        let today = app.today
        let now = app.now
        let callSettings = app.launch.isDemo ? CallSettings() : CallDiaryReads.settings()
        let input = CallDiaryReads.scriptInput(store, settings: settings, language: language, today: today, now: now)
        let day = CallDiary.day(today, entries: CallDiaryReads.entries(store, on: today),
                                energyGoal: settings.targets(for: today, calendar: store.calendar).energy)
        let stillNeeded = CallPlan.stillNeeded(day, at: ClockTime.minutes(of: now, calendar: store.calendar), meals: settings.meals,
                                               dayStartHour: settings.dayStartHour, littleLogged: callSettings.ringsWhenLittleLogged)
        return VoiceChatStart.event(origin: origin, reason: reason, stillNeeded: stillNeeded, opening: CallScript.opening(input))
    }

    /// A fresh flow in the check-in's language with this device's voice.
    private func configure(app: AppModel, ask: AskNina) {
        let stored = isDemo ? CallSettings() : CallDiaryReads.settings()
        let language = stored.language(food: app.settings.language)
        var choice = CallVoiceChoice.device
        var key: String?
        // The Keychain is read only when ElevenLabs was picked; never with Health values in the answers.
        if !isDemo, !ask.sharesHealth, stored.usesElevenLabs {
            key = ElevenLabsKeychain.read()
            let consented = CallVoiceChoice.isConsented(UserDefaults.standard.object(forKey: CallVoiceChoice.consentKey))
            choice = CallVoiceChoice.choice(stored, consented: consented, hasKey: !(key ?? "").isEmpty)
        }
        voice.configure(choice, key: key)
        // Each answer is a new sentence: ElevenLabs' sound is swept after a day, as for check-ins.
        if choice != .device { Task.detached(priority: .utility) { CallVoice.sweepCache() } }
        flow = VoiceChatFlow(language: language, usesSystemVoice: choice == .device)
        hints = isDemo ? [] : CallModel.hints(app)
        wasRunning = ask.isRunning
        problem = nil
    }

    // MARK: Events

    private func send(_ event: VoiceChatFlow.Event) {
        queue.append(event)
        guard !handling else { return }
        handling = true
        while !queue.isEmpty {
            let next = queue.removeFirst()
            let effects = flow.handle(next, now: Date())
            perform(effects)
            syncField()
        }
        handling = false
    }

    private func perform(_ effects: [VoiceChatFlow.Effect]) {
        for effect in effects {
            switch effect {
            case .speak(let line):
                guard !isDemo else { continue }
                audio.activate()
                voice.speak(line)
            case .stopSpeaking:
                voice.stop()
            case .listen:
                listen()
            case .stopListening:
                listenTurn += 1
                hearing.stop()
                level = 0
            case .send(let words):
                sendToNina(words)
            case .confirm(let id):
                confirm(id)
            case .decline(let id):
                ask?.decline(id)
            case .useSystemVoice:
                voice.useDeviceVoice()
            case .keepAwake(let on):
                if !isDemo { UIApplication.shared.isIdleTimerDisabled = on }
            case .end(let ending):
                finished(ending)
            }
        }
    }

    /// The live words in the field while Nina listens for a message; hesitation alone goes again.
    private func syncField() {
        guard let ask else { return }
        if case .listening(.message) = flow.phase, flow.isListening {
            if !flow.transcript.isEmpty, ask.draft != flow.transcript {
                ask.draft = flow.transcript
                shownWords = flow.transcript
            }
            return
        }
        guard let shown = shownWords else { return }
        shownWords = nil
        if ask.draft == shown, !VoiceChatScript.saysSomething(shown) { ask.draft = "" }
    }

    private func finished(_ ending: VoiceChatFlow.Ending) {
        listenTurn += 1
        ticker?.cancel()
        ticker = nil
        voice.stop()
        hearing.stop()
        level = 0
        audio.deactivate()
        problem = ending == .problem ? flow.problem : nil
        AppLog.notice("Ask Nina: voice mode ended (\(ending.rawValue))", category: "ai")
    }

    // MARK: Listening

    /// The microphone, after the system's questions (asked once), and only while Nina is the
    /// active app (NinaCore `CallMicrophone`): right after a notification or the alarm opened her,
    /// she waits a moment; still not active, voice mode ends.
    private func listen() {
        guard !isDemo else { return }
        listenTurn += 1
        let turn = listenTurn
        Task { [weak self] in
            let answers = await CallPermissions.ask()
            guard let self, self.listenTurn == turn, self.flow.isListening else { return }
            guard answers.microphone == .granted else { return self.send(.listenFailed(.noMicrophone)) }
            guard answers.speech == .granted else { return self.send(.listenFailed(.noSpeechRecognition)) }
            guard SpeechHearing.canHear(self.flow.language) else { return self.send(.listenFailed(.noSpeechRecognition)) }
            let active = await Self.untilActive()
            guard self.listenTurn == turn, self.flow.isListening else { return }
            guard active else {
                AppLog.notice("Ask Nina: Nina wasn't the active app – voice mode ended", category: "ai")
                return self.send(.interrupted)
            }
            guard self.audio.activate() else { return self.send(.listenFailed(.noMicrophone)) }
            self.hearing.start(language: self.flow.language, hints: self.hints)
        }
    }

    private static func untilActive() async -> Bool {
        let started = Date()
        while !Task.isCancelled {
            let state: CallMicrophone.AppState = switch UIApplication.shared.applicationState {
            case .active: .active
            case .inactive: .inactive
            default: .background
            }
            switch CallMicrophone.step(state, waited: Date().timeIntervalSince(started)) {
            case .listen: return true
            case .keyboard: return false
            case .wait: try? await Task.sleep(for: .seconds(CallMicrophone.checkEvery))
            }
        }
        return false
    }

    // MARK: Ask Nina

    /// The words go out as the person's message (with the voice note, once per chat).
    private func sendToNina(_ words: String) {
        guard let ask, let app, !isDemo else {
            if isDemo { app?.toasts.show("The demo doesn't send anything to Anthropic", symbol: "sparkles") }
            return send(.answerFailed(quietly: true))
        }
        let chatID = ask.chat.id
        if !noted.contains(chatID) {
            noted.insert(chatID)
            ask.attach(note: VoiceChatStart.aiNote(opening: leadLine(for: ask.chat)?.caption))
        }
        ask.send(words, app: app)
        if ask.isRunning {
            wasRunning = true
        } else {
            // Not sent (AI off meanwhile, the setup missing): the words stay in the field.
            noted.remove(chatID)
            send(.answerFailed(quietly: false))
        }
    }

    /// A spoken yes: the card's Confirm (one batch, one Undo).
    private func confirm(_ id: String) {
        guard let ask, let app else { return send(.confirmed(saved: false)) }
        ask.confirm(id, app: app)
        send(.confirmed(saved: ask.proposal(id)?.state == .confirmed))
    }

    /// About twice a second while voice mode runs: Ask Nina's answer, a tap on the card, the clock.
    private func startTicker() {
        // The demo hears nothing and sends nothing: its screen stays as it is.
        guard ticker == nil, !isDemo else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                guard self.flow.isOn || self.flow.phase == .ready else {
                    self.ticker = nil
                    return
                }
                self.check()
            }
        }
    }

    private func check() {
        guard let ask else { return }
        if ask.isRunning != wasRunning {
            wasRunning = ask.isRunning
            if ask.isRunning {
                send(.requestStarted)
            } else {
                answered(ask)
            }
        }
        if let id = flow.confirming, ask.proposal(id)?.state != .pending { send(.proposalSettled) }
        if let deadline = flow.nextDeadline, Date() >= deadline { send(.tick) }
    }

    private func answered(_ ask: AskNina) {
        guard flow.phase == .waiting, let app else { return }
        switch ask.ending {
        case .cancelled?:
            send(.answerFailed(quietly: true))
        case let ending? where ending.error != nil:
            send(.answerFailed(quietly: false))
        default:
            let latest = SpokenReply.latest(ask.lines(today: app.today))
            let pending = latest.proposals.last { ask.proposal($0)?.state == .pending }
            send(.answered(reply: SpokenReply.text(latest.answer, language: flow.language), proposal: pending))
        }
    }
}

// MARK: - Talk to Nina, routed to Ask Nina

extension AppModel {
    /// Build 85: Talk to Nina opens Ask Nina in voice mode when Ask Nina is ready – a check-in says
    /// its opening line there first. False: the check-in screen opens instead (`startCall`).
    func talkInAskNina(reason: String?, origin: CallFlow.Origin) -> Bool {
        guard AskNinaVoice.isReady(self) else { return false }
        AskNinaVoice.current(self).enqueue(.talk(origin: origin, reason: reason), app: self)
        if case .aiChat? = sheet { return true }
        present(.aiChat)
        return true
    }

    /// A question from the check-in screen that only Ask Nina can answer: asked there – read out
    /// and listened to again when the person was talking.
    func continueInAskNina(_ words: String, talking: Bool) {
        guard talking, AskNinaVoice.isReady(self) else {
            askNina(words, newChat: true, send: true)
            return
        }
        AskNinaVoice.current(self).enqueue(.question(words), app: self)
        if case .aiChat? = sheet { return }
        present(.aiChat)
    }
}
#endif
