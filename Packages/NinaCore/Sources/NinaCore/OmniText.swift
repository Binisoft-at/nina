import Foundation

// Round 9: what Log Food's field says besides the food – the day ("gestern", "letzten Montag",
// "21.12."), the meal ("zum Frühstück", "abends"), a time ("um 19:30") and lead-ins ("ich hatte",
// "I had", "… gegessen") – so "gestern abend 2 eier und toast" logs "2 eier und toast" to
// yesterday's Dinner. Whole words only: "Frühstücksei", "Sonntagsbraten" and "Snack-Gurken" stay
// food. Lead-ins come off only at the start or the end. What is left is the food that search and
// quick add get; the raw text is what Nina gets.

/// The words in Log Food's text.
public enum OmniText {
    public struct Reading: Equatable, Hashable, Sendable {
        /// What search / quick add get: the text without day, meal, time and lead-in words.
        public var food: String
        public var day: DayKey?
        /// The day words as typed ("gestern", "letzten Montag").
        public var dayWord: String?
        /// A meal slot id.
        public var meal: String?
        /// The meal words as typed ("abend", "zum Frühstück" without "zum").
        public var mealWord: String?
        /// A typed clock time, minutes after midnight.
        public var minutes: Int?
        public var isQuestion: Bool

        public init(food: String, day: DayKey? = nil, dayWord: String? = nil, meal: String? = nil, mealWord: String? = nil,
                    minutes: Int? = nil, isQuestion: Bool = false) {
            self.food = food
            self.day = day
            self.dayWord = dayWord
            self.meal = meal
            self.mealWord = mealWord
            self.minutes = minutes
            self.isQuestion = isQuestion
        }

        /// "day word “gestern” → 2026-12-22; meal word “abend” → dinner; time 19:30" (empty when none).
        public func summary() -> String {
            var parts: [String] = []
            if let day { parts.append("day word \u{201C}\(dayWord ?? "")\u{201D} → \(day.rawValue)") }
            if let meal { parts.append("meal word \u{201C}\(mealWord ?? "")\u{201D} → \(meal)") }
            if let minutes { parts.append("time \(ClockTime.text(minutes))") }
            return parts.joined(separator: "; ")
        }
    }

    /// `today`: the diary day (day start respected). Whole words only, case and umlauts folded.
    public static func read(_ text: String, today: DayKey, meals: [MealSlot], calendar: Calendar = .current) -> Reading {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let question = isQuestion(trimmed)
        let tokens = Token.split(trimmed)
        guard !tokens.isEmpty else { return Reading(food: "", isQuestion: question) }
        var scanner = Scanner(tokens: tokens, today: today, meals: meals.isEmpty ? MealSlot.defaults : meals, calendar: calendar)
        scanner.run()
        let food = scanner.removed.contains(true) ? scanner.food(from: trimmed) : trimmed
        return Reading(food: food, day: scanner.day, dayWord: scanner.dayWord, meal: scanner.meal, mealWord: scanner.mealWord,
                       minutes: scanner.minutes, isQuestion: question)
    }

    /// A question for Ask Nina, not food: it starts with how/what/why/should/can/is/wie/was/warum/
    /// wieso/soll/kann/wieviel/"wie viel"/"hab ich"/"habe ich", or ends with "?" and has at least
    /// three words ("Kaffee?" is food).
    public static func isQuestion(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = SearchText.tokens(trimmed)
        guard let first = words.first else { return false }
        let asks = trimmed.hasSuffix("?")
        if words.count >= 2 || asks {
            if questionStarts.contains(first), !(first == "can" && words.dropFirst().first == "of") { return true }
            if words.count >= 2, ["hab", "habe"].contains(first), words[1] == "ich" { return true }
        }
        let rawWords = trimmed.split(whereSeparator: \.isWhitespace).count
        return asks && rawWords >= 3
    }

    static let questionStarts: Set<String> = [
        "how", "what", "why", "should", "can", "is", "wie", "was", "warum", "wieso", "soll", "kann", "wieviel",
    ]

    // MARK: Words

