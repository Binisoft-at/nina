import Foundation
import Testing
@testable import NinaCore

// The week at a glance (Plan's week card, the Week widget, the watch's week row): what was eaten,
// what is planned, each day's goal and its day type with its source. All numbers are made up.

@Suite("Week summary")
struct WeekSummaryTests {
    static func day(_ raw: String) -> DayKey { DayKey(raw)! }

    let calendar = Calendar(identifier: .gregorian)
    /// A Wednesday.
    let today = WeekSummaryTests.day("2030-01-02")

    let plan = CoachPlan(dayTypes: [
        CoachPlan.DayType(id: "gym", name: "Gym", emoji: "🏋️", schedule: .fixed, weekdays: Weekdays([1, 3, 5])),
        CoachPlan.DayType(id: "tennis", name: "Tennis", schedule: .flexible, perWeek: 2),
        CoachPlan.DayType(id: "rest", name: "Rest", emoji: "🛋️", schedule: .default),
    ])

    @Test func theDaysFromTodayAndTheCalendarWeek() {
        let ahead = WeekSummary.days(from: today, count: 7, calendar: calendar)
        #expect(ahead.count == 7)
        #expect(ahead.first == today)
        #expect(ahead.last == Self.day("2030-01-08"))
        let week = WeekSummary.week(of: today, calendar: calendar)
        #expect(week.first == Self.day("2029-12-31")) // Monday
        #expect(week.last == Self.day("2030-01-06")) // Sunday
        #expect(WeekSummary.days(from: today, count: 0).isEmpty)
    }

    @Test func plannedAndEatenAreSummedPerDay() {
        let days = WeekSummary.days(from: today, calendar: calendar)
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let entries = [
            WeekSummary.Entry(day: today, energy: 450, isPlanned: false),
            WeekSummary.Entry(day: today, energy: 300, isPlanned: false),
            WeekSummary.Entry(day: today, energy: 600, isPlanned: true),
            WeekSummary.Entry(day: tomorrow, energy: 520, isPlanned: true),
            WeekSummary.Entry(day: tomorrow, energy: 380, isPlanned: true),
            // Outside the seven days: ignored.
            WeekSummary.Entry(day: today.adding(days: -1, calendar: calendar), energy: 999, isPlanned: false),
        ]
        let summary = WeekSummary(days: days, today: today, entries: entries, goal: { _ in 2_400 })
        #expect(summary.days.count == 7)
        let first = summary.days[0]
        #expect(first.eaten == 750)
        #expect(first.planned == 600)
        #expect(first.eatenCount == 2)
        #expect(first.plannedCount == 1)
        #expect(first.total == 1_350)
        let second = summary.days[1]
        #expect(second.eaten == 0)
        #expect(second.planned == 900)
        #expect(!second.hasEaten)
        #expect(second.hasPlanned)
        #expect(summary.plannedAhead == 900)
        #expect(summary.daysPlannedAhead == 1)
        #expect(summary.days[2].total == 0)
    }

    @Test func noPlanMeansNoDayTypes() {
        let empty = CoachPlan()
        #expect(WeekSummary.DayType.resolve(empty, on: today, marks: [:], calendar: calendar) == nil)
        let days = WeekSummary.days(from: today, calendar: calendar)
        let summary = WeekSummary(days: days, today: today, entries: [], goal: { _ in 2_000 }) { day in
            WeekSummary.DayType.resolve(empty, on: day, marks: [:], calendar: self.calendar)
        }
        #expect(!summary.hasDayTypes)
        #expect(summary.hasGoals)
        #expect(summary.days.allSatisfy { $0.dayType == nil })
    }

    @Test func theScheduleGivesTheTypeAndAManualPickWins() {
        // Wednesday is a gym day by the schedule.
        let scheduled = WeekSummary.DayType.resolve(plan, on: today, marks: [:], calendar: calendar)
        #expect(scheduled?.id == "gym")
        #expect(scheduled?.source == .schedule)
        #expect(scheduled?.emoji == "🏋️")
        #expect(scheduled?.isDefault == false)
        // Picked by hand: tennis, and the source says so.
        let marks = [today.rawValue: "tennis"]
        let manual = WeekSummary.DayType.resolve(plan, on: today, marks: marks, calendar: calendar)
        #expect(manual?.id == "tennis")
        #expect(manual?.source == .manual)
        // Tennis has no emoji of its own: one that fits its name.
        #expect(manual?.emoji == CoachPlan.DayType.suggestedEmoji(for: "Tennis"))
        // Thursday: nothing fixed, so the default type (Rest).
        let thursday = WeekSummary.DayType.resolve(plan, on: today.adding(days: 1, calendar: calendar), marks: marks, calendar: calendar)
        #expect(thursday?.id == "rest")
        #expect(thursday?.isDefault == true)
        #expect(thursday?.source == .schedule)
        // A mark naming a type the plan no longer has falls back to the schedule.
        let stale = WeekSummary.DayType.resolve(plan, on: today, marks: [today.rawValue: "gone"], calendar: calendar)
        #expect(stale?.id == "gym")
        #expect(stale?.source == .schedule)
    }

