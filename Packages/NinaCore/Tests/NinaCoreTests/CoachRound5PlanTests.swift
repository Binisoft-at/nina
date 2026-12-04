import Foundation
import Testing
@testable import NinaCore

// Round 5 plan and body fixes. Made-up person: about 80 kg, eating 2,500 kcal, days in 2030.

private var r5pUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func r5pDay(_ raw: String) -> DayKey { DayKey(raw)! }

private func r5pEaten(_ day: DayKey, _ kcal: Double) -> DayTotals {
    DayTotals(day: day, entries: [EntryFacts(day: day, meal: "lunch", nutrients: NutrientValues([.energy: kcal]), name: "Made-up meal",
                                             time: day.date(minutes: 12 * 60, calendar: r5pUTC))])
}

@Suite("Round 5: past days keep their day type when the schedule changes")
struct CoachRound5PinTests {
    private let gym = DailyTargets(energy: 2900, protein: 160, carbs: 380, fat: 80, fiber: 30, water: 2500)
    private let rest = DailyTargets(energy: 2400, protein: 160, carbs: 255, fat: 80, fiber: 30, water: 2500)

    private func plan() -> CoachPlan {
        CoachPlan(dayTypes: [
            CoachPlan.DayType(id: "gym", name: "Gym", schedule: .fixed, weekdays: Weekdays([1, 3, 5])),
            CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default),
        ], phases: [
            CoachPlan.Phase(id: "1", goal: .gain, start: r5pDay("2030-01-07"), rateMin: 0.15, rateMax: 0.25,
                            startedAt: Date(timeIntervalSince1970: 1_893_974_400), status: .active,
                            revisions: [CoachPlan.Revision(from: r5pDay("2030-01-07"), baseline: rest, byType: ["gym": gym, "rest": rest])]),
        ])
    }

    @Test("Gym moves from Mon/Wed/Fri to Tue/Thu/Sat: last weeks' days keep their targets")
    func gymMovesToOtherWeekdays() {
        let old = plan()
        var moved = old.dayTypes[0]
        moved.weekdays = Weekdays([2, 4, 6])
        let new = PlanEdits.updatingDayType(moved, in: old)
        let today = r5pDay("2030-01-21") // a Monday
        let marks = ["2030-01-12": "gym"] // a Saturday picked by hand stays as it is
        let pins = PlanEdits.pinnedPastDays(from: old, to: new, marks: marks, today: today, calendar: r5pUTC)
        // Two weeks: Mon/Wed/Fri were gym, Tue/Thu/Sat rest (Sundays stay rest, the marked Saturday stays gym).
        #expect(pins.count == 11)
        #expect(pins[r5pDay("2030-01-07")] == "gym")
        #expect(pins[r5pDay("2030-01-08")] == "rest")
        #expect(pins[r5pDay("2030-01-12")] == nil)
        #expect(pins[r5pDay("2030-01-13")] == nil)
        #expect(pins[today] == nil)
        var pinned = marks
        for (day, id) in pins { pinned[day.rawValue] = id }
        for day in DayKey.range(r5pDay("2030-01-07"), through: r5pDay("2030-01-20"), calendar: r5pUTC) {
            #expect(new.targets(on: day, marks: pinned, fallback: rest, calendar: r5pUTC)
                == old.targets(on: day, marks: marks, fallback: rest, calendar: r5pUTC), "\(day)")
        }
        // From today the new schedule: Monday is a rest day now, Tuesday a gym day.
        #expect(new.targets(on: today, marks: pinned, fallback: rest, calendar: r5pUTC).energy == 2400)
        #expect(new.targets(on: today.adding(days: 1, calendar: r5pUTC), marks: pinned, fallback: rest, calendar: r5pUTC).energy == 2900)
    }

    @Test("Nothing to pin when the schedule stays, before the plan, or for a type that is gone")
    func nothingToPin() {
        let old = plan()
        let today = r5pDay("2030-01-21")
        var renamed = old
        renamed.dayTypes[0].name = "Weights"
        #expect(PlanEdits.pinnedPastDays(from: old, to: renamed, marks: [:], today: today, calendar: r5pUTC).isEmpty)
        // Deleting Gym: its days can't keep a type that is gone.
        let deleted = PlanEdits.deletingDayType("gym", in: old)
        #expect(PlanEdits.pinnedPastDays(from: old, to: deleted, marks: [:], today: today, calendar: r5pUTC).isEmpty)
        // Rest no longer the default (Gym every day): the rest days before keep Rest.
        var everyDay = old.dayTypes[0]
        everyDay.weekdays = Weekdays(Set(1...7))
        let gymOnly = PlanEdits.updatingDayType(everyDay, in: old)
        let pins = PlanEdits.pinnedPastDays(from: old, to: gymOnly, marks: [:], today: today, calendar: r5pUTC)
        #expect(pins.count == 8)
        #expect(Set(pins.values) == ["rest"])
        // Days before the phase started had no plan targets: nothing pinned there.
        #expect(pins.keys.allSatisfy { $0 >= r5pDay("2030-01-07") })
    }
}

