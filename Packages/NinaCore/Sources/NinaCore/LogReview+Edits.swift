import Foundation

// Round 10: what the person changes in a review (`LogReview`), the totals and "left after this",
// the meal buttons, and what Add saves. Every edit takes an item's id and ignores one it doesn't
// know; amounts stay within the limits of an Ask Nina proposal (more is a typo).

extension LogReview {
    // MARK: Amount

    /// The largest amount of one item: as a proposal allows (`AIAssistant.maxBaseAmount` g or ml,
    /// `AIAssistant.maxServings` servings).
    static func largest(_ baseUnit: BaseUnit) -> Double {
        baseUnit == .serving ? AIAssistant.maxServings : AIAssistant.maxBaseAmount
    }

    /// A typed amount (in the item's unit): any number above 0, kept within the limit. False when
    /// nothing changed (not a number, 0 or less, a calorie-only line).
    @discardableResult
    public mutating func setQuantity(_ value: Double?, of id: String) -> Bool {
        guard let index = index(of: id), items[index].canChangeAmount, let value, value.isFinite, value > 0 else { return false }
        let unit = max(items[index].amount.unitAmount, 1e-9)
        let quantity = min(value, Self.largest(items[index].amount.baseUnit) / unit)
        guard quantity != items[index].amount.quantity else { return false }
        items[index].amount.quantity = quantity
        return true
    }

    /// − or +: steps that fit the unit (`MealAdjust.stepped`: 1, 5, 10 or 25 g; ½ of a portion).
    public mutating func step(_ id: String, up: Bool) {
        guard let item = item(id), item.canChangeAmount else { return }
        let kind = MealAdjust.stepKind(item.amount.text)
        setQuantity(MealAdjust.stepped(item.amount.quantity, kind: kind, up: up), of: id)
    }

    /// Whether − still changes the amount.
    public func canDecrease(_ id: String) -> Bool {
        guard let item = item(id), item.canChangeAmount else { return false }
        return MealAdjust.canDecrease(item.amount.quantity, kind: MealAdjust.stepKind(item.amount.text))
    }

    /// Whether + still changes the amount (below the limit).
    public func canIncrease(_ id: String) -> Bool {
        guard let item = item(id), item.canChangeAmount else { return false }
        return item.amount.text.total < Self.largest(item.amount.baseUnit) - 1e-9
    }

    /// Another of the food's units: the amount stays about the same – whole g or ml, portions in
    /// halves (at least ½).
    public mutating func setUnit(_ label: String, of id: String) {
        guard let index = index(of: id), let unit = items[index].units.first(where: { $0.label == label }),
              unit.label != items[index].amount.unitLabel, unit.amount > 0 else { return }
        let total = items[index].amount.text.total
        var quantity = total / unit.amount
        quantity = AmountText.isBaseLabel(unit.label) ? max(1, quantity.rounded()) : max(0.5, (quantity * 2).rounded() / 2)
        items[index].amount = AIProposal.Amount(AmountText(quantity: quantity, unitLabel: unit.label, unitAmount: unit.amount,
                                                           baseUnit: items[index].amount.baseUnit))
        let largest = Self.largest(items[index].amount.baseUnit)
        if items[index].amount.text.total > largest { items[index].amount.quantity = largest / unit.amount }
    }

    // MARK: Values

    /// The nutrients the review lets the person type.
    public static let editableNutrients: [Nutrient] = [.energy, .protein, .carbs, .fat]

    /// Closer than this to the value an item has is the same value (floating-point noise of
    /// value ÷ amount × amount).
    static let sameValue = 1e-6

    /// The text a value field shows, at its decimals (kcal whole, macros to 0.1): what typing
    /// compares with, so a field that is only tapped and left changes nothing.
    public static func fieldDecimals(_ nutrient: Nutrient) -> Int {
        nutrient == .energy ? 0 : 1
    }

    /// A value typed into a field: nil when it is what the field showed for `current` (the same
    /// at the field's decimals) or not a value at all – nothing to change then.
    public static func typedValue(_ typed: Double?, current: Double, nutrient: Nutrient) -> Double? {
        guard let typed, typed.isFinite, typed >= 0 else { return nil }
        let scale = pow(10, Double(fieldDecimals(nutrient)))
        guard (typed * scale).rounded() != (current * scale).rounded() else { return nil }
        return typed
    }

