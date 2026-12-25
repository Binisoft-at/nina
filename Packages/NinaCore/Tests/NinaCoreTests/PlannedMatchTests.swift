import Foundation
import Testing
@testable import NinaCore

// A food logged where the same food is still planned (owner decision: the plan is checked off as
// eaten with the new amount; Undo restores the plan): which planned entry it eats, and with which
// amount. All data is made up.

@Suite("A food logged onto its plan")
struct PlannedMatchTests {
    let banana = FoodRef("usda:09040")
    let yogurt = FoodRef("usda:01116")

    func grams(_ value: Double) -> AmountText {
        AmountText(quantity: value, unitLabel: "g", unitAmount: 1, baseUnit: .gram)
    }

    func pieces(_ count: Double, _ label: String = "medium", weight: Double = 118) -> AmountText {
        AmountText(quantity: count, unitLabel: label, unitAmount: weight, baseUnit: .gram)
    }

    func row(_ ref: FoodRef, _ meal: String = "breakfast", status: EntryStatus = .planned, deleted: Bool = false,
               amount: AmountText? = nil) -> PlannedMatch.Entry {
        PlannedMatch.Entry(ref: ref.rawValue, meal: meal, status: status, isDeleted: deleted, amount: amount ?? grams(120))
    }

    func match(_ entries: [PlannedMatch.Entry], ref: FoodRef? = nil, meal: String = "breakfast", status: EntryStatus = .eaten,
               amount: AmountText? = nil, said: PlannedMatch.Said = .nothing) -> PlannedMatch.Match? {
        PlannedMatch.match(ref: ref ?? banana, meal: meal, status: status, amount: amount ?? grams(118), said: said, in: entries)
    }

    // MARK: Which planned entry

    @Test func thePlannedFoodAtThatMealIsEaten() {
        let day = [row(yogurt), row(banana, "lunch"), row(banana)]
        #expect(match(day)?.index == 2)
    }

    @Test func onlyTheFirstOfTwoPlansIsEaten() {
        let day = [row(banana), row(banana)]
        #expect(match(day)?.index == 0)
        // Once it is eaten, the next log of it eats the second plan, and after that adds an entry.
        let once = [row(banana, status: .eaten), row(banana)]
        #expect(match(once)?.index == 1)
        let twice = [row(banana, status: .eaten), row(banana, status: .eaten)]
        #expect(match(twice) == nil)
    }

    @Test func eatenSkippedOrDeletedEntriesAreNeverTouched() {
        #expect(match([row(banana, status: .eaten)]) == nil)
        #expect(match([row(banana, status: .skipped)]) == nil)
        #expect(match([row(banana, deleted: true)]) == nil)
    }

    @Test func anotherMealOrFoodAddsAnEntryOfItsOwn() {
        #expect(match([row(banana, "lunch")]) == nil)
        #expect(match([row(yogurt)]) == nil)
        #expect(match([row(banana)], meal: "dinner") == nil)
    }

    @Test func aDayAheadPlansAgainInsteadOfEating() {
        // Food logged on a day still ahead is planned there: it never ticks a plan off.
        #expect(match([row(banana)], status: .planned) == nil)
        #expect(match([row(banana)], status: .skipped) == nil)
    }

    @Test func aQuickEntryHasNoFoodToMatch() {
        let quick = PlannedMatch.Entry(ref: "", meal: "breakfast", status: .planned, amount: grams(0))
        #expect(match([quick], ref: FoodRef("")) == nil)
    }

    @Test func theSameRefWrittenWithSpacesStillMatches() {
        let spaced = PlannedMatch.Entry(ref: " usda:09040 ", meal: "breakfast", status: .planned, amount: grams(120))
        #expect(match([spaced])?.index == 0)
    }

    // MARK: Which amount

    @Test func withNoAmountNamedThePlanIsEatenAsPlanned() {
        // Return on "Banane": the usual amount was never the person's choice.
        let found = match([row(banana, amount: grams(150))], amount: grams(118), said: .nothing)
        #expect(found?.outcome == .asPlanned)
    }

    @Test func aNamedAmountIsTakenAndTheValuesScale() throws {
        let found = try #require(match([row(banana, amount: grams(120))], amount: grams(150), said: .amount))
        guard case .amount(let amount, let scale) = found.outcome else {
            Issue.record("expected the new amount")
            return
        }
        #expect(amount == grams(150))
        let factor = try #require(scale)
        #expect(abs(factor - 1.25) < 1e-9)
    }

