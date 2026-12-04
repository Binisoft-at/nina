import SwiftUI
import BinisoftKit
import NinaCore

/// What "Adjust & Log…" or "Edit Meal…" opens on: the foods as they were when it opened (values,
/// not the records) and where they go.
struct MealAdjustSession: Identifiable {
    enum Target {
        /// Log a saved meal, adjusted, to a meal of a day.
        case log(recipeID: UUID, day: DayKey, meal: String)
        /// Change the entries of a meal logged together.
        case edit(MealEditGroup)
    }

    let id = UUID()
    let title: String
    let target: Target
    let parts: [MealAdjust.Part]

    /// A saved meal's foods at their saved amounts.
    init(recipe: Recipe, day: DayKey, meal: String) {
        title = recipe.displayName
        target = .log(recipeID: recipe.uuid, day: day, meal: meal)
        parts = recipe.sortedItems.map { MealAdjust.Part(item: $0) }
    }

    /// Entries logged together (one group of a diary meal).
    init(entries: [LogEntry]) {
        title = "Edit Meal"
        target = .edit(MealEditGroup(entries: entries))
        parts = entries.map { MealAdjust.Part(entry: $0) }
    }

    var isLogging: Bool {
        if case .log = target { return true }
        return false
    }

    var day: DayKey {
        switch target {
        case .log(_, let day, _): return day
        case .edit(let group): return group.day
        }
    }

    var meal: String {
        switch target {
        case .log(_, _, let meal): return meal
        case .edit(let group): return group.meal
        }
    }
}

/// Today's meal + menu: "Adjust & Log" with the saved meals; each opens the sheet for this meal
/// and day with its usual amounts filled in.
struct MealAdjustLogMenu: View {
    let meals: [Recipe]
    let day: DayKey
    let meal: String

    @Environment(AppModel.self) private var app

    var body: some View {
        Menu("Adjust & Log", systemImage: "slider.horizontal.3") {
            ForEach(meals) { recipe in
                Button("\(recipe.symbol) \(recipe.displayName)") {
                    app.adjustAndLog(recipe, day: day, meal: meal)
                }
            }
        }
    }
}

/// Today's meal + menu: "Edit Meal…" for the foods of this meal that were logged together (a saved
/// meal logged in one tap). Several such groups in one meal: a submenu named by their foods.
struct MealAdjustGroupMenu: View {
    let entries: [LogEntry]

    @Environment(AppModel.self) private var app

    private var groups: [[LogEntry]] {
        MealAdjust.groups(entries.map(\.groupID)).map { indexes in indexes.map { entries[$0] } }
    }

    var body: some View {
        let found = groups
        if found.count == 1, let group = found.first {
            Button("Edit Meal…", systemImage: "slider.horizontal.3") { app.editMeal(group) }
        } else if found.count > 1 {
            Menu("Edit Meal", systemImage: "slider.horizontal.3") {
                ForEach(found.indices, id: \.self) { index in
                    Button(MealAdjust.groupTitle(found[index].map(\.displayName))) { app.editMeal(found[index]) }
                }
            }
        }
    }
}
