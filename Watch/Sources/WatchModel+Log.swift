import Foundation
import NinaCore

// MARK: - Round 7 watch logging (the Log page's meal and what's left after a log)
//
// The Log page logs to the meal of the hour unless one was picked – on the page, by Up next's "Log
// Lunch" or a link – in the last 45 minutes (NinaCore `MealChoice`); before round 7 a meal picked
// once stayed for hours. `logMeal` and `logMealPickedAt` (WatchModel) hold the last pick.

extension WatchModel {
    /// The meal the Log page logs to now. `suggested`: the meal of the hour, read when the page
    /// came up (`NinaStore.suggestedMeal`).
    func currentLogMeal(suggested: String, now: Date = Date()) -> String {
        MealChoice.current(picked: logMeal, pickedAt: logMealPickedAt, suggested: suggested, now: now,
                           known: settings.meals.map(\.id))
    }

    /// A meal picked by hand on the Log page: it holds for the next 45 minutes (on the model's
    /// clock, which the Log page reads it with: the demo's fixed time in CI shots).
    func pickLogMeal(_ id: String) {
        logMeal = id
        logMealPickedAt = clock()
    }

    /// Today's calories left (kcal): the target with the activity bonus, minus what's eaten.
    func energyLeftToday() -> Double {
        let day = today
        let eaten = store.entries(on: day).filter(\.isEaten).map(\.energy).reduce(0, +)
        let bonus = day == homeDay ? activityBonus : 0
        return settings.targets(for: day).energy + bonus - eaten
    }

    /// "710 left" or "120 over" for the Undo bar after a food is added ("Added Skyr · 180 kcal ·
    /// 710 left"): what the Today ring shows next.
    func leftNote() -> String {
        DayEffect(remaining: energyLeftToday(), adding: 0).text { Fmt.number($0) }
    }
}
