import Foundation
import BinisoftKitCore

// propose_changes: what the assistant wants to add, checked and turned into a preview the person
// confirms or declines in the chat. The rules (docs/AI.md):
// - It only adds – foods, saved meals and recipes, diary entries, water. Nothing existing is ever
//   changed or deleted, and an entry already logged on the same day at the same meal (same food or
//   same name) is left out as "already there".
// - Days from 30 back to 60 ahead; meals must be the person's meal slots; amounts must be sane;
//   every food is an existing one or defined in the same proposal.
// - Nutrition comes from Nina's food library (per 100 g × amount), new foods carry per-100 g
//   values and are marked estimates unless the label was given.
// - Entries on a day ahead are planned; up to today eaten, unless the assistant said otherwise.

/// A checked proposal: what the chat's preview card shows and what Confirm saves. Stored with the
/// chat (device only), so the toggles and the outcome survive closing the chat.
public struct AIProposal: Codable, Equatable, Sendable, Identifiable {
    public enum State: String, Codable, Sendable {
        case pending, confirmed, declined
        /// Confirmed, then undone with the toast.
        case undone
    }

    /// An amount as Nina stores it (`AmountText`).
    public struct Amount: Codable, Equatable, Hashable, Sendable {
        public var quantity: Double
        public var unitLabel: String
        public var unitAmount: Double
        public var baseUnit: BaseUnit

        public init(_ text: AmountText) {
            quantity = text.quantity
            unitLabel = text.unitLabel
            unitAmount = text.unitAmount
            baseUnit = text.baseUnit
        }

        public var text: AmountText {
            AmountText(quantity: quantity, unitLabel: unitLabel, unitAmount: unitAmount, baseUnit: baseUnit)
        }
    }

    /// A food the assistant defined (per 100 g or 100 ml).
    public struct NewFood: Codable, Equatable, Sendable, Identifiable {
        /// The key the proposal refers to it by.
        public var id: String
        public var name: String
        public var nameDE: String
        public var brand: String
        public var unit: BaseUnit
        public var per100: NutrientValues
        public var servings: [Serving]
        public var isEstimate: Bool
        public var isIncluded: Bool
        /// Its group in Nina (round 10): the category the assistant named, nil when it named none or
        /// one Nina doesn't have (saved as "Other" then). Optional, so older stored chats still read.
        public var category: FoodCategory?

        public init(id: String, name: String, nameDE: String = "", brand: String = "", unit: BaseUnit = .gram,
                    per100: NutrientValues, servings: [Serving] = [], isEstimate: Bool = true, isIncluded: Bool = true,
                    category: FoodCategory? = nil) {
            self.id = id
            self.name = name
            self.nameDE = nameDE
            self.brand = brand
            self.unit = unit
            self.per100 = per100
            self.servings = servings
            self.isEstimate = isEstimate
            self.isIncluded = isIncluded
            self.category = category
        }

        /// As a food Nina can scale (its reference names the key: "new:f1").
        public var record: FoodRecord {
            FoodRecord(ref: FoodRef(AIProposal.newPrefix + id), name: name, nameDE: nameDE, brand: brand,
                       category: category ?? .other, unit: unit, nutrients: per100, servings: servings, source: .custom)
        }
    }

    /// One food of a new saved meal or recipe.
    public struct Part: Codable, Equatable, Sendable {
        public var name: String
        public var brand: String
        /// An existing food's id, or "new:<key>" for a food of this proposal.
        public var food: String
        public var category: String
        public var amount: Amount
        public var nutrients: NutrientValues

        public init(name: String, brand: String = "", food: String, category: String = FoodCategory.other.rawValue,
                    amount: Amount, nutrients: NutrientValues) {
            self.name = name
            self.brand = brand
            self.food = food
            self.category = category
            self.amount = amount
            self.nutrients = nutrients
        }

        /// The key of the proposal's own food it uses, if any.
        public var newFood: String? { AIProposal.newKey(food) }
    }

    /// A new saved meal ("meal") or recipe.
    public struct NewMeal: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var kind: RecipeKind
        public var servings: Double
        public var parts: [Part]
        public var isIncluded: Bool

        public init(id: String, name: String, kind: RecipeKind = .meal, servings: Double = 1, parts: [Part],
                    isIncluded: Bool = true) {
            self.id = id
            self.name = name
            self.kind = kind
            self.servings = servings
            self.parts = parts
            self.isIncluded = isIncluded
        }

        public var totals: NutrientValues { NutrientValues.sum(parts.map(\.nutrients)) }

        /// One serving's values (a meal is one serving: all of it).
        public var perServing: NutrientValues { totals.scaled(by: 1 / max(servings, 1)) }

