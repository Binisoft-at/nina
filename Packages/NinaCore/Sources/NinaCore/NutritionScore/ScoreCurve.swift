import Foundation

/// A straight line through anchor points, flat outside the ends: how a measured value turns into
/// a part's quality (0–100). The anchors are the published lines (HEI-2020, AHEI-2010, WHO, EFSA)
/// and match Hera's `NutritionEngine` exactly, so both apps read a day the same way.
public struct ScoreCurve: Equatable, Sendable {
    public struct Anchor: Equatable, Sendable {
        public var x: Double
        public var y: Double

        public init(_ x: Double, _ y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// Sorted by x.
    public var anchors: [Anchor]

    public init(_ anchors: [Anchor]) {
        self.anchors = anchors.sorted { $0.x < $1.x }
    }

    public init(_ points: (Double, Double)...) {
        self.init(points.map { Anchor($0.0, $0.1) })
    }

    /// The quality at `x`, clamped to the first and last anchor's value; 0 for a value that
    /// isn't a number.
    public func callAsFunction(_ x: Double) -> Double {
        guard x.isFinite, let first = anchors.first, let last = anchors.last else { return 0 }
        if x <= first.x { return first.y }
        if x >= last.x { return last.y }
        for (a, b) in zip(anchors, anchors.dropFirst()) where x <= b.x {
            guard b.x > a.x else { return b.y }
            return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
        }
        return last.y
    }

    // MARK: The parts' curves

    /// Energy: kcal off the target. All points within the day band (Adherence's ±10 %, at least
    /// ±150 kcal), none from 40 % off (at least twice the band, for very small targets). Symmetric.
    public static func energy(target: Double) -> ScoreCurve {
        let band = energyBand(target: target)
        return ScoreCurve((band, 100), (max(0.40 * max(0, target), 2 * band), 0))
    }

    /// Adherence's band: max(10 % of the target, 150 kcal).
    public static func energyBand(target: Double) -> Double { max(0.10 * max(0, target), 150) }

    /// Protein eaten ÷ the target (Hera's own-target curve): half the target gives 50, 90 % gives
    /// 90 (Adherence's "reached"), the target 100; more costs nothing.
    public static let protein = ScoreCurve((0.25, 0), (0.5, 50), (1, 100))

    /// Carbs eaten ÷ the training day's carbs target: none at half, all from 90 % (Nina's own
    /// line, after ACSM/AND/DC 2016's "fuel for the work required").
    public static let trainingFuel = ScoreCurve((0.5, 0), (0.9, 100))

    /// Fiber, g per 1,000 kcal (HEI-style density; 12.5 g is WHO/EFSA's 25 g at 2,000 kcal).
    public static let fibre = ScoreCurve((3, 0), (12.5, 100))

    /// Total sugar, % of the energy: 18 % (the EU label reference, fruit and milk included) is
    /// fine, 36 % gives nothing.
    public static let totalSugar = ScoreCurve((18, 100), (36, 0))

    /// Free (added) sugar, % of the energy (WHO 2015/2023: under 10 %, better under 5 %; zero
    /// points at HEI-2020's 26 %). Kept for parity with Hera; Nina only knows total sugar.
    public static let freeSugar = ScoreCurve((5, 100), (10, 75), (26, 0))

    /// Saturated fat, % of the energy (HEI-2020: all points to 8 %, none from 16 %).
    public static let saturatedFat = ScoreCurve((8, 100), (16, 0))

    /// Sodium, mg per 1,000 kcal after the training allowance (HEI-2020: 1.1 g, 2.0 g).
    public static let sodium = ScoreCurve((1_100, 100), (2_000, 0))

    /// Unsaturated ÷ saturated fat (HEI-2020's fatty acid ratio: 1.2 nothing, 2.5 all).
    public static let fatQuality = ScoreCurve((1.2, 0), (2.5, 100))

    /// Vegetables, g a day (WHO's 400 g of vegetables and fruit, split 240 to 160).
    public static let vegetables = ScoreCurve((0, 0), (240, 100))

    /// Fruit, g a day.
    public static let fruit = ScoreCurve((0, 0), (160, 100))

    /// Whole grains, g a day (AHEI-2010: 75 g for women, 90 g for men and without a sex).
    public static func wholeGrains(goal: Double) -> ScoreCurve { ScoreCurve((0, 0), (max(1, goal), 100)) }

    /// Nuts and legumes, portions a day (AHEI-2010: one).
    public static let nutsLegumes = ScoreCurve((0, 0), (1, 100))

    /// Red and processed meat, portions a day (AHEI-2010: none gives all points, 1.5 none).
    public static let redMeat = ScoreCurve((0, 100), (1.5, 0))

    /// Different plants in 7 days (the "30 plants a week" idea of the American Gut Project).
    public static let diversity = ScoreCurve((5, 0), (30, 100))

    /// A vitamin or mineral, eaten ÷ its reference (Nina's own, score version 2): gentle near the
    /// top – 70 % gives 85 (EFSA's average requirement is about 80 % of the reference intake, so
    /// most people are covered there), the reference all points, more adds nothing (capped).
    public static let micronutrient = ScoreCurve((0, 0), (0.7, 85), (1, 100))

    /// Food groups of a day (FAO's Minimum Dietary Diversity: 5 groups is a varied day): one
    /// group gives nothing, five all points.
    public static let foodGroups = ScoreCurve((1, 0), (FoodPattern.fullGroups, 100))

    /// Different foods in 7 days: 5 give nothing, 20 all points (Nina's own line).
    public static let differentFoods = ScoreCurve((5, 0), (FoodPattern.fullFoods, 100))
}
