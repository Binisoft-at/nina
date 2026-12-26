import Foundation

/// The food groups of the nutrition score (`FoodPattern`) from diary entries: grams of vegetables
/// and fruit, whole grain as dry grain, portions of nuts and legumes and of red and processed meat,
/// the different plants, and for the variety part the day's food groups (`FoodPattern.FoodGroup`)
/// and the different foods – per day first (`DayGroups`), then summed over the 7 days that count.
///
/// An entry tells its food group when it has a category that says something (not Dishes, Fast Food
/// or Other) and a weight (g or ml, not servings); recipes count as unknown (their ingredients may
/// have changed since), and so do quick entries. Only eaten food counts. The variety part's groups
/// need no weight: an entry in servings still says its group.
public enum FoodPatternBuilder {
    /// One day's food groups, summed (not yet averaged).
    public struct DayGroups: Equatable, Sendable {
        /// kcal eaten, and of those the kcal from entries that tell their food group.
        public var energy: Double
        public var tellingEnergy: Double
        public var vegetableGrams: Double
        public var fruitGrams: Double
        public var wholeGrainGrams: Double
        public var nutLegumeServings: Double
        public var redMeatServings: Double
        /// Keys of the plants eaten (a food's reference, else its name).
        public var plants: Set<String>
        /// kcal of the entries that say their food group, with or without a weight (the variety
        /// part's day groups need 60 % of the day's kcal).
        public var groupEnergy: Double
        /// g eaten per food group of the variety part (an entry in servings counts as enough).
        public var groupGrams: [FoodPattern.FoodGroup: Double]
        /// Keys of the foods of the food groups eaten (a food's reference, else its name).
        public var foods: Set<String>

        public init(energy: Double = 0, tellingEnergy: Double = 0, vegetableGrams: Double = 0, fruitGrams: Double = 0,
                    wholeGrainGrams: Double = 0, nutLegumeServings: Double = 0, redMeatServings: Double = 0,
                    plants: Set<String> = [], groupEnergy: Double = 0, groupGrams: [FoodPattern.FoodGroup: Double] = [:],
                    foods: Set<String> = []) {
            self.energy = energy
            self.tellingEnergy = tellingEnergy
            self.vegetableGrams = vegetableGrams
            self.fruitGrams = fruitGrams
            self.wholeGrainGrams = wholeGrainGrams
            self.nutLegumeServings = nutLegumeServings
            self.redMeatServings = redMeatServings
            self.plants = plants
            self.groupEnergy = groupEnergy
            self.groupGrams = groupGrams
            self.foods = foods
        }

        /// The food groups of the day: those with at least 15 g (FAO's line, so a sprinkle of
        /// parsley or a dash of milk isn't a group).
        public var groups: Set<FoodPattern.FoodGroup> {
            Set(groupGrams.filter { $0.value + 1e-9 >= FoodPatternBuilder.minimumGroupGrams }.keys)
        }

        /// Enough of the day's kcal comes from entries that say their food group.
        public var tellsGroups: Bool {
            energy > 0 && groupEnergy + 1e-9 >= FoodPattern.minimumTellingShare * energy
        }
    }

    /// g of a food group that make it count on a day (FAO's Minimum Dietary Diversity: 15 g).
    public static let minimumGroupGrams = 15.0

    /// Categories that say nothing about the food groups.
    static let unknownCategories: Set<FoodCategory> = [.dishes, .fastFood, .other]

    /// The food groups of one day's eaten entries (entries of other statuses are left out).
    /// `wholeGrainFoods`: own foods tagged whole grain (`NutritionFoodGroups.isWholeGrainTag`).
    public static func day(_ entries: [EntryFacts], wholeGrainFoods: Set<FoodRef> = []) -> DayGroups {
        var groups = DayGroups()
        for entry in entries where entry.status == .eaten {
            let energy = NutritionScoreEngine.usable(entry.nutrients.energy) ?? 0
            groups.energy += energy
            if tellsGroup(entry) {
                groups.groupEnergy += energy
                if let group = varietyGroup(entry, isTagged: wholeGrainFoods.contains(entry.foodRef)) {
                    let weight = entry.unit == .serving ? minimumGroupGrams : (entry.amount.isFinite ? max(0, entry.amount) : 0)
                    groups.groupGrams[group, default: 0] += weight
                    groups.foods.insert(plantKey(entry))
                }
            }
            guard let grams = tellingGrams(entry) else { continue }
            groups.tellingEnergy += energy
            let ref = entry.foodRef
            let isPlant: Bool
            switch entry.category {
            case .vegetables:
                if !NutritionFoodGroups.isPotato(ref: ref, name: entry.name) { groups.vegetableGrams += grams }
                isPlant = true
            case .fruit:
                let factor = NutritionFoodGroups.driedFruit.contains(ref.rawValue) ? NutritionFoodGroups.driedFruitFactor : 1
                groups.fruitGrams += grams * factor
                isPlant = true
            case .legumes, .plantProtein:
                if entry.category == .plantProtein, NutritionFoodGroups.notLegumes.contains(ref.rawValue) {
                    isPlant = false
                } else {
                    let factor = NutritionFoodGroups.dryLegumes.contains(ref.rawValue) ? NutritionFoodGroups.dryLegumeFactor : 1
                    groups.nutLegumeServings += grams * factor / NutritionFoodGroups.legumeGrams
                    isPlant = true
                }
            case .nuts:
                if NutritionFoodGroups.notNuts.contains(ref.rawValue) {
                    isPlant = true
                } else {
                    groups.nutLegumeServings += grams / NutritionFoodGroups.nutGrams
                    isPlant = true
                }
            case .meat:
                groups.redMeatServings += grams / NutritionFoodGroups.redMeatGrams
                isPlant = false
            case .sausages:
                groups.redMeatServings += grams / NutritionFoodGroups.processedMeatGrams
                isPlant = false
            default:
                isPlant = false
            }
            var wholeGrain = false
            if let factor = NutritionFoodGroups.wholeGrainFactor(ref: ref, name: entry.name, category: entry.category,
                                                                 isTagged: wholeGrainFoods.contains(ref)) {
                groups.wholeGrainGrams += grams * factor
                wholeGrain = true
            }
            if isPlant || wholeGrain { groups.plants.insert(plantKey(entry)) }
        }
        return groups
    }

