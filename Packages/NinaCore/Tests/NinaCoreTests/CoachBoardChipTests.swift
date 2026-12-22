import Foundation
import Testing
@testable import NinaCore

// The week strip asks for the day-type chip of seven days on every render: `CoachBoard.chip(_:)`
// alone must give exactly the board's chip. A made-up plan: Gym on Mon/Wed/Fri, Tennis twice a
// week, Rest otherwise; a phase from Thu 3 Jan 2030 with targets per type.

private var chipUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func chipDay(_ raw: String) -> DayKey { DayKey(raw)! }

private let chipFallback = DailyTargets(energy: 2200, protein: 120, carbs: 250, fat: 70)

private func chipPlan(byType: Bool = true, revision: Bool = true, types: Bool = true) -> CoachPlan {
    let targets: [String: DailyTargets] = byType ? [
        "gym": DailyTargets(energy: 2500, protein: 150, carbs: 300, fat: 70),
        "tennis": DailyTargets(energy: 2600, protein: 150, carbs: 325, fat: 70),
    ] : [:]
    let revisions = revision ? [CoachPlan.Revision(from: chipDay("2030-01-03"),
                                                   baseline: DailyTargets(energy: 2450, protein: 150, carbs: 300, fat: 70),
                                                   byType: targets, reason: "import")] : []
    let phase = CoachPlan.Phase(id: "1", name: "Lean gain", goal: .gain, start: chipDay("2030-01-03"), end: chipDay("2030-03-28"),
                                rateMin: 0.1, rateMax: 0.2, startedAt: chipDay("2030-01-03").date(minutes: 480, calendar: chipUTC),
                                status: .active, revisions: revisions)
    let dayTypes = [
        CoachPlan.DayType(id: "gym", name: "Gym", emoji: "🏋️", schedule: .fixed, weekdays: Weekdays([1, 3, 5])),
        CoachPlan.DayType(id: "tennis", name: "Tennis", schedule: .flexible, perWeek: 2),
        CoachPlan.DayType(id: "rest", name: "Rest", emoji: "🛋️", schedule: .default),
    ]
    return CoachPlan(dayTypes: types ? dayTypes : [], phases: [phase],
                     checks: [CoachPlan.Check(id: "omega", name: "Omega-3", timing: .anytime)])
}

private func chipInput(_ plan: CoachPlan, day: String, today: String = "2030-01-09",
                       marks: [String: String] = [:]) -> CoachBoard.Input {
    let todayKey = chipDay(today)
    return CoachBoard.Input(plan: plan, day: chipDay(day), today: todayKey, now: todayKey.date(minutes: 9 * 60, calendar: chipUTC),
                            fallback: chipFallback, dayTypeMarks: marks, calendar: chipUTC)
}

@Suite("Day-type chip alone")
struct CoachBoardChipTests {
    private let days = ["2030-01-07", "2030-01-08", "2030-01-09", "2030-01-10", "2030-01-11", "2030-01-12", "2030-01-13",
                        "2030-01-02", "2030-04-02"]

    @Test("The chip alone equals the board's chip on every day, with and without marks")
    func sameAsBoard() {
        let markSets: [[String: String]] = [
            [:],
            ["2030-01-08": "tennis"],
            ["2030-01-08": "tennis", "2030-01-10": "tennis", "2030-01-11": "rest"],
            ["2030-01-09": "gone"],
        ]
        let plans = [chipPlan(), chipPlan(byType: false), chipPlan(revision: false)]
        for plan in plans {
            for marks in markSets {
                for day in days {
                    let input = chipInput(plan, day: day, marks: marks)
                    #expect(CoachBoard.chip(input) == CoachBoard(input).chip, "\(day) \(marks)")
                }
            }
        }
    }

    @Test("Each option's kcal are its type's targets, the baseline or the fallback")
    func optionEnergy() throws {
        let chip = try #require(CoachBoard.chip(chipInput(chipPlan(), day: "2030-01-08")))
        let energy = Dictionary(uniqueKeysWithValues: chip.options.map { ($0.id, $0.energy) })
        #expect(energy == ["gym": 2500, "tennis": 2600, "rest": 2450])
        #expect(chip.options.first(where: \.isSelected)?.id == "rest")

        let noRevision = try #require(CoachBoard.chip(chipInput(chipPlan(revision: false), day: "2030-01-08")))
        #expect(noRevision.options.allSatisfy { $0.energy == chipFallback.energy })
    }

    @Test("A day marked by hand: the marked type is selected and counted in the week")
    func marked() throws {
        let chip = try #require(CoachBoard.chip(chipInput(chipPlan(), day: "2030-01-08", marks: ["2030-01-08": "tennis"])))
        #expect(chip.id == "tennis")
        #expect(chip.isManual)
        #expect(chip.quotaText == "Tennis · 1 of 2 this week")
        #expect(chip.energy == 2600)
    }

    @Test("No chip without day types or without a set-up plan")
    func none() {
        #expect(CoachBoard.chip(chipInput(chipPlan(types: false), day: "2030-01-08")) == nil)
        #expect(CoachBoard.chip(chipInput(CoachPlan(), day: "2030-01-08")) == nil)
    }
}
