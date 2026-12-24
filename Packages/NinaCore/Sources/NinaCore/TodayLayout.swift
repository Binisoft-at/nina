import Foundation

// Round 10 ("Today: lean layout"): the order of Today's parts. The summary card, the one compact
// coach card, then the meals at once; what answers or explains the day – a workout from Apple
// Health, the "didn't stick" card, "Set your goal", Your day – comes after them, and the day's
// footer (water and the day tools) closes the list. Check-ins, phases and the plan aren't cards on
// Today any more: the coach card's hint line leads to them (Progress → Body has them all).

/// Which parts Today shows, in order.
public enum TodayLayout {
    public enum Part: String, CaseIterable, Sendable, Identifiable {
        /// The week strip and the summary card (`TodayHero`).
        case summary
        /// The compact coach card.
        case coach
        /// Today with nothing logged where there is no log field: Nina's first-meal invitation or the tip.
        case firstMeal
        /// The meal cards (or an empty past day's one card).
        case meals
        /// A workout from Apple Health to answer.
        case workout
        /// A check-in change another device's plan save replaced (it shows only then).
        case sync
        /// "Set your goal" without a plan.
        case goal
        /// The evening's "Your day" card (it decides itself when it shows).
        case yourDay
        /// Water and the day tools.
        case footer

        public var id: String { rawValue }
    }

    public struct Input: Equatable, Sendable {
        /// The iPad and Mac day column: the day's own parts on the left, the meals on the right.
        public var isTwoColumn: Bool
        public var showsCoach: Bool
        public var showsGoalCard: Bool
        public var showsWorkout: Bool
        /// Today, nothing logged, and no log field at the bottom to invite.
        public var invitesFirstMeal: Bool

        public init(isTwoColumn: Bool = false, showsCoach: Bool = false, showsGoalCard: Bool = false,
                    showsWorkout: Bool = false, invitesFirstMeal: Bool = false) {
            self.isTwoColumn = isTwoColumn
            self.showsCoach = showsCoach
            self.showsGoalCard = showsGoalCard
            self.showsWorkout = showsWorkout
            self.invitesFirstMeal = invitesFirstMeal
        }
    }

    /// The list's parts: one column – everything; two columns – only the meals' side.
    public static func list(_ input: Input) -> [Part] {
        var parts: [Part] = []
        if !input.isTwoColumn {
            parts.append(.summary)
            if input.showsCoach { parts.append(.coach) }
        }
        if input.invitesFirstMeal { parts.append(.firstMeal) }
        parts.append(.meals)
        guard !input.isTwoColumn else { return parts }
        return parts + after(input) + [.footer]
    }

    /// The day column of two columns (the summary card, the coach card, then what follows the
    /// meals in one column, then water and the day tools); empty in one column.
    public static func dayColumn(_ input: Input) -> [Part] {
        guard input.isTwoColumn else { return [] }
        var parts: [Part] = [.summary]
        if input.showsCoach { parts.append(.coach) }
        return parts + after(input) + [.footer]
    }

    /// What follows the meals.
    static func after(_ input: Input) -> [Part] {
        var parts: [Part] = []
        if input.showsWorkout { parts.append(.workout) }
        parts.append(.sync)
        if input.showsGoalCard { parts.append(.goal) }
        parts.append(.yourDay)
        return parts
    }
}
