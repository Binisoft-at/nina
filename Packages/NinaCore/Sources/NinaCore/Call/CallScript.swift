import Foundation

// Round 10 ("Nina calls you"): everything Nina says in a check-in, in English and German (the
// food-name language), built from the diary and the goals only. The input type has no field for
// anything from Apple Health: "left" is the day's target minus what was eaten, without the activity
// bonus, so nothing derived from Health can reach the voice service. No AI request is needed for
// these lines – they are instant, free and always the same for the same day.
//
// Voice rules (docs/AI.md → Nina's voice, VoiceLintTests – with a German word list for these
// lines): no judgement about food, no guilt, never "too much"; a day with little logged means
// "maybe something is missing". Nina says "kcal" on screen; `SpeakableText` makes it "calories" /
// "Kalorien" for the voice.

/// One sentence (or a few) Nina says: the caption on screen and the words for the voice.
public struct CallLine: Equatable, Hashable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case opening, listen, retry, working, slow, readback, confirmAgain, askChange, done, goodbye, cancelled
        case allDone, notFood, problem
        /// Build 85: an answer to a question from the diary (`CallQuestion`), and Ask Nina's reply
        /// read out in voice mode (`VoiceChatFlow`).
        case answer, reply
    }

    public var kind: Kind
    public var caption: String
    /// `caption` as a voice reads it (`SpeakableText`).
    public var spoken: String
    public var language: CallLanguage
    /// The caption while the review card lists the foods: only the question – the card shows the
    /// exact total, what is left and the Add, so the rounded sum the voice says isn't repeated next
    /// to them (the voice still says the whole line). Nil: `caption`.
    public var shortCaption: String?

    public init(_ kind: Kind, _ caption: String, language: CallLanguage) {
        self.kind = kind
        self.caption = caption
        self.spoken = SpeakableText.speech(caption, language: language)
        self.language = language
    }
}

/// Nina's lines in a check-in.
public enum CallScript {
    /// One diary day as Nina talks about it – diary values and the goals' targets only.
    public struct DayFacts: Equatable, Sendable {
        /// Meals with eaten or skipped food.
        public var logged: Set<String>
        /// kcal and protein (g) eaten.
        public var energy: Double
        public var protein: Double
        /// The day's targets from the goals and the plan (0: none) – never with an activity bonus.
        public var energyGoal: Double
        public var proteinGoal: Double

        public init(logged: Set<String> = [], energy: Double = 0, protein: Double = 0, energyGoal: Double = 0, proteinGoal: Double = 0) {
            self.logged = logged
            self.energy = CallScript.clean(energy)
            self.protein = CallScript.clean(protein)
            self.energyGoal = CallScript.clean(energyGoal)
            self.proteinGoal = CallScript.clean(proteinGoal)
        }

        /// Anything logged at all.
        public var hasEntries: Bool { !logged.isEmpty || energy >= 0.5 }
    }

    public struct Input: Equatable, Sendable {
        public var language: CallLanguage
        public var meals: [MealSlot]
        /// Now on the clock (minutes after midnight) and the diary's day start.
        public var minutes: Int
        public var dayStartHour: Int
        public var today: DayFacts
        /// Yesterday, when known: its open main meals are mentioned when it has something logged
        /// (a day with nothing logged at all is a break, and breaks are fine).
        public var yesterday: DayFacts?

        public init(language: CallLanguage, meals: [MealSlot], minutes: Int, dayStartHour: Int = 0, today: DayFacts,
                    yesterday: DayFacts? = nil) {
            self.language = language
            self.meals = meals.isEmpty ? MealSlot.defaults : meals
            self.minutes = minutes
            self.dayStartHour = dayStartHour
            self.today = today
            self.yesterday = yesterday
        }

        /// Today's open main meals at `minutes`.
        public var openToday: [MealSlot] {
            CallPlan.openMeals(logged: today.logged, at: minutes, meals: meals, dayStartHour: dayStartHour)
        }

        /// Yesterday's open main meals – only when yesterday has something logged.
        public var openYesterday: [MealSlot] {
            guard let yesterday, yesterday.hasEntries else { return [] }
            // The whole day is over: every main meal counts.
            return CallPlan.openMeals(logged: yesterday.logged, at: 1439, meals: meals, dayStartHour: 0)
        }

        /// kcal left today (target − eaten, rounded to 10); nil without a target or when nothing is left.
        public var energyLeft: Double? {
            guard today.energyGoal > 0 else { return nil }
            let left = CallScript.roundedTen(today.energyGoal - today.energy)
            return left > 0 ? left : nil
        }

