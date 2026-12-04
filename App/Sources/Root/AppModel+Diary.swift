import SwiftUI
import NinaCore

// Logging every meal every day (NinaStore+Diary): the meal to log to now, and an own version of a
// built-in food put back to the built-in values.
extension AppModel {
    /// The meal to log to now: the meal of the hour, or a main meal whose time has passed with
    /// nothing logged yet today – a late breakfast goes to breakfast, not to Snacks.
    func suggestedMeal() -> MealSlot {
        store.suggestedMeal()
    }

    /// "Reset to Built-in Values": the own version of a built-in food goes to Recently Deleted, so
    /// the food is as Nina ships it again; Undo brings the own version back.
    func resetToBuiltIn(_ food: Food) {
        guard !food.catalogID.isEmpty, food.deletedAt == nil else { return }
        let name = food.name
        let trashed = store.trash([food])
        refresh()
        toasts.show("\u{201C}\(name)\u{201D} is back to the built-in values", symbol: "arrow.uturn.backward.circle") { [weak self] in
            self?.store.restore(trashed)
            self?.refresh()
        }
    }
}
