import Foundation

// Round 10: the table's layout – which column holds the values per 100 g or 100 ml (EU tables
// print it first, a "per portion" column and %RI next to it, sometimes the other way round), the
// portion the label names ("pro Portion (30 g)", "1 Portion = 30 g", "Serving size 2/3 cup
// (55g)"), and whether it is a US panel (values per serving) – and the values taken from each row.

extension NutritionLabelText {
    /// The portion words of a header ("pro Riegel (40 g)") and their names.
    static let portionWords: [String: PortionName] = {
        var map: [String: PortionName] = [:]
        let groups: [([String], PortionName)] = [
            (["portion", "portionen", "portie", "porzione", "porcion", "serving", "serve"], .portion),
            (["riegel", "bar", "barre", "barretta"], PortionName(en: "bar", de: "Riegel")),
            (["scheibe", "slice", "tranche", "fetta"], PortionName(en: "slice", de: "Scheibe")),
            (["stuck", "stk", "piece", "pezzo"], PortionName(en: "piece", de: "Stück")),
            (["becher", "cup", "pot"], PortionName(en: "cup", de: "Becher")),
            (["glas", "glass", "verre"], PortionName(en: "glass", de: "Glas")),
            (["flasche", "bottle", "bouteille"], PortionName(en: "bottle", de: "Flasche")),
            (["dose"], PortionName(en: "can", de: "Dose")),
            (["keks", "biscuit", "cookie"], PortionName(en: "biscuit", de: "Keks")),
            (["tafel"], PortionName(en: "bar", de: "Tafel")),
            (["beutel", "sachet"], PortionName(en: "sachet", de: "Beutel")),
            (["packung", "pack", "package", "packet"], PortionName(en: "package", de: "Packung")),
            (["kugel", "scoop"], PortionName(en: "scoop", de: "Kugel")),
        ]
        for (words, name) in groups {
            for word in words { map[word] = name }
        }
        return map
    }()

    /// A column heading in a header row.
    struct Marker: Equatable {
        enum Kind: Equatable {
            /// "pro 100 g", "per 100 ml".
            case hundred(BaseUnit)
            /// "pro Portion (30 g)" – the size when the row names it.
            case portion(PortionName, size: Double?, unit: BaseUnit?)
        }

        var kind: Kind
        var position: Int

        var isHundred: Bool {
            if case .hundred = kind { return true }
            return false
        }
    }

    /// The column headings of one row, left to right. A number with g or ml after a portion word
    /// is its size ("Portion (100 g)" is a portion, not the 100 g column).
    static func markers(_ tokens: [Token]) -> [Marker] {
        func amount(at index: Int) -> (Double, BaseUnit)? {
            guard index >= 0, index + 1 < tokens.count, tokens[index].kind == .number else { return nil }
            let unit = tokens[index + 1].unit
            guard unit == .gram || unit == .milliliter, let value = value(tokens[index].text, unit: unit), value > 0 else { return nil }
            return (value, unit == .milliliter ? .milliliter : .gram)
        }
        var markers: [Marker] = []
        var sizes = Set<Int>()
        for (index, token) in tokens.enumerated() where token.kind == .word {
            guard let name = portionWords[token.text] else { continue }
            var size: (Double, BaseUnit)?
            for next in (index + 1)..<min(tokens.count, index + 9) {
                if tokens[next].kind == .word, portionWords[tokens[next].text] != nil { break }
                if let found = amount(at: next) {
                    size = found
                    sizes.insert(next)
                    break
                }
            }
            // "per 30 g serving".
            if size == nil, let found = amount(at: index - 2) {
                size = found
                sizes.insert(index - 2)
            }
            markers.append(Marker(kind: .portion(name, size: size?.0, unit: size?.1), position: index))
        }
        for (index, token) in tokens.enumerated() where token.kind == .number && !sizes.contains(index) {
            if let (value, unit) = amount(at: index), value == 100 {
                markers.append(Marker(kind: .hundred(unit), position: index))
            }
        }
        return markers.sorted { $0.position < $1.position }
    }

