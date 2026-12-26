import Foundation
import Observation
import BinisoftKit
import NinaCore

// Ask Nina (round 8): the AI chat inside Nina, with the owner's own Anthropic API key. One model
// per app – it outlives the chat sheet, so an answer keeps coming while the sheet is closed and
// the chat is there when it opens again. Chats are device-only files (`AskNinaFiles`), never
// iCloud. The kit (`BinisoftAI`: `AIService`, `AIConversation`) does the talking; Nina adds the
// prompt and tools (NinaCore `AIAssistant`, `NinaToolbox`), the previews and their Confirm.
//
// Nothing is sent without a key, the consent on this device (`AIService.hasConsent`) and "Use AI
// in Nina" (`SyncedSettings.aiEnabled`); the demo and the tour's practice page never send at all.

/// The chat, the answer that is streaming in, and what the person can do next.
@MainActor
@Observable
final class AskNina {
    /// This device's chats.
    static let live = AskNina(demo: false)
    /// The demo and the tour's practice page: a made-up chat that never goes out (NinaCore `AIAssistant.demoChat`).
    static let demo = AskNina(demo: true)

    static func current(_ app: AppModel) -> AskNina {
        app.launch.isDemo || app.isSandbox ? demo : live
    }

    /// Settings → AI → "Share Apple Health values" (this device only, off by default).
    static let shareHealthKey = "nina.ai.shareHealth"

    /// What is streaming in right now and isn't part of the chat yet.
    struct LiveAnswer: Equatable {
        enum Step: Equatable {
            case waiting, thinking, writing, tools
        }

        /// The question just sent, until the conversation keeps it.
        var question: String?
        var step: Step = .waiting
        var thinking = ""
        var text = ""
        var chips: [AIChatLine.Chip] = []
        /// "Trying again in 4 s…" while a request is retried.
        var notice: String?
    }

    let isDemo: Bool
    let service: AIService
    private(set) var chat: AIChat
    private(set) var chats: [AIChatSummary] = []
    /// The question being typed (a link or "Ask Nina about this day" can fill it).
    var draft = ""
    private(set) var isRunning = false
    private(set) var live = LiveAnswer()
    /// How the last turn ended when it needs a word or a button: an error, cut off, stopped.
    private(set) var ending: AITurnEnding?
    /// Changes whenever the chat grows: the view scrolls to the end.
    private(set) var revision = 0
    /// The question field should take the focus (a prepared question arrived).
    var focusRequest = 0
    /// Counts confirmed previews (the view's success haptic).
    private(set) var confirmations = 0
    /// The preview saved last in this chat: Nina stands beside its "Saved" line (one Nina in the
    /// chat, not one per confirmed preview). Never set by the demo, which saves nothing.
    private(set) var lastSaved: String?
    /// The preview whose Confirm just saved something: its card's buddy nods once
    /// (`takeNod(for:)`).
    private(set) var nodDue: String?
    /// Build 85: what Nina remembers between chats (NinaCore `AIMemory`, device only). It goes into
    /// each conversation as the system block after the fixed prompt; `remember` and `forget` change
    /// it, Settings → AI → What Nina Remembers lists it.
    private(set) var memory = AIMemory()

    @ObservationIgnored private let files: AskNinaFiles
    @ObservationIgnored private var conversation: AIConversation?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// The question and notes of the running turn (put back when nothing was answered).
    @ObservationIgnored private var sent: (question: String?, notes: [String])?
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var isMemoryLoaded = false
    /// "This chat is full": the next question folds all but the last turn (`AIChat.foldIfNeeded`).
    @ObservationIgnored private var foldsNext = false
    /// A note was deleted in Settings: the next question starts the conversation again, with the
    /// memory as it is now.
    @ObservationIgnored private var memoryOutdated = false

    init(demo: Bool) {
        isDemo = demo
        files = AskNinaFiles(isDemo: demo)
        if demo {
            // Its own defaults and no keychain group: the demo never touches the owner's choices.
            service = AIService(appName: AIAssistant.appName, consentVersion: AIAssistant.consentVersion,
                                defaults: UserDefaults(suiteName: "at.binisoft.nina.demo.ai") ?? .standard,
                                identifiers: AppIdentifiers(info: [:]), transport: AskNinaDemoTransport())
            chat = AskNina.demoChat(today: DayKey.today())
            memory = AIAssistant.demoMemory(now: Date())
            isMemoryLoaded = true
        } else {
            service = AIService(appName: AIAssistant.appName, consentVersion: AIAssistant.consentVersion)
            chat = AIChat()
        }
    }

