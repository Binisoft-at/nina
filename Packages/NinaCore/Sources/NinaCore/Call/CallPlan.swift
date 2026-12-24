import Foundation

// Round 10 ("Nina calls you"): when the evening check-in rings. One local notification a day at
// the evening time (20:30 unless changed), planned for today and the two days after (the app's
// notification window) – only while that day's main meals are empty or less than half of its kcal
// target is logged. "Little logged" means "maybe something is missing", never "too much": being
// over the target is never a reason to ring (only an open meal can still ring on such a day). Like
// "Lunch logged?", it is planned again on every change, so food logged on any device takes it away
// (and out of the Notification Center: `standing`).
//
// Rules: off until switched on on this device (`CallSettings.ring`), iPhone and iPad only; nothing
// in the quiet hours (22:00–07:00 unless changed) or during a coach pause; the diary's day start is
// respected (with the day starting at 3:00, a 01:00 check-in still belongs to the evening before);
// it replaces that evening's "Dinner logged?" reminder (one notification, not two); "In 30 min"
// moves it, "Not today" drops it. Only diary values go in – nothing from Apple Health.

/// The evening check-in's notifications, planned as plain values.
public enum CallPlan {
    /// Every check-in notification id starts with this ("nina.call.2026-12-24").
    public static let idPrefix = "nina.call."
    /// The notification category (its buttons: Talk to Nina, In 30 min, Not today).
    public static let category = "nina.call"
    /// Days planned ahead, today included (as the meal reminders).
    public static let windowDays = 3
    /// "In 30 min".
    public static let snoozeMinutes = 30
    /// A "… logged?" reminder of an open meal due within this many minutes before the check-in (or
    /// after it) is left out: the check-in asks about that meal already.
    public static let replaceWindow = 180
    /// Less than this share of the day's kcal target logged counts as "maybe something is missing"
    /// (DaySummary's "not enough logged" rule).
    public static let littleLoggedShare = 0.5

    /// Why Nina rings. One reason in this first version; the link carries its raw value.
    public enum Reason: String, Codable, Sendable, CaseIterable {
        /// Main meals open (or little logged) at the evening time.
        case evening
    }

    /// The notification's buttons.
    public enum Action: String, Sendable, CaseIterable {
        /// Opens the app and starts the check-in (the only way a ring starts the microphone).
        case talk = "nina.call.talk"
        /// Rings again in 30 minutes.
        case later = "nina.call.later"
        /// No check-in today.
        case notToday = "nina.call.notToday"

        public var title: String {
            switch self {
            case .talk: "Talk to Nina"
            case .later: "In 30 min"
            case .notToday: "Not today"
            }
        }

        /// Only Talk to Nina opens the app.
        public var opensApp: Bool { self == .talk }
    }

    // MARK: Input

    /// One diary day as the check-in sees it: diary values only, no Apple Health type at all.
    public struct Day: Equatable, Sendable {
        public var day: DayKey
        /// Meals with eaten or skipped food (planned food doesn't count).
        public var logged: Set<String>
        /// kcal eaten.
        public var eaten: Double
        /// The day's kcal target from the goals and the plan – without any activity bonus (0: none).
        public var goal: Double

        public init(day: DayKey, logged: Set<String> = [], eaten: Double = 0, goal: Double = 0) {
            self.day = day
            self.logged = logged
            self.eaten = max(0, eaten.isFinite ? eaten : 0)
            self.goal = max(0, goal.isFinite ? goal : 0)
        }
    }

    public struct Input: Sendable {
        public var now: Date
        /// The diary day it is (day start respected).
        public var today: DayKey
        public var dayStartHour: Int
        public var meals: [MealSlot]
        public var settings: CallSettings
        public var device: CallDevice
        /// AI is set up on this device (key, consent, model, "Use AI in Nina"): without it Nina can't
        /// work out meals, so it doesn't ring.
        public var canWorkOutMeals: Bool
        /// Days of a coach pause.
        public var paused: Set<DayKey>
        /// The days of the window (missing ones: nothing logged, no goal).
        public var days: [DayKey: Day]
        /// Minutes after a meal's time before its "… logged?" reminder (Settings → Reminders).
        public var reminderDelay: Int

