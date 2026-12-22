import Foundation

// Round 7: what the coach's newer faces need from the snapshot – the weight trend with the plan's
// corridor (the large Coach widget), every check with its state (the Daily Check control), the
// checks as a gauge and a row of dots (Lock Screen and watch face), and the watch's own snapshot
// with the iPhone's Health-aware status.

extension CoachSnapshot {
    /// How many days the trend line covers (four weeks).
    public static let trendDays = 28

    /// The last `trendDays` days of valid averages through today; nil with fewer than two points
    /// (a line needs two).
    static func makeTrend(_ input: Input) -> [TrendPoint]? {
        let first = input.today.adding(days: -(trendDays - 1), calendar: input.calendar)
        let points = input.trend
            .filter { $0.day >= first && $0.day <= input.today && $0.kilograms.isFinite }
            .sorted { $0.day < $1.day }
            .map { TrendPoint(day: $0.day, average: $0.kilograms) }
        return points.count >= 2 ? points : nil
    }

    /// Every check of the plan with today's state, in the strip's order (the meal slots' times);
    /// nil without a set-up plan or without checks.
    static func makeAllChecks(_ input: Input) -> [Check]? {
        let plan = input.plan
        guard plan.isSetUp, !plan.checks.isEmpty else { return nil }
        let sorted = plan.checks.enumerated().sorted { lhs, rhs in
            let left = CoachBoard.timingOrder(lhs.element.timing, input.mealSlots)
            let right = CoachBoard.timingOrder(rhs.element.timing, input.mealSlots)
            if left.group != right.group { return left.group < right.group }
            if left.minutes != right.minutes { return left.minutes < right.minutes }
            return lhs.offset < rhs.offset
        }
        return sorted.map { _, check -> Check in
            let state: CoachBoard.StripItem.State
            switch input.checkStates[check.id] {
            case .done?: state = .done
            case .skipped?: state = .skipped
            case nil: state = .open
            }
            return Check(id: check.id, name: check.name, emoji: check.emoji, dose: check.dose.trimmingCharacters(in: .whitespaces),
                         state: state, isOptional: check.isOptional)
        }
    }

    // MARK: The Daily Check control

    /// The check `id` as a control shows it at `now`: its state on the diary day `now` falls on
    /// (open on a day the snapshot doesn't know), with the taps that wait for the app. nil for a
    /// check the plan doesn't have (deleted, or a file of an older build).
    public func controlCheck(id: String, at now: Date, pending: [WidgetAction] = [], calendar: Calendar = .current) -> Check? {
        let today = today(now: now, calendar: calendar)
        let known = allChecks ?? days.flatMap(\.checks)
        guard var check = known.first(where: { $0.id == id }) else { return nil }
        if today.rawValue != day {
            // Another day: what is stored for it (tomorrow's due checks are open), else open.
            check.state = days.first { $0.day == today.rawValue }?.checks.first { $0.id == id }?.state ?? .open
        }
        let undone = WidgetActionQueue.undone(in: pending)
        for action in pending where action.day == today.rawValue && !undone.contains(action.id) {
            guard case .setCheck(let checkID, let done) = action.kind, checkID == id, check.state != .skipped else { continue }
            check.state = done ? .done : .open
        }
        return check
    }

    /// The checks a control can be set to: every check of the plan (the ones due today first is
    /// the strip's order already).
    public var controlChecks: [Check] {
        allChecks ?? days.first?.checks ?? []
    }

    // MARK: The watch's own snapshot

    /// The snapshot with the iPhone's status line (`WatchSnapshotRelay.PhoneCoach.status`, typed and
    /// Health weigh-ins together) in place of the watch's own numbers: the average, the rate, the
    /// words and the tone. The pace corridor and the phase stay the watch's (they come from the plan
    /// both share); the trend line, made from typed weigh-ins only, is left out – it would disagree
    /// with the iPhone's average. Written to the watch's own App Group only (device-only).
    public func usingPhoneStatus(_ status: WatchCoach.Status) -> CoachSnapshot {
        var snapshot = self
        let own = weight
        snapshot.weight = Weight(average: status.average, rate: status.rate, word: CoachSnapshot.word(fromLine: status.word),
                                 line: status.word, tone: Tone(rawValue: status.tone.rawValue) ?? .neutral,
                                 phaseName: own?.phaseName, pace: own?.pace)
        snapshot.trend = nil
        return snapshot
    }

