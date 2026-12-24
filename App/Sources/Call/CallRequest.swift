#if os(iOS)
import SwiftUI
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): the check-in's AI step – one request per turn, like
// Log Food's quick log (NinaCore `AIQuickLog`) with a check-in's larger limits (`Limits.call`:
// a whole day in one go) and the entry point `.call(day:)`, which tells Nina the words were spoken
// and may be misheard. Her answer is checked like a typed one and becomes a review
// (`QuickLog.review(answer:…)`, package A): nothing is added until the person says yes or taps Add.
// What goes out is the text of what was said – never the sound. The App Log gets counts only.

@MainActor
final class CallRequest {
    enum Outcome {
        /// Nina's suggestion, waiting as a review job (`QuickLog`).
        case review(UUID, LogReview)
        case noFood
        case problem(CallFlow.Problem)
    }

    private var task: Task<Void, Never>?
    private var conversation: AIConversation?
    private var gaveUp = false

    /// Whether Nina can work out meals here: "Use AI in Nina" on and AI set up on this device
    /// (the demo always; never the tour's practice page).
    static func canWorkOutMeals(_ app: AppModel) -> Bool {
        guard !app.isSandbox else { return false }
        if app.launch.isDemo { return true }
        return app.settings.synced.aiEnabled && AskNina.live.canSend
    }

    /// The request for `words`: today's check-in, every spoken line for Nina.
    static func request(_ words: String, app: AppModel) -> QuickLogRequest {
        let today = app.today
        let entry = LogEntryPoint.call(day: today)
        let lines = AIQuickLog.spokenLines(words, today: today, meals: app.settings.meals, calendar: app.store.calendar)
        return QuickLogRequest(text: words, reading: OmniText.Reading(food: words), entry: entry,
                               target: app.logTarget(for: entry), status: .eaten, found: [],
                               missing: lines.isEmpty ? [words] : lines)
    }

    /// Sends `words`; `slow` after the soft limit, `done` once with the outcome (not after `cancel`).
    func start(_ words: String, app: AppModel, slow: @escaping () -> Void, done: @escaping (Outcome) -> Void) {
        cancel()
        gaveUp = false
        let request = Self.request(words, app: app)
        // The demo and the tour's practice page never send: Nina's made-up answer.
        if app.launch.isDemo || app.isSandbox {
            task = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                await app.library.ready()
                guard !Task.isCancelled, self != nil else { return }
                done(Self.demoOutcome(request, app: app))
            }
            return
        }
        task = Task { [weak self] in
            guard let self else { return }
            let outcome = await self.run(request, app: app, slow: slow)
            guard !Task.isCancelled, let outcome else { return }
            done(outcome)
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        if let conversation {
            Task { await conversation.cancel() }
        }
        conversation = nil
    }

    // MARK: Running

    private func run(_ request: QuickLogRequest, app: AppModel, slow: @escaping () -> Void) async -> Outcome? {
        await app.library.ready()
        guard !Task.isCancelled else { return nil }
        let limits = AIQuickLog.Limits.for(request.entry)
        let candidates = Self.candidates(for: request.missing, limits: limits, app: app)
        let service = AskNina.live.service
        var settings: AIConversationSettings
        let conversation: AIConversation
        do {
            settings = try service.conversationSettings(system: AIQuickLog.system)
            conversation = try service.makeConversation(system: AIQuickLog.system)
        } catch {
            return .problem(Self.problem(.from(error as? AIError ?? .noModel)))
        }
        settings.effort = AIQuickLog.effort
        settings.thinkingDisplay = nil
        settings.maxTokens = limits.maxTokens
        settings = settings.adapted(to: service.selectedModel)
        self.conversation = conversation
        await conversation.update(from: settings)
        let text = AIQuickLog.request(QuickLog.facts(request, candidates: candidates, app: app), calendar: app.store.calendar)
        AppLog.notice("Check-in: asking Nina (\(request.missing.count) lines, \(candidates.count) candidate sets)", category: "call")
        let slowTimer = Task {
            try? await Task.sleep(for: limits.softLimit)
            guard !Task.isCancelled else { return }
            slow()
        }
        let limitTimer = Task { [weak self] in
            try? await Task.sleep(for: limits.giveUpAfter)
            guard !Task.isCancelled else { return }
            self?.gaveUp = true
            await conversation.cancel()
        }
        var answer = ""
        var partial = ""
        var ending = AITurnEnding.cancelled
        for await event in conversation.send(text) {
            switch event {
            case .textDelta(let delta):
                partial += delta
            case .retrying(_, _, let discardPartial):
                if discardPartial { partial = "" }
            case .messageAdded(let message) where message.role == .assistant:
                answer += message.text
            case .finished(let result):
                ending = result.ending
            default:
                break
            }
        }
        slowTimer.cancel()
        limitTimer.cancel()
        self.conversation = nil
        guard !Task.isCancelled else { return nil }
        if gaveUp { return .problem(.timedOut) }
        switch ending {
        case .completed, .cutOff:
            break
        case .failed(let error):
            service.handle(error)
            return .problem(Self.problem(.from(error)))
        case .refused:
            return .problem(Self.problem(.from(.refused)))
        case .contextFull:
            return .problem(Self.problem(.from(.contextTooLong)))
        case .toolLimit:
            return .problem(.couldntWorkOut)
        case .cancelled:
            return nil
        }
        return Self.outcome(answer.isEmpty ? partial : answer, request: request, app: app)
    }

