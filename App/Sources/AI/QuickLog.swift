import SwiftUI
import Observation
import BinisoftKit
import NinaCore

// Nina quick log (round 9, docs/AI.md → "Log Food: foods Nina doesn't know"): Log Food's send
// hands what the library doesn't know to Nina – one request, no tools, one JSON answer (NinaCore
// `AIQuickLog`) – and saves the checked answer at once, together with the lines the app found
// itself: one batch (`AskNinaApply` `.quickLog`), one report, one Undo (the toast and Today's ⋯).
//
// - When: `isReady` – "Use AI in Nina" and "Let Nina add foods it can't find" on, a key, the
//   consent and a model on this device. Never on the watch, never from Siri or a reminder (they
//   stay local), never from the tour's practice page.
// - Jobs: one runs at a time, up to two wait (first in, first out); the same text for the same day
//   and meal within 10 s is sent once. Closing the sheet or leaving the app cancels nothing: the
//   answer is saved once when it arrives, then the toast, the meal's row and the bar's "Show".
// - Persistence: running and waiting jobs (text, day, meal, status) wait in UserDefaults
//   `nina.quicklog.jobs` on this device until they end; a leftover comes back at the next launch
//   as "Nina was interrupted" with Try Again – never sent again on its own. Reports stay in
//   memory until dismissed or 2 hours old.
// - The demo (`QuickLog.demo`, screenshots) never sends: a send shows `AIQuickLog.demoAnswer` as a
//   report without saving it; `seedDemo` fills `-DemoScreen quicklog` / `quicklog-error`.
// - Round 10, review before adding (`SyncedSettings.aiReview`, on by default; QuickLog+Review.swift):
//   the checked answer isn't saved on arrival – it waits as `.review` (NinaCore `LogReview`, kept in
//   `nina.quicklog.jobs` on this device) until Add, Cancel or a day later. The review opens by
//   itself where it was sent from; else the meal's row and the bar offer Review. Off: saved at once
//   (round 9).

/// What Log Food hands to Nina: the text as typed, how it was read, where it goes, and the lines
/// the app found itself (logged exactly as the Understood card showed them).
struct QuickLogRequest: Equatable {
    /// As typed.
    var text: String
    var reading: OmniText.Reading
    var entry: LogEntryPoint
    var target: LogTarget
    var status: EntryStatus
    /// Resolved and strong lines, logged exactly as shown.
    var found: [QuickMatch]
    /// The line texts Nina has to find or make (the whole food text for plain text).
    var missing: [String]

    static func == (lhs: QuickLogRequest, rhs: QuickLogRequest) -> Bool {
        lhs.text == rhs.text && lhs.reading == rhs.reading && lhs.entry == rhs.entry && lhs.target == rhs.target
            && lhs.status == rhs.status && lhs.found.map(\.id) == rhs.found.map(\.id) && lhs.missing == rhs.missing
    }

    /// The duplicate guard's key: the text with case, accents and spaces folded, the day and the meal.
    var sameKey: String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return "\(target.day.rawValue)|\(target.meal)|\(folded)"
    }
}

/// What is missing before quick log can send (Log Food's quiet setup row).
enum QuickLogSetup: Equatable {
    case key, consent, model
}

enum QuickLogSendResult: Equatable {
    case started(UUID)
    case queued(UUID)
    /// The same text for the same day and meal went out less than 10 s ago.
    case duplicate
    /// One running and two waiting already: the text stays in the field.
    case busy
    case notReady
}

/// One quick log: waiting, working (names stream in), done (its report), failed (why, with Try
/// Again / Edit), or undone.
struct QuickLogJob: Identifiable, Equatable {
    enum State: Equatable {
        case waiting
        case working(names: [String], slow: Bool)
        case done(AIQuickLog.Report)
        case failed(QuickLogProblem)
        case undone
        /// Round 10: Nina's checked suggestion waits for the person's Add (`QuickLog.review(for:)`,
        /// `LogReviewSheet`); nothing is saved yet.
        case review
    }

    let id: UUID
    let request: QuickLogRequest
    let startedAt: Date
    var state: State
    var seen: Bool
    /// When it was done or failed: the bar's "Show" line lasts 2 minutes, the row 2 hours.
    var finishedAt: Date? = nil
    /// Round 10: the tab or page it was sent from (`QuickLog.place`) – the review opens by itself
    /// only there.
    var sentFrom: String = ""

    /// Waiting or working.
    var isActive: Bool {
        switch state {
        case .waiting, .working: true
        default: false
        }
    }

    var isWorking: Bool {
        if case .working = state { return true }
        return false
    }

    var report: AIQuickLog.Report? {
        if case .done(let report) = state { return report }
        return nil
    }

    var problem: QuickLogProblem? {
        if case .failed(let problem) = state { return problem }
        return nil
    }

    /// Waiting for the person's Add (round 10).
    var isReview: Bool { state == .review }
}

/// Why a quick log didn't log anything – the row's text and its buttons. The text the person
/// typed is never lost: Edit puts it back into Log Food, Try Again sends it again.
enum QuickLogProblem: Equatable {
    case offline, timedOut, keyRejected, busy, unreadable, notFood(String), nothingToLog([String]), saveFailed, interrupted
    case other(String)

    var text: String {
        switch self {
        case .offline: "Couldn't reach Nina – no connection"
        case .timedOut: "Nina took too long"
        case .keyRejected: "Nina's key was rejected or has no credit left"
        case .busy: "Nina is busy right now"
        case .unreadable: "Nina's answer didn't fit"
        case .notFood(let note):
            note.isEmpty ? "Nina found no food in this" : "Nina found no food in this – \(note)"
        case .nothingToLog(let notes):
            notes.isEmpty ? "Nothing to log" : "Nothing to log – " + notes.prefix(2).joined(separator: " ")
        case .saveFailed: "Couldn't save – nothing was added"
        case .interrupted: "Nina was interrupted"
        case .other(let text): text
        }
    }

