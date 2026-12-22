import Foundation
import Testing
@testable import NinaCore

@Suite("Digital Crown steps for a food's amount")
struct CrownStepsTests {
    static let skyr = InitialAmountTests.skyr
    static let chili = RecipeMath.record(ref: .recipe(UUID()), recordID: nil, name: "Chili sin carne",
                                         totals: NutrientValues([.energy: 1_600]), servings: 4, weight: 0)

    @Test func laddersStrictlyIncrease() {
        for ladder in [CrownSteps.measureLadder, CrownSteps.countLadder] {
            #expect(zip(ladder, ladder.dropFirst()).allSatisfy { $0 < $1 })
        }
        #expect(CrownSteps.measureLadder.first == 1)
        #expect(CrownSteps.measureLadder.last == 2000)
        #expect([7.0, 100, 150, 250, 525, 2000].allSatisfy(CrownSteps.measureLadder.contains))
        #expect(CrownSteps.countLadder.prefix(5) == [0.25, 0.5, 0.75, 1, 1.5])
        #expect(CrownSteps.countLadder.last == 12)
        #expect(CrownSteps.ladder(for: .serving) == CrownSteps.countLadder)
        #expect(CrownSteps.ladder(for: .milliliter) == CrownSteps.measureLadder)
    }

    @Test func nearestStep() {
        let ladder = CrownSteps.measureLadder
        #expect(ladder[CrownSteps.index(nearest: 137, in: ladder)] == 135)
        #expect(ladder[CrownSteps.index(nearest: 0, in: ladder)] == 1)
        #expect(ladder[CrownSteps.index(nearest: 5_000, in: ladder)] == 2000)
        #expect(CrownSteps.index(nearest: 1, in: []) == 0)
    }

    @Test func theStartingAmountIsOnTheLadder() {
        let ladder = CrownSteps.ladder(CrownSteps.measureLadder, including: 137)
        #expect(ladder.count == CrownSteps.measureLadder.count + 1)
        #expect(ladder[CrownSteps.index(nearest: 137, in: ladder)] == 137)
        #expect(CrownSteps.ladder(CrownSteps.measureLadder, including: 150) == CrownSteps.measureLadder)
        #expect(CrownSteps.ladder(CrownSteps.measureLadder, including: 2400).last == 2400)
        #expect(CrownSteps.ladder(CrownSteps.measureLadder, including: 0) == CrownSteps.measureLadder)
    }

