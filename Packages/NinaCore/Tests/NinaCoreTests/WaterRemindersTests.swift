import Foundation
import Testing
@testable import NinaCore

// Water reminders only while behind: the goal spread over 9:00–20:00, a reminder once you are a
// glass behind, at most three a day, two hours apart, none once the goal is reached.

@Suite("Water reminders")
struct WaterRemindersTests {
    func clock(_ hour: Int, _ minute: Int = 0) -> Int { hour * 60 + minute }

    @Test func aMorningWithNothingYet() {
        // 2.4 l over 11 hours: a glass (250 ml) is due at 10:09 → 10:15 on the grid.
        let times = WaterReminders.plan(now: clock(8), logged: 0, goal: 2400, glass: 250)
        #expect(times == [clock(10, 15), clock(12, 15), clock(14, 15)])
    }

    @Test func behindAlreadyWaitsHalfAnHour() {
        // 1 l by 15:00 is behind (1.25 l + a glass): not at once, half an hour from now.
        let times = WaterReminders.plan(now: clock(15), logged: 1000, goal: 2400, glass: 250)
        #expect(times == [clock(15, 30), clock(17, 30), clock(19, 30)])
    }

    @Test func aheadOfThePaceComesLater() {
        let times = WaterReminders.plan(now: clock(10), logged: 2000, goal: 2400, glass: 250)
        #expect(times == [clock(19, 30)])
    }

    @Test func theLastGlassAtTheWindowsEnd() {
        let times = WaterReminders.plan(now: clock(12), logged: 2300, goal: 2400, glass: 250)
        #expect(times == [clock(20)])
    }

    @Test func noneWhenDoneOrWithoutAGoal() {
        #expect(WaterReminders.plan(now: clock(12), logged: 2400, goal: 2400, glass: 250).isEmpty)
        #expect(WaterReminders.plan(now: clock(12), logged: 3000, goal: 2400, glass: 250).isEmpty)
        #expect(WaterReminders.plan(now: clock(12), logged: 0, goal: 0, glass: 250).isEmpty)
        #expect(WaterReminders.plan(now: clock(12), logged: 0, goal: 2400, glass: 0).isEmpty)
    }

    @Test func noneLateInTheEvening() {
        #expect(WaterReminders.plan(now: clock(19, 45), logged: 0, goal: 2400, glass: 250).isEmpty)
        #expect(WaterReminders.plan(now: clock(23), logged: 0, goal: 2400, glass: 250).isEmpty)
    }

    @Test func aDayAheadStartsFromNothing() {
        let times = WaterReminders.plan(now: nil, logged: 0, goal: 2400, glass: 250)
        #expect(times == [clock(10, 15), clock(12, 15), clock(14, 15)])
    }

    @Test func neverBeforeTheWindow() {
        // A tiny glass against a big goal is due almost at once – still not before 9:00.
        let times = WaterReminders.plan(now: clock(6), logged: 0, goal: 5000, glass: 10)
        #expect(times.first == clock(9, 15))
        #expect(times.count == 3)
    }

    @Test func sameAnswerAMinuteLater() {
        let first = WaterReminders.plan(now: clock(15, 1), logged: 1000, goal: 2400, glass: 250)
        let second = WaterReminders.plan(now: clock(15, 2), logged: 1000, goal: 2400, glass: 250)
        #expect(first == second)
    }

    @Test func gridRounding() {
        #expect(WaterReminders.roundedUp(615, to: 15) == 615)
        #expect(WaterReminders.roundedUp(601, to: 15) == 615)
        #expect(WaterReminders.roundedUp(-5, to: 15) == 0)
    }

    @Test func afterAMealMayRing() {
        let meals = [clock(7, 30), clock(12, 30), clock(18, 30)]
        #expect(WaterReminders.isAfterMeal(clock(13), mealMinutes: meals))
        #expect(WaterReminders.isAfterMeal(clock(12, 30), mealMinutes: meals))
        #expect(!WaterReminders.isAfterMeal(clock(15), mealMinutes: meals))
        #expect(!WaterReminders.isAfterMeal(clock(12), mealMinutes: meals))
    }

    @Test func texts() {
        #expect(WaterReminders.body(logged: 1000, goal: 2400) == "1.0 of 2.4 l so far")
        #expect(WaterReminders.bigAmount(glass: 250) == 500)
        #expect(WaterReminders.bigAmount(glass: 3000) == 5000)
    }
}
