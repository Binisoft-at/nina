import SwiftUI
import NinaCore

// "Adjust & Log…" of a saved meal and "Edit Meal…" of a logged one (MealAdjustSheet): opening the
// sheet, and its actions with one toast whose Undo puts everything back.
extension AppModel {
    /// "Adjust & Log…" on a saved meal: its foods at their saved amounts, for `day` (the selected
    /// day) and `meal` (else the meal's usual one, else the meal of the hour).
    func adjustAndLog(_ recipe: Recipe, day: DayKey? = nil, meal: String? = nil) {
        let target = meal ?? (recipe.defaultMeal.isEmpty ? suggestedMeal().id : recipe.defaultMeal)
        present(.mealAdjust(MealAdjustSession(recipe: recipe, day: day ?? selectedDay, meal: target)))
    }

    /// "Adjust & Log…" on a search result: true when it is a saved meal (the sheet opens).
    @discardableResult
    func adjustAndLog(_ record: FoodRecord, day: DayKey, meal: String) -> Bool {
        guard record.ref.kind == .recipe, let id = record.recordID, let recipe = store.recipe(id),
              recipe.deletedAt == nil, recipe.recipeKind == .meal else { return false }
        adjustAndLog(recipe, day: day, meal: meal.isEmpty ? nil : meal)
        return true
    }

    /// "Edit Meal…" on entries logged together.
    func editMeal(_ entries: [LogEntry]) {
        guard !entries.isEmpty else { return }
        present(.mealAdjust(MealAdjustSession(entries: entries)))
    }

    /// Logs the adjusted foods of a saved meal; with `remember` the saved meal keeps the new
    /// amounts and added foods too. Planned there already (a routine): the plan takes the
    /// adjustments and is eaten instead. One toast; its Undo takes back the entries and the meal's
    /// change.
    func logAdjustedMeal(_ parts: [MealAdjust.Part], recipeID: UUID, name: String, day: DayKey, meal: String,
                         remember: Bool) {
        let store = self.store
        // A day still ahead plans it (`defaultStatus`); a plan there is never eaten early.
        let status = defaultStatus(on: day)
        let planned = status == .eaten ? store.plannedCopy(of: recipeID, on: day, meal: meal) : []
        guard planned.isEmpty else {
            logAdjustedPlan(parts, onto: planned, recipeID: recipeID, name: name, remember: remember)
            return
        }
        let entries = store.logAdjusted(parts, recipeID: recipeID, day: day, meal: meal, status: status, saveNow: false)
        let remembered = remember ? store.rememberAmounts(parts, in: recipeID, saveNow: false) : nil
        store.save()
        guard !entries.isEmpty || remembered != nil else { return }
        let undoLog = undoAdding(entries)
        let energy = entries.map(\.energy).reduce(0, +)
        let verb = status == .planned ? "Planned" : "Added"
        var message = "\(verb) \(name) \(destination(day, meal, status)) · \(Fmt.energy(energy))"
        if remembered != nil { message += " · amounts remembered" }
        toasts.show(message, symbol: "checkmark.circle.fill") { [weak self] in
            undoLog()
            if let remembered { self?.store.undo(remembered) }
        }
    }

    /// The saved meal is planned there (its routine): the planned foods take the adjustments and
    /// are eaten, with one Undo for that and "Remember these amounts".
    private func logAdjustedPlan(_ parts: [MealAdjust.Part], onto planned: [LogEntry], recipeID: UUID, name: String,
                                 remember: Bool) {
        let store = self.store
        let change = store.logAdjusted(parts, onto: planned, recipeID: recipeID)
        let remembered = remember ? store.rememberAmounts(parts, in: recipeID) : nil
        guard !change.isEmpty || remembered != nil else { return }
        let added = change.added.map(\.uuidString)
        let health = self.health
        var message = "\(name) eaten as planned · \(Fmt.energy(MealAdjust.totals(parts).energy))"
        if remembered != nil { message += " · amounts remembered" }
        toasts.show(message, symbol: "checkmark.circle.fill") { [weak self] in
            self?.store.undo(change)
            if let remembered { self?.store.undo(remembered) }
            if !added.isEmpty {
                Task { await health.removeUndone(entryIDs: added, waterIDs: []) }
            }
        }
    }

    /// A saved meal already planned for that day and meal (its routine, or planned by hand) is
    /// confirmed instead of logged a second time: one tap eats the plan, with `confirm`'s Undo.
    /// False when nothing of it is planned there.
    func confirmPlannedMeal(_ recipe: Recipe, day: DayKey, meal: String) -> Bool {
        guard recipe.recipeKind == .meal else { return false }
        let planned = store.plannedCopy(of: recipe.uuid, on: day, meal: meal)
        guard !planned.isEmpty else { return false }
        recipe.lastUsedAt = Date()
        confirm(planned, name: recipe.displayName)
        return true
    }

    /// "Edit Meal…": new amounts, removed and added foods of a logged meal, with Undo.
    func applyMealEdit(_ parts: [MealAdjust.Part], group: MealEditGroup) {
        let summary = MealAdjust.changes(parts).summary
        let change = store.applyMealEdit(parts, group: group)
        guard !change.isEmpty else { return }
        let added = change.added.map(\.uuidString)
        let health = self.health
        toasts.show("\(settings.meal(group.meal).name) updated · \(summary)", symbol: "checkmark.circle.fill") { [weak self] in
            self?.store.undo(change)
            if !added.isEmpty {
                Task { await health.removeUndone(entryIDs: added, waterIDs: []) }
            }
        }
    }

    /// `-DemoScreen mealadjust`: the demo's usual breakfast in "Adjust & Log…".
    var demoMealAdjustSheet: AppSheet? {
        guard let recipe = store.recipes().first(where: { $0.recipeKind == .meal }) else { return nil }
        return .mealAdjust(MealAdjustSession(recipe: recipe, day: today, meal: recipe.defaultMeal.isEmpty ? "breakfast" : recipe.defaultMeal))
    }
}
