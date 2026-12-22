import Foundation

/// Nutrition patterns: what repeats in the last 8 weeks of the diary – weekends against weekdays,
/// eating late, skipped breakfasts, protein spread over meals, logging streaks and gaps, fiber and
/// vegetables, water on training days, the day after drinking, planned meals, day types and
/// positive streaks. Every detector needs a minimum of days and a clear effect (a difference that
/// matters, not noise); with too little data there are no patterns at all.
///
/// Pure functions over plain values (`NutritionDay`, with the plan's targets filled in). Each
/// pattern has a stable id, plain-English texts with the numbers, a strength (0…1) to rank by and
/// the days it rests on.
public enum NutritionPatterns {
    /// The window: the last 8 weeks.
    public static let windowDays = 56
    /// Counted days (logged, complete, coaching not paused) below which nothing is said.
    public static let minimumDays = 14
    /// Patterns shown per group.
    public static let perGroup = 3
    /// Diary minutes from which eating is late: 21:00.
    public static let lateMinutes = 21 * 60
    /// Before 11:00 counts as breakfast …
    public static let breakfastEndMinutes = 11 * 60
    /// … and from 18:00 as the evening.
    public static let eveningMinutes = 18 * 60

    public enum Kind: String, Codable, Sendable, CaseIterable {
        case weekendEnergy, lateEating, skippedBreakfast, proteinSpread, loggingStreak, loggingGaps, fiberDays,
             vegetableDays, waterTraining, alcoholNextDay, plannedMeals, dayTypeAdherence, proteinStreak, calorieStreak
    }

    /// One number behind a pattern, for the detail ("Weekends · 2,350 kcal · 16 days").
    public struct Figure: Equatable, Sendable, Identifiable {
        public var label: String
        /// The number itself (kcal, ml, a share 0–1, days or meals).
        public var value: Double
        /// The value as text: "2,350 kcal", "6 of 9 days".
        public var text: String
        /// What it rests on: "16 days", "+320 kcal vs goal".
        public var detail: String
        /// How full the detail's bar is, 0–1: a share itself, or the value against the largest of
        /// the pattern's figures in the same unit. nil draws no bar (a lone count, a mixed unit).
        public var bar: Double?

        public init(label: String, value: Double, text: String, detail: String = "", bar: Double? = nil) {
            self.label = label
            self.value = value
            self.text = text
            self.detail = detail
            self.bar = bar.map { min(1, max(0, $0)) }
        }

        public var id: String { label }
    }

    /// Figures in one unit: each bar is the value against the largest.
    static func scaled(_ figures: [Figure]) -> [Figure] {
        let largest = figures.map(\.value).max() ?? 0
        guard largest > 0 else { return figures }
        return figures.map { figure in
            var scaled = figure
            scaled.bar = min(1, max(0, figure.value / largest))
            return scaled
        }
    }

    public struct Pattern: Equatable, Sendable, Identifiable {
        /// Stable: the kind, plus the day type for day-type patterns ("dayTypeAdherence.rest").
        public var id: String
        public var kind: Kind
        /// Good news (true) or worth a look (false).
        public var isPositive: Bool
        public var title: String
        /// One sentence with the numbers.
        public var finding: String
        /// One thing to try or keep doing.
        public var suggestion: String
        /// 0…1: how clear and how well backed the pattern is (effect × sample size).
        public var strength: Double
        /// The days the pattern rests on (oldest first).
        public var evidenceDays: [DayKey]
        public var figures: [Figure]
        /// How it was worked out, for the detail.
        public var method: String

        public init(id: String, kind: Kind, isPositive: Bool, title: String, finding: String, suggestion: String,
                    strength: Double, evidenceDays: [DayKey], figures: [Figure] = [], method: String = "") {
            self.id = id
            self.kind = kind
            self.isPositive = isPositive
            self.title = title
            self.finding = finding
            self.suggestion = suggestion
            self.strength = min(1, max(0, strength.isFinite ? strength : 0))
            self.evidenceDays = evidenceDays.sorted()
            self.figures = figures
            self.method = method
        }

        /// "Weekends run higher: On weekends … Plan …" (the AI chat, VoiceOver).
        public var summary: String { "\(title): \(finding) \(suggestion)" }
    }

    public struct Result: Equatable, Sendable {
        /// Up to three, strongest first.
        public var positive: [Pattern]
        /// Up to three, strongest first.
        public var negative: [Pattern]
        /// Counted days in the window.
        public var countedDays: Int

        public init(positive: [Pattern] = [], negative: [Pattern] = [], countedDays: Int = 0) {
            self.positive = positive
            self.negative = negative
            self.countedDays = countedDays
        }

