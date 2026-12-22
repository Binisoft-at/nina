import Foundation
import SwiftData
import CoreData
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
import WatchConnectivity
#endif

/// iPhone → Apple Watch: whenever the widget snapshot changes (a save here, a CloudKit import of
/// what was logged on the Mac or iPad, a new day), today's numbers go to the watch device to
/// device – never through iCloud – so its face is right even while the watch app isn't running.
/// With them goes what only the iPhone knows from Apple Health (the coach part: this morning's
/// Health weigh-in, the status line over typed and Health weigh-ins, today's active energy for the
/// activity bonus), also when only that changed. Rules in NinaCore `WatchSnapshotRelay`; the watch
/// side is `WatchPhoneLink`. The session starts with the first message (`install` at launch only
/// hooks in), and only in the iPhone app itself: never in the widgets, never on the Mac, never in
/// the demo or with a store that isn't saved.
@MainActor
final class PhoneWatchLink {
    static let shared = PhoneWatchLink()

    #if os(iOS)
    private let delegate = PhoneWatchSessionDelegate()
    private var started = false
    private var sendTask: Task<Void, Never>?
    private var frontTask: Task<Void, Never>?
    /// The last snapshot handed over (without its time): the same numbers again aren't resent,
    /// which keeps the watch face's daily transfer budget for real changes.
    private var lastSent: TodaySnapshot?
    /// The last coach part handed over: the same again isn't resent.
    private var lastCoach: WatchSnapshotRelay.PhoneCoach?
    /// Apple Health was read in this run of the app: it came to the front, and the app reads
    /// Health then. A launch in the background (a CloudKit import while the iPhone is locked)
    /// reads nothing, so until then no coach part goes out – the watch keeps the last one.
    var healthRead = false // also set by a read after Health's background delivery (HealthService+Background.swift)
    private var observers: [NSObjectProtocol] = []
    /// What the app's last refresh built for the widget and the coach (`refreshed(snapshot:…)`):
    /// the send right after it uses them instead of building them again.
    private var prepared: Prepared?
    /// The coach part built last, with what it was built from: the same inputs aren't built again.
    private var builtCoach: (inputs: CoachInputs, coach: WatchSnapshotRelay.PhoneCoach)?

    private struct Prepared {
        /// The store generation it was built in (`StoreReads.generation`): any change since makes it old.
        var generation: Int
        var day: DayKey
        var builtAt: Date
        var snapshot: TodaySnapshot
        var settings: NinaSettings
        var signal: WeightSignal
        var health: [WeightSignal.Reading]
    }

    /// Everything the coach part depends on: the store (its generation), the day, today's active
    /// energy and the live Health weigh-ins.
    private struct CoachInputs: Equatable {
        var generation: Int
        var today: DayKey
        var activeEnergy: Double
        var health: [WeightSignal.Reading]
        var workout: WorkoutSuggestion?
    }

    /// How long a refresh's snapshot may stand in for a new one (its planned meals follow the clock).
    private static let preparedLifetime: TimeInterval = 60
    #endif

    /// Called once at launch: from then on every snapshot the app writes, and every change of the
    /// coach part, is handed to the watch.
    static func install() {
        #if os(iOS)
        guard WCSession.isSupported(), Bundle.main.bundleURL.pathExtension == "app", !LaunchOptions.current.isDemo else { return }
        WidgetBridge.didWrite = PhoneWatchLink.snapshotWritten
        shared.observe()
        #endif
    }

    /// The app refreshed (after a save, an iCloud import or a new read of Apple Health): hand on
    /// what changed – the one send per change (saves and iCloud imports reach the watch through
    /// this refresh, not through observers of their own). `snapshot`, `settings` and `signal`: what
    /// the refresh built for the widget and the coach, with the Health weigh-ins it used, so the
    /// send doesn't build them again. Nothing off the iPhone, or before `install` hooked in.
    static func refreshed(snapshot: TodaySnapshot? = nil, settings: NinaSettings? = nil, signal: WeightSignal? = nil,
                          health: [WeightSignal.Reading] = []) {
        #if os(iOS)
        guard !shared.observers.isEmpty else { return }
        if let snapshot, let settings, let signal {
            let now = Date()
            shared.prepared = Prepared(generation: StoreReads.generation, day: settings.today(now: now), builtAt: now,
                                       snapshot: snapshot, settings: settings, signal: signal, health: health)
        }
        shared.scheduleSend()
        #endif
    }