    /// One word of the text as typed, with its place in the text.
    struct Token {
        let raw: String
        /// Without the punctuation around it (dots kept: "21.12.").
        let bare: String
        /// As shown in the reading ("gestern", without a final dot).
        let display: String
        /// Normalised for matching: lower case, accents and umlauts folded ("Frühstück" → "fruhstuck",
        /// "Pre-workout" → "pre workout").
        let key: String
        let range: Range<String.Index>

        static let edges = CharacterSet(charactersIn: ",;:!?()[]\"'\u{201C}\u{201D}\u{201E}\u{00AB}\u{00BB}\u{2013}\u{2014}")

        static func split(_ text: String) -> [Token] {
            var tokens: [Token] = []
            var start: String.Index?
            var index = text.startIndex
            while index < text.endIndex {
                if text[index].isWhitespace {
                    if let begin = start { tokens.append(Token(text, begin..<index)) }
                    start = nil
                } else if start == nil {
                    start = index
                }
                index = text.index(after: index)
            }
            if let begin = start { tokens.append(Token(text, begin..<text.endIndex)) }
            return tokens
        }

        init(_ text: String, _ range: Range<String.Index>) {
            self.range = range
            raw = String(text[range])
            bare = raw.trimmingCharacters(in: Token.edges)
            var shown = bare
            while shown.hasSuffix(".") { shown.removeLast() }
            display = shown
            key = OmniText.key(raw)
        }

        /// The word ends with a mark that separates foods ("Eier,").
        var endsWithSeparator: Bool { raw.hasSuffix(",") || raw.hasSuffix(";") }
    }

    /// Normalised words of a phrase, joined by single spaces.
    static func key(_ text: String) -> String { SearchText.tokens(text).joined(separator: " ") }

    static func table<T>(_ pairs: [(String, T)]) -> [String: T] {
        var result: [String: T] = [:]
        for (phrase, value) in pairs { result[key(phrase)] = value }
        return result
    }

    /// Day words: days from today.
    static let dayWords: [String: Int] = table([
        ("today", 0), ("heute", 0), ("yesterday", -1), ("gestern", -1), ("vorgestern", -2),
        ("day before yesterday", -2), ("the day before yesterday", -2), ("tomorrow", 1), ("morgen", 1),
        ("übermorgen", 2), ("day after tomorrow", 2), ("the day after tomorrow", 2),
    ])

    /// A day and a meal in one phrase. `split`: the first word is the day word, the second the meal
    /// word ("heute | Morgen"); otherwise the phrase is both ("last night").
    struct Pair { let days: Int; let meal: String; let split: Bool }

    static let pairs: [String: Pair] = table([
        ("heute morgen", Pair(days: 0, meal: "breakfast", split: true)),
        ("heute früh", Pair(days: 0, meal: "breakfast", split: true)),
        ("this morning", Pair(days: 0, meal: "breakfast", split: false)),
        ("gestern morgen", Pair(days: -1, meal: "breakfast", split: true)),
        ("gestern früh", Pair(days: -1, meal: "breakfast", split: true)),
        ("yesterday morning", Pair(days: -1, meal: "breakfast", split: true)),
        ("morgen früh", Pair(days: 1, meal: "breakfast", split: true)),
        ("tomorrow morning", Pair(days: 1, meal: "breakfast", split: true)),
        ("last night", Pair(days: -1, meal: "dinner", split: false)),
        ("yesterday evening", Pair(days: -1, meal: "dinner", split: true)),
        ("tonight", Pair(days: 0, meal: "dinner", split: false)),
        ("this evening", Pair(days: 0, meal: "dinner", split: false)),
        ("tomorrow night", Pair(days: 1, meal: "dinner", split: true)),
        ("tomorrow evening", Pair(days: 1, meal: "dinner", split: true)),
        ("this afternoon", Pair(days: 0, meal: "snack", split: false)),
    ])