    // MARK: State

    /// "Use AI in Nina" is on (all devices).
    static func isOn(_ app: AppModel) -> Bool {
        app.settings.synced.aiEnabled
    }

    /// Apple Health values may go into the assistant's data (this device's switch; never in the demo).
    var sharesHealth: Bool {
        !isDemo && UserDefaults.standard.bool(forKey: Self.shareHealthKey)
    }

    /// Key, consent and model are there, and this isn't the demo.
    var canSend: Bool {
        !isDemo && service.readiness == .ready
    }

    /// What the screen shows.
    func lines(today: DayKey) -> [AIChatLine] {
        AIAssistant.lines(of: chat, today: today)
    }

    /// The demo's made-up chat (NinaCore `AIAssistant.demoChat`): gym-day goals of 2,400 kcal.
    static func demoChat(today: DayKey) -> AIChat {
        AIAssistant.demoChat(today: today, goals: DailyTargets(energy: 2400, protein: 160, carbs: 260, fat: 75, fiber: 32, water: 2500))
    }

    /// `-DemoScreen aichat:new`: the demo's chat starts empty, to show Nina's greeting.
    static var demoStartsEmpty = false

    /// Reads the chat list (and the chat used last) once; the demo's chat follows the demo's day.
    func loadIfNeeded(today: DayKey) {
        if isDemo {
            if Self.demoStartsEmpty {
                if !chat.messages.isEmpty { chat = AIChat() }
                return
            }
            if chat.proposals.first?.days.first?.day != today.adding(days: 1) { chat = AskNina.demoChat(today: today) }
            return
        }
        guard !isLoaded else { return }
        isLoaded = true
        loadMemoryIfNeeded()
        chats = files.index()
        // The chat used last comes back when it is from the last 12 hours; otherwise a new one.
        if let last = chats.first, Date().timeIntervalSince(last.updated) < 12 * 3600, let saved = files.chat(last.id) {
            chat = saved
        }
    }

    // MARK: Asking

