import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

// Two devices and the sync delay: a day type, check or event cleared on one device while another
// device, offline, still had an older mark (SYNC-10), across the 30-day trash. Made-up values.

private let start = Date(timeIntervalSince1970: 1_894_006_800) // Mon 2030-01-07 09:00 UTC

/// `days` and `hours` after the start.
private func at(_ days: Double, hours: Double = 0) -> Date {
    start.addingTimeInterval(days * 86_400 + hours * 3_600)
}

/// A day mark as the store keeps it (a class, like the SwiftData record the sweep changes).
private final class Mark {
    let day: String
    var key: String
    var modifiedAt: Date
    var deletedAt: Date?

    init(day: String = "2030-01-08", key: String, modifiedAt: Date, deletedAt: Date? = nil) {
        self.day = day
        self.key = key
        self.modifiedAt = modifiedAt
        self.deletedAt = deletedAt
    }

    /// A clear: moved to the trash when it was changed.
    static func cleared(day: String = "2030-01-08", key: String, at time: Date) -> Mark {
        Mark(day: day, key: key, modifiedAt: time, deletedAt: time)
    }

    var state: String { "\(key) \(modifiedAt.timeIntervalSince1970) \(deletedAt?.timeIntervalSince1970 ?? -1)" }
}

/// One device's store of day marks: day types are one per day, checks and events one per day and
/// key (`DayMark.newestWinsGroup`). `sweep` is the daily trash sweep (`NinaStore.purgeExpired`).
private struct Store {
    var marks: [Mark] = []
    /// Checks and events group by day and key; day types by day.
    var byKey = false
    /// `NinaStore.purgeDays`: Recently Deleted's 30 days and two more.
    static let purge = TrashPolicy(keepDays: 32)

    var group: (Mark) -> String {
        let byKey = self.byKey
        return { (mark: Mark) -> String in byKey ? "\(mark.day)|\(mark.key)" : mark.day }
    }

    /// What the readers show: the winning live marks (`DayMarks.newest`), by group.
    var shown: [String: String] {
        let group = self.group
        var result: [String: String] = [:]
        for mark in DayMarks.newest(marks, group: group, modifiedAt: { $0.modifiedAt }, isTrashed: { $0.deletedAt != nil }) {
            result[group(mark)] = mark.key
        }
        return result
    }

    /// The sweep: the live marks a newer clear hides go to the trash with the clear's time, then
    /// whatever is 32 days in the trash is deleted for good.
    mutating func sweep(now: Date, handOn: Bool = true) {
        if handOn {
            let hidden = DayMarks.hidden(marks, group: group, modifiedAt: { $0.modifiedAt }, isTrashed: { $0.deletedAt != nil })
            for item in hidden {
                item.mark.deletedAt = now
                item.mark.modifiedAt = item.clearedAt
            }
        }
        marks.removeAll { Store.purge.isExpired(deletedAt: $0.deletedAt, now: now) }
    }

    /// A day type picked by hand on this device (`NinaStore.writeMark`): the live marks a newer
    /// clear hides go to the trash with the clear's time (outside Undo), then the newest live mark
    /// is edited, or a new one is added. Returns what Undo needs: the edited mark and its key
    /// before, or the added mark.
    mutating func pick(_ key: String, at time: Date, day: String = "2030-01-08") -> (edited: (mark: Mark, key: String)?, added: Mark?) {
        let group = self.group
        let ofDay = marks.filter { $0.day == day }
        for item in DayMarks.hidden(ofDay, group: group, modifiedAt: { $0.modifiedAt }, isTrashed: { $0.deletedAt != nil }) {
            item.mark.deletedAt = time
            item.mark.modifiedAt = item.clearedAt
        }
        if let keep = ofDay.filter({ $0.deletedAt == nil }).max(by: { $0.modifiedAt < $1.modifiedAt }) {
            let before = keep.key
            keep.key = key
            keep.modifiedAt = time
            return (edited: (mark: keep, key: before), added: nil)
        }
        let added = Mark(day: day, key: key, modifiedAt: time)
        marks.append(added)
        return (edited: nil, added: added)
    }
}

@Suite("Cleared day marks survive the trash")
struct ClearedDayMarkTests {
    /// The watch sets Tennis offline at 9:30; at 10:00 the phone puts the day back to the
    /// schedule (its Gym mark goes to the trash). The watch's mark arrives on day 3.
    private func clearedDay() -> (store: Store, watch: Mark) {
        var store = Store()
        store.marks.append(Mark.cleared(key: "gym", at: at(0, hours: 1)))
        let watch = Mark(key: "tennis", modifiedAt: at(0, hours: 0.5))
        store.marks.append(watch)
        return (store, watch)
    }