    /// Meal words that are adverbs ("abends"): never food, wherever they stand.
    static let mealAdverbs: [String: String] = table([
        ("morgens", "breakfast"), ("in der früh", "breakfast"), ("am morgen", "breakfast"), ("in the morning", "breakfast"),
        ("mittags", "lunch"), ("zu mittag", "lunch"), ("am mittag", "lunch"),
        ("abends", "dinner"), ("am abend", "dinner"), ("in the evening", "dinner"),
        ("nachmittags", "snack"), ("am nachmittag", "snack"), ("zwischendurch", "snack"),
    ])

    /// Meal words that are nouns ("Snack"): a meal only where a meal can be named – at the start,
    /// after a day, a time or a joining word ("zum Frühstück"), or after a comma – so "Protein
    /// Snack" stays food.
    static let mealNouns: [String: String] = table([
        ("breakfast", "breakfast"), ("frühstück", "breakfast"),
        ("lunch", "lunch"), ("mittag", "lunch"), ("mittagessen", "lunch"),
        ("dinner", "dinner"), ("supper", "dinner"), ("abendessen", "dinner"), ("nachtmahl", "dinner"),
        ("abendbrot", "dinner"), ("abend", "dinner"),
        ("snack", "snack"), ("snacks", "snack"), ("jause", "snack"),
    ])

    /// ISO weekday numbers (1 = Monday).
    static let weekdays: [String: Int] = table([
        ("monday", 1), ("tuesday", 2), ("wednesday", 3), ("thursday", 4), ("friday", 5), ("saturday", 6), ("sunday", 7),
        ("montag", 1), ("dienstag", 2), ("mittwoch", 3), ("donnerstag", 4), ("freitag", 5), ("samstag", 6),
        ("sonnabend", 6), ("sonntag", 7),
    ])

    /// Short weekday names: only after "am"/"on"/a qualifier, or with a dot ("Mo."), since "so" and
    /// "do" are words too.
    static let shortWeekdays: [String: Int] = table([
        ("mo", 1), ("di", 2), ("mi", 3), ("do", 4), ("fr", 5), ("sa", 6), ("so", 7),
        ("mon", 1), ("tue", 2), ("wed", 3), ("thu", 4), ("fri", 5), ("sat", 6), ("sun", 7),
    ])

    enum Qualifier { case latest, last, next }

    static let qualifiers: [String: Qualifier] = table([
        ("last", .last), ("previous", .last), ("letzten", .last), ("letzter", .last), ("letztes", .last), ("letzte", .last),
        ("vergangenen", .last), ("vergangener", .last), ("vergangene", .last),
        ("next", .next), ("nächsten", .next), ("nächster", .next), ("nächstes", .next), ("nächste", .next),
        ("kommenden", .next), ("kommender", .next), ("kommende", .next),
        ("this", .latest), ("diesen", .latest), ("dieser", .latest),
    ])

    static let months: [String: Int] = table([
        ("januar", 1), ("jänner", 1), ("jan", 1), ("january", 1), ("februar", 2), ("feber", 2), ("feb", 2), ("february", 2),
        ("märz", 3), ("mär", 3), ("mrz", 3), ("mar", 3), ("march", 3), ("april", 4), ("apr", 4), ("mai", 5), ("may", 5),
        ("juni", 6), ("jun", 6), ("june", 6), ("juli", 7), ("jul", 7), ("july", 7), ("august", 8), ("aug", 8),
        ("september", 9), ("sep", 9), ("sept", 9), ("oktober", 10), ("okt", 10), ("october", 10), ("oct", 10),
        ("november", 11), ("nov", 11), ("dezember", 12), ("dez", 12), ("december", 12), ("dec", 12),
    ])

    /// Joining words that go with a removed day, meal or time ("zum Frühstück", "am Montag").
    static let joiners: Set<String> = ["for", "zum", "zu", "zur", "beim", "am", "on", "at", "als", "as"]

    /// Lead-ins taken off the start ("ich hatte", "I had", German word order too: "gestern hatte ich").
    static let startLeadIns: Set<String> = Set([
        "i had", "i ate", "i've had", "i have had", "i just had", "just had", "had", "ate", "i've eaten", "i have eaten",
        "i'm having", "i am having", "ich hatte", "ich habe", "ich hab", "hab", "habe", "hatte", "ich aß", "es gab",
        "hatte ich", "hab ich", "habe ich", "aß ich", "gab es", "gabs", "gab's",
    ].map(key))

