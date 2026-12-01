import Foundation
import Testing
@testable import NinaCore

// The food library built off the main thread (`LibraryBuild`) must give exactly what the library
// built on the main thread before: the same foods, the same A–Z order and the same search
// rankings. Own foods, recipes and logs are made up.

@Suite("Food library built off the main thread")
struct LibraryBuildTests {
    let catalog = FoodCatalog.bundled
    static let now = Date(timeIntervalSinceReferenceDate: 946_684_800) // 2030-01-01

    /// An own food as the store reads it (fetch order), and whether it is hidden.
    struct StoredFood {
        var record: FoodRecord
        var isHidden = false
    }

    static func own(_ id: Int, name: String, nameDE: String = "", kcal: Double = 200) -> FoodRecord {
        let digits = String(id)
        let uuid = "00000000-0000-0000-0000-" + String(repeating: "0", count: 12 - digits.count) + digits
        return FoodRecord(ref: FoodRef("food:" + uuid), recordID: UUID(), name: name,
                          nameDE: nameDE, nutrients: NutrientValues([.energy: kcal, .protein: 10, .carbs: 20, .fat: 5]))
    }

    /// Made-up own foods (a personal version of a catalog food, a hidden catalog food, a hidden
    /// own food), recipes (one counted in servings) and diary usage.
    func sample() -> (stored: [StoredFood], recipes: [FoodRecord], usage: [FoodRef: FoodUsage]) {
        var personal = catalog.foods[10]
        personal.recordID = UUID()
        personal.name = "My oat porridge"
        personal.nameDE = "Mein Haferbrei"
        personal.isFavorite = true
        var hiddenCatalog = catalog.foods[20]
        hiddenCatalog.recordID = UUID()
        let stored = [
            StoredFood(record: Self.own(1, name: "Protein pudding, vanilla", nameDE: "Proteinpudding Vanille", kcal: 140)),
            StoredFood(record: personal),
            StoredFood(record: hiddenCatalog, isHidden: true),
            StoredFood(record: Self.own(2, name: "Granola bar, homemade", nameDE: "Müsliriegel selbst gemacht")),
            StoredFood(record: Self.own(3, name: "Old soup", nameDE: "Alte Suppe"), isHidden: true),
        ]
        var bowl = FoodRecord(ref: FoodRef("recipe:00000000-0000-0000-0000-000000000011"), recordID: UUID(), name: "Breakfast bowl",
                              unit: .gram, nutrients: NutrientValues([.energy: 150, .protein: 8, .carbs: 18, .fat: 4]))
        bowl.isFavorite = true
        let stew = FoodRecord(ref: FoodRef("recipe:00000000-0000-0000-0000-000000000012"), recordID: UUID(), name: "Lentil stew",
                              unit: .serving, nutrients: NutrientValues([.energy: 420, .protein: 24, .carbs: 50, .fat: 9]))
        var usage: [FoodRef: FoodUsage] = [:]
        for (index, record) in catalog.foods.enumerated() where index % 41 == 0 {
            usage[record.ref] = FoodUsage(count: index % 7 + 1, lastUsed: Self.now.addingTimeInterval(-Double(index) * 3_600),
                                          lastAmount: Double(50 + index % 200))
        }
        usage[stored[0].record.ref] = FoodUsage(count: 3, lastUsed: Self.now, lastAmount: 125)
        usage[bowl.ref] = FoodUsage(count: 2, lastUsed: Self.now, lastAmount: 300)
        usage[stew.ref] = FoodUsage(count: 4, lastUsed: Self.now, lastAmount: 2)
        return (stored, [bowl, stew], usage)
    }

    /// What `FoodLibrary.readBase` hands over: the visible own foods in fetch order and the hidden refs.
    static func own(from stored: [StoredFood], recipes: [FoodRecord]) -> LibraryBuild.Own {
        LibraryBuild.Own(foods: stored.filter { !$0.isHidden }.map(\.record), hidden: stored.filter(\.isHidden).map(\.record.ref),
                         recipes: recipes)
    }

    /// The library's steps as they ran on the main thread before (FoodLibrary.readBase + rebuild).
    func mainThreadBuild(stored: [StoredFood], recipes: [FoodRecord], usage: [FoodRef: FoodUsage],
                         language: FoodLanguage) -> (byRef: [FoodRef: FoodRecord], records: [FoodRecord]) {
        var merged = catalog.byRef
        var hidden = Set<FoodRef>()
        for food in stored {
            if food.isHidden {
                hidden.insert(food.record.ref)
                continue
            }
            merged[food.record.ref] = food.record
        }
        for ref in hidden { merged[ref] = nil }
        for recipe in recipes { merged[recipe.ref] = recipe }
        for (ref, use) in usage {
            guard var record = merged[ref], record.unit != .serving || record.ref.kind != .recipe else { continue }
            if record.usualAmount <= 0, use.lastAmount > 0 { record.usualAmount = use.lastAmount }
            merged[ref] = record
        }
        let sorted = merged.values.sorted { $0.displayName(language) < $1.displayName(language) }
        return (merged, sorted)
    }

    static let queries = FoodSearchSpeedTests.queries + ["protein pudding", "proteinpudding", "müsliriegel", "granola",
                                                         "breakfast bowl", "lentil", "mein haferbrei", "old soup", "suppe"]

