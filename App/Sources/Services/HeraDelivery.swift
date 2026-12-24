#if !os(watchOS)
import Foundation
import CoreData
import SwiftData
import Observation
import BinisoftKit
import NinaCore

// Nina → Hera (round 10; docs/HERA.md, agreed with Hera's session in hera/docs/SISTER-APPS.md). On
// each iPhone, iPad and Mac, Nina writes the nutrition scores of the last 62 days, with their parts
// and today's tip, into `<group>/Nina/hera/score.json` (NinaCore `HeraScoreFile`, `HeraScoreWriter`)
// and posts the Darwin notification `at.binisoft.nina.hera.changed`. Hera reads Nina's day facts
// (fiber, caffeine, the first and the last meal, the targets …) from Thalia's exchange files
// (ThaliaExchange.swift), not from here.
//
// Written only while "Show nutrition score" and "Deliver to Hera" are on (both synced to every
// device, `SyncedSettings.deliversScoreToHera`) and Hera's folder `<group>/Hera/` exists on this
// device; otherwise a file Nina wrote earlier is removed. Only Nina's own records – never Apple
// Health. Never on the watch, never from the demo, the tour's practice store, previews, tests or an
// in-memory store. Never an error on screen – the app log only (no food names, no scores).

/// Runs Nina's passes for Hera, with the same triggers as Thalia's (`ThaliaDelivery`): every own
/// save (after 2 s of quiet), the end of the own CloudKit import, the foreground, the day change and
/// the switch. A pass looks for Hera's folder off the main thread, reads the scores only when it
/// will write them (`ExchangeScores`, shared with Thalia's pass), and writes off the main thread –
/// only when the scores changed, or once a day.
@MainActor
@Observable
final class HeraDelivery {
    /// When a pass last wrote the file on this device.
    static let lastWrittenKey = "nina.hera.lastWritten"
    /// Quiet time after a trigger (saves come in bursts) – as Thalia's, so both share one score read.
    nonisolated static let debounce: Duration = ThaliaDelivery.debounce
    /// The first pass waits longer, so it never slows the launch.
    nonisolated static let firstDelay: Duration = ThaliaDelivery.firstDelay

    /// What a pass did.
    enum Outcome: Equatable, Sendable {
        case done(HeraScoreWriter.Change)
        /// The file couldn't be written or removed (the app log says why).
        case failed
        /// This build or device has no App Group: nothing can be written.
        case noGroup
    }

    /// Whether this model may write at all: the real store, not the demo, the tour, a preview or a test.
    let canWrite: Bool
    /// "Deliver to Hera" (synced).
    private(set) var isOn = true
    /// "Show nutrition score" (synced): off, nothing goes to Hera either.
    private(set) var scoreShown = true
    /// Whether Hera's folder was there at the last pass; nil before the first pass.
    private(set) var heraFound: Bool?
    /// When a pass last wrote the file on this device.
    private(set) var lastWritten: Date?

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var hasRun = false
    /// Off, and the file is gone: nothing to do until it is on again.
    @ObservationIgnored private var cleared = false

    /// `canWrite` false (demo, tour, previews): the switch works on screen only and nothing is
    /// read from or written to the device or the store.
    init(container: ModelContainer, canWrite: Bool, defaults: UserDefaults = .standard) {
        self.container = container
        self.defaults = defaults
        self.canWrite = canWrite && !ThaliaDelivery.isPreviewOrTest
            && !container.configurations.contains { $0.isStoredInMemoryOnly }
        lastWritten = self.canWrite ? defaults.object(forKey: HeraDelivery.lastWrittenKey) as? Date : nil
        if self.canWrite { refreshSwitch() }
    }

    /// The line under the switch: "Last written …", "Nothing written yet", "Hera isn't on this
    /// device", "Off" or "Off while the nutrition score is hidden".
    var statusText: String {
        HeraScoreWriter.statusLine(scoreShown: scoreShown, isOn: isOn, heraFound: heraFound, lastWritten: lastWritten)
    }

