import Foundation
import SwiftData
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
#endif

// MARK: - A launch in the background

/// A launch that only has to do one thing in the background – a widget button, a control, an
/// Apple Health delivery – before iOS suspends the app again. Until a scene first comes to the
/// front such a launch skips what only the window needs (the food library and its search index,
/// the full refresh), and `whenInForeground` runs that work at the first activation instead.
/// The Mac never launches in the background: there it is always false.
@MainActor
enum BackgroundLaunch {
    #if os(iOS)
    /// A scene came to the front in this launch.
    private static var wasActive = false
    private static var waiting: [@MainActor () -> Void] = []
    private static var observer: NSObjectProtocol?
    #endif

    /// The app runs in the background and no scene was in front yet in this launch. Asked after
    /// launching (not from `App.init`), when UIKit knows the app's state.
    static var isInBackground: Bool {
        #if os(iOS)
        guard !wasActive else { return false }
        let background = UIApplication.shared.applicationState == .background
        if !background { wasActive = true }
        return background
        #else
        return false
        #endif
    }

    /// Runs `work` now – or, in a background launch, when a scene first comes to the front.
    static func whenInForeground(_ work: @escaping @MainActor () -> Void) {
        #if os(iOS)
        guard isInBackground else {
            work()
            return
        }
        waiting.append(work)
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil,
                                                          queue: .main) { _ in
            MainActor.assumeIsolated { BackgroundLaunch.cameToFront() }
        }
        #else
        work()
        #endif
    }

    #if os(iOS)
    private static func cameToFront() {
        wasActive = true
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        let work = waiting
        waiting = []
        for item in work { item() }
    }
    #endif
}

#if os(iOS)
// MARK: - Widget actions in the app

/// Applies widget and control taps (NinaCore `WidgetAction`) in the app: the intents hand them
/// over at once while Nina runs – in front or started in the background by the tap – and taps
/// that waited in the App Group are applied when the app starts or comes to the front
/// (`drainQueue`). Every write goes through NinaStore; each action id is applied once (the last
/// 200 ids are remembered on this device). Afterwards the widgets, the watch and the Control
/// Center control get the new numbers, and the change is remembered as the last one made outside
/// the app (`LastExternalAction`): the widget offers Undo on a food log, and Nina shows a toast
/// with Undo when it comes to the front within ten minutes (at once when it is in front already).
@MainActor
enum WidgetActionRunner {
    private static weak var app: AppModel?
    /// The ids applied on this device, newest last (`appliedLimit`).
    private static let appliedKey = "nina.widgetActions.applied"
    static let appliedLimit = 200

    /// At launch (`NinaApp.init`): takes the intents' actions from now on and applies the ones
    /// that waited. Not for the demo, the tour's practice page or an in-memory store – their taps
    /// wait for a real launch.
    static func install(app: AppModel) {
        guard writes(app) else { return }
        self.app = app
        NinaWidgetActions.runner = { action in
            WidgetActionRunner.run(action)
        }
        Task { @MainActor in
            WidgetActionRunner.drainQueue()
        }
    }

    /// The store is the real one (iCloud or this device).
    private static func writes(_ app: AppModel) -> Bool {
        guard !app.isSandbox, !app.launch.isDemo else { return false }
        switch app.mode {
        case .iCloud, .local: return true
        case .memory, .demo: return false
        }
    }

    /// Nina came to the front: waiting taps are applied, and the last change made outside the app
    /// shows its toast with Undo (once, within ten minutes).
    static func becameActive() {
        drainQueue()
        offerLastActionToast()
    }

    // MARK: Applying

    /// One tap handed over by an intent.
    static func run(_ action: WidgetAction) {
        guard let app else {
            WidgetBridge.enqueue(action)
            return
        }
        // Taps that waited in the App Group (Nina wasn't started for them) go first, in tap order:
        // a running app that stays in the background would otherwise keep them until it is opened.
        drainQueue()
        // In the App Log (Settings → Diagnostics): shows on a device that the tap ran in the app.
        AppLog.info("Widget action ran in the app (\(action.origin.rawValue))", category: "widgets")
        let changed = apply(action, app: app)
        publish(app: app, coach: changed.coach, force: false)
    }

