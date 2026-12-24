import SwiftUI
import BinisoftKit
import NinaCore

// Round 10, photo logging (docs/AI.md → "Meal photos"): Nina reads a meal photo the food camera
// took or the person picked – one request (`AIPhotoLog`: the photo first, then the same <context>
// and <candidates> as a typed quick log; no tools), on the owner's own key, only with what Ask Nina
// needs (`PhotoRoute.AIState.device`: the switch, a key, the current consent, a model).
//
// - The answer is read with the photo's rules (`AIPhotoLog.read`), checked like any proposal
//   (`AIAssistant.preview`) and ALWAYS waits as a review (package A's `QuickLog.offer`, origin
//   `.photo`, with the thumbnail) – whatever "Review before adding" says. Nothing is saved before Add.
// - Closing the camera's sheet stops nothing: the review then waits on the meal's row and the bar;
//   still open, it opens at once. A failure shows in the sheet, or as a toast once it's closed.
// - The photo stays in a device-only temp file (`PhotoLogFiles`) until Add, Cancel or the review's
//   expiry; the thumbnail is in memory (and read from that file again after a relaunch).
// - The App Log gets counts only (`AIPhotoLog.logLine`) – never the photo, a name or Nina's words.

@MainActor
@Observable
final class PhotoLog {
    static let live = PhotoLog(demo: false)
    /// The screenshots and the tour's practice page: never sends.
    static let demo = PhotoLog(demo: true)

    static func current(_ app: AppModel) -> PhotoLog {
        app.launch.isDemo || app.isSandbox ? demo : live
    }

    /// Whether Nina can read a photo here: Ask Nina's own state (an older consent asks again); the
    /// tour's practice page never sends, the demo always "can" (it answers with made-up values).
    static func aiState(_ app: AppModel) -> PhotoRoute.AIState {
        if app.isSandbox { return .unavailable }
        if app.launch.isDemo { return AskNina.isOn(app) ? .ready : .off }
        let service = AskNina.live.service
        return .device(aiEnabled: AskNina.isOn(app), hasKey: service.hasKey, consentVersion: service.consent?.version,
                       hasModel: service.selectedModelID != nil)
    }

    enum State: Equatable {
        case working(slow: Bool)
        /// The review waits (its job id in `QuickLog`).
        case review(UUID)
        case failed(QuickLogProblem)
    }

    struct Job {
        let id: UUID
        let request: QuickLogRequest
        /// The prepared photo while it may still be sent (Try Again); nil once the review waits –
        /// then it is only in its temp file.
        var photo: AIPhotoPrep.Photo?
        let thumbnail: Data?
        var state: State
    }

    /// An answer no second try changes ("no food on this photo", too large): no Try Again.
    static let tooMuchText = "That photo was too much at once – try another"

    /// The sheet's and the toast's line for a problem, in a photo's words.
    static func text(_ problem: QuickLogProblem) -> String {
        if case .notFood(let note) = problem { return AIPhotoLog.notFoodText(note) }
        return problem.text
    }

    /// Whether Try Again (the same photo once more) can help.
    static func canTryAgain(_ problem: QuickLogProblem) -> Bool {
        if case .other(let text) = problem, text == tooMuchText { return false }
        return problem.canTryAgain
    }

    let isDemo: Bool
    private(set) var jobs: [UUID: Job] = [:]
    /// The job the camera's sheet shows: its review opens at once.
    var shownInSheet: UUID?
    /// What the next camera sheet starts with: an image dropped on Log Food (the Mac), or a demo
    /// screen's stage. The sheet takes it once.
    @ObservationIgnored var pendingImage: Data?
    @ObservationIgnored var pendingDemo: PhotoLogDemo?
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var conversations: [UUID: AIConversation] = [:]
    @ObservationIgnored private var gaveUp: Set<UUID> = []
    @ObservationIgnored private var restored = false
    /// For a toast once the sheet is gone.
    @ObservationIgnored private weak var app: AppModel?

    private init(demo: Bool) {
        isDemo = demo
    }

    func job(_ id: UUID) -> Job? { jobs[id] }

    // MARK: Sending

