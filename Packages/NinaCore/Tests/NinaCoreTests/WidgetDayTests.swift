import Foundation
import Testing
@testable import NinaCore

// What the widgets work out from today's snapshot on their own: the meal of the hour (for the
// Log Food link), the next thing as the hours go by, the large widget's meals. Made-up data.

private var dayUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private let widgetDay = DayKey(year: 2030, month: 5, day: 14)

private func dayTime(_ minutes: Int) -> Date { widgetDay.date(minutes: minutes, calendar: dayUTC) }

@Suite("Widget day")
struct WidgetDayTests {
    let oats = TodaySnapshot.QuickItem(id: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", name: "Usual breakfast", emoji: "🥣",
                                       energy: 456, meal: "breakfast", isSavedMeal: true,
                                       link: NinaLink.log(item: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: "breakfast").string)

    func snapshot(logged: [String] = [], meals: [TodaySnapshot.MealLine]? = nil, next: TodaySnapshot.Next? = nil) -> TodaySnapshot {
        var snapshot = TodaySnapshot(day: widgetDay.rawValue, energy: 0, energyGoal: 2100, protein: 0, proteinGoal: 140, carbs: 0,
                                     carbsGoal: 230, fat: 0, fatGoal: 70, water: 0, waterGoal: 2400, updatedAt: dayTime(6 * 60))
        snapshot.mealSlots = MealSlot.defaults
        snapshot.loggedMeals = logged
        snapshot.meals = meals
        snapshot.next = next
        return snapshot
    }

    // MARK: The file

