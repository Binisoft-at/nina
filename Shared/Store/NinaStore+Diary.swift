import Foundation
import SwiftData
import BinisoftKit
import NinaCore

// Logging every meal every day: the meal to log to now, quick add (the log sheet, Siri, the
// watch's dictation) with one Undo for all it did, and Undos that put entries back exactly as they
// were – status, time, trash and change date, so a routine's planned entry stays untouched
// (`PlanSchedule.isUntouched`) and the usual amount of a food comes back too. An entry eaten after
// an Undo gets a new change date instead, so Apple Health takes it (`HealthMapping.changeDateAfterUndo`).
// Compiled into the app and the watch, so Foundation and SwiftData only.

/// Entries' status, time, trash state and change date as they were: the Undo of "Eaten",
/// "Mark as Planned" and Delete puts each back exactly. Works from ids, so an entry gone meanwhile
/// is skipped.
struct EntryStateUndo {
    struct State {
        let id: UUID
        let status: String
        let time: Date
        let deletedAt: Date?
        let modifiedAt: Date
    }

    var states: [State] = []

    init(_ entries: [LogEntry]) {
        states = entries.map { State(id: $0.uuid, status: $0.status, time: $0.time, deletedAt: $0.deletedAt, modifiedAt: $0.modifiedAt) }
    }

    var isEmpty: Bool { states.isEmpty }
}

/// A food's usual amount before a log remembered a new one (the Undo of that log puts it back).
struct UsualAmountUndo {
    let foodID: UUID
    let amount: Double
}

/// What logging the lines of a quick add did (`logQuickMatches`): the entries added, the plans
/// there that were eaten instead (saved meals, single foods), a name per line and the energy – one
/// toast, one Undo.
struct QuickLogResult {
    /// One logged line: what it added (none when a planned saved meal was eaten as planned; the
    /// eaten plan when a planned food was).
    struct Line {
        /// The `QuickMatch` it came from.
        var matchID: UUID
        var name: String
        /// The entries it added – or, with `atePlan`, the planned food it ate (never added: Undo
        /// puts it back as planned, it is never purged).
        var entries: [LogEntry]
        var energy: Double
        /// A saved meal planned there was eaten as planned (no new entries), or a food planned
        /// there was eaten (`eatPlannedFood`, the entry in `entries`).
        var atePlan = false

        /// A planned saved meal was eaten (not a single planned food).
        var ateSavedMeal: Bool { atePlan && entries.isEmpty }
    }

    var created: [LogEntry] = []
    /// Plans eaten instead of logging the line again – saved meals (`eatPlannedMeal`) and single
    /// foods (`eatPlannedFood`); each `MealEditUndo` puts its plan back.
    var plans: [MealEditUndo] = []
    /// How many of `plans` were single foods eaten with another amount than planned ("150 g
    /// Banane" onto a planned banana) – the toast then doesn't say "as planned".
    var plansResized = 0
    /// One per line logged: the food's or saved meal's name.
    var names: [String] = []
    var energy: Double = 0
    /// One per line logged, in the order of the lines (Nina's quick-log report names each).
    var lines: [Line] = []

    var isEmpty: Bool { names.isEmpty }

    fileprivate mutating func add(_ entries: [LogEntry], name: String, match: UUID) {
        created += entries
        names.append(name)
        let added = entries.map(\.energy).reduce(0, +)
        energy += added
        lines.append(Line(matchID: match, name: name, entries: entries, energy: added))
    }
}

extension NinaStore {
    // MARK: The meal to log to

    /// The meal to log to now (`MealSlot.suggested(atMinutes:in:logged:)`): the meal of the hour,
    /// or a main meal whose time has passed and that has nothing eaten or skipped yet today – a
    /// late breakfast goes to breakfast, not to Snacks.
    func suggestedMeal(now: Date = Date()) -> MealSlot {
        let settings = self.settings
        let today = settings.today(now: now, calendar: calendar)
        let logged = entries(on: today).filter { !$0.isPlanned }.map(\.meal)
        return MealSlot.suggested(atMinutes: ClockTime.minutes(of: now, calendar: calendar), in: settings.meals, logged: logged)
    }