        public var record: FoodRecord {
            FoodRecord(ref: FoodRef(AIProposal.newPrefix + id), name: name, category: .dishes, unit: .serving,
                       nutrients: perServing, source: .recipe, parts: parts.map(\.name))
        }
    }

    /// One diary entry to add.
    public struct Item: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var brand: String
        /// An existing food's id, or "new:<key>" for a food or meal of this proposal.
        public var food: String
        public var category: String
        public var amount: Amount
        public var nutrients: NutrientValues
        /// What the assistant asked for; nil = Nina's default (planned ahead, eaten up to today).
        public var requestedStatus: EntryStatus?
        /// The status the preview shows.
        public var status: EntryStatus
        /// Minutes after midnight; nil = the meal's usual time.
        public var minutes: Int?
        public var isEstimate: Bool
        public var isIncluded: Bool
        /// Values the person typed for this one entry in the review (round 10, `LogReview`): saved
        /// as the entry's values instead of the food's × the amount. Nil for everything else (and in
        /// chats stored before).
        public var customNutrients: NutrientValues?

        public init(id: String, name: String, brand: String = "", food: String, category: String = FoodCategory.other.rawValue,
                    amount: Amount, nutrients: NutrientValues, requestedStatus: EntryStatus? = nil, status: EntryStatus,
                    minutes: Int? = nil, isEstimate: Bool = false, isIncluded: Bool = true, customNutrients: NutrientValues? = nil) {
            self.id = id
            self.name = name
            self.brand = brand
            self.food = food
            self.category = category
            self.amount = amount
            self.nutrients = nutrients
            self.requestedStatus = requestedStatus
            self.status = status
            self.minutes = minutes
            self.isEstimate = isEstimate
            self.isIncluded = isIncluded
            self.customNutrients = customNutrients
        }

        /// The key of the proposal's own food or meal it logs, if any.
        public var newKey: String? { AIProposal.newKey(food) }
    }

    /// The items of one meal slot on one day.
    public struct Group: Codable, Equatable, Sendable, Identifiable {
        public var meal: String
        public var name: String
        public var emoji: String
        public var items: [Item]

        public var id: String { meal }

        public init(meal: String, name: String, emoji: String = "", items: [Item]) {
            self.meal = meal
            self.name = name
            self.emoji = emoji
            self.items = items
        }
    }

    public struct Water: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var milliliters: Double
        public var isIncluded: Bool

        public init(id: String, milliliters: Double, isIncluded: Bool = true) {
            self.id = id
            self.milliliters = milliliters
            self.isIncluded = isIncluded
        }
    }

    /// One day of the preview: what it adds, and the day before and after.
    public struct Day: Codable, Equatable, Sendable, Identifiable {
        public var day: DayKey
        public var dayType: String?
        public var goalEnergy: Double
        public var goalProtein: Double
        /// What the day holds already (eaten and planned).
        public var before: NutrientValues
        public var waterBefore: Double
        public var groups: [Group]
        public var water: [Water]

        public var id: String { day.rawValue }

        public init(day: DayKey, dayType: String? = nil, goalEnergy: Double, goalProtein: Double,
                    before: NutrientValues = NutrientValues(), waterBefore: Double = 0, groups: [Group] = [], water: [Water] = []) {
            self.day = day
            self.dayType = dayType
            self.goalEnergy = goalEnergy
            self.goalProtein = goalProtein
            self.before = before
            self.waterBefore = waterBefore
            self.groups = groups
            self.water = water
        }
    }

    /// The tool call's id: the chat shows the card where the call was made.
    public var id: String
    public var note: String
    public var foods: [NewFood]
    public var meals: [NewMeal]
    public var days: [Day]
    /// What was left out or looks off, in plain words.
    public var notes: [String]
    public var state: State
    /// After Confirm: "Saved 6 entries on Thu 24 Dec and Fri 25 Dec."
    public var outcome: String
    /// Build 85: missing values filled in for foods already in the library (`AIAssistant+Fill`).
    /// Optional in the file, so chats stored before still read; use `fills`.
    public var foodFills: [FoodFill]?

    public init(id: String, note: String = "", foods: [NewFood] = [], meals: [NewMeal] = [], days: [Day] = [],
                notes: [String] = [], state: State = .pending, outcome: String = "", fills: [FoodFill] = []) {
        self.id = id
        self.note = note
        self.foods = foods
        self.meals = meals
        self.days = days
        self.notes = notes
        self.state = state
        self.outcome = outcome
        foodFills = fills.isEmpty ? nil : fills
    }

    /// The food fills (none in chats stored before Build 85).
    public var fills: [FoodFill] {
        get { foodFills ?? [] }
        set { foodFills = newValue.isEmpty ? nil : newValue }
    }

    // MARK: Keys of the proposal's own foods and meals

    public static let newPrefix = "new:"

    static func newKey(_ food: String) -> String? {
        food.hasPrefix(newPrefix) ? String(food.dropFirst(newPrefix.count)) : nil
    }

    // MARK: What Confirm saves

    /// A new food is saved when it is ticked.
    public func includes(food key: String) -> Bool {
        foods.first { $0.id == key }?.isIncluded ?? false
    }

    /// A new meal is saved when it is ticked and all its own foods are.
    public func includes(meal key: String) -> Bool {
        guard let meal = meals.first(where: { $0.id == key }), meal.isIncluded else { return false }
        return meal.parts.allSatisfy { part in part.newFood.map { includes(food: $0) } ?? true }
    }

    /// An entry is saved when it is ticked and the food or meal it logs is there.
    public func applies(_ item: Item) -> Bool {
        guard item.isIncluded else { return false }
        guard let key = item.newKey else { return true }
        if foods.contains(where: { $0.id == key }) { return includes(food: key) }
        return includes(meal: key)
    }

    /// The entries Confirm saves, by day.
    public func appliedItems(on day: Day) -> [Item] {
        day.groups.flatMap(\.items).filter(applies)
    }

    /// A day with what Confirm adds.
    public func after(_ day: Day) -> NutrientValues {
        day.before + NutrientValues.sum(appliedItems(on: day).map(\.nutrients))
    }

    public func waterAdded(_ day: Day) -> Double {
        day.water.filter(\.isIncluded).map(\.milliliters).reduce(0, +)
    }

    /// Counts of what Confirm saves.
    public struct Selection: Equatable, Sendable {
        public var foods: Int
        public var meals: Int
        public var entries: Int
        public var water: Double
        /// Days with an entry or water.
        public var days: [DayKey]
        /// Items, foods, meals and water left unticked.
        public var leftOut: [String]
        /// Foods whose missing values are filled in, and how many values in all.
        public var fills: Int = 0
        public var filledValues: Int = 0

        public var isEmpty: Bool { foods == 0 && meals == 0 && entries == 0 && water == 0 && fills == 0 }
    }

    public func selection(calendar: Calendar = .current) -> Selection {
        var days: [DayKey] = []
        var entries = 0
        var water = 0.0
        var leftOut: [String] = []
        for day in self.days {
            let applied = appliedItems(on: day)
            let added = waterAdded(day)
            entries += applied.count
            water += added
            if !applied.isEmpty || added > 0 { days.append(day.day) }
            for group in day.groups {
                for item in group.items where !applies(item) {
                    leftOut.append("\(item.name) (\(AIAssistant.shortDay(day.day, calendar: calendar)), \(group.name))")
                }
            }
            for item in day.water where !item.isIncluded {
                leftOut.append("\(NumberText.plain(item.milliliters, decimals: 0)) ml water (\(AIAssistant.shortDay(day.day, calendar: calendar)))")
            }
        }
        let foods = self.foods.filter(\.isIncluded)
        let meals = self.meals.filter { includes(meal: $0.id) }
        leftOut += self.foods.filter { !$0.isIncluded }.map(\.name)
        leftOut += self.meals.filter { !includes(meal: $0.id) }.map(\.name)
        leftOut += fills.filter { !$0.isIncluded }.map { "the values for \($0.name)" }
        let filled = appliedFills
        return Selection(foods: foods.count, meals: meals.count, entries: entries, water: water, days: days, leftOut: leftOut,
                         fills: filled.count, filledValues: filled.reduce(0) { $0 + $1.values.known.count })
    }

    /// Ticks or unticks an item, a new food, a new meal or a water entry by id.
    public mutating func setIncluded(_ id: String, _ isIncluded: Bool) {
        if let index = foods.firstIndex(where: { $0.id == id }) { foods[index].isIncluded = isIncluded }
        if let index = meals.firstIndex(where: { $0.id == id }) { meals[index].isIncluded = isIncluded }
        if let index = fills.firstIndex(where: { $0.id == id }) { fills[index].isIncluded = isIncluded }
        for dayIndex in days.indices {
            for groupIndex in days[dayIndex].groups.indices {
                for itemIndex in days[dayIndex].groups[groupIndex].items.indices
                where days[dayIndex].groups[groupIndex].items[itemIndex].id == id {
                    days[dayIndex].groups[groupIndex].items[itemIndex].isIncluded = isIncluded
                }
            }
            for waterIndex in days[dayIndex].water.indices where days[dayIndex].water[waterIndex].id == id {
                days[dayIndex].water[waterIndex].isIncluded = isIncluded
            }
        }
    }

    /// The proposal holds nothing at all.
    public var isEmpty: Bool {
        foods.isEmpty && meals.isEmpty && fills.isEmpty && days.allSatisfy { $0.groups.isEmpty && $0.water.isEmpty }
    }
}

