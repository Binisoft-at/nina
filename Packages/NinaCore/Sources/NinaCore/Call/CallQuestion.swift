import Foundation

// Build 85 (owner: "how many calories do i have left?" → "I didn't hear any food in that"): a
// question in the check-in is a question, not food. The check-in screen is the fallback when Ask
// Nina isn't set up (Ask Nina in voice mode is the check-in otherwise – App/Sources/AI/
// AskNina+Voice.swift), so it answers what the diary can tell by itself – kcal and protein left,
// what is logged so far or at a meal, which main meals are still open – instantly, free and never
// with anything from Apple Health ("left" is the target minus what was eaten, as in the opening).
// Anything else: "I can answer that once Ask Nina is set up in Settings → AI." – or, when Nina can
// be reached after all, the question goes to Ask Nina (`CallFlow.Effect.openAskNina`).

/// Questions the check-in answers from the diary.
public enum CallQuestion {
    /// What a question asks about.
    public enum Topic: Equatable, Sendable {
        /// "How many calories do I have left?"
        case energyLeft
        /// "How much protein is left?" / "How much protein did I have?"
        case protein
        /// "How many calories have I had today?"
        case eaten
        /// "What did I have for lunch?" – a meal slot id.
        case meal(String)
        /// "What's still missing?" / "Was fehlt noch?"
        case openMeals
    }

    /// One food as logged.
    public struct Food: Equatable, Sendable {
        public var name: String
        public var energy: Double

        public init(name: String, energy: Double) {
            self.name = name
            self.energy = energy.isFinite ? max(0, energy) : 0
        }
    }

    /// Today as the answers see it: the opening's facts (diary values and the plan's targets – never
    /// Health), and the foods eaten at each meal in diary order.
    public struct Input: Equatable, Sendable {
        public var script: CallScript.Input
        public var today: DayKey
        /// Meal slot id → the foods eaten there (planned food doesn't count).
        public var foods: [String: [Food]]
        /// Meals marked as skipped (with nothing eaten).
        public var skipped: Set<String>

        public init(script: CallScript.Input, today: DayKey, foods: [String: [Food]] = [:], skipped: Set<String> = []) {
            self.script = script
            self.today = today
            self.foods = foods
            self.skipped = skipped
        }

        /// From the check-in's diary entries (`CallDiary.Entry` with their names).
        public init(script: CallScript.Input, today: DayKey, entries: [CallDiary.Entry]) {
            var foods: [String: [Food]] = [:]
            var skipped = Set<String>()
            for entry in entries {
                switch entry.status {
                case .eaten: foods[entry.meal, default: []].append(Food(name: entry.name, energy: entry.energy))
                case .skipped: skipped.insert(entry.meal)
                case .planned: break
                }
            }
            self.init(script: script, today: today, foods: foods, skipped: skipped.subtracting(foods.keys))
        }
    }

    // MARK: Is it a question?

    /// Words that start a question besides Log Food's (`OmniText.isQuestion`): "do I", "did I",
    /// "have I", "which", "tell me", "welche", "wann", "bin ich" …
    static let questionStarts: Set<String> = [
        "do", "did", "does", "have", "has", "am", "are", "which", "when", "where", "who", "could", "would", "will",
        "welche", "welcher", "welches", "wann", "wo", "wer", "bin", "hast", "ist", "sind", "wieviele", "darf",
    ]

    /// A question rather than food: Log Food's question rule, or one of `questionStarts` with at
    /// least two more words, or "tell me …" / "sag mir …".
    public static func isQuestion(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let words = SearchText.tokens(trimmed)
        guard let first = words.first else { return false }
        // "What I had was a pizza" / "Was ich hatte: ein Schnitzel" tell, they don't ask.
        if ["what", "was"].contains(first), words.count >= 2, ["i", "ich"].contains(words[1]) { return false }
        if OmniText.isQuestion(trimmed) { return true }
        if words.count >= 3, questionStarts.contains(first) { return true }
        if words.count >= 3, ["tell", "sag", "sage"].contains(first), ["me", "mir"].contains(words[1]) { return true }
        return false
    }

    // MARK: What it asks about