    @Test func theSameAmountIsEatenAsPlanned() {
        #expect(PlannedMatch.outcome(planned: grams(120), logged: grams(120), said: .amount) == .asPlanned)
        // "118 g" onto "1 medium (118 g)": the same amount, the plan keeps its words.
        #expect(PlannedMatch.outcome(planned: pieces(1), logged: grams(118), said: .amount) == .asPlanned)
    }

    @Test func aBareCountEatsAPlanOfAsManyPortions() {
        // "2 Eier" onto 2 large eggs planned: as planned, whatever their size.
        let planned = pieces(2, "large", weight: 60)
        #expect(PlannedMatch.outcome(planned: planned, logged: pieces(2, "medium", weight: 50), said: .count) == .asPlanned)
        // Another count takes it.
        #expect(PlannedMatch.outcome(planned: planned, logged: pieces(3, "medium", weight: 50), said: .count)
            == .amount(pieces(3, "medium", weight: 50), scale: 150.0 / 120.0))
        // A portion word named ("2 small") takes it too.
        #expect(PlannedMatch.outcome(planned: planned, logged: pieces(2, "small", weight: 40), said: .amount)
            == .amount(pieces(2, "small", weight: 40), scale: 80.0 / 120.0))
        // A count onto a plan in grams takes the count.
        #expect(PlannedMatch.outcome(planned: grams(150), logged: pieces(1), said: .count) == .amount(pieces(1), scale: 118.0 / 150.0))
    }

    @Test func anAmountThatCantBeComparedTakesTheFoodsValues() {
        // Another base unit (the food is counted in ml now): no factor – the food's values at it.
        let milliliters = AmountText(quantity: 200, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter)
        #expect(PlannedMatch.outcome(planned: grams(150), logged: milliliters, said: .amount) == .amount(milliliters, scale: nil))
        // Nothing planned to scale from.
        #expect(PlannedMatch.outcome(planned: grams(0), logged: grams(150), said: .amount) == .amount(grams(150), scale: nil))
    }

    @Test func noAmountToTakeLeavesThePlanAsItIs() {
        #expect(PlannedMatch.outcome(planned: grams(150), logged: grams(0), said: .amount) == .asPlanned)
        #expect(PlannedMatch.outcome(planned: grams(150), logged: grams(.infinity), said: .amount) == .asPlanned)
    }

    // MARK: What a quick-add line said

    @Test func whatAQuickAddLineSaidAboutTheAmount() throws {
        let plain = try #require(QuickParser.parse("Banane").first)
        #expect(PlannedMatch.said(quantity: plain.quantity, unit: plain.unit, isGuess: false) == .nothing)
        let grams = try #require(QuickParser.parse("150 g Banane").first)
        #expect(PlannedMatch.said(quantity: grams.quantity, unit: grams.unit, isGuess: false) == .amount)
        let eggs = try #require(QuickParser.parse("2 Eier").first)
        #expect(PlannedMatch.said(quantity: eggs.quantity, unit: eggs.unit, isGuess: false) == .count)
        let slices = try #require(QuickParser.parse("2 Scheiben Brot").first)
        #expect(PlannedMatch.said(quantity: slices.quantity, unit: slices.unit, isGuess: false) == .amount)
        // Nina's guess of an amount was never said.
        #expect(PlannedMatch.said(quantity: 300, unit: .mass(1), isGuess: true) == .nothing)
    }

    // MARK: The toast

    @Test func theToastSaysWhatHappened() {
        #expect(PlannedMatch.toast(name: "Banana", outcome: .asPlanned, amountText: "120 g", energy: "107 kcal")
            == "Banana eaten as planned · 107 kcal")
        #expect(PlannedMatch.toast(name: "Banana", outcome: .amount(grams(150), scale: 1.25), amountText: "150 g", energy: "134 kcal")
            == "Banana eaten · 150 g · 134 kcal")
        #expect(PlannedMatch.toast(name: "Banana", outcome: .amount(grams(150), scale: nil), amountText: "", energy: "134 kcal")
            == "Banana eaten · 134 kcal")
    }
}
