import Foundation
import BinisoftKitCore

// Round 10: a food the assistant defines names its group in Nina ("category", one of
// `FoodCategory`'s raw values), so it gets the right badge, colour and place in Foods instead of
// "Other". Optional everywhere: no category, or one Nina doesn't have, reads as nil and the food
// is saved as "Other", as before. The schema lists the values (propose_changes and quick log);
// quick log's one-shot answer drops a value outside the list before its schema check, so an odd
// category never costs the whole answer (the chat's tool check tells the model instead, and it
// tries again).

extension AIAssistant {
    /// The schema's description of "category".
    static let categoryDescription = "The food's group in Nina, when one fits (optional)."

    /// A category as the assistant wrote it: exactly one of the raw values ("bread", "plantProtein"),
    /// letter case aside; nil for anything else (the empty text included).
    public static func category(_ text: String) -> FoodCategory? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let exact = FoodCategory(rawValue: trimmed) { return exact }
        let lowered = trimmed.lowercased()
        return FoodCategory.allCases.first { $0.rawValue.lowercased() == lowered }
    }

    /// The answer with every "category" in "foods" that isn't one of the raw values taken out
    /// (a known one in another letter case is written as Nina spells it). Everything else stays
    /// exactly as it was.
    public static func withKnownCategories(_ json: AIJSON) -> AIJSON {
        guard let foods = json["foods"]?.arrayValue else { return json }
        var changed = false
        let cleaned = foods.map { food -> AIJSON in
            guard let value = food["category"] else { return food }
            guard let text = value.stringValue, let known = category(text) else {
                changed = true
                return food.removing("category")
            }
            guard text != known.rawValue else { return food }
            changed = true
            return food.setting("category", to: .string(known.rawValue))
        }
        return changed ? json.setting("foods", to: .array(cleaned)) : json
    }
}