    /// Lead-ins taken off the end ("… gegessen").
    static let endLeadIns: Set<String> = Set(["gegessen", "getrunken", "gehabt"].map(key))

    // MARK: Reading the words

    struct Scanner {
        let tokens: [Token]
        let today: DayKey
        let meals: [MealSlot]
        let calendar: Calendar
        /// The person's own meal names ("Pre-workout", "Jause") → slot id.
        let slotNames: [String: String]
        var removed: [Bool]
        var day: DayKey?
        var dayWord: String?
        var meal: String?
        var mealWord: String?
        var minutes: Int?

        init(tokens: [Token], today: DayKey, meals: [MealSlot], calendar: Calendar) {
            self.tokens = tokens
            self.today = today
            self.meals = meals
            self.calendar = calendar
            var names: [String: String] = [:]
            for slot in meals {
                let name = OmniText.key(slot.name)
                if !name.isEmpty, names[name] == nil { names[name] = slot.id }
            }
            slotNames = names
            removed = [Bool](repeating: false, count: tokens.count)
        }

        var first: DayKey { today.adding(days: -LogTarget.pastLimit, calendar: calendar) }
        var last: DayKey { today.adding(days: LogTarget.futureLimit, calendar: calendar) }

        func hasSlot(_ id: String) -> Bool { meals.contains { $0.id == id } }

        /// The keys of tokens `start ..< start + count`, joined (nil past the end or over a removed word).
        func phrase(_ start: Int, _ count: Int) -> String? {
            guard start + count <= tokens.count else { return nil }
            guard !removed[start..<(start + count)].contains(true) else { return nil }
            return tokens[start..<(start + count)].map(\.key).joined(separator: " ")
        }

        func display(_ start: Int, _ count: Int) -> String {
            tokens[start..<(start + count)].map(\.display).joined(separator: " ")
        }

        /// The longest phrase of up to `longest` words at `start` found in `table`.
        func match<T>(_ start: Int, in table: [String: T], longest: Int = 3) -> (count: Int, value: T)? {
            for count in stride(from: longest, through: 1, by: -1) {
                if let text = phrase(start, count), let value = table[text] { return (count, value) }
            }
            return nil
        }

        mutating func remove(_ start: Int, _ count: Int) {
            for index in start..<(start + count) { removed[index] = true }
        }

        mutating func setDay(_ value: DayKey, word: String) {
            day = value
            dayWord = word
        }

        mutating func setMeal(_ id: String, word: String) {
            meal = id
            mealWord = word
        }

        mutating func run() {
            var index = 0
            while index < tokens.count {
                index += max(1, step(at: index))
            }
            takeJoiners()
            takeLeadIns()
        }

        /// Reads what starts at `index`; returns how many words it took (0: none).
        mutating func step(at index: Int) -> Int {
            guard !removed[index] else { return 0 }
            if day == nil, let (count, pair) = match(index, in: OmniText.pairs), hasSlot(pair.meal) {
                // A meal named before ("Frühstück heute Morgen") keeps its word; the pair is taken whole.
                let value = today.adding(days: pair.days, calendar: calendar)
                let split = pair.split && count == 2
                let words = display(index, count)
                setDay(value, word: split ? tokens[index].display : words)
                if meal == nil { setMeal(pair.meal, word: split ? tokens[index + 1].display : words) }
                remove(index, count)
                return count
            }
            if meal == nil, let (count, id) = match(index, in: OmniText.mealAdverbs), hasSlot(id) {
                setMeal(id, word: display(index, count))
                remove(index, count)
                return count
            }
            if day == nil, let (count, value, word) = dayPhrase(at: index) {
                setDay(value, word: word)
                remove(index, count)
                return count
            }
            if minutes == nil, let (count, value) = time(at: index) {
                minutes = value
                remove(index, count)
                return count
            }
            if meal == nil, let (count, id) = mealNoun(at: index) {
                setMeal(id, word: display(index, count))
                remove(index, count)
                return count
            }
            return 0
        }

