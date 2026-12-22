import Foundation
import SwiftData
import CoreData
import BinisoftKit
import NinaCore

// Round 7 performance: one refresh after a save used to read the same settings, weigh-ins,
// measurements and day marks again and again – for the app's settings, Today's coach, the widgets,
// the watch link, the reminders and the Mac's badges – each a fetch of every record on the main
// thread. Now each is read once per change of the store (`StoreReads`), and read again after the
// next one. Compiled into the app and the watch.
//
// Correctness first: a read after a change must never be an old one. The generation moves on with
// every save of any context (NinaStore's own saves, ⌘Z, imports, backups), every change written by
// another process or device (`NSPersistentStoreRemoteChange`, read raw – not the app's filtered
// `.ninaRemoteChange`) and every change a context takes in (a merge from iCloud), and nothing is
// kept while the context has unsaved changes – those are read live.

/// The store's change counter, shared by every context in this process. Thread-safe: the store's
/// notifications arrive on any thread and move it on right there, before anyone reads again.
final class StoreGeneration: @unchecked Sendable {
    static let shared = StoreGeneration()

    private let lock = NSLock()
    private var value = 0
    private var trashValue = 0
    /// NinaStore's saves on the main thread that are under way (they say themselves whether they
    /// touched the trash, `StoreReads.touchesTrash`).
    private var storeSaves = 0
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        // `queue: nil`: on the posting thread, at once – the counter has moved before the save returns.
        observers.append(center.addObserver(forName: ModelContext.didSave, object: nil, queue: nil) { [weak self] _ in
            self?.contextSaved(onMain: Thread.isMainThread)
        })
        observers.append(center.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: nil) { [weak self] _ in
            self?.bump(trash: true)
        })
        // A context took in changes (a merge of what iCloud or another context saved), or has new
        // unsaved ones: what was kept from before may be old.
        observers.append(center.addObserver(forName: .NSManagedObjectContextObjectsDidChange, object: nil,
                                            queue: nil) { [weak self] _ in
            self?.bump(trash: false)
        })
    }

    /// Moves on with every change of the store.
    var current: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    /// Moves on with every change that may have moved something into or out of the trash (or
    /// deleted it for good): Recently Deleted's count is worked out again only then.
    var trash: Int {
        lock.lock()
        defer { lock.unlock() }
        return trashValue
    }

    func bump(trash: Bool) {
        lock.lock()
        value += 1
        if trash { trashValue += 1 }
        lock.unlock()
    }

    /// A NinaStore save starts or ends on the main thread.
    func storeSave(began: Bool) {
        lock.lock()
        storeSaves += began ? 1 : -1
        lock.unlock()
    }

    /// Any context saved. A NinaStore save on the main thread said itself whether it touched the
    /// trash; every other save (⌘Z, an import, a backup restore, a context of its own) may have.
    private func contextSaved(onMain: Bool) {
        lock.lock()
        value += 1
        if !(onMain && storeSaves > 0) { trashValue += 1 }
        lock.unlock()
    }
}

/// What the store reads again and again, kept for one store generation per context
/// (`GenerationCache`): the settings, the weigh-ins, the measurements, the day marks, the check-ins,
/// the phase decisions and today's widget snapshot. The tour's practice store and the demo have
/// their own contexts, so they never share a value with the real store.
///
/// Returned records are the context's own models; callers use them while they work (a load, a
/// write) – as with a fetch. Background contexts (Insights, imports, backups) aren't on the main
/// actor and read the store directly.
@MainActor
enum StoreReads {
    /// Device-only switch that turns the cache off (every read goes to the store, as before round
    /// 7). For support: `defaults write … nina.storeReads.off -bool YES`, or the launch argument
    /// `-nina.storeReads.off YES` in Xcode.
    static let offKey = "nina.storeReads.off"
    private static let isOn = !UserDefaults.standard.bool(forKey: offKey)

    /// The values of one context.
    private final class Slot {
        weak var context: ModelContext?
        let cache = GenerationCache<String, Any>()

        init(_ context: ModelContext) {
            self.context = context
        }
    }

    private static var slots: [ObjectIdentifier: Slot] = [:]
    /// The real store, Siri's, the tour's practice store, a sheet's own: more are rare.
    private static let maxSlots = 6

    /// The store's change counter (`StoreGeneration`).
    static var generation: Int { StoreGeneration.shared.current }

    /// Moves on when something may have gone into or out of the trash (`StoreGeneration.trash`).
    static var trashGeneration: Int { StoreGeneration.shared.trash }

    /// The value of `key` read from `context`: kept until the store changes. Read live (not kept)
    /// while the context has unsaved changes, so a write that reads before it saves sees its own
    /// changes.
    static func read<Value>(_ key: String, in context: ModelContext, _ build: () -> Value) -> Value {
        guard isOn, !context.hasChanges else { return build() }
        let cache = slot(for: context).cache
        let kept = cache.value(for: key, generation: generation) { () -> Any in build() }
        if let value = kept as? Value { return value }
        // Two reads under one key with different types: never meant to happen; read live.
        AppLog.debug("Store read \(key) kept another type; read live", category: "perf")
        return build()
    }

    /// Forgets every kept value (a backup restore, a reset): the next reads go to the store.
    static func forgetAll() {
        for slot in slots.values { slot.cache.removeAll() }
        StoreGeneration.shared.bump(trash: true)
    }

    private static func slot(for context: ModelContext) -> Slot {
        let id = ObjectIdentifier(context)
        if let slot = slots[id], slot.context === context { return slot }
        if slots.count >= maxSlots {
            slots = slots.filter { $0.value.context != nil }
            if slots.count >= maxSlots { slots.removeAll() }
        }
        let slot = Slot(context)
        slots[id] = slot
        return slot
    }

    /// Whether saving `context` now may move a record of Recently Deleted's kinds into or out of
    /// the trash, or delete one: something deleted for good, a changed diary entry, food, meal,
    /// weigh-in, measurement or photo, or one inserted in the trash (a restored backup). A plain
    /// new log, glass of water, weigh-in or check tick doesn't.
    static func touchesTrash(_ context: ModelContext) -> Bool {
        guard context.hasChanges else { return false }
        if !context.deletedModelsArray.isEmpty { return true }
        if context.changedModelsArray.contains(where: { isCountedInTrash($0) }) { return true }
        return context.insertedModelsArray.contains { model in
            guard let record = model as? any SoftDeletable else { return false }
            return record.deletedAt != nil
        }
    }

    /// The kinds Recently Deleted counts (day marks and routines aren't listed there).
    private static func isCountedInTrash(_ model: any PersistentModel) -> Bool {
        model is LogEntry || model is Food || model is Recipe || model is WeightEntry || model is BodyMeasurement
            || model is ProgressPhoto || model is WaterLog
    }
}

extension NinaStore {
    /// `build`'s value, kept until the store changes (`StoreReads.read`): for reads asked for
    /// several times after every save. Never for values that depend on the time of day.
    func kept<Value>(_ key: String, _ build: () -> Value) -> Value {
        StoreReads.read(key, in: context, build)
    }
}
