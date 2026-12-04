import Foundation

/// Samples Nina wrote to Apple Health that have to leave it again – a deleted or undone meal, a
/// deleted glass of water, a deleted or edited weigh-in – kept on this device until Health says
/// the delete went through (or that nothing is left to delete). A delete can fail: the iPhone is
/// locked when a change from another device wakes Nina in the background (Health can't be
/// touched then), a permission is missing for now, or Health doesn't answer.
/// What failed is tried again at the next sync instead of being forgotten with the meal's
/// calories still in Health. Part of the device-only Health ledger (never synced, never stored in
/// Nina's iCloud data).
public struct HealthCleanup: Codable, Equatable, Sendable {
    /// A weigh-in sample Nina wrote, found by its weight and time.
    public struct Weight: Codable, Equatable, Hashable, Sendable {
        public var kilograms: Double
        public var time: Date

        public init(kilograms: Double, time: Date) {
            self.kilograms = kilograms
            self.time = time
        }
    }

    /// Diary entries (their uuid text) whose samples have to leave Health.
    public var entries: [String]
    /// Water logs (their uuid text) whose samples have to leave Health.
    public var water: [String]
    /// Weigh-in samples that have to leave Health.
    public var weights: [Weight]

    /// At most this many of each kind are kept (the newest): a Health that refuses every delete
    /// for months must not grow the file without end.
    public static let limit = 500

    public init(entries: [String] = [], water: [String] = [], weights: [Weight] = []) {
        self.entries = entries
        self.water = water
        self.weights = weights
    }

    public var isEmpty: Bool { entries.isEmpty && water.isEmpty && weights.isEmpty }

    /// Adds what still has to go (each once, the newest `limit` of a kind kept).
    public mutating func add(entries newEntries: [String] = [], water newWater: [String] = [], weights newWeights: [Weight] = []) {
        entries = Self.capped(Self.unique(entries + newEntries))
        water = Self.capped(Self.unique(water + newWater))
        weights = Self.capped(Self.unique(weights + newWeights))
    }

    /// Adds another clean-up's items (`add`).
    public mutating func merge(_ other: HealthCleanup) {
        add(entries: other.entries, water: other.water, weights: other.weights)
    }

    /// The queued weigh-in samples still to delete: not one that a weigh-in Nina writes to Health
    /// now has (same weight and time, `HealthWeightSync.writes`) – deleting would take that one
    /// out (a weigh-in restored from Recently Deleted, an edit undone).
    public static func weightsToDelete(_ queued: [Weight], wanted items: [HealthWeightSync.Item]) -> [Weight] {
        let live = items.filter(HealthWeightSync.writes)
        return queued.filter { sample in
            let mark = HealthWeightSync.Mark(kilograms: sample.kilograms, time: sample.time, version: 0)
            return !live.contains { HealthWeightSync.sameSample(mark, kilograms: $0.kilograms, time: $0.time) }
        }
    }

    static func unique<T: Hashable>(_ values: [T]) -> [T] {
        var seen = Set<T>()
        return values.filter { seen.insert($0).inserted }
    }

    static func capped<T>(_ values: [T]) -> [T] {
        values.count > limit ? Array(values.suffix(limit)) : values
    }
}

/// The diary and water part of a sync with Apple Health (pure planning; the app deletes and
/// writes). The ledger knows which version of each record Health has (`versions`); the clean-up
/// queue (`HealthCleanup`) what an earlier pass couldn't delete.
///
/// - A record Health should have (eaten, with energy – or water) that it doesn't have in this
///   version is written; an older version leaves first.
/// - A record Health has but shouldn't any more (trashed, planned again, skipped) and a record
///   deleted for good (`gone`) leave Health and the ledger. Should the delete fail, they wait in
///   the clean-up queue and are deleted at the next pass – nothing is forgotten before Health
///   confirms the delete.
/// - A queued record that is wanted again (restored meanwhile) leaves the queue: it is written
///   like an edit (its old samples are deleted first, as far as Health lets them go).
/// - Writes never wait for a delete: a queued delete never takes out a sample written later,
///   since a wanted record is never queued.
public enum HealthDiarySync {
    /// A diary entry or water log of the sync window as Health should see it.
    public struct Record: Equatable, Sendable {
        public var id: String
        public var version: Int
        /// Health should have it.
        public var wanted: Bool