        /// Protein left today in g; nil without a target or when nothing is left.
        public var proteinLeft: Double? {
            guard today.proteinGoal > 0 else { return nil }
            let left = (today.proteinGoal - today.protein).rounded()
            return left > 0 ? left : nil
        }
    }

    // MARK: The opening

    /// Nina's first words: what is still open today (and yesterday), what is left, and the question.
    public static func opening(_ input: Input) -> CallLine {
        let german = input.language == .german
        let open = input.openToday
        let yesterday = input.openYesterday
        var sentences = [german ? "Hallo, hier ist Nina." : "Hi, it's Nina."]
        let little = input.today.energyGoal > 0 && input.today.energy < input.today.energyGoal * CallPlan.littleLoggedShare
        if !input.today.hasEntries {
            sentences.append(german ? "Für heute ist noch nichts eingetragen." : "Nothing is logged for today yet.")
        } else if !open.isEmpty {
            let names = open.map { mealName($0, language: input.language) }
            if german {
                sentences.append("Noch nicht eingetragen: \(list(names, language: .german)).")
            } else {
                let listed = capitalized(list(names, language: .english))
                sentences.append("\(listed) \(names.count == 1 ? "isn't" : "aren't") logged yet.")
            }
            if let left = leftText(input) { sentences.append(left) }
        } else if little {
            let eaten = kcal(roundedTen(input.today.energy), input.language)
            sentences.append(german ? "Heute stehen bisher \(eaten) drin – fehlt noch etwas?" : "Today has \(eaten) so far – is anything missing?")
        } else {
            let eaten = kcal(roundedTen(input.today.energy), input.language)
            sentences.append(german ? "Heute sieht vollständig aus – \(eaten) eingetragen." : "Today looks complete – \(eaten) logged.")
        }
        if !yesterday.isEmpty {
            let names = yesterday.map { mealName($0, language: input.language) }
            if german {
                sentences.append("Von gestern noch offen: \(list(names, language: .german)).")
            } else {
                let too = open.isEmpty && input.today.hasEntries ? "" : " too"
                sentences.append("Yesterday's \(list(names, language: .english)) \(names.count == 1 ? "is" : "are") still open\(too).")
            }
        }
        let asksForMore = input.today.hasEntries && open.isEmpty && yesterday.isEmpty && !little
        if asksForMore {
            sentences.append(german ? "Möchtest du noch etwas ergänzen?" : "Anything to add?")
        } else if !(input.today.hasEntries && open.isEmpty && little && yesterday.isEmpty) {
            sentences.append(german ? "Was hattest du?" : "What did you have?")
            if open.count + yesterday.count >= 2 || !input.today.hasEntries {
                sentences.append(german ? "Erzähl einfach Mahlzeit für Mahlzeit – alles auf einmal passt."
                                        : "Just tell me meal by meal – all in one go is fine.")
            }
        }
        return CallLine(.opening, sentences.joined(separator: " "), language: input.language)
    }

    /// "820 kcal and 60 g protein left." / "Offen sind noch 820 kcal und 60 g Eiweiß."
    static func leftText(_ input: Input) -> String? {
        let german = input.language == .german
        var parts: [String] = []
        if let energy = input.energyLeft { parts.append(kcal(energy, input.language)) }
        if let protein = input.proteinLeft {
            // A no-break space keeps the number with its unit when the caption wraps.
            parts.append("\(grouped(protein, input.language))\u{00A0}g " + (german ? "Eiweiß" : "protein"))
        }
        guard !parts.isEmpty else { return nil }
        let listed = list(parts, language: input.language)
        return german ? "Offen sind noch \(listed)." : "\(capitalized(listed)) left."
    }

    // MARK: The readback

    /// What Nina understood, as the review shows it.
    public struct Readback: Equatable, Sendable {
        public struct Meal: Equatable, Sendable {
            /// A meal slot id.
            public var meal: String
            /// Days from today (0 today, −1 yesterday).
            public var dayOffset: Int
            /// The foods as the review names them ("2 × Egg", "Schnitzel").
            public var items: [String]
            public var energy: Double

            public init(meal: String, dayOffset: Int = 0, items: [String], energy: Double) {
                self.meal = meal
                self.dayOffset = dayOffset
                self.items = items
                self.energy = CallScript.clean(energy)
            }
        }

        public var meals: [Meal]
        /// kcal of everything in the review.
        public var energy: Double
        /// Today's target − (eaten + today's part of the review), without any activity bonus, in
        /// whole kcal as the review shows it (`LogReview.left`); nil without a target.
        public var leftAfter: Double?

