import Foundation
import SwiftData
import NinaCore

// The day's next thing (NinaCore `NextUp`) from the store: the meals logged and planned, the
// usual of a meal, water – gathered cheaply so Today, the watch and the widget snapshot can all
// ask. Compiled into the app and the watch (not the widget extensions: they have no store), so
// Foundation and SwiftData only.

/// The coach's part of NextUp's input, which the caller knows from its coach data (`CoachContext`
/// on the iPhone, `WatchModel+Coach` on the watch): left out, none of it shows.
struct NextUpCoach: Equatable {
    /// The plan's morning weigh-in is due.
    var weighInDue = false
    /// Daily checks still open today.
    var openChecks = 0
    /// The day type a found workout suggests ("Gym"), while it waits for an answer.
    var dayTypeSuggestion: String?
}

extension NinaStore {
    // MARK: Next up

    /// The day's next thing at `now` (`NextUp.first`): one fetch of the day's entries and one of
    /// its water unless the caller has them, one of the usual's window for the meals that need it.
    /// `energy` writes kcal (the app passes `Fmt.energy`).
    func nextUp(day: DayKey, now: Date = Date(), settings: NinaSettings? = nil, coach: NextUpCoach = NextUpCoach(),
                energy: (Double) -> String = NextUp.kcal) -> NextUp.Item {
        NextUp.first(nextUpInput(day: day, now: now, settings: settings, coach: coach), energy: energy)
    }

    /// NextUp's input for `day` at `now`. `entries` and `water`: the day's live entries and its
    /// water when the caller fetched them already (the widget snapshot did); `usual`: the usual
    /// meals when the caller has them (Today's suggestions) – else read here for the meals that
    /// need one (today: the meal of the hour; a day ahead: each meal with nothing there yet).
    func nextUpInput(day: DayKey, now: Date = Date(), settings givenSettings: NinaSettings? = nil,
                     entries givenEntries: [LogEntry]? = nil, water givenWater: Double? = nil,
                     usual givenUsual: [String: NextUp.Usual]? = nil, coach: NextUpCoach = NextUpCoach()) -> NextUp.Input {
        let settings = givenSettings ?? self.settings
        let today = settings.today(now: now, calendar: calendar)
        let entries = (givenEntries ?? self.entries(on: day)).filter { $0.deletedAt == nil }
        let water = givenWater ?? self.water(on: day).map(\.amount).reduce(0, +)
        let minutes = ClockTime.minutes(of: now, calendar: calendar)
        let logged = Array(Set(entries.filter { !$0.isPlanned }.map(\.meal))).sorted()
        let planned = nextUpPlanned(entries.filter(\.isPlanned))
        var input = NextUp.Input(day: day, today: today, minutes: minutes, dayStartHour: settings.dayStartHour,
                                 meals: settings.meals, logged: logged, planned: planned,
                                 dayTypeSuggestion: day == today ? coach.dayTypeSuggestion : nil,
                                 weighInDue: day == today && coach.weighInDue, openChecks: day == today ? coach.openChecks : 0,
                                 water: water, waterGoal: settings.targets(for: day, calendar: calendar).water,
                                 waterGlass: settings.waterGlass)
        if let givenUsual {
            input.usual = givenUsual
        } else {
            let wanted = nextUpUsualMeals(input)
            input.usual = usualMeals(wanted, before: min(day, today), limit: 1).compactMapValues { $0.first }
        }
        return input
    }

    /// The meals whose usual the answer can show: today the meal of the hour (when nothing is
    /// there yet), a day ahead each meal with nothing there yet, a past day none.
    private func nextUpUsualMeals(_ input: NextUp.Input) -> [String] {
        let busy = Set(input.logged + input.planned.map(\.meal))
        if input.day > input.today { return input.meals.map(\.id).filter { !busy.contains($0) } }
        guard input.day == input.today else { return [] }
        let hour = MealSlot.suggested(atMinutes: input.minutes, in: input.meals, logged: input.logged).id
        return busy.contains(hour) ? [] : [hour]
    }

    /// Planned food as NextUp asks about it: the foods logged together (a saved meal, a routine's
    /// plan) as one, named after the saved meal; foods planned one by one at the same meal and time
    /// as one too ("Salmon, baked + 2 more"). Earliest first.
    private func nextUpPlanned(_ planned: [LogEntry]) -> [NextUp.Planned] {
        var groups: [String: [LogEntry]] = [:]
        var order: [String] = []
        for entry in planned.sorted(by: { $0.time < $1.time }) {
            let id = nextUpID(entry)
            if groups[id] == nil { order.append(id) }
            groups[id, default: []].append(entry)
        }
        return order.compactMap { (id: String) -> NextUp.Planned? in
            guard let entries = groups[id], let first = entries.first else { return nil }
            return NextUp.Planned(id: id, meal: first.meal, name: plannedName(entries),
                                  energy: entries.map(\.energy).reduce(0, +),
                                  minutes: ClockTime.minutes(of: first.time, calendar: calendar))
        }
    }

    /// A planned entry's NextUp id (`NextUp.Planned.groupedID`): its group's (foods logged
    /// together), else its meal and time's – the same for the answer and for the tap that eats it.
    private func nextUpID(_ entry: LogEntry) -> String {
        NextUp.Planned.groupedID(group: entry.groupID, meal: entry.meal,
                                 minutes: ClockTime.minutes(of: entry.time, calendar: calendar))
    }