    /// A typed kcal, protein, carbs or fat for the item's amount (0 or more). A food Nina made
    /// takes it as its own value – every item of that food follows, and it is no estimate any
    /// more; any other food keeps it for this one entry. The other nutrients stay as they were.
    /// The value it has already (within a rounding hair) changes nothing – so it stays ✦ Estimate.
    @discardableResult
    public mutating func setValue(_ nutrient: Nutrient, _ value: Double?, of id: String) -> Bool {
        guard Self.editableNutrients.contains(nutrient), let index = index(of: id), items[index].canEditValues,
              let value, value.isFinite, value >= 0 else { return false }
        let factor = items[index].factor
        guard factor > 0 else { return false }
        guard abs(items[index].nutrients.value(nutrient) - value) > Self.sameValue else { return false }
        let perBase = value / factor
        if items[index].source == .new {
            let food = items[index].food
            for other in items.indices where items[other].food == food {
                items[other].perBase[nutrient] = perBase
                items[other].valuesEdited = true
            }
            if let key = AIProposal.newKey(food), let foodIndex = foods.firstIndex(where: { $0.id == key }) {
                foods[foodIndex].per100[nutrient] = perBase
                foods[foodIndex].isEstimate = false
            }
        } else {
            items[index].perBase[nutrient] = perBase
            items[index].valuesEdited = true
        }
        return true
    }

    // MARK: Name and meal

    /// A new name for a food Nina made (every item of it, and the food Add saves – in the
    /// food-name language's field). Empty text changes nothing.
    @discardableResult
    public mutating func rename(_ id: String, to text: String) -> Bool {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = index(of: id), items[index].canRename, items[index].name != name else { return false }
        let food = items[index].food
        for other in items.indices where items[other].food == food {
            items[other].name = name
        }
        if let key = AIProposal.newKey(food), let foodIndex = foods.firstIndex(where: { $0.id == key }) {
            if language == .german {
                foods[foodIndex].nameDE = name
                if foods[foodIndex].name.isEmpty { foods[foodIndex].name = name }
            } else {
                foods[foodIndex].name = name
            }
        }
        return true
    }

    public mutating func setMeal(_ meal: String, of id: String) {
        guard !meal.isEmpty, let index = index(of: id) else { return }
        items[index].meal = meal
    }

    /// Every item to one meal (the quick-add buttons "Add to Breakfast" …); days stay.
    public mutating func setAllMeals(_ meal: String) {
        guard !meal.isEmpty else { return }
        for index in items.indices { items[index].meal = meal }
    }

    /// Back to Nina's suggestion (amount, meal, name, values) – a food Nina made gets its values
    /// and name back for all its items.
    public mutating func reset(_ id: String) {
        guard let index = index(of: id) else { return }
        let suggested = items[index].suggested
        let food = items[index].food
        if items[index].source == .new {
            for other in items.indices where items[other].food == food {
                items[other].perBase = suggested.perBase
                items[other].name = suggested.name
                items[other].valuesEdited = false
            }
            if let key = AIProposal.newKey(food), let foodIndex = foods.firstIndex(where: { $0.id == key }) {
                foods[foodIndex].per100 = suggested.perBase
                foods[foodIndex].isEstimate = items[index].isEstimate
                if language == .german { foods[foodIndex].nameDE = suggested.name } else { foods[foodIndex].name = suggested.name }
            }
        } else {
            items[index].perBase = suggested.perBase
            items[index].valuesEdited = false
        }
        items[index].amount = suggested.amount
        items[index].meal = suggested.meal
    }

    // MARK: Removing

    /// What `remove` took out, for its Undo.
    public struct Removed: Equatable, Sendable {
        public var item: Item?
        public var water: Water?
        public var index: Int
        /// The food Nina made that went with its last item.
        public var food: AIProposal.NewFood?
        public var foodIndex: Int?
    }

