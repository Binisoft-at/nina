import Foundation
import BinisoftKitCore
import NinaCore
#if os(iOS) || os(watchOS)
import WidgetKit
#endif
#if os(iOS)
import AppIntents
#endif

// Widget buttons that change the diary without opening Nina (NinaCore `WidgetAction`). A button
// runs an intent; the intents conform to `LiveActivityIntent`, so the system runs them in the
// app's process (starting it in the background when needed), where the app's runner writes the
// change through NinaStore (`WidgetActionRunner`). Where no runner is set – the widget extension,
// or the moment before the app is ready – the action waits as one file in the App Group
// (`<group>/Nina/actions/<uuid>.json`) and the app applies it the next time it runs; until then
// the widgets draw it as done. Each action has its own id and the app applies each id once, so a
// tap is never lost and never counted twice. Compiled into the app, the watch app and both widget
// extensions: nothing here touches the store.

extension WidgetBridge {
    // MARK: Waiting actions

    /// `<group>/Nina/actions`.
    static var actionsFolder: URL? {
        folder?.appendingPathComponent(WidgetActionQueue.folderName, isDirectory: true)
    }

    /// Leaves `action` for the app (one file, written atomically). False when it couldn't be
    /// written (no App Group).
    @discardableResult
    static func enqueue(_ action: WidgetAction) -> Bool {
        guard let actionsFolder, let data = WidgetActionQueue.encode(action) else { return false }
        do {
            try FileManager.default.createDirectory(at: actionsFolder, withIntermediateDirectories: true)
            try data.write(to: actionsFolder.appendingPathComponent(WidgetActionQueue.fileName(for: action.id)), options: .atomic)
            return true
        } catch {
            AppLog.warning("Widget action not saved: \(error.localizedDescription)", category: "widgets")
            return false
        }
    }

    /// The actions waiting for the app, in the order they were tapped (stale ones left out – the
    /// app removes their files when it drains the queue).
    static func pendingActions(now: Date = Date()) -> [WidgetAction] {
        WidgetActionQueue.pending(storedActions(), now: now)
    }

    /// Every action file that reads, stale ones included.
    static func storedActions() -> [WidgetAction] {
        guard let actionsFolder,
              let names = try? FileManager.default.contentsOfDirectory(atPath: actionsFolder.path) else { return [] }
        return names.compactMap { (name: String) -> WidgetAction? in
            guard WidgetActionQueue.id(fromFileName: name) != nil,
                  let data = try? Data(contentsOf: actionsFolder.appendingPathComponent(name)) else { return nil }
            return WidgetActionQueue.decode(data)
        }
    }

    /// Removes the action's file (applied, or too old).
    static func removeAction(id: UUID) {
        guard let actionsFolder else { return }
        try? FileManager.default.removeItem(at: actionsFolder.appendingPathComponent(WidgetActionQueue.fileName(for: id)))
    }

    // MARK: The last action outside the app

    private static var lastActionFile: SnapshotFile<LastExternalAction>? {
        folder.map { SnapshotFile<LastExternalAction>(folder: $0, name: "last-action.json") }
    }

    /// The last change made from a widget or a control (`LastExternalAction`): the widget's Undo
    /// and the app's toast on the next activation.
    static func lastAction() -> LastExternalAction? {
        lastActionFile?.read()
    }

    static func setLastAction(_ action: LastExternalAction) {
        do {
            try lastActionFile?.write(action)
        } catch {
            AppLog.warning("Last widget action not saved: \(error.localizedDescription)", category: "widgets")
        }
    }

    // MARK: Reloading

    /// Reloads the widgets drawn from today's snapshot (and the controls that show its numbers) –
    /// not the coach widget, which reloads with its own snapshot.
    static func reloadTodayWidgets() {
        #if os(iOS) || os(watchOS)
        for kind in WidgetKinds.todayData {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
        #endif
        #if os(iOS)
        for kind in WidgetKinds.todayControls {
            ControlCenter.shared.reloadControls(ofKind: kind)
        }
        #endif
    }

    /// Reloads the coach widget (a check ticked from a widget).
    static func reloadCoachWidgets() {
        #if os(iOS) || os(watchOS)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.coach)
        #endif
        #if os(iOS)
        ControlCenter.shared.reloadControls(ofKind: WidgetKinds.checkControl)
        #endif
    }
}

#if os(iOS)
// MARK: - The buttons' intents

/// Runs widget actions: in the app the runner (`WidgetActionRunner`, set at launch) writes them at
/// once; anywhere else they wait in the App Group for the app.
@MainActor
enum NinaWidgetActions {
    /// Applies an action in the app; nil in the widget extension (and before the app is ready).
    static var runner: (@MainActor (WidgetAction) -> Void)?

