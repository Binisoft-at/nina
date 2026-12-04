import Foundation

/// Where a plan's phases sit on one bar (round 6: the phase timeline on My Plan and the phase
/// review): each phase's span as fractions of the whole, its stage, and where today is.
///
/// Dates fill in from the neighbours: a phase without a start begins after the one before it;
/// an open end runs on to the next phase's start, else `openWeeks` past its start – and a
/// running phase without an end reaches at least `runningLookAheadDays` past today, so "you are
/// here" never sits at its very end. Today is always inside the span. At most `maxPhases` are
/// shown: the oldest finished ones drop out first.
public struct PlanTimeline: Equatable, Sendable {
    public enum Stage: Equatable, Sendable {
        case done
        /// Running, with the share of it that has passed (0…1).
        case running(Double)
        case planned
    }

    public struct Segment: Equatable, Sendable, Identifiable {
        /// The phase id.
        public var id: String
        /// The first and last day drawn (the phase's own dates where it has them).
        public var from: DayKey
        public var through: DayKey
        /// The phase has an end date of its own (else `through` is filled in).
        public var hasEnd: Bool
        /// Where the segment starts and ends along the bar (0…1).
        public var start: Double
        public var end: Double
        public var stage: Stage
    }

    public var segments: [Segment]
    /// Where today is along the bar (0…1): the middle of today's slot.
    public var today: Double
    /// The first and last day of the bar.
    public var first: DayKey
    public var last: DayKey

    /// How long an open-ended phase is drawn when nothing follows it.
    public static let openWeeks = 12
    /// A running phase without an end reaches at least this far past today.
    public static let runningLookAheadDays = 28
    /// The most phases on one bar.
    public static let maxPhases = 6

    /// The bar for `plan` on `today`; nil without phases.
    public static func layout(_ plan: CoachPlan, today: DayKey, calendar: Calendar = .current) -> PlanTimeline? {
        guard !plan.phases.isEmpty else { return nil }
        let activeID = plan.activePhase(on: today)?.id
        let far = DayKey(year: 9999, month: 12, day: 31)
        // Start order; phases without a start keep their place after the ones before them.
        let ordered = plan.phases.enumerated().sorted { (left, right) in
            let a = left.element.start ?? far, b = right.element.start ?? far
            return a == b ? left.offset < right.offset : a < b
        }.map { (item: (offset: Int, element: CoachPlan.Phase)) -> CoachPlan.Phase in item.element }

        // Pass 1: every start.
        var starts: [DayKey] = []
        for (index, phase) in ordered.enumerated() {
            if let start = phase.start {
                starts.append(start)
            } else if index > 0 {
                let previous = ordered[index - 1]
                let after = previous.end.map { $0.adding(days: 1, calendar: calendar) }
                    ?? starts[index - 1].adding(days: openWeeks * 7, calendar: calendar)
                starts.append(max(after, starts[index - 1]))
            } else {
                starts.append(today)
            }
        }

        // Pass 2: every end (the last day drawn).
        var segments: [Segment] = []
        for (index, phase) in ordered.enumerated() {
            let start = starts[index]
            var through: DayKey
            if let end = phase.end {
                through = end
            } else if index + 1 < starts.count, starts[index + 1] > start {
                through = starts[index + 1].adding(days: -1, calendar: calendar)
            } else {
                through = start.adding(days: openWeeks * 7 - 1, calendar: calendar)
            }
            let isRunning = phase.id == activeID
            if isRunning, phase.end == nil {
                through = max(through, today.adding(days: runningLookAheadDays, calendar: calendar))
            }
            through = max(through, start)
            let stage: Stage
            if isRunning {
                let total = Double(start.days(to: through, calendar: calendar) + 1)
                let passed = Double(start.days(to: today, calendar: calendar) + 1)
                stage = .running(min(max(passed / total, 0), 1))
            } else if phase.status == .done || (phase.isStarted && start <= today) {
                // Started and no longer the one in force (a later one took over); one started
                // for a day still to come (Hold from tomorrow) is drawn as planned.
                stage = .done
            } else {
                stage = .planned
            }
            segments.append(Segment(id: phase.id, from: start, through: through, hasEnd: phase.end != nil,
                                    start: 0, end: 0, stage: stage))
        }

        // At most `maxPhases`: the oldest finished phases go first, then the latest planned ones.
        while segments.count > maxPhases, let index = segments.firstIndex(where: { $0.stage == .done }) {
            segments.remove(at: index)
        }
        if segments.count > maxPhases { segments = Array(segments.prefix(maxPhases)) }

        let first = min(segments.map(\.from).min() ?? today, today)
        let last = max(segments.map(\.through).max() ?? today, today)
        let total = Double(first.days(to: last, calendar: calendar) + 1)
        for index in segments.indices {
            let from = Double(first.days(to: segments[index].from, calendar: calendar))
            let through = Double(first.days(to: segments[index].through, calendar: calendar) + 1)
            segments[index].start = min(max(from / total, 0), 1)
            segments[index].end = min(max(through / total, 0), 1)
        }
        let todayPosition = (Double(first.days(to: today, calendar: calendar)) + 0.5) / total
        return PlanTimeline(segments: segments, today: min(max(todayPosition, 0), 1), first: first, last: last)
    }
}
