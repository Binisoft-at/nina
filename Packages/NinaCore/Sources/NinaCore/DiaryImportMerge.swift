import Foundation
import BinisoftKitCore

// Diary rows coming in, set against what their days already have (round 8). An import never
// doubles what is there: a new row that matches a live entry on the same day and meal – the same
// food (by name, or by the food it means) and the same amount – is "already there" and left out,
// one entry for one row, so two coffees in the file and one in the diary add one. In add-only
// mode (the answer of an AI Package, `AIPackage.isAnswerFile`) the import also never changes an
// entry: a row that would is left as it is. Rows for a day still ahead come in planned unless
// the row says eaten. The app reads the live entries of the file's days and does the lookups;
// this decides, so it can be tested.

public enum DiaryImportMerge {
    /// Update: a row with an entry's own id (an export edited in Numbers) changes that entry, as
    /// imports always did. Add only: nothing existing changes – an AI Package answer.
    public enum Mode: String, Sendable {
        case update
        case addOnly
    }

    /// A live diary entry on one of the file's days.
    public struct Live: Equatable, Sendable {
        /// Every key it answers to (`DiaryCSV.storedKeys`): a row with one of them is that entry.
        public var keys: [String]
        public var day: DayKey
        /// Its meal slot id.
        public var meal: String
        public var name: String
        /// The food it was logged from; empty for a quick entry.
        public var foodRef: String
        public var quantity: Double
        public var unitLabel: String
        /// Base amount in g or ml; 0 for servings.
        public var amount: Double
        public var unit: BaseUnit

        public init(keys: [String], day: DayKey, meal: String, name: String, foodRef: String = "", quantity: Double,
                    unitLabel: String, amount: Double, unit: BaseUnit) {
            self.keys = keys
            self.day = day
            self.meal = meal
            self.name = name
            self.foodRef = foodRef
            self.quantity = quantity
            self.unitLabel = unitLabel
            self.amount = amount
            self.unit = unit
        }

        /// From the entry as the import sees it (`LogEntry.draft`, whose meal is the slot id).
        public init(keys: [String], draft: DiaryDraft, foodRef: String = "") {
            self.init(keys: keys, day: draft.day, meal: draft.meal, name: draft.name, foodRef: foodRef, quantity: draft.quantity,
                      unitLabel: draft.unitLabel, amount: draft.amount, unit: draft.unit)
        }
    }

    /// What happens to a row.
    public enum Outcome: String, Sendable {
        /// A new entry.
        case add
        /// The day already has it (the same entry by its key, or the same food and amount in the same meal).
        case alreadyThere
        /// Changes the entry it names (update mode only).
        case update
        /// Would change an entry – add only leaves the entry as it is.
        case keptAsIs
        /// Needs a lookup and no food has its name: left out.
        case notFound
    }

    public struct Row: Equatable, Sendable {
        public var key: String
        /// The row as it is written (a new row on a day ahead: planned).
        public var record: DiaryDraft
        public var outcome: Outcome
        /// The meal slot it goes to.
        public var meal: String
    }

    public struct Result: Equatable, Sendable {
        /// In the file's order.
        public var rows: [Row]
        /// Rows that couldn't be read (from the parse), with their reason.
        public var skipped: [String]
        public var mode: Mode

        public var adds: [Row] { rows.filter { $0.outcome == .add } }
        public var addCount: Int { count(.add) }
        public var alreadyThere: Int { count(.alreadyThere) }
        public var updates: Int { count(.update) }
        public var keptAsIs: Int { count(.keptAsIs) }
        public var notFound: Int { count(.notFound) }
        /// The days something is added to, in order.
        public var addedDays: [DayKey] { Array(Set(adds.map(\.record.day))).sorted() }
        public var hasChanges: Bool { addCount + updates > 0 }

        func count(_ outcome: Outcome) -> Int { rows.filter { $0.outcome == outcome }.count }

