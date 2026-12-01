import Foundation
import Observation
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
import HealthKit
#endif

/// Apple Health background delivery (iPhone and iPad, where Nina reads Health): a weigh-in that a
/// scale or another app saves to Health wakes Nina in the background, so the coach widget, the
/// Today widget and the Apple Watch (through the iPhone) show it without opening Nina.
///
/// An observer query for body mass is registered at every launch – a background launch by
/// HealthKit included, which expects it right away – while Settings → Apple Health → Weight is on
/// and iOS has asked for permission. When it fires, Nina reads the weigh-ins again the usual way
/// (`HealthService.refreshReadings`, live, never stored) and, when they changed, refreshes like
/// it does after coming back to the front (`AppModel.scheduleRefresh`: the widget snapshots, the
/// coach part for the watch, the coach reminders). HealthKit's completion handler is always
/// called, once the new values are out. Nothing is written to SwiftData or iCloud.
/// Needs the entitlement `com.apple.developer.healthkit.background-delivery` (Nina.entitlements).
@MainActor
final class HealthBackgroundDelivery {
    /// The one that runs (nil on the Mac, in the demo, on the practice page, for a store that
    /// isn't saved and where Health isn't available).
    private(set) static var shared: HealthBackgroundDelivery?

    /// AppModel calls this once at launch: registers the observer when the Weight switch is on.
    static func start(app: AppModel) {
        #if os(iOS)
        guard shared == nil, !app.isSandbox, !app.launch.isDemo, app.health.storeIsSaved, app.health.isAvailable else { return }
        let delivery = HealthBackgroundDelivery(app: app)
        shared = delivery
        delivery.begin()
        #endif
    }

    #if os(iOS)
    /// Device-only: background delivery was switched on with HealthKit (so a launch with the
    /// Weight switch off turns it off again).
    static let enabledKey = "nina.health.backgroundDelivery"
    /// In the background the widgets and the watch get the new values a moment after the refresh
    /// (its publishing is debounced, and the watch session may still have to start): HealthKit's
    /// completion waits this long, with a background task that keeps Nina running meanwhile.
    private static let publishSeconds = 5
    /// At a launch in front, Nina reads Health anyway as it becomes active: an observer call this
    /// soon after the start isn't read twice.
    private static let launchGrace: TimeInterval = 5

    private weak var app: AppModel?
    private let healthStore = HKHealthStore()
    private var query: HKObserverQuery?
    private var startedAt: Date?
    /// The permission check before starting is running.
    private var checking = false
    /// The read that runs; a delivery meanwhile has it read once more.
    private var running: Task<Void, Never>?
    private var again = false
    /// HealthKit's completion handlers of the deliveries the running read covers.
    private var waiting: [HealthDeliveryDone] = []
    /// A delivery came while the iPhone was locked (Health can't be read then): read once unlocked.
    private var readWhenUnlocked = false
    private var observers: [NSObjectProtocol] = []

    private init(app: AppModel) {
        self.app = app
    }

    private static var bodyMass: HKQuantityType { HKQuantityType(.bodyMass) }

