import Foundation
import SwiftData
import UserNotifications
import BinisoftKit
import NinaCore

// The notification after a workout (iPhone and iPad, Apple Health → Body → Workouts suggest the
// day type): Apple Health wakes Nina when a workout is saved (HealthService+Background.swift);
// when it fits another day type of the plan – the same suggestion Today's card makes
// (`HealthWorkouts.suggestion`) – "🎾 Tennis workout found – Make today a tennis day? 2,600 kcal
// instead of 2,200 kcal" comes with **Make It Tennis** (the coach's `daytype:<id>` button: today's
// targets follow) and **Not Now** (Today's "Later"). Once per suggestion on this device; in the
// quiet hours (22:00–7:00) it waits for 7:00 while that is still the same diary day (part of the
// planned set until then). It leaves once today's day type is picked anywhere.

/// A workout notification as it is shown – kept while it waits for 7:00 (`WorkoutNotifier.waiting`).
struct WorkoutNotice: Codable, Equatable {
    var key: String
    var typeID: String
    var title: String
    var body: String
    /// The diary day it is about.
    var day: String
    /// When it rings (now, or 7:00 after the quiet hours).
    var fire: Date
}

/// Announces a workout suggestion once.
@MainActor
enum WorkoutNotifier {
    /// Device-only: the suggestions announced here, with when (pruned after 7 days).
    static let notifiedKey = "nina.workout.notified"
    /// The one waiting for 7:00: iOS gets the planned notifications as one set on every change
    /// (`reschedule` replaces them all), so it is part of that set until it rings. A device-only
    /// file, kept out of backups: its text comes from Apple Health.
    private static let waitingFile = DeviceOnlyFile<WorkoutNotice>(name: "workout-waiting.json")

    static var notified: [String: Date] {
        get {
            let stored = UserDefaults.standard.dictionary(forKey: notifiedKey) as? [String: Double] ?? [:]
            return stored.mapValues { Date(timeIntervalSince1970: $0) }
        }
        set { UserDefaults.standard.set(newValue.mapValues(\.timeIntervalSince1970), forKey: notifiedKey) }
    }

    static var waiting: WorkoutNotice? {
        get { waitingFile.read() }
        set { waitingFile.write(newValue) }
    }

    /// Today's workouts were read again: a suggestion not announced yet comes as a notification –
    /// right away, or at 7:00 after the quiet hours while that is still the same diary day (a late
    /// evening workout stays on Today's card only).
    static func check(app: AppModel, now: Date = Date()) {
        guard !app.isSandbox, !app.launch.isDemo, !app.store.isInMemory else { return }
        let settings = app.settings
        let today = settings.today(now: now)
        let dismissed = Set(app.coachDismissals.keys)
        guard let suggestion = app.health.bodyData.workoutSuggestion(settings: settings, day: today, dismissed: dismissed, now: now) else { return }
        var announced = WorkoutNudge.pruned(notified, now: now)
        guard WorkoutNudge.shouldNotify(key: suggestion.key, notified: announced, dismissed: dismissed) else { return }
        var fire = now
        if let wait = WorkoutNudge.delivery(nowMinutes: ClockTime.minutes(of: now)) {
            let calendar = Calendar.current
            let base = wait.nextDay ? calendar.date(byAdding: .day, value: 1, to: now) ?? now : now
            guard let morning = calendar.date(bySettingHour: wait.minutes / 60, minute: wait.minutes % 60, second: 0, of: base),
                  settings.today(now: morning) == today else { return }
            fire = morning
        }
        announced[suggestion.key] = now
        notified = announced
        let current = settings.targets(for: today).energy
        let notice = WorkoutNotice(key: suggestion.key, typeID: suggestion.typeID, title: WorkoutNudge.title(suggestion),
                                   body: WorkoutNudge.body(suggestion, current: current, energy: { Fmt.energy($0) }),
                                   day: today.rawValue, fire: fire)
        let scheduler = NotificationScheduler.shared
        if fire > now {
            // Part of the planned set from now on (`waitingWorkoutRequests`); the categories with
            // the day types' buttons are registered with it.
            waiting = notice
            scheduler.reschedule(context: app.container.mainContext, settings: settings)
        } else {
            // The categories carry the day types' buttons: registered with the rest first.
            scheduler.reschedule(context: app.container.mainContext, settings: settings)
            let request = UNNotificationRequest(identifier: WorkoutNudge.id(key: notice.key), content: content(notice), trigger: nil)
            UNUserNotificationCenter.current().add(request) { error in
                guard let error else { return }
                AppLog.warning("Workout notification not shown: \(error.localizedDescription)", category: "notifications")
            }
        }
        AppLog.info("Workout notification: \(suggestion.typeID)", category: "notifications")
    }

