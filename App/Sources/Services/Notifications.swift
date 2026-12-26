import Foundation
import SwiftData
import UserNotifications
import BinisoftKit
import NinaCore

/// Local notifications: "Lunch planned – eaten?" with ✓ Eaten / Skipped right in the banner
/// (also on the Apple Watch), optional meal reminders that disappear once the meal is logged, and
/// the coach's reminders (morning weigh-in, daily checks, the evening before a full measurement,
/// the weekly check-in, phase dates – planned in `CoachReminders`). Everything is rebuilt on every
/// data change, so a task done on any device takes its notification away.
@MainActor
final class NotificationScheduler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationScheduler()

    static let plannedCategory = "nina.planned"
    static let reminderCategory = "nina.reminder"
    static let remindersKey = "nina.reminders.meals"
    static let plannedKey = "nina.reminders.planned"
    static let delayKey = "nina.reminders.delay"
    // Coach reminders: device-only, never synced.
    static let coachDeviceKey = "nina.coach.reminders.device"
    static let coachOffKey = "nina.coach.reminders.off"
    static let coachAskedKey = "nina.coach.reminders.asked"
    static let coachReviewKey = "nina.coach.reminders.review"
    /// The "is that right?" notification after a weight typed into the banner that needs a look.
    static let weighCheckID = "nina.weigh.check"
    /// The same for a tape value ("Waist…").
    static let tapeCheckID = "nina.tape.check"

    var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }
    /// The coach categories registered last (they follow the plan).
    private var coachCategories: [CoachReminders.Category]?
    /// The rest registered last: the glass size on the water buttons, the day types the workout
    /// notification can pick (`categoryExtras`).
    private var extraCategories: CategoryExtras?
    /// A nina:// link a notification asked to open that no window has opened yet: on a cold start
    /// the answer can come before the window listens, so RootView also takes it when it appears.
    private var pendingURL: URL?
    /// The request set handed to the system last (`fingerprint`): the same set again is skipped.
    private var lastFingerprint: String?
    /// What the last reschedule was worked out from (`RescheduleInputs`): the same again is skipped.
    private var lastInputs: RescheduleInputs?
    static let plannedPrefix = "nina.plan."
    static let reminderPrefix = "nina.remind."

    /// The link a notification asked to open, once (nil when there is none or it was opened).
    func takePendingURL() -> URL? {
        let url = pendingURL
        pendingURL = nil
        return url
    }

    /// Categories are registered by `reschedule` only (meal and coach ones together, before any
    /// request uses them): registering just the meal ones here would wipe the coach buttons of
    /// pending notifications on every launch, also a background one, until the next reschedule.
    /// NinaApp calls this first thing at every launch (also a background one), so the iPhone's
    /// link to the Apple Watch hooks in here too (`PhoneWatchLink`: it starts with the first
    /// widget snapshot).
    func activate() {
        center.delegate = self
        migratePlannedDefault()
        PhoneWatchLink.install()
    }

    func requestAuthorization() async -> Bool {
        // A request set handed over before permission may not have been taken: hand it over again.
        lastFingerprint = nil
        lastInputs = nil
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    var reminderMeals: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.remindersKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: Self.remindersKey) }
    }

    /// "Lunch planned – eaten?" on this device: on by default on the iPhone (the Apple Watch shows
    /// them too), off on iPad and Mac until turned on there, so a planned meal doesn't ask on every
    /// device at once.
    var plannedEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.plannedKey) as? Bool ?? PlatformInfo.isPhone }
        set { UserDefaults.standard.set(newValue, forKey: Self.plannedKey) }
    }

    /// Older builds switched planned prompts on for every device at launch; iPad and Mac go back
    /// to their default (off) once.
    private func migratePlannedDefault() {
        let key = "nina.reminders.planned.perDevice"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        if !PlatformInfo.isPhone { UserDefaults.standard.removeObject(forKey: Self.plannedKey) }
    }

    /// Minutes after a meal's usual time before its reminder.
    var reminderDelay: Int {
        get { UserDefaults.standard.object(forKey: Self.delayKey) as? Int ?? 60 }
        set { UserDefaults.standard.set(newValue, forKey: Self.delayKey) }
    }

    // MARK: Coach settings (this device)

    /// This device schedules the coach's reminders: on by default on the iPhone (the Apple Watch
    /// shows them too), off on iPad and Mac until turned on there.
    var coachOnThisDevice: Bool {
        get { UserDefaults.standard.object(forKey: Self.coachDeviceKey) as? Bool ?? PlatformInfo.isPhone }
        set { UserDefaults.standard.set(newValue, forKey: Self.coachDeviceKey) }
    }

    /// The coach reminders turned on (all of them unless turned off one by one).
    var coachKinds: Set<CoachReminders.Kind> {
        get {
            let off = Set(UserDefaults.standard.stringArray(forKey: Self.coachOffKey) ?? [])
            return Set(CoachReminders.Kind.allCases.filter { !off.contains($0.rawValue) })
        }
        set {
            let off = CoachReminders.Kind.allCases.filter { !newValue.contains($0) }.map(\.rawValue)
            UserDefaults.standard.set(off, forKey: Self.coachOffKey)
        }
    }

    /// "Turn on coach reminders?" was asked on this device.
    var coachAsked: Bool {
        get { UserDefaults.standard.bool(forKey: Self.coachAskedKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.coachAskedKey) }
    }

    /// When each phase's review notification was first planned: it comes once.
    private var reviewPlannedAt: [String: Date] {
        get {
            let stored = UserDefaults.standard.dictionary(forKey: Self.coachReviewKey) as? [String: Double] ?? [:]
            return stored.mapValues { Date(timeIntervalSince1970: $0) }
        }
        set { UserDefaults.standard.set(newValue.mapValues { $0.timeIntervalSince1970 }, forKey: Self.coachReviewKey) }
    }

    /// Ask "Turn on coach reminders?" now: a plan was just set up and this device never asked.
    /// The plan editor and the settings import call it with the plan before and after a save.
    func shouldOfferCoachReminders(before: CoachPlan, after: CoachPlan) -> Bool {
        !coachAsked && !before.isSetUp && after.isSetUp
    }

    /// The answer to "Turn on coach reminders?": yes turns them all on for this device and asks
    /// for permission; no turns them off here (Settings > Reminders can change both).
    func answerCoachReminders(_ yes: Bool, context: ModelContext, settings: NinaSettings) async {
        coachAsked = true
        coachOnThisDevice = yes
        if yes {
            coachKinds = Set(CoachReminders.Kind.allCases)
            _ = await requestAuthorization()
        }
        AppLog.info("Coach reminders \(yes ? "turned on" : "left off") on this device", category: "notifications")
        reschedule(context: context, settings: settings)
    }

    // MARK: Scheduling

    /// Replaces every pending notification with the current plan and reminders (next 3 days),
    /// and takes delivered ones whose meal or task is done – on any device – out of the
    /// Notification Center. Nothing is handed over again when the requests didn't change.
    /// `signal`: the weight signal the caller built for these settings (AppModel's refresh), else
    /// it is built here.
    func reschedule(context: ModelContext, settings: NinaSettings, signal: WeightSignal? = nil) {
        let now = Date()
        let today = settings.today(now: now)
        guard rescheduleNeeded(context: context, settings: settings, now: now, today: today) else { return }
        let store = NinaStore(context: context)
        var requests: [UNNotificationRequest] = []
        /// Delivered meal notifications that still stand (the rest leave the Notification Center).
        var open: Set<String> = []

        // "Lunch planned – eaten?" for each group still planned: plans made by hand, and those of
        // routines that are on and ask (not of a paused or deleted one).
        var prompted: Set<String> = []
        if plannedEnabled {
            let asking = Set(store.planRules().filter { $0.isActive && $0.notify }.map(\.uuid.uuidString))
            let planned = store.entries(from: today, through: today.adding(days: 2)).filter { entry in
                entry.isPlanned && MealPromptRules.asks(planKey: entry.planKey, asking: asking)
            }
            prompted = Set(planned.map { Self.slotKey(day: $0.day, meal: $0.meal) })
            let groups = Dictionary(grouping: planned) { entry -> String in
                entry.groupID.isEmpty ? (entry.planKey.isEmpty ? entry.uuid.uuidString : entry.planKey) : entry.groupID
            }
            for (key, entries) in groups {
                guard let first = entries.min(by: { $0.time < $1.time }) else { continue }
                let id = Self.plannedPrefix + key
                if first.day == today.rawValue { open.insert(id) }
                guard first.time > now else { continue }
                requests.append(plannedRequest(id, entries: entries, first: first, settings: settings))
            }
        }

        // Round 10: the evening check-in (Notifications+Call.swift) – the meal reminders it replaces
        // are left out below.
        let calls = callSchedule(store: store, settings: settings, now: now, today: today)

        // "Lunch logged?" while a meal is empty: something eaten, or a planned prompt of its own,
        // takes it away.
        let meals = reminderMeals
        if !meals.isEmpty {
            // "Your usual: Pasta · 640 kcal" (Log My Usual in the banner logs it).
            let usuals = store.usualMeals(settings.meals.map(\.id).filter { meals.contains($0) }, before: today, limit: 1)
            for offset in 0..<3 {
                let day = today.adding(days: offset)
                let eaten = Set(store.entries(on: day).filter(\.isEaten).map(\.meal))
                let promptedToday = Set(settings.meals.map(\.id).filter { prompted.contains(Self.slotKey(day: day.rawValue, meal: $0)) })
                for slot in settings.meals where meals.contains(slot.id) {
                    guard MealPromptRules.remindsAbout(meal: slot.id, eaten: eaten, prompted: promptedToday) else { continue }
                    let id = "\(Self.reminderPrefix)\(slot.id).\(day.rawValue)"
                    if offset == 0 { open.insert(id) }
                    guard !calls.replaced.contains(id) else { continue }
                    let date = day.date(minutes: slot.minutes + reminderDelay)
                    guard date > now else { continue }
                    requests.append(reminderRequest(id, slot: slot, day: day, at: date, usual: usuals[slot.id]?.first))
                }
            }
        }

        // The coach: categories follow the plan (the morning's actions change from day to day).
        let coach = coachSchedule(store: store, settings: settings, now: now, today: today, signal: signal)
        registerCategories(coach: coach.categories, extras: categoryExtras(settings: settings))
        rememberReviews(coach)
        for item in coach.pending(after: now) {
            requests.append(request(item))
        }

        // Water while you're behind (Notifications+Water.swift), and the workout notification
        // that still stands (Notifications+Workout.swift: posted when Apple Health delivers one).
        requests += waterRequests(store: store, settings: settings, now: now, today: today)
        let workouts = standingWorkouts(settings: settings, today: today)
        open.formUnion(workouts)
        // One waiting for 7:00 is part of the planned set, or the line below would drop it.
        requests += waitingWorkoutRequests(standing: workouts, now: now)
        requests += calls.requests
        open.formUnion(calls.standing)

        replacePending(with: requests)
        removeDelivered(prefixes: [CoachReminders.idPrefix, Self.plannedPrefix, Self.reminderPrefix, WorkoutNudge.idPrefix,
                                   CallPlan.idPrefix],
                        keeping: coach.ids.union(open))
        removeDeliveredWater(store: store, today: today)
    }

    private static func slotKey(day: String, meal: String) -> String { day + "|" + meal }

    // MARK: Lean reschedule (round 7)

    /// Everything a reschedule is worked out from: the store (its generation moves with every save
    /// and every change from another device), the day, the settings, this device's reminder
    /// options, the live Health weigh-ins and the quarter hour (what has passed). A refresh that
    /// changed none of these – most of the burst after one save – skips the reads and the system
    /// calls; anything else reschedules as before.
    private struct RescheduleInputs: Equatable {
        var generation: Int
        var context: ObjectIdentifier
        var today: DayKey
        var quarterHour: Int
        var settings: NinaSettings
        var planned: Bool
        var meals: Set<String>
        var delay: Int
        var coachKinds: Set<CoachReminders.Kind>
        var coachHere: Bool
        var health: [WeightSignal.Reading]
        /// Round 10: this device's check-in settings and whether Nina can work out meals here.
        var call: CallSettings
        var callAI: Bool
        /// The check-in rings as an alarm here (switched on and allowed: CallAlarms.swift) – an
        /// Allow, or a change in the Settings app, reschedules.
        var callAlarm: Bool
    }

    /// False when the inputs are the same as at the last reschedule (it then stands as it is).
    private func rescheduleNeeded(context: ModelContext, settings: NinaSettings, now: Date, today: DayKey) -> Bool {
        let call = CallDiaryReads.settings()
        let inputs = RescheduleInputs(generation: StoreReads.generation, context: ObjectIdentifier(context), today: today,
                                      quarterHour: Int(now.timeIntervalSince1970 / 900), settings: settings,
                                      planned: plannedEnabled, meals: reminderMeals, delay: reminderDelay,
                                      coachKinds: coachKinds, coachHere: coachOnThisDevice,
                                      health: CoachContext.latestHealthReadings, call: call,
                                      callAI: call.ring && callCanWorkOutMeals(settings),
                                      callAlarm: call.ring && CallAlarms.rings(call))
        guard inputs != lastInputs else { return false }
        lastInputs = inputs
        return true
    }

    private func plannedRequest(_ id: String, entries: [LogEntry], first: LogEntry, settings: NinaSettings) -> UNNotificationRequest {
        let slot = settings.meal(first.meal)
        let content = UNMutableNotificationContent()
        content.title = "\(slot.emoji) \(slot.name) · planned"
        let energy = entries.map(\.energy).reduce(0, +)
        content.body = "\(entries.map(\.displayName).joined(separator: ", ")) · \(Fmt.energy(energy)). Eaten?"
        content.categoryIdentifier = Self.plannedCategory
        content.userInfo = ["entries": entries.map(\.uuid.uuidString), "day": first.day]
        content.sound = .default
        return request(id, content, at: first.time)
    }

    private func reminderRequest(_ id: String, slot: MealSlot, day: DayKey, at date: Date, usual: NextUp.Usual?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "\(slot.emoji) \(slot.name) logged?"
        if let usual {
            content.body = "Your usual: \(usual.name) · \(Fmt.energy(usual.energy)). Or type what you had – \u{201C}2 eggs and a toast\u{201D}."
        } else {
            content.body = "Type it like a message – \u{201C}2 eggs and a toast\u{201D} – and you're done."
        }
        content.categoryIdentifier = Self.reminderCategory
        content.userInfo = ["meal": slot.id, "day": day.rawValue]
        return request(id, content, at: date)
    }

    /// Hands the requests to the system, unless they are the same as last time (every save and
    /// every import reschedules; most change nothing here).
    private func replacePending(with requests: [UNNotificationRequest]) {
        let fingerprint = Self.fingerprint(requests)
        guard fingerprint != lastFingerprint else { return }
        lastFingerprint = fingerprint
        let center = self.center
        center.removeAllPendingNotificationRequests()
        for request in requests {
            center.add(request) { error in
                guard let error else { return }
                AppLog.warning("Notification not scheduled: \(error.localizedDescription)", category: "notifications")
                Task { @MainActor in
                    NotificationScheduler.shared.lastFingerprint = nil
                    NotificationScheduler.shared.lastInputs = nil
                }
            }
        }
    }

    /// Everything a request shows and does: its id, when, the texts, the buttons and the data.
    private static func fingerprint(_ requests: [UNNotificationRequest]) -> String {
        requests.map { request -> String in
            let content = request.content
            let when = (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents
            let parts: [Int?] = [when?.year, when?.month, when?.day, when?.hour, when?.minute]
            let fire = parts.map { (part: Int?) -> String in part.map { String($0) } ?? "-" }.joined(separator: ".")
            let info = content.userInfo.map { (pair: (key: AnyHashable, value: Any)) -> String in "\(pair.key)=\(pair.value)" }
                .sorted().joined(separator: "&")
            // Round 10: the sound and the interruption level too (the check-in's are its own).
            let sound = content.sound == nil ? "silent" : "sound"
            return [request.identifier, fire, content.title, content.body, content.categoryIdentifier, content.threadIdentifier, info,
                    sound, String(content.interruptionLevel.rawValue)]
                .joined(separator: "\u{1F}")
        }
        .sorted()
        .joined(separator: "\u{1E}")
    }

    /// The coach's notifications of the next 3 days (none without a set-up plan, or when this
    /// device doesn't schedule them). `signal`: the weight signal over the typed and live Health
    /// weigh-ins for these settings, if the caller has it already.
    func coachSchedule(store: NinaStore, settings: NinaSettings, now: Date, today: DayKey,
                       signal prepared: WeightSignal? = nil) -> CoachReminders.Schedule {
        let plan = settings.plan
        let kinds = coachKinds
        guard plan.isSetUp, coachOnThisDevice, !kinds.isEmpty else { return .empty }
        var input = CoachReminders.Input(plan: plan, now: now, today: today, kinds: kinds)
        input.dayTypeMarks = settings.dayTypeMarks
        input.meals = settings.meals
        let health = CoachContext.latestHealthReadings
        let signal = prepared ?? store.weightSignal(adding: health, settings: settings)
        let schedule = store.bodySchedule(plan: plan, signal: signal, today: today)
        for offset in 0..<CoachReminders.windowDays {
            let day = today.adding(days: offset)
            input.targets[day] = settings.targets(for: day)
            if signal.morning(on: day) != nil { input.weighedIn.insert(day) }
            input.checkStates[day] = store.checkStates(on: day)
        }
        // One day more: the evening before a full set on the day after the window.
        for offset in 0...CoachReminders.windowDays {
            let day = today.adding(days: offset)
            input.bodyDue[day] = schedule.dueItems(on: day)
        }
        input.lastWeight = store.weightReadings(adding: health).max { $0.time < $1.time }?.kilograms
        input.lastTape = CoachReminders.lastTape(store.tapeRecords())
        input.checkInKeys = store.checkInKeys()
        input.lastFullSet = schedule.fullDays.last
        input.checkpoint = signal.checkpointCrossing(in: plan, through: today)
        input.reviews = store.phaseReviews()
        input.reviewPlannedAt = reviewPlannedAt
        return CoachReminders.plan(input)
    }

    /// A review notification comes once: the first time it is planned is kept.
    private func rememberReviews(_ schedule: CoachReminders.Schedule) {
        let prefix = CoachReminders.idPrefix + "phase.review."
        var stored = reviewPlannedAt
        var changed = false
        for item in schedule.requests where item.id.hasPrefix(prefix) {
            let phaseID = String(item.id.dropFirst(prefix.count))
            if stored[phaseID] == nil {
                stored[phaseID] = item.date
                changed = true
            }
        }
        if changed { reviewPlannedAt = stored }
    }

    /// Delivered notifications with one of `prefixes` whose meal or task is done (or whose day is
    /// over) leave the Notification Center – on this device, so the same meal answered on another
    /// one doesn't keep asking here.
    private func removeDelivered(prefixes: [String], keeping ids: Set<String>) {
        center.getDeliveredNotifications { notifications in
            let stale = notifications.map(\.request.identifier).filter { id in
                prefixes.contains { id.hasPrefix($0) } && !ids.contains(id)
            }
            guard !stale.isEmpty else { return }
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: stale)
        }
    }

    /// Every category in one set: `setNotificationCategories` replaces them all, so the meal,
    /// coach, typed-answer, water and workout ones are registered together – again whenever the
    /// plan's coach actions, the glass size or the day types change.
    private func registerCategories(coach: [CoachReminders.Category], extras: CategoryExtras) {
        guard coachCategories != coach || extraCategories != extras else { return }
        coachCategories = coach
        extraCategories = extras
        let eaten = UNNotificationAction(identifier: "eaten", title: "Eaten ✓", options: [])
        let skip = UNNotificationAction(identifier: "skip", title: "Skipped", options: [])
        let log = UNNotificationAction(identifier: "log", title: "Log Now", options: [.foreground])
        var categories: Set<UNNotificationCategory> = [
            UNNotificationCategory(identifier: Self.plannedCategory, actions: [eaten, skip], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.reminderCategory, actions: reminderActions(log: log), intentIdentifiers: []),
        ]
        categories.formUnion(systemCategories(extras))
        categories.insert(callCategory())
        for category in coach {
            let actions = category.actions.map { notificationAction($0) }
            categories.insert(UNNotificationCategory(identifier: category.id, actions: actions, intentIdentifiers: []))
        }
        center.setNotificationCategories(categories)
    }

    private func notificationAction(_ action: CoachReminders.Action) -> UNNotificationAction {
        switch action.style {
        case .background:
            return UNNotificationAction(identifier: action.id, title: action.title, options: [])
        case .foreground:
            return UNNotificationAction(identifier: action.id, title: action.title, options: [.foreground])
        case .textInput(let button, let placeholder):
            return UNTextInputNotificationAction(identifier: action.id, title: action.title, options: [],
                                                 textInputButtonTitle: button, textInputPlaceholder: placeholder)
        }
    }

    private func request(_ item: CoachReminders.Request) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        content.categoryIdentifier = item.category.id
        var info: [String: String] = ["coach": item.id, "url": item.url, "day": item.day.rawValue]
        if let checkID = item.checkID { info["check"] = checkID }
        content.userInfo = info
        content.threadIdentifier = "nina.coach"
        content.sound = .default
        return request(item.id, content, at: item.date)
    }

    func request(_ id: String, _ content: UNNotificationContent, at date: Date) -> UNNotificationRequest {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
    }

    // MARK: Delegate

    // Both answers to the system go through its completion handler, the one for a tap or a button
    // on the main thread. Build 85 closed when a notification was opened (no crash log); the
    // likely cause: the `async` forms of these methods finished – being nonisolated – on a
    // background thread, so the system's completion handler ran there too, and UIKit stops an app
    // for that when the tap brings it to the front ("Call must be made on main thread").

    /// A notification while Nina is in front: shown as a banner too (answered right away, on the
    /// queue the system asks on; nothing of Nina's is touched).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    /// A tap on a notification or one of its buttons. The response is read here, on the queue the
    /// system calls on, into plain values (it never crosses to the main actor); Nina's part runs on
    /// the main actor, and the system's completion handler is called there – on the main thread,
    /// once – when it is done.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        let done = RunOnce(completionHandler)
        let action = response.actionIdentifier
        let info = response.notification.request.content.userInfo
        let ids = (info["entries"] as? [String]) ?? []
        let meal = info["meal"] as? String
        let coach = info["coach"] as? String
        let url = info["url"] as? String
        let day = info["day"] as? String
        let category = response.notification.request.content.categoryIdentifier
        let text = (response as? UNTextInputNotificationResponse)?.userText
        // Round 7 (Notifications+Actions.swift): Type It…, Log My Usual, the typed answer's Undo,
        // water and the workout notification.
        let system = SystemNotificationResponse(action: action, category: category, text: text, meal: meal, day: day, url: url,
                                                logged: (info["logged"] as? [String]) ?? [], workout: info["workout"] as? String)
        Task { @MainActor in
            // The system's completion handler on the main thread, also when Nina's part returns early.
            defer { done.run() }
            let scheduler = NotificationScheduler.shared
            if await scheduler.handleSystem(system) { return }
            if coach != nil {
                scheduler.handleCoach(action: action, text: text, url: url, day: day)
            } else {
                scheduler.handle(action: action, entryIDs: ids, meal: meal, day: day, category: category)
            }
        }
    }

    /// A meal notification's button, or a tap on it: "Log Now" and a tap on "Lunch logged?" open
    /// Add for that meal and day; a tap on "Lunch planned" opens that day. "Eaten" and "Skip" act
    /// on the meal's live entries (`PlanSchedule.notificationTargets`); with none left – the
    /// planned copy went to the trash meanwhile – Nina opens the day instead of changing nothing.
    private func handle(action: String, entryIDs: [String], meal: String?, day: String?, category: String) {
        switch action {
        case "eaten":
            let store = NinaStore(context: Persistence.shared.container.mainContext)
            let entries = Self.liveEntries(entryIDs, day: day, store: store)
            guard !entries.isEmpty else {
                open(Self.link("today", meal: nil, day: day))
                return
            }
            store.confirm(entries)
            AppLog.info("Planned meal confirmed from a notification (\(entries.count) foods)", category: "notifications")
            followUp(store)
        case "skip":
            let store = NinaStore(context: Persistence.shared.container.mainContext)
            let entries = Self.liveEntries(entryIDs, day: day, store: store)
            guard !entries.isEmpty else {
                open(Self.link("today", meal: nil, day: day))
                return
            }
            store.setStatus(entries, .skipped)
            followUp(store)
        case "log":
            open(Self.link("add", meal: meal, day: day))
        case UNNotificationDefaultActionIdentifier:
            if category == Self.reminderCategory {
                open(Self.link("add", meal: meal, day: day))
            } else if category == Self.plannedCategory {
                open(Self.link("today", meal: nil, day: day))
            }
        default:
            break
        }
    }

    /// The entries a planned-meal notification names, live and in the trash.
    private static func entries(_ ids: [String], store: NinaStore) -> [LogEntry] {
        let uuids = ids.compactMap(UUID.init(uuidString:))
        guard !uuids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { uuids.contains($0.uuid) })
        return (try? store.context.fetch(descriptor)) ?? []
    }

    /// What "Eaten" or "Skip" acts on: the named entries still live, and for a named one in the
    /// trash the live planned entries with its plan key on the notification's day (the copy the
    /// duplicate clean-up kept). Empty when nothing of the meal is left.
    private static func liveEntries(_ ids: [String], day: String?, store: NinaStore) -> [LogEntry] {
        let named = entries(ids, store: store)
        var pool = named
        if named.contains(where: { $0.deletedAt != nil }), let key = day.flatMap({ DayKey($0) })?.rawValue ?? named.first?.day {
            let descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { $0.day == key })
            pool += (try? store.context.fetch(descriptor)) ?? []
        }
        let byID = Dictionary(pool.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let targets = PlanSchedule.notificationTargets(named: named.map(planItem), day: pool.map(planItem))
        return targets.compactMap { byID[$0] }
    }

    private static func planItem(_ entry: LogEntry) -> PlanSchedule.Item {
        PlanSchedule.Item(id: entry.uuid.uuidString, key: entry.planKey, groupID: entry.groupID, status: entry.status,
                          source: entry.source, createdAt: entry.createdAt, modifiedAt: entry.modifiedAt,
                          isTrashed: entry.deletedAt != nil)
    }

    /// `nina://add?meal=lunch&day=2030-03-14` (AppModel.open checks both).
    static func link(_ host: String, meal: String?, day: String?) -> String {
        var components = URLComponents()
        components.scheme = AppInfo.urlScheme
        components.host = host
        var items: [URLQueryItem] = []
        if let meal, !meal.isEmpty { items.append(URLQueryItem(name: "meal", value: meal)) }
        if let day, !day.isEmpty { items.append(URLQueryItem(name: "day", value: day)) }
        if !items.isEmpty { components.queryItems = items }
        return components.url?.absoluteString ?? "\(AppInfo.urlScheme)://\(host)"
    }

    /// A coach notification's button (or a tap on it): written through the store right in the
    /// banner where it can be, else Nina opens where the task is. Checks and day types count for
    /// the notification's own day (`day`), also when it is tapped after midnight.
    private func handleCoach(action: String, text: String?, url: String?, day raw: String?) {
        if action == UNNotificationDefaultActionIdentifier {
            if let url { open(url) }
            return
        }
        guard let command = CoachReminders.command(action: action, text: text) else { return }
        let store = NinaStore(context: Persistence.shared.container.mainContext)
        let today = store.settings.today()
        let day = raw.flatMap { DayKey($0) }.map { min($0, today) } ?? today
        switch command {
        case .open(let link):
            open(link)
        case .check(let checkID, let state):
            store.setCheck(day: day, checkID: checkID, state: state)
            AppLog.info("Check \(checkID) \(state.rawValue) from a notification", category: "notifications")
            followUp(store)
        case .dayType(let typeID):
            store.setDayType(day: day, typeID: typeID)
            AppLog.info("Day type \(typeID) picked from a notification", category: "notifications")
            followUp(store)
        case .weight(let kilograms):
            if logWeight(kilograms, typed: text ?? "", store: store) { followUp(store) }
        case .tape(let site, let centimeters):
            if logTape(site, centimeters, typed: text ?? "", store: store) { followUp(store) }
        }
    }

    /// After a write from a banner the notifications follow at once (the morning one loses its
    /// button, a done check its reminder), also when the app was started in the background for it.
    func followUp(_ store: NinaStore) {
        reschedule(context: store.context, settings: store.coachSettings(adding: CoachContext.latestHealthReadings))
    }

    /// "Weight…" in the morning banner: a plausible weight is saved (and written to Apple Health
    /// when that's on); anything else – not a number, outside 25–300 kg, more than 3 kg from the
    /// 7-day average – comes back as "Is that right?", which opens the weigh-in sheet prefilled.
    /// Returns whether the weight was saved.
    @discardableResult
    private func logWeight(_ kilograms: Double?, typed: String, store: NinaStore) -> Bool {
        let settings = store.settings
        let now = Date()
        let today = settings.today(now: now)
        let signal = store.weightSignal(adding: CoachContext.latestHealthReadings, settings: settings)
        if let kilograms, case .ok = signal.sanity(kilograms, on: today) {
            let weight = store.addWeight(kilograms, day: today, time: now).healthWeight
            let health = HealthService(enabled: true, storeIsSaved: HealthService.savesData(Persistence.shared.mode))
            health.dayStartHour = settings.dayStartHour
            Task { await health.writeWeight(weight) }
            AppLog.info("Weight saved from a notification", category: "notifications")
            return true
        }
        let value = kilograms ?? CoachReminders.number(from: typed)
        let content = UNMutableNotificationContent()
        let shown = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        content.title = value == nil ? "That didn't look like a weight" : "\(shown.isEmpty ? "Your weight" : shown) – is that right?"
        content.body = "Tap to check it in \(AppInfo.name) before it's saved."
        // check=1: the sheet opens first even when the app (started cold) has nothing to compare with.
        let link = value.map { "\(AppInfo.urlScheme)://weigh?value=\(NumberText.plain($0, decimals: 2))&check=1" } ?? "\(AppInfo.urlScheme)://weigh"
        content.userInfo = ["coach": Self.weighCheckID, "url": link]
        content.sound = .default
        center.add(UNNotificationRequest(identifier: Self.weighCheckID, content: content, trigger: nil))
        return false
    }

    /// "Waist…" in the morning banner: a plausible value is saved as a tape measurement for today
    /// (morning and fasted when typed before the morning cutoff with nothing eaten logged yet,
    /// else "later"). Anything else – not a number, outside the site's range, more than 3 cm from
    /// a reading in the last 7 days – comes back as "Is that right?", which opens the measure
    /// sheet. Returns whether it was saved.
    @discardableResult
    private func logTape(_ site: BodySite, _ centimeters: Double?, typed: String, store: NinaStore) -> Bool {
        let settings = store.settings
        let calendar = store.calendar
        let now = Date()
        let today = settings.today(now: now)
        if let centimeters,
           !CoachReminders.tapeNeedsALook(centimeters, site: site, on: today, records: store.tapeRecords(), calendar: calendar) {
            let hasEaten = store.entries(on: today).contains { $0.entryStatus == .eaten && $0.time <= now }
            let conditions = BodyProtocol.automatic(at: now, cutoffMinutes: settings.plan.routine.morningCutoffMinutes,
                                                    hasEaten: hasEaten, calendar: calendar)
            let values = BodyValues([site: centimeters])
            store.addMeasurement(BodyMeasurementDraft(day: today, time: now, kind: .tape, values: values,
                                                      conditions: BodyProtocol.encode(conditions)))
            AppLog.info("Tape value saved from a notification", category: "notifications")
            return true
        }
        let shown = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = UNMutableNotificationContent()
        content.title = shown.isEmpty ? "\(site.title) – is that right?" : "\(site.title) \(shown) – is that right?"
        if centimeters == nil {
            content.body = "That doesn't look like a value in centimeters. Tap to measure in \(AppInfo.name)."
        } else {
            let limit = NumberText.plain(BodyReadings.jumpLimit, decimals: 1)
            content.body = "That's more than \(limit) cm from last time. Tap to check it in \(AppInfo.name) before it's saved."
        }
        content.userInfo = ["coach": Self.tapeCheckID, "url": "\(AppInfo.urlScheme)://measure?mode=weekly"]
        content.sound = .default
        center.add(UNNotificationRequest(identifier: Self.tapeCheckID, content: content, trigger: nil))
        return false
    }

    /// Opens a nina:// URL in the app: kept as pending and announced after a moment, so a window
    /// that is just starting listens. Whoever takes it first opens it (RootView's `.task` on a cold
    /// start, else its `.onReceive`), so it opens once.
    func open(_ link: String) {
        guard let url = URL(string: link) else { return }
        pendingURL = url
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            NotificationCenter.default.post(name: .ninaOpenURL, object: url)
        }
    }
}

extension Notification.Name {
    /// A notification asked to open a URL: RootView takes it with
    /// `NotificationScheduler.shared.takePendingURL()` (posted by `NotificationScheduler` only).
    static let ninaOpenURL = Notification.Name("at.binisoft.nina.openURL")
}