    @Test func aClearSurvivesThePurge() {
        let day = clearedDay()
        var store = day.store
        let watch = day.watch
        #expect(store.shown.isEmpty) // the newer clear wins
        // Reading changes nothing.
        let before = store.marks.map(\.state)
        _ = store.shown
        _ = DayMarks.dayTypes(store.marks.map { (day: $0.day, key: $0.key, modifiedAt: $0.modifiedAt, isTrashed: $0.deletedAt != nil) })
        #expect(store.marks.map(\.state) == before)

        // The sweep on day 3 moves the hidden mark to the trash with the clear's time.
        store.sweep(now: at(3))
        #expect(watch.deletedAt == at(3))
        #expect(watch.modifiedAt == at(0, hours: 1))
        #expect(store.shown.isEmpty)
        // Day 33: the clear is deleted for good, the day stays cleared.
        store.sweep(now: at(33))
        #expect(store.marks.count == 1)
        #expect(store.shown.isEmpty)
        // Day 36: everything is gone – the store doesn't keep clears forever.
        store.sweep(now: at(36))
        #expect(store.marks.isEmpty)
        #expect(store.shown.isEmpty)

        // Before this fix the purge alone let the older offline mark win again.
        var old = clearedDay().store
        old.sweep(now: at(33), handOn: false)
        #expect(old.shown == ["2030-01-08": "tennis"])
    }

    @Test func aMarkMadeAfterTheClearStillWins() {
        var store = clearedDay().store
        store.sweep(now: at(3))
        // A device offline since day 2 set Rest after the clear; it arrives on day 10, after the
        // sweep: the hidden mark keeps the clear's time, not the sweep's, so Rest wins.
        store.marks.append(Mark(key: "rest", modifiedAt: at(2)))
        #expect(store.shown == ["2030-01-08": "rest"])
        store.sweep(now: at(10))
        store.sweep(now: at(40))
        #expect(store.shown == ["2030-01-08": "rest"])
        #expect(store.marks.count == 1)
    }

    @Test func aPickOverAHiddenMarkStartsAFreshOne() throws {
        // The phone has its clear and the watch's older Tennis, so the day reads as the schedule.
        // Rest picked at 11:00 doesn't take over the watch's record: that one goes to the trash
        // with the clear's time and Rest is a new mark.
        let day = clearedDay()
        var store = day.store
        let picked = store.pick("rest", at: at(0, hours: 2))
        #expect(picked.edited == nil)
        #expect(day.watch.deletedAt == at(0, hours: 2))
        #expect(day.watch.modifiedAt == at(0, hours: 1))
        #expect(store.shown == ["2030-01-08": "rest"])
        // Undo moves Rest to the trash: the day is back to the schedule, not to the watch's Tennis.
        let added = try #require(picked.added)
        added.deletedAt = at(0, hours: 2.1)
        added.modifiedAt = at(0, hours: 2.1)
        #expect(store.shown.isEmpty)
        // A later pick with nothing hidden edits the newest live mark as before.
        var plain = Store(marks: [Mark(key: "gym", modifiedAt: at(0))])
        let edited = plain.pick("tennis", at: at(1))
        #expect(edited.edited?.key == "gym")
        #expect(plain.shown == ["2030-01-08": "tennis"])
        #expect(plain.marks.count == 1)
    }

    @Test func tiesAndOlderClearsAreLeftAlone() {
        // Picking another type trashes the copies at the same moment: the kept mark wins the tie
        // and nothing is hidden.
        var tie = Store(marks: [Mark.cleared(key: "gym", at: at(1)), Mark(key: "tennis", modifiedAt: at(1))])
        #expect(DayMarks.hidden(tie.marks, group: tie.group, modifiedAt: { $0.modifiedAt }, isTrashed: { $0.deletedAt != nil }).isEmpty)
        tie.sweep(now: at(40))
        #expect(tie.shown == ["2030-01-08": "tennis"])

        // A clear a newer mark superseded hides nothing and is deleted as usual.
        var superseded = Store(marks: [Mark(key: "gym", modifiedAt: at(0)), Mark.cleared(key: "gym", at: at(1)),
                                       Mark(key: "tennis", modifiedAt: at(2))])
        superseded.sweep(now: at(5))
        #expect(superseded.marks.filter { $0.deletedAt == nil }.count == 2) // the older live mark isn't the sweep's business
        superseded.sweep(now: at(40))
        #expect(superseded.marks.count == 2)
        #expect(superseded.shown == ["2030-01-08": "tennis"])

        // A clear that hides nothing is deleted as usual; the day stays as it was (cleared).
        var alone = Store(marks: [Mark.cleared(key: "gym", at: at(1))])
        alone.sweep(now: at(5))
        alone.sweep(now: at(40))
        #expect(alone.marks.isEmpty)
        #expect(alone.shown.isEmpty)
    }

