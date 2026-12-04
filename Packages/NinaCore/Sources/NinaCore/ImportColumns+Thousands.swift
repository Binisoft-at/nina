import Foundation

// "1,050" and "1.050" in the energy and gram columns. Other apps' exports and German spreadsheets
// write thousands with a separator, and with one separator before exactly three digits a number
// reads both ways: 1.05 or 1050. A big meal of "1.050" kcal must not come in as 1 kcal, nor a food
// with only "Brennwert 2.512 kJ" as 0.6 kcal per 100 g. How a cell like that is read:
// 1. A row with one of Nina's ids comes from Nina's export, which never writes thousands: as written.
// 2. The file's other numbers say how it writes decimals ("4,5" a comma, "4.5" a dot): the other
//    separator then groups thousands ("1.050" is 1050 in a comma file, "1,050" in a dot file).
// 3. Else what fits the row: the energy against 4/4/9 kcal per gram of protein, carbs and fat (7
//    for alcohol); a gram amount against its energy (nothing has more than 9 kcal per gram).
// 4. Else energy under 10 is read as thousands (a food or a row of one to ten kcal without macros
//    is rare), an amount under 10 g as written – except a recipe's cooked weight.
// The preview says what wasn't read as written, and which small amounts could mean thousands.

/// How a file writes decimals, from the numbers in it that can only be read one way ("4,5",
/// "0.125", "1234.5", "1.234,5").
public enum DecimalMark: Equatable, Sendable {
    case dot, comma
    /// No number says (all whole, or three digits after the separator), or some say each.
    case unknown
}

extension ImportColumns {
    /// The number columns whose cells tell how a file writes decimals.
    static let markColumns: [String] = ["kcal", "kj", "amount", "grams", "servings", "total_weight_g", "salt", "sodium_mg"]
        + nutrientColumns.map(\.column)

    /// How the rows write decimals.
    public static func decimalMark(_ rows: [[String: String]]) -> DecimalMark {
        var dots = 0
        var commas = 0
        for row in rows {
            for column in markColumns {
                guard let text = numberText(row[column]) else { continue }
                switch decimalMark(of: text) {
                case .dot: dots += 1
                case .comma: commas += 1
                case .unknown: break
                }
            }
        }
        if dots > 0, commas == 0 { return .dot }
        if commas > 0, dots == 0 { return .comma }
        return .unknown
    }

    /// What one number says: "4,5" and "1.234,5" a comma, "4.5" and "0.125" a dot, "1.050" and
    /// "52" nothing.
    static func decimalMark(of text: String) -> DecimalMark {
        let separators = text.filter { $0 == "," || $0 == "." }
        if separators.contains(","), separators.contains(".") {
            guard let comma = text.lastIndex(of: ","), let dot = text.lastIndex(of: ".") else { return .unknown }
            return comma > dot ? .comma : .dot
        }
        guard separators.count == 1, let index = text.firstIndex(where: { $0 == "," || $0 == "." }) else { return .unknown }
        let whole = text[..<index]
        let fraction = text[text.index(after: index)...]
        guard !fraction.isEmpty, whole.allSatisfy(isDigit), fraction.allSatisfy(isDigit) else { return .unknown }
        if thousandsCandidate(text) != nil { return .unknown }
        return text[index] == "," ? .comma : .dot
    }

    /// A number that reads both ways: one separator before exactly three digits, one to three
    /// digits before it, the first not 0 ("1.050", "1,050", "12.500").
    static func thousandsCandidate(_ text: String) -> (decimal: Double, thousands: Double, separator: Character)? {
        guard let index = text.firstIndex(where: { $0 == "," || $0 == "." }) else { return nil }
        let whole = String(text[..<index])
        let fraction = String(text[text.index(after: index)...])
        guard (1...3).contains(whole.count), whole.first != "0", fraction.count == 3,
              whole.allSatisfy(isDigit), fraction.allSatisfy(isDigit),
              let decimal = Double(whole + "." + fraction), let thousands = Double(whole + fraction) else { return nil }
        return (decimal, thousands, text[index])
    }

    static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }
}

/// Reads one file's energy and gram cells, where "1,050" and "1.050" can mean 1050 (see the top of
/// this file), and keeps what the preview says about them (`notes`).
public struct ImportNumbers: Sendable {
    public let mark: DecimalMark
    /// Cells the file's other numbers say are thousands.
    private(set) var byFile = 0
    /// "Row 3 (Pizza): “1.050” kcal read as 1050 kcal" – where the row decided.
    private(set) var rowNotes: [String] = []

    public init(rows: [[String: String]]) {
        mark = ImportColumns.decimalMark(rows)
    }

    public init(mark: DecimalMark) {
        self.mark = mark
    }