    @Test func aServingOnlyRecipeCountsServings() {
        // Before round 7 the Crown went to grams after a turn: 5 servings of chili for "5 g".
        let start = CrownSteps.start(for: Self.chili)
        #expect(start.steps.unit == .base(.serving))
        #expect(start.steps.countsPortions)
        #expect(start.steps.amount(at: start.index, language: .english)
            == AmountText(quantity: 1, unitLabel: "serving", unitAmount: 1, baseUnit: .serving))
        #expect(start.steps.amount(at: start.index + 1, language: .english).quantity == 1.5)
        #expect(!CrownSteps.canSwitch(Self.chili))
        #expect(start.steps.switched(at: start.index, record: Self.chili) == nil)
        // An amount in grams for it still counts servings.
        let grams = CrownSteps.start(AmountText(quantity: 300, unitLabel: "g", unitAmount: 1, baseUnit: .gram), record: Self.chili)
        #expect(grams.steps.unit == .base(.serving))
    }

    @Test func oneAndAHalfServings() {
        var chili = Self.chili
        chili.usualAmount = 1.5
        let start = CrownSteps.start(for: chili)
        #expect(start.steps.amount(at: start.index, language: .english).quantity == 1.5)
        // An odd usual amount stays exact: 1.3 servings is put on the ladder.
        chili.usualAmount = 1.3
        let odd = CrownSteps.start(for: chili)
        #expect(odd.steps.amount(at: odd.index, language: .english).quantity == 1.3)
    }

    @Test func gramsStepFinelyThenCoarsely() {
        var skyr = Self.skyr
        skyr.usualAmount = 137
        let start = CrownSteps.start(for: skyr)
        #expect(start.steps.unit == .base(.gram))
        #expect(start.steps.amount(at: start.index, language: .english).total == 137)
        #expect(start.steps.amount(at: start.index + 1, language: .english).total == 140)
        #expect(start.steps.amount(at: start.index - 1, language: .english).total == 135)
        // Out of range clamps.
        #expect(start.steps.amount(at: 10_000, language: .english).total == 2000)
        #expect(start.steps.clamped(-3) == 0)
        #expect(start.steps.stepped(Double(start.index), by: 1) == Double(start.index + 1))
        #expect(start.steps.stepped(0, by: -1) == 0)
    }

    @Test func aFoodWithPortionsSwitches() {
        let start = CrownSteps.start(for: Self.skyr)
        #expect(start.steps.unit == .portion(Serving(en: "pot", de: "Becher", amount: 150)))
        #expect(start.steps.amount(at: start.index, language: .german).unitLabel == "Becher")
        #expect(CrownSteps.canSwitch(Self.skyr))
        let grams = start.steps.switched(at: start.index, record: Self.skyr)
        #expect(grams?.steps.unit == .base(.gram))
        #expect(grams.map { $0.steps.amount(at: $0.index, language: .english).total } == 150)
        // 1 medium apple of 182 g: exactly 182 g, not 180.
        let apple = FoodRecord(ref: FoodRef("usda:09003"), name: "Apple", nutrients: NutrientValues([.energy: 52]),
                               servings: [Serving(en: "medium", amount: 182)])
        let medium = CrownSteps.start(for: apple)
        let appleGrams = medium.steps.switched(at: medium.index, record: apple)
        #expect(appleGrams.map { $0.steps.amount(at: $0.index, language: .english).total } == 182)
        // And back: 137 g of 182 g portions is ¾.
        let back = CrownSteps(unit: .base(.gram), baseUnit: .gram, ladder: CrownSteps.ladder(CrownSteps.measureLadder, including: 137))
            .switched(at: CrownSteps.index(nearest: 137, in: CrownSteps.ladder(CrownSteps.measureLadder, including: 137)), record: apple)
        #expect(back.map { $0.steps.amount(at: $0.index, language: .english).quantity } == 0.75)
    }

    @Test func aPickedFoodKeepsTheAmountWhereItCan() {
        let egg = FoodRecord(ref: FoodRef("nina:egg"), name: "Egg", nutrients: NutrientValues([.energy: 143]),
                             servings: [Serving(en: "piece", amount: 50)])
        let duckEgg = FoodRecord(ref: FoodRef("nina:duck-egg"), name: "Duck egg", nutrients: NutrientValues([.energy: 185]),
                                 servings: [Serving(en: "piece", amount: 70)])
        // "2 eggs" → two duck eggs.
        let two = QuickAmount(amount: 100, serving: egg.servings[0], count: 2)
        let carried = CrownSteps.carry(two, from: egg, to: duckEgg)
        #expect(carried.count == 2)
        #expect(carried.amount == 140)
        // 150 g stays 150 g.
        let grams = CrownSteps.carry(QuickAmount(amount: 150, serving: nil, count: 150), from: egg, to: duckEgg)
        #expect(grams.amount == 150)
        #expect(grams.serving == nil)
        // To a recipe counted in servings: its usual (one serving), still marked a guess.
        let toChili = CrownSteps.carry(QuickAmount(amount: 150, serving: nil, count: 150, isGuess: true), from: egg, to: Self.chili)
        #expect(toChili.amount == 1)
        #expect(toChili.isGuess)
        // Nothing before: the usual.
        #expect(CrownSteps.carry(nil, from: nil, to: Self.skyr).amount == 150)
    }

    @Test func quickAmountRoundTrip() {
        let pots = AmountText(quantity: 2, unitLabel: "pot", unitAmount: 150, baseUnit: .gram)
        let quick = CrownSteps.quickAmount(pots, record: Self.skyr)
        #expect(quick.serving?.en == "pot")
        #expect(quick.count == 2)
        #expect(quick.amount == 300)
        #expect(CrownSteps.amountText(quick, record: Self.skyr, language: .english) == pots)
        let grams = CrownSteps.quickAmount(AmountText(quantity: 120, unitLabel: "g", unitAmount: 1, baseUnit: .gram), record: Self.skyr)
        #expect(grams.serving == nil)
        #expect(CrownSteps.amountText(grams, record: Self.skyr, language: .english).total == 120)
    }
}