    var canTryAgain: Bool {
        switch self {
        case .offline, .timedOut, .busy, .unreadable, .saveFailed, .interrupted, .other: true
        case .keyRejected, .notFood, .nothingToLog: false
        }
    }

    /// Settings → AI fixes it (the key, the credit).
    var opensSettings: Bool { self == .keyRejected }

    /// "Open in Ask Nina": the chat can sort it out.
    var opensChat: Bool {
        switch self {
        case .unreadable, .notFood: true
        default: false
        }
    }

    /// "Edit" puts the text back into Log Food.
    var canEdit: Bool {
        switch self {
        case .unreadable, .saveFailed: false
        default: true
        }
    }

    /// For the App Log: the case only, never what was typed.
    var logName: String {
        switch self {
        case .offline: "offline"
        case .timedOut: "timed out"
        case .keyRejected: "key rejected"
        case .busy: "busy"
        case .unreadable: "unreadable answer"
        case .notFood: "not food"
        case .nothingToLog: "nothing to log"
        case .saveFailed: "save failed"
        case .interrupted: "interrupted"
        case .other: "other"
        }
    }

    /// The row for an error from the kit.
    static func from(_ error: AIError) -> QuickLogProblem {
        switch error {
        case .offline, .connectionLost, .transport: .offline
        case .timedOut: .timedOut
        case .invalidKey, .noCredit, .spendLimitReached, .permissionDenied: .keyRejected
        case .rateLimited, .overloaded, .server, .busy: .busy
        case .badRequest, .badResponse: .unreadable
        case .noKey, .noConsent, .noModel, .badModel: .other("Set up Ask Nina in Settings → AI")
        case .refused: .other("Nina can't help with this one")
        case .requestTooLarge, .contextTooLong: .other("That was too much at once – try a shorter text")
        }
    }
}

/// The quick logs of this device: the queue, the running request, the reports.
@MainActor
@Observable
final class QuickLog {
    /// This device's quick logs.
    static let live = QuickLog(demo: false)
    /// The demo and the tour's practice page: never sends, saves nothing on a send.
    static let demo = QuickLog(demo: true)

    /// The demo's (screenshots, the tour's practice page) or this device's.
    static func current(_ app: AppModel) -> QuickLog {
        app.launch.isDemo || app.isSandbox ? demo : live
    }

    /// Running and waiting jobs, this device only, until they end.
    static let defaultsKey = "nina.quicklog.jobs"
    /// The same text for the same day and meal within this time is sent once.
    static let duplicateWindow: TimeInterval = 10
    /// Jobs that may wait behind the running one.
    static let maxWaiting = 2
    /// The bar's "✦ … · Show" line lasts this long after a job ends.
    static let unseenFor: TimeInterval = 120
    /// A report or a failed row stays this long (or until dismissed).
    static let keptFor: TimeInterval = 2 * 3600
    /// Streamed names are read again at most this often.
    static let namesEvery: TimeInterval = 0.15
    /// A job left over from a launch longer ago than this isn't shown again.
    static let restoreWithin: TimeInterval = 24 * 3600
    static let stoppedText = "Stopped – nothing was added"

    /// Nina may log for Log Food now: "Use AI in Nina" and "Let Nina add foods it can't find" on,
    /// not the tour's practice page, and a key, the consent and a model on this device (the demo
    /// always – except `-DemoScreen add-notfound`, which shows Log Food without AI).
    static func isReady(_ app: AppModel) -> Bool {
        let synced = app.settings.synced
        guard synced.aiEnabled, synced.aiQuickLog, !app.isSandbox else { return false }
        if app.launch.isDemo { return app.launch.screen != "add-notfound" }
        return AskNina.live.canSend
    }

    /// AI and quick log are on but Ask Nina isn't set up on this device: what is missing (Log
    /// Food's quiet row "Set up Ask Nina in Settings → AI…"). Nil in the demo and the practice page.
    static func setupNeeded(_ app: AppModel) -> QuickLogSetup? {
        guard !app.launch.isDemo, !app.isSandbox else { return nil }
        let synced = app.settings.synced
        guard synced.aiEnabled, synced.aiQuickLog else { return nil }
        switch AskNina.live.service.readiness {
        case .ready: return nil
        case .needsKey: return .key
        case .needsConsent: return .consent
        case .needsModel: return .model
        }
    }

    let isDemo: Bool
    private(set) var jobs: [QuickLogJob] = []
    /// Report rows taken out with Remove (job id | row id): hidden from the report.
    private(set) var removed: Set<String> = []

    @ObservationIgnored weak var app: AppModel?
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var conversations: [UUID: AIConversation] = [:]
    /// What each done job saved (Remove, Check ›); its Undo holds its own copy.
    @ObservationIgnored private var saved: [UUID: AskNinaApply.Applied] = [:]
    /// The new foods each done job made, in order (Check › opens the first).
    @ObservationIgnored private var newFoods: [UUID: [String]] = [:]
    /// Round 10: the reviews waiting for Add, by job (changed through QuickLog+Review.swift).
    var reviews: [UUID: LogReview] = [:]
    /// A photo's small picture for its review's header – in memory only, never kept.
    var thumbnails: [UUID: Data] = [:]
    /// Jobs whose 25 s ran out (their cancel reads as "took too long").
    @ObservationIgnored private var gaveUp: Set<UUID> = []
    @ObservationIgnored private var restored = false

    init(demo: Bool) {
        isDemo = demo
    }

    // MARK: State

    /// The job Nina is working on.
    var running: QuickLogJob? {
        jobs.first(where: \.isWorking)
    }

    /// The latest job that ended and wasn't seen yet (at most 2 minutes ago): the bar's "Show".
    var unseen: QuickLogJob? {
        let now = Date()
        return jobs.last { job in
            guard !job.seen, let finished = job.finishedAt, now.timeIntervalSince(finished) < Self.unseenFor else { return false }
            return job.report != nil || job.problem != nil || job.isReview
        }
    }