        public var isEmpty: Bool { positive.isEmpty && negative.isEmpty }
        /// Too few days to look for patterns at all.
        public var isThin: Bool { countedDays < NutritionPatterns.minimumDays }
        public var all: [Pattern] { positive + negative }
    }

    // MARK: Finding

    /// The top three good and the top three worth-a-look patterns of the 8 weeks ending `end`
    /// (the last finished day, usually yesterday).
    public static func find(_ days: [NutritionDay], through end: DayKey, calendar: Calendar = .current) -> Result {
        let found = detect(days, through: end, calendar: calendar)
        let counted = window(days, through: end, calendar: calendar).filter(isCounted).count
        let ranked = found.sorted { $0.strength != $1.strength ? $0.strength > $1.strength : $0.id < $1.id }
        return Result(positive: Array(ranked.filter(\.isPositive).prefix(perGroup)),
                      negative: Array(ranked.filter { !$0.isPositive }.prefix(perGroup)), countedDays: counted)
    }

    /// Every pattern found, unranked (nothing with fewer than `minimumDays` counted days).
    public static func detect(_ days: [NutritionDay], through end: DayKey, calendar: Calendar = .current) -> [Pattern] {
        let all = window(days, through: end, calendar: calendar)
        let counted = all.filter(isCounted)
        guard counted.count >= minimumDays else { return [] }
        let context = Context(all: all, counted: counted, end: end, calendar: calendar)
        let detectors: [(Context) -> [Pattern]] = [
            weekend, lateEating, skippedBreakfast, proteinSpread, logging, fiber, vegetables, water, alcohol,
            plannedMeals, dayTypes, streaks,
        ]
        return detectors.flatMap { $0(context) }
    }

    /// The window's days, one per date, oldest first.
    static func window(_ days: [NutritionDay], through end: DayKey, calendar: Calendar) -> [NutritionDay] {
        let start = end.adding(days: -(windowDays - 1), calendar: calendar)
        var seen = Set<DayKey>()
        return days.filter { $0.day >= start && $0.day <= end && seen.insert($0.day).inserted }.sorted { $0.day < $1.day }
    }

    static func isCounted(_ day: NutritionDay) -> Bool { day.counts && !day.isPaused }

    struct Context {
        var all: [NutritionDay]
        var counted: [NutritionDay]
        var end: DayKey
        var calendar: Calendar

        /// Counted days by date.
        var byDay: [DayKey: NutritionDay] { Dictionary(counted.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a }) }

        /// Consecutive days ending on `end` for which `test` holds (a day that doesn't count ends it).
        func currentRun(_ test: (NutritionDay) -> Bool) -> [DayKey] {
            let lookup = byDay
            var run: [DayKey] = []
            var day = end
            while let entry = lookup[day], test(entry) {
                run.append(day)
                day = day.adding(days: -1, calendar: calendar)
            }
            return run.reversed()
        }

        /// The longest run of consecutive days in the window for which `test` holds.
        func longestRun(_ test: (NutritionDay) -> Bool) -> [DayKey] {
            let lookup = byDay
            var best: [DayKey] = []
            var current: [DayKey] = []
            let start = end.adding(days: -(NutritionPatterns.windowDays - 1), calendar: calendar)
            for day in DayKey.range(start, through: end, calendar: calendar) {
                if let entry = lookup[day], test(entry) {
                    current.append(day)
                    if current.count > best.count { best = current }
                } else {
                    current = []
                }
            }
            return best
        }
    }

    // MARK: Statistics

    static func mean(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }

    static func standardDeviation(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 0 }
        let average = mean(values)
        return (values.map { ($0 - average) * ($0 - average) }.reduce(0, +) / Double(values.count - 1)).squareRoot()
    }

    /// Cohen's d: the difference in means over the pooled standard deviation (a clear difference
    /// with no spread at all counts as large).
    static func effectSize(_ a: [Double], _ b: [Double]) -> Double {
        let difference = mean(a) - mean(b)
        guard a.count > 1, b.count > 1 else { return 0 }
        let pooled = (((Double(a.count) - 1) * pow(standardDeviation(a), 2) + (Double(b.count) - 1) * pow(standardDeviation(b), 2))
            / Double(a.count + b.count - 2)).squareRoot()
        guard pooled > 1e-9 else { return abs(difference) > 1e-9 ? (difference > 0 ? 10 : -10) : 0 }
        return difference / pooled
    }

    /// 0.5 with few samples, 1 from `full` on.
    static func confidence(_ samples: Int, full: Int) -> Double {
        0.5 + 0.5 * min(1, Double(samples) / Double(max(full, 1)))
    }

    static func clamp(_ value: Double) -> Double { min(1, max(0, value)) }
}
