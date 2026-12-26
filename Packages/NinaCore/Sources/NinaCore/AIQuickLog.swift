import Foundation
import BinisoftKitCore

// Round 9: Nina quick log. When Log Food's text names food the library doesn't know (and Ask Nina
// is set up), the whole text goes to the assistant in ONE request with no tools: the target day
// and meal, the lines the app found (fixed facts it logs itself), the closest library foods for
// each missing line, and the text as typed. The answer is one JSON object in propose_changes'
// shape; the app checks it like a chat proposal (`AIAssistant.preview`, repeats allowed) and logs
// it at once with one Undo. The app part is App/Sources/AI/QuickLog.swift; docs/AI.md.
//
// Rules: `system` is byte-stable (no dates, no data, no model names – the date goes into the
// request's <context>); Health values and photos are never part of it.

/// Nina quick log's fixed parts and checks.
public enum AIQuickLog {
    // MARK: Limits

    /// A short answer: low effort is plenty.
    public static let effort: AIEffort = .low
    /// One JSON object for a few foods. Build 85: 6,000 (was 4,000) – a new food carries 14 more
    /// values (vitamins and minerals), so 8 new foods still fit. Only what is written is charged.
    public static let maxTokens = 6_000
    /// After this the row says "Still working…".
    public static let softLimit: Duration = .seconds(12)
    /// After this the request is cancelled ("Nina took too long").
    public static let giveUpAfter: Duration = .seconds(25)
    /// Library foods offered per missing line, and in all.
    public static let candidatesPerLine = 8
    public static let candidateTotal = 24
    /// Most entries and new foods one answer may add (the rest become notes).
    public static let maxEntries = 20
    public static let maxNewFoods = 8

    // MARK: The system prompt

    /// One block, byte-stable: it embeds propose_changes' schema (deterministic JSON).
    public static let system: [String] = [systemText]

    /// Raised whenever `systemText` changes on purpose (its fingerprint is pinned in the tests).
    /// 2 (round 10): new foods name their category. 3 (Build 85): new foods carry the tracked
    /// vitamins and minerals too.
    public static let promptVersion = 3

    static let systemText: String = {
        let schema = AIAssistant.proposalSchema.jsonString
        return """
        You log food for Nina, a nutrition diary. The person typed what they ate; the app already searched its \
        library. Answer with exactly one JSON object and nothing else – no markdown, no code fences, no words \
        around it. The object has the shape of this JSON Schema: \(schema). When the text names no food or drink \
        at all, answer {"not_food": true, "note": "<one short sentence>"}.

        Rules: Every food or drink in <text> becomes one entry, except the lines in <found>: the app logs those \
        itself exactly as listed, so never put them in entries. For a line in <candidates>, use a candidate's id \
        when it is the same food (same kind; brand and preparation fit); usual_amount is one normal portion. Only \
        when no candidate fits, add the food to foods: a short key, the name in the food-name language from \
        <context> with name_de, its category when one fits, typical values per 100 g or 100 ml from food tables \
        (energy, protein, carbs and fat, and always fiber, sugar, saturated fat, sodium, potassium, calcium, iron, \
        magnesium, zinc, vitamins C, D, E, B12 and folate – 0 where the food has none), estimate true and one natural portion in servings; then \
        log it by its key. Amounts: the person's number and unit, else the candidate's usual_amount, else one \
        typical portion; use unit "serving" or a portion's name only when the food has it. Day and meal: the \
        target in <context>, unless the \
        text clearly names another day (at most 30 days back or 60 ahead) or meal; meal is a slot id from \
        <context>; status as the target unless the text says otherwise. Split a dish only when the person lists \
        its parts. Water only for plain water. meals stays empty. note: empty, or one short sentence the person \
        should know ("I counted the Weckerl as one piece of 70 g."), in plain words and without any judgement \
        about the food.
        """
    }()

    // MARK: The request

    /// A line the app found itself: logged by the app exactly as the Understood card showed it.
    public struct FoundLine: Equatable, Sendable {
        /// The line as typed ("2 Eier").
        public var line: String
        /// The food's id ("usda:01123").
        public var food: String
        public var name: String
        /// "2 Stück (100 g)".
        public var amount: String
        /// kcal.
        public var energy: Double