    /// The jobs a meal card shows: running, waiting, and those that ended in the last 2 hours.
    func jobs(day: DayKey, meal: String) -> [QuickLogJob] {
        let now = Date()
        return jobs.filter { job in
            guard job.request.target.day == day, job.request.target.meal == meal else { return false }
            if job.state == .undone { return false }
            guard let finished = job.finishedAt else { return true }
            return now.timeIntervalSince(finished) < Self.kept(job.state)
        }
    }

    /// How long a finished job's row stays: a waiting review a day (`LogReview.keptFor`), the
    /// rest 2 hours.
    static func kept(_ state: QuickLogJob.State) -> TimeInterval {
        state == .review ? LogReview.keptFor : keptFor
    }

    func job(_ id: UUID) -> QuickLogJob? {
        jobs.first { $0.id == id }
    }

    /// A report row the person took out with Remove.
    func isRemoved(_ row: AIQuickLog.Report.Row, of id: UUID) -> Bool {
        removed.contains(Self.removedKey(id, row))
    }

    // MARK: Sending

    /// Queues a quick log: started at once, or after the running one (up to two wait).
    @discardableResult
    func send(_ request: QuickLogRequest, app: AppModel) -> QuickLogSendResult {
        guard Self.isReady(app) else { return .notReady }
        self.app = app
        prune()
        let now = Date()
        let key = request.sameKey
        if jobs.contains(where: { job in
            job.request.sameKey == key && now.timeIntervalSince(job.startedAt) < Self.duplicateWindow
                && (job.isActive || job.report != nil || job.isReview)
        }) {
            return .duplicate
        }
        let isBusy = running != nil
        let waiting = jobs.filter { $0.state == .waiting }.count
        if isBusy, waiting >= Self.maxWaiting { return .busy }
        var job = QuickLogJob(id: UUID(), request: request, startedAt: now, state: .waiting, seen: false)
        job.sentFrom = Self.place(app)
        jobs.append(job)
        persist()
        if isBusy { return .queued(job.id) }
        start(job.id, app: app)
        return .started(job.id)
    }

    /// Stop: nothing is saved; the text stays in the row (Try Again, Edit).
    func stop(_ id: UUID) {
        guard let index = index(of: id), jobs[index].isActive else { return }
        let wasWorking = jobs[index].isWorking
        tasks.removeValue(forKey: id)?.cancel()
        if let conversation = conversations.removeValue(forKey: id) {
            Task { await conversation.cancel() }
        }
        jobs[index].state = .failed(.other(Self.stoppedText))
        jobs[index].finishedAt = Date()
        jobs[index].seen = true
        persist()
        AppLog.notice("Ask Nina: quick log stopped", category: "ai")
        if wasWorking { startNext() }
    }

    /// Try Again: the same text, day and meal once more (a new job in the queue).
    func retry(_ id: UUID, app: AppModel) {
        guard let failed = job(id), failed.problem != nil else { return }
        self.app = app
        guard Self.isReady(app) else {
            app.toasts.show("Set up Ask Nina in Settings → AI first", symbol: "sparkles")
            return
        }
        switch send(failed.request, app: app) {
        case .started, .queued:
            jobs.removeAll { $0.id == id }
        case .duplicate:
            app.toasts.show("Already sent to Nina", symbol: "sparkles")
        case .busy:
            app.toasts.show("Nina is still busy – try again in a moment", symbol: "hourglass")
        case .notReady:
            app.toasts.show("Set up Ask Nina in Settings → AI first", symbol: "sparkles")
        }
    }

    /// × on a report or a failed row (a running one is stopped first).
    func dismiss(_ id: UUID) {
        if job(id)?.isActive == true { stop(id) }
        jobs.removeAll { $0.id == id }
        saved[id] = nil
        newFoods[id] = nil
        reviews[id] = nil
        thumbnails[id] = nil
        removed = removed.filter { !$0.hasPrefix(id.uuidString) }
        persist()
    }

    func markSeen(_ id: UUID) {
        guard let index = index(of: id), !jobs[index].seen else { return }
        jobs[index].seen = true
    }

    /// The report's Undo ran (the toast or Today's ⋯): everything it saved is gone.
    func markUndone(_ id: UUID) {
        saved[id] = nil
        newFoods[id] = nil
        guard let index = index(of: id) else { return }
        jobs[index].state = .undone
        jobs[index].seen = true
    }

    // MARK: Report rows

    /// Remove on a repeat row ("Already at Lunch – kept both"): that entry (a saved meal: all its
    /// foods) goes to the trash, with Undo.
    func remove(_ row: AIQuickLog.Report.Row, of id: UUID, app: AppModel) {
        guard let entryID = row.entryID, let entries = saved[id]?.entries,
              let entry = entries.first(where: { $0.uuid.uuidString == entryID }) else { return }
        var targets = [entry]
        if SavedMealUse.mealRef(groupID: entry.groupID) != nil {
            targets = entries.filter { $0.groupID == entry.groupID }
        }
        let key = Self.removedKey(id, row)
        removed.insert(key)
        let change = app.store.trashEntries(targets)
        app.undoable("Removed \u{201C}\(row.title)\u{201D}", symbol: "trash.fill") { [weak self, weak app] in
            app?.store.undo(change)
            self?.removed.remove(key)
        }
    }

    /// The first food the job made, for Check ›.
    func firstNewFood(of id: UUID, app: AppModel) -> FoodRecord? {
        guard let foodID = newFoods[id]?.first else { return nil }
        if let food = saved[id]?.foods.first(where: { $0.record.ref.rawValue == foodID }) { return food.record }
        return app.library.record(FoodRef(foodID))
    }

    /// Whether a report row is a food the job made (its tag gets the accent).
    func isNewFood(_ row: AIQuickLog.Report.Row, of id: UUID) -> Bool {
        guard let foodID = row.foodID else { return false }
        return newFoods[id]?.contains(foodID) == true
    }

    // MARK: Review (round 10, QuickLog+Review.swift)