        /// "Adds 9 entries on 3 days · 2 already there", "Nothing new · 40 already there",
        /// "Adds 1 entry · 3 updated · 1 not found".
        public var summary: String {
            var parts: [String] = []
            parts.append(DiaryImportMerge.addsText(addCount, days: addedDays.count))
            if updates > 0 { parts.append("\(updates) updated") }
            if alreadyThere > 0 { parts.append("\(alreadyThere) already there") }
            if keptAsIs > 0 { parts.append("\(keptAsIs) left as \(keptAsIs == 1 ? "it is" : "they are")") }
            if notFound > 0 { parts.append("\(notFound) not found") }
            if !skipped.isEmpty { parts.append("\(skipped.count) skipped") }
            return parts.joined(separator: " · ")
        }

        /// Each day of the file with its rows: what is added first (by meal, then time), then what
        /// is already there, then the rest.
        public func byDay(meals: [MealSlot] = MealSlot.defaults) -> [(day: DayKey, rows: [Row])] {
            let order = Dictionary(meals.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
            func rank(_ outcome: Outcome) -> Int {
                switch outcome {
                case .add: 0
                case .update: 1
                case .alreadyThere: 2
                case .keptAsIs: 3
                case .notFound: 4
                }
            }
            var groups: [DayKey: [(index: Int, row: Row)]] = [:]
            for (index, row) in rows.enumerated() { groups[row.record.day, default: []].append((index, row)) }
            return groups.keys.sorted().map { day in
                let sorted = (groups[day] ?? []).sorted { a, b in
                    let left = (rank(a.row.outcome), order[a.row.meal] ?? meals.count, a.row.record.minutes ?? 1440, a.index)
                    let right = (rank(b.row.outcome), order[b.row.meal] ?? meals.count, b.row.record.minutes ?? 1440, b.index)
                    return left < right
                }
                return (day, sorted.map(\.row))
            }
        }
    }

    // MARK: Deciding

    /// - Parameters:
    ///   - plan: the file's rows against the stored entries by key (`DiaryCSV.plan`).
    ///   - statusKeys: the keys of rows whose status cell says something (`DiaryCSV.Parsed.statusKeys`).
    ///   - live: the live entries of the file's days (any status), oldest first.
    ///   - unavailable: keys of rows without nutrition whose food Nina doesn't have.
    ///   - refs: per row key, the food its name means exactly (`exactRef`), to find an entry logged
    ///     under the food's other name ("Haferflocken" for "Rolled oats").
    public static func merge(_ plan: ImportPlan<DiaryDraft>, statusKeys: Set<String> = [], live: [Live],
                             meals: [MealSlot] = MealSlot.defaults, mode: Mode, today: DayKey,
                             unavailable: Set<String> = [], refs: [String: String] = [:]) -> Result {
        var claimed = Set<Int>()
        // Entries a row names by key are that row's: they never count for another one.
        var byKey: [String: Int] = [:]
        for (index, entry) in live.enumerated() {
            for key in entry.keys { byKey[key] = index }
        }
        for planned in plan.entries where planned.action != .create {
            if let index = byKey[planned.key] { claimed.insert(index) }
        }
        // The entries of each day and meal, with their names in search form (a file of thousands of
        // rows compares each only with its own meal's entries).
        var slots: [String: [Int]] = [:]
        for (index, entry) in live.enumerated() { slots[entry.day.rawValue + "|" + entry.meal, default: []].append(index) }
        let names = live.map { SearchText.normalize($0.name) }
        var rows: [Row] = []
        for planned in plan.entries {
            var record = planned.record
            let meal = DiaryCSV.mealID(record, in: meals)
            let outcome: Outcome
            switch planned.action {
            case .unchanged:
                outcome = .alreadyThere
            case .update:
                outcome = mode == .addOnly ? .keptAsIs : .update
            case .create:
                let ref = refs[planned.key] ?? ""
                let name = SearchText.normalize(record.name)
                let candidates = slots[record.day.rawValue + "|" + meal] ?? []
                if let index = candidates.first(where: { !claimed.contains($0) && sameFood(name, ref: ref, names[$0], live[$0])
                    && sameAmount(record, live[$0]) }) {
                    claimed.insert(index)
                    outcome = .alreadyThere
                } else if unavailable.contains(planned.key) {
                    outcome = .notFound
                } else {
                    outcome = .add
                    if !statusKeys.contains(planned.key) {
                        record.status = DiaryEntryEdits.logStatus(day: record.day, today: today)
                    }
                }
            }
            rows.append(Row(key: planned.key, record: record, outcome: outcome, meal: meal))
        }
        return Result(rows: rows, skipped: plan.skipped, mode: mode)
    }