    /// The headings with repeats in other languages run together ("pro 100 g / per 100 g").
    static func columns(_ markers: [Marker]) -> [Marker] {
        var result: [Marker] = []
        for marker in markers {
            if let last = result.last, last.isHundred == marker.isHundred { continue }
            result.append(marker)
        }
        return result
    }

    /// The table's layout.
    struct Layout {
        /// The column of the values per 100 g / ml (or per serving on a US panel).
        var column = 0
        var unit: BaseUnit = .gram
        var portion: Double?
        var portionName: PortionName?
        /// A US "Nutrition Facts" panel: values per serving, no 100 g column.
        var isServingPanel = false
        /// Neither "100 g" nor a serving panel was read: per 100 g is assumed.
        var assumesPer100 = false
        /// No "100 g" column, only a portion's above the table ("Nährwerte pro Portion (30 g)")
        /// and one value per row: the values are per portion, worked out per 100 g.
        var isPortionTable = false

        init(_ rows: [Row]) {
            let first = rows.firstIndex { row in
                guard let line = row.line else { return false }
                return line != .skip
            } ?? rows.count
            var hundred: BaseUnit?
            var onlyPortion = false
            for (index, row) in rows.enumerated() where row.line == nil {
                let headings = NutritionLabelText.markers(row.tokens)
                let columns = NutritionLabelText.columns(headings)
                if index < first, columns.count == 1, case .portion(_, let size?, _) = columns[0].kind, size > 0 { onlyPortion = true }
                if hundred == nil, let position = columns.firstIndex(where: \.isHundred), case .hundred(let unit) = columns[position].kind {
                    hundred = unit
                    // Only a heading above the table says which column is which.
                    if index < first { column = position }
                }
                if portion == nil {
                    for heading in headings {
                        guard case .portion(let name, let size?, let unit) = heading.kind else { continue }
                        portion = size
                        portionName = name
                        if hundred == nil, let unit { self.unit = unit }
                        break
                    }
                }
            }
            let words = Set(rows.flatMap { row in row.tokens.filter { $0.kind == .word }.map(\.text) })
            if let hundred {
                unit = hundred
            } else if words.isSuperset(of: ["nutrition", "facts"]) || words.isSuperset(of: ["serving", "size"])
                        || words.isSuperset(of: ["amount", "per", "serving"]) {
                isServingPanel = true
                column = 0
                // "Serving size 2/3 cup (55g)": the first amount in g or ml on that row.
                for row in rows where Set(row.tokens.map(\.text)).isSuperset(of: ["serving", "size"]) {
                    for (index, token) in row.tokens.enumerated() where token.kind == .number && index + 1 < row.tokens.count {
                        let next = row.tokens[index + 1].unit
                        guard next == .gram || next == .milliliter,
                              let value = NutritionLabelText.value(token.text, unit: next), value > 0 else { continue }
                        portion = value
                        portionName = .portion
                        unit = next == .milliliter ? .milliliter : .gram
                        break
                    }
                    if portion != nil { break }
                }
            } else if onlyPortion, portion != nil, rows.allSatisfy({ Layout.columnCount($0) <= 1 }) {
                isPortionTable = true
            } else {
                assumesPer100 = true
            }
        }

        /// How many amounts a nutrient row holds (kJ and kcal don't count).
        static func columnCount(_ row: Row) -> Int {
            guard let line = row.line, line != .skip, line != .energy else { return 0 }
            let masses: Set<Unit> = [.gram, .milligram, .microgram]
            return row.values.filter { $0.unit == nil || masses.contains($0.unit!) }.count
        }
    }

    // MARK: Values

    /// The values as printed, the first row of each line winning.
    struct Values {
        var kilocalories: Double?
        var kilojoules: Double?
        /// Per the table's basis: gram nutrients in g, sodium and cholesterol in mg.
        var grams: [Nutrient: Double] = [:]
        /// Salt in g.
        var salt: Double?
        /// Sodium in mg.
        var sodium: Double?

