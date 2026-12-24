import Foundation
import SwiftData
import NinaCore

// Round 10's nutrition score screenshots (`-Demo -DemoScreen <name>`, made-up demo data only, at
// the demo's fixed time of day, 12:30). The demo diary's weeks carry a food group on every food,
// so each part of the score has something to judge:
// - `today-score`: Today on yesterday, scrolled to the Your day card with its score row (TodayView
//   scrolls; the demo shows Your day for past days only);
// - `score-detail` (large text too): yesterday's score sheet – a final score, the three groups,
//   training fuel "Not judged" on a rest day and the alcohol row (a made-up glass of red wine);
// - `score-week`: Insights → Nutrition scrolled to the score card – the week's mean, 8 weeks of
//   bars and today's score so far with its dashed ring (InsightsView scrolls);
// - `score-notscored`: the sheet of a day with only breakfast logged – "Not scored", why, and
//   "Add What's Missing".
extension AppModel {
    /// The score's demo screens; false for any other name (`applyLaunchOptions` goes on).
    func demoScreenScore(_ screen: String) -> Bool {
        guard launch.isDemo else { return false }
        let calendar = store.calendar
        let yesterday = today.adding(days: -1, calendar: calendar)
        switch screen {
        case "today-score":
            prepareTodayDemo(screen)
            addDemoWine(on: yesterday)
            selectedDay = yesterday
        case "score-detail":
            prepareTodayDemo(screen)
            addDemoWine(on: yesterday)
            selectedDay = yesterday
            sheet = .nutritionScore(day: yesterday)
        case "score-week":
            showProgress(.nutrition)
        case "score-notscored":
            let day = today.adding(days: -2, calendar: calendar)
            keepOnlyBreakfast(on: day)
            prepareTodayDemo(screen)
            selectedDay = day
            sheet = .nutritionScore(day: day)
        default:
            return false
        }
        return true
    }

    /// A glass of red wine (125 ml, from the bundled catalog) at the day's dinner: the score sheet's
    /// alcohol row. Only the demo store.
    private func addDemoWine(on day: DayKey) {
        guard launch.isDemo, let wine = FoodCatalog.bundled[FoodRef("usda:14096")] else { return }
        let glass = wine.servings.first?.amount ?? 125
        let meal = settings.meals.contains(where: { $0.id == MealSlot.dinner.id }) ? MealSlot.dinner.id
            : (settings.meals.last?.id ?? MealSlot.dinner.id)
        let amount = AmountText(quantity: 1, unitLabel: wine.servings.first?.label(.english) ?? "glass",
                                unitAmount: glass, baseUnit: wine.unit)
        store.log(wine, amount: amount, day: day, meal: meal, time: day.date(minutes: 19 * 60 + 15, calendar: store.calendar),
                  source: "demo", language: .english)
        refresh(reason: "demo")
    }

    /// Everything but breakfast goes from `day` (for good – only the demo store), so less than
    /// half of its target is logged.
    private func keepOnlyBreakfast(on day: DayKey) {
        guard launch.isDemo else { return }
        let store = self.store
        let others = store.entries(on: day).filter { $0.meal != MealSlot.breakfast.id }
        if !others.isEmpty { store.purge(others) }
        refresh(reason: "demo")
    }
}
