import Foundation

/// The one-tap suggestions of an empty meal on Today ("Usual breakfast · 456 kcal ⊕") and of the
/// meal of the hour in the iPhone's bottom bar: the saved meals and foods logged at that meal on
/// at least `minimumDays` of the last `windowDays` days (today left out). Saved meals lead, then
/// single foods, the most often logged there first (then the latest); at most `limit`.
///
/// - A saved meal counts once per day it was eaten there, from the group id its foods share
///   (`SavedMealUse.mealRef(groupID:)`); the foods of such a log count for the meal, never on
///   their own, so "Oats" doesn't show up next to "Usual breakfast".
/// - A food's amount is the one logged there most often; on a tie the latest one.
/// - Quick entries (no food reference) never count.
///
/// Nothing is stored: the diary is the input, and "Not Today" is a device-only setting (`Hidden`).
public enum MealSuggestions {
    /// How far back the diary counts (days before today).
    public static let windowDays = 28
    /// Days at the meal it takes: "three times" makes a habit, once or twice doesn't.
    public static let minimumDays = 3
    /// Suggestions per meal.
    public static let limit = 2

    /// One eaten diary entry (planned and skipped ones don't count – leave them out).
    public struct Logged: Equatable, Sendable {
        public var ref: FoodRef
        /// The id the entries logged in one go share ("recipe:<meal uuid>#<uuid>" for a saved meal).
        public var groupID: String
        public var meal: String
        public var day: DayKey
        public var time: Date
        /// How it was entered (2 × slice, 150 g).
        public var amount: AmountText

        public init(ref: FoodRef, groupID: String = "", meal: String, day: DayKey, time: Date, amount: AmountText) {
            self.ref = ref
            self.groupID = groupID
            self.meal = meal
            self.day = day
            self.time = time
            self.amount = amount
        }
    }

    /// What a suggestion logs.
    public enum Kind: Equatable, Sendable {
        /// A saved meal: all its foods at their saved amounts (Adjust & Log for other amounts).
        case savedMeal
        /// A food at its usual amount there.
        case food(AmountText)
    }

    /// One suggestion row.
    public struct Suggestion: Equatable, Sendable, Identifiable {
        /// The saved meal ("recipe:<uuid>") or the food.
        public var ref: FoodRef
        public var kind: Kind
        /// Days at this meal within the window.
        public var days: Int
        /// The latest log at this meal.
        public var lastUsed: Date

        public init(ref: FoodRef, kind: Kind, days: Int, lastUsed: Date) {
            self.ref = ref
            self.kind = kind
            self.days = days
            self.lastUsed = lastUsed
        }

        public var id: String { ref.rawValue }

        public var isSavedMeal: Bool { kind == .savedMeal }

        /// The food's usual amount; nil for a saved meal.
        public var amount: AmountText? {
            if case .food(let amount) = kind { return amount }
            return nil
        }
    }

    /// The suggestions for `meal` on `today`, from the eaten entries of the days before it.
    /// `isAvailable` leaves out foods and saved meals the library no longer has (deleted, hidden).
    public static func suggestions(for meal: String, today: DayKey, logged: [Logged], limit: Int = MealSuggestions.limit,
                                   calendar: Calendar = .current,
                                   isAvailable: (FoodRef) -> Bool = { _ in true }) -> [Suggestion] {
        guard limit > 0, !meal.isEmpty else { return [] }
        let first = today.adding(days: -windowDays, calendar: calendar)
        var meals: [FoodRef: Tally] = [:]
        var foods: [FoodRef: Tally] = [:]
        for entry in logged where entry.meal == meal && entry.day >= first && entry.day < today {
            if let savedMeal = SavedMealUse.mealRef(groupID: entry.groupID) {
                meals[savedMeal, default: Tally()].add(entry, amount: nil)
            } else if !entry.ref.isEmpty {
                foods[entry.ref, default: Tally()].add(entry, amount: entry.amount)
            }
        }
        let leading: [Suggestion] = ranked(meals, isAvailable: isAvailable) { _ in .savedMeal }
        let single: [Suggestion] = ranked(foods, isAvailable: isAvailable) { (tally: Tally) -> Kind in
            .food(tally.usualAmount ?? AmountText(quantity: 1, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving))
        }
        return Array((leading + single).prefix(limit))
    }