    /// Applies every tap that waited in the App Group, in the order they were tapped; drops the
    /// stale ones. The widgets drew them already, so they reload with what is stored afterwards.
    static func drainQueue(now: Date = Date()) {
        guard let app else { return }
        let stored = WidgetBridge.storedActions()
        guard !stored.isEmpty else { return }
        let pending = WidgetActionQueue.pending(stored, now: now)
        let keep = Set(pending.map(\.id))
        for action in stored where !keep.contains(action.id) {
            WidgetBridge.removeAction(id: action.id)
        }
        // A tap and its Undo both waiting: neither is applied (nothing lands in the trash).
        let undone = WidgetActionQueue.undone(in: pending)
        var coach = false
        for action in pending {
            if undone.contains(action.id), !isApplied(action.id) {
                remember(action.id)
                WidgetBridge.removeAction(id: action.id)
                continue
            }
            let changed = apply(action, app: app)
            coach = coach || changed.coach
        }
        PerfTrace.note("widget actions: \(pending.count)")
        publish(app: app, coach: coach, force: true)
    }

    /// What an applied action touched.
    private struct Changed {
        var today = false
        var coach = false
    }

    /// Applies one action once: written through the store, its id remembered before its file goes
    /// (a crash in between leaves a file whose id is known – removed next time, not applied again).
    private static func apply(_ action: WidgetAction, app: AppModel) -> Changed {
        defer { WidgetBridge.removeAction(id: action.id) }
        guard !isApplied(action.id), !action.isStale(now: Date()) else { return Changed() }
        let record: LastExternalAction?
        var changed = Changed(today: true)
        switch action.kind {
        case .addWater(let milliliters):
            record = addWater(milliliters, action, app: app)
        case .removeLastWater:
            record = removeLastWater(action, app: app)
        case .setCheck(let id, let done):
            record = setCheck(id, done: done, action, app: app)
            changed = Changed(today: false, coach: true)
        case .logItem(let item, let meal, let name, let amount, _):
            record = logItem(item, meal: meal, name: name, amount: amount, action, app: app)
        case .eatPlanned(let id, let meal, let name, _):
            record = eatPlanned(id, meal: meal, name: name, action, app: app)
        case .undo(let id):
            changed.coach = undo(id, app: app)
            record = nil
        }
        remember(action.id)
        if let record {
            var shown = record
            if isInFront {
                shown.isShownInApp = true
                showToast(for: shown, app: app)
            }
            WidgetBridge.setLastAction(shown)
        }
        return changed
    }

    /// The diary day an action writes to: its own, never one ahead of the app's today.
    private static func day(of action: WidgetAction, app: AppModel) -> DayKey {
        min(action.dayKey ?? app.today, app.store.settings.today())
    }

    /// The time an entry or glass gets: the tap's, on its own day.
    private static func time(of action: WidgetAction, on day: DayKey) -> Date? {
        action.dayKey == day ? action.at : nil
    }

    // MARK: Water

    private static func addWater(_ milliliters: Double, _ action: WidgetAction, app: AppModel) -> LastExternalAction? {
        let store = app.store
        let glass = store.settings.waterGlass
        let amount = milliliters > 0 ? milliliters : glass
        // 1–5,000 ml (`WaterAmount`): a broken file never adds nonsense.
        guard WaterAmount.isValid(amount) else { return nil }
        let day = day(of: action, app: app)
        let log = store.addWater(amount, day: day, time: time(of: action, on: day) ?? day.date(minutes: 12 * 60))
        return LastExternalAction(id: action.id, source: action.origin, text: "+\(Fmt.milliliters(amount)) water", symbol: "drop.fill",
                                  day: day, at: action.at, effect: .init(water: amount), change: .addedWater([log.uuid.uuidString]))
    }

