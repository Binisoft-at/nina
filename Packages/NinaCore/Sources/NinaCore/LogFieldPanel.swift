import Foundation

// Round 10: the suggestions above Today's log field. They follow what Return will do
// (`OmniRoute`) and the log sheet's search (`SuggestionCut`: loose hits never show): with nothing
// typed, the foods recently logged at the target meal; a food Nina knows well, the strong hits
// (library foods, own foods and saved meals alike), each with ⊕ at its usual amount; a meal in one
// line, "Add 3" when every line is known, else Nina's row; a question, Ask Nina. "Open in Log Food"
// takes the text to the sheet (all results, Create, the portion page).

/// What the panel above the log field lists, and what Return does.
public enum LogFieldPanel {
    /// The most food rows the panel shows (it stays small above the keyboard).
    public static let defaultLimit = 4
    /// Where room above the keyboard is short – the accessibility text sizes (rows of two lines)
    /// and an iPhone on its side – fewer rows, so the panel never runs under the navigation bar.
    public static let compactLimit = 2

    /// The food-row limit for the room there is.
    public static func limit(isAccessibilitySize: Bool, isShort: Bool) -> Int {
        isAccessibilitySize || isShort ? compactLimit : defaultLimit
    }

    /// The row picked with ↑ / ↓ stays picked only while the rows stay the same: new words give
    /// new rows, and Return goes back to its own row (↵) – never to whatever row now sits there.
    public static func keptHighlight(_ highlight: Int?, old: [Row], new: [Row]) -> Int? {
        guard let highlight, old == new, new.indices.contains(highlight) else { return nil }
        return highlight
    }

    public enum Row: Equatable, Hashable, Sendable, Identifiable {
        /// A food, own food or saved meal (the library's ref key): ⊕ logs its usual amount.
        case food(String)
        /// Every quick-add line is known: all of them at once.
        case addAll(count: Int)
        /// Without Nina: the known lines; the rest stays in the field.
        case addFound(found: Int, missing: Int)
        /// Nina logs the text (what she doesn't know she estimates; the review comes first).
        case nina
        /// A question: Ask Nina's chat.
        case ask
        /// Log Food with the text.
        case open

        public var id: String {
            switch self {
            case .food(let key): "food:" + key
            case .addAll: "addAll"
            case .addFound: "addFound"
            case .nina: "nina"
            case .ask: "ask"
            case .open: "open"
            }
        }
    }

    public struct Input: Equatable, Sendable {
        public var route: OmniRoute
        public var isQuickAdd: Bool
        /// The strong hits in order (`SuggestionCut.Cut.strong`), as library ref keys.
        public var strongIDs: [String]
        /// With nothing typed: the foods logged at the target meal first, then the others.
        public var recentIDs: [String]
        /// The target meal's name ("Breakfast").
        public var mealName: String
        public var limit: Int

        public init(route: OmniRoute, isQuickAdd: Bool = false, strongIDs: [String] = [], recentIDs: [String] = [],
                    mealName: String = "", limit: Int = LogFieldPanel.defaultLimit) {
            self.route = route
            self.isQuickAdd = isQuickAdd
            self.strongIDs = strongIDs
            self.recentIDs = recentIDs
            self.mealName = mealName
            self.limit = limit
        }
    }

    public struct Panel: Equatable, Sendable {
        public var rows: [Row]
        /// The row Return stands for (marked ↵); nil: Return does nothing yet.
        public var returnRow: Row?
        /// "Recent at Breakfast" over the recent foods; nil otherwise.
        public var title: String?

        public init(rows: [Row], returnRow: Row?, title: String? = nil) {
            self.rows = rows
            self.returnRow = returnRow
            self.title = title
        }

        public static let empty = Panel(rows: [], returnRow: nil)
    }

    public static func panel(_ input: Input) -> Panel {
        let limit = max(1, input.limit)
        let foods: [Row] = input.isQuickAdd ? [] : input.strongIDs.prefix(limit).map { Row.food($0) }
        switch input.route {
        case .none:
            let recents = input.recentIDs.prefix(limit).map { Row.food($0) }
            guard !recents.isEmpty else { return .empty }
            let title = input.mealName.isEmpty ? "Recent" : "Recent at \(input.mealName)"
            return Panel(rows: Array(recents), returnRow: nil, title: title)
        case .wait:
            return .empty
        case .chat:
            return Panel(rows: [.ask], returnRow: .ask)
        case .logTop:
            guard let first = foods.first else { return Panel(rows: [.open], returnRow: .open) }
            return Panel(rows: foods + [.open], returnRow: first)
        case .logAll(let count):
            return Panel(rows: [.addAll(count: count), .open], returnRow: .addAll(count: count))
        case .logFound(let found, let missing):
            let row = Row.addFound(found: found, missing: missing)
            return Panel(rows: [row, .open], returnRow: row)
        case .nina:
            return Panel(rows: [.nina] + foods.prefix(limit - 1) + [.open], returnRow: .nina)
        case .create:
            return Panel(rows: [.open], returnRow: .open)
        }
    }
}
