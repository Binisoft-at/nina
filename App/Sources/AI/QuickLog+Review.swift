import SwiftUI
import BinisoftKit
import NinaCore

// Round 10, review before adding (owner answer q6, docs/AI.md → "Review before adding"): with
// Settings → AI → "Review before adding" on (`SyncedSettings.aiReview`, the default) Nina's checked
// answer isn't saved when it arrives. It waits as a `.review` job (NinaCore `LogReview`) until the
// person taps Add or Add to Breakfast … in `LogReviewSheet`, Cancel, or a day has passed.
//
// - Opens by itself where it was sent from: the same tab (the Mac: the same page), no sheet or tour
//   over it, the app in front (`LogReview.opensAtOnce`). Otherwise the meal's row says "Nina's
//   suggestion" with Review and Add, and the bar offers it (`waitingReview`).
// - Add: one add-only batch (`AskNinaApply` `.quickLog`), one Undo (the toast and Today's ⋯) –
//   Undo takes it all back and the suggestion waits again. Cancel: nothing is added, with Undo.
// - Kept on this device only (`nina.quicklog.jobs`, with the edits); a photo's thumbnail stays in
//   memory. The App Log never gets the text, the names or a photo – counts only.
// - A meal photo (P2) and a check-in (C2) hand in their checked suggestion with `offer`.

extension QuickLog {
    /// Nina's suggestions are shown first and saved with Add (Settings → AI → "Review before adding").
    static func reviewsFirst(_ app: AppModel) -> Bool {
        app.settings.synced.aiReview
    }

    /// Where the person is under any sheet: the tab on iPhone and iPad, the page on the Mac.
    static func place(_ app: AppModel) -> String {
        #if os(macOS)
        return "page:" + String(describing: app.sidebar ?? .today)
        #else
        return "tab:" + String(describing: app.tab)
        #endif
    }

    /// The latest review that waits for Add (the bar's "Review") – less than a day old.
    var waitingReview: QuickLogJob? {
        let now = Date()
        return jobs.last { job in
            guard job.isReview, reviews[job.id] != nil else { return false }
            guard let finished = job.finishedAt else { return true }
            return now.timeIntervalSince(finished) < LogReview.keptFor
        }
    }

    func review(for id: UUID) -> LogReview? {
        reviews[id]
    }

    /// A photo's small picture for the review's header (memory only, never kept).
    func thumbnail(for id: UUID) -> Data? {
        thumbnails[id]
    }

    func setThumbnail(_ data: Data?, for id: UUID) {
        thumbnails[id] = data
    }

    /// The sheet's edits; kept while the review waits (closing the sheet keeps them).
    func update(_ id: UUID, _ change: (inout LogReview) -> Void) {
        guard job(id)?.isReview == true, var review = reviews[id] else { return }
        change(&review)
        guard review != reviews[id] else { return }
        reviews[id] = review
        persist()
    }

    /// What the review's days hold now: a review waits up to a day, and what was logged meanwhile
    /// counts in "left after this" (the sheet calls it when it shows and when the diary changes).
    func refreshDays(_ id: UUID, app: AppModel) {
        guard let review = reviews[id] else { return }
        let keys = Set(review.days.map(\.day)).union(review.reviewDays)
        let days = keys.sorted().map { Self.reviewDay($0, app: app) }
        update(id) { $0.days = days }
    }

    // MARK: Opening

    /// Opens the review at once when the person is still where they sent it from.
    func openIfStillThere(_ id: UUID, app: AppModel) {
        guard let job = job(id), job.isReview else { return }
        guard LogReview.opensAtOnce(sentFrom: job.sentFrom, showing: Self.place(app), sheetShowing: app.sheet != nil,
                                    tourShowing: app.tour != nil, isAway: app.backgroundedAt != nil) else { return }
        app.openLogReview(id)
    }

    // MARK: Add and Cancel

    /// Add: the review as it is – one batch, one Undo (the toast and Today's ⋯). The meal's row
    /// then shows what was added. False when nothing could be saved (the review keeps waiting).
    @discardableResult
    func add(_ id: UUID, app: AppModel) -> Bool {
        guard let job = job(id), job.isReview, let review = reviews[id] else { return false }
        self.app = app
        guard !review.isEmpty else {
            discard(id, app: app)
            return false
        }
        let edited = Set(review.items.filter { $0.source == .new && $0.valuesEdited }.map(\.food))
        let apply = QuickLogApply(found: [], day: review.targetDay, meal: review.targetMeal, status: job.request.status,
                                  quick: review.quickEntries, editedFoods: edited, reviewed: true)
        let result = AskNinaApply.apply(review.proposal(meals: app.settings.meals), app: app, mode: .quickLog(apply))
        guard result.isSaved, !result.logged.isEmpty else {
            // Nothing stays half-added.
            AskNinaApply.undo(result, app: app)
            app.toasts.show(result.isSaved ? "Nothing new to add" : QuickLogProblem.saveFailed.text,
                            symbol: "exclamationmark.triangle")
            AppLog.notice("Ask Nina: review not added (\(result.isSaved ? "nothing new" : "save failed"))", category: "ai")
            return false
        }
        // The report sits on the meal everything went to (the meal buttons), else where it was meant.
        var request = job.request
        if !review.keepsOwnMeals, let first = review.items.first {
            request.target.day = first.day
            request.target.meal = first.meal
        }
        let report = Self.report(result.logged, leftOut: review.leftOut + result.skipped, note: review.note,
                                 request: request, app: app)
        added(id, request: request, result: result, report: report)
        AppLog.notice("Ask Nina: review added (\(result.entries.count) entries, \(result.foods.count) foods)", category: "ai")
        AccessibilityNotification.Announcement(report.headline).post()
        app.undoable(report.headline, symbol: "sparkles") { [weak self, weak app] in
            guard let app else { return }
            AskNinaApply.undo(result, app: app)
            // The suggestion waits again, with the edits.
            self?.putBack(job, review: review)
        }
        return true
    }