    @Test func checksAndEventsGoByDayAndKey() {
        // Creatine ticked offline at 9:00, opened again on the phone at 10:00; Vitamin D's older
        // tick and the next day's tick stay.
        var store = Store(byKey: true)
        let offline = Mark(key: "creatine", modifiedAt: at(0))
        store.marks = [offline, Mark.cleared(key: "creatine", at: at(0, hours: 1)),
                       Mark(key: "vitd", modifiedAt: at(-1)), Mark(day: "2030-01-09", key: "creatine", modifiedAt: at(0))]
        store.sweep(now: at(1))
        #expect(offline.deletedAt == at(1))
        #expect(offline.modifiedAt == at(0, hours: 1))
        #expect(store.marks.filter { $0.deletedAt == nil }.map(\.key).sorted() == ["creatine", "vitd"])
        store.sweep(now: at(40))
        #expect(store.shown == ["2030-01-08|vitd": "vitd", "2030-01-09|creatine": "creatine"])
    }

    @Test func theSweepIsIdempotent() {
        var store = clearedDay().store
        store.marks.append(Mark(key: "rest", modifiedAt: at(0, hours: 0.2)))
        store.sweep(now: at(3))
        let once = store.marks.map(\.state)
        store.sweep(now: at(3))
        store.sweep(now: at(4))
        #expect(store.marks.map(\.state) == once)
        // Both hidden marks carry the same clear.
        #expect(store.marks.filter { $0.key != "gym" }.allSatisfy { $0.modifiedAt == at(0, hours: 1) && $0.deletedAt == at(3) })
    }

    /// The rule for a device that was offline for weeks: a clear is remembered while it is in the
    /// trash (32 days), and handed on to every older mark that arrives in that time, which then
    /// stays in the trash 32 days from its arrival. An older mark that arrives after that is
    /// taken as it is. A newer one always wins.
    @Test func aDeviceOfflineForWeeks() {
        // The phone clears the day at 10:00; the watch, offline for three weeks, set Tennis at
        // 9:30. It arrives on day 21: hidden, handed the clear, and the day is still cleared
        // after the clear itself is deleted on day 33.
        var store = Store(marks: [Mark.cleared(key: "gym", at: at(0, hours: 1))])
        store.sweep(now: at(20))
        let watch = Mark(key: "tennis", modifiedAt: at(0, hours: 0.5))
        store.marks.append(watch)
        #expect(store.shown.isEmpty)
        store.sweep(now: at(21))
        #expect(watch.deletedAt == at(21))
        store.sweep(now: at(34))
        #expect(store.marks.count == 1)
        #expect(store.shown.isEmpty)

        // The Mac, six weeks offline, set Rest at 9:15: the watch's mark carries the clear (in
        // the trash until day 53), so the day stays cleared; later everything is deleted.
        store.marks.append(Mark(key: "rest", modifiedAt: at(0, hours: 0.25)))
        #expect(store.shown.isEmpty)
        store.sweep(now: at(42))
        store.sweep(now: at(80))
        #expect(store.marks.isEmpty)
        #expect(store.shown.isEmpty)

        // Six weeks offline with nothing arriving in between: the clear was deleted on day 33,
        // so the older mark arriving on day 42 counts – the price of a store that doesn't grow.
        var late = Store(marks: [Mark.cleared(key: "gym", at: at(0, hours: 1))])
        late.sweep(now: at(33))
        #expect(late.marks.isEmpty)
        late.marks.append(Mark(key: "tennis", modifiedAt: at(0, hours: 0.5)))
        #expect(late.shown == ["2030-01-08": "tennis"])

        // Weeks offline with a mark made after the clear: it wins, before and after the purge.
        var newer = Store(marks: [Mark.cleared(key: "gym", at: at(0, hours: 1))])
        newer.sweep(now: at(20))
        newer.marks.append(Mark(key: "rest", modifiedAt: at(1)))
        #expect(newer.shown == ["2030-01-08": "rest"])
        newer.sweep(now: at(42))
        #expect(newer.shown == ["2030-01-08": "rest"])
        #expect(newer.marks.count == 1)
    }
}

