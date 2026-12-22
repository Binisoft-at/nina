import Foundation

/// The body page's weight chart over a long span (round 7, performance): beyond six months, one
/// mark per day means thousands of marks to draw and to compare on every redraw. The span is then
/// shown per calendar week (Monday to Sunday): the lines (7-day average, trend, corridor) as the
/// week's mean, the weigh-in dots as the week's lightest and heaviest morning – so the highs and
/// lows stay visible. Spans of six months or less are drawn day by day, as before. Thinning thinned
/// values changes nothing.
public enum ChartThinning {
    /// Spans longer than this many days are thinned.
    public static let thresholdDays = 180

    /// One value on a day (a line's point, or a weigh-in).
    public struct Value: Equatable, Sendable {
        public var day: DayKey
        public var kilograms: Double

        public init(day: DayKey, kilograms: Double) {
            self.day = day
            self.kilograms = kilograms
        }
    }

    /// The corridor on a day.
    public struct Band: Equatable, Sendable {
        public var day: DayKey
        public var low: Double
        public var high: Double

        public init(day: DayKey, low: Double, high: Double) {
            self.day = day
            self.low = low
            self.high = high
        }
    }

    /// Whether a chart from `start` through `end` is thinned (more than `thresholdDays` days).
    public static func isLong(from start: DayKey, through end: DayKey, calendar: Calendar = .current) -> Bool {
        start.days(to: end, calendar: calendar) > thresholdDays
    }

    /// One point per week: the mean of the week's values, on the day of its middle value (so the
    /// line stays where the data is). `points` in day order.
    public static func weeklyMeans(_ points: [Value], calendar: Calendar = .current) -> [Value] {
        weeks(of: points, day: \.day, calendar: calendar).map { week in
            let mean = week.map(\.kilograms).reduce(0, +) / Double(week.count)
            return Value(day: week[week.count / 2].day, kilograms: mean)
        }
    }

    /// One band per week: the mean of the week's lows and highs, on the day of its middle band.
    public static func weeklyMeans(_ bands: [Band], calendar: Calendar = .current) -> [Band] {
        weeks(of: bands, day: \.day, calendar: calendar).map { week in
            let count = Double(week.count)
            return Band(day: week[week.count / 2].day, low: week.map(\.low).reduce(0, +) / count,
                        high: week.map(\.high).reduce(0, +) / count)
        }
    }

    /// The positions in `points` to keep: per week the lightest and the heaviest value (the first
    /// of equal ones; one when they are the same point), in their order. `points` in day order.
    public static func weeklyExtremes(_ points: [Value], calendar: Calendar = .current) -> [Int] {
        var kept: [Int] = []
        var index = 0
        for week in weeks(of: points, day: \.day, calendar: calendar) {
            let positions = index..<(index + week.count)
            index += week.count
            guard week.count > 2 else {
                kept += positions
                continue
            }
            var lightest = positions.lowerBound
            var heaviest = positions.lowerBound
            for position in positions {
                if points[position].kilograms < points[lightest].kilograms { lightest = position }
                if points[position].kilograms > points[heaviest].kilograms { heaviest = position }
            }
            kept += Set([lightest, heaviest]).sorted()
        }
        return kept
    }

    /// `items` cut into runs of the same week (Monday to Sunday), in their order.
    static func weeks<Item>(of items: [Item], day: (Item) -> DayKey, calendar: Calendar) -> [[Item]] {
        var result: [[Item]] = []
        var current: [Item] = []
        var currentWeek: DayKey?
        for item in items {
            let week = day(item).startOfWeek(calendar: calendar)
            if week != currentWeek, !current.isEmpty {
                result.append(current)
                current = []
            }
            currentWeek = week
            current.append(item)
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}