        public init(line: String, food: String, name: String, amount: String, energy: Double) {
            self.line = line
            self.food = food
            self.name = name
            self.amount = amount
            self.energy = energy
        }
    }

    /// The library foods closest to one missing line.
    public struct CandidateSet: Equatable, Sendable {
        /// The missing line as typed.
        public var line: String
        /// Each food in search_foods' shape (`AIAssistant.candidateJSON`).
        public var json: [AIJSON]
        /// Food id → name, for the names that fill in while the answer streams.
        public var names: [String: String]

        public init(line: String, json: [AIJSON], names: [String: String] = [:]) {
            self.line = line
            self.json = json
            self.names = names
        }
    }

    /// Everything one request is written from.
    public struct Facts: Equatable, Sendable {
        /// `AIPromptContext.now()`.
        public var now: String
        /// The diary day it is.
        public var today: DayKey
        public var dayStartHour: Int
        /// `LogTarget.reasonText`.
        public var targetLine: String
        /// `LogEntryPoint.spoken`.
        public var cameFrom: String
        public var meals: [MealSlot]
        public var language: FoodLanguage
        /// `OmniText.Reading.summary()` ("" when it read nothing).
        public var reading: String
        public var found: [FoundLine]
        public var candidates: [CandidateSet]
        /// The text as typed.
        public var text: String

        public init(now: String, today: DayKey, dayStartHour: Int = 0, targetLine: String, cameFrom: String,
                    meals: [MealSlot], language: FoodLanguage = .english, reading: String = "", found: [FoundLine] = [],
                    candidates: [CandidateSet] = [], text: String) {
            self.now = now
            self.today = today
            self.dayStartHour = dayStartHour
            self.targetLine = targetLine
            self.cameFrom = cameFrom
            self.meals = meals
            self.language = language
            self.reading = reading
            self.found = found
            self.candidates = candidates
            self.text = text
        }
    }

    /// The one message of a quick log: <context>, <found> (when any), one <candidates> per missing
    /// line, and <text> verbatim.
    public static func request(_ facts: Facts, calendar: Calendar = .current) -> String {
        var context: [String] = [facts.now]
        let weekday = Weekdays.longNames[facts.today.weekday(calendar: calendar) - 1]
        var dayLine = "Diary day: \(facts.today.rawValue) (\(weekday))"
        if facts.dayStartHour > 0 {
            dayLine += "; the diary day starts at \(ClockTime.text(facts.dayStartHour * 60))"
        }
        context.append(dayLine + ".")
        context.append("Target: \(facts.targetLine)")
        context.append("Came in: \(facts.cameFrom)")
        let slots = (facts.meals.isEmpty ? MealSlot.defaults : facts.meals).enumerated().sorted { lhs, rhs in
            lhs.element.minutes != rhs.element.minutes ? lhs.element.minutes < rhs.element.minutes : lhs.offset < rhs.offset
        }.map(\.element)
        context.append("Meals: " + slots.map { "\($0.id) (\($0.name), \(ClockTime.text($0.minutes)))" }
            .joined(separator: ", ") + ".")
        let reading = facts.reading.trimmingCharacters(in: .whitespacesAndNewlines)
        if !reading.isEmpty { context.append("Read by the app: \(reading)") }
        context.append("Food names: \(facts.language == .german ? "German" : "English"). Energy unit: kcal.")
        var blocks = [AIAssistant.contextTag + "\n" + context.joined(separator: "\n") + "\n</context>"]
        if !facts.found.isEmpty {
            let lines = facts.found.map { found in
                AIJSON.object([
                    AIJSON.Member("line", .string(found.line)),
                    AIJSON.Member("id", .string(found.food)),
                    AIJSON.Member("name", .string(found.name)),
                    AIJSON.Member("amount", .string(found.amount)),
                    AIJSON.Member("kcal", AIAssistant.number(found.energy, decimals: 0)),
                ]).jsonString
            }
            blocks.append("<found>\n" + lines.joined(separator: "\n") + "\n</found>")
        }
        for set in facts.candidates {
            blocks.append("<candidates line=\"\(attribute(set.line))\">\n" + AIJSON.array(set.json).jsonString + "\n</candidates>")
        }
        blocks.append("<text>\n" + facts.text + "\n</text>")
        return blocks.joined(separator: "\n")
    }

