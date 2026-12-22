import Foundation
import Testing
@testable import NinaCore

@Suite("A food's usual amount in one tap")
struct InitialAmountTests {
    static let skyr = FoodRecord(ref: FoodRef("nina:skyr"), name: "Skyr", nameDE: "Skyr", unit: .gram,
                                 nutrients: NutrientValues([.energy: 63, .protein: 11, .carbs: 4, .fat: 0.2]),
                                 servings: [Serving(en: "pot", de: "Becher", amount: 150)])

    @Test func usualTwoPortionsReadsAsPortions() {
        var bread = FoodRecord(ref: FoodRef("nina:bread"), name: "Bread", nutrients: NutrientValues([.energy: 250]),
                               servings: [Serving(en: "slice", de: "Scheibe", amount: 30)], usualAmount: 60)
        var amount = bread.initialAmount(language: .english)
        #expect(amount == AmountText(quantity: 2, unitLabel: "slice", unitAmount: 30, baseUnit: .gram))
        amount = bread.initialAmount(language: .german)
        #expect(amount.unitLabel == "Scheibe")
        // Seven slices is more than a usual number of portions: grams.
        bread.usualAmount = 210
        #expect(bread.initialAmount(language: .english) == AmountText(quantity: 210, unitLabel: "g", unitAmount: 1, baseUnit: .gram))
    }

    @Test func usualGramsStayGrams() {
        var skyr = Self.skyr
        skyr.usualAmount = 119.6
        #expect(skyr.initialAmount(language: .english) == AmountText(quantity: 120, unitLabel: "g", unitAmount: 1, baseUnit: .gram))
        skyr.usualAmount = 150
        #expect(skyr.initialAmount(language: .english) == AmountText(quantity: 1, unitLabel: "pot", unitAmount: 150, baseUnit: .gram))
    }

    @Test func aRecipeCountedInServings() {
        var chili = RecipeMath.record(ref: .recipe(UUID()), recordID: nil, name: "Chili sin carne",
                                      totals: NutrientValues([.energy: 1_600]), servings: 4, weight: 0)
        #expect(chili.unit == .serving)
        #expect(chili.initialAmount(language: .english) == AmountText(quantity: 1, unitLabel: "serving", unitAmount: 1, baseUnit: .serving))
        chili.usualAmount = 1.5
        #expect(chili.initialAmount(language: .english) == AmountText(quantity: 1.5, unitLabel: "serving", unitAmount: 1, baseUnit: .serving))
    }

    @Test func nothingKnownIsOnePortionOrAHundredGrams() {
        #expect(Self.skyr.initialAmount(language: .english) == AmountText(quantity: 1, unitLabel: "pot", unitAmount: 150, baseUnit: .gram))
        let oil = FoodRecord(ref: FoodRef("nina:oil"), name: "Olive oil", unit: .milliliter, nutrients: NutrientValues([.energy: 820]))
        #expect(oil.initialAmount(language: .english) == AmountText(quantity: 100, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter))
    }

    @Test func compactTextLeavesOutTheWeight() {
        #expect(AmountText(quantity: 1, unitLabel: "pot", unitAmount: 150, baseUnit: .gram).compactText == "1 pot")
        #expect(AmountText(quantity: 2, unitLabel: "slice", unitAmount: 30, baseUnit: .gram).compactText == "2 × slice")
        #expect(AmountText(quantity: 1, unitLabel: "glass (250 ml)", unitAmount: 250, baseUnit: .milliliter).compactText == "1 glass")
        #expect(AmountText(quantity: 150, unitLabel: "g", unitAmount: 1, baseUnit: .gram).compactText == "150 g")
        #expect(AmountText(quantity: 1.5, unitLabel: "serving", unitAmount: 1, baseUnit: .serving).compactText == "1½ servings")
        #expect(AmountText(quantity: 1, unitLabel: "serving", unitAmount: 1, baseUnit: .serving).compactText == "1 serving")
    }

    @Test func spokenTextUsesWords() {
        let plain: (Double) -> String = { NumberText.plain($0, decimals: 1) }
        #expect(AmountText(quantity: 150, unitLabel: "g", unitAmount: 1, baseUnit: .gram).spokenText(number: plain) == "150 grams")
        #expect(AmountText(quantity: 250, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter).spokenText(number: plain) == "250 milliliters")
        #expect(AmountText(quantity: 1.5, unitLabel: "serving", unitAmount: 1, baseUnit: .serving).spokenText(number: plain) == "1.5 servings")
        #expect(AmountText(quantity: 2, unitLabel: "slice", unitAmount: 30, baseUnit: .gram).spokenText(number: plain) == "2 slice, 60 grams")
    }
}
