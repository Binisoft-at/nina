import Foundation
import BinisoftKitCore

// Round 10 ("Nina calls you"): quick log for a spoken check-in. A check-in is one quick-log request
// like a typed one – the same byte-stable system prompt, the same proposal, the same review – with
// three differences: the "Came in:" line says it is speech recognition that may be misheard
// (`LogEntryPoint.call`), the transcript is split into spoken lines so every line gets library
// candidates (people name four meals in one go, without commas), and the limits are larger (more
// foods, more time, more tokens). The app part is QuickLog's `run` with `Limits.for(entry)` and
// NinaToolbox's candidates with `candidateBudget` (C2 wires both).

extension AIQuickLog {
    /// How much one quick log may ask for and add.
    public struct Limits: Equatable, Sendable {
        public var maxTokens: Int
        /// After this the row (or Nina's voice) says "Still working…".
        public var softLimit: Duration
        /// After this the request is cancelled ("Nina took too long").
        public var giveUpAfter: Duration
        /// Library foods offered per line, and in all.
        public var candidatesPerLine: Int
        public var candidateTotal: Int
        /// Most entries and new foods one answer may add (the rest become notes).
        public var maxEntries: Int
        public var maxNewFoods: Int

        public init(maxTokens: Int, softLimit: Duration, giveUpAfter: Duration, candidatesPerLine: Int, candidateTotal: Int,
                    maxEntries: Int, maxNewFoods: Int) {
            self.maxTokens = maxTokens
            self.softLimit = softLimit
            self.giveUpAfter = giveUpAfter
            self.candidatesPerLine = candidatesPerLine
            self.candidateTotal = candidateTotal
            self.maxEntries = maxEntries
            self.maxNewFoods = maxNewFoods
        }

        /// Log Food's text (round 9's values).
        public static let typed = Limits(maxTokens: AIQuickLog.maxTokens, softLimit: AIQuickLog.softLimit,
                                         giveUpAfter: AIQuickLog.giveUpAfter, candidatesPerLine: AIQuickLog.candidatesPerLine,
                                         candidateTotal: AIQuickLog.candidateTotal, maxEntries: AIQuickLog.maxEntries,
                                         maxNewFoods: AIQuickLog.maxNewFoods)

        /// A check-in: a whole day (or two) in one go.
        public static let call = Limits(maxTokens: 8_000, softLimit: .seconds(15), giveUpAfter: .seconds(45),
                                        candidatesPerLine: 6, candidateTotal: 60, maxEntries: 30, maxNewFoods: 14)

        /// The limits for a request from `entry`.
        public static func `for`(_ entry: LogEntryPoint) -> Limits {
            if case .call = entry { return .call }
            return .typed
        }
    }

    /// How many candidates each line may get: every line gets its share (at least 2, at most
    /// `candidatesPerLine`) so a long transcript never leaves its last meals without any.
    public static func candidateBudget(lines: Int, limits: Limits) -> [Int] {
        guard lines > 0 else { return [] }
        let share = max(2, min(limits.candidatesPerLine, limits.candidateTotal / lines))
        var left = max(limits.candidateTotal, 2 * lines)
        return (0..<lines).map { _ in
            let budget = min(share, left)
            left -= budget
            return budget
        }
    }

    // MARK: Spoken lines

    /// The most lines one transcript is split into (the rest stay with the last line).
    public static let maxSpokenLines = 16

    /// The transcript as food lines, one per food: sentences, commas and joiners split it, meal and
    /// day words go ("for lunch a schnitzel" → "a schnitzel"), fillers and "that's all" go.
    /// "Breakfast was two eggs and a toast, for lunch a schnitzel, dinner a pizza" →
    /// ["two eggs", "a toast", "a schnitzel", "a pizza"] (the text Nina gets is the whole transcript).
    public static func spokenLines(_ transcript: String, today: DayKey, meals: [MealSlot], calendar: Calendar = .current) -> [String] {
        var lines: [String] = []
        var seen = Set<String>()
        for segment in spokenSegments(transcript) {
            // "and for lunch …": the filler first, so the meal words stand at the start.
            let spoken = withoutFiller(segment)
            guard !spoken.isEmpty, !isOnlyMealWords(spoken) else { continue }
            let reading = OmniText.read(spoken, today: today, meals: meals, calendar: calendar)
            var food = withoutFiller(reading.food)
            if !reading.isQuestion, OmniText.isQuestion(food) { continue }
            food = food.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?–-"))
            for chunk in QuickParser.chunks(food) {
                let line = withoutFiller(chunk).trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?–-"))
                guard line.contains(where: \.isLetter), !isOnlyFiller(line) else { continue }
                guard seen.insert(line.lowercased()).inserted else { continue }
                lines.append(line)
            }
        }
        if lines.count > maxSpokenLines {
            let tail = lines[(maxSpokenLines - 1)...].joined(separator: ", ")
            lines = Array(lines.prefix(maxSpokenLines - 1)) + [tail]
        }
        return lines
    }

