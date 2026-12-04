import Foundation

/// The seams between the coach modules. The weight signal feeds the weekly check-in (its input
/// and its saved snapshot), body composition (the weight on an assessment day) and the review
/// checkpoint of the measuring schedule. Pure adapters over values the modules already compute;
/// nothing is stored.

// MARK: - Weight signal → body composition and schedule

extension WeightSignal {
    /// Every morning weight by day in kg (tagged ones included), for
    /// `BodyComposition.weight(on:morningWeights:…)` and `BodyComposition.points`.
    public var morningWeights: [DayKey: Double] { mornings.mapValues(\.kilograms) }

    /// The valid 7-day averages by day from `start` through `end`, for
    /// `BodySchedule.checkpointCrossed(avg7History:…)`.
    public func averageHistory(from start: DayKey, through end: DayKey) -> [DayKey: Double] {
        Dictionary(averages(from: start, through: end).map { ($0.day, $0.kilograms) }, uniquingKeysWith: { first, _ in first })
    }

    /// Body-fat values with their fat and lean mass, each weighed with these morning weights
    /// (mean of the morning weights around the day, else the trend, else the typed weight).
    public func compositionPoints(_ readings: [BodyFatReading], today: DayKey, typedWeight: Double? = nil) -> [BodyCompositionPoint] {
        BodyComposition.points(readings, morningWeights: morningWeights, today: today, typedWeight: typedWeight, calendar: calendar)
    }

    /// The first day the 7-day average reached the review checkpoint of the phase active on
    /// `day` (for `BodySchedule(plan:…, checkpoint:)` and the review card); nil without one.
    public func checkpointCrossing(in plan: CoachPlan, through day: DayKey) -> DayKey? {
        plan.activePhase(on: day).flatMap { checkpointCrossing(of: $0, through: day) }
    }
}

// MARK: - Weight signal → check-in

extension CheckInInput {
    /// Takes the decision rate from the weight signal: kg/week, the days its weigh-ins span, the
    /// untagged morning weigh-ins and the window start. The engine's "gathering" gate then matches
    /// `WeightSignal.Rate.isValid` (14 days, 10 weigh-ins).
    public mutating func use(rate: WeightSignal.Rate) {
        self.rate = rate.kilogramsPerWeek
        windowDays = rate.spanDays
        weighIns = rate.weighIns
        windowStart = rate.window.start
    }

    /// Everything the check-in needs from the weigh-ins on its day, with the plan's rules: the
    /// decision rate and its window (`WeightSignal.rate(on:plan:)`), the body weight for the fat
    /// floor (7-day average, else the trend) and whether the review checkpoint was reached.
    /// - Parameter reviews: the review decisions (phase `DayMark`s with review-keep, review-hold
    ///   or review-cut). The checkpoint stops the check-in until a decision on or after the day
    ///   it was reached; a ceiling review before that doesn't count.
    public mutating func use(signal: WeightSignal, reviews: PhaseReviews = PhaseReviews()) {
        use(rate: signal.rate(on: day, plan: plan))
        if let weight = signal.bodyWeight(on: day)?.kilograms { weightKg = weight }
        let crossing = signal.checkpointCrossing(in: plan, through: day)
        checkpointReached = reviews.checkpointIsOpen(plan.activePhase(on: day)?.id ?? "", crossing: crossing)
    }

    /// The days the adherence gate looks at, oldest first: the decision window up to the day
    /// before the check-in (the check-in day itself is still being logged). Build a
    /// `DayAdherence` for each, sum them with `Adherence.summary` and hand that to `use(window:week:)`.
    public func adherenceDays(calendar: Calendar = .current) -> [DayKey] {
        let start = windowStart ?? CheckInEngine.windowStart(plan: plan, on: day, lastApplied: lastApplied, calendar: calendar)
        let end = day.adding(days: -1, calendar: calendar)
        guard start <= end else { return [] }
        return DayKey.range(start, through: end, calendar: calendar)
    }

