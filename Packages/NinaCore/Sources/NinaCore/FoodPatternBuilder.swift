import Foundation

/// The food groups of the nutrition score (`FoodPattern`) from diary entries: grams of vegetables
/// and fruit, whole grain as dry grain, portions of nuts and legumes and of red and processed meat,
/// and the different plants – per day first (`DayGroups`), then summed over the 7 days that count.
///
/// An entry tells its food group when it has a category that says something (not Dishes, Fast Food
/// or Other) and a weight (g or ml, not servings); recipes count as unknown (their ingredients may
/// have changed since), and so do quick entries. Only eaten food counts.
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

        public init(energy: Double = 0, tellingEnergy: Double = 0, vegetableGrams: Double = 0, fruitGrams: Double = 0,
                    wholeGrainGrams: Double = 0, nutLegumeServings: Double = 0, redMeatServings: Double = 0,
                    plants: Set<String> = []) {
            self.energy = energy
            self.tellingEnergy = tellingEnergy
            self.vegetableGrams = vegetableGrams
            self.fruitGrams = fruitGrams
            self.wholeGrainGrams = wholeGrainGrams
            self.nutLegumeServings = nutLegumeServings
            self.redMeatServings = redMeatServings
            self.plants = plants
        }
    }

    /// Categories that say nothing about the food groups.
    static let unknownCategories: Set<FoodCategory> = [.dishes, .fastFood, .other]

    /// The food groups of one day's eaten entries (entries of other statuses are left out).
    /// `wholeGrainFoods`: own foods tagged whole grain (`NutritionFoodGroups.isWholeGrainTag`).
    public static func day(_ entries: [EntryFacts], wholeGrainFoods: Set<FoodRef> = []) -> DayGroups {
        var groups = DayGroups()
        for entry in entries where entry.status == .eaten {
            let energy = NutritionScoreEngine.usable(entry.nutrients.energy) ?? 0
            groups.energy += energy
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
    /// nil without any kcal.
    public static func pattern(_ days: [DayGroups]) -> FoodPattern? {
        let logged = days.filter { $0.energy > 0 }
        let energy = logged.map(\.energy).reduce(0, +)
        guard !logged.isEmpty, energy > 0 else { return nil }
        let count = Double(logged.count)
        func perDay(_ value: KeyPath<DayGroups, Double>) -> Double { logged.map { $0[keyPath: value] }.reduce(0, +) / count }
        let plants = logged.reduce(into: Set<String>()) { $0.formUnion($1.plants) }
        return FoodPattern(loggedDays: logged.count, tellingShare: logged.map(\.tellingEnergy).reduce(0, +) / energy,
                           vegetableGrams: perDay(\.vegetableGrams), fruitGrams: perDay(\.fruitGrams),
                           wholeGrainGrams: perDay(\.wholeGrainGrams), nutLegumeServings: perDay(\.nutLegumeServings),
                           redMeatServings: perDay(\.redMeatServings), differentPlants: Double(plants.count))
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