    /// The same food: the same name (in search form), or the food the row's name means exactly.
    static func sameFood(_ name: String, ref: String, _ entryName: String, _ entry: Live) -> Bool {
        name == entryName || (!ref.isEmpty && ref == entry.foodRef)
    }

    /// The same amount: by weight when both have one in the same unit (within 1 g or 1 %), else by
    /// the count of the same portion word ("2 slices" and "2 × slice (45 g)"; "150 g" and a drink
    /// logged as 150 g).
    static func sameAmount(_ row: DiaryDraft, _ entry: Live) -> Bool {
        if row.amount > 0, entry.amount > 0, row.unit == entry.unit {
            return abs(row.amount - entry.amount) <= max(1, 0.01 * max(row.amount, entry.amount))
        }
        let rowWord = portionWord(row.unitLabel, base: row.unit, amount: row.amount)
        let entryWord = portionWord(entry.unitLabel, base: entry.unit, amount: entry.amount)
        guard rowWord == entryWord else { return false }
        return abs(row.quantity - entry.quantity) <= max(0.001, 0.01 * max(row.quantity, entry.quantity))
    }

    /// A unit word in one spelling: "g" for grams, "ml" for millilitres, "serving" for servings
    /// (and for no word on an amount without a weight), a portion word without its plural
    /// ("slices" → "slice", "glasses" → "glass").
    static func portionWord(_ label: String, base: BaseUnit, amount: Double) -> String {
        let word = SearchText.normalize(label)
        switch word {
        case "g", "gram", "grams", "gramm", "gr": return "g"
        case "ml", "milliliter", "millilitre", "milliliters", "millilitres": return "ml"
        case "serving", "servings", "portion", "portions", "x", "×":
            return "serving"
        case "":
            if amount > 0 { return base == .milliliter ? "ml" : "g" }
            return "serving"
        default:
            for ending in ["ches", "shes", "sses", "xes"] where word.hasSuffix(ending) {
                return String(word.dropLast(2))
            }
            if word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") { return String(word.dropLast()) }
            return word
        }
    }

    /// The food a name means exactly: the record's ref when the name is its name, its German name
    /// or one of its aliases (a search's best match that only resembles the name doesn't count).
    public static func exactRef(name: String, record: FoodRecord?) -> String? {
        guard let record else { return nil }
        let wanted = SearchText.normalize(name)
        guard !wanted.isEmpty else { return nil }
        let names = [record.name, record.nameDE] + record.aliases
        return names.contains { SearchText.normalize($0) == wanted } ? record.ref.rawValue : nil
    }

    // MARK: Words

    /// "Adds 9 entries on 3 days", "Adds 1 entry", "Nothing new".
    public static func addsText(_ count: Int, days: Int) -> String {
        guard count > 0 else { return "Nothing new" }
        let entries = count == 1 ? "1 entry" : "\(count) entries"
        return days > 1 ? "Adds \(entries) on \(days) days" : "Adds \(entries)"
    }

    /// The headline of a whole answer: "Adds 9 entries on 3 days · 2 already there · 1 new food ·
    /// 1 new meal or recipe". Without diary rows only the foods and meals.
    public static func headline(diary: Result?, newFoods: Int, updatedFoods: Int = 0, newRecipes: Int = 0,
                                updatedRecipes: Int = 0) -> String {
        headlineParts(diary: diary, newFoods: newFoods, updatedFoods: updatedFoods, newRecipes: newRecipes,
                      updatedRecipes: updatedRecipes).joined(separator: " · ")
    }

