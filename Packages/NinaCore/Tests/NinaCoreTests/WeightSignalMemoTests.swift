import Foundation
import Testing
@testable import NinaCore

// Round 7 performance: the weight signal memo keeps a few signals, so callers that take turns
// between the typed weigh-ins alone and typed plus Apple Health don't rebuild it at every turn.
// Made-up weigh-ins around 76 kg in 2030.

private let memoUTC: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func memoReadings(days: Int, from raw: String = "2030-01-07", kilograms: Double = 76,
                          source: WeightSignal.Reading.Source = .nina) -> [WeightSignal.Reading] {
    let start = DayKey(raw)!
    return (0..<days).map { offset -> WeightSignal.Reading in
        let day = start.adding(days: offset, calendar: memoUTC)
        return WeightSignal.Reading(day: day, time: day.date(minutes: 7 * 60, calendar: memoUTC),
                                    kilograms: kilograms + Double(offset) * 0.02, source: source)
    }
}

@Suite("Round 7: a few weight signals kept, not one")
struct WeightSignalMemoTests {
    @Test("Taking turns between two sets of readings builds each once")
    func alternatingKeysBuildTwice() {
        let memo = WeightSignalMemo()
        let typed = memoReadings(days: 60)
        let withHealth = typed + memoReadings(days: 30, from: "2030-01-08", kilograms: 76.3, source: .health)
        func signal(_ readings: [WeightSignal.Reading]) -> WeightSignal {
            WeightSignal.memoized(readings, cutoffMinutes: 660, dayStartHour: 0, calendar: memoUTC, in: memo)
        }
        var signals: [WeightSignal] = []
        for turn in 0..<10 {
            signals.append(signal(turn.isMultiple(of: 2) ? typed : withHealth))
        }
        #expect(memo.buildCount == 2)
        #expect(signals[0] == WeightSignal(typed, cutoffMinutes: 660, calendar: memoUTC))
        #expect(signals[1] == WeightSignal(withHealth, cutoffMinutes: 660, calendar: memoUTC))
        #expect(signals[8] == signals[0])
        #expect(signals[9] == signals[1])
    }

    @Test("Three are kept; a fourth set of readings pushes out the least recently used")
    func threeSlots() {
        let memo = WeightSignalMemo()
        let sets = (0..<4).map { memoReadings(days: 20 + $0) }
        func build(_ index: Int) {
            _ = WeightSignal.memoized(sets[index], cutoffMinutes: 660, dayStartHour: 0, calendar: memoUTC, in: memo)
        }
        build(0)
        build(1)
        build(2)
        #expect(memo.buildCount == 3)
        build(0) // used again: 1 is now the least recent
        build(3)
        #expect(memo.buildCount == 4)
        build(0)
        build(2)
        build(3)
        #expect(memo.buildCount == 4)
        build(1)
        #expect(memo.buildCount == 5)
    }

    @Test("Another cutoff, day start or time zone is another signal")
    func rulesAreInTheKey() {
        let memo = WeightSignalMemo()
        let readings = memoReadings(days: 30)
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        _ = WeightSignal.memoized(readings, cutoffMinutes: 660, dayStartHour: 0, calendar: memoUTC, in: memo)
        _ = WeightSignal.memoized(readings, cutoffMinutes: 600, dayStartHour: 0, calendar: memoUTC, in: memo)
        _ = WeightSignal.memoized(readings, cutoffMinutes: 660, dayStartHour: 3, calendar: memoUTC, in: memo)
        #expect(memo.buildCount == 3)
        let other = WeightSignal.memoized(readings, cutoffMinutes: 660, dayStartHour: 0, calendar: tokyo, in: memo)
        #expect(other.calendar.timeZone == tokyo.timeZone)
        #expect(memo.buildCount == 4)
    }
}