    #if os(iOS)
    /// `WidgetBridge` wrote a new snapshot (on the main thread, from any caller).
    nonisolated private static func snapshotWritten(_ snapshot: TodaySnapshot) {
        Task { @MainActor in PhoneWatchLink.shared.scheduleSend() }
    }

    private func observe() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        // A save on this iPhone counts as its newest change, also when it deleted a record for
        // good. The send itself follows the app's refresh after the save (`refreshed`), as for a
        // weigh-in or a plan change arriving through iCloud: one send per change, not one per
        // observer.
        observers.append(center.addObserver(forName: .ninaDataChanged, object: nil, queue: .main) { _ in
            WatchLinkLocalChange.record()
        })
        // In front, the app reads Apple Health again (weigh-ins, active energy).
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PhoneWatchLink.shared.cameToFront() }
        })
    }

    /// Coalesces a burst of saves into one message.
    func scheduleSend(milliseconds: Int = 500) {
        sendTask?.cancel()
        sendTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled else { return }
            self?.send()
        }
    }

    /// Back in front, the app reads Apple Health again (`AppModel.becameActive`) and refreshes
    /// when something changed: look once that is likely done, and once more for a slow read.
    private func cameToFront() {
        frontTask?.cancel()
        frontTask = Task { @MainActor [weak self] in
            for seconds in [3, 10] {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, let self else { return }
                self.healthRead = true
                self.scheduleSend(milliseconds: 0)
            }
        }
    }

    /// The live Health weigh-ins are in memory (`CoachContext.latestHealthReadings`): Health was
    /// read since launch, or this iPhone doesn't read weight from Health at all. Today's active
    /// energy is kept on the device with its day (`WidgetBridge`), so it never needs a fresh read.
    private var healthIsCurrent: Bool {
        healthRead || !UserDefaults.standard.bool(forKey: HealthService.Option.weight.key)
    }

    /// Today's active energy from Apple Health (kcal, before "Add to my budget") as the iPhone's
    /// own ring adds it to the diary day `today`: the reading this device keeps with its day
    /// (`WidgetBridge`), whether that day is the diary day or the calendar day (they differ
    /// between midnight and a later day start); 0 when it is older.
    private static func activeEnergy(today: DayKey, now: Date, calendar: Calendar) -> Double {
        let onDiaryDay = WidgetBridge.activityBonus(on: today)
        let calendarDay = DayKey(date: now, calendar: calendar)
        guard calendarDay != today else { return onDiaryDay }
        return max(onDiaryDay, WidgetBridge.activityBonus(on: calendarDay))
    }

    /// Today's day-type suggestion from a Health workout, as Today's chip shows it ("Tennis workout
    /// found"): the watch offers it in "Up next" (round 7). None once answered or dismissed here.
    private static func workoutSuggestion(today: DayKey, now: Date) -> WorkoutSuggestion? {
        guard let app = CoachWidgetFeed.app else { return nil }
        return app.health.bodyData.workoutSuggestion(settings: app.settings, day: today, dismissed: Set(app.coachDismissals.keys),
                                                     now: now)
    }

    private func send() {
        let session = WCSession.default
        guard session.activationState == .activated else {
            start()
            return
        }
        guard session.isPaired, session.isWatchAppInstalled else { return }
        // Never the numbers of the demo or of a store that is lost on quit.
        guard HealthService.savesData(Persistence.shared.mode) else { return }
        let store = NinaStore(context: Persistence.shared.container.mainContext)
        let now = Date()
        let generation = StoreReads.generation
        let today = store.settings.today(now: now, calendar: store.calendar)
        // The refresh's snapshot and signal while nothing changed since (same store generation,
        // same day, a minute at most).
        let ready = prepared.flatMap { prepared -> Prepared? in
            guard prepared.generation == generation, prepared.day == today,
                  now.timeIntervalSince(prepared.builtAt) < Self.preparedLifetime else { return nil }
            return prepared
        }
        let activeEnergy = Self.activeEnergy(today: today, now: now, calendar: store.calendar)
        // With the activity bonus exactly as the iPhone's own widget has it: the watch adds the
        // same bonus from the coach part to its ring and to the snapshots it writes itself.
        let snapshot = ready?.snapshot ?? store.todaySnapshot(now: now)
        let coach = healthIsCurrent
            ? coachPart(store: store, ready: ready, generation: generation, today: today, activeEnergy: activeEnergy,
                        workout: Self.workoutSuggestion(today: today, now: now), now: now)
            : nil
        let snapshotChanged = !snapshot.hasSameContent(as: lastSent)
        let coachChanged = coach != nil && coach != lastCoach
        guard snapshotChanged || coachChanged else { return }
        let payload = WatchSnapshotRelay.Payload(snapshot: snapshot, freshness: store.watchLinkFreshness(on: today), sentAt: now,
                                                 coach: coach)
        guard let message = WatchSnapshotRelay.message(payload) else { return }
        if snapshotChanged, session.isComplicationEnabled, session.remainingComplicationUserInfoTransfers > 0 {
            // Wakes the watch so the face updates now (a limited number a day: only for new numbers).
            session.transferCurrentComplicationUserInfo(message)
        } else {
            do {
                try session.updateApplicationContext(message)
            } catch {
                AppLog.warning("Watch snapshot not sent: \(error.localizedDescription)", category: "watch")
                return
            }
        }
        lastSent = snapshot
        if let coach { lastCoach = coach }
    }

    /// The coach part: the one built last while its inputs are the same, else built from the
    /// refresh's settings and signal when they used the same Health weigh-ins, else from the store.
    private func coachPart(store: NinaStore, ready: Prepared?, generation: Int, today: DayKey, activeEnergy: Double,
                           workout: WorkoutSuggestion?, now: Date) -> WatchSnapshotRelay.PhoneCoach {
        let health = CoachContext.latestHealthReadings
        let inputs = CoachInputs(generation: generation, today: today, activeEnergy: activeEnergy, health: health,
                                 workout: workout)
        if let builtCoach, builtCoach.inputs == inputs { return builtCoach.coach }
        let coach: WatchSnapshotRelay.PhoneCoach
        if let ready, ready.health == health {
            coach = store.watchLinkPhoneCoach(settings: ready.settings, signal: ready.signal, activeEnergy: activeEnergy,
                                              workout: workout, now: now)
        } else {
            coach = store.watchLinkPhoneCoach(health: health, activeEnergy: activeEnergy, workout: workout, now: now)
        }
        builtCoach = (inputs, coach)
        return coach
    }

    /// Starts the session; the snapshot goes out once it is active.
    private func start() {
        guard !started else { return }
        started = true
        let session = WCSession.default
        session.delegate = delegate
        session.activate()
    }

    /// The session is up (or the watch changed: paired, app installed, a complication added).
    fileprivate func sessionChanged(resend: Bool) {
        if resend {
            lastSent = nil
            lastCoach = nil
            builtCoach = nil
        }
        scheduleSend()
    }
    #endif
}

#if os(iOS)
/// WatchConnectivity calls this on its own queue; everything is handed to the main actor.
private final class PhoneWatchSessionDelegate: NSObject, WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let error {
            AppLog.warning("Watch session not activated: \(error.localizedDescription)", category: "watch")
        }
        guard activationState == .activated else { return }
        Task { @MainActor in PhoneWatchLink.shared.sessionChanged(resend: false) }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    /// Switching to another Apple Watch: start again for the new one.
    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in PhoneWatchLink.shared.sessionChanged(resend: true) }
    }
}
#endif
