import Foundation

/// The Foods list, worked out once per change instead of on every redraw: the library's foods (or
/// a search's results) filtered by scope, categories, highlights and tags, then grouped and sorted
/// the way the person chose – with the tags for the filter chips and the count for the search
/// field. Plain values in, plain values out: the view keeps one and makes a new one when its `Key`
/// changes (a library rebuild, the search text, a filter, the grouping, the sorting, the language).
/// The steps are the ones the Foods list always took (`FoodListModelTests`).
public struct FoodListModel: Equatable, Sendable {
    /// How the list is grouped (the app's `FoodGrouping`, same raw values).
    public enum Grouping: String, CaseIterable, Sendable {
        case category, brand, tag, letter, none
    }

    /// How each group is sorted (the app's `FoodSorting`, same raw values).
    public enum Sorting: String, CaseIterable, Sendable {
        case name, mostUsed, recent, lightest, richest, protein
    }

    /// Which foods show (the app's `FoodScope`, same raw values).
    public enum Scope: String, CaseIterable, Sendable {
        case all, favorites, mine, catalog
    }

    /// The filter chips: a food shows when it is in one of the categories (if any are on), has
    /// every highlight that is on and one of the tags that are on.
    public struct Filters: Hashable, Sendable {
        public var scope: Scope
        public var categories: Set<FoodCategory>
        public var highlights: Set<FoodHighlight>
        public var tags: Set<String>

        public init(scope: Scope = .all, categories: Set<FoodCategory> = [], highlights: Set<FoodHighlight> = [],
                    tags: Set<String> = []) {
            self.scope = scope
            self.categories = categories
            self.highlights = highlights
            self.tags = tags
        }

        /// How many chips are on (the scope aside).
        public var count: Int { categories.count + highlights.count + tags.count }
    }

    /// One section of the list ("🍎 Fruit", "#breakfast", "A"); the title is "" without groups.
    public struct Section: Identifiable, Equatable, Sendable {
        public let title: String
        public let records: [FoodRecord]
        public var id: String { title }

        public init(title: String, records: [FoodRecord]) {
            self.title = title
            self.records = records
        }
    }

    /// Everything the list depends on besides the library's contents (its `version` stands for
    /// them): the view makes a new model when this changes.
    public struct Key: Hashable, Sendable {
        public var libraryVersion: Int
        public var query: String
        public var filters: Filters
        public var grouping: Grouping
        public var sorting: Sorting
        public var language: FoodLanguage

        public init(libraryVersion: Int, query: String, filters: Filters, grouping: Grouping, sorting: Sorting,
                    language: FoodLanguage) {
            self.libraryVersion = libraryVersion
            self.query = query
            self.filters = filters
            self.grouping = grouping
            self.sorting = sorting
            self.language = language
        }
    }

    /// The list's sections, in order (empty ones left out; one section "" without groups).
    public let sections: [Section]
    /// Every tag on a food or recipe in the library, A–Z ignoring case (the chips and the sheet).
    public let tags: [String]
    /// The foods the list can show at all – meals and recipes live on their own page ("Search 1,081 foods").
    public let foodCount: Int

    /// Nothing to show (the empty state).
    public var isEmpty: Bool { sections.allSatisfy { $0.records.isEmpty } }

    /// The foods shown, in list order.
    public var shown: [FoodRecord] { sections.flatMap(\.records) }