    // MARK: Planned or eaten

    /// How food logged on `day` lands when nobody chose (`DiaryEntryEdits.logStatus`): planned on
    /// a day still ahead of the diary's today, eaten up to today. The watch, Siri and quick add
    /// use it; the app's `AppModel.defaultStatus(on:)` is the same rule with its own today.
    func logStatus(on day: DayKey, now: Date = Date()) -> EntryStatus {
        DiaryEntryEdits.logStatus(day: day, today: settings.today(now: now, calendar: calendar))
    }

    // MARK: Status and trash with an exact Undo

    /// Planned → eaten (`confirm`), with what puts them back.
    @discardableResult
    func eat(_ entries: [LogEntry], now: Date = Date()) -> EntryStateUndo {
        let planned = entries.filter { !$0.isEaten }
        let before = EntryStateUndo(planned)
        guard !planned.isEmpty else { return before }
        confirm(planned, now: now)
        return before
    }

    /// Another status (`setStatus`), with what puts them back.
    @discardableResult
    func mark(_ entries: [LogEntry], _ status: EntryStatus) -> EntryStateUndo {
        let changing = entries.filter { $0.status != status.rawValue }
        let before = EntryStateUndo(changing)
        guard !changing.isEmpty else { return before }
        setStatus(changing, status)
        return before
    }

    /// To the trash (`trash`), with what puts them back.
    @discardableResult
    func trashEntries(_ entries: [LogEntry]) -> EntryStateUndo {
        let live = entries.filter { $0.deletedAt == nil }
        let before = EntryStateUndo(live)
        guard !live.isEmpty else { return before }
        trash(live)
        return before
    }

    /// Puts entries back as they were: status, time, trash state and change date (an entry eaten
    /// again gets a new one, so Apple Health takes it: `HealthMapping.changeDateAfterUndo`).
    func undo(_ change: EntryStateUndo) {
        guard !change.isEmpty else { return }
        let ids = change.states.map(\.id)
        let descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { ids.contains($0.uuid) })
        let found = (try? context.fetch(descriptor)) ?? []
        let byID = Dictionary(found.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        let now = Date()
        for state in change.states {
            guard let entry = byID[state.id] else { continue }
            entry.status = state.status
            entry.time = state.time
            entry.deletedAt = state.deletedAt
            entry.modifiedAt = HealthMapping.changeDateAfterUndo(previous: state.modifiedAt,
                                                                 isEaten: state.status == EntryStatus.eaten.rawValue,
                                                                 isTrashed: state.deletedAt != nil, now: now)
        }
        save()
    }

    // MARK: The usual amount

    /// Remembers `amount` as the food's usual one (`rememberAmount`); what it was when it changes.
    func remember(usualAmount amount: Double, for record: FoodRecord) -> UsualAmountUndo? {
        guard amount > 0, record.ref.kind != .recipe, let id = record.recordID, let food = food(id),
              food.usualAmount != amount else { return nil }
        let before = UsualAmountUndo(foodID: id, amount: food.usualAmount)
        rememberAmount(amount, for: record)
        return before
    }

    /// Puts the usual amount back (like `rememberAmount`, with a change date: the food library
    /// reads the foods again when their latest change date moves).
    func undo(_ change: UsualAmountUndo) {
        guard let food = food(change.foodID) else { return }
        food.usualAmount = change.amount
        food.touch()
        save()
    }

    // MARK: Quick add