    private static func removeLastWater(_ action: WidgetAction, app: AppModel) -> LastExternalAction? {
        let store = app.store
        let day = day(of: action, app: app)
        guard let last = store.water(on: day).last else { return nil }
        let amount = last.amount
        store.trash([last])
        return LastExternalAction(id: action.id, source: action.origin, text: "−\(Fmt.milliliters(amount)) water", symbol: "drop",
                                  day: day, at: action.at, effect: .init(water: -amount), change: .removedWater([last.uuid.uuidString]))
    }

    // MARK: Checks

    private static func setCheck(_ id: String, done: Bool, _ action: WidgetAction, app: AppModel) -> LastExternalAction? {
        let store = app.store
        let plan = store.settings.plan
        // A check the plan no longer has (changed on another device meanwhile): nothing.
        guard plan.isSetUp, let check = plan.check(id: id) else { return nil }
        let day = day(of: action, app: app)
        let previous = store.checkStates(on: day)[id]
        let state: CheckState? = done ? .done : nil
        // Skipped stays skipped unless ticked; the same state again changes nothing.
        guard previous != state, done || previous == .done else { return nil }
        store.setCheck(day: day, checkID: id, state: state)
        return LastExternalAction(id: action.id, source: action.origin, text: done ? "\(check.name) done" : "\(check.name) open again",
                                  symbol: done ? "checkmark.circle.fill" : "circle", day: day, at: action.at,
                                  change: .setCheck(id: id, previous: LastExternalAction.stateText(previous)))
    }

    // MARK: Food

    /// The usual of a meal: a saved meal (eaten as planned when it is planned there already, as
    /// Today's ⊕ does), else the food at its usual amount – from the food library when it is
    /// loaded, else a copy of the entry it was last logged as (a launch in the background has no
    /// library).
    private static func logItem(_ item: String, meal: String, name: String, amount: String?, _ action: WidgetAction,
                                app: AppModel) -> LastExternalAction? {
        let store = app.store
        let settings = store.settings
        let day = day(of: action, app: app)
        let mealName = settings.meal(meal).name
        let ref = FoodRef(item)
        if ref.kind == .recipe, let id = ref.uuid, let recipe = store.recipe(id), recipe.deletedAt == nil {
            if recipe.recipeKind == .meal {
                let planned = store.plannedCopy(of: recipe.uuid, on: day, meal: meal).filter { !$0.isEaten }
                if !planned.isEmpty {
                    recipe.lastUsedAt = Date()
                    return ate(planned, name: recipe.displayName, day: day, action, store: store)
                }
            }
            let entries = store.logRecipe(recipe, day: day, meal: meal, time: time(of: action, on: day), status: .eaten,
                                          source: "widget", language: settings.language)
            return added(entries, name: recipe.displayName, mealName: mealName, day: day, action)
        }
        guard let source = usualEntry(ref: item, meal: meal, amount: amount, before: day, app: app) else { return nil }
        if let record = app.library.record(FoodRef(item)) {
            let entry = store.log(record, amount: source.amount, day: day, meal: meal, time: time(of: action, on: day), status: .eaten,
                                  source: "widget", language: settings.language)
            return added([entry], name: entry.displayName, mealName: mealName, day: day, action)
        }
        let copies = store.copy([source], to: day, meal: meal, status: .eaten)
        return added(copies, name: copies.first?.displayName ?? name, mealName: mealName, day: day, action)
    }

