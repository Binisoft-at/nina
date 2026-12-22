import Foundation
import BinisoftKitCore
import NinaCore
#if os(iOS) || os(watchOS)
import WidgetKit
#endif
#if os(iOS)
import AppIntents
#endif

/// The widget snapshots in the shared App Group: `<group>/Nina/today.json` – today's numbers only,
/// never the diary – and `<group>/Nina/coach.json` for the coach widget (`CoachSnapshot`). On the watch the same file feeds the complications; the iPhone also hands its
/// snapshot to the watch (`PhoneWatchLink`, through `didWrite`), so the watch face follows what is
/// logged on the iPhone or the Mac. Compiled into the widgets too: nothing here starts a
/// connection – the iPhone app sets `didWrite` at launch, the widgets never do.
enum WidgetBridge {
    nonisolated(unsafe) private static var lastPublished: TodaySnapshot?
    /// Today's active energy from Apple Health (kcal) with the calendar day it was read for.
    nonisolated(unsafe) private static var storedBonus: ActivityBonus?
    nonisolated(unsafe) private static var bonusRead = false
    /// Called after a new snapshot was written (the iPhone app hands it on to the Apple Watch).
    /// nil in the widgets, on the Mac and on the watch.
    nonisolated(unsafe) static var didWrite: ((TodaySnapshot) -> Void)?

    /// Device-only (never synced, kept out of device backups – it is read from Apple Health): the
    /// bonus outlives a relaunch, so a background refresh (a CloudKit import, a notification
    /// button, Siri) doesn't drop it from the widget's budget.
    private static let bonusFile = DeviceOnlyFile<ActivityBonus>(name: "activity-bonus.json")
    /// Where earlier builds kept it (UserDefaults, which device backups include): removed.
    private static let legacyBonusKey = "nina.widget.activityBonus"

    private struct ActivityBonus: Codable, Equatable {
        var day: String
        var kilocalories: Double
    }

    /// Active energy (kcal) from Apple Health today, as last read by the Health service; 0 when
    /// it was read on another day (yesterday's must never raise today's budget). Setting it stores
    /// it for today.
    static var activityBonus: Double {
        get { activityBonus(on: DayKey(date: Date())) }
        set { setActivityBonus(newValue, day: DayKey(date: Date())) }
    }

    /// The bonus read for `day`, else 0.
    static func activityBonus(on day: DayKey) -> Double {
        if !bonusRead {
            bonusRead = true
            storedBonus = bonusFile.read(movingLegacy: legacyBonusKey) { try? JSONDecoder().decode(ActivityBonus.self, from: $0) }
        }
        guard let stored = storedBonus, stored.day == day.rawValue, stored.kilocalories.isFinite else { return 0 }
        return max(0, stored.kilocalories)
    }

    /// Remembers the active energy read for `day` (the calendar day of the reading).
    static func setActivityBonus(_ kilocalories: Double, day: DayKey) {
        let bonus = ActivityBonus(day: day.rawValue, kilocalories: kilocalories.isFinite ? max(0, kilocalories) : 0)
        DeviceOnlyFile<ActivityBonus>.forgetLegacy(key: legacyBonusKey)
        guard !bonusRead || bonus != storedBonus else { return }
        bonusRead = true
        storedBonus = bonus
        bonusFile.write(bonus)
    }

    static var folder: URL? {
        guard let group = AppIdentifiers.main.sharedAppGroup,
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        return root.appendingPathComponent(AppInfo.name, isDirectory: true)
    }

    /// Writes the snapshot and reloads the widgets when something changed. Kept out of device
    /// backups, like the coach's: its budget can hold today's active energy from Apple Health.
    static func publish(_ snapshot: TodaySnapshot) {
        guard !snapshot.hasSameContent(as: lastPublished), let folder else { return }
        do {
            let file = SnapshotFile<TodaySnapshot>(folder: folder, name: TodaySnapshot.fileName)
            try file.write(snapshot)
            DeviceOnlyFile<TodaySnapshot>.excludeFromBackup(file.url)
            lastPublished = snapshot
            // Only the widgets drawn from today's numbers (the coach widget reloads with its own
            // snapshot): the system's reload budget is per widget.
            reloadTodayWidgets()
            didWrite?(snapshot)
        } catch {
            AppLog.warning("Widget snapshot not written: \(error.localizedDescription)", category: "widgets")
        }
    }