    @Test func sameFoodsOrderAndRankingAsOnTheMainThread() throws {
        let (stored, recipes, usage) = sample()
        for language in FoodLanguage.allCases {
            let input = LibraryBuild.Input(own: Self.own(from: stored, recipes: recipes), usage: usage, language: language)
            let built = LibraryBuild.run(input)
            let before = mainThreadBuild(stored: stored, recipes: recipes, usage: usage, language: language)
            #expect(built.byRef == before.byRef)
            #expect(built.records == before.records)
            #expect(built.usage == usage)
            let index = try #require(built.index)
            let reference = FoodSearchIndex(before.records, language: language)
            for query in Self.queries {
                let fast = index.scored(query, usage: usage, now: Self.now)
                let slow = reference.scored(query, usage: usage, now: Self.now)
                #expect(fast.map(\.record.ref) == slow.map(\.record.ref), "\(language) \(query)")
                #expect(zip(fast, slow).allSatisfy { $0.score == $1.score }, "\(language) \(query)")
            }
        }
    }

    @Test func hiddenFoodsLeaveAndServingRecipesKeepNoUsualAmount() {
        let (stored, recipes, usage) = sample()
        let built = LibraryBuild.run(LibraryBuild.Input(own: Self.own(from: stored, recipes: recipes), usage: usage, language: .german))
        #expect(built.byRef[stored[2].record.ref] == nil) // the hidden catalog food
        #expect(built.byRef[stored[4].record.ref] == nil) // the hidden own food
        #expect(built.byRef[stored[1].record.ref]?.name == "My oat porridge") // the personal version wins
        #expect(built.byRef[stored[0].record.ref]?.usualAmount == 125)
        #expect(built.byRef[recipes[0].ref]?.usualAmount == 300) // a recipe in grams
        #expect(built.byRef[recipes[1].ref]?.usualAmount == 0) // a recipe in servings
        // One catalog food hidden, two new own foods (the personal version replaces its catalog food), two recipes.
        #expect(built.records.count == catalog.foods.count - 1 + 2 + 2)
    }

    @Test func unchangedRecordsKeepTheIndex() throws {
        let (stored, recipes, usage) = sample()
        let own = Self.own(from: stored, recipes: recipes)
        let first = LibraryBuild.run(LibraryBuild.Input(own: own, usage: usage, language: .english))
        let index = try #require(first.index)
        // The same again (a water tap, a check tick): nothing to index.
        let again = LibraryBuild.run(LibraryBuild.Input(own: own, usage: usage, language: .english,
                                                        previousRecords: first.records, previousIndex: index))
        #expect(again.index == nil)
        #expect(again.records == first.records)

        // A new log of a food without a usual amount changes that one record: a new index that
        // searches like a fresh one.
        var more = usage
        let candidate = first.records.first(where: { $0.recordID == nil && $0.usualAmount <= 0 && usage[$0.ref] == nil })
        let food = try #require(candidate)
        more[food.ref] = FoodUsage(count: 1, lastUsed: Self.now, lastAmount: 80)
        let changed = LibraryBuild.run(LibraryBuild.Input(own: own, usage: more, language: .english,
                                                          previousRecords: first.records, previousIndex: index))
        let reindexed = try #require(changed.index)
        #expect(changed.byRef[food.ref]?.usualAmount == 80)
        let fresh = FoodSearchIndex(changed.records, language: .english)
        for query in Self.queries {
            #expect(reindexed.search(query, usage: more, now: Self.now).map(\.ref) == fresh.search(query, usage: more, now: Self.now).map(\.ref),
                    "\(query)")
        }

        // Another language never keeps the index.
        let german = LibraryBuild.run(LibraryBuild.Input(own: own, usage: usage, language: .german,
                                                         previousRecords: first.records, previousIndex: index))
        #expect(german.index?.language == .german)
        #expect(german.records == mainThreadBuild(stored: stored, recipes: recipes, usage: usage, language: .german).records)
    }

    @Test func aBuildOffTheMainThreadGivesTheSame() async {
        let (stored, recipes, usage) = sample()
        let input = LibraryBuild.Input(own: Self.own(from: stored, recipes: recipes), usage: usage, language: .german)
        let background = await Task.detached(priority: .userInitiated) { LibraryBuild.run(input) }.value
        let here = LibraryBuild.run(input)
        #expect(background.records == here.records)
        #expect(background.byRef == here.byRef)
        #expect(background.index?.search("haferbrei", usage: usage, now: Self.now).map(\.ref)
            == here.index?.search("haferbrei", usage: usage, now: Self.now).map(\.ref))
    }

    @Test func aGivenCatalogIsUsedInsteadOfTheBundledOne() {
        let small = FoodCatalog(foods: [FoodRecord(ref: FoodRef("test:apple"), name: "Apple", nameDE: "Apfel",
                                                   nutrients: NutrientValues([.energy: 52, .protein: 0.3, .carbs: 14, .fat: 0.2]))])
        let built = LibraryBuild.run(LibraryBuild.Input(catalog: small, own: LibraryBuild.Own(), usage: [:], language: .german))
        #expect(built.records.map(\.ref) == [FoodRef("test:apple")])
        #expect(built.index?.search("apfel").map(\.ref) == [FoodRef("test:apple")])
    }
}
