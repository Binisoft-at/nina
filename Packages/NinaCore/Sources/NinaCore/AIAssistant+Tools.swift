import Foundation
import BinisoftKitCore

// Ask Nina's tools as the API sees them: a description that says when to call the tool, and the
// JSON Schema of its input. Both are part of the cached prompt, so they never change with the
// data or the date. The app runs them (`App/Sources/AI/NinaToolbox*.swift`); the pure parts – the
// input checks here, the answers in `AIAssistant+Results.swift`, proposals in
// `AIAssistant+Proposal.swift` – are tested in NinaCore.

extension AIAssistant {
    // MARK: Descriptions

    public static func description(of tool: Tool) -> String {
        switch tool {
        case .getProfileAndPlan:
            """
            Call this first when a question touches goals, the plan, meals or planning: returns the \
            person's goals (energy, protein, carbs, fat, fiber, water), the coach plan (active and next \
            phase with weekly rate, day types with their own goals and schedule, protein per meal, daily \
            checks), the day types and goals of the next 7 days, their meal slots with ids and usual \
            times, the nutrients they focus on and the food-name language.
            """
        case .getDays:
            """
            Call this to see what is logged on one or more days (at most 62 per call): for each day \
            its day type and goals, every entry (meal id, food id, name, amount, kcal, protein, carbs, \
            fat, fiber, planned or eaten, time), totals eaten and planned, water and the daily checks. \
            Use it before answering about specific days and before planning or filling days.
            """
        case .getHistorySummary:
            """
            Call this for trends and reviews over weeks (1–26, default 8): per week the logged days, \
            average kcal, protein, carbs, fat, fiber and water against the goals, days on plan, and \
            the average weight; plus the weigh-in trend, body measurements, weekly check-ins and phase \
            decisions in that time. Use get_days for the detail of single days.
            """
        case .searchFoods:
            """
            Call this to find foods in Nina's library – the built-in foods, the person's own foods \
            and their saved meals and recipes – before you calculate nutrition or propose entries. \
            Returns up to 10 matches with id, name, brand, kind, the nutrients per 100 g or 100 ml \
            (per serving for some recipes and meals) and the household portions in grams or ml. \
            Search one food per call, by its plain name in English or German ("skyr", "Haferflocken").
            """
        case .getMarkers:
            markersDescription
        case .getPatterns:
            patternsDescription
        case .getDaySummary:
            daySummaryDescription
        case .getNutritionScore:
            nutritionScoreDescription
        case .proposeChanges:
            """
            Call this to add anything to Nina: new foods, new saved meals or recipes, diary entries \
            and water – and to fill in values that foods already in the library lack (food_fills). \
            Nothing is saved yet: the app shows the person a preview, and they confirm or \
            decline it there; this tool returns at once with the totals of the preview and any \
            problems. It only adds – it can't change or delete what exists, and entries already \
            logged at the same meal on the same day are left out. Use food ids from search_foods or \
            get_days; define a food in "foods" only when the library has nothing that fits, and refer \
            to it by its key. Days must be within 30 days back and 60 days ahead. food_fills only \
            fills empty values (fiber, sugar, saturated fat, salt, vitamins and minerals) of up to 20 \
            own or built-in foods; a value the food has is never changed.
            """
        case .getFrequentFoods:
            frequentFoodsDescription
        case .remember:
            rememberDescription
        case .forget:
            forgetDescription
        }
    }

    // MARK: Schemas

