import Foundation

// Round 10 ("Nina calls you"): a caption as a voice should read it. Voices read "2,140 kcal" as
// "two comma one four zero k cal" in German and stumble over "·", "✦" or "½". So before Nina speaks
// a line (ElevenLabs or the device's voice), numbers lose their grouping, decimals get the
// language's mark, units and signs become words, times become spoken times and symbols go.
// Deterministic and the same on every platform; the caption on screen keeps its own form.

/// Text for a voice, in English or German.
public enum SpeakableText {
    /// `caption` as words a voice reads well.
    public static func speech(_ caption: String, language: CallLanguage) -> String {
        var text = caption
        text = replacingTimes(text, language: language)
        text = removingGrouping(text, language: language)
        text = replacingDecimalMarks(text, language: language)
        text = replacingFractions(text, language: language)
        text = replacingSigns(text, language: language)
        text = replacingUnits(text, language: language)
        text = replacingSymbols(text, language: language)
        return tidied(text)
    }

    // MARK: Numbers

    /// "2,140" (English) or "2.140" (German), with thin or no-break spaces too: "2140". Only groups
    /// of exactly three digits after the mark count, so "1,5" and "0.33" stay decimals.
    static func removingGrouping(_ text: String, language: CallLanguage) -> String {
        // Spaces used as grouping ("2 140" with a no-break or thin space) never are decimals.
        let spaced = replacing(#"(?<=\d)[\x{00A0}\x{202F}\x{2009}](?=\d{3}(?!\d))"#, in: text, with: "")
        let mark = language == .german ? #"\."# : ","
        return replacing(#"(?<=\d)"# + mark + #"(?=\d{3}(?!\d))"#, in: spaced, with: "")
    }

    /// Decimals with the language's mark: "1.5" → "1,5" in German, "3,5" → "3.5" in English.
    static func replacingDecimalMarks(_ text: String, language: CallLanguage) -> String {
        if language == .german {
            return replacing(#"(?<![\d.])(\d+)\.(\d{1,2})(?![\d.])"#, in: text, with: "$1,$2")
        }
        return replacing(#"(?<![\d,])(\d+),(\d{1,2})(?![\d,])"#, in: text, with: "$1.$2")
    }

    /// "½" and friends: "1½" → "1.5" ("1,5"), a lone "½" → "half" ("halb").
    static func replacingFractions(_ text: String, language: CallLanguage) -> String {
        let mark = language == .german ? "," : "."
        let fractions: [(String, String, String, String)] = [
            ("½", "5", "half", "halb"), ("¼", "25", "a quarter", "ein Viertel"), ("¾", "75", "three quarters", "drei Viertel"),
        ]
        var result = text
        for (symbol, decimals, english, german) in fractions {
            result = replacing(#"(\d)\s?"# + symbol, in: result, with: "$1" + mark + decimals)
            result = result.replacingOccurrences(of: symbol, with: " " + (language == .german ? german : english) + " ")
        }
        return result
    }

    // MARK: Times

    /// "20:30" → "8:30 PM" (English) or "20 Uhr 30" (German); "20:00" → "8 PM" / "20 Uhr".
    static func replacingTimes(_ text: String, language: CallLanguage) -> String {
        guard let pattern = try? NSRegularExpression(pattern: #"(?<![\d:])([01]?\d|2[0-3]):([0-5]\d)(?![\d:])"#) else { return text }
        var result = ""
        var last = text.startIndex
        let range = NSRange(text.startIndex..., in: text)
        for match in pattern.matches(in: text, range: range) {
            guard let whole = Range(match.range, in: text), let hourRange = Range(match.range(at: 1), in: text),
                  let minuteRange = Range(match.range(at: 2), in: text),
                  let hour = Int(text[hourRange]), let minute = Int(text[minuteRange]) else { continue }
            result += text[last..<whole.lowerBound]
            result += spokenTime(hour: hour, minute: minute, language: language)
            last = whole.upperBound
        }
        result += text[last...]
        return result
    }

    static func spokenTime(hour: Int, minute: Int, language: CallLanguage) -> String {
        if language == .german {
            return minute == 0 ? "\(hour) Uhr" : "\(hour) Uhr \(minute)"
        }
        let half = hour < 12 ? "AM" : "PM"
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        return minute == 0 ? "\(twelve) \(half)" : "\(twelve):\(String(format: "%02d", minute)) \(half)"
    }

    // MARK: Units and signs

    /// Unit words after a number: (symbol, English one, English many, German one, German many).
    static let units: [(String, String, String, String, String)] = [
        ("kcal", "calorie", "calories", "Kalorie", "Kalorien"),
        ("kJ", "kilojoule", "kilojoules", "Kilojoule", "Kilojoule"),
        ("mg", "milligram", "milligrams", "Milligramm", "Milligramm"),
        ("kg", "kilo", "kilos", "Kilo", "Kilo"),
        ("dag", "decagram", "decagrams", "Dekagramm", "Dekagramm"),
        ("ml", "milliliter", "milliliters", "Milliliter", "Milliliter"),
        ("cl", "centiliter", "centiliters", "Zentiliter", "Zentiliter"),
        ("g", "gram", "grams", "Gramm", "Gramm"),
        ("l", "liter", "liters", "Liter", "Liter"),
        ("EL", "tablespoon", "tablespoons", "Esslöffel", "Esslöffel"),
        ("TL", "teaspoon", "teaspoons", "Teelöffel", "Teelöffel"),
        ("min", "minute", "minutes", "Minute", "Minuten"),
    ]

    static func replacingUnits(_ text: String, language: CallLanguage) -> String {
        var result = text
        for (symbol, one, many, germanOne, germanMany) in units {
            let escaped = NSRegularExpression.escapedPattern(for: symbol)
            // A whole word right after a number ("200 g", "200g", "1,5 l"), never inside a word ("glass").
            let pattern = #"(?<![\p{L}\d])(\d+(?:[.,]\d+)?)[\s\x{00A0}\x{202F}]?"# + escaped + #"(?![\p{L}\d])"#
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            var output = ""
            var last = result.startIndex
            let range = NSRange(result.startIndex..., in: result)
            for match in regex.matches(in: result, range: range) {
                guard let whole = Range(match.range, in: result), let numberRange = Range(match.range(at: 1), in: result) else { continue }
                let number = String(result[numberRange])
                let single = number == "1"
                let word = language == .german ? (single ? germanOne : germanMany) : (single ? one : many)
                output += result[last..<whole.lowerBound]
                output += number + " " + word
                last = whole.upperBound
            }
            output += result[last...]
            result = output
        }
        return result
    }

    /// Signs and marks: "−150" → "minus 150", "2–3" → "2 to 3", "12 %" → "12 percent", "&" → "and",
    /// "+" → "plus", "×" between numbers → "times" (before a food "servings of" / "Portionen"),
    /// "≈"/"~" → "about".
    static func replacingSigns(_ text: String, language: CallLanguage) -> String {
        let german = language == .german
        var result = text
        result = replacing(#"(\d)\s?[–—-]\s?(\d)"#, in: result, with: "$1" + (german ? " bis " : " to ") + "$2")
        result = replacing(#"(?<![\p{L}\d])[−-](\d)"#, in: result, with: (german ? "minus " : "minus ") + "$1")
        result = replacing(#"\s?%"#, in: result, with: german ? " Prozent" : " percent")
        result = replacing(#"\s?&\s?"#, in: result, with: german ? " und " : " and ")
        result = replacing(#"\s\+\s?(?=[\p{L}\d])"#, in: result, with: german ? " plus " : " plus ")
        result = replacing(#"(\d)\s?[×x]\s?(\d)"#, in: result, with: "$1" + (german ? " mal " : " times ") + "$2")
        // A count before a food ("2 × Egg", the review's names): "2 servings of Egg" / "2 Portionen
        // Ei" – a fixed word, so the food's name needs no plural (and "2 Egg" isn't said).
        result = replacing(#"(?<![\d.,])1\s?×\s?(?=\p{L})"#, in: result, with: german ? "1 Portion " : "1 serving of ")
        result = replacing(#"(\d)\s?×\s?(?=\p{L})"#, in: result, with: "$1" + (german ? " Portionen " : " servings of "))
        result = replacing(#"[≈~]\s?(?=\d)"#, in: result, with: german ? "etwa " : "about ")
        return result
    }

    // MARK: Symbols

    /// Separators become pauses (", "), dashes between words a comma, quotes and symbols go.
    static func replacingSymbols(_ text: String, language: CallLanguage) -> String {
        var result = text.replacingOccurrences(of: "·", with: ",")
            .replacingOccurrences(of: "•", with: ",")
            .replacingOccurrences(of: "…", with: ".")
        result = replacing(#"\s[–—]\s"#, in: result, with: ", ")
        result = replacing(#"[\x{201C}\x{201D}\x{201E}\x{00AB}\x{00BB}"]"#, in: result, with: "")
        var kept = String.UnicodeScalarView()
        for scalar in result.unicodeScalars {
            let properties = scalar.properties
            let isPictograph = properties.isEmojiPresentation || (properties.isEmoji && scalar.value > 0x7F && !CharacterSet.letters.contains(scalar))
            if isPictograph || scalar.value == 0xFE0F || scalar.value == 0x200D { continue }
            if CharacterSet.symbols.contains(scalar) && !"+=".unicodeScalars.contains(scalar) { continue }
            kept.append(scalar)
        }
        return String(kept)
    }

    /// One space between words, none before punctuation, no doubled commas.
    static func tidied(_ text: String) -> String {
        var result = replacing(#"[\s\x{00A0}\x{202F}]+"#, in: text, with: " ")
        result = replacing(#"\s+([,.;:!?])"#, in: result, with: "$1")
        result = replacing(#",\s*,+"#, in: result, with: ",")
        result = replacing(#"([.!?]),"#, in: result, with: "$1")
        result = replacing(#"^[\s,]+"#, in: result, with: "")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func replacing(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