@Suite("Round 5: a smart scale's body fat counts for the schedule")
struct CoachRound5ScaleBodyFatTests {
    private func plan(method: BodyMethod?) -> CoachPlan {
        var plan = CoachPlan(phases: [CoachPlan.Phase(id: "1", goal: .lose, start: r5pDay("2030-01-03"), rateMin: 0.3, rateMax: 0.5,
                                                      startedAt: r5pDay("2030-01-03").date(minutes: 8 * 60, calendar: r5pUTC),
                                                      status: .active)])
        plan.routine.bodyFatMethod = method
        return plan
    }

    private func schedule(_ plan: CoachPlan, weighInFat: [DayKey]) -> BodySchedule {
        let full: [BodySite: Double] = [.neck: 38, .chest: 100, .arm: 34, .waist: 82, .hip: 96, .thigh: 56]
        let tape = [BodyTapeRecord(day: r5pDay("2030-01-03"), values: BodyValues(full), conditions: "morning,fasted")]
        let days = BodySchedule.assessmentDays(records: [], weighInBodyFat: weighInFat, method: plan.routine.bodyFatMethod)
        return BodySchedule(plan: plan, start: BodySchedule.setUpDay(of: plan, calendar: r5pUTC), tape: tape, assessmentDays: days)
    }

    @Test("Body fat typed with the weigh-in is the baseline with a smart scale or Automatic, not with DEXA")
    func weighInBodyFatCounts() {
        let fat = [r5pDay("2030-01-03")]
        for method in [BodyMethod.scale, nil] {
            let schedule = schedule(plan(method: method), weighInFat: fat)
            for day in ["2030-01-03", "2030-01-04", "2030-01-08", "2030-01-13"].map(r5pDay) {
                let items = CoachBoard.bodyItems(schedule, on: day, today: day, now: day.date(minutes: 12 * 60, calendar: r5pUTC),
                                                 hasMorningWeighIn: true, calendar: r5pUTC)
                #expect(!items.contains { $0.kind == .assessment }, "\(String(describing: method)) \(day)")
                #expect(!items.contains { $0.includesAssessment })
            }
        }
        let dexa = schedule(plan(method: .dexa), weighInFat: fat)
        #expect(dexa.nextAssessment(today: r5pDay("2030-01-04"), calendar: r5pUTC)?.reason == .baseline)
        #expect(BodySchedule.assessmentDays(records: [r5pDay("2030-01-05")], weighInBodyFat: fat + fat, method: .scale)
            == [r5pDay("2030-01-03"), r5pDay("2030-01-05")])
        #expect(BodySchedule.assessmentDays(records: [], weighInBodyFat: fat, method: .biaPro).isEmpty)
    }

    @Test("Later on the baseline card puts it off for a week")
    func baselineLater() {
        let plan = plan(method: .dexa)
        let card = CoachBoard.Card(key: "baseline.2030-01-03", kind: .baseline, title: "Baseline measurement", message: "",
                                   primary: CoachBoard.Card.Choice(title: "Measure", action: .editPlan), secondary: nil, more: [],
                                   phaseID: nil)
        func hidden(on raw: String) -> Bool {
            let day = r5pDay(raw)
            let input = CoachBoard.Input(plan: plan, day: day, today: day, now: day.date(minutes: 9 * 60, calendar: r5pUTC),
                                         dismissed: ["baseline.2030-01-03": r5pDay("2030-01-04")], calendar: r5pUTC)
            return CoachBoard.isDismissed(card, input)
        }
        #expect(hidden(on: "2030-01-04"))
        #expect(hidden(on: "2030-01-10"))
        #expect(!hidden(on: "2030-01-11"))
    }
}

@Suite("Round 5: texts – the week past a soft end, the watch chip for VoiceOver")
struct CoachRound5TextTests {
    @Test("Past its end a phase says how far past, not 'week 18 of 16'")
    func weekPastTheEnd() {
        let phase = CoachPlan.Phase(id: "1", goal: .gain, start: r5pDay("2030-01-07"), end: r5pDay("2030-04-28"), endApprox: true,
                                    startedAt: Date(timeIntervalSince1970: 1_893_974_400), status: .active)
        #expect(phase.weekText(on: r5pDay("2030-01-06"), calendar: r5pUTC) == nil)
        #expect(phase.weekText(on: r5pDay("2030-01-07"), calendar: r5pUTC) == "week 1 of 16")
        #expect(phase.weekText(on: r5pDay("2030-04-28"), calendar: r5pUTC) == "week 16 of 16")
        #expect(phase.weekText(on: r5pDay("2030-04-29"), calendar: r5pUTC) == "week 17 · 1 day past the end")
        #expect(phase.weekText(on: r5pDay("2030-05-01"), calendar: r5pUTC) == "week 17 · 3 days past the end")
        #expect(phase.weekText(on: r5pDay("2030-05-12"), calendar: r5pUTC) == "week 18 · 2 weeks past the end")
        var open = phase
        open.end = nil
        #expect(open.weekText(on: r5pDay("2030-05-12"), calendar: r5pUTC) == "week 18")
    }

