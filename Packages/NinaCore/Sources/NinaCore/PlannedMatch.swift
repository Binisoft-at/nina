import Foundation

/// A food logged onto its plan (owner decision: "A planned food with a changed amount: the plan is
/// checked off as eaten with your new amount. Undo restores the plan."). A food logged as eaten on
/// a day and meal where the same food (the same `FoodRef`) is still planned ticks that plan off
/// instead of adding a second entry:
///
/// - with an amount the person named ("150 g Banane", "2 Scheiben Brot") the plan takes it – its
///   values scale with it, as editing the entry's amount does;
/// - with none (Return on "Banane", ⊕ on a row: the food's usual amount, not one the person chose),
///   or Nina's guess of one, it is eaten as planned;
/// - a bare count ("2 Eier", "eine Banane") eats a plan of that many portions as planned, whatever
///   their size.
///
/// Only the first planned entry of that food there, in diary order; a second log of it adds an
/// entry of its own. Never on a day ahead (food logged there is planned), never an entry that is
/// eaten, skipped or deleted, never another meal or day, never a quick entry (no food). The store
/// (`NinaStore.eatPlannedFood`) writes it with one Undo that puts the plan back exactly. Saved
/// meals have their own rule (`SavedMealUse.firstCopy`, `NinaStore.eatPlannedMeal`).
public enum PlannedMatch {
    /// An entry of the day, in diary order.
    public struct Entry: Equatable, Sendable {
        /// The `FoodRef` raw value ("" for a quick entry).
        public var ref: String
        public var meal: String
        public var status: EntryStatus
        public var isDeleted: Bool
        public var amount: AmountText

        public init(ref: String, meal: String, status: EntryStatus, isDeleted: Bool = false, amount: AmountText) {
            self.ref = ref
            self.meal = meal
            self.status = status
            self.isDeleted = isDeleted
            self.amount = amount
        }
    }

    /// What the person said about the amount.
    public enum Said: Equatable, Sendable {
        /// No amount ("Banane", Return, ⊕), or Nina's guess of one: eaten as planned.
        case nothing
        /// A count without a unit ("2 Eier", "eine Banane"): a plan of that many portions is
        /// eaten as planned; another count, or a plan in grams, takes the amount.
        case count
        /// A measure or a portion word ("150 g", "2 Scheiben", the Portion page): the plan takes it.
        case amount
    }

    /// What the plan takes when it is eaten.
    public enum Outcome: Equatable, Sendable {
        /// Eaten as planned: its amount and values stay.
        case asPlanned
        /// Eaten with `amount`. `scale`: the factor its values scale by (the new total over the
        /// planned one); nil when the planned amount can't be compared (another base unit,
        /// nothing to scale) – the values are then the food's at `amount`, as a new entry's are.
        case amount(AmountText, scale: Double?)
    }

    public struct Match: Equatable, Sendable {
        /// The planned entry's index in the day's entries.
        public var index: Int
        public var outcome: Outcome

        public init(index: Int, outcome: Outcome) {
            self.index = index
            self.outcome = outcome
        }
    }

    /// What a quick-add line said about the amount: nothing without a number or unit, or when the
    /// amount is Nina's guess (`QuickAmount.isGuess`); a count for a bare number; else an amount.
    public static func said(quantity: Double?, unit: QuickUnit?, isGuess: Bool) -> Said {
        if isGuess { return .nothing }
        if unit != nil { return .amount }
        return quantity == nil ? .nothing : .count
    }

    /// The planned entry a food logged at `meal` with `status` eats, and how; nil: it is logged as
    /// an entry of its own. `amount`: what the log would have logged; `entries`: the day's, in
    /// diary order.
    public static func match(ref: FoodRef, meal: String, status: EntryStatus, amount: AmountText, said: Said,
                             in entries: [Entry]) -> Match? {
        guard status == .eaten, !ref.rawValue.isEmpty else { return nil }
        guard let index = entries.indices.first(where: { index in
            let entry = entries[index]
            return entry.status == .planned && !entry.isDeleted && entry.meal == meal && FoodRef(entry.ref) == ref
        }) else { return nil }
        return Match(index: index, outcome: outcome(planned: entries[index].amount, logged: amount, said: said))
    }

    /// How a plan of `planned` is eaten when `logged` is logged onto it.
    public static func outcome(planned: AmountText, logged: AmountText, said: Said) -> Outcome {
        guard said != .nothing, logged.total > 0, logged.total.isFinite else { return .asPlanned }
        let comparable = logged.baseUnit == planned.baseUnit && planned.total > 0 && planned.total.isFinite
        if comparable, abs(logged.total - planned.total) <= 1e-6 * max(1, planned.total) { return .asPlanned }
        // "2 Eier" onto 2 planned eggs (large ones): the same food, as many – as planned.
        if said == .count, !planned.isBaseUnit, abs(planned.quantity - logged.quantity) <= 1e-9 { return .asPlanned }
        return .amount(logged, scale: comparable ? logged.total / planned.total : nil)
    }

    /// The toast: "Banana eaten as planned · 105 kcal", or with the amount that was named
    /// "Banana eaten · 150 g · 134 kcal" (`amountText`, `energy`: the entry's as it is now).
    public static func toast(name: String, outcome: Outcome, amountText: String, energy: String) -> String {
        switch outcome {
        case .asPlanned:
            return "\(name) eaten as planned · \(energy)"
        case .amount:
            return amountText.isEmpty ? "\(name) eaten · \(energy)" : "\(name) eaten · \(amountText) · \(energy)"
        }
    }
}