    /// Sends a prepared photo for `request`'s day and meal; returns the job's id.
    @discardableResult
    func send(_ prepared: PhotoLogStill.Prepared, request: QuickLogRequest, app: AppModel) -> UUID {
        self.app = app
        let id = UUID()
        jobs[id] = Job(id: id, request: request, photo: prepared.photo, thumbnail: prepared.thumbnail, state: .working(slow: false))
        if !isDemo { PhotoLogFiles.save(prepared.photo.data, for: id) }
        start(id, app: app)
        return id
    }

    /// Try Again after a failure (the same photo).
    func retry(_ id: UUID, app: AppModel) {
        guard let job = jobs[id], case .failed = job.state else { return }
        jobs[id]?.state = .working(slow: false)
        start(id, app: app)
    }

    /// Stop (the sheet's Cancel while Nina looks): nothing is added, the photo goes.
    func stop(_ id: UUID) {
        tasks[id]?.cancel()
        tasks[id] = nil
        if let conversation = conversations.removeValue(forKey: id) {
            Task { await conversation.cancel() }
        }
        end(id)
    }

    /// The sheet that showed a waiting review closed: the job leaves memory (the review, its
    /// thumbnail and the photo's file stay with the quick log).
    func forget(_ id: UUID) {
        guard let job = jobs[id], case .review = job.state else { return }
        jobs[id] = nil
        if shownInSheet == id { shownInSheet = nil }
    }

    /// The job is over without a review (closed after a failure, stopped): its photo goes.
    func end(_ id: UUID) {
        guard let job = jobs[id] else { return }
        if case .review = job.state { return }
        jobs[id] = nil
        if !isDemo { PhotoLogFiles.remove(id) }
        if shownInSheet == id { shownInSheet = nil }
    }

    /// The request for a photo on `day` (nil meal: the meal of the hour, as the bar).
    static func request(day: DayKey, meal: String?, app: AppModel) -> QuickLogRequest {
        let entry = LogEntryPoint.photo(day: day, meal: meal)
        let target = app.logTarget(for: entry)
        let reading = OmniText.read("", today: app.today, meals: app.settings.meals, calendar: app.store.calendar)
        return QuickLogRequest(text: PhotoLogFlow.requestText, reading: reading, entry: entry, target: target,
                               status: app.defaultStatus(on: target.day), found: [], missing: [])
    }

    private func start(_ id: UUID, app: AppModel) {
        let demo = isDemo
        tasks[id] = Task { [weak self] in
            if demo {
                await self?.runDemo(id, app: app)
            } else {
                await self?.run(id, app: app)
            }
        }
    }

    /// One round trip: the person's foods as candidates, the photo and the facts, the answer.
    /// "Still looking…" after `AIPhotoLog.softLimit`, given up after `AIPhotoLog.giveUpAfter`.
    private func run(_ id: UUID, app: AppModel) async {
        await app.library.ready()
        guard let job = jobs[id], case .working = job.state, let photo = job.photo else { return }
        let facts = Self.facts(job.request, app: app)
        let service = AskNina.live.service
        var settings: AIConversationSettings
        let conversation: AIConversation
        do {
            settings = try service.conversationSettings(system: AIPhotoLog.system)
            conversation = try service.makeConversation(system: AIPhotoLog.system)
        } catch {
            fail(id, .from(error as? AIError ?? .noModel))
            return
        }
        settings.effort = AIPhotoLog.effort
        settings.thinkingDisplay = nil
        settings.maxTokens = AIPhotoLog.maxTokens
        settings = settings.adapted(to: service.selectedModel)
        conversations[id] = conversation
        await conversation.update(from: settings)
        AppLog.notice(AIPhotoLog.logLine(candidates: facts.candidates.count, photoBytes: photo.data.count,
                                         hasWords: !facts.words.isEmpty), category: "ai")
        let slow = Task { [weak self] in
            try? await Task.sleep(for: AIPhotoLog.softLimit)
            guard !Task.isCancelled else { return }
            self?.markSlow(id)
        }
        let limit = Task { [weak self] in
            try? await Task.sleep(for: AIPhotoLog.giveUpAfter)
            guard !Task.isCancelled else { return }
            self?.gaveUp.insert(id)
            await conversation.cancel()
        }
        var answer = ""
        var partial = ""
        var ending = AITurnEnding.cancelled
        for await event in conversation.send(AIPhotoLog.blocks(facts, photo: photo, calendar: app.store.calendar)) {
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
        slow.cancel()
        limit.cancel()
        conversations[id] = nil
        finish(id, answer: answer.isEmpty ? partial : answer, ending: ending, app: app)
    }

    private func finish(_ id: UUID, answer: String, ending: AITurnEnding, app: AppModel) {
        tasks[id] = nil
        guard let job = jobs[id], case .working = job.state else { return }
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
            fail(id, .other(Self.tooMuchText))
            return
        case .toolLimit:
            fail(id, .unreadable)
            return
        case .cancelled:
            fail(id, .other(QuickLog.stoppedText))
            return
        }
        offer(id, job: job, answer: answer, app: app)
    }

