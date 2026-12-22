import Foundation

/// A week at a glance – one model for every place that shows seven days side by side: the Plan
/// tab's week card (the next seven days: day type, planned kcal against the goal), the Week widget
/// (the week so far: average against the goal, days on target) and the watch's week row (days
/// within budget). Per day: what was eaten, what is planned, the day's kcal goal and its day type
/// with where the type comes from. Plain values; the app reads the diary and the plan and builds it.
public struct WeekSummary: Equatable, Sendable {
    /// Where a day's type comes from.
    public enum Source: String, Codable, Sendable, CaseIterable {
        /// Picked by hand for that day (a day-type mark): a filled tile.
        case manual
        /// The plan's weekly schedule (a fixed weekday, else the default type): an outlined tile.
        case schedule
        /// Suggested (a workout that fits the type) but not picked: a dashed tile.
        case suggested
    }

    /// A day's type as the week shows it.
    public struct DayType: Equatable, Codable, Sendable {
        public var id: String
        public var name: String
        /// The type's own emoji, else one that fits its name ("" when none fits).
        public var emoji: String
        public var source: Source
        /// The plan's default type (Rest): the days nothing else claims.
        public var isDefault: Bool

        public init(id: String, name: String, emoji: String = "", source: Source = .schedule, isDefault: Bool = false) {
            self.id = id
            self.name = name
            self.emoji = emoji
            self.source = source
            self.isDefault = isDefault
        }

        /// The emoji, else the first letter of the name ("G").
        public var mark: String {
            emoji.isEmpty ? String(name.prefix(1)).uppercased() : emoji
        }

        /// An SF Symbol for places where an emoji can't be shown in colour (`DayTypeSymbol`).
        public var symbol: String {
            DayTypeSymbol.symbol(emoji: emoji, name: name) ?? DayTypeSymbol.fallback
        }

        /// The type of `day` in `plan`: a mark for that day wins over the schedule (`manual`),
        /// else the fixed weekday or the default type (`schedule`). nil without a set-up plan with
        /// day types, or when no type covers the day.
        public static func resolve(_ plan: CoachPlan, on day: DayKey, marks: [String: String],
                                   calendar: Calendar = .current) -> DayType? {
            guard plan.isSetUp, !plan.dayTypes.isEmpty,
                  let type = plan.dayType(on: day, marks: marks, calendar: calendar) else { return nil }
            let emoji = type.emoji.isEmpty ? CoachPlan.DayType.suggestedEmoji(for: type.name) : type.emoji
            let source: Source = plan.isManualDayType(on: day, marks: marks) ? .manual : .schedule
            return DayType(id: type.id, name: type.name, emoji: emoji, source: source, isDefault: type.schedule == .default)
        }
    }

    /// One diary entry as the summary needs it (skipped entries are left out by the caller).
    public struct Entry: Equatable, Sendable {
        public var day: DayKey
        public var energy: Double
        /// Planned, not eaten yet.
        public var isPlanned: Bool

        public init(day: DayKey, energy: Double, isPlanned: Bool) {
            self.day = day
            self.energy = energy
            self.isPlanned = isPlanned
        }
    }

    /// A day before today, today, or a day still ahead.
    public enum Tense: String, Sendable {
        case past, today, ahead
    }

    /// One day of the week.
    public struct Day: Equatable, Sendable, Identifiable {
        public var day: DayKey
        /// kcal eaten (planned food not counted).
        public var eaten: Double
        /// kcal planned and not eaten yet.
        public var planned: Double
        /// The day's kcal goal; 0 = none.
        public var goal: Double
        /// Eaten entries.
        public var eatenCount: Int
        /// Planned entries.
        public var plannedCount: Int
        public var dayType: DayType?

        public init(day: DayKey, eaten: Double = 0, planned: Double = 0, goal: Double = 0, eatenCount: Int = 0,
                    plannedCount: Int = 0, dayType: DayType? = nil) {
            self.day = day
            self.eaten = eaten
            self.planned = planned
            self.goal = goal
            self.eatenCount = eatenCount
            self.plannedCount = plannedCount
            self.dayType = dayType
        }

        public var id: String { day.rawValue }

        public var hasEaten: Bool { eatenCount > 0 }
        public var hasPlanned: Bool { plannedCount > 0 }
        public var hasGoal: Bool { goal > 0 }
        /// Eaten and planned together: what the day comes to once the plan is eaten.
        public var total: Double { eaten + planned }

        public func tense(today: DayKey) -> Tense {
            day < today ? .past : (day == today ? .today : .ahead)
        }

        /// The day's main number: eaten up to today, planned on a day ahead.
        public func shown(today: DayKey) -> Double {
            tense(today: today) == .ahead ? planned : eaten
        }

