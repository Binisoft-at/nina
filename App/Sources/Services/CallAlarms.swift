import Foundation
import SwiftUI
import AppIntents
import BinisoftKit
import NinaCore
#if os(iOS) && canImport(AlarmKit)
import AlarmKit
import ActivityKit
#endif

// "Ring like an alarm" (docs/CALL.md): the evening check-in as an AlarmKit alarm on iPhone and
// iPad – it breaks through silent mode and Focus, shows on the Lock Screen, in StandBy and on a
// paired Apple Watch (AlarmKit forwards it), with the system's stop control and Talk to Nina, which
// opens the check-in right away (the notification's Talk to Nina path: `CallLaunch.talkTapped`,
// then the check-in link). Off until switched on in Settings → Check-ins with Nina on this device
// (`CallSettings.ringsAsAlarm`), and only once the device allows Nina's alarms; otherwise the
// check-in stays a notification (Notifications+Call.swift).
//
// The scheduler hands every reschedule's check-in rings to `sync`: NinaCore `CallAlarmPlan` works
// out what to cancel and what to set (rings in the next 36 hours; an unchanged alarm stays), the
// alarms set are remembered on this device (UserDefaults `nina.call.alarms`, never synced). Every
// AlarmKit call runs in one chain on the main actor, one after the other, so overlapping
// reschedules never set an alarm twice; a sync that a newer one follows is skipped. Errors are
// logged (category "call"), never shown, never fatal. The Mac (no AlarmKit) answers "not available"
// and does nothing; the watch needs nothing of its own.

/// The evening check-in's alarms on this device.
@MainActor
enum CallAlarms {
    /// AlarmKit is there (iPhone and iPad).
    static var isAvailable: Bool {
        #if os(iOS) && canImport(AlarmKit)
        return true
        #else
        return false
        #endif
    }

    /// This device allows Nina's alarms.
    static var isAuthorized: Bool {
        #if os(iOS) && canImport(AlarmKit)
        return AlarmManager.shared.authorizationState == .authorized
        #else
        return false
        #endif
    }

    /// Nina's alarms were turned down (the Settings app can allow them again).
    static var isDenied: Bool {
        #if os(iOS) && canImport(AlarmKit)
        return AlarmManager.shared.authorizationState == .denied
        #else
        return false
        #endif
    }

    /// The check-in rings as an alarm here: switched on, and the device allows it. AlarmKit is
    /// only asked when the switch is on.
    static func rings(_ settings: CallSettings) -> Bool {
        settings.ringsAsAlarm && isAvailable && isAuthorized
    }

    /// Asks for Nina's alarms (once; afterwards the answer stands until it's changed in the
    /// Settings app). True when they are allowed.
    static func requestAuthorization() async -> Bool {
        #if os(iOS) && canImport(AlarmKit)
        let manager = AlarmManager.shared
        if manager.authorizationState == .authorized { return true }
        do {
            let state = try await manager.requestAuthorization()
            return state == .authorized
        } catch {
            AppLog.warning("Check-in alarms: permission not asked – \(LogText.error(error))", category: "call")
            return false
        }
        #else
        return false
        #endif
    }

    /// The check-in rings of this reschedule (`CallPlan.plan`, this device): the near ones become
    /// alarms, a gone or changed one is cancelled, an unchanged one stays. `meals`: the diary's
    /// meals (the alarm names what is open).
    static func sync(_ rings: [CallPlan.Ring], meals: [MealSlot]) {
        #if os(iOS) && canImport(AlarmKit)
        generation += 1
        let mine = generation
        enqueue {
            // A newer sync (or cancelAll) follows: it works from the newest rings.
            guard mine == CallAlarms.generation else { return }
            await CallAlarms.apply(rings, meals: meals, generation: mine)
        }
        #endif
    }

