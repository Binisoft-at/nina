import Foundation
import Testing
@testable import NinaCore

// Round 7 performance: the Foods list is worked out once per change (`FoodListModel`), with the
// highlights worked out with the library build (`LibraryBuild.highlights`). Made-up foods.

private func listFood(_ name: String, ref: String, category: FoodCategory = .other, brand: String = "",
                      kcal: Double = 200, protein: Double = 5, fiber: Double = 1, tags: [String] = [],
                      favorite: Bool = false, own: Bool = false, nameDE: String = "") -> FoodRecord {
    FoodRecord(ref: FoodRef(ref), recordID: own ? UUID() : nil, name: name, nameDE: nameDE, brand: brand,
               category: category, nutrients: NutrientValues([.energy: kcal, .protein: protein, .carbs: 20, .fat: 5, .fiber: fiber]),
               tags: tags, isFavorite: favorite)
}

@Suite("Round 7: the Foods list worked out once per change")
struct FoodListModelTests {
    let apple = listFood("Apple", ref: "test:apple", category: .fruit, kcal: 52, protein: 0.3, fiber: 2.4, tags: ["snack"])
    let banana = listFood("Banana", ref: "test:banana", category: .fruit, kcal: 89, protein: 1.1, fiber: 2.6, favorite: true)
    let skyr = listFood("Skyr", ref: "food:00000000-0000-0000-0000-000000000001", category: .dairy, brand: "Farm",
                        kcal: 63, protein: 11, fiber: 0, tags: ["breakfast", "Snack"], own: true)
    let oats = listFood("Oats", ref: "test:oats", category: .cereals, brand: "Mill", kcal: 372, protein: 13.5, fiber: 10,
                        tags: ["breakfast"], nameDE: "Haferflocken")
    let bowl = listFood("Breakfast bowl", ref: "recipe:00000000-0000-0000-0000-000000000002", category: .cereals,
                        kcal: 150, protein: 6, tags: ["meal"])

    var records: [FoodRecord] { [apple, banana, bowl, oats, skyr] }
    var order: [FoodRef: Int] { [apple.ref: 0, banana.ref: 1, bowl.ref: 2, oats.ref: 3, skyr.ref: 4] }

    func model(_ filters: FoodListModel.Filters = FoodListModel.Filters(), grouping: FoodListModel.Grouping = .none,
               sorting: FoodListModel.Sorting = .name, search: [FoodRecord]? = nil,
               usage: [FoodRef: FoodUsage] = [:], highlights: [FoodRef: Set<FoodHighlight>]? = nil,
               language: FoodLanguage = .english) -> FoodListModel {
        FoodListModel(records: records, searchResults: search, filters: filters, grouping: grouping, sorting: sorting,
                      language: language, usage: usage, nameOrder: order, highlights: highlights) { $0.recordID != nil && $0.ref.kind != .recipe }
    }

    @Test("Meals and recipes stay on their own page; tags and the count come with the list")
    func countsAndTags() {
        let list = model()
        #expect(list.foodCount == 4)
        #expect(list.shown.map(\.name) == ["Apple", "Banana", "Oats", "Skyr"])
        // Every tag of the library, recipes included, A–Z ignoring case.
        #expect(list.tags == ["breakfast", "meal", "Snack", "snack"])
        #expect(list.shownTags(selected: ["meal"], limit: 2) == ["meal", "breakfast"])
        #expect(!list.isEmpty)
    }

    @Test("Scope, categories, highlights and tags filter")
    func filters() {
        #expect(model(.init(scope: .favorites)).shown.map(\.name) == ["Banana"])
        #expect(model(.init(scope: .mine)).shown.map(\.name) == ["Skyr"])
        #expect(model(.init(scope: .catalog)).shown.map(\.name) == ["Apple", "Banana", "Oats"])
        #expect(model(.init(categories: [.fruit])).shown.map(\.name) == ["Apple", "Banana"])
        #expect(model(.init(tags: ["breakfast", "snack"])).shown.map(\.name) == ["Apple", "Oats", "Skyr"])
        #expect(model(.init(highlights: [.highProtein])).shown.map(\.name) == ["Skyr"])
        #expect(model(.init(highlights: [.highFiber])).shown.map(\.name) == ["Oats"])
        let none = model(.init(categories: [.fish]))
        #expect(none.isEmpty)
        #expect(none.foodCount == 4)
        #expect(FoodListModel.Filters(categories: [.fruit], highlights: [.light], tags: ["a"]).count == 3)
    }

