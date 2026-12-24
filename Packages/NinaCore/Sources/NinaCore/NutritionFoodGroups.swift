import Foundation

/// What the nutrition score's food groups (`FoodPatternBuilder`) know beyond Nina's food
/// categories: which catalog foods are whole grain and how much dry grain a gram of them is, which
/// legumes are dry, and the few foods whose category says the wrong thing for the score (potatoes
/// are vegetables in Nina but not in WHO's 400 g; coconut and chestnuts are "nuts" in Nina but not
/// in AHEI's). A curated list (round 10): the catalog has no whole-grain flag, and white and
/// wholemeal bread share one category. Own foods count as whole grain with the tag "wholegrain"
/// (or "Vollkorn") or a whole-grain word in their name.
public enum NutritionFoodGroups {
    /// Catalog foods with whole grain → g of whole grain (as dry grain) per g of the food: dry
    /// grains and flakes 1.0, cooked grains 0.4 (they take up about 1.5 times their weight in
    /// water), wholemeal bread 0.5, crispbread 0.8, porridge made with water 0.15, mixed cereals less.
    public static let wholeGrain: [String: Double] = [
        // Bread.
        "nina:pumpernickel": 0.5, "nina:roggenvollkornbrot": 0.5, "nina:schwarzbrot": 0.25,
        "usda:18042": 0.5, "usda:18075": 0.5, "usda:18348": 0.5, "usda:18216": 0.8, "usda:28397": 0.25,
        // Cereals and oats.
        "usda:20038": 1.0, "usda:08122": 1.0, "usda:08121": 0.15, "usda:08013": 0.6, "usda:08037": 0.5,
        "usda:08054": 0.4, "usda:43218": 0.5, "usda:42237": 0.9, "usda:43483": 0.9,
        // Grains, dry and cooked.
        "usda:20001": 1.0, "usda:20008": 1.0, "usda:20010": 0.4, "usda:20011": 1.0, "usda:20012": 1.0, "usda:20013": 0.4,
        "usda:20031": 1.0, "usda:20032": 0.4, "usda:20035": 1.0, "usda:20137": 0.4, "usda:20036": 1.0, "usda:20037": 0.4,
        "usda:20080": 1.0, "usda:20088": 1.0, "usda:20089": 0.4, "usda:20124": 1.0, "usda:20125": 0.4, "usda:20132": 1.0,
        "usda:20140": 1.0, "usda:20141": 0.4,
        // Snacks made of whole grain.
        "usda:19034": 0.9, "usda:19807": 0.9, "usda:19051": 0.9,
    ]

    /// Dry legumes in the catalog: a gram counts 2.5 (they soak up water when cooked).
    public static let dryLegumes: Set<String> = [
        "usda:16014", "usda:16027", "usda:16049", "usda:16056", "usda:16069", "usda:16080", "usda:16085", "usda:16108",
        "usda:16144", "usda:16117",
    ]
    /// How much a gram of a dry legume counts.
    public static let dryLegumeFactor = 2.5

    /// Dried fruit in the catalog: a gram counts double (HEI-2020: a quarter cup dried is half a cup).
    public static let driedFruit: Set<String> = [
        "usda:09011", "usda:09032", "usda:09079", "usda:09085", "usda:09087", "usda:09094", "usda:09110", "usda:09178",
        "usda:09259", "usda:09291", "usda:09298",
    ]
    public static let driedFruitFactor = 2.0

    /// White potatoes: a vegetable in Nina, but not in WHO's 400 g of vegetables and fruit (they
    /// still count as a plant).
    public static let potatoes: Set<String> = ["usda:11352", "usda:11365", "usda:11367", "usda:11378", "usda:11674"]

    /// "Nuts & Seeds" that aren't nuts for AHEI: coconut and chestnuts.
    public static let notNuts: Set<String> = ["usda:12101", "usda:12104", "usda:12108", "usda:12115", "usda:12118", "usda:12167"]

    /// Plant protein that isn't a legume (wheat gluten) or isn't a food portion (protein powder).
    public static let notLegumes: Set<String> = ["usda:16122", "usda:48052"]

    /// Portions (AHEI-2010, as Hera counts them): g of a food that make one portion a day.
    public static let nutGrams = 28.0
    public static let legumeGrams = 100.0
    public static let redMeatGrams = 113.0
    public static let processedMeatGrams = 43.0

    /// Words in an own food's name that make it whole grain.
    static let wholeGrainWords = ["vollkorn", "whole wheat", "wholewheat", "wholegrain", "whole grain", "wholemeal", "whole meal",
                                  "brown rice", "naturreis", "haferflocken", "rolled oats", "oatmeal"]
    /// Words for cooked grain (counts 0.4).
    static let cookedWords = ["cooked", "boiled", "gekocht"]
    /// Words for potatoes in an own food's name (Erdäpfel are Austrian).
    static let potatoWords = ["potato", "kartoffel", "erdapfel"]

    /// An own food's tags say whole grain ("wholegrain", "whole grain", "Vollkorn").
    public static func isWholeGrainTag(_ tags: [String]) -> Bool {
        tags.contains { tag in
            let text = SearchText.normalize(tag).replacingOccurrences(of: " ", with: "")
            return text == "wholegrain" || text == "vollkorn" || text == "wholemeal"
        }
    }

    /// g of whole grain (dry) per g of a food; nil when it isn't whole grain. Catalog foods only
    /// by the curated list; own foods (and foods from a barcode or the AI) by their tag or a
    /// whole-grain word in their name, with a factor by category.
    public static func wholeGrainFactor(ref: FoodRef, name: String, category: FoodCategory, isTagged: Bool = false) -> Double? {
        if ref.kind == .catalog { return wholeGrain[ref.rawValue] }
        guard ref.kind != .recipe else { return nil }
        let text = SearchText.normalize(name)
        guard isTagged || wholeGrainWords.contains(where: { text.contains($0) }) else { return nil }
        switch category {
        case .bread: return 0.5
        case .cereals: return 0.9
        case .grains: return cookedWords.contains(where: { text.contains($0) }) ? 0.4 : 1.0
        case .snacks: return 0.7
        default: return 0.5
        }
    }

    /// A white potato (catalog list, or the word in an own food's name).
    static func isPotato(ref: FoodRef, name: String) -> Bool {
        if ref.kind == .catalog { return potatoes.contains(ref.rawValue) }
        let text = SearchText.normalize(name)
        return potatoWords.contains { text.contains($0) } && !text.contains("sweet") && !text.contains("suss")
    }
}
