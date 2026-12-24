import Foundation
import SwiftData
import UserNotifications
import BinisoftKit
import NinaCore

// Round 7: answers right in the banner, without opening Nina.
// - "Lunch logged?" gets **Type It…** ("2 eggs and a toast", logged like quick add, the answer
//   in a quiet banner with Undo) and **Log My Usual** (the meal's usual, worked out again when
//   tapped) next to Log Now.
// - The answer banner ("Added to Lunch · 310 kcal") has **Undo** (the entries go to Recently
//   Deleted); "Couldn't find “Kaiserschmarrn”" opens the log sheet with it typed in.
// - Water reminders and the workout notification have their own buttons
//   (Notifications+Water.swift, Notifications+Workout.swift).
// Everything writes through the store; the reminders follow at once (`followUp`).

/// What `didReceive` hands over, as plain values (the response itself stays on its queue).
struct SystemNotificationResponse: Sendable {
    var action: String
    var category: String
    var text: String?
    var meal: String?
    var day: String?
    var url: String?
    /// The answer banner's entries (Undo).
    var logged: [String]
    /// The workout notification's suggestion key.
    var workout: String?
}

/// What the categories beyond the meal and coach ones depend on: the water buttons' glass size,
/// the day types a workout notification can pick.
struct CategoryExtras: Equatable {
    var glass: Double
    var dayTypes: [CoachPlan.DayType]
}

extension NotificationScheduler {
    /// The answer banner after "Type It…" or "Log My Usual": Undo.
    static let typedCategory = "nina.typed"
    /// An answer banner without Undo (nothing new was logged, or a plan was eaten): a tap opens it.
    static let answerCategory = "nina.answer"
    static let typedPrefix = "nina.typed."
    static let typeAction = "type"
    static let logUsualAction = "logUsual"
    static let undoAction = "typed.undo"
    /// The answer banners and the meal reminders share a group in the Notification Center.
    static let mealsThread = "nina.meals"

    // MARK: Categories

    func categoryExtras(settings: NinaSettings) -> CategoryExtras {
        CategoryExtras(glass: settings.waterGlass, dayTypes: settings.plan.isSetUp ? settings.plan.dayTypes : [])
    }

    /// "Lunch logged?": Type It…, Log My Usual, Log Now.
    func reminderActions(log: UNNotificationAction) -> [UNNotificationAction] {
        let type = UNTextInputNotificationAction(identifier: Self.typeAction, title: "Type It…", options: [],
                                                 textInputButtonTitle: "Log", textInputPlaceholder: "2 eggs and a toast")
        let usual = UNNotificationAction(identifier: Self.logUsualAction, title: "Log My Usual", options: [])
        return [type, usual, log]
    }

    /// The typed answer's Undo, the water buttons and a workout category per day type.
    func systemCategories(_ extras: CategoryExtras) -> Set<UNNotificationCategory> {
        let undo = UNNotificationAction(identifier: Self.undoAction, title: "Undo", options: [.destructive])
        var categories: Set<UNNotificationCategory> = [
            UNNotificationCategory(identifier: Self.typedCategory, actions: [undo], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.answerCategory, actions: [], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.waterCategory, actions: waterActions(glass: extras.glass), intentIdentifiers: []),
        ]
        // Day types a workout can suggest (not the plan's default one).
        for type in extras.dayTypes where !type.workouts.isEmpty && type.schedule != .default {
            categories.insert(workoutCategory(type))
        }
        return categories
    }

    // MARK: Answers

    /// The buttons and taps of round 7's notifications; false for everything else (handled as
    /// before: meals, coach).
    func handleSystem(_ response: SystemNotificationResponse) async -> Bool {
        let category = response.category
        // Round 10: the check-in's buttons (Notifications+Call.swift).
        if handleCall(response) { return true }
        if category == Self.reminderCategory {
            switch response.action {
            case Self.typeAction:
                await logTyped(response.text, meal: response.meal, day: response.day)
                return true
            case Self.logUsualAction:
                logUsual(meal: response.meal, day: response.day)
                return true
            default:
                return false
            }
        }
        if category == Self.typedCategory || category == Self.answerCategory {
            answerBanner(response)
            return true
        }
        if category == Self.waterCategory {
            handleWater(action: response.action)
            return true
        }
        if category.hasPrefix(WorkoutNudge.categoryPrefix) {
            handleWorkout(action: response.action, key: response.workout, url: response.url, day: response.day)
            return true
        }
        return false
    }