    public static func schema(of tool: Tool) -> AIJSON {
        switch tool {
        case .getProfileAndPlan:
            objectSchema([], required: [])
        case .getDays:
            objectSchema([
                ("from", stringSchema("First day, yyyy-mm-dd (or today, yesterday, tomorrow).", maxLength: 10)),
                ("to", stringSchema("Last day, yyyy-mm-dd; the same as from when left out. At most 62 days in all.",
                                    maxLength: 10)),
            ], required: ["from"])
        case .getHistorySummary:
            objectSchema([
                ("weeks", integerSchema("How many weeks back, this week included (default 8).", minimum: 1,
                                        maximum: maxWeeks)),
            ], required: [])
        case .searchFoods:
            objectSchema([
                ("query", stringSchema("One food's name, e.g. \"skyr\" or \"Vollkornbrot\".", minLength: 1, maxLength: 80)),
                ("limit", integerSchema("How many matches (default 6).", minimum: 1, maximum: maxSearchResults)),
            ], required: ["query"])
        case .getMarkers:
            markersSchema
        case .getPatterns:
            objectSchema([], required: [])
        case .getDaySummary:
            daySummarySchema
        case .getNutritionScore:
            nutritionScoreSchema
        case .proposeChanges:
            chatProposalSchema
        case .getFrequentFoods:
            frequentFoodsSchema
        case .remember:
            rememberSchema
        case .forget:
            forgetSchema
        }
    }

    /// propose_changes in the chat: the proposal and, after it, `food_fills` (Build 85). Quick log
    /// and meal photos keep `proposalSchema` (they never fill in values).
    static var chatProposalSchema: AIJSON {
        guard case .object(var members) = proposalSchema,
              let index = members.firstIndex(where: { $0.key == "properties" }),
              case .object(var properties) = members[index].value else { return proposalSchema }
        properties.append(AIJSON.Member("food_fills", arraySchema(fillSchema,
            description: "Missing values for foods already in the library (own or built-in): only values the food doesn't have yet, per 100 g or 100 ml.",
            maxItems: maxFills)))
        members[index].value = .object(properties)
        return .object(members)
    }

    static var proposalSchema: AIJSON {
        let per100 = objectSchema(Nutrient.allCases.map { nutrient in
            (key(for: nutrient), numberSchema(nil, minimum: 0, maximum: nutrient == .energy ? 900 : nil))
        }, required: [key(for: .energy), key(for: .protein), key(for: .carbs), key(for: .fat)])
        let serving = objectSchema([
            ("name", stringSchema("\"slice\", \"cup\", \"piece\"", minLength: 1, maxLength: 40)),
            ("amount", numberSchema("g (or ml) in one portion", minimum: 0, maximum: 5000)),
        ], required: ["name", "amount"])
        let food = objectSchema([
            ("key", stringSchema("A short key you choose (\"f1\"); entries and meals refer to the food by it.",
                                 minLength: 1, maxLength: 40)),
            ("name", stringSchema("English name", minLength: 1, maxLength: 80)),
            ("name_de", stringSchema("German name", maxLength: 80)),
            ("brand", stringSchema(nil, maxLength: 60)),
            ("category", enumSchema(categoryDescription, FoodCategory.allCases.map(\.rawValue))),
            ("unit", enumSchema("g for foods, ml for drinks (default g).", ["g", "ml"])),
            ("per_100", per100),
            ("servings", arraySchema(serving, description: "Household portions", maxItems: 6)),
            ("estimate", booleanSchema("True unless the values come from the product's label (default true).")),
        ], required: ["key", "name", "per_100"])
        let item = objectSchema([
            ("food", stringSchema("A food id from search_foods or get_days, or a key from foods.", minLength: 1,
                                  maxLength: 80)),
            ("amount", numberSchema(nil, minimum: 0, maximum: 10000)),
            ("unit", stringSchema("g, ml, serving, or the name of one of the food's portions (\"slice\").",
                                  minLength: 1, maxLength: 40)),
        ], required: ["food", "amount", "unit"])
        let meal = objectSchema([
            ("key", stringSchema("A short key you choose (\"m1\"); entries can log the new meal by it.",
                                 minLength: 1, maxLength: 40)),
            ("name", stringSchema(nil, minLength: 1, maxLength: 80)),
            ("kind", enumSchema("meal: foods eaten together, logged in one go; recipe: a dish cooked in portions.",
                                ["meal", "recipe"])),
            ("servings", numberSchema("Portions a recipe makes (default 1).", minimum: 1, maximum: 50)),
            ("items", arraySchema(item, description: nil, minItems: 1, maxItems: 30)),
        ], required: ["key", "name", "items"])
        let entry = objectSchema([
            ("day", stringSchema("yyyy-mm-dd", minLength: 5, maxLength: 10)),
            ("meal", stringSchema("A meal slot id from get_profile_and_plan.", minLength: 1, maxLength: 40)),
            ("food", stringSchema("A food or meal id from search_foods or get_days, or a key from foods or meals.",
                                  minLength: 1, maxLength: 80)),
            ("amount", numberSchema(nil, minimum: 0, maximum: 10000)),
            ("unit", stringSchema("g, ml, serving, or the name of one of the food's portions (\"slice\").",
                                  minLength: 1, maxLength: 40)),
            ("status", enumSchema("Default: planned on days ahead, eaten up to today.", ["planned", "eaten"])),
            ("time", stringSchema("HH:mm; default: the meal's usual time.", maxLength: 5)),
        ], required: ["day", "meal", "food", "amount", "unit"])
        let water = objectSchema([
            ("day", stringSchema("yyyy-mm-dd", minLength: 5, maxLength: 10)),
            ("ml", numberSchema(nil, minimum: 1, maximum: 5000)),
        ], required: ["day", "ml"])
        return objectSchema([
            ("note", stringSchema("One short sentence for the person: what this adds.", maxLength: 300)),
            ("foods", arraySchema(food, description: "New foods (only when the library has nothing that fits).",
                                  maxItems: 20)),
            ("meals", arraySchema(meal, description: "New saved meals or recipes (only when asked for).",
                                  maxItems: 10)),
            ("entries", arraySchema(entry, description: "Diary entries to add.", maxItems: 120)),
            ("water", arraySchema(water, description: "Water to add.", maxItems: 62)),
        ], required: ["note"])
    }