        // Days

        /// A day word, a weekday or a date at `index`, within 30 days back and 60 ahead.
        func dayPhrase(at index: Int) -> (Int, DayKey, String)? {
            if let (count, days) = match(index, in: OmniText.dayWords, longest: 4) {
                return (count, today.adding(days: days, calendar: calendar), display(index, count))
            }
            if let found = weekday(at: index) { return found }
            if let (count, value) = date(at: index), value >= first, value <= last {
                return (count, value, display(index, count))
            }
            return nil
        }

        func weekday(at index: Int) -> (Int, DayKey, String)? {
            var qualifier = Qualifier.latest
            var start = index
            if let found = OmniText.qualifiers[tokens[index].key], !removed[index] {
                qualifier = found
                start = index + 1
            }
            guard start < tokens.count, !removed[start] else { return nil }
            let token = tokens[start]
            var number = OmniText.weekdays[token.key]
            if number == nil, let short = OmniText.shortWeekdays[token.key] {
                let before = start > 0 ? tokens[start - 1].key : ""
                if start > index || before == "am" || before == "on" || token.bare.hasSuffix(".") { number = short }
            }
            guard let target = number else { return nil }
            let weekday = today.weekday(calendar: calendar)
            var back = (weekday - target + 7) % 7
            switch qualifier {
            case .latest: break
            case .last: if back == 0 { back = 7 }
            case .next:
                var ahead = (target - weekday + 7) % 7
                if ahead == 0 { ahead = 7 }
                back = -ahead
            }
            let count = start - index + 1
            return (count, today.adding(days: -back, calendar: calendar), display(index, count))
        }

        /// "2026-12-21", "21.12.", "21.12.2026", "21. Dezember", "21 Dec", "Dec 21", "December 21st 2026".
        func date(at index: Int) -> (Int, DayKey)? {
            let text = tokens[index].bare
            if let iso = OmniText.isoDate(text, calendar: calendar) { return (1, iso) }
            if let (dayNumber, month, year) = OmniText.dottedDate(text) {
                return OmniText.resolve(day: dayNumber, month: month, year: year, today: today, calendar: calendar).map { (1, $0) }
            }
            // A number and a month name, either way round, maybe with a year after.
            if index + 1 < tokens.count, !removed[index + 1] {
                var dayNumber: Int?
                var month: Int?
                if let number = OmniText.dayNumber(text), let named = OmniText.months[tokens[index + 1].key] {
                    dayNumber = number
                    month = named
                } else if let named = OmniText.months[tokens[index].key], let number = OmniText.dayNumber(tokens[index + 1].bare) {
                    dayNumber = number
                    month = named
                }
                if let dayNumber, let month {
                    var count = 2
                    var year: Int?
                    if index + 2 < tokens.count, !removed[index + 2], let typed = Int(tokens[index + 2].display),
                       (1900...2200).contains(typed), tokens[index + 2].display.count == 4 {
                        year = typed
                        count = 3
                    }
                    return OmniText.resolve(day: dayNumber, month: month, year: year, today: today, calendar: calendar)
                        .map { (count, $0) }
                }
            }
            return nil
        }

        // Times

        /// "um 8", "um 19:30", "um 8 Uhr", "at 7 pm", "at 7pm", "at 13:00".
        func time(at index: Int) -> (Int, Int)? {
            let lead = tokens[index].key
            guard lead == "um" || lead == "at", index + 1 < tokens.count, !removed[index + 1],
                  let clock = OmniText.clock(tokens[index + 1].bare.lowercased()) else { return nil }
            var count = 2
            var meridiem = clock.meridiem
            if index + 2 < tokens.count, !removed[index + 2] {
                let next = tokens[index + 2].bare.lowercased()
                if next == "uhr" || next == "h" {
                    count = 3
                } else if lead == "at", meridiem == nil, ["am", "pm", "a.m.", "p.m."].contains(next) {
                    meridiem = next.hasPrefix("p") ? .pm : .am
                    count = 3
                }
            }
            var hour = clock.hour
            switch meridiem {
            case .am?:
                guard (1...12).contains(hour) else { return nil }
                if hour == 12 { hour = 0 }
            case .pm?:
                guard (1...12).contains(hour) else { return nil }
                if hour != 12 { hour += 12 }
            case nil:
                guard (0...23).contains(hour) else { return nil }
            }
            return (count, hour * 60 + clock.minute)
        }

