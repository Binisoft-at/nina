import Foundation
import SwiftData
import Observation
import BinisoftKit
import NinaCore
#if os(iOS)
import HealthKit
import UIKit
#endif

/// Apple Health, iPhone only. Writes what was eaten (one food correlation per entry, with a sync
/// identifier so edits replace instead of duplicating) and water; reads weight and active energy
/// live. Health values are never stored in Nina's iCloud data (App Store guideline 5.1.3).
/// What was written is remembered in a device-only file, so each entry is written once per change,
/// and so is what still has to leave Health: a delete that fails (the iPhone is locked when a
/// change from another device wakes Nina, or Health has a problem) is tried again at the next sync
/// (`HealthCleanup`). Nothing is read or written while the iPhone is locked (Health can't be
/// reached then): the sync waits until it is unlocked.
@MainActor
@Observable
final class HealthService {
    enum Option: String, CaseIterable {
        case writeDiary, writeWater, weight, activity

        var title: String {
            switch self {
            case .writeDiary: "Meals and nutrients"
            case .writeWater: "Water"
            case .weight: "Weight (read and write)"
            case .activity: "Active energy (read)"
            }
        }

        var key: String { "nina.health." + rawValue }
    }

    /// The source of imported diary rows kept out of Apple Health (the import's "Also write these
    /// to Apple Health" left off: they usually come from an app that wrote them already).
    static let skipHealthSource = "import-skiphealth"

    let enabled: Bool
    /// The store keeps what is saved (not the in-memory fallback): only then does anything go to
    /// Health (what is typed into a store that is lost on quit must not stay there), and only then
    /// may a record that is gone from the store take its samples out of Health.
    let storeIsSaved: Bool
    /// `-Demo` (screenshots, iPhone and iPad): Health shows as connected with every option on and
    /// made-up activity; nothing is read from or written to Health.
    let isDemo: Bool
    private(set) var options: Set<Option> = []
    /// Active energy of the diary day so far (from its start, Settings → Day starts at). 0 on a new
    /// day until Health was read on it (`ActiveEnergyReading`).
    private(set) var activeEnergyToday: Double = 0
    /// The reading with its diary day: a failed read never carries yesterday's into today.
    @ObservationIgnored private var activeEnergy = ActiveEnergyReading()
    /// The diary's day start hour (AppModel keeps it current): today's active energy counts from
    /// it, so the hours after midnight still add to the day they belong to.
    @ObservationIgnored var dayStartHour = 0
    private(set) var weights: [DayKey: Double] = [:]
    /// Weigh-ins from other apps and scales, with their times (not the ones Nina wrote), newest
    /// first. Read live for the weight signal (`AppModel.healthWeightReadings`), never stored.
    private(set) var weightSamples: [HealthWeightSample] = []
    private(set) var latestWeight: Double?
    /// Moves on whenever the weigh-ins above change – views and caches key on it instead of comparing
    /// up to 2,000 samples (or only their count, which misses an edited weigh-in). Each read of
    /// Health assigns the weigh-ins only when they changed, so nothing redraws for an equal read.
    private(set) var weightsVersion = 0
    private(set) var lastSync: Date?
    private(set) var lastError: String?
    /// Body fat, lean mass, waist, height and today's workouts, read live (HealthService+Body.swift).
    let bodyData: HealthBodyReader
    @ObservationIgnored private var syncTask: Task<Void, Never>?

    init(enabled: Bool, storeIsSaved: Bool = true, isDemo: Bool = LaunchOptions.current.isDemo) {
        self.enabled = enabled
        self.storeIsSaved = storeIsSaved
        bodyData = HealthBodyReader(enabled: enabled)
        #if os(iOS)
        self.isDemo = isDemo
        #else
        self.isDemo = false
        #endif
        if self.isDemo {
            options = Set(Option.allCases)
            activeEnergyToday = 412
            return
        }
        for option in Option.allCases where UserDefaults.standard.bool(forKey: option.key) {
            options.insert(option)
        }
    }

    /// Whether a store opened in `mode` keeps what is saved (not the in-memory fallback, not the
    /// demo): `storeIsSaved` for a service made outside AppModel.
    static func savesData(_ mode: StorageMode) -> Bool {
        switch mode {
        case .iCloud, .local: true
        case .memory, .demo: false
        }
    }

    /// Health can be read and written here (never in the demo).
    var isAvailable: Bool {
        #if os(iOS)
        enabled && !isDemo && HKHealthStore.isHealthDataAvailable()
        #else
        false
        #endif
    }

    /// Settings shows Health as connected (also in the demo, where nothing is read or written).
    var isConnected: Bool { (isAvailable || isDemo) && !options.isEmpty }
    var readsWeight: Bool { isConnected && options.contains(.weight) }

    func isOn(_ option: Option) -> Bool { options.contains(option) }

