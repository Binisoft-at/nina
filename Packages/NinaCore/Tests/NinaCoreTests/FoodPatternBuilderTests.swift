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

    // MARK: Variety (score version 2)

    @Test func theDaysFoodGroupsNeedFifteenGramsButNoWeight() {
        let groups = FoodPatternBuilder.day([
            groupEntry("usda:20038", .cereals, grams: 50),                       // oats: grains
            groupEntry("nina:milch-1-5", .dairy, grams: 200, unit: .milliliter),  // milk: dairy
            groupEntry("usda:11297", .vegetables, grams: 5),                     // parsley: under 15 g
            groupEntry("usda:11367", .vegetables, grams: 200),                   // potatoes: grains, as in FAO's list
            groupEntry("usda:12108", .nuts, grams: 30),                          // coconut: no group
            groupEntry("nina:linzer-torte", .sweets, grams: 80, kcal: 300),      // sweets: no group, but it tells
            groupEntry("food:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", .eggs, grams: 1, unit: .serving), // an egg in servings
            groupEntry("recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", .vegetables, grams: 300, kcal: 300), // a recipe tells nothing
            groupEntry("", .fruit, grams: 0, kcal: 150),                         // a quick entry neither
            groupEntry("nina:gulasch", .dishes, grams: 300, kcal: 400),          // nor a dish
        ])
        #expect(groups.groups == [.grains, .dairy, .eggs])
        // Different foods: the foods of the groups, parsley included – not coconut, sweets, recipes or dishes.
        #expect(groups.foods == ["usda:20038", "nina:milch-1-5", "usda:11297", "usda:11367",
                                 "food:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B"])
        #expect(groups.energy == 1_750)
        // The entries that say their group, with or without a weight: all but the recipe, the quick entry and the dish
        // (900 of 1,750 kcal – not enough for the day's groups).
        #expect(groups.groupEnergy == 900)
        #expect(!groups.tellsGroups)
        // Servings tell no weight for the week's grams.
        #expect(groups.tellingEnergy == 800)
    }

    @Test func eachCategoryInItsVarietyGroup() {
        func group(_ ref: String, _ category: FoodCategory, name: String = "Food") -> FoodPattern.FoodGroup? {
            FoodPatternBuilder.varietyGroup(groupEntry(ref, category, grams: 100, name: name))
        }
        #expect(group("usda:18075", .bread) == .grains)
        #expect(group("usda:20445", .grains) == .grains)
        #expect(group("usda:16070", .legumes) == .pulses)
        #expect(group("usda:16426", .plantProtein) == .pulses)   // tofu
        #expect(group("usda:48052", .plantProtein) == nil)       // wheat gluten
        #expect(group("usda:12061", .nuts) == .nutsSeeds)
        #expect(group("usda:01009", .cheese) == .dairy)
        #expect(group("usda:15076", .fish) == .meatFish)
        #expect(group("nina:extrawurst", .sausages) == .meatFish)
        #expect(group("usda:05062", .poultry) == .meatFish)
        #expect(group("usda:11090", .vegetables) == .vegetables)
        #expect(group("usda:11508", .vegetables) == .vegetables) // sweet potato
        #expect(group("usda:09003", .fruit) == .fruit)
        #expect(group("usda:19034", .snacks) == .grains)         // a whole-grain snack
        #expect(group("usda:19000", .snacks) == nil)
        for category in [FoodCategory.fats, .sweets, .beverages, .alcohol, .condiments, .spices, .dishes, .fastFood, .other] {
            #expect(group("usda:00000", category) == nil, "\(category)")
        }
    }

    @Test func thePatternCarriesTheDaysGroupsAUsualDayAndTheWeeksFoods() {
        func day(_ groups: [FoodPattern.FoodGroup: Double], foods: Set<String>, tells: Bool = true) -> FoodPatternBuilder.DayGroups {
            FoodPatternBuilder.DayGroups(energy: 2_000, tellingEnergy: 1_600, groupEnergy: tells ? 1_600 : 1_000,
                                         groupGrams: groups, foods: foods)
        }
        let days = [
            day([.grains: 100, .dairy: 200, .fruit: 150, .vegetables: 200], foods: ["a", "b", "c"]),
            day([.grains: 100, .meatFish: 120], foods: ["a", "d"]),
            // Mostly dishes: its groups don't count for a usual day.
            day([.grains: 100], foods: ["e"], tells: false),
        ]
        // A past day: the last of the days.
        let past = FoodPatternBuilder.pattern(days, scored: days[1])
        #expect(past?.dayGroups == [.grains, .meatFish])
        #expect(past?.usualGroups == 3)
        #expect(past?.differentFoods == 5)
        // A day whose foods don't say their group has none.
        #expect(FoodPatternBuilder.pattern(days, scored: days[2])?.dayGroups == nil)
        // Today: its foods so far add to the 7 days before.
        let today = day([.eggs: 60, .fruit: 10], foods: ["a", "x", "y"])
        let running = FoodPatternBuilder.pattern(days, scored: today, isRunning: true)
        #expect(running?.dayGroups == [.eggs])
        #expect(running?.differentFoods == 7)
        // Without a scored day: no day groups (Hera's pattern reads the same as before).
        #expect(FoodPatternBuilder.pattern(days)?.dayGroups == nil)
        #expect(FoodPatternBuilder.pattern(days)?.differentFoods == 5)
        // Groups need 15 g.
        #expect(day([.fruit: 14.9, .eggs: 15], foods: []).groups == [.eggs])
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
