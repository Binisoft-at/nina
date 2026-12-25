import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

/// Round 10: the review before adding (`LogReview`) – built from a checked answer and the found
/// lines, the edits, the totals and "left after this", the meal buttons, and what Add saves.
/// Foods and numbers are made up.
@Suite("Review before adding")
struct LogReviewTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    /// "1 Becher Skyr, Haferflocken und ein Kürbiskernweckerl": skyr found by the app, oats and a
    /// new roll from Nina.
    func review(language: FoodLanguage = .english, extra: [String] = [], water: Bool = false,
                origin: LogReview.Origin = .typed) throws -> LogReview {
        let entries = (["""
        {"day":"\(today.rawValue)","meal":"breakfast","food":"usda:08120","amount":40,"unit":"g"}
        """, """
        {"day":"\(today.rawValue)","meal":"breakfast","food":"r1","amount":1,"unit":"piece"}
        """] + extra).joined(separator: ",")
        let waterJSON = water ? #","water":[{"day":"\#(today.rawValue)","ml":250}]"# : ""
        let input = AIAssistant.ProposalInput(AITestData.json("""
        {"note":"I counted the roll as one piece of 80 g.","foods":[{"key":"r1","name":"Pumpkin seed roll","name_de":"Kürbiskernweckerl",
        "category":"bread","per_100":{"energy_kcal":290,"protein_g":11,"carbs_g":42,"fat_g":8},"servings":[{"name":"piece","amount":80}]}],
        "entries":[\(entries)]\(waterJSON)}
        """))
        var world = AITestData.world()
        world.language = language
        let outcome = AIAssistant.preview(input, id: "job", world: world, calendar: calendar, repeats: .allowed)
        let proposal = try #require(outcome.proposal)
        let skyr = AITestData.skyr
        let found = LogReview.Found(record: skyr, amount: AmountText(quantity: 1, unitLabel: skyr.servings[0].label(language),
                                                                     unitAmount: 150, baseUnit: .gram),
                                    nutrients: skyr.nutrients(forAmount: 150))
        let day = LogReview.Day(day: today, before: NutrientValues([.energy: 900, .protein: 60, .carbs: 100, .fat: 30]),
                                targets: AITestData.goals)
        return LogReview.build(id: "job", origin: origin, proposal: proposal, found: [found], records: world.foods,
                               targetDay: today, targetMeal: "breakfast", days: [day], leftOut: outcome.notes,
                               language: language)
    }

    // MARK: Building

    @Test func theFoundLinesComeFirstThenNinas() throws {
        let review = try review()
        #expect(review.items.map(\.name) == ["Skyr, plain", "Oats", "Pumpkin seed roll"])
        #expect(review.items.map(\.source) == [.builtIn, .builtIn, .new])
        #expect(review.items.map(\.isFound) == [true, false, false])
        #expect(review.items.map(\.meal) == ["breakfast", "breakfast", "breakfast"])
        #expect(review.note == "I counted the roll as one piece of 80 g.")
        #expect(review.foods.map(\.id) == ["r1"])
        #expect(review.foods.first?.category == .bread)
        let roll = try #require(review.items.last)
        #expect(roll.category == .bread)
        #expect(roll.showsEstimate)
        #expect(roll.units.map(\.label) == ["g", "piece"])
        #expect(roll.amount.unitLabel == "piece")
        #expect(roll.nutrients.energy == 232)
        let skyr = try #require(review.items.first)
        #expect(!skyr.showsEstimate)
        #expect(skyr.units.map(\.label) == ["g", "cup"])
        #expect(abs(skyr.nutrients.energy - 94.5) < 1e-9)
        #expect(review.countText == "3 foods")
        #expect(!review.keepsOwnMeals)
        #expect(review.suggestedMeal == "breakfast")
    }

    @Test func germanNamesFollowTheFoodLanguage() throws {
        let review = try review(language: .german)
        #expect(review.items.map(\.name) == ["Skyr natur", "Haferflocken", "Kürbiskernweckerl"])
        #expect(review.items.first?.units.map(\.label) == ["g", "Becher"])
    }

    @Test func aCalorieOnlyLineHasValuesButNoAmount() throws {
        let line = LogReview.Found(record: nil, amount: nil, nutrients: NutrientValues([.energy: 300, .protein: 0, .carbs: 0, .fat: 0]),
                                   name: "Kuchen")
        var review = LogReview.build(id: "q", proposal: nil, found: [line], records: [:], targetDay: today, targetMeal: "snack")
        let item = try #require(review.items.first)
        #expect(item.source == .quick)
        #expect(!item.canChangeAmount)
        #expect(item.canEditValues)
        #expect(item.nutrients.energy == 300)
        review.step("f1", up: true)
        #expect(review.items[0].amount == item.amount)
        let changed1 = review.setValue(.energy, 350, of: "f1")
        #expect(changed1)
        #expect(review.items[0].nutrients.energy == 350)
        #expect(review.quickEntries.map(\.name) == ["Kuchen"])
        #expect(review.quickEntries.first?.nutrients.energy == 350)
        // Not in the proposal: AskNinaApply logs it as a quick entry.
        #expect(review.proposal(meals: MealSlot.defaults).days.isEmpty)
    }

    @Test func aSavedMealChangesOnlyItsServings() {
        let line = LogReview.Found(record: AITestData.bowl,
                                   amount: AmountText(quantity: 1, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving),
                                   nutrients: AITestData.bowl.nutrients)
        var review = LogReview.build(id: "m", proposal: nil, found: [line], records: [:], targetDay: today, targetMeal: "breakfast")
        #expect(review.items[0].source == .savedMeal)
        #expect(!review.items[0].canEditValues)
        let changed2 = review.setValue(.energy, 100, of: "f1")
        #expect(!changed2)
        review.step("f1", up: true)
        #expect(review.items[0].amount.quantity == 1.5)
        #expect(review.items[0].nutrients.energy == 720)
    }

    @Test func libraryTags() {
        #expect(LogReview.source(of: AITestData.skyr) == .builtIn)
        #expect(LogReview.source(of: AITestData.bowl) == .savedMeal)
        let own = FoodRecord(ref: FoodRef.food(UUID()), name: "My granola", nutrients: NutrientValues([.energy: 450]))
        #expect(LogReview.source(of: own) == .own)
        var personal = AITestData.oats
        personal.recordID = UUID()
        #expect(LogReview.source(of: personal) == .own)
        let recipe = FoodRecord(ref: FoodRef.recipe(UUID()), name: "Soup", unit: .gram, nutrients: NutrientValues([.energy: 60]))
        #expect(LogReview.source(of: recipe) == .own)
        #expect(LogReview.Source.new.tag == "New")
        #expect(LogReview.Source.own.tag == "Yours")
    }

    // MARK: Amounts

    @Test func stepsFitTheUnit() throws {
        var review = try review()
        review.step("e1", up: true) // oats 40 g → 45 g
        #expect(review.item("e1")?.amount.quantity == 45)
        review.step("e1", up: false)
        review.step("e1", up: false)
        #expect(review.item("e1")?.amount.quantity == 35)
        review.step("e2", up: true) // the roll: 1 → 1.5 pieces
        #expect(review.item("e2")?.amount.quantity == 1.5)
        #expect(review.item("e2")?.nutrients.energy == 348)
        #expect(review.canDecrease("e2"))
        review.step("e2", up: false)
        review.step("e2", up: false)
        #expect(review.item("e2")?.amount.quantity == 0.5)
        #expect(!review.canDecrease("e2"))
    }

    @Test func typedAmountsStayWithinTheLimit() throws {
        var review = try review()
        let changed3 = review.setQuantity(120, of: "e1")
        #expect(changed3)
        #expect(review.item("e1")?.amount.quantity == 120)
        let changed4 = review.setQuantity(0, of: "e1")
        #expect(!changed4)
        let changed5 = review.setQuantity(-5, of: "e1")
        #expect(!changed5)
        let changed6 = review.setQuantity(nil, of: "e1")
        #expect(!changed6)
        let changed7 = review.setQuantity(.infinity, of: "e1")
        #expect(!changed7)
        let changed8 = review.setQuantity(AIAssistant.maxBaseAmount * 2, of: "e1")
        #expect(changed8)
        #expect(review.item("e1")?.amount.text.total == AIAssistant.maxBaseAmount)
        #expect(!review.canIncrease("e1"))
        let changed9 = review.setQuantity(1, of: "nope")
        #expect(!changed9)
    }

    @Test func anotherUnitKeepsTheAmount() throws {
        var review = try review()
        review.setUnit("g", of: "e2") // 1 piece (80 g) → 80 g
        #expect(review.item("e2")?.amount.unitLabel == "g")
        #expect(review.item("e2")?.amount.quantity == 80)
        #expect(review.item("e2")?.nutrients.energy == 232)
        review.setQuantity(130, of: "e2")
        review.setUnit("piece", of: "e2") // 130 g → 1.5 pieces (halves)
        #expect(review.item("e2")?.amount.quantity == 1.5)
        #expect(review.item("e2")?.amount.unitAmount == 80)
        review.setUnit("slice", of: "e2") // not one of its units
        #expect(review.item("e2")?.amount.unitLabel == "piece")
    }

    // MARK: Values

    @Test func editingAFoodNinaMadeMakesItYours() throws {
        var review = try review(extra: ["""
        {"day":"\(today.rawValue)","meal":"lunch","food":"r1","amount":2,"unit":"piece"}
        """])
        #expect(review.items.map(\.id) == ["f1", "e1", "e2", "e3"])
        let changed10 = review.setValue(.energy, 200, of: "e2") // 1 piece = 80 g → 250 kcal per 100 g
        #expect(changed10)
        #expect(review.item("e2")?.nutrients.energy == 200)
        #expect(review.item("e3")?.nutrients.energy == 400) // the second roll follows
        #expect(review.item("e2")?.showsEstimate == false)
        #expect(review.item("e3")?.showsEstimate == false)
        #expect(review.foods.first?.per100.energy == 250)
        #expect(review.foods.first?.isEstimate == false)
        // Protein stays.
        #expect(review.foods.first?.per100.protein == 11)
        let saved = review.proposal(meals: MealSlot.defaults)
        #expect(saved.foods.first?.per100.energy == 250)
        #expect(saved.foods.first?.isEstimate == false)
        // A food Nina made carries its values in the food, not per entry.
        #expect(saved.days.flatMap(\.groups).flatMap(\.items).allSatisfy { $0.customNutrients == nil })
        let changed11 = review.setValue(.fiber, 3, of: "e2")
        #expect(!changed11)
        let changed12 = review.setValue(.energy, -1, of: "e2")
        #expect(!changed12)
    }

    @Test func aLibraryFoodKeepsTypedValuesForThisEntry() throws {
        var review = try review()
        let changed13 = review.setValue(.protein, 20, of: "f1") // skyr: 16.5 g → 20 g for this cup
        #expect(changed13)
        let skyr = try #require(review.item("f1"))
        #expect(abs(skyr.nutrients.protein - 20) < 1e-9)
        #expect(skyr.valuesEdited)
        #expect(skyr.isChanged)
        // The amount still scales the typed value.
        review.setQuantity(2, of: "f1")
        #expect(abs((review.item("f1")?.nutrients.protein ?? 0) - 40) < 1e-9)
        let item = try #require(review.proposal(meals: MealSlot.defaults).days.first?.groups.first?.items.first)
        #expect(item.id == "f1")
        #expect(item.customNutrients?.protein.rounded() == 40)
        #expect(item.customNutrients?.energy == review.item("f1")?.nutrients.energy)
    }

    @Test func theSameValueChangesNothing() throws {
        var review = try review()
        let roll = try #require(review.item("e2"))
        // What the item shows already (232 kcal for 80 g, also after value ÷ amount × amount):
        // no edit, still ✦ Estimate, nothing per entry.
        let same = review.setValue(.energy, roll.nutrients.energy, of: "e2")
        #expect(!same)
        let hair = review.setValue(.protein, roll.nutrients.protein + 1e-9, of: "e2")
        #expect(!hair)
        #expect(review.item("e2")?.showsEstimate == true)
        #expect(review.foods.first?.isEstimate == true)
        #expect(review.item("e2")?.isChanged == false)
        let skyr = try #require(review.item("f1"))
        let sameSkyr = review.setValue(.energy, skyr.nutrients.energy, of: "f1")
        #expect(!sameSkyr)
        #expect(review.item("f1")?.valuesEdited == false)
        #expect(review.proposal(meals: MealSlot.defaults).days.flatMap(\.groups).flatMap(\.items).allSatisfy { $0.customNutrients == nil })
    }

    @Test func aFieldOnlyTappedChangesNothing() {
        // kcal whole, macros to 0.1, as the fields show them.
        #expect(LogReview.fieldDecimals(.energy) == 0)
        #expect(LogReview.fieldDecimals(.protein) == 1)
        // 94.5 kcal shows as 94 or 95 – either typed back is no change; 96 is.
        #expect(LogReview.typedValue(94, current: 94.4, nutrient: .energy) == nil)
        #expect(LogReview.typedValue(96, current: 94.4, nutrient: .energy) == 96)
        #expect(LogReview.typedValue(16.5, current: 16.53, nutrient: .protein) == nil)
        #expect(LogReview.typedValue(16.7, current: 16.53, nutrient: .protein) == 16.7)
        #expect(LogReview.typedValue(0, current: 3.2, nutrient: .fat) == 0)
        #expect(LogReview.typedValue(nil, current: 3.2, nutrient: .fat) == nil)
        #expect(LogReview.typedValue(-1, current: 3.2, nutrient: .fat) == nil)
        #expect(LogReview.typedValue(Double.nan, current: 3.2, nutrient: .fat) == nil)
    }

    @Test func nothingFoundAndNoProposalIsEmpty() {
        // The app never holds such a review: it says "Nothing to log" instead (as round 9).
        let review = LogReview.build(id: "x", proposal: nil, records: [:], targetDay: today, targetMeal: "lunch")
        #expect(review.isEmpty)
        #expect(review.proposal(meals: MealSlot.defaults).days.isEmpty)
        #expect(review.quickEntries.isEmpty)
    }

    @Test func foundLinesKeepTheTypedTimeAndStatus() throws {
        let skyr = AITestData.skyr
        let line = LogReview.Found(record: skyr, amount: AmountText(quantity: 150, unitLabel: "g", unitAmount: 1, baseUnit: .gram),
                                   nutrients: skyr.nutrients(forAmount: 150))
        let quick = LogReview.Found(record: nil, amount: nil, nutrients: NutrientValues([.energy: 120]), name: "  ")
        let review = LogReview.build(id: "t", proposal: nil, found: [line, quick], records: [:], targetDay: AITestData.tomorrow,
                                     targetMeal: "dinner", status: .planned, minutes: 19 * 60 + 30)
        #expect(review.items.map(\.minutes) == [1170, 1170])
        #expect(review.items.map(\.status) == [.planned, .planned])
        #expect(review.items.last?.name == "Quick entry")
        let item = try #require(review.proposal(meals: MealSlot.defaults).days.first?.groups.first?.items.first)
        #expect(item.minutes == 1170)
        #expect(item.requestedStatus == .planned)
        #expect(item.food == skyr.ref.rawValue)
        #expect(review.quickEntries.first?.minutes == 1170)
        #expect(review.quickEntries.first?.status == .planned)
        #expect(review.quickEntries.first?.day == AITestData.tomorrow)
    }

    // MARK: Names and meals

    @Test func renamingAFoodNinaMade() throws {
        var english = try review()
        let changed14 = english.rename("e2", to: "  Kürbiskern-Weckerl  ")
        #expect(changed14)
        #expect(english.item("e2")?.name == "Kürbiskern-Weckerl")
        #expect(english.foods.first?.name == "Kürbiskern-Weckerl")
        #expect(english.foods.first?.nameDE == "Kürbiskernweckerl")
        let changed15 = english.rename("e2", to: "   ")
        #expect(!changed15)
        let changed16 = english.rename("e1", to: "Porridge oats") // a library food keeps its name
        #expect(!changed16)
        var german = try review(language: .german)
        let changed17 = german.rename("e2", to: "Kernweckerl")
        #expect(changed17)
        #expect(german.foods.first?.nameDE == "Kernweckerl")
        #expect(german.foods.first?.name == "Pumpkin seed roll")
    }

    @Test func mealsOneByOneOrAllAtOnce() throws {
        var review = try review()
        review.setMeal("lunch", of: "e2")
        #expect(review.keepsOwnMeals)
        #expect(review.suggestedMeal == "breakfast")
        review.setAllMeals("snack")
        #expect(review.items.allSatisfy { $0.meal == "snack" })
        #expect(!review.keepsOwnMeals)
        #expect(review.suggestedMeal == "snack")
        let call = try self.review(origin: .call)
        #expect(call.keepsOwnMeals)
        #expect(LogReview.mealButtons(["breakfast", "lunch", "dinner", "snack"], suggested: "dinner")
            == ["dinner", "breakfast", "lunch", "snack"])
        #expect(LogReview.mealButtons(["breakfast", "lunch"], suggested: "elevenses") == ["breakfast", "lunch"])
    }

    @Test func removeAndRestore() throws {
        var review = try review(water: true)
        #expect(review.countText == "3 foods and water")
        let removedResult = review.remove("e2")
        let removed = try #require(removedResult)
        #expect(review.items.map(\.id) == ["f1", "e1"])
        #expect(review.foods.isEmpty) // its last item went
        #expect(review.proposal(meals: MealSlot.defaults).foods.isEmpty)
        review.restore(removed)
        #expect(review.items.map(\.id) == ["f1", "e1", "e2"])
        #expect(review.foods.map(\.id) == ["r1"])
        let waterResult = review.remove("w1")
        let water = try #require(waterResult)
        #expect(review.water.isEmpty)
        review.restore(water)
        #expect(review.water.map(\.milliliters) == [250])
        let changed20 = review.remove("nope")
        #expect(changed20 == nil)
        for id in ["f1", "e1", "e2", "w1"] { review.remove(id) }
        #expect(review.isEmpty)
    }

    @Test func backToNinasSuggestion() throws {
        var review = try review()
        let before = try #require(review.item("e2"))
        review.setQuantity(3, of: "e2")
        review.setValue(.energy, 100, of: "e2")
        review.rename("e2", to: "Roll")
        review.setMeal("dinner", of: "e2")
        #expect(review.item("e2")?.isChanged == true)
        review.reset("e2")
        #expect(review.item("e2") == before)
        #expect(review.foods.first?.per100.energy == 290)
        #expect(review.foods.first?.isEstimate == true)
        #expect(review.foods.first?.name == "Pumpkin seed roll")
    }

    @Test func water() throws {
        var review = try review(water: true)
        review.setWater(0, of: "w1")
        #expect(review.water.first?.milliliters == 1)
        review.setWater(AIAssistant.maxWater * 3, of: "w1")
        #expect(review.water.first?.milliliters == AIAssistant.maxWater)
        review.setWater(330.4, of: "w1")
        #expect(review.proposal(meals: MealSlot.defaults).days.first?.water.map(\.milliliters) == [330])
    }

    // MARK: Totals

    @Test func leftAfterThisWithoutTheActivityBonus() throws {
        let review = try review()
        // 94.5 + 151.6 + 232 kcal on 900 eaten, 2400 target.
        let totals = review.totals
        #expect(abs(totals.energy - 478.1) < 0.01)
        let left = try #require(review.left(on: today))
        // 1,500 left before, minus the 478 kcal shown.
        #expect(left.energy == 2400 - 900 - 478)
        #expect(left.proteinTarget == 160)
        #expect(review.left(on: AITestData.tomorrow) == nil)
        let text = LogReview.leftText(left, energy: { "\(Int($0.rounded())) kcal" }, number: { "\(Int($0.rounded()))" })
        #expect(text == "1022 kcal left after this · 69 g protein to go")
        let over = LogReview.Left(energy: -120, protein: -5, carbs: 0, fat: 0, proteinTarget: 160)
        #expect(LogReview.leftText(over, energy: { "\(Int($0)) kcal" }, number: { "\(Int($0))" }) == "120 kcal over after this")
        #expect(LogReview.Day.before(eaten: NutrientValues([.energy: 500]), planned: NutrientValues([.energy: 300]), isAhead: false).energy == 500)
        #expect(LogReview.Day.before(eaten: NutrientValues([.energy: 500]), planned: NutrientValues([.energy: 300]), isAhead: true).energy == 800)
    }

    @Test func leftAfterThisAddsUpWithTheNumbersShown() throws {
        // 1,190 kcal left (2,450 − 1,259.6 = 1,190.4) and "Total 844 kcal" (750 + 93.6): "346 kcal
        // left after this", not the 347 of the exact values (346.8).
        func item(_ id: String, grams: Double, kcalPer100: Double, proteinPer100: Double) -> LogReview.Item {
            let amount = AIProposal.Amount(AmountText(quantity: grams, unitLabel: "g", unitAmount: 1, baseUnit: .gram))
            return LogReview.Item(id: id, name: id, food: "new:\(id)", source: .new, day: today, meal: "dinner", amount: amount,
                                  perBase: NutrientValues([.energy: kcalPer100, .protein: proteinPer100]), units: [])
        }
        let day = LogReview.Day(day: today, before: NutrientValues([.energy: 1_259.6, .protein: 125.6]),
                                targets: DailyTargets(energy: 2_450, protein: 160, carbs: 300, fat: 80, fiber: 30, water: 2_000))
        let review = LogReview(id: "shown", origin: .typed, items: [item("Pizza", grams: 300, kcalPer100: 250, proteinPer100: 11),
                                                                    item("Apple", grams: 180, kcalPer100: 52, proteinPer100: 0.3)],
                               days: [day], targetDay: today, targetMeal: "dinner")
        #expect(abs(review.totals.energy - 843.6) < 0.01)
        let left = try #require(review.left(on: today))
        #expect(left.energy == 346)
        // 34 g protein left (34.4) and 34 g in the review (33 + 0.54): none to go as shown (the
        // exact values said "1 g protein to go"), so the line names no protein.
        #expect(left.protein == 0)
        let text = LogReview.leftText(left, energy: { "\(Int($0)) kcal" }, number: { "\(Int($0))" })
        #expect(text == "346 kcal left after this")
        // 0.3 kcal over before and a 0.2 kcal tea: "0 kcal left", never "-0 kcal left".
        let over = LogReview.Day(day: today, before: NutrientValues([.energy: 2_450.3, .protein: 160]), targets: day.targets)
        let tea = LogReview(id: "tea", origin: .typed, items: [item("Tea", grams: 200, kcalPer100: 0.1, proteinPer100: 0)],
                            days: [over], targetDay: today, targetMeal: "dinner")
        let none = try #require(tea.left(on: today))
        #expect(none.energy.sign == .plus)
        #expect(LogReview.leftText(none, energy: { "\($0) kcal" }, number: { "\($0)" }) == "0.0 kcal left after this")
    }

    // MARK: What Add saves

    @Test func theProposalAddSaves() throws {
        var review = try review(water: true)
        review.setMeal("dinner", of: "e1")
        review.setQuantity(60, of: "e1")
        let proposal = review.proposal(meals: MealSlot.defaults)
        #expect(proposal.id == "job")
        #expect(proposal.note == review.note)
        #expect(proposal.foods.map(\.id) == ["r1"])
        let day = try #require(proposal.days.first)
        #expect(proposal.days.count == 1)
        #expect(day.groups.map(\.meal) == ["breakfast", "dinner"])
        #expect(day.groups.first?.items.map(\.id) == ["f1", "e2"])
        #expect(day.groups.last?.items.first?.amount.quantity == 60)
        #expect(day.groups.last?.name == "Dinner")
        #expect(day.water.map(\.milliliters) == [250])
        #expect(day.goalEnergy == 2400)
        #expect(day.before.energy == 900)
        let selection = proposal.selection(calendar: calendar)
        #expect(selection.entries == 3)
        #expect(selection.foods == 1)
        #expect(selection.water == 250)
        #expect(proposal.appliedItems(on: day).allSatisfy { $0.status == .eaten })
        #expect(proposal.appliedItems(on: day).first { $0.id == "e2" }?.isEstimate == true)
        #expect(proposal.appliedItems(on: day).first { $0.id == "e1" }?.isEstimate == false)
    }

    @Test func aDayAheadStaysPlanned() throws {
        let input = AIAssistant.ProposalInput(AITestData.json("""
        {"note":"","entries":[{"day":"\(AITestData.tomorrow.rawValue)","meal":"lunch","food":"usda:01999","amount":150,"unit":"g"}]}
        """))
        let outcome = AIAssistant.preview(input, id: "p", world: AITestData.world(), calendar: calendar, repeats: .allowed)
        let proposal = try #require(outcome.proposal)
        let review = LogReview.build(id: "p", proposal: proposal, records: AITestData.world().foods, targetDay: AITestData.tomorrow,
                                     targetMeal: "lunch")
        #expect(review.items.first?.status == .planned)
        #expect(review.proposal(meals: MealSlot.defaults).days.first?.groups.first?.items.first?.status == .planned)
    }

    @Test func aReviewIsKeptOnTheDevice() throws {
        var review = try review(water: true)
        review.setValue(.energy, 210, of: "e2")
        review.setMeal("lunch", of: "e1")
        let data = try JSONEncoder().encode(review)
        let back = try JSONDecoder().decode(LogReview.self, from: data)
        #expect(back == review)
    }

    // MARK: Opening by itself

    @Test func opensOnlyWhereItWasSent() {
        #expect(LogReview.opensAtOnce(sentFrom: "today", showing: "today", sheetShowing: false, tourShowing: false, isAway: false))
        #expect(!LogReview.opensAtOnce(sentFrom: "today", showing: "plan", sheetShowing: false, tourShowing: false, isAway: false))
        #expect(!LogReview.opensAtOnce(sentFrom: "today", showing: "today", sheetShowing: true, tourShowing: false, isAway: false))
        #expect(!LogReview.opensAtOnce(sentFrom: "today", showing: "today", sheetShowing: false, tourShowing: true, isAway: false))
        #expect(!LogReview.opensAtOnce(sentFrom: "today", showing: "today", sheetShowing: false, tourShowing: false, isAway: true))
        #expect(!LogReview.opensAtOnce(sentFrom: "", showing: "", sheetShowing: false, tourShowing: false, isAway: false))
        #expect(LogReview.keptFor == 86_400)
    }

    // MARK: The setting

    @Test func reviewBeforeAddingIsOnByDefault() throws {
        var settings = SyncedSettings()
        #expect(settings.aiReview)
        #expect(!settings.has(.aiReview))
        settings.aiReview = false
        let read = SyncedSettings(encoded: settings.encoded)
        #expect(!read.aiReview)
        #expect(read.has(.aiReview))
        #expect(settings.encoded.contains(#""aiReview":false"#))
        var back = read
        back.aiReview = true
        #expect(SyncedSettings(encoded: back.encoded).aiReview)
        // An older text without the key: on.
        #expect(SyncedSettings(encoded: #"{"aiQuickLog":true,"v":1}"#).aiReview)
    }
}