    /// Ringing as an alarm is off here (or the check-in is): every alarm Nina set is cancelled.
    /// Nothing touches AlarmKit while none is remembered and no job is running (one that runs may
    /// still be setting an alarm).
    static func cancelAll() {
        #if os(iOS) && canImport(AlarmKit)
        generation += 1
        guard jobs > 0 || !records.isEmpty else { return }
        let mine = generation
        enqueue {
            guard mine == CallAlarms.generation else { return }
            CallAlarms.removeAll()
        }
        #endif
    }

    /// Talk to Nina on the alarm: it stops ringing (a one-shot alarm is then gone).
    static func stop(_ alarmID: String) {
        #if os(iOS) && canImport(AlarmKit)
        guard let id = UUID(uuidString: alarmID) else { return }
        do {
            try AlarmManager.shared.stop(id: id)
        } catch {
            // Already stopped by the system's control, or gone: nothing to do.
            AppLog.debug("Check-in alarm not stopped – \(LogText.error(error))", category: "call")
        }
        #endif
    }
}

#if os(iOS) && canImport(AlarmKit)
/// The check-in alarm carries no data of its own (the button's intent has the alarm's id).
struct NinaCallAlarmMetadata: AlarmMetadata {}

extension CallAlarms {
    /// The last AlarmKit job in the chain (each waits for the one before).
    private static var queue: Task<Void, Never>?
    /// Counts syncs and cancels: a job whose count is no longer the newest is skipped.
    private static var generation = 0
    /// Jobs waiting or running.
    private static var jobs = 0

