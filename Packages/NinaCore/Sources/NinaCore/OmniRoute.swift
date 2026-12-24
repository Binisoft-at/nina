import Foundation

// Round 9: what Log Food's send (Return or the round button) does. It logs locally only when Nina
// really knows the food – an exact or close match (`MatchStrength`), or every quick-add line found
// that way. Otherwise, with Nina ready, the whole text goes to Nina in one request (the found lines
// as fixed facts); without Nina, the found lines are logged and the rest stays in the field, or
// Create offers the name. A question goes to Ask Nina's chat.

/// The route of Log Food's send.
public enum OmniRoute: Equatable, Sendable {
    /// Nothing to send (the button is off).
    case none
    /// The food library is still being built: wait for it, then route again.
    case wait
    /// A question: Ask Nina's chat, with the text.
    case chat
    /// Log the top (exact or close) match at its usual amount.
    case logTop
    /// Every quick-add line was found: log them all.
    case logAll(count: Int)
    /// Nina logs the text: `found` lines go along as fixed facts, `missing` ones Nina finds or makes.
    case nina(found: Int, missing: Int)
    /// Without Nina: log the found lines, the missing text stays in the field.
    case logFound(found: Int, missing: Int)
    /// Without Nina and nothing found: Create Food with the name.
    case create(name: String)

    /// One quick-add line as the Understood card shows it.
    public struct Line: Equatable, Sendable {
        /// A food (or an energy-only entry) was found for it.
        public var isResolved: Bool
        /// The found food's strength for the line's words (nil when none).
        public var strength: MatchStrength?
        /// "350 kcal": logged as calories, no food needed.
        public var isEnergyOnly: Bool

        public init(isResolved: Bool, strength: MatchStrength?, isEnergyOnly: Bool = false) {
            self.isResolved = isResolved
            self.strength = strength
            self.isEnergyOnly = isEnergyOnly
        }
    }

    public struct Input: Equatable, Sendable {
        /// The text without day, meal, time and lead-in words (`OmniText.Reading.food`).
        public var food: String
        public var isQuestion: Bool
        /// `FoodLibrary.looksLikeQuickAdd`: the Understood card's lines are what counts.
        public var isQuickAdd: Bool
        public var lines: [Line]
        /// The strength of the top search hit (plain text).
        public var top: MatchStrength?
        public var ninaReady: Bool
        public var libraryReady: Bool
        /// The ✦ Nina chip: Nina logs it whatever was found.
        public var forceNina: Bool

        public init(food: String, isQuestion: Bool, isQuickAdd: Bool, lines: [Line] = [], top: MatchStrength?,
                    ninaReady: Bool, libraryReady: Bool = true, forceNina: Bool = false) {
            self.food = food
            self.isQuestion = isQuestion
            self.isQuickAdd = isQuickAdd
            self.lines = lines
            self.top = top
            self.ninaReady = ninaReady
            self.libraryReady = libraryReady
            self.forceNina = forceNina
        }
    }

    /// The route for what is typed. Without Nina a question is plain search text, and nothing ever
    /// waits on the network. Forced to Nina with every line found, all lines go to Nina.
    public static func route(_ input: Input) -> OmniRoute {
        let food = input.food.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !food.isEmpty else { return .none }
        let usesLines = input.isQuickAdd && !input.lines.isEmpty
        if input.ninaReady, input.forceNina {
            guard usesLines else { return .nina(found: 0, missing: 1) }
            let found = input.lines.filter { lineIsFound($0, ninaReady: true) }.count
            let missing = input.lines.count - found
            return missing == 0 ? .nina(found: 0, missing: input.lines.count) : .nina(found: found, missing: missing)
        }
        if input.isQuestion, input.ninaReady { return .chat }
        guard input.libraryReady else { return .wait }
        if usesLines {
            let found = input.lines.filter { lineIsFound($0, ninaReady: input.ninaReady) }.count
            let missing = input.lines.count - found
            if missing == 0 { return .logAll(count: found) }
            if input.ninaReady { return .nina(found: found, missing: missing) }
            return found > 0 ? .logFound(found: found, missing: missing) : .create(name: food)
        }
        if let top = input.top, top >= .close { return .logTop }
        return input.ninaReady ? .nina(found: 0, missing: 1) : .create(name: food)
    }

    /// A line Nina knows: resolved and exact or close – or any resolved line without Nina (nothing
    /// better is coming), and an energy-only line always.
    public static func lineIsFound(_ line: Line, ninaReady: Bool) -> Bool {
        if line.isEnergyOnly { return true }
        guard line.isResolved else { return false }
        return !ninaReady || (line.strength ?? .loose) >= .close
    }

    /// The send button's SF Symbol.
    public var symbol: String {
        switch self {
        case .none, .logTop: "arrow.up"
        case .wait: "hourglass"
        case .logAll, .logFound: "checkmark"
        case .nina, .chat: "sparkles"
        case .create: "plus"
        }
    }

    /// The send button's name (VoiceOver) and the strip's first chip.
    public var title: String {
        switch self {
        case .none, .wait, .logTop: "Add"
        case .logAll(let count): count > 1 ? "Add \(count)" : "Add"
        case .logFound(let found, _): found > 1 ? "Add \(found)" : "Add"
        case .nina: "Let Nina log it"
        case .chat: "Ask Nina"
        case .create(let name): "Create \u{201C}\(name)\u{201D}"
        }
    }

    /// The destination line's hint (one line): "Return adds Banana", "Return adds both",
    /// "Nina logs “Zwetschkenfleck”" (the same verb as Nina's row), "Not in Nina yet". `topName`:
    /// the top food's name for `.logTop`, the text Nina gets for `.nina`.
    public func hint(topName: String?) -> String? {
        let trimmed = topName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name: String? = trimmed.isEmpty ? nil : trimmed
        switch self {
        case .none: return nil
        case .wait: return "Getting the foods ready…"
        case .logTop: return name.map { "Return adds \($0)" } ?? "Return adds the top food"
        case .logAll(let count):
            switch count {
            case 1: return "Return adds it"
            case 2: return "Return adds both"
            default: return "Return adds all \(count)"
            }
        case .logFound(let found, let missing):
            return "Return adds \(found) – \(missing) not in Nina yet"
        case .nina: return name.map { "Nina logs \u{201C}\($0)\u{201D}" } ?? "Nina logs this"
        case .chat: return "Return asks Nina"
        case .create: return "Not in Nina yet"
        }
    }
}
