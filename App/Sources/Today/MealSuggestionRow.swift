import SwiftUI
import BinisoftKit
import NinaCore

/// One of NinaCore's `MealSuggestions`, resolved to what it logs and how its row reads:
/// "Usual breakfast · 456 kcal · 3 foods" (a saved meal) or "Skyr · 1 pot (150 g) · 95 kcal" (a
/// food at its usual amount there). Built by `AppModel.mealSuggestions(for:on:)`; shown as a chip
/// in an empty meal (`MealSuggestionChip`, MealCardHeader.swift) and in the bottom bar.
struct TodayMealSuggestion: Identifiable {
    enum Target {
        case savedMeal(Recipe)
        case food(FoodRecord, AmountText)
    }

    let id: String
    let target: Target
    let title: String
    /// "456 kcal · 3 foods", "1 pot (150 g) · 95 kcal" (VoiceOver, Today's chips).
    let detail: String
    /// The same without the kcal – "3 foods", "1 pot (150 g)": the log sheet's Up next row, whose
    /// kcal stand on the name's line as in the food rows.
    let amountDetail: String
    let emoji: String
    let category: FoodCategory
    let energy: Double

    /// "Not Today" on a meal's suggestions (device-only UserDefaults, `MealSuggestions.Hidden`).
    static let hiddenKey = "nina.today.suggestionsHidden"

    var isSavedMeal: Bool {
        if case .savedMeal = target { return true }
        return false
    }
}