    /// A tap on an answer banner opens what is still to add (or the day); Undo takes the logged
    /// entries back to Recently Deleted.
    private func answerBanner(_ response: SystemNotificationResponse) {
        switch response.action {
        case Self.undoAction:
            let store = NinaStore(context: Persistence.shared.container.mainContext)
            let ids = response.logged.compactMap(UUID.init(uuidString:))
            guard !ids.isEmpty else { return }
            let descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { ids.contains($0.uuid) })
            let entries = (try? store.context.fetch(descriptor)) ?? []
            store.trashEntries(entries)
            AppLog.info("Typed meal undone from a notification (\(entries.count) foods)", category: "notifications")
            followUp(store)
        case UNNotificationDefaultActionIdentifier:
            if let url = response.url { open(url) }
        default:
            break
        }
    }

    /// "Type It…": the text logged like quick add – to the reminder's meal and day – with the
    /// answer in a quiet banner. Nothing typed opens the log sheet; what wasn't found is named,
    /// and a tap on the banner opens the log sheet with it typed in.
    func logTyped(_ text: String?, meal: String?, day raw: String?) async {
        let typed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !typed.isEmpty else {
            open(Self.link("add", meal: meal, day: raw))
            return
        }
        let store = NinaStore(context: Persistence.shared.container.mainContext)
        let settings = store.settings
        let today = settings.today()
        let day = raw.flatMap { DayKey($0) }.map { min($0, today) } ?? today
        let slot = meal.flatMap { id in settings.meals.first { $0.id == id }?.id } ?? store.suggestedMeal().id
        let app = NinaIntentContext.app
        // The food library: the app's (built now when a background launch left it out), else one
        // built for this answer – off the main thread either way.
        let library = await NinaIntentContext.readyLibrary(store: store, language: settings.language)
        let all = library.quickMatches(typed)
        let result = QuickTypedOutcome.sort(all.map { match in
            QuickTypedOutcome.Line(isResolved: match.isResolved, isGuess: match.amountIsGuess, query: match.item.query)
        })
        let matches = result.logged.map { all[$0] }
        guard !matches.isEmpty else {
            let link = NinaLink.add(meal: slot, day: day, text: QuickTypedOutcome.searchText(result) ?? typed)
            postAnswer(title: QuickTypedOutcome.nothingTitle(result, text: typed), body: QuickTypedOutcome.nothingBody(result),
                       url: link.string(scheme: AppInfo.urlScheme))
            return
        }
        let logged: QuickLogResult
        if let app {
            logged = app.logMatches(matches, day: day, meal: slot, source: "notification", missing: result.missing)
        } else {
            logged = store.logQuickMatches(matches, day: day, meal: slot, source: "notification", language: settings.language)
        }
        AppLog.info("Typed meal logged from a notification (\(logged.names.count) of \(all.count) lines)", category: "notifications")
        let planned = store.logStatus(on: day) == .planned
        let title = QuickTypedOutcome.bannerTitle(meal: settings.meal(slot).name, energy: Fmt.energy(logged.energy), planned: planned)
        let body = QuickTypedOutcome.bannerBody(names: logged.names, left: leftText(store: store, day: day, today: today), result: result)
        // What is still to add opens with a tap; else the day.
        let link: NinaLink = QuickTypedOutcome.searchText(result).map { NinaLink.add(meal: slot, day: day, text: $0) }
            ?? .today(day: day)
        // Eaten-as-planned meals can't be put back from a banner: Undo only for new entries.
        let undoable = logged.plans.isEmpty ? logged.created.map(\.uuid.uuidString) : []
        postAnswer(title: title, body: body, url: link.string(scheme: AppInfo.urlScheme), logged: undoable)
        followUp(store)
    }

    /// "Log My Usual": the meal's usual, worked out now (another device may have logged it
    /// meanwhile) – a saved meal still planned there is eaten as planned, another saved meal logs
    /// its foods, a food its latest entry there at the same amount. Already logged: the reminder
    /// just goes away. No usual (yet): a banner that opens the log sheet.
    func logUsual(meal: String?, day raw: String?) {
        let store = NinaStore(context: Persistence.shared.container.mainContext)
        let settings = store.settings
        let today = settings.today()
        let day = raw.flatMap { DayKey($0) }.map { min($0, today) } ?? today
        guard let slot = meal.flatMap({ id in settings.meals.first { $0.id == id } }) else {
            open(Self.link("add", meal: meal, day: raw))
            return
        }
        if store.entries(on: day).contains(where: { $0.meal == slot.id && $0.isEaten }) {
            followUp(store)
            return
        }
        let addLink = NinaLink.add(meal: slot.id, day: day, text: nil).string(scheme: AppInfo.urlScheme)
        guard let usual = store.usualMeals([slot.id], before: day, limit: 1)[slot.id]?.first,
              let logged = logUsual(usual, store: store, day: day, meal: slot.id) else {
            postAnswer(title: "No usual \(slot.name.lowercased()) yet", body: "Tap to log what you had.", url: addLink)
            return
        }
        AppLog.info("Usual \(slot.id) logged from a notification", category: "notifications")
        let title = QuickTypedOutcome.bannerTitle(meal: slot.name, energy: Fmt.energy(logged.energy))
        let left = leftText(store: store, day: day, today: today)
        let body = [usual.name, left].compactMap { $0 }.joined(separator: " – ")
        postAnswer(title: title, body: body, url: NinaLink.today(day: day).string(scheme: AppInfo.urlScheme),
                   logged: logged.created.map(\.uuid.uuidString))
        followUp(store)
    }

    /// Logs a usual; nil when it can't be any more (the saved meal or the entry is gone).
    private func logUsual(_ usual: NextUp.Usual, store: NinaStore, day: DayKey,
                          meal: String) -> (created: [LogEntry], energy: Double)? {
        let ref = FoodRef(usual.item)
        if usual.isSavedMeal {
            guard let id = ref.uuid, let recipe = store.recipe(id), recipe.deletedAt == nil else { return nil }
            let record = recipe.record
            if let eaten = store.eatPlannedMeal(record, servings: 1, day: day, meal: meal, source: "notification") {
                // Eaten as planned: no new entries, so no Undo in the banner (Today has it).
                return ([], eaten.energy)
            }
            guard let entries = store.logSavedMeal(record, servings: 1, day: day, meal: meal, source: "notification") else { return nil }
            return (entries, entries.map(\.energy).reduce(0, +))
        }
        // A food: its latest eaten entry in that meal, copied at the same amount.
        let key = usual.item
        let mealID = meal
        let eaten = EntryStatus.eaten.rawValue
        var descriptor = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.foodRef == key && $0.meal == mealID && $0.status == eaten && $0.deletedAt == nil },
            sortBy: [SortDescriptor(\.time, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        guard let latest = (try? store.context.fetch(descriptor))?.first else { return nil }
        let copies = store.copy([latest], to: day, meal: meal, status: .eaten)
        guard !copies.isEmpty else { return nil }
        return (copies, copies.map(\.energy).reduce(0, +))
    }

    /// "890 kcal left" / "120 kcal over" for today; nil for another day.
    private func leftText(store: NinaStore, day: DayKey, today: DayKey) -> String? {
        guard day == today else { return nil }
        let remaining = store.todaySnapshot().remaining
        return remaining >= 0 ? "\(Fmt.energy(remaining)) left" : "\(Fmt.energy(-remaining)) over"
    }

    /// The answer as a quiet banner right away (no sound, the screen stays dark), grouped with the
    /// meal reminders. `logged`: the new entries, for Undo (none: no Undo button).
    func postAnswer(title: String, body: String, url: String, logged: [String] = []) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.threadIdentifier = Self.mealsThread
        content.interruptionLevel = .passive
        content.categoryIdentifier = logged.isEmpty ? Self.answerCategory : Self.typedCategory
        content.userInfo = ["url": url, "logged": logged]
        let request = UNNotificationRequest(identifier: Self.typedPrefix + UUID().uuidString, content: content, trigger: nil)
        center.add(request) { error in
            guard let error else { return }
            AppLog.warning("Answer not shown: \(error.localizedDescription)", category: "notifications")
        }
    }
}
