import Foundation
import Testing
@testable import NinaCore

// The one next thing of a day: weigh in, eat what was planned, answer the day type, the meal of
// the hour (its usual first), the checks late in the evening, water when behind; a day ahead
// only plans, a past day only asks about planned food. All data is made up.

@Suite("Next up")
struct NextUpTests {
    let today = DayKey(year: 2030, month: 5, day: 14)
    let meals = MealSlot.decode("") // breakfast 7:30, lunch 12:30, snack 15:30, dinner 18:30
    let oats = NextUp.Usual(item: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", name: "Usual breakfast", emoji: "🥣",
                            energy: 456, isSavedMeal: true)
    let salad = NextUp.Usual(item: "usda:11251", name: "Lettuce", emoji: "🥬", energy: 30, isSavedMeal: false, amount: "200 g")

    func input(_ hour: Int, _ minute: Int = 0, day: DayKey? = nil, logged: [String] = [],
               planned: [NextUp.Planned] = [], usual: [String: NextUp.Usual] = [:], dayType: String? = nil,
               weighIn: Bool = false, checks: Int = 0, water: Double = 0, waterGoal: Double = 0,
               dayStartHour: Int = 0) -> NextUp.Input {
        NextUp.Input(day: day ?? today, today: today, minutes: hour * 60 + minute, dayStartHour: dayStartHour, meals: meals,
                     logged: logged, planned: planned, usual: usual, dayTypeSuggestion: dayType, weighInDue: weighIn,
                     openChecks: checks, water: water, waterGoal: waterGoal, waterGlass: 250)
    }

    func kinds(_ input: NextUp.Input) -> [NextUp.Kind] {
        NextUp.items(input).map(\.kind)
    }

    // MARK: Meals

    @Test func theMealOfTheHourWithItsUsual() {
        let first = NextUp.first(input(7, 40, usual: ["breakfast": oats]))
        #expect(first.kind == .logUsual(meal: "breakfast", item: oats.item))
        #expect(first.title == "Breakfast – your usual")
        #expect(first.subtitle == "Usual breakfast · 456 kcal")
        #expect(first.emoji == "🥣")
        #expect(first.link == .log(item: oats.item, meal: "breakfast"))
    }

    @Test func withoutAUsualItSaysLogTheMeal() {
        let first = NextUp.first(input(12, 20))
        #expect(first.kind == .logMeal(meal: "lunch"))
        #expect(first.title == "Log Lunch")
        #expect(first.link == .add(meal: "lunch", day: nil, text: nil))
        // A food's usual names its amount.
        let food = NextUp.first(input(12, 20, usual: ["lunch": salad]))
        #expect(food.subtitle == "Lettuce · 200 g · 30 kcal")
    }

    @Test func aLateBreakfastIsStillBreakfast() {
        #expect(NextUp.first(input(9, 30)).kind == .logMeal(meal: "breakfast"))
    }

    @Test func neverAMealAlreadyLogged() {
        // Lunch is eaten: nothing for the meal of the hour.
        #expect(kinds(input(12, 40, logged: ["breakfast", "lunch"])).isEmpty)
        #expect(NextUp.first(input(12, 40, logged: ["breakfast", "lunch"])).kind == .none)
        #expect(NextUp.first(input(12, 40, logged: ["breakfast", "lunch"])).title == "All done for now")
    }

