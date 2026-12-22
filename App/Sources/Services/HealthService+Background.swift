import Foundation
import Observation
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
import HealthKit
#endif

/// Apple Health background delivery (iPhone and iPad, where Nina reads Health). Three kinds of
/// data wake Nina in the background, each while its switch is on:
/// - **Weigh-ins** (Settings → Apple Health → Weight), right away: a scale or another app saves a
///   weight, and the coach widget, the Today widget and the Apple Watch (through the iPhone) show
///   it without opening Nina.
/// - **Active energy** (Activity on, with part of it added to the budget – Goals → Activity), at
///   most hourly: the widgets' kcal left follow the day's activity.
/// - **Workouts** (Apple Health → Body → Workouts suggest the day type), right away: a finished
///   workout that fits another day type of the plan brings "🎾 Tennis workout found – Make today a
///   tennis day?" with Make It Tennis and Not Now in the banner (`WorkoutNotifier`).
///
/// An observer query per kind is registered at every launch – a background launch by HealthKit
/// included, which expects it right away – once iOS has asked for permission. When one fires,
/// Nina reads that kind again the usual way (live, never stored) and, when something changed,
/// refreshes like it does after coming back to the front (`AppModel.scheduleRefresh`: the widget
/// snapshots, the coach part for the watch, the reminders). HealthKit's completion handler is
/// always called, once the new values are out. Nothing is written to SwiftData or iCloud.
/// Needs the entitlement `com.apple.developer.healthkit.background-delivery` (Nina.entitlements).
@MainActor
final class HealthBackgroundDelivery {
    /// The one that runs (nil on the Mac, in the demo, on the practice page, for a store that
    /// isn't saved and where Health isn't available).
    private(set) static var shared: HealthBackgroundDelivery?

    /// AppModel calls this once at launch: registers an observer for each kind whose switch is on.
    static func start(app: AppModel) {
        // Notification buttons and Siri reach the app's model through this (round 7).
        if !app.isSandbox { NinaSystemHooks.app = app }
        #if os(iOS)
        guard shared == nil, !app.isSandbox, !app.launch.isDemo, app.health.storeIsSaved, app.health.isAvailable else { return }
        let delivery = HealthBackgroundDelivery(app: app)
        shared = delivery
        delivery.begin()
        #endif
    }

    #if os(iOS)
    /// The kinds of Health data delivered in the background.
    enum Kind: String, CaseIterable {
        case weight, activeEnergy, workouts

        var sampleType: HKSampleType {
            switch self {
            case .weight: return HKQuantityType(.bodyMass)
            case .activeEnergy: return HKQuantityType(.activeEnergyBurned)
            case .workouts: return HKObjectType.workoutType()
            }
        }

        /// Weigh-ins and workouts right away; active energy changes all day, so at most hourly.
        var frequency: HKUpdateFrequency { self == .activeEnergy ? .hourly : .immediate }

        /// Nina writes weigh-ins too (they are asked for together).
        var shares: Bool { self == .weight }

        /// Device-only: background delivery was switched on with HealthKit (so a launch with the
        /// switch off turns it off again). The weigh-ins keep their key from round 4.
        var enabledKey: String {
            self == .weight ? "nina.health.backgroundDelivery" : "nina.health.backgroundDelivery." + rawValue
        }

        var logName: String {
            switch self {
            case .weight: "weigh-ins"
            case .activeEnergy: "active energy"
            case .workouts: "workouts"
            }
        }

        /// Its switch is on (and, for active energy, part of it counts towards the budget).
        @MainActor
        func isWanted(_ app: AppModel) -> Bool {
            guard app.health.isAvailable else { return false }
            switch self {
            case .weight: return app.health.isOn(.weight)
            case .activeEnergy: return app.health.isOn(.activity) && app.settings.activityBonusShare > 0
            case .workouts: return app.health.bodyData.isOn(.workouts) && app.settings.plan.isSetUp
            }
        }
    }

    /// In the background the widgets and the watch get the new values a moment after the refresh
    /// (its publishing is debounced, and the watch session may still have to start): HealthKit's
    /// completion waits this long, with a background task that keeps Nina running meanwhile.
    private static let publishSeconds = 5
    /// At a launch in front, Nina reads Health anyway as it becomes active: an observer call this
    /// soon after the start isn't read twice.
    private static let launchGrace: TimeInterval = 5

    private weak var app: AppModel?
    private let healthStore = HKHealthStore()
    private var queries: [Kind: HKObserverQuery] = [:]
    private var startedAt: [Kind: Date] = [:]
    /// The permission checks before starting that are running.
    private var checking: Set<Kind> = []
    /// The read that runs; a delivery meanwhile adds its kind and it reads once more.
    private var running: Task<Void, Never>?
    private var pending: Set<Kind> = []
    /// HealthKit's completion handlers of the deliveries the running read covers.
    private var waiting: [HealthDeliveryDone] = []
    /// Deliveries that came while the iPhone was locked (Health can't be read then): read once unlocked.
    private var readWhenUnlocked: Set<Kind> = []
    private var observers: [NSObjectProtocol] = []