        // Meals

        /// A meal noun or the person's own meal name, where a meal can be named.
        func mealNoun(at index: Int) -> (Int, String)? {
            if let (count, id) = match(index, in: slotNames), hasSlot(id) {
                // A one-word name is a noun like "Snack"; longer ones ("Pre-workout") aren't food.
                if count > 1 || tokens[index].key.contains(" ") || canNameMeal(at: index) { return (count, id) }
            }
            if let (count, id) = match(index, in: OmniText.mealNouns, longest: 1), hasSlot(id), canNameMeal(at: index) {
                return (count, id)
            }
            return nil
        }

        /// The start, after a removed day or time, after a joining word or a comma.
        func canNameMeal(at index: Int) -> Bool {
            guard index > 0 else { return true }
            let before = tokens[index - 1]
            if removed[index - 1] || OmniText.joiners.contains(before.key) { return true }
            if let mark = before.raw.last, ",;:.!?\u{2013}-".contains(mark) { return true }
            return OmniText.startLeadIns.contains(before.key) || OmniText.startLeadIns.contains(phrase(max(0, index - 2), min(2, index)) ?? "")
        }

        // Around what was removed

        /// A joining word right before a removed day, meal or time goes too.
        mutating func takeJoiners() {
            guard tokens.count > 1 else { return }
            for index in stride(from: tokens.count - 2, through: 0, by: -1)
            where !removed[index] && removed[index + 1] && OmniText.joiners.contains(tokens[index].key) {
                removed[index] = true
            }
        }

        /// Lead-ins at the start and the end of what is left.
        mutating func takeLeadIns() {
            for _ in 0..<3 {
                guard let start = removed.firstIndex(of: false) else { return }
                var taken = false
                for count in stride(from: 4, through: 1, by: -1) {
                    if let text = phrase(start, count), OmniText.startLeadIns.contains(text) {
                        remove(start, count)
                        taken = true
                        break
                    }
                }
                if !taken { break }
            }
            for _ in 0..<2 {
                guard let end = removed.lastIndex(of: false), OmniText.endLeadIns.contains(tokens[end].key) else { break }
                removed[end] = true
            }
            // A joining word left at the start after a lead-in ("hatte zum …" is handled above).
            if let start = removed.firstIndex(of: false), OmniText.joiners.contains(tokens[start].key),
               start + 1 < tokens.count, removed[start + 1] {
                removed[start] = true
            }
        }

        /// The words left, with the spaces (or line breaks) between them as typed; where words were
        /// taken out, one space – a line break or a comma if what was taken had one.
        func food(from text: String) -> String {
            var result = ""
            var previous: Int?
            for index in tokens.indices where !removed[index] {
                if let previous {
                    if index == previous + 1 {
                        result += text[tokens[previous].range.upperBound..<tokens[index].range.lowerBound]
                    } else {
                        let gap = text[tokens[previous].range.upperBound..<tokens[index].range.lowerBound]
                        let comma = !tokens[previous].endsWithSeparator
                            && tokens[(previous + 1)..<index].contains { $0.endsWithSeparator }
                        result += (comma ? "," : "") + (gap.contains(where: \.isNewline) ? "\n" : " ")
                    }
                }
                result += tokens[index].raw
                previous = index
            }
            let edges = CharacterSet(charactersIn: ",;:&+\u{2013}\u{2014}-").union(.whitespacesAndNewlines)
            return result.trimmingCharacters(in: edges)
        }
    }

    // MARK: Numbers

    enum Meridiem { case am, pm }

