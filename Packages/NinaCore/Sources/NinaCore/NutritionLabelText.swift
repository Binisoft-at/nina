import Foundation

// Round 10 (photo logging): a nutrition table read from a photo, on the device, without AI. The
// camera's text recognition gives lines (or boxes, put back into rows by `rows(_:)`); this reads an
// EU table ("Nährwerte / Nutrition declaration per 100 g / 100 ml") in German and English (and the
// usual French, Italian and Dutch words of multilingual packs): energy in kJ and kcal, fat, of
// which saturates (mono-, polyunsaturates, trans), carbohydrate, of which sugars, fibre, protein,
// salt (sodium = salt ÷ 2.5) or sodium, decimal commas, a "per portion" column next to the 100 g
// one, %RI columns – and a US "Nutrition Facts" panel (per serving, turned into per 100 g with
// the serving size). The result is per 100 g or 100 ml, with the portion the label names and a
// confidence; it needs energy and at least three of the main lines, else it is nil. Values are
// checked against each other (kJ and kcal, the macros' energy, sugar within carbohydrate) – a
// mismatch is a warning, never a silent fix. The person always sees and can edit the values.

/// A nutrition table read from text recognition.
public enum NutritionLabelText {
    /// The main lines besides energy (salt as sodium); `read` needs `minimumLines` of them.
    public static let mainLines: [Nutrient] = [.fat, .saturatedFat, .carbs, .sugar, .fiber, .protein, .sodium]
    public static let minimumLines = 3
    /// The name of a food made from a label whose name wasn't read.
    public static let defaultName = "Food from a label"
    public static let notes = "Read from the label. Check the values against the package."

    /// What was read.
    public struct Reading: Equatable, Sendable {
        public enum Confidence: Int, Comparable, Sendable {
            /// A value doesn't fit the others (see `warnings`).
            case low
            /// The minimum, or per 100 g wasn't printed where it was read and is assumed.
            case medium
            /// Six or more main lines that fit together.
            case high

            public static func < (lhs: Confidence, rhs: Confidence) -> Bool { lhs.rawValue < rhs.rawValue }
        }

        /// Per 100 g or 100 ml (`unit`); sodium in mg.
        public var per100: NutrientValues
        public var unit: BaseUnit
        /// One portion as the label names it, in g or ml.
        public var portion: Double?
        public var portionName: PortionName?
        /// The lines read, in the label's order (energy first; salt as sodium).
        public var lines: [Nutrient]
        /// The main lines not read ("type them in").
        public var missing: [Nutrient]
        public var confidence: Confidence
        /// "The calories don't fit the fat, carbohydrate and protein – check the values."
        public var warnings: [String]
        /// The label gave values per serving (a US panel, or a table with only a per-portion
        /// column); `per100` is worked out from the serving size.
        public var fromServing: Bool

        public init(per100: NutrientValues, unit: BaseUnit = .gram, portion: Double? = nil, portionName: PortionName? = nil,
                    lines: [Nutrient] = [], missing: [Nutrient] = [], confidence: Confidence = .medium, warnings: [String] = [],
                    fromServing: Bool = false) {
            self.per100 = per100
            self.unit = unit
            self.portion = portion
            self.portionName = portionName
            self.lines = lines
            self.missing = missing
            self.confidence = confidence
            self.warnings = warnings
            self.fromServing = fromServing
        }

        /// The portion as a food's serving: "portion (30 g)" / "Portion (30 g)".
        public var serving: Serving? {
            guard let portion, portion > 0 else { return nil }
            let name = portionName ?? .portion
            let amount = "\(NumberText.plain(portion, decimals: 1)) \(unit.symbol)"
            return Serving(en: "\(name.en) (\(amount))", de: "\(name.de) (\(amount))", amount: portion)
        }

        /// The values as a food for the person to check before saving.
        public func draft(name: String, nameDE: String = "", brand: String = "", barcode: String = "") -> FoodDraft {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return FoodDraft(name: trimmed.isEmpty ? NutritionLabelText.defaultName : trimmed, nameDE: nameDE, brand: brand,
                             unit: unit, nutrients: per100, servings: serving.map { [$0] } ?? [],
                             barcode: barcode.filter { $0.isASCII && $0.isNumber }, notes: NutritionLabelText.notes)
        }
    }

