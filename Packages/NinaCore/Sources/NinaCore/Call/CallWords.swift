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

    /// Words that alone say nothing.
    static let fillers: Set<String> = [
        "um", "uh", "uhm", "hm", "hmm", "mhm", "er", "erm", "ah", "oh", "so", "well", "and", "the", "a", "okay", "ok",
        "äh", "ähm", "öhm", "hmm", "also", "na", "ja", "und", "naja", "gut", "so", "dann", "noch", "nina", "hi", "hallo",
        "hello", "hey", "servus", "sorry", "danke", "thanks",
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

    /// "Yes", "no", a change ("yes, and a coffee", "no, the pizza was half") or neither: the first
    /// answer word near the start decides.
    public static func answer(_ text: String, language: CallLanguage) -> Answer {
        let said = words(text)
        guard !said.isEmpty else { return .unclear }
        let joined = said.joined(separator: " ")
        // The earliest phrase wins ("no, yes the pizza" → no; "ja, passt" → yes).
        var best: (position: Int, answer: Answer)?
        for (list, answer) in [(noWords, Answer.no), (yesWords, Answer.yes)] {
            for phrase in phrases(list, language) {
                guard let position = position(of: phrase, in: joined) else { continue }
                if best == nil || position < best!.position || (position == best!.position && answer == .no) {
                    best = (position, answer)
                }
            }
        }
        guard let best else { return .unclear }
        // An answer word deep inside a food sentence ("a burger with no cheese") is no answer.
        guard best.position <= 2 else { return .unclear }
        // More than yes or no: a change to the readback.
        if hasContent(withoutAnswerWords(text, language: language), language: language) { return .change }
        return best.answer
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

    /// The word position (0-based) where `phrase` starts in `joined` (whole words only).
    static func position(of phrase: String, in joined: String) -> Int? {
        let padded = " " + joined + " "
        guard let range = padded.range(of: " " + phrase + " ") else { return nil }
        return padded[padded.startIndex..<range.lowerBound].split(separator: " ").count
    }

    /// A phrase as a pattern that allows any spaces or punctuation between its words and either apostrophe.
    static func flexible(_ phrase: String) -> String {
        phrase.split(separator: " ").map { word in
            NSRegularExpression.escapedPattern(for: String(word)).replacingOccurrences(of: "'", with: "['’]?")
        }.joined(separator: "[\\s,]+")
    }
}