    /// Takes an item or a water line out; nil when the id isn't there.
    @discardableResult
    public mutating func remove(_ id: String) -> Removed? {
        if let index = index(of: id) {
            let item = items.remove(at: index)
            var removed = Removed(item: item, water: nil, index: index)
            if let key = AIProposal.newKey(item.food), !items.contains(where: { $0.food == item.food }),
               let foodIndex = foods.firstIndex(where: { $0.id == key }) {
                removed.food = foods.remove(at: foodIndex)
                removed.foodIndex = foodIndex
            }
            return removed
        }
        if let index = water.firstIndex(where: { $0.id == id }) {
            return Removed(item: nil, water: water.remove(at: index), index: index)
        }
        return nil
    }

    /// Puts back what `remove` took out, where it was.
    public mutating func restore(_ removed: Removed) {
        if let item = removed.item, index(of: item.id) == nil {
            items.insert(item, at: min(removed.index, items.count))
        }
        if let water = removed.water, !self.water.contains(where: { $0.id == water.id }) {
            self.water.insert(water, at: min(removed.index, self.water.count))
        }
        if let food = removed.food, !foods.contains(where: { $0.id == food.id }) {
            foods.insert(food, at: min(removed.foodIndex ?? foods.count, foods.count))
        }
    }

    /// Water in ml (1 … `AIAssistant.maxWater`).
    public mutating func setWater(_ milliliters: Double?, of id: String) {
        guard let milliliters, milliliters.isFinite, let index = water.firstIndex(where: { $0.id == id }) else { return }
        water[index].milliliters = min(max(milliliters.rounded(), 1), AIAssistant.maxWater)
    }

    func index(of id: String) -> Int? {
        items.firstIndex { $0.id == id }
    }

    // MARK: Totals

    /// Everything the review adds.
    public var totals: NutrientValues {
        NutrientValues.sum(items.map(\.nutrients))
    }

    public func totals(on day: DayKey) -> NutrientValues {
        NutrientValues.sum(items.filter { $0.day == day }.map(\.nutrients))
    }

    /// The days it adds to, in order.
    public var reviewDays: [DayKey] {
        Array(Set(items.map(\.day) + water.map(\.day))).sorted()
    }

    /// What is left of a day's targets after this (negative: over).
    public struct Left: Equatable, Sendable {
        public var energy: Double
        public var protein: Double
        public var carbs: Double
        public var fat: Double
        /// The day's protein target (0: none set).
        public var proteinTarget: Double
    }

    /// Nil without targets for the day (or none for energy). In whole numbers: what is left before
    /// as shown minus the review's total as shown, so "Total 844 kcal" with 1,190 left reads "346
    /// left after this" (from the exact values, 1,190.4 − 843.6 showed "347") – as `DayEffect` does.
    public func left(on day: DayKey) -> Left? {
        guard let info = days.first(where: { $0.day == day }), let targets = info.targets, targets.energy > 0 else { return nil }
        let added = totals(on: day)
        func shown(_ target: Double, _ before: Double, _ adding: Double) -> Double {
            let left = (target - before).rounded() - adding.rounded()
            return left == 0 ? 0 : left // never −0 (0.3 kcal over, a 0.2 kcal tea): it shows as "-0 kcal left"
        }
        return Left(energy: shown(targets.energy, info.before.energy, added.energy),
                    protein: shown(targets.protein, info.before.protein, added.protein),
                    carbs: shown(targets.carbs, info.before.carbs, added.carbs),
                    fat: shown(targets.fat, info.before.fat, added.fat), proteinTarget: targets.protein)
    }

    /// "812 kcal left after this · 40 g protein to go", "120 kcal over after this" – in the app's
    /// number formats.
    public static func leftText(_ left: Left, energy: (Double) -> String, number: (Double) -> String) -> String {
        guard left.energy >= 0 else { return "\(energy(-left.energy)) over after this" }
        var text = "\(energy(left.energy)) left after this"
        if left.proteinTarget > 0, left.protein >= 0.5 {
            text += " · \(number(left.protein)) g protein to go"
        }
        return text
    }

    // MARK: Meals