    /// A portion's name in English and German.
    public struct PortionName: Equatable, Hashable, Sendable {
        public var en: String
        public var de: String

        public init(en: String, de: String) {
            self.en = en
            self.de = de
        }

        public static let portion = PortionName(en: "portion", de: "Portion")
    }

    // MARK: Reading

    /// The table in recognised text, one line per row.
    public static func read(_ text: String) -> Reading? {
        read(lines: text.components(separatedBy: .newlines))
    }

    /// The table in recognised boxes (`rows(_:)` first).
    public static func read(boxes: [TextBox]) -> Reading? {
        read(lines: rows(boxes))
    }

    /// The table in its rows, top to bottom. A line in the linear format ("Brennwert 1046 kJ /
    /// 250 kcal; Fett 9 g, davon gesättigte Fettsäuren 5,2 g; …") is read in its parts; lines above
    /// the table's heading ("Nährwerte pro 100 g") don't count – an ingredient list there
    /// ("…, Eiweiß 2 g") isn't the table.
    public static func read(lines: [String]) -> Reading? {
        var rows = lines.flatMap(linearParts).map(Row.init)
        merge(&rows)
        if let heading = headingIndex(rows) { rows = Array(rows[heading...]) }
        let layout = Layout(rows)
        if layout.isServingPanel, (layout.portion ?? 0) <= 0 { return nil }
        let perPortion = layout.isServingPanel || layout.isPortionTable

        // Per 100 g (or per serving on a US panel, per portion on a table with only that column) as printed.
        var read = Values()
        for row in rows {
            guard let line = row.line, line != .skip else { continue }
            read.take(row, line: line, column: layout.column, servingPanel: layout.isServingPanel)
        }
        guard var energy = read.kilocalories ?? read.kilojoules.map(Energy.kilocalories(fromKilojoules:)) else { return nil }
        var warnings: [String] = []
        var grams = read.grams
        var sodium = read.salt.map(NutrientValues.sodium(fromSalt:)) ?? read.sodium

        // A US panel or a table per portion only: per serving → per 100 g.
        if perPortion, let serving = layout.portion, serving > 0 {
            let factor = 100 / serving
            energy *= factor
            grams = grams.mapValues { $0 * factor }
            sodium = sodium.map { $0 * factor }
        }

        // What can't be right per 100 g is left out, and said.
        if energy > 900 {
            if let kilojoules = read.kilojoules, Energy.kilocalories(fromKilojoules: kilojoules) <= 900, !perPortion {
                energy = Energy.kilocalories(fromKilojoules: kilojoules)
            } else {
                return nil
            }
        }
        if let kilocalories = read.kilocalories, let kilojoules = read.kilojoules, !layout.isServingPanel {
            let fromJoules = Energy.kilocalories(fromKilojoules: kilojoules)
            if abs(fromJoules - kilocalories) > max(3, kilocalories * 0.06) {
                warnings.append("kJ and kcal don't match – check the energy.")
            }
        }
        for (nutrient, value) in grams where value > 100.5 {
            grams[nutrient] = nil
            warnings.append("\(nutrient.title) was left out – more than 100 g in 100 g can't be right.")
        }
        if let value = sodium, value > 40_000 {
            sodium = nil
            warnings.append("Salt was left out – more than 100 g in 100 g can't be right.")
        }

        var values = NutrientValues([.energy: energy])
        for (nutrient, value) in grams { values[nutrient] = value }
        if let sodium { values[.sodium] = sodium }
        let lines = Nutrient.label.filter { values[$0] != nil } + [.monoFat, .polyFat, .transFat, .cholesterol].filter { values[$0] != nil }
        let main = mainLines.filter { values[$0] != nil }
        guard main.count >= minimumLines else { return nil }
        warnings += checks(values, servingPanel: layout.isServingPanel)

        let confidence: Reading.Confidence
        if !warnings.isEmpty {
            confidence = .low
        } else if layout.assumesPer100 || layout.isPortionTable || main.count < 6 {
            confidence = .medium
        } else {
            confidence = .high
        }
        return Reading(per100: values, unit: layout.unit, portion: layout.portion, portionName: layout.portionName,
                       lines: lines, missing: mainLines.filter { values[$0] == nil }, confidence: confidence,
                       warnings: warnings, fromServing: perPortion)
    }

