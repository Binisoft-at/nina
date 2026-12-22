import Foundation
import Testing
@testable import NinaCore

@Suite("Goals a write just reached")
struct GoalCrossingTests {
    let targets = DailyTargets(energy: 2_000, protein: 120, carbs: 220, fat: 70, fiber: 30, sugarMax: 50, water: 2_000)
    let focus: [Nutrient] = [.protein, .carbs, .fat]

    func values(_ pairs: [Nutrient: Double]) -> NutrientValues { NutrientValues(pairs) }

    @Test func proteinCrossingCounts() {
        let crossed = GoalCrossing.crossed(before: values([.protein: 110]), after: values([.protein: 125]),
                                           water: (0, 0), targets: targets, focus: focus)
        #expect(crossed == [.protein])
        // Exactly on the goal counts too.
        #expect(GoalCrossing.crossed(before: values([.protein: 100]), after: values([.protein: 120]), water: (0, 0),
                                     targets: targets, focus: focus) == [.protein])
    }

    @Test func alreadyReachedOrStillBelowDoesNot() {
        #expect(GoalCrossing.crossed(before: values([.protein: 121]), after: values([.protein: 150]), water: (0, 0),
                                     targets: targets, focus: focus).isEmpty)
        #expect(GoalCrossing.crossed(before: values([.protein: 50]), after: values([.protein: 119]), water: (0, 0),
                                     targets: targets, focus: focus).isEmpty)
        // An Undo that takes it back below is no crossing either.
        #expect(GoalCrossing.crossed(before: values([.protein: 125]), after: values([.protein: 110]), water: (0, 0),
                                     targets: targets, focus: focus).isEmpty)
    }

    @Test func energyAndLimitsAreNeverCelebrated() {
        let before = values([.energy: 1_900, .sugar: 40, .carbs: 200])
        let after = values([.energy: 2_300, .sugar: 60, .carbs: 260])
        #expect(GoalCrossing.crossed(before: before, after: after, water: (0, 0), targets: targets,
                                     focus: [.energy, .sugar, .carbs]).isEmpty)
    }

    @Test func fiberOnlyAsAPriority() {
        let before = values([.fiber: 25]), after = values([.fiber: 32])
        #expect(GoalCrossing.crossed(before: before, after: after, water: (0, 0), targets: targets, focus: focus).isEmpty)
        #expect(GoalCrossing.crossed(before: before, after: after, water: (0, 0), targets: targets,
                                     focus: [.protein, .fiber]) == [.fiber])
    }

    @Test func waterCountsFromItsOwnTotals() {
        #expect(GoalCrossing.crossed(before: .zero, after: .zero, water: (1_800, 2_050), targets: targets,
                                     focus: focus) == [.water])
        var noWaterGoal = targets
        noWaterGoal.water = 0
        #expect(GoalCrossing.crossed(before: .zero, after: .zero, water: (1_800, 2_050), targets: noWaterGoal,
                                     focus: focus).isEmpty)
    }

    @Test func severalAtOnceInOrder() {
        let crossed = GoalCrossing.crossed(before: values([.protein: 100, .fiber: 20]), after: values([.protein: 130, .fiber: 31]),
                                           water: (1_000, 2_500), targets: targets, focus: [.fiber, .protein])
        #expect(crossed == [.protein, .fiber, .water])
    }

    @Test func messages() {
        #expect(GoalCrossing.message([]) == nil)
        #expect(GoalCrossing.message([.protein]) == "Protein goal reached")
        #expect(GoalCrossing.message([.protein, .water]) == "Protein and water goals reached")
        #expect(GoalCrossing.message([.protein, .fiber, .water]) == "Protein, fiber and water goals reached")
    }
}
