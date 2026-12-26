import Foundation
import SwiftData
import BinisoftKit
import NinaCore

// "Adjust & Log…" of a saved meal and "Edit Meal…" of a logged one (MealAdjust in NinaCore): logs
// the adjusted foods, remembers the amounts in the saved meal, changes a logged meal, and puts each
// back for Undo. Undo works from ids and values (never from records kept since), so a record that
// went away meanwhile is skipped. Compiled into the app and the watch, so Foundation and SwiftData
// only.

// MARK: - Parts

extension MealAdjust.Part {
    /// A food of a saved meal at its saved amount.
    init(item: RecipeItem) {
        self.init(id: item.uuid.uuidString, name: item.name, brand: item.brand, ref: item.ref, category: item.foodCategory,
                  amount: item.amount, nutrients: item.values)
    }

    /// An entry of a logged meal as it is.
    init(entry: LogEntry) {
        self.init(id: entry.uuid.uuidString, name: entry.displayName, brand: entry.brand, ref: entry.ref,
                  category: entry.foodCategory, amount: entry.amount, nutrients: entry.values)
    }

    /// A food picked in the search ("Add Food…").
    init(added line: RecipeLine) {
        self.init(id: line.id.uuidString, name: line.name, brand: line.brand, ref: line.ref, category: line.category,
                  amount: line.amount, nutrients: line.nutrients, origin: .added)
    }
}

/// An amount and its totals as they were, to put back (Undo).
struct MealAdjustAmount {
    let id: UUID
    let quantity: Double
    let unitLabel: String
    let unitAmount: Double
    let baseUnit: String
    let nutrients: String

    init(item: RecipeItem) {
        id = item.uuid
        quantity = item.quantity
        unitLabel = item.unitLabel
        unitAmount = item.unitAmount
        baseUnit = item.baseUnit
        nutrients = item.nutrients
    }

    init(entry: LogEntry) {
        id = entry.uuid
        quantity = entry.quantity
        unitLabel = entry.unitLabel
        unitAmount = entry.unitAmount
        baseUnit = entry.baseUnit
        nutrients = entry.nutrients
    }

    func restore(_ item: RecipeItem) {
        item.quantity = quantity
        item.unitLabel = unitLabel
        item.unitAmount = unitAmount
        item.baseUnit = baseUnit
        item.nutrients = nutrients
    }

    func restore(_ entry: LogEntry) {
        entry.quantity = quantity
        entry.unitLabel = unitLabel
        entry.unitAmount = unitAmount
        entry.baseUnit = baseUnit
        entry.nutrients = nutrients
    }
}

/// What "Remember these amounts" changed in a saved meal.
struct MealRememberUndo {
    var recipeID: UUID
    /// Foods whose amount changed, as they were.
    var previous: [MealAdjustAmount] = []
    /// Foods added to the meal.
    var inserted: [UUID] = []

    var isEmpty: Bool { previous.isEmpty && inserted.isEmpty }
}

/// A meal logged together (entries sharing a group id) as "Edit Meal…" changes it, and where a
/// food added to it goes: the same day, meal and group, after its last entry.
struct MealEditGroup {
    var day: DayKey
    var meal: String
    var groupID: String
    /// The latest time of its entries.
    var time: Date
    var lastSortOrder: Double
    /// Planned while all of it is still planned (`MealAdjust.addedStatus`).
    var addedStatus: EntryStatus

    init(entries: [LogEntry]) {
        let last = entries.max { ($0.time, $0.sortOrder) < ($1.time, $1.sortOrder) }
        day = entries.first?.dayKey ?? DayKey.today()
        meal = entries.first?.meal ?? MealSlot.snack.id
        groupID = entries.first { !$0.groupID.isEmpty }?.groupID ?? ""
        time = last?.time ?? Date()
        lastSortOrder = last?.sortOrder ?? Date().timeIntervalSinceReferenceDate
        addedStatus = MealAdjust.addedStatus(entries.map(\.entryStatus))
    }
}

