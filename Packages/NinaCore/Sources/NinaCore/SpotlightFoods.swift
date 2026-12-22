import Foundation

/// Nina's foods in Spotlight and in the Shortcuts food picker ("Skyr" → Nina · 63 kcal per 100 g ·
/// Milk & Yogurt): what each food, saved meal and recipe shows there, and a fingerprint of the
/// whole list so the index is only rewritten when something it shows changed. Only foods and
/// meals – never the diary. The index stays on the device.
public enum SpotlightFoods {
    /// One food as Spotlight shows it.
    public struct Item: Equatable, Hashable, Sendable, Identifiable {
        /// The `FoodRef` raw value ("usda:09040", "food:<uuid>", "recipe:<uuid>").
        public var id: String
        public var title: String
        /// "63 kcal per 100 g · Milk & Yogurt", "420 kcal · saved meal".
        public var subtitle: String
        /// Other names it is found by: the other language's name, aliases, the brand.
        public var synonyms: [String]
        public var emoji: String
        public var isSavedMeal: Bool

        public init(id: String, title: String, subtitle: String, synonyms: [String] = [], emoji: String = "",
                    isSavedMeal: Bool = false) {
            self.id = id
            self.title = title
            self.subtitle = subtitle
            self.synonyms = synonyms
            self.emoji = emoji
            self.isSavedMeal = isSavedMeal
        }
    }

    /// A saved meal (all its foods, one serving = the whole meal) – not a recipe.
    public static func isSavedMeal(_ record: FoodRecord) -> Bool {
        record.ref.kind == .recipe && record.unit == .serving && record.servings.isEmpty
    }

    /// The item of a food in `language`, with its emoji (`emoji`: the app's food emoji, else the
    /// category's).
    public static func item(_ record: FoodRecord, language: FoodLanguage, emoji: String? = nil) -> Item {
        let title = record.displayName(language)
        var synonyms: [String] = []
        var seen: Set<String> = [SearchText.normalize(title)]
        for name in [record.secondaryName(language)].compactMap({ $0 }) + record.aliases + [record.brand] {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(SearchText.normalize(trimmed)).inserted else { continue }
            synonyms.append(trimmed)
        }
        return Item(id: record.ref.rawValue, title: title, subtitle: detail(record), synonyms: Array(synonyms.prefix(8)),
                    emoji: emoji ?? record.category.emoji, isSavedMeal: isSavedMeal(record))
    }

    /// "63 kcal per 100 g · Milk & Yogurt", "45 kcal per 100 ml · Drinks", "420 kcal · saved meal",
    /// "310 kcal per serving · recipe".
    public static func detail(_ record: FoodRecord) -> String {
        let energy = DisplayNumber.grouped(record.nutrients.energy) + " kcal"
        if isSavedMeal(record) { return "\(energy) · saved meal" }
        if record.ref.kind == .recipe {
            let per = record.unit == .serving ? "per serving" : "per 100 \(record.unit.symbol)"
            return "\(energy) \(per) · recipe"
        }
        let per = record.unit == .serving ? "per serving" : "per 100 \(record.unit.symbol)"
        return "\(energy) \(per) · \(record.category.title)"
    }

    /// One text for the whole list – ids, titles, subtitles and synonyms, in id order – the same
    /// on every launch (FNV-1a, not Swift's seeded hash), so an unchanged library isn't indexed again.
    public static func fingerprint(_ items: [Item]) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func add(_ text: String) {
            for byte in text.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x0000_0100_0000_01B3
            }
            hash ^= 0x1F
            hash = hash &* 0x0000_0100_0000_01B3
        }
        for item in items.sorted(by: { $0.id < $1.id }) {
            add(item.id)
            add(item.title)
            add(item.subtitle)
            add(item.emoji)
            for synonym in item.synonyms { add(synonym) }
        }
        return "\(items.count)-" + String(hash, radix: 16)
    }
}