    /// Logs the understood lines of a quick add – the log sheet, Siri, the watch's dictation; lines
    /// that found nothing are skipped (the caller names them). A saved meal still planned for that
    /// day and meal is eaten as planned, the way one tap eats it (`eatPlannedMeal`); another saved
    /// meal logs its foods (`logSavedMeal`). A food still planned there is eaten instead of logged
    /// twice (`eatPlannedFood`: with the amount typed, else as planned). Foods logged together
    /// share a group id. Saves once.
    ///
    /// `status` nil: `logStatus(on:)` – planned on a day still ahead, eaten up to today.
    /// `saveNow` false: the caller saves once for a whole batch (Nina's quick log logs these lines
    /// together with Nina's own in one go).
    func logQuickMatches(_ matches: [QuickMatch], day: DayKey, meal: String, time: Date? = nil, status chosen: EntryStatus? = nil,
                         source: String, language: FoodLanguage, saveNow: Bool = true) -> QuickLogResult {
        let status = chosen ?? logStatus(on: day)
        var result = QuickLogResult()
        let resolved = matches.filter(\.isResolved)
        let group = resolved.count > 1 ? UUID().uuidString : ""
        for match in resolved {
            if match.item.isEnergyOnly {
                let name = match.item.query.isEmpty ? "Quick entry" : match.item.query
                let entry = logQuick(name: name, nutrients: match.nutrients, day: day, meal: meal, time: time, status: status,
                                     source: source, saveNow: false)
                result.add([entry], name: entry.displayName, match: match.id)
            } else if let food = match.food, let amount = match.amountText {
                if status == .eaten, let eaten = eatPlannedMeal(food, servings: amount.total, day: day, meal: meal, source: source) {
                    result.plans.append(eaten.change)
                    result.names.append(food.displayName(language))
                    result.energy += eaten.energy
                    result.lines.append(QuickLogResult.Line(matchID: match.id, name: food.displayName(language), entries: [],
                                                            energy: eaten.energy, atePlan: true))
                    continue
                }
                if let foods = logSavedMeal(food, servings: amount.total, day: day, meal: meal, time: time, status: status,
                                            source: source, saveNow: false) {
                    result.add(foods, name: food.displayName(language), match: match.id)
                    continue
                }
                // The same food still planned there: that plan is eaten – with the amount typed
                // ("150 g Banane"), else as planned (`PlannedMatch`) – not a second entry.
                let said = PlannedMatch.said(quantity: match.item.quantity, unit: match.item.unit, isGuess: match.amountIsGuess)
                if let eaten = eatPlannedFood(food, amount: amount, said: said, day: day, meal: meal, time: time, status: status,
                                              saveNow: false) {
                    let name = eaten.entry.displayName
                    result.plans.append(eaten.change)
                    if case .amount = eaten.outcome { result.plansResized += 1 }
                    result.names.append(name)
                    result.energy += eaten.entry.energy
                    result.lines.append(QuickLogResult.Line(matchID: match.id, name: name, entries: [eaten.entry],
                                                            energy: eaten.entry.energy, atePlan: true))
                    continue
                }
                let entry = log(food, amount: amount, day: day, meal: meal, time: time, status: status, source: source,
                                language: language, groupID: group, saveNow: false)
                result.add([entry], name: entry.displayName, match: match.id)
            }
        }
        if saveNow { save() }
        return result
    }