    private init(app: AppModel) {
        self.app = app
    }

    private func begin() {
        let center = NotificationCenter.default
        // Back in front: start when the permission was answered meanwhile (or after an error).
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { HealthBackgroundDelivery.shared?.updateAll(checkingPermission: true) }
        })
        observers.append(center.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil,
                                             queue: .main) { _ in
            MainActor.assumeIsolated { HealthBackgroundDelivery.shared?.unlocked() }
        })
        observeSwitches()
        // At launch without waiting: HealthKit hands a pending delivery to the query right away.
        updateAll(checkingPermission: false)
    }

    /// The switches (and the sync pass that follows the permission sheet) re-check.
    private func observeSwitches() {
        guard let app else { return }
        let health = app.health
        withObservationTracking {
            _ = health.options
            _ = health.lastSync
            _ = health.bodyData.isOn(.workouts)
            _ = app.settings.activityBonusShare
            _ = app.settings.plan.isSetUp
        } onChange: {
            Task { @MainActor in
                guard let delivery = HealthBackgroundDelivery.shared else { return }
                delivery.observeSwitches()
                delivery.updateAll(checkingPermission: true)
            }
        }
    }

    private func updateAll(checkingPermission: Bool) {
        for kind in Kind.allCases { update(kind, checkingPermission: checkingPermission) }
    }

    /// Starts a kind's observer when its switch is on, stops it (and background delivery) when it
    /// is off. `checkingPermission`: only once iOS has asked (not while its sheet is open).
    private func update(_ kind: Kind, checkingPermission: Bool) {
        guard let app else { return }
        guard kind.isWanted(app) else {
            turnOff(kind)
            return
        }
        guard queries[kind] == nil, !checking.contains(kind) else { return }
        guard checkingPermission else {
            startQuery(kind)
            return
        }
        checking.insert(kind)
        let type = kind.sampleType
        let share: Set<HKSampleType> = kind.shares ? [type] : []
        let read: Set<HKObjectType> = [type]
        healthStore.getRequestStatusForAuthorization(toShare: share, read: read) { status, _ in
            let asked = status == .unnecessary
            Task { @MainActor in HealthBackgroundDelivery.shared?.permissionChecked(kind, asked: asked) }
        }
    }

    private func permissionChecked(_ kind: Kind, asked: Bool) {
        checking.remove(kind)
        guard asked, queries[kind] == nil, let app, kind.isWanted(app) else { return }
        startQuery(kind)
    }

    private func startQuery(_ kind: Kind) {
        let type = kind.sampleType
        let observer = Self.observerQuery(type, kind: kind)
        queries[kind] = observer
        startedAt[kind] = Date()
        healthStore.execute(observer)
        // Set before asking, so turning the switch off while the answer is on its way still turns
        // it off with HealthKit (turning off what isn't on costs nothing).
        UserDefaults.standard.set(true, forKey: kind.enabledKey)
        let name = kind.logName
        healthStore.enableBackgroundDelivery(for: type, frequency: kind.frequency) { success, error in
            let problem = error?.localizedDescription ?? "unknown error"
            Task { @MainActor in
                if success {
                    AppLog.info("Health: background delivery of \(name) on", category: "health")
                } else {
                    AppLog.warning("Health: background delivery of \(name) not enabled: \(problem)", category: "health")
                }
            }
        }
    }

    /// The observer for one kind. HealthKit calls its handler on a queue of its own: it only
    /// wraps the completion handler and hops to the main actor. Made outside the main actor, so
    /// the handler is never taken for main-actor code.
    nonisolated private static func observerQuery(_ type: HKSampleType, kind: Kind) -> HKObserverQuery {
        HKObserverQuery(sampleType: type, predicate: nil) { _, completionHandler, error in
            let done = HealthDeliveryDone(completionHandler)
            let problem = error?.localizedDescription
            Task { @MainActor in
                guard let delivery = HealthBackgroundDelivery.shared else {
                    done()
                    return
                }
                delivery.delivered(kind, done, problem: problem)
            }
        }
    }

    private func turnOff(_ kind: Kind) {
        if let query = queries[kind] { healthStore.stop(query) }
        queries[kind] = nil
        guard UserDefaults.standard.bool(forKey: kind.enabledKey) else { return }
        UserDefaults.standard.set(false, forKey: kind.enabledKey)
        healthStore.disableBackgroundDelivery(for: kind.sampleType) { _, _ in }
        AppLog.info("Health: background delivery of \(kind.logName) off", category: "health")
    }

    // MARK: Deliveries

    /// HealthKit says a kind changed (a new weigh-in from a scale or app, or one Nina wrote; more
    /// active energy; a finished workout).
    private func delivered(_ kind: Kind, _ done: HealthDeliveryDone, problem: String?) {
        if let problem {
            done()
            guard UIApplication.shared.isProtectedDataAvailable else {
                // Health is locked with the iPhone: the observer keeps running, read once unlocked.
                readWhenUnlocked.insert(kind)
                return
            }
            // Not allowed (any more), or HealthKit had a problem: started again when Nina comes to
            // the front or the switch changes.
            AppLog.warning("Health: \(kind.logName) observer stopped: \(problem)", category: "health")
            if let query = queries[kind] { healthStore.stop(query) }
            queries[kind] = nil
            return
        }
        guard let app, kind.isWanted(app) else {
            done()
            return
        }
        let inBackground = UIApplication.shared.applicationState == .background
        if !inBackground, let started = startedAt[kind], Date().timeIntervalSince(started) < Self.launchGrace {
            done()
            return
        }
        guard UIApplication.shared.isProtectedDataAvailable else {
            // Locked: Health can't be read now (a read would come back empty).
            readWhenUnlocked.insert(kind)
            done()
            return
        }
        waiting.append(done)
        read(kind)
    }

    private func unlocked() {
        let kinds = readWhenUnlocked
        readWhenUnlocked = []
        for kind in Kind.allCases where kinds.contains(kind) { read(kind) }
    }

    /// One read at a time; a delivery meanwhile has it read its kind once more. HealthKit's
    /// completion handlers are called at the end.
    private func read(_ kind: Kind) {
        pending.insert(kind)
        guard running == nil else { return }
        running = Task { @MainActor [weak self] in
            guard let self else { return }
            let time = HealthDeliveryTime()
            // iOS ends the background time before the read is done: HealthKit hears back first.
            time.begin { [weak self] in self?.finishDeliveries() }
            while !self.pending.isEmpty {
                let kinds = self.pending
                self.pending = []
                var changed = false
                // Weigh-ins and active energy come in one read of Health.
                if kinds.contains(.weight) || kinds.contains(.activeEnergy) {
                    changed = await self.readReadings(weight: kinds.contains(.weight)) || changed
                }
                if kinds.contains(.workouts) {
                    changed = await self.readWorkouts() || changed
                }
                if changed, UIApplication.shared.applicationState == .background {
                    try? await Task.sleep(for: .seconds(Self.publishSeconds))
                }
            }
            self.finishDeliveries()
            time.end()
            self.running = nil
        }
    }

    /// Calls HealthKit's completion handlers of the deliveries waiting for the read.
    private func finishDeliveries() {
        let done = waiting
        waiting = []
        for handler in done { handler() }
    }

    /// Reads Health again (live, kept in memory only) and refreshes when the weigh-ins or today's
    /// active energy changed. True when they did.
    private func readReadings(weight: Bool) async -> Bool {
        guard let app, UIApplication.shared.isProtectedDataAvailable else { return false }
        let health = app.health
        // `weightsVersion` moves on whenever the weigh-ins change – no copy of every sample to compare.
        let weights = health.weightsVersion
        let active = health.activeEnergyToday
        await health.refreshReadings()
        // Health was read in this run of the app: the watch may get the coach part now.
        if !health.weightSamples.isEmpty { PhoneWatchLink.shared.healthRead = true }
        let weightsChanged = health.weightsVersion != weights
        guard weightsChanged || health.activeEnergyToday != active else { return false }
        let what = weightsChanged ? "weigh-ins" : "active energy"
        AppLog.info("Health: new \(what) read (\(UIApplication.shared.applicationState == .background ? "background" : "front"))",
                    category: "health")
        CoachContext.latestHealthReadings = app.healthWeightReadings
        app.scheduleRefresh()
        return true
    }

    /// Reads today's workouts again; a new one that fits another day type is announced
    /// (`WorkoutNotifier`). True when the workouts changed.
    private func readWorkouts() async -> Bool {
        guard let app, UIApplication.shared.isProtectedDataAvailable else { return false }
        let reader = app.health.bodyData
        let before = reader.workouts
        await reader.refreshWorkouts()
        guard reader.workouts != before else { return false }
        AppLog.info("Health: new workouts read", category: "health")
        WorkoutNotifier.check(app: app)
        app.scheduleRefresh()
        return true
    }
    #endif
}

#if os(iOS)
/// HealthKit's completion handler of one delivery, handed to the main actor. Calls it once: a
/// second call does nothing.
private final class HealthDeliveryDone: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (() -> Void)?

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    func callAsFunction() {
        lock.lock()
        let handler = self.handler
        self.handler = nil
        lock.unlock()
        handler?()
    }
}

/// A little time to finish when HealthKit woke Nina in the background.
@MainActor
private final class HealthDeliveryTime {
    private var identifier: UIBackgroundTaskIdentifier = .invalid
    /// Called when iOS ends the time before `end()`.
    private var expired: (() -> Void)?

    func begin(expired: @escaping () -> Void) {
        self.expired = expired
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Nina Health") { [weak self] in
            MainActor.assumeIsolated { self?.expire() }
        }
    }

    private func expire() {
        let expired = self.expired
        self.expired = nil
        expired?()
        end()
    }

    func end() {
        expired = nil
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
#endif
