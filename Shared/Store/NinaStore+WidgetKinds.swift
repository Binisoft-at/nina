import Foundation
import SwiftData
import NinaCore

// Round 7's widget kinds from the store: the Nutrient widget's nutrients and the Week widget's
// other days of the week (both in today's snapshot), and the Quick Log widget's list (its own
// file, `WidgetBridge.publishQuickLog`). Compiled into the app and the watch (not the widget
// extensions: they have no store).

extension NinaStore {
    /// Adds the Nutrient widget's nutrients (today's values with their goals, 0 = none) and – not
    /// on the watch, which has no Week widget (the Mac for the widget gallery) – the other days of
    /// today's week to `snapshot`.
    func addWidgetKinds(to snapshot: inout TodaySnapshot, progress: DayProgress, today: DayKey, settings: NinaSettings) {
        snapshot.nutrients = TodaySnapshot.widgetNutrients(
            value: { (nutrient: Nutrient) -> Double in progress.totals.eaten.value(nutrient) },
            goal: { (nutrient: Nutrient) -> Double? in progress.targets.target(for: nutrient) })
        #if !os(watchOS)
        snapshot.week = widgetWeek(around: today, settings: settings)
        #endif
    }

    /// Monday to Sunday of `today`'s week without today: eaten and planned kcal, the goal and the
    /// day type of each day. One fetch.
    func widgetWeek(around today: DayKey, settings: NinaSettings) -> [TodaySnapshot.WeekDay] {
        let start = today.startOfWeek(calendar: calendar)
        let end = start.adding(days: 6, calendar: calendar)
        var byDay: [String: [LogEntry]] = [:]
        for entry in entries(from: start, through: end) where entry.day != today.rawValue {
            byDay[entry.day, default: []].append(entry)
        }
        return (0..<7).compactMap { (offset: Int) -> TodaySnapshot.WeekDay? in
            let day = start.adding(days: offset, calendar: calendar)
            guard day != today else { return nil }
            let here = byDay[day.rawValue] ?? []
            let eaten = here.filter(\.isEaten)
            let type = settings.dayType(for: day, calendar: calendar)
            return TodaySnapshot.WeekDay(day: day, eaten: eaten.map(\.energy).reduce(0, +),
                                         planned: here.filter(\.isPlanned).map(\.energy).reduce(0, +),
                                         goal: settings.targets(for: day, calendar: calendar).energy, entries: eaten.count,
                                         dayTypeEmoji: type.map(TodaySnapshot.emoji(of:)), dayTypeName: type?.name)
        }
    }

    // MARK: Quick Log

    /// The Quick Log widget's list: the favourite foods and recipes, the saved meals (used last
    /// first) and the foods eaten most in the last four weeks – each with what one tap logs. A
    /// food not eaten in that time only opens Nina (the app logs a food at the amount it was last
    /// eaten). One fetch of the window, one of the foods and one of the recipes.
    func quickLogList(now: Date = Date()) -> QuickLogList {
        let settings = self.settings
        let language = settings.language
        let today = settings.today(now: now, calendar: calendar)
        let first = today.adding(days: -MealSuggestions.windowDays, calendar: calendar)
        let eaten = entries(from: first, through: today).filter { (entry: LogEntry) -> Bool in
            entry.isEaten && !entry.foodRef.isEmpty && SavedMealUse.mealRef(groupID: entry.groupID) == nil
        }
        let logged = eaten.map { (entry: LogEntry) -> QuickLogList.Logged in
            QuickLogList.Logged(ref: entry.foodRef, name: entry.displayName, emoji: entry.foodEmoji, energy: entry.energy,
                                amount: entry.amount.text, time: entry.time)
        }
        var latest: [String: QuickLogList.Logged] = [:]
        for item in logged where (latest[item.ref]?.time ?? .distantPast) < item.time {
            latest[item.ref] = item
        }
        let recipes = self.recipes()
        let favoriteFoods = foods().filter(\.isFavorite).map { (food: Food) -> QuickLogList.Item in
            let record = food.record
            return QuickLogList.food(ref: food.ref.rawValue, name: record.displayName(language),
                                     emoji: FoodEmoji.emoji(for: [record.name], category: record.category),
                                     latest: latest[food.ref.rawValue], source: .favorite)
        }
        let favoriteRecipes = recipes.filter(\.isFavorite).map { quickItem($0, source: .favorite) }
        let saved = recipes.filter { $0.recipeKind == .meal }
            .sorted { ($0.lastUsedAt ?? .distantPast) > ($1.lastUsedAt ?? .distantPast) }
            .map { quickItem($0, source: .savedMeal) }
        let recent = QuickLogList.mostLogged(logged.filter { !$0.ref.hasPrefix("recipe:") })
        return QuickLogList(favorites: favoriteRecipes + favoriteFoods, savedMeals: saved, recent: recent, updatedAt: now)
    }

    /// A recipe's tile: a saved meal logs as saved, a recipe one portion (as `logRecipe` does).
    private func quickItem(_ recipe: Recipe, source: QuickLogList.Source) -> QuickLogList.Item {
        let ref = FoodRef.recipe(recipe.uuid).rawValue
        if recipe.recipeKind == .meal {
            return QuickLogList.Item(id: ref, name: recipe.displayName, emoji: mealEmoji(recipe), energy: recipe.totals.energy,
                                     isSavedMeal: true, source: source, canLog: true)
        }
        let record = recipe.record
        let serving = record.servings.first
        let amount = AmountText(quantity: 1, unitLabel: serving?.label(settings.language) ?? BaseUnit.serving.symbol,
                                unitAmount: serving?.amount ?? 1, baseUnit: record.unit)
        let energy = record.nutrients(forAmount: amount.total).energy
        return QuickLogList.Item(id: ref, name: recipe.displayName, emoji: recipe.symbol, energy: energy, amount: amount.text,
                                 source: source, canLog: true)
    }

    /// A saved meal's emoji on its tile: its own, else its first food's (the badge the log sheet
    /// shows first, `SavedMealBadges.Badge(item:)`), and 🍱 only for a meal without foods.
    private func mealEmoji(_ recipe: Recipe) -> String {
        guard recipe.emoji.isEmpty, let first = recipe.sortedItems.first else { return recipe.symbol }
        let emoji = FoodEmoji.emoji(for: [first.name], category: first.foodCategory)
        return emoji.isEmpty ? recipe.symbol : emoji
    }
}