    /// Sends the draft (or `text`) with Nina's context block and the notes about previews.
    func send(_ text: String? = nil, app: AppModel) {
        let question = (text ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isRunning else { return }
        guard !isDemo else {
            app.toasts.show("The demo doesn't send anything to Anthropic", symbol: "sparkles")
            return
        }
        guard AskNina.isOn(app) else { return }
        // Build 85: a long chat sends its older turns as a short record (NinaCore `AIChatFold`):
        // the conversation starts again from the folded history.
        if chat.foldIfNeeded(force: foldsNext) {
            conversation = nil
            save()
            AppLog.info("Ask Nina: folded \(chat.foldedCount) messages of a long chat", category: "ai")
        }
        foldsNext = false
        if memoryOutdated {
            memoryOutdated = false
            conversation = nil
        }
        guard let prepared = prepare(app: app) else { return }
        draft = ""
        let notes = chat.pendingNotes
        chat.pendingNotes = []
        let facts = NinaToolbox.turnContext(app: app, includeHealth: sharesHealth)
        let context = [AIAssistant.context(facts)] + notes.map(AIAssistant.note)
        sent = (question, notes)
        run(prepared, question: question) { $0.send(question, context: context) }
    }

    /// "Continue" after an answer that was cut off, paused or stopped.
    func continueAnswer(app: AppModel) {
        guard !isRunning, !isDemo, let prepared = prepare(app: app) else { return }
        sent = nil
        run(prepared, question: nil) { $0.continueAnswer() }
    }

    /// "Try Again" after a failed turn: the same question again when nothing of it was kept, else
    /// on from where it stopped.
    func retry(app: AppModel) {
        guard !isRunning, !isDemo else { return }
        if let sent, let question = sent.question, !questionWasKept {
            chat.pendingNotes = sent.notes + chat.pendingNotes
            self.sent = nil
            if draft == question { draft = "" }
            send(question, app: app)
            return
        }
        guard let prepared = prepare(app: app) else { return }
        if chat.messages.last?.role == .user {
            // The tools answered, the assistant didn't yet: ask for the answer.
            run(prepared, question: nil) { $0.send([AIJSON]()) }
        } else {
            run(prepared, question: nil) { $0.continueAnswer() }
        }
    }

    /// Stop: what was answered so far stays.
    func stop() {
        guard isRunning, let conversation else { return }
        Task { await conversation.cancel() }
    }

    /// The question of the running (or last failed) turn is part of the chat.
    private var questionWasKept = false

    /// Stopped after the question was answered in part: Continue picks it up.
    var canContinueAfterStop: Bool {
        ending == .cancelled && questionWasKept && !isRunning
    }

    /// The conversation of this chat and the settings chosen now (model, depth), or nil with the
    /// reason shown (`ending`).
    private func prepare(app: AppModel) -> (AIConversation, AIConversationSettings)? {
        // "Use AI in Nina" off (maybe on another device meanwhile): nothing goes out, also not
        // for Continue or Try Again.
        guard AskNina.isOn(app) else { return nil }
        do {
            // The fixed prompt, then the memory as its own block (Build 85): a running conversation
            // keeps the blocks it started with, so its cached prefix stays the same.
            loadMemoryIfNeeded()
            let system = AIAssistant.systemBlocks(memory: memory)
            let settings = try service.conversationSettings(system: system)
            if let conversation { return (conversation, settings) }
            let made = try service.makeConversation(system: system,
                                                    toolbox: NinaToolbox(app: app, ask: self, chatID: chat.id),
                                                    history: chat.requestHistory())
            conversation = made
            return (made, settings)
        } catch {
            ending = .failed(error as? AIError ?? .noModel)
            revision += 1
            return nil
        }
    }

    private func run(_ prepared: (AIConversation, AIConversationSettings), question: String?,
                     _ start: @escaping (AIConversation) -> AsyncStream<AIEvent>) {
        let (conversation, settings) = prepared
        isRunning = true
        // The thinking Nina takes over: the one beside the last saved preview steps back.
        lastSaved = nil
        nodDue = nil
        ending = nil
        questionWasKept = false
        live = LiveAnswer(question: question)
        revision += 1
        let chatID = chat.id
        task = Task { [weak self] in
            // The model or depth may have changed in Settings since the last question.
            await conversation.update(from: settings)
            for await event in start(conversation) {
                guard let self, self.chat.id == chatID else { continue }
                self.handle(event)
            }
        }
    }

    private func handle(_ event: AIEvent) {
        switch event {
        case .requestStarted:
            // A new round (also after tools ran): "Thinking…" until the answer starts.
            live.notice = nil
            if live.text.isEmpty { live.step = .waiting }
        case .answerStarted:
            live.step = .thinking
        case .thinkingDelta(let text):
            live.thinking += text
            live.step = .thinking
        case .textDelta(let text):
            live.text += text
            live.step = .writing
            revision += 1
        case .toolUseStarted(let id, let name):
            live.step = .tools
            live.chips.append(AIChatLine.Chip(id: id, title: AIAssistant.activity(name: name, input: .emptyObject),
                                              symbol: AIAssistant.activitySymbol(name: name)))
        case .toolStarted, .toolFinished:
            // The call is in the chat by now (its chip is in the transcript's activity row).
            live.step = .tools
        case .retrying(let error, let delay, let discardPartial):
            if discardPartial {
                live.text = ""
                live.thinking = ""
            }
            live.notice = "\(error.title) – trying again in \(Int(delay.rounded(.up))) s…"
        case .messageAdded(let message):
            chat.append(message)
            if message.role == .user, AIAssistant.question(in: message) != nil {
                live.question = nil
                questionWasKept = true
            }
            if message.role == .assistant {
                // What streamed is in the chat now.
                live.text = ""
                live.thinking = ""
                live.chips = []
            }
            revision += 1
            save()
        case .finished(let result):
            finish(result)
        case .fallback, .usage, .blockFinished:
            break
        }
    }

    private func finish(_ result: AITurnResult) {
        isRunning = false
        live = LiveAnswer()
        task = nil
        if !result.keptUserMessage, let sent {
            // Nothing was answered: the question goes back into the field, the notes wait for the
            // next one ("Try Again" sends it as it was).
            if let question = sent.question, draft.isEmpty { draft = question }
            chat.pendingNotes = sent.notes + chat.pendingNotes
            self.sent = (sent.question, [])
        }
        switch result.ending {
        case .completed:
            ending = nil
            sent = nil
        case .failed(let error):
            service.handle(error)
            ending = result.ending
        default:
            ending = result.ending
        }
        // A conversation that no longer fits is done; the chat stays to read, and the next question
        // folds all but its last turn (Build 85), so it can go on.
        if result.ending == .contextFull {
            conversation = nil
            foldsNext = true
        }
        revision += 1
        save()
    }

    // MARK: Chats

    /// A new, empty chat (the current one stays in the list).
    func newChat() {
        cancelRunning()
        nodDue = nil
        lastSaved = nil
        chat = AIChat()
        conversation = nil
        ending = nil
        sent = nil
        revision += 1
    }

    /// Opens a past chat.
    func open(_ id: UUID) {
        guard id != chat.id, !isDemo, let saved = files.chat(id) else { return }
        cancelRunning()
        nodDue = nil
        lastSaved = nil
        chat = saved
        conversation = nil
        ending = nil
        sent = nil
        revision += 1
    }

    func delete(_ id: UUID) {
        guard !isDemo else { return }
        files.delete(id)
        chats = files.index()
        if chat.id == id { newChat() }
    }

    /// Settings → AI → Delete Chat History.
    func deleteAll() {
        guard !isDemo else { return }
        cancelRunning()
        nodDue = nil
        lastSaved = nil
        files.deleteAll()
        chats = []
        chat = AIChat()
        conversation = nil
        ending = nil
        sent = nil
        draft = ""
        revision += 1
    }

    private func cancelRunning() {
        if isRunning { stop() }
        task?.cancel()
        task = nil
        isRunning = false
        live = LiveAnswer()
    }

    private func save() {
        guard !isDemo, !chat.isEmpty else { return }
        files.save(chat)
        chats = files.index()
    }

    // MARK: Memory (Build 85)

    private func loadMemoryIfNeeded() {
        guard !isMemoryLoaded else { return }
        isMemoryLoaded = true
        memory = files.memory()
    }

    private func keep(_ next: AIMemory) {
        guard next != memory else { return }
        memory = next
        files.save(memory: next)
    }

    /// The `remember` tool: saves the note at once (the chat's chip says so).
    func runRemember(_ input: AIJSON) -> AIToolResult {
        guard !isDemo else { return .error("The demo keeps no notes.") }
        loadMemoryIfNeeded()
        var next = memory
        let result = AIAssistant.remember(input, in: &next)
        keep(next)
        return result
    }

    /// The `forget` tool.
    func runForget(_ input: AIJSON) -> AIToolResult {
        guard !isDemo else { return .error("The demo keeps no notes.") }
        loadMemoryIfNeeded()
        var next = memory
        let result = AIAssistant.forget(input, in: &next)
        keep(next)
        return result
    }

    /// Settings → What Nina Remembers: a swipe deletes one note; returns the memory before (Undo).
    func deleteNote(_ id: String) -> AIMemory? {
        guard !isDemo else { return nil }
        loadMemoryIfNeeded()
        let before = memory
        var next = memory
        guard next.forget(id) != nil else { return nil }
        keep(next)
        memoryOutdated = true
        return before
    }

    /// Forget All; returns the memory before (Undo).
    func deleteAllNotes() -> AIMemory? {
        guard !isDemo else { return nil }
        loadMemoryIfNeeded()
        let before = memory
        guard !before.isEmpty else { return nil }
        var next = memory
        next.forgetAll()
        keep(next)
        memoryOutdated = true
        return before
    }

    /// Undo of a delete: the memory as it was.
    func restoreMemory(_ before: AIMemory) {
        guard !isDemo else { return }
        keep(before)
        memoryOutdated = true
    }

    // MARK: Previews

    /// A preview from `propose_changes` (NinaToolbox): shown in the chat it was made in.
    func receive(_ proposal: AIProposal, chatID: UUID) {
        guard chat.id == chatID else { return }
        chat.store(proposal)
        revision += 1
        save()
    }

    func proposal(_ id: String) -> AIProposal? {
        chat.proposal(id)
    }

    /// The chat's newest preview that waits for Confirm or Not Now (Talk to Nina reads it out).
    var pendingProposal: AIProposal? {
        chat.proposals.last { $0.state == .pending }
    }

    /// A toggle in a preview card.
    func setIncluded(_ itemID: String, _ isIncluded: Bool, in proposalID: String) {
        guard var proposal = chat.proposal(proposalID), proposal.state == .pending else { return }
        proposal.setIncluded(itemID, isIncluded)
        chat.store(proposal)
        save()
    }

    /// Confirm: everything ticked is saved in one go, with one Undo; the assistant hears about it
    /// with the next question.
    func confirm(_ proposalID: String, app: AppModel) {
        guard var proposal = chat.proposal(proposalID), proposal.state == .pending else { return }
        let selection = proposal.selection()
        guard !selection.isEmpty else { return }
        guard !isDemo else {
            // The demo's foods are made up: the card shows what Confirm does, nothing is saved.
            proposal.state = .confirmed
            proposal.outcome = "Saved " + AIAssistant.summary(selection, dayName: { Fmt.weekdayDay($0) }) + "."
            chat.store(proposal)
            confirmations += 1
            revision += 1
            app.toasts.show("The demo doesn't save this", symbol: "sparkles")
            return
        }
        let applied = AskNinaApply.apply(proposal, app: app)
        guard applied.isSaved else {
            // The store didn't take it: nothing stays half-added, and the preview stays open to
            // try again – "Saved" only follows a save that went through.
            AskNinaApply.undo(applied, app: app)
            app.toasts.show("Couldn't save \u{2013} your preview is still here", symbol: "exclamationmark.triangle.fill")
            return
        }
        let text = AIAssistant.confirmedText(selection, skipped: applied.skipped)
        proposal.state = .confirmed
        // The card's line names the days in the locale; `text` (for the assistant) keeps the fixed form.
        proposal.outcome = "Saved " + AIAssistant.summary(selection, dayName: { Fmt.weekdayDay($0) }) + "."
        chat.store(proposal)
        chat.pendingNotes.append(text)
        confirmations += 1
        // The buddy's one nod: only after the store saved something new.
        nodDue = applied.savedSomething ? proposalID : nil
        if applied.savedSomething { lastSaved = proposalID }
        revision += 1
        save()
        let chatID = chat.id
        // The toast's Undo also stays in Today's ⋯ for 2 minutes (`AppModel.undoable`).
        app.undoable(applied.toastText, symbol: "sparkles") { [weak self, weak app] in
            guard let app else { return }
            AskNinaApply.undo(applied, app: app)
            self?.undone(proposalID, chatID: chatID)
        }
    }

    /// The confirmed card's buddy asks once whether to nod: true for the preview just saved, and
    /// only the first time (reopening the chat doesn't nod again).
    func takeNod(for proposalID: String) -> Bool {
        guard nodDue == proposalID else { return false }
        nodDue = nil
        return true
    }

    /// A note that goes with the next question of this chat (sent as an `<app_note>`, never shown in the
    /// chat): where the person came from – "Explain with Nina" sends the patterns along this way.
    func attach(note: String) {
        guard !note.isEmpty, !isRunning, !chat.pendingNotes.contains(note) else { return }
        chat.pendingNotes.append(note)
    }

    /// Not now: nothing is saved.
    func decline(_ proposalID: String) {
        guard var proposal = chat.proposal(proposalID), proposal.state == .pending else { return }
        proposal.state = .declined
        chat.store(proposal)
        chat.pendingNotes.append(AIAssistant.declinedText)
        revision += 1
        save()
    }

    private func undone(_ proposalID: String, chatID: UUID) {
        if nodDue == proposalID { nodDue = nil }
        if lastSaved == proposalID { lastSaved = nil }
        if chat.id == chatID, var proposal = chat.proposal(proposalID) {
            proposal.state = .undone
            chat.store(proposal)
            chat.pendingNotes.append(AIAssistant.undoneText)
            save()
        } else if var other = files.chat(chatID), var proposal = other.proposal(proposalID) {
            proposal.state = .undone
            other.store(proposal)
            other.pendingNotes.append(AIAssistant.undoneText)
            files.save(other)
        }
    }
}
