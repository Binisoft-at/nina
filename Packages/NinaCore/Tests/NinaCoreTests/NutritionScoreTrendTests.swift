import Foundation
import Testing
@testable import NinaCore

// Insights' nutrition score card (round 10, wave 2): 8 Monday-to-Sunday weeks ending with this
// one, a week's mean only from 4 scored days, this week first once it has one, and the day the
// card opens (today's so far, else yesterday's).

private var trendCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    calendar.firstWeekday = 2
    return calendar
}

/// A Thursday.
private let trendToday = DayKey(year: 2030, month: 3, day: 14)

private func finalScore(_ value: Double) -> NutritionScore { NutritionScore(state: .final, value: value, coverage: 90) }

@Suite("Nutrition score trend")
struct NutritionScoreTrendTests {
    @Test func eightWeeksEndingWithThisOne() {
        let cal = trendCalendar
        let first = NutritionScoreTrend.firstDay(today: trendToday, calendar: cal)
        #expect(first == DayKey(year: 2030, month: 1, day: 21)) // a Monday, 7 weeks before 11 Mar
        let trend = NutritionScoreTrend(scores: [:], today: trendToday, calendar: cal)
        #expect(trend.weeks.count == 8)
        #expect(trend.weeks.first?.monday == first)
        #expect(trend.weeks.last?.monday == DayKey(year: 2030, month: 3, day: 11))
        #expect(trend.weeks.map(\.isCurrent) == [false, false, false, false, false, false, false, true])
        #expect(trend.weeks.first?.label == "21 Jan")
        #expect(trend.weeks.last?.label == "11 Mar")
        // Nothing scored: no week, no day, and never a 0.
        #expect(trend.isEmpty)
        #expect(trend.shown == nil)
        #expect(trend.title == "No week scored yet")
        #expect(trend.weeks.allSatisfy { $0.week.value == nil })
        #expect(trend.latestDay == trendToday)
        #expect(trend.latest.state == .notYet)
        #expect(trend.spoken.hasPrefix("Week of 21 Jan: not scored, Week of 28 Jan: not scored"))
    }

    @Test func aWeekNeedsFourScoredDays() {
        let cal = trendCalendar
        var scores: [DayKey: NutritionScore] = [:]
        // Last week (4–10 Mar): five scored days, a not-scored one and one without anything.
        for (offset, value) in [(0, 70.0), (1, 80), (2, 60), (3, 75), (5, 65)] {
            scores[DayKey(year: 2030, month: 3, day: 4 + offset)] = finalScore(value)
        }
        scores[DayKey(year: 2030, month: 3, day: 8)] = NutritionScore(state: .notScored(.tooLittleLogged))
        // This week (11–14 Mar): Monday to Wednesday scored – three, too few.
        for day in 11...13 { scores[DayKey(year: 2030, month: 3, day: day)] = finalScore(90) }
        let trend = NutritionScoreTrend(scores: scores, today: trendToday, calendar: cal)
        let last = trend.weeks[6]
        #expect(last.week.scoredDays == 5 && last.week.days == 7)
        #expect(last.week.rounded == 70)
        let current = trend.weeks[7]
        #expect(current.week.scoredDays == 3 && current.week.days == 3)
        #expect(current.week.value == nil)
        // Last week leads while this one has no mean yet.
        #expect(trend.shown?.monday == DayKey(year: 2030, month: 3, day: 4))
        #expect(trend.title == "Last week")
        #expect(trend.detail == "5 of 7 days scored")
        #expect(NutritionScoreCopy.weekValue(last.week) == "70 · Good")
        #expect(!trend.isEmpty)
        #expect(trend.spoken.hasSuffix("Week of 4 Mar: 70, Week of 11 Mar: not scored"))

        // A fourth day this week: this week leads.
        scores[DayKey(year: 2030, month: 3, day: 10)] = finalScore(70)
        scores[DayKey(year: 2030, month: 3, day: 14)] = NutritionScore(state: .soFar, value: 50, coverage: 40)
        var fourth = scores
        fourth[DayKey(year: 2030, month: 3, day: 15)] = finalScore(90) // Friday: the fourth scored day
        let later = NutritionScoreTrend(scores: fourth, today: DayKey(year: 2030, month: 3, day: 16), calendar: cal)
        #expect(later.weeks[7].week.scoredDays == 4)
        #expect(later.shown?.isCurrent == true)
        #expect(later.title == "This week")
        #expect(later.detail == "4 of 5 days scored")
    }

    @Test func withoutAWeeksScoreTheCardSaysHowFarThisWeekIs() {
        let cal = trendCalendar
        let scores = [DayKey(year: 2030, month: 3, day: 12): finalScore(72),
                      DayKey(year: 2030, month: 3, day: 13): finalScore(68)]
        let trend = NutritionScoreTrend(scores: scores, today: trendToday, calendar: cal)
        #expect(trend.shown == nil)
        #expect(trend.title == "No week scored yet")
        #expect(trend.detail == "A week's score needs 4 scored days – 2 so far.")
        #expect(!trend.isEmpty)
        #expect(NutritionScoreCopy.weekNeeds(NutritionWeek(value: nil, scoredDays: 1, days: 3)) == "A week's score needs 4 scored days – 1 so far.")
        #expect(NutritionScoreCopy.scoredDays(NutritionWeek(value: nil, scoredDays: 1, days: 1)) == "1 of 1 day scored")
    }

    @Test func theCardOpensTodaysScoreSoFarElseYesterdays() {
        let cal = trendCalendar
        let yesterday = trendToday.adding(days: -1, calendar: cal)
        var scores = [yesterday: finalScore(74)]
        scores[trendToday] = NutritionScore(state: .notYet, energy: 300, needed: 667)
        let morning = NutritionScoreTrend(scores: scores, today: trendToday, calendar: cal)
        #expect(morning.latestDay == yesterday)
        #expect(morning.latest.rounded == 74)

        scores[trendToday] = NutritionScore(state: .soFar, value: 61, coverage: 50)
        let noon = NutritionScoreTrend(scores: scores, today: trendToday, calendar: cal)
        #expect(noon.latestDay == trendToday)
        #expect(noon.latest.state == .soFar)

        // Yesterday not scored: today, even before its score.
        let quiet = NutritionScoreTrend(scores: [yesterday: NutritionScore(state: .notScored(.nothingLogged)),
                                                 trendToday: NutritionScore(state: .notYet)],
                                        today: trendToday, calendar: cal)
        #expect(quiet.latestDay == trendToday)
        #expect(quiet.latest.state == .notYet)
    }
}
