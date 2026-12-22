import Foundation
import SwiftData
import BinisoftKit
import NinaCore

/// Confirm of an Ask Nina preview: what is ticked is saved through `NinaStore` in one go – new
/// foods first, then new saved meals and recipes (their foods are there by then), then the diary
/// entries, then water – and one Undo takes all of it back. It only adds: nothing existing is
/// changed. An entry that is in the diary by now (logged elsewhere since the preview) is left out.
@MainActor
enum AskNinaApply {
    /// What one Confirm saved (for its Undo).
    struct Applied {
        var foods: [Food] = []
        var recipes: [Recipe] = []
        var entries: [LogEntry] = []
        var water: [WaterLog] = []
        /// "Oats (Fri 15 Mar, Breakfast)": already there by then, or its food is gone.
        var skipped: [String] = []
        var toastText = ""
        /// The store saved it (nothing left unsaved after the save).
        var isSaved = false

        /// Nothing new was added (all of it was there by then).
        var isEmpty: Bool {
            foods.isEmpty && recipes.isEmpty && entries.isEmpty && water.isEmpty
        }

        /// Something was added and the save went through: the buddy may nod (`AskNina.nodDue`).
        var savedSomething: Bool {
            isSaved && !isEmpty
        }
    }

    /// The source of what Ask Nina saves (`LogEntry.source`).
    static let source = "ask"
    static let foodNote = "Added by Ask Nina."
    static let estimateNote = "Added by Ask Nina – the values are an estimate. Check them against the label."

    static func apply(_ proposal: AIProposal, app: AppModel) -> Applied {
        let store = app.store
        let language = app.settings.language
        var applied = Applied()
        /// "new:<key>" → what was saved for it.
        var made: [String: FoodRecord] = [:]

        for food in proposal.foods where proposal.includes(food: food.id) {
            let draft = FoodDraft(name: food.name, nameDE: food.nameDE, brand: food.brand, category: .other, unit: food.unit,
                                  nutrients: food.per100, servings: food.servings,
                                  notes: food.isEstimate ? estimateNote : foodNote)
            let saved = store.saveFood(draft)
            applied.foods.append(saved)
            made[AIProposal.newPrefix + food.id] = saved.record
        }

        for meal in proposal.meals where proposal.includes(meal: meal.id) {
            let lines = meal.parts.compactMap { part -> RecipeLine? in
                guard let record = made[part.food] ?? app.library.record(FoodRef(part.food)) else { return nil }
                return RecipeLine(record: record, amount: part.amount.text, language: language)
            }
            guard !lines.isEmpty else { continue }
            let weight = meal.kind == .recipe ? lines.filter { $0.amount.baseUnit != .serving }.reduce(0) { $0 + $1.amount.total } : 0
            let recipe = store.saveRecipe(nil, name: meal.name, kind: meal.kind, emoji: "", servings: meal.kind == .recipe ? meal.servings : 1,
                                          totalWeight: weight, notes: foodNote, lines: lines)
            applied.recipes.append(recipe)
            made[AIProposal.newPrefix + meal.id] = recipe.record
        }

        let calendar = Calendar.current
        for day in proposal.days {
            let existing = store.entries(on: day.day).map(NinaToolbox.existingEntry)
            for group in day.groups {
                for item in group.items where proposal.applies(item) {
                    let label = "\(item.name) (\(AIAssistant.shortDay(day.day, calendar: calendar)), \(group.name))"
                    if existing.contains(where: { AIAssistant.isSame($0, food: item.food, name: item.name, meal: group.meal) }) {
                        applied.skipped.append(label)
                        continue
                    }
                    guard let record = made[item.food] ?? app.library.record(FoodRef(item.food)) else {
                        applied.skipped.append(label)
                        continue
                    }
                    let status = AIAssistant.entryStatus(item.requestedStatus, day: day.day, today: app.today)
                    // A clock time before the diary day starts belongs to the night after (as `NinaStore.defaultTime`).
                    let time = item.minutes.map { day.day.date(minutes: $0, dayStartHour: app.settings.dayStartHour) }
                    if record.ref.kind == .recipe, record.unit == .serving,
                       let logged = store.logSavedMeal(record, servings: max(item.amount.text.total, 0.1), day: day.day, meal: group.meal,
                                                      status: status, source: source, saveNow: false) {
                        applied.entries += logged
                    } else {
                        applied.entries.append(store.log(record, amount: item.amount.text, day: day.day, meal: group.meal, time: time,
                                                         status: status, source: source, language: language, saveNow: false))
                    }
                }
            }
            for water in day.water where water.isIncluded {
                let time = day.day == app.today ? Date() : day.day.date(minutes: 12 * 60)
                applied.water.append(store.addWater(water.milliliters, day: day.day, time: time))
            }
        }
        store.save()
        // A failed save leaves the changes pending (and posts `.ninaSaveFailed`).
        applied.isSaved = !store.context.hasChanges
        app.refresh()
        applied.toastText = toast(applied)
        AppLog.info("Ask Nina: confirmed \(applied.entries.count) entries, \(applied.foods.count) foods, \(applied.recipes.count) meals, \(applied.water.count) water", category: "ai")
        return applied
    }

    /// "Saved 4 entries and 1 new food".
    static func toast(_ applied: Applied) -> String {
        var parts: [String] = []
        if !applied.entries.isEmpty { parts.append(applied.entries.count == 1 ? "1 entry" : "\(applied.entries.count) entries") }
        if !applied.foods.isEmpty { parts.append(applied.foods.count == 1 ? "1 new food" : "\(applied.foods.count) new foods") }
        if !applied.recipes.isEmpty { parts.append(applied.recipes.count == 1 ? "1 new meal" : "\(applied.recipes.count) new meals") }
        let water = applied.water.reduce(0) { $0 + $1.amount }
        if water > 0 { parts.append(Fmt.milliliters(water) + " water") }
        guard !parts.isEmpty else { return "Nothing new to save" }
        let list = parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts[parts.count - 1]
        return "Saved " + list
    }

    /// Undo: everything the Confirm saved goes for good (and leaves Apple Health, where the Health
    /// pass wrote it meanwhile).
    static func undo(_ applied: Applied, app: AppModel) {
        let entryIDs = applied.entries.map(\.uuid.uuidString)
        let waterIDs = applied.water.map(\.uuid.uuidString)
        let store = app.store
        store.purge(applied.entries)
        store.purge(applied.water)
        store.purge(applied.recipes)
        store.purge(applied.foods)
        app.refresh()
        let health = app.health
        Task { await health.removeUndone(entryIDs: entryIDs, waterIDs: waterIDs) }
    }
}