    /// Splits at sentence ends (not decimal points), colons, separators, and before a new meal or
    /// day ("… toast for lunch a schnitzel" → "… toast", "for lunch a schnitzel").
    static func spokenSegments(_ transcript: String) -> [String] {
        var segments: [String] = []
        for sentence in sentences(transcript) {
            for part in QuickParser.separated(sentence) {
                segments.append(contentsOf: splitBeforeMeals(part))
            }
        }
        return segments.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// "." "!" "?" ":" end a sentence unless they stand between two digits ("1.5", "20:30").
    static func sentences(_ text: String) -> [String] {
        let characters = Array(text)
        var result: [String] = []
        var current = ""
        for (index, character) in characters.enumerated() {
            let before = index > 0 ? characters[index - 1] : " "
            let after = index + 1 < characters.count ? characters[index + 1] : " "
            let ends = ".!?:".contains(character) && !(before.isNumber && after.isNumber) || character.isNewline
            if ends {
                result.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        result.append(current)
        return result
    }

    /// Words that start a new meal's part when a meal word follows: "and for lunch", "then dinner".
    static let mealLeads: Set<String> = [
        "and", "und", "then", "dann", "danach", "später", "spater", "later", "for", "zum", "zu", "zur", "beim", "am", "at",
        "as", "als", "on", "in", "the", "my", "mein", "meinem", "das", "der", "die", "den", "dem", "was", "war", "had", "hatte",
        "a", "an", "ein", "eine", "einen", "einem",
    ]

    /// Meal words that start a part ("lunch", "Mittagessen", "abends", "zwischendurch").
    static let spokenMealWords: Set<String> = [
        "breakfast", "lunch", "dinner", "supper", "snack", "snacks", "fruhstuck", "mittag", "mittagessen", "abendessen",
        "nachtmahl", "abendbrot", "abend", "jause", "morgens", "mittags", "abends", "nachmittags", "zwischendurch",
        "yesterday", "gestern", "vorgestern", "today", "heute", "tonight", "afternoon", "morning", "evening", "nachmittag",
    ]

    /// Before a meal or day word, with the joining words in front of it ("and for lunch").
    static func splitBeforeMeals(_ text: String) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count > 2 else { return [text] }
        let keys = words.map { SearchText.normalize($0.trimmingCharacters(in: .punctuationCharacters)) }
        var cuts: [Int] = []
        for index in 1..<words.count where spokenMealWords.contains(keys[index]) {
            // A meal noun right after food is food ("protein snack"): only after a lead word or at a
            // clause start. Adverbs and day words always cut.
            let adverb = ["morgens", "mittags", "abends", "nachmittags", "zwischendurch", "yesterday", "gestern", "vorgestern",
                          "tonight", "heute", "today"].contains(keys[index])
            guard adverb || mealLeads.contains(keys[index - 1]) else { continue }
            var start = index
            while start > 0, mealLeads.contains(keys[start - 1]), !(cuts.last.map { $0 >= start - 1 } ?? false) {
                start -= 1
            }
            if start > 0, cuts.last != start { cuts.append(start) }
        }
        guard !cuts.isEmpty else { return [text] }
        var parts: [String] = []
        var begin = 0
        for cut in cuts where cut > begin {
            parts.append(words[begin..<cut].joined(separator: " "))
            begin = cut
        }
        parts.append(words[begin...].joined(separator: " "))
        return parts
    }

    /// Filler at the start of a spoken line ("sorry", "um", "I forgot to log") and verbs that
    /// join a meal to its food ("was", "war").
    static let spokenFillers: [String] = [
        "sorry", "oh", "um", "uh", "uhm", "erm", "äh", "ähm", "öhm", "hm", "hmm", "okay", "ok", "well", "so", "also", "naja",
        "and then", "and", "then", "und dann", "und", "dann", "danach", "later", "später", "i forgot to log", "i forgot",
        "forgot to log", "hab vergessen einzutragen", "ich hab vergessen", "hab vergessen", "ich habe vergessen",
        "vergessen", "was", "were", "war", "waren", "is", "ist", "i had", "i ate", "ich hatte", "hatte", "es gab", "gab es",
        "there was", "it was", "das war", "a bit of", "ein bisschen", "that's all", "that is all", "das war's", "das wars",
        "nothing else", "sonst nichts",
    ].sorted { $0.count > $1.count }

    static func withoutFiller(_ text: String) -> String {
        var result = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?–-"))
        var changed = true
        while changed {
            changed = false
            for filler in spokenFillers {
                let lowered = result.lowercased()
                if lowered == filler {
                    return ""
                }
                if lowered.hasPrefix(filler + " ") || lowered.hasPrefix(filler + ",") {
                    result = String(result.dropFirst(filler.count)).trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?–-"))
                    changed = true
                    break
                }
                if lowered.hasSuffix(" " + filler) {
                    result = String(result.dropLast(filler.count)).trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?–-"))
                    changed = true
                    break
                }
            }
        }
        return result
    }

    /// "as a snack", "for lunch", "today": only meal, day and joining words.
    static func isOnlyMealWords(_ text: String) -> Bool {
        let words = text.split(whereSeparator: \.isWhitespace)
            .map { SearchText.normalize($0.trimmingCharacters(in: .punctuationCharacters)) }.filter { !$0.isEmpty }
        return !words.isEmpty && words.allSatisfy { mealLeads.contains($0) || spokenMealWords.contains($0) }
    }

    static func isOnlyFiller(_ text: String) -> Bool {
        let words = SearchText.tokens(text)
        let fillers: Set<String> = ["a", "an", "the", "ein", "eine", "einen", "einem", "some", "etwas", "today", "heute",
                                    "log", "eintragen", "to", "noch", "also", "too", "auch"]
        return words.allSatisfy { fillers.contains($0) }
    }

    // MARK: The demo

    /// The check-in demo's words (made up).
    public static func demoTranscript(_ language: CallLanguage) -> String {
        switch language {
        case .english:
            "Sorry, I forgot to log today. Breakfast was two eggs and a toast, for lunch a schnitzel with potato salad, "
                + "dinner a pizza margherita, and an apple as a snack. That's all."
        case .german:
            "Sorry, hab vergessen einzutragen. Zum Frühstück zwei Eier und ein Toast, zu Mittag ein Schnitzel mit "
                + "Erdäpfelsalat, am Abend eine Pizza Margherita, und zwischendurch einen Apfel. Das war's."
        }
    }

    /// The check-in demo's answer (made-up values; never sent): four meals in one proposal.
    /// `meals`: the slot ids for breakfast, lunch, dinner and snack (by id, else by position).
    public static func demoCallAnswer(day: DayKey, meals: [MealSlot] = MealSlot.defaults) -> String {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        func slot(_ id: String, _ position: Int) -> String {
            if slots.contains(where: { $0.id == id }) { return id }
            return slots.indices.contains(position) ? slots[position].id : slots[0].id
        }
        let dayText = AIJSON.string(day.rawValue).jsonString
        func entry(_ food: String, _ meal: String, _ amount: Double, _ unit: String) -> String {
            #"{"day":\#(dayText),"meal":\#(AIJSON.string(meal).jsonString),"food":"\#(food)","amount":\#(AIAssistant.number(amount, decimals: 1).jsonString),"unit":"\#(unit)"}"#
        }
        let foods = [
            #"{"key":"k1","name":"Egg, boiled","name_de":"Ei, gekocht","unit":"g","per_100":{"energy_kcal":155,"protein_g":13,"carbs_g":1.1,"fat_g":11},"servings":[{"name":"piece","amount":50}],"estimate":true}"#,
            #"{"key":"k2","name":"Toast","name_de":"Toast","unit":"g","per_100":{"energy_kcal":265,"protein_g":9,"carbs_g":49,"fat_g":3.2,"fiber_g":2.7},"servings":[{"name":"slice","amount":25}],"estimate":true}"#,
            #"{"key":"k3","name":"Wiener schnitzel with potato salad","name_de":"Wiener Schnitzel mit Erdäpfelsalat","unit":"g","per_100":{"energy_kcal":210,"protein_g":11,"carbs_g":16,"fat_g":11,"fiber_g":1.2},"servings":[{"name":"plate","amount":400}],"estimate":true}"#,
            #"{"key":"k4","name":"Pizza margherita","name_de":"Pizza Margherita","unit":"g","per_100":{"energy_kcal":250,"protein_g":11,"carbs_g":31,"fat_g":9,"fiber_g":2},"servings":[{"name":"pizza","amount":330}],"estimate":true}"#,
            #"{"key":"k5","name":"Apple","name_de":"Apfel","unit":"g","per_100":{"energy_kcal":52,"protein_g":0.3,"carbs_g":14,"fat_g":0.2,"fiber_g":2.4},"servings":[{"name":"piece","amount":180}],"estimate":true}"#,
        ]
        let entries = [
            entry("k1", slot("breakfast", 0), 2, "piece"),
            entry("k2", slot("breakfast", 0), 1, "slice"),
            entry("k3", slot("lunch", 1), 1, "plate"),
            entry("k4", slot("dinner", 2), 1, "pizza"),
            entry("k5", slot("snack", 3), 1, "piece"),
        ]
        return #"{"note":"I counted the schnitzel plate as about 400 g.","foods":["# + foods.joined(separator: ",")
            + #"],"entries":["# + entries.joined(separator: ",") + "]}"
    }
}