    /// The answer → the review (always), or why there is nothing to add. `openNow`: the review
    /// opens whatever shows (the `photo-review` screenshot).
    private func offer(_ id: UUID, job: Job, answer: String, app: AppModel, openNow: Bool = false) {
        let request = job.request
        let target = request.target
        switch AIPhotoLog.read(answer, targetDay: target.day, targetMeal: target.meal, status: request.status, hasWords: false) {
        case .invalid:
            fail(id, .unreadable)
        case .notFood(let note):
            // Shown as "Nina found no food in this photo – …" (`text(_:)`), without Try Again.
            fail(id, .notFood(note))
        case .proposal(let input, let notes):
            let outcome = AIAssistant.preview(input, id: id.uuidString, world: NinaToolbox.proposalWorld(input, app: app),
                                              calendar: app.store.calendar, repeats: .allowed)
            let leftOut = notes + outcome.notes
            let checked = QuickLog.Checked(proposal: outcome.proposal, leftOut: leftOut, note: outcome.proposal?.note ?? input.note)
            let review = QuickLog.review(id: id, request: request, checked: checked, origin: .photo, app: app)
            guard !review.isEmpty else {
                fail(id, .nothingToLog(leftOut))
                return
            }
            let inSheet = shownInSheet == id && Self.isPhotoSheet(app.sheet)
            let opensNow = openNow || inSheet
            let reviewID = QuickLog.current(app).offer(review, request: request, thumbnail: job.thumbnail, opensNow: opensNow, app: app)
            if reviewID != id, !isDemo, let data = PhotoLogFiles.load(id) {
                PhotoLogFiles.save(data, for: reviewID)
                PhotoLogFiles.remove(id)
            }
            if !opensNow {
                AccessibilityNotification.Announcement(PhotoLogFlow.reviewReady).post()
            }
            if shownInSheet == id { shownInSheet = nil }
            if inSheet {
                // The sheet shows "ready" until it has closed (`forget`); the photo isn't needed now.
                jobs[id]?.state = .review(reviewID)
                jobs[id]?.photo = nil
            } else {
                // No sheet shows it: the quick log has it all (review, thumbnail, the photo's file).
                jobs[id] = nil
            }
        }
    }

    private func fail(_ id: UUID, _ problem: QuickLogProblem) {
        tasks[id] = nil
        conversations[id] = nil
        guard let job = jobs[id], case .working = job.state else { return }
        jobs[id]?.state = .failed(problem)
        AppLog.notice("Ask Nina: photo log failed (\(problem.logName))", category: "ai")
        AccessibilityNotification.Announcement(Self.text(problem)).post()
        // The sheet is gone: a toast says it, and the photo goes.
        if shownInSheet != id, let app {
            app.toasts.show(Self.text(problem), symbol: "camera")
            end(id)
        }
    }

    private func markSlow(_ id: UUID) {
        guard case .working(false)? = jobs[id]?.state else { return }
        jobs[id]?.state = .working(slow: true)
    }

    nonisolated static func isPhotoSheet(_ sheet: AppSheet?) -> Bool {
        if case .photoLog? = sheet { return true }
        return false
    }

    // MARK: The request's facts

    static func facts(_ request: QuickLogRequest, app: AppModel) -> AIPhotoLog.Facts {
        let settings = app.settings
        let calendar = app.store.calendar
        let today = app.today
        let target = request.target
        let language = settings.language
        let matches = candidates(meal: target.meal, app: app)
        var names: [String: String] = [:]
        for match in matches { names[match.record.ref.rawValue] = match.record.displayName(language) }
        return AIPhotoLog.Facts(now: AIPromptContext.now(), today: today, dayStartHour: settings.dayStartHour,
                                targetLine: target.reasonText(status: request.status, reading: request.reading, meals: settings.meals,
                                                              today: today, calendar: calendar),
                                cameFrom: request.entry.spoken(today: today, calendar: calendar), meals: settings.meals,
                                language: language, candidates: AIAssistant.candidateJSON(matches, language: language),
                                candidateNames: names)
    }

