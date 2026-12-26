import Foundation
import NinaCore

// Round 10's Today screenshots (`-Demo -DemoScreen <name>`, made-up demo data only, at 12:30):
// - `today` keeps working: the summary card, the compact coach card closed, the meals, the field;
// - `today-coach-open`: the coach card opened in place (every check, the week average, Ask Nina
//   and Body Progress) – the demo never writes the device's open/closed choice;
// - `today-typing`: the log field with "2 eggs and toast" typed and its suggestions above it (they
//   show without the keyboard too, so the shot has them whether the simulator raises it or not).
// Build 85:
// - `today-groups`: Breakfast's oats and milk become the saved "Avocado toast with egg" logged in
//   one go – one row, opened, its three foods under it – and Lunch folded to its header (TodayView
//   scrolls to Breakfast). The demo's own folds (`TodayFolds.demo`): the device's are never written.
extension AppModel {
    /// Round 10's Today demo screens; false for any other name (`applyLaunchOptions` goes on).
    func demoScreenToday(_ screen: String) -> Bool {
        switch screen {
        case "today-coach-open":
            prepareTodayDemo(screen)
            return true
        case "today-groups":
            prepareTodayDemo(screen)
            seedGroupsDemo()
            return true
        case "today-typing":
            prepareTodayDemo(screen)
            let field = TodayLogField.demo
            field.text = "2 eggs and toast"
            field.showsPanelUnfocused = true
            field.focus()
            return true
        default:
            return false
        }
    }

    /// `today-groups`: a saved meal logged into today's Breakfast in one go (in place of the usual
    /// oats and milk), opened; Lunch folded. Only the demo store and the demo's folds.
    private func seedGroupsDemo() {
        guard launch.isDemo else { return }
        let store = self.store
        let meals = store.recipes().filter { $0.recipeKind == .meal }
        guard let recipe = meals.first(where: { $0.displayName == "Avocado toast with egg" }) ?? meals.first else { return }
        let breakfast = MealSlot.breakfast.id
        let usual = store.entries(on: today).filter { $0.meal == breakfast && ($0.name == "Oats" || $0.name == "Milk 2%") }
        if !usual.isEmpty { store.purge(usual) }
        let logged = store.logRecipe(recipe, day: today, meal: breakfast, time: today.date(minutes: 7 * 60 + 25), status: .eaten,
                                     source: "recipe", language: language)
        let folds = TodayFolds.demo
        if let group = logged.first?.groupID, !group.isEmpty {
            folds.setOpen(MealRows.key(groupID: group, meal: breakfast), true, today: today)
        }
        folds.setCollapsed(MealSlot.lunch.id, true)
    }
}
