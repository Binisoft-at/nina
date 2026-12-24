import Foundation

// Round 10 (owner answer q6, docs/AI.md → "Review before adding"): nothing Nina suggests is logged
// at once. A typed quick log, a meal photo or a check-in ends in ONE editable review – Nina's
// checked proposal (`AIAssistant.preview`) plus the lines the app found itself – that waits until
// the person taps Add (or Add to Breakfast …), Cancel, or it expires.
//
// - Items: name, brand, amount and unit, kcal / protein / carbs / fat following the amount, the
//   meal, the ✦ Estimate flag and where the food comes from (built-in, own, saved meal, a food
//   Nina made, a calorie-only line). Water lines too.
// - Edits (`LogReview+Edits.swift`): the amount (typed or − / +), the unit where the food has
//   portions, kcal and macros (a food Nina made is "edited" then – no ✦ Estimate any more; on any
//   other food the values hold for this one entry), the name of a food Nina made, the meal per
//   item or all at once, remove (with Undo in the app), and back to Nina's suggestion.
// - Totals and "left after this" per day against the plan's targets – never with Apple Health's
//   activity bonus, so the number is the same on every device.
// - Output: an `AIProposal` for `AskNinaApply` – one add-only batch, one Undo – plus the
//   calorie-only lines (`quickEntries`).
//
// Codable: the app keeps a waiting review on this device until Add, Cancel or expiry (never in
// iCloud). Pure values, no app types: the same model serves typed quick log, photos and calls.

/// Nina's suggestion as the person checks and edits it before anything is saved.
public struct LogReview: Codable, Equatable, Sendable {
    /// How the suggestion came in (the header's words, the photo slot, Add's default).
    public enum Origin: String, Codable, Sendable {
        /// Typed in Log Food or Today's bar.
        case typed
        /// A meal photo.
        case photo
        /// A check-in with Nina (spoken; often several meals at once).
        case call
    }

    /// Where an item's food comes from (its tag).
    public enum Source: String, Codable, Sendable {
        /// A built-in food.
        case builtIn
        /// One of the person's own foods or recipes.
        case own
        /// A saved meal: logged as its foods, so only its servings change here.
        case savedMeal
        /// A food Nina made: saved to the person's foods with Add.
        case new
        /// A calorie-only line ("300 kcal"): no food, only values.
        case quick

        /// "Built-in", "Yours", "Saved meal", "New", "Quick" (the ✦ Estimate tag is separate).
        public var tag: String {
            switch self {
            case .builtIn: "Built-in"
            case .own: "Yours"
            case .savedMeal: "Saved meal"
            case .new: "New"
            case .quick: "Quick"
            }
        }
    }

    /// One unit an item's amount can be given in.
    public struct Unit: Codable, Equatable, Hashable, Sendable, Identifiable {
        /// "g", "ml", "serving" or a portion's name ("slice", "Scheibe").
        public var label: String
        /// g, ml or servings in one of it.
        public var amount: Double

        public var id: String { label }

        public init(label: String, amount: Double) {
            self.label = label
            self.amount = amount
        }
    }

    /// An item as Nina suggested it: what "Edited" compares with and "Back to Nina's suggestion"
    /// restores.
    public struct Suggested: Codable, Equatable, Sendable {
        public var name: String
        public var meal: String
        public var amount: AIProposal.Amount
        public var perBase: NutrientValues

        public init(name: String, meal: String, amount: AIProposal.Amount, perBase: NutrientValues) {
            self.name = name
            self.meal = meal
            self.amount = amount
            self.perBase = perBase
        }
    }

    /// One food to log.
    public struct Item: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var brand: String
        /// A library food's id, "new:<key>" for a food Nina made, "" for a calorie-only line.
        public var food: String
        public var category: FoodCategory
        public var source: Source
        /// The app found it itself (Log Food's Understood lines), not Nina.
        public var isFound: Bool
        public var day: DayKey
        public var meal: String
        public var status: EntryStatus
        /// Minutes after midnight; nil: the meal's usual time.
        public var minutes: Int?
        public var amount: AIProposal.Amount
        /// The food's values per 100 g or 100 ml (per serving for foods counted in servings).
        public var perBase: NutrientValues
        /// The units the amount can be in (empty: the amount can't change – a calorie-only line).
        public var units: [Unit]
        /// The food's values are Nina's estimate (until the person edits them).
        public var isEstimate: Bool
        /// The person typed kcal, protein, carbs or fat.
        public var valuesEdited: Bool
        public var suggested: Suggested

        public init(id: String, name: String, brand: String = "", food: String, category: FoodCategory = .other,
                    source: Source, isFound: Bool = false, day: DayKey, meal: String, status: EntryStatus = .eaten,
                    minutes: Int? = nil, amount: AIProposal.Amount, perBase: NutrientValues, units: [Unit],
                    isEstimate: Bool = false, valuesEdited: Bool = false) {
            self.id = id
            self.name = name
            self.brand = brand
            self.food = food
            self.category = category
            self.source = source
            self.isFound = isFound
            self.day = day
            self.meal = meal
            self.status = status
            self.minutes = minutes
            self.amount = amount
            self.perBase = perBase
            self.units = units
            self.isEstimate = isEstimate
            self.valuesEdited = valuesEdited
            suggested = Suggested(name: name, meal: meal, amount: amount, perBase: perBase)
        }