    /// The items go to more than one meal or day (or it was a check-in): Add keeps each item's
    /// own meal, and the meal buttons put everything into one.
    public var keepsOwnMeals: Bool {
        if origin == .call { return true }
        return Set(items.map { "\($0.day.rawValue)|\($0.meal)" }).count > 1
    }

    /// The meal the quick-add buttons put first: where every item is, else the target meal.
    public var suggestedMeal: String {
        let meals = Set(items.map(\.meal))
        if meals.count == 1, let only = meals.first { return only }
        return targetMeal
    }

    /// The quick-add buttons' order: the suggested meal first, then the others as the person has
    /// them.
    public static func mealButtons(_ slots: [String], suggested: String) -> [String] {
        guard slots.contains(suggested) else { return slots }
        return [suggested] + slots.filter { $0 != suggested }
    }

    /// "3 foods", "1 food", "2 foods and water".
    public var countText: String {
        let foods = items.count == 1 ? "1 food" : "\(items.count) foods"
        guard !water.isEmpty else { return foods }
        return items.isEmpty ? "Water" : foods + " and water"
    }

    // MARK: What Add saves

    /// A calorie-only line as Add saves it (no food).
    public struct QuickEntry: Equatable, Sendable {
        public var name: String
        public var nutrients: NutrientValues
        public var day: DayKey
        public var meal: String
        public var status: EntryStatus
        public var minutes: Int?
    }

    /// The calorie-only lines (`AskNinaApply` logs them as quick entries).
    public var quickEntries: [QuickEntry] {
        items.filter { $0.source == .quick }.map { item in
            QuickEntry(name: item.name, nutrients: item.nutrients, day: item.day, meal: item.meal, status: item.status,
                       minutes: item.minutes)
        }
    }

    /// The proposal Add hands to `AskNinaApply`: the foods Nina made (with the person's names and
    /// values), then each day's items grouped by meal in the person's order, then the water. A
    /// value typed for a library food rides along as the entry's own values (`customNutrients`).
    /// Calorie-only lines aren't in it (`quickEntries`).
    public func proposal(id: String? = nil, meals: [MealSlot]) -> AIProposal {
        let order = Dictionary(meals.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var days: [DayKey: AIProposal.Day] = [:]
        for item in items where item.source != .quick {
            var day = days[item.day] ?? emptyDay(item.day)
            let custom = item.valuesEdited && item.source != .new ? item.nutrients : nil
            let entry = AIProposal.Item(id: item.id, name: item.name, brand: item.brand, food: item.food,
                                        category: item.category.rawValue, amount: item.amount, nutrients: item.nutrients,
                                        requestedStatus: item.status, status: item.status, minutes: item.minutes,
                                        isEstimate: item.showsEstimate, customNutrients: custom)
            if let index = day.groups.firstIndex(where: { $0.meal == item.meal }) {
                day.groups[index].items.append(entry)
            } else {
                let slot = meals.first { $0.id == item.meal }
                day.groups.append(AIProposal.Group(meal: item.meal, name: slot?.name ?? item.meal, emoji: slot?.emoji ?? "",
                                                   items: [entry]))
            }
            days[item.day] = day
        }
        for water in water {
            var day = days[water.day] ?? emptyDay(water.day)
            day.water.append(AIProposal.Water(id: water.id, milliliters: water.milliliters))
            days[water.day] = day
        }
        let sorted = days.values.sorted { $0.day < $1.day }.map { day -> AIProposal.Day in
            var copy = day
            copy.groups.sort { (order[$0.meal] ?? Int.max) < (order[$1.meal] ?? Int.max) }
            return copy
        }
        let used = Set(items.compactMap { AIProposal.newKey($0.food) })
        return AIProposal(id: id ?? self.id, note: note, foods: foods.filter { used.contains($0.id) }, days: sorted)
    }

    private func emptyDay(_ day: DayKey) -> AIProposal.Day {
        let info = days.first { $0.day == day }
        return AIProposal.Day(day: day, goalEnergy: info?.targets?.energy ?? 0, goalProtein: info?.targets?.protein ?? 0,
                              before: info?.before ?? NutrientValues())
    }
}
