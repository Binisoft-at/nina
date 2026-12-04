import Foundation
import SwiftData
import NinaCore

// A corrected food reaches the saved meals and recipes that use it (`FoodUses` in NinaCore): the
// food editor and imports (an AI Package answer that updates a food) bring the parts linked to it
// up to date, with one message "also in 2 meals" whose Undo puts them back. Past diary entries stay
// as they were logged. Compiled into the app and the watch: Foundation and SwiftData only.

/// What bringing saved meals and recipes up to date with corrected foods changed.
struct FoodUseUpdate {
    /// One part: found again by its recipe, place and food (a recipe saved again keeps them).
    struct Change {
        let recipe: UUID
        let sortOrder: Double
        let foodRef: String
        let before: String
        let after: String
    }

    var changes: [Change] = []
    /// Saved meals and recipes that changed.
    var meals = 0
    var recipes = 0

    var isEmpty: Bool { changes.isEmpty }

    /// "also in 2 meals"; nil when nothing changed.
    var text: String? { FoodUses.text(meals: meals, recipes: recipes) }
}

extension NinaStore {
    /// Gives the parts of saved meals and recipes linked to `foods` the foods' values for their
    /// amounts (`FoodUses.updatedValues`) and touches those meals and recipes, so other devices get
    /// them. Meals and recipes in Recently Deleted stay as they are.
    @discardableResult
    func updateUses(of foods: [Food], saveNow: Bool = true) -> FoodUseUpdate {
        updateUses(records: foods.filter { $0.deletedAt == nil }.map(\.record), saveNow: saveNow)
    }

    /// The same for foods as the library has them: a built-in food reset to its built-in values
    /// (its own version gone) gives those values back to the parts that use it.
    @discardableResult
    func updateUses(records list: [FoodRecord], saveNow: Bool = true) -> FoodUseUpdate {
        var records: [String: FoodRecord] = [:]
        for record in list { records[record.ref.rawValue] = record }
        guard !records.isEmpty else { return FoodUseUpdate() }
        let refs = Array(records.keys)
        let descriptor = FetchDescriptor<RecipeItem>(predicate: #Predicate<RecipeItem> { refs.contains($0.foodRef) })
        let items = (try? context.fetch(descriptor)) ?? []
        var update = FoodUseUpdate()
        var touched: [UUID: Recipe] = [:]
        for item in items {
            guard let recipe = item.recipe, recipe.deletedAt == nil, let record = records[item.foodRef],
                  let values = FoodUses.updatedValues(amount: item.amount, stored: item.values, food: record) else { continue }
            let after = values.encoded
            update.changes.append(FoodUseUpdate.Change(recipe: recipe.uuid, sortOrder: item.sortOrder, foodRef: item.foodRef,
                                                       before: item.nutrients, after: after))
            item.nutrients = after
            touched[recipe.uuid] = recipe
        }
        for recipe in touched.values {
            recipe.touch()
            if recipe.recipeKind == .meal { update.meals += 1 } else { update.recipes += 1 }
        }
        if saveNow, !update.isEmpty { save() }
        return update
    }

    /// Puts the parts back – each only while it still has the values the update gave it.
    func undo(_ update: FoodUseUpdate, saveNow: Bool = true) {
        guard !update.isEmpty else { return }
        let ids = Array(Set(update.changes.map(\.recipe)))
        let descriptor = FetchDescriptor<Recipe>(predicate: #Predicate<Recipe> { ids.contains($0.uuid) })
        let recipes = (try? context.fetch(descriptor)) ?? []
        let byID = Dictionary(recipes.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        var touched = Set<UUID>()
        for change in update.changes {
            guard let recipe = byID[change.recipe],
                  let item = (recipe.items ?? []).first(where: {
                      $0.sortOrder == change.sortOrder && $0.foodRef == change.foodRef && $0.nutrients == change.after
                  }) else { continue }
            item.nutrients = change.before
            touched.insert(change.recipe)
        }
        for id in touched { byID[id]?.touch() }
        if saveNow { save() }
    }
}
