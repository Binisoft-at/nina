import Testing
@testable import NinaCore

/// "Adjust & Log…" and "Edit Meal…" (round 5): steps, scaling, totals, what changed and what
/// "Remember these amounts" saves. Made-up foods and values.
@Suite("Meal adjust")
struct MealAdjustTests {
    static func grams(_ value: Double) -> AmountText {
        AmountText(quantity: value, unitLabel: "g", unitAmount: 1, baseUnit: .gram)
    }

    static func milliliters(_ value: Double) -> AmountText {
        AmountText(quantity: value, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter)
    }

    static func pieces(_ count: Double, of weight: Double, label: String = "medium") -> AmountText {
        AmountText(quantity: count, unitLabel: label, unitAmount: weight, baseUnit: .gram)
    }

    /// A made-up breakfast: oats 50 g, yoghurt 150 g, 1 banana of 120 g, cinnamon 2 g.
    static var breakfast: [MealAdjust.Part] {
        [
            MealAdjust.Part(id: "oats", name: "Oats", ref: FoodRef("usda:1"), category: .cereals, amount: grams(50),
                            nutrients: NutrientValues([.energy: 190, .protein: 6.5, .carbs: 30, .fat: 3.5])),
            MealAdjust.Part(id: "yoghurt", name: "Greek yoghurt", ref: FoodRef("usda:2"), category: .dairy, amount: grams(150),
                            nutrients: NutrientValues([.energy: 150, .protein: 13.5, .carbs: 6, .fat: 7.5])),
            MealAdjust.Part(id: "banana", name: "Banana", ref: FoodRef("usda:3"), category: .fruit, amount: pieces(1, of: 120),
                            nutrients: NutrientValues([.energy: 108, .protein: 1.2, .carbs: 27, .fat: 0.4])),
            MealAdjust.Part(id: "cinnamon", name: "Cinnamon", ref: FoodRef("usda:4"), category: .spices, amount: grams(2),
                            nutrients: NutrientValues([.energy: 5, .carbs: 1.6])),
        ]
    }

    // MARK: Steps

    @Test func measuresStepBySize() {
        #expect(MealAdjust.stepped(2, kind: .measure, up: true) == 3)
        #expect(MealAdjust.stepped(9, kind: .measure, up: true) == 10)
        #expect(MealAdjust.stepped(10, kind: .measure, up: true) == 15)
        #expect(MealAdjust.stepped(45, kind: .measure, up: true) == 50)
        #expect(MealAdjust.stepped(50, kind: .measure, up: true) == 60)
        #expect(MealAdjust.stepped(240, kind: .measure, up: true) == 250)
        #expect(MealAdjust.stepped(250, kind: .measure, up: true) == 275)
        #expect(MealAdjust.stepped(300, kind: .measure, up: true) == 325)
    }

    @Test func goingDownABoundaryTakesTheSmallerStep() {
        #expect(MealAdjust.stepped(275, kind: .measure, up: false) == 250)
        #expect(MealAdjust.stepped(250, kind: .measure, up: false) == 240)
        #expect(MealAdjust.stepped(60, kind: .measure, up: false) == 50)
        #expect(MealAdjust.stepped(50, kind: .measure, up: false) == 45)
        #expect(MealAdjust.stepped(15, kind: .measure, up: false) == 10)
        #expect(MealAdjust.stepped(10, kind: .measure, up: false) == 9)
        #expect(MealAdjust.stepped(2, kind: .measure, up: false) == 1)
    }

    @Test func oddAmountsSnapToTheNextStep() {
        #expect(MealAdjust.stepped(47, kind: .measure, up: true) == 50)
        #expect(MealAdjust.stepped(47, kind: .measure, up: false) == 45)
        #expect(MealAdjust.stepped(262, kind: .measure, up: false) == 250)
        #expect(MealAdjust.stepped(262, kind: .measure, up: true) == 275)
        #expect(MealAdjust.stepped(137.5, kind: .measure, up: true) == 140)
        #expect(MealAdjust.stepped(2.5, kind: .measure, up: false) == 2)
    }

