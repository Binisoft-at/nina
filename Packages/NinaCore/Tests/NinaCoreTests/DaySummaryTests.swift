import Foundation
import Testing
@testable import NinaCore

// Made-up days around Wednesday, 2030-03-13 (the week starts on Monday the 11th).

private let summaryCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    return calendar
}()

private let summaryDay = DayKey(year: 2030, month: 3, day: 13)

private func summaryNutritionDay(_ offset: Int = 0, energy: Double, protein: Double = 120, goal: Double = 2000,
                                 proteinGoal: Double = 125, extra: [Nutrient: Double] = [:], incomplete: Bool = false,
                                 planned: [NutritionDay.PlannedMeal] = [], dayType: String = "") -> NutritionDay {
    var values: [Nutrient: Double] = [.energy: energy, .protein: protein]
    for (nutrient, value) in extra { values[nutrient] = value }
    var known: [Nutrient: Double] = [:]
    for nutrient in values.keys where nutrient != .energy { known[nutrient] = energy }
    return NutritionDay(day: summaryDay.adding(days: offset, calendar: summaryCalendar), eaten: NutrientValues(values),
                        knownEnergy: known, eatenCount: energy > 0 ? 4 : 0, plannedMeals: planned, isIncomplete: incomplete,
                        targets: DailyTargets(energy: goal, protein: proteinGoal, carbs: 220, fat: 70), dayTypeName: dayType)
}

private func summarize(_ input: DaySummary.Input) -> DaySummary.Summary {
    DaySummary.summary(input, calendar: summaryCalendar)
}

@Suite("Day summary")
struct DaySummaryTests {
    @Test func verdicts() {
        #expect(DaySummary.verdict(summaryNutritionDay(energy: 1950)) == .onPlan)
        // In the band, protein short.
        #expect(DaySummary.verdict(summaryNutritionDay(energy: 2000, protein: 80)) == .close)
        // 350 over: within twice the 200 kcal band.
        #expect(DaySummary.verdict(summaryNutritionDay(energy: 2350)) == .close)
        #expect(DaySummary.verdict(summaryNutritionDay(energy: 2600)) == .offPlan)
        #expect(DaySummary.verdict(summaryNutritionDay(energy: 1500)) == .offPlan)
        // Under half the goal, marked incomplete, or nothing logged.
        #expect(DaySummary.verdict(summaryNutritionDay(energy: 900)) == .notEnoughLogged)
        #expect(DaySummary.verdict(summaryNutritionDay(energy: 2000, incomplete: true)) == .notEnoughLogged)
        #expect(DaySummary.verdict(summaryNutritionDay(energy: 0)) == .notEnoughLogged)
    }