    // MARK: The linear format and the heading

    /// Words that start an ingredient or allergen list: such a line is never cut into parts.
    static let ingredientWords: Set<String> = [
        "zutaten", "ingredients", "ingredienti", "ingredientes", "ingredienten", "allergene", "allergens",
    ]

    /// A line in its parts when it is in the linear format – cut at ";" and "•", and at ",", "."
    /// or ":" after a word or unit and before the next word ("9 g, davon …", "pro 100 g: Brennwert …")
    /// – and at least two parts are nutrient lines with a value. Any other line stays whole, so a
    /// table's row ("Fett 1,5 g 2,3 g"), a decimal comma and an ingredient list never change.
    static func linearParts(_ line: String) -> [String] {
        let characters = Array(line)
        var parts: [String] = []
        var current = ""
        for (index, character) in characters.enumerated() {
            if character == ";" || character == "•" {
                parts.append(current)
                current = ""
                continue
            }
            if character == "," || character == "." || character == ":" {
                let before = index > 0 ? characters[index - 1] : " "
                var next = index + 1
                while next < characters.count, characters[next] == " " { next += 1 }
                let spaced = next > index + 1
                if before.isLetter || before == ")", spaced, next < characters.count, characters[next].isLetter {
                    parts.append(current)
                    current = ""
                    continue
                }
            }
            current.append(character)
        }
        parts.append(current)
        let pieces = parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard pieces.count > 1 else { return [line] }
        let rows = pieces.map(Row.init)
        if rows.contains(where: { row in row.words.contains(where: ingredientWords.contains) }) { return [line] }
        let valued = rows.filter { row in
            guard let line = row.line, line != .skip else { return false }
            return !row.values.isEmpty
        }
        return valued.count >= 2 ? pieces : [line]
    }

    /// The words of a table's heading ("Nährwerte", "Nutrition information", "Typical values").
    static let headingWords: Set<String> = [
        "nahrwerte", "nahrwert", "nahrwertangaben", "nahrwertinformation", "nahrwertinformationen", "nahrwerttabelle",
        "nutrition", "nutritional", "valeurs", "valori", "voedingswaarden", "voedingswaarde", "typical", "durchschnittliche",
    ]

    /// The table's heading: the first row without a line that names "100 g" or a heading word
    /// and has the table's lines below it. A footnote ("Nährwerte können schwanken") isn't one.
    static func headingIndex(_ rows: [Row]) -> Int? {
        rows.indices.first { index in
            let row = rows[index]
            guard row.line == nil else { return false }
            let named = row.words.contains(where: headingWords.contains) || markers(row.tokens).contains(where: \.isHundred)
            return named && rows[(index + 1)...].contains { below in
                guard let line = below.line else { return false }
                return line != .skip
            }
        }
    }

    /// The values against each other: the macros' energy (EU: 4 kcal/g protein and carbohydrate,
    /// 9 fat, 2 fibre; a US panel's carbohydrate includes the fibre), sugar within carbohydrate,
    /// saturates within fat, at most 100 g in 100 g.
    static func checks(_ values: NutrientValues, servingPanel: Bool) -> [String] {
        var warnings: [String] = []
        if let protein = values[.protein], let carbs = values[.carbs], let fat = values[.fat] {
            let fiber = values[.fiber] ?? 0
            let available = servingPanel ? max(0, carbs - fiber) : carbs
            let computed = 4 * protein + 4 * available + 9 * fat + 2 * fiber
            if abs(computed - values.energy) > max(20, values.energy * 0.15) {
                warnings.append("The calories don't fit the fat, carbohydrate and protein – check the values.")
            }
        }
        if let sugar = values[.sugar], let carbs = values[.carbs], sugar > carbs + 0.05 {
            warnings.append("Sugar is more than the carbohydrate – check both.")
        }
        if let saturated = values[.saturatedFat], let fat = values[.fat], saturated > fat + 0.05 {
            warnings.append("Saturated fat is more than the fat – check both.")
        }
        let total = [Nutrient.protein, .carbs, .fat, .fiber].reduce(0) { $0 + (values[$1] ?? 0) } + (values.salt ?? 0)
        if total > 105 {
            warnings.append("The values add up to more than 100 g – check them.")
        }
        return warnings
    }
}

