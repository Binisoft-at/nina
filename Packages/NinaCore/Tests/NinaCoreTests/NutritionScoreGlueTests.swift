import Foundation
import Testing
@testable import NinaCore

// The nutrition score from Nina's diary and plan: protein per meal counted like Today's meal pills,
// the energy and protein parts in step with Adherence and Your day's verdict, the 7-day window of
// the food groups and the variety, the vitamins and minerals with their share of the day and the
// references for sex and age, the week, and a year of scores in well under a second. Made-up diary data.

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    calendar.firstWeekday = 2
    return calendar
}

private let glueToday = DayKey(year: 2030, month: 3, day: 14) // a Thursday
private let glueTargets = DailyTargets(energy: 2_000, protein: 120, carbs: 230, fat: 70)

/// One eaten entry with full nutrition facts.
private func glueEntry(_ day: DayKey, meal: String = "lunch", kcal: Double, protein: Double = 20, ref: String = "usda:11090",
                       category: FoodCategory = .vegetables, grams: Double = 100, status: EntryStatus = .eaten) -> EntryFacts {
    let nutrients = NutrientValues([.energy: kcal, .protein: protein, .carbs: kcal * 0.12, .fat: kcal * 0.035, .fiber: kcal * 0.015,
                                    .sugar: kcal * 0.02, .saturatedFat: kcal * 0.006, .monoFat: kcal * 0.012, .polyFat: kcal * 0.006,
                                    .sodium: kcal * 0.9])
    return EntryFacts(day: day, meal: meal, status: status, nutrients: nutrients, foodRef: FoodRef(ref), name: "Food",
                      category: category, time: Date(timeIntervalSince1970: 1_900_000_000), amount: grams)
}

/// A day from its entries with the plan's targets.
private func glueDay(_ day: DayKey, _ entries: [EntryFacts], incomplete: Bool = false, training: Bool = false,
                     paused: Bool = false) -> NutritionDay {
    var result = NutritionDay(day: day, entries: entries.map { NutritionDay.Entry($0) }, isIncomplete: incomplete, calendar: utc)
    result.targets = glueTargets
    result.isTrainingDay = training
    result.isPaused = paused
    return result
}

private func plan(mealMin: Double, count: Int = 0, meals: [String] = []) -> CoachPlan {
    var plan = CoachPlan()
    plan.protein = CoachPlan.Protein(mealMin: mealMin, count: count, meals: meals)
    return plan
}