    /// "How it went": the 7 days before the check-in day, oldest first, without the days before
    /// the plan was set up (`BodySchedule.setUpDay(of:)`; a plan set up on a Thursday gives
    /// Thursday–Sunday at the first Monday check-in). The set-up day, not the active phase's
    /// start, so the days of the phase before still count after a phase change.
    public func weekDays(calendar: Calendar = .current) -> [DayKey] {
        var start = day.adding(days: -7, calendar: calendar)
        if let setUp = BodySchedule.setUpDay(of: plan, calendar: calendar) { start = max(start, setUp) }
        let end = day.adding(days: -1, calendar: calendar)
        guard start <= end else { return [] }
        return DayKey.range(start, through: end, calendar: calendar)
    }
}

extension CheckInSnapshot {
    /// Takes the weight numbers of the check-in day: the 7-day average and the one a week before
    /// (valid ones only), the decision rate (when valid) and its weigh-ins. When a Health weight
    /// is among them, `usesHealthWeights` is set and `values` leaves them out (they are
    /// recomputed live).
    public mutating func record(_ signal: WeightSignal, plan: CoachPlan) {
        let calendar = signal.calendar
        let rate = signal.rate(on: day, plan: plan)
        avg7 = signal.average(on: day).value
        prevAvg7 = signal.average(on: day.adding(days: -7, calendar: calendar)).value
        self.rate = rate.value
        weighIns = rate.weighIns
        let averages = signal.usesHealth(from: day.adding(days: -(2 * WeightSignal.averageDays - 1), calendar: calendar), through: day)
        usesHealthWeights = rate.usesHealth || averages
    }
}

// MARK: - Measured maintenance for the coach

/// Measured maintenance as the coach uses it (a phase's starting calories, Calculate, "Hold my
/// weight", the gain cap, the check-in's cross-check): `Insights.maintenance` over the 28 days
/// ending on a finished day – never today, which is still being eaten – without the days marked
/// "Log is incomplete". Those count as eaten too little and would pull the number down, so a cut
/// would start deeper than planned. A pause isn't logged at all: the window never spans one –
/// it starts the day after the latest pause and ends the day before one that is still on, so the
/// weight a holiday put on doesn't count against the intake of the logged days (nil while fewer
/// than 14 days remain).
public enum CoachMaintenance {
    /// The last day the window may include: `day`, at most yesterday.
    public static func windowEnd(_ day: DayKey, today: DayKey, calendar: Calendar = .current) -> DayKey {
        min(day, today.adding(days: -1, calendar: calendar))
    }

    /// The days `measured` leaves out of `totals`: incomplete logs and paused days.
    public static func counted(_ totals: [DayTotals], incomplete: Set<DayKey>, plan: CoachPlan) -> [DayTotals] {
        totals.filter { !incomplete.contains($0.day) && !plan.isPaused(on: $0.day) }.sorted { $0.day < $1.day }
    }

    /// The days measured maintenance may look at, ending on `windowEnd(day, today:)`: the end
    /// moves to the day before a pause that is still on then, and nothing counts before the day
    /// after the latest pause that ended before it (`notBefore`; nil without one).
    public static func window(through day: DayKey, today: DayKey, plan: CoachPlan,
                              calendar: Calendar = .current) -> (end: DayKey, notBefore: DayKey?) {
        var end = windowEnd(day, today: today, calendar: calendar)
        if let pause = plan.pause(on: end) { end = pause.start.adding(days: -1, calendar: calendar) }
        let notBefore = plan.pauses.compactMap { pause -> DayKey? in
            guard pause.start <= end, let last = pause.end, last < end else { return nil }
            return last.adding(days: 1, calendar: calendar)
        }.max()
        return (end, notBefore)
    }

    /// Measured maintenance over the 28 days ending on `windowEnd(day, today:)`, never across a
    /// pause (`window(through:today:plan:)`).
    /// - Parameters:
    ///   - totals: the diary totals of the days (any order; others are ignored).
    ///   - weights: the morning weights by day (`WeightSignal.morningWeights`).
    ///   - incomplete: days marked "Log is incomplete".
    public static func measured(totals: [DayTotals], weights: [DayKey: Double], through day: DayKey, today: DayKey,
                                incomplete: Set<DayKey>, plan: CoachPlan, calendar: Calendar = .current) -> Insights.Maintenance? {
        let window = window(through: day, today: today, plan: plan, calendar: calendar)
        return Insights.maintenance(totals: counted(totals, incomplete: incomplete, plan: plan), weights: weights,
                                    today: window.end, notBefore: window.notBefore, calendar: calendar)
    }
}