    private func begin() {
        let center = NotificationCenter.default
        // Back in front: start when the permission was answered meanwhile (or after an error).
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { HealthBackgroundDelivery.shared?.update(checkingPermission: true) }
        })
        observers.append(center.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil,
                                             queue: .main) { _ in
            MainActor.assumeIsolated { HealthBackgroundDelivery.shared?.unlocked() }
        })
        observeSwitch()
        // At launch without waiting: HealthKit hands a pending delivery to the query right away.
        update(checkingPermission: false)
    }

    /// The Weight switch (and the sync pass that follows the permission sheet) re-checks.
    private func observeSwitch() {
        guard let health = app?.health else { return }
        withObservationTracking {
            _ = health.options
            _ = health.lastSync
        } onChange: {
            Task { @MainActor in
                guard let delivery = HealthBackgroundDelivery.shared else { return }
                delivery.observeSwitch()
                delivery.update(checkingPermission: true)
            }
        }
    }

    /// Starts the observer when the Weight switch is on, stops it (and background delivery) when
    /// it is off. `checkingPermission`: only once iOS has asked (not while its sheet is open).
    private func update(checkingPermission: Bool) {
        guard let app else { return }
        guard app.health.isAvailable, app.health.isOn(.weight) else {
            turnOff()
            return
        }
        guard query == nil, !checking else { return }
        guard checkingPermission else {
            startQuery()
            return
        }
        checking = true
        let share: Set<HKSampleType> = [Self.bodyMass]
        let read: Set<HKObjectType> = [Self.bodyMass]
        healthStore.getRequestStatusForAuthorization(toShare: share, read: read) { status, _ in
            let asked = status == .unnecessary
            Task { @MainActor in HealthBackgroundDelivery.shared?.permissionChecked(asked) }
        }
    }

    private func permissionChecked(_ asked: Bool) {
        checking = false
        guard asked, query == nil, let app, app.health.isAvailable, app.health.isOn(.weight) else { return }
        startQuery()
    }

    private func startQuery() {
        let type = Self.bodyMass
        let observer = Self.observerQuery(type)
        query = observer
        startedAt = Date()
        healthStore.execute(observer)
        // Set before asking, so turning Weight off while the answer is on its way still turns it
        // off with HealthKit (turning off what isn't on costs nothing).
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        healthStore.enableBackgroundDelivery(for: type, frequency: .immediate) { success, error in
            let problem = error?.localizedDescription ?? "unknown error"
            Task { @MainActor in
                if success {
                    AppLog.info("Health: background delivery of weigh-ins on", category: "health")
                } else {
                    AppLog.warning("Health: background delivery not enabled: \(problem)", category: "health")
                }
            }
        }
    }

    /// The observer for body mass. HealthKit calls its handler on a queue of its own: it only
    /// wraps the completion handler and hops to the main actor. Made outside the main actor, so
    /// the handler is never taken for main-actor code.
    nonisolated private static func observerQuery(_ type: HKQuantityType) -> HKObserverQuery {
        HKObserverQuery(sampleType: type, predicate: nil) { _, completionHandler, error in
            let done = HealthDeliveryDone(completionHandler)
            let problem = error?.localizedDescription
            Task { @MainActor in
                guard let delivery = HealthBackgroundDelivery.shared else {
                    done()
                    return
                }
                delivery.delivered(done, problem: problem)
            }
        }
    }

    private func turnOff() {
        if let query { healthStore.stop(query) }
        query = nil
        guard UserDefaults.standard.bool(forKey: Self.enabledKey) else { return }
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        healthStore.disableBackgroundDelivery(for: Self.bodyMass) { _, _ in }
        AppLog.info("Health: background delivery of weigh-ins off", category: "health")
    }

    // MARK: Deliveries

    /// HealthKit says body mass changed (a new weigh-in from a scale or app, or one Nina wrote).
    private func delivered(_ done: HealthDeliveryDone, problem: String?) {
        if let problem {
            done()
            guard UIApplication.shared.isProtectedDataAvailable else {
                // Health is locked with the iPhone: the observer keeps running, read once unlocked.
                readWhenUnlocked = true
                return
            }
            // Not allowed (any more), or HealthKit had a problem: started again when Nina comes to
            // the front or the switch changes.
            AppLog.warning("Health: weigh-in observer stopped: \(problem)", category: "health")
            if let query { healthStore.stop(query) }
            query = nil
            return
        }
        guard let app, app.health.isOn(.weight) else {
            done()
            return
        }
        let inBackground = UIApplication.shared.applicationState == .background
        if !inBackground, let startedAt, Date().timeIntervalSince(startedAt) < Self.launchGrace {
            done()
            return
        }
        guard UIApplication.shared.isProtectedDataAvailable else {
            // Locked: Health can't be read now (a read would come back empty).
            readWhenUnlocked = true
            done()
            return
        }
        waiting.append(done)
        read()
    }

    private func unlocked() {
        guard readWhenUnlocked else { return }
        readWhenUnlocked = false
        read()
    }

    /// One read at a time; a delivery meanwhile has it read once more. HealthKit's completion
    /// handlers are called at the end.
    private func read() {
        guard running == nil else {
            again = true
            return
        }
        running = Task { @MainActor [weak self] in
            guard let self else { return }
            let time = HealthDeliveryTime()
            // iOS ends the background time before the read is done: HealthKit hears back first.
            time.begin { [weak self] in self?.finishDeliveries() }
            repeat {
                self.again = false
                let changed = await self.readWeighIns()
                if changed, UIApplication.shared.applicationState == .background {
                    try? await Task.sleep(for: .seconds(Self.publishSeconds))
                }
            } while self.again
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
    private func readWeighIns() async -> Bool {
        guard let app, app.health.isOn(.weight), UIApplication.shared.isProtectedDataAvailable else { return false }
        let health = app.health
        let weights = health.weightSamples
        let active = health.activeEnergyToday
        await health.refreshReadings()
        // Health was read in this run of the app: the watch may get the coach part now.
        if !health.weightSamples.isEmpty { PhoneWatchLink.shared.healthRead = true }
        guard health.weightSamples != weights || health.activeEnergyToday != active else { return false }
        AppLog.info("Health: new weigh-ins read (\(UIApplication.shared.applicationState == .background ? "background" : "front"))",
                    category: "health")
        CoachContext.latestHealthReadings = app.healthWeightReadings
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