    /// A checked answer waits for the person's Add instead of being saved.
    func hold(_ id: UUID, review: LogReview, app: AppModel) {
        guard job(id)?.isWorking == true else { return }
        reviews[id] = review
        complete(id, state: .review)
        AppLog.notice("Ask Nina: quick log waits for review (\(review.items.count) items)", category: "ai")
        AccessibilityNotification.Announcement("Nina's suggestion is ready to check").post()
        openIfStillThere(id, app: app)
    }

    /// A review from elsewhere (a meal photo, a check-in) as a job of its own, waiting for Add.
    func insertReview(_ job: QuickLogJob, review: LogReview) {
        jobs.removeAll { $0.id == job.id }
        reviews[job.id] = review
        jobs.append(job)
        persist()
        scheduleExpiry(job.id, state: .review, finishedAt: job.finishedAt ?? Date())
    }

    /// A review's Add went through: the job becomes its report, on the meal it went to (`request`),
    /// with Remove, Check › and the Undo of a quick log.
    func added(_ id: UUID, request: QuickLogRequest, result: AskNinaApply.Applied, report: AIQuickLog.Report) {
        guard let index = index(of: id) else { return }
        reviews[id] = nil
        thumbnails[id] = nil
        PhotoLogFiles.remove(id)
        saved[id] = result
        newFoods[id] = result.logged.filter { $0.kind == .new }.compactMap(\.foodID)
        let old = jobs[index]
        var job = QuickLogJob(id: id, request: request, startedAt: old.startedAt, state: .done(report), seen: true, finishedAt: Date())
        job.sentFrom = old.sentFrom
        jobs[index] = job
        persist()
        scheduleExpiry(id, state: job.state)
    }

    /// Takes a waiting review out (Cancel, an Undo of Add puts one back): the job and its review.
    func dropReview(_ id: UUID) -> (job: QuickLogJob, review: LogReview)? {
        guard let job = job(id), let review = reviews[id] else { return nil }
        jobs.removeAll { $0.id == id }
        reviews[id] = nil
        saved[id] = nil
        newFoods[id] = nil
        persist()
        return (job, review)
    }

    /// Puts a review back as it was (Cancel's Undo, Add's Undo): it waits again.
    func putBack(_ job: QuickLogJob, review: LogReview) {
        var waiting = job
        waiting.state = .review
        waiting.seen = true
        if waiting.finishedAt == nil { waiting.finishedAt = Date() }
        jobs.removeAll { $0.id == job.id }
        saved[job.id] = nil
        newFoods[job.id] = nil
        reviews[job.id] = review
        jobs.append(waiting)
        persist()
    }

    // MARK: Launch

