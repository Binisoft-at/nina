import Foundation
import BinisoftKitCore

// Build 85: filling in what a food lacks. propose_changes takes `food_fills` – for foods already
// in the library (the person's own and the built-in ones) the missing values of the tracked
// nutrients (fiber, sugar, saturated fat, salt, potassium, calcium, iron, magnesium, zinc, vitamins
// C, D, E, B12, folate) per 100 g or 100 ml. The rules (docs/AI.md → Filling in vitamins and
// minerals):
// - Only what is empty is filled: a value the food has is never overwritten, whoever typed it.
// - Only the tracked nutrients, never energy or the macros, within sane ranges per 100 g.
// - Foods counted per 100 g or 100 ml only: a saved meal's or recipe's values come from its foods.
// - Up to 20 foods per proposal; each is a line of the preview ("Fill in 8 values for Skyr …")
//   that Confirm saves in the same batch with the same Undo. The added values are marked as Nina's
//   estimate in the food's notes (`estimateNote`). A built-in food gets them in its own version
//   (the one "Customize…" makes), so it carries them without a copy.

extension AIAssistant {
    /// What a food fill may add, and what Nina asks for with every new food: the nutrients Nina's
    /// markers and score read beyond energy and the macros.
    public static let fillableNutrients: [Nutrient] = [
        .fiber, .sugar, .saturatedFat, .sodium,
        .potassium, .calcium, .iron, .magnesium, .zinc,
        .vitaminC, .vitaminD, .vitaminE, .vitaminB12, .folate,
    ]

    /// Foods per proposal.
    public static let maxFills = 20

    /// More than this per 100 g (or 100 ml) is a typo, not a food – a little above the richest
    /// foods in food tables (pure salt, dried herbs, liver, fortified yeast, wheat germ oil).
    public static func fillMaximum(_ nutrient: Nutrient) -> Double {
        switch nutrient {
        case .fiber, .sugar, .saturatedFat: 100
        case .sodium: 40_000
        case .potassium: 15_000
        case .calcium: 5_000
        case .iron: 200
        case .magnesium: 1_500
        case .zinc: 100
        case .vitaminC: 3_000
        case .vitaminD: 300
        case .vitaminE: 300
        case .vitaminB12: 200
        case .folate: 5_000
        default: 0
        }
    }

    // MARK: Schema

    static var fillSchema: AIJSON {
        let per100 = objectSchema(fillableNutrients.map { nutrient in
            (key(for: nutrient), numberSchema(nil, minimum: 0, maximum: fillMaximum(nutrient)))
        }, required: [])
        return objectSchema([
            ("food", stringSchema("A food id from search_foods, get_days or get_frequent_foods (not a saved meal or recipe).",
                                  minLength: 1, maxLength: 80)),
            ("per_100", per100),
        ], required: ["food", "per_100"])
    }

    // MARK: Checking

    /// Checks the fills against the foods as they are: only empty values, only tracked nutrients,
    /// in range. Each food once; at most `maxFills`.
    static func checkedFills(_ fills: [ProposalInput.Fill], world: ProposalWorld) -> (fills: [AIProposal.FoodFill], notes: [String]) {
        var notes: [String] = []
        var result: [AIProposal.FoodFill] = []
        var seen = Set<String>()
        for (index, fill) in fills.enumerated() {
            guard let record = world.foods[fill.food] else {
                notes.append("Fill \(index + 1): \"\(fill.food)\" is not a food id from search_foods, get_days or "
                             + "get_frequent_foods – left out.")
                continue
            }
            let name = record.displayName(world.language)
            guard record.ref.kind == .catalog || record.ref.kind == .food else {
                notes.append("\(name) is a saved meal or recipe: its values come from its foods – fill in those instead.")
                continue
            }
            guard record.unit != .serving else {
                notes.append("\(name) is counted per serving – its values can't be filled in per 100 g.")
                continue
            }
            guard seen.insert(record.ref.rawValue).inserted else {
                notes.append("\(name) is listed twice – the second fill is left out.")
                continue
            }
            guard result.count < maxFills else {
                notes.append("\(name): left out – Nina fills in at most \(maxFills) foods at once.")
                continue
            }
            var added = NutrientValues()
            var known: [Nutrient] = []
            var outside: [String] = []
            for nutrient in Nutrient.allCases {
                guard let value = fill.per100[nutrient] else { continue }
                guard fillableNutrients.contains(nutrient) else {
                    outside.append(nutrientWord(nutrient))
                    continue
                }
                if record.nutrients[nutrient] != nil {
                    known.append(nutrient)
                    continue
                }
                if let problem = fillProblem(nutrient, value: value, record: record, added: added) {
                    notes.append("\(name): \(problem) – left out.")
                    continue
                }
                added[nutrient] = (value * 1000).rounded() / 1000
            }
            if !outside.isEmpty {
                notes.append("\(name): \(list(outside)) can't be filled in – only fiber, sugar, saturated fat, salt, vitamins and minerals.")
            }
            if !known.isEmpty {
                let names = list(known.map(nutrientWord))
                notes.append("\(name): \(names) \(known.count == 1 ? "is" : "are") known already – kept as \(known.count == 1 ? "it is" : "they are").")
            }
            guard !added.isEmpty else {
                if known.isEmpty, outside.isEmpty { notes.append("\(name): nothing to fill in – left out.") }
                continue
            }
            result.append(AIProposal.FoodFill(id: "fill:\(result.count + 1)", food: record.ref.rawValue, name: name,
                                              brand: record.brand, isBuiltIn: record.ref.kind == .catalog && record.recordID == nil,
                                              unit: record.unit, values: added))
        }
        return (result, notes)
    }

