import Foundation
import Testing
@testable import NinaCore

// Drinks in a meals & recipes file (`RecipeItemDraft.liquidChecked`): the rule the import used in
// the app, moved to Core unchanged. Each case reads a row like the import does (parse, check,
// stored amount) and pins what is saved, and whether the food library was asked. Made-up values.

@Suite("Recipe import: drinks stay in ml")
struct RecipeLiquidTests {
    static let orangeJuice = FoodRecord(ref: FoodRef("catalog:oj"), name: "Orange juice", nameDE: "Orangensaft",
                                        category: .beverages, unit: .milliliter, nutrients: NutrientValues([.energy: 45]))

    /// One ingredient row of a meals & recipes file, read and checked as the import does it.
    /// `stored`: the base unit of the recipe's stored ingredient of the same name.
    /// `library`: what the food library's best match returns. `asked`: the names it was asked for.
    func imported(_ cells: String, stored: BaseUnit? = nil,
                  library: FoodRecord? = nil) throws -> (amount: AmountText, item: RecipeItemDraft, asked: [String]) {
        let file = "recipe,ingredient,amount,unit,grams,kcal\nDrinks,\(cells)"
        let item = try #require(RecipeCSV.parse(file).rows.first?.draft.items.first)
        var asked: [String] = []
        let checked = item.liquidChecked(storedUnit: stored) { (name: String) -> FoodRecord? in
            asked.append(name)
            return library
        }
        return (checked.storedAmount(), checked, asked)
    }

    @Test func liquidUnitsBecomeMillilitres() throws {
        // cl and dl without grams: converted.
        let vodka = try imported("Vodka,4,cl,,90")
        #expect(vodka.amount == AmountText(quantity: 40, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter))
        #expect(vodka.asked.isEmpty)
        let soup = try imported("Soup,2,DL,,80")
        #expect(soup.amount == AmountText(quantity: 200, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter))
        // With grams the file's amount stays, in ml.
        let measured = try imported("Vodka,4,cl,38,90")
        #expect(measured.amount == AmountText(quantity: 38, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter))
        // Spellings the reader doesn't know. "litre" counts as a plain unit; "litres" and
        // "millilitres" stay the row's label (as `storedAmount` keeps any word it doesn't know).
        let litre = try imported("Apple juice,0.5,Litre,,210")
        #expect(litre.amount == AmountText(quantity: 500, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter))
        let litres = try imported("Apple juice,1,litres,,420")
        #expect(litres.amount == AmountText(quantity: 1, unitLabel: "litres", unitAmount: 1000, baseUnit: .milliliter))
        let water = try imported("Water,300,millilitres,,0")
        #expect(water.amount == AmountText(quantity: 300, unitLabel: "millilitres", unitAmount: 1, baseUnit: .milliliter))
        #expect([litre, litres, water].allSatisfy { $0.asked.isEmpty })
    }

    @Test func unitsTheReaderKnowsStayAsTheyAre() throws {
        // ml, l and liter are ml already when read; the check leaves them alone.
        let milk = try imported("Milk,250,ml,,118", library: Self.orangeJuice)
        #expect(milk.amount == AmountText(quantity: 250, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter))
        let bottle = try imported("Water,1.5,l,,0")
        #expect(bottle.amount == AmountText(quantity: 1500, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter))
        #expect(milk.asked.isEmpty && bottle.asked.isEmpty)
        // A draft that is ml already, or servings, is returned as it is.
        let serving = RecipeItemDraft(name: "Orange juice", quantity: 1, unitLabel: "cl", amount: 0, unit: .serving)
        let servingChecked = serving.liquidChecked(storedUnit: nil) { (_: String) -> FoodRecord? in Self.orangeJuice }
        #expect(servingChecked == serving)
        let ml = RecipeItemDraft(name: "Orange juice", quantity: 1, unitLabel: "glass", amount: 250, unit: .milliliter)
        let mlChecked = ml.liquidChecked(storedUnit: .gram) { (_: String) -> FoodRecord? in nil }
        #expect(mlChecked == ml)
    }

    @Test func aPortionWordFollowsTheStoredIngredient() throws {
        let asDrink = try imported("Orange juice,1,glass,250,110", stored: .milliliter)
        #expect(asDrink.amount == AmountText(quantity: 1, unitLabel: "glass", unitAmount: 250, baseUnit: .milliliter))
        // The stored ingredient decides alone: in grams it stays grams, and the library isn't asked.
        let asFood = try imported("Orange juice,1,glass,250,110", stored: .gram, library: Self.orangeJuice)
        #expect(asFood.amount == AmountText(quantity: 1, unitLabel: "glass", unitAmount: 250, baseUnit: .gram))
        #expect(asDrink.asked.isEmpty && asFood.asked.isEmpty)
    }

    @Test func aPortionWordFollowsALibraryDrinkOfThatName() throws {
        let english = try imported("Orange juice,2,glasses,500,220", library: Self.orangeJuice)
        #expect(english.amount == AmountText(quantity: 2, unitLabel: "glasses", unitAmount: 250, baseUnit: .milliliter))
        #expect(english.asked == ["Orange juice"])
        let german = try imported("Orangensaft,1,Glas,250,110", library: Self.orangeJuice)
        #expect(german.item.unit == .milliliter)
        let spelled = try imported("ORANGE-JUICE,1,glass,250,110", library: Self.orangeJuice)
        #expect(spelled.item.unit == .milliliter)

        // Only a drink of exactly that name counts.
        let other = try imported("Orange juice fresh,1,glass,250,110", library: Self.orangeJuice)
        #expect(other.amount == AmountText(quantity: 1, unitLabel: "glass", unitAmount: 250, baseUnit: .gram))
        #expect(other.asked == ["Orange juice fresh"])
        var solid = Self.orangeJuice
        solid.unit = .gram
        #expect(try imported("Orange juice,1,glass,250,110", library: solid).item.unit == .gram)
        #expect(try imported("Orange juice,1,glass,250,110").item.unit == .gram)
        var unnamed = Self.orangeJuice
        unnamed.name = ""
        unnamed.nameDE = ""
        #expect(try imported("Orange juice,1,glass,250,110", library: unnamed).item.unit == .gram)
    }

    @Test func gramWordsAndMissingAmountsNeverAskTheLibrary() throws {
        // Grams, servings or no unit with an amount: never a drink's portion.
        let grams = try imported("Orange juice,250,g,,110", library: Self.orangeJuice)
        #expect(grams.amount == AmountText(quantity: 250, unitLabel: "g", unitAmount: 1, baseUnit: .gram))
        for unit in ["", "Gramm", "kg", "serving", "Portions"] {
            let row = try imported("Orange juice,1,\(unit),250,110", stored: .milliliter, library: Self.orangeJuice)
            #expect(row.item.unit == .gram, "unit \(unit)")
            #expect(row.asked.isEmpty, "unit \(unit)")
        }
        // A portion word without an amount stays a serving count.
        let glass = try imported("Orange juice,1,glass,,110", stored: .milliliter, library: Self.orangeJuice)
        #expect(glass.amount == AmountText(quantity: 1, unitLabel: "glass", unitAmount: 0, baseUnit: .serving))
        #expect(glass.asked.isEmpty)
    }
}
