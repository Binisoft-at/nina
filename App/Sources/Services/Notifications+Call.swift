import Foundation
import UserNotifications
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): the evening check-in as a notification – "Check-in
// with Nina", at most one a day, only on this iPhone or iPad when it was switched on here
// (Settings → Check-ins with Nina, device-only), AI is set up and the main meals are still open
// (or, with "When little is logged", less than half of the day's target is logged). NinaCore
// `CallPlan` plans it inside the scheduler's reschedule: the meal reminders it replaces that
// evening are left out, a delivered one stays only while it is still needed, and its fingerprint
// includes the sound and the interruption level. Default sound, active interruption level – never
// time-sensitive. Its buttons:
// - **Talk to Nina** opens the check-in, which starts at once.
// - **In 30 min** moves today's check-in half an hour; **Not today** skips it for the day.
// - A tap on the notification itself opens the check-in's Start screen (the microphone waits).
//
// "Ring like an alarm" (CallAlarms.swift, iPhone and iPad): with it switched on here and Nina's
// alarms allowed, the rings of the next 36 hours are AlarmKit alarms instead of notifications
// (NinaCore `CallAlarmPlan`); later ones stay notifications until a reschedule brings them that
// close. The meal reminders they replace and the standing ones are the same either way. Switched
// off, or not allowed: every check-in alarm is cancelled and the notifications are as before.

extension NotificationScheduler {
    /// What a reschedule adds for check-ins.
    struct CallSchedule {
        var requests: [UNNotificationRequest] = []
        /// The meal reminder ids the check-ins replace (`nina.remind.dinner.2026-12-24`).
        var replaced: Set<String> = []
        /// Delivered check-ins that still stand.
        var standing: Set<String> = []
    }

    /// Nina can work out meals on this device: "Use AI in Nina" on and Ask Nina set up here.
    func callCanWorkOutMeals(_ settings: NinaSettings) -> Bool {
        settings.synced.aiEnabled && AskNina.live.canSend
    }

    /// The check-ins of the next days (none when they are off here – nothing else is read then).
    func callSchedule(store: NinaStore, settings: NinaSettings, now: Date, today: DayKey) -> CallSchedule {
        let callSettings = CallDiaryReads.settings()
        let device = CallDiaryReads.device
        guard callSettings.rings(on: device) else {
            CallAlarms.cancelAll()
            return CallSchedule()
        }
        let calendar = store.calendar
        let input = CallPlan.Input(now: now, today: today, dayStartHour: settings.dayStartHour, meals: settings.meals,
                                   settings: callSettings, device: device, canWorkOutMeals: callCanWorkOutMeals(settings),
                                   paused: CallDiaryReads.paused(settings, from: today, calendar: calendar),
                                   days: CallDiaryReads.days(store, settings: settings, from: today), reminderDelay: reminderDelay)
        let rings = CallPlan.plan(input, calendar: calendar)
        var notified = rings
        if CallAlarms.rings(callSettings) {
            CallAlarms.sync(rings, meals: settings.meals)
            notified = CallAlarmPlan.laterRings(rings, now: now)
        } else {
            CallAlarms.cancelAll()
        }
        return CallSchedule(requests: notified.map(callRequest), replaced: CallPlan.replacedReminderIDs(rings, prefix: Self.reminderPrefix),
                            standing: CallPlan.standing(input, calendar: calendar))
    }

    private func callRequest(_ ring: CallPlan.Ring) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = ring.title
        content.body = ring.body
        content.categoryIdentifier = CallPlan.category
        content.threadIdentifier = CallPlan.category
        content.userInfo = ["url": ring.link.string(scheme: AppInfo.urlScheme), "day": ring.day.rawValue]
        content.sound = .default
        content.interruptionLevel = .active
        return request(ring.id, content, at: ring.date)
    }

    /// Talk to Nina (opens Nina), In 30 min, Not today.
    func callCategory() -> UNNotificationCategory {
        let actions = CallPlan.Action.allCases.map { action in
            UNNotificationAction(identifier: action.rawValue, title: action.title, options: action.opensApp ? [.foreground] : [])
        }
        return UNNotificationCategory(identifier: CallPlan.category, actions: actions, intentIdentifiers: [])
    }

    /// The check-in notification's buttons and a tap on it; false for any other notification.
    func handleCall(_ response: SystemNotificationResponse) -> Bool {
        guard response.category == CallPlan.category else { return false }
        let link = response.url ?? NinaLink.call(reason: CallPlan.Reason.evening.rawValue).string(scheme: AppInfo.urlScheme)
        let day = response.day.flatMap { DayKey($0) }
        switch response.action {
        case CallPlan.Action.talk.rawValue:
            CallLaunch.talkTapped()
            open(link)
        case CallPlan.Action.later.rawValue:
            let settings = CallPlan.snoozed(CallDiaryReads.settings(), now: Date())
            CallDiaryReads.save(settings)
            AppLog.info("Check-in moved by 30 minutes", category: "call")
            removeDeliveredCall(day)
            followUp(NinaStore(context: Persistence.shared.container.mainContext))
        case CallPlan.Action.notToday.rawValue:
            let store = NinaStore(context: Persistence.shared.container.mainContext)
            let today = day ?? store.settings.today(now: Date(), calendar: store.calendar)
            CallDiaryReads.save(CallPlan.skipped(CallDiaryReads.settings(), day: today))
            AppLog.info("Check-in skipped for today", category: "call")
            removeDeliveredCall(day)
            followUp(store)
        case UNNotificationDefaultActionIdentifier:
            // The Start screen: the microphone waits for a tap.
            open(link)
        default:
            break
        }
        return true
    }

    private func removeDeliveredCall(_ day: DayKey?) {
        guard let day else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [CallPlan.idPrefix + day.rawValue])
    }
}