        /// The values for the amount now.
        public var nutrients: NutrientValues {
            perBase.scaled(by: factor)
        }

        /// The amount in multiples of `perBase`'s basis (150 g → 1.5).
        var factor: Double {
            let basis = amount.baseUnit.basis
            return basis > 0 ? amount.text.total / basis : 0
        }

        /// The ✦ Estimate tag: Nina's values the person hasn't changed.
        public var showsEstimate: Bool { isEstimate && !valuesEdited }

        /// The amount can change (not a calorie-only line).
        public var canChangeAmount: Bool { !units.isEmpty && amount.text.total > 0 }

        /// kcal and macros can be typed: not for a saved meal (it logs several foods).
        public var canEditValues: Bool { source != .savedMeal }

        /// The name can be typed: only a food Nina made (the others are the library's).
        public var canRename: Bool { source == .new }

        /// Different from Nina's suggestion (amount, meal, name or values).
        public var isChanged: Bool {
            amount != suggested.amount || meal != suggested.meal || name != suggested.name || perBase != suggested.perBase
        }

        /// The unit the amount is in now.
        public var unitLabel: String { amount.unitLabel }
    }

    /// Water to add.
    public struct Water: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var day: DayKey
        public var milliliters: Double

        public init(id: String, day: DayKey, milliliters: Double) {
            self.id = id
            self.day = day
            self.milliliters = milliliters
        }
    }

    /// A day the review adds to: what it holds already and its targets (no activity bonus).
    public struct Day: Codable, Equatable, Sendable {
        public var day: DayKey
        /// Eaten so far (on a day ahead: eaten and planned).
        public var before: NutrientValues
        /// The plan's targets for the day; nil without goals.
        public var targets: DailyTargets?

        public init(day: DayKey, before: NutrientValues = NutrientValues(), targets: DailyTargets? = nil) {
            self.day = day
            self.before = before
            self.targets = targets
        }

        /// `before` by Nina's rule: what was eaten; on a day ahead also what is planned there.
        public static func before(eaten: NutrientValues, planned: NutrientValues, isAhead: Bool) -> NutrientValues {
            isAhead ? eaten + planned : eaten
        }
    }

    /// The job's id (the app's quick log job).
    public var id: String
    public var origin: Origin
    /// Nina's one line ("I counted the Weckerl as one piece of 80 g.").
    public var note: String
    public var items: [Item]
    public var water: [Water]
    /// The foods Nina made, as Add saves them (names and values follow the edits).
    public var foods: [AIProposal.NewFood]
    public var days: [Day]
    /// What Nina's answer left out and why (shown under the items).
    public var leftOut: [String]
    /// Where it was meant to go: the day and meal Log Food (or the photo, the call) showed.
    public var targetDay: DayKey
    public var targetMeal: String
    public var language: FoodLanguage

    public init(id: String, origin: Origin = .typed, note: String = "", items: [Item] = [], water: [Water] = [],
                foods: [AIProposal.NewFood] = [], days: [Day] = [], leftOut: [String] = [], targetDay: DayKey,
                targetMeal: String, language: FoodLanguage = .english) {
        self.id = id
        self.origin = origin
        self.note = note
        self.items = items
        self.water = water
        self.foods = foods
        self.days = days
        self.leftOut = leftOut
        self.targetDay = targetDay
        self.targetMeal = targetMeal
        self.language = language
    }

    /// Nothing left to add.
    public var isEmpty: Bool { items.isEmpty && water.isEmpty }

    public func item(_ id: String) -> Item? {
        items.first { $0.id == id }
    }

    // MARK: Building

    /// A line the app found itself, as Log Food's Understood card showed it.
    public struct Found: Equatable, Sendable {
        /// The food; nil for a calorie-only line ("300 kcal").
        public var record: FoodRecord?
        /// The amount as shown; nil for a calorie-only line.
        public var amount: AmountText?
        /// The line's values (a calorie-only line: its kcal).
        public var nutrients: NutrientValues
        /// A calorie-only line's name ("Quick entry").
        public var name: String

        public init(record: FoodRecord?, amount: AmountText?, nutrients: NutrientValues, name: String = "") {
            self.record = record
            self.amount = amount
            self.nutrients = nutrients
            self.name = name
        }
    }

    /// The review of one answer: the found lines first (as typed), then Nina's entries day by day
    /// in the person's meal order, then the water. `records`: the library foods the proposal
    /// names (by id); `source`: how the app tags a library food (built-in, own, saved meal).
    /// Found lines go to the target day and meal with `status` and the typed time (`minutes`).
    public static func build(id: String, origin: Origin = .typed, proposal: AIProposal?, found: [Found] = [],
                             records: [String: FoodRecord], source: (FoodRecord) -> Source = LogReview.source(of:),
                             targetDay: DayKey, targetMeal: String, status: EntryStatus = .eaten, minutes: Int? = nil,
                             days: [Day] = [], leftOut: [String] = [], language: FoodLanguage = .english) -> LogReview {
        var review = LogReview(id: id, origin: origin, note: proposal?.note.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                               days: days, leftOut: leftOut, targetDay: targetDay, targetMeal: targetMeal, language: language)
        for (index, line) in found.enumerated() {
            let itemID = "f\(index + 1)"
            if let record = line.record, let amount = line.amount {
                review.items.append(Item(id: itemID, name: record.displayName(language), brand: record.brand, food: record.ref.rawValue,
                                         category: record.category, source: source(record), isFound: true, day: targetDay,
                                         meal: targetMeal, status: status, minutes: minutes, amount: AIProposal.Amount(amount),
                                         perBase: record.nutrients, units: units(of: record, language: language)))
            } else {
                let name = line.name.trimmingCharacters(in: .whitespacesAndNewlines)
                review.items.append(quickItem(id: itemID, name: name.isEmpty ? "Quick entry" : name, nutrients: line.nutrients,
                                              day: targetDay, meal: targetMeal, status: status, minutes: minutes))
            }
        }
        guard let proposal else { return review }
        let made = Dictionary(proposal.foods.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var usedFoods = Set<String>()
        for day in proposal.days {
            for group in day.groups {
                for item in group.items where proposal.applies(item) {
                    if let key = item.newKey, let food = made[key] {
                        usedFoods.insert(key)
                        review.items.append(Item(id: item.id, name: food.record.displayName(language), brand: food.brand,
                                                 food: item.food, category: food.category ?? .other, source: .new, day: day.day,
                                                 meal: group.meal, status: item.status, minutes: item.minutes, amount: item.amount,
                                                 perBase: food.per100, units: units(of: food.record, language: language),
                                                 isEstimate: food.isEstimate))
                        continue
                    }
                    let record = records[item.food]
                    let basis = item.amount.baseUnit.basis
                    let total = item.amount.text.total
                    // The food's own values; without the record (it went meanwhile) from the item's.
                    let perBase = record?.nutrients ?? (total > 0 ? item.nutrients.scaled(by: basis / total) : item.nutrients)
                    let itemSource = record.map(source) ?? .own
                    review.items.append(Item(id: item.id, name: item.name, brand: item.brand, food: item.food,
                                             category: record?.category ?? FoodCategory(text: item.category), source: itemSource,
                                             day: day.day, meal: group.meal, status: item.status, minutes: item.minutes,
                                             amount: item.amount, perBase: perBase,
                                             units: record.map { units(of: $0, language: language) } ?? [Unit(label: item.amount.unitLabel,
                                                                                                                 amount: item.amount.unitAmount)],
                                             isEstimate: item.isEstimate))
                }
            }
            for water in day.water where water.isIncluded {
                review.water.append(Water(id: water.id, day: day.day, milliliters: water.milliliters))
            }
        }
        review.foods = proposal.foods.filter { usedFoods.contains($0.id) && proposal.includes(food: $0.id) }
        return review
    }

    /// A calorie-only line: one "serving" of its values, the amount fixed.
    static func quickItem(id: String, name: String, nutrients: NutrientValues, day: DayKey, meal: String,
                          status: EntryStatus, minutes: Int?) -> Item {
        Item(id: id, name: name, food: "", source: .quick, isFound: true, day: day, meal: meal, status: status, minutes: minutes,
             amount: AIProposal.Amount(AmountText(quantity: 1, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving)),
             perBase: nutrients, units: [])
    }

    /// The units of a food: its base unit, then its portions (in the food-name language).
    public static func units(of record: FoodRecord, language: FoodLanguage) -> [Unit] {
        var result = [Unit(label: record.unit.symbol, amount: 1)]
        for serving in record.servings where serving.amount > 0 {
            let label = serving.label(language)
            guard !label.isEmpty, !result.contains(where: { $0.label == label }) else { continue }
            result.append(Unit(label: label, amount: serving.amount))
        }
        return result
    }

    /// The default tag of a library food: a recipe reference counted in servings is a saved meal,
    /// another recipe or a food with a record of its own is the person's, the rest built-in.
    public static func source(of record: FoodRecord) -> Source {
        switch record.ref.kind {
        case .recipe: return record.unit == .serving ? .savedMeal : .own
        case .food: return .own
        case .catalog: return record.recordID == nil ? .builtIn : .own
        case .none: return .quick
        }
    }

    // MARK: When the review opens by itself

    /// The answer arrived while the person is still where they sent it from (the same tab or page,
    /// no sheet and no tour over it, Nina in front): the review opens at once. Otherwise it waits
    /// (the bar and the meal's row offer Review).
    public static func opensAtOnce(sentFrom: String, showing: String, sheetShowing: Bool, tourShowing: Bool,
                                   isAway: Bool) -> Bool {
        !isAway && !sheetShowing && !tourShowing && !sentFrom.isEmpty && sentFrom == showing
    }

    /// A waiting review goes after a day (a suggestion for a meal long past is no help any more).
    public static let keptFor: TimeInterval = 24 * 3600
}
