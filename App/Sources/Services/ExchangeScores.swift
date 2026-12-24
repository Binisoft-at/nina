#if !os(watchOS)
import Foundation
import SwiftData
import NinaCore

/// The nutrition scores of the exchange window (today and the 62 days before), for the two
/// deliveries that send them: Thalia's day files (`nutrition_score`, ThaliaExchange.swift) and
/// Hera's `score.json` (HeraDelivery.swift). Both run after the same triggers, a moment apart, so a
/// read for the same state of the store is shared: the second pass awaits the first one's read
/// instead of reading the diary again. A change of the store (`StoreGeneration`), another window,
/// another diary day (the day start passed: yesterday's score is final now) or a minute gone by
/// (today's score runs with the clock) means a new read. Read with
/// `NutritionScoreRead` (the diary off the main thread, the plan's view of each day) – only Nina's
/// own records, never Apple Health – and only ever for the real store: the deliveries don't run for
/// the demo, the tour or in-memory stores.
@MainActor
enum ExchangeScores {
    /// How long one read serves both deliveries.
    static let reuse: TimeInterval = 60

    private struct Key: Equatable {
        var generation: Int
        var first: DayKey
        var last: DayKey
        /// The diary's today (it follows "Day starts at").
        var today: DayKey
    }

    private static var latest: (key: Key, madeAt: Date, read: Task<[DayKey: NutritionScore], Never>)?

    /// The exchange window on the calendar of `now`: its first day (62 days before) through today.
    /// With a late day start the diary's today may still be the day before – it is inside.
    nonisolated static func window(now: Date = Date(), timeZone: TimeZone = .current) -> (first: DayKey, last: DayKey)? {
        let today = ExchangeDate.day(now, timeZone: timeZone)
        guard let start = BinisoftExchange.day(today, adding: -BinisoftExchange.keepDays), let first = DayKey(start),
              let last = DayKey(today) else { return nil }
        return (first, last)
    }

    /// The scores of `first` through `last` (soFar, final and the days without a score).
    static func scores(container: ModelContainer, from first: DayKey, through last: DayKey) async -> [DayKey: NutritionScore] {
        let now = Date()
        let diary = NinaStore(context: container.mainContext)
        let key = Key(generation: StoreGeneration.shared.current, first: first, last: last,
                      today: diary.settings.today(now: now, calendar: diary.calendar))
        if let latest, latest.key == key, now.timeIntervalSince(latest.madeAt) < reuse {
            return await latest.read.value
        }
        let read: Task<[DayKey: NutritionScore], Never> = Task { @MainActor in
            let store = NinaStore(context: container.mainContext)
            return await NutritionScoreRead.scores(store: store, container: container, inMemory: false, from: first, through: last)
        }
        latest = (key: key, madeAt: now, read: read)
        return await read.value
    }
}
#endif
