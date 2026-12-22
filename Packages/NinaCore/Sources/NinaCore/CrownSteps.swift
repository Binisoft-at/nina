import Foundation

/// The Digital Crown's steps for a food's amount on the watch (round 7): one detent is one step on
/// a ladder that fits the unit, instead of a fixed 5 g. Grams and millilitres go up by 1 to 20,
/// then 5, 10, 25 and 50 (7 g of oil and 2 kg of soup are both a few turns away); portions and
/// servings by quarters to 1, then halves to 12. A food counted in servings without any portion
/// (a recipe without a known weight, an own per-serving food) always counts servings – never
/// grams it doesn't have. The amount the screen opens with is always on the ladder (put in
/// between two steps when it falls between them), so opening and adding never changes it.
public struct CrownSteps: Equatable, Sendable {
    /// What one step counts.
    public enum Unit: Equatable, Sendable {
        /// Household portions of the food: "2 × slice".
        case portion(Serving)
        /// The food's base unit: g, ml, or servings for a food counted in servings.
        case base(BaseUnit)
    }

    public var unit: Unit
    /// The food's base unit (what the nutrients refer to).
    public var baseUnit: BaseUnit
    /// The values the Crown steps through, smallest first.
    public var ladder: [Double]

    public init(unit: Unit, baseUnit: BaseUnit, ladder: [Double]) {
        self.unit = unit
        self.baseUnit = baseUnit
        self.ladder = ladder.isEmpty ? CrownSteps.countLadder : ladder
    }

    // MARK: Ladders

    /// Grams and millilitres: 1…20 by 1, 25…200 by 5, 210…500 by 10, 525…1000 by 25, 1050…2000 by 50.
    public static let measureLadder: [Double] = {
        var values: [Double] = []
        values += stride(from: 1.0, through: 20, by: 1)
        values += stride(from: 25.0, through: 200, by: 5)
        values += stride(from: 210.0, through: 500, by: 10)
        values += stride(from: 525.0, through: 1000, by: 25)
        values += stride(from: 1050.0, through: 2000, by: 50)
        return values
    }()

    /// Portions and servings: ¼, ½, ¾, 1, then by halves to 12.
    public static let countLadder: [Double] = [0.25, 0.5, 0.75] + Array(stride(from: 1.0, through: 12, by: 0.5))

    /// The ladder for a unit: servings count like portions.
    public static func ladder(for unit: BaseUnit) -> [Double] {
        unit == .serving ? countLadder : measureLadder
    }

    /// `ladder` with `value` in its place when it falls between two steps or outside them (a usual
    /// amount of 137 g, 2,400 ml of soup); unchanged for a value on it, zero or less.
    public static func ladder(_ ladder: [Double], including value: Double) -> [Double] {
        guard value > 0, value.isFinite, !ladder.contains(where: { abs($0 - value) < 1e-9 }) else { return ladder }
        var result = ladder
        let position = result.firstIndex { $0 > value } ?? result.endIndex
        result.insert(value, at: position)
        return result
    }

    /// The step nearest `value` (the lower one on a tie): 137 → 135 on the gram ladder.
    public static func index(nearest value: Double, in ladder: [Double]) -> Int {
        guard !ladder.isEmpty else { return 0 }
        var best = 0
        var distance = Double.infinity
        for (index, step) in ladder.enumerated() {
            let gap = abs(step - value)
            if gap < distance - 1e-9 {
                best = index
                distance = gap
            }
        }
        return best
    }

    // MARK: A food's steps

    /// The steps and the starting step for `amount` of `record`: by portion when the amount is in
    /// one of its portions, else in the base unit (servings for a food counted in servings).
    public static func start(_ amount: AmountText, record: FoodRecord) -> (steps: CrownSteps, index: Int) {
        if record.unit == .serving, record.servings.isEmpty {
            // Counted in servings, no portions: servings, whatever the amount says.
            let value = amount.total > 0 ? amount.total : 1
            return make(.base(.serving), baseUnit: .serving, value: value)
        }
        if let serving = portion(of: amount, in: record) {
            return make(.portion(serving), baseUnit: record.unit, value: amount.quantity > 0 ? amount.quantity : 1)
        }
        let value = amount.total > 0 ? amount.total : record.unit.basis
        return make(.base(record.unit), baseUnit: record.unit, value: rounded(value, for: record.unit))
    }

    /// The steps for a food's usual amount (`FoodRecord.initialAmount`).
    public static func start(for record: FoodRecord) -> (steps: CrownSteps, index: Int) {
        start(record.initialAmount(language: .english), record: record)
    }

    /// The amount at step `index` (clamped to the ladder), with the portion's name in `language`.
    public func amount(at index: Int, language: FoodLanguage) -> AmountText {
        let value = ladder[min(max(index, 0), ladder.count - 1)]
        switch unit {
        case .portion(let serving):
            return AmountText(quantity: value, unitLabel: serving.label(language), unitAmount: serving.amount, baseUnit: baseUnit)
        case .base(let base):
            return AmountText(quantity: value, unitLabel: base.symbol, unitAmount: 1, baseUnit: base)
        }
    }

