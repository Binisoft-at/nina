import Foundation

/// What logging an amount does to the day's calories (round 7): "→ 710 left" or "→ 120 over", as
/// the watch's amount screen and dictation show it before Add, and the Undo bar after.
public struct DayEffect: Equatable, Sendable {
    /// What's left of the budget after the food (negative: over), in whole kcal: the remaining as
    /// shown minus the food's kcal as shown, so "95 kcal → 1,095 left" adds up with Today's
    /// "1,190 left" (from the exact values, 1,190.4 − 94.5 showed "1,096").
    public let left: Double

    /// `remaining`: the budget left before (target + activity bonus − eaten); `adding`: the food's kcal.
    public init(remaining: Double, adding energy: Double) {
        left = remaining.rounded() - max(0, energy).rounded()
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

    /// One macro of an amount: "P 24".
    public struct Macro: Hashable, Sendable, Identifiable {
        public let nutrient: Nutrient
        /// Rounded: whole grams from 10 g, one decimal below.
        public let grams: Double

        public init(nutrient: Nutrient, grams: Double) {
            self.nutrient = nutrient
            self.grams = grams
        }

        public var id: Nutrient { nutrient }
    }

    /// The protein, carbs and fat of an amount, rounded to whole grams (below 10 g to one
    /// decimal, so 0.4 g of fat isn't "0"): "P 24 · C 3 · F 5".
    public static func macros(_ nutrients: NutrientValues) -> [Macro] {
        [Nutrient.protein, .carbs, .fat].map { (nutrient: Nutrient) -> Macro in
            let value = max(0, nutrients.value(nutrient))
            let grams = value >= 10 ? value.rounded() : (value * 10).rounded() / 10
            return Macro(nutrient: nutrient, grams: grams)
        }
    }

    /// "Protein 24 grams, carbs 3 grams, fat 0.4 grams" for VoiceOver.
    public static func spokenMacros(_ macros: [Macro], number: (Double) -> String) -> String {
        macros.map { (macro: Macro) -> String in
            "\(macro.nutrient.title.lowercased()) \(number(macro.grams)) \(macro.grams == 1 ? "gram" : "grams")"
        }
        .joined(separator: ", ")
        .capitalizedFirst
    }
}

private extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
