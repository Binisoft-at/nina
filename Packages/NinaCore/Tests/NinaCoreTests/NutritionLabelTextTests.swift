import Foundation
import Testing
@testable import NinaCore

/// Round 10: nutrition tables read from on-device text recognition – EU tables in German, English
/// and several languages at once, a per-portion column (before or after the 100 g one), %RI, kJ
/// with a thousands point, text recognition's slips (O for 0, B for ß, labels and values on
/// separate lines), boxes put back into rows, a US panel, and what must not count. Products and
/// values are made up.
@Suite("Nutrition label text")
struct NutritionLabelTextTests {
    func read(_ text: String) throws -> NutritionLabelText.Reading {
        try #require(NutritionLabelText.read(text))
    }

    /// The same nutrients known, each within 0.001 (salt → sodium is ÷ 2.5 × 1000).
    func matches(_ values: NutrientValues, _ expected: [Nutrient: Double]) -> Bool {
        Set(values.known) == Set(expected.keys) && expected.allSatisfy { near(values[$0.key], $0.value, 0.001) }
    }

    func near(_ value: Double?, _ expected: Double, _ tolerance: Double = 0.01) -> Bool {
        guard let value else { return false }
        return abs(value - expected) <= tolerance
    }

    // MARK: EU tables

    @Test func aYogurtWithAPortionColumnAndRI() throws {
        let label = try read("""
        Durchschnittliche Nährwerte pro 100 g pro Becher (150 g) %RI*
        Energie 285 kJ / 68 kcal 428 kJ / 102 kcal 5 %
        Fett 1,5 g 2,3 g 3 %
        davon gesättigte Fettsäuren 1,0 g 1,5 g 8 %
        Kohlenhydrate 4,0 g 6,0 g 2 %
        davon Zucker 4,0 g 6,0 g 7 %
        Eiweiß 9,5 g 14 g 28 %
        Salz 0,10 g 0,15 g 3 %
        *Referenzmenge für einen durchschnittlichen Erwachsenen (8 400 kJ/2 000 kcal)
        """)
        #expect(matches(label.per100, [.energy: 68, .fat: 1.5, .saturatedFat: 1, .carbs: 4, .sugar: 4, .protein: 9.5,
                                                .sodium: 40]))
        #expect(label.unit == .gram)
        #expect(label.portion == 150)
        #expect(label.portionName == NutritionLabelText.PortionName(en: "cup", de: "Becher"))
        #expect(label.lines == [.energy, .fat, .saturatedFat, .carbs, .sugar, .protein, .sodium])
        #expect(label.missing == [.fiber])
        #expect(label.confidence == .high)
        #expect(label.warnings.isEmpty)
        #expect(!label.fromServing)
    }

    @Test func aBilingualMuesliWithAThousandsPoint() throws {
        let label = try read("""
        Nährwerte / Nutrition information
        pro 100 g / per 100 g | pro Portion 45 g / per serving 45 g
        Brennwert / Energy 1.598 kJ / 380 kcal 719 kJ / 171 kcal
        Fett / Fat 8,0 g 3,6 g
        davon gesättigte Fettsäuren / of which saturates 1,4 g 0,6 g
        Kohlenhydrate / Carbohydrate 60 g 27 g
        davon Zucker / of which sugars 14 g 6,3 g
        Ballaststoffe / Fibre 9,0 g 4,1 g
        Eiweiß / Protein 11 g 5,0 g
        Salz / Salt 0,05 g 0,02 g
        """)
        #expect(matches(label.per100, [.energy: 380, .fat: 8, .saturatedFat: 1.4, .carbs: 60, .sugar: 14, .fiber: 9,
                                                .protein: 11, .sodium: 20]))
        #expect(label.portion == 45)
        #expect(label.portionName == .portion)
        #expect(label.missing.isEmpty)
        #expect(label.confidence == .high)
    }

    @Test func aDrinkPer100Millilitres() throws {
        let label = try read("""
        Nährwerte je 100 ml
        Energie 180 kJ (42 kcal)
        Fett 0 g
        davon gesättigte Fettsäuren 0 g
        Kohlenhydrate 10,6 g
        davon Zucker 10,6 g
        Eiweiß 0 g
        Salz 0 g
        """)
        #expect(label.unit == .milliliter)
        #expect(label.per100.energy == 42)
        #expect(label.per100[.sugar] == 10.6)
        #expect(label.per100[.sodium] == 0)
        #expect(label.portion == nil)
        #expect(label.confidence == .high)
        #expect(label.draft(name: "Lemonade").unit == .milliliter)
    }

    @Test func manyLanguagesInOneRow() throws {
        let label = try read("""
        Nährwerte / Nutrition / Valeurs nutritionnelles / Valori nutrizionali pro / per / pour / per 100 g
        Energie / Energy / Énergie / Energia 2252 kJ / 539 kcal
        Fett / Fat / Matières grasses / Grassi 30,9 g
        davon gesättigte Fettsäuren / of which saturates / dont acides gras saturés / di cui acidi grassi saturi 10,6 g
        Kohlenhydrate / Carbohydrate / Glucides / Carboidrati 57,5 g
        davon Zucker / of which sugars / dont sucres / di cui zuccheri 56,3 g
        Eiweiß / Protein / Protéines / Proteine 6,3 g
        Salz / Salt / Sel / Sale 0,107 g
        """)
        #expect(label.per100[.fat] == 30.9)
        #expect(label.per100[.saturatedFat] == 10.6)
        #expect(label.per100[.carbs] == 57.5)
        #expect(label.per100[.sugar] == 56.3)
        #expect(label.per100[.protein] == 6.3)
        #expect(near(label.per100[.sodium], 42.8))
        #expect(label.per100.energy == 539)
        #expect(label.confidence == .high)
    }

    @Test func unsaturatedFatsAndTheLinesNinaSkips() throws {
        let label = try read("""
        Nährwerte pro 100 g
        Energie 3404 kJ / 828 kcal
        Fett 92 g
        davon gesättigte Fettsäuren 12 g
        einfach ungesättigte Fettsäuren 62 g
        mehrfach ungesättigte Fettsäuren 18 g
        Kohlenhydrate 0 g
        davon Zucker 0 g
        davon Stärke 0 g
        davon mehrwertige Alkohole 0 g
        Eiweiß 0 g
        Salz 0 g
        """)
        #expect(label.per100[.monoFat] == 62)
        #expect(label.per100[.polyFat] == 18)
        #expect(label.per100[.saturatedFat] == 12)
        #expect(label.per100[.fat] == 92)
        #expect(label.per100[.carbs] == 0)
        #expect(label.lines.contains(.monoFat))
        #expect(label.warnings.isEmpty)
    }

    // MARK: Columns

    @Test func thePortionColumnFirstFromBoxes() throws {
        func row(_ y: Double, _ cells: [String]) -> [NutritionLabelText.TextBox] {
            cells.enumerated().map { index, text in
                NutritionLabelText.TextBox(text: text, x: [0.05, 0.45, 0.75][index], y: y + Double(index) * 0.004,
                                           width: 0.2, height: 0.04)
            }
        }
        let boxes = row(0.10, ["Nährwerte", "pro Portion (30 g)", "pro 100 g"])
            + row(0.16, ["Energie", "452 kJ / 108 kcal", "1506 kJ / 360 kcal"])
            + row(0.22, ["Fett", "1,2 g", "4,0 g"])
            + row(0.28, ["Kohlenhydrate", "20 g", "67 g"])
            + row(0.34, ["davon Zucker", "0,9 g", "3,0 g"])
            + row(0.40, ["Ballaststoffe", "2,4 g", "8,0 g"])
            + row(0.46, ["Eiweiß", "3,6 g", "12 g"])
            + row(0.52, ["Salz", "0,30 g", "1,0 g"])
        let rows = NutritionLabelText.rows(boxes.shuffled())
        #expect(rows.count == 8)
        #expect(rows[1] == "Energie  452 kJ / 108 kcal  1506 kJ / 360 kcal")
        let label = try #require(NutritionLabelText.read(boxes: boxes))
        #expect(matches(label.per100, [.energy: 360, .fat: 4, .carbs: 67, .sugar: 3, .fiber: 8, .protein: 12, .sodium: 400]))
        #expect(label.portion == 30)
        #expect(label.confidence == .high)
    }

    @Test func boxesFromVisionAreTurnedUpright() {
        let box = NutritionLabelText.TextBox.fromBottomLeft(text: "Fett", x: 0.1, y: 0.7, width: 0.2, height: 0.05)
        #expect(near(box.y, 0.25))
        let rows = NutritionLabelText.rows([
            .fromBottomLeft(text: "3,2 g", x: 0.6, y: 0.70, width: 0.1, height: 0.05),
            .fromBottomLeft(text: "Fett", x: 0.1, y: 0.705, width: 0.2, height: 0.05),
            .fromBottomLeft(text: "Energie", x: 0.1, y: 0.80, width: 0.2, height: 0.05),
            .fromBottomLeft(text: " ", x: 0.1, y: 0.5, width: 0.2, height: 0.05),
        ])
        #expect(rows == ["Energie", "Fett  3,2 g"])
    }

    @Test func aPortionNamedBeforeItsSize() throws {
        let label = try read("""
        Typical values per 100g per 40 g bar
        Energy 1850 kJ / 442 kcal 740 kJ / 177 kcal
        Fat 20 g 8,0 g
        of which saturates 9,0 g 3,6 g
        Carbohydrate 52 g 21 g
        of which sugars 30 g 12 g
        Protein 10 g 4,0 g
        Salt 0,4 g 0,16 g
        """)
        #expect(label.per100.energy == 442)
        #expect(label.portion == 40)
        #expect(label.portionName == NutritionLabelText.PortionName(en: "bar", de: "Riegel"))
        #expect(label.serving == Serving(en: "bar (40 g)", de: "Riegel (40 g)", amount: 40))
    }

    // MARK: Text recognition's slips

    @Test func noisyText() throws {
        let label = try read("""
        NÄHRWERTE pro 1OO g
        Energie 1046kJ/250kcal
        Fett 9,0g
        davon gesattigte Fettsauren 5,2g
        Kohlenhydrate 31 g
        davon Zucker 2O,5 g
        EiweiB 10 g
        Salz O,8 g
        """)
        #expect(matches(label.per100, [.energy: 250, .fat: 9, .saturatedFat: 5.2, .carbs: 31, .sugar: 20.5, .protein: 10,
                                                .sodium: 320]))
        #expect(label.confidence == .high)
        // An "ß" read as "8" stays part of the word.
        let eight = try read("Nährwerte pro 100 g\nEnergie 1046 kJ / 250 kcal\nFett 9 g\nKohlenhydrate 31 g\nEiwei8 10 g")
        #expect(eight.per100[.protein] == 10)
    }

    @Test func labelsAndValuesOnSeparateLines() throws {
        let label = try read("""
        Nährwerte pro 100 g
        Energie
        1046 kJ
        250 kcal
        Fett
        9 g
        Kohlenhydrate
        31 g
        Eiweiß
        10 g
        """)
        #expect(matches(label.per100, [.energy: 250, .fat: 9, .carbs: 31, .protein: 10]))
        #expect(label.confidence == .medium)
        #expect(label.missing == [.saturatedFat, .sugar, .fiber, .sodium])
    }

    @Test func energyWrittenInOtherWays() throws {
        let base = "\nFett 9 g\nKohlenhydrate 31 g\nEiweiß 10 g"
        #expect(try read("pro 100 g\nEnergie (kJ/kcal) 1046/250" + base).per100.energy == 250)
        #expect(try read("pro 100 g\nEnergie kcal 250" + base).per100.energy == 250)
        #expect(try read("pro 100 g\nBrennwert 1046 kJ (250 kcal)" + base).per100.energy == 250)
        // Two numbers without units, about 4.2 apart: kJ, then kcal.
        #expect(try read("pro 100 g\nEnergie 1046 250" + base).per100.energy == 250)
        // Only kJ: kcal worked out.
        #expect(near(try read("pro 100 g\nEnergie 1046 kJ" + base).per100.energy, 250, 0.1))
        // A thousands space.
        #expect(try read("pro 100 g\nEnergie 1 046 kJ / 250 kcal" + base).per100.energy == 250)
        // Salt under a limit.
        #expect(near(try read("pro 100 g\nEnergie 1046 kJ / 250 kcal" + base + "\nSalz <0,01 g").per100[.sodium], 4))
        // Sodium instead of salt.
        #expect(near(try read("pro 100 g\nEnergie 250 kcal" + base + "\nNatrium 0,4 g").per100[.sodium], 400))
    }

    @Test func numbers() {
        #expect(NutritionLabelText.value("3,2", unit: .gram) == 3.2)
        #expect(NutritionLabelText.value("0.5", unit: .gram) == 0.5)
        #expect(NutritionLabelText.value("1.046", unit: .kilojoule) == 1046)
        #expect(NutritionLabelText.value("1.046", unit: .gram) == 1.046)
        #expect(NutritionLabelText.value("1.046,5", unit: .kilojoule) == 1046.5)
        #expect(NutritionLabelText.value("1,046.5", unit: .kilojoule) == 1046.5)
        #expect(NutritionLabelText.value("12", unit: nil) == 12)
        let tokens = NutritionLabelText.tokens("Salz O,8 g (1OO g)")
        #expect(tokens.map(\.text) == ["salz", "0,8", "g", "(", "100", "g", ")"])
        // A litre stays a litre.
        #expect(NutritionLabelText.tokens("1,5l").map(\.text) == ["1,5", "l"])
    }

    @Test func unitsTheTextRecognitionDropped() throws {
        let label = try read("""
        Nährwerte pro 100 g
        Energie 1046 kJ / 250 kcal
        Fett 9,0
        davon gesättigte Fettsäuren 5,2
        Kohlenhydrate 31
        davon Zucker 2,0
        Eiweiss 10
        Salz 0,8
        """)
        #expect(matches(label.per100, [.energy: 250, .fat: 9, .saturatedFat: 5.2, .carbs: 31, .sugar: 2, .protein: 10, .sodium: 320]))
    }

    @Test func thePortionColumnFirstInText() throws {
        let label = try read("""
        Nährwerte pro Portion (30 g) pro 100 g
        Energie 452 kJ / 108 kcal 1506 kJ / 360 kcal
        Fett 1,2 g 4,0 g
        Kohlenhydrate 20 g 67 g
        davon Zucker 0,9 g 3,0 g
        Eiweiß 3,6 g 12 g
        Salz 0,30 g 1,0 g
        """)
        #expect(matches(label.per100, [.energy: 360, .fat: 4, .carbs: 67, .sugar: 3, .protein: 12, .sodium: 400]))
        #expect(label.portion == 30)
    }

    @Test func aUKTableWithReferenceIntakes() throws {
        let label = try read("""
        NUTRITION
        Typical values  100g contains  Each slice (36g) contains  % RI*  RI* for an average adult
        Energy  985kJ  355kJ  4%  8400kJ
                233kcal  84kcal  2000kcal
        Fat  1.9g  0.7g  1%  70g
        of which saturates  0.4g  0.1g  1%  20g
        Carbohydrate  43.6g  15.7g
        of which sugars  3.8g  1.4g  2%  90g
        Fibre  2.8g  1.0g
        Protein  8.9g  3.2g
        Salt  0.98g  0.35g  6%  6g
        """)
        #expect(matches(label.per100, [.energy: 233, .fat: 1.9, .saturatedFat: 0.4, .carbs: 43.6, .sugar: 3.8, .fiber: 2.8,
                                       .protein: 8.9, .sodium: 392]))
        #expect(label.portion == 36)
        #expect(label.portionName == NutritionLabelText.PortionName(en: "slice", de: "Scheibe"))
    }

    // MARK: The linear format, wrapped labels, what comes before the table

    @Test func theLinearFormatOfSmallPacks() throws {
        // A small pack prints the declaration as running text, wrapped onto a second line.
        let german = try read("""
        Durchschnittliche Nährwerte pro 100 g: Brennwert 1046 kJ / 250 kcal; Fett 9 g, davon gesättigte
        Fettsäuren 5,2 g; Kohlenhydrate 31 g, davon Zucker 2 g; Eiweiß 10 g; Salz 0,8 g.
        """)
        #expect(matches(german.per100, [.energy: 250, .fat: 9, .saturatedFat: 5.2, .carbs: 31, .sugar: 2, .protein: 10,
                                        .sodium: 320]))
        #expect(!german.fromServing)
        #expect(german.confidence == .high)
        let english = try read("Nutrition information per 100g: Energy 1046kJ/250kcal, Fat 9g, of which saturates 5.2g, "
                               + "Carbohydrate 31g, of which sugars 2g, Protein 10g, Salt 0.8g")
        #expect(matches(english.per100, [.energy: 250, .fat: 9, .saturatedFat: 5.2, .carbs: 31, .sugar: 2, .protein: 10,
                                         .sodium: 320]))
        // A decimal comma, a table's row and an ingredient list are never cut.
        #expect(NutritionLabelText.linearParts("Fett 1,5 g 2,3 g 3 %") == ["Fett 1,5 g 2,3 g 3 %"])
        #expect(NutritionLabelText.linearParts("Brennwert / Energy 1.598 kJ / 380 kcal 719 kJ / 171 kcal").count == 1)
        #expect(NutritionLabelText.linearParts("Zutaten: Weizenmehl, Zucker, Eiweiß 2 g, Fett 3 g, 250 kcal").count == 1)
        #expect(NutritionLabelText.linearParts("Fett 9 g, davon gesättigte Fettsäuren 5,2 g")
                == ["Fett 9 g", "davon gesättigte Fettsäuren 5,2 g"])
    }

    @Test func aLabelThatRanOntoTheNextLine() throws {
        let label = try read("""
        Nährwerte pro 100 g
        Energie 1046 kJ / 250 kcal
        Fett 9 g
        davon gesättigte
        Fettsäuren 5,2 g
        Kohlenhydrate 31 g
        Eiweiß 10 g
        """)
        #expect(label.per100[.saturatedFat] == 5.2)
        #expect(label.per100[.fat] == 9)
    }

    @Test func anIngredientListAboveTheTable() throws {
        // The list's second line names protein and fat – the table below has the values.
        let label = try read("""
        Zutaten: Weizenmehl, Zucker, Palmfett, Salz,
        Magermilchpulver, Eiweiß 2 g, Fett 3 g
        Nährwerte pro 100 g
        Energie 1600 kJ / 380 kcal
        Fett 8 g
        Kohlenhydrate 60 g
        davon Zucker 14 g
        Eiweiß 11 g
        """)
        #expect(matches(label.per100, [.energy: 380, .fat: 8, .carbs: 60, .sugar: 14, .protein: 11]))
        #expect(label.warnings.isEmpty)
        // A note below the table that names "Nährwerte" isn't its heading.
        let footnote = try read("""
        Energie 1046 kJ / 250 kcal
        Fett 9 g
        Kohlenhydrate 31 g
        Eiweiß 10 g
        Nährwerte können schwanken
        """)
        #expect(footnote.per100.energy == 250)
    }

    @Test func aTableWithOnlyAPortionColumn() throws {
        // One value per row under "pro Portion (30 g)": per 100 g is worked out, and said.
        let label = try read("""
        Nährwerte pro Portion (30 g)
        Energie 452 kJ / 108 kcal
        Fett 1,2 g
        Kohlenhydrate 20 g
        Eiweiß 3,6 g
        Salz 0,3 g
        """)
        #expect(label.fromServing)
        #expect(label.portion == 30)
        #expect(near(label.per100.energy, 360))
        #expect(near(label.per100[.fat], 4))
        #expect(near(label.per100[.carbs], 66.667))
        #expect(near(label.per100[.protein], 12))
        #expect(near(label.per100[.sodium], 400))
        #expect(label.confidence == .medium)
        // Two values per row: the 100 g heading was missed, not printed – per 100 g is assumed.
        let missed = try read("""
        Nährwerte pro Portion (30 g)
        Energie 1506 kJ / 360 kcal 452 kJ / 108 kcal
        Fett 4,0 g 1,2 g
        Kohlenhydrate 67 g 20 g
        Eiweiß 12 g 3,6 g
        """)
        #expect(!missed.fromServing)
        #expect(missed.per100.energy == 360)
        #expect(missed.confidence == .medium)
    }

    // MARK: A US panel

    @Test func aNutritionFactsPanel() throws {
        let label = try read("""
        Nutrition Facts
        8 servings per container
        Serving size 2/3 cup (55g)
        Amount per serving
        Calories 230
        % Daily Value*
        Total Fat 8g 10%
        Saturated Fat 1g 5%
        Trans Fat 0g
        Cholesterol 0mg 0%
        Sodium 160mg 7%
        Total Carbohydrate 37g 13%
        Dietary Fiber 4g 14%
        Total Sugars 12g
        Includes 10g Added Sugars 20%
        Protein 3g
        """)
        #expect(label.fromServing)
        #expect(label.portion == 55)
        let factor = 100.0 / 55
        #expect(near(label.per100.energy, 230 * factor))
        #expect(near(label.per100[.fat], 8 * factor))
        #expect(near(label.per100[.saturatedFat], 1 * factor))
        #expect(label.per100[.transFat] == 0)
        #expect(label.per100[.cholesterol] == 0)
        #expect(near(label.per100[.sodium], 160 * factor))
        #expect(near(label.per100[.carbs], 37 * factor))
        #expect(near(label.per100[.fiber], 4 * factor))
        #expect(near(label.per100[.sugar], 12 * factor))
        #expect(near(label.per100[.protein], 3 * factor))
        #expect(label.confidence == .high)
        // Without a serving size in grams, per 100 g can't be worked out.
        #expect(NutritionLabelText.read("Nutrition Facts\nServing size 1 cup\nCalories 230\nTotal Fat 8g\nTotal Carbohydrate 37g\nProtein 3g") == nil)
    }

    // MARK: Checks and limits

    @Test func valuesThatDontFitAreWarnings() throws {
        let macros = try read("pro 100 g\nEnergie 500 kcal\nFett 3 g\nKohlenhydrate 10 g\nEiweiß 5 g")
        #expect(macros.confidence == .low)
        #expect(macros.warnings == ["The calories don't fit the fat, carbohydrate and protein – check the values."])
        let sugar = try read("pro 100 g\nEnergie 250 kcal\nFett 9 g\nKohlenhydrate 31 g\ndavon Zucker 40 g\nEiweiß 10 g")
        #expect(sugar.warnings.contains("Sugar is more than the carbohydrate – check both."))
        let joules = try read("pro 100 g\nEnergie 2046 kJ / 250 kcal\nFett 9 g\nKohlenhydrate 31 g\nEiweiß 10 g")
        #expect(joules.per100.energy == 250)
        #expect(joules.warnings == ["kJ and kcal don't match – check the energy."])
        // A comma lost: 320 g of fat in 100 g is left out, and said.
        let comma = try read("pro 100 g\nEnergie 250 kcal\nFett 320 g\nKohlenhydrate 31 g\nEiweiß 10 g\nSalz 0,8 g")
        #expect(comma.per100[.fat] == nil)
        #expect(comma.warnings.contains("Fat was left out – more than 100 g in 100 g can't be right."))
        #expect(comma.missing.contains(.fat))
    }

    @Test func per100AssumedWhenItWasntRead() throws {
        let label = try read("Energie 1046 kJ / 250 kcal\nFett 9 g\nKohlenhydrate 31 g\ndavon Zucker 2 g\nBallaststoffe 4 g\nEiweiß 10 g\nSalz 0,8 g")
        #expect(label.per100.energy == 250)
        #expect(label.confidence == .medium)
    }

    @Test func notALabel() {
        // Too little: energy and two lines.
        #expect(NutritionLabelText.read("pro 100 g\nEnergie 250 kcal\nFett 9 g\nEiweiß 10 g") == nil)
        // No energy.
        #expect(NutritionLabelText.read("Fett 9 g\nKohlenhydrate 31 g\nEiweiß 10 g\nSalz 1 g") == nil)
        // A menu, an ingredient list, nothing.
        #expect(NutritionLabelText.read("Pizza Margherita 9,50\nSalat 4,90\nEspresso 2,80") == nil)
        #expect(NutritionLabelText.read("Zutaten: Weizenmehl, Zucker 20 %, Palmfett, Salz, Eiweiß 2 g, Fett 3 g, 250 kcal") == nil)
        #expect(NutritionLabelText.read("") == nil)
        // An ingredient list next to a table doesn't count as a line.
        let table = NutritionLabelText.read("""
        Zutaten: Haferflocken 60 %, Zucker, Palmfett 3 g, Salz
        Nährwerte pro 100 g
        Energie 1600 kJ / 380 kcal
        Fett 8 g
        Kohlenhydrate 60 g
        davon Zucker 14 g
        Eiweiß 11 g
        """)
        #expect(table?.per100[.fat] == 8)
        #expect(table?.per100[.sugar] == 14)
        // An energy level far past 900 kcal can't be per 100 g.
        #expect(NutritionLabelText.read("pro 100 g\nEnergie 2500 kcal\nFett 9 g\nKohlenhydrate 31 g\nEiweiß 10 g") == nil)
    }

    // MARK: The food

    @Test func theDraftToCheck() throws {
        let label = try read("""
        Durchschnittliche Nährwerte pro 100 g pro Becher (150 g)
        Energie 285 kJ / 68 kcal 428 kJ / 102 kcal
        Fett 1,5 g 2,3 g
        Kohlenhydrate 4,0 g 6,0 g
        Eiweiß 9,5 g 14 g
        Salz 0,10 g 0,15 g
        """)
        let draft = label.draft(name: "  Skyr  ", brand: "Made-up Dairy", barcode: "900-1234-567896²")
        #expect(draft.name == "Skyr")
        #expect(draft.brand == "Made-up Dairy")
        #expect(draft.barcode == "9001234567896")
        #expect(draft.unit == .gram)
        #expect(draft.nutrients == label.per100)
        #expect(draft.servings == [Serving(en: "cup (150 g)", de: "Becher (150 g)", amount: 150)])
        #expect(draft.notes == NutritionLabelText.notes)
        #expect(label.draft(name: " ").name == NutritionLabelText.defaultName)
    }
}