    private static func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = queue
        jobs += 1
        queue = Task { @MainActor in
            await previous?.value
            await work()
            CallAlarms.jobs -= 1
        }
    }

    /// The alarms Nina set (device-only, never synced).
    private static var records: [CallAlarmPlan.Record] {
        get { CallAlarmPlan.decode(UserDefaults.standard.data(forKey: CallAlarmPlan.recordsKey)) }
        set {
            if newValue.isEmpty {
                UserDefaults.standard.removeObject(forKey: CallAlarmPlan.recordsKey)
            } else {
                UserDefaults.standard.set(CallAlarmPlan.encode(newValue), forKey: CallAlarmPlan.recordsKey)
            }
        }
    }

    private static func apply(_ rings: [CallPlan.Ring], meals: [MealSlot], generation mine: Int) async {
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else { return }
        // AlarmKit's own list: a remembered alarm that isn't there any more is set again, one no
        // record knows is cancelled. Unreadable: the records alone decide.
        var scheduled: Set<String>?
        do {
            let alarms = try manager.alarms
            scheduled = Set(alarms.filter { alarm in
                if case .scheduled = alarm.state { return true }
                return false
            }.map { $0.id.uuidString })
        } catch {
            AppLog.warning("Check-in alarms: AlarmKit's list not read – \(LogText.error(error))", category: "call")
        }
        let stored = records
        let changes = CallAlarmPlan.changes(rings: rings, records: stored, meals: meals, now: Date(), scheduled: scheduled)
        guard !changes.isEmpty else {
            if changes.keep != stored { records = changes.keep }
            return
        }
        for alarmID in changes.cancel {
            // Not cancelled: AlarmKit's list shows it at the next sync, which tries again.
            cancel(alarmID)
        }
        var kept = changes.keep
        records = kept
        var added = 0
        for wanted in changes.schedule {
            // A newer plan waits: it sets what is still wanted, from the records kept so far.
            guard mine == CallAlarms.generation else { break }
            let id = UUID()
            do {
                _ = try await manager.schedule(id: id, configuration: configuration(wanted, id: id))
                kept.append(wanted.record(alarmID: id.uuidString))
                records = kept
                added += 1
            } catch {
                AppLog.warning("Check-in alarm not set – \(LogText.error(error))", category: "call")
            }
        }
        AppLog.info("Check-in alarms: \(added) set, \(changes.cancel.count) cancelled", category: "call")
    }

    /// Cancels every remembered alarm still ahead (or ringing). One that can't be cancelled while
    /// alarms are allowed is kept for the next try; the rest are forgotten.
    private static func removeAll() {
        let stored = records
        guard !stored.isEmpty else { return }
        let now = Date()
        let authorized = AlarmManager.shared.authorizationState == .authorized
        var left: [CallAlarmPlan.Record] = []
        var cancelled = 0
        for record in stored where now.timeIntervalSince(record.date) < CallAlarmPlan.ringingTime {
            if cancel(record.alarmID) {
                cancelled += 1
            } else if authorized, record.date > now {
                left.append(record)
            }
        }
        records = left
        AppLog.info("Check-in alarms: \(cancelled) cancelled (ringing as an alarm is off)", category: "call")
    }

    @discardableResult
    private static func cancel(_ alarmID: String) -> Bool {
        guard let id = UUID(uuidString: alarmID) else { return true }
        do {
            try AlarmManager.shared.cancel(id: id)
            return true
        } catch {
            AppLog.warning("Check-in alarm not cancelled – \(LogText.error(error))", category: "call")
            return false
        }
    }

    /// One check-in alarm: its line as the title, the system's stop control and Talk to Nina
    /// (opens the check-in), Nina's green, the default alarm sound. A plain alert – no countdown,
    /// so no Live Activity of Nina's own.
    private static func configuration(_ wanted: CallAlarmPlan.Wanted,
                                      id: UUID) -> AlarmManager.AlarmConfiguration<NinaCallAlarmMetadata> {
        // White on Nina's action green, as on her filled buttons.
        let talk = AlarmButton(text: LocalizedStringResource(stringLiteral: CallPlan.Action.talk.title), textColor: .white,
                               systemImageName: "mic.fill")
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: wanted.title), secondaryButton: talk,
                                            secondaryButtonBehavior: .custom)
        let presentation = AlarmPresentation(alert: alert, countdown: nil, paused: nil)
        // A fixed colour from the palette: the alarm is drawn by the system, outside Nina's
        // appearance (a light/dark colour has nothing to follow there).
        let attributes = AlarmAttributes<NinaCallAlarmMetadata>(presentation: presentation, metadata: nil,
                                                                tintColor: Color(hex: NinaPalette.actionFill.light))
        return AlarmManager.AlarmConfiguration<NinaCallAlarmMetadata>.alarm(
            schedule: Alarm.Schedule.fixed(wanted.date), attributes: attributes, stopIntent: nil,
            secondaryIntent: TalkToNinaAlarmIntent(alarmID: id.uuidString), sound: .default)
    }
}
#endif

#if os(iOS)
/// Talk to Nina on the check-in alarm: stops it and opens the check-in, which starts at once – as
/// Talk to Nina on the notification does. Only for the alarm's button: not in Shortcuts, Siri or
/// Spotlight (`isDiscoverable`), and not one of the App Shortcuts (`NinaShortcuts`).
struct TalkToNinaAlarmIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Talk to Nina"
    static let description: IntentDescription? = IntentDescription("Opens Nina's evening check-in from its alarm.")
    static let supportedModes: IntentModes = .foreground
    static var isDiscoverable: Bool { false }

    /// The alarm's UUID as text.
    @Parameter(title: "Alarm")
    var alarmID: String

    init() {
        self.alarmID = ""
    }

    init(alarmID: String) {
        self.alarmID = alarmID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        CallAlarms.stop(alarmID)
        AppLog.notice("Check-in: Talk to Nina on the alarm", category: "call")
        // Exactly the notification's Talk to Nina (Notifications+Call.swift, `handleCall`): the
        // link that follows starts the check-in at once; on a cold start it waits until the window
        // listens (RootView takes it), otherwise it arrives a moment later.
        CallLaunch.talkTapped()
        NotificationScheduler.shared.open(NinaLink.call(reason: CallPlan.Reason.evening.rawValue).string(scheme: AppInfo.urlScheme))
        return .result()
    }
}
#endif