    /// Both switches on: the file is kept up to date (when Hera is on this device).
    var delivers: Bool { isOn && scoreShown }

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
        // A new day: today's score starts, yesterday's is final – and the daily fresh `writtenAt`.
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.passSoon() }
        })
        // Changes from the other devices (the switches among them): right after the own CloudKit import ends.
        observers.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil,
                                            queue: .main) { [weak self] note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event, event.type == .import, event.endDate != nil else { return }
            MainActor.assumeIsolated { self?.passSoon() }
        })
        passSoon(after: HeraDelivery.firstDelay)
    }

    /// The app came to the foreground (Hera may have been installed meanwhile).
    func becameActive() {
        passSoon()
    }

    /// "Deliver to Hera", for all devices: on writes here at once, off removes this device's file
    /// (the other devices follow at their next pass).
    func setDeliver(_ on: Bool) {
        guard on != isOn else { return }
        guard canWrite else {
            isOn = on
            return
        }
        NinaStore(context: container.mainContext).updateSyncedSettings { $0.heraDeliver = on }
        isOn = on
        cleared = false
        AppLog.info(on ? "Hera: delivering on" : "Hera: delivering off, removing the score file", category: "hera")
        pending?.cancel()
        runPass()
    }

    /// Settings appeared: a switch changed on another device shows (and acts) right away.
    func checkSwitch() {
        if refreshSwitch() { passSoon() }
    }

    /// A pass after `after` of quiet (a newer trigger starts the wait again).
    func passSoon(after delay: Duration = HeraDelivery.debounce) {
        guard canWrite else { return }
        let wait = hasRun ? delay : max(delay, HeraDelivery.firstDelay)
        pending?.cancel()
        pending = Task { @MainActor [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled, let self else { return }
            self.refreshSwitch()
            self.runPass()
        }
    }

    /// Follows the synced switches. Whether one changed on this device.
    @discardableResult
    private func refreshSwitch() -> Bool {
        guard canWrite else { return false }
        let synced = NinaStore(context: container.mainContext).syncedSettings() ?? SyncedSettings()
        guard synced.heraDeliver != isOn || synced.nutritionScore != scoreShown else { return false }
        isOn = synced.heraDeliver
        scoreShown = synced.nutritionScore
        cleared = false
        return true
    }

    // MARK: Passes

    /// Looks for Hera's folder, reads the scores when they go out, then writes or removes the file
    /// off the main thread. A trigger meanwhile runs another pass afterwards.
    private func runPass() {
        guard canWrite else { return }
        guard !running else {
            again = true
            return
        }
        let deliver = delivers
        // Off, and the file was already removed on this launch: nothing to do.
        guard deliver || !cleared else { return }
        running = true
        hasRun = true
        let now = Date()
        let timeZone = TimeZone.current
        let store = NinaStore(context: container.mainContext)
        let calendar = store.calendar
        // The newest day is today on the diary clock (with a late day start, the day before until then).
        let today = store.settings.today(now: now, calendar: calendar)
        let appVersion = AppVersion.main.marketing
        let container = self.container
        Task { @MainActor [weak self] in
            // Off the main thread: the first look at the App Group checks the entitlement on the Mac.
            let found = await Task.detached(priority: .utility) { () -> Bool? in
                guard let root = ThaliaExchange.groupRoot() else { return nil }
                return HeraScoreWriter.isHeraSetUp(groupRoot: root)
            }.value
            var file: HeraScoreFile?
            if deliver, found == true, let window = ExchangeScores.window(now: now, timeZone: timeZone) {
                let scores = await ExchangeScores.scores(container: container, from: window.first, through: window.last)
                file = HeraScoreFile.make(scores: scores, today: today, appVersion: appVersion, writtenAt: now,
                                          timeZone: timeZone, calendar: calendar)
            }
            let outcome: Outcome
            if found == nil {
                outcome = .noGroup
            } else {
                let pass = file
                outcome = await Task.detached(priority: .utility) { [pass] in HeraDelivery.write(pass) }.value
            }
            self?.finish(outcome, found: found, deliver: deliver, now: now)
        }
    }

    private func finish(_ outcome: Outcome, found: Bool?, deliver: Bool, now: Date) {
        running = false
        heraFound = found ?? false
        switch outcome {
        case .done(.written):
            lastWritten = now
            defaults.set(now, forKey: HeraDelivery.lastWrittenKey)
        case .done(.removed):
            AppLog.info(deliver ? "Hera: its folder is gone, score file removed" : "Hera: score file removed", category: "hera")
        case .done(.unchanged), .done(.nothing), .failed, .noGroup:
            break
        }
        if !deliver, outcome != .failed { cleared = true }
        if again {
            again = false
            passSoon()
        }
    }

    /// Writes `file` – nil removes it – into the App Group: atomically, on iOS readable only after
    /// the first unlock since the start, kept out of backups; then tells Hera about a change. Runs
    /// off the main thread.
    nonisolated static func write(_ file: HeraScoreFile?) -> Outcome {
        guard let root = ThaliaExchange.groupRoot() else { return .noGroup }
        #if os(iOS)
        let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
        let options: Data.WritingOptions = [.atomic]
        #endif
        do {
            let change = try HeraScoreWriter.sync(file, groupRoot: root, options: options)
            if change == .written {
                // An atomic write replaces the file, so the mark is set again after every write.
                excludeFromBackup(HeraScoreWriter.folder(groupRoot: root))
                excludeFromBackup(HeraScoreWriter.fileURL(groupRoot: root))
            }
            if change.notifies { postChanged() }
            return .done(change)
        } catch {
            AppLog.warning("Hera: score file not written: \(LogText.error(error))", category: "hera")
            return .failed
        }
    }

    /// Tells Hera that the file changed: the Darwin notification `at.binisoft.nina.hera.changed`.
    nonisolated static func postChanged() {
        #if os(iOS) || os(macOS)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(HeraScoreFile.notification as CFString), nil, nil, true)
        #endif
    }

    /// Keeps the file or folder at `url` out of iCloud and computer backups.
    nonisolated static func excludeFromBackup(_ url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }
}
#endif
