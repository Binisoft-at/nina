import Foundation
import Testing
@testable import NinaCore

/// Round 9: a "Your meals" tile shows the longest detail that fits, never a cut word.
@Suite("Saved meal tile text")
struct SavedMealCardTextTests {
    @Test func aSavedMealCountsItsFoods() {
        #expect(SavedMealCardText.details(energy: "456 kcal", foodCount: 3, servingText: nil, grams: nil)
                == ["456 kcal · 3 foods", "456 kcal"])
        #expect(SavedMealCardText.details(energy: "120 kcal", foodCount: 1, servingText: nil, grams: nil)
                == ["120 kcal · 1 food", "120 kcal"])
        #expect(SavedMealCardText.details(energy: "0 kcal", foodCount: 0, servingText: nil, grams: nil) == ["0 kcal"])
    }

    @Test func aRecipeNamesItsPortion() {
        #expect(SavedMealCardText.details(energy: "315 kcal", foodCount: nil, servingText: "1 serving", grams: "350 g")
                == ["315 kcal · 1 serving (350 g)", "315 kcal · 350 g", "315 kcal"])
        #expect(SavedMealCardText.details(energy: "315 kcal", foodCount: 4, servingText: "1 serving", grams: nil)
                == ["315 kcal · 1 serving", "315 kcal"])
        #expect(SavedMealCardText.details(energy: "315 kcal", foodCount: nil, servingText: " ", grams: "350 g")
                == ["315 kcal · 350 g", "315 kcal"])
    }

    /// The log sheet passes the amount as it reads ("1 serving (350 g)"): the weight once, never
    /// "1 serving (350 g) (350 g)".
    @Test func aPortionWithItsWeightGetsItOnce() {
        #expect(SavedMealCardText.details(energy: "315 kcal", foodCount: nil, servingText: "1 serving (350 g)", grams: "350 g")
                == ["315 kcal · 1 serving (350 g)", "315 kcal · 350 g", "315 kcal"])
        #expect(SavedMealCardText.details(energy: "90 kcal", foodCount: nil, servingText: "200 g (194 ml)", grams: "194 ml")
                == ["90 kcal · 200 g (194 ml)", "90 kcal · 194 ml", "90 kcal"])
    }

    @Test func eachTextOnce() {
        let details = SavedMealCardText.details(energy: "315 kcal", foodCount: nil, servingText: "350 g", grams: "350 g")
        #expect(details.count == Set(details).count)
        #expect(details.last == "315 kcal")
    }
}
