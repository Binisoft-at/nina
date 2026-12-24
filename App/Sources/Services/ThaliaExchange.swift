#if !os(watchOS)
import Foundation
import CoreData
import SwiftData
import Observation
import BinisoftKit
import NinaCore
#if os(macOS)
import Security
#endif

// Nina → Thalia (Binisoft exchange, format v1; docs/THALIA.md). On each iPhone, iPad and Mac, Nina
// writes the day's calories, protein, carbs, fat, water and morning weight from its synced store into
// the shared App Group: `<group>/Nina/exchange/source.json` and `days/<YYYY-MM-DD>.json` (NinaCore:
// `ThaliaFeed`, `ThaliaExchangeWriter`). Thalia reads them when it opens on the same device. Since
// 1.9.0 the day files also carry the nutrition score (while it is shown) and, for Hera, which reads
// the same files (docs/HERA.md), fiber, sugar, saturated fat, sodium, caffeine, alcohol, the first
// and last meal and the day's targets (`ThaliaFeed.Extra`). The
// switch "An Thalia liefern" syncs to every device (`SyncedSettings`). Never on the watch,
// never from the demo, the tour's practice store, previews, tests or an in-memory store; on the Mac
// only when the signed app really has the App Group. Never an error on screen – the app log only.
// Hera's own score file is HeraDelivery's (HeraDelivery.swift).

/// The App Group side of the exchange: Nina's folder, Thalia's catalog, the change notification.
enum ThaliaExchange {
    /// `<group>/Nina` – nil without the App Group (unsigned builds), and on the Mac when the signed
    /// app doesn't have it (macOS would ask for access to other apps' data instead). Checked once
    /// per launch; call it off the main thread, never during launch.
    static func appFolder() -> URL? {
        groupRoot()?.appendingPathComponent(ThaliaFeed.folderName, isDirectory: true)
    }

    /// The App Group's folder (checked once, then remembered).
    static func groupRoot() -> URL? {
        check.value {
            guard let group = AppIdentifiers.main.sharedAppGroup else {
                AppLog.notice("Thalia: this build has no App Group, nothing is written", category: "thalia")
                return nil
            }
            #if os(macOS)
            guard hasAppGroupEntitlement(group) else {
                AppLog.notice("Thalia: the signed app doesn't have \(group), nothing is written", category: "thalia")
                return nil
            }
            #endif
            guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
                AppLog.notice("Thalia: no App Group folder on this device, nothing is written", category: "thalia")
                return nil
            }
            return root
        }
    }

    /// Thalia's catalog on this device (goals, categories, measures – structure only), read
    /// tolerantly. Nina doesn't use it (no category choice); nil when Thalia hasn't written one.
    static func catalog() -> ExchangeCatalog? {
        guard let root = groupRoot() else { return nil }
        return ThaliaFeed.catalog(try? Data(contentsOf: ThaliaFeed.catalogURL(groupRoot: root)))
    }

    /// A failure for the app log, without folder paths: the writer's reason (the day file and the
    /// error's domain and code), or the error's domain and code (`LogText`).
    static func logText(_ error: Error) -> String {
        (error as? ThaliaExchangeWriter.SyncFailure)?.reason ?? LogText.error(error)
    }

    /// Tells Thalia that files changed: the Darwin notification `at.binisoft.exchange.changed`.
    static func postChanged() {
        #if os(iOS) || os(macOS)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(BinisoftExchange.changedNotification as CFString), nil, nil, true)
        #endif
    }

    #if os(macOS)
    /// Whether the signed app has `group` among its App Groups. Call it off the main thread.
    static func hasAppGroupEntitlement(_ group: String) -> Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let value = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil)
        guard let groups = value as? [String] else { return false }
        return groups.contains(group)
    }
    #endif

    private static let check = GroupCheck()
}

/// The App Group check, made once per process (any thread).
private final class GroupCheck: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    private var root: URL?

    func value(_ make: () -> URL?) -> URL? {
        lock.lock()
        if done {
            defer { lock.unlock() }
            return root
        }
        lock.unlock()
        let made = make()
        lock.lock()
        defer { lock.unlock() }
        if !done {
            root = made
            done = true
        }
        return root
    }
}

