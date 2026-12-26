import Foundation

/// Points per part when every part is judged. Nina's table gives the plan 40 points (energy 14,
/// protein 16, protein per meal 5, training fuel 5) and the food 60. Score version 2 (Nina 1.9.x)
/// made room in the food's 60 for vitamins and minerals (10) and variety (5) by scaling the food
/// parts of version 1 from 60 down to 45 (× 0.75, whole points): fiber 9, sugar 3, saturated fat
/// 5, salt 5, healthy fats 3; vegetables 5, fruit, whole grains, nuts and beans, red meat and plant
/// variety 3 each. The food weights follow Hera's (HEI-2020 / AHEI-2010 based) order of
/// importance; the split itself is a design choice, no medical instrument.
public struct NutritionWeights: Equatable, Sendable {
    /// Points per part (a part missing from the table weighs 0 and is never judged).
    public var points: [NutritionScore.PartID: Double]
    /// The sugar part's weight when free (added) sugar is known: twice the total sugar's, as in
    /// Hera, where total sugar – fruit and milk included – counts half. Nina only knows total sugar.
    public var freeSugar: Double

    public init(points: [NutritionScore.PartID: Double], freeSugar: Double) {
        self.points = points
        self.freeSugar = freeSugar
    }

    /// Nina's weights (nutrition score version 2).
    public static let nina = NutritionWeights(points: [
        .energy: 14, .protein: 16, .proteinMeals: 5, .trainingFuel: 5,
        .fibre: 9, .sugar: 3, .saturatedFat: 5, .sodium: 5, .fatQuality: 3, .micronutrients: 10,
        .vegetables: 5, .fruit: 3, .wholeGrains: 3, .nutsLegumes: 3, .redMeat: 3, .diversity: 3, .variety: 5,
    ], freeSugar: 6)

    /// Version 1's weights (the first 1.9 builds, before vitamins and minerals and variety), kept for the
    /// record and the tests: version 2's food parts are these × 0.75 in whole points.
    public static let version1 = NutritionWeights(points: [
        .energy: 14, .protein: 16, .proteinMeals: 5, .trainingFuel: 5,
        .fibre: 12, .sugar: 4, .saturatedFat: 7, .sodium: 7, .fatQuality: 4,
        .vegetables: 6, .fruit: 4, .wholeGrains: 4, .nutsLegumes: 4, .redMeat: 4, .diversity: 4,
    ], freeSugar: 8)

    public subscript(_ id: NutritionScore.PartID) -> Double { points[id] ?? 0 }

    /// All points (100 for Nina's table).
    public var total: Double { NutritionScore.PartID.allCases.map { self[$0] }.reduce(0, +) }

    /// The points of one group ("Your plan" 40, "Food quality" 35, "This week's foods" 25).
    public func total(_ group: NutritionScore.Group) -> Double {
        group.parts.map { self[$0] }.reduce(0, +)
    }
}