        public init(meals: [Meal], energy: Double, leftAfter: Double? = nil) {
            self.meals = meals
            self.energy = CallScript.clean(energy)
            self.leftAfter = leftAfter.flatMap { $0.isFinite ? $0 : nil }
        }
    }

    /// Most foods named per meal; the rest are "and 2 more".
    public static let itemsPerMeal = 3

    /// "Breakfast: 2 eggs and toast. Lunch: schnitzel. That's 2,140 kcal – 160 kcal left. Shall I add it?"
    /// The sums are rounded to ten for the voice; the short caption is only the question.
    public static func readback(_ readback: Readback, meals: [MealSlot], language: CallLanguage) -> CallLine {
        let german = language == .german
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        var sentences: [String] = []
        for meal in readback.meals where !meal.items.isEmpty {
            let slot = slots.first { $0.id == meal.meal } ?? MealSlot(id: meal.meal, name: meal.meal, emoji: "", minutes: 0)
            var name = mealName(slot, language: language)
            switch meal.dayOffset {
            case 0: name = capitalized(name)
            case -1: name = german ? "Gestern, \(name)" : "Yesterday's \(name)"
            default:
                let days = -meal.dayOffset
                name = german ? "Vor \(days) Tagen, \(name)" : "\(capitalized(name)), \(days) days ago"
            }
            var items = Array(meal.items.prefix(itemsPerMeal))
            let more = meal.items.count - items.count
            if more > 0 { items.append(german ? "\(more) weitere" : "\(more) more") }
            sentences.append("\(name): \(list(items, language: language)).")
        }
        let total = kcal(roundedTen(readback.energy), language)
        var sum = german ? "Das sind \(total)" : "That's \(total)"
        if let left = readback.leftAfter.map(roundedTen), left > 0 {
            sum += german ? " – danach sind noch \(kcal(left, language)) offen." : " – \(kcal(left, language)) left after this."
        } else {
            sum += "."
        }
        let ask = german ? "Soll ich das eintragen?" : "Shall I add it?"
        sentences.append(sum)
        sentences.append(ask)
        var line = CallLine(.readback, sentences.joined(separator: " "), language: language)
        line.shortCaption = ask
        return line
    }

    // MARK: The fixed lines

    /// The lines that don't depend on the day.
    public static func line(_ kind: CallLine.Kind, language: CallLanguage) -> CallLine {
        let german = language == .german
        let text: String
        switch kind {
        case .listen:
            text = german ? "Leg los – ich höre zu." : "Go ahead – I'm listening."
        case .retry:
            text = german ? "Ich hab nichts gehört. Sag mir einfach, was du gegessen hast – zum Beispiel: Frühstück Müsli, Mittag ein Schnitzel."
                          : "I didn't catch anything. Just tell me what you ate – for example: breakfast muesli, lunch a schnitzel."
        case .working:
            text = german ? "Einen Moment – ich rechne deine Mahlzeiten aus." : "One moment – I'm working out your meals."
        case .slow:
            text = german ? "Gleich hab ich's." : "Almost there."
        case .confirmAgain:
            text = german ? "Soll ich das eintragen? Sag ja oder nein – oder tipp auf Add."
                          : "Shall I add it? Say yes or no – or tap Add."
        case .askChange:
            text = german ? "Okay – was soll ich ändern? Sag es mir, oder änder es am Bildschirm."
                          : "Okay – what should I change? Tell me, or fix it on screen."
        case .done:
            text = german ? "Erledigt – es steht im Tagebuch. Noch etwas?" : "Done – it's in your diary. Anything else?"
        case .goodbye:
            text = german ? "Danke – bis bald!" : "Thanks – bye for now!"
        case .cancelled:
            text = german ? "Okay, ich hab nichts eingetragen. Sag es mir einfach nochmal, wenn du magst."
                          : "Okay, I didn't add anything. Tell me again whenever you like."
        case .allDone:
            text = german ? "Sieht aus, als wäre heute schon alles eingetragen – danke! Es gibt nichts zu tun."
                          : "Looks like today is all logged already – thanks! Nothing to do."
        case .notFood:
            text = german ? "Ich hab da kein Essen herausgehört. Nochmal?" : "I didn't hear any food in that. Try once more?"
        case .opening, .readback, .problem, .answer, .reply:
            // Built from the day (`opening`, `readback`, `answer`), the problem (`problem`) or Ask
            // Nina's answer (`reply`).
            text = german ? "Hallo, hier ist Nina." : "Hi, it's Nina."
        }
        return CallLine(kind, text, language: language)
    }

