import Foundation
import Testing
@testable import NinaCore

// One ring language: energy, protein, then the first other priority or water. Made-up numbers.

@Suite("Ring set")
struct RingSetTests {
    func snapshot(focus: [TodaySnapshot.FocusItem]? = nil, planned: Double? = nil) -> TodaySnapshot {
        var snapshot = TodaySnapshot(day: "2030-05-14", energy: 1300, energyGoal: 2000, protein: 70, proteinGoal: 140, carbs: 150,
                                     carbsGoal: 250, fat: 40, fatGoal: 70, water: 1000, waterGoal: 2500)
        snapshot.focus = focus
        snapshot.plannedEnergy = planned
        return snapshot
    }

    @Test func energyProteinThenWater() {
        let set = RingSet.today(snapshot())
        #expect(set.rings.map(\.nutrient) == [.energy, .protein, .water])
        #expect(set.rings[0].progress == 0.65)
        #expect(set.rings[1].progress == 0.5)
        #expect(set.rings[2].progress == 0.4)
        #expect(set.spoken == "Energy 65 %, Protein 50 %, Water 40 %")
    }

    @Test func theThirdIsTheFirstOtherPriority() {
        let focus = [TodaySnapshot.FocusItem(nutrient: .protein, value: 70, goal: 140),
                     TodaySnapshot.FocusItem(nutrient: .fiber, value: 12, goal: 30),
                     TodaySnapshot.FocusItem(nutrient: .sugar, value: 20, goal: 50)]
        let set = RingSet.today(snapshot(focus: focus))
        #expect(set.rings.map(\.nutrient) == [.energy, .protein, .fiber])
        #expect(set.rings[2].progress == 0.4)
        // A priority without a goal is passed over; water as a priority is the water ring.
        let noGoal = [TodaySnapshot.FocusItem(nutrient: .fiber, value: 12, goal: 0),
                      TodaySnapshot.FocusItem(nutrient: .water, value: 1000, goal: 2500)]
        #expect(RingSet.today(snapshot(focus: noGoal)).rings[2].nutrient == .water)
    }

    @Test func plannedEnergyShowsAsBeads() {
        let set = RingSet.today(snapshot(planned: 500))
        #expect(set.rings[0].plannedProgress == 0.9)
        #expect(set.rings[1].plannedProgress == 0)
        #expect(RingSet.today(snapshot()).rings[0].plannedProgress == 0)
    }

    @Test func fewerRingsAndNoGoals() {
        #expect(RingSet.today(snapshot(), count: 1).rings.map(\.nutrient) == [.energy])
        #expect(RingSet.today(snapshot(), count: 0).rings.count == 1)
        #expect(RingSet.today(snapshot(), count: 9).rings.count == 3)
        var empty = snapshot()
        empty.energyGoal = 0
        let set = RingSet.today(empty)
        #expect(set.rings[0].progress == 0)
        #expect(!set.rings[0].hasGoal)
        #expect(set.spoken.hasPrefix("Energy no goal"))
    }

    @Test func overTheGoalIsASecondLap() {
        var over = snapshot()
        over.energy = 2400
        #expect(RingSet.today(over).rings[0].progress == 1.2)
    }
}
