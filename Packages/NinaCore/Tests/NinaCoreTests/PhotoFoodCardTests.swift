import Foundation
import Testing
@testable import NinaCore

/// Round 10: the food camera's "No AI needed" card – a product from Open Food Facts (with its
/// Nutri-Score letter as information), the person's own food with the barcode, a label read from
/// the photo – its table per 100 g and per serving, the amount it starts with, the name and the
/// food it saves. Products and values are made up.
@Suite("Photo food card")
struct PhotoFoodCardTests {
    static let skyrJSON = """
    {"status":1,"product":{"product_name":"Test Skyr Natur","brands":"Testhof, Other","quantity":"450 g",
    "serving_size":"150 g","serving_quantity":150,"nutriscore_grade":"a","categories_tags":["en:yogurts"],
    "nutriments":{"energy-kcal_100g":63,"proteins_100g":11,"carbohydrates_100g":4,"sugars_100g":4,
    "fat_100g":0.2,"salt_100g":0.13}}}
    """

    static func skyr() throws -> FoodDraft {
        guard case .success(let draft) = OpenFoodFacts.parse(Data(skyrJSON.utf8), barcode: "9001234567890") else {
            throw CardError.noProduct
        }
        return draft
    }

    enum CardError: Error { case noProduct }

    // MARK: Nutri-Score

    @Test func theNutriScoreLetterIsReadWhenGiven() {
        #expect(OpenFoodFacts.nutriScore(Data(Self.skyrJSON.utf8)) == .a)
        let unknown = #"{"status":1,"product":{"nutriscore_grade":"unknown"}}"#
        #expect(OpenFoodFacts.nutriScore(Data(unknown.utf8)) == nil)
        let notApplicable = #"{"status":1,"product":{"nutriscore_grade":"not-applicable"}}"#
        #expect(OpenFoodFacts.nutriScore(Data(notApplicable.utf8)) == nil)
        #expect(OpenFoodFacts.nutriScore(Data(#"{"status":1,"product":{}}"#.utf8)) == nil)
        #expect(OpenFoodFacts.nutriScore(Data("nope".utf8)) == nil)
        #expect(NutriScore.grade(" C ") == .c)
        #expect(NutriScore.grade("E")?.letter == "E")
        #expect(NutriScore.grade("f") == nil)
        #expect(NutriScore.grade(nil) == nil)
        // The lookup asks for it.
        #expect(OpenFoodFacts.productURL(barcode: "9001234567890")?.absoluteString.contains("nutriscore_grade") == true)
    }

    @Test func theNutriScoreIsInformationNotAVerdict() {
        let about = NutriScore.about.lowercased()
        #expect(about.contains("information"))
        #expect(about.contains("not a rule"))
        for word in ["bad", "good food", "unhealthy", "avoid", "junk", "guilt"] {
            #expect(!about.contains(word), "\(word)")
        }
    }

    // MARK: A product

    @Test func aProductStartsWithOneServing() throws {
        let card = PhotoFoodCard.product(try Self.skyr(), nutriScore: .a)
        #expect(card.headline == "No AI needed – here's the data")
        #expect(card.sourceLine.contains("Open Food Facts (ODbL)"))
        #expect(!card.isLabel)
        #expect(!card.isOwn)
        #expect(card.serving?.amount == 150)
        let amount = card.defaultAmount(language: .english)
        #expect(amount.quantity == 1)
        #expect(amount.total == 150)
        #expect(amount.unitLabel == "serving (150 g)")
        #expect(abs(card.values(for: amount).energy - 94.5) < 0.01)
        #expect(card.per100Title == "Per 100 g")
        #expect(card.servingTitle(language: .english) == "Per serving (150 g)")
        #expect(card.servingTitle(language: .german) == "Per Portion (150 g)")
    }

