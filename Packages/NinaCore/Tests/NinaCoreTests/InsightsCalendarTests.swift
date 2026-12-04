import Foundation
import Testing
@testable import NinaCore

// The consistency grid as a calendar and the macros per week (Progress → Nutrition, round 6).
// Made-up days in 2030: Mon 7 Jan 2030 is a Monday.

private var gridUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func gridDay(_ raw: String) -> DayKey { DayKey(raw)! }

private func eaten(_ day: DayKey, protein: Double, carbs: Double, fat: Double) -> DayTotals {
    let values = NutrientValues([.protein: protein, .carbs: carbs, .fat: fat, .energy: protein * 4 + carbs * 4 + fat * 9])
    let entry = EntryFacts(day: day, meal: "lunch", nutrients: values, name: "Made-up meal", time: day.date(calendar: gridUTC))
    return DayTotals(day: day, entries: [entry])
}

@Suite("Consistency grid")
struct ConsistencyGridTests {
    @Test("Each day sits under its weekday, Monday first; the slots outside the period are empty")
    func alignsWeekdays() {
        // Wed 9 Jan … Tue 22 Jan 2030: three rows.
        let weeks = ConsistencyGrid.weeks(from: gridDay("2030-01-09"), through: gridDay("2030-01-22"), calendar: gridUTC)
        #expect(weeks.count == 3)
        #expect(weeks.allSatisfy { $0.count == 7 })
        #expect(weeks[0][0] == nil)
        #expect(weeks[0][1] == nil)
        #expect(weeks[0][2] == gridDay("2030-01-09"))
        #expect(weeks[1][0] == gridDay("2030-01-14"))
        #expect(weeks[2][1] == gridDay("2030-01-22"))
        #expect(weeks[2][2] == nil)
        let days = weeks.flatMap { $0 }.compactMap { $0 }
        #expect(days.count == 14)
    }

    @Test("A week that starts on a Monday fills one row; an empty period has none")
    func edges() {
        let week = ConsistencyGrid.weeks(from: gridDay("2030-01-07"), through: gridDay("2030-01-13"), calendar: gridUTC)
        #expect(week.count == 1)
        #expect(week[0].compactMap { $0 }.count == 7)
        #expect(ConsistencyGrid.weeks(from: gridDay("2030-01-13"), through: gridDay("2030-01-07"), calendar: gridUTC).isEmpty)
    }

    @Test("The latest weeks only")
    func latest() {
        let weeks = ConsistencyGrid.weeks(from: gridDay("2030-01-01"), through: gridDay("2030-12-31"), calendar: gridUTC)
        #expect(weeks.count == 53)
        let last = ConsistencyGrid.latest(weeks, count: 16)
        #expect(last.count == 16)
        #expect(last.last?.compactMap { $0 }.last == gridDay("2030-12-31"))
        #expect(ConsistencyGrid.latest(weeks, count: 0).isEmpty)
    }
}

@Suite("Macros per week")
struct MacroBucketTests {
    @Test("Logged days are averaged per week, Monday first; unlogged and excluded days don't count")
    func weekly() {
        let totals = [
            eaten(gridDay("2030-01-07"), protein: 100, carbs: 200, fat: 60),
            eaten(gridDay("2030-01-08"), protein: 140, carbs: 240, fat: 80),
            DayTotals(day: gridDay("2030-01-09"), entries: []),
            eaten(gridDay("2030-01-10"), protein: 500, carbs: 0, fat: 0),
            eaten(gridDay("2030-01-14"), protein: 90, carbs: 180, fat: 50),
        ]
        let buckets = Insights.macroBuckets(totals, excluding: [gridDay("2030-01-10")], calendar: gridUTC)
        #expect(buckets.count == 2)
        #expect(buckets[0].start == gridDay("2030-01-07"))
        #expect(buckets[0].days == 2)
        #expect(buckets[0].protein == 120)
        #expect(buckets[0].carbs == 220)
        #expect(buckets[0].fat == 70)
        #expect(buckets[0].proteinKcal == 480)
        #expect(buckets[0].fatKcal == 630)
        #expect(buckets[0].totalKcal == 480 + 880 + 630)
        #expect(buckets[1].start == gridDay("2030-01-14"))
        #expect(buckets[1].days == 1)
    }

    @Test("Per day on the Week page, oldest first")
    func daily() {
        let totals = [
            eaten(gridDay("2030-01-09"), protein: 120, carbs: 200, fat: 70),
            eaten(gridDay("2030-01-08"), protein: 100, carbs: 180, fat: 60),
        ]
        let buckets = Insights.macroBuckets(totals, weekly: false, calendar: gridUTC)
        #expect(buckets.map(\.start) == [gridDay("2030-01-08"), gridDay("2030-01-09")])
        #expect(buckets.allSatisfy { $0.days == 1 })
        #expect(Insights.macroBuckets([], calendar: gridUTC).isEmpty)
    }
}