    @Test func headlines() {
        #expect(summarize(.init(day: summaryNutritionDay(energy: 1950))).headline == "1,950 of 2,000 kcal, protein reached.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 2604, protein: 130))).headline
            == "2,604 of 2,000 kcal – 600 kcal over, protein reached.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 2000, protein: 80))).headline
            == "2,000 of 2,000 kcal, protein 45 g short.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 700))).headline == "Only 700 kcal logged – too little to say how the day went.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 2000, incomplete: true))).headline
            == "Marked as not everything logged, so the day isn't compared with the plan.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 1900, proteinGoal: 0))).headline == "1,900 of 2,000 kcal.")
    }

    @Test func whatTheWeekMeansForThePlan() throws {
        // Monday to Wednesday on the goal, losing 0.4 kg a week.
        let week = (-2...0).map { summaryNutritionDay($0, energy: 2000) }
        let onTrack = try #require(summarize(.init(day: week[2], week: week, plannedRate: -0.4)).planEffect)
        #expect(onTrack.days == 3)
        #expect(onTrack.text == "This week is on track for about −0.4 kg a week.")
        #expect(abs((onTrack.expectedRate ?? 0) + 0.4) < 1e-9)

        // 300 kcal a day over: −0.4 + 300 × 7 ÷ 7,700 ≈ −0.13 kg.
        let over = (-2...0).map { summaryNutritionDay($0, energy: 2300) }
        let behind = try #require(summarize(.init(day: over[2], week: over, plannedRate: -0.4)).planEffect)
        #expect(behind.text == "This week averages 300 kcal over your goal – about −0.1 kg a week instead of −0.4 kg.")

        // No plan phase, a measured maintenance of 2,500 kcal.
        let measured = try #require(summarize(.init(day: week[2], week: week, maintenance: 2500)).planEffect)
        #expect(measured.text == "This week is on track for about −0.5 kg a week.")
        // Neither: the average alone.
        let plain = try #require(summarize(.init(day: week[2], week: week)).planEffect)
        #expect(plain.text == "This week averages 2,000 kcal a day – on your goal.")
        // Maintaining.
        let hold = try #require(summarize(.init(day: week[2], week: week, plannedRate: 0)).planEffect)
        #expect(hold.text == "This week is on track to hold your weight.")
        // One day isn't a week yet; days after the summarized one and last week's don't count.
        let early = [summaryNutritionDay(-3, energy: 3000), summaryNutritionDay(0, energy: 2000), summaryNutritionDay(1, energy: 2000)]
        #expect(summarize(.init(day: early[1], week: early, plannedRate: -0.4)).planEffect == nil)
    }

    @Test func healthNotesFromMarkers() throws {
        // A week of 15 g fiber; today 9 g of salt and 30 g of alcohol.
        var days = (-6...(-1)).map { summaryNutritionDay($0, energy: 2000, extra: [.fiber: 15, .sodium: 1600]) }
        let today = summaryNutritionDay(energy: 2000, extra: [.fiber: 15, .sodium: 3600, .alcohol: 30])
        days.append(today)
        let markers = NutrientMarkers.markers(days, through: summaryDay, current: summaryDay, person: NutrientMarkers.Person(),
                                              calendar: summaryCalendar)
        let summary = summarize(.init(day: today, markers: markers))
        #expect(summary.notes.map(\.id) == ["salt.today", "alcohol.today", "fiber.week"])
        #expect(summary.notes[0].text == "Salt: 9 g – under 5 g is advised.")
        #expect(summary.notes[1].text == "30 g of alcohol – less is better.")
        #expect(summary.notes[2].text == "Fiber over 7 days: 15 g a day – aim for at least 25 g.")
        #expect(summary.tip == "Add whole grains, beans or vegetables tomorrow – fiber has been low this week.")
    }

    @Test func oneTipForTomorrow() {
        let tomorrow = DailyTargets(energy: 2400, protein: 140, carbs: 260, fat: 80)
        #expect(summarize(.init(day: summaryNutritionDay(energy: 2000, protein: 80))).tip
            == "Add a protein food to breakfast tomorrow – you were 45 g short.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 2600), tomorrow: tomorrow)).tip
            == "No need to eat less tomorrow – just go back to your 2,400 kcal.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 1500), tomorrow: tomorrow)).tip
            == "Eat your full 2,400 kcal tomorrow – eating far below the plan tends to backfire.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 700))).tip == "Tomorrow, log as you go – right after each meal is easiest.")
        let skipped = [NutritionDay.PlannedMeal(id: "rule:a", meal: "breakfast", name: "Oats", isRoutine: true, state: .skipped),
                       NutritionDay.PlannedMeal(id: "rule:b", meal: "lunch", name: "Salad", isRoutine: true, state: .eaten)]
        let planned = summarize(.init(day: summaryNutritionDay(energy: 2000, planned: skipped)))
        #expect(planned.tip == "One planned meal wasn't eaten – if the routine doesn't fit, change it in the plan.")
        #expect(planned.plannedEaten == 1 && planned.plannedTotal == 2)
        let same = summarize(.init(day: summaryNutritionDay(energy: 2000, dayType: "Rest"), checksDone: 2, checksDue: 3,
                                   tomorrow: tomorrow, tomorrowDayType: "Gym"))
        #expect(same.verdict == .onPlan)
        #expect(same.tip == "Keep it going tomorrow: 2,400 kcal and 140 g of protein on a Gym day.")
        #expect(same.dayType == "Rest")
        #expect(same.checksDone == 2 && same.checksDue == 3)
        #expect(same.cardLines == ["2,000 of 2,000 kcal, protein reached.", "Keep it going tomorrow: 2,400 kcal and 140 g of protein on a Gym day."])
        #expect(same.text.hasPrefix("On plan. 2,000 of 2,000 kcal"))
    }

    /// Yesterday's card: its next day is today, so the tip says "today".
    @Test func yesterdaysTipSaysToday() {
        let tomorrow = DailyTargets(energy: 2400, protein: 140, carbs: 260, fat: 80)
        let same = summarize(.init(day: summaryNutritionDay(energy: 2000), tomorrow: tomorrow, tomorrowDayType: "Gym",
                                   nextDayIsToday: true))
        #expect(same.tip == "Keep it going today: 2,400 kcal and 140 g of protein on a Gym day.")
        let plain = summarize(.init(day: summaryNutritionDay(energy: 2000), tomorrow: DailyTargets(energy: 2400, protein: 0, carbs: 0, fat: 0),
                                    nextDayIsToday: true))
        #expect(plain.tip == "Keep it going today: 2,400 kcal.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 2000, protein: 80), nextDayIsToday: true)).tip
            == "Add a protein food to breakfast today – you were 45 g short.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 2600), tomorrow: tomorrow, nextDayIsToday: true)).tip
            == "No need to eat less today – just go back to your 2,400 kcal.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 1500), tomorrow: tomorrow, nextDayIsToday: true)).tip
            == "Eat your full 2,400 kcal today – eating far below the plan tends to backfire.")
        #expect(summarize(.init(day: summaryNutritionDay(energy: 700), nextDayIsToday: true)).tip
            == "Today, log as you go – right after each meal is easiest.")
    }

    @Test func cardLinesWithTheWeek() {
        let week = (-2...0).map { summaryNutritionDay($0, energy: 2000) }
        let summary = summarize(.init(day: week[2], week: week, plannedRate: -0.4))
        #expect(summary.cardLines.count == 3)
        #expect(summary.cardLines[1] == "This week is on track for about −0.4 kg a week.")
    }

    @Test func whenTodayShowsTheCard() {
        let today = summaryDay
        let yesterday = today.adding(days: -1, calendar: summaryCalendar)
        let tomorrow = today.adding(days: 1, calendar: summaryCalendar)
        // Past days with food logged.
        #expect(DaySummary.isShown(day: yesterday, today: today, nowMinutes: 480, lastMealMinutes: 1110, eatenCount: 3))
        #expect(!DaySummary.isShown(day: yesterday, today: today, nowMinutes: 480, lastMealMinutes: 1110, eatenCount: 0))
        // Today: from 19:00, or 30 minutes after the last meal slot.
        #expect(!DaySummary.isShown(day: today, today: today, nowMinutes: 1100, lastMealMinutes: 1110, eatenCount: 3))
        #expect(DaySummary.isShown(day: today, today: today, nowMinutes: 1140, lastMealMinutes: 1110, eatenCount: 3))
        #expect(DaySummary.isShown(day: today, today: today, nowMinutes: 1100, lastMealMinutes: 1050, eatenCount: 3))
        #expect(!DaySummary.isShown(day: today, today: today, nowMinutes: 1200, lastMealMinutes: 1110, eatenCount: 0))
        // Never ahead.
        #expect(!DaySummary.isShown(day: tomorrow, today: today, nowMinutes: 1300, lastMealMinutes: 1110, eatenCount: 2))
    }
}
