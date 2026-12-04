import Foundation
import Testing
@testable import NinaCore

/// The widgets and watch complications show the priorities (Goals & Plan → Shown first), and a
/// file written by an older build still reads (with protein, carbs and fat).
@Suite("Widget priorities")
struct WidgetFocusTests {
    let day = DayKey(year: 2030, month: 3, day: 12)
    let time = Date(timeIntervalSinceReferenceDate: 950_000_000)

    var progress: DayProgress {
        let entries = [
            EntryFacts(day: day, meal: "breakfast", nutrients: NutrientValues([.energy: 600, .protein: 30, .carbs: 70, .fat: 20, .fiber: 9, .sugar: 18]),
                       name: "Oats", time: time),
            EntryFacts(day: day, meal: "lunch", nutrients: NutrientValues([.energy: 700, .protein: 45, .carbs: 60, .fat: 25, .fiber: 6]),
                       name: "Rice bowl", time: time),
        ]
        let totals = DayTotals(day: day, entries: entries, water: 1200)
        return DayProgress(totals: totals, targets: DailyTargets(energy: 2200, protein: 130, carbs: 250, fat: 70, fiber: 30, sugarMax: 45))
    }

    @Test func thePrioritiesReachTheWidget() throws {
        var snapshot = TodaySnapshot(progress: progress, now: time)
        snapshot.use(focus: [.fiber, .protein, .sugar, .carbs, .fat], progress: progress)
        #expect(snapshot.focus?.count == 4)
        let read = try JSONDecoder().decode(TodaySnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(read == snapshot)
        let shown = read.focusValues()
        #expect(shown.map(\.nutrient) == [.fiber, .protein, .sugar])
        #expect(shown[0].value == 15 && shown[0].goal == 30)
        #expect(shown[1].value == 75 && shown[1].goal == 130)
        #expect(shown[2].value == 18 && shown[2].goal == 45)
        #expect(read.focusLine(number: { String(Int($0)) }) == "Fiber 15/30 · P 75 · Sugar 18")
    }

    @Test func aFileOfAnOlderBuildShowsTheMacros() throws {
        let old = """
        {"day":"2030-03-12","energy":1300,"energyGoal":2200,"protein":75,"proteinGoal":130,"carbs":130,"carbsGoal":250,\
        "fat":45,"fatGoal":70,"water":1200,"waterGoal":2000,"energyUnit":"kcal","updatedAt":0}
        """
        let read = try JSONDecoder().decode(TodaySnapshot.self, from: Data(old.utf8))
        #expect(read.focus == nil)
        #expect(read.focusValues().map(\.nutrient) == [.protein, .carbs, .fat])
        #expect(read.focusValues()[0].value == 75 && read.focusValues()[0].goal == 130)
        #expect(read.focusLine(number: { String(Int($0)) }) == "P 75/130 · C 130 · F 45")
    }

    @Test func anUnknownNutrientIsSkippedNotAFailedRead() throws {
        let newer = """
        {"day":"2030-03-12","energy":1300,"energyGoal":2200,"protein":75,"proteinGoal":130,"carbs":130,"carbsGoal":250,\
        "fat":45,"fatGoal":70,"water":1200,"waterGoal":2000,"energyUnit":"kcal","updatedAt":0,\
        "focus":[{"nutrient":"omega3","value":1,"goal":2},{"nutrient":"fiber","value":15,"goal":30}]}
        """
        let read = try JSONDecoder().decode(TodaySnapshot.self, from: Data(newer.utf8))
        #expect(read.focusValues().map(\.nutrient) == [.fiber])
    }

    @Test func energyAndWaterStayOnTheRingAndTheWaterLine() {
        var snapshot = TodaySnapshot(progress: progress, now: time)
        snapshot.use(focus: [.energy, .water], progress: progress)
        #expect(snapshot.focus?.first?.goal == 2200)
        #expect(snapshot.focus?.last?.value == 1200)
        // Nothing else chosen: the macros as before.
        #expect(snapshot.focusValues().map(\.nutrient) == [.protein, .carbs, .fat])
        #expect(snapshot.focusValues(limit: 2).count == 2)
    }

    @Test func aNewDayStartsEmptyWithItsOwnGoals() {
        var snapshot = TodaySnapshot(progress: progress, now: time)
        snapshot.use(focus: [.protein, .fiber], progress: progress)
        let next = day.adding(days: 1)
        snapshot.tomorrow = TodaySnapshot.Goals(day: next, targets: DailyTargets(energy: 2500, protein: 150, carbs: 300, fat: 75))
        let empty = snapshot.current(today: next)
        let shown = empty.focusValues()
        #expect(shown.map(\.value) == [0, 0])
        #expect(shown[0].goal == 150)
        #expect(shown[1].goal == 30)
        // A changed priority is new content: the app writes the file again.
        var other = snapshot
        other.use(focus: [.sugar], progress: progress)
        #expect(!other.hasSameContent(as: snapshot))
    }
}