    static let energyWords: Set<String> = ["calorie", "calories", "kcal", "cal", "kalorie", "kalorien", "energy", "energie",
                                           "kilokalorien"]
    static let proteinWords: Set<String> = ["protein", "proteins", "proteine", "eiweiss"]
    static let leftWords: Set<String> = ["left", "remaining", "remain", "remains", "still", "budget", "available", "ubrig",
                                         "noch", "verbleibend", "rest", "spare"]
    static let eatenWords: Set<String> = ["eaten", "ate", "had", "logged", "consumed", "gegessen", "hatte", "gehabt",
                                          "eingetragen", "far", "bisher", "total", "insgesamt"]
    static let missingWords: Set<String> = ["missing", "open", "fehlt", "fehlen", "offen", "unlogged"]
    /// The person or today: "how many calories in a banana?" is no question about the diary.
    static let personalWords: Set<String> = ["i", "me", "my", "mine", "ich", "mir", "mich", "mein", "meine", "meinem", "meinen",
                                             "meiner", "today", "heute"]
    /// Past or logged: "what did I have for lunch?" asks the diary; "what should I eat for dinner?"
    /// asks for advice (Ask Nina).
    static let pastWords: Set<String> = ["did", "were", "steht", "stehen"]
    static let mealWords: Set<String> = ["meal", "meals", "mahlzeit", "mahlzeiten", "what", "was", "which", "welche", "welcher"]

    /// The topic of a question, or nil when the diary can't answer it here (another day, advice,
    /// a food's values – anything that needs Ask Nina).
    public static func topic(_ text: String, today: DayKey, meals: [MealSlot], calendar: Calendar = .current) -> Topic? {
        let words = SearchText.tokens(text)
        guard !words.isEmpty else { return nil }
        let reading = OmniText.read(text, today: today, meals: meals, calendar: calendar)
        // Another day ("what did I have yesterday?") is for Ask Nina.
        if let day = reading.day, day != today { return nil }
        let has = { (set: Set<String>) in words.contains { set.contains($0) } }
        let asksLeft = has(leftWords)
        // English "was" is past ("how many calories was lunch"); German "was" opens a question.
        let past = has(eatenWords) || has(pastWords) || words.dropFirst().contains("was")
        let personal = has(personalWords)
        if has(proteinWords) { return asksLeft || past || personal ? .protein : nil }
        if let meal = reading.meal ?? mealNamed(words, meals: meals), past || has(missingWords),
           !(has(energyWords) && asksLeft) {
            return .meal(meal)
        }
        if has(energyWords) {
            if asksLeft { return .energyLeft }
            return past || personal ? .eaten : nil
        }
        if has(missingWords), personal || has(mealWords) { return .openMeals }
        // "How much can I still eat?" / "Wie viel kann ich noch essen?"
        if asksLeft, personal, words.contains(where: { ["eat", "essen"].contains($0) }) { return .energyLeft }
        // "What have I eaten today?" / "Was habe ich heute gegessen?"
        if has(eatenWords), personal, words.contains(where: { ["what", "was", "much", "viel", "how", "wie"].contains($0) }) {
            return .eaten
        }
        return nil
    }

    /// A meal named by the person's own meal names ("Jause", "Pre-workout"), whole words only.
    static func mealNamed(_ words: [String], meals: [MealSlot]) -> String? {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        for slot in slots {
            let name = SearchText.tokens(slot.name)
            guard !name.isEmpty else { continue }
            if containsPhrase(words, name) { return slot.id }
        }
        return nil
    }

    static func containsPhrase(_ words: [String], _ phrase: [String]) -> Bool {
        guard !phrase.isEmpty, phrase.count <= words.count else { return false }
        for start in 0...(words.count - phrase.count) where Array(words[start..<(start + phrase.count)]) == phrase {
            return true
        }
        return false
    }

    // MARK: The answers

    /// The answer from the diary, or nil when the question needs Ask Nina.
    public static func answer(_ text: String, input: Input, calendar: Calendar = .current) -> CallLine? {
        guard let topic = topic(text, today: input.today, meals: input.script.meals, calendar: calendar) else { return nil }
        return answer(topic, input: input)
    }

