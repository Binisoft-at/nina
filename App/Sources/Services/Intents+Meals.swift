import AppIntents
import Foundation
import SwiftData
import BinisoftKit
import NinaCore
#if os(macOS)
import AppKit
#endif

// Round 7's intents: "Lunch eaten in Nina" (the planned meal eaten as planned), "Log Overnight
// Oats in Nina" (a saved meal), one food from Spotlight or a Shortcut, and "Get My Day" for your
// own Shortcuts. Like the others (Intents.swift) they write through the store with the app's
// rules; the running app adds its toast with Undo.

/// "Eaten as planned in Nina": today's planned food of the meal named in Shortcuts – or, without
/// one, the next planned meal Today offers to confirm (`NextUp`) – is marked eaten. "Lunch eaten in
/// Nina" is `ConfirmMealEatenIntent` (an App Shortcut phrase names a parameter that is always
/// there).
struct ConfirmPlannedMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Eaten as Planned"
    static let description: IntentDescription? = IntentDescription("Marks today's planned meal as eaten in Nina – the meal you name, else the next one still planned.")

    @Parameter(title: "Meal", description: "The meal that was eaten as planned – the next planned one when left out.")
    var meal: NinaMealSlotEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$meal) eaten as planned")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let answer = NinaPlannedMealConfirm.confirm(mealID: meal?.id)
        return .result(dialog: "\(answer)")
    }
}

/// "Lunch eaten in Nina" / "Mittagessen in Nina gegessen": that meal's planned food today is
/// marked eaten.
struct ConfirmMealEatenIntent: AppIntent {
    static let title: LocalizedStringResource = "Meal Eaten as Planned"
    static let description: IntentDescription? = IntentDescription("Marks today's planned food of a meal as eaten in Nina, e.g. lunch.")

    @Parameter(title: "Meal", requestValueDialog: "Which meal?")
    var meal: NinaMealSlotEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$meal) eaten as planned")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let answer = NinaPlannedMealConfirm.confirm(mealID: meal.id)
        return .result(dialog: "\(answer)")
    }
}

/// Marks a meal's planned food of today eaten – the meal `mealID` names, else the next planned
/// meal Today offers to confirm – through the running app when there is one (its toast with
/// Undo). Returns what Siri says.
@MainActor
enum NinaPlannedMealConfirm {
    static func confirm(mealID: String?) -> String {
        let store = NinaIntentContext.store
        let settings = store.settings
        let today = settings.today()
        let entries: [LogEntry]
        let slot: MealSlot
        if let id = NinaIntentContext.knownMeal(mealID, settings: settings) {
            slot = settings.meal(id)
            entries = store.entries(on: today).filter { $0.isPlanned && $0.meal == id }
            guard !entries.isEmpty else {
                return "Nothing is planned for \(slot.name.lowercased()) today."
            }
        } else {
            let items = NextUp.items(store.nextUpInput(day: today))
            guard let next = items.first(where: { item in
                if case .confirmPlanned = item.kind { return true }
                return false
            }), case .confirmPlanned(let id, let nextMeal) = next.kind else {
                return "Nothing planned is waiting to be eaten right now."
            }
            slot = settings.meal(nextMeal)
            entries = store.plannedEntries(nextUpID: id, on: today)
            guard !entries.isEmpty else {
                return "Nothing planned is waiting to be eaten right now."
            }
        }
        let energy = entries.map(\.energy).reduce(0, +)
        if let app = NinaIntentContext.app {
            app.confirm(entries, name: slot.name)
        } else {
            store.confirm(entries)
        }
        NinaIntentContext.refreshWidgets(store)
        let names = entries.map(\.displayName)
        let what = names.count <= 3 ? names.joined(separator: ", ") : "\(names.count) foods"
        return "\(slot.name) eaten as planned: \(what) – \(NinaIntentContext.kcal(energy))."
    }
}

