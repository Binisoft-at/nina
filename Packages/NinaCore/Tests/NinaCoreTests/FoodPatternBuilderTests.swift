import Foundation
import Testing
@testable import NinaCore

// The nutrition score's food groups from diary entries: grams per group, portions, whole grain as
// dry grain, what tells a food group and what doesn't (dishes, recipes, quick entries, servings),
// the different plants, and the curated catalog lists. All entries are made up.

private let groupDay = DayKey(year: 2030, month: 3, day: 14)
private let noon = Date(timeIntervalSince1970: 1_900_000_000)

/// An eaten entry of `grams` (100 kcal unless given).
func groupEntry(_ ref: String, _ category: FoodCategory, grams: Double, kcal: Double = 100, name: String = "Food",
                unit: BaseUnit = .gram, status: EntryStatus = .eaten, day: DayKey = groupDay) -> EntryFacts {
    EntryFacts(day: day, meal: "lunch", status: status, nutrients: NutrientValues([.energy: kcal]), foodRef: FoodRef(ref), name: name,
               category: category, time: noon, amount: grams, unit: unit)
}

@Suite("Nutrition score food groups")
struct FoodPatternBuilderTests {
    @Test func eachGroupInItsUnit() {
        let groups = FoodPatternBuilder.day([
            groupEntry("usda:11090", .vegetables, grams: 200),       // broccoli
            groupEntry("usda:09003", .fruit, grams: 150),            // apple
            groupEntry("usda:09298", .fruit, grams: 30),             // raisins count double
            groupEntry("usda:10010", .meat, grams: 113),
            groupEntry("nina:extrawurst", .sausages, grams: 43),
            groupEntry("usda:12061", .nuts, grams: 28),              // almonds
            groupEntry("usda:16070", .legumes, grams: 100),          // cooked lentils
            groupEntry("usda:16069", .legumes, grams: 40),           // dry lentils: 40 × 2.5 = 100 g
            groupEntry("usda:20038", .cereals, grams: 50),           // rolled oats
        ])
        #expect(groups.vegetableGrams == 200)
        #expect(groups.fruitGrams == 210)
        #expect(abs(groups.redMeatServings - 2) < 1e-9)
        #expect(abs(groups.nutLegumeServings - 3) < 1e-9)
        #expect(groups.wholeGrainGrams == 50)
        #expect(groups.energy == 900)
        #expect(groups.tellingEnergy == 900)
        // Broccoli, apple, raisins, almonds, two lentils and oats: seven plants.
        #expect(groups.plants.count == 7)
    }

    @Test func dishesRecipesQuickEntriesAndServingsTellNothing() {
        let groups = FoodPatternBuilder.day([
            groupEntry("usda:11090", .vegetables, grams: 100, kcal: 40),
            groupEntry("nina:gulasch", .dishes, grams: 300, kcal: 400),
            groupEntry("food:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", .other, grams: 100, kcal: 200),
            groupEntry("nina:doener", .fastFood, grams: 200, kcal: 500),
            groupEntry("recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", .vegetables, grams: 300, kcal: 300),
            groupEntry("", .vegetables, grams: 0, kcal: 160),
            groupEntry("food:7B1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", .vegetables, grams: 1, kcal: 200, unit: .serving),
        ])
        #expect(groups.vegetableGrams == 100)
        #expect(groups.energy == 1_800)
        #expect(groups.tellingEnergy == 40)
        #expect(groups.plants.count == 1)
    }

    @Test func onlyEatenFoodCounts() {
        let groups = FoodPatternBuilder.day([
            groupEntry("usda:11090", .vegetables, grams: 100, status: .planned),
            groupEntry("usda:11091", .vegetables, grams: 100, status: .skipped),
        ])
        #expect(groups == FoodPatternBuilder.DayGroups())
    }

    @Test func potatoesArePlantsButNotVegetables() {
        let groups = FoodPatternBuilder.day([
            groupEntry("usda:11367", .vegetables, grams: 250),                                     // boiled potatoes
            groupEntry("food:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", .vegetables, grams: 200, name: "Erdäpfelsalat ohne Mayo"),
            groupEntry("usda:11508", .vegetables, grams: 100),                                     // sweet potato counts
        ])
        #expect(groups.vegetableGrams == 100)
        #expect(groups.plants.count == 3)
    }

    @Test func coconutAndChestnutsArentNuts() {
        let groups = FoodPatternBuilder.day([groupEntry("usda:12108", .nuts, grams: 28), groupEntry("usda:12101", .nuts, grams: 56)])
        #expect(groups.nutLegumeServings == 0)
        #expect(groups.plants.count == 2)
        // Wheat gluten is plant protein, not a legume; tofu is one.
        let protein = FoodPatternBuilder.day([groupEntry("usda:48052", .plantProtein, grams: 100),
                                              groupEntry("usda:16426", .plantProtein, grams: 150)])
        #expect(abs(protein.nutLegumeServings - 1.5) < 1e-9)
    }

    @Test func wholeGrainAsDryGrain() {
        let ownBread = "food:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B"
        let ownRice = "food:7B1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B"
        let tagged = "food:8C1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B"
        let groups = FoodPatternBuilder.day([
            groupEntry("usda:20037", .grains, grams: 200),                                // cooked brown rice: 80 g
            groupEntry("usda:18075", .bread, grams: 60),                                  // whole wheat bread: 30 g
            groupEntry("usda:18069", .bread, grams: 60),                                  // white toast: none
            groupEntry(ownBread, .bread, grams: 100, name: "Dinkel-Vollkornbrot"),        // own, by its name: 50 g
            groupEntry(ownRice, .grains, grams: 100, name: "Naturreis, gekocht"),         // own, cooked: 40 g
            groupEntry(tagged, .grains, grams: 50, name: "Buckwheat groats"),             // own, tagged: 50 g
        ], wholeGrainFoods: [FoodRef(tagged)])
        #expect(abs(groups.wholeGrainGrams - 250) < 1e-9)
        // A whole-grain grain is a plant.
        #expect(groups.plants.count == 5)
    }

