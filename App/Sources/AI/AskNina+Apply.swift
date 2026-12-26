import Foundation
import SwiftData
import BinisoftKit
import NinaCore

/// Log Food's quick log (round 9, `QuickLog`): the lines the app found itself – logged exactly as
/// the Understood card showed them, never through Nina's answer – and where Nina's lines go.
struct QuickLogApply {
    var found: [QuickMatch]
    var day: DayKey
    var meal: String
    var status: EntryStatus
    /// A clock time typed with the text ("um 19:30") for the found lines; nil: the meal's usual time.
    var time: Date? = nil
    /// Round 10, a review's Add (`LogReview`): its calorie-only lines ("300 kcal"), logged as quick
    /// entries after the found lines.
    var quick: [LogReview.QuickEntry] = []
    /// Round 10: the new foods ("new:<key>") whose values the person typed in the review – saved as
    /// typed, never swapped for a library food of the same name.
    var editedFoods: Set<String> = []
    /// Round 10: the amounts are the person's own (a review's Add): a planned entry of the same
    /// food that is eaten instead of a copy takes the amount from the review (Undo puts it back).
    var reviewed = false
}

/// Saving what Ask Nina wrote, through `NinaStore` in one go – new foods first, then new saved
/// meals and recipes (their foods are there by then), then the diary entries, then water – and
/// one Undo takes all of it back. It only adds: nothing existing is changed, except a planned
/// entry that quick log eats.
///
/// - `.confirm`: the chat's preview after Confirm. An entry that is in the diary by now (logged
///   elsewhere since the preview) is left out.
/// - `.quickLog`: Log Food's quick log – saved at once (Settings → AI → "Review before adding" off)
///   or with the review's Add (round 10, `LogReview`: the found lines are in the proposal then,
///   with the calorie-only lines in `QuickLogApply.quick`). The found lines are
///   logged first (`logQuickMatches`), then Nina's: a new food that the library has by now (same
///   name, same brand) is reused, else saved as `FoodSource.ai`; an entry the day has already is
///   kept (the person typed it again) and marked as a repeat in the report; a planned entry of the
///   same food at that meal is eaten instead of adding a copy. Every logged thing gets a report row
///   (`Applied.logged`).
@MainActor
enum AskNinaApply {
    enum Mode {
        case confirm
        case quickLog(QuickLogApply)
    }

    /// What one Confirm (or one quick log) saved (for its Undo).
    struct Applied {
        var foods: [Food] = []
        var recipes: [Recipe] = []
        var entries: [LogEntry] = []
        var water: [WaterLog] = []
        /// Quick log: saved meals still planned there that were eaten as planned (`MealEditUndo`
        /// puts each plan back).
        var plans: [MealEditUndo] = []
        /// Quick log: planned entries of the same food at that meal, eaten instead of a copy.
        var confirmed: [LogEntry] = []
        /// How the confirmed entries were before (status, time, change date).
        var confirmedStates: EntryStateUndo?
        /// Round 10: confirmed entries that took the review's amount, as they were before.
        var resized: [Resized] = []
        /// Quick log: one row per logged thing – the found lines first, then Nina's – for the report.
        var logged: [AIQuickLog.Logged] = []
        /// Build 85: values filled in for foods already in the library (Undo puts them back).
        var fills = FoodFillUndo()
        /// "Oats (Fri 15 Mar, Breakfast)": already there by then, or its food is gone.
        var skipped: [String] = []
        var toastText = ""
        /// The store saved it (nothing left unsaved after the save).
        var isSaved = false

        /// Nothing new was added (all of it was there by then).
        var isEmpty: Bool {
            foods.isEmpty && recipes.isEmpty && entries.isEmpty && water.isEmpty && plans.isEmpty && confirmed.isEmpty
                && fills.isEmpty
        }

        /// Something was added and the save went through: the buddy may nod (`AskNina.nodDue`).
        var savedSomething: Bool {
            isSaved && !isEmpty
        }
    }