    // MARK: Schema builders (members in a fixed order: the schema is part of the cached prompt)

    static func objectSchema(_ properties: [(String, AIJSON)], required: [String]) -> AIJSON {
        var members: [AIJSON.Member] = [
            AIJSON.Member("type", "object"),
            AIJSON.Member("properties", .object(properties.map { AIJSON.Member($0.0, $0.1) })),
        ]
        if !required.isEmpty { members.append(AIJSON.Member("required", .array(required.map { .string($0) }))) }
        members.append(AIJSON.Member("additionalProperties", .bool(false)))
        return .object(members)
    }

    static func stringSchema(_ description: String?, minLength: Int? = nil, maxLength: Int? = nil) -> AIJSON {
        var members: [AIJSON.Member] = [AIJSON.Member("type", "string")]
        if let description { members.append(AIJSON.Member("description", .string(description))) }
        if let minLength { members.append(AIJSON.Member("minLength", .number(Double(minLength)))) }
        if let maxLength { members.append(AIJSON.Member("maxLength", .number(Double(maxLength)))) }
        return .object(members)
    }

    static func enumSchema(_ description: String?, _ values: [String]) -> AIJSON {
        var members: [AIJSON.Member] = [AIJSON.Member("type", "string")]
        if let description { members.append(AIJSON.Member("description", .string(description))) }
        members.append(AIJSON.Member("enum", .array(values.map { .string($0) })))
        return .object(members)
    }

    static func numberSchema(_ description: String?, minimum: Double? = nil, maximum: Double? = nil) -> AIJSON {
        var members: [AIJSON.Member] = [AIJSON.Member("type", "number")]
        if let description { members.append(AIJSON.Member("description", .string(description))) }
        if let minimum { members.append(AIJSON.Member("minimum", .number(minimum))) }
        if let maximum { members.append(AIJSON.Member("maximum", .number(maximum))) }
        return .object(members)
    }

    static func integerSchema(_ description: String?, minimum: Int, maximum: Int) -> AIJSON {
        var members: [AIJSON.Member] = [AIJSON.Member("type", "integer")]
        if let description { members.append(AIJSON.Member("description", .string(description))) }
        members.append(AIJSON.Member("minimum", .number(Double(minimum))))
        members.append(AIJSON.Member("maximum", .number(Double(maximum))))
        return .object(members)
    }