/// "Log Overnight Oats in Nina": a saved meal to today – eaten as planned when it is planned
/// there already, never twice.
struct LogSavedMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Saved Meal"
    static let description: IntentDescription? = IntentDescription("Logs one of your saved meals in Nina to today – to the meal you name, else the meal of the hour.")

    @Parameter(title: "Saved Meal", requestValueDialog: "Which saved meal?")
    var savedMeal: NinaSavedMealEntity

    @Parameter(title: "Servings", description: "How many times the meal – 1 when left out.")
    var servings: Double?

    @Parameter(title: "Meal", description: "The meal to log to – the meal of the hour when left out.")
    var meal: NinaMealSlotEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$savedMeal)") {
            \.$servings
            \.$meal
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = NinaIntentContext.store
        let settings = store.settings
        guard let id = UUID(uuidString: savedMeal.id), let recipe = store.recipe(id), recipe.deletedAt == nil,
              recipe.recipeKind == .meal else {
            return .result(dialog: "\u{201C}\(savedMeal.name)\u{201D} isn't one of your saved meals any more.")
        }
        let count = servings ?? 1
        guard count.isFinite, count > 0, count <= 20 else {
            return .result(dialog: "That's not a number of servings Nina can log – anything from 0.1 to 20 works.")
        }
        let today = settings.today()
        let slot = NinaIntentContext.knownMeal(meal?.id, settings: settings) ?? store.suggestedMeal().id
        let name = settings.meal(slot).name.lowercased()
        NinaSiriTips.close(.savedMeal) // Siri was used for it: no tip any more
        guard let done = NinaSavedMealLog.log(recipe, servings: count, day: today, meal: slot) else {
            return .result(dialog: "\u{201C}\(savedMeal.name)\u{201D} couldn't be logged.")
        }
        if done.planned {
            return .result(dialog: "\(recipe.displayName) eaten as planned for \(name) – \(NinaIntentContext.kcal(done.energy)).")
        }
        return .result(dialog: "Logged \(recipe.displayName) to \(name) – \(NinaIntentContext.kcal(done.energy)).")
    }
}

/// A saved meal logged from Siri or Shortcuts: eaten as planned when it is planned there already
/// (never twice); through the running app when there is one (its toast with Undo).
@MainActor
enum NinaSavedMealLog {
    /// Nil when nothing was logged.
    static func log(_ recipe: Recipe, servings: Double, day: DayKey, meal: String) -> (energy: Double, planned: Bool)? {
        let store = NinaIntentContext.store
        let record = recipe.record
        let planned = !store.plannedCopy(of: recipe.uuid, on: day, meal: meal).isEmpty
        if servings == 1, let app = NinaIntentContext.app {
            // One serving: as a tap on the meal (AppModel.logRecipe – planned there: eaten as planned).
            app.logRecipe(recipe, day: day, meal: meal, status: .eaten)
            NinaIntentContext.refreshWidgets(store)
            return (record.nutrients.energy, planned)
        }
        if let eaten = store.eatPlannedMeal(record, servings: servings, day: day, meal: meal, source: "shortcut") {
            NinaIntentContext.refreshWidgets(store)
            return (eaten.energy, true)
        }
        guard let entries = store.logSavedMeal(record, servings: servings, day: day, meal: meal, source: "shortcut") else { return nil }
        NinaIntentContext.refreshWidgets(store)
        return (entries.map(\.energy).reduce(0, +), false)
    }
}