    @Test func marksAndSymbols() {
        let named = WeekSummary.DayType(id: "x", name: "yoga")
        #expect(named.mark == "Y")
        #expect(named.symbol == DayTypeSymbol.symbol(emoji: "", name: "yoga"))
        let gym = WeekSummary.DayType(id: "gym", name: "Gym", emoji: "🏋️")
        #expect(gym.mark == "🏋️")
        #expect(gym.symbol == "dumbbell.fill")
    }

    func same(_ fractions: (eaten: Double, planned: Double), _ eaten: Double, _ planned: Double) -> Bool {
        abs(fractions.eaten - eaten) < 1e-9 && abs(fractions.planned - planned) < 1e-9
    }

    @Test func barsSplitIntoEatenAndPlannedByTense() {
        let yesterday = WeekSummary.Day(day: today.adding(days: -1, calendar: calendar), eaten: 1_200, planned: 300, goal: 2_400,
                                        eatenCount: 3, plannedCount: 1)
        #expect(yesterday.tense(today: today) == .past)
        #expect(same(yesterday.fractions(today: today), 0.5, 0))
        #expect(yesterday.shown(today: today) == 1_200)

        let now = WeekSummary.Day(day: today, eaten: 1_200, planned: 600, goal: 2_400, eatenCount: 3, plannedCount: 1)
        #expect(now.tense(today: today) == .today)
        #expect(same(now.fractions(today: today), 0.5, 0.25))

        let ahead = WeekSummary.Day(day: today.adding(days: 2, calendar: calendar), planned: 1_800, goal: 2_400, plannedCount: 4)
        #expect(ahead.tense(today: today) == .ahead)
        #expect(same(ahead.fractions(today: today), 0, 0.75))
        #expect(ahead.shown(today: today) == 1_800)

        // Never more than the whole bar, and nothing without a goal.
        let over = WeekSummary.Day(day: today, eaten: 2_000, planned: 900, goal: 2_400, eatenCount: 4, plannedCount: 2)
        let fractions = over.fractions(today: today)
        #expect(abs(fractions.eaten + fractions.planned - 1) < 1e-9)
        let noGoal = WeekSummary.Day(day: today, eaten: 500, eatenCount: 1)
        #expect(same(noGoal.fractions(today: today), 0, 0))
    }

    @Test func targetBudgetAndAverageCountOnlyDaysWithFoodUpToToday() {
        let days = WeekSummary.week(of: today, calendar: calendar) // Mon 31 Dec – Sun 6 Jan
        let entries = [
            // Monday: on target (2,300 of 2,400).
            WeekSummary.Entry(day: Self.day("2029-12-31"), energy: 2_300, isPlanned: false),
            // Tuesday: well under – within budget, not on target.
            WeekSummary.Entry(day: Self.day("2030-01-01"), energy: 1_500, isPlanned: false),
            // Wednesday (today): over.
            WeekSummary.Entry(day: today, energy: 3_000, isPlanned: false),
            // Thursday: only planned – not counted.
            WeekSummary.Entry(day: Self.day("2030-01-03"), energy: 2_400, isPlanned: true),
        ]
        let summary = WeekSummary(days: days, today: today, entries: entries, goal: { _ in 2_400 })
        #expect(summary.countedDays.count == 3)
        #expect(summary.daysOnTarget == 1)
        #expect(summary.daysWithinBudget == 2)
        #expect(summary.days[2].isOver)
        #expect(!summary.days[1].isOver)
        #expect(summary.averageEaten.map { abs($0 - 6_800.0 / 3) < 1e-9 } == true)
        #expect(summary.averageGoal == 2_400)
        #expect(summary.days[3].isPlannedOver == false)
        #expect(summary.scale == 3_000)
    }

    @Test func anEmptyWeekHasNoAverage() {
        let summary = WeekSummary(days: WeekSummary.week(of: today, calendar: calendar), today: today, entries: [],
                                  goal: { _ in 0 })
        #expect(summary.averageEaten == nil)
        #expect(summary.averageGoal == nil)
        #expect(summary.daysOnTarget == 0)
        #expect(!summary.hasGoals)
        #expect(summary.scale == 0)
        #expect(summary.day(today)?.day == today)
        #expect(summary.day(today.adding(days: 30, calendar: calendar)) == nil)
    }

    @Test func theBandIsAtLeast150Kcal() {
        // A low goal: ±150 kcal, not ±10 %.
        let low = WeekSummary.Day(day: today, eaten: 1_340, goal: 1_200, eatenCount: 2)
        #expect(low.isOnTarget)
        #expect(low.isWithinBudget)
        let high = WeekSummary.Day(day: today, eaten: 1_360, goal: 1_200, eatenCount: 2)
        #expect(!high.isOnTarget)
        #expect(high.isOver)
    }
}
