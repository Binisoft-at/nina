import Foundation

// Round 10 ("Nina calls you"): the few words the check-in understands itself, in English and
// German – "yes" and "no" after the readback, "that's all" / "das war's" to end a turn, and filler
// that alone is no answer ("um", "äh"). Everything else is food for Nina (the AI). Also the hints
// for the speech recognizer: the person's own and recent food names, so "Topfengolatsche" is
// heard as one word.

/// What the check-in understands without the AI.
public enum CallWords {
    public enum Answer: String, Sendable {
        case yes, no
        /// "Yes, and a coffee" / "No, the pizza was half": a change to what Nina read back.
        case change
        case unclear
    }

    static let yesWords: [CallLanguage: [String]] = [
        .english: ["yes", "yeah", "yep", "yup", "sure", "ok", "okay", "correct", "right", "exactly", "perfect", "please do",
                   "go ahead", "add it", "do it", "sounds good", "that's right", "that is right", "great", "fine", "please"],
        .german: ["ja", "jawohl", "jo", "genau", "passt", "stimmt", "richtig", "ok", "okay", "gerne", "gern", "bitte",
                  "trag ein", "eintragen", "trag es ein", "trag's ein", "mach", "mach das", "super", "perfekt", "yes", "freilich", "eh"],
    ]

    static let noWords: [CallLanguage: [String]] = [
        .english: ["no", "nope", "nah", "not quite", "not really", "wrong", "wait", "stop", "don't", "do not", "cancel", "change"],
        .german: ["nein", "nö", "nee", "nicht ganz", "falsch", "stimmt nicht", "stimmt nicht ganz", "das stimmt nicht",
                  "passt nicht", "das passt nicht", "warte", "halt", "stopp", "stop",
                  "nicht", "abbrechen", "ändern", "no"],
    ]

    /// Ends a turn ("that's all"), stripped before the words go to Nina. No single word that can be
    /// food talk ("done" as in "well done", "Ende").
    static let endings: [CallLanguage: [String]] = [
        .english: ["that's all", "that is all", "that's it", "that is it", "that was it", "that was all", "i'm done",
                   "i am done", "nothing else", "nothing more"],
        .german: ["das war's", "das wars", "das war es", "das war alles", "das ist alles", "das wär's", "das wärs",
                  "fertig", "nichts mehr", "sonst nichts", "mehr nicht"],
    ]

    /// Words that alone say nothing – filler, greetings and the polite ways of saying "that's
    /// it" ("no, nothing", "I'm good", "passt schon, danke"), which are no food and no change.
    static let fillers: Set<String> = [
        "um", "uh", "uhm", "hm", "hmm", "mhm", "er", "erm", "ah", "oh", "so", "well", "and", "the", "a", "okay", "ok",
        "äh", "ähm", "öhm", "also", "na", "ja", "und", "naja", "gut", "dann", "noch", "nina", "hi", "hallo",
        "hello", "hey", "servus", "sorry", "danke", "thanks", "thank", "you", "nothing", "nichts", "good", "fine", "i'm",
        "im", "am", "all", "alles", "schon", "really", "wirklich", "more", "mehr", "else", "sonst", "that's", "that", "it",
        "is", "das", "ist", "es", "for", "now", "today", "heute", "jetzt", "eh", "of", "add", "log", "everything", "just",
        "it's", "trag", "ein", "einfach",
    ]

    /// Before a correction sent with the first words: "Correction:" – the AI reads both as one.
    public static func correctionLead(_ language: CallLanguage) -> String {
        "Correction: "
    }

    // MARK: Reading

    /// Lower-cased words without punctuation ("That's all." → ["that's", "all"]).
    static func words(_ text: String) -> [String] {
        let folded = text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
        return folded.split { character in
            !(character.isLetter || character.isNumber || character == "'")
        }.map(String.init)
    }

    /// `text` ends with "that's all", "das war's" and the like.
    public static func endsTurn(_ text: String, language: CallLanguage) -> Bool {
        let said = words(text).joined(separator: " ")
        return phrases(endings, language).contains { said == $0 || said.hasSuffix(" " + $0) }
    }