@Suite("Nutrition score from the diary")
struct NutritionScoreGlueTests {
    @Test func proteinPerMealIsTodaysPillRule() {
        let slots = MealSlot.defaults.map(\.id)
        let plans = [plan(mealMin: 30), plan(mealMin: 30, count: 3), plan(mealMin: 25, meals: ["breakfast", "lunch", "dinner"]),
                     plan(mealMin: 40, count: 2, meals: ["lunch", "dinner"])]
        let meals: [[(String, Double)]] = [
            [("breakfast", 32), ("lunch", 29.6), ("dinner", 29.4), ("snack", 12)],
            [("breakfast", 10), ("lunch", 45), ("dinner", 41), ("snack", 33)],
            [("lunch", 26), ("lunch", 20), ("snack", 50)],
            [],
        ]
        for plan in plans {
            for day in meals {
                let entries = day.map { glueEntry(glueToday, meal: $0.0, kcal: 400, protein: $0.1) }
                let context = NutritionScoreGlue.Context(today: glueToday, plan: plan, mealSlots: slots, calendar: utc)
                let rule = NutritionScoreGlue.proteinRule(plan: plan, mealSlots: slots)
                let pills = ProteinMeals.day(DayTotals(day: glueToday, entries: entries), rule: rule)
                let count = NutritionScoreGlue.proteinMeals(glueDay(glueToday, entries), context: context)
                #expect(count.map { min($0.reached, $0.count) } == pills.counted, "\(plan.protein) \(day)")
                #expect(count?.count == pills.target)
                // The same entries as the pills with the planned ones: planned food doesn't count.
                let withPlanned = entries + [glueEntry(glueToday, meal: "dinner", kcal: 400, protein: 60, status: .planned)]
                let pillsPlanned = ProteinMeals.day(glueToday, entries: withPlanned, rule: rule)
                #expect(NutritionScoreGlue.proteinMeals(glueDay(glueToday, withPlanned), context: context)
                    .map { min($0.reached, $0.count) } == pillsPlanned.count.clamped(to: 0...pillsPlanned.target))
            }
        }
    }

    @Test func noMinimumPerMealNoProteinMealsPart() {
        let context = NutritionScoreGlue.Context(today: glueToday, plan: CoachPlan(), calendar: utc)
        let day = glueDay(glueToday.adding(days: -1, calendar: utc), [glueEntry(glueToday.adding(days: -1, calendar: utc), kcal: 2_000, protein: 120)])
        #expect(NutritionScoreGlue.proteinMeals(day, context: context) == nil)
        let score = NutritionScoreGlue.score(for: day.day, days: [day], entries: [], context: context)
        #expect(score.skip(.proteinMeals) == .noProteinMealGoal)
    }

    @Test func energyAndProteinAgreeWithAdherenceAndYourDay() {
        let yesterday = glueToday.adding(days: -1, calendar: utc)
        let context = NutritionScoreGlue.Context(today: glueToday, calendar: utc)
        for kcal in stride(from: 0.0, through: 3_200, by: 25) {
            for protein in [60.0, 107, 108, 120, 180] {
                let entries = kcal > 0 ? [glueEntry(yesterday, kcal: kcal, protein: protein)] : []
                let day = glueDay(yesterday, entries)
                let score = NutritionScoreEngine.score(NutritionScoreGlue.input(day, pattern: nil, context: context))
                let verdict = DaySummary.verdict(day)
                // Not enough logged on Your day ⇔ no final score.
                #expect((verdict == .notEnoughLogged) == !score.isFinal, "\(kcal) kcal")
                guard score.isFinal else { continue }
                #expect((score.part(.energy)?.quality == 100) == day.isEnergyInBand, "\(kcal) kcal")
                #expect(((score.part(.protein)?.quality ?? 0) >= 90 - 1e-9) == day.isProteinReached, "\(protein) g")
            }
        }
    }

    @Test func todayIsSoFarWithThePlanLeft() {
        let context = NutritionScoreGlue.Context(today: glueToday, calendar: utc)
        let day = glueDay(glueToday, [glueEntry(glueToday, meal: "breakfast", kcal: 450, protein: 30),
                                      glueEntry(glueToday, meal: "lunch", kcal: 500, protein: 35)])
        let score = NutritionScoreGlue.score(for: glueToday, days: [day], entries: [], context: context)
        #expect(score.state == .soFar)
        #expect(score.left == NutritionScore.Left(energy: 1_050, protein: 55))
        #expect(NutritionScoreCopy.leftLine(score.left) == "1,050 kcal and 55 g protein left")
        // Without goals there is nothing left to show.
        let noGoals = NutritionScoreGlue.Context(today: glueToday, hasGoals: false, calendar: utc)
        #expect(NutritionScoreGlue.score(for: glueToday, days: [day], entries: [], context: noGoals).left == nil)
        // Today marked "Log Is Incomplete": no score so far, as Your day reads it.
        let marked = glueDay(glueToday, [glueEntry(glueToday, meal: "breakfast", kcal: 450, protein: 30),
                                         glueEntry(glueToday, meal: "lunch", kcal: 500, protein: 35)], incomplete: true)
        #expect(NutritionScoreGlue.score(for: glueToday, days: [marked], entries: [], context: context).state
            == .notScored(.markedIncomplete))
        // A day ahead has no score.
        let tomorrow = glueToday.adding(days: 1, calendar: utc)
        #expect(NutritionScoreGlue.score(for: tomorrow, days: [], entries: [], context: context).state == .notScored(.dayAhead))
        // A past day that isn't in the list has nothing logged.
        let past = glueToday.adding(days: -30, calendar: utc)
        #expect(NutritionScoreGlue.score(for: past, days: [], entries: [], context: context).state == .notScored(.nothingLogged))
    }

    @Test func theFoodGroupsWindow() {
        let window = NutritionScoreGlue.window(for: glueToday, today: glueToday, calendar: utc)
        #expect(window.count == 7)
        #expect(window.first == glueToday.adding(days: -7, calendar: utc))
        #expect(window.last == glueToday.adding(days: -1, calendar: utc))
        let past = glueToday.adding(days: -10, calendar: utc)
        let pastWindow = NutritionScoreGlue.window(for: past, today: glueToday, calendar: utc)
        #expect(pastWindow.first == past.adding(days: -6, calendar: utc))
        #expect(pastWindow.last == past)
        #expect(NutritionScoreGlue.window(for: glueToday.adding(days: 1, calendar: utc), today: glueToday, calendar: utc).isEmpty)
        #expect(NutritionScoreGlue.readStart(for: past, calendar: utc) == past.adding(days: -7, calendar: utc))
    }

    @Test func theFoodGroupsComeFromTheWeekAndLeaveIncompleteDaysOut() {
        // Six days with 240 g of vegetables and a day marked incomplete with none.
        let days = (1...7).map { glueToday.adding(days: -$0, calendar: utc) }
        var entries: [EntryFacts] = []
        var list: [NutritionDay] = []
        for (index, day) in days.enumerated() {
            let vegetables = index == 2 ? [] : [glueEntry(day, kcal: 80, ref: "usda:11090", grams: 240)]
            let rest = [glueEntry(day, meal: "dinner", kcal: 1_920, protein: 100, ref: "usda:20038", category: .cereals, grams: 90)]
            entries += vegetables + rest
            list.append(glueDay(day, vegetables + rest, incomplete: index == 2))
        }
        // Today eats nothing green; today's groups don't read today.
        let todayEntries = [glueEntry(glueToday, kcal: 900, protein: 50, ref: "usda:10010", category: .meat, grams: 226)]
        entries += todayEntries
        list.append(glueDay(glueToday, todayEntries))
        let context = NutritionScoreGlue.Context(today: glueToday, calendar: utc)
        let scores = NutritionScoreGlue.scores(days: list, entries: entries.map { NutritionDay.Entry($0) }, context: context)
        let today = scores[glueToday]
        #expect(today?.part(.vegetables)?.quality == 100)
        #expect(today?.part(.redMeat)?.quality == 100)
        #expect(today?.part(.wholeGrains)?.quality == 100)
        // Yesterday's window: the day itself and the 6 before – only 7 − 1 incomplete, from yesterday back.
        let yesterday = scores[glueToday.adding(days: -1, calendar: utc)]
        #expect(yesterday?.part(.vegetables)?.quality == 100)
        #expect(yesterday?.state == .final)
        // From 7 days back only one day is in the window: too few days.
        #expect(scores[days[6]]?.skip(.vegetables) == .fewDays)
        // Only from a start day on.
        let some = NutritionScoreGlue.scores(days: list, entries: entries.map { NutritionDay.Entry($0) }, context: context,
                                             from: days[1], through: days[0])
        #expect(some.keys.sorted() == [days[1], days[0]])
        // Variety: yesterday its own groups and the window's 2 foods; today its groups so far (meat),
        // never fewer than a usual day's 2 (the incomplete day doesn't count), its foods added.
        #expect(yesterday?.variety?.dayGroups == [.grains, .vegetables])
        #expect(yesterday?.variety?.differentFoods == 2)
        #expect(today?.variety?.dayGroups == [.meatFish])
        #expect(today?.variety?.usualGroups == 2)
        #expect(today?.variety?.groups == 2 && today?.variety?.isUsualDay == true)
        #expect(today?.variety?.differentFoods == 3)
    }

    @Test func vitaminsAndMineralsCarryTheirShareAndTheReferencesForSexAndAge() {
        let yesterday = glueToday.adding(days: -1, calendar: utc)
        let noon = Date(timeIntervalSince1970: 1_900_000_000)
        // 1,500 kcal from a food that lists iron and folate, 500 kcal from a quick entry that lists nothing.
        let listed = EntryFacts(day: yesterday, meal: "lunch", nutrients: NutrientValues([.energy: 1_500, .iron: 9, .folate: 250]),
                                foodRef: FoodRef("usda:11090"), name: "Food", category: .vegetables, time: noon, amount: 300)
        let quick = EntryFacts(day: yesterday, meal: "lunch", nutrients: NutrientValues([.energy: 500]), name: "Quick", time: noon)
        let day = glueDay(yesterday, [listed, quick])
        let woman = NutritionScoreGlue.Context(today: glueToday, sex: .female, age: 30, calendar: utc)
        let input = NutritionScoreGlue.input(day, pattern: nil, context: woman)
        #expect(input.micronutrients[.iron] == NutritionScoreInput.Amount(9, share: 0.75))
        #expect(input.micronutrients[.folate] == NutritionScoreInput.Amount(250, share: 0.75))
        #expect(input.micronutrients[.zinc] == nil)
        #expect(input.references.count == NutritionScoreInput.Micronutrient.allCases.count)
        #expect(input.references == NutritionScoreGlue.references(sex: .female, age: 30))
        #expect(input.references[.iron] == 16)
        // After 50 the lower iron reference; an age of 0 is no age.
        let older = NutritionScoreGlue.Context(today: glueToday, sex: .female, age: 55, calendar: utc)
        #expect(NutritionScoreGlue.input(day, pattern: nil, context: older).references[.iron] == 11)
        #expect(NutritionScoreGlue.Context(today: glueToday, age: 0, calendar: utc).age == nil)
        // Iron: 9 mg from 75 % of the kcal is 12 mg for the day – 75 % of 16. Two known: not scored.
        let score = NutritionScoreEngine.score(input)
        let iron = score.micronutrients.first { $0.id == .iron }
        #expect(abs((iron?.share ?? 0) - 0.75) < 1e-9)
        #expect(score.skip(.micronutrients) == .fewMicronutrients)
        #expect(score.unknownMicronutrients.count == 8)
    }

    @Test func wholeGrainLineForWomenAndOwnTaggedFoods() {
        let yesterday = glueToday.adding(days: -1, calendar: utc)
        let female = NutritionScoreGlue.Context(today: glueToday, sex: .female, calendar: utc)
        #expect(NutritionScoreGlue.input(glueDay(yesterday, []), pattern: nil, context: female).wholeGrainGoal == 75)
        #expect(NutritionScoreGlue.input(glueDay(yesterday, []), pattern: nil,
                                         context: NutritionScoreGlue.Context(today: glueToday, calendar: utc)).wholeGrainGoal == 90)
        let own = "food:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B"
        let days = (1...3).map { glueToday.adding(days: -$0, calendar: utc) }
        let entries = days.map { glueEntry($0, kcal: 2_000, protein: 120, ref: own, category: .grains, grams: 75) }
        let list = days.map { day in glueDay(day, entries.filter { $0.day == day }) }
        let tagged = NutritionScoreGlue.Context(today: glueToday, sex: .female, wholeGrainFoods: [FoodRef(own)], calendar: utc)
        let score = NutritionScoreGlue.score(for: days[0], days: list, entries: entries.map { NutritionDay.Entry($0) }, context: tagged)
        #expect(score.part(.wholeGrains)?.quality == 100)
        let untagged = NutritionScoreGlue.Context(today: glueToday, sex: .female, calendar: utc)
        let plain = NutritionScoreGlue.score(for: days[0], days: list, entries: entries.map { NutritionDay.Entry($0) }, context: untagged)
        #expect(plain.part(.wholeGrains)?.quality == 0)
    }

    @Test func nutrientsCarryTheirShareOfTheDay() {
        let yesterday = glueToday.adding(days: -1, calendar: utc)
        let quick = EntryFacts(day: yesterday, meal: "lunch", nutrients: NutrientValues([.energy: 500]), name: "Quick",
                               time: Date(timeIntervalSince1970: 1_900_000_000))
        let day = glueDay(yesterday, [glueEntry(yesterday, kcal: 1_500, protein: 100), quick])
        let input = NutritionScoreGlue.input(day, pattern: nil, context: NutritionScoreGlue.Context(today: glueToday, calendar: utc))
        #expect(input.timing == .over)
        #expect(input.energy == 2_000)
        #expect(input.nutrients[.fibre]?.share == 0.75)
        #expect(input.nutrients[.alcohol] == nil)
        #expect(input.targets == NutritionScoreInput.Targets(energy: 2_000, protein: 120, carbs: 230))
    }

    @Test func aPausedOrTrainingDayFromThePlan() {
        let yesterday = glueToday.adding(days: -1, calendar: utc)
        let context = NutritionScoreGlue.Context(today: glueToday, calendar: utc)
        let entries = [glueEntry(yesterday, kcal: 2_000, protein: 120)]
        let paused = NutritionScoreGlue.score(for: yesterday, days: [glueDay(yesterday, entries, paused: true)], entries: [], context: context)
        #expect(paused.skip(.energy) == .paused)
        let training = NutritionScoreGlue.score(for: yesterday, days: [glueDay(yesterday, entries, training: true)], entries: [],
                                                context: context)
        #expect(training.part(.trainingFuel) != nil)
    }

    @Test func theWeekIsMondayToSundayWithFourScoredDays() {
        let monday = glueToday.startOfWeek(calendar: utc)
        #expect(monday == DayKey(year: 2030, month: 3, day: 11))
        func final(_ value: Double) -> NutritionScore { NutritionScore(state: .final, value: value, coverage: 100) }
        var scores: [DayKey: NutritionScore] = [:]
        for (offset, value) in [70.0, 80, 90].enumerated() { scores[monday.adding(days: offset, calendar: utc)] = final(value) }
        scores[glueToday] = NutritionScore(state: .soFar, value: 99, coverage: 60)
        let running = NutritionScoreGlue.week(containing: glueToday, scores: scores, today: glueToday, calendar: utc)
        #expect(running.days == 3)
        #expect(running.scoredDays == 3)
        #expect(running.value == nil)
        #expect(NutritionScoreCopy.weekLine(running) == "3 of 3 days scored – a week's score needs 4")
        // The week before, over: four final days of seven.
        let before = monday.adding(days: -7, calendar: utc)
        for (offset, value) in [60.0, 70, 80, 90].enumerated() { scores[before.adding(days: offset * 2, calendar: utc)] = final(value) }
        scores[before.adding(days: 1, calendar: utc)] = NutritionScore(state: .notScored(.tooLittleLogged))
        let last = NutritionScoreGlue.week(containing: before.adding(days: 3, calendar: utc), scores: scores, today: glueToday, calendar: utc)
        #expect(last.days == 7)
        #expect(last.scoredDays == 4)
        #expect(last.value == 75)
        #expect(last.band == .good)
        #expect(NutritionScoreCopy.weekLine(last) == "Week score 75 · Good · 4 of 7 days scored")
    }

    @Test func aYearOfScoresInWellUnderASecond() {
        let first = glueToday.adding(days: -365, calendar: utc)
        let start = NutritionScoreGlue.readStart(for: first, calendar: utc)
        let days = DayKey.range(start, through: glueToday, calendar: utc)
        let foods: [(String, FoodCategory, Double)] = [("usda:11090", .vegetables, 200), ("usda:09003", .fruit, 150),
                                                       ("usda:20038", .cereals, 60), ("usda:12061", .nuts, 28),
                                                       ("usda:10010", .meat, 120), ("usda:16070", .legumes, 100),
                                                       ("nina:gulasch", .dishes, 300), ("usda:18075", .bread, 80)]
        var entries: [EntryFacts] = []
        for (index, day) in days.enumerated() {
            for (slot, food) in foods.enumerated() where (index + slot) % 3 != 0 {
                entries.append(glueEntry(day, meal: MealSlot.defaults[slot % 4].id, kcal: 300, protein: 18, ref: food.0,
                                         category: food.1, grams: food.2))
            }
        }
        let wrapped = entries.map { NutritionDay.Entry($0) }
        let list = NutritionDay.days(from: start, through: glueToday, entries: wrapped, calendar: utc).map { day -> NutritionDay in
            var day = day
            day.targets = glueTargets
            return day
        }
        let context = NutritionScoreGlue.Context(today: glueToday, plan: plan(mealMin: 30), calendar: utc)
        let began = Date()
        let scores = NutritionScoreGlue.scores(days: list, entries: wrapped, context: context, from: first)
        let seconds = Date().timeIntervalSince(began)
        #expect(scores.count == 366)
        #expect(seconds < 1, "a year of scores took \(seconds) s")
        // The same diary gives the same scores.
        #expect(NutritionScoreGlue.scores(days: list, entries: wrapped, context: context, from: first) == scores)
        #expect(scores.values.filter(\.isFinal).count > 300)
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int { Swift.min(range.upperBound, Swift.max(range.lowerBound, self)) }
}