    static func read() -> TodaySnapshot? {
        guard let folder else { return nil }
        return SnapshotFile<TodaySnapshot>(folder: folder, name: TodaySnapshot.fileName).read()
    }

    /// The next publish writes and reloads even when the numbers didn't change: after the app
    /// applied waiting widget actions (the widgets drew them already and must now draw what is
    /// stored), or when an action changed nothing.
    static func forgetPublished() {
        lastPublished = nil
    }

    // MARK: Coach widget

    /// The coach widget's kind (`CoachWidget`): only its timelines reload on a coach change.
    static let coachKind = WidgetKinds.coach
    nonisolated(unsafe) private static var lastCoach: CoachSnapshot?

    /// The next coach publish writes and reloads even when nothing changed (a check tick the app
    /// applied: the widget drew it already).
    static func forgetCoachPublished() {
        lastCoach = nil
    }

    /// Writes the coach snapshot (`<group>/Nina/coach.json`) and reloads the coach widget when
    /// something changed. Device-only: the file is kept out of device backups too, since its
    /// average can count Apple Health weigh-ins (shown on this device only, never synced).
    static func publishCoach(_ snapshot: CoachSnapshot) {
        guard !snapshot.hasSameContent(as: lastCoach), let folder else { return }
        let file = SnapshotFile<CoachSnapshot>(folder: folder, name: CoachSnapshot.fileName)
        do {
            try file.write(snapshot)
            lastCoach = snapshot
            DeviceOnlyFile<CoachSnapshot>.excludeFromBackup(file.url)
            #if os(iOS) || os(watchOS)
            WidgetCenter.shared.reloadTimelines(ofKind: coachKind)
            #endif
            #if os(iOS)
            // The Daily Check control shows a check's state from this file.
            ControlCenter.shared.reloadControls(ofKind: WidgetKinds.checkControl)
            #endif
        } catch {
            AppLog.warning("Coach widget snapshot not written: \(error.localizedDescription)", category: "widgets")
        }
    }

    static func readCoach() -> CoachSnapshot? {
        guard let folder else { return nil }
        return SnapshotFile<CoachSnapshot>(folder: folder, name: CoachSnapshot.fileName).read()
    }
}

/// A small JSON file in this app's Application Support (`Nina/Device only/`) that stays on this
/// device: never synced, and kept out of iCloud and computer backups (`isExcludedFromBackup`).
/// For what holds a value read from Apple Health – App Store guideline 5.1.3(ii) keeps Health data
/// out of iCloud, device backups included. Plain JSON (dates as seconds, so they compare exactly
/// after the trip). A missing or unreadable file reads as nil.
struct DeviceOnlyFile<Value: Codable> {
    let url: URL?

    init(name: String) {
        url = Self.folder?.appendingPathComponent(name)
    }

    static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(AppInfo.name, isDirectory: true)
            .appendingPathComponent("Device only", isDirectory: true)
    }

    func read() -> Value? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    /// Writes the value (nil removes the file); the folder and the file are excluded from backups.
    func write(_ value: Value?) {
        guard let url else { return }
        guard let value else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        do {
            let folder = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            Self.excludeFromBackup(folder)
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
            // An atomic write replaces the file, so the mark is set again after every write.
            Self.excludeFromBackup(url)
        } catch {
            AppLog.warning("Device-only file not written: \(error.localizedDescription)", category: "store")
        }
    }

    /// Keeps the file or folder at `url` out of iCloud and computer backups.
    static func excludeFromBackup(_ url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }

    /// The value, else – once – the one an earlier build kept in UserDefaults under `key` (which
    /// backups include): moved into this file and removed there.
    func read(movingLegacy key: String, decode: (Data) -> Value?) -> Value? {
        if let value = read() {
            Self.forgetLegacy(key: key)
            return value
        }
        guard !DeviceOnlyLegacy.forgotten.contains(key) else { return nil }
        let legacy = UserDefaults.standard.data(forKey: key).flatMap(decode)
        Self.forgetLegacy(key: key)
        if let legacy { write(legacy) }
        return legacy
    }

    /// Removes a value an older build kept in UserDefaults (which backups include), once per
    /// launch and key.
    static func forgetLegacy(key: String) {
        guard !DeviceOnlyLegacy.forgotten.contains(key) else { return }
        DeviceOnlyLegacy.forgotten.insert(key)
        UserDefaults.standard.removeObject(forKey: key)
    }
}