    @Test func snacksOnlyAroundTheirTimeOrWithAUsual() {
        // 5:00 and 22:00: the clock says Snacks – not a next thing.
        #expect(kinds(input(5, 0)).isEmpty)
        #expect(kinds(input(22, 0, logged: ["breakfast", "lunch", "dinner"])).isEmpty)
        // At snack time it is.
        #expect(NextUp.first(input(15, 30, logged: ["breakfast", "lunch"])).kind == .logMeal(meal: "snack"))
        // With a usual snack, also late.
        let apple = NextUp.Usual(item: "usda:09003", name: "Apple", emoji: "🍎", energy: 95, isSavedMeal: false)
        #expect(NextUp.first(input(22, 0, logged: ["breakfast", "lunch", "dinner"], usual: ["snack": apple])).kind
                == .logUsual(meal: "snack", item: "usda:09003"))
    }

    // MARK: Planned food

    @Test func plannedBeatsTheUsual() {
        let pasta = NextUp.Planned(id: "g1", meal: "lunch", name: "Pasta", energy: 650, minutes: 12 * 60 + 30)
        let first = NextUp.first(input(12, 15, planned: [pasta], usual: ["lunch": salad]))
        #expect(first.kind == .confirmPlanned(id: "g1", meal: "lunch"))
        #expect(first.title == "Eaten as planned?")
        #expect(first.subtitle == "Lunch · Pasta · 650 kcal")
        #expect(first.emoji == "🥗")
        #expect(first.link == .today(day: nil))
        // The usual of a planned meal isn't offered as well.
        #expect(!kinds(input(12, 15, planned: [pasta], usual: ["lunch": salad])).contains(.logUsual(meal: "lunch", item: salad.item)))
    }

    @Test func plannedFoodIsAskedAboutOnceItsTimeComes() {
        let dinner = NextUp.Planned(id: "d", meal: "dinner", name: "Curry", energy: 720, minutes: 18 * 60 + 30)
        // At noon dinner is far off: lunch is next, nothing to confirm.
        #expect(kinds(input(12, 0, logged: ["breakfast"], planned: [dinner])) == [.logMeal(meal: "lunch")])
        // Within half an hour of its time.
        #expect(NextUp.first(input(18, 5, logged: ["breakfast", "lunch"], planned: [dinner])).kind
                == .confirmPlanned(id: "d", meal: "dinner"))
        // A breakfast planned and never ticked is still asked about in the afternoon, first.
        let breakfast = NextUp.Planned(id: "b", meal: "breakfast", name: "Oats", energy: 380, minutes: 7 * 60 + 30)
        let afternoon = kinds(input(15, 0, logged: ["lunch"], planned: [dinner, breakfast]))
        #expect(afternoon.first == .confirmPlanned(id: "b", meal: "breakfast"))
        #expect(!afternoon.contains(.confirmPlanned(id: "d", meal: "dinner")))
    }

    @Test func foodsPlannedOneByOneAreAskedAboutAsOneMeal() {
        // The same meal and time: one id; a group keeps its own; another time is another question.
        let dinnerID = NextUp.Planned.groupedID(group: "", meal: "dinner", minutes: 18 * 60 + 30)
        #expect(dinnerID == "meal:dinner@1110")
        #expect(NextUp.Planned.groupedID(group: "recipe:A#B", meal: "dinner", minutes: 1110) == "recipe:A#B")
        #expect(NextUp.Planned.groupedID(group: "", meal: "dinner", minutes: 19 * 60) != dinnerID)
        #expect(NextUp.Planned.groupedID(group: "", meal: "lunch", minutes: 18 * 60 + 30) != dinnerID)
        // Named after the food with the most energy, whatever the order.
        let foods: [(name: String, energy: Double)] = [("Tomato", 44), ("Salmon, baked", 389), ("Potatoes, boiled", 144)]
        let name = NextUp.Planned.groupName(foods)
        let reversed = NextUp.Planned.groupName(Array(foods.reversed()))
        #expect(name == "Salmon, baked +\u{00A0}2\u{00A0}more")
        #expect(reversed == name)
        // "+ 2 more" never breaks apart where a line wraps: only the space before "+" may.
        #expect(name.hasSuffix(" +\u{00A0}2\u{00A0}more"))
        #expect(!name.contains("+ ") && !name.contains(" more"))
        let single: [(name: String, energy: Double)] = [("Pasta", 650)]
        #expect(NextUp.Planned.groupName(single) == "Pasta")
        #expect(NextUp.Planned.groupName([]) == "")
        // One confirmation with the meal's name.
        let dinner = NextUp.Planned(id: dinnerID, meal: "dinner", name: name, energy: 577, minutes: 18 * 60 + 30)
        let first = NextUp.first(input(18, 15, logged: ["breakfast", "lunch"], planned: [dinner]))
        #expect(first.kind == .confirmPlanned(id: "meal:dinner@1110", meal: "dinner"))
        #expect(first.subtitle == "Dinner · Salmon, baked +\u{00A0}2\u{00A0}more · 577 kcal")
    }

    @Test func aPlannedMealHasShorterSubtitlesForANarrowLine() {
        let name = "Salmon, baked +\u{00A0}2\u{00A0}more"
        let dinner = NextUp.Planned(id: "meal:dinner@1110", meal: "dinner", name: name, energy: 577, minutes: 18 * 60 + 30)
        let first = NextUp.first(input(18, 15, logged: ["breakfast", "lunch"], planned: [dinner]))
        #expect(first.emoji?.isEmpty == false)
        // The meal's name goes first (its emoji shows the meal), then the kcal; the food stays.
        #expect(first.subtitleForms == ["Dinner · \(name) · 577 kcal", "\(name) · 577 kcal", name])
        // The widget's copy of it in the snapshot file gives the same forms.
        #expect(TodaySnapshot.Next(first).subtitleForms == first.subtitleForms)
        // Without the meal's emoji, or with no food name, the meal's name stays: one form.
        #expect(NextUp.subtitleForms("Dinner · \(name) · 577 kcal", kind: "confirmPlanned", emoji: nil)
                == ["Dinner · \(name) · 577 kcal"])
        #expect(NextUp.subtitleForms("Dinner · 577 kcal", kind: "confirmPlanned", emoji: "🍝") == ["Dinner · 577 kcal"])
        // Other kinds keep their subtitle whole ("Lettuce · 200 g · 30 kcal" leads with the food).
        #expect(NextUp.subtitleForms("Lettuce · 200 g · 30 kcal", kind: "logUsual", emoji: "🥬") == ["Lettuce · 200 g · 30 kcal"])
        #expect(NextUp.subtitleForms(nil, kind: "weighIn", emoji: nil).isEmpty)
        #expect(NextUp.subtitleForms("", kind: "confirmPlanned", emoji: "🍝").isEmpty)
    }

    // MARK: Coach

    @Test func weighInComesFirstInTheMorning() {
        let morning = kinds(input(7, 0, usual: ["breakfast": oats], weighIn: true))
        #expect(morning.first == .weighIn)
        #expect(morning.dropFirst().first == .logUsual(meal: "breakfast", item: oats.item))
        #expect(NextUp.first(input(7, 0, weighIn: true)).link == .weigh(value: nil, check: false))
    }

    @Test func aDayTypeQuestionComesBeforeTheMeal() {
        let items = NextUp.items(input(17, 0, logged: ["breakfast", "lunch", "snack"], dayType: "Gym"))
        #expect(items.first?.kind == .answerDayType)
        #expect(items.first?.title == "Gym day?")
        #expect(NextUp.first(input(17, 0, dayType: "Rest day")).title == "Rest day?")
        #expect(NextUp.first(input(17, 0, dayType: "Tennistag")).title == "Tennistag?")
        #expect(NextUp.first(input(17, 0, dayType: "  ")).kind != .answerDayType)
    }

    @Test func aLateEveningShowsTheChecks() {
        // At 14:00 the checks come after the meal.
        #expect(kinds(input(14, 0, logged: ["breakfast"], checks: 2)) == [.logMeal(meal: "lunch"), .tickChecks(count: 2)])
        // From 20:00 before it.
        let late = NextUp.items(input(20, 15, logged: ["breakfast", "lunch"], checks: 1))
        #expect(late.first?.kind == .tickChecks(count: 1))
        #expect(late.first?.title == "1 check left")
        #expect(late.map(\.kind).contains(.logMeal(meal: "dinner")))
        #expect(NextUp.first(input(21, 0, checks: 3)).title == "3 checks left")
    }

    @Test func lateEveningFollowsALateDinner() {
        var late = input(20, 30)
        late.meals = meals.map { $0.id == "dinner" ? MealSlot(id: "dinner", name: "Dinner", emoji: "🍝", minutes: 20 * 60) : $0 }
        // Dinner at 20:00: the late evening starts at 21:30.
        #expect(!NextUp.isLateEvening(late))
        late.minutes = 21 * 60 + 30
        #expect(NextUp.isLateEvening(late))
    }

    // MARK: Water

    @Test func waterWhenBehindTheDaysPace() {
        // 14:00 is half the water day: 1,000 of 2,000 ml expected.
        #expect(NextUp.waterBehind(input(14, 0, water: 500, waterGoal: 2000)))
        #expect(!NextUp.waterBehind(input(14, 0, water: 800, waterGoal: 2000)))
        #expect(!NextUp.waterBehind(input(6, 0, water: 0, waterGoal: 2000)))
        #expect(!NextUp.waterBehind(input(14, 0, water: 0, waterGoal: 0)))
        let item = NextUp.items(input(14, 0, logged: ["breakfast", "lunch"], water: 500, waterGoal: 2000)).last
        #expect(item?.kind == .water)
        #expect(item?.subtitle == "1,500 ml to go")
        #expect(item?.link == .water(ml: nil))
    }

    // MARK: Other days

    @Test func aDayAheadOnlyPlans() {
        let tomorrow = today.adding(days: 1)
        let pasta = NextUp.Planned(id: "p", meal: "lunch", name: "Pasta", energy: 650, minutes: 12 * 60 + 30)
        let items = NextUp.items(input(8, 0, day: tomorrow, planned: [pasta], usual: ["breakfast": oats], weighIn: true, checks: 2))
        #expect(items.map(\.kind) == [.logUsual(meal: "breakfast", item: oats.item), .logMeal(meal: "snack"), .logMeal(meal: "dinner")])
        #expect(items.first?.title == "Plan Breakfast – your usual")
        #expect(items[2].title == "Plan Dinner")
        // Out of the app it opens that day.
        #expect(items.allSatisfy { $0.link == .today(day: tomorrow) })
    }

    @Test func aPastDayOnlyAsksAboutPlannedFood() {
        let yesterday = today.adding(days: -1)
        let dinner = NextUp.Planned(id: "d", meal: "dinner", name: "Curry", energy: 720, minutes: 18 * 60 + 30)
        let items = NextUp.items(input(9, 0, day: yesterday, planned: [dinner], weighIn: true, checks: 2))
        #expect(items.map(\.kind) == [.confirmPlanned(id: "d", meal: "dinner")])
        #expect(items.first?.link == .today(day: yesterday))
        #expect(NextUp.first(input(9, 0, day: yesterday)).kind == .none)
        #expect(NextUp.first(input(9, 0, day: yesterday)).link == .today(day: yesterday))
    }

    // MARK: The day start

    @Test func afterMidnightBelongsToTheDayBefore() {
        // Day start 3:00: at 0:30 it is late on the 14th – checks, not breakfast.
        let night = input(0, 30, logged: ["breakfast", "lunch", "dinner"], checks: 2, dayStartHour: 3)
        #expect(NextUp.isLateEvening(night))
        #expect(NextUp.first(night).kind == .tickChecks(count: 2))
    }

    @Test func itemsHaveStableIDsAndKindNames() {
        let pasta = NextUp.Planned(id: "g1", meal: "lunch", name: "Pasta", energy: 650, minutes: 12 * 60 + 30)
        let items = NextUp.items(input(12, 15, planned: [pasta, pasta], dayType: "Gym", weighIn: true, checks: 1))
        #expect(items.map(\.id) == ["weigh", "confirm:g1", "daytype", "checks"])
        #expect(items.map(\.kind.name) == ["weighIn", "confirmPlanned", "answerDayType", "tickChecks"])
        #expect(items[1].kind.meal == "lunch")
        #expect(items[1].spoken == "Eaten as planned?, Lunch · Pasta · 650 kcal")
    }

    @Test func energyCanBeWrittenByTheApp() {
        let first = NextUp.first(input(7, 40, usual: ["breakfast": oats]), energy: { "\(Int($0)) Kalorien" })
        #expect(first.subtitle == "Usual breakfast · 456 Kalorien")
    }
}
