import Foundation

/// The food library's heavy part, from plain values, so the app and the watch can run it off the
/// main thread: the bundled catalog with the person's own foods (hidden ones removed) and recipes,
/// the usual amounts the diary gives, the A–Z order and the search index. `FoodLibrary` reads the
/// store (`Own`, the usage) – off the main actor, in a context of its own, where it can – and
/// publishes the `Result` on the main actor.
///
/// The steps are the ones the library always took on the main thread, in the same order, so the
/// records, their order and every search ranking stay the same (`LibraryBuildTests`).
public enum LibraryBuild {
    /// The person's foods and recipes as read from the store, in fetch order.
    public struct Own: Equatable, Sendable {
        /// Own foods that show (a personal version of a catalog food keeps the catalog's ref).
        public var foods: [FoodRecord]
        /// Own foods marked hidden: they take the food with their ref out of the library.
        public var hidden: [FoodRef]
        public var recipes: [FoodRecord]

        public init(foods: [FoodRecord] = [], hidden: [FoodRef] = [], recipes: [FoodRecord] = []) {
            self.foods = foods
            self.hidden = hidden
            self.recipes = recipes
        }
    }

    /// Everything one build needs. `catalog` nil: the bundled catalog (decoded on first use, by
    /// whoever runs the build). `previous`: the index and records the library shows now – an
    /// unchanged food keeps its prepared search entry, and an unchanged list keeps the index.
    public struct Input: Sendable {
        public var catalog: FoodCatalog?
        public var own: Own
        public var usage: [FoodRef: FoodUsage]
        public var language: FoodLanguage
        public var previousRecords: [FoodRecord]
        public var previousIndex: FoodSearchIndex?
        /// An index to reuse entries from when `previousIndex` is empty or in another language
        /// (the last one built for `language` in the process).
        public var sharedIndex: FoodSearchIndex?

        public init(catalog: FoodCatalog? = nil, own: Own, usage: [FoodRef: FoodUsage], language: FoodLanguage,
                    previousRecords: [FoodRecord] = [], previousIndex: FoodSearchIndex? = nil, sharedIndex: FoodSearchIndex? = nil) {
            self.catalog = catalog
            self.own = own
            self.usage = usage
            self.language = language
            self.previousRecords = previousRecords
            self.previousIndex = previousIndex
            self.sharedIndex = sharedIndex
        }
    }

    public struct Result: Sendable {
        public var language: FoodLanguage
        /// Every food by ref, with the usual amounts from the diary.
        public var byRef: [FoodRef: FoodRecord]
        /// The same, sorted by display name.
        public var records: [FoodRecord]
        public var usage: [FoodRef: FoodUsage]
        /// The new search index; nil when the records and the language didn't change (the
        /// previous index is still right).
        public var index: FoodSearchIndex?
        /// Each food's highlights (only foods that have one), worked out with a new index; nil
        /// with `index` nil (the previous ones are still right). Lists filter with these instead
        /// of working them out from the nutrients on every render (`FoodListModel`).
        public var highlights: [FoodRef: Set<FoodHighlight>]?

        public init(language: FoodLanguage, byRef: [FoodRef: FoodRecord], records: [FoodRecord], usage: [FoodRef: FoodUsage],
                    index: FoodSearchIndex?, highlights: [FoodRef: Set<FoodHighlight>]? = nil) {
            self.language = language
            self.byRef = byRef
            self.records = records
            self.usage = usage
            self.index = index
            self.highlights = highlights
        }
    }

    /// The highlights of every food that has one.
    public static func highlights(of records: [FoodRecord]) -> [FoodRef: Set<FoodHighlight>] {
        var result: [FoodRef: Set<FoodHighlight>] = [:]
        for record in records {
            let found = record.highlights
            if !found.isEmpty { result[record.ref] = Set(found) }
        }
        return result
    }

    /// The catalog with the person's foods (hidden ones removed) and recipes.
    public static func base(catalog: FoodCatalog, own: Own) -> [FoodRef: FoodRecord] {
        var merged = catalog.byRef
        for record in own.foods { merged[record.ref] = record }
        for ref in own.hidden { merged[ref] = nil }
        for record in own.recipes { merged[record.ref] = record }
        return merged
    }

    /// `base` with the usual amount of each food that has none, from the amount logged last (not
    /// for recipes counted in servings).
    public static func applying(_ usage: [FoodRef: FoodUsage], to base: [FoodRef: FoodRecord]) -> [FoodRef: FoodRecord] {
        var merged = base
        for (ref, use) in usage {
            guard var record = merged[ref], record.unit != .serving || record.ref.kind != .recipe else { continue }
            if record.usualAmount <= 0, use.lastAmount > 0 { record.usualAmount = use.lastAmount }
            merged[ref] = record
        }
        return merged
    }

    /// Sorted by display name in `language`.
    public static func sorted(_ records: [FoodRef: FoodRecord], language: FoodLanguage) -> [FoodRecord] {
        records.values.sorted { $0.displayName(language) < $1.displayName(language) }
    }

    /// The whole build. Runs anywhere (only values in, values out); the bundled catalog is decoded
    /// here the first time.
    public static func run(_ input: Input) -> Result {
        let catalog = input.catalog ?? .bundled
        let language = input.language
        let merged = applying(input.usage, to: base(catalog: catalog, own: input.own))
        let records = sorted(merged, language: language)
        let previous = input.previousIndex
        if let previous, previous.language == language, records == input.previousRecords {
            return Result(language: language, byRef: merged, records: records, usage: input.usage, index: nil)
        }
        let reusable = previous.flatMap { $0.language == language && $0.count > 0 ? $0 : nil } ?? input.sharedIndex
        let index = FoodSearchIndex(records, language: language, reusing: reusable)
        return Result(language: language, byRef: merged, records: records, usage: input.usage, index: index,
                      highlights: highlights(of: records))
    }
}
