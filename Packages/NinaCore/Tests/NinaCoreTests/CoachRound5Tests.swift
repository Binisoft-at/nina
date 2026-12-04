import Foundation
import Testing
@testable import NinaCore

// Round 5 coach fixes. Made-up people and numbers: weights around 72–80 kg, 2,200–2,600 kcal,
// days in 2030.

private func r5Calendar(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
}

private let r5UTC = r5Calendar("UTC")
private let r5Vienna = r5Calendar("Europe/Vienna")
private let r5Tokyo = r5Calendar("Asia/Tokyo")
private let r5NewYork = r5Calendar("America/New_York")

private func r5Day(_ raw: String) -> DayKey { DayKey(raw)! }

/// The day arithmetic as `Calendar` does it (what DayKey did before it counted days itself).
private func r5CalendarAdding(_ day: DayKey, _ days: Int, _ calendar: Calendar) -> DayKey {
    let noon = calendar.date(byAdding: .hour, value: 12, to: day.date(calendar: calendar))!
    return DayKey(date: calendar.date(byAdding: .day, value: days, to: noon)!, calendar: calendar)
}

@Suite("Round 5: day arithmetic and the weight signal built once")
struct CoachRound5SpeedTests {
    @Test("Counting days gives what the calendar gives, in every time zone")
    func dayNumbersMatchTheCalendar() {
        let starts = ["1999-12-31", "2000-02-28", "2024-02-29", "2030-03-30", "2030-10-26", "2030-12-31", "2100-02-28"].map(r5Day)
        for calendar in [r5UTC, r5Vienna, r5Tokyo, r5NewYork] {
            for start in starts {
                for offset in [-400, -366, -31, -7, -1, 0, 1, 2, 7, 28, 365, 1500] {
                    let fast = start.adding(days: offset, calendar: calendar)
                    #expect(fast == r5CalendarAdding(start, offset, calendar), "\(start) + \(offset)")
                    #expect(start.days(to: fast, calendar: calendar) == offset)
                    let gregorian = calendar.component(.weekday, from: fast.date(calendar: calendar))
                    #expect(fast.weekday(calendar: calendar) == (gregorian == 1 ? 7 : gregorian - 1))
                }
            }
        }
        // A day past the month's end counts on, as the calendar reads it.
        #expect(r5Day("2030-02-31").adding(days: 0, calendar: r5UTC) == r5Day("2030-03-03"))
        #expect(DayKey(year: 2030, month: 1, day: 7).rawValue == "2030-01-07")
        let range = DayKey.range(r5Day("2030-02-26"), through: r5Day("2030-03-02"), calendar: r5Vienna)
        #expect(range.map(\.rawValue) == ["2030-02-26", "2030-02-27", "2030-02-28", "2030-03-01", "2030-03-02"])
        #expect(DayKey.range(r5Day("2030-03-02"), through: r5Day("2030-03-01"), calendar: r5UTC).isEmpty)
    }

    @Test("The same readings give the same signal without building it again")
    func memoizedSignal() {
        let start = r5Day("2030-01-07")
        let readings = (0..<40).map { offset -> WeightSignal.Reading in
            let day = start.adding(days: offset, calendar: r5UTC)
            return WeightSignal.Reading(day: day, time: day.date(minutes: 7 * 60, calendar: r5UTC), kilograms: 76 + Double(offset) * 0.02)
        }
        let memo = WeightSignalMemo()
        func signal(_ list: [WeightSignal.Reading], cutoff: Int = 660, calendar: Calendar = r5UTC) -> WeightSignal {
            WeightSignal.memoized(list, cutoffMinutes: cutoff, dayStartHour: 0, calendar: calendar, in: memo)
        }
        let first = signal(readings)
        let again = signal(Array(readings))
        #expect(again == first)
        #expect(memo.buildCount == 1)
        #expect(first == WeightSignal(readings, cutoffMinutes: 660, calendar: r5UTC))
        // Another reading, another cutoff or another time zone builds a new one.
        var more = readings
        let next = start.adding(days: 40, calendar: r5UTC)
        more.append(WeightSignal.Reading(day: next, time: next.date(minutes: 420, calendar: r5UTC), kilograms: 76.9))
        let newer = signal(more)
        #expect(newer.days.count == first.days.count + 1)
        #expect(memo.buildCount == 2)
        #expect(signal(more, cutoff: 600).cutoffMinutes == 600)
        #expect(signal(more, cutoff: 600, calendar: r5Tokyo).calendar.timeZone == r5Tokyo.timeZone)
        #expect(memo.buildCount == 4)
        _ = signal(more, cutoff: 600, calendar: r5Tokyo)
        #expect(memo.buildCount == 4)
    }
}