    /// The short word of a status line: "New targets since Tue · first look Mon 21 Jan" → "New
    /// targets", "Paused · until 12 Feb" → "Paused", a status title stays as it is. nil for nil or "".
    public static func word(fromLine line: String?) -> String? {
        guard let line = line?.trimmingCharacters(in: .whitespaces), !line.isEmpty else { return nil }
        if line.hasPrefix("New targets") { return "New targets" }
        if line.hasPrefix("Paused") { return "Paused" }
        return line.components(separatedBy: " · ").first ?? line
    }

    /// The morning weigh-in counts as done on the watch's diary day `day`: the iPhone saw one in
    /// Apple Health that morning (`WatchSnapshotRelay.PhoneCoach.healthMorning`). The day's
    /// weigh-in is no longer asked for.
    public func weighedIn(on day: DayKey) -> CoachSnapshot {
        var snapshot = self
        snapshot.days = days.map { (stored: Day) -> Day in
            guard stored.day == day.rawValue else { return stored }
            var changed = stored
            changed.weighInUntil = nil
            return changed
        }
        return snapshot
    }
}

// MARK: - The checks at a glance

extension CoachSnapshot.Shown {
    /// The checks handled (done or "not today") and the day's total: "2/4".
    public var checksProgress: (handled: Int, total: Int) {
        (checks.count - openChecks.count, checks.count)
    }

    /// "2/4"; nil without checks.
    public var checksFraction: String? {
        guard !checks.isEmpty else { return nil }
        let progress = checksProgress
        return "\(progress.handled)/\(progress.total)"
    }

    /// The small round face (Lock Screen, watch face): what matters most right now.
    public enum Glance: Equatable, Sendable {
        /// Nothing written yet, or no plan: the coach's figure and "Nina".
        case empty
        /// Coaching is paused.
        case paused
        /// The morning weigh-in is still open.
        case weighIn
        /// The checks as a gauge: handled of total.
        case checks(handled: Int, total: Int)
        /// A measurement due today (or overdue): its symbol.
        case measure(symbol: String)
        /// The day type (its symbol) with the pace word.
        case dayType
    }

    /// Weigh-in first (it has a cutoff), then the checks while any are open, then a measurement
    /// that is due, then the checks all done, else the day type.
    public var glance: Glance {
        guard isSetUp, !isOutdated else { return .empty }
        if isPaused { return .paused }
        if needsWeighIn { return .weighIn }
        let progress = checksProgress
        if progress.total > 0, progress.handled < progress.total {
            return .checks(handled: progress.handled, total: progress.total)
        }
        if let measurement, measurement.isDue(on: day) { return .measure(symbol: measurement.symbol) }
        if progress.total > 0 { return .checks(handled: progress.handled, total: progress.total) }
        return .dayType
    }

    /// VoiceOver for the round face: "2 of 4 checks done", "Weigh in this morning".
    public var glanceSpoken: String {
        switch glance {
        case .empty: return isSetUp ? "Coach. Open Nina for today." : "Coach. Set up your plan in Nina."
        case .paused: return "Coaching is paused"
        case .weighIn: return "Weigh in this morning"
        case .checks(let handled, let total):
            return handled == total ? "All \(total) \(total == 1 ? "check" : "checks") done"
                : "\(handled) of \(total) \(total == 1 ? "check" : "checks") done"
        case .measure:
            return [measurement?.title, measurement.map { $0.whenText(on: day) }].compactMap { $0 }.joined(separator: ", ")
        case .dayType:
            return [dayType?.title, weight?.word].compactMap { $0 }.joined(separator: ", ")
        }
    }

    /// The dots of the rectangular face: each check done (or not today) or open, at most `limit`,
    /// with how many more there are.
    public func checkDots(limit: Int = 6) -> (dots: [Bool], more: Int) {
        let shown = checks.prefix(max(0, limit)).map { !$0.isOpen }
        return (Array(shown), max(0, checks.count - shown.count))
    }

