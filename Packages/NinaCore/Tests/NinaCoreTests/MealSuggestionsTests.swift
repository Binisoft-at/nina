import Foundation
import Testing
@testable import NinaCore

// The one-tap suggestions of an empty meal on Today and the bottom bar's meal of the hour: saved
// meals and foods logged at that meal on 3 of the last 28 days. All foods and logs are made up.

@Suite("Meal suggestions")
struct MealSuggestionsTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()
    let today = DayKey(year: 2030, month: 3, day: 15)

    let skyr = FoodRef("nina:skyr")
    let banana = FoodRef("usda:09040")
    let oats = FoodRef("usda:08120")
    let usualBreakfast = UUID(uuidString: "11111111-2222-3333-4444-555555555555") ?? UUID()
    let bigBreakfast = UUID(uuidString: "66666666-7777-8888-9999-000000000000") ?? UUID()

    let pot = AmountText(quantity: 1, unitLabel: "pot", unitAmount: 150, baseUnit: .gram)
    let grams = AmountText(quantity: 120, unitLabel: "g", unitAmount: 1, baseUnit: .gram)

    func day(_ daysAgo: Int) -> DayKey { today.adding(days: -daysAgo, calendar: calendar) }

    func time(_ daysAgo: Int, hour: Int = 8) -> Date {
        day(daysAgo).date(minutes: hour * 60, calendar: calendar)
    }

    func food(_ ref: FoodRef, _ meal: String, daysAgo: Int, amount: AmountText? = nil, hour: Int = 8) -> MealSuggestions.Logged {
        MealSuggestions.Logged(ref: ref, meal: meal, day: day(daysAgo), time: time(daysAgo, hour: hour), amount: amount ?? pot)
    }

    /// A saved meal logged in one go: its foods share one group id.
    func savedMeal(_ id: UUID, _ meal: String, daysAgo: Int, foods: [FoodRef]) -> [MealSuggestions.Logged] {
        let group = SavedMealUse.groupID(meal: id)
        return foods.map { ref in
            MealSuggestions.Logged(ref: ref, groupID: group, meal: meal, day: day(daysAgo), time: time(daysAgo), amount: grams)
        }
    }

    func suggestions(_ meal: String, _ logged: [MealSuggestions.Logged],
                     isAvailable: (FoodRef) -> Bool = { _ in true }) -> [MealSuggestions.Suggestion] {
        MealSuggestions.suggestions(for: meal, today: today, logged: logged, calendar: calendar, isAvailable: isAvailable)
    }

    // MARK: Habits

    @Test func threeDaysMakeAHabitTwoDontCount() {
        let twice = [food(skyr, "breakfast", daysAgo: 1), food(skyr, "breakfast", daysAgo: 2)]
        #expect(suggestions("breakfast", twice).isEmpty)
        let thrice = twice + [food(skyr, "breakfast", daysAgo: 5)]
        let found = suggestions("breakfast", thrice)
        #expect(found.map(\.ref) == [skyr])
        #expect(found.first?.days == 3)
        #expect(found.first?.amount == pot)
        #expect(found.first?.isSavedMeal == false)
    }

    @Test func twiceOnOneDayIsOneDay() {
        let logged = [food(skyr, "snack", daysAgo: 1, hour: 10), food(skyr, "snack", daysAgo: 1, hour: 16),
                      food(skyr, "snack", daysAgo: 3)]
        #expect(suggestions("snack", logged).isEmpty)
    }

    @Test func onlyTheMealItWasLoggedAtCounts() {
        let logged = [food(skyr, "breakfast", daysAgo: 1), food(skyr, "snack", daysAgo: 2), food(skyr, "lunch", daysAgo: 3)]
        #expect(suggestions("breakfast", logged).isEmpty)
        #expect(suggestions("snack", logged).isEmpty)
    }

    @Test func onlyTheLast28DaysCountAndTodayIsLeftOut() {
        let old = [food(skyr, "breakfast", daysAgo: 29), food(skyr, "breakfast", daysAgo: 40), food(skyr, "breakfast", daysAgo: 1)]
        #expect(suggestions("breakfast", old).isEmpty)
        let edge = [food(skyr, "breakfast", daysAgo: 28), food(skyr, "breakfast", daysAgo: 14), food(skyr, "breakfast", daysAgo: 1)]
        #expect(suggestions("breakfast", edge).map(\.ref) == [skyr])
        let withToday = [food(skyr, "breakfast", daysAgo: 0), food(skyr, "breakfast", daysAgo: 2), food(skyr, "breakfast", daysAgo: 4)]
        #expect(suggestions("breakfast", withToday).isEmpty)
    }

    @Test func quickEntriesNeverCount() {
        let logged = (1...5).map { food(FoodRef.none, "dinner", daysAgo: $0) }
        #expect(suggestions("dinner", logged).isEmpty)
    }

    // MARK: Saved meals

    @Test func aSavedMealLeadsAndItsFoodsDontCountOnTheirOwn() {
        let logged = savedMeal(usualBreakfast, "breakfast", daysAgo: 1, foods: [oats, banana])
            + savedMeal(usualBreakfast, "breakfast", daysAgo: 2, foods: [oats, banana])
            + savedMeal(usualBreakfast, "breakfast", daysAgo: 3, foods: [oats, banana])
            + savedMeal(usualBreakfast, "breakfast", daysAgo: 4, foods: [oats, banana])
            + [food(skyr, "breakfast", daysAgo: 1), food(skyr, "breakfast", daysAgo: 2), food(skyr, "breakfast", daysAgo: 6),
               food(skyr, "breakfast", daysAgo: 8), food(skyr, "breakfast", daysAgo: 9)]
        let found = suggestions("breakfast", logged)
        // The saved meal first though the food was logged on more days; oats and banana never alone.
        #expect(found.map(\.ref) == [FoodRef.recipe(usualBreakfast), skyr])
        #expect(found.first?.isSavedMeal == true)
        #expect(found.first?.days == 4)
        #expect(found.first?.amount == nil)
    }

    @Test func atMostTwoTheMostDaysFirst() {
        let logged = savedMeal(usualBreakfast, "breakfast", daysAgo: 1, foods: [oats])
            + savedMeal(usualBreakfast, "breakfast", daysAgo: 2, foods: [oats])
            + savedMeal(usualBreakfast, "breakfast", daysAgo: 3, foods: [oats])
            + savedMeal(bigBreakfast, "breakfast", daysAgo: 5, foods: [oats])
            + savedMeal(bigBreakfast, "breakfast", daysAgo: 6, foods: [oats])
            + savedMeal(bigBreakfast, "breakfast", daysAgo: 7, foods: [oats])
            + savedMeal(bigBreakfast, "breakfast", daysAgo: 8, foods: [oats])
            + [food(skyr, "breakfast", daysAgo: 1), food(skyr, "breakfast", daysAgo: 2), food(skyr, "breakfast", daysAgo: 3)]
        let found = suggestions("breakfast", logged)
        #expect(found.map(\.ref) == [FoodRef.recipe(bigBreakfast), FoodRef.recipe(usualBreakfast)])
        let one = MealSuggestions.suggestions(for: "breakfast", today: today, logged: logged, limit: 1, calendar: calendar)
        #expect(one.map(\.ref) == [FoodRef.recipe(bigBreakfast)])
    }

    @Test func onEqualDaysTheLatestLeads() {
        let logged = [food(skyr, "snack", daysAgo: 2), food(skyr, "snack", daysAgo: 4), food(skyr, "snack", daysAgo: 6),
                      food(banana, "snack", daysAgo: 1), food(banana, "snack", daysAgo: 5), food(banana, "snack", daysAgo: 9)]
        #expect(suggestions("snack", logged).map(\.ref) == [banana, skyr])
    }

    @Test func goneFoodsAndMealsAreLeftOut() {
        let logged = savedMeal(usualBreakfast, "breakfast", daysAgo: 1, foods: [oats])
            + savedMeal(usualBreakfast, "breakfast", daysAgo: 2, foods: [oats])
            + savedMeal(usualBreakfast, "breakfast", daysAgo: 3, foods: [oats])
            + [food(skyr, "breakfast", daysAgo: 1), food(skyr, "breakfast", daysAgo: 2), food(skyr, "breakfast", daysAgo: 3)]
        let gone = FoodRef.recipe(usualBreakfast)
        #expect(suggestions("breakfast", logged) { $0 != gone }.map(\.ref) == [skyr])
        #expect(suggestions("breakfast", logged) { $0 != skyr }.map(\.ref) == [gone])
    }

    // MARK: Amounts

    @Test func theUsualAmountIsTheMostCommonThenTheLatest() {
        let logged = [food(skyr, "snack", daysAgo: 1, amount: grams), food(skyr, "snack", daysAgo: 2, amount: pot),
                      food(skyr, "snack", daysAgo: 3, amount: pot)]
        #expect(suggestions("snack", logged).first?.amount == pot)
        let tied = [food(skyr, "snack", daysAgo: 1, amount: grams), food(skyr, "snack", daysAgo: 2, amount: pot),
                    food(skyr, "snack", daysAgo: 3, amount: grams), food(skyr, "snack", daysAgo: 4, amount: pot)]
        // Two each: the one logged last (yesterday's 120 g).
        #expect(suggestions("snack", tied).first?.amount == grams)
    }

    // MARK: Several meals

    @Test func byMealLeavesOutMealsWithoutSuggestions() {
        let logged = [food(skyr, "snack", daysAgo: 1), food(skyr, "snack", daysAgo: 2), food(skyr, "snack", daysAgo: 3),
                      food(banana, "lunch", daysAgo: 1)]
        let found = MealSuggestions.byMeal(["breakfast", "lunch", "snack"], today: today, logged: logged, calendar: calendar)
        #expect(Array(found.keys) == ["snack"])
        #expect(found["snack"]?.map(\.ref) == [skyr])
        #expect(MealSuggestions.suggestions(for: "", today: today, logged: logged, calendar: calendar).isEmpty)
    }

    // MARK: Not Today

    @Test func notTodayHidesAMealUntilTheDayIsOver() {
        let empty = MealSuggestions.Hidden(stored: "")
        #expect(empty.stored == "")
        #expect(!empty.isHidden("breakfast", on: today))
        let hidden = empty.hiding("breakfast", on: today).hiding("lunch", on: today).hiding("lunch", on: today)
        #expect(hidden.stored == "2030-03-15|breakfast,lunch")
        let read = MealSuggestions.Hidden(stored: hidden.stored)
        #expect(read == hidden)
        #expect(read.isHidden("breakfast", on: today))
        #expect(!read.isHidden("dinner", on: today))
        let tomorrow = today.adding(days: 1, calendar: calendar)
        #expect(!read.isHidden("breakfast", on: tomorrow))
        // A new day drops yesterday's meals.
        #expect(read.hiding("dinner", on: tomorrow).stored == "2030-03-16|dinner")
    }

    @Test func unreadableStoredTextHidesNothing() {
        for text in ["breakfast", "|breakfast", "not-a-day|lunch", "2030-03-15|", "2030-03-15"] {
            let hidden = MealSuggestions.Hidden(stored: text)
            #expect(!hidden.isHidden("breakfast", on: today))
            #expect(!hidden.isHidden("lunch", on: today))
            #expect(hidden.stored == "")
        }
    }
}
