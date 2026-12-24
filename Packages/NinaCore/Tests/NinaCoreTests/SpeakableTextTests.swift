import Foundation
import Testing
@testable import NinaCore

/// Round 10: captions as a voice reads them – numbers without grouping and with the language's
/// decimal mark, units and signs as words, spoken times, no symbols or emoji.
@Suite("Speakable text")
struct SpeakableTextTests {
    func en(_ text: String) -> String { SpeakableText.speech(text, language: .english) }
    func de(_ text: String) -> String { SpeakableText.speech(text, language: .german) }

    @Test func numbersLoseTheirGrouping() {
        #expect(en("That's 2,140 kcal.") == "That's 2140 calories.")
        #expect(de("Das sind 2.140 kcal.") == "Das sind 2140 Kalorien.")
        #expect(en("1,234,567 steps") == "1234567 steps")
        #expect(de("1.234.567 Schritte") == "1234567 Schritte")
        #expect(en("2\u{202F}140 kcal") == "2140 calories")
        // Decimals stay decimals, with the language's mark.
        #expect(de("1,5 l Milch") == "1,5 Liter Milch")
        #expect(de("1.5 l Milch") == "1,5 Liter Milch")
        #expect(en("3,5 g fat") == "3.5 grams fat")
        #expect(en("0.5 l water") == "0.5 liters water")
        #expect(de("Joghurt 3,5 %") == "Joghurt 3,5 Prozent")
    }

    @Test func unitsBecomeWords() {
        #expect(en("1 kcal") == "1 calorie")
        #expect(en("200 g") == "200 grams")
        #expect(en("200g") == "200 grams")
        #expect(en("1 g") == "1 gram")
        #expect(en("2 kg") == "2 kilos")
        #expect(en("250 ml") == "250 milliliters")
        #expect(en("5 mg") == "5 milligrams")
        #expect(en("10 min") == "10 minutes")
        #expect(de("60 g Eiweiß") == "60 Gramm Eiweiß")
        #expect(de("10 dag Schinken") == "10 Dekagramm Schinken")
        #expect(de("2 EL Öl") == "2 Esslöffel Öl")
        #expect(de("820 kcal") == "820 Kalorien")
        // One is singular in both languages.
        #expect(de("1 min") == "1 Minute")
        #expect(de("10 min") == "10 Minuten")
        #expect(de("1 kcal") == "1 Kalorie")
        #expect(de("1,5 kcal") == "1,5 Kalorien")
        // Never inside a word.
        #expect(en("1 glass of milk") == "1 glass of milk")
        #expect(en("2 large eggs") == "2 large eggs")
        #expect(en("Kcal and grams") == "Kcal and grams")
    }

    @Test func timesAreSpokenTimes() {
        #expect(de("Um 20:30") == "Um 20 Uhr 30")
        #expect(de("um 20:00") == "um 20 Uhr")
        #expect(de("um 7:05") == "um 7 Uhr 5")
        #expect(en("at 20:30") == "at 8:30 PM")
        #expect(en("at 07:05") == "at 7:05 AM")
        #expect(en("at 12:00") == "at 12 PM")
        #expect(en("at 00:15") == "at 12:15 AM")
    }

    @Test func signsAndSymbols() {
        #expect(en("−150 kcal") == "minus 150 calories")
        #expect(en("2–3 eggs") == "2 to 3 eggs")
        #expect(de("2–3 Eier") == "2 bis 3 Eier")
        #expect(en("Fish & chips") == "Fish and chips")
        #expect(de("Kaffee & Kuchen") == "Kaffee und Kuchen")
        #expect(en("2×3 eggs") == "2 times 3 eggs")
        // A count before a food (the review's "2 × Egg") is read as servings: the name needs no plural.
        #expect(en("Breakfast: 2 \u{00D7} Egg and Toast.") == "Breakfast: 2 servings of Egg and Toast.")
        #expect(de("Frühstück: 2 \u{00D7} Ei und Toast.") == "Frühstück: 2 Portionen Ei und Toast.")
        #expect(en("12 \u{00D7} Grape") == "12 servings of Grape")
        #expect(en("1 \u{00D7} Apple") == "1 serving of Apple")
        #expect(de("1 \u{00D7} Apfel") == "1 Portion Apfel")
        // No-break spaces between a number and its unit read like spaces.
        #expect(en("890\u{00A0}kcal and 29\u{00A0}g protein left.") == "890 calories and 29 grams protein left.")
        #expect(en("≈250 kcal") == "about 250 calories")
        #expect(en("1½ cups") == "1.5 cups")
        #expect(de("1½ Semmeln") == "1,5 Semmeln")
        #expect(en("✦ Estimate · 250 kcal") == "Estimate, 250 calories")
        #expect(en("🍎 Apple") == "Apple")
        #expect(en("Done – it's in your diary. Anything else?") == "Done, it's in your diary. Anything else?")
        #expect(en("Breakfast: \u{201C}Toast\u{201D}") == "Breakfast: Toast")
        #expect(en("Wait…") == "Wait.")
    }

    @Test func plainTextStaysAsItIs() {
        #expect(en("Hi, it's Nina.") == "Hi, it's Nina.")
        #expect(de("Hallo, hier ist Nina. Was hattest du?") == "Hallo, hier ist Nina. Was hattest du?")
        #expect(de("Topfengolatsche und Verlängerter") == "Topfengolatsche und Verlängerter")
        #expect(en("  spaced   out  ") == "spaced out")
        #expect(en("") == "")
    }
}
