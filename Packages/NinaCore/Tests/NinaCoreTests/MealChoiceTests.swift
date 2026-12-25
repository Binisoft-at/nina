import Foundation
import Testing
@testable import NinaCore

@Suite("The watch's Log page meal and what an amount leaves")
struct MealChoiceTests {
    let picked = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func aPickHoldsFortyFiveMinutes() {
        let soon = picked.addingTimeInterval(44 * 60)
        let later = picked.addingTimeInterval(46 * 60)
        #expect(MealChoice.current(picked: "lunch", pickedAt: picked, suggested: "snack", now: soon) == "lunch")
        #expect(MealChoice.current(picked: "lunch", pickedAt: picked, suggested: "snack", now: later) == "snack")
        #expect(MealChoice.holds(pickedAt: picked, now: soon))
        #expect(!MealChoice.holds(pickedAt: picked, now: later))
        #expect(!MealChoice.holds(pickedAt: nil, now: soon))
    }

    @Test func noPickOrAnUnknownMealIsTheMealOfTheHour() {
        #expect(MealChoice.current(picked: nil, pickedAt: nil, suggested: "dinner", now: picked) == "dinner")
        #expect(MealChoice.current(picked: "", pickedAt: picked, suggested: "dinner", now: picked) == "dinner")
        #expect(MealChoice.current(picked: "lunch", pickedAt: nil, suggested: "dinner", now: picked) == "dinner")
        #expect(MealChoice.current(picked: "brunch", pickedAt: picked, suggested: "dinner", now: picked,
                                   known: ["breakfast", "lunch", "dinner", "snack"]) == "dinner")
        // A clock set back since the pick: still the pick.
        #expect(MealChoice.current(picked: "lunch", pickedAt: picked, suggested: "dinner", now: picked.addingTimeInterval(-600)) == "lunch")
    }

    @Test func whatsLeftAfterAnAmount() {
        let plain: (Double) -> String = { NumberText.plain($0, decimals: 0) }
        let left = DayEffect(remaining: 890, adding: 180)
        #expect(left.left == 710)
        #expect(!left.isOver)
        #expect(left.arrowText(plain) == "\u{2192} 710 left")
        let over = DayEffect(remaining: 60, adding: 180)
        #expect(over.isOver)
        #expect(over.text(plain) == "120 over")
        // Zero once rounded is "0 left", not over.
        let zero = DayEffect(remaining: 180.3, adding: 180.4)
        #expect(!zero.isOver)
        #expect(zero.text(plain) == "0 left")
        // Already over: more over.
        #expect(DayEffect(remaining: -100, adding: 50).text(plain) == "150 over")
    }

    @Test func whatsLeftAddsUpWithTheNumbersShown() {
        let plain: (Double) -> String = { NumberText.plain($0, decimals: 0) }
        // Today shows "1,190 left", the amount "95 kcal" (94.5): 1,190 − 95, not 1,095.9 rounded.
        #expect(DayEffect(remaining: 1190.4, adding: 94.5).text(plain) == "1095 left")
        // Dictation: "To Dinner · 210 kcal" (209.5) → 980 left.
        #expect(DayEffect(remaining: 1190.4, adding: 209.5).text(plain) == "980 left")
        // Just over: "50 left" and "51 kcal" are 1 over, though the exact values were 0.2 over.
        let over = DayEffect(remaining: 50.4, adding: 50.6)
        #expect(over.isOver)
        #expect(over.text(plain) == "1 over")
        #expect(over.left == -1)
        // Over already, as shown: "100 over" (−100.4) and "20 kcal" (20.4) → 120 over.
        #expect(DayEffect(remaining: -100.4, adding: 20.4).text(plain) == "120 over")
    }

    @Test func macrosForTheAmount() {
        let macros = DayEffect.macros(NutrientValues([.energy: 180, .protein: 24.4, .carbs: 3.04, .fat: 0.36]))
        #expect(macros.map(\.nutrient) == [.protein, .carbs, .fat])
        #expect(macros.map(\.grams) == [24, 3, 0.4])
        #expect(DayEffect.macros(NutrientValues([.energy: 10])).map(\.grams) == [0, 0, 0])
        let spoken = DayEffect.spokenMacros(macros) { NumberText.plain($0, decimals: 1) }
        #expect(spoken == "Protein 24 grams, carbohydrates 3 grams, fat 0.4 grams")
    }
}