    @Test func countsStepByHalves() {
        #expect(MealAdjust.stepped(1, kind: .count, up: true) == 1.5)
        #expect(MealAdjust.stepped(1.5, kind: .count, up: false) == 1)
        #expect(MealAdjust.stepped(1, kind: .count, up: false) == 0.5)
        #expect(MealAdjust.stepped(0.25, kind: .count, up: true) == 0.5)
        #expect(MealAdjust.stepped(0.75, kind: .count, up: false) == 0.5)
    }

    @Test func minusStopsAtTheMinimum() {
        #expect(MealAdjust.stepped(1, kind: .measure, up: false) == 1)
        #expect(!MealAdjust.canDecrease(1, kind: .measure))
        #expect(MealAdjust.stepped(0.5, kind: .measure, up: false) == 0.5)
        #expect(MealAdjust.stepped(0.5, kind: .count, up: false) == 0.5)
        #expect(!MealAdjust.canDecrease(0.5, kind: .count))
        #expect(MealAdjust.stepped(0.25, kind: .count, up: false) == 0.25)
        #expect(MealAdjust.canDecrease(2, kind: .measure))
        #expect(MealAdjust.canDecrease(1, kind: .count))
    }

    @Test func stepKindFollowsTheUnit() {
        #expect(MealAdjust.stepKind(Self.grams(50)) == .measure)
        #expect(MealAdjust.stepKind(Self.milliliters(250)) == .measure)
        // Grams of a drink (1/density ml per g) step as a measure too.
        #expect(MealAdjust.stepKind(AmountText(quantity: 200, unitLabel: "g", unitAmount: 0.97, baseUnit: .milliliter)) == .measure)
        #expect(MealAdjust.stepKind(AmountText(quantity: 60, unitLabel: "", unitAmount: 1, baseUnit: .gram)) == .measure)
        #expect(MealAdjust.stepKind(Self.pieces(2, of: 30, label: "slice")) == .count)
        #expect(MealAdjust.stepKind(AmountText(quantity: 1, unitLabel: "serving", unitAmount: 1, baseUnit: .serving)) == .count)
    }

    // MARK: Nutrients

    @Test func nutrientsScaleLikeAnEditedEntry() {
        let values = NutrientValues([.energy: 190, .protein: 6.5, .carbs: 30, .fat: 3.5, .fiber: 5])
        let scaled = MealAdjust.nutrients(values, from: Self.grams(50), to: Self.grams(70))
        // The same expression NinaStore.update(_:amount:) uses: values.scaled(by: new / old).
        #expect(scaled == values.scaled(by: 70.0 / 50.0))
        #expect(abs(scaled.energy - 266) < 0.0001)
        #expect(abs(scaled.value(.fiber) - 7) < 0.0001)
        // A portion's weight counts: 1 → 1.5 bananas of 120 g.
        let banana = NutrientValues([.energy: 108])
        #expect(abs(MealAdjust.nutrients(banana, from: Self.pieces(1, of: 120), to: Self.pieces(1.5, of: 120)).energy - 162) < 0.0001)
    }

    @Test func unscalableAmountsKeepTheirValues() {
        let quick = AmountText(quantity: 1, unitLabel: "serving", unitAmount: 0, baseUnit: .serving)
        let values = NutrientValues([.energy: 350])
        var bigger = quick
        bigger.quantity = 2
        #expect(MealAdjust.nutrients(values, from: quick, to: bigger) == values)
        var part = MealAdjust.Part(id: "q", name: "Quick entry", ref: FoodRef(""), category: .other, amount: quick, nutrients: values)
        #expect(!part.isScalable)
        part.step(up: true)
        #expect(part.amount == quick)
        let typed = part.setQuantity(3)
        #expect(!typed)
        #expect(!part.canDecrease)
    }

