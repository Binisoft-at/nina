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

/// Daily weigh-ins at `hour` on the clock of `zone` from `start` for `days` days, typed there (with
/// the zone's marker when `marked`).
private func r5Typed(from start: String, days: Int, hour: Int = 7, in zone: Calendar, marked: Bool = true,
                     kilograms: (Int) -> Double = { 76 + Double($0) * 0.03 }) -> [WeightSignal.Reading] {
    (0..<days).map { offset in
        let day = r5Day(start).adding(days: offset, calendar: zone)
        let time = day.date(minutes: hour * 60, calendar: zone)
        let note = marked ? WeighInZone.stamped("", time: time, timeZone: zone.timeZone) : ""
        return WeightSignal.Reading(day: day, time: time, kilograms: kilograms(offset), note: note)
    }
}

private func r5GainPlan(start: String) -> CoachPlan {
    CoachPlan(phases: [CoachPlan.Phase(id: "1", goal: .gain, start: r5Day(start), rateMin: 0.15, rateMax: 0.25,
                                       startedAt: Date(timeIntervalSince1970: 1_900_000_000), status: .active)])
}

@Suite("Round 5: weigh-ins keep the clock they were typed by")
struct CoachRound5TimeZoneTests {
    @Test("The marker: written, read, hidden and kept")
    func marker() {
        #expect(WeighInZone.marker(offsetSeconds: 3600) == "#utc+01:00")
        #expect(WeighInZone.marker(offsetSeconds: -5 * 3600) == "#utc-05:00")
        #expect(WeighInZone.marker(offsetSeconds: 5 * 3600 + 45 * 60) == "#utc+05:45")
        #expect(WeighInZone.offset(in: "Hotel scale #travel #UTC-05:00") == -18_000)
        #expect(WeighInZone.offset(in: "#utc+1:00") == nil)
        #expect(WeighInZone.offset(in: "#utc+20:00") == nil)
        #expect(WeighInZone.offset(in: "no marker") == nil)
        #expect(WeighInZone.visible("Hotel scale #travel #utc-05:00") == "Hotel scale #travel")
        #expect(WeighInZone.stamped("Hotel scale", offsetSeconds: 9 * 3600) == "Hotel scale #utc+09:00")
        #expect(WeighInZone.stamped("Hotel scale #utc-05:00", offsetSeconds: 3600) == "Hotel scale #utc+01:00")
        #expect(WeighInZone.stamped("", offsetSeconds: 0) == "#utc+00:00")
        // The settings file's weight keeps the note that marks it as history.
        #expect(WeighInZone.stamped("import", offsetSeconds: 3600) == "import")
        #expect(HealthWeightSync.isImported(note: WeighInZone.stamped(HealthWeightSync.importedNote("old"), offsetSeconds: 3600)))
        #expect(WeighInZone.keeping(markerOf: "#salty #utc-05:00", in: "#salty #travel") == "#salty #travel #utc-05:00")
        #expect(WeighInZone.keeping(markerOf: "#utc-05:00", in: "x #utc+09:00") == "x #utc+09:00")
        #expect(WeighInZone.keeping(markerOf: "", in: "x") == "x")
        // The tags sheet and the weigh-in list never show it.
        #expect(WeightSignal.Tag.note("Hotel #salty #utc-05:00", setting: [.travel]) == "Hotel #travel")
        #expect(WeightSignal.Tag.parse("#salty #utc-05:00") == [.salty])
        // The clock where it was typed: 07:00 in New York is 13:00 in Vienna.
        let day = r5Day("2030-01-14")
        let time = day.date(minutes: 7 * 60, calendar: r5NewYork)
        #expect(WeighInZone.clockMinutes(of: time, note: "#utc-05:00", calendar: r5Vienna) == 7 * 60)
        #expect(WeighInZone.clockMinutes(of: time, note: "", calendar: r5Vienna) == 13 * 60)
    }

