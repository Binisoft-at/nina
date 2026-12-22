import Foundation
import Testing
@testable import NinaCore

// Time budgets for the work the app does on every save (the LogFixTests pattern: plain wall-clock
// time with generous bounds, so CI stays green on a slow machine but a 10× regression fails). A
// year of a coach plan's marks, three years of weigh-ins, a library with 500 own foods. All data
// is made up.

private var budgetUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

/// Seconds `body` takes.
private func timed(_ body: () -> Void) -> TimeInterval {
    let started = Date()
    body()
    return Date().timeIntervalSince(started)
}

@Suite("Performance budgets")
struct PerformanceBudgetTests {
    let start = DayKey(year: 2030, month: 1, day: 3)

    /// A year-long plan: gain then cut, three day types, five checks.
    var plan: CoachPlan {
        let targets = DailyTargets(energy: 2450, protein: 150, carbs: 300, fat: 70)
        let revision = CoachPlan.Revision(from: start, baseline: targets,
                                          byType: ["gym": DailyTargets(energy: 2600, protein: 150, carbs: 330, fat: 70),
                                                   "rest": DailyTargets(energy: 2300, protein: 150, carbs: 260, fat: 70)],
                                          reason: "import")
        let gain = CoachPlan.Phase(id: "1", name: "Lean gain", goal: .gain, start: start, end: start.adding(days: 180, calendar: budgetUTC),
                                   rateMin: 0.1, rateMax: 0.2, targetWeight: 82, startedAt: start.date(minutes: 480, calendar: budgetUTC),
                                   status: .active, revisions: [revision])
        let cut = CoachPlan.Phase(id: "2", name: "Cut", goal: .lose, start: start.adding(days: 181, calendar: budgetUTC), startApprox: true)
        let types = [
            CoachPlan.DayType(id: "gym", name: "Gym", emoji: "🏋️", schedule: .fixed, weekdays: Weekdays([1, 3, 5])),
            CoachPlan.DayType(id: "tennis", name: "Tennis", schedule: .flexible, perWeek: 2),
            CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default),
        ]
        let checks = [
            CoachPlan.Check(id: "omega", name: "Omega-3", timing: .anytime),
            CoachPlan.Check(id: "vitd", name: "Vitamin D", timing: .time(6 * 60)),
            CoachPlan.Check(id: "creatine", name: "Creatine", timing: .meal("breakfast"), isOptional: true),
            CoachPlan.Check(id: "magnesium", name: "Magnesium", timing: .meal("dinner")),
            CoachPlan.Check(id: "electrolytes", name: "Electrolytes", days: .dayTypes(["tennis"])),
        ]
        return CoachPlan(dayTypes: types, phases: [gain, cut], checks: checks)
    }

    @Test func coachBoardOverAYearOfMarks() {
        let today = start.adding(days: 364, calendar: budgetUTC)
        var marks: [String: String] = [:]
        var eaten: [DayKey: Double] = [:]
        for offset in 0..<365 {
            let day = start.adding(days: offset, calendar: budgetUTC)
            if offset % 7 == 2 || offset % 7 == 5 { marks[day.rawValue] = "tennis" }
            eaten[day] = 2100 + Double(offset % 9) * 60
        }
        let checks: [String: CheckState] = ["omega": .done, "vitd": .skipped]
        var boards: [CoachBoard] = []
        let elapsed = timed {
            // A week of days, as the week strip and Today ask on a save.
            for back in 0..<7 {
                let input = CoachBoard.Input(plan: plan, day: today.adding(days: -back, calendar: budgetUTC), today: today,
                                             now: today.date(minutes: 13 * 60, calendar: budgetUTC), dayTypeMarks: marks,
                                             checkStates: checks, eaten: eaten, calendar: budgetUTC)
                boards.append(CoachBoard(input))
            }
        }
        #expect(boards.count == 7)
        #expect(boards.contains { $0.chip != nil })
        #expect(elapsed < 2, "a week of boards over a year of marks took \(elapsed) s")
    }

    @Test func weightSignalOverThreeYears() {
        var readings: [WeightSignal.Reading] = []
        for offset in 0..<(3 * 365) {
            let day = start.adding(days: offset, calendar: budgetUTC)
            let kilograms = 78 + Double(offset) * 0.004 + Double(offset % 5) * 0.15
            // Mornings, a few evenings, and Health copies of most mornings.
            readings.append(WeightSignal.Reading(day: day, time: day.date(minutes: 7 * 60 + offset % 30, calendar: budgetUTC),
                                                 kilograms: kilograms))
            if offset % 3 == 0 {
                readings.append(WeightSignal.Reading(day: day, time: day.date(minutes: 7 * 60 + 2, calendar: budgetUTC),
                                                     kilograms: kilograms + 0.05, source: .health))
            }
            if offset % 6 == 0 {
                readings.append(WeightSignal.Reading(day: day, time: day.date(minutes: 21 * 60, calendar: budgetUTC),
                                                     kilograms: kilograms + 0.8, note: "#salty"))
            }
        }
        let last = start.adding(days: 3 * 365 - 1, calendar: budgetUTC)
        var trend: Double?
        var points = 0
        let elapsed = timed {
            let signal = WeightSignal(readings, calendar: budgetUTC)
            trend = signal.trend(on: last)
            points = signal.averages(from: last.adding(days: -364, calendar: budgetUTC), through: last).count
            _ = signal.weeklyChange(on: last)
            _ = signal.bodyWeight(on: last)
        }
        #expect(trend != nil)
        #expect(points > 300)
        #expect(elapsed < 3, "three years of weigh-ins took \(elapsed) s")
    }

    @Test func libraryWithFiveHundredOwnFoods() {
        let foods = (1...500).map { (index: Int) -> FoodRecord in
            LibraryBuildTests.own(index, name: "Own food \(index) " + ["bowl", "shake", "bar", "salad", "soup"][index % 5],
                                  nameDE: "Eigenes Essen \(index)", kcal: Double(100 + index % 400))
        }
        let recipes = (1...60).map { (index: Int) -> FoodRecord in
            let digits = String(1000 + index)
            let uuid = "00000000-0000-0000-0000-" + String(repeating: "0", count: 12 - digits.count) + digits
            return FoodRecord(ref: FoodRef("recipe:" + uuid), recordID: UUID(), name: "Recipe \(index)", unit: .serving,
                              nutrients: NutrientValues([.energy: 400, .protein: 25, .carbs: 40, .fat: 12]))
        }
        var usage: [FoodRef: FoodUsage] = [:]
        for (index, food) in foods.enumerated() where index % 3 == 0 {
            usage[food.ref] = FoodUsage(count: index % 9 + 1, lastUsed: LibraryBuildTests.now.addingTimeInterval(-Double(index) * 600),
                                        lastAmount: 150)
        }
        let input = LibraryBuild.Input(own: LibraryBuild.Own(foods: foods, recipes: recipes), usage: usage, language: .german)
        _ = FoodCatalog.bundled.foods.count // the catalog decodes once per process, not per build
        var count = 0
        var found = 0
        let elapsed = timed {
            let built = LibraryBuild.run(input)
            count = built.records.count
            found = built.index?.search("own food 25", usage: usage).count ?? 0
        }
        #expect(count >= FoodCatalog.bundled.foods.count + 500)
        #expect(found > 0)
        #expect(elapsed < 6, "building a library with 500 own foods took \(elapsed) s")
    }
}