/// One food (or saved meal) from Nina's library to today – Shortcuts, and the food picked in
/// Spotlight. Its usual amount unless one is given.
struct LogFoodItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Food"
    static let description: IntentDescription? = IntentDescription("Logs one food or saved meal from Nina to today – its usual amount unless you give one.")

    @Parameter(title: "Food", requestValueDialog: "Which food?")
    var food: NinaFoodEntity

    @Parameter(title: "Amount", description: "In the food's unit – grams, milliliters or servings. Its usual amount when left out.")
    var amount: Double?

    @Parameter(title: "Meal", description: "The meal to log to – the meal of the hour when left out.")
    var meal: NinaMealSlotEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$food)") {
            \.$amount
            \.$meal
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let store = NinaIntentContext.store
        let settings = store.settings
        let library = await NinaIntentContext.readyLibrary(store: store, language: settings.language)
        guard let record = library.record(FoodRef(food.id)) else {
            return .result(dialog: "\u{201C}\(food.name)\u{201D} isn't in Nina any more.", view: NinaIntentSnippet(snapshot: store.todaySnapshot()))
        }
        let today = settings.today()
        let slot = NinaIntentContext.knownMeal(meal?.id, settings: settings) ?? store.suggestedMeal().id
        let total = amount ?? (SpotlightFoods.isSavedMeal(record) ? 1 : record.defaultAmount)
        guard total.isFinite, total > 0, total <= 100_000 else {
            return .result(dialog: "That's not an amount Nina can log.", view: NinaIntentSnippet(snapshot: store.todaySnapshot()))
        }
        let name = record.displayName(settings.language)
        let energy: Double
        if SpotlightFoods.isSavedMeal(record), let id = record.recordID, let recipe = store.recipe(id) {
            guard let done = NinaSavedMealLog.log(recipe, servings: total, day: today, meal: slot) else {
                return .result(dialog: "\u{201C}\(food.name)\u{201D} couldn't be logged.", view: NinaIntentSnippet(snapshot: store.todaySnapshot()))
            }
            energy = done.energy
        } else {
            let text = AmountText(quantity: total, unitLabel: record.unit.symbol, unitAmount: 1, baseUnit: record.unit)
            if let app = NinaIntentContext.app {
                // The running app logs it: its toast with Undo.
                energy = app.log(record, amount: text, day: today, meal: slot, source: "shortcut")?.energy
                    ?? record.nutrients(forAmount: total).energy
            } else {
                energy = store.log(record, amount: text, day: today, meal: slot, status: store.logStatus(on: today), source: "shortcut",
                                   language: settings.language).energy
            }
            NinaIntentContext.refreshWidgets(store)
        }
        let mealName = settings.meal(slot).name
        let view = NinaIntentSnippet(snapshot: store.todaySnapshot(), title: "\(mealName) · \(NinaIntentContext.kcal(energy))", rows: [name])
        return .result(dialog: "Logged \(name) to \(mealName.lowercased()) – \(NinaIntentContext.kcal(energy)).", view: view)
    }
}

/// A food in Spotlight or Shortcuts, opened in Nina: its page in the log sheet (a saved meal:
/// Adjust & Log), ready to log.
struct OpenFoodIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Food"
    static let description: IntentDescription? = IntentDescription("Opens a food or saved meal in Nina, ready to log.")

    @Parameter(title: "Food")
    var target: NinaFoodEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        NinaIntentOpen.open(.log(item: target.id, meal: nil))
        return .result()
    }
}

/// Opens a nina:// link in the app from an intent that brings Nina to the front.
@MainActor
enum NinaIntentOpen {
    static func open(_ link: NinaLink) {
        let text = link.string(scheme: AppInfo.urlScheme)
        #if os(iOS)
        // Before the app is ready the link waits (`NinaIntentRoute`, CoachWidgetFeed opens it).
        NinaIntentRoute.open(text)
        #else
        // The Mac: the link goes to Nina's own URL handler (the main window, brought forward).
        if let url = URL(string: text) { NSWorkspace.shared.open(url) }
        #endif
    }
}

// MARK: - Get My Day

/// A day of the diary for your own Shortcuts: kcal eaten, goal and left, the macros, water and
/// the meals ("Breakfast 420 · Lunch 640").
struct NinaDayEntity: TransientAppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Nina Day"

    @Property(title: "Date")
    var date: Date
    @Property(title: "Day Type")
    var dayType: String
    @Property(title: "Eaten (kcal)")
    var eaten: Int
    @Property(title: "Goal (kcal)")
    var goal: Int
    @Property(title: "Left (kcal)")
    var left: Int
    @Property(title: "Protein (g)")
    var protein: Double
    @Property(title: "Carbs (g)")
    var carbs: Double
    @Property(title: "Fat (g)")
    var fat: Double
    @Property(title: "Fiber (g)")
    var fiber: Double
    @Property(title: "Water (ml)")
    var water: Int
    @Property(title: "Meals")
    var meals: String

    init() {}

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(date.formatted(date: .abbreviated, time: .omitted))", subtitle: "\(eaten) of \(goal) kcal")
    }
}

/// "Get My Day" (Shortcuts): a day of the diary as values; Siri says it in one sentence.
struct GetDayIntent: AppIntent {
    static let title: LocalizedStringResource = "Get My Day"
    static let description: IntentDescription? = IntentDescription("Gives a day of your Nina diary – kcal eaten, goal and left, protein, carbs, fat, fiber, water and the meals – for your own Shortcuts.")