    @Test func anUnchangedPartKeepsItsSavedValuesExactly() {
        let odd = NutrientValues([.energy: 233.3333, .protein: 0.1234])
        var part = MealAdjust.Part(id: "x", name: "X", ref: FoodRef("usda:9"), category: .other, amount: Self.grams(37), nutrients: odd)
        #expect(part.nutrients == odd)
        part.step(up: true)   // 37 → 40 g
        part.step(up: false)  // 40 → 35 g
        #expect(part.amount.quantity == 35)
        #expect(part.isResized)
        part.setQuantity(37)
        #expect(!part.isResized)
        #expect(part.nutrients == odd)
    }

    // MARK: Parts and totals

    @Test func totalsCountTickedPartsOnly() {
        var parts = Self.breakfast
        #expect(MealAdjust.totals(parts).energy == 190 + 150 + 108 + 5)
        parts[3].isIncluded = false
        parts[0].step(up: true) // 50 → 60 g oats
        #expect(parts[0].amount.quantity == 60)
        #expect(abs(MealAdjust.totals(parts).energy - (228 + 150 + 108)) < 0.0001)
        #expect(abs(MealAdjust.totals(parts).protein - (7.8 + 13.5 + 1.2)) < 0.0001)
    }

    @Test func typedAmounts() {
        var part = Self.breakfast[1]
        let accepted = part.setQuantity(175)
        #expect(accepted)
        #expect(part.amount.quantity == 175)
        var refused: [Bool] = []
        for value in [0, -5, nil, Double.infinity] as [Double?] {
            refused.append(part.setQuantity(value))
        }
        #expect(refused == [false, false, false, false])
        #expect(part.amount.quantity == 175)
        #expect(abs(part.nutrients.energy - 175) < 0.0001)
    }

    @Test func stepsOnAPart() {
        var banana = Self.breakfast[2]
        banana.step(up: true)
        #expect(banana.amount.quantity == 1.5)
        #expect(banana.amount.unitLabel == "medium")
        banana.step(up: false)
        banana.step(up: false)
        #expect(banana.amount.quantity == 0.5)
        #expect(!banana.canDecrease)
        var cinnamon = Self.breakfast[3]
        cinnamon.step(up: false)
        #expect(cinnamon.amount.quantity == 1)
        #expect(!cinnamon.canDecrease)
    }

    @Test func twoServingsOfAMealAreTwiceItsTotals() {
        // "2 usual breakfast": every part twice, a quick entry and a zero amount too.
        let quick = AmountText(quantity: 1, unitLabel: "serving", unitAmount: 0, baseUnit: .serving)
        var parts = Self.breakfast + [
            MealAdjust.Part(id: "q", name: "Coffee", ref: FoodRef(""), category: .other, amount: quick,
                            nutrients: NutrientValues([.energy: 20])),
            MealAdjust.Part(id: "z", name: "Honey", ref: FoodRef("usda:5"), category: .other, amount: Self.grams(0),
                            nutrients: NutrientValues([.energy: 30])),
        ]
        let once = MealAdjust.totals(parts).energy
        for index in parts.indices { parts[index].scale(by: 2) }
        #expect(abs(MealAdjust.totals(parts).energy - 2 * once) < 0.0001)
        #expect(parts[0].amount.quantity == 100)
        #expect(parts[2].amount.quantity == 2)
        #expect(parts[4].amount == quick)
        #expect(parts[5].amount.quantity == 0)
        // Half, and nonsense factors change nothing.
        var banana = Self.breakfast[2]
        banana.scale(by: 0.5)
        #expect(banana.amount.quantity == 0.5)
        #expect(abs(banana.nutrients.energy - 54) < 0.0001)
        for factor in [0, -1, 1, Double.nan] {
            var oats = Self.breakfast[0]
            oats.scale(by: factor)
            #expect(oats == Self.breakfast[0])
        }
    }

    // MARK: Changes

    @Test func nothingChangedLogsAsSaved() {
        let changes = MealAdjust.changes(Self.breakfast)
        #expect(changes.isEmpty)
        #expect(!changes.changesMeal)
        #expect(changes.summary == "")
    }

