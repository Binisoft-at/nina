import Foundation
import BinisoftKitCore
import NinaCore
#if os(iOS)
import WidgetKit
import AppIntents
#endif

// The Quick Log widget's list (`<group>/Nina/quick-items.json`, NinaCore `QuickLogList`): the
// favourites, saved meals and most-logged foods with what one tap logs. The iPhone app writes it
// (`NinaStore.quickLogList`, from `CoachWidgetFeed`); the Quick Log widget and the "Log a
// Favorite" control read it. Food names and kcal only – nothing from Apple Health. Compiled into
// the app, the watch app and both widget extensions: nothing here touches the store.

extension WidgetBridge {
    nonisolated(unsafe) private static var lastQuickLog: QuickLogList?

    private static var quickLogFile: SnapshotFile<QuickLogList>? {
        folder.map { SnapshotFile<QuickLogList>(folder: $0, name: QuickLogList.fileName) }
    }

    /// The list as last written; nil before the app wrote one (the widget then offers to open Nina).
    static func quickLogList() -> QuickLogList? {
        quickLogFile?.read()
    }

    /// Writes the list and reloads the Quick Log widget and the Log a Favorite control when its
    /// items changed.
    static func publishQuickLog(_ list: QuickLogList) {
        if lastQuickLog == nil { lastQuickLog = quickLogList() }
        guard !list.hasSameContent(as: lastQuickLog), let quickLogFile else { return }
        do {
            try quickLogFile.write(list)
            lastQuickLog = list
            #if os(iOS)
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.quickLog)
            ControlCenter.shared.reloadControls(ofKind: WidgetKinds.favoriteControl)
            #endif
        } catch {
            AppLog.warning("Quick Log list not written: \(error.localizedDescription)", category: "widgets")
        }
    }
}

#if os(iOS)
// MARK: - The controls' intents

/// The Daily Check control (Control Center, the Lock Screen, the Action button): one of the plan's
/// checks ticked or open again without opening Nina – the toast in the app says it came from
/// Control Center. A `SetValueIntent`: the control's toggle sets `value` to the new state.
struct NinaControlCheckIntent: SetValueIntent, LiveActivityIntent {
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

    @MainActor
    func perform() async throws -> some IntentResult {
        guard !checkID.isEmpty else { return .result() }
        await NinaWidgetActions.perform(.setCheck(id: checkID, done: value), source: .control)
        return .result()
    }
}

/// The Log a Favorite control: logs the picked favourite to the meal of the hour without opening
/// Nina (a food at the amount it was last eaten, a saved meal as saved).
struct NinaControlLogItemIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Log a Favorite"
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
        guard !item.isEmpty else { return .result() }
        await NinaWidgetActions.perform(.logItem(item: item, meal: meal, name: name, amount: amount, energy: energy), source: .control)
        return .result()
    }
}
#endif