    @Test("Highlights worked out with the build give the same list as working them out here")
    func builtHighlights() {
        let built = LibraryBuild.highlights(of: records)
        #expect(built[skyr.ref]?.contains(.highProtein) == true)
        #expect(built[banana.ref] == nil || built[banana.ref]?.isEmpty == false)
        for highlight in FoodHighlight.allCases {
            let filters = FoodListModel.Filters(highlights: [highlight])
            #expect(model(filters, highlights: built) == model(filters), "\(highlight)")
        }
    }

    @Test("Grouped by category, brand, tag and first letter")
    func grouping() {
        let byCategory = model(grouping: .category)
        let expected = FoodCategory.allCases.filter { [.fruit, .cereals, .dairy].contains($0) }.map { "\($0.emoji) \($0.title)" }
        #expect(byCategory.sections.map(\.title) == expected)
        #expect(byCategory.sections.first?.records.map(\.name) == ["Apple", "Banana"])
        let byBrand = model(grouping: .brand)
        #expect(byBrand.sections.map(\.title) == ["Farm", "Mill", "No brand"])
        #expect(byBrand.sections.last?.records.map(\.name) == ["Apple", "Banana"])
        let byTag = model(grouping: .tag)
        #expect(byTag.sections.map(\.title).first == "#breakfast")
        #expect(byTag.sections.first?.records.map(\.name) == ["Oats", "Skyr"])
        #expect(byTag.sections.last?.title == "No tag")
        #expect(byTag.sections.last?.records.map(\.name) == ["Banana"])
        let byLetter = model(grouping: .letter, language: .german)
        #expect(byLetter.sections.map(\.title) == ["A", "B", "H", "S"])
        #expect(byLetter.sections[2].records.map(\.name) == ["Oats"])
    }

    @Test("Sorted by name, use, recency, calories and protein; a search keeps its order")
    func sorting() {
        let now = Date(timeIntervalSinceReferenceDate: 946_684_800)
        let usage: [FoodRef: FoodUsage] = [
            banana.ref: FoodUsage(count: 5, lastUsed: now.addingTimeInterval(-86_400)),
            skyr.ref: FoodUsage(count: 2, lastUsed: now),
        ]
        #expect(model(sorting: .mostUsed, usage: usage).shown.prefix(2).map(\.name) == ["Banana", "Skyr"])
        #expect(model(sorting: .recent, usage: usage).shown.prefix(2).map(\.name) == ["Skyr", "Banana"])
        #expect(model(sorting: .lightest).shown.map(\.name) == ["Apple", "Skyr", "Banana", "Oats"])
        #expect(model(sorting: .richest).shown.first?.name == "Oats")
        #expect(model(sorting: .protein).shown.first?.name == "Skyr")
        // A search's best match first, recipes left out, filters still on.
        let search = model(sorting: .name, search: [skyr, bowl, apple])
        #expect(search.shown.map(\.name) == ["Skyr", "Apple"])
        #expect(model(.init(scope: .catalog), search: [skyr, apple]).shown.map(\.name) == ["Apple"])
    }

    @Test("An empty library is an empty list")
    func emptyLibrary() {
        let list = FoodListModel(records: [], language: .english) { _ in false }
        #expect(list.isEmpty)
        #expect(list.foodCount == 0)
        #expect(list.tags.isEmpty)
    }

    @Test("The library build works out highlights only with a new index")
    func buildHighlights() {
        let own = LibraryBuild.Own(foods: [skyr])
        let input = LibraryBuild.Input(catalog: FoodCatalog.bundled, own: own, usage: [:], language: .english)
        let first = LibraryBuild.run(input)
        #expect(first.index != nil)
        #expect(first.highlights?[skyr.ref]?.contains(.highProtein) == true)
        let again = LibraryBuild.run(LibraryBuild.Input(catalog: FoodCatalog.bundled, own: own, usage: [:], language: .english,
                                                        previousRecords: first.records, previousIndex: first.index))
        #expect(again.index == nil)
        #expect(again.highlights == nil)
    }
}