        /// The part drawn solid (eaten) and the part drawn as planned (lighter) of the day's goal,
        /// each 0…1 and together at most 1: before today only the eaten part, today both, ahead
        /// only the planned part. Both 0 without a goal.
        public func fractions(today: DayKey) -> (eaten: Double, planned: Double) {
            guard goal > 0 else { return (0, 0) }
            let eatenShare: Double
            let plannedShare: Double
            switch tense(today: today) {
            case .past:
                eatenShare = eaten / goal
                plannedShare = 0
            case .today:
                eatenShare = eaten / goal
                plannedShare = planned / goal
            case .ahead:
                eatenShare = 0
                plannedShare = planned / goal
            }
            let solid = min(1, max(0, eatenShare))
            return (solid, min(1 - solid, max(0, plannedShare)))
        }

        /// Eaten within the kcal band around the goal (`Adherence.isInKcalBand`: ±10 %, at least
        /// ±150 kcal). False with nothing eaten or no goal.
        public var isOnTarget: Bool {
            hasEaten && hasGoal && Adherence.isInKcalBand(eaten: eaten, target: goal)
        }

        /// Eaten no more than the goal plus the band: within budget. False with nothing eaten or
        /// no goal.
        public var isWithinBudget: Bool {
            hasEaten && hasGoal && eaten <= goal + Adherence.kcalBand(target: goal) + 1e-9
        }

        /// More eaten than the goal plus the band.
        public var isOver: Bool {
            hasEaten && hasGoal && eaten > goal + Adherence.kcalBand(target: goal) + 1e-9
        }

        /// Planned beyond the goal plus the band (a day ahead whose plan is too much).
        public var isPlannedOver: Bool {
            hasGoal && total > goal + Adherence.kcalBand(target: goal) + 1e-9
        }
    }

    public var today: DayKey
    public var days: [Day]

    public init(today: DayKey, days: [Day]) {
        self.today = today
        self.days = days
    }

    /// The days `days` from the diary: each entry counts on its day (eaten or planned), `goal`
    /// gives a day's kcal goal (0 = none) and `dayType` its type (nil = none). Entries on other
    /// days are ignored.
    public init(days: [DayKey], today: DayKey, entries: [Entry], goal: (DayKey) -> Double,
                dayType: (DayKey) -> DayType? = { _ in nil }) {
        var byDay: [DayKey: Day] = [:]
        for day in days {
            byDay[day] = Day(day: day, goal: max(0, goal(day)), dayType: dayType(day))
        }
        for entry in entries {
            guard var summary = byDay[entry.day] else { continue }
            if entry.isPlanned {
                summary.planned += entry.energy
                summary.plannedCount += 1
            } else {
                summary.eaten += entry.energy
                summary.eatenCount += 1
            }
            byDay[entry.day] = summary
        }
        self.init(today: today, days: days.compactMap { byDay[$0] })
    }

    // MARK: Which days

    /// `count` days from `start` on (the Plan tab: today and the six after it).
    public static func days(from start: DayKey, count: Int = 7, calendar: Calendar = .current) -> [DayKey] {
        guard count > 0 else { return [] }
        return (0..<count).map { start.adding(days: $0, calendar: calendar) }
    }

    /// The week of `day`, Monday to Sunday (the widget and the watch).
    public static func week(of day: DayKey, calendar: Calendar = .current) -> [DayKey] {
        days(from: day.startOfWeek(calendar: calendar), count: 7, calendar: calendar)
    }

    /// The day `day`, when it is one of the week's.
    public func day(_ day: DayKey) -> Day? {
        days.first { $0.day == day }
    }

    // MARK: Summary

    /// The days up to today with something eaten: the ones the average and the counts are over.
    public var countedDays: [Day] {
        days.filter { $0.day <= today && $0.hasEaten }
    }

    /// The average eaten over `countedDays`; nil when nothing was eaten yet.
    public var averageEaten: Double? {
        let counted = countedDays
        guard !counted.isEmpty else { return nil }
        return counted.map(\.eaten).reduce(0, +) / Double(counted.count)
    }

    /// The average goal over the counted days that have one; nil when none has.
    public var averageGoal: Double? {
        let goals = countedDays.map(\.goal).filter { $0 > 0 }
        guard !goals.isEmpty else { return nil }
        return goals.reduce(0, +) / Double(goals.count)
    }

    /// Counted days eaten within the kcal band (`Day.isOnTarget`).
    public var daysOnTarget: Int {
        countedDays.filter(\.isOnTarget).count
    }

    /// Counted days within budget (`Day.isWithinBudget`).
    public var daysWithinBudget: Int {
        countedDays.filter(\.isWithinBudget).count
    }

    /// kcal planned on the days still ahead.
    public var plannedAhead: Double {
        days.filter { $0.day > today }.map(\.planned).reduce(0, +)
    }

    /// Days ahead with something planned.
    public var daysPlannedAhead: Int {
        days.filter { $0.day > today && $0.hasPlanned }.count
    }

    /// Some day has a day type (a set-up plan with day types).
    public var hasDayTypes: Bool { days.contains { $0.dayType != nil } }

    /// Some day has a kcal goal.
    public var hasGoals: Bool { days.contains(where: \.hasGoal) }

    /// The highest of every day's goal and total: a shared scale for bars drawn against each other
    /// (0 for an empty week).
    public var scale: Double {
        days.map { max($0.goal, $0.total) }.max() ?? 0
    }
}