    /// The tap as an action for the day the widgets show, applied now or left for the app.
    static func perform(_ kind: WidgetAction.Kind, source: LastExternalAction.Source = .widget, now: Date = Date()) async {
        let action = WidgetAction(kind: kind, now: now, snapshot: WidgetBridge.read(), source: source)
        if let runner {
            runner(action)
            return
        }
        WidgetBridge.enqueue(action)
        AppLog.info("Widget action left for the app (\(action.origin.rawValue))", category: "widgets")
        switch kind {
        case .setCheck, .undo:
            // A check shows on the coach widget and as the Today widget's next check.
            WidgetBridge.reloadTodayWidgets()
            WidgetBridge.reloadCoachWidgets()
        default:
            WidgetBridge.reloadTodayWidgets()
        }
    }
}

/// "+ glass" on a widget or in Control Center: adds a glass of water (Settings → Diary → Water glass) without
/// opening Nina. Only for buttons – Siri's "Log Water" is `LogWaterIntent`.
struct NinaWidgetAddWaterIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Add a Glass of Water"
    static let description: IntentDescription? = IntentDescription("Adds a glass of water (your glass size) without opening Nina.")
    static var isDiscoverable: Bool { false }

    /// Millilitres; empty: one glass.
    @Parameter(title: "Millilitres")
    var milliliters: Int?

    init() {}

    init(milliliters: Int?) {
        self.milliliters = milliliters
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await NinaWidgetActions.perform(.addWater(milliliters: Double(max(0, milliliters ?? 0))))
        return .result()
    }
}

/// "Add Water" in Control Center, on the Lock Screen or the Action button: a glass of water
/// (Settings → Diary → Water glass) without opening Nina – the toast in the app says it came from Control Center.
struct NinaControlAddWaterIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Add Water"
    static let description: IntentDescription? = IntentDescription("Adds a glass of water (your glass size) without opening Nina.")
    static var isDiscoverable: Bool { false }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        await NinaWidgetActions.perform(.addWater(milliliters: 0), source: .control)
        return .result()
    }
}

/// "−" on the water widget: the day's last glass goes to the trash.
struct NinaWidgetRemoveWaterIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Remove the Last Glass of Water"
    static var isDiscoverable: Bool { false }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        await NinaWidgetActions.perform(.removeLastWater)
        return .result()
    }
}

/// A daily check ticked (or open again) on a widget. A `SetValueIntent`: a toggle (the widgets'
/// `Toggle(isOn:intent:)`, a control's `ControlWidgetToggle`) sets `value` to the new state; the
/// faces also pass it, so the tap does the same either way.
struct NinaWidgetCheckIntent: SetValueIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Tick a Daily Check"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Check")
    var checkID: String

    /// Done (true) or open again (false).
    @Parameter(title: "Done")
    var value: Bool

    init() {}

    init(checkID: String) {
        self.checkID = checkID
    }

    init(checkID: String, done: Bool) {
        self.checkID = checkID
        self.value = done
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await NinaWidgetActions.perform(.setCheck(id: checkID, done: value))
        return .result()
    }
}

/// ⊕ on a widget: logs the usual of a meal (a saved meal, or a food at its usual amount).
struct NinaWidgetLogItemIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Log a Usual"
    static var isDiscoverable: Bool { false }

    /// The `FoodRef` ("recipe:<uuid>", "usda:09040").
    @Parameter(title: "Item")
    var item: String

    @Parameter(title: "Meal")
    var meal: String

    @Parameter(title: "Name")
    var name: String

    @Parameter(title: "Amount")
    var amount: String?

    @Parameter(title: "Calories")
    var energy: Double

    init() {}

    init(_ quick: TodaySnapshot.QuickItem, meal: String) {
        item = quick.id
        self.meal = meal
        name = quick.name
        amount = quick.amount
        energy = quick.energy
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await NinaWidgetActions.perform(.logItem(item: item, meal: meal, name: name, amount: amount, energy: energy))
        return .result()
    }
}

/// ✓ on a widget: the food planned at a meal is eaten as planned.
struct NinaWidgetEatPlannedIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Eaten as Planned"
    static var isDiscoverable: Bool { false }

    /// The planned food's NextUp id; empty: everything still planned at the meal.
    @Parameter(title: "Planned")
    var plannedID: String?

    @Parameter(title: "Meal")
    var meal: String

    @Parameter(title: "Name")
    var name: String

    @Parameter(title: "Calories")
    var energy: Double

    init() {}

    init(plannedID: String?, meal: String, name: String, energy: Double) {
        self.plannedID = plannedID
        self.meal = meal
        self.name = name
        self.energy = energy
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await NinaWidgetActions.perform(.eatPlanned(id: plannedID, meal: meal, name: name, energy: energy))
        return .result()
    }
}

/// Undo on a widget: takes back the last food logged from a widget.
struct NinaWidgetUndoIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Undo the Last Widget Log"
    static var isDiscoverable: Bool { false }

    /// The undone action's id (`WidgetAction.id`).
    @Parameter(title: "Action")
    var actionID: String

    init() {}

    init(actionID: UUID) {
        self.actionID = actionID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: actionID) else { return .result() }
        await NinaWidgetActions.perform(.undo(action: id))
        return .result()
    }
}
#endif
