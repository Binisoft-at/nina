import Foundation
import BinisoftKitCore

// Build 85: Ask Nina's memory tools – `remember` and `forget` (NinaCore `AIMemory`, kept on the
// device) – and `get_frequent_foods`, the person's most logged foods with the values they lack
// (for "fill in the vitamins for the foods I eat most" in one proposal, and for variety). The
// descriptions and schemas are part of the cached prompt: they never change with the data. The
// app runs them (`App/Sources/AI/NinaToolbox.swift`).

extension AIAssistant {
    // MARK: Limits

    /// `get_frequent_foods`: at most, and by default.
    public static let maxFrequentFoods = 30
    public static let defaultFrequentFoods = 20

    // MARK: Descriptions

    static let rememberDescription = """
    Call this to keep one lasting fact or wish of the person for later chats: a goal in their words, a \
    preference or dislike, an allergy or intolerance, a diet (vegetarian, no pork), a routine (trains Monday, \
    Wednesday and Friday; eats late), how they like to log ("estimate the vitamins and minerals for every \
    food"). Only what they said or confirmed and what will still be true next week – never a one-off (today's \
    lunch), numbers Nina already keeps (goals, plan, weigh-ins) or anything from Apple Health. It is saved at \
    once; the person sees it in the chat and in Settings → AI → What Nina Remembers. One short sentence (at \
    most 200 characters) in the language of the chat. To change a note or merge two, pass the id to replace \
    in replaces (and forget the other one).
    """

    static let forgetDescription = """
    Call this when the person asks you to forget something, or says a note in <memory> is no longer true: \
    removes the note with that id. They can also delete notes in Settings → AI → What Nina Remembers.
    """

    static let frequentFoodsDescription = """
    Call this for the foods the person logs most (the last 6 months): up to 30 foods and saved meals, most \
    logged first, with id, name, kind, how often they were logged and – for foods counted per 100 g or 100 ml \
    – which tracked values the food lacks (missing: fiber, sugar, saturated fat, salt, potassium, calcium, \
    iron, magnesium, zinc, vitamins C, D, E, B12, folate). Use it before filling in missing values of their \
    usual foods (food_fills in propose_changes) and for questions about variety or what they eat most.
    """

    // MARK: Schemas

    static var rememberSchema: AIJSON {
        objectSchema([
            ("text", stringSchema("One short sentence: what to keep in mind.", minLength: 1, maxLength: AIMemory.maxNoteLength)),
            ("kind", enumSchema(nil, AIMemory.Kind.allCases.map(\.rawValue))),
            ("replaces", stringSchema("The id of a note in <memory> this one rewrites (\"m3\").", maxLength: 12)),
        ], required: ["text", "kind"])
    }

    static var forgetSchema: AIJSON {
        objectSchema([
            ("id", stringSchema("A note's id from <memory> (\"m3\").", minLength: 1, maxLength: 12)),
        ], required: ["id"])
    }

    static var frequentFoodsSchema: AIJSON {
        objectSchema([
            ("limit", integerSchema("How many (default 20).", minimum: 1, maximum: maxFrequentFoods)),
            ("missing_only", booleanSchema("Only foods that lack tracked values (default false).")),
        ], required: [])
    }

    // MARK: remember and forget

    /// `remember`'s input.
    public struct RememberInput: Equatable, Sendable {
        public var text: String
        public var kind: AIMemory.Kind
        public var replaces: String?