    /// What Nina says when something stands in the way (the screen shows `CallFlow.Problem.title`).
    public static func problem(_ problem: CallFlow.Problem, language: CallLanguage) -> CallLine {
        let german = language == .german
        let text: String
        switch problem {
        case .noMicrophone:
            text = german ? "Ich kann dich nicht hören – ich habe keinen Zugriff aufs Mikrofon. Du kannst es auch tippen."
                          : "I can't hear you – I don't have access to the microphone. You can type instead."
        case .noSpeechRecognition:
            text = german ? "Die Spracherkennung ist hier nicht verfügbar. Du kannst es auch tippen."
                          : "Speech recognition isn't available here. You can type instead."
        case .aiNotReady:
            text = german ? "Um aus dem Gesagten Mahlzeiten zu machen, braucht Nina die KI – richte sie in Settings unter AI ein."
                          : "To turn what you say into meals, Nina needs AI – set it up in Settings, AI."
        case .offline:
            text = german ? "Ich komme gerade nicht ins Internet. Versuch es gleich nochmal, oder tipp es ein."
                          : "I can't reach the internet right now. Try again in a moment, or type it."
        case .timedOut:
            text = german ? "Das hat zu lange gedauert. Nochmal versuchen?" : "That took too long. Shall we try again?"
        case .nothingHeard:
            text = german ? "Ich höre immer noch nichts. Du kannst es auch tippen." : "I still can't hear anything. You can type it instead."
        case .couldntWorkOut:
            text = german ? "Das hab ich nicht hinbekommen. Versuch es nochmal, oder tipp es ein."
                          : "I couldn't work that out. Try again, or type it."
        case .keyRejected:
            text = german ? "Der KI-Schlüssel funktioniert gerade nicht – schau in Settings unter AI."
                          : "The AI key doesn't work right now – have a look at Settings, AI."
        case .busy:
            text = german ? "Die KI ist gerade ausgelastet. Versuch es gleich nochmal." : "The AI is busy right now. Try again in a moment."
        case .saveFailed:
            text = german ? "Das ließ sich nicht speichern – es wurde nichts eingetragen. Nochmal?"
                          : "That didn't save – nothing was added. Try again?"
        }
        return CallLine(.problem, text, language: language)
    }

    // MARK: Words

    /// A meal as Nina says it: a built-in meal with its usual name in the call's language
    /// ("lunch", "Mittagessen"), a renamed or own meal by its own name.
    public static func mealName(_ slot: MealSlot, language: CallLanguage) -> String {
        if let builtIn = MealSlot.defaults.first(where: { $0.id == slot.id }), builtIn.name == slot.name {
            switch (slot.id, language) {
            case ("breakfast", .english): return "breakfast"
            case ("lunch", .english): return "lunch"
            case ("dinner", .english): return "dinner"
            case ("snack", .english): return "snack"
            case ("breakfast", .german): return "Frühstück"
            case ("lunch", .german): return "Mittagessen"
            case ("dinner", .german): return "Abendessen"
            case ("snack", .german): return "Snack"
            default: break
            }
        }
        return slot.name
    }

    /// "A", "A and B", "A, B and C" ("und" in German).
    public static func list(_ items: [String], language: CallLanguage) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        let and = language == .german ? " und " : " and "
        return items.dropLast().joined(separator: ", ") + and + items[items.count - 1]
    }

    /// "820 kcal" with the language's grouping ("2,140 kcal", "2.140 kcal") and a no-break space,
    /// so a wrapped caption never ends a line on the number ("890 | kcal").
    static func kcal(_ value: Double, _ language: CallLanguage) -> String {
        grouped(value, language) + "\u{00A0}kcal"
    }

    /// A whole number with the language's grouping: "2,140" / "2.140" (the same on every platform).
    public static func grouped(_ value: Double, _ language: CallLanguage) -> String {
        guard value.isFinite, abs(value) < 1e12 else { return "0" }
        let whole = Int(value.rounded())
        let digits = String(abs(whole))
        var groups: [String] = []
        var end = digits.endIndex
        while end > digits.startIndex {
            let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
            groups.insert(String(digits[start..<end]), at: 0)
            end = start
        }
        return (whole < 0 ? "-" : "") + groups.joined(separator: language == .german ? "." : ",")
    }

    static func roundedTen(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return (value / 10).rounded() * 10
    }

    static func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    static func clean(_ value: Double) -> Double {
        value.isFinite ? max(0, value) : 0
    }
}
