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
    ///
    /// Shared by Today and the bottom bar (round 7): kept per day, meal, data version and food
    /// library version (`TodayCaches`), so they are worked out once per change; the 28 days they
    /// count are fetched once per data version, and the saved meals among them in one fetch.
    func mealSuggestions(for meals: [String], on day: DayKey) -> [String: [TodayMealSuggestion]] {
        guard day == today, !meals.isEmpty else { return [:] }
        let version = dataVersion
        let libraryVersion = library.version
        var result: [String: [TodayMealSuggestion]] = [:]
        var missing: [String] = []
        for meal in meals {
            let key = TodayCaches.SuggestionKey(day: day, meal: meal, version: version, library: libraryVersion)
            if let cached = todayCaches.suggestions(key) {
                if !cached.isEmpty { result[meal] = cached }
            } else {
                missing.append(meal)
            }
        }
        guard !missing.isEmpty else { return result }
        let library = self.library
        let logged = suggestionInput(before: day)
        // Only saved meals with foods count as a saved meal; any other recipe (a dish logged as a
        // whole) is a food of the library, as before round 7.
        let recipes: [UUID: Recipe] = savedMeals(in: logged).filter { (pair: (key: UUID, value: Recipe)) -> Bool in
            pair.value.recipeKind == .meal && !(pair.value.items ?? []).isEmpty
        }
        let available: (FoodRef) -> Bool = { (ref: FoodRef) -> Bool in
            if ref.kind == .recipe, let id = ref.uuid, recipes[id] != nil { return true }
            return library.record(ref) != nil
        }
        let found = MealSuggestions.byMeal(missing, today: day, logged: logged, calendar: store.calendar, isAvailable: available)
        for meal in missing {
            let resolved: [TodayMealSuggestion] = (found[meal] ?? []).compactMap { (suggestion: MealSuggestions.Suggestion) -> TodayMealSuggestion? in
                let recipe: Recipe? = suggestion.ref.kind == .recipe ? suggestion.ref.uuid.flatMap { recipes[$0] } : nil
                return resolve(suggestion, recipe: recipe)
            }
            todayCaches.store(resolved, for: TodayCaches.SuggestionKey(day: day, meal: meal, version: version, library: libraryVersion))
            if !resolved.isEmpty { result[meal] = resolved }
        }
        return result
    }

    /// The saved meals the logged entries name (logged as a whole, or a food of one), in one fetch.
    private func savedMeals(in logged: [MealSuggestions.Logged]) -> [UUID: Recipe] {
        var wanted = Set<UUID>()
        for entry in logged {
            if entry.ref.kind == .recipe, let id = entry.ref.uuid { wanted.insert(id) }
            if let ref = SavedMealUse.mealRef(groupID: entry.groupID), let id = ref.uuid { wanted.insert(id) }
        }
        guard !wanted.isEmpty else { return [:] }
        let ids: [UUID] = Array(wanted)
        let descriptor = FetchDescriptor<Recipe>(predicate: #Predicate<Recipe> { ids.contains($0.uuid) && $0.deletedAt == nil })
        let found: [Recipe] = (try? container.mainContext.fetch(descriptor)) ?? []
        var result: [UUID: Recipe] = [:]
        for recipe in found { result[recipe.uuid] = recipe }
        return result
    }

    /// The eaten entries of the days before `day` within `MealSuggestions.windowDays` (fetched once
    /// per day and data version).
    private func suggestionInput(before day: DayKey) -> [MealSuggestions.Logged] {
        if let window = todayCaches.suggestionWindow, window.day == day, window.version == dataVersion { return window.logged }
        let first = day.adding(days: -MealSuggestions.windowDays, calendar: store.calendar).rawValue
        let last = day.rawValue
        let eaten = EntryStatus.eaten.rawValue
        let descriptor = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.day >= first && $0.day < last && $0.deletedAt == nil && $0.status == eaten && $0.foodRef != "" }
        )
        let entries: [LogEntry] = (try? container.mainContext.fetch(descriptor)) ?? []
        let logged = entries.map { (entry: LogEntry) -> MealSuggestions.Logged in
            MealSuggestions.Logged(ref: entry.ref, groupID: entry.groupID, meal: entry.meal, day: entry.dayKey, time: entry.time,
                                   amount: entry.amount)
        }
        todayCaches.suggestionWindow = (day: day, version: dataVersion, logged: logged)
        return logged
    }

    /// A suggestion with its title, detail and kcal: a saved meal's foods, or a food at its amount.
    private func resolve(_ suggestion: MealSuggestions.Suggestion, recipe: Recipe?) -> TodayMealSuggestion? {
        if suggestion.isSavedMeal {
            guard let recipe else { return nil }
            let energy = recipe.totals.energy
            let count = (recipe.items ?? []).count
            let foods = count == 1 ? "1 food" : "\(count) foods"
            return TodayMealSuggestion(id: suggestion.id, target: .savedMeal(recipe), title: recipe.displayName,
                                       detail: "\(Fmt.energy(energy)) · \(foods)", amountDetail: foods, emoji: recipe.symbol,
                                       category: .dishes, energy: energy)
        }
        guard let amount = suggestion.amount, let record = library.record(suggestion.ref) else { return nil }
        let energy = record.nutrients(forAmount: amount.total).energy
        return TodayMealSuggestion(id: suggestion.id, target: .food(record, amount), title: record.displayName(language),
                                   detail: "\(amount.text) · \(Fmt.energy(energy))", amountDetail: amount.text,
                                   emoji: record.emoji, category: record.category, energy: energy)
    }

    /// ⊕ on a suggestion: the saved meal (all its foods) or the food at its usual amount, with the
    /// Undo toast (a food still planned there is eaten as planned, `logOntoPlan`).
    func logSuggestion(_ suggestion: TodayMealSuggestion, day: DayKey, meal: String) {
        switch suggestion.target {
        case .savedMeal(let recipe):
            logRecipe(recipe, day: day, meal: meal)
        case .food(let record, let amount):
            logOntoPlan(record, amount: amount, day: day, meal: meal, source: "suggestion")
        }
    }

    // MARK: A food already planned there

    /// Return or ⊕ on a food – Log Food's field and its rows, Today's field, Search, a suggestion:
    /// a food still planned at that day and meal is eaten instead of logged a second time
    /// (`NinaStore.eatPlannedFood`, `PlannedMatch`) – as planned when no amount was named
    /// (`said` `.nothing`: the usual amount is no choice of the person's), else with `amount` – and
    /// Undo puts the plan back exactly (planned, its time, amount and values). Anything else –
    /// nothing of it planned there, a day ahead, a saved meal (which eats its own plan) – logs as
    /// `log(_:amount:…)` does, with its toast and Undo.
    @discardableResult
    func logOntoPlan(_ record: FoodRecord, amount: AmountText, said: PlannedMatch.Said = .nothing, day: DayKey, meal: String,
                     time: Date? = nil, status: EntryStatus? = nil, source: String = "search") -> LogEntry? {
        let chosen = status ?? defaultStatus(on: day)
        guard let eaten = store.eatPlannedFood(record, amount: amount, said: said, day: day, meal: meal, time: time,
                                               status: chosen) else {
            return log(record, amount: amount, day: day, meal: meal, time: time, status: status, source: source)
        }
        let entry = eaten.entry
        let change = eaten.change
        let message = PlannedMatch.toast(name: entry.displayName, outcome: eaten.outcome,
                                         amountText: Fmt.amount(entry.amount), energy: Fmt.energy(entry.energy))
        undoable(message, symbol: "checkmark.circle.fill") { [weak self] in
            self?.store.undo(change)
        }
        return entry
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
    /// (or `meal`), with the Undo toast (a food still planned there is eaten as planned, `logOntoPlan`).
    func logFromSearch(_ record: FoodRecord, meal: String? = nil) {
        let amount = record.initialAmount(language: language)
        logOntoPlan(record, amount: amount, day: today, meal: meal ?? suggestedMeal().id, source: "search")
    }

    /// Search's "Log “2 eggs and a toast”…": the log sheet on today with the text typed in, so
    /// quick add shows what it understood (words in it – "gestern Abend" – can still move the day).
    func logTyped(_ text: String) {
        openComposer(.elsewhere, text: text)
    }

    /// The meal to log to now: the meal of the hour, or a main meal whose time has passed with
    /// nothing logged yet today – a late breakfast goes to breakfast, not to Snacks. `now` nil:
    /// the app's clock (`AppModel.now`, the screenshots' fixed time in the demo).
    func suggestedMeal(now: Date? = nil) -> MealSlot {
        let now = now ?? self.now
        // The app's settings (not read again from the store each time).
        let day = settings.today(now: now, calendar: store.calendar)
        let logged = store.entries(on: day).filter { !$0.isPlanned }.map(\.meal)
        return MealSlot.suggested(atMinutes: ClockTime.minutes(of: now, calendar: store.calendar), in: settings.meals, logged: logged)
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
        undoable("\u{201C}\(name)\u{201D} is back to the built-in values\(also)", symbol: "arrow.uturn.backward.circle") { [weak self] in
            self?.store.undo(uses, saveNow: false)
            self?.store.restore(trashed)
            self?.refresh()
        }
    }
}
