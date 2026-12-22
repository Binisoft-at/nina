import Foundation

/// When a widget matters, for the Smart Stack (iPhone stacks and the watch's Smart Stack rotate
/// widgets by the relevance of their timeline entries): Today rises around the main meals that
/// have nothing logged yet and in the evening while water is far behind; Coach during the morning
/// weigh-in, on a day a measurement is due and in the evening while checks are open. A score
/// holds until `until`, the next moment it can change; the providers add an entry there
/// (`timeline(now:adding:)`), so the stack follows without the app.
public enum WidgetRelevance {
    /// A score from 0 (never) to 1, valid until `until`.
    public struct Score: Equatable, Sendable {
        public var score: Float
        public var until: Date

        public init(score: Float, until: Date) {
            self.score = score
            self.until = until
        }

        /// How long it holds from `date` (at least a minute).
        public func duration(from date: Date) -> TimeInterval {
            max(60, until.timeIntervalSince(date))
        }
    }

    /// Around a main meal with nothing logged: from 45 minutes before its time to 60 after.
    public static let mealLead = 45
    public static let mealTail = 60
    /// From 17:00 while water is below half its goal.
    public static let waterEvening = 17 * 60
    /// From 19:00 while daily checks are open.
    public static let checksEvening = 19 * 60

    public static let mealScore: Float = 0.8
    public static let waterScore: Float = 0.5
    public static let weighInScore: Float = 0.9
    public static let measurementScore: Float = 0.7
    public static let checksScore: Float = 0.5
    public static let baseline: Float = 0.1

    // MARK: Today

    /// The Today widget's relevance at `date`. The snapshot is the one shown then (its day and
    /// what is logged there); a file of an older build (no meals) only knows water.
    public static func today(at date: Date, snapshot: TodaySnapshot, calendar: Calendar = .current) -> Score {
        let next = nextChange(after: date, from: todayBoundaries(around: date, snapshot: snapshot, calendar: calendar))
        if isMealTime(at: date, snapshot: snapshot, calendar: calendar) {
            return Score(score: mealScore, until: next)
        }
        if isWaterBehind(at: date, snapshot: snapshot, calendar: calendar) {
            return Score(score: waterScore, until: next)
        }
        return Score(score: baseline, until: next)
    }

    /// A main meal with nothing logged is around its time (`mealLead` before to `mealTail` after).
    public static func isMealTime(at date: Date, snapshot: TodaySnapshot, calendar: Calendar = .current) -> Bool {
        let logged = Set(snapshot.loggedMeals ?? [])
        let now = diaryMinutes(date, snapshot: snapshot, calendar: calendar)
        return mains(snapshot).contains { (slot: MealSlot) -> Bool in
            guard !logged.contains(slot.id) else { return false }
            let time = ClockTime.diaryMinutes(slot.minutes, dayStartHour: snapshot.dayStartHour ?? 0)
            return now >= time - mealLead && now < time + mealTail
        }
    }

    /// In the evening (`waterEvening`) with less than half the day's water.
    public static func isWaterBehind(at date: Date, snapshot: TodaySnapshot, calendar: Calendar = .current) -> Bool {
        guard snapshot.waterGoal > 0, snapshot.water < snapshot.waterGoal / 2 else { return false }
        return diaryMinutes(date, snapshot: snapshot, calendar: calendar) >= waterEvening
    }

    /// The moments on the diary day of `date` (and the next one) where Today's score can change:
    /// each main meal's window start and end, and the water evening.
    public static func todayBoundaries(around date: Date, snapshot: TodaySnapshot, calendar: Calendar = .current) -> [Date] {
        let dayStart = snapshot.dayStartHour ?? 0
        let today = snapshot.today(now: date, calendar: calendar)
        var minutes: [Int] = [waterEvening]
        for slot in mains(snapshot) {
            let time = ClockTime.diaryMinutes(slot.minutes, dayStartHour: dayStart)
            minutes += [time - mealLead, time + mealTail]
        }
        var dates: [Date] = []
        for day in [today, today.adding(days: 1, calendar: calendar)] {
            for minute in minutes {
                dates.append(moment(on: day, diaryMinutes: minute, calendar: calendar))
            }
        }
        return Array(Set(dates)).sorted()
    }

    // MARK: Coach