    /// The headline's parts, first the diary's ("Adds 9 entries on 3 days"), then "2 already there",
    /// "1 new food" …; ["Nothing new"] when nothing comes in. No diary entries to add but updates,
    /// foods or meals coming in: "No new entries" first (the app draws the first part as the title).
    /// The app draws each part whole, so a line never starts with "·".
    public static func headlineParts(diary: Result?, newFoods: Int, updatedFoods: Int = 0, newRecipes: Int = 0,
                                     updatedRecipes: Int = 0) -> [String] {
        var parts: [String] = []
        if let diary {
            parts.append(addsText(diary.addCount, days: diary.addedDays.count))
            if diary.updates > 0 { parts.append("\(diary.updates) updated") }
            if diary.alreadyThere > 0 { parts.append("\(diary.alreadyThere) already there") }
            if diary.keptAsIs > 0 { parts.append("\(diary.keptAsIs) left as \(diary.keptAsIs == 1 ? "it is" : "they are")") }
            if diary.notFound > 0 { parts.append("\(diary.notFound) not found") }
        }
        if newFoods > 0 { parts.append(newFoods == 1 ? "1 new food" : "\(newFoods) new foods") }
        if updatedFoods > 0 { parts.append(updatedFoods == 1 ? "1 food updated" : "\(updatedFoods) foods updated") }
        if newRecipes > 0 { parts.append(newRecipes == 1 ? "1 new meal or recipe" : "\(newRecipes) new meals and recipes") }
        if updatedRecipes > 0 {
            parts.append(updatedRecipes == 1 ? "1 meal or recipe updated" : "\(updatedRecipes) meals and recipes updated")
        }
        if let diary, diary.addCount == 0,
           diary.updates > 0 || newFoods > 0 || updatedFoods > 0 || newRecipes > 0 || updatedRecipes > 0 {
            parts[0] = "No new entries"
        }
        return parts.isEmpty ? ["Nothing new"] : parts
    }

    /// After the import: "Added 9 entries on 3 days", "Added 1 entry · 2 updated · 1 not found".
    public static func importedText(added: Int, days: Int, updated: Int = 0, notFound: Int = 0) -> String {
        var text: String
        if added == 0 {
            text = "No entries added"
        } else {
            let entries = added == 1 ? "1 entry" : "\(added) entries"
            text = days > 1 ? "Added \(entries) on \(days) days" : "Added \(entries)"
        }
        if updated > 0 { text += " · \(updated) updated" }
        if notFound > 0 { text += " · \(notFound) not found" }
        return text
    }

    /// A day's line in the preview: "4 to add · 1 already there".
    public static func dayDetail(_ rows: [Row]) -> String {
        let add = rows.filter { $0.outcome == .add }.count
        let updated = rows.filter { $0.outcome == .update }.count
        let there = rows.filter { $0.outcome == .alreadyThere }.count
        let kept = rows.filter { $0.outcome == .keptAsIs }.count
        let missing = rows.filter { $0.outcome == .notFound }.count
        var parts: [String] = []
        if add > 0 { parts.append("\(add) to add") }
        if updated > 0 { parts.append("\(updated) to update") }
        if there > 0 { parts.append("\(there) already there") }
        if kept > 0 { parts.append("\(kept) left as \(kept == 1 ? "it is" : "they are")") }
        if missing > 0 { parts.append("\(missing) not found") }
        return parts.isEmpty ? "Nothing to add" : parts.joined(separator: " · ")
    }

    /// The word on a row's line: "new", "update", "already there", "kept", "not found".
    public static func label(_ outcome: Outcome) -> String {
        switch outcome {
        case .add: "new"
        case .alreadyThere: "already there"
        case .update: "update"
        case .keptAsIs: "kept"
        case .notFound: "not found"
        }
    }
}
