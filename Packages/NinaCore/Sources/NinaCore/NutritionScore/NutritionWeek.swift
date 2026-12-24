import Foundation

/// A week's nutrition score: the mean of its final days, only with at least 4 of them, so a week
/// with two scored days doesn't stand for the week. Days without a score never count as 0.
public struct NutritionWeek: Equatable, Sendable {
    /// Final days a week's mean needs.
    public static let minimumDays = 4

    /// The mean of the final days, unrounded; nil with fewer than 4.
    public var value: Double?
    /// Final days in the week ("5 of 7 days scored").
    public var scoredDays: Int
    /// Days of the week looked at (7, or the days so far).
    public var days: Int

    public init(value: Double?, scoredDays: Int, days: Int) {
        self.value = value
        self.scoredDays = scoredDays
        self.days = days
    }

    /// The week of `scores` (one per day of the week; days without one may be left out).
    public init(_ scores: [NutritionScore], days: Int = 7) {
        let final = scores.filter(\.countsInWeek).compactMap(\.value)
        self.scoredDays = final.count
        self.days = max(days, final.count)
        self.value = final.count >= NutritionWeek.minimumDays ? final.reduce(0, +) / Double(final.count) : nil
    }

    /// The number shown, whole.
    public var rounded: Int? { value.map { Int(min(100, max(0, $0)).rounded()) } }

    public var band: NutritionScore.Band? { rounded.map(NutritionScore.Band.init(value:)) }
}
