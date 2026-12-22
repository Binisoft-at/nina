import Foundation

// The Week widget (round 7): seven mini rings, Monday to Sunday like the app's week strip, with
// the week's average against the goal and the days on target. The app writes the other days of
// today's week into today's snapshot (`TodaySnapshot.week`); today's ring is the snapshot's own
// numbers, so a glass or a usual logged from a widget shows in it at once. The rules are the app's:
// the average is over the finished days with something eaten ("Week avg" on Today), a day is on
// target within the kcal band around its goal (`Adherence.isInKcalBand`: ±10 %, at least ±150 kcal).

extension TodaySnapshot {
    /// One other day of today's week in the file: eaten and planned kcal, its goal and day type.
    public struct WeekDay: Codable, Equatable, Sendable {
        /// `DayKey` raw value.
        public var day: String
        /// kcal eaten (planned food not counted).
        public var eaten: Double
        /// kcal planned and not eaten yet.
        public var planned: Double
        /// The day's kcal goal; 0 = none.
        public var goal: Double
        /// Eaten entries that day (0: nothing logged).
        public var entries: Int
        /// The day type's emoji ("" or nil without one).
        public var dayTypeEmoji: String?
        public var dayTypeName: String?

        public init(day: DayKey, eaten: Double, planned: Double = 0, goal: Double, entries: Int, dayTypeEmoji: String? = nil,
                    dayTypeName: String? = nil) {
            self.day = day.rawValue
            self.eaten = eaten.isFinite ? max(0, eaten) : 0
            self.planned = planned.isFinite ? max(0, planned) : 0
            self.goal = goal.isFinite ? max(0, goal) : 0
            self.entries = max(0, entries)
            self.dayTypeEmoji = dayTypeEmoji
            self.dayTypeName = dayTypeName
        }

        public var dayKey: DayKey? { DayKey(day) }
    }

    /// The file's week after the day changed without the app (`emptied(for:)`): the day that ended
    /// joins the finished days, the new day leaves the list (its numbers are the snapshot's), and
    /// days outside the new day's week drop out – a new week starts empty. nil stays nil (a file
    /// without a week).
    public func shiftedWeek(to newDay: DayKey, calendar: Calendar = .current) -> [WeekDay]? {
        guard let stored = week, let today = DayKey(day), newDay != today else { return week }
        let ended = WeekDay(day: today, eaten: energy, planned: plannedEnergy ?? 0, goal: energyGoal,
                            entries: energy > 0 ? max(1, loggedMeals?.count ?? 1) : 0, dayTypeEmoji: dayTypeEmoji,
                            dayTypeName: dayTypeName)
        let start = newDay.startOfWeek(calendar: calendar)
        let end = start.adding(days: 6, calendar: calendar)
        return (stored.filter { $0.day != ended.day } + [ended])
            .filter { (item: WeekDay) -> Bool in
                guard let key = item.dayKey else { return false }
                return key >= start && key <= end && key != newDay
            }
            .sorted { $0.day < $1.day }
    }
}

/// The week as the Week widget draws it.
public struct WidgetWeek: Equatable, Sendable {
    /// Before today, today, or still ahead.
    public enum Tense: String, Sendable {
        case past, today, ahead
    }

    /// One column: the weekday's letter and the day's ring.
    public struct Day: Equatable, Sendable, Identifiable {
        public var day: DayKey
        /// "M", "T", "W" … (Monday first).
        public var letter: String
        public var tense: Tense
        public var eaten: Double
        public var planned: Double
        public var goal: Double
        /// Something eaten that day.
        public var hasEaten: Bool
        public var dayTypeEmoji: String?
        public var dayTypeName: String?

        public init(day: DayKey, letter: String, tense: Tense, eaten: Double, planned: Double, goal: Double, hasEaten: Bool,
                    dayTypeEmoji: String? = nil, dayTypeName: String? = nil) {
            self.day = day
            self.letter = letter
            self.tense = tense
            self.eaten = eaten
            self.planned = planned
            self.goal = goal
            self.hasEaten = hasEaten
            self.dayTypeEmoji = dayTypeEmoji
            self.dayTypeName = dayTypeName
        }

        public var id: String { day.rawValue }

        /// eaten / goal for the ring (can pass 1: the over lap); 0 without a goal.
        public var fraction: Double { goal > 0 ? eaten / goal : 0 }

        /// (eaten + planned) / goal: the planned beads ahead of the arc (today and days ahead).
        public var plannedFraction: Double {
            guard goal > 0, planned > 0, tense != .past else { return 0 }
            return (eaten + planned) / goal
        }

        /// Eaten within the kcal band around the goal.
        public var isOnTarget: Bool {
            hasEaten && goal > 0 && Adherence.isInKcalBand(eaten: eaten, target: goal)
        }

        /// Eaten past the goal and its band.
        public var isOver: Bool {
            hasEaten && goal > 0 && eaten > goal + Adherence.kcalBand(target: goal) + 1e-9
        }
    }

