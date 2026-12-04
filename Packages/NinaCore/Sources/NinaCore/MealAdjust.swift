import Foundation

/// "Adjust & Log…" of a saved meal and "Edit Meal…" of a logged one: the meal's parts with their
/// usual amounts filled in, quick −/+ steps, a part left out today, parts added, live totals, and
/// what changed. One tap on a saved meal still logs it as saved; this is the way to change it first.
///
/// A part's nutrients follow its amount exactly as a diary entry's do when its amount is edited
/// (`NinaStore.update(_:amount:)`): the saved values, scaled by new amount ÷ usual amount. So a
/// part logged at another amount is what one tap would log and then editing the amount would give.
public enum MealAdjust {

    // MARK: Steps

    /// How an amount steps: grams and millilitres as measures, portions and servings as counts.
    public enum StepKind: Equatable, Sendable {
        /// g or ml (also grams of a drink).
        case measure
        /// Pieces, slices, cups, servings.
        case count
    }

    /// g and ml (also "g" of a drink, and an empty label on a g/ml amount) step as measures;
    /// household portions and servings as counts.
    public static func stepKind(_ amount: AmountText) -> StepKind {
        if AmountText.isBaseLabel(amount.unitLabel) { return .measure }
        if amount.unitLabel.isEmpty, amount.baseUnit != .serving { return .measure }
        return .count
    }

    /// The smallest amount the − button goes to: 1 g or ml, ½ of a portion. Smaller amounts can be
    /// typed.
    public static func minimum(_ kind: StepKind) -> Double {
        kind == .measure ? 1 : 0.5
    }

    /// The step at `value` going up or down: 1 g below 10 g, 5 g below 50 g, 10 g up to 250 g,
    /// 25 g above (the same in ml); ½ for portions and servings. Going down, a boundary belongs
    /// to the smaller step (50 → 45, 250 → 240).
    public static func step(at value: Double, kind: StepKind, up: Bool) -> Double {
        guard kind == .measure else { return 0.5 }
        if up {
            if value < 10 { return 1 }
            if value < 50 { return 5 }
            if value < 250 { return 10 }
            return 25
        }
        if value <= 10 { return 1 }
        if value <= 50 { return 5 }
        if value <= 250 { return 10 }
        return 25
    }

    /// One tap of + or −: to the next multiple of the step (47 g + → 50 g, 262 g − → 250 g). Never
    /// below `minimum`: − at the minimum (or below it) gives `value` back unchanged.
    public static func stepped(_ value: Double, kind: StepKind, up: Bool) -> Double {
        guard value.isFinite else { return minimum(kind) }
        let size = step(at: value, kind: kind, up: up)
        if up {
            return ((value / size + 1e-9).rounded(.down) + 1) * size
        }
        let next = ((value / size - 1e-9).rounded(.up) - 1) * size
        return next >= minimum(kind) ? next : value
    }

    /// Whether − still changes the amount.
    public static func canDecrease(_ value: Double, kind: StepKind) -> Bool {
        stepped(value, kind: kind, up: false) < value
    }

    // MARK: Nutrients

    /// The nutrients of a part at `amount`, from its values at `usual` – the rule of editing an
    /// entry's amount: scaled by new ÷ usual total; unchanged when either total is 0 (a quick
    /// entry or a part without an amount keeps its values).
    public static func nutrients(_ values: NutrientValues, from usual: AmountText, to amount: AmountText) -> NutrientValues {
        let old = usual.total
        let new = amount.total
        guard old > 0, new > 0 else { return values }
        return values.scaled(by: new / old)
    }

    // MARK: Parts

    /// One food of the meal being adjusted.
    public struct Part: Identifiable, Equatable, Sendable {
        /// Where the part comes from.
        public enum Origin: Equatable, Sendable {
            /// A food of the saved meal, or an entry of the logged meal.
            case saved
            /// Added in the sheet ("Add Food…").
            case added
        }

        /// The saved item's or entry's id (a new one for an added part).
        public var id: String
        public var name: String
        public var brand: String
        public var ref: FoodRef
        public var category: FoodCategory
        /// The amount as saved, logged or picked.
        public var usualAmount: AmountText
        /// The totals at `usualAmount`.
        public var usualNutrients: NutrientValues
        /// The amount now.
        public var amount: AmountText
        /// Ticked: logged (or kept). Unticked: left out today (removed from the logged meal).
        public var isIncluded: Bool
        public var origin: Origin

        public init(id: String, name: String, brand: String = "", ref: FoodRef, category: FoodCategory,
                    amount: AmountText, nutrients: NutrientValues, isIncluded: Bool = true, origin: Origin = .saved) {
            self.id = id
            self.name = name
            self.brand = brand
            self.ref = ref
            self.category = category
            self.usualAmount = amount
            self.usualNutrients = nutrients
            self.amount = amount
            self.isIncluded = isIncluded
            self.origin = origin
        }

        /// The totals at the amount now (`MealAdjust.nutrients`).
        public var nutrients: NutrientValues {
            amount == usualAmount ? usualNutrients : MealAdjust.nutrients(usualNutrients, from: usualAmount, to: amount)
        }

        /// The amount differs from the usual one.
        public var isResized: Bool { amount != usualAmount }

        /// The amount can change: it has a total to scale from (a quick entry has none).
        public var isScalable: Bool { usualAmount.total > 0 }

        public var stepKind: StepKind { MealAdjust.stepKind(amount) }

        /// One tap of + or −.
        public mutating func step(up: Bool) {
            guard isScalable else { return }
            amount.quantity = MealAdjust.stepped(amount.quantity, kind: stepKind, up: up)
        }

