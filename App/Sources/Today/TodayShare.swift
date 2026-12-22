import Foundation
import NinaCore

// "Share Day…" (Today's ⋯ menu and the Mac toolbar) and "Copy Day as Text" (the Mac's Day menu):
// the day as plain text (NinaCore `DaySummaryText`) – each meal with its foods, the totals against
// the goal, water – for a message, a note or a coach. Made only from the diary, nothing from Apple
// Health.
extension AppModel {
    /// `day` as text; `entries` and `water` when the caller has them (Today's queries), else read.
    func daySummaryText(for day: DayKey, entries givenEntries: [LogEntry]? = nil, water givenWater: [WaterLog]? = nil) -> String {
        let entries = givenEntries ?? store.entries(on: day)
        let water = (givenWater ?? store.water(on: day)).map(\.amount).reduce(0, +)
        var slots = settings.meals
        for id in Set(entries.map(\.meal)) where !slots.contains(where: { $0.id == id }) {
            slots.append(settings.meal(id))
        }
        let meals: [DaySummaryText.Meal] = slots.map { (slot: MealSlot) -> DaySummaryText.Meal in
            let foods = entries.filter { $0.meal == slot.id }.map { (entry: LogEntry) -> DaySummaryText.Food in
                DaySummaryText.Food(name: entry.displayName, amount: entry.amountDescription, energy: entry.energy,
                                    isPlanned: entry.isPlanned, isSkipped: entry.entryStatus == .skipped)
            }
            return DaySummaryText.Meal(name: slot.name, emoji: slot.emoji, foods: foods)
        }
        let targets = settings.targets(for: day)
        let eaten = NutrientValues.sum(entries.filter(\.isEaten).map(\.values))
        let title = day.date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let input = DaySummaryText.Input(title: title, dayType: settings.todayCoachChip(for: day, today: today)?.title,
                                         meals: meals, eaten: eaten, targets: targets, water: water, waterGoal: targets.water)
        return DaySummaryText.make(input)
    }
}
