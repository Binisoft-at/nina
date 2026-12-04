import Foundation

// The Mac menu bar item, round 6: its icon is a small ring that fills as the day's calories are
// eaten (the same sum as Today's ring), and its menu lists "Today's Checks" – the daily checks of
// the plan due today, each one a click away from done (and back).

extension NinaMenuBarSummary {
    /// How many steps the ring image has: drawn once per step, not on every calorie.
    public static let ringSteps = 48

    /// The share of the day's calories eaten, 0…1 (full once the target is reached or passed);
    /// 0 without a calorie target.
    public var ringFraction: Double {
        guard hasEnergyTarget else { return 0 }
        let eaten = energyTarget - energyLeft
        guard eaten.isFinite, eaten > 0 else { return 0 }
        return min(1, eaten / energyTarget)
    }

    /// `ringFraction` rounded to one of `ringSteps` steps (0 = an empty ring, `ringSteps` = full).
    /// A ring that isn't quite full doesn't round up to full.
    public var ringStep: Int {
        let fraction = ringFraction
        if fraction >= 1 { return Self.ringSteps }
        return min(Self.ringSteps - 1, Int((fraction * Double(Self.ringSteps)).rounded()))
    }
}

/// One line of the menu bar's "Today's Checks": a daily check of the plan due today.
public struct NinaMenuBarCheck: Equatable, Sendable, Identifiable {
    public enum State: String, Sendable {
        case open, done, skipped
    }

    /// The check's id in the plan.
    public let id: String
    /// "💊 Creatine · 3–5 g" – the emoji (if any), the name and the dose (if any).
    public let title: String
    public let state: State

    public init(id: String, title: String, state: State) {
        self.id = id
        self.title = title
        self.state = state
    }
}

public enum NinaMenuBarChecks {
    /// Today's daily checks in the order Today's checks show them (meal-timed by the meal's time,
    /// then clock times, then anytime), done and skipped ones too, so a click can open one again.
    /// None without a set-up plan, while coaching is paused, or before the plan's first day.
    public static func items(plan: CoachPlan, day: DayKey, dayTypeMarks: [String: String], states: [String: CheckState],
                             mealSlots: [MealSlot], calendar: Calendar = .current) -> [NinaMenuBarCheck] {
        guard plan.isSetUp, !plan.isPaused(on: day) else { return [] }
        if let setUp = BodySchedule.setUpDay(of: plan, calendar: calendar), day < setUp { return [] }
        let typeID = plan.dayType(on: day, marks: dayTypeMarks, calendar: calendar)?.id
        let due = plan.checks.enumerated().filter { _, check in
            check.isDue(on: day, dayTypeID: typeID, calendar: calendar) || states[check.id] != nil
        }
        let sorted = due.sorted { lhs, rhs in
            let left = CoachBoard.timingOrder(lhs.element.timing, mealSlots)
            let right = CoachBoard.timingOrder(rhs.element.timing, mealSlots)
            if left.group != right.group { return left.group < right.group }
            if left.minutes != right.minutes { return left.minutes < right.minutes }
            return lhs.offset < rhs.offset
        }
        return sorted.map { _, check in
            let strip = CoachBoard.item(check: check, state: states[check.id])
            let emoji = check.emoji.trimmingCharacters(in: .whitespaces)
            let title = emoji.isEmpty ? strip.title : "\(emoji) \(strip.title)"
            let state: NinaMenuBarCheck.State
            switch states[check.id] {
            case .done?: state = .done
            case .skipped?: state = .skipped
            case nil: state = .open
            }
            return NinaMenuBarCheck(id: check.id, title: title, state: state)
        }
    }

    /// Under the checks when every one is done or skipped: "All done today"; nil while one is open.
    public static func allDoneText(_ items: [NinaMenuBarCheck]) -> String? {
        guard !items.isEmpty, !items.contains(where: { $0.state == .open }) else { return nil }
        return "All done today"
    }
}