        /// Whether − still changes the amount.
        public var canDecrease: Bool { isScalable && MealAdjust.canDecrease(amount.quantity, kind: stepKind) }

        /// A typed amount: any positive number; anything else is ignored (false).
        @discardableResult
        public mutating func setQuantity(_ value: Double?) -> Bool {
            guard isScalable, let value, value.isFinite, value > 0 else { return false }
            amount.quantity = value
            return true
        }

        /// `factor` times the part ("2 usual breakfast", "½ usual breakfast"): the amount times
        /// `factor`, the nutrients following it; a part without an amount to scale (a quick entry,
        /// a zero amount) keeps its amount and takes `factor` times its values, so the whole meal
        /// is `factor` times its totals. A factor that isn't a positive number changes nothing.
        public mutating func scale(by factor: Double) {
            guard factor.isFinite, factor > 0, abs(factor - 1) > 1e-9 else { return }
            if isScalable {
                amount.quantity *= factor
            } else {
                usualNutrients = usualNutrients.scaled(by: factor)
            }
        }
    }

    /// The totals of the ticked parts.
    public static func totals(_ parts: [Part]) -> NutrientValues {
        NutrientValues.sum(parts.filter(\.isIncluded).map(\.nutrients))
    }

    // MARK: Changes

    /// What differs from the saved (or logged) meal.
    public struct Changes: Equatable, Sendable {
        /// Saved parts still ticked, with another amount.
        public var resized: [Part] = []
        /// Saved parts unticked.
        public var leftOut: [Part] = []
        /// Added parts still ticked.
        public var added: [Part] = []

        public init(resized: [Part] = [], leftOut: [Part] = [], added: [Part] = []) {
            self.resized = resized
            self.leftOut = leftOut
            self.added = added
        }

        public var isEmpty: Bool { resized.isEmpty && leftOut.isEmpty && added.isEmpty }

        /// "Remember these amounts" has something to save: a new amount or an added food. (Leaving
        /// a food out is for today only.)
        public var changesMeal: Bool { !resized.isEmpty || !added.isEmpty }

        /// "1 amount changed, 2 removed, 1 added" (an edited logged meal's toast); "" when nothing
        /// changed.
        public var summary: String {
            var parts: [String] = []
            if !resized.isEmpty { parts.append(resized.count == 1 ? "1 amount changed" : "\(resized.count) amounts changed") }
            if !leftOut.isEmpty { parts.append("\(leftOut.count) removed") }
            if !added.isEmpty { parts.append("\(added.count) added") }
            return parts.joined(separator: ", ")
        }
    }

    public static func changes(_ parts: [Part]) -> Changes {
        var result = Changes()
        for part in parts {
            switch (part.origin, part.isIncluded) {
            case (.saved, true): if part.isResized { result.resized.append(part) }
            case (.saved, false): result.leftOut.append(part)
            case (.added, true): result.added.append(part)
            case (.added, false): break
            }
        }
        return result
    }

    /// The saved meal's foods after "Remember these amounts", in order: every saved food with
    /// today's amount (a food left out today stays, at its usual amount), then the added ones.
    public static func remembered(_ parts: [Part]) -> [Part] {
        var result: [Part] = []
        for part in parts where part.origin == .saved {
            var kept = part
            if !kept.isIncluded { kept.amount = kept.usualAmount }
            kept.isIncluded = true
            result.append(kept)
        }
        result += parts.filter { $0.origin == .added && $0.isIncluded }
        return result
    }

    // MARK: Logged meals

    /// The status of a food added to a logged meal: eaten when anything of it is eaten, planned
    /// when it is all still planned (or skipped).
    public static func addedStatus(_ statuses: [EntryStatus]) -> EntryStatus {
        if statuses.contains(.eaten) { return .eaten }
        if statuses.contains(.planned) { return .planned }
        return .eaten
    }

    /// The meals logged together in one tap among a diary meal's entries (`groupIDs` in diary
    /// order, "" for an entry on its own): for each group id with at least two entries, their
    /// indexes, groups in the order they first appear.
    public static func groups(_ groupIDs: [String]) -> [[Int]] {
        var order: [String] = []
        var members: [String: [Int]] = [:]
        for (index, id) in groupIDs.enumerated() where !id.isEmpty {
            if members[id] == nil { order.append(id) }
            members[id, default: []].append(index)
        }
        return order.compactMap { id in
            guard let indexes = members[id], indexes.count >= 2 else { return nil }
            return indexes
        }
    }

    /// "Edit Meal…" from an entry's menu on Today: the chosen entries (`chosen`, indexes into a day's
    /// entries with their `groupIDs` and `meals`) all belong to one meal logged together (the same
    /// group id, in the same diary meal) – that whole group when it has at least two entries, else
    /// nothing. Entries of a group moved to another meal don't count.
    public static func loggedTogether(chosen: [Int], groupIDs: [String], meals: [String]) -> [Int] {
        guard let first = chosen.first, groupIDs.indices.contains(first), meals.indices.contains(first) else { return [] }
        let id = groupIDs[first]
        let meal = meals[first]
        guard !id.isEmpty else { return [] }
        let member: (Int) -> Bool = { index in
            groupIDs.indices.contains(index) && meals.indices.contains(index) && groupIDs[index] == id && meals[index] == meal
        }
        guard chosen.allSatisfy(member) else { return [] }
        let group = groupIDs.indices.filter(member)
        return group.count >= 2 ? group : []
    }

    /// A logged meal named by its foods: "Oats, Milk, Banana", "Oats, Milk, Banana +2".
    public static func groupTitle(_ names: [String]) -> String {
        let shown = names.prefix(3).joined(separator: ", ")
        return names.count > 3 ? "\(shown) +\(names.count - 3)" : shown
    }
}
