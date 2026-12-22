import Foundation
import Testing
@testable import NinaCore

struct FoodRowTextTests {
    /// Made-up foods in the catalog's shape.
    static let tomato = FoodRecord(ref: FoodRef("test:tomato"), name: "Tomato", nameDE: "Tomate", category: .vegetables,
                                   nutrients: .zero, aliases: ["Paradeiser"])
    static let banana = FoodRecord(ref: FoodRef("test:banana"), name: "Banana", nameDE: "Banane", category: .fruit,
                                   nutrients: .zero)
    static let skyr = FoodRecord(ref: FoodRef("test:skyr"), name: "Skyr, plain", nameDE: "Skyr natur", brand: "Nordic Dairy",
                                 category: .dairy, nutrients: .zero)

    @Test func noQueryNoAlias() {
        #expect(Self.banana.rowDetail(language: .english, portion: "1 medium (118 g)", query: "") == "1 medium (118 g)")
        #expect(Self.tomato.rowDetail(language: .english, portion: "100 g", query: "   ") == "100 g")
    }

    @Test func austrianNameShownWhenItMatched() {
        #expect(Self.tomato.rowDetail(language: .english, portion: "1 medium (123 g)", query: "paradeiser")
            == "Paradeiser · 1 medium (123 g)")
        #expect(Self.tomato.rowDetail(language: .english, portion: "100 g", query: "Parad") == "Paradeiser · 100 g")
        // In German the row shows "Tomate"; the Austrian name still explains the hit.
        #expect(Self.tomato.rowDetail(language: .german, portion: "100 g", query: "paradeiser") == "Paradeiser · 100 g")
    }

    @Test func otherLanguageShownWhenItMatched() {
        // The tour searches "Banane": the row says why "Banana" is there.
        #expect(Self.banana.rowDetail(language: .english, portion: "1 medium (118 g)", query: "Banane")
            == "Banane · 1 medium (118 g)")
        #expect(Self.tomato.rowDetail(language: .english, portion: "100 g", query: "tomate") == "Tomate · 100 g")
        #expect(Self.banana.rowDetail(language: .german, portion: "100 g", query: "banana") == "Banana · 100 g")
    }

    @Test func mainNameMatchHidesTheAlias() {
        #expect(Self.banana.rowDetail(language: .english, portion: "100 g", query: "ban") == "100 g")
        #expect(Self.tomato.rowDetail(language: .english, portion: "100 g", query: "Tomato") == "100 g")
        #expect(Self.banana.rowDetail(language: .german, portion: "100 g", query: "Banane") == "100 g")
    }

    @Test func brandThenAliasThenPortion() {
        #expect(Self.skyr.rowDetail(language: .english, portion: "150 g", query: "") == "Nordic Dairy · 150 g")
        #expect(Self.skyr.rowDetail(language: .english, portion: "150 g", query: "natur") == "Nordic Dairy · Skyr natur · 150 g")
        #expect(FoodRowText.detail(brand: "Brand", name: "Oats", aliases: [], portion: "40 g", query: "oats") == "Brand · 40 g")
        #expect(FoodRowText.detail(brand: "", name: "Oats", aliases: ["Haferflocken"], portion: "", query: "hafer") == "Haferflocken")
    }

    @Test func umlautsAndCompounds() {
        let cheese = FoodRecord(ref: FoodRef("test:cheese"), name: "Mountain cheese", nameDE: "Bergkäse", category: .cheese,
                                nutrients: .zero)
        #expect(cheese.rowDetail(language: .english, portion: "30 g", query: "kase") == "Bergkäse · 30 g")
        #expect(cheese.rowDetail(language: .english, portion: "30 g", query: "Bergkaese") == "Bergkäse · 30 g")
        // Two letters only start a word: "rk" doesn't count as being inside "Bergkäse".
        #expect(FoodRowText.matchedAlias(name: "Cheese", aliases: ["Bergkäse"], query: "rk") == nil)
    }

    @Test func noMatchAnywhereShowsNoAlias() {
        // A typo the fuzzy search forgave: no alias explains it, so none is shown.
        #expect(Self.banana.rowDetail(language: .english, portion: "100 g", query: "bnaana") == "100 g")
    }

    @Test func otherNamesOrder() {
        #expect(Self.tomato.otherNames(.english) == ["Tomate", "Paradeiser"])
        #expect(Self.tomato.otherNames(.german) == ["Tomato", "Paradeiser"])
    }
}