    /// At launch, after the store loaded: jobs a closed app left behind come back as "Nina was
    /// interrupted" rows (Try Again, Edit). They are never sent again on their own.
    func restorePending(app: AppModel) {
        guard !isDemo, !restored else { return }
        restored = true
        self.app = app
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: Self.defaultsKey) else { return }
        defaults.removeObject(forKey: Self.defaultsKey)
        guard let pending = try? JSONDecoder().decode([Pending].self, from: data) else { return }
        let now = Date()
        var reviewsBack = 0
        for item in pending where job(item.id) == nil {
            guard let day = DayKey(item.day) else { continue }
            let request = Self.request(text: item.text, day: day, meal: item.meal,
                                       status: EntryStatus(rawValue: item.status) ?? .eaten, app: app)
            // Round 10: a review that was waiting for Add waits again (until a day after it came).
            if let review = item.review, let finished = item.finishedAt, now.timeIntervalSince(finished) < LogReview.keptFor {
                reviews[item.id] = review
                jobs.append(QuickLogJob(id: item.id, request: request, startedAt: item.startedAt, state: .review,
                                        seen: true, finishedAt: finished))
                scheduleExpiry(item.id, state: .review, finishedAt: finished)
                reviewsBack += 1
                continue
            }
            guard item.review == nil, now.timeIntervalSince(item.startedAt) < Self.restoreWithin else { continue }
            jobs.append(QuickLogJob(id: item.id, request: request, startedAt: item.startedAt, state: .failed(.interrupted),
                                    seen: false, finishedAt: now))
        }
        if jobs.count > reviewsBack {
            AppLog.notice("Ask Nina: \(jobs.count - reviewsBack) quick log(s) were interrupted", category: "ai")
        }
        if reviewsBack > 0 {
            AppLog.notice("Ask Nina: \(reviewsBack) review(s) still waiting", category: "ai")
            persist()
        }
    }

    /// A request rebuilt from its text, day and meal (an interrupted job, the demo): everything in
    /// the text goes to Nina, line by line.
    static func request(text: String, day: DayKey, meal: String, status: EntryStatus, app: AppModel) -> QuickLogRequest {
        var reading = OmniText.read(text, today: app.today, meals: app.settings.meals, calendar: app.store.calendar)
        // The day and meal are known by now; words like "heute" meant the day it was typed.
        reading.day = nil
        reading.dayWord = nil
        let food = reading.food.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? text : reading.food
        let lines = FoodLibrary.looksLikeQuickAdd(food)
            ? app.library.quickMatches(food).map(\.item.original).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            : []
        return QuickLogRequest(text: text, reading: reading, entry: .meal(day: day, meal: meal),
                               target: LogTarget(day: day, meal: meal, daySource: .picked, mealSource: .picked),
                               status: status, found: [], missing: lines.isEmpty ? [food] : lines)
    }

    // MARK: Running

    private func start(_ id: UUID, app: AppModel) {
        guard let index = index(of: id) else { return }
        jobs[index].state = .working(names: [], slow: false)
        let request = jobs[index].request
        let demo = isDemo
        tasks[id] = Task { [weak self] in
            if demo {
                await self?.runDemo(id, request: request, app: app)
            } else {
                await self?.run(id, request: request, app: app)
            }
        }
    }

    /// One round trip (the `AIDayNotes.write` pattern): the library's candidates, the request, the
    /// streamed answer; "Still working…" after 12 s, given up after 25 s.
    private func run(_ id: UUID, request: QuickLogRequest, app: AppModel) async {
        await app.library.ready()
        guard job(id)?.isWorking == true else { return }
        let candidates = NinaToolbox.quickLogCandidates(for: request.missing, app: app)
        let service = AskNina.live.service
        var settings: AIConversationSettings
        let conversation: AIConversation
        do {
            settings = try service.conversationSettings(system: AIQuickLog.system)
            conversation = try service.makeConversation(system: AIQuickLog.system)
        } catch {
            fail(id, .from(error as? AIError ?? .noModel))
            return
        }
        settings.effort = AIQuickLog.effort
        settings.thinkingDisplay = nil
        settings.maxTokens = AIQuickLog.maxTokens
        settings = settings.adapted(to: service.selectedModel)
        conversations[id] = conversation
        await conversation.update(from: settings)
        let text = AIQuickLog.request(Self.facts(request, candidates: candidates, app: app), calendar: app.store.calendar)
        AppLog.notice("Ask Nina: quick log (\(request.found.count) found, \(request.missing.count) for Nina)", category: "ai")
        let slow = Task { [weak self] in
            try? await Task.sleep(for: AIQuickLog.softLimit)
            guard !Task.isCancelled else { return }
            self?.markSlow(id)
        }
        let limit = Task { [weak self] in
            try? await Task.sleep(for: AIQuickLog.giveUpAfter)
            guard !Task.isCancelled else { return }
            self?.gaveUp.insert(id)
            await conversation.cancel()
        }
        var answer = ""
        var partial = ""
        var ending = AITurnEnding.cancelled
        var namesRead = Date.distantPast
        for await event in conversation.send(text) {
            switch event {
            case .textDelta(let delta):
                partial += delta
                let now = Date()
                if now.timeIntervalSince(namesRead) >= Self.namesEvery {
                    namesRead = now
                    showNames(id, AIQuickLog.streamedNames(partial, candidates: candidates))
                }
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
        slow.cancel()
        limit.cancel()
        conversations[id] = nil
        finish(id, request: request, answer: answer.isEmpty ? partial : answer, ending: ending, app: app)
    }

    private func finish(_ id: UUID, request: QuickLogRequest, answer: String, ending: AITurnEnding, app: AppModel) {
        tasks[id] = nil
        // Stopped meanwhile: its row says so already.
        guard job(id)?.isWorking == true else { return }
        if gaveUp.remove(id) != nil {
            fail(id, .timedOut)
            return
        }
        switch ending {
        case .completed, .cutOff:
            break
        case .failed(let error):
            AskNina.live.service.handle(error)
            fail(id, .from(error))
            return
        case .refused:
            fail(id, .from(.refused))
            return
        case .contextFull:
            fail(id, .from(.contextTooLong))
            return
        case .toolLimit:
            fail(id, .unreadable)
            return
        case .cancelled:
            fail(id, .other(Self.stoppedText))
            return
        }
        switch Self.check(answer, id: id, request: request, app: app) {
        case .problem(let problem):
            fail(id, problem)
        case .save(let outcome):
            // Round 10: shown first, saved with Add (QuickLog+Review.swift); off: saved at once.
            if Self.reviewsFirst(app) {
                let review = Self.review(id: id, request: request, checked: outcome, app: app)
                // Nothing in it to add (as round 9's "Nothing to log"): never an empty review.
                guard !review.isEmpty else {
                    fail(id, .nothingToLog(outcome.leftOut))
                    return
                }
                hold(id, review: review, app: app)
            } else {
                save(id, request: request, proposal: outcome.proposal, leftOut: outcome.leftOut, note: outcome.note, app: app)
            }
        }
    }

    /// The answer, read and checked: what to save (nil = only the found lines), what was left out
    /// and Nina's note – or why nothing can be logged.
    struct Checked {
        var proposal: AIProposal?
        var leftOut: [String]
        var note: String
    }

    enum CheckResult {
        case save(Checked)
        case problem(QuickLogProblem)
    }

    static func check(_ answer: String, id: UUID, request: QuickLogRequest, app: AppModel) -> CheckResult {
        switch AIQuickLog.parse(answer) {
        case .invalid:
            return .problem(.unreadable)
        case .notFood(let note):
            // Only the found lines are left to log.
            guard !request.found.isEmpty else { return .problem(.notFood(note)) }
            return .save(Checked(proposal: nil, leftOut: [], note: note))
        case .proposal(let input):
            let target = request.target
            // A check-in's limits are larger (C2: `AIQuickLog.Limits.call`, a whole day at once).
            let checked = AIQuickLog.checked(input, found: foundLines(request, app: app), targetDay: target.day,
                                             targetMeal: target.meal, status: request.status,
                                             limits: AIQuickLog.Limits.for(request.entry))
            let outcome = AIAssistant.preview(checked.input, id: id.uuidString, world: NinaToolbox.proposalWorld(checked.input, app: app),
                                              calendar: app.store.calendar, repeats: .allowed)
            let notes = checked.notes + outcome.notes
            guard outcome.proposal != nil || !request.found.isEmpty else { return .problem(.nothingToLog(notes)) }
            return .save(Checked(proposal: outcome.proposal, leftOut: notes, note: outcome.proposal?.note ?? checked.input.note))
        }
    }

    /// Saves the found lines and Nina's in one batch, with one report and one Undo.
    private func save(_ id: UUID, request: QuickLogRequest, proposal: AIProposal?, leftOut: [String], note: String, app: AppModel) {
        let target = request.target
        // A typed time ("um 19:30") is the found lines' time too (Nina's lines carry their own).
        let time = target.minutes.map { target.day.date(minutes: $0, dayStartHour: app.settings.dayStartHour, calendar: app.store.calendar) }
        let mode = AskNinaApply.Mode.quickLog(QuickLogApply(found: request.found, day: target.day, meal: target.meal,
                                                            status: request.status, time: time))
        let result = AskNinaApply.apply(proposal ?? AIProposal(id: id.uuidString), app: app, mode: mode)
        guard result.isSaved else {
            // Nothing stays half-added.
            AskNinaApply.undo(result, app: app)
            fail(id, .saveFailed)
            return
        }
        guard !result.logged.isEmpty else {
            AskNinaApply.undo(result, app: app)
            fail(id, .nothingToLog(leftOut + result.skipped))
            return
        }
        let report = Self.report(result.logged, leftOut: leftOut + result.skipped, note: note, request: request, app: app)
        saved[id] = result
        newFoods[id] = result.logged.filter { $0.kind == .new }.compactMap(\.foodID)
        complete(id, state: .done(report))
        AccessibilityNotification.Announcement(report.headline).post()
        app.undoable(report.headline, symbol: "sparkles") { [weak self, weak app] in
            guard let app else { return }
            AskNinaApply.undo(result, app: app)
            self?.markUndone(id)
        }
    }

    static func report(_ logged: [AIQuickLog.Logged], leftOut: [String], note: String, request: QuickLogRequest,
                       app: AppModel) -> AIQuickLog.Report {
        let target = request.target
        return AIQuickLog.report(logged, leftOut: leftOut, note: note,
                                 destination: app.destination(target.day, target.meal, request.status),
                                 planned: request.status == .planned,
                                 energy: { Fmt.energy($0) }, number: { Fmt.number($0) })
    }

    private func fail(_ id: UUID, _ problem: QuickLogProblem) {
        tasks[id] = nil
        conversations[id] = nil
        // Stopped or dismissed meanwhile: its row says so already.
        guard job(id)?.isWorking == true else { return }
        complete(id, state: .failed(problem))
        AppLog.notice("Ask Nina: quick log failed (\(problem.logName))", category: "ai")
        AccessibilityNotification.Announcement(problem.text).post()
    }

    /// A job ended: the bar's "Show" unless its day is on screen, then the next waiting one starts.
    /// A review stays unseen even then – it needs a tap, and the bar offers it as "Review" until it
    /// opens (`AppModel.openLogReview` marks it seen) or 2 minutes have passed.
    func complete(_ id: UUID, state: QuickLogJob.State) {
        guard let index = index(of: id) else { return }
        let day = jobs[index].request.target.day
        let shown = app.map { Self.showsDay(day, app: $0) } ?? false
        let waitsForAdd: Bool
        if case .review = state { waitsForAdd = true } else { waitsForAdd = false }
        jobs[index].state = state
        jobs[index].finishedAt = Date()
        jobs[index].seen = waitsForAdd ? false : shown
        persist()
        scheduleExpiry(id, state: state)
        startNext()
    }

    /// The bar's line goes after 2 minutes, the row after `kept(state)` – counted from when the
    /// job ended (`finishedAt`; a review waiting again after a relaunch has less of its day left).
    func scheduleExpiry(_ id: UUID, state: QuickLogJob.State, finishedAt: Date = Date()) {
        let kept = QuickLog.kept(state)
        Task { [weak self] in
            let seenIn = QuickLog.unseenFor - Date().timeIntervalSince(finishedAt)
            if seenIn > 0 { try? await Task.sleep(for: .seconds(seenIn)) }
            self?.markSeen(id)
            let left = kept - Date().timeIntervalSince(finishedAt)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            self?.expire(id)
        }
    }

    /// A row 2 hours after its job ended goes (a report's Undo has long left ⋯ by then).
    private func expire(_ id: UUID) {
        guard let job = job(id), let finished = job.finishedAt,
              Date().timeIntervalSince(finished) >= Self.kept(job.state) - 1 else { return }
        jobs.removeAll { $0.id == id }
        saved[id] = nil
        newFoods[id] = nil
        if reviews.removeValue(forKey: id) != nil {
            thumbnails[id] = nil
            PhotoLogFiles.remove(id)
            persist()
        }
    }

    private func startNext() {
        guard running == nil, let next = jobs.first(where: { $0.state == .waiting }), let app else { return }
        start(next.id, app: app)
    }

    private func markSlow(_ id: UUID) {
        guard let index = index(of: id), case .working(let names, _) = jobs[index].state else { return }
        jobs[index].state = .working(names: names, slow: true)
    }

    private func showNames(_ id: UUID, _ names: [String]) {
        guard let index = index(of: id), case .working(let shown, let slow) = jobs[index].state, shown != names else { return }
        jobs[index].state = .working(names: names, slow: slow)
    }

    /// Today shows the job's day (on iPhone and iPad its tab, on the Mac its page): the meal's row
    /// tells it, the bar needn't.
    private static func showsDay(_ day: DayKey, app: AppModel) -> Bool {
        #if os(macOS)
        return app.sidebar == .today && app.selectedDay == day
        #else
        return app.tab == .today && app.selectedDay == day
        #endif
    }

    // MARK: The request's facts

    static func facts(_ request: QuickLogRequest, candidates: [AIQuickLog.CandidateSet], app: AppModel) -> AIQuickLog.Facts {
        let settings = app.settings
        let calendar = app.store.calendar
        let today = app.today
        let target = request.target
        return AIQuickLog.Facts(now: AIPromptContext.now(), today: today, dayStartHour: settings.dayStartHour,
                                targetLine: target.reasonText(status: request.status, reading: request.reading, meals: settings.meals,
                                                              today: today, calendar: calendar),
                                cameFrom: request.entry.spoken(today: today, calendar: calendar), meals: settings.meals,
                                language: settings.language, reading: request.reading.summary(),
                                found: foundLines(request, app: app), candidates: candidates, text: request.text)
    }

    /// The lines the app found, as `<found>` tells Nina (they are logged by the app, never by Nina).
    static func foundLines(_ request: QuickLogRequest, app: AppModel) -> [AIQuickLog.FoundLine] {
        let language = app.settings.language
        return request.found.filter(\.isResolved).map { match in
            let energy = match.nutrients.energy
            if match.item.isEnergyOnly {
                let name = match.item.query.isEmpty ? "Quick entry" : match.item.query
                return AIQuickLog.FoundLine(line: match.item.original, food: "", name: name, amount: Fmt.energy(energy), energy: energy)
            }
            return AIQuickLog.FoundLine(line: match.item.original, food: match.food?.ref.rawValue ?? "",
                                        name: match.food?.displayName(language) ?? match.item.query,
                                        amount: match.amountText.map(Fmt.amount) ?? "", energy: energy)
        }
    }

    // MARK: Persistence

    /// A running or waiting job as this device keeps it until it ends – and (round 10) a review
    /// waiting for Add, with its edits, until Add, Cancel or a day later.
    private struct Pending: Codable {
        var id: UUID
        var text: String
        var day: String
        var meal: String
        var status: String
        var startedAt: Date
        var review: LogReview? = nil
        var finishedAt: Date? = nil
    }

    /// What `persist` keeps of a request's words: none for a check-in (docs/CALL.md – the words
    /// live only in the device-only transcript file).
    static func keptText(_ request: QuickLogRequest) -> String {
        if case .call = request.entry { return "" }
        return request.text
    }

    func persist() {
        guard !isDemo else { return }
        let pending = jobs.filter { $0.isActive || ($0.isReview && reviews[$0.id] != nil) }.map { job in
            // A check-in's spoken words stay out of UserDefaults (which goes into device backups):
            // its waiting review needs only the foods, and its row never shows the words.
            Pending(id: job.id, text: Self.keptText(job.request), day: job.request.target.day.rawValue, meal: job.request.target.meal,
                    status: job.request.status.rawValue, startedAt: job.startedAt,
                    review: job.isReview ? reviews[job.id] : nil, finishedAt: job.isReview ? job.finishedAt : nil)
        }
        let defaults = UserDefaults.standard
        if pending.isEmpty {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else if let data = try? JSONEncoder().encode(pending) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    /// Reports and rows older than 2 hours, and undone jobs, go.
    private func prune() {
        let now = Date()
        let gone = jobs.filter { job in
            if job.state == .undone { return true }
            guard let finished = job.finishedAt else { return false }
            return now.timeIntervalSince(finished) >= Self.kept(job.state)
        }.map(\.id)
        guard !gone.isEmpty else { return }
        for id in gone {
            saved[id] = nil
            newFoods[id] = nil
            reviews[id] = nil
            thumbnails[id] = nil
        }
        jobs.removeAll { gone.contains($0.id) }
    }

    func index(of id: UUID) -> Int? {
        jobs.firstIndex { $0.id == id }
    }

    private static func removedKey(_ id: UUID, _ row: AIQuickLog.Report.Row) -> String {
        id.uuidString + "|" + row.id
    }

    // MARK: Demo

    /// A demo send: `AIQuickLog.demoAnswer` streams in as names, then shows as a report – nothing
    /// is saved.
    private func runDemo(_ id: UUID, request: QuickLogRequest, app: AppModel) async {
        let answer = AIQuickLog.demoAnswer(text: request.text, day: request.target.day, meal: request.target.meal)
        try? await Task.sleep(for: .seconds(1.2))
        guard job(id)?.isWorking == true else { return }
        showNames(id, AIQuickLog.streamedNames(answer, candidates: []))
        try? await Task.sleep(for: .seconds(1.2))
        guard job(id)?.isWorking == true else { return }
        tasks[id] = nil
        switch Self.check(answer, id: id, request: request, app: app) {
        case .problem(let problem):
            fail(id, problem)
        case .save(let outcome):
            // Round 10: the demo shows the review too (its Add saves into the demo's own store).
            if Self.reviewsFirst(app) {
                let review = Self.review(id: id, request: request, checked: outcome, app: app)
                guard !review.isEmpty else {
                    fail(id, .nothingToLog(outcome.leftOut))
                    return
                }
                hold(id, review: review, app: app)
                return
            }
            let logged = Self.demoLogged(outcome.proposal, request: request, app: app)
            guard !logged.isEmpty else {
                fail(id, .nothingToLog(outcome.leftOut))
                return
            }
            complete(id, state: .done(Self.report(logged, leftOut: outcome.leftOut, note: outcome.note, request: request, app: app)))
            app.toasts.show("The demo doesn't save this", symbol: "sparkles")
        }
    }

    /// What a demo answer would log, without saving it.
    static func demoLogged(_ proposal: AIProposal?, request: QuickLogRequest, app: AppModel) -> [AIQuickLog.Logged] {
        let language = app.settings.language
        let mealName = app.settings.meal(request.target.meal).name
        var logged: [AIQuickLog.Logged] = []
        for match in request.found where match.isResolved {
            let kind: AIQuickLog.Logged.Kind = match.food.map { AskNinaApply.loggedKind($0, app: app) } ?? .yours
            let name = match.food?.displayName(language) ?? (match.item.query.isEmpty ? "Quick entry" : match.item.query)
            logged.append(AIQuickLog.Logged(name: name, kind: kind, energy: match.nutrients.energy,
                                            amountText: match.amountText.map(Fmt.amount) ?? "",
                                            per100Energy: nil, per100Protein: nil, isRepeat: false, entryID: "",
                                            foodID: match.food?.ref.rawValue, mealName: mealName))
        }
        guard let proposal else { return logged }
        for day in proposal.days {
            for group in day.groups {
                for item in group.items {
                    let made = item.newKey.flatMap { key in proposal.foods.first(where: { $0.id == key }) }
                    let known = app.library.record(FoodRef(item.food))
                    var kind: AIQuickLog.Logged.Kind = .builtIn
                    if made != nil {
                        kind = .new
                    } else if let known {
                        kind = AskNinaApply.loggedKind(known, app: app)
                    }
                    logged.append(AIQuickLog.Logged(name: item.name, kind: kind, energy: item.nutrients.energy,
                                                    amountText: Fmt.amount(item.amount.text),
                                                    per100Energy: made.map { $0.per100.energy }, per100Protein: made.map { $0.per100.protein },
                                                    isRepeat: false, entryID: "", foodID: known?.ref.rawValue, mealName: group.name,
                                                    isLiquid: made?.unit == .milliliter))
                }
            }
        }
        return logged
    }

    /// `-DemoScreen quicklog`: Lunch with Nina still working (names streaming in) and Breakfast with
    /// a done report – a new estimated food, one of the demo's own foods and a repeat – saved in
    /// the demo's in-memory store, so the entry shows its "✦ Estimate" tag. `quicklog-error`:
    /// Lunch's row after the connection failed.
    func seedDemo(app: AppModel, failed: Bool) {
        guard isDemo else { return }
        self.app = app
        for task in tasks.values { task.cancel() }
        tasks = [:]
        saved = [:]
        newFoods = [:]
        removed = []
        reviews = [:]
        thumbnails = [:]
        jobs = []
        let meals = app.settings.meals
        let today = app.today
        let lunch = Self.demoSlot("lunch", in: meals, index: 1)
        // The add-ask screen's text: a food the demo library doesn't know yet (it has the Weckerl).
        let pending = Self.request(text: "Kürbiskernstangerl und ein Verlängerter", day: today, meal: lunch, status: .eaten, app: app)
        let now = Date()
        if failed {
            jobs.append(QuickLogJob(id: UUID(), request: pending, startedAt: now, state: .failed(.offline), seen: true, finishedAt: now))
            return
        }
        jobs.append(QuickLogJob(id: UUID(), request: pending, startedAt: now,
                                state: .working(names: ["Kürbiskernstangerl", "Verlängerter"], slow: false), seen: false))
        let breakfast = Self.demoSlot("breakfast", in: meals, index: 0)
        Task { [weak self] in
            await app.library.ready()
            self?.seedDemoReport(app: app, day: today, meal: breakfast)
        }
    }

    private func seedDemoReport(app: AppModel, day: DayKey, meal: String) {
        let store = app.store
        let language = app.settings.language
        // The demo's time of day (`AppModel.demoMinutes`), not the CI Mac's clock: Nina's entries
        // always sort after the demo breakfast.
        let clock = app.demoMinutes.map(ClockTime.text)
        // Made-up values: a plum cake slice from the bakery.
        let foods = [AIAssistant.ProposalInput.Food(key: "zwetschkenfleck", name: "Zwetschkenfleck", nameDE: "Zwetschkenfleck",
                                                    per100: NutrientValues([.energy: 260, .protein: 5, .carbs: 38, .fat: 9, .fiber: 2, .sugar: 20]),
                                                    servings: [Serving(en: "piece", de: "Stück", amount: 120)])]
        var entries = [AIAssistant.ProposalInput.Entry(day: day.rawValue, meal: meal,
                                                       item: .init(food: AIProposal.newPrefix + "zwetschkenfleck", amount: 1, unit: "piece"),
                                                       status: .eaten, time: clock)]
        var names = ["Zwetschkenfleck vom Bäcker"]
        // One of the demo's own foods.
        if let own = app.library.records.first(where: { $0.ref.kind == .food && $0.unit != .serving }) {
            let amount = own.servings.first.map { (1.0, $0.en) } ?? (own.usualAmount > 0 ? own.usualAmount : 100, own.unit.symbol)
            entries.append(.init(day: day.rawValue, meal: meal, item: .init(food: own.ref.rawValue, amount: amount.0, unit: amount.1),
                                 status: .eaten, time: clock))
            names.append(own.displayName(language))
        }
        // Something already at that meal, typed again: a repeat.
        if let again = store.entries(on: day).first(where: { $0.meal == meal && $0.isEaten && $0.ref.kind != .recipe && !$0.foodRef.isEmpty }),
           app.library.record(again.ref) != nil {
            let unit = again.base == .serving ? "serving" : again.base.symbol
            let amount = again.base == .serving ? again.quantity : again.totalAmount
            entries.append(.init(day: day.rawValue, meal: meal, item: .init(food: again.foodRef, amount: amount, unit: unit),
                                 status: .eaten, time: clock))
            names.append(again.displayName)
        }
        let input = AIAssistant.ProposalInput(note: "I counted the Zwetschkenfleck as one piece of 120 g.", foods: foods, entries: entries)
        let outcome = AIAssistant.preview(input, id: UUID().uuidString, world: NinaToolbox.proposalWorld(input, app: app),
                                          calendar: store.calendar, repeats: .allowed)
        guard let proposal = outcome.proposal else { return }
        let target = LogTarget(day: day, meal: meal, daySource: .mealCard, mealSource: .mealCard)
        let text = names.joined(separator: ", ")
        let reading = OmniText.read(text, today: app.today, meals: app.settings.meals, calendar: store.calendar)
        let request = QuickLogRequest(text: text, reading: reading, entry: .meal(day: day, meal: meal), target: target,
                                      status: .eaten, found: [], missing: [reading.food])
        let result = AskNinaApply.apply(proposal, app: app, mode: .quickLog(QuickLogApply(found: [], day: day, meal: meal, status: .eaten)))
        guard result.isSaved, !result.logged.isEmpty else { return }
        let id = UUID()
        let report = Self.report(result.logged, leftOut: outcome.notes, note: proposal.note, request: request, app: app)
        saved[id] = result
        newFoods[id] = result.logged.filter { $0.kind == .new }.compactMap(\.foodID)
        let now = Date()
        jobs.append(QuickLogJob(id: id, request: request, startedAt: now, state: .done(report), seen: true, finishedAt: now))
    }

    /// A meal of the demo's settings: by id, else by position.
    private static func demoSlot(_ id: String, in meals: [MealSlot], index: Int) -> String {
        if meals.contains(where: { $0.id == id }) { return id }
        guard !meals.isEmpty else { return id }
        return meals[min(index, meals.count - 1)].id
    }
}