/// Runs Nina's passes for Thalia. Each pass reads the last 62 days from the store on the main actor
/// into plain values and does everything else off the main thread: the day values, the changed day
/// files, `source.json`, the Darwin notification. Triggers: every own save (`.ninaDataChanged`,
/// after 2 s of quiet), the end of the own CloudKit import, coming to the foreground
/// (`becameActive`), the day change, and the switch.
///
/// The switch "An Thalia liefern" is one setting for all devices (`SyncedSettings.thaliaDeliver` in
/// the synced profile): off on one device is off on every device. Each device follows it at its
/// next trigger – off: one pass without values empties its day files, then nothing is written
/// until it is on again (only day files older than 62 days are still deleted, once a day);
/// `source.json` stays. The time of the last write and "emptied" are per device (UserDefaults).
/// The old device-only switch (`nina.thalia.deliver`) is moved into the synced setting once.
@MainActor
@Observable
final class ThaliaDelivery {
    /// The device-only switch of the first version: an "off" there is moved into the synced
    /// setting once (`SyncedSettings.thaliaSwitch`), then the key is removed.
    static let deviceSwitchKey = "nina.thalia.deliver"
    /// When a pass last wrote a file on this device.
    static let lastWrittenKey = "nina.thalia.lastWritten"
    /// Off and this device's day files emptied: nothing to do until it is on again.
    static let clearedKey = "nina.thalia.cleared"
    /// Quiet time after a trigger (saves come in bursts).
    nonisolated static let debounce: Duration = .seconds(2)
    /// The first pass waits longer, so it never slows the launch.
    nonisolated static let firstDelay: Duration = .seconds(5)

    /// SwiftUI previews and test runs never write.
    nonisolated static var isPreviewOrTest: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" || environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    /// Whether this model may write at all: the real store, not the demo, the tour, a preview or a test.
    let canWrite: Bool
    /// "An Thalia liefern" – the synced switch as this device follows it.
    private(set) var isOn: Bool
    /// When a pass last wrote a day file or `source.json` on this device.
    private(set) var lastWritten: Date?

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var hasRun = false
    /// Off: the day the expired day files were last deleted.
    @ObservationIgnored private var cleanedDay: String?

    /// `canWrite` false (demo, tour, previews): the switch works on screen only and nothing is
    /// read from or written to the device or the store.
    init(container: ModelContainer, canWrite: Bool, defaults: UserDefaults = .standard) {
        self.container = container
        self.defaults = defaults
        self.canWrite = canWrite && !ThaliaDelivery.isPreviewOrTest
            && !container.configurations.contains { $0.isStoredInMemoryOnly }
        isOn = true
        lastWritten = self.canWrite ? defaults.object(forKey: ThaliaDelivery.lastWrittenKey) as? Date : nil
        // Where the switch stands now (the profile is read anyway at launch); nothing is written yet.
        if self.canWrite { isOn = currentSwitch().isOn }
    }

    /// The line under the switch (German, like the section): "Zuletzt geschrieben: …",
    /// "Noch nichts geschrieben" or "Aus".
    var statusText: String {
        ThaliaFeed.statusLine(isOn: isOn, lastWritten: lastWritten)
    }