    static let clockPattern = try! NSRegularExpression(pattern: #"^(\d{1,2})(?:[:.h](\d{2}))?(am|pm|a\.m\.|p\.m\.)?$"#)

    /// "8", "19:30", "19.30", "7pm", "7:30am" → hour, minute, am/pm.
    static func clock(_ text: String) -> (hour: Int, minute: Int, meridiem: Meridiem?)? {
        let range = NSRange(text.startIndex..., in: text)
        guard let found = clockPattern.firstMatch(in: text, range: range),
              let hourRange = Range(found.range(at: 1), in: text), let hour = Int(text[hourRange]) else { return nil }
        var minute = 0
        if let minuteRange = Range(found.range(at: 2), in: text) {
            guard let value = Int(text[minuteRange]), (0...59).contains(value) else { return nil }
            minute = value
        }
        var meridiem: Meridiem?
        if let markRange = Range(found.range(at: 3), in: text) {
            meridiem = text[markRange].hasPrefix("p") ? .pm : .am
        }
        return (hour, minute, meridiem)
    }

    static let dottedPattern = try! NSRegularExpression(pattern: #"^(\d{1,2})\.(\d{1,2})\.(\d{2}|\d{4})?$"#)

    /// "21.12.", "21.12.2026", "21.12.26" → day, month, year.
    static func dottedDate(_ text: String) -> (Int, Int, Int?)? {
        let range = NSRange(text.startIndex..., in: text)
        guard let found = dottedPattern.firstMatch(in: text, range: range),
              let dayRange = Range(found.range(at: 1), in: text), let monthRange = Range(found.range(at: 2), in: text),
              let day = Int(text[dayRange]), let month = Int(text[monthRange]) else { return nil }
        var year: Int?
        if let yearRange = Range(found.range(at: 3), in: text), let typed = Int(text[yearRange]) {
            year = typed < 100 ? 2000 + typed : typed
        }
        return (day, month, year)
    }

    /// "2026-12-21" as a real day.
    static func isoDate(_ text: String, calendar: Calendar) -> DayKey? {
        let parts = text.split(separator: "-")
        guard parts.count == 3, parts[0].count == 4, let year = Int(parts[0]), let month = Int(parts[1]),
              let day = Int(parts[2]) else { return nil }
        return realDay(year: year, month: month, day: day, calendar: calendar)
    }

    /// "21", "21.", "21st", "2nd" → 21, 2.
    static func dayNumber(_ text: String) -> Int? {
        var digits = text.lowercased()
        for suffix in [".", "st", "nd", "rd", "th"] where digits.hasSuffix(suffix) {
            digits.removeLast(suffix.count)
            break
        }
        guard !digits.isEmpty, digits.count <= 2, let value = Int(digits), (1...31).contains(value) else { return nil }
        return value
    }

    /// A day and month without a year is this year's – unless that is more than 60 days ahead (then
    /// last year's: "30.12." typed on 2 Jan), or more than 30 days back while next year's is close
    /// ("2.1." typed on 30 Dec). Nil for a date that doesn't exist.
    static func resolve(day: Int, month: Int, year: Int?, today: DayKey, calendar: Calendar) -> DayKey? {
        if let year { return realDay(year: year, month: month, day: day, calendar: calendar) }
        guard let this = realDay(year: today.year, month: month, day: day, calendar: calendar) else {
            return realDay(year: today.year - 1, month: month, day: day, calendar: calendar)
        }
        let offset = today.days(to: this, calendar: calendar)
        if offset > LogTarget.futureLimit {
            return realDay(year: today.year - 1, month: month, day: day, calendar: calendar) ?? this
        }
        if offset < -LogTarget.pastLimit, let next = realDay(year: today.year + 1, month: month, day: day, calendar: calendar),
           today.days(to: next, calendar: calendar) <= LogTarget.futureLimit {
            return next
        }
        return this
    }

    static func realDay(year: Int, month: Int, day: Int, calendar: Calendar) -> DayKey? {
        guard (1...12).contains(month), (1...31).contains(day), year > 1900 else { return nil }
        let key = DayKey(year: year, month: month, day: day)
        let back = DayKey(date: key.date(calendar: calendar).addingTimeInterval(12 * 3600), calendar: calendar)
        return back == key ? key : nil
    }
}