    /// - Parameters:
    ///   - records: every food and recipe of the library, A–Z (`FoodLibrary.records`).
    ///   - searchResults: the search's results, best first, when something is typed; nil otherwise.
    ///   - usage: the diary's usage (Most Logged, Recently Logged).
    ///   - nameOrder: each food's place A–Z (`FoodLibrary.nameOrder()`); used for Name without a search.
    ///   - highlights: each food's highlights worked out with the library build; nil works them out here.
    ///   - isOwn: whether a food is one of My Foods.
    public init(records: [FoodRecord], searchResults: [FoodRecord]? = nil, filters: Filters = Filters(),
                grouping: Grouping = .category, sorting: Sorting = .name, language: FoodLanguage,
                usage: [FoodRef: FoodUsage] = [:], nameOrder: [FoodRef: Int] = [:],
                highlights: [FoodRef: Set<FoodHighlight>]? = nil, isOwn: (FoodRecord) -> Bool) {
        let tags = Self.tags(of: records)
        self.tags = tags
        self.foodCount = records.reduce(0) { count, record in record.ref.kind == .recipe ? count : count + 1 }
        let isSearch = searchResults != nil
        let base = (searchResults ?? records).filter { $0.ref.kind != .recipe }
        let shown = base.filter { record in
            Self.passes(record, filters: filters, highlights: highlights, isOwn: isOwn)
        }
        let order = sorting == .name && !isSearch ? nameOrder : [:]
        func sort(_ list: [FoodRecord]) -> [FoodRecord] {
            Self.sorted(list, by: sorting, isSearch: isSearch, order: order, usage: usage)
        }
        switch grouping {
        case .none:
            sections = [Section(title: "", records: sort(shown))]
        case .category:
            let byCategory = Dictionary(grouping: shown, by: \.category)
            sections = FoodCategory.allCases.compactMap { category -> Section? in
                guard let list = byCategory[category], !list.isEmpty else { return nil }
                return Section(title: "\(category.emoji) \(category.title)", records: sort(list))
            }
        case .brand:
            let byBrand = Dictionary(grouping: shown) { $0.brand.isEmpty ? "No brand" : $0.brand }
            sections = byBrand.keys.sorted().map { Section(title: $0, records: sort(byBrand[$0] ?? [])) }
        case .tag:
            var result: [Section] = []
            for tag in tags {
                let list = shown.filter { $0.tags.contains(tag) }
                if !list.isEmpty { result.append(Section(title: "#" + tag, records: sort(list))) }
            }
            let untagged = shown.filter { $0.tags.isEmpty }
            if !untagged.isEmpty { result.append(Section(title: "No tag", records: sort(untagged))) }
            sections = result
        case .letter:
            let byLetter = Dictionary(grouping: shown) { record -> String in
                let first = SearchText.normalize(record.displayName(language)).prefix(1).uppercased()
                return first.isEmpty ? "#" : first
            }
            sections = byLetter.keys.sorted().map { Section(title: $0, records: sort(byLetter[$0] ?? [])) }
        }
    }

    /// The tag chips under the search field: the ones that are on first, `limit` at most unless
    /// more are on (the rest are in Filters).
    public func shownTags(selected: Set<String>, limit: Int = 8) -> [String] {
        let on = tags.filter { selected.contains($0) }
        let off = tags.filter { !selected.contains($0) }
        return Array((on + off).prefix(max(limit, on.count)))
    }

    /// Every tag of `records`, once, A–Z ignoring case ("Snack" before "snack": the same order on
    /// every redraw).
    public static func tags(of records: [FoodRecord]) -> [String] {
        Array(Set(records.flatMap(\.tags))).sorted { lhs, rhs in
            switch lhs.localizedCaseInsensitiveCompare(rhs) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: lhs < rhs
            }
        }
    }

    /// Whether `record` shows with these filters.
    static func passes(_ record: FoodRecord, filters: Filters, highlights: [FoodRef: Set<FoodHighlight>]?,
                       isOwn: (FoodRecord) -> Bool) -> Bool {
        switch filters.scope {
        case .all: break
        case .favorites: guard record.isFavorite else { return false }
        case .mine: guard isOwn(record) else { return false }
        case .catalog: guard record.ref.kind == .catalog else { return false }
        }
        if !filters.categories.isEmpty, !filters.categories.contains(record.category) { return false }
        if !filters.highlights.isEmpty {
            // Worked out with the build when given (only foods that have one are in it).
            let has = highlights.map { $0[record.ref] ?? [] } ?? Set(record.highlights)
            guard filters.highlights.isSubset(of: has) else { return false }
        }
        if !filters.tags.isEmpty, filters.tags.isDisjoint(with: record.tags) { return false }
        return true
    }

    /// `records` in the chosen order. Name keeps a search's order (best match first).
    static func sorted(_ records: [FoodRecord], by sorting: Sorting, isSearch: Bool, order: [FoodRef: Int],
                       usage: [FoodRef: FoodUsage]) -> [FoodRecord] {
        switch sorting {
        case .name:
            guard !isSearch else { return records }
            return records.sorted { (order[$0.ref] ?? Int.max) < (order[$1.ref] ?? Int.max) }
        case .mostUsed:
            return records.sorted { (usage[$0.ref]?.count ?? 0) > (usage[$1.ref]?.count ?? 0) }
        case .recent:
            return records.sorted { (usage[$0.ref]?.lastUsed ?? .distantPast) > (usage[$1.ref]?.lastUsed ?? .distantPast) }
        case .lightest:
            return records.sorted { $0.energyPer100 < $1.energyPer100 }
        case .richest:
            return records.sorted { $0.energyPer100 > $1.energyPer100 }
        case .protein:
            return records.sorted { $0.proteinPer100kcal > $1.proteinPer100kcal }
        }
    }
}