    /// The Coach widget's relevance at `date`: the weigh-in while it is open, a measurement due
    /// that day, open checks in the evening. Nothing while paused, without a plan or for an
    /// outdated snapshot.
    public static func coach(at date: Date, snapshot: CoachSnapshot, calendar: Calendar = .current) -> Score {
        let shown = snapshot.shown(at: date, calendar: calendar)
        let next = nextChange(after: date, from: coachBoundaries(around: date, snapshot: snapshot, calendar: calendar))
        guard shown.isSetUp, !shown.isOutdated, !shown.isPaused else { return Score(score: baseline, until: next) }
        if shown.needsWeighIn {
            return Score(score: weighInScore, until: next)
        }
        if let measurement = shown.measurement, measurement.isDue(on: shown.day) {
            return Score(score: measurementScore, until: next)
        }
        let now = ClockTime.diaryMinutes(ClockTime.minutes(of: date, calendar: calendar), dayStartHour: snapshot.dayStartHour)
        if !shown.openChecks.isEmpty, now >= checksEvening {
            return Score(score: checksScore, until: next)
        }
        return Score(score: baseline, until: next)
    }

    /// The moments where the Coach score can change: the weigh-in cutoffs, the checks evening and
    /// the day starts of the snapshot's days and the one after.
    public static func coachBoundaries(around date: Date, snapshot: CoachSnapshot, calendar: Calendar = .current) -> [Date] {
        var dates: [Date] = snapshot.days.compactMap(\.weighInUntil)
        let today = snapshot.today(now: date, calendar: calendar)
        for day in [today, today.adding(days: 1, calendar: calendar)] {
            dates.append(day.start(dayStartHour: snapshot.dayStartHour, calendar: calendar))
            dates.append(day.date(minutes: checksEvening, dayStartHour: snapshot.dayStartHour, calendar: calendar))
        }
        return Array(Set(dates)).sorted()
    }

    // MARK: Helpers

    /// The main meals (Snacks aside); none in a file of an older build.
    static func mains(_ snapshot: TodaySnapshot) -> [MealSlot] {
        (snapshot.mealSlots ?? []).filter { $0.id != MealSlot.snack.id }
    }

    /// Minutes of `date` on its diary day (0:30 with a day start of 3 → 24:30).
    static func diaryMinutes(_ date: Date, snapshot: TodaySnapshot, calendar: Calendar) -> Int {
        ClockTime.diaryMinutes(ClockTime.minutes(of: date, calendar: calendar), dayStartHour: snapshot.dayStartHour ?? 0)
    }

    /// The moment `minutes` (diary minutes: past 1440 the night after) on `day`, on the wall clock.
    static func moment(on day: DayKey, diaryMinutes minutes: Int, calendar: Calendar) -> Date {
        day.date(minutes: minutes, calendar: calendar)
    }

    /// The first boundary after `date`; a day later without one.
    static func nextChange(after date: Date, from boundaries: [Date]) -> Date {
        boundaries.first { $0 > date } ?? date.addingTimeInterval(86_400)
    }
}

// MARK: - Timelines with extra moments

extension TodaySnapshot {
    /// The widget's timeline (`timeline(now:)`) with more moments merged in – relevance changes,
    /// the end of an Undo offer: each shows the snapshot as it is then. Sorted, each moment once,
    /// none in the past, at most `limit` (the earliest).
    public func timeline(now: Date, adding extra: [Date], limit: Int = 48, calendar: Calendar = .current) -> [TimelinePoint] {
        var points = timeline(now: now, calendar: calendar)
        let known = Set(points.map(\.date))
        let horizon = points.map(\.date).max() ?? now
        for date in Set(extra) where date > now && date <= horizon && !known.contains(date) {
            points.append(TimelinePoint(date: date, snapshot: current(now: date, calendar: calendar)))
        }
        return Array(points.sorted { $0.date < $1.date }.prefix(max(1, limit)))
    }
}

extension CoachSnapshot {
    /// The coach widget's timeline with more moments merged in (relevance changes), as
    /// `TodaySnapshot.timeline(now:adding:)`.
    public func timeline(now: Date, adding extra: [Date], limit: Int = 48, calendar: Calendar = .current) -> [TimelinePoint] {
        var points = timeline(now: now, calendar: calendar)
        let known = Set(points.map(\.date))
        let horizon = nextReload(after: now, calendar: calendar)
        for date in Set(extra) where date > now && date < horizon && !known.contains(date) {
            points.append(TimelinePoint(date: date, shown: shown(at: date, calendar: calendar)))
        }
        return Array(points.sorted { $0.date < $1.date }.prefix(max(1, limit)))
    }
}
