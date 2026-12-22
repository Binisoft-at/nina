import Foundation

/// What logging an amount does to the day's calories (round 7): "→ 710 left" or "→ 120 over", as
/// the watch's amount screen and dictation show it before Add, and the Undo bar after.
public struct DayEffect: Equatable, Sendable {
    /// What's left of the budget after the food (negative: over), in kcal.
    public let left: Double

    /// `remaining`: the budget left before (target + activity bonus − eaten); `adding`: the food's kcal.
    public init(remaining: Double, adding energy: Double) {
        left = remaining - max(0, energy)
    }

    /// Over the budget once rounded ("0 left" is not over).
    public var isOver: Bool { left.rounded() < 0 }

    /// The number shown: what's left, or how much over.
    public var amount: Double { abs(left.rounded()) }

    /// "710 left", "120 over" with the app's number formatting.
    public func text(_ number: (Double) -> String) -> String {
        isOver ? "\(number(amount)) over" : "\(number(amount)) left"
    }

    /// "→ 710 left".
    public func arrowText(_ number: (Double) -> String) -> String {
        "\u{2192} " + text(number)
    }

    /// The protein, carbs and fat of an amount, rounded to whole grams (below 10 g to one
    /// decimal, so 0.4 g of fat isn't "0"): "P 24 · C 3 · F 5".
    public static func macros(_ nutrients: NutrientValues) -> [(nutrient: Nutrient, grams: Double)] {
        [Nutrient.protein, .carbs, .fat].map { (nutrient: Nutrient) -> (nutrient: Nutrient, grams: Double) in
            let value = max(0, nutrients.value(nutrient))
            let grams = value >= 10 ? value.rounded() : (value * 10).rounded() / 10
            return (nutrient, grams)
        }
    }
}
