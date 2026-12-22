import Foundation

// Two small caches behind the save-to-refresh chain (round 7, performance): one refresh after a
// save reads the same settings, weigh-ins, measurements and day marks from several places (the
// app's settings, Today's coach, the widgets, the watch link, the reminders, the Mac's badges).
//
// - `GenerationCache`: values read from the store, kept until the store changes. The app keys it
//   on a store generation that every save and every change from elsewhere moves on, so a read
//   after a change is never an old one (`StoreReads` in the app).
// - `RecentMemo`: the last few values built from an input (a plan's JSON text, a list of
//   weigh-ins), kept across changes – the same input gives the same value.

/// Values worked out from the store, kept for one store generation: asking again with the same
/// key and generation returns the kept value, a new generation drops them all. A build that moved
/// the generation on (it saved, or a change arrived meanwhile) isn't kept, so a value is only ever
/// kept under the generation it was read in. Not thread-safe: one owner (the app's main actor).
public final class GenerationCache<Key: Hashable, Value> {
    /// The generation the kept values belong to (nil before the first read).
    public private(set) var generation: Int?
    private var values: [Key: Value] = [:]
    /// Values built so far (for tests).
    public private(set) var builds = 0

    public init() {}

    /// The value of `key` in `generation`: the kept one, else `build()` (kept unless the
    /// generation moved on while it ran – then it is returned without being kept).
    public func value(for key: Key, generation: Int, build: () -> Value) -> Value {
        if generation != self.generation {
            values.removeAll(keepingCapacity: true)
            self.generation = generation
        }
        if let known = values[key] { return known }
        let built = build()
        builds += 1
        // A nested read in `build` may have seen a newer generation: what was built from the old
        // one isn't kept under the new one.
        if self.generation == generation { values[key] = built }
        return built
    }

    /// The kept value of `key`, if it belongs to `generation`.
    public func cached(_ key: Key, generation: Int) -> Value? {
        guard generation == self.generation else { return nil }
        return values[key]
    }

    /// Forgets every value.
    public func removeAll() {
        values.removeAll()
        generation = nil
    }

    /// How many values are kept now.
    public var count: Int { values.count }
}

/// The last `capacity` values built from an input, the most recently used first: asking with an
/// equal input returns the kept value instead of building it again. Thread-safe (a lock), so the
/// app, its widgets' code, Siri and the watch can share one. Values must be plain values: a copy
/// is handed out.
public final class RecentMemo<Input: Equatable, Value>: @unchecked Sendable {
    public let capacity: Int
    private let lock = NSLock()
    private var entries: [(input: Input, value: Value)] = []
    private var built = 0

    public init(capacity: Int) {
        self.capacity = max(1, capacity)
    }

    /// The value of `input`: the kept one (it becomes the most recent), else `build(input)`, kept
    /// as the most recent (the least recently used one goes when the memo is full). `build` runs
    /// outside the lock.
    public func value(for input: Input, build: (Input) -> Value) -> Value {
        if let known = lookUp(input) { return known }
        let value = build(input)
        keep(value, for: input)
        return value
    }

    /// The kept value of `input` (it becomes the most recent), if any.
    public func lookUp(_ input: Input) -> Value? {
        lock.lock()
        defer { lock.unlock() }
        guard let index = entries.firstIndex(where: { $0.input == input }) else { return nil }
        let entry = entries.remove(at: index)
        entries.insert(entry, at: 0)
        return entry.value
    }

    /// Keeps `value` for `input` as the most recent one.
    public func keep(_ value: Value, for input: Input) {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll { $0.input == input }
        entries.insert((input, value), at: 0)
        if entries.count > capacity { entries.removeLast(entries.count - capacity) }
        built += 1
    }

    /// Values built (kept) so far: tests count how often the work ran.
    public var buildCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return built
    }

    /// How many values are kept now.
    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.count
    }
}