    /// A line as an attribute value: one line, no double quotes.
    static func attribute(_ text: String) -> String {
        text.replacingOccurrences(of: "\"", with: "'")
            .components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: Reading the answer

    public enum Parsed: Equatable, Sendable {
        case proposal(AIAssistant.ProposalInput)
        /// The text names no food: Nina's one sentence.
        case notFood(String)
        /// Not one JSON object in the proposal's shape: why, in plain words.
        case invalid(String)
    }

    /// Tolerant where it's safe: code fences and words around the object are dropped, a missing
    /// note is empty. Strict where it matters: one complete object that passes the schema.
    public static func parse(_ answer: String) -> Parsed {
        let lines = answer.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("```") }
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("[") { return .invalid("The answer is a list, not one object.") }
        guard let object = firstObject(in: text) else {
            return .invalid(text.contains("{") ? "The answer was cut off." : "The answer holds no JSON object.")
        }
        var json: AIJSON
        do {
            json = try AIJSON.parse(object)
        } catch let error as AIJSONError {
            return .invalid(error.description)
        } catch {
            return .invalid("The answer isn't valid JSON.")
        }
        if json["not_food"]?.boolValue == true {
            return .notFood((json["note"]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if json["note"] == nil { json = json.setting("note", to: .string("")) }
        // A category Nina doesn't have is dropped (the food is "Other" then), never the answer.
        json = AIAssistant.withKnownCategories(json)
        let problems = AISchemaCheck.problems(in: json, schema: AIAssistant.proposalSchema)
        guard problems.isEmpty else { return .invalid(problems.joined(separator: "; ")) }
        return .proposal(AIAssistant.ProposalInput(json))
    }

    /// The text from the first "{" to its matching "}" (strings and escapes respected); nil when
    /// there is none or it never closes.
    static func firstObject(in text: String) -> String? {
        let scalars = Array(text.unicodeScalars)
        guard let start = scalars.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        for index in start..<scalars.count {
            let scalar = scalars[index]
            if inString {
                if escaped {
                    escaped = false
                } else if scalar == "\\" {
                    escaped = true
                } else if scalar == "\"" {
                    inString = false
                }
                continue
            }
            switch scalar {
            case "\"": inString = true
            case "{": depth += 1
            case "}":
                depth -= 1
                if depth == 0 {
                    var view = String.UnicodeScalarView()
                    view.append(contentsOf: scalars[start...index])
                    return String(view)
                }
            default: break
            }
        }
        return nil
    }

    // MARK: Checking the answer

    /// Before `AIAssistant.preview`: at most 20 entries and 8 new foods (the rest become notes), no
    /// entry that repeats a found line's food at the target day and meal (the app logs those), no
    /// saved meals, and the target's status on entries for the target day that name none.
    /// `limits`: a check-in's are larger (`Limits.call`, AIQuickLog+Call.swift).
    public static func checked(_ input: AIAssistant.ProposalInput, found: [FoundLine], targetDay: DayKey, targetMeal: String,
                               status: EntryStatus, limits: Limits = .typed) -> (input: AIAssistant.ProposalInput, notes: [String]) {
        let maxNewFoods = limits.maxNewFoods
        let maxEntries = limits.maxEntries
        var result = input
        var notes: [String] = []
        func uses(_ entry: AIAssistant.ProposalInput.Entry, _ keys: Set<String>) -> Bool {
            let food = entry.item.food
            return keys.contains(food) || keys.contains(AIProposal.newKey(food) ?? "")
        }
        // New foods: the first 8.
        if result.foods.count > maxNewFoods {
            let dropped = Array(result.foods[maxNewFoods...])
            result.foods = Array(result.foods.prefix(maxNewFoods))
            let keys = Set(dropped.map(\.key))
            result.entries.removeAll { uses($0, keys) }
            for food in dropped {
                notes.append("\(food.name.isEmpty ? food.key : food.name): left out – Nina adds at most \(maxNewFoods) new foods at once.")
            }
        }
        // Saved meals aren't made here.
        if !result.meals.isEmpty {
            let keys = Set(result.meals.map(\.key))
            result.entries.removeAll { uses($0, keys) }
            for meal in result.meals {
                notes.append("\(meal.name.isEmpty ? meal.key : meal.name): left out – Log Food doesn't make saved meals.")
            }
            result.meals = []
        }
        // A found line's food again at the target: the app logs it already.
        let target = AIAssistant.normalized(targetMeal)
        func atTarget(_ entry: AIAssistant.ProposalInput.Entry) -> Bool {
            let day = DayKey(entry.day.trimmingCharacters(in: .whitespaces))
            return (day == nil || day == targetDay)
                && (entry.meal == targetMeal || AIAssistant.normalized(entry.meal) == target)
        }
        let foundByID = Dictionary(found.map { ($0.food, $0) }, uniquingKeysWith: { first, _ in first })
        var kept: [AIAssistant.ProposalInput.Entry] = []
        for entry in result.entries {
            if let line = foundByID[entry.item.food], atTarget(entry) {
                notes.append("\(line.name) is already in your text – logged once.")
                continue
            }
            kept.append(entry)
        }
        // At most 20 entries.
        if kept.count > maxEntries {
            notes.append("Only the first \(maxEntries) foods are logged – \(kept.count - maxEntries) more left out.")
            kept = Array(kept.prefix(maxEntries))
        }
        // The target's status where none is named.
        for index in kept.indices where kept[index].status == nil && DayKey(kept[index].day) == targetDay {
            kept[index].status = status
        }
        result.entries = kept
        return (result, notes)
    }

    // MARK: While it streams

    /// The names so far, from the partial answer: new foods' names as they arrive, then the
    /// candidates the entries name (by their id). Unfinished strings are left out.
    public static func streamedNames(_ partial: String, candidates: [CandidateSet]) -> [String] {
        var known: [String: String] = [:]
        for set in candidates {
            for (id, name) in set.names where known[id] == nil { known[id] = name }
        }
        let read = StreamScan.read(partial)
        var names: [String] = []
        var newKeys = Set<String>()
        for food in read.foods {
            if let key = food.key { newKeys.insert(key) }
            if let name = food.name, !name.isEmpty { names.append(name) }
        }
        for id in read.entryFoods {
            let key = AIProposal.newKey(id) ?? id
            if newKeys.contains(key) { continue }
            if let name = known[id] { names.append(name) }
        }
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }

    /// A forgiving reader for an unfinished JSON text: the "key" and "name" of each object in
    /// "foods", and the "food" of each object in "entries" – complete strings only.
    struct StreamScan {
        struct Food { var key: String?; var name: String? }

        var foods: [Food] = []
        var entryFoods: [String] = []

        /// One open object or array: the key it sits under, and for objects the last key read.
        struct Frame {
            var isObject: Bool
            var key: String?
            var currentKey: String?
            var expectsKey: Bool
        }

        static func read(_ text: String) -> StreamScan {
            var scan = StreamScan()
            var stack: [Frame] = []
            let scalars = Array(text.unicodeScalars)
            var index = 0
            func childKey() -> String? {
                guard let top = stack.last else { return nil }
                return top.isObject ? top.currentKey : top.key
            }
            while index < scalars.count {
                let scalar = scalars[index]
                switch scalar {
                case "{":
                    if stack.count == 2, stack[1].key == "foods", !stack[1].isObject { scan.foods.append(Food()) }
                    stack.append(Frame(isObject: true, key: childKey(), currentKey: nil, expectsKey: true))
                case "[":
                    stack.append(Frame(isObject: false, key: childKey(), currentKey: nil, expectsKey: false))
                case "}", "]":
                    if !stack.isEmpty { stack.removeLast() }
                case ":":
                    if !stack.isEmpty, stack[stack.count - 1].isObject { stack[stack.count - 1].expectsKey = false }
                case ",":
                    if !stack.isEmpty, stack[stack.count - 1].isObject { stack[stack.count - 1].expectsKey = true }
                case "\"":
                    guard let (value, end) = string(scalars, from: index + 1) else { return scan }
                    index = end
                    guard let top = stack.last else { break }
                    if top.isObject, top.expectsKey {
                        stack[stack.count - 1].currentKey = value
                    } else if top.isObject, stack.count == 3, let list = stack[1].key, !stack[1].isObject {
                        switch (list, top.currentKey) {
                        case ("foods", "key"?): scan.foods[scan.foods.count - 1].key = value
                        case ("foods", "name"?): scan.foods[scan.foods.count - 1].name = value
                        case ("entries", "food"?): scan.entryFoods.append(value)
                        default: break
                        }
                    }
                default: break
                }
                index += 1
            }
            return scan
        }

        /// The string starting at `start` (after its opening quote) and the index of its closing
        /// quote; nil when it doesn't close yet.
        static func string(_ scalars: [Unicode.Scalar], from start: Int) -> (String, Int)? {
            var view = String.UnicodeScalarView()
            var index = start
            while index < scalars.count {
                let scalar = scalars[index]
                if scalar == "\"" { return (String(view), index) }
                if scalar == "\\" {
                    guard index + 1 < scalars.count else { return nil }
                    let next = scalars[index + 1]
                    switch next {
                    case "n": view.append("\n")
                    case "t": view.append("\t")
                    case "r": view.append("\r")
                    case "u":
                        guard index + 5 < scalars.count else { return nil }
                        var hex = String.UnicodeScalarView()
                        hex.append(contentsOf: scalars[(index + 2)...(index + 5)])
                        if let value = UInt32(String(hex), radix: 16), let decoded = Unicode.Scalar(value) { view.append(decoded) }
                        index += 6
                        continue
                    default: view.append(next)
                    }
                    index += 2
                    continue
                }
                view.append(scalar)
                index += 1
            }
            return nil
        }
    }

    // MARK: Reusing a food

    /// A new food Nina defined is one the library has already: the same name (or German name) and
    /// the same brand, or a brand on only one side.
    public static func isSameFood(name: String, brand: String, existingName: String, existingNameDE: String,
                                  existingBrand: String) -> Bool {
        let wanted = OmniText.key(name)
        guard !wanted.isEmpty else { return false }
        let names = [existingName, existingNameDE].map(OmniText.key).filter { !$0.isEmpty }
        guard names.contains(wanted) else { return false }
        let own = OmniText.key(brand)
        let theirs = OmniText.key(existingBrand)
        return own.isEmpty || theirs.isEmpty || own == theirs
    }

    // MARK: The demo

    /// The screenshots' answer (made-up values; never sent): a Kürbiskernweckerl, plus a
    /// Verlängerter when the text names a coffee.
    public static func demoAnswer(text: String, day: DayKey, meal: String) -> String {
        let dayText = AIJSON.string(day.rawValue).jsonString
        let mealText = AIJSON.string(meal).jsonString
        var foods = [
            #"{"key":"k1","name":"Pumpkin seed roll","name_de":"Kürbiskernweckerl","category":"bread","unit":"g","per_100":{"energy_kcal":290,"protein_g":11,"carbs_g":42,"fat_g":8,"fiber_g":5},"servings":[{"name":"piece","amount":80}],"estimate":true}"#,
        ]
        var entries = [
            #"{"day":\#(dayText),"meal":\#(mealText),"food":"k1","amount":1,"unit":"piece"}"#,
        ]
        let words = Set(SearchText.tokens(text))
        if !words.isDisjoint(with: ["verlangerter", "kaffee", "coffee", "melange"]) {
            foods.append(#"{"key":"k2","name":"Coffee with milk","name_de":"Verlängerter","category":"beverages","unit":"ml","per_100":{"energy_kcal":12,"protein_g":0.7,"carbs_g":1,"fat_g":0.6},"servings":[{"name":"cup","amount":200}],"estimate":true}"#)
            entries.append(#"{"day":\#(dayText),"meal":\#(mealText),"food":"k2","amount":1,"unit":"cup"}"#)
        }
        return #"{"note":"I counted the Weckerl as one piece of 80 g.","foods":["#
            + foods.joined(separator: ",") + #"],"entries":["# + entries.joined(separator: ",") + "]}"
    }
}
