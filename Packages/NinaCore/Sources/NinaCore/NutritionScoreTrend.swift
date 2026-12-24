import Foundation

/// Insights' nutrition score card (round 10, wave 2): the last 8 weeks (Monday to Sunday), each
/// the mean of its scored days once it has 4 (`NutritionWeek`), the week the card leads with, and
/// the newest day to open. Weeks without a score have no bar – never 0.
public struct NutritionScoreTrend: Equatable, Sendable {
    /// Weeks the card shows, this week included.
    public static let weekCount = 8

    /// One week of the chart.
    public struct Week: Equatable, Sendable, Identifiable {
        public var monday: DayKey
        public var week: NutritionWeek
        /// This week: it still runs (drawn lighter).
        public var isCurrent: Bool
        /// "3 Nov".
        public var label: String

        public var id: DayKey { monday }
    }

    /// Oldest first; the last one is this week.
    public var weeks: [Week]
    public var today: DayKey
    /// The day the card opens: today once it has a score so far, else yesterday when it has one,
    /// else today ("Log a bit more to see today's score").
    public var latestDay: DayKey
    public var latest: NutritionScore

    /// The first day the card needs scores from: the Monday 7 weeks before this week's.
    public static func firstDay(today: DayKey, calendar: Calendar = .current) -> DayKey {
        today.startOfWeek(calendar: calendar).adding(days: -7 * (weekCount - 1), calendar: calendar)
    }

    /// From the scores of `firstDay(today:)` through today (days without a score may be missing).
    public init(scores: [DayKey: NutritionScore], today: DayKey, calendar: Calendar = .current) {
        self.today = today
        let first = NutritionScoreTrend.firstDay(today: today, calendar: calendar)
        weeks = (0..<NutritionScoreTrend.weekCount).map { index in
            let monday = first.adding(days: 7 * index, calendar: calendar)
            return Week(monday: monday,
                        week: NutritionScoreGlue.week(containing: monday, scores: scores, today: today, calendar: calendar),
                        isCurrent: index == NutritionScoreTrend.weekCount - 1,
                        label: NutritionScoreTrend.label(monday))
        }
        let yesterday = today.adding(days: -1, calendar: calendar)
        let todays = scores[today] ?? NutritionScore(state: .notYet)
        if todays.shownValue != nil {
            latestDay = today
            latest = todays
        } else if let previous = scores[yesterday], previous.shownValue != nil {
            latestDay = yesterday
            latest = previous
        } else {
            latestDay = today
            latest = todays
        }
    }

    /// The week the card leads with: this week once it has a score, else last week; nil while
    /// neither has one.
    public var shown: Week? {
        if let current = weeks.last, current.week.value != nil { return current }
        let previous = weeks.dropLast().last
        return previous?.week.value != nil ? previous : nil
    }

    /// "This week" / "Last week", or "No week scored yet".
    public var title: String {
        shown.map { NutritionScoreCopy.weekTitle(isCurrent: $0.isCurrent) } ?? NutritionScoreCopy.noWeekYet
    }

    /// The line under the number: "5 of 7 days scored"; without a week's score how far this week is.
    public var detail: String {
        if let shown { return NutritionScoreCopy.scoredDays(shown.week) }
        return weeks.last.map { NutritionScoreCopy.weekNeeds($0.week) } ?? NutritionScoreCopy.trendEmpty
    }

    /// Nothing scored at all yet: no week, no day.
    public var isEmpty: Bool {
        latest.shownValue == nil && weeks.allSatisfy { $0.week.scoredDays == 0 }
    }

    /// The weeks for VoiceOver: "Week of 3 Nov: 72, Week of 10 Nov: not scored, …".
    public var spoken: String {
        weeks.map { NutritionScoreCopy.chartValue($0.label, $0.week) }.joined(separator: ", ")
    }

    /// "3 Nov" (English, like the rest of the UI).
    public static func label(_ day: DayKey) -> String {
        "\(day.day) " + months[max(0, min(11, day.month - 1))]
    }

    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
}