    /// Add to Breakfast …: every item into one meal (days stay), then Add.
    @discardableResult
    func add(_ id: UUID, toMeal meal: String, app: AppModel) -> Bool {
        update(id) { $0.setAllMeals(meal) }
        return add(id, app: app)
    }

    /// Cancel: nothing is added and the suggestion goes – with Undo (it waits again).
    func discard(_ id: UUID, app: AppModel) {
        guard let dropped = dropReview(id) else { return }
        PhotoLogFiles.remove(id)
        AppLog.notice("Ask Nina: review cancelled", category: "ai")
        app.toasts.show("Nina's suggestion removed – nothing was added", symbol: "xmark.circle") { [weak self] in
            self?.putBack(dropped.job, review: dropped.review)
        }
    }

    // MARK: Building

    /// The review of a checked answer: the lines the app found (as Log Food showed them), then
    /// Nina's entries, with each day's totals and targets (never Health's activity bonus).
    static func review(id: UUID, request: QuickLogRequest, checked: Checked, origin: LogReview.Origin = .typed,
                       app: AppModel) -> LogReview {
        let language = app.settings.language
        let found = request.found.filter(\.isResolved).map { match -> LogReview.Found in
            let typed = match.item.query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !match.item.isEnergyOnly, let record = match.food else {
                return LogReview.Found(record: nil, amount: nil, nutrients: match.nutrients, name: typed.isEmpty ? "Quick entry" : typed)
            }
            return LogReview.Found(record: record, amount: match.amountText, nutrients: match.nutrients,
                                   name: record.displayName(language))
        }
        var records: [String: FoodRecord] = [:]
        for day in checked.proposal?.days ?? [] {
            for group in day.groups {
                for item in group.items where item.newKey == nil && records[item.food] == nil {
                    if let record = app.library.record(FoodRef(item.food)) { records[item.food] = record }
                }
            }
        }
        let target = request.target
        var dayKeys: Set<DayKey> = [target.day]
        for day in checked.proposal?.days ?? [] { dayKeys.insert(day.day) }
        var review = LogReview.build(id: id.uuidString, origin: origin, proposal: checked.proposal, found: found, records: records,
                                     source: { reviewSource($0, app: app) }, targetDay: target.day, targetMeal: target.meal,
                                     status: request.status, minutes: target.minutes,
                                     days: dayKeys.sorted().map { reviewDay($0, app: app) }, leftOut: checked.leftOut,
                                     language: language)
        let note = checked.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if review.note.isEmpty { review.note = note }
        return review
    }

    /// A raw answer read into a review, or why nothing can be suggested.
    enum ReviewResult {
        case review(LogReview)
        case problem(QuickLogProblem)
    }

    /// The review of a raw answer (a meal photo, a check-in): read and checked like a typed one.
    static func review(answer: String, id: UUID, request: QuickLogRequest, origin: LogReview.Origin,
                       app: AppModel) -> ReviewResult {
        switch check(answer, id: id, request: request, app: app) {
        case .problem(let problem):
            return .problem(problem)
        case .save(let checked):
            let made = review(id: id, request: request, checked: checked, origin: origin, app: app)
            return made.isEmpty ? .problem(.nothingToLog(checked.leftOut)) : .review(made)
        }
    }

    /// A checked suggestion from elsewhere – a meal photo, a check-in – waits as a review job of
    /// its own (the meal's row of `request`'s target, the bar). `opensNow`: the person is still on
    /// the screen that made it – the review opens at once. Returns the job's id.
    @discardableResult
    func offer(_ review: LogReview, request: QuickLogRequest, thumbnail: Data? = nil, opensNow: Bool, app: AppModel) -> UUID {
        self.app = app
        let id = UUID(uuidString: review.id) ?? UUID()
        var waiting = review
        waiting.id = id.uuidString
        let now = Date()
        var job = QuickLogJob(id: id, request: request, startedAt: now, state: .review, seen: opensNow, finishedAt: now)
        job.sentFrom = Self.place(app)
        insertReview(job, review: waiting)
        thumbnails[id] = thumbnail
        AppLog.notice("Ask Nina: \(review.origin.rawValue) suggestion waits for review (\(review.items.count) items)", category: "ai")
        if opensNow { app.openLogReview(id) }
        return id
    }

    /// The tag of a library food in the review.
    static func reviewSource(_ record: FoodRecord, app: AppModel) -> LogReview.Source {
        switch NinaToolbox.kind(of: record, app: app) {
        case .builtIn: return .builtIn
        case .meal: return .savedMeal
        case .own, .recipe: return .own
        }
    }

    /// A day the review adds to: what it holds (a day ahead: eaten and planned) and the plan's
    /// targets – the activity bonus from Apple Health never counts here.
    static func reviewDay(_ day: DayKey, app: AppModel) -> LogReview.Day {
        let entries = app.store.entries(on: day).filter { $0.deletedAt == nil }
        let eaten = NutrientValues.sum(entries.filter(\.isEaten).map(\.values))
        let planned = NutrientValues.sum(entries.filter(\.isPlanned).map(\.values))
        let targets = app.settings.targets(for: day)
        return LogReview.Day(day: day, before: LogReview.Day.before(eaten: eaten, planned: planned, isAhead: day > app.today),
                             targets: targets.energy > 0 ? targets : nil)
    }
}
