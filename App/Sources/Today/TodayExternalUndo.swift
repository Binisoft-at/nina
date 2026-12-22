import Foundation
import NinaCore

// Undo for changes made outside the app (round 7, gap-out-of-app-undo): a widget's water or check
// button, a Control Center control, a notification's "Eaten" or Siri can't show a toast where they
// run. They record the change in the App Group (NinaCore `LastExternalAction`); the next time Nina
// comes to the front within 10 minutes, the usual toast shows – "Added from the widget: 250 ml
// water" – with Undo, also from Today's ⋯ afterwards (`undoable`). Read once, then the file is gone.
extension AppModel {
    /// Shows the toast for a change made outside the app in the last 10 minutes, once.
    func offerExternalUndo() {
        guard !isSandbox, !launch.isDemo, let folder = WidgetBridge.folder,
              let action = LastExternalAction.take(from: folder, now: Date()) else { return }
        Task { @MainActor [weak self] in
            // After the window is up: a toast during the app's opening animation goes unseen.
            try? await Task.sleep(for: .milliseconds(700))
            guard let self else { return }
            self.undoable(action.message, symbol: action.symbol) { [weak self] in
                self?.undoExternal(action)
            }
        }
    }

    /// Reverses what the action recorded: written records go (water, food, weigh-ins), a changed
    /// status, check or day type goes back to what it was.
    func undoExternal(_ action: LastExternalAction) {
        guard let day = action.dayKey else { return }
        let store = self.store
        let ids = Set(action.ids)
        switch action.kind {
        case .water:
            let logs = store.water(on: day).filter { ids.contains($0.uuid) }
            guard !logs.isEmpty else { return }
            let waterIDs = logs.map(\.uuid.uuidString)
            store.purge(logs)
            let health = self.health
            Task { await health.removeUndone(entryIDs: [], waterIDs: waterIDs) }
        case .logged:
            let entries = store.entries(on: day).filter { ids.contains($0.uuid) }
            guard !entries.isEmpty else { return }
            undoAdding(entries)()
        case .status:
            let entries = store.entries(on: day).filter { ids.contains($0.uuid) }
            guard !entries.isEmpty, let previous = EntryStatus(rawValue: action.previous) else { return }
            _ = store.mark(entries, previous)
        case .check:
            guard !action.target.isEmpty else { return }
            setCheck(action.target, on: day, state: CheckState(rawValue: action.previous), toast: false)
        case .dayType:
            setDayType(action.previous.isEmpty ? nil : action.previous, on: day, toast: false)
        case .weight:
            let weights = store.weights().filter { ids.contains($0.uuid) }
            guard !weights.isEmpty else { return }
            let items = weights.map(\.healthWeight)
            _ = store.trash(weights)
            let health = self.health
            Task { for item in items { _ = await health.deleteWeight(item) } }
        }
    }
}
