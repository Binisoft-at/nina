import Foundation
import Testing
@testable import NinaCore

// Round 7 performance: the weight chart beyond six months shows one value per week
// (`ChartThinning`). Made-up weigh-ins around 75 kg in 2030 (2030-01-07 is a Monday).

private let thinUTC: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func thinDay(_ raw: String) -> DayKey { DayKey(raw)! }

private func values(_ kilograms: [Double], from raw: String = "2030-01-07") -> [ChartThinning.Value] {
    kilograms.enumerated().map { offset, kg in
        ChartThinning.Value(day: thinDay(raw).adding(days: offset, calendar: thinUTC), kilograms: kg)
    }
}

@Suite("Round 7: the long weight chart per week")
struct ChartThinningTests {
    @Test("Only spans over 180 days are thinned")
    func threshold() {
        let start = thinDay("2030-01-01")
        #expect(!ChartThinning.isLong(from: start, through: start.adding(days: 180, calendar: thinUTC), calendar: thinUTC))
        #expect(ChartThinning.isLong(from: start, through: start.adding(days: 181, calendar: thinUTC), calendar: thinUTC))
        #expect(!ChartThinning.isLong(from: start, through: start, calendar: thinUTC))
    }

    @Test("Weeks run Monday to Sunday")
    func weekEdges() {
        // Sunday 2030-01-13 ends the first week, Monday 2030-01-14 starts the next.
        let points = values([75, 75, 75, 75, 75, 75, 75, 76, 76], from: "2030-01-07")
        let weeks = ChartThinning.weeks(of: points, day: \.day, calendar: thinUTC)
        #expect(weeks.map(\.count) == [7, 2])
        #expect(weeks[0].last?.day == thinDay("2030-01-13"))
        #expect(weeks[1].first?.day == thinDay("2030-01-14"))
        // A week starting midweek (the first weigh-in on a Thursday) is still one week.
        let late = values([75, 75, 75, 75, 76], from: "2030-01-10")
        #expect(ChartThinning.weeks(of: late, day: \.day, calendar: thinUTC).map(\.count) == [4, 1])
    }

    @Test("Lines become the week's mean, on a day inside the week")
    func means() {
        let points = values([74, 75, 76, 75, 74, 75, 76, 80, 82], from: "2030-01-07")
        let weekly = ChartThinning.weeklyMeans(points, calendar: thinUTC)
        #expect(weekly.count == 2)
        #expect(abs(weekly[0].kilograms - 75) < 1e-9)
        #expect(weekly[0].day == thinDay("2030-01-10"))
        #expect(abs(weekly[1].kilograms - 81) < 1e-9)
        #expect(weekly[1].day == thinDay("2030-01-15"))
        let bands = (0..<9).map { offset in
            ChartThinning.Band(day: thinDay("2030-01-07").adding(days: offset, calendar: thinUTC), low: 70 + Double(offset), high: 72 + Double(offset))
        }
        let weeklyBands = ChartThinning.weeklyMeans(bands, calendar: thinUTC)
        #expect(weeklyBands.count == 2)
        #expect(abs(weeklyBands[0].low - 73) < 1e-9)
        #expect(abs(weeklyBands[0].high - 75) < 1e-9)
        #expect(abs(weeklyBands[1].low - 77.5) < 1e-9)
    }

    @Test("Dots keep each week's lightest and heaviest weigh-in")
    func extremesKept() {
        let points = values([75.2, 74.1, 75.0, 76.3, 75.5, 74.1, 75.9, 77.0, 76.0, 76.5], from: "2030-01-07")
        let kept = ChartThinning.weeklyExtremes(points, calendar: thinUTC)
        // Week one: 74.1 (the first of the two) and 76.3; week two (3 dots): 76.0 and 77.0.
        #expect(kept == [1, 3, 7, 8])
        #expect(kept.map { points[$0].kilograms }.min() == points.map(\.kilograms).min())
        #expect(kept.map { points[$0].kilograms }.max() == points.map(\.kilograms).max())
        // One or two dots in a week stay as they are; all equal values keep one.
        #expect(ChartThinning.weeklyExtremes(values([75, 76]), calendar: thinUTC) == [0, 1])
        #expect(ChartThinning.weeklyExtremes(values([75, 75, 75]), calendar: thinUTC) == [0])
    }

    @Test("Thinning thinned values changes nothing")
    func idempotent() {
        let year = values((0..<365).map { 75 + sin(Double($0) / 9) }, from: "2030-01-07")
        let once = ChartThinning.weeklyMeans(year, calendar: thinUTC)
        #expect(once.count == 53)
        #expect(ChartThinning.weeklyMeans(once, calendar: thinUTC) == once)
        let kept = ChartThinning.weeklyExtremes(year, calendar: thinUTC).map { year[$0] }
        #expect(kept.count <= 2 * 53)
        let again = ChartThinning.weeklyExtremes(kept, calendar: thinUTC).map { kept[$0] }
        #expect(again == kept)
    }

    @Test("Nothing in, nothing out")
    func empty() {
        #expect(ChartThinning.weeklyMeans([ChartThinning.Value](), calendar: thinUTC).isEmpty)
        #expect(ChartThinning.weeklyMeans([ChartThinning.Band](), calendar: thinUTC).isEmpty)
        #expect(ChartThinning.weeklyExtremes([], calendar: thinUTC).isEmpty)
    }
}
