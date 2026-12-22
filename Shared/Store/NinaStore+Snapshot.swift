import Foundation
import SwiftData
import NinaCore

// What the widgets need to act and to stay right between the app's writes (round 7): the meals
// (so the widget knows the meal of the hour at any moment), which have something logged, each
// meal's eaten and planned kcal with its usual (the large widget), and what one tap on the next
// thing acts on. Worked out from what `todaySnapshot` fetched already – no fetch of its own.
// Compiled into the app and the watch (not the widget extensions: they have no store).

extension NinaStore {
    /// Fills round 7's widget fields of `snapshot` from the day's live `entries`, the usual of
    /// the empty meals (`usual`, as `todaySnapshot` read it) and NextUp's `input`.
    func addWidgetDay(to snapshot: inout TodaySnapshot, entries: [LogEntry], settings: NinaSettings,
                      usual: [String: [NextUp.Usual]], input: NextUp.Input) {
        let live = entries.filter { $0.deletedAt == nil }
        snapshot.mealSlots = settings.meals
        snapshot.loggedMeals = Array(Set(live.filter { !$0.isPlanned }.map(\.meal))).sorted()
        snapshot.meals = settings.meals.map { (slot: MealSlot) -> TodaySnapshot.MealLine in
            let here = live.filter { $0.meal == slot.id }
            let isLogged = here.contains { !$0.isPlanned }
            let eaten = here.filter(\.isEaten).map(\.energy).reduce(0, +)
            let planned = here.filter(\.isPlanned).map(\.energy).reduce(0, +)
            let quick = here.isEmpty ? usual[slot.id]?.first.map { TodaySnapshot.QuickItem($0, meal: slot.id) } : nil
            return TodaySnapshot.MealLine(id: slot.id, eaten: eaten, planned: planned, isLogged: isLogged, usual: quick)
        }
        guard var next = snapshot.next else { return }
        switch next.kind {
        case "confirmPlanned":
            let planned = input.planned.first { $0.id == next.target }
            next.energy = planned?.energy
            next.name = planned.map { $0.name.isEmpty ? settings.meal($0.meal).name : $0.name }
        case "logUsual":
            let known = snapshot
            let quick = next.target.flatMap { (target: String) -> TodaySnapshot.QuickItem? in known.quickItem(target) }
            let usual = next.meal.flatMap { input.usual[$0] }
            next.energy = usual?.energy ?? quick?.energy
            next.name = usual?.name ?? quick?.name
        default:
            return
        }
        snapshot.next = next
    }
}
