import SwiftUI
import NinaCore

// Round 9 ("Tell Nina what you ate"): where Log Food logs to. Every way into the log sheet says how
// it came in (NinaCore `LogEntryPoint`): the bar or the toolbar + on Today (the day on screen), a
// meal card, a link or reminder, or anywhere else (today). `LogTarget` turns that into a day and a
// meal, and words in the text ("gestern Abend") can move it again inside the sheet.
extension AppModel {
    /// The bar's entry point: `.shown(day: selectedDay)` on the Today tab, `.elsewhere` otherwise.
    var logBarEntry: LogEntryPoint {
        #if os(macOS)
        let onToday = (sidebar ?? .today) == .today
        #else
        let onToday = tab == .today
        #endif
        return onToday ? .shown(day: selectedDay) : .elsewhere
    }

    /// The bar's target (memoised: store generation, entry, minute), so the bar – drawn twice by
    /// the system – reads the day's meals once per change. Reading `dataVersion` and `clockTick`
    /// here keeps the bar current after a save and when the meal of the hour moves on.
    var logBarTarget: LogTarget {
        let entry = logBarEntry
        let now = self.now // the clock (the demo: the screenshots' time of day)
        let key = LogBarMemo.Key(generation: StoreReads.generation, data: dataVersion, tick: clockTick, today: today,
                                 minute: Int(now.timeIntervalSince1970 / 60), entry: entry)
        if let memo = logBarMemo, memo.key == key { return memo.target }
        let target = logTarget(for: entry, now: now)
        logBarMemo = LogBarMemo(key: key, target: target)
        return target
    }

    /// Works out the target, stores `pendingLogEntry` (+ `pendingSearchText` for `text`) and
    /// presents `.addFood(day: target.day, meal: target.meal)` (Mac: the same sheet). An open
    /// sheet closes first (`present`).
    func openComposer(_ entry: LogEntryPoint, text: String? = nil) {
        let target = logTarget(for: entry)
        pendingLogEntry = entry
        pendingLogTarget = target
        if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pendingSearchText = text
        } else {
            pendingSearchText = nil
        }
        present(.addFood(day: target.day, meal: target.meal))
    }

    /// FoodSearchView.start(): the entry point once (then nil). One whose sheet never came up (a
    /// log sheet for another day or meal is showing) is dropped, so it can't steer a later sheet.
    func takePendingLogEntry() -> LogEntryPoint? {
        let entry = pendingLogEntry
        let target = pendingLogTarget
        pendingLogEntry = nil
        pendingLogTarget = nil
        guard let entry else { return nil }
        if case .addFood(let day, let meal)? = sheet, let target, day != target.day || meal != target.meal {
            return nil
        }
        return entry
    }

    /// LogTarget.base with today's settings, the clock and the store's logged/planned meals per day
    /// (`logged`: meals with eaten or skipped food, `planned`: meals with planned food). `now` nil:
    /// the app's clock (`AppModel.now`).
    func logTarget(for entry: LogEntryPoint, now: Date? = nil) -> LogTarget {
        let now = now ?? self.now
        let store = self.store
        let calendar = store.calendar
        return LogTarget.base(entry, today: today, nowMinutes: ClockTime.minutes(of: now, calendar: calendar),
                              meals: settings.meals,
                              dayMeals: { (day: DayKey) -> (logged: Set<String>, planned: Set<String>) in
                                  AppModel.mealsWithFood(store.entries(on: day))
                              },
                              calendar: calendar)
    }

    /// The bar's "Show" and a report's day link: Today tab, that day, scroll to the meal, the job
    /// marked seen. When the day or tab changes, the scroll waits a moment for the day's list.
    func showQuickLogResult(day: DayKey, meal: String, job: UUID?) {
        // Round 10: a suggestion that waits for Add opens its review (LogReviewSheet).
        if let job, QuickLog.current(self).job(job)?.isReview == true {
            openLogReview(job)
            return
        }
        if let job { QuickLog.current(self).markSeen(job) }
        #if os(macOS)
        let moves = selectedDay != day || (sidebar ?? .today) != .today
        #else
        let moves = selectedDay != day || tab != .today
        #endif
        todayScrollTarget = nil
        show(day: day)
        guard moves else {
            todayScrollTarget = meal
            return
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, self.selectedDay == day else { return }
            self.todayScrollTarget = meal
        }
    }

    /// The day and meal inside a sentence: "today's Lunch", "yesterday's Dinner", "tomorrow's
    /// Breakfast", "Dinner on Mon, 17 Nov" (the bar's Nina lines and hints).
    func mealPhrase(_ day: DayKey, _ meal: String) -> String {
        let name = settings.meal(meal).name
        switch today.days(to: day) {
        case 0: return "today's \(name)"
        case -1: return "yesterday's \(name)"
        case 1: return "tomorrow's \(name)"
        default: return "\(name) on \(Fmt.dayTitle(day, today: today))"
        }
    }

    /// The meals of a day's entries with eaten or skipped food (`logged`) and with planned food.
    static func mealsWithFood(_ entries: [LogEntry]) -> (logged: Set<String>, planned: Set<String>) {
        var logged = Set<String>()
        var planned = Set<String>()
        for entry in entries {
            if entry.isPlanned {
                planned.insert(entry.meal)
            } else {
                logged.insert(entry.meal)
            }
        }
        return (logged: logged, planned: planned)
    }
}

/// The bar's last target and what it was worked out from (`AppModel.logBarTarget`).
struct LogBarMemo {
    struct Key: Equatable {
        let generation: Int
        let data: Int
        let tick: Int
        let today: DayKey
        let minute: Int
        let entry: LogEntryPoint
    }

    let key: Key
    let target: LogTarget
}