        mutating func take(_ row: Row, line: Line, column: Int, servingPanel: Bool) {
            switch line {
            case .skip:
                return
            case .energy:
                let (joules, calories) = Values.energy(row)
                if kilojoules == nil, column < joules.count { kilojoules = joules[column] }
                if kilocalories == nil, column < calories.count { kilocalories = calories[column] }
            case .salt:
                guard salt == nil, let grams = Values.amount(row, column: column, defaultUnit: .gram) else { return }
                salt = grams.unit == .milligram ? grams.value / 1000 : grams.unit == .microgram ? grams.value / 1_000_000 : grams.value
            case .nutrient(let nutrient):
                let inMilligrams = nutrient == .sodium || nutrient == .cholesterol
                let fallback: Unit = inMilligrams && (servingPanel || nutrient == .cholesterol) ? .milligram : .gram
                guard let read = Values.amount(row, column: column, defaultUnit: fallback) else { return }
                let grams: Double
                switch read.unit {
                case .milligram: grams = read.value / 1000
                case .microgram: grams = read.value / 1_000_000
                default: grams = read.value
                }
                if nutrient == .sodium {
                    if sodium == nil { sodium = grams * 1000 }
                } else if self.grams[nutrient] == nil {
                    self.grams[nutrient] = inMilligrams ? grams * 1000 : grams
                }
            }
        }

        /// A row's amount in the column, with its unit (the label's, else `defaultUnit`); kJ and
        /// kcal numbers don't count.
        static func amount(_ row: Row, column: Int, defaultUnit: Unit) -> (value: Double, unit: Unit)? {
            let masses: Set<Unit> = [.gram, .milligram, .microgram]
            let labelUnit = row.labelUnits.first { masses.contains($0) }
            let candidates = row.values.filter { $0.unit == nil || masses.contains($0.unit!) }
            guard column < candidates.count else { return nil }
            let unit = candidates[column].unit ?? labelUnit ?? defaultUnit
            guard let value = NutritionLabelText.value(candidates[column].raw, unit: unit) else { return nil }
            return (value, unit)
        }

        /// An energy row's kJ and kcal numbers, each in column order. Numbers without a unit take
        /// the label's ("Energie (kJ/kcal) 1046/250"), a "Calories" label's kcal, or – two of them
        /// about 4.2 apart – kJ then kcal.
        static func energy(_ row: Row) -> (kilojoules: [Double], kilocalories: [Double]) {
            var joules: [Double] = []
            var calories: [Double] = []
            let labelUnits = row.labelUnits.filter { $0 == .kilojoule || $0 == .kilocalorie }
            let unitless = row.values.filter { $0.unit == nil }
            var assigned: [Unit?] = Array(repeating: nil, count: unitless.count)
            if !labelUnits.isEmpty {
                for index in unitless.indices { assigned[index] = labelUnits[index % labelUnits.count] }
            } else if row.words.contains(where: { ["calories", "calorie", "kalorien"].contains($0) }) {
                assigned = assigned.map { _ in .kilocalorie }
            } else if unitless.count >= 2 {
                for index in stride(from: 0, to: unitless.count - 1, by: 2) {
                    guard let high = NutritionLabelText.value(unitless[index].raw, unit: .kilojoule),
                          let low = NutritionLabelText.value(unitless[index + 1].raw, unit: .kilocalorie), low > 0 else { continue }
                    let ratio = high / low
                    if ratio > Energy.kilojoulesPerKilocalorie * 0.9, ratio < Energy.kilojoulesPerKilocalorie * 1.1 {
                        assigned[index] = .kilojoule
                        assigned[index + 1] = .kilocalorie
                    }
                }
            }
            var unitlessIndex = 0
            for value in row.values {
                var unit = value.unit
                if unit == nil {
                    unit = assigned[unitlessIndex]
                    unitlessIndex += 1
                }
                guard let unit, let number = NutritionLabelText.value(value.raw, unit: unit) else { continue }
                if unit == .kilojoule { joules.append(number) }
                if unit == .kilocalorie { calories.append(number) }
            }
            return (joules, calories)
        }
    }
}