    /// The Crown index for a step (as a Double, the Crown's value).
    public func clamped(_ index: Double) -> Int {
        guard index.isFinite else { return 0 }
        return min(max(Int(index.rounded()), 0), ladder.count - 1)
    }

    /// One step up or down from `index` (VoiceOver's swipe up and down), within the ladder.
    public func stepped(_ index: Double, by delta: Int) -> Double {
        Double(min(max(clamped(index) + delta, 0), ladder.count - 1))
    }

    /// The food has both a portion and grams or millilitres to switch between.
    public static func canSwitch(_ record: FoodRecord) -> Bool {
        record.unit != .serving && record.servings.contains { $0.amount > 0 }
    }

    /// The same amount the other way: portions → grams (the exact total, "1 medium" → 182 g),
    /// grams → the food's first portion (the nearest count: 137 g of 182 g portions → ¾). Nil
    /// when the food has nothing to switch to.
    public func switched(at index: Int, record: FoodRecord) -> (steps: CrownSteps, index: Int)? {
        guard CrownSteps.canSwitch(record) else { return nil }
        let total = amount(at: index, language: .english).total
        switch unit {
        case .portion:
            return CrownSteps.make(.base(record.unit), baseUnit: record.unit, value: CrownSteps.rounded(total, for: record.unit))
        case .base:
            guard let serving = record.servings.first(where: { $0.amount > 0 }) else { return nil }
            let steps = CrownSteps(unit: .portion(serving), baseUnit: record.unit, ladder: CrownSteps.countLadder)
            return (steps, CrownSteps.index(nearest: total / serving.amount, in: steps.ladder))
        }
    }

    /// Counts portions (or servings) rather than grams or millilitres.
    public var countsPortions: Bool {
        if case .base(let base) = unit { return base == .serving }
        return true
    }

    // MARK: Helpers

    private static func make(_ unit: Unit, baseUnit: BaseUnit, value: Double) -> (steps: CrownSteps, index: Int) {
        let base: [Double]
        switch unit {
        case .portion: base = countLadder
        case .base(let measure): base = ladder(for: measure)
        }
        let ladder = ladder(base, including: value)
        return (CrownSteps(unit: unit, baseUnit: baseUnit, ladder: ladder), index(nearest: value, in: ladder))
    }

    /// The record's portion an amount is counted in (by its weight and either language's name),
    /// else a portion made from the amount's own label and weight; nil for an amount in g, ml or
    /// servings.
    static func portion(of amount: AmountText, in record: FoodRecord) -> Serving? {
        guard !amount.isBaseUnit, !AmountText.isBaseLabel(amount.unitLabel), amount.unitAmount > 0 else { return nil }
        let label = amount.unitLabel
        if let known = record.servings.first(where: { abs($0.amount - amount.unitAmount) < 1e-6 && ($0.en == label || $0.de == label) }) {
            return known
        }
        if let sameWeight = record.servings.first(where: { abs($0.amount - amount.unitAmount) < 1e-6 }) {
            return sameWeight
        }
        return Serving(en: label, amount: amount.unitAmount)
    }

    /// Grams and millilitres to a whole number (a usual 149.7 g starts at 150 g); servings stay.
    private static func rounded(_ value: Double, for unit: BaseUnit) -> Double {
        unit == .serving ? value : max(1, value.rounded())
    }
}

extension CrownSteps {
    /// A dictated line's amount when another food is picked for it: 150 g stays 150 g when the new
    /// food is also weighed in grams; "2 eggs" stays two of the new food's first portion; anything
    /// else starts at the new food's usual amount (`initialAmount`). A guessed amount stays marked
    /// as a guess.
    public static func carry(_ amount: QuickAmount?, from old: FoodRecord?, to new: FoodRecord) -> QuickAmount {
        let isGuess = amount?.isGuess ?? false
        if let amount, let old {
            if amount.serving != nil, let first = new.servings.first(where: { $0.amount > 0 }) {
                let count = amount.count > 0 ? amount.count : 1
                return QuickAmount(amount: count * first.amount, serving: first, count: count, isGuess: isGuess)
            }
            if amount.serving == nil, old.unit == new.unit, amount.amount > 0 {
                return QuickAmount(amount: amount.amount, serving: nil, count: amount.amount, isGuess: isGuess)
            }
        }
        var carried = quickAmount(new.initialAmount(language: .english), record: new)
        carried.isGuess = isGuess
        return carried
    }

    /// An amount as a dictated line keeps it: the portion and how many of it, or the base amount.
    public static func quickAmount(_ amount: AmountText, record: FoodRecord) -> QuickAmount {
        if let serving = portion(of: amount, in: record) {
            return QuickAmount(amount: amount.total, serving: serving, count: amount.quantity)
        }
        return QuickAmount(amount: amount.total, serving: nil, count: amount.total)
    }

    /// A dictated line's amount as text for the Crown screen (the portion's name in `language`).
    public static func amountText(_ amount: QuickAmount, record: FoodRecord, language: FoodLanguage) -> AmountText {
        if let serving = amount.serving {
            return AmountText(quantity: amount.count, unitLabel: serving.label(language), unitAmount: serving.amount, baseUnit: record.unit)
        }
        return AmountText(quantity: amount.amount, unitLabel: record.unit.symbol, unitAmount: 1, baseUnit: record.unit)
    }
}
