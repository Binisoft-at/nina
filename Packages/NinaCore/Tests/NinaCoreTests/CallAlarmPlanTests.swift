import Foundation
import Testing
@testable import NinaCore

/// "Ring like an alarm": the evening check-in as an AlarmKit alarm – off until switched on (older
/// stored settings read as off), only rings in the next 36 hours, an unchanged alarm stays, a gone
/// or changed ring cancels its alarm (a changed one is set again), a ringing one is left alone.
/// Days and times are made up.
@Suite("Check-in alarms")
struct CallAlarmPlanTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    func day(_ offset: Int) -> DayKey { today.adding(days: offset, calendar: calendar) }

    func at(_ hour: Int, _ minute: Int = 0, day offset: Int = 0) -> Date {
        day(offset).date(minutes: hour * 60 + minute, calendar: calendar)
    }

    /// CallPlan's rings for today and the next two days at 20:30, `open` meals each.
    func rings(now: Date, open: [String] = ["breakfast", "lunch", "dinner"]) -> [CallPlan.Ring] {
        let logged = Set(["breakfast", "lunch", "dinner"]).subtracting(open)
        let days = (0..<CallPlan.windowDays).map { offset -> (DayKey, CallPlan.Day) in
            (day(offset), CallPlan.Day(day: day(offset), logged: logged, eaten: 600, goal: 2_400))
        }
        let input = CallPlan.Input(now: now, today: today, meals: MealSlot.defaults, settings: CallSettings(ring: true),
                                   device: .phone, canWorkOutMeals: true, days: Dictionary(uniqueKeysWithValues: days))
        return CallPlan.plan(input, calendar: calendar)
    }

    /// What the app keeps after applying `changes` (the alarms set get ids "new-<ring id>").
    func applied(_ changes: CallAlarmPlan.Changes) -> [CallAlarmPlan.Record] {
        changes.keep + changes.schedule.map { $0.record(alarmID: "new-" + $0.ringID) }
    }

    // MARK: The setting

    @Test func offUntilSwitchedOnAndOlderSettingsReadAsOff() {
        #expect(CallSettings().ringsAsAlarm == false)
        #expect(CallSettings(reading: { _ in nil }).ringsAsAlarm == false)
        // Settings stored by 1.9.0 (no alarm key yet) read as off, everything else as stored.
        let older: [String: Any] = [CallSettings.Key.ring: true, CallSettings.Key.minutes: 21 * 60,
                                    CallSettings.Key.littleLogged: false]
        let read = CallSettings(reading: { older[$0] })
        #expect(read.ring == true)
        #expect(read.minutes == 21 * 60)
        #expect(read.ringsWhenLittleLogged == false)
        #expect(read.ringsAsAlarm == false)
        // Stored and read back; a wrong type is off.
        var store: [String: Any] = [:]
        for item in CallSettings(ring: true, ringsAsAlarm: true).stored { store[item.key] = item.value }
        #expect(store[CallSettings.Key.ringAsAlarm] as? Bool == true)
        #expect(CallSettings(reading: { store[$0] }).ringsAsAlarm == true)
        #expect(CallSettings(reading: { $0 == CallSettings.Key.ringAsAlarm ? "yes" : nil }).ringsAsAlarm == false)
        // This device's own, like every check-in setting; the records have their own key.
        #expect(CallSettings.Key.all.contains(CallSettings.Key.ringAsAlarm))
        #expect(CallSettings.Key.ringAsAlarm.hasPrefix("nina.call."))
        #expect(CallAlarmPlan.recordsKey.hasPrefix("nina.call."))
        #expect(!CallSettings.Key.all.contains(CallAlarmPlan.recordsKey))
    }

    // MARK: Which rings become alarms

    @Test func onlyRingsInTheNext36HoursBecomeAlarms() {
        let now = at(12)
        let planned = rings(now: now)
        #expect(planned.map(\.day) == [day(0), day(1), day(2)])
        // Today 20:30 (8.5 h) and tomorrow 20:30 (32.5 h); the day after (56.5 h) waits as a notification.
        #expect(CallAlarmPlan.alarmRings(planned, now: now).map(\.day) == [day(0), day(1)])
        #expect(CallAlarmPlan.laterRings(planned, now: now).map(\.day) == [day(2)])
        // Every ring is one or the other, never both.
        #expect(CallAlarmPlan.alarmRings(planned, now: now).count + CallAlarmPlan.laterRings(planned, now: now).count == planned.count)
        // Exactly 36 hours ahead is still in; a ring whose time has come is neither.
        let edge = CallAlarmPlan.alarmRings(planned, now: at(20, 30, day: 1).addingTimeInterval(-CallAlarmPlan.horizon))
        #expect(edge.map(\.day).contains(day(1)))
        let past = planned[0]
        #expect(CallAlarmPlan.alarmRings([past], now: past.date).isEmpty)
        #expect(CallAlarmPlan.laterRings([past], now: past.date).isEmpty)
        // One alarm per ring id.
        #expect(CallAlarmPlan.alarmRings([past, past], now: now).count == 1)
    }

    @Test func theFirstPlanSetsTheNearRings() throws {
        let now = at(12)
        let changes = CallAlarmPlan.changes(rings: rings(now: now), records: [], meals: MealSlot.defaults, now: now)
        #expect(changes.cancel.isEmpty)
        #expect(changes.keep.isEmpty)
        #expect(changes.schedule.map(\.ringID) == ["nina.call.2030-03-14", "nina.call.2030-03-15"])
        let first = try #require(changes.schedule.first)
        #expect(first.date == at(20, 30))
        #expect(first.title == "Check-in with Nina – 3 meals are still open")
        #expect(!changes.isEmpty)
    }

    // MARK: No churn

    @Test func anUnchangedAlarmStays() {
        let now = at(12)
        let first = CallAlarmPlan.changes(rings: rings(now: now), records: [], meals: MealSlot.defaults, now: now)
        let records = applied(first)
        // The next reschedule (a minute later, or after logging a snack) changes nothing.
        let again = CallAlarmPlan.changes(rings: rings(now: at(12, 1)), records: records, meals: MealSlot.defaults, now: at(12, 1),
                                          scheduled: Set(records.map(\.alarmID)))
        #expect(again.isEmpty)
        #expect(again.keep == records)
        // Still the same set while AlarmKit can't be read.
        #expect(CallAlarmPlan.changes(rings: rings(now: at(12, 1)), records: records, meals: MealSlot.defaults, now: at(12, 1)).isEmpty)
    }

    // MARK: Gone or changed

    @Test func loggingTheOpenMealsCancelsTheirAlarm() throws {
        let now = at(12)
        let records = applied(CallAlarmPlan.changes(rings: rings(now: now), records: [], meals: MealSlot.defaults, now: now))
        // Today's meals logged on this iPhone: CallPlan has no ring for today any more, so its
        // alarm goes; tomorrow's stays as it is.
        let tomorrow = rings(now: at(19)).filter { $0.day != today }
        let changes = CallAlarmPlan.changes(rings: tomorrow, records: records, meals: MealSlot.defaults, now: at(19),
                                            scheduled: Set(records.map(\.alarmID)))
        #expect(changes.cancel == ["new-nina.call.2030-03-14"])
        #expect(changes.schedule.isEmpty)
        #expect(changes.keep.map(\.ringID) == ["nina.call.2030-03-15"])
        // Check-ins switched off (no rings): every alarm still ahead goes.
        let off = CallAlarmPlan.changes(rings: [], records: records, meals: MealSlot.defaults, now: at(19))
        #expect(Set(off.cancel) == Set(records.map(\.alarmID)))
        #expect(off.keep.isEmpty)
    }

    @Test func aChangedRingIsCancelledAndSetAgain() throws {
        let now = at(12)
        let records = applied(CallAlarmPlan.changes(rings: rings(now: now), records: [], meals: MealSlot.defaults, now: now))
        // Breakfast and lunch logged: same time, new line → cancelled and set again with it.
        let fewer = rings(now: at(15), open: ["dinner"])
        let changed = CallAlarmPlan.changes(rings: fewer, records: records, meals: MealSlot.defaults, now: at(15))
        #expect(changed.cancel == records.map(\.alarmID))
        #expect(changed.schedule.map(\.title) == ["Check-in with Nina – Dinner is still open", "Check-in with Nina – Dinner is still open"])
        #expect(changed.keep.isEmpty)
        // A new time (Settings → Time 21:00): same line, other time → set again.
        let moved = records.map { record -> CallPlan.Ring in
            var ring = rings(now: now).first { $0.id == record.ringID }!
            ring.date = ring.date.addingTimeInterval(30 * 60)
            return ring
        }
        let retimed = CallAlarmPlan.changes(rings: moved, records: records, meals: MealSlot.defaults, now: at(15))
        #expect(retimed.cancel == records.map(\.alarmID))
        #expect(retimed.schedule.map(\.date) == moved.map(\.date))
    }

    @Test func aRingingAlarmIsLeftAloneAndForgottenLater() {
        let now = at(12)
        let records = applied(CallAlarmPlan.changes(rings: rings(now: now), records: [], meals: MealSlot.defaults, now: now))
        // 20:35: today's alarm may be ringing – never cancelled by a plan, even though its ring is
        // no longer planned (its time has passed).
        let ringing = CallAlarmPlan.changes(rings: rings(now: at(20, 35)), records: records, meals: MealSlot.defaults, now: at(20, 35))
        #expect(ringing.isEmpty)
        #expect(ringing.keep == records)
        // An hour later it is forgotten without a cancel (AlarmKit removes a stopped one itself).
        let after = CallAlarmPlan.changes(rings: rings(now: at(21, 40)), records: records, meals: MealSlot.defaults, now: at(21, 40))
        #expect(after.cancel.isEmpty)
        #expect(after.keep.map(\.ringID) == ["nina.call.2030-03-15"])
    }

    @Test func alarmKitsOwnListWins() {
        let now = at(12)
        let records = applied(CallAlarmPlan.changes(rings: rings(now: now), records: [], meals: MealSlot.defaults, now: now))
        // Today's alarm isn't in AlarmKit any more: set again. An alarm no record knows: cancelled.
        let scheduled: Set<String> = ["new-nina.call.2030-03-15", "stray"]
        let changes = CallAlarmPlan.changes(rings: rings(now: at(13)), records: records, meals: MealSlot.defaults, now: at(13),
                                            scheduled: scheduled)
        #expect(changes.cancel == ["stray"])
        #expect(changes.schedule.map(\.ringID) == ["nina.call.2030-03-14"])
        #expect(changes.keep.map(\.ringID) == ["nina.call.2030-03-15"])
        // Two records for one ring (never written, but read): one stays, the other goes.
        let twice = records + [CallAlarmPlan.Record(ringID: records[0].ringID, alarmID: "twin", date: records[0].date,
                                                    title: records[0].title)]
        let deduped = CallAlarmPlan.changes(rings: rings(now: at(13)), records: twice, meals: MealSlot.defaults, now: at(13))
        #expect(deduped.cancel == ["twin"])
        #expect(deduped.schedule.isEmpty)
    }

    // MARK: Texts and storage

    @Test func theAlarmSaysWhatIsOpenInOneLine() throws {
        let ring = try #require(rings(now: at(12), open: ["dinner"]).first)
        #expect(CallAlarmPlan.title(ring, meals: MealSlot.defaults) == "Check-in with Nina – Dinner is still open")
        // The diary's own meal names.
        var meals = MealSlot.defaults
        meals[2].name = "Abendessen"
        #expect(CallAlarmPlan.title(ring, meals: meals) == "Check-in with Nina – Abendessen is still open")
        var two = ring
        two.open = ["lunch", "dinner"]
        #expect(CallAlarmPlan.title(two, meals: []) == "Check-in with Nina – Lunch and Dinner are still open")
        var none = ring
        none.open = []
        #expect(CallAlarmPlan.title(none, meals: MealSlot.defaults) == "Check-in with Nina – anything missing today?")
        var own = ring
        own.open = ["jause"]
        #expect(CallAlarmPlan.title(own, meals: MealSlot.defaults) == "Check-in with Nina – jause is still open")
        // "check-in", never "call", on system surfaces.
        for line in [ring, two, none].map({ CallAlarmPlan.title($0, meals: MealSlot.defaults) }) {
            #expect(!line.lowercased().contains("call"))
        }
    }

    @Test func recordsReadBackWhatWasStored() {
        let records = [CallAlarmPlan.Record(ringID: "nina.call.2030-03-14", alarmID: "9D3C2B1A-0000-4000-8000-000000000001",
                                            date: at(20, 30), title: "Check-in with Nina – Dinner is still open")]
        #expect(CallAlarmPlan.decode(CallAlarmPlan.encode(records)) == records)
        #expect(CallAlarmPlan.decode(nil).isEmpty)
        #expect(CallAlarmPlan.decode(Data("not json".utf8)).isEmpty)
        #expect(CallAlarmPlan.decode(CallAlarmPlan.encode([])).isEmpty)
    }
}