/// A planned entry's status and time before it was confirmed (Undo).
struct MealConfirmedEntry {
    let id: UUID
    let time: Date
    let status: String
}

/// What "Edit Meal…", or logging an adjusted meal onto its plan, changed in a logged meal.
struct MealEditUndo {
    var day: DayKey
    /// Entries whose amount changed, as they were.
    var previous: [MealAdjustAmount] = []
    /// Planned entries confirmed, as they were.
    var confirmed: [MealConfirmedEntry] = []
    /// Entries moved to the trash.
    var trashed: [UUID] = []
    /// Entries added.
    var added: [UUID] = []
    /// The change dates of the entries changed, as they were: Undo puts them back too, so a
    /// routine's planned entry is untouched again (`PlanSchedule.isUntouched`).
    var modified: [UUID: Date] = [:]

    var isEmpty: Bool { previous.isEmpty && confirmed.isEmpty && trashed.isEmpty && added.isEmpty }

    /// Keeps an entry's change date before its first change here.
    mutating func noteChange(_ entry: LogEntry) {
        if modified[entry.uuid] == nil { modified[entry.uuid] = entry.modifiedAt }
    }
}

// MARK: - Store

extension NinaStore {
    /// Logs a saved meal as adjusted: one entry per ticked food, sharing a group id – the way
    /// `logRecipe` logs it. A food at its saved amount gets the saved values exactly; another
    /// amount scales them like editing an entry (`MealAdjust.nutrients`); an added food comes as
    /// picked. `saveNow: false` leaves the save to the caller.
    @discardableResult
    func logAdjusted(_ parts: [MealAdjust.Part], recipeID: UUID?, day: DayKey, meal: String, time: Date? = nil,
                     status: EntryStatus = .eaten, source: String = "recipe", saveNow: Bool = true) -> [LogEntry] {
        let saved: Recipe? = recipeID.flatMap { self.recipe($0) }
        if status == .eaten { saved?.lastUsedAt = Date() }
        let items = Dictionary((saved?.items ?? []).map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let group = recipeID.map { SavedMealUse.groupID(meal: $0) } ?? UUID().uuidString
        let when = time ?? defaultTime(on: day, meal: meal)
        var created: [LogEntry] = []
        for (index, part) in parts.filter(\.isIncluded).enumerated() {
            let entry = LogEntry(day: day, time: when, meal: meal, name: part.name)
            entry.brand = part.brand
            entry.foodRef = part.ref.rawValue
            entry.category = part.category.rawValue
            entry.quantity = part.amount.quantity
            entry.unitLabel = part.amount.unitLabel
            entry.unitAmount = part.amount.unitAmount
            entry.baseUnit = part.amount.baseUnit.rawValue
            if part.origin == .saved, !part.isResized, let item = items[part.id], item.amount == part.amount,
               part.usualNutrients == item.values {
                entry.nutrients = item.nutrients
            } else {
                entry.nutrients = part.nutrients.encoded
            }
            entry.status = status.rawValue
            entry.source = source
            entry.groupID = group
            entry.sortOrder = Date().timeIntervalSinceReferenceDate + Double(index) / 100
            context.insert(entry)
            created.append(entry)
        }
        if saveNow { save() }
        return created
    }

    /// "Remember these amounts": the saved meal takes today's amounts and the added foods
    /// (`MealAdjust.remembered`; a food left out today stays as it is). A changed amount scales
    /// the food's saved values like editing an entry. Nil when the meal is gone or nothing changes.
    func rememberAmounts(_ parts: [MealAdjust.Part], in recipeID: UUID, saveNow: Bool = true) -> MealRememberUndo? {
        guard let saved = recipe(recipeID), saved.deletedAt == nil else { return nil }
        let current = saved.items ?? []
        let items = Dictionary(current.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        var order = current.map(\.sortOrder).max() ?? -1
        var change = MealRememberUndo(recipeID: recipeID)
        for part in MealAdjust.remembered(parts) {
            switch part.origin {
            case .saved:
                guard part.isResized, let item = items[part.id], item.amount != part.amount else { continue }
                change.previous.append(MealAdjustAmount(item: item))
                if item.amount.total > 0, part.amount.total > 0 {
                    item.nutrients = MealAdjust.nutrients(item.values, from: item.amount, to: part.amount).encoded
                }
                item.quantity = part.amount.quantity
                item.unitLabel = part.amount.unitLabel
                item.unitAmount = part.amount.unitAmount
                item.baseUnit = part.amount.baseUnit.rawValue
            case .added:
                order += 1
                let item = RecipeItem(name: part.name)
                item.brand = part.brand
                item.foodRef = part.ref.rawValue
                item.category = part.category.rawValue
                item.quantity = part.amount.quantity
                item.unitLabel = part.amount.unitLabel
                item.unitAmount = part.amount.unitAmount
                item.baseUnit = part.amount.baseUnit.rawValue
                item.nutrients = part.nutrients.encoded
                item.sortOrder = order
                item.recipe = saved
                context.insert(item)
                change.inserted.append(item.uuid)
            }
        }
        guard !change.isEmpty else { return nil }
        saved.touch()
        if saveNow { save() }
        return change
    }

    /// Undo of "Remember these amounts": the foods' amounts as they were, the added foods gone.
    func undo(_ change: MealRememberUndo) {
        guard let saved = recipe(change.recipeID) else { return }
        let current = saved.items ?? []
        for previous in change.previous {
            if let item = current.first(where: { $0.uuid == previous.id }) { previous.restore(item) }
        }
        let inserted = Set(change.inserted)
        let doomed = current.filter { inserted.contains($0.uuid) }
        if !doomed.isEmpty {
            saved.items = current.filter { !inserted.contains($0.uuid) }
            for item in doomed { context.delete(item) }
        }
        saved.touch()
        save()
    }

    /// A saved meal found by quick add, Siri or the watch ("usual breakfast", "2 usual
    /// breakfast"): its foods, as one tap logs them, `servings` times (`MealAdjust.Part.scale`: a
    /// food without an amount, like a quick entry, takes `servings` times its values). Nil when
    /// `record` isn't a saved meal.
    func logSavedMeal(_ record: FoodRecord, servings: Double, day: DayKey, meal: String, time: Date? = nil,
                      status: EntryStatus = .eaten, source: String, saveNow: Bool = true) -> [LogEntry]? {
        guard record.ref.kind == .recipe, let id = record.ref.uuid ?? record.recordID, let saved = recipe(id),
              saved.deletedAt == nil, saved.recipeKind == .meal else { return nil }
        var parts = saved.sortedItems.map { MealAdjust.Part(item: $0) }
        for index in parts.indices { parts[index].scale(by: servings) }
        return logAdjusted(parts, recipeID: saved.uuid, day: day, meal: meal, time: time, status: status, source: source,
                           saveNow: saveNow)
    }

    // MARK: A logged meal again

    /// A logged saved meal copied as a whole ("Again" on its row on Today, build 85): its foods
    /// copied as any copy is (`copy`: the meal's time on that day, a routine's plan key), then one
    /// new group id that names the saved meal, so the copies are one row again and count as one
    /// more use of it (`SavedMealUse`). Foods of no saved meal are copied as they are. Saves.
    @discardableResult
    func copySavedMeal(_ parts: [LogEntry], to day: DayKey, meal: String? = nil, status: EntryStatus = .eaten) -> [LogEntry] {
        let copies = copy(parts, to: day, meal: meal, status: status)
        let mealID = parts.lazy.compactMap { (entry: LogEntry) -> UUID? in SavedMealUse.mealRef(groupID: entry.groupID)?.uuid }.first
        guard let mealID, !copies.isEmpty else { return copies }
        let group = SavedMealUse.groupID(meal: mealID)
        for entry in copies { entry.groupID = group }
        if status == .eaten, let saved = recipe(mealID) { saved.lastUsedAt = Date() }
        save()
        return copies
    }

    // MARK: A meal already planned

    /// The entries of the saved meal `recipeID` still planned for `day` at `meal`: those its
    /// routines planned (plan key) and those logged from it as planned (group id) – one copy of it
    /// (`SavedMealUse.firstCopy`: planned there twice, the first). Logging the meal there confirms
    /// them instead of adding it a second time. Only that day and meal: never another day's plan.
    func plannedCopy(of recipeID: UUID, on day: DayKey, meal: String) -> [LogEntry] {
        let ref = FoodRef.recipe(recipeID)
        let prefixes = planRules().filter { $0.recipeUUID == recipeID }.map { PlanSchedule.keyPrefix(rule: $0.uuid) }
        let planned = entries(on: day).filter { entry in
            guard entry.meal == meal, entry.isPlanned else { return false }
            if SavedMealUse.mealRef(groupID: entry.groupID) == ref { return true }
            return !entry.planKey.isEmpty && prefixes.contains { entry.planKey.hasPrefix($0) }
        }
        let copies = planned.map { entry in
            !entry.groupID.isEmpty ? entry.groupID : (!entry.planKey.isEmpty ? entry.planKey : entry.uuid.uuidString)
        }
        return SavedMealUse.firstCopy(copies).map { planned[$0] }
    }

    /// Logs an adjusted saved meal onto its plan of that day and meal (`plannedCopy`): each food
    /// finds its planned entry (same food and name), which takes the amount the sheet showed and is
    /// eaten; a food left out takes its planned entry to the trash; a food the plan doesn't have
    /// joins it, eaten. Planned entries no food matched stay planned. Saves once.
    func logAdjusted(_ parts: [MealAdjust.Part], onto planned: [LogEntry], recipeID: UUID?) -> MealEditUndo {
        if let recipeID, let saved = recipe(recipeID) { saved.lastUsedAt = Date() }
        var pool = planned
        var mapped: [MealAdjust.Part] = []
        for part in parts {
            let index = part.origin == .saved ? pool.firstIndex(where: { $0.foodRef == part.ref.rawValue && $0.name == part.name }) : nil
            if let index {
                let entry = pool.remove(at: index)
                var onto = MealAdjust.Part(entry: entry)
                onto.amount = part.amount
                onto.isIncluded = part.isIncluded
                mapped.append(onto)
            } else {
                var extra = part
                extra.origin = .added
                mapped.append(extra)
            }
        }
        var group = MealEditGroup(entries: planned)
        group.addedStatus = .eaten
        let eaten = Set(mapped.filter { $0.origin == .saved && $0.isIncluded }.map(\.id))
        return applyMealEdit(mapped, group: group, source: "recipe", confirming: eaten)
    }

    // MARK: Logged meals

    /// "Edit Meal…" on a logged meal: new amounts scale an entry's values like editing it,
    /// unticked entries go to the trash, added foods join the meal (`MealEditGroup`). The entries
    /// in `confirming` that are still planned become eaten (on today at most now, like
    /// `confirm`), and so do the added foods then. Entries that went away meanwhile are skipped.
    /// Saves once.
    func applyMealEdit(_ parts: [MealAdjust.Part], group: MealEditGroup, source: String = "search",
                       confirming: Set<String> = []) -> MealEditUndo {
        let changes = MealAdjust.changes(parts)
        var change = MealEditUndo(day: group.day)
        guard !changes.isEmpty || !confirming.isEmpty else { return change }
        let byID = entriesByID(on: group.day)
        let now = Date()
        let isToday = group.day == settings.today(now: now, calendar: calendar)
        for part in changes.resized {
            guard let entry = byID[part.id], entry.deletedAt == nil, entry.amount != part.amount else { continue }
            change.noteChange(entry)
            change.previous.append(MealAdjustAmount(entry: entry))
            // The rule of `update(_:amount:)`: the values scale with the amount (quick entries keep theirs).
            if entry.totalAmount > 0, part.amount.total > 0 {
                entry.nutrients = MealAdjust.nutrients(entry.values, from: entry.amount, to: part.amount).encoded
            }
            entry.quantity = part.amount.quantity
            entry.unitLabel = part.amount.unitLabel
            entry.unitAmount = part.amount.unitAmount
            entry.baseUnit = part.amount.baseUnit.rawValue
            entry.touch(now: now)
        }
        for part in changes.leftOut {
            guard let entry = byID[part.id], entry.deletedAt == nil else { continue }
            change.noteChange(entry)
            entry.moveToTrash(now: now)
            change.trashed.append(entry.uuid)
        }
        for id in confirming {
            guard let entry = byID[id], entry.deletedAt == nil, !entry.isEaten else { continue }
            change.noteChange(entry)
            change.confirmed.append(MealConfirmedEntry(id: entry.uuid, time: entry.time, status: entry.status))
            entry.status = EntryStatus.eaten.rawValue
            if isToday, entry.time > now { entry.time = now }
            entry.touch(now: now)
        }
        let addedTime = !confirming.isEmpty && isToday && group.time > now ? now : group.time
        for (index, part) in changes.added.enumerated() {
            let entry = LogEntry(day: group.day, time: addedTime, meal: group.meal, name: part.name)
            entry.brand = part.brand
            entry.foodRef = part.ref.rawValue
            entry.category = part.category.rawValue
            entry.quantity = part.amount.quantity
            entry.unitLabel = part.amount.unitLabel
            entry.unitAmount = part.amount.unitAmount
            entry.baseUnit = part.amount.baseUnit.rawValue
            entry.nutrients = part.nutrients.encoded
            entry.status = group.addedStatus.rawValue
            entry.source = source
            entry.groupID = group.groupID
            entry.sortOrder = group.lastSortOrder + Double(index + 1) / 100
            context.insert(entry)
            change.added.append(entry.uuid)
        }
        // A routine's planned meal edited as a whole is acted on as a whole: its other planned
        // foods count as changed too (`PlanSchedule.isUntouched`), so a routine change doesn't take
        // them away and leave the edit (an added food) behind on its own. Undo gives their dates back.
        if !change.isEmpty, !group.groupID.isEmpty {
            for entry in byID.values where entry.groupID == group.groupID && entry.meal == group.meal && entry.deletedAt == nil
                && entry.isPlanned && !entry.planKey.isEmpty && change.modified[entry.uuid] == nil {
                change.noteChange(entry)
                entry.touch(now: now)
            }
        }
        if !change.isEmpty { save() }
        return change
    }

    /// Undo of "Edit Meal…": amounts, times, statuses and change dates as they were, removed entries
    /// back, added ones gone for good.
    func undo(_ change: MealEditUndo) {
        let byID = entriesByID(on: change.day)
        let now = Date()
        for previous in change.previous {
            guard let entry = byID[previous.id.uuidString] else { continue }
            previous.restore(entry)
            entry.touch(now: now)
        }
        for previous in change.confirmed {
            guard let entry = byID[previous.id.uuidString] else { continue }
            entry.time = previous.time
            entry.status = previous.status
            entry.touch(now: now)
        }
        for id in change.trashed {
            guard let entry = byID[id.uuidString], entry.deletedAt != nil else { continue }
            entry.restoreFromTrash(now: now)
        }
        for id in change.added {
            if let entry = byID[id.uuidString] { context.delete(entry) }
        }
        for (id, date) in change.modified {
            guard let entry = byID[id.uuidString] else { continue }
            // An entry eaten again keeps the new date, so Apple Health takes the amounts put back.
            entry.modifiedAt = HealthMapping.changeDateAfterUndo(previous: date, isEaten: entry.isEaten,
                                                                 isTrashed: entry.deletedAt != nil, now: now)
        }
        save()
    }

    /// A day's entries, also those in the trash, by id.
    private func entriesByID(on day: DayKey) -> [String: LogEntry] {
        let key = day.rawValue
        let descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { $0.day == key })
        let entries = (try? context.fetch(descriptor)) ?? []
        return Dictionary(entries.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