    /// Turns an option on or off; asks for permission when something new is turned on.
    func set(_ option: Option, _ on: Bool, container: ModelContainer) async {
        if on { options.insert(option) } else { options.remove(option) }
        guard !isDemo else { return }
        UserDefaults.standard.set(on, forKey: option.key)
        if on {
            await requestAuthorization()
            await refreshReadings()
            await syncNow(container: container)
        }
    }

    #if os(iOS)
    @ObservationIgnored private let store = HKHealthStore()
    /// The pass that is running; a call meanwhile waits for it (and has it run once more).
    @ObservationIgnored private var runningSync: Task<Void, Never>?
    @ObservationIgnored private var syncAgain = false
    /// The store the passes read (the last `syncNow`); nil: a pass only works off the clean-up.
    @ObservationIgnored private var passContainer: ModelContainer?
    /// What an Undo or a failed weigh-in delete handed to the next pass, which adds it to the
    /// ledger's clean-up (a pass running meanwhile saves the ledger it read before).
    @ObservationIgnored private var handOff = HealthCleanup()
    /// A pass was skipped because the iPhone was locked: it runs once it is unlocked.
    @ObservationIgnored private var passWhenUnlocked = false
    @ObservationIgnored private var unlockObserver: NSObjectProtocol?

    private var shareTypes: Set<HKSampleType> {
        var types = Set<HKSampleType>()
        if options.contains(.writeDiary) {
            for item in HealthMapping.items {
                if let type = HKQuantityType.quantityType(forIdentifier: HKQuantityTypeIdentifier(rawValue: item.identifier)) {
                    types.insert(type)
                }
            }
        }
        if options.contains(.writeWater) { types.insert(HKQuantityType(.dietaryWater)) }
        if options.contains(.weight) { types.insert(HKQuantityType(.bodyMass)) }
        return types
    }

