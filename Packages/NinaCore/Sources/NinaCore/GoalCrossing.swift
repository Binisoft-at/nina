import Foundation

/// Which goals a write just reached (round 7, the watch's one quiet celebration): a log, a glass
/// of water or a confirmed plan that takes protein, fiber or water from below its goal to at or
/// above it. Only goals to *reach* count – energy and the limits (sugar, salt, saturated fat)
/// never do, so going over budget is never "celebrated". Protein and water count whenever they
/// have a goal (the watch shows both as rings); fiber when it is one of the priorities.
public enum GoalCrossing {
    /// The goals to reach, in the order they are named.
    public static let reachGoals: [Nutrient] = [.protein, .fiber, .water]

    /// The reach goals `before` → `after` crossed, in `reachGoals` order. `water` is the day's
    /// water before and after (ml; the diary keeps it apart from food), `targets` the day's
    /// targets, `focus` the priorities (Goals → Shown first).
    public static func crossed(before: NutrientValues, after: NutrientValues, water: (before: Double, after: Double),
                               targets: DailyTargets, focus: [Nutrient]) -> [Nutrient] {
        reachGoals.filter { (nutrient: Nutrient) -> Bool in
            guard counts(nutrient, focus: focus), let goal = targets.target(for: nutrient), goal > 0, goal.isFinite else {
                return false
            }
            let old = nutrient == .water ? water.before : before.value(nutrient)
            let new = nutrient == .water ? water.after : after.value(nutrient)
            return old < goal && new >= goal
        }
    }

    /// Protein and water always (they are rings on the watch), fiber as a priority.
    static func counts(_ nutrient: Nutrient, focus: [Nutrient]) -> Bool {
        switch nutrient {
        case .protein, .water: true
        case .fiber: focus.contains(.fiber)
        default: false
        }
    }

    /// "Protein goal reached", "Protein and water goals reached", "Protein, fiber and water goals
    /// reached"; nil for none.
    public static func message(_ nutrients: [Nutrient]) -> String? {
        let names = nutrients.enumerated().map { $0.offset == 0 ? $0.element.title : $0.element.title.lowercased() }
        guard let last = names.last else { return nil }
        if names.count == 1 { return "\(last) goal reached" }
        let list = names.count == 2 ? names.joined(separator: " and ")
            : names.dropLast().joined(separator: ", ") + " and " + last
        return "\(list) goals reached"
    }
}
