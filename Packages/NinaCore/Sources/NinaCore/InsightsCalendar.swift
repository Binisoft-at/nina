import Foundation

// Two views of a Nutrition period (Progress → Nutrition): the consistency grid as a calendar
// (seven columns, Monday first, one row per week) and the macros as stacked bars per week (per
// day on the Week page). Plain values; the app draws them.

/// The consistency grid's rows: one per week, Monday first, seven slots each. Slots before the
/// period's first day and after its last day are empty (nil), so every day sits under its weekday.
public enum ConsistencyGrid {
    /// The weeks from `start` through `end` (Monday first); empty when `end` is before `start`.
    public static func weeks(from start: DayKey, through end: DayKey, calendar: Calendar = .current) -> [[DayKey?]] {
        guard start <= end else { return [] }
        var weeks: [[DayKey?]] = []
        var monday = start.startOfWeek(calendar: calendar)
        while monday <= end, weeks.count < 600 {
            let week: [DayKey?] = (0..<7).map { (offset: Int) -> DayKey? in
                let day = monday.adding(days: offset, calendar: calendar)
                return day < start || day > end ? nil : day
            }
            weeks.append(week)
            monday = monday.adding(days: 7, calendar: calendar)
        }
        return weeks
    }

    /// The last `count` weeks of `weeks` (the Year page shows the latest ones only).
    public static func latest(_ weeks: [[DayKey?]], count: Int) -> [[DayKey?]] {
        guard count > 0 else { return [] }
        return Array(weeks.suffix(count))
    }
}

extension Insights {
    /// The average macros of the logged days in one bucket (a week, or a day on the Week page):
    /// grams per logged day and the kcal they bring (4 / 4 / 9).
    public struct MacroBucket: Equatable, Sendable, Identifiable {
        /// The bucket's first day (the week's Monday, or the day).
        public var start: DayKey
        /// Logged days in the bucket that count (finished, not marked incomplete).
        public var days: Int
        /// Average grams per logged day.
        public var protein: Double
        public var carbs: Double
        public var fat: Double

        public var id: String { start.rawValue }
        public var proteinKcal: Double { protein * 4 }
        public var carbsKcal: Double { carbs * 4 }
        public var fatKcal: Double { fat * 9 }
        public var totalKcal: Double { proteinKcal + carbsKcal + fatKcal }

        public init(start: DayKey, days: Int, protein: Double, carbs: Double, fat: Double) {
            self.start = start
            self.days = days
            self.protein = protein
            self.carbs = carbs
            self.fat = fat
        }
    }

    /// The logged days of `totals` (without `excluding`: unfinished days, days marked incomplete)
    /// averaged per week (Monday first), or per day when `weekly` is false; oldest first, buckets
    /// without a counted day left out.
    public static func macroBuckets(_ totals: [DayTotals], excluding: Set<DayKey> = [], weekly: Bool = true,
                                    calendar: Calendar = .current) -> [MacroBucket] {
        var order: [DayKey] = []
        var sums: [DayKey: (days: Int, protein: Double, carbs: Double, fat: Double)] = [:]
        for total in totals where total.isLogged && !excluding.contains(total.day) {
            let key = weekly ? total.day.startOfWeek(calendar: calendar) : total.day
            var sum = sums[key] ?? (days: 0, protein: 0, carbs: 0, fat: 0)
            if sums[key] == nil { order.append(key) }
            sum.days += 1
            sum.protein += total.eaten.protein
            sum.carbs += total.eaten.carbs
            sum.fat += total.eaten.fat
            sums[key] = sum
        }
        return order.sorted().compactMap { (key: DayKey) -> MacroBucket? in
            guard let sum = sums[key], sum.days > 0 else { return nil }
            let days = Double(sum.days)
            return MacroBucket(start: key, days: sum.days, protein: sum.protein / days, carbs: sum.carbs / days,
                               fat: sum.fat / days)
        }
    }
}
