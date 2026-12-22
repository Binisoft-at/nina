import Foundation

extension RingSet {
    /// The day's rings from the diary's own numbers (round 7, the watch's Today page, which reads
    /// its store instead of a snapshot): energy against `budget` (the day's target plus the
    /// activity bonus) with the food still `planned`, protein, then the third ring by the same rule
    /// as `today(_:count:)` – the first priority that is neither energy nor protein and has a goal,
    /// else water. `count` 1…3.
    public static func day(eaten: NutrientValues, water: Double, targets: DailyTargets, budget: Double, planned: Double,
                           focus: [Nutrient], count: Int = maximum) -> RingSet {
        let energy = Ring(nutrient: .energy, value: eaten.energy, goal: max(0, budget), planned: max(0, planned))
        let protein = Ring(nutrient: .protein, value: eaten.protein, goal: max(0, targets.protein))
        let third = thirdRing(eaten: eaten, water: water, targets: targets, focus: focus)
        return RingSet(rings: Array([energy, protein, third].prefix(min(max(count, 1), maximum))))
    }

    /// The first priority that is neither energy nor protein and has a goal, else water – among
    /// the first four priorities, as a snapshot keeps them (`TodaySnapshot.use(focus:progress:)`).
    public static func thirdRing(eaten: NutrientValues, water: Double, targets: DailyTargets, focus: [Nutrient]) -> Ring {
        let waterRing = Ring(nutrient: .water, value: water, goal: max(0, targets.water))
        for nutrient in focus.prefix(4) where nutrient != .energy && nutrient != .protein {
            guard let goal = targets.target(for: nutrient), goal > 0, goal.isFinite else { continue }
            if nutrient == .water { return waterRing }
            return Ring(nutrient: nutrient, value: eaten.value(nutrient), goal: goal)
        }
        return waterRing
    }

    /// The ring of `nutrient`, if the set has one.
    public func ring(_ nutrient: Nutrient) -> Ring? {
        rings.first { $0.nutrient == nutrient }
    }
}