    /// The person's foods to offer: what they often eat at this meal, saved meals, own foods (the
    /// most used first) – `AIPhotoLog.candidates` picks at most 24.
    static func candidates(meal: String, app: AppModel) -> [AIAssistant.FoodMatch] {
        let library = app.library
        func matches(_ records: [FoodRecord]) -> [AIAssistant.FoodMatch] {
            records.map { AIAssistant.FoodMatch(record: $0, kind: NinaToolbox.kind(of: $0, app: app)) }
        }
        let recent = library.recents(for: meal, limit: AIPhotoLog.candidateLimit).all
        let records = library.records
        let savedMeals = records.filter { $0.ref.kind == .recipe && NinaToolbox.kind(of: $0, app: app) == .meal }
        let own = records.filter { $0.ref.kind == .food }
            .sorted { (library.usage(of: $0.ref)?.count ?? 0) > (library.usage(of: $1.ref)?.count ?? 0) }
        return AIPhotoLog.candidates(recent: matches(recent), savedMeals: matches(savedMeals), own: matches(own))
    }

    // MARK: Launch

    /// At launch, after the quick log's reviews came back: a waiting photo review gets its
    /// thumbnail again; photos no review needs any more go.
    func restore(app: AppModel) {
        guard !isDemo, !restored else { return }
        restored = true
        self.app = app
        sweep(app: app)
        let quickLog = QuickLog.current(app)
        let ids = quickLog.jobs.filter { job in
            job.isReview && quickLog.thumbnail(for: job.id) == nil && quickLog.review(for: job.id)?.origin == .photo
        }.map(\.id)
        guard !ids.isEmpty else { return }
        // Read and made small off the main thread (a photo is up to 1.5 MB).
        Task { [weak quickLog] in
            let thumbnails = await Task.detached(priority: .utility) { () -> [UUID: Data] in
                var made: [UUID: Data] = [:]
                for id in ids {
                    if let data = PhotoLogFiles.load(id), let small = PhotoLogStill.thumbnail(ofJPEG: data) { made[id] = small }
                }
                return made
            }.value
            for (id, data) in thumbnails where quickLog?.review(for: id) != nil && quickLog?.thumbnail(for: id) == nil {
                quickLog?.setThumbnail(data, for: id)
            }
        }
    }

    /// Deletes the photos no running request and no waiting review needs.
    func sweep(app: AppModel) {
        guard !isDemo else { return }
        let quickLog = QuickLog.current(app)
        let waiting = quickLog.jobs.filter { $0.isReview && quickLog.review(for: $0.id) != nil }.map(\.id)
        let running = jobs.values.filter { job in
            if case .review = job.state { return false }
            return true
        }.map(\.id)
        PhotoLogFiles.sweep(keeping: Set(waiting + running))
    }

    // MARK: Demo

    /// `-DemoScreen photo-review`: the sample meal's review, open at once (made-up values, the
    /// drawn photo's thumbnail).
    func showDemoReview(_ prepared: PhotoLogStill.Prepared, request: QuickLogRequest, app: AppModel) {
        guard isDemo else { return }
        let id = UUID()
        let job = Job(id: id, request: request, photo: prepared.photo, thumbnail: prepared.thumbnail, state: .working(slow: false))
        jobs[id] = job
        offer(id, job: job, answer: AIPhotoLog.demoAnswer(day: request.target.day, meal: request.target.meal), app: app, openNow: true)
    }

    /// A demo send: `AIPhotoLog.demoAnswer` after a moment – a review like the real one (its Add
    /// saves into the demo's own store).
    private func runDemo(_ id: UUID, app: AppModel) async {
        try? await Task.sleep(for: .seconds(1.5))
        guard let job = jobs[id], case .working = job.state else { return }
        tasks[id] = nil
        offer(id, job: job, answer: AIPhotoLog.demoAnswer(day: job.request.target.day, meal: job.request.target.meal), app: app)
    }
}
