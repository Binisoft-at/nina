import Foundation

// Round 10: the pieces one line of a nutrition table is read in – words (lower case, accents
// folded: "Eiweiß" → "eiweiss"), numbers as written ("3,2", "1.046"), units, "%", "/" and
// brackets – and the text boxes of on-device text recognition put back into the table's rows.

extension NutritionLabelText {
    // MARK: Text boxes → rows

    /// One piece of recognised text and where it is in the picture: 0…1 of its width and height,
    /// the origin top left.
    public struct TextBox: Equatable, Sendable {
        public var text: String
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double

        public init(text: String, x: Double, y: Double, width: Double, height: Double) {
            self.text = text
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }

        /// A box measured from the bottom left, as Vision reports it (`boundingBox`).
        public static func fromBottomLeft(text: String, x: Double, y: Double, width: Double, height: Double) -> TextBox {
            TextBox(text: text, x: x, y: 1 - y - height, width: width, height: height)
        }

        var midY: Double { y + height / 2 }
    }

    /// The table's rows, top to bottom: boxes whose middles lie within half a line's height of
    /// each other are one row, read left to right ("Fett", "3,2 g", "1,0 g" → "Fett  3,2 g  1,0 g").
    public static func rows(_ boxes: [TextBox]) -> [String] {
        let usable = boxes.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.height > 0 }
        let sorted = usable.sorted { $0.midY != $1.midY ? $0.midY < $1.midY : $0.x < $1.x }
        var rows: [[TextBox]] = []
        for box in sorted {
            if let last = rows.last {
                let center = last.reduce(0) { $0 + $1.midY } / Double(last.count)
                let heights = last.map(\.height).sorted()
                let lineHeight = max(heights[heights.count / 2], box.height)
                if abs(box.midY - center) <= lineHeight / 2 {
                    rows[rows.count - 1].append(box)
                    continue
                }
            }
            rows.append([box])
        }
        return rows.map { row in
            row.sorted { $0.x < $1.x }.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.joined(separator: "  ")
        }
    }

    // MARK: Tokens

    enum Unit: Equatable, Sendable {
        case gram, milligram, microgram, kilojoule, kilocalorie, milliliter

        /// The unit a word names ("g", "mg", "kcal", "kJ", "ml"); nil for any other word.
        static func named(_ word: String) -> Unit? {
            switch word {
            case "g", "gr", "gramm", "gram", "grams": .gram
            case "mg": .milligram
            case "µg", "μg", "ug", "mcg": .microgram
            case "kj", "kilojoule": .kilojoule
            case "kcal", "kcai", "kilokalorien", "kilocalories": .kilocalorie
            case "ml": .milliliter
            default: nil
            }
        }
    }

    struct Token: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case word, number, percent, slash, open, close, equals }

        var kind: Kind
        /// A word folded to lower case; a number as written ("3,2").
        var text: String
        /// A number written straight after a word ("Eiwei8").
        var glued = false

        var unit: Unit? { kind == .word ? Unit.named(text) : nil }
    }

    /// The tokens of one line. A letter O or l that stands for a digit ("O,5 g", "l,2 g") is read
    /// as one; the "8" or "B" text recognition makes of an "ß" in "Eiweiß" stays part of the word.
    static func tokens(_ line: String) -> [Token] {
        let characters = Array(line)
        var tokens: [Token] = []
        var index = 0
        func isDigit(_ offset: Int) -> Bool {
            offset >= 0 && offset < characters.count && (characters[offset].isASCII && characters[offset].isNumber
                || standsForDigit(offset))
        }
        func standsForDigit(_ offset: Int) -> Bool {
            guard offset >= 0, offset < characters.count, "oOlI".contains(characters[offset]) else { return false }
            let before = offset > 0 ? characters[offset - 1] : " "
            let after = offset + 1 < characters.count ? characters[offset + 1] : " "
            guard !before.isLetter, !after.isLetter else { return false }
            let nextIsDecimal = (after == "," || after == ".") && offset + 2 < characters.count
                && characters[offset + 2].isASCII && characters[offset + 2].isNumber
            // "1O46 kJ"; an l after a digit stays a litre ("1,5l").
            let afterDigit = before.isASCII && before.isNumber && "oO".contains(characters[offset])
            return nextIsDecimal || afterDigit
        }
        // Inside a number an O is a 0 when no other letter follows the O's ("1OO g", "2O,5 g").
        func zeroInNumber(_ offset: Int) -> Bool {
            guard "oO".contains(characters[offset]) else { return false }
            var end = offset
            while end < characters.count, "oO".contains(characters[end]) { end += 1 }
            return end >= characters.count || !characters[end].isLetter
        }
        func digit(_ offset: Int) -> Character {
            switch characters[offset] {
            case "o", "O": "0"
            case "l", "I": "1"
            default: characters[offset]
            }
        }
        while index < characters.count {
            let character = characters[index]
            if isDigit(index) {
                var raw = ""
                let glued = index > 0 && characters[index - 1].isLetter
                while index < characters.count {
                    if isDigit(index) || zeroInNumber(index) {
                        raw.append(digit(index))
                        index += 1
                    } else if (characters[index] == "," || characters[index] == ".") && isDigit(index + 1)
                                && characters[index + 1].isASCII {
                        raw.append(characters[index])
                        index += 1
                    } else {
                        break
                    }
                }
                tokens.append(Token(kind: .number, text: raw, glued: glued))
                continue
            }
            if character.isLetter {
                var raw = ""
                while index < characters.count, characters[index].isLetter, !standsForDigit(index) {
                    raw.append(characters[index])
                    index += 1
                }
                let word = SearchText.normalize(raw)
                if !word.isEmpty { tokens.append(Token(kind: .word, text: word)) }
                continue
            }
            switch character {
            case "%": tokens.append(Token(kind: .percent, text: "%"))
            case "/", "|": tokens.append(Token(kind: .slash, text: "/"))
            case "(", "[": tokens.append(Token(kind: .open, text: "("))
            case ")", "]": tokens.append(Token(kind: .close, text: ")"))
            case "=", ":": tokens.append(Token(kind: .equals, text: "="))
            default: break
            }
            index += 1
        }
        // "Eiwei8 7,9 g": the 8 is the ß.
        var cleaned: [Token] = []
        for token in tokens {
            if token.kind == .number, token.glued, let last = cleaned.last, last.kind == .word, last.text.hasPrefix("eiwei"),
               ["8", "3", "6"].contains(token.text) {
                cleaned[cleaned.count - 1].text = "eiweiss"
                continue
            }
            cleaned.append(token)
        }
        return cleaned
    }

    /// A number as written, for `unit`: a decimal comma or point ("3,2", "0.5"); in kJ a
    /// separator before exactly three digits groups thousands ("1.046 kJ" → 1046); with both, the
    /// last one is the decimal ("1.046,5").
    static func value(_ raw: String, unit: Unit?) -> Double? {
        let commas = raw.filter { $0 == "," }.count
        let points = raw.filter { $0 == "." }.count
        var text = raw
        if commas > 0, points > 0 {
            let decimal: Character = raw.lastIndex(of: ",")! > raw.lastIndex(of: ".")! ? "," : "."
            text = String(raw.filter { $0 != (decimal == "," ? "." : ",") }).replacingOccurrences(of: String(decimal), with: ".")
        } else if commas + points > 1 {
            text = raw.filter { $0 != "," && $0 != "." }
        } else if commas + points == 1 {
            let parts = raw.split(whereSeparator: { $0 == "," || $0 == "." })
            if unit == .kilojoule, parts.count == 2, parts[1].count == 3, (1...3).contains(parts[0].count) {
                text = parts.joined()
            } else {
                text = raw.replacingOccurrences(of: ",", with: ".")
            }
        }
        guard let value = Double(text), value.isFinite, value >= 0 else { return nil }
        return value
    }
}
