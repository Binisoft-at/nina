import Foundation

// "Ring like an alarm" (docs/CALL.md): the evening check-in can ring as an alarm (Apple's AlarmKit,
// iPhone and iPad) instead of a notification – also on silent and in a Focus, on the Lock Screen,
// in StandBy and on a paired Apple Watch, with the system's stop control and Talk to Nina. Off until
// switched on on this device (`CallSettings.ringsAsAlarm`) and only once the device allows Nina's
// alarms. `CallPlan` still decides when a check-in rings; this plan only turns its rings into
// alarms. Like the notifications it is worked out again on every reschedule, so logging the open
// meal on this iPhone cancels the alarm – and since that happens often, an alarm that didn't change
// stays as it is (no cancel-and-set-again churn).
//
// Rules:
// - Only rings in the next 36 hours become alarms (`horizon`); later ones stay notifications until
//   a reschedule brings them that close (the nightly background refresh, or opening Nina).
// - An alarm Nina set before (`Record`, device-only under `recordsKey`, never synced) stays while
//   its ring is still planned at the same time with the same title; a ring that is gone or changed
//   cancels it, and a changed one is set again.
// - An alarm whose time has come is never cancelled by a plan (it may be ringing right now): it is
//   forgotten an hour later (AlarmKit itself removes a one-shot alarm once it was stopped).
// - Alarms of Nina's that no record knows (an alarm set just before the app ended) are cancelled.

/// Which check-in alarms to cancel and which to set, as plain values.
public enum CallAlarmPlan {
    /// The alarms Nina set, in UserDefaults (device-only, never synced, never in a backup's
    /// settings): JSON of `[Record]`.
    public static let recordsKey = "nina.call.alarms"
    /// Rings at most this far ahead become alarms (seconds; 36 hours).
    public static let horizon: TimeInterval = 36 * 3600
    /// An alarm whose time has passed is left alone this long – it may be ringing (seconds).
    public static let ringingTime: TimeInterval = 3600

    /// An alarm Nina set: for which ring, AlarmKit's id, when and with which title.
    public struct Record: Codable, Equatable, Sendable {
        public var ringID: String
        /// The alarm's UUID as text.
        public var alarmID: String
        public var date: Date
        public var title: String

        public init(ringID: String, alarmID: String, date: Date, title: String) {
            self.ringID = ringID
            self.alarmID = alarmID
            self.date = date
            self.title = title
        }
    }

    /// An alarm to set: the app picks its id and keeps a `Record` once AlarmKit took it.
    public struct Wanted: Equatable, Sendable {
        public var ringID: String
        public var date: Date
        /// The alarm's one line (`title(_:meals:)`).
        public var title: String

        public init(ringID: String, date: Date, title: String) {
            self.ringID = ringID
            self.date = date
            self.title = title
        }

        public func record(alarmID: String) -> Record {
            Record(ringID: ringID, alarmID: alarmID, date: date, title: title)
        }
    }

    /// What a reschedule does to the alarms.
    public struct Changes: Equatable, Sendable {
        /// Alarm ids to cancel.
        public var cancel: [String] = []
        /// Alarms to set, earliest first.
        public var schedule: [Wanted] = []
        /// The records that stay (the ones set now are added by the app).
        public var keep: [Record] = []

        public init(cancel: [String] = [], schedule: [Wanted] = [], keep: [Record] = []) {
            self.cancel = cancel
            self.schedule = schedule
            self.keep = keep
        }

        /// Nothing to tell AlarmKit.
        public var isEmpty: Bool { cancel.isEmpty && schedule.isEmpty }
    }

    // MARK: Which rings

    /// The rings that become alarms now: still ahead and at most `horizon` away, one per ring id.
    public static func alarmRings(_ rings: [CallPlan.Ring], now: Date) -> [CallPlan.Ring] {
        var seen: Set<String> = []
        return rings.filter { ring in
            guard ring.date > now, ring.date.timeIntervalSince(now) <= horizon, !seen.contains(ring.id) else { return false }
            seen.insert(ring.id)
            return true
        }
        .sorted { $0.date < $1.date }
    }

    /// The rings further ahead than `horizon`: they stay notifications until a reschedule brings
    /// them close enough (so a day the app doesn't run still gets its check-in).
    public static func laterRings(_ rings: [CallPlan.Ring], now: Date) -> [CallPlan.Ring] {
        rings.filter { $0.date.timeIntervalSince(now) > horizon }
    }

    // MARK: The plan

    /// What to cancel, set and keep for `rings` (CallPlan's, for this device) at `now`. `scheduled`:
    /// the ids AlarmKit still holds as scheduled (not ringing), nil when they couldn't be read – a
    /// record whose alarm isn't there any more is set again, and an alarm no record knows is
    /// cancelled.
    public static func changes(rings: [CallPlan.Ring], records: [Record], meals: [MealSlot], now: Date,
                               scheduled: Set<String>? = nil) -> Changes {
        var wanted = alarmRings(rings, now: now).map { ring in
            Wanted(ringID: ring.id, date: ring.date, title: title(ring, meals: meals))
        }
        var changes = Changes()
        for record in records {
            if record.date <= now {
                // Its time has come: it may be ringing – left alone, forgotten after `ringingTime`.
                if now.timeIntervalSince(record.date) < ringingTime { changes.keep.append(record) }
                continue
            }
            if let scheduled, !scheduled.contains(record.alarmID) {
                // Gone from AlarmKit (removed elsewhere): forgotten, set again below if still wanted.
                continue
            }
            if let index = wanted.firstIndex(where: { matches($0, record) }) {
                wanted.remove(at: index)
                changes.keep.append(record)
            } else {
                changes.cancel.append(record.alarmID)
            }
        }
        if let scheduled {
            let known = Set(records.map(\.alarmID))
            changes.cancel += scheduled.subtracting(known).sorted()
        }
        changes.schedule = wanted
        return changes
    }

    /// The same ring at the same time (to the second) with the same line.
    static func matches(_ wanted: Wanted, _ record: Record) -> Bool {
        wanted.ringID == record.ringID && abs(wanted.date.timeIntervalSince(record.date)) < 1 && wanted.title == record.title
    }

    // MARK: Texts (system surfaces: English, "check-in", never "call")

    /// The alarm's one line: "Check-in with Nina – Dinner is still open", "… – Lunch and Dinner are
    /// still open", "… – 3 meals are still open", or, with every main meal logged but little
    /// eaten, "… – anything missing today?". `meals`: the diary's meals (their names).
    public static func title(_ ring: CallPlan.Ring, meals: [MealSlot]) -> String {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        let names = ring.open.map { id in
            slots.first(where: { $0.id == id })?.name ?? MealSlot.defaults.first(where: { $0.id == id })?.name ?? id
        }
        return ring.title + " – " + openLine(names)
    }

    static func openLine(_ names: [String]) -> String {
        switch names.count {
        case 0: "anything missing today?"
        case 1: "\(names[0]) is still open"
        case 2: "\(names[0]) and \(names[1]) are still open"
        default: "\(names.count) meals are still open"
        }
    }

    // MARK: Storage

    public static func encode(_ records: [Record]) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(records)
    }

    /// The stored records; nothing stored or unreadable: none.
    public static func decode(_ data: Data?) -> [Record] {
        guard let data, let records = try? JSONDecoder().decode([Record].self, from: data) else { return [] }
        return records
    }
}