    /// For the preview: one line for what the file's numbers decided, then up to three rows.
    public var notes: [String] {
        var notes: [String] = []
        if byFile > 0 {
            notes.append(mark == .comma
                ? "Numbers like \u{201C}1.050\u{201D} are read as 1050 – this file writes decimals with a comma"
                : "Numbers like \u{201C}1,050\u{201D} are read as 1050 – this file writes decimals with a dot")
        }
        notes += rowNotes.prefix(3)
        if rowNotes.count > 3 {
            let more = rowNotes.count - 3
            notes.append("… and \(more) more \(more == 1 ? "number" : "numbers") like these")
        }
        return notes
    }

    /// The row's nutrients (as `ImportColumns.nutrients`), with an energy cell like "1.050" read as
    /// thousands where that is right. `row`: "Row 3 (Pizza)", for the notes.
    public mutating func nutrients(_ record: [String: String], row: String) -> NutrientValues {
        var values = ImportColumns.nutrients(record)
        let column = ImportColumns.number(record["kcal"]) != nil ? "kcal" : "kj"
        guard !Self.isNinaRow(record), let text = ImportColumns.numberText(record[column]),
              let candidate = ImportColumns.thousandsCandidate(text) else { return values }
        let isKilojoules = column == "kj"
        var fits: Bool?
        if let kilocalories = Self.macroEnergy(values) {
            let estimate = isKilojoules ? kilocalories * Energy.kilojoulesPerKilocalorie : kilocalories
            // Whichever reading is nearer the macros' energy, on a log scale.
            fits = estimate > candidate.decimal * 1000.squareRoot()
        }
        let unit = isKilojoules ? "kJ" : "kcal"
        guard decide(candidate, fits: fits, fallback: candidate.decimal < 10, text: text, unit: unit, row: row) else { return values }
        values[.energy] = isKilojoules ? Energy.kilocalories(fromKilojoules: candidate.thousands) : candidate.thousands
        return values
    }

    /// A gram or ml cell (`unit` "g" or "ml"). `energy`: the kcal of that amount, when the row
    /// gives them. `smallIsLikely`: an amount under 10 can be meant (a diary row, an ingredient –
    /// not a recipe's cooked weight).
    public mutating func grams(_ raw: String?, unit: String = "g", energy: Double?, smallIsLikely: Bool = true,
                               record: [String: String], row: String) -> Double? {
        let plain = ImportColumns.number(raw)
        guard plain != nil, !Self.isNinaRow(record), let text = ImportColumns.numberText(raw),
              let candidate = ImportColumns.thousandsCandidate(text) else { return plain }
        var fits: Bool?
        if let energy, energy > 0 {
            if energy / candidate.decimal > 9.5 {
                fits = true // denser than pure fat: not the decimal reading
            } else if energy / candidate.thousands < 0.05 {
                fits = false
            }
        }
        if decide(candidate, fits: fits, fallback: !smallIsLikely && candidate.decimal < 10, text: text, unit: unit, row: row) {
            return candidate.thousands
        }
        if mark == .unknown, fits == nil, candidate.decimal < 10 {
            rowNotes.append("\(row): \u{201C}\(text)\u{201D} \(unit) read as \(NumberText.plain(candidate.decimal)) \(unit)")
        }
        return candidate.decimal
    }

    /// Whether `candidate` is thousands: by the file's decimals, else by what fits the row, else by
    /// `fallback`. Keeps the note.
    private mutating func decide(_ candidate: (decimal: Double, thousands: Double, separator: Character), fits: Bool?,
                                 fallback: Bool, text: String, unit: String, row: String) -> Bool {
        switch mark {
        case .comma, .dot:
            let thousands = candidate.separator == (mark == .comma ? "." : ",")
            if thousands { byFile += 1 }
            return thousands
        case .unknown:
            let thousands = fits ?? fallback
            if thousands {
                rowNotes.append("\(row): \u{201C}\(text)\u{201D} \(unit) read as \(NumberText.plain(candidate.thousands)) \(unit)")
            }
            return thousands
        }
    }

    /// A row with one of Nina's ids: Nina's export writes plain numbers.
    static func isNinaRow(_ record: [String: String]) -> Bool {
        UUID(uuidString: (record["id"] ?? "").trimmingCharacters(in: .whitespaces)) != nil
    }

    /// The kcal the row's macros make (4/4/9, 7 for alcohol); nil when it gives none of them.
    static func macroEnergy(_ values: NutrientValues) -> Double? {
        let parts: [(Nutrient, Double)] = [(.protein, 4), (.carbs, 4), (.fat, 9), (.alcohol, 7)]
        guard parts.contains(where: { values[$0.0] != nil }) else { return nil }
        return parts.reduce(0) { $0 + (values[$1.0] ?? 0) * $1.1 }
    }
}