    /// `text` without a closing "that's all".
    public static func withoutEnding(_ text: String, language: CallLanguage) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for phrase in phrases(endings, language).sorted(by: { $0.count > $1.count }) {
            let pattern = "(?i)[\\s,.;:!–-]*" + flexible(phrase) + "[\\s,.;:!?]*$"
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(result.startIndex..., in: result)
            let trimmed = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "")
            if trimmed != result {
                // "Done" only as a closing word after something else, never "I'm done with the pasta" mid-sentence.
                result = trimmed
                break
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Something beyond filler and yes/no words was said.
    public static func hasContent(_ text: String, language: CallLanguage) -> Bool {
        let all = words(text)
        guard !all.isEmpty else { return false }
        let answerWords = Set(phrases(yesWords, language).flatMap { $0.split(separator: " ").map(String.init) }
            + phrases(noWords, language).flatMap { $0.split(separator: " ").map(String.init) })
        return all.contains { !fillers.contains($0) && !answerWords.contains($0) && !($0.count == 1 && $0.first?.isLetter == true) }
    }

    /// Yes words that are mostly politeness: a yes only when no other answer word is said.
    static let politeWords: Set<String> = ["please", "bitte", "gern", "gerne"]

    /// The answer words count only among the first words: one deeper inside a food sentence ("a
    /// burger with no cheese") is no answer.
    static let answerReach = 2

    /// "Yes", "no", a change ("yes, and a coffee", "no, the pizza was half") or neither. The answer
    /// words among the first few decide ("stimmt nicht ganz" is one "no", not "stimmt" and "nicht");
    /// yes and no together ("yes – not quite", "ja, nein, warte") is unclear, never a yes: nothing
    /// is added on a mixed answer.
    public static func answer(_ text: String, language: CallLanguage) -> Answer {
        let said = words(text)
        guard !said.isEmpty else { return .unclear }
        // Every answer phrase found, as word ranges; one inside a longer one doesn't count.
        var found: [(range: Range<Int>, answer: Answer)] = []
        for (list, answer) in [(noWords, Answer.no), (yesWords, Answer.yes)] {
            for phrase in phrases(list, language) {
                let parts = phrase.split(separator: " ").map(String.init)
                guard !parts.isEmpty, parts.count <= said.count else { continue }
                for start in 0...(said.count - parts.count) where Array(said[start..<(start + parts.count)]) == parts {
                    found.append((start..<(start + parts.count), answer))
                }
            }
        }
        let standing = found.filter { item in
            !found.contains { other in
                other.range != item.range && other.range.count > item.range.count
                    && other.range.lowerBound <= item.range.lowerBound && other.range.upperBound >= item.range.upperBound
            }
        }
        var leading = standing.filter { $0.range.lowerBound <= answerReach }
        // "Please" / "bitte" is a yes only on its own: "no, please don't" is a no.
        let strong = leading.filter { !politeWords.contains(said[$0.range].joined(separator: " ")) }
        if !strong.isEmpty { leading = strong }
        let early = Set(leading.map(\.answer))
        guard let first = early.first else { return .unclear }
        // More than yes or no: a change to the readback.
        if hasContent(withoutAnswerWords(text, language: language), language: language) { return .change }
        return early.count == 1 ? first : .unclear
    }

    /// The plain yes words: after "Anything else?" only these mean "yes, there's more" – "fine",
    /// "great" or "passt" there mean "all good, nothing more".
    static let plainYes: [CallLanguage: Set<String>] = [
        .english: ["yes", "yeah", "yep", "yup", "sure"],
        .german: ["ja", "jo", "jawohl", "freilich", "yes"],
    ]

    /// A plain "yes" among the first words ("Yes", "Ja, schon").
    public static func saysPlainYes(_ text: String, language: CallLanguage) -> Bool {
        let yes = plainYes[language] ?? []
        return words(text).prefix(answerReach + 1).contains { yes.contains($0) }
    }

    /// `text` without its leading yes/no words ("No, the pizza was half" → "the pizza was half").
    public static func withoutAnswerWords(_ text: String, language: CallLanguage) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = (phrases(yesWords, language) + phrases(noWords, language) + ["but", "aber", "doch", "actually", "eigentlich"])
            .sorted { $0.count > $1.count }
        var changed = true
        while changed {
            changed = false
            for phrase in all {
                let pattern = "(?i)^[\\s,.;:!–-]*" + flexible(phrase) + "(?![\\p{L}'])[\\s,.;:!–-]*"
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                let range = NSRange(result.startIndex..., in: result)
                let trimmed = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "")
                if trimmed != result {
                    result = trimmed
                    changed = true
                    break
                }
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Hints for the recognizer

    /// The most hints the recognizer gets.
    public static let hintLimit = 100

    /// Food names the recognizer should expect: own foods and recipes first, then recent ones;
    /// without duplicates (case ignored), short enough to be said (≤ 40 characters, ≤ 4 words).
    public static func recognitionHints(own: [String], recent: [String], limit: Int = hintLimit) -> [String] {
        var seen = Set<String>()
        var hints: [String] = []
        for name in own + recent {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            guard !trimmed.isEmpty, trimmed.count <= 40, trimmed.split(separator: " ").count <= 4,
                  !seen.contains(key) else { continue }
            seen.insert(key)
            hints.append(trimmed)
            if hints.count >= limit { break }
        }
        return hints
    }

    // MARK: Helpers

    static func phrases(_ table: [CallLanguage: [String]], _ language: CallLanguage) -> [String] {
        // English yes/no words work in a German check-in too ("okay", "yes") – but not the other way round.
        let own = table[language] ?? []
        return language == .german ? own + (table[.english] ?? []).filter { ["okay", "ok", "yes", "no"].contains($0) } : own
    }

    /// A phrase as a pattern that allows any spaces or punctuation between its words and either apostrophe.
    static func flexible(_ phrase: String) -> String {
        phrase.split(separator: " ").map { word in
            NSRegularExpression.escapedPattern(for: String(word)).replacingOccurrences(of: "'", with: "['’]?")
        }.joined(separator: "[\\s,]+")
    }
}
