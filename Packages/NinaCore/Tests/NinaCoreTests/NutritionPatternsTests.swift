import Foundation
import Testing
@testable import NinaCore

// Made-up diaries of 8 weeks ending on Sunday, 2030-03-17 (offset 0). Offsets count back: 1 is
// Saturday, 6 is Monday.

private let patternCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    return calendar
}()

private let patternEnd = DayKey(year: 2030, month: 3, day: 17)

private func isWeekend(_ offset: Int) -> Bool { offset % 7 == 0 || offset % 7 == 1 }

private func patternDay(_ offset: Int, energy: Double = 2000, goal: Double = 2000, protein: Double = 0, proteinGoal: Double = 125,
                        bites: [NutritionDay.Bite] = [], water: Double = 0, alcohol: Double = 0, training: Bool = false,
                        dayTypeID: String? = nil, dayType: String = "", planned: [NutritionDay.PlannedMeal] = [],
                        paused: Bool = false, fiber: Double? = nil, vegetables: Int = 0, grouped: Int = 0,
                        byMeal: [String: NutrientValues] = [:]) -> NutritionDay {
    var values: [Nutrient: Double] = [.energy: energy, .protein: protein, .alcohol: alcohol]
    var known: [Nutrient: Double] = [.protein: energy, .alcohol: energy]
    if let fiber {
        values[.fiber] = fiber
        known[.fiber] = energy
    }
    return NutritionDay(day: patternEnd.adding(days: -offset, calendar: patternCalendar), eaten: NutrientValues(values),
                        knownEnergy: known, eatenCount: energy > 0 ? 3 : 0, byMeal: byMeal, bites: bites,
                        vegetableEntries: vegetables, groupedEntries: grouped, water: water, plannedMeals: planned,
                        targets: DailyTargets(energy: goal, protein: proteinGoal, carbs: 220, fat: 70), dayTypeID: dayTypeID,
                        dayTypeName: dayType, isTrainingDay: training, isPaused: paused)
}

private func find(_ days: [NutritionDay]) -> NutritionPatterns.Result {
    NutritionPatterns.find(days, through: patternEnd, calendar: patternCalendar)
}

private func detect(_ days: [NutritionDay]) -> [NutritionPatterns.Pattern] {
    NutritionPatterns.detect(days, through: patternEnd, calendar: patternCalendar)
}

@Suite("Nutrition patterns")
struct NutritionPatternsTests {
    @Test func nothingWhenTheDataIsThin() {
        let days = (0..<13).map { patternDay($0, energy: isWeekend($0) ? 3000 : 2000) }
        let result = find(days)
        #expect(result.isEmpty)
        #expect(result.isThin)
        #expect(result.countedDays == 13)
        // Days marked incomplete or paused don't count either.
        let marked = (0..<20).map { offset -> NutritionDay in
            var day = patternDay(offset, paused: offset > 10)
            day.isIncomplete = offset == 0
            return day
        }
        #expect(find(marked).isEmpty)
    }

    @Test func weekendsRunHigher() throws {
        // Weekdays 1,950–2,050 kcal, weekends 2,450–2,550 against the same 2,000.
        let days = (0..<56).map { offset in
            patternDay(offset, energy: (isWeekend(offset) ? 2500 : 2000) + (offset % 2 == 0 ? 50 : -50))
        }
        let result = find(days)
        let weekend = try #require(result.negative.first { $0.kind == .weekendEnergy })
        #expect(weekend.finding == "On weekends you eat 500 kcal more than on weekdays (8 weekends).")
        #expect(!weekend.suggestion.isEmpty)
        #expect(weekend.evidenceDays.count == 16)
        #expect(weekend.figures.map(\.label) == ["Weekends", "Weekdays"])
        #expect(weekend.figures[0].text == "2,500 kcal")
        // Bars in one unit: the larger is full, the other against it.
        #expect(weekend.figures.map(\.bar) == [1, 2000.0 / 2500])
        #expect(weekend.strength > 0.7)
        // And the good news: logging every day.
        let streak = try #require(result.positive.first { $0.kind == .loggingStreak })
        #expect(streak.finding == "You've logged every day for the last 8 weeks.")

        // A higher weekend goal is taken into account.
        let planned = (0..<56).map { offset in
            patternDay(offset, energy: isWeekend(offset) ? 2500 : 2000, goal: isWeekend(offset) ? 2400 : 2000)
        }
        #expect(!detect(planned).contains { $0.kind == .weekendEnergy && !$0.isPositive })
    }