    private var readTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>()
        if options.contains(.weight) { types.insert(HKQuantityType(.bodyMass)) }
        if options.contains(.activity) { types.insert(HKQuantityType(.activeEnergyBurned)) }
        return types
    }

    func requestAuthorization() async {
        guard isAvailable else { return }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
            AppLog.info("Health permission asked (\(options.count) options)", category: "health")
        } catch {
            lastError = error.localizedDescription
            AppLog.warning("Health permission failed: \(error.localizedDescription)", category: "health")
        }
    }

    func refreshReadings() async {
        guard isAvailable else { return }
        let now = Date()
        let today = DayKey.today(now: now, dayStartHour: dayStartHour)
        guard healthIsReachable else {
            // Locked: Health can't be read (a read would come back empty). Yesterday's active energy
            // doesn't count on a new day; the weigh-ins stay as last read.
            activeEnergy = activeEnergy.updated(read: nil, on: today)
            setActiveEnergyToday(activeEnergy.value(on: today))
            return
        }
        if options.contains(.activity) {
            let start = today.start(dayStartHour: dayStartHour)
            let predicate = HKQuery.predicateForSamples(withStart: start, end: now)
            let descriptor = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(.activeEnergyBurned), predicate: predicate),
                                                         options: .cumulativeSum)
            var read: Double?
            do {
                let statistics = try await descriptor.result(for: store)
                read = statistics?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
            } catch {
                // Nothing recorded yet today is 0; anything else is a failed read.
                if (error as? HKError)?.code == .errorNoData { read = 0 }
            }
            // A failed read keeps today's earlier value, never one of another day.
            activeEnergy = activeEnergy.updated(read: read, on: today)
            // With its day, so yesterday's never raises today's widget budget (kept on this device
            // only, out of backups). Only a value read for today is handed on.
            if read != nil { WidgetBridge.setActivityBonus(activeEnergy.value(on: today), day: today) }
        } else {
            activeEnergy = ActiveEnergyReading(day: today, kilocalories: 0)
            WidgetBridge.setActivityBonus(0, day: today)
        }
        setActiveEnergyToday(activeEnergy.value(on: today))

        if options.contains(.weight) {
            let start = Calendar.current.date(byAdding: .day, value: -400, to: Date()) ?? Date()
            let predicate = HKQuery.predicateForSamples(withStart: start, end: nil)
            let descriptor = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: predicate)],
                                                     sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 2000)
            if let samples = try? await descriptor.result(for: store) {
                var byDay: [DayKey: Double] = [:]
                for sample in samples {
                    let day = DayKey(date: sample.endDate)
                    if byDay[day] == nil { byDay[day] = sample.quantity.doubleValue(for: .gramUnit(with: .kilo)) }
                }
                let own = HKSource.default()
                let read = samples.compactMap { sample -> HealthWeightSample? in
                    guard sample.metadata?["NinaWeight"] == nil, sample.sourceRevision.source != own else { return nil }
                    return HealthWeightSample(date: sample.endDate, kilograms: sample.quantity.doubleValue(for: .gramUnit(with: .kilo)))
                }
                setWeights(byDay, latest: samples.first?.quantity.doubleValue(for: .gramUnit(with: .kilo)), samples: read)
            }
        } else {
            setWeights([:], latest: nil, samples: [])
        }
        await bodyData.refresh()
    }

    /// Sets the weigh-ins only where they changed: an equal read of Health redraws nothing and
    /// rebuilds no weight signal. Any change moves `weightsVersion` on.
    private func setWeights(_ byDay: [DayKey: Double], latest: Double?, samples: [HealthWeightSample]) {
        var changed = false
        if byDay != weights { weights = byDay; changed = true }
        if latest != latestWeight { latestWeight = latest; changed = true }
        if samples != weightSamples { weightSamples = samples; changed = true }
        if changed { weightsVersion += 1 }
    }

    /// Sets the observed value only when it changed (Today and the menu bar follow it).
    private func setActiveEnergyToday(_ value: Double) {
        if value != activeEnergyToday { activeEnergyToday = value }
    }

    /// Health can be read and written now: not while the iPhone is locked (protected data).
    private var healthIsReachable: Bool { UIApplication.shared.isProtectedDataAvailable }

    /// The Undo of something just logged deleted it for good: what a sync pass wrote of it
    /// meanwhile leaves Health now. (The next pass would find it gone too, but not when it was the
    /// only entry or water in the store – an emptied store is never trusted.) Handed to the next
    /// pass, which runs right away (after one that is writing, so nothing it writes stays behind)
    /// and keeps the ids in the clean-up until Health confirms the delete; ids Nina never wrote
    /// cost nothing.
    func removeUndone(entryIDs: [String], waterIDs: [String]) async {
        guard isAvailable, storeIsSaved, !entryIDs.isEmpty || !waterIDs.isEmpty else { return }
        handOff.add(entries: entryIDs, water: waterIDs)
        await runPasses()
    }

    /// Debounced: many saves in a row cause one Health sync.
    func scheduleSync(container: ModelContainer) {
        guard isConnected else { return }
        syncTask?.cancel()
        syncTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await self?.syncNow(container: container)
        }
    }

    /// Writes new and changed entries of the last 14 days, removes deleted, planned and skipped ones.
    /// One pass at a time: a call while one runs waits for it and has it run once more, so two
    /// passes never write the same entry or weigh-in twice and every change is covered.
    func syncNow(container: ModelContainer) async {
        passContainer = container
        await runPasses()
    }

    /// Runs a pass, or – while one runs – waits for it and has it run once more.
    private func runPasses() async {
        if let runningSync {
            syncAgain = true
            await runningSync.value
            return
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            repeat {
                self.syncAgain = false
                await self.syncPass()
            } while self.syncAgain
            self.runningSync = nil
        }
        runningSync = task
        await task.value
    }

    /// A pass skipped while the iPhone was locked runs once it is unlocked.
    private func runWhenUnlocked() {
        passWhenUnlocked = true
        guard unlockObserver == nil else { return }
        unlockObserver = NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.unlocked() }
        }
    }

    private func unlocked() {
        guard passWhenUnlocked else { return }
        passWhenUnlocked = false
        Task { @MainActor [weak self] in await self?.runPasses() }
    }

    private func syncPass() async {
        // Nothing goes to Health from a store that is lost on quit (the in-memory fallback).
        guard isAvailable, storeIsSaved else { return }
        guard healthIsReachable else {
            // Locked (a CloudKit change woke Nina in the background): every delete would fail.
            runWhenUnlocked()
            return
        }
        var ledger = HealthLedger.load()
        var cleanup = ledger.cleanup ?? HealthCleanup()
        // An Undo's ids Nina wrote (the ledger is current: no pass runs now): forgotten in the
        // ledger, deleted below and kept in the clean-up until Health confirms. Ids never written
        // cost nothing.
        let handed = handOff
        handOff = HealthCleanup()
        let entries = handed.entries.filter { ledger.versions[$0] != nil }
        let water = handed.water.filter { ledger.versions["w:" + $0] != nil }
        for id in entries { ledger.versions[id] = nil }
        for id in water { ledger.versions["w:" + id] = nil }
        cleanup.add(entries: entries, water: water, weights: handed.weights)
        let writes = options.contains(.writeDiary) || options.contains(.writeWater) || options.contains(.weight)
        if let container = passContainer, writes {
            await syncWindow(context: container.mainContext, ledger: &ledger, cleanup: &cleanup)
        } else {
            // No store to compare with (or every switch off): only what has to leave Health.
            await syncDiary([], gone: ([], []), ledger: &ledger, cleanup: &cleanup)
        }
        ledger.cleanup = cleanup.isEmpty ? nil : cleanup
        ledger.save()
    }

    /// The sync window (the last 14 days): entries, water and weigh-ins.
    private func syncWindow(context: ModelContext, ledger: inout HealthLedger, cleanup: inout HealthCleanup) async {
        let firstDay = DayKey.today().adding(days: -14)
        let first = firstDay.rawValue
        // A store that can't be read must not look as if everything was deleted: only the clean-up.
        let entries: [LogEntry]
        let waters: [WaterLog]
        do {
            entries = try context.fetch(FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { $0.day >= first }))
            waters = try context.fetch(FetchDescriptor<WaterLog>(predicate: #Predicate<WaterLog> { $0.day >= first }))
        } catch {
            lastError = error.localizedDescription
            AppLog.warning("Health sync skipped, the diary couldn't be read: \(error.localizedDescription)", category: "health")
            await syncDiary([], gone: ([], []), ledger: &ledger, cleanup: &cleanup)
            return
        }
        // Written before and deleted for good since (an Undo right after logging, ⌘Z, a purge on
        // another device): their samples leave Health too, instead of being forgotten there.
        let gone = deletedForGood(ledger: ledger, entries: entries, waters: waters, context: context)
        var result = await syncDiary(entries, waters: waters, gone: (gone.entries, gone.water), ledger: &ledger, cleanup: &cleanup)
        var keep = Set(entries.map(\.uuid.uuidString))
        keep.formUnion(waters.map { (log: WaterLog) -> String in "w:" + log.uuid.uuidString })
        keep.formUnion(gone.unchecked)
        ledger.prune(keeping: keep)
        result.written += await syncWeights(context: context, from: firstDay, ledger: &ledger, cleanup: &cleanup)
        lastSync = Date()
        if result.written > 0 || result.removed > 0 {
            AppLog.info("Health: wrote \(result.written), removed \(result.removed)", category: "health")
        }
    }

    /// The entries and water of the window (`HealthDiarySync`): deletes first – what Health
    /// refuses waits in `cleanup` – then the writes. `gone`: ids deleted for good (entries, water).
    @discardableResult
    private func syncDiary(_ entries: [LogEntry], waters: [WaterLog] = [], gone: (entries: [String], water: [String]),
                           ledger: inout HealthLedger, cleanup: inout HealthCleanup) async -> (written: Int, removed: Int) {
        var written = 0
        var removed = 0
        // Never a day still ahead: food there isn't eaten yet, also when it says so (logged before
        // future days were planned, or synced from another device). Written once its day comes;
        // one written earlier leaves Health until then (`HealthDiarySync.plan`: no longer wanted).
        let today = DayKey.today(dayStartHour: dayStartHour)
        // Entries.
        let entryRecords = entries.map { entry -> HealthDiarySync.Record in
            let wanted = options.contains(.writeDiary) && entry.deletedAt == nil && entry.isEaten && entry.energy > 0
                && entry.source != Self.skipHealthSource && DiaryEntryEdits.mayReachHealth(day: entry.day, today: today)
            return HealthDiarySync.Record(id: entry.uuid.uuidString, version: HealthMapping.syncVersion(modifiedAt: entry.modifiedAt),
                                          wanted: wanted)
        }
        let entryVersions = ledger.versions.filter { !$0.key.hasPrefix("w:") }
        let entryPlan = HealthDiarySync.plan(entryRecords, versions: entryVersions, gone: gone.entries, queued: cleanup.entries)
        var entriesDeleted = true
        if !entryPlan.delete.isEmpty {
            entriesDeleted = await delete(metadataValues: entryPlan.delete, key: "NinaEntry")
        }
        if entriesDeleted { removed += entryPlan.delete.count }
        for id in entryPlan.forget { ledger.versions[id] = nil }
        cleanup.entries = entryPlan.queue(deleteSucceeded: entriesDeleted)
        let byID = Dictionary(entries.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        for record in entryPlan.write {
            guard let entry = byID[record.id] else { continue }
            if await save(entry, version: record.version) {
                ledger.versions[record.id] = record.version
                written += 1
            }
        }

        // Water (version 1: a glass is added or deleted, never edited).
        let waterRecords = waters.map { log -> HealthDiarySync.Record in
            let wanted = options.contains(.writeWater) && log.deletedAt == nil && WaterAmount.isValid(log.amount)
                && DiaryEntryEdits.mayReachHealth(day: log.day, today: today)
            return HealthDiarySync.Record(id: log.uuid.uuidString, version: 1, wanted: wanted)
        }
        var waterVersions: [String: Int] = [:]
        for (key, version) in ledger.versions where key.hasPrefix("w:") { waterVersions[String(key.dropFirst(2))] = version }
        let waterPlan = HealthDiarySync.plan(waterRecords, versions: waterVersions, gone: gone.water, queued: cleanup.water)
        var waterDeleted = true
        if !waterPlan.delete.isEmpty {
            waterDeleted = await delete(metadataValues: waterPlan.delete, key: "NinaWater", types: [HKQuantityType(.dietaryWater)])
        }
        if waterDeleted { removed += waterPlan.delete.count }
        for id in waterPlan.forget { ledger.versions["w:" + id] = nil }
        cleanup.water = waterPlan.queue(deleteSucceeded: waterDeleted)
        let logs = Dictionary(waters.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        for record in waterPlan.write {
            guard let log = logs[record.id] else { continue }
            if await saveWater(log) {
                ledger.versions["w:" + record.id] = 1
                written += 1
            }
        }
        if !entriesDeleted || !waterDeleted {
            AppLog.notice("Health: \(cleanup.entries.count + cleanup.water.count) deletes wait for the next sync", category: "health")
        }
        return (written, removed)
    }

    /// Writes a glass of water (with its sync identifier, so no device writes it twice).
    private func saveWater(_ log: WaterLog) async -> Bool {
        let sample = HKQuantitySample(type: HKQuantityType(.dietaryWater), quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: log.amount),
                                      start: log.time, end: log.time,
                                      metadata: ["NinaWater": log.uuid.uuidString, HKMetadataKeySyncIdentifier: HealthMapping.syncIdentifier(water: log.uuid),
                                                 HKMetadataKeySyncVersion: NSNumber(value: 1)])
        do {
            try await store.save(sample)
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    /// The ledger's entries and water that have no record left on any day (`HealthLedgerSweep`):
    /// entry ids and water ids (without "w:") whose samples leave Health. None when the store looks
    /// emptied (an iCloud sign-out or account switch): then they are only forgotten. `unchecked`:
    /// ledger ids to keep because the lookup itself failed.
    private func deletedForGood(ledger: HealthLedger, entries: [LogEntry], waters: [WaterLog],
                                context: ModelContext) -> (entries: [String], water: [String], unchecked: [String]) {
        let keys = Array(ledger.versions.keys)
        let entryMissing = HealthLedgerSweep.missing(ledgerIDs: keys.filter { !$0.hasPrefix("w:") },
                                                     windowIDs: Set(entries.map(\.uuid.uuidString)))
        let waterMissing = HealthLedgerSweep.missing(ledgerIDs: keys.filter { $0.hasPrefix("w:") }.map { String($0.dropFirst(2)) },
                                                     windowIDs: Set(waters.map(\.uuid.uuidString)))
        var result: (entries: [String], water: [String]) = ([], [])
        do {
            if !entryMissing.isEmpty {
                let uuids = entryMissing.compactMap(UUID.init(uuidString:))
                let found = try context.fetch(FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { uuids.contains($0.uuid) }))
                let isEmpty = try context.fetchCount(FetchDescriptor<LogEntry>()) == 0
                let sweep = HealthLedgerSweep.plan(missing: entryMissing, found: Set(found.map(\.uuid.uuidString)), storeIsEmpty: isEmpty)
                if sweep.distrusted {
                    AppLog.notice("Health: \(entryMissing.count) entries vanished at once – the store looks emptied, nothing removed from Health",
                                  category: "health")
                }
                result.entries = sweep.remove
            }
            if !waterMissing.isEmpty {
                let uuids = waterMissing.compactMap(UUID.init(uuidString:))
                let found = try context.fetch(FetchDescriptor<WaterLog>(predicate: #Predicate<WaterLog> { uuids.contains($0.uuid) }))
                let isEmpty = try context.fetchCount(FetchDescriptor<WaterLog>()) == 0
                let sweep = HealthLedgerSweep.plan(missing: waterMissing, found: Set(found.map(\.uuid.uuidString)), storeIsEmpty: isEmpty)
                if sweep.distrusted {
                    AppLog.notice("Health: \(waterMissing.count) water logs vanished at once – the store looks emptied, nothing removed from Health",
                                  category: "health")
                }
                result.water = sweep.remove
            }
        } catch {
            // Checked again next time: they stay in the ledger (`unchecked`).
            AppLog.warning("Health: deleted records not checked: \(error.localizedDescription)", category: "health")
            return ([], [], entryMissing + waterMissing.map { "w:" + $0 })
        }
        return (result.entries, result.water, [])
    }

    /// Weigh-ins of the sync window that Health doesn't have yet – saved on the watch, another
    /// iPhone or iPad, or a Mac – are written here once (HealthWeightSync plans it). The ones typed
    /// on this device were written right away; they are found in Health and only remembered. One
    /// that is gone from the window since the last pass takes its sample along. Imported history
    /// stays out.
    private func syncWeights(context: ModelContext, from firstDay: DayKey, ledger: inout HealthLedger,
                             cleanup: inout HealthCleanup) async -> Int {
        guard canWriteWeight else { return 0 }
        let first = firstDay.rawValue
        // A store that can't be read must not look like every weigh-in was deleted.
        guard let weights = try? context.fetch(FetchDescriptor<WeightEntry>(predicate: #Predicate<WeightEntry> { $0.day >= first })) else {
            return 0
        }
        let items: [HealthWeightSync.Item] = weights.map(\.healthWeight)
        // Samples an earlier delete couldn't take out go first – not one a weigh-in has again.
        var failed: [HealthCleanup.Weight] = []
        for sample in HealthCleanup.weightsToDelete(cleanup.weights, wanted: items) {
            let result = await deleteWeightSamples(kilograms: sample.kilograms, date: sample.time)
            if !result.succeeded { failed.append(sample) }
        }
        // From the second day of the window: a weigh-in early on its first day can count for the day
        // before (the day-start hour), so it isn't mistaken for one that is gone.
        let windowStart = firstDay.adding(days: 1).date(minutes: 0)
        var marks = ledger.weights ?? [:]
        // A store that looks emptied (an iCloud sign-out, another Apple Account) only forgets: the
        // weigh-ins Nina wrote stay in Health.
        let trusted = HealthWeightSync.trustsStore(items: items, marks: marks, windowStart: windowStart)
        if !trusted {
            AppLog.notice("Health: weigh-ins vanished at once – the store looks emptied, nothing removed from Health", category: "health")
        }
        var written = 0
        for step in HealthWeightSync.plan(items, marks: marks, windowStart: trusted ? windowStart : nil) {
            switch step {
            case .remove(let kilograms, let time):
                // Forgotten in the marks either way; a refused delete waits in the clean-up.
                let result = await deleteWeightSamples(kilograms: kilograms, date: time)
                if !result.succeeded { failed.append(HealthCleanup.Weight(kilograms: kilograms, time: time)) }
            case .forget(let id):
                marks[id] = nil
            case .ensure(let id, let mark):
                if await hasWeightSample(kilograms: mark.kilograms, date: mark.time) {
                    marks[id] = mark
                } else if await saveWeightSample(mark.kilograms, date: mark.time, id: id, version: mark.version) {
                    marks[id] = mark
                    written += 1
                }
            }
        }
        ledger.weights = HealthWeightSync.pruned(marks, keeping: Set(items.map(\.id)))
        cleanup.weights = []
        cleanup.add(weights: failed)
        if !failed.isEmpty {
            AppLog.notice("Health: \(failed.count) weigh-in deletes wait for the next sync", category: "health")
        }
        return written
    }

    private func save(_ entry: LogEntry, version: Int) async -> Bool {
        let values = entry.values
        let metadata: [String: Any] = ["NinaEntry": entry.uuid.uuidString, HKMetadataKeyFoodType: entry.displayName]
        var samples = Set<HKSample>()
        for item in HealthMapping.items {
            guard let value = values[item.nutrient], value > 0,
                  let type = HKQuantityType.quantityType(forIdentifier: HKQuantityTypeIdentifier(rawValue: item.identifier)),
                  store.authorizationStatus(for: type) == .sharingAuthorized else { continue }
            samples.insert(HKQuantitySample(type: type, quantity: HKQuantity(unit: Self.unit(item.unit), doubleValue: value),
                                            start: entry.time, end: entry.time, metadata: metadata))
        }
        guard !samples.isEmpty else { return true }
        var correlationMetadata = metadata
        correlationMetadata[HKMetadataKeySyncIdentifier] = HealthMapping.syncIdentifier(entry: entry.uuid)
        correlationMetadata[HKMetadataKeySyncVersion] = NSNumber(value: version)
        let correlation = HKCorrelation(type: HKCorrelationType(.food), start: entry.time, end: entry.time, objects: samples,
                                        metadata: correlationMetadata)
        do {
            try await store.save(correlation)
            return true
        } catch {
            lastError = error.localizedDescription
            AppLog.warning("Health write failed: \(error.localizedDescription)", category: "health")
            return false
        }
    }

    /// Deletes the samples Nina wrote with these metadata values (all nutrient types and the food
    /// correlations, or `types`). True when Health confirmed it for every type Nina may write –
    /// one it may no longer write can't be cleaned up anyway; the food correlations only hold
    /// those samples (best effort).
    private func delete(metadataValues: [String], key: String, types: [HKQuantityType]? = nil) async -> Bool {
        let predicate = HKQuery.predicateForObjects(withMetadataKey: key, allowedValues: metadataValues)
        let targets: [HKQuantityType] = types ?? HealthMapping.items.compactMap {
            HKQuantityType.quantityType(forIdentifier: HKQuantityTypeIdentifier(rawValue: $0.identifier))
        }
        var succeeded = true
        for type in targets where store.authorizationStatus(for: type) == .sharingAuthorized {
            let result = await deleteObjects(of: type, predicate: predicate)
            guard !result.succeeded else { continue }
            succeeded = false
            lastError = result.problem
            AppLog.warning("Health delete failed: \(result.problem ?? "unknown error")", category: "health")
            // Locked meanwhile: the other types would fail too.
            if result.locked { break }
        }
        if types == nil {
            let result = await deleteObjects(of: HKCorrelationType(.food), predicate: predicate)
            if !result.succeeded {
                AppLog.notice("Health: food correlations not deleted: \(result.problem ?? "unknown error")", category: "health")
            }
        }
        return succeeded
    }

    /// One delete by predicate, as Health answered it.
    private func deleteObjects(of type: HKObjectType, predicate: NSPredicate) async -> HealthDeletion {
        await withCheckedContinuation { (continuation: CheckedContinuation<HealthDeletion, Never>) in
            store.deleteObjects(of: type, predicate: predicate) { success, count, error in
                continuation.resume(returning: HealthDeletion(success: success, count: count, error: error))
            }
        }
    }

    /// A new weigh-in typed in Nina goes to Apple Health (marked `NinaWeight`, so Nina never reads
    /// it back as a Health weigh-in, with its sync identifier, so no device writes it twice).
    /// Imported history, deleted and implausible weigh-ins are never written (HealthWeightSync.writes).
    func writeWeight(_ weight: HealthWeightSync.Item) async {
        guard canWriteWeight, HealthWeightSync.writes(weight) else { return }
        await saveWeightSample(weight.kilograms, date: weight.time, id: weight.id, version: weight.version)
        await refreshReadings()
    }

    /// An edited or restored weigh-in: the sample Nina wrote for the old weight and time leaves
    /// Apple Health and the new one is written, so Health doesn't keep both. Nothing happens for
    /// imported history (never written, so nothing to replace either).
    func replaceWeight(old: (kilograms: Double, date: Date), with weight: HealthWeightSync.Item) async {
        guard canWriteWeight, HealthWeightSync.writes(weight) else { return }
        let removed = await deleteWeightSamples(kilograms: old.kilograms, date: old.date)
        if !removed.succeeded {
            // The next sync deletes it, unless the weigh-in has that weight and time again.
            handOff.add(weights: [HealthCleanup.Weight(kilograms: old.kilograms, time: old.date)])
        }
        await saveWeightSample(weight.kilograms, date: weight.time, id: weight.id, version: weight.version)
        await refreshReadings()
    }

    /// A deleted or undone weigh-in: the sample Nina wrote for it leaves Apple Health (found by its
    /// sync identifier, and by weight and time for samples written before there were identifiers).
    /// Returns whether there was one (only then does an Undo write it back). Imported history was
    /// never written, so nothing is removed for it.
    @discardableResult
    func deleteWeight(_ weight: HealthWeightSync.Item) async -> Bool {
        guard canWriteWeight, !weight.isImported else { return false }
        let byTime = await deleteWeightSamples(kilograms: weight.kilograms, date: weight.time)
        let byIdentifier = await deleteWeightSamples(syncIdentifier: HealthMapping.syncIdentifier(weightID: weight.id))
        if !byTime.succeeded || !byIdentifier.succeeded {
            // Refused (locked, a Health problem): the next sync deletes it, unless it is back by then.
            handOff.add(weights: [HealthCleanup.Weight(kilograms: weight.kilograms, time: weight.time)])
        }
        await refreshReadings()
        return byTime.count + byIdentifier.count > 0
    }

    /// Weigh-ins go to Health (and leave it) only from a store that keeps them.
    private var canWriteWeight: Bool {
        isAvailable && storeIsSaved && options.contains(.weight)
            && store.authorizationStatus(for: HKQuantityType(.bodyMass)) == .sharingAuthorized
    }

    /// Writes the weigh-in `id` (its uuid text) with a sync identifier and version: Health keeps one
    /// sample per identifier, the one with the highest version, whichever device wrote it.
    @discardableResult
    private func saveWeightSample(_ kilograms: Double, date: Date, id: String, version: Int) async -> Bool {
        let metadata: [String: Any] = [
            "NinaWeight": "1",
            HKMetadataKeySyncIdentifier: HealthMapping.syncIdentifier(weightID: id),
            HKMetadataKeySyncVersion: NSNumber(value: version),
        ]
        let sample = HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kilograms),
                                      start: date, end: date, metadata: metadata)
        do {
            try await store.save(sample)
            return true
        } catch {
            lastError = error.localizedDescription
            AppLog.warning("Health weight write failed: \(error.localizedDescription)", category: "health")
            return false
        }
    }

    /// The samples Nina wrote at `date` (within a second) with that weight (within 0.05 kg).
    private func weightPredicate(kilograms: Double, date: Date) -> NSPredicate {
        let kilo = HKUnit.gramUnit(with: .kilo)
        return NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: date.addingTimeInterval(-1), end: date.addingTimeInterval(1), options: []),
            HKQuery.predicateForObjects(withMetadataKey: "NinaWeight"),
            HKQuery.predicateForQuantitySamples(with: .greaterThanOrEqualTo, quantity: HKQuantity(unit: kilo, doubleValue: kilograms - 0.05)),
            HKQuery.predicateForQuantitySamples(with: .lessThanOrEqualTo, quantity: HKQuantity(unit: kilo, doubleValue: kilograms + 0.05)),
        ])
    }

    /// Whether Health already has the sample Nina wrote for this weigh-in.
    private func hasWeightSample(kilograms: Double, date: Date) async -> Bool {
        let predicate = weightPredicate(kilograms: kilograms, date: date)
        let type = HKQuantityType(.bodyMass)
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1, sortDescriptors: nil) { _, samples, _ in
                continuation.resume(returning: !(samples ?? []).isEmpty)
            }
            store.execute(query)
        }
    }

    /// Deletes the body-mass samples Nina wrote at `date` (within a second) with that weight
    /// (within 0.05 kg); says how many and whether Health confirmed it. Health only lets an app
    /// delete its own samples: weigh-ins from scales and other apps always stay.
    private func deleteWeightSamples(kilograms: Double, date: Date) async -> HealthDeletion {
        await deleteObjects(of: HKQuantityType(.bodyMass), predicate: weightPredicate(kilograms: kilograms, date: date))
    }

    /// Deletes the body-mass sample Nina wrote with this sync identifier (wherever its time is now).
    private func deleteWeightSamples(syncIdentifier: String) async -> HealthDeletion {
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [syncIdentifier]),
            HKQuery.predicateForObjects(withMetadataKey: "NinaWeight"),
        ])
        return await deleteObjects(of: HKQuantityType(.bodyMass), predicate: predicate)
    }

    private static func unit(_ text: String) -> HKUnit {
        switch text {
        case "kcal": .kilocalorie()
        case "mg": .gramUnit(with: .milli)
        case "mcg": .gramUnit(with: .micro)
        default: .gram()
        }
    }
    #else
    func requestAuthorization() async {}
    func refreshReadings() async {}
    func removeUndone(entryIDs: [String], waterIDs: [String]) async {}
    func scheduleSync(container: ModelContainer) {}
    func syncNow(container: ModelContainer) async {}
    func writeWeight(_ weight: HealthWeightSync.Item) async {}
    func replaceWeight(old: (kilograms: Double, date: Date), with weight: HealthWeightSync.Item) async {}
    @discardableResult
    func deleteWeight(_ weight: HealthWeightSync.Item) async -> Bool { false }
    #endif
}