// MARK: - Rows

extension NutritionLabelText {
    /// What one row of the table is.
    enum Line: Equatable, Sendable {
        case energy
        case nutrient(Nutrient)
        case salt
        /// A line Nina doesn't take (starch, polyols, "includes added sugars") or an ingredient list.
        case skip
    }

    /// One row: its label words, the units named in the label ("Energie (kJ/kcal)"), and its
    /// numbers with their units (percentages left out: the %RI column).
    struct Row {
        var tokens: [Token]
        var words: [String]
        var labelUnits: [Unit]
        var values: [(raw: String, unit: Unit?)]
        var line: Line?

        init(_ text: String) {
            tokens = NutritionLabelText.tokens(text)
            let firstNumber = tokens.firstIndex { $0.kind == .number } ?? tokens.count
            words = []
            labelUnits = []
            for token in tokens[..<firstNumber] where token.kind == .word {
                if let unit = token.unit { labelUnits.append(unit) } else { words.append(token.text) }
            }
            values = []
            var index = firstNumber
            while index < tokens.count {
                let token = tokens[index]
                guard token.kind == .number else {
                    index += 1
                    continue
                }
                var raw = token.text
                var next = index + 1
                // "8 400 kJ", "1 046 kJ": a space between thousands.
                if raw.count <= 2, raw.allSatisfy(\.isNumber), next + 1 < tokens.count, tokens[next].kind == .number,
                   tokens[next].text.count == 3, tokens[next].text.allSatisfy(\.isNumber), tokens[next + 1].unit == .kilojoule {
                    raw += tokens[next].text
                    next += 1
                }
                if next < tokens.count, tokens[next].kind == .percent {
                    index = next + 1
                    continue
                }
                if next < tokens.count, let unit = tokens[next].unit {
                    values.append((raw, unit))
                    index = next + 1
                    continue
                }
                values.append((raw, nil))
                index = next
            }
            line = NutritionLabelText.line(words: words, labelUnits: labelUnits, values: values)
        }

        var hasEnergyUnits: Bool {
            values.contains { $0.unit == .kilojoule || $0.unit == .kilocalorie }
        }
    }

    /// A label row with no numbers takes the numbers of the row below when that row has no label
    /// ("Fett" / "3,2 g") or only the rest of a label that ran onto the next line ("davon
    /// gesättigte" / "Fettsäuren 5,2 g"); an energy row with only kJ takes a kcal row below it.
    static func merge(_ rows: inout [Row]) {
        var index = 0
        while index + 1 < rows.count {
            let row = rows[index]
            let next = rows[index + 1]
            let nextIsValues = next.words.isEmpty && !next.values.isEmpty
            let nextEndsTheLabel = row.values.isEmpty && next.line == nil && !next.values.isEmpty && next.words.count <= 2
                && NutritionLabelText.markers(next.tokens).isEmpty
            if let line = row.line, line != .skip, nextIsValues || nextEndsTheLabel {
                let joins = row.values.isEmpty
                    || (line == .energy && next.hasEnergyUnits && !row.values.contains { $0.unit == next.values.first?.unit })
                if joins {
                    rows[index].values += next.values
                    rows[index].labelUnits += next.labelUnits
                    rows.remove(at: index + 1)
                    continue
                }
            }
            index += 1
        }
    }

    // MARK: Words

    enum Category: Hashable { case energy, mono, poly, trans, saturated, sugar, carbs, fiber, protein, fat, salt, sodium, cholesterol }

    static let skipWords: Set<String> = [
        "zutaten", "ingredients", "ingredienti", "ingredientes", "ingredienten", "mehrwertige", "polyole", "polyols",
        "polioli", "starke", "starch", "amido", "amidon", "broteinheit", "broteinheiten", "added", "zugesetzt",
        "zugesetzter", "includes", "from", "referenzmenge", "reference", "intake", "allergene", "allergens",
    ]

