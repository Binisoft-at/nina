import Foundation

// The amount a food starts with when it is logged in one tap or its portion screen opens – on the
// iPhone (the ⊕ of a food row, the portion page) and on the watch (the ⊕ of a Log row, the Crown
// amount). Round 7 moved it from the app into Core, so the phone and the watch log the same usual
// amount.

extension FoodRecord {
    /// What the portion screen starts with: the usual amount, the first portion, or 100 g/ml.
    /// The usual amount reads as portions when it is a whole number of one (1–6 of them: "2 ×
    /// slice"), as servings for a food counted in servings, else in g or ml. Without a usual
    /// amount: one of the first portion, one serving, or 100 g/ml.
    public func initialAmount(language: FoodLanguage) -> AmountText {
        if usualAmount > 0 {
            for serving in servings where serving.amount > 0 {
                let count = usualAmount / serving.amount
                if abs(count - count.rounded()) < 0.02, count.rounded() >= 1, count.rounded() <= 6 {
                    return AmountText(quantity: count.rounded(), unitLabel: serving.label(language), unitAmount: serving.amount, baseUnit: unit)
                }
            }
            if unit == .serving {
                return AmountText(quantity: usualAmount, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving)
            }
            return AmountText(quantity: usualAmount.rounded(), unitLabel: unit.symbol, unitAmount: 1, baseUnit: unit)
        }
        if let serving = servings.first {
            return AmountText(quantity: 1, unitLabel: serving.label(language), unitAmount: serving.amount, baseUnit: unit)
        }
        if unit == .serving {
            return AmountText(quantity: 1, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving)
        }
        return AmountText(quantity: 100, unitLabel: unit.symbol, unitAmount: 1, baseUnit: unit)
    }
}

extension AmountText {
    /// The amount without the weight in brackets, for a small screen: "1 pot", "2 × slice",
    /// "150 g", "1½ servings" (`text` says "1 pot (150 g)"). A portion label's own bracket goes
    /// too ("glass (250 ml)" → "1 glass").
    public func compactText(count: (Double) -> String, measure: (Double) -> String) -> String {
        if Self.isBaseLabel(unitLabel), baseUnit != .serving {
            return "\(measure(quantity)) \(unitLabel)"
        }
        if isBaseUnit {
            if baseUnit == .serving {
                return "\(count(quantity)) \(quantity <= 1 ? "serving" : "servings")"
            }
            return "\(measure(quantity)) \(baseUnit.symbol)"
        }
        let label = PortionLabel.display(unitLabel, baseUnit: baseUnit)
        if quantity == 1 { return "1 \(label)" }
        return "\(count(quantity)) × \(label)"
    }

    /// `compactText` with plain numbers ("1½ servings", "150 g").
    public var compactText: String {
        compactText(count: Self.quantity, measure: Self.quantity)
    }

    /// The amount as VoiceOver should say it: "150 grams", "250 milliliters", "1.5 servings",
    /// "2 slice, 60 grams" – words, not "g" or "×".
    public func spokenText(number: (Double) -> String) -> String {
        func measure(_ value: Double, _ unit: BaseUnit) -> String {
            switch unit {
            case .gram: "\(number(value)) \(value == 1 ? "gram" : "grams")"
            case .milliliter: "\(number(value)) \(value == 1 ? "milliliter" : "milliliters")"
            case .serving: "\(number(value)) \(value <= 1 ? "serving" : "servings")"
            }
        }
        if Self.isBaseLabel(unitLabel), baseUnit != .serving {
            let typed: BaseUnit = unitLabel == BaseUnit.milliliter.symbol ? .milliliter : .gram
            return typed == baseUnit ? measure(quantity, baseUnit) : "\(measure(quantity, typed)), \(measure(total, baseUnit))"
        }
        if isBaseUnit { return measure(quantity, baseUnit) }
        let label = PortionLabel.display(unitLabel, baseUnit: baseUnit)
        let portions = "\(number(quantity)) \(label)"
        return baseUnit == .serving ? portions : "\(portions), \(measure(total, baseUnit))"
    }
}
