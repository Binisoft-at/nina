import Foundation
import SwiftData
import NinaCore

/// What Today keeps between days and views (round 7, performance): each day's coach parts (the
/// last nine days looked at, so going back and forth in the week strip shows them on the first
/// frame), the empty meals' suggestions (shared by Today and the bottom bar), the 28 days they are
/// worked out from, and the week strip's kcal per day. Everything is keyed on `dataVersion` (and
/// the clock, the food library, "Later" taps), so a change anywhere makes it work things out again.
@MainActor
final class TodayCaches {
    // MARK: Coach day states

    struct CoachKey: Hashable {
        var day: DayKey
        var version: Int
        var tick: Int
        var dismissals: Int
    }

    /// The last nine days looked at.
    static let coachLimit = 9
    private var coach: [CoachKey: TodayCoachState] = [:]
    private var coachOrder: [CoachKey] = []
    private var prefetch: Task<Void, Never>?

    func coachState(_ key: CoachKey) -> TodayCoachState? {
        guard let state = coach[key] else { return nil }
        coachOrder.removeAll { $0 == key }
        coachOrder.append(key)
        return state
    }

    func store(_ state: TodayCoachState, for key: CoachKey) {
        // Older versions of the same day are of no use any more.
        for old in coachOrder where old.day == key.day && old != key { coach[old] = nil }
        coachOrder.removeAll { $0.day == key.day }
        coach[key] = state
        coachOrder.append(key)
        while coachOrder.count > TodayCaches.coachLimit {
            coach[coachOrder.removeFirst()] = nil
        }
    }

    // MARK: Suggestions

    struct SuggestionKey: Hashable {
        var day: DayKey
        var meal: String
        var version: Int
        var library: Int
    }

    private var suggestions: [SuggestionKey: [TodayMealSuggestion]] = [:]
    /// The eaten entries the suggestions count, per day and data version.
    var suggestionWindow: (day: DayKey, version: Int, logged: [MealSuggestions.Logged])?

    func suggestions(_ key: SuggestionKey) -> [TodayMealSuggestion]? { suggestions[key] }

    func store(_ found: [TodayMealSuggestion], for key: SuggestionKey) {
        // Keep only the current version's.
        if suggestions.keys.contains(where: { $0.version != key.version || $0.library != key.library || $0.day != key.day }) {
            suggestions = suggestions.filter { $0.key.version == key.version && $0.key.library == key.library && $0.key.day == key.day }
        }
        suggestions[key] = found
    }

    // MARK: The week strip's kcal

    private var weeks: [DayKey: [DayKey: Double]] = [:]
    private var weeksVersion = -1

    func week(_ start: DayKey, version: Int) -> [DayKey: Double]? {
        guard version == weeksVersion else { return nil }
        return weeks[start]
    }

    func store(week: [DayKey: Double], start: DayKey, version: Int) {
        if version != weeksVersion {
            weeks = [:]
            weeksVersion = version
        }
        weeks[start] = week
    }

    // MARK: Prefetch

    /// Loads the days on either side of `day` a moment after it shows (only those not cached).
    func prefetchNeighbours(of day: DayKey, app: AppModel) {
        prefetch?.cancel()
        prefetch = Task(priority: .utility) { @MainActor [weak app] in
            try? await Task.sleep(for: .milliseconds(300))
            for neighbour in [day.adding(days: 1), day.adding(days: -1)] {
                guard !Task.isCancelled, let app else { return }
                _ = app.coachState(for: neighbour)
                await Task.yield()
            }
        }
    }
}

extension AppModel {
    /// The cache key of `day`'s coach parts now.
    func coachKey(for day: DayKey) -> TodayCaches.CoachKey {
        var hasher = Hasher()
        for (key, value) in coachDismissals.sorted(by: { $0.key < $1.key }) {
            hasher.combine(key)
            hasher.combine(value)
        }
        return TodayCaches.CoachKey(day: day, version: dataVersion, tick: clockTick, dismissals: hasher.finalize())
    }

    /// `day`'s coach parts: from the cache, else loaded (and kept).
    func coachState(for day: DayKey) -> TodayCoachState {
        let key = coachKey(for: day)
        if let cached = todayCaches.coachState(key) { return cached }
        let state = TodayCoachState.load(app: self, day: day)
        todayCaches.store(state, for: key)
        return state
    }

    /// `day`'s coach parts if they are cached for the data as it is now; nil otherwise.
    func cachedCoachState(for day: DayKey) -> TodayCoachState? {
        todayCaches.coachState(coachKey(for: day))
    }

    /// Eaten kcal per day of the week starting `start` (the week strip), fetched once per data
    /// change.
    func weekEnergies(weekStart start: DayKey) -> [DayKey: Double] {
        let version = dataVersion
        if let cached = todayCaches.week(start, version: version) { return cached }
        let end = start.adding(days: 6)
        var result: [DayKey: Double] = [:]
        for entry in store.entries(from: start, through: end) where entry.isEaten {
            result[entry.dayKey, default: 0] += entry.energy
        }
        todayCaches.store(week: result, start: start, version: version)
        return result
    }
}