    /// The entry a food's usual was last logged as: eaten at `meal` (else at any meal) within the
    /// usual's window, at the amount the widget showed when it has one.
    private static func usualEntry(ref: String, meal: String, amount: String?, before day: DayKey, app: AppModel) -> LogEntry? {
        let store = app.store
        let first = day.adding(days: -MealSuggestions.windowDays, calendar: store.calendar).rawValue
        let last = day.rawValue
        let eaten = EntryStatus.eaten.rawValue
        let key = ref
        let descriptor = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.day >= first && $0.day <= last && $0.deletedAt == nil && $0.status == eaten && $0.foodRef == key },
            sortBy: [SortDescriptor(\.time, order: .reverse)]
        )
        let found = (try? store.context.fetch(descriptor)) ?? []
        let sameAmount = found.filter { amount == nil || $0.amount.text == amount }
        return sameAmount.first { $0.meal == meal } ?? sameAmount.first ?? found.first { $0.meal == meal } ?? found.first
    }

    /// Planned food at a meal eaten as planned: the NextUp group `id`, else all of it there.
    private static func eatPlanned(_ id: String?, meal: String, name: String, _ action: WidgetAction,
                                   app: AppModel) -> LastExternalAction? {
        let store = app.store
        let day = day(of: action, app: app)
        var planned = id.map { store.plannedEntries(nextUpID: $0, on: day) } ?? []
        if planned.isEmpty, id == nil {
            planned = store.entries(on: day).filter { $0.isPlanned && $0.meal == meal }
        }
        guard !planned.isEmpty else { return nil }
        return ate(planned, name: name, day: day, action, store: store)
    }

    private static func ate(_ planned: [LogEntry], name: String, day: DayKey, _ action: WidgetAction,
                            store: NinaStore) -> LastExternalAction? {
        let energy = planned.map(\.energy).reduce(0, +)
        let states = planned.map { (entry: LogEntry) -> LastExternalAction.EntryState in
            LastExternalAction.EntryState(id: entry.uuid.uuidString, status: entry.status, time: entry.time,
                                          deletedAt: entry.deletedAt, modifiedAt: entry.modifiedAt)
        }
        // Now (not the tap's time): the change date must be newer than anything synced meanwhile.
        store.eat(planned)
        return LastExternalAction(id: action.id, source: action.origin, text: "\(name) eaten as planned · \(Fmt.energy(energy))",
                                  day: day, at: action.at, effect: .init(energy: energy, planned: energy), change: .ateEntries(states))
    }

    private static func added(_ entries: [LogEntry], name: String, mealName: String, day: DayKey,
                              _ action: WidgetAction) -> LastExternalAction? {
        guard !entries.isEmpty else { return nil }
        let energy = entries.map(\.energy).reduce(0, +)
        return LastExternalAction(id: action.id, source: action.origin, text: "Added \(name) to \(mealName) · \(Fmt.energy(energy))",
                                  day: day, at: action.at, effect: .init(energy: energy),
                                  change: .addedEntries(entries.map(\.uuid.uuidString)))
    }

    // MARK: Undo

    /// Takes back the last change made outside the app when it is the one named (an Undo of a tap
    /// that still waited removes that tap instead). Returns whether a check changed.
    @discardableResult
    private static func undo(_ id: UUID, app: AppModel) -> Bool {
        if !isApplied(id) {
            // Never applied (it still waits, or never got here): it never will be.
            WidgetBridge.removeAction(id: id)
            remember(id)
        }
        guard var last = WidgetBridge.lastAction(), last.id == id, !last.isUndone else { return false }
        let coach = takeBack(last.change, day: DayKey(last.day) ?? app.today, app: app)
        last.isUndone = true
        WidgetBridge.setLastAction(last)
        return coach
    }

    /// Puts back what `change` did: added entries and water to the trash (Recently Deleted; Apple
    /// Health drops them with its next pass), eaten entries planned again, removed water back,
    /// a check as it was. Returns whether a check changed.
    private static func takeBack(_ change: LastExternalAction.Change, day: DayKey, app: AppModel) -> Bool {
        let store = app.store
        switch change {
        case .addedEntries(let ids):
            store.trashEntries(entries(ids, app: app))
        case .ateEntries(let states):
            var undo = EntryStateUndo([])
            undo.states = states.compactMap { (state: LastExternalAction.EntryState) -> EntryStateUndo.State? in
                guard let id = UUID(uuidString: state.id) else { return nil }
                return EntryStateUndo.State(id: id, status: state.status, time: state.time, deletedAt: state.deletedAt,
                                            modifiedAt: state.modifiedAt)
            }
            store.undo(undo)
        case .addedWater(let ids):
            let live = water(ids, app: app).filter { $0.deletedAt == nil }
            if !live.isEmpty { store.trash(live) }
        case .removedWater(let ids):
            let trashed = water(ids, app: app).filter { $0.deletedAt != nil }
            if !trashed.isEmpty { store.restore(trashed) }
        case .setCheck(let id, let previous):
            store.setCheck(day: day, checkID: id, state: LastExternalAction.state(previous))
            return true
        case .none:
            break
        }
        return false
    }

    private static func entries(_ ids: [String], app: AppModel) -> [LogEntry] {
        let uuids = ids.compactMap(UUID.init(uuidString:))
        guard !uuids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { uuids.contains($0.uuid) })
        return (try? app.store.context.fetch(descriptor)) ?? []
    }

    private static func water(_ ids: [String], app: AppModel) -> [WaterLog] {
        let uuids = ids.compactMap(UUID.init(uuidString:))
        guard !uuids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<WaterLog>(predicate: #Predicate<WaterLog> { uuids.contains($0.uuid) })
        return (try? app.store.context.fetch(descriptor)) ?? []
    }

    // MARK: After a change

    /// The widgets, the Control Center control and the watch get the new numbers now: a launch in
    /// the background may be suspended right after. `force`: reload even when the numbers are
    /// the same (the widgets drew waiting taps that are applied now, or dropped).
    private static func publish(app: AppModel, coach: Bool, force: Bool) {
        if force { WidgetBridge.forgetPublished() }
        WidgetBridge.publish(app.store.todaySnapshot())
        if coach || force {
            if force { WidgetBridge.forgetCoachPublished() }
            CoachWidgetFeed.publishNow(store: app.store, health: app.healthWeightReadings)
        }
        PhoneWatchLink.refreshed()
    }

    // MARK: The toast

    private static var isInFront: Bool {
        UIApplication.shared.applicationState == .active
    }

    /// The last change made outside the app, as a toast with Undo, once and within ten minutes.
    static func offerLastActionToast(now: Date = Date()) {
        guard let app, var last = WidgetBridge.lastAction(), last.offersToastInApp(at: now), last.change.isUndoable else { return }
        last.isShownInApp = true
        WidgetBridge.setLastAction(last)
        showToast(for: last, app: app)
    }

    /// "From the widget: Added Usual breakfast to Breakfast · 456 kcal" with Undo.
    private static func showToast(for last: LastExternalAction, app: AppModel) {
        let id = last.id
        let undo: (() -> Void)? = last.change.isUndoable ? { [weak app] in
            guard let app else { return }
            let coach = WidgetActionRunner.undo(id, app: app)
            WidgetActionRunner.publish(app: app, coach: coach, force: false)
        } : nil
        if let undo {
            // Also on Today's ⋯ for two minutes (`undoable`, NinaCore `RecentUndo`).
            app.undoable(last.toastText, symbol: last.symbol, undo: undo)
        } else {
            app.toasts.show(last.toastText, symbol: last.symbol, undo: nil)
        }
    }

    // MARK: Applied ids

    private static func isApplied(_ id: UUID) -> Bool {
        (UserDefaults.standard.stringArray(forKey: appliedKey) ?? []).contains(id.uuidString)
    }

    private static func remember(_ id: UUID) {
        var ids = UserDefaults.standard.stringArray(forKey: appliedKey) ?? []
        guard !ids.contains(id.uuidString) else { return }
        ids.append(id.uuidString)
        UserDefaults.standard.set(Array(ids.suffix(appliedLimit)), forKey: appliedKey)
    }
}
#endif