    @Test func theTableHasTheMacrosSugarAndSalt() throws {
        let card = PhotoFoodCard.product(try Self.skyr())
        let rows = card.rows
        #expect(rows.map(\.title) == ["Energy", "Protein", "Carbs", "Fat", "Sugar", "Salt"])
        #expect(rows.map(\.unit) == ["kcal", "g", "g", "g", "g", "g"])
        let salt = try #require(rows.last)
        #expect(abs(salt.per100 - 0.13) < 0.0001)
        #expect(abs((salt.perServing ?? 0) - 0.195) < 0.0001)
        let energy = try #require(rows.first)
        #expect(energy.per100 == 63)
        #expect(abs((energy.perServing ?? 0) - 94.5) < 0.0001)
    }

    @Test func withoutSugarOrSaltTheirLinesGo() {
        let draft = FoodDraft(name: "Test oil", nutrients: NutrientValues([.energy: 884, .fat: 100]))
        let card = PhotoFoodCard.product(draft)
        #expect(card.rows.map(\.title) == ["Energy", "Protein", "Carbs", "Fat"])
        #expect(card.rows.allSatisfy { $0.perServing == nil })
        #expect(card.rows[1].per100 == 0)
        #expect(card.servingTitle(language: .english) == nil)
        // No serving: 100 g.
        let amount = card.defaultAmount(language: .english)
        #expect(amount.total == 100)
        #expect(amount.unitLabel == "g")
    }

    @Test func aWholeLargePackIsNotThePortion() {
        let draft = FoodDraft(name: "Test pasta", nutrients: NutrientValues([.energy: 350, .carbs: 70]),
                              servings: [Serving(en: "package (1 kg)", de: "Packung (1 kg)", amount: 1000)])
        let card = PhotoFoodCard.product(draft)
        #expect(card.serving == nil)
        #expect(card.defaultAmount(language: .english).total == 100)
    }

    @Test func aDrinkIsPer100Millilitres() {
        let draft = FoodDraft(name: "Test lemonade", unit: .milliliter, nutrients: NutrientValues([.energy: 33, .carbs: 8, .sugar: 8]),
                              servings: [Serving(en: "can (330 ml)", de: "Dose (330 ml)", amount: 330)])
        let card = PhotoFoodCard.product(draft)
        #expect(card.per100Title == "Per 100 ml")
        #expect(card.servingTitle(language: .english) == "Per can (330 ml)")
        #expect(card.defaultAmount(language: .english).total == 330)
        #expect(card.record().unit == .milliliter)
    }

    @Test func aServingLabelWithoutItsWeightGetsIt() {
        let draft = FoodDraft(name: "Test bar", nutrients: NutrientValues([.energy: 400]), servings: [Serving(en: "bar", amount: 40)])
        #expect(PhotoFoodCard.product(draft).servingTitle(language: .english) == "Per bar (40 g)")
    }

    // MARK: Saving

    @Test func aProductKeepsItsNamesUnlessOneIsTyped() throws {
        let card = PhotoFoodCard.product(try Self.skyr())
        #expect(card.name(typed: "", language: .english) == "Test Skyr Natur")
        let saved = try #require(card.draftToSave(name: "  "))
        #expect(saved.name == "Test Skyr Natur")
        #expect(saved.barcode == "9001234567890")
        #expect(saved.brand == "Testhof")
        let typed = try #require(card.draftToSave(name: "My skyr"))
        #expect(typed.name == "My skyr")
        #expect(typed.nameDE == "")
        #expect(card.name(typed: "My skyr", language: .german) == "My skyr")
        #expect(card.record(name: "My skyr").name == "My skyr")
        #expect(card.record().source == .barcode)
    }

    @Test func anOwnFoodIsLoggedAsItIs() {
        let ref = FoodRef.food(UUID(uuidString: "00000000-0000-0000-0000-00000000A001")!)
        let record = FoodRecord(ref: ref, name: "Test milk", nameDE: "Testmilch", unit: .milliliter, density: 1.03,
                                nutrients: NutrientValues([.energy: 64]), servings: [Serving(en: "glass", amount: 250)],
                                barcode: "4001234567890")
        let card = PhotoFoodCard.own(record)
        #expect(card.isOwn)
        #expect(card.source == .own(ref))
        #expect(card.draftToSave(name: "Anything") == nil)
        #expect(card.record().ref == ref)
        #expect(card.record().density == 1.03)
        #expect(card.name(typed: "", language: .german) == "Testmilch")
        #expect(card.sourceLine == "Your own food with this barcode.")
        #expect(card.defaultAmount(language: .english).total == 250)
    }

