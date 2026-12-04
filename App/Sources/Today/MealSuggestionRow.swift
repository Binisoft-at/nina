import SwiftUI
import BinisoftKit
import NinaCore

/// One of NinaCore's `MealSuggestions`, resolved to what it logs and how its row reads:
/// "Usual breakfast · 456 kcal · 3 foods" (a saved meal) or "Skyr · 1 pot (150 g) · 95 kcal" (a
/// food at its usual amount there). Built by `AppModel.mealSuggestions(for:on:)`.
struct TodayMealSuggestion: Identifiable {
    enum Target {
        case savedMeal(Recipe)
        case food(FoodRecord, AmountText)
    }

    let id: String
    let target: Target
    let title: String
    /// "456 kcal · 3 foods", "1 pot (150 g) · 95 kcal".
    let detail: String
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

/// A one-tap row in an empty meal (§5.3): badge, title, detail and ⊕. ⊕ logs it at the usual
/// amount with the Undo toast; the row opens Adjust & Log (a saved meal) or the Portion page (a
/// food) for other amounts; touch and hold for Adjust & Log… and Not Today (hides this meal's
/// suggestions until tomorrow, on this device).
struct MealSuggestionRow: View {
    let suggestion: TodayMealSuggestion
    let day: DayKey
    let meal: String
    /// "Not Today".
    let hide: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            Button {
                app.adjustSuggestion(suggestion, day: day, meal: meal)
            } label: {
                label
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(suggestion.title), \(suggestion.detail)")
            .accessibilityHint(suggestion.isSavedMeal ? "Opens Adjust & Log" : "Opens the amount")
            RowAddButton("Log \(suggestion.title)") {
                app.logSuggestion(suggestion, day: day, meal: meal)
            }
        }
        .frame(minHeight: 52)
        .contextMenu {
            menu
        }
    }

    private var label: some View {
        HStack(spacing: NinaSpace.m) {
            CategoryBadge(category: suggestion.category, emoji: suggestion.emoji, size: 40)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(suggestion.title)
                    .font(NinaFont.row)
                    .foregroundStyle(.primary)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                Text(suggestion.detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private var menu: some View {
        Button("Log \(suggestion.title)", systemImage: "plus.circle") {
            app.logSuggestion(suggestion, day: day, meal: meal)
        }
        Button(suggestion.isSavedMeal ? "Adjust & Log…" : "Choose Amount…", systemImage: "slider.horizontal.3") {
            app.adjustSuggestion(suggestion, day: day, meal: meal)
        }
        Divider()
        Button("Not Today", systemImage: "eye.slash") {
            hide()
        }
    }
}
