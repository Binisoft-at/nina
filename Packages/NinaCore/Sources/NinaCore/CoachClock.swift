import Foundation

/// When Today's time-bound parts can next change – the morning weigh-in until the plan's cutoff,
/// the meal of the hour (`MealSlot.suggested`), `NextUp`'s late evening and due planned food, a
/// check's time, the diary day's start – so the app wakes once at that moment instead of every
/// few minutes (`AppModel.clockTick`). Whatever the moments can't see (water's pace across the
/// day) is never more than `maximumWait` late. Plain values in, a date out; tested on fixtures.
public enum CoachClock {
    /// The longest wait between two looks, whatever the moments say.
    public static let maximumWait: TimeInterval = 30 * 60

    /// Everything the moments depend on.
    public struct Input: Equatable, Sendable {
        /// The hour the diary day starts (0…12): a new day there.
        public var dayStartHour: Int
        public var meals: [MealSlot]
        /// The plan's morning weigh-in cutoff (minutes after midnight); nil without a set-up plan.
        public var weighInCutoff: Int?
        /// The daily checks' times (minutes after midnight): a check's own time or its meal's.
        public var checkTimes: [Int]
        /// Planned food's times (minutes after midnight): `NextUp` asks about each one
        /// `NextUp.confirmLead` minutes before it.
        public var plannedTimes: [Int]

        public init(dayStartHour: Int = 0, meals: [MealSlot] = MealSlot.defaults, weighInCutoff: Int? = nil,
                    checkTimes: [Int] = [], plannedTimes: [Int] = []) {
            self.dayStartHour = dayStartHour
            self.meals = meals
            self.weighInCutoff = weighInCutoff
            self.checkTimes = checkTimes
            self.plannedTimes = plannedTimes
        }

        /// From the plan: the morning cutoff and the checks' times while it is set up (none
        /// without a plan or while coaching is paused on `day`).
        public init(plan: CoachPlan, day: DayKey, meals: [MealSlot], dayStartHour: Int, plannedTimes: [Int] = []) {
            var cutoff: Int? = nil
            var checks: [Int] = []
            if plan.isSetUp, !plan.isPaused(on: day) {
                cutoff = plan.routine.morningCutoffMinutes
                let slots = meals.isEmpty ? MealSlot.defaults : meals
                checks = plan.checks.compactMap { (check: CoachPlan.Check) -> Int? in
                    switch check.timing {
                    case .anytime: return nil
                    case .time(let minutes): return minutes
                    case .meal(let id): return slots.first { $0.id == id }?.minutes
                    }
                }
            }
            self.init(dayStartHour: dayStartHour, meals: meals, weighInCutoff: cutoff, checkTimes: checks,
                      plannedTimes: plannedTimes)
        }
    }

    /// The minutes of the day (0..<1440) at which something can change, sorted, without repeats.
    public static func moments(_ input: Input) -> [Int] {
        var result: [Int] = [DayKey.clampedStartHour(input.dayStartHour) * 60]
        if let cutoff = input.weighInCutoff { result.append(cutoff) }
        result += input.checkTimes
        result += input.plannedTimes.map { $0 - NextUp.confirmLead }
        result += mealMoments(input.meals.isEmpty ? MealSlot.defaults : input.meals)
        let normalized = result.map { (($0 % 1440) + 1440) % 1440 }
        return Array(Set(normalized)).sorted()
    }

    /// The meal of the hour moves on at a meal's 75-minute window (both edges), its time, the end
    /// of its late window and halfway between two main meals; the late evening starts at 20:00 or
    /// 90 minutes after the last main meal.
    static func mealMoments(_ meals: [MealSlot]) -> [Int] {
        var result: [Int] = []
        for slot in meals {
            let time = slot.minutes
            result += [time - 75, time, time + 76, time + MealSlot.lateWindow, time + MealSlot.lateWindow + 1]
        }
        let mains = meals.filter { $0.id != MealSlot.snack.id }.map(\.minutes).sorted()
        for (earlier, later) in zip(mains, mains.dropFirst()) {
            let middle = (earlier + later) / 2
            result += [middle, middle + 1]
        }
        let lastMain = mains.last ?? 18 * 60 + 30
        result.append(max(NextUp.lateEveningEarliest, lastMain + 90))
        return result
    }

    /// The next moment strictly after `now` (later today, else the first one tomorrow), at most
    /// `maximumWait` away.
    public static func nextChange(after now: Date, _ input: Input, calendar: Calendar = .current) -> Date {
        let all = moments(input)
        let current = ClockTime.minutes(of: now, calendar: calendar)
        let date = DayKey(date: now, calendar: calendar)
        let next: Date
        if let later = all.first(where: { $0 > current }) {
            next = date.date(minutes: later, calendar: calendar)
        } else {
            next = date.date(minutes: (all.first ?? 0) + 1440, calendar: calendar)
        }
        let latest = now.addingTimeInterval(maximumWait)
        // A clock that skipped forward can't make the wait negative.
        guard next > now else { return latest }
        return min(next, latest)
    }
}
