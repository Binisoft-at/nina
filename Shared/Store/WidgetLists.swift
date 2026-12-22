import Foundation
import BinisoftKitCore
import NinaCore
#if os(iOS)
import WidgetKit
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
