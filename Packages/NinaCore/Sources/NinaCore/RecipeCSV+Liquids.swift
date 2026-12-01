import Foundation

// Drinks in a meals & recipes file. The file has no base column (g or ml), so the reader stores
// every ingredient in grams unless its unit is "ml", "l" or "liter". The import then checks each
// ingredient whose values come from the file (`liquidChecked`) before it is saved: a liquid unit
// the reader doesn't know (cl, dl, litre, millilitres …) is converted to ml, and a portion word
// with an amount ("1 glass", 250) becomes ml when the recipe already had that ingredient in ml or
// the food library has a drink of exactly that name. Anything else stays as the file says.

extension RecipeItemDraft {
    /// ml per unit of the liquid units a meals & recipes file may use (`SearchText.normalize`d).
    static let liquidUnits: [String: Double] = [
        "ml": 1, "milliliter": 1, "millilitre": 1, "milliliters": 1, "millilitres": 1,
        "cl": 10, "dl": 100, "l": 1000, "liter": 1000, "litre": 1000, "liters": 1000, "litres": 1000,
    ]

    /// Units that mean grams or servings: never a drink's portion.
    static let gramWords: Set<String> = ["", "g", "gram", "grams", "gramm", "kg", "serving", "servings", "portion", "portions"]

    /// The ingredient with the base unit a drink needs (see the top of this file), for an
    /// ingredient whose values come from the file. `storedUnit`: the base unit of the recipe's
    /// stored ingredient of the same name (nil when it has none); it decides alone, the library
    /// isn't asked then. `bestMatch`: the food library's best match for a name – called only for a
    /// portion word with an amount and no stored ingredient of that name; it counts only when it
    /// is a drink (ml) whose English or German name is the ingredient's name.
    public func liquidChecked(storedUnit: BaseUnit?, bestMatch: (String) -> FoodRecord?) -> RecipeItemDraft {
        guard unit == .gram else { return self }
        var checked = self
        let label = SearchText.normalize(unitLabel)
        if let perUnit = Self.liquidUnits[label] {
            if checked.amount <= 0 { checked.amount = quantity * perUnit }
            checked.unit = .milliliter
            return checked
        }
        guard amount > 0, !Self.gramWords.contains(label) else { return self }
        if let storedUnit {
            if storedUnit == .milliliter { checked.unit = .milliliter }
        } else if let food = bestMatch(name), food.unit == .milliliter {
            let normalized = SearchText.normalize(name)
            if [food.name, food.nameDE].contains(where: { !$0.isEmpty && SearchText.normalize($0) == normalized }) {
                checked.unit = .milliliter
            }
        }
        return checked
    }
}