    /// Starts listening (own saves, the CloudKit import, the day change); the first pass follows a
    /// few seconds after launch.
    func start() {
        guard canWrite, !started else { return }
        started = true
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .ninaDataChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.passSoon() }
        })
        // Saves that don't go through NinaStore: ⌘Z and shake to undo work on the main context.
        observers.append(center.addObserver(forName: ModelContext.didSave, object: container.mainContext, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.passSoon() }
        })
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.passSoon() }
        })
        // Changes from the other devices (the switch among them): right after the own CloudKit import ends.
        observers.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil,
                                            queue: .main) { [weak self] note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event, event.type == .import, event.endDate != nil else { return }
            MainActor.assumeIsolated { self?.passSoon() }
        })
        passSoon(after: ThaliaDelivery.firstDelay)
    }

    /// The app came to the foreground.
    func becameActive() {
        passSoon()
    }

    /// The switch, for all devices: on writes everything here at once, off empties this device's
    /// day files once (the other devices follow at their next pass).
    func setDeliver(_ on: Bool) {
        guard on != isOn else { return }
        guard canWrite else {
            isOn = on
            return
        }
        NinaStore(context: container.mainContext).updateSyncedSettings { $0.thaliaDeliver = on }
        defaults.removeObject(forKey: ThaliaDelivery.deviceSwitchKey)
        follow(on)
        pending?.cancel()
        runPass()
    }

    /// Settings → Thalia appeared: a switch changed on another device shows (and acts) right away.
    func checkSwitch() {
        if refreshSwitch() { passSoon() }
    }

    /// A pass after `after` of quiet (a newer trigger starts the wait again). It first follows the
    /// synced switch; off with the day files emptied, only the daily clean-up of expired files.
    func passSoon(after delay: Duration = ThaliaDelivery.debounce) {
        guard canWrite else { return }
        let wait = hasRun ? delay : max(delay, ThaliaDelivery.firstDelay)
        pending?.cancel()
        pending = Task { @MainActor [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled, let self else { return }
            self.refreshSwitch()
            if self.hasWork { self.runPass() } else { self.cleanUp() }
        }
    }

    // MARK: The switch

    /// The switch as the synced profile and this device say now (reads only).
    private func currentSwitch() -> SyncedSettings.ThaliaSwitch {
        let synced = NinaStore(context: container.mainContext).syncedSettings()
        return SyncedSettings.thaliaSwitch(synced: synced,
                                           deviceValue: defaults.object(forKey: ThaliaDelivery.deviceSwitchKey) as? Bool)
    }

    /// Follows the synced switch: moves the old device-only "off" into it once, then drops the old
    /// key. Returns whether the switch changed on this device.
    @discardableResult
    private func refreshSwitch() -> Bool {
        guard canWrite else { return false }
        let resolved = currentSwitch()
        if let value = resolved.migrate {
            NinaStore(context: container.mainContext).updateSyncedSettings { $0.thaliaDeliver = value }
            AppLog.info("Thalia: this device's switch (\(value ? "on" : "off")) now counts for all devices", category: "thalia")
        }
        if resolved.dropsDeviceValue {
            defaults.removeObject(forKey: ThaliaDelivery.deviceSwitchKey)
        }
        return follow(resolved.isOn)
    }

    /// The switch changed on this device: off needs one emptying pass here.
    @discardableResult
    private func follow(_ on: Bool) -> Bool {
        guard on != isOn else { return false }
        isOn = on
        defaults.set(false, forKey: ThaliaDelivery.clearedKey)
        AppLog.info(on ? "Thalia: delivering on" : "Thalia: delivering off, emptying the day files", category: "thalia")
        return true
    }

    // MARK: Passes

    /// On, or off with the day files not emptied yet.
    private var hasWork: Bool {
        isOn || !defaults.bool(forKey: ThaliaDelivery.clearedKey)
    }

    /// Off: the expired day files weren't deleted yet today.
    private var needsCleanUp: Bool {
        cleanedDay != ExchangeDate.day(Date())
    }

    /// Off: deletes the day files older than 62 days (they would stay forever otherwise) and
    /// writes nothing – off the main thread, once a day.
    private func cleanUp() {
        guard canWrite, !hasWork, needsCleanUp, !running else { return }
        let today = ExchangeDate.day(Date())
        cleanedDay = today
        Task.detached(priority: .utility) {
            guard let folder = ThaliaExchange.appFolder() else { return }
            do {
                if try ThaliaExchangeWriter.removeExpired(appFolder: folder, today: today) { ThaliaExchange.postChanged() }
            } catch {
                if (error as? ThaliaExchangeWriter.SyncFailure)?.changed == true { ThaliaExchange.postChanged() }
                AppLog.warning("Thalia: old day files not deleted: \(ThaliaExchange.logText(error))", category: "thalia")
            }
        }
    }

    /// Reads the window from the store now (the day scores off the main thread, `ExchangeScores`),
    /// then writes off the main thread. A trigger meanwhile runs another pass afterwards.
    private func runPass() {
        guard canWrite, hasWork else { return }
        guard !running else {
            again = true
            return
        }
        running = true
        hasRun = true
        let deliver = isOn
        let now = Date()
        let timeZone = TimeZone.current
        let today = ExchangeDate.day(now, timeZone: timeZone)
        let records = deliver ? self.records(today: today) : ThaliaPassRecords()
        let appVersion = AppVersion.main.marketing
        let container = self.container
        Task { @MainActor [weak self] in
            var pass = records
            // "Show nutrition score" off: no score facts, and no refs for them.
            if deliver, pass.scoreShown, let window = ExchangeScores.window(now: now, timeZone: timeZone) {
                let scores = await ExchangeScores.scores(container: container, from: window.first, through: window.last)
                pass.scores = ThaliaFeed.scoreValues(scores)
                pass.finalScores = ThaliaFeed.finalScoreDays(scores)
            }
            let result = await Task.detached(priority: .utility) { [pass] in
                ThaliaDelivery.write(pass, deliver: deliver, appVersion: appVersion, today: today, now: now, timeZone: timeZone)
            }.value
            if let self {
                self.finish(result, deliver: deliver, now: now)
            }
        }
    }

    private func finish(_ result: WriteResult, deliver: Bool, now: Date) {
        running = false
        if result == .written || result == .partly {
            lastWritten = now
            defaults.set(now, forKey: ThaliaDelivery.lastWrittenKey)
        }
        // Off, and the day files are empty now: nothing more until it is on again.
        if !deliver, !isOn, result == .written || result == .unchanged {
            defaults.set(true, forKey: ThaliaDelivery.clearedKey)
            // This pass deleted the expired files too.
            cleanedDay = ExchangeDate.day(now)
        }
        if again {
            again = false
            passSoon()
        }
    }

    /// The last 62 days of diary entries, water logs and weigh-ins as plain values (Nina's synced
    /// store), the morning rule of the profile and each day's rule for the daily checks.
    private func records(today: String) -> ThaliaPassRecords {
        guard let last = DayKey(today), let start = BinisoftExchange.day(today, adding: -BinisoftExchange.keepDays),
              let first = DayKey(start) else { return ThaliaPassRecords() }
        let store = NinaStore(context: container.mainContext)
        // A nutrient an entry has no value for stays nil (not 0), so a day where no entry has one
        // leaves that metric out. Fiber, sugar, saturated fat, sodium, caffeine and alcohol for Hera
        // (numbers and times only – never a food's name).
        let food = store.entries(from: first, through: last).map { entry in
            let values = entry.values
            return ThaliaFeed.FoodRecord(id: entry.uuid.uuidString, day: entry.dayKey.rawValue, time: entry.time,
                                         energy: values[.energy], protein: values[.protein], carbs: values[.carbs],
                                         fat: values[.fat], fiber: values[.fiber], sugar: values[.sugar],
                                         saturatedFat: values[.saturatedFat], sodium: values[.sodium],
                                         caffeine: values[.caffeine], alcohol: values[.alcohol],
                                         isEaten: entry.entryStatus == .eaten,
                                         isDeleted: entry.deletedAt != nil, isFromHealth: ThaliaFeed.isHealthSource(entry.source))
        }
        // Today's water card: the sum of the day's water logs.
        let water = store.water(from: first, through: last).map { log in
            ThaliaFeed.WaterRecord(id: log.uuid.uuidString, day: log.dayKey.rawValue, time: log.time, milliliters: log.amount,
                                   isDeleted: log.deletedAt != nil)
        }
        // Weigh-ins in Nina (typed, from the watch or imported). Weights read from Apple Health
        // are never stored in Nina, so none of them is here.
        let firstKey = first.rawValue, lastKey = last.rawValue
        let descriptor = FetchDescriptor<WeightEntry>(
            predicate: #Predicate<WeightEntry> { $0.day >= firstKey && $0.day <= lastKey && $0.deletedAt == nil }
        )
        let weights = ((try? container.mainContext.fetch(descriptor)) ?? []).map { entry in
            ThaliaFeed.WeightRecord(id: entry.uuid.uuidString, day: entry.dayKey.rawValue, time: entry.time,
                                    kilograms: entry.kilograms, isDeleted: entry.deletedAt != nil,
                                    isImported: HealthWeightSync.isImported(note: entry.note),
                                    utcOffset: WeighInZone.offset(in: entry.note))
        }
        // The profile's settings with the day-type marks (`NinaStore.settings`), so a day marked
        // "Tennis" has the targets Today shows for it.
        let settings = store.settings
        let rule = ThaliaFeed.WeighInRule(cutoffMinutes: settings.plan.routine.morningCutoffMinutes,
                                          dayStartHour: settings.dayStartHour)
        // The daily checks (Thalia 1.12) and the day's targets for Hera (1.9.0): each day's targets as
        // Today shows them (day type, phase, profile – never the activity bonus), a coaching pause and
        // the "Log Is Incomplete" mark. Without goals the standard targets are nobody's: no targets go.
        let calendar = store.calendar
        let incomplete = store.incompleteDays(from: first, through: last)
        let hasGoals = store.profile() != nil || settings.plan.isSetUp
        var days: [String: ThaliaFeed.DayRule] = [:]
        for day in DayKey.range(first, through: last, calendar: calendar) {
            days[day.rawValue] = ThaliaFeed.DayRule(targets: settings.targets(for: day, calendar: calendar),
                                                    isPaused: settings.plan.isPaused(on: day),
                                                    isIncomplete: incomplete.contains(day), hasGoals: hasGoals)
        }
        return ThaliaPassRecords(food: food, water: water, weights: weights, rule: rule, days: days,
                                 scoreShown: settings.synced.nutritionScore)
    }

    enum WriteResult: Equatable, Sendable {
        /// `partly`: some files were written, another one failed (the next pass tries again).
        case written, partly, unchanged, noFolder, failed
    }

    /// One pass's file work (off the main thread): the day files (empty ones when `deliver` is off),
    /// `source.json` while it is on (it stays when off), then the Darwin notification once if
    /// anything was written.
    nonisolated static func write(_ records: ThaliaPassRecords, deliver: Bool, appVersion: String, today: String, now: Date,
                                  timeZone: TimeZone) -> WriteResult {
        guard let folder = ThaliaExchange.appFolder() else { return .noFolder }
        let facts = deliver
            ? ThaliaFeed.facts(food: records.food, water: records.water, weights: records.weights, rule: records.rule,
                               days: records.days, scores: records.scores, finalScores: records.finalScores, today: today,
                               timeZone: timeZone)
            : [:]
        var changed = false
        var failed = false
        do {
            changed = try ThaliaExchangeWriter.sync(facts, source: ThaliaFeed.source, appFolder: folder, today: today, now: now,
                                                    timeZone: timeZone)
        } catch {
            failed = true
            // The other days were still written: Thalia hears about those.
            if (error as? ThaliaExchangeWriter.SyncFailure)?.changed == true { changed = true }
            AppLog.warning("Thalia: day files not written: \(ThaliaExchange.logText(error))", category: "thalia")
        }
        if deliver {
            do {
                // Written at once when the refs changed (six metrics and five checks since 1.6.0, the
                // metrics beyond the table since 1.9.0, the score's ref with its switch), else once a day.
                let info = ThaliaFeed.sourceInfo(appVersion: appVersion, now: now, timeZone: timeZone, score: records.scoreShown)
                if try ThaliaExchangeWriter.syncSource(info, appFolder: folder, today: today, timeZone: timeZone) { changed = true }
            } catch {
                failed = true
                AppLog.warning("Thalia: source.json not written: \(ThaliaExchange.logText(error))", category: "thalia")
            }
        }
        guard changed else { return failed ? .failed : .unchanged }
        ThaliaExchange.postChanged()
        AppLog.debug(deliver ? "Thalia: day values updated" : "Thalia: day values emptied", category: "thalia")
        return failed ? .partly : .written
    }
}

/// One pass's records as plain values: read on the main actor, written off it.
struct ThaliaPassRecords: Sendable {
    var food: [ThaliaFeed.FoodRecord] = []
    var water: [ThaliaFeed.WaterRecord] = []
    var weights: [ThaliaFeed.WeightRecord] = []
    var rule = ThaliaFeed.WeighInRule()
    /// Diary day → what decides its daily checks.
    var days: [String: ThaliaFeed.DayRule] = [:]
    /// "Show nutrition score" (synced): only then the score facts and the score's refs.
    var scoreShown = true
    /// Diary day → its nutrition score, so far or final (`ThaliaFeed.scoreValues`).
    var scores: [String: Int] = [:]
    /// The diary days whose score is final (`ThaliaFeed.finalScoreDays`): `nutrition_final`.
    var finalScores: Set<String> = []
}
#endif