    /// A planned entry as it was before it took a review's amount (Undo puts it back).
    struct Resized {
        let entry: LogEntry
        let amount: AmountText
        let nutrients: String

        @MainActor func restore(in store: NinaStore) {
            store.restoreReviewAmount(entry, amount: amount, nutrients: nutrients)
        }
    }

    /// The source of what Ask Nina saves (`LogEntry.source`).
    static let source = "ask"
    /// The source of the lines quick log found itself (as the log sheet's quick add).
    static let quickSource = "quick"
    static let foodNote = "Added by Ask Nina."
    static let estimateNote = "Added by Ask Nina – the values are an estimate. Check them against the label."

    static func apply(_ proposal: AIProposal, app: AppModel, mode: Mode = .confirm) -> Applied {
        let store = app.store
        let language = app.settings.language
        var applied = Applied()
        /// "new:<key>" → what was saved (or, in quick log, reused) for it.
        var made: [String: FoodRecord] = [:]
        /// "new:<key>" of the foods quick log saved as new (not reused).
        var madeNew = Set<String>()
        var quick: QuickLogApply?
        if case .quickLog(let request) = mode { quick = request }
        /// Build 85: foods that got values filled in, as they are now (entries of this batch log them
        /// with the new values). Only from the chat's preview.
        var filled: [String: FoodRecord] = [:]
        if quick == nil, !proposal.appliedFills.isEmpty {
            let fills = proposal.appliedFills.compactMap { fill -> (record: FoodRecord, values: NutrientValues)? in
                guard let record = app.library.record(FoodRef(fill.food)) else {
                    applied.skipped.append("the values for \(fill.name)")
                    return nil
                }
                return (record, fill.values)
            }
            let result = store.fillNutrients(fills, saveNow: false)
            applied.fills = result.undo
            filled = result.records
        }
        /// Each day's entries before this batch (quick log's repeats are measured against them).
        var before: [DayKey: [AIAssistant.ProposalWorld.Existing]] = [:]
        func existing(on day: DayKey) -> [AIAssistant.ProposalWorld.Existing] {
            if let known = before[day] { return known }
            let read = store.entries(on: day).map(NinaToolbox.existingEntry)
            before[day] = read
            return read
        }

        // Quick log: the lines the app found, exactly as resolved.
        if let quick {
            let target = existing(on: quick.day)
            let mealName = app.settings.meal(quick.meal).name
            let result = store.logQuickMatches(quick.found, day: quick.day, meal: quick.meal, time: quick.time, status: quick.status,
                                               source: quickSource, language: language, saveNow: false)
            applied.entries += result.created
            applied.plans += result.plans
            let matches = Dictionary(quick.found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for line in result.lines {
                let match = matches[line.matchID]
                let record = match?.food
                let kind: AIQuickLog.Logged.Kind = line.ateSavedMeal ? .savedMeal : record.map { loggedKind($0, app: app) } ?? .yours
                let isRepeat = !line.atePlan && target.contains {
                    AIAssistant.isSame($0, food: record?.ref.rawValue ?? "", name: line.name, meal: quick.meal)
                }
                // An eaten plan shows the amount it was eaten with; anything else the line's amount.
                let eatenAmount: String? = line.atePlan ? line.entries.first.map { Fmt.amount($0.amount) } : nil
                let lineAmount: String = match?.amountText.map(Fmt.amount) ?? ""
                let amountText: String = eatenAmount ?? lineAmount
                applied.logged.append(AIQuickLog.Logged(
                    name: line.name, kind: kind, energy: line.energy,
                    amountText: amountText,
                    per100Energy: nil, per100Protein: nil, isRepeat: isRepeat,
                    entryID: line.entries.first?.uuid.uuidString ?? "", foodID: record?.ref.rawValue, mealName: mealName))
            }
            // A review's calorie-only lines (as typed there).
            for line in quick.quick {
                let time = line.minutes.map { line.day.date(minutes: $0, dayStartHour: app.settings.dayStartHour) } ?? quick.time
                let entry = store.logQuick(name: line.name, nutrients: line.nutrients, day: line.day, meal: line.meal, time: time,
                                           status: line.status, source: quickSource, saveNow: false)
                applied.entries.append(entry)
                applied.logged.append(AIQuickLog.Logged(
                    name: entry.displayName, kind: .yours, energy: line.nutrients.energy, amountText: "",
                    per100Energy: nil, per100Protein: nil, isRepeat: false, entryID: entry.uuid.uuidString, foodID: nil,
                    mealName: app.settings.meal(line.meal).name))
            }
        }

        for food in proposal.foods where proposal.includes(food: food.id) {
            let key = AIProposal.newPrefix + food.id
            if let quick, !quick.editedFoods.contains(key), let known = reusable(food, app: app) {
                made[key] = known
                continue
            }
            // Round 10: the category Nina named ("Other" without one). A food Nina estimated is "✦ Estimate"
            // (`FoodSource.ai`) until edited – values the person typed in the review count as edited.
            // Build 85: in the chat's preview too.
            let draft = FoodDraft(name: food.name, nameDE: food.nameDE, brand: food.brand, category: food.category ?? .other,
                                  unit: food.unit, nutrients: food.per100, servings: food.servings,
                                  notes: food.isEstimate ? estimateNote : foodNote)
            let saved = store.saveFood(draft, source: food.isEstimate ? .ai : .custom)
            applied.foods.append(saved)
            made[key] = saved.record
            madeNew.insert(key)
        }

        for meal in proposal.meals where proposal.includes(meal: meal.id) {
            let lines = meal.parts.compactMap { part -> RecipeLine? in
                guard let record = made[part.food] ?? filled[part.food] ?? app.library.record(FoodRef(part.food)) else { return nil }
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
        var toConfirm: [LogEntry] = []
        for day in proposal.days {
            let known = existing(on: day.day)
            /// Planned entries of the day that quick log may eat instead of adding a copy.
            let planned = quick == nil ? [] : store.entries(on: day.day).filter { $0.isPlanned && $0.deletedAt == nil }
            for group in day.groups {
                for item in group.items where proposal.applies(item) {
                    let label = "\(item.name) (\(AIAssistant.shortDay(day.day, calendar: calendar)), \(group.name))"
                    if quick == nil, known.contains(where: { AIAssistant.isSame($0, food: item.food, name: item.name, meal: group.meal) }) {
                        applied.skipped.append(label)
                        continue
                    }
                    guard let record = made[item.food] ?? filled[item.food] ?? app.library.record(FoodRef(item.food)) else {
                        applied.skipped.append(label)
                        continue
                    }
                    let status = AIAssistant.entryStatus(item.requestedStatus, day: day.day, today: app.today)
                    // A clock time before the diary day starts belongs to the night after (as `NinaStore.defaultTime`).
                    let time = item.minutes.map { day.day.date(minutes: $0, dayStartHour: app.settings.dayStartHour) }
                    guard quick != nil else {
                        if record.ref.kind == .recipe, record.unit == .serving,
                           let logged = store.logSavedMeal(record, servings: max(item.amount.text.total, 0.1), day: day.day, meal: group.meal,
                                                          status: status, source: source, saveNow: false) {
                            applied.entries += logged
                        } else {
                            let entry = store.log(record, amount: item.amount.text, day: day.day, meal: group.meal, time: time,
                                                  status: status, source: source, language: language, saveNow: false)
                            if let custom = item.customNutrients { store.setReviewNutrients(entry, custom) }
                            applied.entries.append(entry)
                        }
                        continue
                    }

                    // Quick log.
                    let isNew = madeNew.contains(item.food)
                    let kind: AIQuickLog.Logged.Kind = isNew ? .new : loggedKind(record, app: app)
                    let newFood = isNew ? proposal.foods.first(where: { AIProposal.newPrefix + $0.id == item.food }) : nil
                    func row(_ name: String, energy: Double, amount: String, entryID: String, isRepeat: Bool) -> AIQuickLog.Logged {
                        AIQuickLog.Logged(name: name, kind: kind, energy: energy, amountText: amount,
                                          per100Energy: newFood.map { $0.per100.energy }, per100Protein: newFood.map { $0.per100.protein },
                                          isRepeat: isRepeat, entryID: entryID, foodID: record.ref.rawValue, mealName: group.name,
                                          isLiquid: newFood?.unit == .milliliter)
                    }
                    // The same food planned at this meal: eaten as planned instead of a copy (not with
                    // values typed in the review – those make an entry of their own).
                    if status == .eaten, !isNew, item.customNutrients == nil,
                       let plan = planned.first(where: { entry in
                           entry.meal == group.meal && entry.foodRef == record.ref.rawValue && !toConfirm.contains { $0.uuid == entry.uuid }
                       }) {
                        toConfirm.append(plan)
                        // A review's amount is the person's own: the plan takes it.
                        if quick?.reviewed == true, let before = resize(plan, to: item.amount.text, store: store) {
                            applied.resized.append(before)
                        }
                        applied.logged.append(row(plan.displayName, energy: plan.energy, amount: plan.amountDescription ?? "",
                                                  entryID: plan.uuid.uuidString, isRepeat: false))
                        continue
                    }
                    let isRepeat = known.contains { AIAssistant.isSame($0, food: record.ref.rawValue, name: item.name, meal: group.meal) }
                    if record.ref.kind == .recipe, record.unit == .serving {
                        let servings = max(item.amount.text.total, 0.1)
                        if status == .eaten,
                           let eaten = store.eatPlannedMeal(record, servings: servings, day: day.day, meal: group.meal, source: source) {
                            applied.plans.append(eaten.change)
                            var eatenRow = row(record.displayName(language), energy: eaten.energy, amount: Fmt.amount(item.amount.text),
                                               entryID: "", isRepeat: false)
                            eatenRow.kind = .savedMeal
                            applied.logged.append(eatenRow)
                            continue
                        }
                        if let logged = store.logSavedMeal(record, servings: servings, day: day.day, meal: group.meal,
                                                           status: status, source: source, saveNow: false) {
                            applied.entries += logged
                            var mealRow = row(record.displayName(language), energy: logged.map(\.energy).reduce(0, +),
                                              amount: Fmt.amount(item.amount.text), entryID: logged.first?.uuid.uuidString ?? "",
                                              isRepeat: isRepeat)
                            mealRow.kind = .savedMeal
                            applied.logged.append(mealRow)
                            continue
                        }
                    }
                    let entry = store.log(record, amount: item.amount.text, day: day.day, meal: group.meal, time: time,
                                          status: status, source: source, language: language, saveNow: false)
                    // Values typed in the review for this one entry (the food stays as it is).
                    if let custom = item.customNutrients { store.setReviewNutrients(entry, custom) }
                    applied.entries.append(entry)
                    applied.logged.append(row(entry.displayName, energy: entry.energy, amount: entry.amountDescription ?? "",
                                              entryID: entry.uuid.uuidString, isRepeat: isRepeat))
                }
            }
            for water in day.water where water.isIncluded {
                let time = day.day == app.today ? Date() : day.day.date(minutes: 12 * 60)
                applied.water.append(store.addWater(water.milliliters, day: day.day, time: time))
                if quick != nil {
                    applied.logged.append(AIQuickLog.Logged(name: "Water", kind: .builtIn, energy: 0, amountText: Fmt.milliliters(water.milliliters),
                                                            per100Energy: nil, per100Protein: nil, isRepeat: false, entryID: "",
                                                            foodID: nil, mealName: ""))
                }
            }
        }
        if !toConfirm.isEmpty {
            // Eaten as planned (time and change date as a tap on ✓ sets them); Undo puts them back exactly.
            applied.confirmedStates = store.eat(toConfirm)
            applied.confirmed = toConfirm
        }
        store.save()
        // A failed save leaves the changes pending (and posts `.ninaSaveFailed`).
        applied.isSaved = !store.context.hasChanges
        app.refresh()
        applied.toastText = toast(applied)
        let what = quick == nil ? "confirmed" : "quick log saved"
        AppLog.info("Ask Nina: \(what) \(applied.entries.count) entries, \(applied.foods.count) foods, \(applied.recipes.count) meals, \(applied.water.count) water, \(applied.fills.values) values filled in", category: "ai")
        return applied
    }

    /// A planned entry eaten with the amount set in a review: its values scale with the amount (as
    /// `NinaStore.update(_:amount:)` does, saved with the batch). Nil – nothing changed – when the
    /// amount is the same or can't be compared (another base unit, a quick entry).
    static func resize(_ entry: LogEntry, to amount: AmountText, store: NinaStore) -> Resized? {
        guard let before = store.resizeForReview(entry, to: amount) else { return nil }
        return Resized(entry: entry, amount: before.amount, nutrients: before.nutrients)
    }

    /// Quick log: a food Nina made that the library has by now – the same name (or German name)
    /// and brand, counted the same way (never a saved meal) – is used instead of a second copy.
    static func reusable(_ food: AIProposal.NewFood, app: AppModel) -> FoodRecord? {
        let names = [food.name, food.nameDE].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        for name in names {
            guard let known = app.library.bestMatch(name), known.ref.kind != .recipe, known.unit == food.unit else { continue }
            if AIQuickLog.isSameFood(name: name, brand: food.brand, existingName: known.name, existingNameDE: known.nameDE,
                                     existingBrand: known.brand) {
                return known
            }
        }
        return nil
    }

    /// The report's tag for a food Nina found in the library.
    static func loggedKind(_ record: FoodRecord, app: AppModel) -> AIQuickLog.Logged.Kind {
        switch NinaToolbox.kind(of: record, app: app) {
        case .builtIn: return .builtIn
        case .meal: return .savedMeal
        case .own, .recipe: return .yours
        }
    }

    /// "Saved 4 entries and 1 new food".
    static func toast(_ applied: Applied) -> String {
        var parts: [String] = []
        let entries = applied.entries.count + applied.confirmed.count
        if entries > 0 { parts.append(entries == 1 ? "1 entry" : "\(entries) entries") }
        if !applied.foods.isEmpty { parts.append(applied.foods.count == 1 ? "1 new food" : "\(applied.foods.count) new foods") }
        if !applied.recipes.isEmpty { parts.append(applied.recipes.count == 1 ? "1 new meal" : "\(applied.recipes.count) new meals") }
        let water = applied.water.reduce(0) { $0 + $1.amount }
        if water > 0 { parts.append(Fmt.milliliters(water) + " water") }
        let foods = applied.fills.changes.count
        if foods > 0 {
            let values = applied.fills.values
            parts.append("\(values) \(values == 1 ? "value" : "values") for \(foods == 1 ? "1 food" : "\(foods) foods")")
        }
        guard !parts.isEmpty else { return applied.plans.isEmpty ? "Nothing new to save" : "Eaten as planned" }
        let list = parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts[parts.count - 1]
        return "Saved " + list
    }

    /// Undo: everything the Confirm (or the quick log) saved goes for good (and leaves Apple
    /// Health, where the Health pass wrote it meanwhile); plans eaten as planned are planned again.
    static func undo(_ applied: Applied, app: AppModel) {
        let entryIDs = applied.entries.map(\.uuid.uuidString)
        let waterIDs = applied.water.map(\.uuid.uuidString)
        let store = app.store
        for plan in applied.plans.reversed() { store.undo(plan) }
        // The review's amounts first; the status Undo below saves them with the rest.
        for change in applied.resized.reversed() { change.restore(in: store) }
        if let states = applied.confirmedStates { store.undo(states) } else if !applied.resized.isEmpty { store.save() }
        // Build 85: the foods' values and notes as they were (an own version made for it goes).
        if !applied.fills.isEmpty { store.undo(applied.fills) }
        store.purge(applied.entries)
        store.purge(applied.water)
        store.purge(applied.recipes)
        store.purge(applied.foods)
        app.refresh()
        let health = app.health
        Task { await health.removeUndone(entryIDs: entryIDs, waterIDs: waterIDs) }
    }
}
