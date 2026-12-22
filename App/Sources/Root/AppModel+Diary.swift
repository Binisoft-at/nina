import SwiftUI
import SwiftData
import NinaCore

// Logging every meal every day (NinaStore+Diary): the meal to log to now, the usual meal in one
// tap (`MealSuggestions`) and an own version of a built-in food put back to the built-in values.
extension AppModel {
    // MARK: The usual meal in one tap (round 6)

    /// The one-tap suggestions of `meals` on `day`, resolved to what they log (today only; Today
    /// asks for its empty meals, the iPhone's bottom bar for the meal of the hour). Foods and saved
    /// meals that are gone are left out. Meal id → up to two suggestions.
    func mealSuggestions(for meals: [String], on day: DayKey) -> [String: [TodayMealSuggestion]] {
        guard day == today, !meals.isEmpty else { return [:] }
        let store = self.store
        let library = self.library
        var recipes: [FoodRef: Recipe] = [:]
        let available: (FoodRef) -> Bool = { (ref: FoodRef) -> Bool in
            if ref.kind == .recipe, let id = ref.uuid, let recipe = store.recipe(id), recipe.deletedAt == nil,
               recipe.recipeKind == .meal, !(recipe.items ?? []).isEmpty {
                recipes[ref] = recipe
                return true
            }
            return library.record(ref) != nil
        }
        let found = MealSuggestions.byMeal(meals, today: day, logged: suggestionInput(before: day), calendar: store.calendar,
                                           isAvailable: available)
        var result: [String: [TodayMealSuggestion]] = [:]
        for (meal, suggestions) in found {
            let resolved: [TodayMealSuggestion] = suggestions.compactMap { (suggestion: MealSuggestions.Suggestion) -> TodayMealSuggestion? in
                resolve(suggestion, recipe: recipes[suggestion.ref])
            }
            if !resolved.isEmpty { result[meal] = resolved }
        }
        return result
    }

    /// The eaten entries of the days before `day` within `MealSuggestions.windowDays`.
    private func suggestionInput(before day: DayKey) -> [MealSuggestions.Logged] {
        let first = day.adding(days: -MealSuggestions.windowDays, calendar: store.calendar).rawValue
        let last = day.rawValue
        let eaten = EntryStatus.eaten.rawValue
        let descriptor = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.day >= first && $0.day < last && $0.deletedAt == nil && $0.status == eaten && $0.foodRef != "" }
        )
        let entries: [LogEntry] = (try? container.mainContext.fetch(descriptor)) ?? []
        return entries.map { (entry: LogEntry) -> MealSuggestions.Logged in
            MealSuggestions.Logged(ref: entry.ref, groupID: entry.groupID, meal: entry.meal, day: entry.dayKey, time: entry.time,
                                   amount: entry.amount)
        }
    }

    /// A suggestion with its title, detail and kcal: a saved meal's foods, or a food at its amount.
    private func resolve(_ suggestion: MealSuggestions.Suggestion, recipe: Recipe?) -> TodayMealSuggestion? {
        if suggestion.isSavedMeal {
            guard let recipe else { return nil }
            let energy = recipe.totals.energy
            let count = (recipe.items ?? []).count
            let foods = count == 1 ? "1 food" : "\(count) foods"
            return TodayMealSuggestion(id: suggestion.id, target: .savedMeal(recipe), title: recipe.displayName,
                                       detail: "\(Fmt.energy(energy)) · \(foods)", emoji: recipe.symbol, category: .dishes,
                                       energy: energy)
        }
        guard let amount = suggestion.amount, let record = library.record(suggestion.ref) else { return nil }
        let energy = record.nutrients(forAmount: amount.total).energy
        return TodayMealSuggestion(id: suggestion.id, target: .food(record, amount), title: record.displayName(language),
                                   detail: "\(amount.text) · \(Fmt.energy(energy))", emoji: record.emoji,
                                   category: record.category, energy: energy)
    }

    /// ⊕ on a suggestion: the saved meal (all its foods) or the food at its usual amount, with the
    /// Undo toast.
    func logSuggestion(_ suggestion: TodayMealSuggestion, day: DayKey, meal: String) {
        switch suggestion.target {
        case .savedMeal(let recipe):
            logRecipe(recipe, day: day, meal: meal)
        case .food(let record, let amount):
            log(record, amount: amount, day: day, meal: meal, source: "suggestion")
        }
    }

    /// A tap on a suggestion's row: Adjust & Log for a saved meal, the log sheet's Portion page for
    /// a food (other amounts).
    func adjustSuggestion(_ suggestion: TodayMealSuggestion, day: DayKey, meal: String) {
        switch suggestion.target {
        case .savedMeal(let recipe):
            adjustAndLog(recipe, day: day, meal: meal)
        case .food(let record, _):
            openPortion(record, day: day, meal: meal)
        }
    }

    /// The log sheet on `meal`, straight on the food's Portion page (FoodSearchView picks
    /// `demoPortion` up once when it opens – the same way as the `portion` screenshot).
    func openPortion(_ record: FoodRecord, day: DayKey, meal: String) {
        demoPortion = record
        present(.addFood(day: day, meal: meal))
    }

    // MARK: From Search (round 7)

    /// A diary entry found in Search: its day on Today, the entry tinted for a moment
    /// (`highlightedEntry`, read by `.diaryHighlight(_:)` on the day's rows).
    func showEntry(_ entry: LogEntry) {
        let id = entry.uuid
        show(day: entry.dayKey)
        highlightedEntry = id
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(2400))
            if self?.highlightedEntry == id { self?.highlightedEntry = nil }
        }
    }

    /// A food logged straight from Search: its usual amount, today, to the meal of the hour
    /// (or `meal`), with the Undo toast.
    func logFromSearch(_ record: FoodRecord, meal: String? = nil) {
        let amount = record.initialAmount(language: language)
        log(record, amount: amount, day: today, meal: meal ?? suggestedMeal().id, source: "search")
    }

    /// Search's "Log “2 eggs and a toast”…": the log sheet on today with the text typed in, so
    /// quick add shows what it understood.
    func logTyped(_ text: String) {
        pendingSearchText = text
        present(.addFood(day: today, meal: nil))
    }

    /// The meal to log to now: the meal of the hour, or a main meal whose time has passed with
    /// nothing logged yet today – a late breakfast goes to breakfast, not to Snacks.
    func suggestedMeal() -> MealSlot {
        store.suggestedMeal()
    }

    /// "Reset to Built-in Values": the own version of a built-in food goes to Recently Deleted, so
    /// the food is as Nina ships it again, and the saved meals and recipes that use it get the
    /// built-in values back too (`FoodUses`, as a corrected food reaches them); Undo brings both back.
    func resetToBuiltIn(_ food: Food) {
        guard !food.catalogID.isEmpty, food.deletedAt == nil else { return }
        let name = food.name
        let builtIn = library.catalog[FoodRef(food.catalogID)]
        let trashed = store.trash([food])
        let uses = builtIn.map { store.updateUses(records: [$0]) } ?? FoodUseUpdate()
        refresh()
        let also = uses.text.map { " · \($0)" } ?? ""
        toasts.show("\u{201C}\(name)\u{201D} is back to the built-in values\(also)", symbol: "arrow.uturn.backward.circle") { [weak self] in
            self?.store.undo(uses, saveNow: false)
            self?.store.restore(trashed)
            self?.refresh()
        }
    }
}
