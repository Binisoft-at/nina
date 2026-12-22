import Foundation
import Testing
@testable import NinaCore

// The watch's rings from the diary's own numbers: the same rule as a snapshot's. Made-up numbers.

@Suite("Ring set from the day's numbers")
struct RingSetDayTests {
    let targets = DailyTargets(energy: 2_000, protein: 140, carbs: 250, fat: 70, fiber: 30, sugarMax: 50, water: 2_500)
    let eaten = NutrientValues([.energy: 1_300, .protein: 70, .carbs: 150, .fat: 40, .fiber: 12])

    @Test func energyWithTheBonusAndThePlanned() {
        let set = RingSet.day(eaten: eaten, water: 1_000, targets: targets, budget: 2_600, planned: 520, focus: [.protein])
        #expect(set.rings.map(\.nutrient) == [.energy, .protein, .water])
        #expect(set.rings[0].progress == 0.5)
        #expect(set.rings[0].plannedProgress == 0.7)
        #expect(set.rings[1].progress == 0.5)
        #expect(set.rings[2].progress == 0.4)
        #expect(set.ring(.water)?.value == 1_000)
        #expect(set.ring(.fiber) == nil)
    }

    @Test func theThirdFollowsThePrioritiesLikeASnapshot() {
        let set = RingSet.day(eaten: eaten, water: 1_000, targets: targets, budget: 2_000, planned: 0, focus: [.protein, .carbs, .fat])
        #expect(set.rings.map(\.nutrient) == [.energy, .protein, .carbs])
        #expect(set.rings[2].progress == 0.6)
        // The same as a snapshot with those priorities.
        var snapshot = TodaySnapshot(day: "2030-05-14", energy: 1_300, energyGoal: 2_000, protein: 70, proteinGoal: 140, carbs: 150,
                                     carbsGoal: 250, fat: 40, fatGoal: 70, water: 1_000, waterGoal: 2_500)
        snapshot.focus = [TodaySnapshot.FocusItem(nutrient: .protein, value: 70, goal: 140),
                          TodaySnapshot.FocusItem(nutrient: .carbs, value: 150, goal: 250)]
        #expect(RingSet.today(snapshot).rings.map(\.nutrient) == set.rings.map(\.nutrient))
        // Water as a priority is the water ring; only the first four priorities count.
        #expect(RingSet.day(eaten: eaten, water: 0, targets: targets, budget: 2_000, planned: 0,
                            focus: [.energy, .water, .fiber]).rings[2].nutrient == .water)
        #expect(RingSet.day(eaten: eaten, water: 0, targets: targets, budget: 2_000, planned: 0,
                            focus: [.energy, .protein, .energy, .protein, .fiber]).rings[2].nutrient == .water)
    }

    @Test func fewerRings() {
        #expect(RingSet.day(eaten: eaten, water: 0, targets: targets, budget: 2_000, planned: 0, focus: [], count: 2).rings.count == 2)
        #expect(RingSet.day(eaten: eaten, water: 0, targets: targets, budget: 2_000, planned: 0, focus: [], count: 0).rings.count == 1)
        let none = RingSet.day(eaten: eaten, water: 0, targets: targets, budget: -5, planned: -10, focus: [])
        #expect(!none.rings[0].hasGoal)
        #expect(none.rings[0].plannedProgress == 0)
    }
}