    /// The suggestions of several meals at once (Today's empty meals): meal id → suggestions;
    /// meals without any are left out.
    public static func byMeal(_ meals: [String], today: DayKey, logged: [Logged], limit: Int = MealSuggestions.limit,
                              calendar: Calendar = .current,
                              isAvailable: (FoodRef) -> Bool = { _ in true }) -> [String: [Suggestion]] {
        var result: [String: [Suggestion]] = [:]
        for meal in meals {
            let found = suggestions(for: meal, today: today, logged: logged, limit: limit, calendar: calendar,
                                    isAvailable: isAvailable)
            if !found.isEmpty { result[meal] = found }
        }
        return result
    }

    // MARK: Counting

    /// One candidate's days at the meal, its latest log and the amounts it was logged with.
    struct Tally {
        var days = Set<DayKey>()
        var lastUsed = Date.distantPast
        /// Each amount with how often it was logged and when last (in the order first seen).
        var amounts: [(amount: AmountText, count: Int, last: Date)] = []

        mutating func add(_ entry: Logged, amount: AmountText?) {
            days.insert(entry.day)
            lastUsed = max(lastUsed, entry.time)
            guard let amount else { return }
            if let index = amounts.firstIndex(where: { $0.amount == amount }) {
                amounts[index].count += 1
                amounts[index].last = max(amounts[index].last, entry.time)
            } else {
                amounts.append((amount: amount, count: 1, last: entry.time))
            }
        }

        /// The amount logged most often; on a tie the one logged last.
        var usualAmount: AmountText? {
            amounts.max { left, right in
                left.count != right.count ? left.count < right.count : left.last < right.last
            }?.amount
        }
    }

    /// The candidates with enough days, the most days first, then the latest, then by reference.
    private static func ranked(_ tallies: [FoodRef: Tally], isAvailable: (FoodRef) -> Bool,
                               kind: (Tally) -> Kind) -> [Suggestion] {
        let kept: [(key: FoodRef, value: Tally)] = tallies.filter { $0.value.days.count >= minimumDays && isAvailable($0.key) }
        let sorted = kept.sorted { (a: (key: FoodRef, value: Tally), b: (key: FoodRef, value: Tally)) -> Bool in
            if a.value.days.count != b.value.days.count { return a.value.days.count > b.value.days.count }
            if a.value.lastUsed != b.value.lastUsed { return a.value.lastUsed > b.value.lastUsed }
            return a.key < b.key
        }
        return sorted.map { (item: (key: FoodRef, value: Tally)) -> Suggestion in
            Suggestion(ref: item.key, kind: kind(item.value), days: item.value.days.count, lastUsed: item.value.lastUsed)
        }
    }

    // MARK: Not Today

    /// "Not Today" on a meal's suggestions: hidden for that meal until the day is over. Device-only
    /// (UserDefaults), stored as "2030-01-07|breakfast,lunch"; a new day starts empty.
    public struct Hidden: Equatable, Sendable {
        public var day: DayKey?
        public var meals: [String]

        public init(day: DayKey? = nil, meals: [String] = []) {
            self.day = day
            self.meals = meals
        }

        /// Reads the stored text; anything unreadable is "nothing hidden".
        public init(stored: String) {
            let parts = stored.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, let day = DayKey(String(parts[0])) else {
                self.init()
                return
            }
            let meals = parts[1].split(separator: ",").map { String($0) }.filter { !$0.isEmpty }
            self.init(day: day, meals: meals)
        }

        /// What to store ("" when nothing is hidden).
        public var stored: String {
            guard let day, !meals.isEmpty else { return "" }
            return day.rawValue + "|" + meals.joined(separator: ",")
        }

        public func isHidden(_ meal: String, on day: DayKey) -> Bool {
            self.day == day && meals.contains(meal)
        }

        /// `meal` hidden on `day` too; another day's meals are dropped.
        public func hiding(_ meal: String, on day: DayKey) -> Hidden {
            var kept: [String] = self.day == day ? meals : []
            if !kept.contains(meal) { kept.append(meal) }
            return Hidden(day: day, meals: kept)
        }
    }
}