    public var today: DayKey
    /// Monday to Sunday.
    public var days: [Day]
    /// The file has the week (an older build's file, or one written before the app ran, has only today).
    public var isKnown: Bool

    public init(today: DayKey, days: [Day], isKnown: Bool = true) {
        self.today = today
        self.days = days
        self.isKnown = isKnown
    }

    /// The week of the snapshot's day: the file's other days and today from the snapshot itself
    /// (`snapshot` as the widget shows it, with the taps that wait for the app).
    public init(snapshot: TodaySnapshot, calendar: Calendar = .current) {
        let today = DayKey(snapshot.day) ?? DayKey(date: snapshot.updatedAt, calendar: calendar)
        let start = today.startOfWeek(calendar: calendar)
        var stored: [String: TodaySnapshot.WeekDay] = [:]
        for item in snapshot.week ?? [] { stored[item.day] = item }
        let days = (0..<7).map { (offset: Int) -> Day in
            let day = start.adding(days: offset, calendar: calendar)
            let letter = String(Weekdays.shortNames[offset].prefix(1))
            if day == today {
                let eatenSomething = snapshot.energy > 0 || !(snapshot.loggedMeals ?? []).isEmpty
                return Day(day: day, letter: letter, tense: .today, eaten: snapshot.energy, planned: snapshot.plannedEnergy ?? 0,
                           goal: snapshot.energyGoal, hasEaten: eatenSomething, dayTypeEmoji: snapshot.dayTypeEmoji,
                           dayTypeName: snapshot.dayTypeName)
            }
            let tense: Tense = day < today ? .past : .ahead
            guard let item = stored[day.rawValue] else {
                return Day(day: day, letter: letter, tense: tense, eaten: 0, planned: 0, goal: 0, hasEaten: false)
            }
            return Day(day: day, letter: letter, tense: tense, eaten: item.eaten, planned: item.planned, goal: item.goal,
                       hasEaten: item.entries > 0, dayTypeEmoji: item.dayTypeEmoji, dayTypeName: item.dayTypeName)
        }
        self.init(today: today, days: days, isKnown: snapshot.week != nil)
    }

    /// The finished days with something eaten: what the average and the count are over.
    public var countedDays: [Day] {
        days.filter { $0.tense == .past && $0.hasEaten }
    }

    /// The average eaten over the counted days; nil before a finished day with a log.
    public var averageEaten: Double? {
        let counted = countedDays
        guard !counted.isEmpty else { return nil }
        return counted.map(\.eaten).reduce(0, +) / Double(counted.count)
    }

    /// The average goal of the counted days that have one; nil when none has.
    public var averageGoal: Double? {
        let goals = countedDays.map(\.goal).filter { $0 > 0 }
        guard !goals.isEmpty else { return nil }
        return goals.reduce(0, +) / Double(goals.count)
    }

    /// Counted days within the band around their goal.
    public var daysOnTarget: Int { countedDays.filter(\.isOnTarget).count }

    /// The average against the goal: on target, over or under the band (nil without both).
    public var averageTone: Tone? {
        guard let eaten = averageEaten, let goal = averageGoal else { return nil }
        if Adherence.isInKcalBand(eaten: eaten, target: goal) { return .onTarget }
        return eaten > goal ? .over : .under
    }

    public enum Tone: String, Sendable {
        case onTarget, over, under
    }

    /// The day's column (today's for `today`).
    public func day(_ key: DayKey) -> Day? { days.first { $0.day == key } }

    /// "Week avg 2,357 of 2,433 kcal" (`energy` writes kcal without the unit); "Week avg 2,357 kcal"
    /// without goals; nil before a finished day with a log.
    public func averageLine(energy: (Double) -> String) -> String? {
        guard let eaten = averageEaten else { return nil }
        guard let goal = averageGoal else { return "Week avg \(energy(eaten)) kcal" }
        return "Week avg \(energy(eaten)) of \(energy(goal)) kcal"
    }

    /// "5 of 6 days on target" ("1 day on target" for one counted day); nil before a counted day.
    public var targetLine: String? {
        let counted = countedDays.count
        guard counted > 0, countedDays.contains(where: { $0.goal > 0 }) else { return nil }
        if counted == 1 { return daysOnTarget == 1 ? "On target" : "Not on target" }
        return "\(daysOnTarget) of \(counted) days on target"
    }

    /// VoiceOver: "This week: average 2,357 of 2,433 kilocalories, 5 of 6 days on target";
    /// "This week: no finished day logged yet" before one.
    public func spoken(energy: (Double) -> String) -> String {
        guard let eaten = averageEaten else { return "This week: no finished day logged yet" }
        var text = "This week: average \(energy(eaten))"
        if let goal = averageGoal { text += " of \(energy(goal))" }
        text += " kilocalories"
        if let line = targetLine { text += ", " + line.lowercased() }
        return text
    }

    /// The highest of every day's goal and eaten plus planned: a shared scale for the small face's bars.
    public var scale: Double {
        days.map { max($0.goal, $0.eaten + ($0.tense == .past ? 0 : $0.planned)) }.max() ?? 0
    }
}