        public init(_ input: AIJSON) {
            text = input["text"]?.stringValue ?? ""
            kind = AIMemory.Kind(text: input["kind"]?.stringValue ?? "")
            let replaces = (input["replaces"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
            self.replaces = replaces.isEmpty ? nil : replaces
        }
    }

    /// Runs `remember` on `memory`: the tool's answer (the app saves `memory` when it changed).
    public static func remember(_ input: AIJSON, in memory: inout AIMemory, now: Date = Date()) -> AIToolResult {
        let request = RememberInput(input)
        switch memory.remember(request.text, kind: request.kind, replacing: request.replaces, now: now) {
        case .failure(let problem):
            return .error(AIJSON.object([
                AIJSON.Member("status", "not_saved"),
                AIJSON.Member("problem", .string(problem.message)),
            ]).jsonString)
        case .success(let change):
            let status: String
            var before: String?
            switch change {
            case .added: status = "remembered"
            case .updated(_, let old):
                status = "updated"
                before = old.text
            case .unchanged: status = "already_remembered"
            }
            var members: [AIJSON.Member] = [
                AIJSON.Member("status", .string(status)),
                AIJSON.Member("id", .string(change.note.id)),
                AIJSON.Member("text", .string(change.note.text)),
            ]
            if let before { members.append(AIJSON.Member("before", .string(before))) }
            members.append(AIJSON.Member("notes", .number(Double(memory.notes.count))))
            members.append(AIJSON.Member("characters_left", .number(Double(max(0, AIMemory.maxCharacters - memory.characters)))))
            return .json(.object(members))
        }
    }

    /// Runs `forget` on `memory`.
    public static func forget(_ input: AIJSON, in memory: inout AIMemory) -> AIToolResult {
        let id = (input["id"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
        guard let note = memory.forget(id) else {
            return .error(AIMemory.Problem.unknownNote(id).message)
        }
        return .json(.object([
            AIJSON.Member("status", "forgotten"),
            AIJSON.Member("id", .string(note.id)),
            AIJSON.Member("text", .string(note.text)),
        ]))
    }

    /// The system prompt and, as its own block after it, the memory: the first blocks stay
    /// byte-identical whatever the notes say (the kit's cache mark sits on the last block).
    public static func systemBlocks(memory: AIMemory, calendar: Calendar = .current) -> [String] {
        system + [memory.block(calendar: calendar)]
    }

    // MARK: get_frequent_foods

    /// `get_frequent_foods`: how many, and only foods that lack values.
    public static func frequentRequest(_ input: AIJSON) -> (limit: Int, missingOnly: Bool) {
        let limit = max(1, min(input["limit"]?.intValue ?? defaultFrequentFoods, maxFrequentFoods))
        return (limit, input["missing_only"]?.boolValue ?? false)
    }

    /// A food the person logs often.
    public struct FrequentFood: Equatable, Sendable {
        public var match: FoodMatch
        /// Times logged in the window.
        public var count: Int

        public init(match: FoodMatch, count: Int) {
            self.match = match
            self.count = count
        }
    }

    /// The tracked values a food lacks (none for saved meals, recipes and foods counted per serving:
    /// their values come from their foods).
    public static func missingNutrients(of match: FoodMatch) -> [Nutrient] {
        guard match.kind == .builtIn || match.kind == .own, match.record.unit != .serving else { return [] }
        return fillableNutrients.filter { match.record.nutrients[$0] == nil }
    }

    /// The answer: most logged first (ties by name), `limit` of them.
    public static func frequentFoods(_ foods: [FrequentFood], limit: Int, missingOnly: Bool,
                                     language: FoodLanguage) -> AIJSON {
        let sorted = foods.sorted { lhs, rhs in
            lhs.count != rhs.count ? lhs.count > rhs.count
                : lhs.match.record.displayName(language) < rhs.match.record.displayName(language)
        }
        let picked = sorted.filter { !missingOnly || !missingNutrients(of: $0.match).isEmpty }.prefix(limit)
        var members: [AIJSON.Member] = [
            AIJSON.Member("window", "the last 6 months"),
            AIJSON.Member("foods", .array(picked.map { food -> AIJSON in
                let record = food.match.record
                var fields: [AIJSON.Member] = [
                    AIJSON.Member("id", .string(record.ref.rawValue)),
                    AIJSON.Member("name", .string(record.displayName(language))),
                ]
                if !record.brand.isEmpty { fields.append(AIJSON.Member("brand", .string(record.brand))) }
                fields.append(AIJSON.Member("kind", .string(food.match.kind.rawValue)))
                fields.append(AIJSON.Member("logged", .number(Double(food.count))))
                let missing = missingNutrients(of: food.match)
                if !missing.isEmpty {
                    fields.append(AIJSON.Member("missing", .array(missing.map { .string(key(for: $0)) })))
                }
                return .object(fields)
            })),
        ]
        if picked.isEmpty {
            members.append(AIJSON.Member("hint", missingOnly
                ? "None of the foods logged most lacks tracked values."
                : "Nothing logged in the last 6 months."))
        }
        return .object(members)
    }
}
