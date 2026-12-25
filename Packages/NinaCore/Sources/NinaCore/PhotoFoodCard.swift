import Foundation

// Round 10 (photo logging): the food camera's "No AI needed" card. A barcode the camera read is
// looked up – the person's own food with that barcode first, else Open Food Facts at runtime –
// and a nutrition table on the photo is read on the device (`NutritionLabelText`). Either way the
// card shows the values per 100 g (or 100 ml) and per serving, the amount to log (a serving when
// the product has one, else 100 g) and the meals to add it to. Nothing here needs AI. A Nutri-Score
// letter from Open Food Facts is shown as information only, never as a verdict on the food.
// Pure: the app looks the barcode up, builds the card and logs (App/Sources/Add/FoodCodeCard.swift).

/// The Nutri-Score letter Open Food Facts gives a product (A–E).
public enum NutriScore: String, CaseIterable, Equatable, Sendable {
    case a, b, c, d, e

    /// "A" … "E".
    public var letter: String { rawValue.uppercased() }

    /// The grade as Open Food Facts writes it ("b", "B"); nil for "unknown", "not-applicable" or
    /// anything else.
    public static func grade(_ text: String?) -> NutriScore? {
        guard let text else { return nil }
        return NutriScore(rawValue: text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    /// The card's ⓘ: what the letter is – information, not a rule.
    public static let about = "Nutri-Score compares foods of the same kind, from A to E, by their energy, sugar, salt, fat, fibre, protein and fruit or vegetables. Open Food Facts works it out from the package's values. It's information about the product, not a rule – what fits your day is up to you."
}

/// What the "No AI needed" card shows and logs.
public struct PhotoFoodCard: Equatable, Sendable {
    /// Where the values come from.
    public enum Source: Equatable, Sendable {
        /// The person's own food with this barcode.
        case own(FoodRef)
        /// Open Food Facts (ODbL), looked up by the barcode.
        case openFoodFacts
        /// The nutrition table on the photo, read on the device.
        case label(NutritionLabelText.Reading.Confidence)
    }

    public var source: Source
    /// The food as it would be saved: name, brand, unit, values per 100 g / 100 ml, servings,
    /// barcode. An own food's draft only shows (it is logged as it is).
    public var draft: FoodDraft
    public var nutriScore: NutriScore?
    /// What to check (a label value that doesn't fit the others).
    public var warnings: [String]
    /// g per ml for a drink (an own food's; 1 otherwise).
    public var density: Double

    public init(source: Source, draft: FoodDraft, nutriScore: NutriScore? = nil, warnings: [String] = [], density: Double = 1) {
        self.source = source
        self.draft = draft
        self.nutriScore = nutriScore
        self.warnings = warnings
        self.density = density > 0 ? density : 1
    }

    // MARK: Making one

    /// A product from Open Food Facts (`OpenFoodFacts.parse`, `OpenFoodFacts.nutriScore`).
    public static func product(_ draft: FoodDraft, nutriScore: NutriScore? = nil) -> PhotoFoodCard {
        PhotoFoodCard(source: .openFoodFacts, draft: draft, nutriScore: nutriScore)
    }

    /// The person's own food with the barcode: logged as it is.
    public static func own(_ record: FoodRecord) -> PhotoFoodCard {
        let draft = FoodDraft(name: record.name, nameDE: record.nameDE, brand: record.brand, category: record.category,
                              tags: record.tags, unit: record.unit, nutrients: record.nutrients, servings: record.servings,
                              barcode: record.barcode)
        return PhotoFoodCard(source: .own(record.ref), draft: draft, density: record.density)
    }

    /// A nutrition table read from the photo. The name starts empty: the person names it
    /// (`NutritionLabelText.defaultName` when they don't).
    public static func label(_ reading: NutritionLabelText.Reading, barcode: String = "") -> PhotoFoodCard {
        var draft = reading.draft(name: "", barcode: barcode)
        draft.name = ""
        return PhotoFoodCard(source: .label(reading.confidence), draft: draft, warnings: reading.warnings)
    }

    // MARK: Words

    public var isLabel: Bool {
        if case .label = source { return true }
        return false
    }

    public var isOwn: Bool {
        if case .own = source { return true }
        return false
    }

    /// "No AI needed – here's the data" / "No AI needed – read from the label".
    public var headline: String {
        isLabel ? PhotoRoute.noAINeededLabel : PhotoRoute.noAINeeded
    }

    /// A label card whose food keeps a barcode (one nobody knew – on the photo, or the one the
    /// label photo was taken for): the next scan finds it. Nil otherwise.
    public var keepsBarcodeLine: String? {
        guard isLabel, !draft.barcode.isEmpty else { return nil }
        return "Adding saves it with the barcode \(draft.barcode), so the next scan finds it at once."
    }

    /// Where the values come from, under the values: Open Food Facts' licence line as the barcode
    /// sheet shows it, "Your food", or how well the label was read.
    public var sourceLine: String {
        switch source {
        case .own: return "Your own food with this barcode."
        case .openFoodFacts:
            return "From Open Food Facts (ODbL), a free database anyone can improve. Values can be wrong – a quick look at the package helps."
        case .label(let confidence):
            switch confidence {
            case .high: return "Read from the label on your photo. Check the values against the package."
            case .medium: return "Read from the label on your photo – some lines may be missing. Check the values against the package."
            case .low: return "Read from the label on your photo, but a value doesn't fit the others. Check it before you add it."
            }
        }
    }

    /// The food with the name as typed: a typed name is the food's name in both languages (the
    /// person's own word); nothing typed keeps the product's names, a label's "Food from a label".
    public func named(_ typed: String) -> FoodDraft {
        var food = draft
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            food.name = trimmed
            food.nameDE = ""
        } else if food.name.isEmpty {
            food.name = food.nameDE.isEmpty ? NutritionLabelText.defaultName : food.nameDE
        }
        return food
    }

    /// The name shown for what's typed, in the food-name language.
    public func name(typed: String, language: FoodLanguage) -> String {
        let food = named(typed)
        return language == .german && !food.nameDE.isEmpty ? food.nameDE : food.name
    }

    // MARK: Amounts

    /// The serving the card offers first: the first one up to `largestDefault` (a whole 1 kg pack
    /// isn't one portion); nil without one.
    public var serving: Serving? {
        draft.servings.first { $0.amount > 0 && $0.amount <= Self.largestDefault }
    }

    /// The largest serving the card starts with (g or ml).
    public static let largestDefault = 400.0

    /// The amount the card starts with: one serving, else 100 g (100 ml).
    public func defaultAmount(language: FoodLanguage) -> AmountText {
        if draft.unit != .serving, let serving {
            return AmountText(quantity: 1, unitLabel: serving.label(language), unitAmount: serving.amount, baseUnit: draft.unit)
        }
        let basis = draft.unit.basis
        return AmountText(quantity: draft.unit == .serving ? 1 : basis, unitLabel: draft.unit.symbol, unitAmount: 1,
                          baseUnit: draft.unit)
    }

    /// The food as a record for the amount picker and the totals, before anything is saved (an
    /// own food: its own ref).
    public func record(name typed: String = "") -> FoodRecord {
        let ref: FoodRef
        switch source {
        case .own(let own): ref = own
        default: ref = FoodRef("photo:" + (draft.barcode.isEmpty ? "label" : draft.barcode))
        }
        let food = isOwn ? draft : named(typed)
        return FoodRecord(ref: ref, name: food.name, nameDE: food.nameDE, brand: food.brand, category: food.category,
                          unit: food.unit, density: density, nutrients: food.nutrients, servings: food.servings,
                          barcode: food.barcode, tags: food.tags, source: isLabel ? .custom : .barcode)
    }

    /// What `amount` gives (kcal and the macros, scaled from per 100).
    public func values(for amount: AmountText) -> NutrientValues {
        draft.nutrients.scaled(by: amount.total / draft.unit.basis)
    }

    // MARK: The table

    /// One line of the table: per 100 g / 100 ml and per serving (nil when not given).
    public struct Row: Equatable, Identifiable, Sendable {
        public var nutrient: Nutrient
        public var title: String
        /// Grams (kcal for energy; salt in g, from sodium).
        public var per100: Double
        /// Nil without a serving.
        public var perServing: Double?

        /// "kcal" or "g".
        public var unit: String { nutrient == .energy ? "kcal" : "g" }
        public var id: String { nutrient.rawValue }
    }

    /// The lines shown: energy, protein, carbs, fat always; sugar and salt when known.
    public static let shownNutrients: [Nutrient] = [.energy, .protein, .carbs, .fat, .sugar, .sodium]

    /// kcal, protein, carbs, fat, sugar, salt – per 100 and per serving (when there is one).
    public var rows: [Row] {
        let serving = self.serving
        return Self.shownNutrients.compactMap { nutrient -> Row? in
            let value = draft.nutrients[nutrient]
            let always: Set<Nutrient> = [.energy, .protein, .carbs, .fat]
            guard value != nil || always.contains(nutrient) else { return nil }
            let per100 = value.map { nutrient == .sodium ? Self.salt(fromSodium: $0) : $0 } ?? 0
            let perServing = draft.unit == .serving ? nil : serving.map { per100 * $0.amount / draft.unit.basis }
            return Row(nutrient: nutrient, title: Self.title(nutrient), per100: per100, perServing: perServing)
        }
    }

    /// "Energy", "Protein", "Carbs", "Fat", "Sugar", "Salt".
    public static func title(_ nutrient: Nutrient) -> String {
        switch nutrient {
        case .energy: "Energy"
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        case .sugar: "Sugar"
        case .sodium: "Salt"
        default: nutrient.rawValue
        }
    }

    /// Salt in g from sodium in mg (salt = sodium × 2.5).
    public static func salt(fromSodium milligrams: Double) -> Double {
        milligrams * 2.5 / 1000
    }

    /// "Per 100 g", "Per 100 ml".
    public var per100Title: String {
        draft.unit == .serving ? "Per serving" : "Per 100 \(draft.unit.symbol)"
    }

    /// "Per serving (30 g)" – the serving's own label carries its weight when it has one.
    public func servingTitle(language: FoodLanguage) -> String? {
        guard draft.unit != .serving, let serving else { return nil }
        let label = serving.label(language)
        if label.contains("(") { return "Per \(label)" }
        return "Per \(label) (\(NumberText.plain(serving.amount, decimals: 1)) \(draft.unit.symbol))"
    }

    // MARK: Saving

    /// The food to save before logging (an own food is logged as it is: nil). A label food keeps
    /// its "check the values" note.
    public func draftToSave(name typed: String) -> FoodDraft? {
        isOwn ? nil : named(typed)
    }
}
