import Foundation

/// What a typed or dictated meal does when nobody sees a preview – Siri's "Log food in Nina" and
/// the meal reminder's "Type It…" in the banner: which lines are logged, which are only named, and
/// the sentences that say so. A line is logged when it found a food and its amount is no guess
/// (`QuickParser.guessLimit`: "300 g" of a dish counted in servings is asked about in the app, not
/// logged unseen); a line whose amount is a guess is "unsure"; a line that found nothing is
/// "missing". Nothing is dropped without a word.
public enum QuickTypedOutcome {
    /// One line of the text, as the matcher understood it.
    public struct Line: Equatable, Sendable {
        /// A food (or kcal alone) was found.
        public var isResolved: Bool
        /// The amount is only Nina's guess.
        public var isGuess: Bool
        /// The line's food words ("Kaiserschmarrn"), else the line as typed.
        public var query: String

        public init(isResolved: Bool, isGuess: Bool = false, query: String) {
            self.isResolved = isResolved
            self.isGuess = isGuess
            self.query = query
        }
    }

    /// The lines sorted into logged, unsure and missing.
    public struct Result: Equatable, Sendable {
        /// The positions (in the text's order) of the lines to log.
        public var logged: [Int]
        /// Found, but the amount is a guess: named, not logged.
        public var unsure: [String]
        /// Nothing found: named, not logged.
        public var missing: [String]

        public init(logged: [Int] = [], unsure: [String] = [], missing: [String] = []) {
            self.logged = logged
            self.unsure = unsure
            self.missing = missing
        }

        /// Nothing can be logged.
        public var isEmpty: Bool { logged.isEmpty }
        /// Every line was logged.
        public var isComplete: Bool { !logged.isEmpty && unsure.isEmpty && missing.isEmpty }
        /// What is left to add in the app: the unsure and missing lines, in that order.
        public var leftover: [String] { unsure + missing }
    }

    /// Sorts the lines. Empty names are kept out of the sentences (a stray comma names nothing).
    public static func sort(_ lines: [Line]) -> Result {
        var result = Result()
        for (index, line) in lines.enumerated() {
            let name = line.query.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isResolved && !line.isGuess {
                result.logged.append(index)
            } else if line.isResolved {
                if !name.isEmpty { result.unsure.append(name) }
            } else if !name.isEmpty {
                result.missing.append(name)
            }
        }
        return result
    }

    /// “Kaiserschmarrn”, “Topfenstrudel”.
    public static func quoted(_ names: [String]) -> String {
        names.map { "\u{201C}\($0)\u{201D}" }.joined(separator: ", ")
    }

    // MARK: Siri

    /// Siri's answer when nothing could be logged: the amounts it couldn't tell, else what it
    /// couldn't find (`text`: everything that was said).
    public static func siriNothing(_ result: Result, text: String) -> String {
        if !result.unsure.isEmpty {
            return "I couldn't tell how much \(quoted(result.unsure)) was. Open Nina to add it with the amount."
        }
        let said = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return "I couldn't find \u{201C}\(said)\u{201D} in Nina. Open the app to create it."
    }

    /// Siri's answer after logging: "Logged 2 eggs, Toast to lunch – 310 kcal." and what wasn't
    /// logged. `meal` lower-cased in the sentence ("lunch"), `energy` written ("310 kcal").
    public static func siriLogged(names: [String], meal: String, energy: String, result: Result) -> String {
        var answer = "Logged \(names.joined(separator: ", ")) to \(meal.lowercased()) – \(energy)."
        if !result.missing.isEmpty {
            answer += " Couldn't find \(quoted(result.missing)) – open Nina to add it."
        }
        if !result.unsure.isEmpty {
            answer += " Couldn't tell how much \(quoted(result.unsure)) was – open Nina to add it with the amount."
        }
        return answer
    }

    // MARK: The answer banner

    /// The banner after "Type It…" logged something: "Added to Lunch · 310 kcal" (planned on a day
    /// ahead: "Planned for Lunch").
    public static func bannerTitle(meal: String, energy: String, planned: Bool = false) -> String {
        planned ? "Planned for \(meal) · \(energy)" : "Added to \(meal) · \(energy)"
    }

    /// Its text: "2 eggs, Toast – 890 kcal left", then what is still to add ("Couldn't find
    /// “Kaiserschmarrn” – tap to add it."). `left`: "890 kcal left" / "120 kcal over", nil to leave
    /// it out.
    public static func bannerBody(names: [String], left: String?, result: Result) -> String {
        var body = names.joined(separator: ", ")
        if let left, !left.isEmpty { body += " – " + left }
        if let note = leftoverNote(result) { body += ". " + note }
        return body
    }

    /// The banner when nothing could be logged: "Couldn't find “Kaiserschmarrn”" or "How much
    /// “Lasagne”?".
    public static func nothingTitle(_ result: Result, text: String) -> String {
        if !result.missing.isEmpty { return "Couldn't find \(quoted(result.missing))" }
        if !result.unsure.isEmpty { return "How much \(quoted(result.unsure))?" }
        let said = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return said.isEmpty ? "Nothing to add" : "Couldn't find \u{201C}\(said)\u{201D}"
    }

    /// Its text: tap to add it in the app (with the amount, for an unsure line).
    public static func nothingBody(_ result: Result) -> String {
        if result.missing.isEmpty, !result.unsure.isEmpty {
            return "Tap to add it in Nina with the amount."
        }
        return result.leftover.count > 1 ? "Tap to add them in Nina." : "Tap to add it in Nina."
    }

    /// "Couldn't find “Kaiserschmarrn” – tap to add it." / "Couldn't tell how much “Lasagne” was –
    /// tap to add it."; nil when everything was logged.
    public static func leftoverNote(_ result: Result) -> String? {
        var parts: [String] = []
        if !result.missing.isEmpty { parts.append("Couldn't find \(quoted(result.missing))") }
        if !result.unsure.isEmpty { parts.append("couldn't tell how much \(quoted(result.unsure)) was") }
        guard !parts.isEmpty else { return nil }
        var text = parts.joined(separator: ", ")
        text = text.prefix(1).uppercased() + text.dropFirst()
        return text + " – tap to add " + (result.leftover.count > 1 ? "them." : "it.")
    }

    /// What the log sheet types into its search when the banner is tapped: the lines still to
    /// add, one after the other ("Kaiserschmarrn, Lasagne"); nil when there are none.
    public static func searchText(_ result: Result) -> String? {
        let text = result.leftover.joined(separator: ", ")
        return text.isEmpty ? nil : text
    }
}