    /// The pattern of the days that count (logged, not marked incomplete – the caller picks them);
    /// nil without any kcal. `scored`: the day the score is for, whose food groups the variety
    /// part reads (a past day is also one of `days`); `isRunning`: it is today, not one of `days`,
    /// and its foods so far add to the different foods.
    public static func pattern(_ days: [DayGroups], scored: DayGroups? = nil, isRunning: Bool = false) -> FoodPattern? {
        let logged = days.filter { $0.energy > 0 }
        let energy = logged.map(\.energy).reduce(0, +)
        guard !logged.isEmpty, energy > 0 else { return nil }
        let count = Double(logged.count)
        func perDay(_ value: KeyPath<DayGroups, Double>) -> Double { logged.map { $0[keyPath: value] }.reduce(0, +) / count }
        let plants = logged.reduce(into: Set<String>()) { $0.formUnion($1.plants) }
        var foods = logged.reduce(into: Set<String>()) { $0.formUnion($1.foods) }
        if isRunning, let scored { foods.formUnion(scored.foods) }
        let telling = logged.filter(\.tellsGroups)
        let usual = telling.isEmpty ? nil : Double(telling.map(\.groups.count).reduce(0, +)) / Double(telling.count)
        let dayGroups = scored.flatMap { $0.tellsGroups ? Array($0.groups) : nil }
        return FoodPattern(loggedDays: logged.count, tellingShare: logged.map(\.tellingEnergy).reduce(0, +) / energy,
                           vegetableGrams: perDay(\.vegetableGrams), fruitGrams: perDay(\.fruitGrams),
                           wholeGrainGrams: perDay(\.wholeGrainGrams), nutLegumeServings: perDay(\.nutLegumeServings),
                           redMeatServings: perDay(\.redMeatServings), differentPlants: Double(plants.count),
                           differentFoods: Double(foods.count), dayGroups: dayGroups, usualGroups: usual)
    }

    /// An entry says what it is for the variety part: a category that tells (not Dishes, Fast
    /// Food or Other) and a food – not a recipe or a quick entry. Weight isn't needed.
    static func tellsGroup(_ entry: EntryFacts) -> Bool {
        !unknownCategories.contains(entry.category) && entry.foodRef.kind != .recipe && entry.foodRef.kind != .none
    }

    /// The variety part's food group of an entry that tells it; nil for drinks, sweets, snacks,
    /// fats, condiments and spices (they belong to no group), coconut and chestnuts, wheat gluten
    /// and protein powder. White potatoes go with the grains (FAO's "grains, white roots and
    /// tubers"), whole-grain snacks too.
    static func varietyGroup(_ entry: EntryFacts, isTagged: Bool = false) -> FoodPattern.FoodGroup? {
        let ref = entry.foodRef
        switch entry.category {
        case .grains, .bread, .cereals: return .grains
        case .vegetables: return NutritionFoodGroups.isPotato(ref: ref, name: entry.name) ? .grains : .vegetables
        case .fruit: return .fruit
        case .legumes: return .pulses
        case .plantProtein: return NutritionFoodGroups.notLegumes.contains(ref.rawValue) ? nil : .pulses
        case .nuts: return NutritionFoodGroups.notNuts.contains(ref.rawValue) ? nil : .nutsSeeds
        case .dairy, .cheese: return .dairy
        case .eggs: return .eggs
        case .meat, .poultry, .sausages, .fish: return .meatFish
        case .snacks:
            let wholeGrain = NutritionFoodGroups.wholeGrainFactor(ref: ref, name: entry.name, category: entry.category,
                                                                  isTagged: isTagged)
            return wholeGrain == nil ? nil : .grains
        default: return nil
        }
    }

    /// g of an entry that tells its food group; nil when it doesn't (unknown category, a recipe,
    /// a quick entry, servings without a weight).
    static func tellingGrams(_ entry: EntryFacts) -> Double? {
        guard !unknownCategories.contains(entry.category), entry.foodRef.kind != .recipe, entry.foodRef.kind != .none,
              entry.unit != .serving, entry.amount.isFinite, entry.amount > 0 else { return nil }
        return entry.amount
    }

    /// The same plant is one plant, however often it was eaten.
    static func plantKey(_ entry: EntryFacts) -> String {
        entry.foodRef.isEmpty ? "name:" + SearchText.normalize(entry.name) : entry.foodRef.rawValue
    }
}