    @Test func wholeGrainFactorsByRule() {
        #expect(NutritionFoodGroups.wholeGrainFactor(ref: FoodRef("usda:20038"), name: "Rolled oats", category: .cereals) == 1)
        #expect(NutritionFoodGroups.wholeGrainFactor(ref: FoodRef("usda:20445"), name: "White rice, cooked", category: .grains) == nil)
        // A catalog food is judged by the list only, whatever its name.
        #expect(NutritionFoodGroups.wholeGrainFactor(ref: FoodRef("usda:18069"), name: "Whole wheat toast", category: .bread) == nil)
        let own = FoodRef("food:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B")
        #expect(NutritionFoodGroups.wholeGrainFactor(ref: own, name: "Wholemeal crackers", category: .snacks) == 0.7)
        #expect(NutritionFoodGroups.wholeGrainFactor(ref: own, name: "Vollkorn-Müsli", category: .cereals) == 0.9)
        #expect(NutritionFoodGroups.wholeGrainFactor(ref: own, name: "Weizentoast", category: .bread) == nil)
        #expect(NutritionFoodGroups.wholeGrainFactor(ref: own, name: "Weizentoast", category: .bread, isTagged: true) == 0.5)
        #expect(NutritionFoodGroups.wholeGrainFactor(ref: FoodRef("recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B"),
                                                     name: "Vollkornlasagne", category: .dishes) == nil)
        #expect(NutritionFoodGroups.isWholeGrainTag(["Breakfast", "Whole grain"]))
        #expect(NutritionFoodGroups.isWholeGrainTag(["vollkorn"]))
        #expect(!NutritionFoodGroups.isWholeGrainTag(["grain", "bread"]))
    }

    @Test func thePatternAveragesTheDaysThatCount() {
        let days = [
            FoodPatternBuilder.DayGroups(energy: 2_000, tellingEnergy: 1_600, vegetableGrams: 300, plants: ["a", "b"]),
            FoodPatternBuilder.DayGroups(energy: 2_000, tellingEnergy: 1_000, vegetableGrams: 100, redMeatServings: 1, plants: ["b", "c"]),
            FoodPatternBuilder.DayGroups(energy: 1_000, tellingEnergy: 1_000, fruitGrams: 300, plants: ["d"]),
            FoodPatternBuilder.DayGroups(),
        ]
        let pattern = FoodPatternBuilder.pattern(days)
        #expect(pattern?.loggedDays == 3)
        #expect(abs((pattern?.tellingShare ?? 0) - 0.72) < 1e-9)
        #expect(abs((pattern?.vegetableGrams ?? 0) - 400.0 / 3) < 1e-9)
        #expect(pattern?.fruitGrams == 100)
        #expect(abs((pattern?.redMeatServings ?? 0) - 1.0 / 3) < 1e-9)
        #expect(pattern?.differentPlants == 4)
        #expect(pattern?.isUsable == true)
        #expect(FoodPatternBuilder.pattern([]) == nil)
        #expect(FoodPatternBuilder.pattern([FoodPatternBuilder.DayGroups()]) == nil)
    }

    @Test func underSixtyPercentTellingTheGroupsArentJudged() {
        // A week of AI estimates without categories: nothing to read from.
        let vague = FoodPatternBuilder.pattern(Array(repeating: FoodPatternBuilder.DayGroups(energy: 2_000, tellingEnergy: 1_100), count: 7))
        #expect(vague?.tellsEnough == false)
        #expect(vague?.isUsable == false)
        let two = FoodPatternBuilder.pattern(Array(repeating: FoodPatternBuilder.DayGroups(energy: 2_000, tellingEnergy: 2_000), count: 2))
        #expect(two?.hasEnoughDays == false)
    }

    @Test func theCuratedListsNameRealCatalogFoods() {
        let catalog = Dictionary(FoodCatalog.bundled.foods.map { ($0.ref.rawValue, $0.category) }, uniquingKeysWith: { first, _ in first })
        for id in NutritionFoodGroups.wholeGrain.keys {
            #expect([FoodCategory.bread, .cereals, .grains, .snacks].contains(catalog[id]), "whole grain \(id): \(String(describing: catalog[id]))")
        }
        for id in NutritionFoodGroups.dryLegumes {
            #expect([FoodCategory.legumes, .plantProtein].contains(catalog[id]), "dry legume \(id)")
        }
        for id in NutritionFoodGroups.driedFruit { #expect(catalog[id] == .fruit, "dried fruit \(id)") }
        for id in NutritionFoodGroups.potatoes { #expect(catalog[id] == .vegetables, "potato \(id)") }
        for id in NutritionFoodGroups.notNuts { #expect(catalog[id] == .nuts, "not a nut \(id)") }
        for id in NutritionFoodGroups.notLegumes { #expect(catalog[id] == .plantProtein, "not a legume \(id)") }
        let factors = Set(NutritionFoodGroups.wholeGrain.values)
        #expect(factors.allSatisfy { $0 > 0 && $0 <= 1 })
        #expect(NutritionFoodGroups.wholeGrain.count >= 35)
    }
}