    static func booleanSchema(_ description: String?) -> AIJSON {
        var members: [AIJSON.Member] = [AIJSON.Member("type", "boolean")]
        if let description { members.append(AIJSON.Member("description", .string(description))) }
        return .object(members)
    }

    static func arraySchema(_ items: AIJSON, description: String?, minItems: Int? = nil, maxItems: Int) -> AIJSON {
        var members: [AIJSON.Member] = [AIJSON.Member("type", "array")]
        if let description { members.append(AIJSON.Member("description", .string(description))) }
        members.append(AIJSON.Member("items", items))
        if let minItems { members.append(AIJSON.Member("minItems", .number(Double(minItems)))) }
        members.append(AIJSON.Member("maxItems", .number(Double(maxItems))))
        return .object(members)
    }

    // MARK: Nutrient keys

    /// The key of a nutrient in tool input and answers: "energy_kcal", "protein_g",
    /// "saturated_fat_g", "sodium_mg", "vitamin_b12_ug".
    public static func key(for nutrient: Nutrient) -> String {
        var name = ""
        for character in nutrient.rawValue {
            if character.isUppercase {
                name += "_" + character.lowercased()
            } else {
                name.append(character)
            }
        }
        let unit = nutrient.measure == .micrograms ? "ug" : nutrient.measure.symbol
        return name + "_" + unit
    }

    /// The nutrient a key names (`key(for:)`).
    public static func nutrient(forKey key: String) -> Nutrient? {
        Nutrient.allCases.first { self.key(for: $0) == key }
    }

    // MARK: Reading the input

    /// A problem with a tool's input, in words the model can act on.
    public struct InputProblem: Error, Equatable, Sendable {
        public var message: String

        public init(_ message: String) {
            self.message = message
        }
    }