    @Test func steadyWeekends() throws {
        let days = (0..<56).map { patternDay($0, energy: 2000 + ($0 % 3 == 0 ? 40 : -20)) }
        let steady = try #require(detect(days).first { $0.kind == .weekendEnergy })
        #expect(steady.isPositive)
        #expect(steady.title == "Steady weekends")
        #expect(steady.finding.hasPrefix("Weekends stay as close to your goal as weekdays"))
    }

    @Test func lateEatingGoesWithOverDays() throws {
        let days = (0..<56).map { offset -> NutritionDay in
            let late = offset % 4 == 0
            let bites = [NutritionDay.Bite(minutes: 750, meal: "lunch", energy: 2000)]
                + (late ? [NutritionDay.Bite(minutes: 1290, meal: "snack", energy: 500)] : [])
            return patternDay(offset, energy: late ? 2500 : 2000, bites: bites)
        }
        let pattern = try #require(detect(days).first { $0.kind == .lateEating })
        #expect(!pattern.isPositive)
        #expect(pattern.finding == "On the 14 days you ate after 21:00 you went over your goal 14 times – on other days 0 of 42.")
        #expect(pattern.evidenceDays.count == 14)
        // Late snacks that fit the day are no pattern.
        let fitting = (0..<56).map { offset -> NutritionDay in
            let bites = [NutritionDay.Bite(minutes: 750, meal: "lunch", energy: 1700)]
                + (offset % 4 == 0 ? [NutritionDay.Bite(minutes: 1290, meal: "snack", energy: 300)] : [])
            return patternDay(offset, energy: 2000, bites: bites)
        }
        #expect(!detect(fitting).contains { $0.kind == .lateEating })
    }

    @Test func skippedBreakfastAndTheEvening() throws {
        let days = (0..<28).map { offset -> NutritionDay in
            let skipped = offset % 3 == 0
            let bites = skipped
                ? [NutritionDay.Bite(minutes: 750, meal: "lunch", energy: 900), NutritionDay.Bite(minutes: 1140, meal: "dinner", energy: 1500)]
                : [NutritionDay.Bite(minutes: 450, meal: "breakfast", energy: 500), NutritionDay.Bite(minutes: 750, meal: "lunch", energy: 700),
                   NutritionDay.Bite(minutes: 1140, meal: "dinner", energy: 800)]
            return patternDay(offset, energy: skipped ? 2400 : 2000, bites: bites)
        }
        let pattern = try #require(detect(days).first { $0.kind == .skippedBreakfast })
        #expect(pattern.finding == "On the 10 days without breakfast you ate 700 kcal more in the evening than on days with one.")
    }

    @Test func proteinSpreadAndStreaks() throws {
        let meals: [String: NutrientValues] = [
            "breakfast": NutrientValues([.protein: 30]), "lunch": NutrientValues([.protein: 40]), "dinner": NutrientValues([.protein: 45]),
        ]
        let days = (0..<28).map { patternDay($0, protein: 120, byMeal: meals) }
        let found = detect(days)
        let spread = try #require(found.first { $0.kind == .proteinSpread })
        #expect(spread.isPositive)
        #expect(spread.finding == "On 28 of 28 days you had 3 meals with 25\u{00A0}g of protein or more.")
        let protein = try #require(found.first { $0.kind == .proteinStreak })
        #expect(protein.finding == "Protein goal reached 28 days in a row.")
        let calories = try #require(found.first { $0.kind == .calorieStreak })
        #expect(calories.finding == "Calories on target 28 days in a row.")

        // Few protein meals.
        let few = (0..<28).map { patternDay($0, protein: 60, byMeal: ["lunch": NutrientValues([.protein: 40])]) }
        let low = try #require(detect(few).first { $0.kind == .proteinSpread })
        #expect(!low.isPositive)
        #expect(low.finding == "None of the 28 days had 3 meals with 25\u{00A0}g of protein or more.")
        // A broken run: the best one is still worth a mention.
        let broken = (0..<28).map { patternDay($0, protein: $0 < 2 || $0 > 15 ? 50 : 120) }
        let best = try #require(detect(broken).first { $0.kind == .proteinStreak })
        #expect(best.finding == "Your best protein run lately: 14 days in a row.")
    }

    @Test func gapsInTheLog() throws {
        let days = (0..<56).map { patternDay($0, energy: $0 % 2 == 1 ? 2000 : 0) }
        let gaps = try #require(find(days).negative.first { $0.kind == .loggingGaps })
        #expect(gaps.finding == "Nothing is logged on 28 of the last 56 days.")
        #expect(gaps.evidenceDays.count == 28)
        // Paused days are no gaps.
        let paused = (0..<56).map { offset in
            offset % 2 == 1 ? patternDay(offset) : patternDay(offset, energy: 0, paused: offset < 40)
        }
        // 8 unlogged days of the 36 not paused: under a quarter.
        #expect(!detect(paused).contains { $0.kind == .loggingGaps })
    }

