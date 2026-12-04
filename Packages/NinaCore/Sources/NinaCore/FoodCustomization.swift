import Foundation

/// Own versions of built-in foods. A copy of a catalog food is made to hold a favourite, tags, a
/// hidden flag or the usual amount – and when the person customizes it (their label's values,
/// portions, a name). Only a customized copy is one of "My Foods"; the others stay built-in foods.
extension FoodRecord {
    /// Whether this own version of `catalog` changes what the food is: its names, brand, category,
    /// unit, portions, barcode or values. Values count as changed beyond what the food editor's
    /// fields round to (`tolerance`), and a value given on one side only counts
    /// too. A favourite, tags, a hidden flag or the usual amount don't make it customized.
    public func isCustomized(from catalog: FoodRecord) -> Bool {
        if name != catalog.name || nameDE != catalog.nameDE || brand != catalog.brand { return true }
        if category != catalog.category || unit != catalog.unit || barcode != catalog.barcode { return true }
        if !Self.sameServings(servings, catalog.servings) { return true }
        return !Self.sameValues(nutrients, catalog.nutrients)
    }

    private static func sameServings(_ lhs: [Serving], _ rhs: [Serving]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { $0.en == $1.en && $0.de == $1.de && abs($0.amount - $1.amount) < 0.005 }
    }

    /// Half of what the editor's field for the nutrient shows: whole kcal, salt (sodium in mg) to
    /// 0.01 g, the rest to 0.01 of its unit.
    private static func tolerance(_ nutrient: Nutrient) -> Double {
        switch nutrient {
        case .energy: return 0.5
        case .sodium: return NutrientValues.sodium(fromSalt: 0.005)
        default: return 0.005
        }
    }

    private static func sameValues(_ lhs: NutrientValues, _ rhs: NutrientValues) -> Bool {
        for nutrient in Nutrient.allCases {
            switch (lhs[nutrient], rhs[nutrient]) {
            case (nil, nil):
                continue
            case let (left?, right?):
                if abs(left - right) > tolerance(nutrient) + 1e-9 { return false }
            default:
                return false
            }
        }
        return true
    }
}