    @Test func aFileWithoutTheNewFieldsStillReads() throws {
        let read = try JSONDecoder().decode(TodaySnapshot.self, from: Data(SnapshotCompatTests.currentBuildFile.utf8))
        #expect(read.mealSlots == nil)
        #expect(read.loggedMeals == nil)
        #expect(read.meals == nil)
        // Its meals are the built-in ones, nothing logged; no meal of the hour.
        #expect(read.mealRows().map(\.id) == ["breakfast", "lunch", "snack", "dinner"])
        #expect(read.mealOfTheHour(at: dayTime(12 * 60), calendar: dayUTC) == nil)
        #expect(read.addLink(at: dayTime(12 * 60), calendar: dayUTC) == .add(meal: nil, day: nil, text: nil))
        let next = try JSONDecoder().decode(TodaySnapshot.Next.self, from: Data(#"{"kind":"weighIn","title":"Weigh in","link":"nina://weigh"}"#.utf8))
        #expect(next.target == nil)
        #expect(next.energy == nil)
    }

    @Test func theNewFieldsRoundTrip() throws {
        let filled = snapshot(logged: ["breakfast"], meals: [TodaySnapshot.MealLine(id: "lunch", planned: 620, usual: oats)],
                              next: TodaySnapshot.Next(kind: "confirmPlanned", title: "Eaten as planned?", meal: "lunch",
                                                       link: "nina://today", target: "planned:lunch", energy: 620))
        let read = try JSONDecoder().decode(TodaySnapshot.self, from: JSONEncoder().encode(filled))
        #expect(read == filled)
    }

    @Test func aNewDayKeepsTheMealsWithNothingLogged() {
        let old = snapshot(logged: ["breakfast"], meals: [TodaySnapshot.MealLine(id: "breakfast", eaten: 456, isLogged: true)])
        let next = old.current(today: widgetDay.adding(days: 1, calendar: dayUTC))
        #expect(next.mealSlots == MealSlot.defaults)
        #expect(next.loggedMeals == [])
        #expect(next.meals == nil)
    }

    @Test func theNextThingCarriesItsTarget() {
        let usual = NextUp.Item(kind: .logUsual(meal: "breakfast", item: oats.id), title: "Breakfast – your usual",
                                symbol: "plus.circle", link: .log(item: oats.id, meal: "breakfast"))
        #expect(TodaySnapshot.Next(usual, energy: 456).target == oats.id)
        #expect(TodaySnapshot.Next(usual, energy: 456).energy == 456)
        let planned = NextUp.Item(kind: .confirmPlanned(id: "planned:dinner", meal: "dinner"), title: "Eaten as planned?",
                                  symbol: "checkmark.circle", link: .today(day: nil))
        #expect(TodaySnapshot.Next(planned).target == "planned:dinner")
        let weigh = NextUp.Item(kind: .weighIn, title: "Weigh in", symbol: "scalemass", link: .weigh(value: nil, check: false))
        #expect(TodaySnapshot.Next(weigh).target == nil)
    }

    // MARK: The meal of the hour

    @Test func logFoodOpensTheMealOfTheHour() {
        let day = snapshot()
        #expect(day.addLink(at: dayTime(7 * 60 + 40), calendar: dayUTC) == .add(meal: "breakfast", day: nil, text: nil))
        #expect(day.addLink(at: dayTime(12 * 60 + 10), calendar: dayUTC) == .add(meal: "lunch", day: nil, text: nil))
        #expect(day.addLink(at: dayTime(15 * 60 + 30), calendar: dayUTC) == .add(meal: "snack", day: nil, text: nil))
        // A late breakfast with nothing logged is still breakfast; once logged, the clock decides.
        #expect(day.mealOfTheHour(at: dayTime(9 * 60 + 30), calendar: dayUTC)?.id == "breakfast")
        #expect(snapshot(logged: ["breakfast"]).mealOfTheHour(at: dayTime(9 * 60 + 30), calendar: dayUTC)?.id == "snack")
        #expect(day.addLink(at: dayTime(12 * 60), calendar: dayUTC).url.absoluteString == "nina://add?meal=lunch")
    }

    // MARK: The next thing as the hours go by

    @Test func aStaleMealThingMovesOn() {
        // Written at breakfast; by lunch the usual of lunch (from the quick list) is the next thing.
        let breakfast = TodaySnapshot.Next(kind: "logUsual", title: "Breakfast – your usual", meal: "breakfast",
                                           link: NinaLink.log(item: oats.id, meal: "breakfast").string, target: oats.id, energy: 456)
        var day = snapshot(logged: ["breakfast"], next: breakfast)
        let salad = TodaySnapshot.QuickItem(id: "usda:11251", name: "Lettuce", emoji: "🥬", energy: 30, meal: "lunch",
                                            amount: "200 g", link: NinaLink.log(item: "usda:11251", meal: "lunch").string)
        day.quick = [salad]
        let lunch = day.nextShown(at: dayTime(12 * 60 + 20), calendar: dayUTC)
        #expect(lunch?.kind == "logUsual")
        #expect(lunch?.meal == "lunch")
        #expect(lunch?.title == "Lunch – your usual")
        #expect(lunch?.subtitle == "Lettuce · 200 g · 30 kcal")
        #expect(lunch?.target == "usda:11251")
        // Without a usual it says to log the meal.
        day.quick = []
        #expect(day.nextShown(at: dayTime(12 * 60 + 20), calendar: dayUTC)?.title == "Log Lunch")
    }

    @Test func plannedFoodAtTheMealComesFirst() {
        let day = snapshot(logged: ["breakfast", "lunch"], meals: [TodaySnapshot.MealLine(id: "dinner", planned: 620)])
        let dinner = day.nextShown(at: dayTime(18 * 60 + 20), calendar: dayUTC)
        #expect(dinner?.kind == "confirmPlanned")
        #expect(dinner?.subtitle == "Dinner · 620 kcal")
        #expect(dinner?.energy == 620)
    }

    @Test func otherThingsStayAsWritten() {
        let check = TodaySnapshot.Next(kind: "tickChecks", title: "2 checks open", link: "nina://today")
        #expect(snapshot(next: check).nextShown(at: dayTime(20 * 60), calendar: dayUTC) == check)
        let weigh = TodaySnapshot.Next(kind: "weighIn", title: "Weigh in", link: "nina://weigh")
        #expect(snapshot(next: weigh).nextShown(at: dayTime(7 * 60), weighInOpen: true, calendar: dayUTC) == weigh)
        // Once the weigh-in has closed, the meal of the hour.
        #expect(snapshot(next: weigh).nextShown(at: dayTime(12 * 60), weighInOpen: false, calendar: dayUTC)?.title == "Log Lunch")
    }

    @Test func aLoggedMealHasNoNextThing() {
        let lunch = TodaySnapshot.Next(kind: "logMeal", title: "Log Lunch", meal: "lunch", link: "nina://add?meal=lunch")
        let day = snapshot(logged: ["breakfast", "lunch"], next: lunch)
        // Lunch got logged elsewhere (the widget's own tap): nothing until the snack's time.
        #expect(day.nextShown(at: dayTime(13 * 60), calendar: dayUTC) == nil)
        let done = TodaySnapshot.Next(kind: "none", title: "All done for now", link: "nina://today")
        #expect(snapshot(logged: ["breakfast", "lunch"], next: done).nextShown(at: dayTime(13 * 60), calendar: dayUTC) == done)
    }

    @Test func snacksFarFromTheirTimeArentANextThing() {
        let day = snapshot(logged: ["breakfast", "lunch", "dinner"])
        #expect(day.nextShown(at: dayTime(22 * 60 + 30), calendar: dayUTC) == nil)
        #expect(day.nextShown(at: dayTime(15 * 60 + 15), calendar: dayUTC)?.title == "Log Snacks")
    }

    // MARK: The large widget's meals

    @Test func mealRowsRunLikeTheDay() {
        let day = snapshot(logged: ["breakfast"], meals: [TodaySnapshot.MealLine(id: "breakfast", eaten: 456, isLogged: true),
                                                          TodaySnapshot.MealLine(id: "dinner", planned: 620)])
        let rows = day.mealRows()
        #expect(rows.map(\.id) == ["breakfast", "lunch", "snack", "dinner"])
        #expect(rows[0].line.eaten == 456)
        #expect(rows[1].line == TodaySnapshot.MealLine(id: "lunch"))
        #expect(rows[3].line.planned == 620)
        #expect(day.mealRows(limit: 2).count == 2)
        #expect(day.mealSlot("dinner")?.name == "Dinner")
        #expect(day.mealSlot("brunch") == nil)
    }

    @Test func quickItemsAreFoundByID() {
        var day = snapshot(meals: [TodaySnapshot.MealLine(id: "breakfast", usual: oats)])
        #expect(day.quickItem(oats.id) == oats)
        day.meals = nil
        #expect(day.quickItem(oats.id) == nil)
    }
}

@Suite("Widget action line")
struct WidgetCapsuleTests {
    var day: TodaySnapshot {
        var snapshot = TodaySnapshot(day: widgetDay.rawValue, energy: 456, energyGoal: 2100, protein: 30, proteinGoal: 140, carbs: 60,
                                     carbsGoal: 230, fat: 12, fatGoal: 70, water: 0, waterGoal: 2400, updatedAt: dayTime(6 * 60))
        snapshot.mealSlots = MealSlot.defaults
        snapshot.loggedMeals = ["breakfast"]
        return snapshot
    }

    let check = CoachSnapshot.Check(id: "creatine", name: "Creatine", emoji: "💊", dose: "", state: .open, isOptional: false)

    @Test func undoComesFirstWhileItLasts() {
        let offer = WidgetUndoOffer(actionID: UUID(), text: "Added Apple · 95 kcal", until: dayTime(12 * 60 + 2))
        #expect(WidgetCapsule.at(dayTime(12 * 60), snapshot: day, undo: offer, weighIn: true, calendar: dayUTC) == .undo(offer))
        #expect(WidgetCapsule.at(dayTime(12 * 60 + 2), snapshot: day, undo: offer, calendar: dayUTC) != .undo(offer))
    }

    @Test func theWeighInThenTheMealThenTheCheck() {
        #expect(WidgetCapsule.at(dayTime(7 * 60), snapshot: day, weighIn: true, nextCheck: check, calendar: dayUTC) == .weighIn)
        guard case .next(let lunch) = WidgetCapsule.at(dayTime(12 * 60 + 20), snapshot: day, weighIn: false, nextCheck: check,
                                                       calendar: dayUTC) else {
            Issue.record("Lunch should be next")
            return
        }
        #expect(lunch.title == "Log Lunch")
        var done = day
        done.loggedMeals = ["breakfast", "lunch"]
        #expect(WidgetCapsule.at(dayTime(13 * 60), snapshot: done, nextCheck: check, calendar: dayUTC) == .check(check))
        #expect(WidgetCapsule.at(dayTime(13 * 60), snapshot: done, calendar: dayUTC) == .allDone)
    }

    @Test func theUsualBehindANextThing() {
        let next = TodaySnapshot.Next(kind: "logUsual", title: "Lunch – your usual", emoji: "🥗", meal: "lunch",
                                      link: "nina://log?item=usda%3A11251&meal=lunch", target: "usda:11251", energy: 30, name: "Lettuce")
        let item = WidgetCapsule.usual(of: next, in: day)
        #expect(item?.id == "usda:11251")
        #expect(item?.name == "Lettuce")
        #expect(item?.energy == 30)
        #expect(item?.isSavedMeal == false)
        let planned = TodaySnapshot.Next(kind: "confirmPlanned", title: "Eaten as planned?", link: "nina://today", target: "G1")
        #expect(WidgetCapsule.usual(of: planned, in: day) == nil)
    }
}