    /// The answer, checked and made into a waiting review (shown in the check-in, never opened
    /// over it).
    static func outcome(_ answer: String, request: QuickLogRequest, app: AppModel) -> Outcome {
        let id = UUID()
        switch QuickLog.review(answer: answer, id: id, request: request, origin: .call, app: app) {
        case .problem(let problem):
            AppLog.notice("Check-in: no suggestion (\(problem.canTryAgain ? "can try again" : "final"))", category: "call")
            switch problem {
            case .notFood, .nothingToLog: return .noFood
            default: return .problem(Self.problem(problem))
            }
        case .review(let review):
            let quickLog = QuickLog.current(app)
            let jobID = quickLog.offer(review, request: request, opensNow: false, app: app)
            quickLog.markSeen(jobID)
            return .review(jobID, quickLog.review(for: jobID) ?? review)
        }
    }

    /// Log Food's problems in the check-in's words.
    static func problem(_ problem: QuickLogProblem) -> CallFlow.Problem {
        switch problem {
        case .offline: .offline
        case .timedOut: .timedOut
        case .keyRejected: .keyRejected
        case .busy: .busy
        case .saveFailed: .saveFailed
        case .unreadable, .notFood, .nothingToLog, .interrupted, .other: .couldntWorkOut
        }
    }

    // MARK: Candidates

    /// The library's closest foods for each spoken line, within the check-in's budget: every line
    /// gets its share (`AIQuickLog.candidateBudget`), so the last meals of a long day get some too.
    /// The whole line first, then each word of 4 letters or more and a German compound's end.
    static func candidates(for lines: [String], limits: AIQuickLog.Limits, app: AppModel) -> [AIQuickLog.CandidateSet] {
        let language = app.settings.language
        let library = app.library
        let budgets = AIQuickLog.candidateBudget(lines: lines.count, limits: limits)
        var sets: [AIQuickLog.CandidateSet] = []
        for (index, line) in lines.enumerated() {
            let budget = index < budgets.count ? budgets[index] : 0
            var picked: [FoodRecord] = []
            var seen = Set<FoodRef>()
            var searches: [(text: String, limit: Int)] = [(line, 5)]
            for word in line.split(whereSeparator: { !$0.isLetter }).map(String.init) where word.count >= 4 {
                searches.append((word, 3))
                if let tail = library.compoundTail(word.lowercased()) { searches.append((tail, 3)) }
            }
            for search in searches where picked.count < budget {
                for record in library.search(search.text, limit: search.limit) where picked.count < budget {
                    guard seen.insert(record.ref).inserted else { continue }
                    picked.append(record)
                }
            }
            let matches = picked.map { AIAssistant.FoodMatch(record: $0, kind: NinaToolbox.kind(of: $0, app: app)) }
            var names: [String: String] = [:]
            for record in picked where names[record.ref.rawValue] == nil {
                names[record.ref.rawValue] = record.displayName(language)
            }
            sets.append(AIQuickLog.CandidateSet(line: line, json: AIAssistant.candidateJSON(matches, language: language), names: names))
        }
        return sets
    }

    // MARK: The demo

    /// The demo's (and the practice page's) made-up answer, never sent: today's dinner and a snack.
    static func demoOutcome(_ request: QuickLogRequest, app: AppModel) -> Outcome {
        outcome(AIQuickLog.demoCallAnswer(day: app.today, meals: app.settings.meals), request: request, app: app)
    }
}
#endif