        public init(now: Date, today: DayKey, dayStartHour: Int = 0, meals: [MealSlot], settings: CallSettings,
                    device: CallDevice, canWorkOutMeals: Bool, paused: Set<DayKey> = [], days: [DayKey: Day] = [:],
                    reminderDelay: Int = 60) {
            self.now = now
            self.today = today
            self.dayStartHour = dayStartHour
            self.meals = meals
            self.settings = settings
            self.device = device
            self.canWorkOutMeals = canWorkOutMeals
            self.paused = paused
            self.days = days
            self.reminderDelay = reminderDelay
        }
    }

    // MARK: Output

    /// One check-in notification.
    public struct Ring: Equatable, Sendable, Identifiable {
        /// "nina.call.2026-12-24": one a day.
        public var id: String
        public var day: DayKey
        public var date: Date
        public var reason: Reason
        /// The main meals still open at that time (slot ids, in the day's order).
        public var open: [String]
        /// The meals whose "… logged?" reminder this check-in replaces that day.
        public var replaces: [String]
        public var title: String
        public var body: String
        /// `nina://call?reason=evening` – the link alone only opens the Start screen.
        public var link: NinaLink
    }

    // MARK: Planning

    /// The check-ins of the window, earliest first (at most one a day).
    public static func plan(_ input: Input, calendar: Calendar = .current) -> [Ring] {
        let settings = input.settings
        guard settings.rings(on: input.device), input.canWorkOutMeals else { return [] }
        let slots = input.meals.isEmpty ? MealSlot.defaults : input.meals
        var rings: [Ring] = []
        for offset in 0..<windowDays {
            let day = input.today.adding(days: offset, calendar: calendar)
            guard settings.skippedDay != day, !input.paused.contains(day) else { continue }
            var date = day.date(minutes: settings.minutes, dayStartHour: input.dayStartHour, calendar: calendar)
            var minutes = settings.minutes
            // "In 30 min": moves that day's check-in (a snooze into the next diary day is dropped).
            if let snooze = settings.snoozedUntil, snooze > input.now,
               DayKey(date: snooze, calendar: calendar, dayStartHour: input.dayStartHour) == day {
                date = snooze
                minutes = ClockTime.minutes(of: snooze, calendar: calendar)
            }
            guard date > input.now, !settings.isQuiet(minutes) else { continue }
            let facts = input.days[day] ?? Day(day: day)
            let open = openMeals(facts, at: minutes, meals: slots, dayStartHour: input.dayStartHour)
            guard needsCall(facts, open: open, littleLogged: settings.ringsWhenLittleLogged) else { continue }
            let replaced = replacedReminders(open: open, at: minutes, meals: slots, delay: input.reminderDelay,
                                             dayStartHour: input.dayStartHour)
            rings.append(Ring(id: idPrefix + day.rawValue, day: day, date: date, reason: .evening, open: open.map(\.id),
                              replaces: replaced, title: title, body: body(open: open), link: .call(reason: Reason.evening.rawValue)))
        }
        return rings
    }

    /// The main meals (all but snacks) whose usual time has come by `minutes` with nothing eaten or
    /// skipped, in the day's order.
    public static func openMeals(_ day: Day, at minutes: Int, meals: [MealSlot], dayStartHour: Int = 0) -> [MealSlot] {
        openMeals(logged: day.logged, at: minutes, meals: meals, dayStartHour: dayStartHour)
    }

    /// The same from the meals with food.
    public static func openMeals(logged: Set<String>, at minutes: Int, meals: [MealSlot], dayStartHour: Int = 0) -> [MealSlot] {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        let now = ClockTime.diaryMinutes(minutes, dayStartHour: dayStartHour)
        return slots.filter { slot in
            slot.id != MealSlot.snack.id && !logged.contains(slot.id)
                && ClockTime.diaryMinutes(slot.minutes, dayStartHour: dayStartHour) <= now
        }.sorted { lhs, rhs in
            ClockTime.diaryMinutes(lhs.minutes, dayStartHour: dayStartHour) < ClockTime.diaryMinutes(rhs.minutes, dayStartHour: dayStartHour)
        }
    }

    /// Rings when a main meal is open, or (`littleLogged`: Settings → "When little is logged", on by
    /// default) less than half of the day's kcal target is logged. Never because of too much.
    public static func needsCall(_ day: Day, open: [MealSlot], littleLogged: Bool = true) -> Bool {
        if !open.isEmpty { return true }
        return littleLogged && isLittleLogged(day)
    }

