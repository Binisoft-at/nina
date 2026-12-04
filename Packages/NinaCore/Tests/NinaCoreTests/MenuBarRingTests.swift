import Foundation
import Testing
@testable import NinaCore

/// The Mac menu bar item of round 6: the ring that fills as the day's calories are eaten, and
/// "Today's Checks" in its menu. A made-up plan set up on Thu 3 Jan 2030 (Gym Mon/Wed/Fri, Tennis
/// twice a week, Rest otherwise).
@Suite("Menu bar ring and checks")
struct MenuBarRingTests {
    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    static func day(_ raw: String) -> DayKey { DayKey(raw)! }

    static func summary(eaten: Double, target: Double) -> NinaMenuBarSummary {
        let day = Self.day("2030-01-14")
        let entry = EntryFacts(day: day, meal: "lunch", status: .eaten, nutrients: NutrientValues([.energy: eaten]),
                               name: "Made-up meal", time: Date(timeIntervalSince1970: 1_900_000_000))
        let totals = DayTotals(day: day, entries: eaten > 0 ? [entry] : [], water: 0)
        let targets = DailyTargets(energy: target, protein: 120, carbs: 250, fat: 70, water: 2000)
        return NinaMenuBarSummary(progress: DayProgress(totals: totals, targets: targets, activityBonus: 0))
    }

    static func plan(pauses: [CoachPlan.Pause] = []) -> CoachPlan {
        let start = day("2030-01-03")
        let gain = CoachPlan.Phase(id: "1", name: "Lean gain", goal: .gain, start: start, end: day("2030-03-28"), endApprox: true,
                                   rateMin: 0.1, rateMax: 0.2, startedAt: start.date(minutes: 8 * 60, calendar: utc), status: .active)
        let types = [
            CoachPlan.DayType(id: "gym", name: "Gym", emoji: "🏋️", schedule: .fixed, weekdays: Weekdays([1, 3, 5])),
            CoachPlan.DayType(id: "tennis", name: "Tennis", schedule: .flexible, perWeek: 2),
            CoachPlan.DayType(id: "rest", name: "Rest", emoji: "🛋️", schedule: .default),
        ]
        let checks = [
            CoachPlan.Check(id: "omega", name: "Omega-3", emoji: "🐟", timing: .anytime),
            CoachPlan.Check(id: "vitd", name: "Vitamin D", dose: "1000 IU", timing: .time(6 * 60)),
            CoachPlan.Check(id: "creatine", name: "Creatine", emoji: "💊", dose: "3–5 g", timing: .meal("breakfast")),
            CoachPlan.Check(id: "magnesium", name: "Magnesium", emoji: "🌙", timing: .meal("dinner")),
            CoachPlan.Check(id: "electrolytes", name: "Electrolytes", emoji: "🧂", days: .dayTypes(["tennis"])),
        ]
        return CoachPlan(dayTypes: types, phases: [gain], checks: checks, pauses: pauses)
    }

    static func checks(_ plan: CoachPlan = plan(), on raw: String = "2030-01-14", marks: [String: String] = [:],
                       states: [String: CheckState] = [:]) -> [NinaMenuBarCheck] {
        NinaMenuBarChecks.items(plan: plan, day: day(raw), dayTypeMarks: marks, states: states, mealSlots: MealSlot.defaults,
                                calendar: utc)
    }

    @Test func theRingFillsWithWhatWasEaten() {
        #expect(Self.summary(eaten: 0, target: 2400).ringFraction == 0)
        #expect(Self.summary(eaten: 0, target: 2400).ringStep == 0)
        #expect(Self.summary(eaten: 1200, target: 2400).ringFraction == 0.5)
        #expect(Self.summary(eaten: 1200, target: 2400).ringStep == NinaMenuBarSummary.ringSteps / 2)
        #expect(Self.summary(eaten: 2400, target: 2400).ringStep == NinaMenuBarSummary.ringSteps)
        // Over the target: full, never more.
        #expect(Self.summary(eaten: 2900, target: 2400).ringFraction == 1)
        #expect(Self.summary(eaten: 2900, target: 2400).ringStep == NinaMenuBarSummary.ringSteps)
        // Almost there is not full, and a bite shows.
        #expect(Self.summary(eaten: 2395, target: 2400).ringStep == NinaMenuBarSummary.ringSteps - 1)
        #expect(Self.summary(eaten: 40, target: 2400).ringStep == 1)
        // Without a calorie target the ring stays empty (the title says what was eaten).
        #expect(Self.summary(eaten: 900, target: 0).ringFraction == 0)
    }

    /// Monday 14 Jan 2030 is a Gym day: every daily check but the tennis-day one, meal-timed by
    /// the meal's time, then clock times, then anytime.
    @Test func todaysChecksInTheStripsOrder() {
        let items = Self.checks()
        #expect(items.map(\.id) == ["creatine", "magnesium", "vitd", "omega"])
        #expect(items.map(\.title) == ["💊 Creatine · 3–5 g", "🌙 Magnesium", "Vitamin D · 1000 IU", "🐟 Omega-3"])
        #expect(items.allSatisfy { $0.state == .open })
        #expect(NinaMenuBarChecks.allDoneText(items) == nil)
    }

    @Test func aTennisDayAddsItsCheck() {
        let items = Self.checks(marks: ["2030-01-14": "tennis"])
        #expect(items.map(\.id).contains("electrolytes"))
    }

    @Test func doneAndSkippedStayInTheMenu() {
        let items = Self.checks(states: ["creatine": .done, "omega": .skipped])
        #expect(items.first { $0.id == "creatine" }?.state == .done)
        #expect(items.first { $0.id == "omega" }?.state == .skipped)
        #expect(items.count == 4)
        let all = Self.checks(states: ["creatine": .done, "magnesium": .done, "vitd": .done, "omega": .skipped])
        #expect(NinaMenuBarChecks.allDoneText(all) == "All done today")
        // A tennis-day check ticked on another day type still shows, so it can be opened again.
        #expect(Self.checks(states: ["electrolytes": .done]).map(\.id).contains("electrolytes"))
    }

    @Test func noChecksWithoutAPlanWhilePausedOrBeforeTheStart() {
        #expect(Self.checks(CoachPlan()).isEmpty)
        let paused = Self.plan(pauses: [CoachPlan.Pause(start: Self.day("2030-01-10"))])
        #expect(Self.checks(paused).isEmpty)
        #expect(Self.checks(on: "2030-01-02").isEmpty)
        #expect(NinaMenuBarChecks.allDoneText([]) == nil)
    }
}