// MARK: - Reading and checking a proposal

extension AIAssistant {
    /// propose_changes as the assistant wrote it (after the schema check).
    public struct ProposalInput: Equatable, Sendable {
        public struct Food: Equatable, Sendable {
            public var key: String
            public var name: String
            public var nameDE: String
            public var brand: String
            public var unit: BaseUnit
            public var per100: NutrientValues
            public var servings: [Serving]
            public var isEstimate: Bool
            /// "category" (round 10): one of `FoodCategory`'s raw values; nil when none was given or
            /// it isn't one Nina has.
            public var category: FoodCategory?

            public init(key: String, name: String, nameDE: String = "", brand: String = "", unit: BaseUnit = .gram,
                        per100: NutrientValues, servings: [Serving] = [], isEstimate: Bool = true, category: FoodCategory? = nil) {
                self.key = key
                self.name = name
                self.nameDE = nameDE
                self.brand = brand
                self.unit = unit
                self.per100 = per100
                self.servings = servings
                self.isEstimate = isEstimate
                self.category = category
            }
        }

        public struct Item: Equatable, Sendable {
            public var food: String
            public var amount: Double
            public var unit: String

            public init(food: String, amount: Double, unit: String) {
                self.food = food
                self.amount = amount
                self.unit = unit
            }
        }

        public struct Meal: Equatable, Sendable {
            public var key: String
            public var name: String
            public var kind: RecipeKind
            public var servings: Double
            public var items: [Item]

            public init(key: String, name: String, kind: RecipeKind = .meal, servings: Double = 1, items: [Item]) {
                self.key = key
                self.name = name
                self.kind = kind
                self.servings = servings
                self.items = items
            }
        }

        public struct Entry: Equatable, Sendable {
            public var day: String
            public var meal: String
            public var item: Item
            public var status: EntryStatus?
            public var time: String?

            public init(day: String, meal: String, item: Item, status: EntryStatus? = nil, time: String? = nil) {
                self.day = day
                self.meal = meal
                self.item = item
                self.status = status
                self.time = time
            }
        }

        public struct Water: Equatable, Sendable {
            public var day: String
            public var milliliters: Double

            public init(day: String, milliliters: Double) {
                self.day = day
                self.milliliters = milliliters
            }
        }

        public var note: String
        public var foods: [Food]
        public var meals: [Meal]
        public var entries: [Entry]
        public var water: [Water]
        /// Build 85: `food_fills` – missing values for foods already in the library (chat only;
        /// quick log's schema has none).
        public var fills: [Fill]

        public init(note: String = "", foods: [Food] = [], meals: [Meal] = [], entries: [Entry] = [], water: [Water] = [],
                    fills: [Fill] = []) {
            self.note = note
            self.foods = foods
            self.meals = meals
            self.entries = entries
            self.water = water
            self.fills = fills
        }