    @Test("The watch chip says the day's calories and the weekly count")
    func watchChip() {
        let chip = CoachBoard.Chip(id: "tennis", name: "Tennis", emoji: "🎾", title: "Tennis day", isManual: false,
                                   quotaText: "Tennis · 1 of 2 this week", energy: 2400, options: [])
        #expect(WatchCoach.chipAccessibility(chip) == "Day type: Tennis, 2400 kilocalories, 1 of 2 this week, from your schedule")
        var picked = chip
        picked.isManual = true
        picked.quotaText = nil
        #expect(WatchCoach.chipAccessibility(picked) { "\(Int($0)) kcal" } == "Day type: Tennis, 2400 kcal, picked by hand")
    }
}

@Suite("Round 5: measured maintenance around a pause")
struct CoachRound5MaintenanceTests {
    /// 2,500 kcal a day at 80 kg from `start` for `days` days; a holiday pause on `pause` (not
    /// logged) puts on 1.5 kg that stays.
    private func diary(start: DayKey, days: Int, pause: ClosedRange<Int>) -> (totals: [DayTotals], weights: [DayKey: Double]) {
        var totals: [DayTotals] = []
        var weights: [DayKey: Double] = [:]
        for offset in 0..<days {
            let day = start.adding(days: offset, calendar: r5pUTC)
            if offset < pause.lowerBound {
                weights[day] = 80
            } else if pause.contains(offset) {
                weights[day] = 80 + 1.5 * Double(offset - pause.lowerBound + 1) / Double(pause.count)
            } else {
                weights[day] = 81.5
            }
            if !pause.contains(offset) { totals.append(r5pEaten(day, 2500)) }
        }
        return (totals, weights)
    }

    private func plan(pause start: DayKey, end: DayKey?) -> CoachPlan {
        var plan = CoachPlan(phases: [CoachPlan.Phase(id: "1", goal: .maintain, start: r5pDay("2030-01-01"),
                                                      startedAt: Date(timeIntervalSince1970: 1_893_456_000), status: .active)])
        plan.pauses = [CoachPlan.Pause(start: start, end: end, reason: .holiday)]
        return plan
    }

    @Test("Back from a holiday: the weight it put on doesn't count against the logged days")
    func holidayWeightLeftOut() throws {
        let start = r5pDay("2030-03-01")
        let (totals, weights) = diary(start: start, days: 41, pause: 20...29)
        let today = start.adding(days: 41, calendar: r5pUTC)
        let plan = plan(pause: start.adding(days: 20, calendar: r5pUTC), end: start.adding(days: 29, calendar: r5pUTC))
        // Before: the holiday's +1.5 kg read as a surplus of the logged days (about 2,110 kcal).
        let paused = Set((20...29).map { start.adding(days: $0, calendar: r5pUTC) })
        let old = try #require(Insights.maintenance(totals: totals, weights: weights, today: today.adding(days: -1, calendar: r5pUTC),
                                                    excluding: paused, calendar: r5pUTC))
        #expect(old.kilocalories < 2200)
        // Now: 11 days since the holiday are too few to measure.
        #expect(CoachMaintenance.measured(totals: totals, weights: weights, through: today, today: today, incomplete: [], plan: plan,
                                          calendar: r5pUTC) == nil)
        // Three weeks later the window starts after the holiday: 2,500 kcal.
        let (longer, longerWeights) = diary(start: start, days: 51, pause: 20...29)
        let later = start.adding(days: 51, calendar: r5pUTC)
        let measured = try #require(CoachMaintenance.measured(totals: longer, weights: longerWeights, through: later, today: later,
                                                              incomplete: [], plan: plan, calendar: r5pUTC))
        #expect(measured.kilocalories == 2500)
        #expect(measured.loggedDays == 21)
        #expect(abs(measured.weightChange) < 1e-9)
    }

    @Test("A pause that is still on: the window ends the day before it")
    func ongoingPause() throws {
        let start = r5pDay("2030-03-01")
        let (totals, weights) = diary(start: start, days: 51, pause: 20...29)
        let today = start.adding(days: 51, calendar: r5pUTC)
        var plan = plan(pause: start.adding(days: 20, calendar: r5pUTC), end: start.adding(days: 29, calendar: r5pUTC))
        plan.pauses.append(CoachPlan.Pause(start: start.adding(days: 47, calendar: r5pUTC), end: nil, reason: .holiday))
        let window = CoachMaintenance.window(through: today, today: today, plan: plan, calendar: r5pUTC)
        #expect(window.end == start.adding(days: 46, calendar: r5pUTC))
        #expect(window.notBefore == start.adding(days: 30, calendar: r5pUTC))
        let measured = try #require(CoachMaintenance.measured(totals: totals, weights: weights, through: today, today: today,
                                                              incomplete: [], plan: plan, calendar: r5pUTC))
        #expect(measured.kilocalories == 2500)
        #expect(measured.loggedDays == 17)
        // Without pauses nothing moves.
        let none = CoachMaintenance.window(through: today, today: today, plan: CoachPlan(), calendar: r5pUTC)
        #expect(none.end == today.adding(days: -1, calendar: r5pUTC) && none.notBefore == nil)
    }
}
