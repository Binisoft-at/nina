import Foundation
import Testing
@testable import NinaCore

/// Round 9: an empty day on Today stays calm – no pills on empty meals, one row per empty meal,
/// chips only under today's next meal, one copy row for an empty past day.
@Suite("Meal card content")
struct MealCardContentTests {
    let today = DayKey(year: 2026, month: 12, day: 23)
    var yesterday: DayKey { today.adding(days: -1, calendar: AITestData.calendar) }
    var tomorrow: DayKey { today.adding(days: 1, calendar: AITestData.calendar) }

    /// The owner's screenshot: yesterday, nothing logged – no "P 0/35 g", one quiet row per meal,
    /// and one offer to copy the day before.
    @Test func anEmptyYesterday() {
        #expect(!MealCardContent.showsProtein(hasFood: false, counts: true))
        #expect(MealCardContent.emptyStyle(day: yesterday, today: today, isNextMeal: true, hasSuggestions: true,
                                           isAccessibilitySize: false) == .headerOnly)
        #expect(MealCardContent.emptySubtitle(day: yesterday, today: today) == "Nothing logged")
        #expect(MealCardContent.copyDayOffer(day: yesterday, today: today, dayIsEmpty: true, dayBeforeEaten: 1840) == 1840)
        // Nothing to copy, or something already logged: no offer.
        #expect(MealCardContent.copyDayOffer(day: yesterday, today: today, dayIsEmpty: true, dayBeforeEaten: 0) == nil)
        #expect(MealCardContent.copyDayOffer(day: yesterday, today: today, dayIsEmpty: false, dayBeforeEaten: 1840) == nil)
    }

    @Test func chipsOnlyUnderTodaysNextMeal() {
        #expect(MealCardContent.emptyStyle(day: today, today: today, isNextMeal: true, hasSuggestions: true,
                                           isAccessibilitySize: false) == .chips)
        #expect(MealCardContent.emptyStyle(day: today, today: today, isNextMeal: false, hasSuggestions: true,
                                           isAccessibilitySize: false) == .headerOnly)
        #expect(MealCardContent.emptyStyle(day: today, today: today, isNextMeal: true, hasSuggestions: false,
                                           isAccessibilitySize: false) == .headerOnly)
        #expect(MealCardContent.emptyStyle(day: today, today: today, isNextMeal: true, hasSuggestions: true,
                                           isAccessibilitySize: true) == .headerOnly)
        #expect(MealCardContent.emptySubtitle(day: today, today: today) == nil)
        #expect(MealCardContent.copyDayOffer(day: today, today: today, dayIsEmpty: true, dayBeforeEaten: 1840) == nil)
    }

    @Test func aDayAheadIsNothingPlanned() {
        #expect(MealCardContent.emptySubtitle(day: tomorrow, today: today) == "Nothing planned")
        #expect(MealCardContent.emptyStyle(day: tomorrow, today: today, isNextMeal: true, hasSuggestions: true,
                                           isAccessibilitySize: false) == .headerOnly)
        #expect(MealCardContent.copyDayOffer(day: tomorrow, today: today, dayIsEmpty: true, dayBeforeEaten: 1840) == nil)
    }

    /// Snacks count while the plan ticks no meals: with food, the pill shows there too.
    @Test func thePillOnMealsWithFoodThatCount() {
        let rule = ProteinMeals.Rule(protein: CoachPlan.Protein(mealMin: 25, count: 4, meals: []), weightKg: 80,
                                     mealSlots: ["breakfast", "lunch", "snack", "dinner"])
        #expect(rule.counts("snack"))
        #expect(MealCardContent.showsProtein(hasFood: true, counts: rule.counts("snack")))
        #expect(!MealCardContent.showsProtein(hasFood: true, counts: false))
    }
}