    static let categoryWords: [(Category, exact: Set<String>, prefixes: [String])] = [
        (.energy, ["energie", "energy", "brennwert", "energiewert", "kalorien", "calories", "calorie", "energia",
                   "energetique", "energetica", "energetico"], []),
        (.mono, ["einfach", "monounsaturates", "monounsaturated", "monoinsaturi", "monoinsatures", "mono", "enkelvoudig"],
         ["einfach", "monoun", "monoin"]),
        (.poly, ["mehrfach", "polyunsaturates", "polyunsaturated", "polinsaturi", "polyinsatures", "poly", "meervoudig"],
         ["mehrfach", "polyun", "polyin", "polins"]),
        (.trans, ["trans", "transfettsauren", "transfette"], ["transfett"]),
        (.saturated, ["saturates", "saturated", "saturi", "satures", "saturados", "saturadas", "verzadigde", "verzadigd", "sat"],
         ["gesattig"]),
        (.sugar, ["zucker", "sugars", "sugar", "sucres", "sucre", "zuccheri", "azucares", "suikers", "zuckerarten"], []),
        (.carbs, ["carbohydrate", "carbohydrates", "carb", "carbs", "glucides", "carboidrati", "hidratos", "koolhydraten"],
         ["kohlenhydrat", "carbohydr", "koolhydr"]),
        (.fiber, ["fibre", "fiber", "fibres", "fibers", "fibra", "fibras", "vezels", "voedingsvezel"],
         ["ballaststoff", "voedingsvez"]),
        (.protein, ["protein", "proteins", "proteine", "proteines", "proteinas", "eiwit", "eiwitten"], ["eiwei", "protei"]),
        (.fat, ["fett", "fat", "fats", "fette", "grassi", "grasas", "lipides", "matieres", "vet", "vetten", "gesamtfett",
                "fettgehalt"], []),
        (.salt, ["salz", "salt", "sel", "sale", "sal", "zout", "salzgehalt"], []),
        (.sodium, ["natrium", "sodium", "sodio"], []),
        (.cholesterol, ["cholesterin", "cholesterol", "colesterolo"], []),
    ]

    /// The row's line from its label words: one nutrient (in as many languages as the pack
    /// prints); a sub-line wins over its parent ("davon gesättigte Fettsäuren" isn't fat, "davon
    /// Zucker" isn't carbohydrate); two different nutrients in one label are an ingredient list
    /// or two rows run together – skipped. A row without label words but with kJ or kcal is energy.
    static func line(words: [String], labelUnits: [Unit], values: [(raw: String, unit: Unit?)]) -> Line? {
        if words.isEmpty {
            let energy = labelUnits.contains(.kilojoule) || labelUnits.contains(.kilocalorie)
                || values.contains { $0.unit == .kilojoule || $0.unit == .kilocalorie }
            return energy ? .energy : nil
        }
        if words.contains(where: skipWords.contains) || words.count > 16 { return .skip }
        var found = Set<Category>()
        for word in words {
            for (category, exact, prefixes) in categoryWords
                where exact.contains(word) || prefixes.contains(where: { word.hasPrefix($0) }) {
                found.insert(category)
            }
        }
        if !found.isDisjoint(with: [.mono, .poly, .trans, .saturated]) { found.remove(.fat) }
        if found.contains(.sugar) { found.remove(.carbs) }
        if found.contains(.salt) { found.remove(.sodium) }
        guard found.count <= 1 else { return .skip }
        guard let category = found.first else { return nil }
        switch category {
        case .energy: return .energy
        case .mono: return .nutrient(.monoFat)
        case .poly: return .nutrient(.polyFat)
        case .trans: return .nutrient(.transFat)
        case .saturated: return .nutrient(.saturatedFat)
        case .sugar: return .nutrient(.sugar)
        case .carbs: return .nutrient(.carbs)
        case .fiber: return .nutrient(.fiber)
        case .protein: return .nutrient(.protein)
        case .fat: return .nutrient(.fat)
        case .salt: return .salt
        case .sodium: return .nutrient(.sodium)
        case .cholesterol: return .nutrient(.cholesterol)
        }
    }
}