/// The legacy UserDefaults keys already removed in this launch.
private enum DeviceOnlyLegacy {
    nonisolated(unsafe) static var forgotten: Set<String> = []
}

#if os(iOS)
// MARK: - Controls (Control Center, Lock Screen, Action button)

/// A nina:// link a control or a Shortcut asked the app to open. The intents below run in the
/// app (they open it first); the app hands over its window model once it is ready
/// (`CoachWidgetFeed` sets `handler`), and a link asked for before that – a cold start – waits
/// here and is opened once, right after. Compiled into the widgets too, where nothing sets it.
@MainActor
enum NinaIntentRoute {
    /// Opens a link in the app's window; nil until the app is ready (and always in the widgets).
    static var handler: ((URL) -> Void)?
    private static var pending: (url: URL, at: Date)?

    static func open(_ link: String) {
        guard let url = URL(string: link) else { return }
        if let handler {
            handler(url)
        } else {
            pending = (url, Date())
        }
    }

    /// The link asked for before the app was ready, once; nil after a minute (a launch that never
    /// got that far shouldn't open a sheet much later).
    static func takePending(now: Date = Date()) -> URL? {
        defer { pending = nil }
        guard let pending, now.timeIntervalSince(pending.at) < 60 else { return nil }
        return pending.url
    }
}

/// "Log Food" in Control Center, on the Lock Screen or the Action button: opens Nina at Log Food
/// for the meal that fits the time (nina://add). Compiled into the app and the widget extension –
/// the control names it, the app runs it.
struct NinaOpenLogFoodIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Log Food"
    static let description: IntentDescription? = IntentDescription("Opens Nina at Log Food for the meal that fits the time.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        NinaIntentRoute.open("\(AppInfo.urlScheme)://add")
        return .result()
    }
}

/// "Weigh In": opens Nina at the weigh-in sheet (nina://weigh).
struct NinaOpenWeighInIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Weigh-In"
    static let description: IntentDescription? = IntentDescription("Opens Nina at the weigh-in, ready to type today's weight.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        NinaIntentRoute.open("\(AppInfo.urlScheme)://weigh")
        return .result()
    }
}

/// "Scan Barcode" in Control Center, on the Lock Screen or the Action button: opens Nina at the
/// barcode scanner (nina://scan).
struct NinaOpenScanIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Barcode Scanner"
    static let description: IntentDescription? = IntentDescription("Opens Nina at the barcode scanner, ready to scan a package.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        NinaIntentRoute.open(NinaLink.scan.string(scheme: AppInfo.urlScheme))
        return .result()
    }
}

/// "Quick Calories": opens Nina at Quick Calories, to log a number of kcal (nina://quick).
struct NinaOpenQuickCaloriesIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Quick Calories"
    static let description: IntentDescription? = IntentDescription("Opens Nina at Quick Calories, to log a number of calories.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        NinaIntentRoute.open(NinaLink.quick.string(scheme: AppInfo.urlScheme))
        return .result()
    }
}

/// "Add Water": opens Nina and adds a glass (the glass size from Settings) with Undo in the toast
/// (nina://water). Siri's "Log Water" adds water without opening the app.
struct NinaOpenAddWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Nina and Add Water"
    static let description: IntentDescription? = IntentDescription("Opens Nina and adds a glass of water (your glass size) to today, with Undo.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        NinaIntentRoute.open("\(AppInfo.urlScheme)://water")
        return .result()
    }
}
#endif
