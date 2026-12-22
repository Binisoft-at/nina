import Foundation
import SwiftData
import UserNotifications
import BinisoftKit
import NinaCore

// Water reminders (Settings → Reminders → Water, this device only, off until turned on): only
// while you're behind – the day's goal spread over 9:00–20:00, a reminder once you're a glass
// behind (`WaterReminders.plan`), at most three a day, today and tomorrow. Planned again on every
// change, so a glass logged on any device moves them on. "💧 Time for a glass – 1.0 of 2.4 l so
// far" with + 250 ml and + 500 ml right in the banner. Quiet (no sound, the screen stays dark)
// unless it comes within the hour after a meal.

extension NotificationScheduler {
    static let waterKey = "nina.reminders.water"
    static let waterCategory = "nina.water"
    static let waterPrefix = "nina.water."
    static let waterThread = "nina.water"
    static let waterGlassAction = "water.glass"
    static let waterMoreAction = "water.more"

    /// Water reminders on this device (UserDefaults, never synced): off by default.
    var waterRemindersOn: Bool {
        get { UserDefaults.standard.bool(forKey: Self.waterKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.waterKey) }
    }

    /// "+ 250 ml" and "+ 500 ml" (your glass, two of them): added in the background.
    func waterActions(glass: Double) -> [UNNotificationAction] {
        let one = UNNotificationAction(identifier: Self.waterGlassAction, title: "+ \(Fmt.milliliters(glass))", options: [])
        let two = UNNotificationAction(identifier: Self.waterMoreAction,
                                       title: "+ \(Fmt.milliliters(WaterReminders.bigAmount(glass: glass)))", options: [])
        return [one, two]
    }

    /// Today's and tomorrow's water reminders (none while off, without a water goal, or once the
    /// goal is reached).
    func waterRequests(store: NinaStore, settings: NinaSettings, now: Date, today: DayKey) -> [UNNotificationRequest] {
        guard waterRemindersOn else { return [] }
        let glass = settings.waterGlass
        let mealMinutes = settings.meals.map(\.minutes)
        var requests: [UNNotificationRequest] = []
        for offset in 0..<2 {
            let day = today.adding(days: offset)
            let goal = settings.targets(for: day).water
            let logged = offset == 0 ? store.water(on: day).map(\.amount).reduce(0, +) : 0
            // Minutes on the clock of that calendar day (the window is 9:00–20:00 on the clock).
            let nowMinutes: Int? = offset == 0 ? ClockTime.minutes(of: now) : nil
            let times = WaterReminders.plan(now: nowMinutes, logged: logged, goal: goal, glass: glass)
            for minutes in times {
                let date = day.date(minutes: minutes)
                guard date > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = WaterReminders.title
                content.body = WaterReminders.body(logged: logged, goal: goal)
                content.categoryIdentifier = Self.waterCategory
                content.threadIdentifier = Self.waterThread
                content.userInfo = ["day": day.rawValue, "logged": String(Int(logged.rounded()))]
                if WaterReminders.isAfterMeal(minutes, mealMinutes: mealMinutes) {
                    content.sound = .default
                } else {
                    content.interruptionLevel = .passive
                }
                let id = Self.waterPrefix + day.rawValue + "." + String(format: "%02d%02d", minutes / 60, minutes % 60)
                requests.append(request(id, content, at: date))
            }
        }
        return requests
    }

    /// A delivered water reminder leaves the Notification Center once water was logged since (on
    /// any device), the goal is reached, its day is over, or water reminders were turned off.
    func removeDeliveredWater(store: NinaStore, today: DayKey) {
        let on = waterRemindersOn
        let logged = Int(store.water(on: today).map(\.amount).reduce(0, +).rounded())
        // Plain values only: the answer comes on another queue.
        let prefix = Self.waterPrefix
        let todayKey = today.rawValue
        center.getDeliveredNotifications { notifications in
            let stale = notifications.filter { notification in
                let request = notification.request
                guard request.identifier.hasPrefix(prefix) else { return false }
                let info = request.content.userInfo
                let day = info["day"] as? String
                let then = (info["logged"] as? String).flatMap { Int($0) } ?? -1
                return !on || day != todayKey || then != logged
            }.map(\.request.identifier)
            guard !stale.isEmpty else { return }
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: stale)
        }
    }

    /// "+ 250 ml" / "+ 500 ml" in the banner: added to today (the running app adds it with its
    /// toast and Apple Health), then the reminders follow. A tap on the banner opens Today.
    func handleWater(action: String) {
        let store = NinaStore(context: Persistence.shared.container.mainContext)
        let settings = store.settings
        let today = settings.today()
        let amount: Double
        switch action {
        case Self.waterGlassAction: amount = settings.waterGlass
        case Self.waterMoreAction: amount = WaterReminders.bigAmount(glass: settings.waterGlass)
        case UNNotificationDefaultActionIdentifier:
            open(NinaLink.today(day: nil).string(scheme: AppInfo.urlScheme))
            return
        default: return
        }
        guard WaterAmount.isValid(amount) else { return }
        if let app = NinaIntentContext.app {
            app.addWater(amount, day: today)
        } else {
            store.addWater(amount, day: today)
        }
        AppLog.info("Water added from a notification", category: "notifications")
        followUp(store)
    }
}