        /// Reads the tool's input.
        public init(_ input: AIJSON) {
            func text(_ value: AIJSON?) -> String {
                (value?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            func item(_ value: AIJSON) -> Item {
                Item(food: text(value["food"]), amount: value["amount"]?.doubleValue ?? 0, unit: text(value["unit"]))
            }
            note = text(input["note"])
            foods = (input["foods"]?.arrayValue ?? []).map { value in
                var per100 = NutrientValues()
                for member in value["per_100"]?.members ?? [] {
                    guard let nutrient = AIAssistant.nutrient(forKey: member.key), let number = member.value.doubleValue else { continue }
                    per100[nutrient] = number
                }
                let servings = (value["servings"]?.arrayValue ?? []).compactMap { serving -> Serving? in
                    let name = text(serving["name"])
                    guard !name.isEmpty, let amount = serving["amount"]?.doubleValue, amount > 0 else { return nil }
                    return Serving(en: name, amount: amount)
                }
                return Food(key: text(value["key"]), name: text(value["name"]), nameDE: text(value["name_de"]),
                            brand: text(value["brand"]), unit: text(value["unit"]) == "ml" ? .milliliter : .gram,
                            per100: per100, servings: servings, isEstimate: value["estimate"]?.boolValue ?? true,
                            category: AIAssistant.category(text(value["category"])))
            }
            meals = (input["meals"]?.arrayValue ?? []).map { value in
                Meal(key: text(value["key"]), name: text(value["name"]),
                     kind: text(value["kind"]) == "recipe" ? .recipe : .meal,
                     servings: max(1, value["servings"]?.doubleValue ?? 1),
                     items: (value["items"]?.arrayValue ?? []).map(item))
            }
            entries = (input["entries"]?.arrayValue ?? []).map { value in
                let time = text(value["time"])
                return Entry(day: text(value["day"]), meal: text(value["meal"]), item: item(value),
                             status: EntryStatus(rawValue: text(value["status"])), time: time.isEmpty ? nil : time)
            }
            water = (input["water"]?.arrayValue ?? []).map { value in
                Water(day: text(value["day"]), milliliters: value["ml"]?.doubleValue ?? 0)
            }
            fills = (input["food_fills"]?.arrayValue ?? []).map { value in
                var per100 = NutrientValues()
                for member in value["per_100"]?.members ?? [] {
                    guard let nutrient = AIAssistant.nutrient(forKey: member.key), let number = member.value.doubleValue else { continue }
                    per100[nutrient] = number
                }
                return Fill(food: text(value["food"]), per100: per100)
            }
        }

        /// The ids of existing foods the proposal names (not its own keys): the app looks them up.
        public var referencedFoods: [String] {
            let own = Set(foods.map(\.key) + meals.map(\.key))
            var seen = Set<String>()
            var result: [String] = []
            for id in entries.map(\.item.food) + meals.flatMap({ $0.items.map(\.food) }) + fills.map(\.food)
            where !id.isEmpty && !own.contains(id) && !id.hasPrefix(AIProposal.newPrefix) {
                if seen.insert(id).inserted { result.append(id) }
            }
            return result
        }

        /// The days the entries and the water name (readable ones).
        public func referencedDays(today: DayKey, calendar: Calendar = .current) -> [DayKey] {
            let days = (entries.map(\.day) + water.map(\.day)).compactMap { AIAssistant.day($0, today: today, calendar: calendar) }
            return Array(Set(days)).sorted()
        }
    }

    /// What a proposal is checked against, gathered by the app.
    public struct ProposalWorld: Sendable {
        /// An entry the diary holds.
        public struct Existing: Equatable, Sendable {
            public var meal: String
            public var food: String
            public var name: String
            /// The saved meal it was logged from ("recipe:<uuid>", from its group id), "" otherwise.
            public var savedMeal: String
            public var amount: String
            public var nutrients: NutrientValues
            public var status: EntryStatus

            public init(meal: String, food: String = "", name: String, savedMeal: String = "", amount: String = "",
                        nutrients: NutrientValues = NutrientValues(), status: EntryStatus = .eaten) {
                self.meal = meal
                self.food = food
                self.name = name
                self.savedMeal = savedMeal
                self.amount = amount
                self.nutrients = nutrients
                self.status = status
            }
        }

        public struct Day: Equatable, Sendable {
            public var goals: DailyTargets
            public var dayType: String?
            public var entries: [Existing]
            public var water: Double

            public init(goals: DailyTargets, dayType: String? = nil, entries: [Existing] = [], water: Double = 0) {
                self.goals = goals
                self.dayType = dayType
                self.entries = entries
                self.water = water
            }
        }

        public var today: DayKey
        public var meals: [MealSlot]
        public var language: FoodLanguage
        /// Existing foods by id (`FoodRef` raw value); recipes and saved meals included.
        public var foods: [String: FoodRecord]
        /// The days the proposal touches.
        public var days: [DayKey: Day]

        public init(today: DayKey, meals: [MealSlot], language: FoodLanguage = .english, foods: [String: FoodRecord] = [:],
                    days: [DayKey: Day] = [:]) {
            self.today = today
            self.meals = meals
            self.language = language
            self.foods = foods
            self.days = days
        }
    }

    /// The checked proposal, or nil when nothing in it can be added; `notes` says what was left
    /// out and why.
    public struct ProposalOutcome: Equatable, Sendable {
        public var proposal: AIProposal?
        public var notes: [String]
    }

    /// Largest amounts in one entry: more is a typo.
    static let maxBaseAmount = 3000.0
    static let maxServings = 12.0
    static let maxWater = 3000.0

    /// What the preview does with an entry the diary already has at that meal (same food, the
    /// saved meal it came from, or the same name).
    public enum RepeatRule: Sendable {
        /// The chat: "already there – left out" (the assistant never repeats what is logged).
        case leftOut
        /// Log Food's quick log (round 9): the person typed it again, so it is kept – the app marks
        /// it as a repeat in the report.
        case allowed
    }

    /// Checks a proposal and builds its preview. `repeats`: `.allowed` keeps an entry the day
    /// already has at that meal (the chat keeps `.leftOut`); everything else is checked the same.
    public static func preview(_ input: ProposalInput, id: String, world: ProposalWorld,
                               calendar: Calendar = .current, repeats: RepeatRule = .leftOut) -> ProposalOutcome {
        var notes: [String] = []
        let first = world.today.adding(days: -pastDays, calendar: calendar)
        let last = world.today.adding(days: futureDays, calendar: calendar)

        // New foods.
        var foods: [AIProposal.NewFood] = []
        var keys = Set<String>()
        for food in input.foods {
            let label = food.name.isEmpty ? "food \(food.key)" : food.name
            guard !food.key.isEmpty, !food.name.isEmpty else {
                notes.append("A new food needs a key and a name – left out.")
                continue
            }
            guard keys.insert(food.key).inserted else {
                notes.append("\(label): the key \"\(food.key)\" is used twice – left out.")
                continue
            }
            if let problem = foodProblem(food) {
                notes.append("\(label): \(problem) – left out.")
                continue
            }
            if let warning = energyWarning(food.per100) { notes.append("\(label): \(warning)") }
            foods.append(AIProposal.NewFood(id: food.key, name: food.name, nameDE: food.nameDE, brand: food.brand,
                                            unit: food.unit, per100: food.per100, servings: food.servings,
                                            isEstimate: food.isEstimate, category: food.category))
        }
        let newFoods = Dictionary(foods.map { ($0.id, $0.record) }, uniquingKeysWith: { first, _ in first })

        // New meals and recipes.
        var meals: [AIProposal.NewMeal] = []
        for meal in input.meals {
            let label = meal.name.isEmpty ? "meal \(meal.key)" : meal.name
            guard !meal.key.isEmpty, !meal.name.isEmpty else {
                notes.append("A new meal needs a key and a name – left out.")
                continue
            }
            guard keys.insert(meal.key).inserted else {
                notes.append("\(label): the key \"\(meal.key)\" is used twice – left out.")
                continue
            }
            var parts: [AIProposal.Part] = []
            for (index, item) in meal.items.enumerated() {
                switch resolve(item, newFoods: newFoods, newMeals: [:], world: world) {
                case .success(let resolved):
                    parts.append(AIProposal.Part(name: resolved.record.displayName(world.language), brand: resolved.record.brand,
                                                 food: resolved.food, category: resolved.record.category.rawValue,
                                                 amount: AIProposal.Amount(resolved.amount), nutrients: resolved.nutrients))
                case .failure(let problem):
                    notes.append("\(label), food \(index + 1): \(problem.message) – left out.")
                }
            }
            guard !parts.isEmpty else {
                notes.append("\(label): none of its foods could be read – left out.")
                continue
            }
            meals.append(AIProposal.NewMeal(id: meal.key, name: meal.name, kind: meal.kind,
                                            servings: meal.kind == .meal ? 1 : max(1, meal.servings), parts: parts))
        }
        let newMeals = Dictionary(meals.map { ($0.id, $0.record) }, uniquingKeysWith: { first, _ in first })
        let estimatedFoods = Set(foods.filter(\.isEstimate).map(\.id))
        let estimatedMeals = meals.filter { meal in
            meal.parts.contains { part in part.newFood.map(estimatedFoods.contains) ?? false }
        }
        let estimates = estimatedFoods.union(estimatedMeals.map(\.id))

        // Entries.
        var days: [DayKey: AIProposal.Day] = [:]
        func emptyDay(_ day: DayKey) -> AIProposal.Day {
            let facts = world.days[day]
            let existing = (facts?.entries ?? []).filter { $0.status != .skipped }
            return AIProposal.Day(day: day, dayType: facts?.dayType, goalEnergy: facts?.goals.energy ?? 0,
                                  goalProtein: facts?.goals.protein ?? 0,
                                  before: NutrientValues.sum(existing.map(\.nutrients)), waterBefore: facts?.water ?? 0)
        }
        var taken = Set<String>()
        for (index, entry) in input.entries.enumerated() {
            let number = "Entry \(index + 1)"
            guard let day = self.day(entry.day, today: world.today, calendar: calendar) else {
                notes.append("\(number): \"\(entry.day)\" is not a day – left out.")
                continue
            }
            guard day >= first, day <= last else {
                notes.append("\(number): \(day.rawValue) is outside the 30 days back to 60 days ahead – left out.")
                continue
            }
            guard let slot = mealSlot(entry.meal, in: world.meals) else {
                let list = world.meals.map(\.id).joined(separator: ", ")
                notes.append("\(number): \"\(entry.meal)\" is not one of the meals (\(list)) – left out.")
                continue
            }
            let resolved: Resolved
            switch resolve(entry.item, newFoods: newFoods, newMeals: newMeals, world: world) {
            case .success(let value): resolved = value
            case .failure(let problem):
                notes.append("\(number): \(problem.message) – left out.")
                continue
            }
            let name = resolved.record.displayName(world.language)
            let place = "\(shortDay(day, calendar: calendar)) · \(slot.name)"
            if repeats == .leftOut,
               let existing = world.days[day]?.entries.first(where: { isSame($0, food: resolved.food, name: name, meal: slot.id) }) {
                let amount = existing.amount.isEmpty ? "" : " (\(existing.amount))"
                notes.append("\(place): \(name) is already there\(amount) – left out.")
                continue
            }
            let identity = "\(day.rawValue)|\(slot.id)|\(resolved.food.isEmpty ? normalized(name) : resolved.food)"
            guard taken.insert(identity).inserted else {
                notes.append("\(place): \(name) is listed twice – the second one is left out.")
                continue
            }
            var minutes: Int?
            if let time = entry.time {
                if let parsed = ClockTime.parse(time) {
                    minutes = parsed
                } else {
                    notes.append("\(number): \"\(time)\" is not a time – the meal's usual time is used.")
                }
            }
            let status = entryStatus(entry.status, day: day, today: world.today)
            let key = AIProposal.newKey(resolved.food)
            let item = AIProposal.Item(id: "e\(index + 1)", name: name, brand: resolved.record.brand, food: resolved.food,
                                       category: resolved.record.category.rawValue, amount: AIProposal.Amount(resolved.amount),
                                       nutrients: resolved.nutrients, requestedStatus: entry.status, status: status,
                                       minutes: minutes, isEstimate: key.map(estimates.contains) ?? false)
            var preview = days[day] ?? emptyDay(day)
            if let groupIndex = preview.groups.firstIndex(where: { $0.meal == slot.id }) {
                preview.groups[groupIndex].items.append(item)
            } else {
                preview.groups.append(AIProposal.Group(meal: slot.id, name: slot.name, emoji: slot.emoji, items: [item]))
            }
            days[day] = preview
        }

        // Water.
        for (index, water) in input.water.enumerated() {
            let number = "Water \(index + 1)"
            guard let day = self.day(water.day, today: world.today, calendar: calendar) else {
                notes.append("\(number): \"\(water.day)\" is not a day – left out.")
                continue
            }
            guard day >= first, day <= last else {
                notes.append("\(number): \(day.rawValue) is outside the 30 days back to 60 days ahead – left out.")
                continue
            }
            guard water.milliliters >= 1, water.milliliters <= maxWater else {
                notes.append("\(number): \(NumberText.plain(water.milliliters, decimals: 0)) ml is not a sane amount – left out.")
                continue
            }
            var preview = days[day] ?? emptyDay(day)
            preview.water.append(AIProposal.Water(id: "w\(index + 1)", milliliters: water.milliliters.rounded()))
            days[day] = preview
        }

        // Meal slots in the person's order.
        let order = Dictionary(world.meals.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let sortedDays = days.values.sorted { $0.day < $1.day }.map { day -> AIProposal.Day in
            var copy = day
            copy.groups.sort { (order[$0.meal] ?? Int.max) < (order[$1.meal] ?? Int.max) }
            return copy
        }
        // Missing values of foods already in the library (only what is empty).
        let checked = checkedFills(input.fills, world: world)
        notes += checked.notes
        let proposal = AIProposal(id: id, note: input.note, foods: foods, meals: meals, days: sortedDays, notes: notes,
                                  fills: checked.fills)
        if proposal.isEmpty {
            return ProposalOutcome(proposal: nil, notes: notes.isEmpty ? ["The proposal holds nothing to add."] : notes)
        }
        return ProposalOutcome(proposal: proposal, notes: notes)
    }

    /// Planned on a day ahead whatever was asked (not eaten yet); otherwise what was asked, else
    /// Nina's default (`DiaryEntryEdits.logStatus`).
    public static func entryStatus(_ requested: EntryStatus?, day: DayKey, today: DayKey) -> EntryStatus {
        if day > today { return .planned }
        if let requested, requested != .skipped { return requested }
        return DiaryEntryEdits.logStatus(day: day, today: today)
    }

    /// A meal slot by id, or by name ("Lunch", "Mittagessen" when it is called that).
    static func mealSlot(_ text: String, in meals: [MealSlot]) -> MealSlot? {
        if let exact = meals.first(where: { $0.id == text }) { return exact }
        let wanted = normalized(text)
        return meals.first { normalized($0.id) == wanted || normalized($0.name) == wanted }
    }

    /// The same food at the same meal: same food id, the saved meal it came from, or the same name.
    public static func isSame(_ existing: ProposalWorld.Existing, food: String, name: String, meal: String) -> Bool {
        guard existing.meal == meal, existing.status != .skipped else { return false }
        if !food.isEmpty, !food.hasPrefix(AIProposal.newPrefix) {
            if existing.food == food || existing.savedMeal == food { return true }
        }
        return normalized(existing.name) == normalized(name)
    }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A food entry resolved against the library and the proposal's own foods.
    struct Resolved {
        var food: String
        var record: FoodRecord
        var amount: AmountText
        var nutrients: NutrientValues
    }

    static func resolve(_ item: ProposalInput.Item, newFoods: [String: FoodRecord], newMeals: [String: FoodRecord],
                        world: ProposalWorld) -> Result<Resolved, InputProblem> {
        let id = item.food
        let key = AIProposal.newKey(id) ?? id
        let food: String
        let record: FoodRecord
        if let own = newFoods[key] {
            food = AIProposal.newPrefix + key
            record = own
        } else if let own = newMeals[key] {
            food = AIProposal.newPrefix + key
            record = own
        } else if let existing = world.foods[id] {
            food = existing.ref.rawValue
            record = existing
        } else {
            return .failure(InputProblem("\"\(id)\" is not a food id from search_foods or get_days, nor a key of a new food"))
        }
        let name = record.displayName(world.language)
        guard item.amount > 0 else { return .failure(InputProblem("\(name) needs an amount above 0")) }
        switch amount(item.amount, unit: item.unit, of: record, language: world.language) {
        case .success(let amount):
            if amount.baseUnit == .serving {
                guard amount.total <= maxServings else {
                    return .failure(InputProblem("\(NumberText.plain(amount.total, decimals: 1)) servings of \(name) is too much for one entry"))
                }
            } else if amount.total > maxBaseAmount {
                return .failure(InputProblem("\(NumberText.plain(amount.total, decimals: 0)) \(amount.baseUnit.symbol) of \(name) is too much for one entry"))
            }
            return .success(Resolved(food: food, record: record, amount: amount, nutrients: record.nutrients(forAmount: amount.total)))
        case .failure(let problem):
            return .failure(problem)
        }
    }

    /// An amount in g, ml, servings or one of the food's portions, as Nina stores it.
    public static func amount(_ quantity: Double, unit: String, of record: FoodRecord,
                              language: FoodLanguage) -> Result<AmountText, InputProblem> {
        let name = record.displayName(language)
        let wanted = normalized(unit)
        let grams = ["g", "gram", "grams", "gramm", "gr"]
        let milliliters = ["ml", "milliliter", "milliliters", "millilitre", "millilitres"]
        let servings = ["serving", "servings", "portion", "portions", "portion(s)"]
        if grams.contains(wanted) {
            switch record.unit {
            case .gram: return .success(AmountText(quantity: quantity, unitLabel: "g", unitAmount: 1, baseUnit: .gram))
            case .milliliter:
                return .success(AmountText(quantity: quantity, unitLabel: "g", unitAmount: 1 / record.density, baseUnit: .milliliter))
            case .serving: return .failure(InputProblem("\(name) is counted in servings, not grams"))
            }
        }
        if milliliters.contains(wanted) {
            switch record.unit {
            case .milliliter:
                return .success(AmountText(quantity: quantity, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter))
            case .gram:
                return .success(AmountText(quantity: quantity, unitLabel: "ml", unitAmount: record.density, baseUnit: .gram))
            case .serving: return .failure(InputProblem("\(name) is counted in servings, not ml"))
            }
        }
        if servings.contains(wanted) {
            if record.unit == .serving {
                return .success(AmountText(quantity: quantity, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving))
            }
            if let first = record.servings.first {
                return .success(AmountText(quantity: quantity, unitLabel: first.label(language), unitAmount: first.amount,
                                           baseUnit: record.unit))
            }
            return .failure(InputProblem("\(name) has no portions – give \(record.unit.symbol)"))
        }
        let singular = wanted.hasSuffix("es") ? String(wanted.dropLast(2)) : wanted.hasSuffix("s") ? String(wanted.dropLast()) : wanted
        if let portion = record.servings.first(where: { serving in
            [serving.en, serving.de].map(normalized).contains { $0 == wanted || $0 == singular }
        }) {
            return .success(AmountText(quantity: quantity, unitLabel: portion.label(language), unitAmount: portion.amount,
                                       baseUnit: record.unit))
        }
        let options = [record.unit.symbol] + record.servings.map { $0.label(language) }
        return .failure(InputProblem("\"\(unit)\" is not a unit of \(name) (use \(options.joined(separator: ", ")))"))
    }

    /// Values that can't be right per 100 g (or 100 ml); nil when they can.
    static func foodProblem(_ food: ProposalInput.Food) -> String? {
        let values = food.per100
        guard values[.energy] != nil else { return "it needs energy_kcal per 100 \(food.unit.symbol)" }
        if values.known.contains(where: { values.value($0) < 0 }) { return "a value is below 0" }
        if values.energy > 900 { return "\(NumberText.plain(values.energy, decimals: 0)) kcal per 100 \(food.unit.symbol) is more than pure fat has" }
        let mass = values.protein + values.carbs + values.fat + values.value(.fiber) + values.value(.alcohol)
        if mass > 105 { return "protein, carbs, fat and fiber add up to more than 100 g per 100 \(food.unit.symbol)" }
        if values.value(.sugar) > values.carbs + 0.5, values.carbs > 0 { return "it has more sugar than carbs" }
        if values.value(.saturatedFat) > values.fat + 0.5, values.fat > 0 { return "it has more saturated fat than fat" }
        return nil
    }

    /// A note when the energy doesn't fit protein, carbs, fat and alcohol (the food is kept).
    static func energyWarning(_ values: NutrientValues) -> String? {
        let fromMacros = values.energyFromMacros + 2 * values.value(.fiber)
        guard values.energy > 0 || fromMacros > 0 else { return nil }
        let difference = abs(values.energy - fromMacros)
        guard difference > max(40, values.energy * 0.2) else { return nil }
        return "\(NumberText.plain(values.energy, decimals: 0)) kcal doesn't fit its protein, carbs and fat "
            + "(about \(NumberText.plain(fromMacros, decimals: 0)) kcal) – please check."
    }

    // MARK: What the assistant hears back

    /// The tool's answer when the preview is shown: what it holds per day, and the notes.
    public static func proposalResult(_ outcome: ProposalOutcome, calendar: Calendar = .current) -> AIToolResult {
        guard let proposal = outcome.proposal else {
            return .error(AIJSON.object([
                AIJSON.Member("status", "nothing_shown"),
                AIJSON.Member("problems", .array(outcome.notes.map { .string($0) })),
                AIJSON.Member("hint", "Fix the problems and call propose_changes again, or ask the person."),
            ]).jsonString)
        }
        var members: [AIJSON.Member] = [
            AIJSON.Member("status", "preview_shown"),
            AIJSON.Member("message", "The person sees the preview now and confirms or declines it in the app. Nothing is saved yet. Tell them briefly what it holds; don't propose it again."),
        ]
        members.append(AIJSON.Member("days", .array(proposal.days.map { day in
            let added = NutrientValues.sum(proposal.appliedItems(on: day).map(\.nutrients))
            var fields: [AIJSON.Member] = [
                AIJSON.Member("day", .string(day.day.rawValue)),
                AIJSON.Member("weekday", .string(Weekdays.shortNames[day.day.weekday(calendar: calendar) - 1])),
                AIJSON.Member("entries", .number(Double(proposal.appliedItems(on: day).count))),
                AIJSON.Member("adds", nutrientsJSON(added, dayNutrients, all: true)),
                AIJSON.Member("day_total_after", nutrientsJSON(proposal.after(day), [.energy, .protein], all: true)),
            ]
            if day.goalEnergy > 0 {
                fields.append(AIJSON.Member("goal", .object([
                    AIJSON.Member("energy_kcal", number(day.goalEnergy, decimals: 0)),
                    AIJSON.Member("protein_g", number(day.goalProtein, decimals: 0)),
                ])))
            }
            let water = proposal.waterAdded(day)
            if water > 0 { fields.append(AIJSON.Member("water_ml", number(water, decimals: 0))) }
            return .object(fields)
        })))
        if !proposal.foods.isEmpty {
            members.append(AIJSON.Member("new_foods", .array(proposal.foods.map { .string($0.name) })))
        }
        if !proposal.meals.isEmpty {
            members.append(AIJSON.Member("new_meals", .array(proposal.meals.map { meal in
                .object([
                    AIJSON.Member("name", .string(meal.name)),
                    AIJSON.Member("kind", .string(meal.kind.rawValue)),
                    AIJSON.Member("per_serving", nutrientsJSON(meal.perServing, dayNutrients, all: true)),
                ])
            })))
        }
        if !proposal.fills.isEmpty {
            members.append(AIJSON.Member("fills", .array(proposal.fills.map { fill in
                .object([
                    AIJSON.Member("food", .string(fill.name)),
                    AIJSON.Member("adds", .array(fill.values.known.map { .string(key(for: $0)) })),
                ])
            })))
        }
        if !outcome.notes.isEmpty {
            members.append(AIJSON.Member("notes", .array(outcome.notes.map { .string($0) })))
        }
        return .json(.object(members))
    }

    // MARK: What the person did with it

    /// "6 entries, 2 new foods, 500 ml water on Thu 24 Dec and Fri 25 Dec". `dayName` names the
    /// days on screen in the person's locale ("Fri, Dec 25"); nil: the fixed English form, the
    /// one text for the assistant always uses (`confirmedText`).
    public static func summary(_ selection: AIProposal.Selection, calendar: Calendar = .current,
                               dayName: ((DayKey) -> String)? = nil) -> String {
        var parts: [String] = []
        if selection.entries > 0 {
            parts.append("\(selection.entries) \(selection.entries == 1 ? "entry" : "entries")")
        }
        if selection.foods > 0 { parts.append("\(selection.foods) new \(selection.foods == 1 ? "food" : "foods")") }
        if selection.meals > 0 { parts.append("\(selection.meals) new \(selection.meals == 1 ? "meal" : "meals")") }
        if selection.water > 0 { parts.append("\(NumberText.plain(selection.water, decimals: 0)) ml water") }
        var text = parts.joined(separator: ", ")
        if !selection.days.isEmpty, selection.entries > 0 || selection.water > 0 {
            text += " on " + dayList(selection.days, calendar: calendar, dayName: dayName)
        }
        if selection.fills > 0 {
            // Build 85: "8 values filled in for 2 foods" (after the days, which it isn't on).
            let filled = "\(selection.filledValues) \(selection.filledValues == 1 ? "value" : "values") filled in for "
                + "\(selection.fills) \(selection.fills == 1 ? "food" : "foods")"
            text += text.isEmpty ? filled : ", " + filled
        }
        return text.isEmpty ? "nothing" : text
    }

    /// "Thu 24 Dec", "Thu 24 Dec and Fri 25 Dec", "Mon 21 Dec, Tue 22 Dec and Wed 23 Dec",
    /// "5 days (Mon 21 Dec – Fri 25 Dec)"; each day named by `dayName` where given.
    public static func dayList(_ days: [DayKey], calendar: Calendar = .current,
                               dayName: ((DayKey) -> String)? = nil) -> String {
        let sorted = Array(Set(days)).sorted()
        guard let first = sorted.first, let last = sorted.last else { return "" }
        let name: (DayKey) -> String = { day in dayName?(day) ?? shortDay(day, calendar: calendar) }
        let names = sorted.map(name)
        switch names.count {
        case 1: return names[0]
        case 2, 3: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        default: return "\(names.count) days (\(name(first)) – \(name(last)))"
        }
    }

    /// The note the next question carries after Confirm, and the line the card shows.
    public static func confirmedText(_ selection: AIProposal.Selection, skipped: [String] = [],
                                     calendar: Calendar = .current) -> String {
        var text = "Confirmed: saved " + summary(selection, calendar: calendar) + "."
        if !selection.leftOut.isEmpty {
            text += " Left out by the person: " + selection.leftOut.joined(separator: "; ") + "."
        }
        if !skipped.isEmpty {
            text += " Already there by then, so not added again: " + skipped.joined(separator: "; ") + "."
        }
        return text
    }

    public static let declinedText = "Declined: nothing from the preview was saved."
    public static let undoneText = "Undone: the person took the confirmed changes back; nothing from the preview is saved."
}
