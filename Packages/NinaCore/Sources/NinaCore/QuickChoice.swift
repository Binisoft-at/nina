import Foundation

/// A quick-add line resolved against the foods: the food it means, the ones offered instead and
/// how much. The preview, Siri and the watch all use it, so they log the same thing.
public struct QuickChoice: Sendable {
    public var food: FoodRecord?
    public var alternatives: [FoodRecord]
    public var amount: QuickAmount?

    public init(food: FoodRecord?, alternatives: [FoodRecord], amount: QuickAmount?) {
        self.food = food
        self.alternatives = alternatives
        self.amount = amount
    }
}

extension FoodSearchIndex {
    /// How far below the best match a food that fits the unit may score and still be taken.
    static let unitFitMargin = 0.5

    /// Every line of a quick add ("2 eggs and a toast, 250 ml milk") with its food and amount. A
    /// line with a joiner that finds nothing is tried again split on it ("2 Semmeln mit Butter");
    /// a calorie-only line ("350 kcal") comes back without a food.
    public func quickChoices(for text: String, usage: [FoodRef: FoodUsage] = [:], now: Date = Date()) -> [(item: QuickItem, choice: QuickChoice)] {
        QuickParser.parse(text).flatMap { item -> [(item: QuickItem, choice: QuickChoice)] in
            let none = QuickChoice(food: nil, alternatives: [], amount: nil)
            guard !item.isEnergyOnly else { return [(item, none)] }
            let choice = quickChoice(for: item, usage: usage, now: now)
            guard choice.food == nil else { return [(item, choice)] }
            let parts = QuickParser.splitOnEveryJoiner(item)
            let retried = parts.map { part in (item: part, choice: quickChoice(for: part, usage: usage, now: now)) }
            return retried.contains { $0.choice.food != nil } ? retried : [(item, choice)]
        }
    }

    /// The food a quick-add line means. The words decide, the unit settles close calls: "a glass
    /// of …" or "250 ml …" takes a drink over a solid food of nearly the same name, "60 g …" a
    /// food that can be weighed over a recipe counted in servings. Meals and recipes found only by
    /// one of their foods never count ("oats" is the oats, not the breakfast with oats in it).
    public func quickChoice(for item: QuickItem, usage: [FoodRef: FoodUsage] = [:], now: Date = Date()) -> QuickChoice {
        let found = scored(item.query, usage: usage, now: now, limit: 10, matchingParts: false)
        guard let top = found.first else { return QuickChoice(food: nil, alternatives: [], amount: nil) }
        var chosen = 0
        if let fitting = Self.fittingUnits(for: item.unit), !fitting.contains(top.record.unit),
           let index = found.firstIndex(where: { fitting.contains($0.record.unit) && $0.score >= top.score - Self.unitFitMargin }) {
            chosen = index
        }
        let food = found[chosen].record
        var others = found.map(\.record)
        others.remove(at: chosen)
        return QuickChoice(food: food, alternatives: Array(others.prefix(4)), amount: QuickParser.amount(for: item, food: food))
    }

    /// The base units a typed unit fits: a volume or a drink container ("glass", "cup", "bottle",
    /// "can") fits drinks; a weight fits foods measured in g or ml, not ones counted in servings.
    static func fittingUnits(for unit: QuickUnit?) -> Set<BaseUnit>? {
        switch unit {
        case .volume?:
            return [.milliliter]
        case .portion(let group, _)? where drinkContainers.contains(group):
            return [.milliliter]
        case .mass?:
            return [.gram, .milliliter]
        default:
            return nil
        }
    }

    /// Portion groups (`QuickParser.portionGroups`) that hold a drink.
    static let drinkContainers: Set<String> = ["glass", "bottle", "can", "cup", "mug"]
}
