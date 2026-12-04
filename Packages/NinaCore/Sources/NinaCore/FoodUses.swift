import Foundation

/// Saved meals and recipes keep a copy of each part's values from when it was added. When the
/// person corrects a food – in the food editor, or an import (an AI Package answer) updates it –
/// the parts linked to that food get its new values for their amount, so "Usual breakfast" logs
/// what the label says now and its total in Meals & Recipes is right. A part's amount, portion and
/// name stay; past diary entries stay as they were logged.
public enum FoodUses {
    /// The values a part linked to `food` gets now; nil when they stay: no change at 4 decimals (as
    /// Nina stores values), no amount, or an amount in another unit than the food's (saved when the
    /// food was a drink in ml and it is in grams now, or the other way round).
    public static func updatedValues(amount: AmountText, stored: NutrientValues, food: FoodRecord) -> NutrientValues? {
        guard amount.baseUnit == food.unit, amount.total > 0, amount.total.isFinite else { return nil }
        let values = food.nutrients(forAmount: amount.total)
        guard values.encoded != stored.encoded else { return nil }
        return values
    }

    /// For the message: "also in 2 meals", "also in 1 recipe", "also in 1 meal and 2 recipes"; nil
    /// when none changed.
    public static func text(meals: Int, recipes: Int) -> String? {
        var parts: [String] = []
        if meals > 0 { parts.append(meals == 1 ? "1 meal" : "\(meals) meals") }
        if recipes > 0 { parts.append(recipes == 1 ? "1 recipe" : "\(recipes) recipes") }
        guard !parts.isEmpty else { return nil }
        return "also in " + parts.joined(separator: " and ")
    }
}