    /// Less than half of the day's kcal target logged (false without a target).
    public static func isLittleLogged(_ day: Day) -> Bool {
        day.goal > 0 && day.eaten < day.goal * littleLoggedShare
    }

    /// The same, at `minutes` (the check-in screen asks this first: a ring whose meals were logged
    /// meanwhile, on any device, says "all done" instead).
    public static func stillNeeded(_ day: Day, at minutes: Int, meals: [MealSlot], dayStartHour: Int = 0,
                                   littleLogged: Bool = true) -> Bool {
        needsCall(day, open: openMeals(day, at: minutes, meals: meals, dayStartHour: dayStartHour), littleLogged: littleLogged)
    }

    /// The open meals whose "… logged?" reminder comes within `replaceWindow` minutes before the
    /// check-in, or after it.
    static func replacedReminders(open: [MealSlot], at minutes: Int, meals: [MealSlot], delay: Int, dayStartHour: Int) -> [String] {
        let ring = ClockTime.diaryMinutes(minutes, dayStartHour: dayStartHour)
        return open.filter { slot in
            let reminder = ClockTime.diaryMinutes(slot.minutes, dayStartHour: dayStartHour) + max(0, delay)
            return reminder >= ring - replaceWindow
        }.map(\.id)
    }

    /// The reminders the check-ins replace, as `meal|day` keys.
    public static func replacedKeys(_ rings: [Ring]) -> Set<String> {
        Set(rings.flatMap { ring in ring.replaces.map { "\($0)|\(ring.day.rawValue)" } })
    }

    /// The same as the meal reminders' notification ids ("nina.remind.dinner.2026-12-24";
    /// `NotificationScheduler.reminderPrefix`): the scheduler leaves those reminders out.
    public static func replacedReminderIDs(_ rings: [Ring], prefix: String = "nina.remind.") -> Set<String> {
        Set(rings.flatMap { ring in ring.replaces.map { "\(prefix)\($0).\(ring.day.rawValue)" } })
    }

    /// The check-in ids that still stand now: today's, while the check-in is on here and still
    /// needed at this moment. A delivered one stays in the Notification Center only while it does
    /// (the scheduler's `removeDelivered` keeps these and takes away every other `idPrefix` id).
    /// Not from `plan`: a check-in whose time has passed – one already delivered – isn't planned
    /// any more, yet it stands until its meals are logged.
    public static func standing(_ input: Input, calendar: Calendar = .current) -> Set<String> {
        let settings = input.settings
        let day = input.today
        guard settings.rings(on: input.device), input.canWorkOutMeals, settings.skippedDay != day,
              !input.paused.contains(day) else { return [] }
        let facts = input.days[day] ?? Day(day: day)
        let minutes = ClockTime.minutes(of: input.now, calendar: calendar)
        let slots = input.meals.isEmpty ? MealSlot.defaults : input.meals
        guard stillNeeded(facts, at: minutes, meals: slots, dayStartHour: input.dayStartHour,
                          littleLogged: settings.ringsWhenLittleLogged) else { return [] }
        return [idPrefix + day.rawValue]
    }

    /// The day of a check-in id; nil for another id.
    public static func day(ofID id: String) -> DayKey? {
        guard id.hasPrefix(idPrefix) else { return nil }
        return DayKey(String(id.dropFirst(idPrefix.count)))
    }

    // MARK: Texts (system surfaces: English, "check-in", never "call")

    public static let title = "Check-in with Nina"

    /// "Lunch and Dinner are still open – got a minute to tell Nina?" / "Is anything missing from
    /// today? Got a minute to tell Nina?"
    public static func body(open: [MealSlot]) -> String {
        let names = open.map(\.name)
        guard !names.isEmpty else { return "Is anything missing from today? Got a minute to tell Nina?" }
        let listed = names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        return "\(listed) \(names.count == 1 ? "is" : "are") still open – got a minute to tell Nina?"
    }

    /// After "In 30 min" at `now`.
    public static func snoozed(_ settings: CallSettings, now: Date) -> CallSettings {
        var result = settings
        result.snoozedUntil = now.addingTimeInterval(Double(snoozeMinutes) * 60)
        return result
    }

    /// After "Not today" on diary day `day`.
    public static func skipped(_ settings: CallSettings, day: DayKey) -> CallSettings {
        var result = settings
        result.skippedDay = day
        result.snoozedUntil = nil
        return result
    }
}