    @Test func dayTypesWaterAlcoholAndPlannedMeals() throws {
        // Gym on Mon/Wed/Fri on target; rest days 500 over; less water on gym days; a drink on
        // Saturdays and 450 kcal more on Sundays; a routine breakfast eaten 2 days in 5.
        let days = (0..<56).map { offset -> NutritionDay in
            let weekday = 7 - offset % 7
            let gym = weekday == 1 || weekday == 3 || weekday == 5
            let saturday = weekday == 6, sunday = weekday == 7
            let planned = [NutritionDay.PlannedMeal(id: "rule:x:\(offset)", meal: "breakfast", name: "Oats", isRoutine: true,
                                                    state: offset % 5 < 2 ? .eaten : .skipped)]
            let energy = gym ? 2400 : (sunday ? 2450 + 500 : 2000 + 500)
            return patternDay(offset, energy: Double(energy), goal: gym ? 2400 : 2000, water: gym ? 1500 : 2300,
                              alcohol: saturday ? 24 : 0, training: gym, dayTypeID: gym ? "gym" : "rest",
                              dayType: gym ? "Gym" : "Rest", planned: planned)
        }
        let found = detect(days)
        let strong = try #require(found.first { $0.id == "dayTypeAdherence.gym" })
        #expect(strong.isPositive)
        #expect(strong.finding == "On Gym days you hit your calories 24 of 24 times.")
        let weak = try #require(found.first { $0.id == "dayTypeAdherence.rest" })
        #expect(!weak.isPositive)
        #expect(weak.finding == "On Rest days you hit your calories only 0 of 32 times – mostly over.")
        let water = try #require(found.first { $0.kind == .waterTraining })
        #expect(!water.isPositive)
        #expect(water.finding == "On training days you drink 800 ml less than on rest days.")
        let alcohol = try #require(found.first { $0.kind == .alcoholNextDay })
        // Sundays: 950 kcal over; other days after a day without alcohol: 255 kcal over on average.
        #expect(alcohol.finding == "The day after drinking you eat 690 kcal more against your goal (8 times).")
        #expect(alcohol.figures.first?.text == "2,950 kcal")
        let planned = try #require(found.first { $0.kind == .plannedMeals })
        #expect(!planned.isPositive)
        #expect(planned.finding == "You ate 23 of 56 planned meals.")
        #expect(planned.figures.map(\.text) == ["23 meals", "33 meals", "0 meals"])
        // Shares of all planned meals.
        #expect(planned.figures.map(\.bar) == [23.0 / 56, 33.0 / 56, 0])

        // Ranked and capped at three a side.
        let result = find(days)
        #expect(result.negative.count == 3)
        #expect(result.positive.count <= 3)
        #expect(result.negative.map(\.strength) == result.negative.map(\.strength).sorted(by: >))
        for pattern in result.all {
            #expect(pattern.strength > 0 && pattern.strength <= 1)
            #expect(!pattern.finding.isEmpty && !pattern.suggestion.isEmpty && !pattern.method.isEmpty)
        }
    }

    @Test func fiberAndVegetables() throws {
        let days = (0..<28).map { patternDay($0, fiber: 30, vegetables: $0 % 5 == 0 ? 1 : 0, grouped: 6) }
        let found = detect(days)
        let fiber = try #require(found.first { $0.kind == .fiberDays })
        #expect(fiber.isPositive)
        #expect(fiber.finding == "Fiber at 25 g or more 28 days in a row.")
        let vegetables = try #require(found.first { $0.kind == .vegetableDays })
        #expect(!vegetables.isPositive)
        #expect(vegetables.finding == "Vegetables or legumes on only 6 of 28 days.")
        // Days logged as recipes say nothing about vegetables.
        let recipes = (0..<28).map { patternDay($0, vegetables: 0, grouped: 1) }
        #expect(!detect(recipes).contains { $0.kind == .vegetableDays })
    }

    @Test func statistics() {
        #expect(NutritionPatterns.mean([1, 2, 3]) == 2)
        #expect(abs(NutritionPatterns.standardDeviation([2, 4, 4, 4, 5, 5, 7, 9]) - 2.138) < 0.001)
        #expect(NutritionPatterns.effectSize([10, 12], [0, 2]) > 5)
        #expect(NutritionPatterns.confidence(5, full: 10) == 0.75)
        #expect(NutritionPatterns.kcal(-416) == "420 kcal")
        #expect(NutritionPatterns.balanceText(-148) == "−150 kcal vs goal")
        #expect(NutritionPatterns.milliliters(780) == "800 ml")
    }
}