extension WeightEntry {
    /// The weigh-in as the Apple Health writes see it; `HealthWeightSync.writes` decides whether
    /// it may be written (never imported history).
    var healthWeight: HealthWeightSync.Item {
        HealthWeightSync.Item(id: uuid.uuidString, kilograms: kilograms, time: time,
                              version: HealthMapping.syncVersion(modifiedAt: modifiedAt),
                              isDeleted: deletedAt != nil, isImported: HealthWeightSync.isImported(note: note))
    }
}

/// One weigh-in read from Apple Health (shown and used live, never stored).
struct HealthWeightSample: Equatable, Sendable {
    let date: Date
    let kilograms: Double
}

#if os(iOS)
/// How Health answered a delete. `succeeded` unless it is worth trying again: the iPhone was
/// locked, a permission that may come back was missing, or Health didn't answer at all (not a
/// HealthKit error). Any other answer from Health is final – above all "no data" when nothing
/// matched: there is nothing (more) to delete.
struct HealthDeletion: Sendable {
    var succeeded: Bool
    var count: Int
    /// The iPhone was locked (protected data): every delete fails until it is unlocked.
    var locked: Bool
    var problem: String?

    init(success: Bool, count: Int, error: Error?) {
        let code = (error as? HKError)?.code
        let retry: Bool
        switch code {
        case .errorDatabaseInaccessible?, .errorAuthorizationDenied?, .errorAuthorizationNotDetermined?, .errorRequiredAuthorizationDenied?:
            retry = true
        case .some:
            retry = false
        case nil:
            retry = !success
        }
        let done = success || !retry
        succeeded = done
        self.count = count
        locked = code == .errorDatabaseInaccessible
        problem = done ? nil : (error?.localizedDescription ?? "Health didn't answer")
    }
}
#endif

/// What this device already wrote to Health: entry id → version. Device-only file in Application
/// Support (never synced, never in iCloud).
struct HealthLedger: Codable {
    var versions: [String: Int] = [:]
    /// Weigh-ins this device made sure Health has (optional, so older ledger files still load).
    var weights: [String: HealthWeightSync.Mark]?
    /// What still has to leave Health: deletes Health refused so far (`HealthCleanup`; optional,
    /// so older ledger files still load).
    var cleanup: HealthCleanup?

    static var url: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(AppInfo.name, isDirectory: true)
            .appendingPathComponent("health-ledger.json")
    }

    static func load() -> HealthLedger {
        guard let url, let data = try? Data(contentsOf: url), let ledger = try? JSONDecoder().decode(HealthLedger.self, from: data) else {
            return HealthLedger()
        }
        return ledger
    }

    func save() {
        guard let url = Self.url, let data = try? JSONEncoder().encode(self) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// Forgets entries older than the sync window (they stay in Health).
    mutating func prune(keeping ids: Set<String>) {
        versions = versions.filter { ids.contains($0.key) }
    }
}