    /// What the notification shows and does: Make It … and Not Now (its category), a tap opens Today.
    static func content(_ notice: WorkoutNotice) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.categoryIdentifier = WorkoutNudge.category(typeID: notice.typeID)
        content.threadIdentifier = "nina.coach"
        content.userInfo = ["workout": notice.key, "day": notice.day,
                            "url": NinaLink.today(day: nil).string(scheme: AppInfo.urlScheme)]
        content.sound = .default
        return content
    }
}

extension NotificationScheduler {
    /// "Make It Tennis" and "Not Now" for a day type that workouts can suggest.
    func workoutCategory(_ type: CoachPlan.DayType) -> UNNotificationCategory {
        let make = UNNotificationAction(identifier: WorkoutNudge.makeItAction(typeID: type.id),
                                        title: WorkoutNudge.actionTitle(typeName: type.name), options: [])
        let later = UNNotificationAction(identifier: WorkoutNudge.notNowAction, title: "Not Now", options: [])
        return UNNotificationCategory(identifier: WorkoutNudge.category(typeID: type.id), actions: [make, later], intentIdentifiers: [])
    }

    /// The workout notification waiting for 7:00, while it still stands; once it rang or no longer
    /// stands, it is forgotten.
    func waitingWorkoutRequests(standing: Set<String>, now: Date) -> [UNNotificationRequest] {
        guard let notice = WorkoutNotifier.waiting else { return [] }
        let id = WorkoutNudge.id(key: notice.key)
        guard notice.fire > now, standing.contains(id) else {
            WorkoutNotifier.waiting = nil
            return []
        }
        return [request(id, WorkoutNotifier.content(notice), at: notice.fire)]
    }

    /// The workout notifications that still stand: today's, while today follows its default day
    /// type and they weren't put off with "Later".
    func standingWorkouts(settings: NinaSettings, today: DayKey) -> Set<String> {
        let followsDefault = settings.plan.dayType(on: today, marks: settings.dayTypeMarks)?.schedule == .default
        let dismissed = Set(CoachLater.load(today: today).keys)
        return Set(WorkoutNotifier.notified.keys.filter { key in
            WorkoutNudge.stands(key: key, today: today, followsDefault: followsDefault, dismissed: dismissed)
        }.map { WorkoutNudge.id(key: $0) })
    }

    /// The workout notification's buttons: Make It … picks today's day type (the notification's
    /// day, also when answered after midnight), Not Now puts the suggestion off like Today's
    /// "Later", a tap opens Today.
    func handleWorkout(action: String, key: String?, url: String?, day raw: String?) {
        let store = NinaStore(context: Persistence.shared.container.mainContext)
        let today = store.settings.today()
        let day = raw.flatMap { DayKey($0) }.map { min($0, today) } ?? today
        if action == UNNotificationDefaultActionIdentifier {
            if let url { open(url) }
            return
        }
        if action == WorkoutNudge.notNowAction {
            guard let key else { return }
            if let app = NinaSystemHooks.app {
                app.dismissCard(key)
            } else {
                var later = CoachLater.load(today: today)
                later[key] = today
                CoachLater.save(later)
            }
            followUp(store)
            return
        }
        guard case .dayType(let typeID)? = CoachReminders.command(action: action),
              store.settings.plan.dayType(id: typeID) != nil else { return }
        store.setDayType(day: day, typeID: typeID)
        AppLog.info("Day type \(typeID) picked from a workout notification", category: "notifications")
        followUp(store)
    }
}
