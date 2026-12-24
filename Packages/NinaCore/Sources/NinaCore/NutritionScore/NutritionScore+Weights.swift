import Foundation

/// Points per part when every part is judged. Nina's table gives the plan 40 points (energy 14,
/// protein 16, protein per meal 5, training fuel 5) and the food 60 (fiber 12, sugar 4, saturated
/// fat 7, salt 7, healthy fats 4; vegetables 6, fruit, whole grains, nuts and beans, red meat and
/// plant variety 4 each). The food weights follow Hera's (HEI-2020 / AHEI-2010 based) order of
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

    /// Nina's weights (nutrition score version 1).
    public static let nina = NutritionWeights(points: [
        .energy: 14, .protein: 16, .proteinMeals: 5, .trainingFuel: 5,
        .fibre: 12, .sugar: 4, .saturatedFat: 7, .sodium: 7, .fatQuality: 4,
        .vegetables: 6, .fruit: 4, .wholeGrains: 4, .nutsLegumes: 4, .redMeat: 4, .diversity: 4,
    ], freeSugar: 8)

    public subscript(_ id: NutritionScore.PartID) -> Double { points[id] ?? 0 }

    /// All points (100 for Nina's table).
    public var total: Double { NutritionScore.PartID.allCases.map { self[$0] }.reduce(0, +) }

    /// The points of one group ("Your plan" 40, "Food quality" 34, "This week's foods" 26).
    public func total(_ group: NutritionScore.Group) -> Double {
        group.parts.map { self[$0] }.reduce(0, +)
    }
}