    /// A day as the model writes it: "2026-12-24", or "today", "yesterday", "tomorrow".
    public static func day(_ text: String, today: DayKey, calendar: Calendar = .current) -> DayKey? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        switch trimmed {
        case "today", "heute": return today
        case "yesterday", "gestern": return today.adding(days: -1, calendar: calendar)
        case "tomorrow", "morgen": return today.adding(days: 1, calendar: calendar)
        default: break
        }
        guard let key = DayKey(trimmed) else { return nil }
        // "2026-02-31" reads as a day but isn't one.
        let real = DayKey(date: key.date(calendar: calendar).addingTimeInterval(12 * 3600), calendar: calendar)
        return real == key ? key : nil
    }

    /// `get_days`: the days from `from` through `to` (at most `maxDays`).
    public static func dayRange(_ input: AIJSON, today: DayKey,
                                calendar: Calendar = .current) -> Result<[DayKey], InputProblem> {
        let fromText = input["from"]?.stringValue ?? ""
        guard let from = day(fromText, today: today, calendar: calendar) else {
            return .failure(InputProblem("from: \"\(fromText)\" is not a day – write yyyy-mm-dd."))
        }
        var to = from
        if let toText = input["to"]?.stringValue, !toText.isEmpty {
            guard let parsed = day(toText, today: today, calendar: calendar) else {
                return .failure(InputProblem("to: \"\(toText)\" is not a day – write yyyy-mm-dd."))
            }
            to = parsed
        }
        let first = min(from, to), last = max(from, to)
        let count = first.days(to: last, calendar: calendar) + 1
        guard count <= maxDays else {
            return .failure(InputProblem("That is \(count) days; ask for at most \(maxDays) days per call."))
        }
        return .success(DayKey.range(first, through: last, calendar: calendar))
    }

    /// `get_history_summary`: weeks back (1…26, default 8).
    public static func weeks(_ input: AIJSON) -> Int {
        let asked = input["weeks"]?.intValue ?? defaultWeeks
        return max(1, min(asked, maxWeeks))
    }

    /// `search_foods`: the text and how many matches.
    public static func search(_ input: AIJSON) -> Result<(query: String, limit: Int), InputProblem> {
        let query = (input["query"]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return .failure(InputProblem("query: write a food's name.")) }
        let limit = max(1, min(input["limit"]?.intValue ?? defaultSearchResults, maxSearchResults))
        return .success((query, limit))
    }

    // MARK: What the chat shows while a tool runs

    /// The chip under an answer: "Looked at 14 days", "Searched foods: skyr".
    public static func activity(name: String, input: AIJSON, today: DayKey? = nil, calendar: Calendar = .current) -> String {
        switch Tool(rawValue: name) {
        case .getProfileAndPlan:
            return "Read your goals and plan"
        case .getDays:
            let reference = today ?? DayKey(year: 2000, month: 1, day: 1)
            if case .success(let days) = dayRange(input, today: reference, calendar: calendar) {
                if days.count == 1, let day = days.first {
                    if let today, day == today { return "Looked at today" }
                    return "Looked at " + shortDay(day, calendar: calendar)
                }
                return "Looked at \(days.count) days"
            }
            return "Looked at your diary"
        case .getHistorySummary:
            let weeks = weeks(input)
            return weeks == 1 ? "Looked at this week" : "Looked at \(weeks) weeks"
        case .searchFoods:
            let query = (input["query"]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty ? "Searched foods" : "Searched foods: \(query)"
        case .getMarkers:
            return markerWindow(input) == .month ? "Checked 4-week markers" : "Checked nutrient markers"
        case .getPatterns:
            return "Looked at patterns"
        case .getDaySummary:
            let reference = today ?? DayKey(year: 2000, month: 1, day: 1)
            if case .success(let day) = summaryDay(input, today: reference, calendar: calendar), today != nil {
                return day == today ? "Summed up today" : "Summed up " + shortDay(day, calendar: calendar)
            }
            return "Summed up a day"
        case .getNutritionScore:
            let reference = today ?? DayKey(year: 2000, month: 1, day: 1)
            if case .success(let day) = summaryDay(input, today: reference, calendar: calendar), today != nil {
                return day == today ? "Checked today's nutrition score" : "Checked the score of " + shortDay(day, calendar: calendar)
            }
            return "Checked a nutrition score"
        case .proposeChanges:
            return "Prepared a preview"
        case .getFrequentFoods:
            return "Looked at the foods you log most"
        case .remember:
            let text = AIMemory.cleaned(input["text"]?.stringValue ?? "")
            guard !text.isEmpty else { return "Remembered a note" }
            return "Remembered: " + (text.count > 48 ? String(text.prefix(47)).trimmingCharacters(in: .whitespaces) + "…" : text)
        case .forget:
            return "Forgot a note"
        case nil:
            // A tool added later: its name in words ("get_week_review" → "Week review").
            var words = name.split(separator: "_").map(String.init)
            if let first = words.first, ["get", "read", "find", "list"].contains(first) { words.removeFirst() }
            let text = words.joined(separator: " ")
            return text.isEmpty ? "Looked something up" : text.prefix(1).uppercased() + text.dropFirst()
        }
    }

    /// The symbol of a tool's chip (SF Symbols).
    public static func activitySymbol(name: String) -> String {
        switch Tool(rawValue: name) {
        case .getProfileAndPlan: "target"
        case .getDays: "calendar"
        case .getHistorySummary: "chart.line.uptrend.xyaxis"
        case .searchFoods: "magnifyingglass"
        case .getMarkers: "gauge.with.dots.needle.67percent"
        case .getPatterns: "repeat"
        case .getDaySummary: "moon.stars"
        case .getNutritionScore: "gauge.with.needle"
        case .proposeChanges: "list.bullet.clipboard"
        case .getFrequentFoods: "chart.bar"
        case .remember: "brain"
        case .forget: "brain"
        case nil: "sparkle.magnifyingglass"
        }
    }

    // MARK: Day names

    static let monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "Thu 24 Dec".
    public static func shortDay(_ day: DayKey, calendar: Calendar = .current) -> String {
        let weekday = Weekdays.shortNames[day.weekday(calendar: calendar) - 1]
        return "\(weekday) \(day.day) \(monthNames[max(0, min(11, day.month - 1))])"
    }
}
