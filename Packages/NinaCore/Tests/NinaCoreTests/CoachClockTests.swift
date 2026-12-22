import Foundation
import Testing
@testable import NinaCore

private var clockUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

/// 8 Jan 2030 at hh:mm (UTC).
private func at(_ hour: Int, _ minute: Int = 0, day: String = "2030-01-08") -> Date {
    DayKey(day)!.date(minutes: hour * 60 + minute, calendar: clockUTC)
}

@Suite("Coach clock")
struct CoachClockTests {
    @Test("The diary day's start is a moment: with a 3:00 start, 2:50 waits until 3:00")
    func dayStart() {
        let input = CoachClock.Input(dayStartHour: 3)
        #expect(CoachClock.moments(input).contains(180))
        #expect(CoachClock.nextChange(after: at(2, 50), input, calendar: clockUTC) == at(3))
    }

    @Test("The morning weigh-in cutoff is a moment")
    func cutoff() {
        let plan = CoachPlan(dayTypes: [CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default)],
                             routine: CoachPlan.Routine(morningCutoffMinutes: 11 * 60))
        let input = CoachClock.Input(plan: plan, day: DayKey("2030-01-08")!, meals: MealSlot.defaults, dayStartHour: 0)
        #expect(input.weighInCutoff == 660)
        #expect(CoachClock.nextChange(after: at(10, 40), input, calendar: clockUTC) == at(11))
        // Exactly at the cutoff the next moment is a later one.
        #expect(CoachClock.nextChange(after: at(11), input, calendar: clockUTC) > at(11))
    }

    @Test("Without a plan (or while paused) there is no cutoff and no check time")
    func noPlan() {
        let empty = CoachClock.Input(plan: CoachPlan(), day: DayKey("2030-01-08")!, meals: MealSlot.defaults, dayStartHour: 0)
        #expect(empty.weighInCutoff == nil)
        #expect(empty.checkTimes.isEmpty)
        let paused = CoachPlan(dayTypes: [CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default)],
                               checks: [CoachPlan.Check(id: "d", name: "Vitamin D", timing: .time(6 * 60))],
                               pauses: [CoachPlan.Pause(start: DayKey("2030-01-01")!, end: nil, reason: .holiday)])
        let input = CoachClock.Input(plan: paused, day: DayKey("2030-01-08")!, meals: MealSlot.defaults, dayStartHour: 0)
        #expect(input.weighInCutoff == nil)
        #expect(input.checkTimes.isEmpty)
    }

    @Test("Checks at a time or at a meal add their moments")
    func checks() {
        let plan = CoachPlan(dayTypes: [CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default)],
                             checks: [CoachPlan.Check(id: "d", name: "Vitamin D", timing: .time(6 * 60 + 10)),
                                      CoachPlan.Check(id: "c", name: "Creatine", timing: .meal("lunch")),
                                      CoachPlan.Check(id: "o", name: "Omega-3", timing: .anytime)])
        let input = CoachClock.Input(plan: plan, day: DayKey("2030-01-08")!, meals: MealSlot.defaults, dayStartHour: 0)
        #expect(input.checkTimes.sorted() == [370, 750])
        #expect(CoachClock.nextChange(after: at(6), input, calendar: clockUTC) == at(6, 10))
    }

    @Test("The meal of the hour's edges: 75 minutes before, the time, 76 after, the late window, halfway")
    func meals() {
        let input = CoachClock.Input(meals: [MealSlot(id: "breakfast", name: "Breakfast", emoji: "🥐", minutes: 8 * 60),
                                             MealSlot(id: "lunch", name: "Lunch", emoji: "🥗", minutes: 12 * 60)])
        let moments = CoachClock.moments(input)
        for minute in [405, 480, 556, 720, 721, 600, 601, 645, 796, 960, 961] {
            #expect(moments.contains(minute), "\(minute)")
        }
        // The late evening: 20:00 (lunch + 90 is earlier).
        #expect(moments.contains(20 * 60))
    }

    @Test("Planned food is asked about half an hour before its time")
    func planned() {
        let input = CoachClock.Input(meals: [], plannedTimes: [13 * 60])
        #expect(CoachClock.moments(input).contains(13 * 60 - NextUp.confirmLead))
    }

    @Test("Never more than half an hour")
    func capped() {
        let input = CoachClock.Input(meals: [MealSlot(id: "breakfast", name: "Breakfast", emoji: "🥐", minutes: 8 * 60)])
        // Moments after 13:00: only the late evening at 20:00.
        #expect(CoachClock.nextChange(after: at(13), input, calendar: clockUTC) == at(13, 30))
    }

    @Test("After the last moment of the day it waits for the first one tomorrow")
    func wraps() {
        let input = CoachClock.Input(meals: [MealSlot(id: "breakfast", name: "Breakfast", emoji: "🥐", minutes: 8 * 60)])
        #expect(CoachClock.nextChange(after: at(23, 50), input, calendar: clockUTC) == at(0, day: "2030-01-09"))
    }

    @Test("Moments are sorted, unique and on the clock")
    func normalized() {
        let input = CoachClock.Input(dayStartHour: 0, meals: [MealSlot(id: "breakfast", name: "Breakfast", emoji: "🥐", minutes: 30)])
        let moments = CoachClock.moments(input)
        #expect(moments == moments.sorted())
        #expect(Set(moments).count == moments.count)
        #expect(moments.allSatisfy { (0..<1440).contains($0) })
        // 0:30 − 75 minutes is 23:15 the day before.
        #expect(moments.contains(23 * 60 + 15))
    }
}