    /// A saved meal named in a quick add, Siri or the watch that is still planned for that day and
    /// meal (`plannedCopy`): its plan is eaten, as one tap eats it – `servings` times ("2 usual
    /// breakfast": each planned food at twice its amount). Nil when `record` isn't a saved meal or
    /// nothing of it is planned there. `MealEditUndo` puts it back.
    func eatPlannedMeal(_ record: FoodRecord, servings: Double, day: DayKey, meal: String,
                        source: String) -> (change: MealEditUndo, energy: Double)? {
        guard record.ref.kind == .recipe, let id = record.ref.uuid ?? record.recordID, let saved = recipe(id),
              saved.deletedAt == nil, saved.recipeKind == .meal else { return nil }
        let planned = plannedCopy(of: id, on: day, meal: meal)
        guard !planned.isEmpty else { return nil }
        saved.lastUsedAt = Date()
        var parts = planned.map { MealAdjust.Part(entry: $0) }
        for index in parts.indices { parts[index].scale(by: servings) }
        var group = MealEditGroup(entries: planned)
        group.addedStatus = .eaten
        var change = applyMealEdit(parts, group: group, source: source, confirming: Set(planned.map(\.uuid.uuidString)))
        // A food without an amount to scale (a quick entry) takes `servings` times its values, as
        // `logSavedMeal` logs it – the amounts above only cover foods with an amount.
        if abs(servings - 1) > 1e-9, servings.isFinite, servings > 0 {
            let now = Date()
            let fixed = planned.filter { $0.deletedAt == nil && $0.totalAmount <= 0 }
            for entry in fixed {
                change.noteChange(entry)
                change.previous.append(MealAdjustAmount(entry: entry))
                entry.nutrients = entry.values.scaled(by: servings).encoded
                entry.touch(now: now)
            }
            if !fixed.isEmpty { save() }
        }
        return (change, MealAdjust.totals(parts).energy)
    }

    // MARK: A food already planned there

    /// A food logged as eaten where the same food is still planned that day and meal
    /// (`PlannedMatch`): the first such plan is eaten instead of adding a second entry – with
    /// `amount` when the person named one (`said`; its values scale with it, as editing the entry's
    /// amount does), else as planned. Its time becomes `time` when one was typed, else now if the
    /// plan's time on today is still ahead (as `confirm`). The new change date takes it to Apple
    /// Health like any eaten entry (`HealthService`: eaten, its day not ahead).
    ///
    /// Nil – log it as an entry of its own – when the log isn't eaten (a day ahead), nothing of the
    /// food is planned there, or `record` is a saved meal (`eatPlannedMeal` eats those).
    /// `MealEditUndo` puts the plan back exactly: planned, its time, amount, values and change date
    /// (a routine's plan is untouched again). `saveNow` false: the caller saves (quick add, once).
    func eatPlannedFood(_ record: FoodRecord, amount: AmountText, said: PlannedMatch.Said, day: DayKey, meal: String,
                        time: Date? = nil, status: EntryStatus,
                        saveNow: Bool = true) -> (entry: LogEntry, change: MealEditUndo, outcome: PlannedMatch.Outcome)? {
        guard status == .eaten else { return nil }
        if record.ref.kind == .recipe, let id = record.ref.uuid ?? record.recordID, let saved = recipe(id),
           saved.recipeKind == .meal { return nil }
        let dayEntries = entries(on: day)
        let facts = dayEntries.map { entry in
            PlannedMatch.Entry(ref: entry.foodRef, meal: entry.meal, status: entry.entryStatus, isDeleted: entry.deletedAt != nil,
                               amount: entry.amount)
        }
        guard let found = PlannedMatch.match(ref: record.ref, meal: meal, status: status, amount: amount, said: said,
                                             in: facts) else { return nil }
        let entry = dayEntries[found.index]
        let now = Date()
        var change = MealEditUndo(day: day)
        change.noteChange(entry)
        if case .amount(let taken, let scale) = found.outcome {
            change.previous.append(MealAdjustAmount(entry: entry))
            let values = scale.map { entry.values.scaled(by: $0) } ?? record.nutrients(forAmount: taken.total)
            entry.nutrients = values.encoded
            entry.quantity = taken.quantity
            entry.unitLabel = taken.unitLabel
            entry.unitAmount = taken.unitAmount
            entry.baseUnit = taken.baseUnit.rawValue
        }
        change.confirmed.append(MealConfirmedEntry(id: entry.uuid, time: entry.time, status: entry.status))
        entry.status = EntryStatus.eaten.rawValue
        if let time {
            entry.time = time
        } else if day == settings.today(now: now, calendar: calendar), entry.time > now {
            entry.time = now
        }
        entry.touch(now: now)
        if saveNow { save() }
        return (entry, change, found.outcome)
    }
}