    /// "Usual breakfast" (the saved meal), "Pasta", "Salmon, baked + 2 more" (`NextUp.Planned.groupName`).
    private func plannedName(_ entries: [LogEntry]) -> String {
        guard let first = entries.first else { return "" }
        if let ref = SavedMealUse.mealRef(groupID: first.groupID), let id = ref.uuid, let saved = recipe(id), saved.deletedAt == nil {
            return saved.displayName
        }
        let foods = entries.map { (entry: LogEntry) -> (name: String, energy: Double) in (entry.displayName, entry.energy) }
        return NextUp.Planned.groupName(foods)
    }

    /// The live planned entries of a NextUp item on `day` (`NextUp.Kind.confirmPlanned`'s id):
    /// what one tap eats (`eat`). An entry's own id still finds it (a widget tap from a build that
    /// asked about each food by itself, waiting for the app).
    func plannedEntries(nextUpID id: String, on day: DayKey) -> [LogEntry] {
        entries(on: day).filter { $0.isPlanned && (nextUpID($0) == id || $0.uuid.uuidString == id) }
    }

    // MARK: The usual of a meal

    /// The usual of each of `meals` (`MealSuggestions`: logged there on enough of the days before
    /// `day`), read from the diary itself – no food library: a saved meal by its record, a food by
    /// its latest entry at its usual amount (name, emoji, kcal). One fetch of the window, limited
    /// to those meals. Deleted saved meals and own foods, and hidden foods, are left out.
    func usualMeals(_ meals: [String], before day: DayKey, limit: Int = MealSuggestions.limit) -> [String: [NextUp.Usual]] {
        guard !meals.isEmpty, limit > 0 else { return [:] }
        let first = day.adding(days: -MealSuggestions.windowDays, calendar: calendar).rawValue
        let last = day.rawValue
        let eaten = EntryStatus.eaten.rawValue
        let wanted = meals
        let descriptor = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.day >= first && $0.day < last && $0.deletedAt == nil && $0.status == eaten && wanted.contains($0.meal) }
        )
        PerfTrace.countFetch()
        let entries: [LogEntry] = ((try? context.fetch(descriptor)) ?? []).filter { !$0.foodRef.isEmpty }
        let logged = entries.map { (entry: LogEntry) -> MealSuggestions.Logged in
            MealSuggestions.Logged(ref: entry.ref, groupID: entry.groupID, meal: entry.meal, day: entry.dayKey, time: entry.time,
                                   amount: entry.amount)
        }
        var recipes: [UUID: Recipe] = [:]
        var checked: [FoodRef: Bool] = [:]
        let available: (FoodRef) -> Bool = { (ref: FoodRef) -> Bool in
            if let known = checked[ref] { return known }
            let result: Bool
            switch ref.kind {
            case .recipe:
                if let id = ref.uuid, let saved = self.recipe(id), saved.deletedAt == nil, saved.recipeKind == .meal,
                   !(saved.items ?? []).isEmpty {
                    recipes[id] = saved
                    result = true
                } else {
                    result = false
                }
            case .food:
                result = ref.uuid.flatMap { self.food($0) }.map { $0.deletedAt == nil && !$0.isHidden } ?? false
            case .catalog:
                result = self.overlay(catalogID: ref.rawValue)?.isHidden != true
            case .none:
                result = false
            }
            checked[ref] = result
            return result
        }
        let found = MealSuggestions.byMeal(meals, today: day, logged: logged, limit: limit, calendar: calendar, isAvailable: available)
        var result: [String: [NextUp.Usual]] = [:]
        for (meal, suggestions) in found {
            let resolved = suggestions.compactMap { (suggestion: MealSuggestions.Suggestion) -> NextUp.Usual? in
                usual(suggestion, meal: meal, entries: entries, recipes: recipes)
            }
            if !resolved.isEmpty { result[meal] = resolved }
        }
        return result
    }

    /// A suggestion with its name, emoji and kcal: a saved meal from its record; a food from its
    /// latest entry at that meal with the usual amount (else its latest there, scaled).
    private func usual(_ suggestion: MealSuggestions.Suggestion, meal: String, entries: [LogEntry],
                       recipes: [UUID: Recipe]) -> NextUp.Usual? {
        if suggestion.isSavedMeal {
            guard let id = suggestion.ref.uuid, let saved = recipes[id] ?? recipe(id) else { return nil }
            return NextUp.Usual(item: suggestion.ref.rawValue, name: saved.displayName, emoji: saved.symbol,
                                energy: saved.totals.energy, isSavedMeal: true)
        }
        guard let amount = suggestion.amount else { return nil }
        let logs = entries.filter { $0.ref == suggestion.ref && $0.meal == meal && SavedMealUse.mealRef(groupID: $0.groupID) == nil }
            .sorted { $0.time > $1.time }
        guard let latest = logs.first(where: { $0.amount == amount }) ?? logs.first else { return nil }
        var energy = latest.energy
        if latest.amount != amount, latest.totalAmount > 0 {
            energy = latest.energy * amount.total / latest.totalAmount
        }
        return NextUp.Usual(item: suggestion.ref.rawValue, name: latest.displayName, emoji: latest.foodEmoji, energy: energy,
                            isSavedMeal: false, amount: amount.text)
    }
}