    @Parameter(title: "Date", description: "Today when left out.")
    var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Get my day on \(\.$date)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<NinaDayEntity> & ProvidesDialog {
        let store = NinaIntentContext.store
        let settings = store.settings
        let today = settings.today()
        let day = date.map { DayKey(date: $0, calendar: store.calendar) } ?? today
        let eatenEntries = store.entries(on: day).filter(\.isEaten)
        let sum: (Nutrient) -> Double = { nutrient in eatenEntries.map { $0.values.value(nutrient) }.reduce(0, +) }
        let energy = eatenEntries.map(\.energy).reduce(0, +)
        let goal = day == today ? store.todaySnapshot().energyGoal : settings.targets(for: day).energy
        let meals = settings.meals.map { slot in
            DayAnswer.Meal(name: slot.name, energy: eatenEntries.filter { $0.meal == slot.id }.map(\.energy).reduce(0, +))
        }
        var entity = NinaDayEntity()
        entity.date = day.date(calendar: store.calendar)
        entity.dayType = settings.dayType(for: day)?.name ?? ""
        entity.eaten = Int(energy.rounded())
        entity.goal = Int(goal.rounded())
        entity.left = Int((goal - energy).rounded())
        entity.protein = sum(.protein)
        entity.carbs = sum(.carbs)
        entity.fat = sum(.fat)
        entity.fiber = sum(.fiber)
        entity.water = Int(store.water(on: day).map(\.amount).reduce(0, +).rounded())
        entity.meals = DayAnswer.mealsText(meals)
        let name = day == today ? "Today" : (day == today.adding(days: -1) ? "Yesterday" : Fmt.shortDay(day))
        let answer = DayAnswer.day(dayName: name, eaten: energy, goal: goal, meals: meals, protein: sum(.protein))
        return .result(value: entity, dialog: "\(answer)")
    }
}

// MARK: - Donations

/// Tells Siri what was just done in the app (water, a check, the day type, a saved meal), so it
/// can suggest it at the right time – on the Lock Screen, in Spotlight and in Shortcuts. Only for
/// the real diary (never the demo or the tour's practice page).
@MainActor
enum NinaDonations {
    static func water(_ milliliters: Double, app: AppModel) {
        guard allowed(app), WaterAmount.isValid(milliliters) else { return }
        NinaSiriTips.record(.water, app: app) // the Siri tip after a few times (SiriShortcutsView.swift)
        var intent = LogWaterIntent()
        intent.milliliters = Int(milliliters.rounded())
        donate(intent)
    }

    static func dayType(_ typeID: String?, app: AppModel) {
        guard allowed(app) else { return }
        var intent = SetDayTypeIntent()
        if let typeID, let type = app.settings.plan.dayType(id: typeID) {
            intent.dayType = NinaDayTypeEntity(id: type.id, name: type.name, detail: TodaySnapshot.emoji(of: type))
        } else {
            intent.dayType = NinaDayTypeEntity(id: NinaDayTypeEntity.scheduleID, name: "Back to Schedule", detail: "")
        }
        donate(intent)
    }

    static func check(_ checkID: String, app: AppModel) {
        guard allowed(app), let check = app.settings.plan.check(id: checkID) else { return }
        var intent = MarkCheckDoneIntent()
        intent.check = NinaCheckEntity(id: check.id, name: check.name, detail: check.emoji)
        donate(intent)
    }

    static func savedMeal(_ recipe: Recipe, app: AppModel) {
        guard allowed(app), recipe.recipeKind == .meal else { return }
        NinaSiriTips.record(.savedMeal, app: app)
        var intent = LogSavedMealIntent()
        intent.savedMeal = NinaSavedMealEntity(id: recipe.uuid.uuidString, name: recipe.displayName,
                                               detail: NinaIntentContext.kcal(recipe.record.nutrients.energy))
        donate(intent)
    }

    private static func allowed(_ app: AppModel) -> Bool {
        !app.isSandbox && !app.launch.isDemo && !app.store.isInMemory
    }

    private static func donate<Intent: AppIntent>(_ intent: Intent) {
        Task {
            _ = try? await IntentDonationManager.shared.donate(intent: intent)
        }
    }
}