    @Test func changesListResizedLeftOutAndAdded() {
        var parts = Self.breakfast
        parts[0].step(up: true)
        parts[3].isIncluded = false
        var chia = MealAdjust.Part(id: "new", name: "Chia seeds", ref: FoodRef("usda:5"), category: .nuts, amount: Self.grams(10),
                                   nutrients: NutrientValues([.energy: 49]), origin: .added)
        parts.append(chia)
        chia.id = "dropped"
        chia.isIncluded = false
        parts.append(chia)
        let changes = MealAdjust.changes(parts)
        #expect(changes.resized.map(\.id) == ["oats"])
        #expect(changes.leftOut.map(\.id) == ["cinnamon"])
        #expect(changes.added.map(\.id) == ["new"])
        #expect(changes.changesMeal)
        #expect(changes.summary == "1 amount changed, 1 removed, 1 added")
    }

    @Test func leavingOutAloneChangesNothingToRemember() {
        var parts = Self.breakfast
        parts[1].isIncluded = false
        // A step that comes back to the usual amount is no change either.
        parts[0].step(up: true)
        parts[0].step(up: false)
        let changes = MealAdjust.changes(parts)
        #expect(changes.resized.isEmpty)
        #expect(changes.leftOut.count == 1)
        #expect(!changes.changesMeal)
        #expect(changes.summary == "1 removed")
    }

    @Test func pluralSummary() {
        var parts = Self.breakfast
        parts[0].step(up: true)
        parts[1].step(up: true)
        #expect(MealAdjust.changes(parts).summary == "2 amounts changed")
    }

    @Test func rememberedKeepsLeftOutFoodsAtTheirUsualAmount() {
        var parts = Self.breakfast
        parts[0].step(up: true)            // oats 60 g
        parts[2].step(up: true)            // 1.5 bananas…
        parts[2].isIncluded = false        // …but left out today
        parts.append(MealAdjust.Part(id: "almonds", name: "Almonds", ref: FoodRef("usda:6"), category: .nuts,
                                     amount: Self.grams(15), nutrients: NutrientValues([.energy: 87]), origin: .added))
        parts.append(MealAdjust.Part(id: "unticked", name: "Honey", ref: FoodRef("usda:7"), category: .sweets,
                                     amount: Self.grams(10), nutrients: NutrientValues([.energy: 30]), isIncluded: false, origin: .added))
        let remembered = MealAdjust.remembered(parts)
        #expect(remembered.map(\.id) == ["oats", "yoghurt", "banana", "cinnamon", "almonds"])
        #expect(remembered[0].amount.quantity == 60)
        #expect(remembered[2].amount.quantity == 1)
        #expect(remembered[2].nutrients.energy == 108)
        let allTicked = remembered.allSatisfy { $0.isIncluded }
        #expect(allTicked)
    }

    // MARK: Logged meals

    @Test func addedStatusFollowsTheMeal() {
        #expect(MealAdjust.addedStatus([.eaten, .eaten]) == .eaten)
        #expect(MealAdjust.addedStatus([.planned, .planned]) == .planned)
        #expect(MealAdjust.addedStatus([.planned, .eaten]) == .eaten)
        #expect(MealAdjust.addedStatus([.skipped, .planned]) == .planned)
        #expect(MealAdjust.addedStatus([.skipped]) == .eaten)
        #expect(MealAdjust.addedStatus([]) == .eaten)
    }

    @Test func groupsNeedTwoEntries() {
        let ids = ["a", "", "b", "a", "c", "b", "a", ""]
        #expect(MealAdjust.groups(ids) == [[0, 3, 6], [2, 5]])
        #expect(MealAdjust.groups(["", "", "x"]).isEmpty)
        #expect(MealAdjust.groups([]).isEmpty)
    }

    @Test func groupTitles() {
        #expect(MealAdjust.groupTitle(["Oats", "Milk"]) == "Oats, Milk")
        #expect(MealAdjust.groupTitle(["Oats", "Milk", "Banana"]) == "Oats, Milk, Banana")
        #expect(MealAdjust.groupTitle(["Oats", "Milk", "Banana", "Chia", "Honey"]) == "Oats, Milk, Banana +2")
    }
}
