import Foundation

/// The food groups of 7 days (the scored day and the 6 before it; today: the 7 days before),
/// as daily averages over the days that count: one steak is not a pattern. Hera's `FoodPattern`
/// with the share of the energy behind it, because Nina knows which entries tell a food group.
public struct FoodPattern: Equatable, Sendable {
    /// Fewer logged days and the food groups aren't judged.
    public static let minimumDays = 3
    /// Under this share of the days' kcal from entries with a food group and a weight, the
    /// groups aren't judged: the rest could be anything.
    public static let minimumTellingShare = 0.6

    /// Days behind the averages (logged, not marked incomplete).
    public var loggedDays: Int
    /// 0…1: kcal of the entries with a telling food group and a known weight ÷ all kcal.
    public var tellingShare: Double
    /// g a day.
    public var vegetableGrams: Double
    public var fruitGrams: Double
    /// Whole grain in g a day, as dry grain (cooked rice counts 0.4, wholemeal bread 0.5).
    public var wholeGrainGrams: Double
    /// Portions a day: nuts 28 g, legumes 100 g (cooked or canned; dry ones ×2.5).
    public var nutLegumeServings: Double
    /// Portions a day: red meat 113 g, sausages and cold cuts 43 g.
    public var redMeatServings: Double
    /// Different plants within the days (not per day).
    public var differentPlants: Double

    public init(loggedDays: Int, tellingShare: Double, vegetableGrams: Double = 0, fruitGrams: Double = 0,
                wholeGrainGrams: Double = 0, nutLegumeServings: Double = 0, redMeatServings: Double = 0,
                differentPlants: Double = 0) {
        self.loggedDays = max(0, loggedDays)
        self.tellingShare = tellingShare.isFinite ? min(1, max(0, tellingShare)) : 0
        self.vegetableGrams = Self.clean(vegetableGrams)
        self.fruitGrams = Self.clean(fruitGrams)
        self.wholeGrainGrams = Self.clean(wholeGrainGrams)
        self.nutLegumeServings = Self.clean(nutLegumeServings)
        self.redMeatServings = Self.clean(redMeatServings)
        self.differentPlants = Self.clean(differentPlants)
    }

    private static func clean(_ value: Double) -> Double { value.isFinite ? max(0, value) : 0 }

    /// Enough days logged.
    public var hasEnoughDays: Bool { loggedDays >= Self.minimumDays }

    /// Enough of the energy tells its food group.
    public var tellsEnough: Bool { tellingShare + 1e-9 >= Self.minimumTellingShare }

    /// The food groups can be judged.
    public var isUsable: Bool { hasEnoughDays && tellsEnough }
}
