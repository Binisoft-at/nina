import Foundation
import SwiftData
import NinaCore

/// The nutrition score (round 10, NinaCore `NutritionScoreGlue`) from the store: the diary read like
/// the markers' (`NutritionRead`, off the main thread for saved stores), the plan's view of each day
/// (`nutritionDays`), and the person's context. Only Nina's own data – never Apple Health. Today is
/// never served from a `kept()` cache: its score changes with the clock.
///
/// Used by the score's screens (Today's Your day card, the detail sheet, Insights) and by the
/// deliveries (Hera's `score.json`, Thalia's `nutrition_score`), so every place shows the same number.
extension NinaStore {
    /// Who and what the score is for: today on the diary clock, the plan, the meal order, goals,
    /// sex for the whole-grain line, sex and age for the vitamins' and minerals' references (as the
    /// markers read them), and own foods tagged whole grain.
    func nutritionScoreContext(settings: NinaSettings? = nil, now: Date = Date()) -> NutritionScoreGlue.Context {
        let settings = settings ?? self.settings
        let profile = profile()
        let sex = Sex(rawValue: profile?.sex ?? "") ?? .unspecified
        let birthYear = profile?.birthYear ?? 0
        let age = birthYear > 0 ? GoalCalculator.age(birthYear: birthYear, now: now, calendar: calendar) : nil
        let wholeGrain = Set(foods().filter { NutritionFoodGroups.isWholeGrainTag($0.tagList) }.map { FoodRef.food($0.uuid) })
        return NutritionScoreGlue.Context(today: settings.today(now: now, calendar: calendar), plan: settings.plan,
                                          mealSlots: settings.meals.map(\.id),
                                          hasGoals: profile != nil || settings.plan.isSetUp, sex: sex, age: age,
                                          wholeGrainFoods: wholeGrain, calendar: calendar)
    }

    /// The scores of every day from `first` through `last` (the food groups read the 7 days before
    /// `first` as well). `raw` must cover `NutritionScoreGlue.readStart(for: first)` through `last`
    /// – see `NutritionScoreRead`.
    func nutritionScores(_ raw: NutritionRead.Raw, from first: DayKey, through last: DayKey,
                         settings: NinaSettings? = nil, now: Date = Date()) -> [DayKey: NutritionScore] {
        guard first <= last else { return [:] }
        let settings = settings ?? self.settings
        let start = NutritionScoreGlue.readStart(for: first, calendar: calendar)
        let days = nutritionDays(raw, from: start, through: last, settings: settings)
        let context = nutritionScoreContext(settings: settings, now: now)
        return NutritionScoreGlue.scores(days: days, entries: raw.entries, context: context, from: first, through: last)
    }
}

/// Reading the diary for scores: the same rule as the markers – a saved store off the main thread
/// in a context of its own, an in-memory store (the demo, the tour's practice page) on the main
/// context, where its data lives.
enum NutritionScoreRead {
    /// The diary a range of scores needs.
    @MainActor
    static func raw(container: ModelContainer, inMemory: Bool, from first: DayKey, through last: DayKey,
                    calendar: Calendar = .current) async -> NutritionRead.Raw {
        let start = NutritionScoreGlue.readStart(for: first, calendar: calendar)
        if inMemory {
            return NutritionRead.raw(context: container.mainContext, from: start, through: last)
        }
        return await NutritionRead.raw(container: container, from: start, through: last)
    }

    /// The scores from `first` through `last`, read and worked out in one go.
    @MainActor
    static func scores(store: NinaStore, container: ModelContainer, inMemory: Bool, from first: DayKey,
                       through last: DayKey, settings: NinaSettings? = nil) async -> [DayKey: NutritionScore] {
        let raw = await raw(container: container, inMemory: inMemory, from: first, through: last, calendar: store.calendar)
        return store.nutritionScores(raw, from: first, through: last, settings: settings)
    }

    /// One day's score.
    @MainActor
    static func score(for day: DayKey, store: NinaStore, container: ModelContainer, inMemory: Bool,
                      settings: NinaSettings? = nil) async -> NutritionScore? {
        await scores(store: store, container: container, inMemory: inMemory, from: day, through: day, settings: settings)[day]
    }
}
