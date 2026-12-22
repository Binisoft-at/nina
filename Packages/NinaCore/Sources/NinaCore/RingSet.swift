import Foundation

/// The rings every surface draws, outside in: energy, protein, then a third – the first priority
/// that is neither (Goals & Plan → Shown first), else water. One choice for the watch's Today
/// page, the widgets' faces and the iPhone's day band (`ConcentricRings` in Shared/UI/Rings.swift
/// draws them), so they look like one app.
public struct RingSet: Equatable, Sendable {
    /// One ring: a nutrient's value against its goal (energy also with the food still planned).
    public struct Ring: Equatable, Sendable, Identifiable {
        public var nutrient: Nutrient
        public var value: Double
        public var goal: Double
        /// Planned and not eaten yet (energy only; 0 for the others).
        public var planned: Double

        public init(nutrient: Nutrient, value: Double, goal: Double, planned: Double = 0) {
            self.nutrient = nutrient
            self.value = value
            self.goal = goal
            self.planned = planned
        }

        public var id: String { nutrient.rawValue }

        /// Eaten / goal: 0 without a goal, above 1 over it (a ring draws a second lap).
        public var progress: Double { goal > 0 ? max(0, value) / goal : 0 }

        /// Eaten and planned / goal – where a ring's planned beads end; 0 with nothing planned.
        public var plannedProgress: Double { goal > 0 && planned > 0 ? (max(0, value) + planned) / goal : 0 }

        /// A goal is set: without one the ring stays an empty track.
        public var hasGoal: Bool { goal > 0 }
    }

    public var rings: [Ring]

    public init(rings: [Ring]) {
        self.rings = rings
    }

    /// At most this many rings (three read on a watch face; more blur into one).
    public static let maximum = 3

    /// The rings of a day: energy (with what's planned), protein, and the third one – the first
    /// priority that is neither, else water. `count` 1…3.
    public static func today(_ snapshot: TodaySnapshot, count: Int = maximum) -> RingSet {
        let energy = Ring(nutrient: .energy, value: snapshot.energy, goal: snapshot.energyGoal,
                          planned: max(0, snapshot.plannedEnergy ?? 0))
        let protein = Ring(nutrient: .protein, value: snapshot.protein, goal: snapshot.proteinGoal)
        let third = thirdRing(snapshot)
        return RingSet(rings: Array([energy, protein, third].prefix(min(max(count, 1), maximum))))
    }

    /// The first priority that is neither energy nor protein and has a goal, else water.
    public static func thirdRing(_ snapshot: TodaySnapshot) -> Ring {
        let water = Ring(nutrient: .water, value: snapshot.water, goal: snapshot.waterGoal)
        for item in snapshot.focus ?? [] {
            guard let nutrient = Nutrient(rawValue: item.nutrient), nutrient != .energy, nutrient != .protein,
                  item.goal > 0 else { continue }
            if nutrient == .water { return water }
            return Ring(nutrient: nutrient, value: item.value, goal: item.goal)
        }
        return water
    }

    /// "Energy 62 %, Protein 48 %, Water 40 %" for VoiceOver (whole percent; "no goal" without one).
    public var spoken: String {
        rings.map { (ring: Ring) -> String in
            let name = ring.nutrient.title
            guard ring.hasGoal else { return "\(name) no goal" }
            return "\(name) \(Int((ring.progress * 100).rounded())) %"
        }.joined(separator: ", ")
    }
}
