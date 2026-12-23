import Foundation

/// Round 9: what a meal card on Today shows, so an empty day stays calm. The protein pill
/// ("P 12/35 g") only on meals that have food and count; an empty meal is one header row – with its
/// usual-meal chips only on today's next meal – and an empty past day gets one copy row for the
/// whole day instead of one per meal.
public enum MealCardContent {
    public enum EmptyStyle: Equatable, Sendable {
        /// The usual-meal chips under the header.
        case chips
        /// Just the header row.
        case headerOnly
    }

    /// The pill shows on a meal with food that counts for the protein rule (Snacks too, while the
    /// plan ticks no meals).
    public static func showsProtein(hasFood: Bool, counts: Bool) -> Bool {
        hasFood && counts
    }

    /// Chips only on today, under the next meal, when there are suggestions and the text isn't at
    /// an accessibility size; every other empty meal is one row.
    public static func emptyStyle(day: DayKey, today: DayKey, isNextMeal: Bool, hasSuggestions: Bool,
                                  isAccessibilitySize: Bool) -> EmptyStyle {
        day == today && isNextMeal && hasSuggestions && !isAccessibilitySize ? .chips : .headerOnly
    }

    /// The empty header's subtitle: "Nothing logged" on a past day, "Nothing planned" on a day
    /// ahead, none on today (the bar and the chips invite there).
    public static func emptySubtitle(day: DayKey, today: DayKey) -> String? {
        if day < today { return "Nothing logged" }
        if day > today { return "Nothing planned" }
        return nil
    }

    /// The copy row on an empty past day: the kcal eaten the day before, when there is any
    /// ("Nothing logged on Tuesday · Copy Monday · 1,840 kcal"). nil on today and days ahead.
    public static func copyDayOffer(day: DayKey, today: DayKey, dayIsEmpty: Bool, dayBeforeEaten: Double) -> Double? {
        guard day < today, dayIsEmpty, dayBeforeEaten > 0 else { return nil }
        return dayBeforeEaten
    }
}