    @Test("A 07:00 weigh-in typed in New York stays a morning weight in Vienna and Tokyo")
    func typedAbroadStaysMorning() {
        let readings = r5Typed(from: "2030-01-07", days: 14, in: r5NewYork)
        for calendar in [r5NewYork, r5Vienna, r5Tokyo] {
            let signal = WeightSignal(readings, calendar: calendar)
            #expect(signal.mornings.count == 14, "\(calendar.timeZone.identifier)")
            #expect(signal.others.isEmpty)
            #expect(signal.average(on: r5Day("2030-01-20")).isValid)
        }
        // A late weigh-in stays late wherever it is read: 13:00 in New York is no morning weight.
        let late = r5Typed(from: "2030-01-07", days: 3, hour: 13, in: r5NewYork)
        #expect(WeightSignal(late, calendar: r5Tokyo).mornings.isEmpty)
        #expect(WeightSignal(late, calendar: r5UTC).mornings.isEmpty)
    }

    @Test("Weigh-ins from home typed before the marker existed stay morning weights abroad")
    func olderWeighInsFollowTheUsualZone() {
        // 60 days of 07:00 weigh-ins at home without a marker, then a week with it.
        let old = r5Typed(from: "2030-06-01", days: 60, in: r5Vienna, marked: false)
        let marked = r5Typed(from: "2030-07-31", days: 7, in: r5Vienna, kilograms: { 77.8 + Double($0) * 0.03 })
        let readings = old + marked
        let plan = r5GainPlan(start: "2030-06-01")
        let last = r5Day("2030-08-06")
        let home = WeightSignal(readings, calendar: r5Vienna)
        let tokyo = WeightSignal(readings, calendar: r5Tokyo)
        #expect(home.mornings.count == 67)
        #expect(tokyo.mornings.count == 67)
        #expect(tokyo.rate(on: last, plan: plan).value != nil)
        #expect(abs((tokyo.rate(on: last, plan: plan).value ?? 0) - (home.rate(on: last, plan: plan).value ?? 99)) < 1e-9)
        // Without any weigh-in that knows its zone nothing changes: the calendar's clock, as before.
        #expect(WeightSignal(old, calendar: r5Tokyo).mornings.isEmpty)
        // Close to the usual zone (summer time at home) the calendar's clock stays: an 11:00 weigh-in
        // in July stays after the cutoff, a winter marker doesn't make it 10:00.
        let winter = r5Typed(from: "2030-01-07", days: 30, in: r5Vienna)
        let summerLate = r5Typed(from: "2030-07-01", days: 5, hour: 11, in: r5Vienna, marked: false)
        let mixed = WeightSignal(winter + summerLate, calendar: r5Vienna)
        #expect(mixed.mornings.count == 30)
        #expect(mixed.others.count == 5)
    }

    @Test("A Health weigh-in that says where it was taken is read on that clock")
    func healthTimeZone() {
        let day = r5Day("2030-03-04")
        let time = day.date(minutes: 7 * 60, calendar: r5Vienna)
        let plain = WeightSignal.Reading(time: time, kilograms: 76, calendar: r5Tokyo)
        let zoned = WeightSignal.Reading(time: time, kilograms: 76, calendar: r5Tokyo, timeZone: r5Vienna.timeZone)
        #expect(plain.minutes(calendar: r5Tokyo) == 15 * 60)
        #expect(zoned.day == day)
        #expect(zoned.minutes(calendar: r5Tokyo) == 7 * 60)
        #expect(zoned.isMorning(calendar: r5Tokyo))
        // A day that starts at 3:00: 01:30 still counts for the evening before, on the reading's clock.
        let night = r5Day("2030-03-05").date(minutes: 90, calendar: r5Vienna)
        let late = WeightSignal.Reading(time: night, kilograms: 76, dayStartHour: 3, calendar: r5Tokyo, timeZone: r5Vienna.timeZone)
        #expect(late.day == day)
        #expect(late.minutes(dayStartHour: 3, calendar: r5Tokyo) == 1530)
    }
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