        public init(id: String, version: Int, wanted: Bool) {
            self.id = id
            self.version = version
            self.wanted = wanted
        }
    }

    public struct Plan: Equatable, Sendable {
        /// The ids whose samples are deleted first (one batch).
        public var delete: [String]
        /// The records to write afterwards (new, changed or wanted again).
        public var write: [Record]
        /// The ids that leave the ledger (`versions`) now: no longer wanted, or deleted for good.
        public var forget: [String]
        /// The clean-up queue before this pass.
        public var queued: [String]

        public init(delete: [String] = [], write: [Record] = [], forget: [String] = [], queued: [String] = []) {
            self.delete = delete
            self.write = write
            self.forget = forget
            self.queued = queued
        }

        /// The clean-up queue after the delete: empty when it went through; else the ids still to
        /// delete – the queue and what this pass forgets, without the ones wanted again.
        public func queue(deleteSucceeded: Bool) -> [String] {
            guard !deleteSucceeded else { return [] }
            let wanted = Set(write.map(\.id))
            return HealthCleanup.unique(queued.filter { !wanted.contains($0) } + forget)
        }
    }

    /// `records`: the window's records; `versions`: what the ledger says Health has (id →
    /// version); `gone`: ledger ids with no record left on any day (`HealthLedgerSweep`);
    /// `queued`: the clean-up queue.
    public static func plan(_ records: [Record], versions: [String: Int], gone: [String] = [], queued: [String] = []) -> Plan {
        var plan = Plan(queued: queued)
        var deleting = Set<String>()
        func delete(_ id: String) {
            if deleting.insert(id).inserted { plan.delete.append(id) }
        }
        let waiting = Set(queued)
        for id in queued { delete(id) }
        for record in records {
            let known = versions[record.id]
            if record.wanted {
                guard known != record.version || waiting.contains(record.id) else { continue }
                if known != nil { delete(record.id) }
                plan.write.append(record)
            } else if known != nil {
                delete(record.id)
                plan.forget.append(record.id)
            }
        }
        let inWindow = Set(records.map(\.id))
        for id in gone where !inWindow.contains(id) {
            delete(id)
            if !plan.forget.contains(id) { plan.forget.append(id) }
        }
        return plan
    }
}

/// Today's active energy from Apple Health, with the diary day it was read for (kept in memory
/// on the iPhone; the widget's copy is device-only too). A read that fails – the iPhone is locked,
/// permission was taken back, Health had a problem – keeps what was read earlier the same day but
/// never carries a value into another day: yesterday's activity must never raise today's budget.
public struct ActiveEnergyReading: Equatable, Sendable {
    /// The diary day of the reading (nil: nothing read yet).
    public var day: DayKey?
    public var kilocalories: Double

    public init(day: DayKey? = nil, kilocalories: Double = 0) {
        self.day = day
        self.kilocalories = kilocalories
    }

    /// The active energy on `day`: 0 when it was read for another day (or never).
    public func value(on day: DayKey) -> Double {
        guard self.day == day, kilocalories.isFinite else { return 0 }
        return max(0, kilocalories)
    }

    /// After a read on `day`: `read` is the new value, nil when the read failed (then the value
    /// of the same day stays, one of another day is dropped).
    public func updated(read: Double?, on day: DayKey) -> ActiveEnergyReading {
        if let read { return ActiveEnergyReading(day: day, kilocalories: read.isFinite ? max(0, read) : 0) }
        return ActiveEnergyReading(day: day, kilocalories: value(on: day))
    }
}