    // MARK: A label

    @Test func aLabelIsNamedByThePerson() throws {
        let reading = NutritionLabelText.Reading(per100: NutrientValues([.energy: 250, .fat: 9, .carbs: 31, .sugar: 12,
                                                                         .protein: 10, .sodium: 320]),
                                                 portion: 30, lines: [.energy, .fat, .carbs, .sugar, .protein, .sodium],
                                                 confidence: .high)
        let card = PhotoFoodCard.label(reading)
        #expect(card.isLabel)
        #expect(card.headline == "No AI needed – read from the label")
        #expect(card.sourceLine.hasPrefix("Read from the label"))
        #expect(card.draft.name == "")
        #expect(card.name(typed: "", language: .english) == NutritionLabelText.defaultName)
        let saved = try #require(card.draftToSave(name: "Test crackers"))
        #expect(saved.name == "Test crackers")
        #expect(saved.notes == NutritionLabelText.notes)
        #expect(saved.nutrients[.energy] == 250)
        #expect(card.record(name: "Test crackers").source == .custom)
        #expect(card.draftToSave(name: "")?.name == NutritionLabelText.defaultName)
        #expect(card.defaultAmount(language: .english).total == 30)
        #expect(card.rows.map(\.title).contains("Salt"))
    }

    @Test func aLabelsConfidenceIsSaid() {
        let values = NutrientValues([.energy: 100, .protein: 1, .carbs: 1, .fat: 1])
        let low = PhotoFoodCard.label(NutritionLabelText.Reading(per100: values, confidence: .low, warnings: ["Check the fat."]))
        #expect(low.sourceLine.contains("doesn't fit"))
        #expect(low.warnings == ["Check the fat."])
        let high = PhotoFoodCard.label(NutritionLabelText.Reading(per100: values, confidence: .high))
        #expect(high.sourceLine == "Read from the label on your photo. Check the values against the package.")
    }

    @Test func saltFromSodium() {
        #expect(abs(PhotoFoodCard.salt(fromSodium: 400) - 1) < 0.0001)
        #expect(abs(PhotoFoodCard.salt(fromSodium: NutrientValues.sodium(fromSalt: 0.8)) - 0.8) < 0.0001)
    }

    // MARK: The demo screens

    @Test func theDemoScreensHaveTheirData() throws {
        #expect(PhotoLogDemo(screen: "photo-camera") == .camera)
        #expect(PhotoLogDemo(screen: "photo-review") == .review)
        #expect(PhotoLogDemo(screen: "photo") == nil)
        #expect(PhotoLogDemo.allCases.map(\.rawValue)
                == ["photo-camera", "photo-code", "photo-label", "photo-review", "photo-link", "photo-unknown"])
        // The made-up code is a valid GTIN in the range no real product uses.
        #expect(BarcodeScan.isGTIN(PhotoLogDemo.productCode))
        #expect(PhotoLogDemo.productCode.hasPrefix("2"))
        let product = PhotoLogDemo.product
        #expect(product.nutriScore == .b)
        #expect(product.defaultAmount(language: .english).total == 200)
        #expect(product.per100Title == "Per 100 ml")
        // The canned label is read by the real reader, not the fallback.
        let reading = try #require(NutritionLabelText.read(PhotoLogDemo.labelText))
        #expect(reading.per100.energy == 441)
        #expect(reading.portion == 30)
        #expect(PhotoLogDemo.labelReading == reading)
        let card = PhotoFoodCard.label(reading)
        #expect(card.keepsBarcodeLine == nil)
        #expect(PhotoFoodCard.label(reading, barcode: PhotoLogDemo.productCode).keepsBarcodeLine
                == "Adding saves it with the barcode 2000000000015, so the next scan finds it at once.")
        #expect(product.keepsBarcodeLine == nil)
        #expect(card.defaultAmount(language: .english).total == 30)
        #expect(abs((card.rows.last?.per100 ?? 0) - 1.4) < 0.01)
    }
}