    /// The answer to `topic`, in the check-in's language.
    public static func answer(_ topic: Topic, input: Input) -> CallLine {
        let language = input.script.language
        let german = language == .german
        let today = input.script.today
        let text: String
        switch topic {
        case .energyLeft:
            if today.energyGoal > 0 {
                let left = (today.energyGoal - today.energy).rounded()
                if left >= 1 {
                    text = german ? "Du hast heute noch \(kcal(left, language)) übrig." : "You have \(kcal(left, language)) left today."
                } else {
                    let goal = kcal(today.energyGoal, language)
                    let eaten = kcal(today.energy, language)
                    text = german ? "Dein Tagesziel von \(goal) ist erreicht – eingetragen sind \(eaten)."
                                  : "You've reached today's target of \(goal) – \(eaten) are logged."
                }
            } else {
                let eaten = kcal(today.energy, language)
                text = german ? "Für heute ist kein Kalorienziel eingestellt – bisher sind \(eaten) eingetragen."
                              : "There's no calorie target for today – \(eaten) are logged so far."
            }
        case .protein:
            let eaten = grams(today.protein, language)
            if today.proteinGoal > 0 {
                let left = (today.proteinGoal - today.protein).rounded()
                if left >= 1 {
                    text = german ? "Du hast heute noch \(grams(left, language)) Eiweiß offen – bisher \(eaten)."
                                  : "You have \(grams(left, language)) protein left today – \(eaten) so far."
                } else {
                    let goal = grams(today.proteinGoal, language)
                    text = german ? "Dein Eiweißziel von \(goal) ist erreicht – bisher \(eaten)."
                                  : "You've reached today's protein target of \(goal) – \(eaten) so far."
                }
            } else {
                text = german ? "Für heute ist kein Eiweißziel eingestellt – bisher \(eaten)."
                              : "There's no protein target for today – \(eaten) so far."
            }
        case .eaten:
            if !today.hasEntries {
                text = german ? "Für heute ist noch nichts eingetragen." : "Nothing is logged for today yet."
            } else {
                let energy = kcal(today.energy, language)
                let protein = grams(today.protein, language)
                var sentence = german ? "Heute sind \(energy) und \(protein) Eiweiß eingetragen."
                                      : "You've logged \(energy) and \(protein) protein today."
                if today.energyGoal > 0 {
                    let left = (today.energyGoal - today.energy).rounded()
                    if left >= 1 { sentence += german ? " Offen sind noch \(kcal(left, language))." : " \(kcal(left, language)) left." }
                }
                text = sentence
            }
        case .meal(let id):
            let slots = input.script.meals
            let slot = slots.first { $0.id == id } ?? MealSlot(id: id, name: id, emoji: "", minutes: 0)
            let name = CallScript.mealName(slot, language: language)
            let foods = input.foods[id] ?? []
            if !foods.isEmpty {
                var items = foods.prefix(CallScript.itemsPerMeal).map { shortName($0.name) }
                let more = foods.count - items.count
                if more > 0 { items.append(german ? "\(more) weitere" : "\(more) more") }
                let energy = kcal(foods.reduce(0) { $0 + $1.energy }, language)
                text = "\(CallScript.capitalized(name)): \(CallScript.list(items, language: language)) – \(energy)."
            } else if input.skipped.contains(id) {
                text = german ? "\(CallScript.capitalized(name)) ist als ausgelassen markiert." : "\(CallScript.capitalized(name)) is marked as skipped."
            } else {
                text = german ? "Für \(name) ist noch nichts eingetragen." : "Nothing is logged for \(name) yet."
            }
        case .openMeals:
            let open = input.script.openToday
            var sentences: [String] = []
            if !today.hasEntries {
                sentences.append(german ? "Für heute ist noch nichts eingetragen." : "Nothing is logged for today yet.")
            } else if open.isEmpty {
                sentences.append(german ? "Alle Hauptmahlzeiten bis jetzt sind eingetragen." : "Your main meals so far are all logged.")
            } else {
                let names = open.map { CallScript.mealName($0, language: language) }
                if german {
                    sentences.append("Noch nicht eingetragen: \(CallScript.list(names, language: .german)).")
                } else {
                    let listed = CallScript.capitalized(CallScript.list(names, language: .english))
                    sentences.append("\(listed) \(names.count == 1 ? "isn't" : "aren't") logged yet.")
                }
            }
            if let left = CallScript.leftText(input.script) { sentences.append(left) }
            text = sentences.joined(separator: " ")
        }
        return CallLine(.answer, text, language: language)
    }

    /// The question needs Ask Nina, and Ask Nina isn't set up.
    public static func needsAskNina(_ language: CallLanguage) -> CallLine {
        let german = language == .german
        var line = CallLine(.answer, german ? "Das kann ich beantworten, sobald Ask Nina eingerichtet ist – in Settings → AI."
                                            : "I can answer that once Ask Nina is set up in Settings → AI.", language: language)
        // The arrow is for the eyes; the voice says "Settings, AI", as Nina's other lines do.
        line.spoken = SpeakableText.speech(line.caption.replacingOccurrences(of: " → ", with: ", "), language: language)
        return line
    }

    // MARK: Words

    /// A logged name up to its first comma ("Egg, boiled" → "Egg").
    static func shortName(_ name: String) -> String {
        let full = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let head = full.split(separator: ",", maxSplits: 1).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? full
        return head.isEmpty ? (full.isEmpty ? "?" : full) : head
    }

    /// Whole kcal: a question gets the exact number ("743 kcal"), not the opening's rounded one.
    static func kcal(_ value: Double, _ language: CallLanguage) -> String {
        CallScript.grouped(value.rounded(), language) + "\u{00A0}kcal"
    }

    static func grams(_ value: Double, _ language: CallLanguage) -> String {
        CallScript.grouped(value.rounded(), language) + "\u{00A0}g"
    }
}