    /// A value that can't be right per 100 g, given what the food has (and what this fill adds).
    static func fillProblem(_ nutrient: Nutrient, value: Double, record: FoodRecord, added: NutrientValues) -> String? {
        let unit = nutrient.measure.symbol
        let per = "per 100 \(record.unit.symbol)"
        guard value.isFinite, value >= 0 else { return "\(nutrientWord(nutrient)) below 0" }
        if value > fillMaximum(nutrient) {
            return "\(NumberText.plain(value, decimals: 1)) \(unit) \(nutrientWord(nutrient)) \(per) is out of range"
        }
        if nutrient == .sugar, let carbs = record.nutrients[.carbs], value > carbs + 0.5 {
            return "more sugar than carbs (\(NumberText.plain(carbs, decimals: 1)) g)"
        }
        if nutrient == .saturatedFat, let fat = record.nutrients[.fat], value > fat + 0.5 {
            return "more saturated fat than fat (\(NumberText.plain(fat, decimals: 1)) g)"
        }
        if nutrient == .fiber, record.nutrients.protein + record.nutrients.fat + value > 105 {
            return "fiber with its protein and fat comes to more than 100 g \(per)"
        }
        return nil
    }

    /// "calcium, iron and zinc".
    static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }

    // MARK: Text

    /// "Fill in 8 values for Skyr, Oats and 2 more foods" (the preview's line; nil without fills).
    public static func fillsTitle(_ fills: [AIProposal.FoodFill]) -> String? {
        guard !fills.isEmpty else { return nil }
        let values = fills.reduce(0) { $0 + $1.values.known.count }
        let names = fills.map(\.name)
        let shown = names.count <= 3 ? list(names)
            : names.prefix(2).joined(separator: ", ") + " and \(names.count - 2) more foods"
        return "Fill in \(values) \(values == 1 ? "value" : "values") for \(shown)"
    }

    /// "vitamin C 12 mg · iron 0.4 mg · zinc 1.1 mg" – what one fill adds, per 100 g.
    public static func fillDetail(_ values: NutrientValues) -> String {
        values.known.map { nutrient in
            let shown = nutrient == .sodium ? (values.salt ?? 0) : values.value(nutrient)
            let unit = nutrient == .sodium ? "g" : nutrient.measure.symbol
            return "\(nutrientWord(nutrient)) \(NumberText.plain(shown, decimals: shown < 1 ? 2 : 1)) \(unit)"
        }
        .joined(separator: " · ")
    }

    /// A nutrient in a sentence: "salt" for sodium, "Vitamin C" as it is, the rest in lower case.
    static func nutrientWord(_ nutrient: Nutrient) -> String {
        if nutrient == .sodium { return "salt" }
        return nutrient.title.hasPrefix("Vitamin") ? nutrient.title : nutrient.title.lowercased()
    }

    /// The line that marks filled-in values as Nina's estimate, in the food's notes.
    public static let estimatePrefix = "✦ Estimated by Nina: "

    /// The food's notes with the nutrients Nina filled in named on the estimate line (one line,
    /// the names in Nina's nutrient order, kept from an earlier fill).
    public static func estimateNote(_ notes: String, adding nutrients: [Nutrient]) -> String {
        guard !nutrients.isEmpty else { return notes }
        var lines = notes.components(separatedBy: "\n")
        let old = lines.firstIndex { $0.hasPrefix(estimatePrefix) }
        var named = Set(nutrients)
        if let old { named.formUnion(estimatedNutrients(inNotes: lines[old])) }
        let names = Nutrient.allCases.filter(named.contains).map(nutrientWord)
        let line = estimatePrefix + names.joined(separator: ", ") + " (typical values from food tables – check them against the label)"
        if let old {
            lines[old] = line
        } else {
            if lines.count == 1, lines[0].isEmpty { lines = [] }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    /// The nutrients a food's notes name as Nina's estimate.
    public static func estimatedNutrients(inNotes notes: String) -> [Nutrient] {
        guard let line = notes.components(separatedBy: "\n").first(where: { $0.hasPrefix(estimatePrefix) }) else { return [] }
        let body = line.dropFirst(estimatePrefix.count).split(separator: "(").first.map(String.init) ?? ""
        let names = body.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        return Nutrient.allCases.filter { nutrient in
            names.contains(nutrientWord(nutrient).lowercased())
        }
    }
}

extension AIAssistant.ProposalInput {
    /// One food of `food_fills`: its id and the values to add per 100 g.
    public struct Fill: Equatable, Sendable {
        public var food: String
        public var per100: NutrientValues

        public init(food: String, per100: NutrientValues) {
            self.food = food
            self.per100 = per100
        }
    }
}

extension AIProposal {
    /// Missing values filled in for a food already in the library.
    public struct FoodFill: Codable, Equatable, Sendable, Identifiable {
        /// "fill:1".
        public var id: String
        /// The food's id (`FoodRef` raw value).
        public var food: String
        public var name: String
        public var brand: String
        /// A built-in food without an own version yet: Confirm makes one (as "Customize…" does).
        public var isBuiltIn: Bool
        public var unit: BaseUnit
        /// Only the values to add, per 100 g or 100 ml.
        public var values: NutrientValues
        public var isIncluded: Bool

        public init(id: String, food: String, name: String, brand: String = "", isBuiltIn: Bool = false,
                    unit: BaseUnit = .gram, values: NutrientValues, isIncluded: Bool = true) {
            self.id = id
            self.food = food
            self.name = name
            self.brand = brand
            self.isBuiltIn = isBuiltIn
            self.unit = unit
            self.values = values
            self.isIncluded = isIncluded
        }
    }

    /// The fills Confirm saves (ticked).
    public var appliedFills: [FoodFill] { fills.filter(\.isIncluded) }
}