    /// The rows of a face with room for `slots` checks: every check in the strip's order, but when
    /// they don't all fit, the open ones first (the done ones fill what is left), then back in order.
    public func checkRows(slots: Int) -> [CoachSnapshot.Check] {
        guard slots > 0 else { return [] }
        guard checks.count > slots else { return checks }
        let indexed = Array(checks.enumerated())
        let open = indexed.filter { $0.element.isOpen }
        let handled = indexed.filter { !$0.element.isOpen }
        let chosen = Array((open + handled).prefix(slots))
        return chosen.sorted { $0.offset < $1.offset }.map(\.element)
    }
}

// MARK: - The trend chart

/// The large Coach widget's trend line: the 7-day averages of the last four weeks scaled into a
/// unit square (x: the days from the first point to today, y: 0 at the bottom), with the plan's
/// corridor (the on-track band of the phase's rate) projected from the first point. The line and
/// the corridor's end both fit, with `padding` kg above and below.
public struct CoachTrendChart: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// The averages, left to right.
    public var line: [Point]
    /// The corridor's lower and upper edge at the start (x 0) and at the end (x 1); empty
    /// without a pace.
    public var bandLow: [Point]
    public var bandHigh: [Point]
    /// The kilograms at the bottom and the top of the square.
    public var low: Double
    public var high: Double
    /// The first and the last average.
    public var first: Double
    public var last: Double
    /// Days from the first point to the last.
    public var days: Int

    /// nil with fewer than two points (or no span between them).
    public init?(trend: [CoachSnapshot.TrendPoint], pace: CoachSnapshot.Pace?, padding: Double = 0.3,
                 calendar: Calendar = .current) {
        let points = trend.compactMap { (point: CoachSnapshot.TrendPoint) -> (day: DayKey, kg: Double)? in
            guard let day = point.dayKey, point.average.isFinite else { return nil }
            return (day, point.average)
        }.sorted { $0.day < $1.day }
        guard points.count >= 2, let start = points.first, let end = points.last else { return nil }
        let span = start.day.days(to: end.day, calendar: calendar)
        guard span > 0 else { return nil }
        let weeks = Double(span) / 7
        // The corridor's end is in the frame too, so the band is never cut flat at the top or bottom.
        let corridorEnd: [Double] = pace.map { (pace: CoachSnapshot.Pace) -> [Double] in
            [start.kg + pace.corridorLow * weeks, start.kg + pace.corridorHigh * weeks].filter(\.isFinite)
        } ?? []
        let values = points.map(\.kg) + corridorEnd
        let pad = padding.isFinite ? max(0, padding) : 0
        let low = (values.min() ?? start.kg) - pad
        let high = (values.max() ?? start.kg) + pad
        let range = max(high - low, 0.1)
        func y(_ kg: Double) -> Double { (kg - low) / range }
        line = points.map { Point(x: Double(start.day.days(to: $0.day, calendar: calendar)) / Double(span), y: y($0.kg)) }
        if let pace {
            bandLow = [Point(x: 0, y: y(start.kg)), Point(x: 1, y: y(start.kg + pace.corridorLow * weeks))]
            bandHigh = [Point(x: 0, y: y(start.kg)), Point(x: 1, y: y(start.kg + pace.corridorHigh * weeks))]
        } else {
            bandLow = []
            bandHigh = []
        }
        self.low = low
        self.high = low + range
        first = start.kg
        last = end.kg
        days = span
    }

    /// The last average sits inside the corridor (nil without one).
    public var endsInCorridor: Bool? {
        guard let low = bandLow.last, let high = bandHigh.last, let end = line.last else { return nil }
        return end.y >= min(low.y, high.y) - 1e-9 && end.y <= max(low.y, high.y) + 1e-9
    }

    /// "Weight trend over 4 weeks: from 74.0 to 74.6 kilograms, in range". `number` writes kg with
    /// fixed decimals.
    public func spoken(word: String?, number: (Double, Int) -> String = CoachSnapshot.fixed) -> String {
        let weeks = max(1, Int((Double(days) / 7).rounded()))
        var text = "Weight trend over \(weeks) \(weeks == 1 ? "week" : "weeks"): from \(number(first, 1)) to \(number(last, 1)) kilograms"
        if let word, !word.isEmpty { text += ", " + word.lowercased() }
        return text
    }
}
