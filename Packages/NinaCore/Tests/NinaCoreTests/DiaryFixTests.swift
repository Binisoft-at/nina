import Foundation
import Testing
@testable import NinaCore

// Logging every meal every day: the meal suggested for a late breakfast, the Recent list that
// stays put while foods are added from it, quick add that never drops a line without a word,
// copies to another day, "Save as Meal…" and own versions of built-in foods. All data is made up.

@Suite("Suggested meal knows what today has")
struct SuggestedMealTests {
    let slots = MealSlot.decode("") // breakfast 7:30, lunch 12:30, snack 15:30, dinner 18:30

    func suggested(_ hour: Int, _ minute: Int = 0, logged: [String] = [], in slots: [MealSlot]? = nil) -> String {
        MealSlot.suggested(atMinutes: hour * 60 + minute, in: slots ?? self.slots, logged: logged).id
    }

    @Test func aLateBreakfastIsStillBreakfast() {
        // The clock alone says Snacks from 8:46 to 11:14.
        #expect(MealSlot.suggested(atMinutes: 9 * 60, in: slots).id == "snack")
        #expect(suggested(9) == "breakfast")
        #expect(suggested(10, 30) == "breakfast")
        #expect(suggested(10, 59) == "breakfast")
        #expect(suggested(11, 14) == "breakfast")
        // Lunch coming up nearer than breakfast went by.
        #expect(suggested(11, 15) == "lunch")
        #expect(suggested(12, 0) == "lunch")
    }

    @Test func aMealWithSomethingLoggedLeavesTheClockToDecide() {
        #expect(suggested(9, logged: ["breakfast"]) == "snack")
        #expect(suggested(8, 30, logged: ["breakfast"]) == "breakfast") // still around its time
        #expect(suggested(14, logged: ["breakfast", "lunch"]) == "snack")
        #expect(suggested(20, logged: ["dinner"]) == "snack")
        // Something in another meal doesn't count for breakfast.
        #expect(suggested(9, logged: ["snack"]) == "breakfast")
    }

    @Test func lateLunchAndDinnerUntilTheNextMealOrFourHours() {
        #expect(suggested(14) == "lunch")
        #expect(suggested(15, 29) == "lunch")
        // The snack's time has come.
        #expect(suggested(15, 31) == "snack")
        #expect(suggested(20) == "dinner")
        #expect(suggested(22, 29) == "dinner")
        #expect(suggested(22, 31) == "snack")
    }

    @Test func beforeAMealTheClockRuleStays() {
        #expect(suggested(7) == "breakfast")
        #expect(suggested(6, 15) == "breakfast")
        #expect(suggested(17, 30) == "dinner")
        #expect(suggested(3) == "snack")
    }

    @Test func anOwnMealInBetween() {
        let custom = MealSlot.decode(MealSlot.encode(slots + [MealSlot(id: "meal-jause", name: "Jause", emoji: "🥪", minutes: 10 * 60)]))
        // Breakfast went by 70 minutes ago, the Jause is 80 away: breakfast.
        #expect(suggested(8, 40, in: custom) == "breakfast")
        // The Jause is nearer than breakfast went by.
        #expect(suggested(9, 15, in: custom) == "meal-jause")
        #expect(suggested(9, logged: ["breakfast"], in: custom) == "meal-jause")
        // Breakfast's late window ends at the Jause's time; the Jause is the late meal then.
        #expect(suggested(10, 30, in: custom) == "meal-jause")
        #expect(suggested(11, 30, logged: ["breakfast", "meal-jause"], in: custom) == "lunch")
    }

    @Test func noMealsMeansTheStandardOnes() {
        #expect(MealSlot.suggested(atMinutes: 9 * 60, in: [], logged: []).id == "breakfast")
    }
}

@Suite("Recent list keeps its order while adding")
struct RecentKeptOrderTests {
    let refs = ["catalog:a", "catalog:b", "catalog:c", "catalog:d"].map { FoodRef($0) }

    @Test func theOrderShownStays() {
        // "c" was just logged: a fresh sort puts it first.
        let fresh = [refs[2], refs[0], refs[1], refs[3]]
        let kept = RecentFoods.keptOrder(shown: refs, lead: 2, current: fresh)
        #expect(kept.refs == refs)
        #expect(kept.lead == 2)
    }

    @Test func aNewFoodJoinsAtTheEnd() {
        let new = FoodRef("catalog:e")
        let kept = RecentFoods.keptOrder(shown: refs, lead: 1, current: [new] + refs)
        #expect(kept.refs == refs + [new])
        #expect(kept.lead == 1)
    }

    @Test func aFoodGoneDropsOutAndTheLeadShrinks() {
        let kept = RecentFoods.keptOrder(shown: refs, lead: 2, current: [refs[1], refs[2], refs[3]])
        #expect(kept.refs == [refs[1], refs[2], refs[3]])
        #expect(kept.lead == 1)
        let empty = RecentFoods.keptOrder(shown: [], lead: 0, current: refs)
        #expect(empty.refs == refs)
        #expect(empty.lead == 0)
    }
}

@Suite("Quick add says what it didn't find")
struct QuickAddOutcomeTests {
    @Test func theButtonCountsTheLinesItAdds() {
        #expect(QuickAddOutcome.buttonTitle(resolved: 1, total: 1, energy: "180 kcal") == "Add · 180 kcal")
        #expect(QuickAddOutcome.buttonTitle(resolved: 3, total: 3, energy: "540 kcal") == "Add All 3 · 540 kcal")
        #expect(QuickAddOutcome.buttonTitle(resolved: 2, total: 3, energy: "360 kcal") == "Add 2 of 3 · 360 kcal")
        #expect(QuickAddOutcome.buttonTitle(resolved: 0, total: 1, energy: "0 kcal") == "Add 0 of 1 · 0 kcal")
    }

    @Test func theFooterSaysWhatReturnDoes() {
        #expect(QuickAddOutcome.footer(resolved: 2, total: 2, isMac: false)
                == "Tap a line to pick another food. Press Return to add everything.")
        #expect(QuickAddOutcome.footer(resolved: 2, total: 3, isMac: true)
                == "Click a line to pick another food. Return adds the 2 found; the line not found stays in the search field.")
        #expect(QuickAddOutcome.footer(resolved: 1, total: 3, isMac: false).hasSuffix("the lines not found stay in the search field."))
        #expect(QuickAddOutcome.footer(resolved: 0, total: 2, isMac: false) == "Tap a line to search for it.")
        // Log Food's field at the bottom (iPhone, iPad): one sentence – the hint under the meal
        // says what Return does, and a longer footer sat half under the field.
        #expect(QuickAddOutcome.footer(resolved: 1, total: 2, isMac: false, inComposer: true)
                == "Tap a line to pick another food.")
        #expect(QuickAddOutcome.footer(resolved: 2, total: 2, isMac: false, inComposer: true)
                == "Tap a line to pick another food.")
        #expect(QuickAddOutcome.footer(resolved: 0, total: 2, isMac: false, inComposer: true)
                == "Tap a line to search for it.")
    }

    /// While lines go to Nina: what Return does, and "Click" a line on the Mac, "Tap" elsewhere.
    @Test func theNinaFooterSaysWhatReturnDoes() {
        let mac = QuickAddOutcome.ninaFooter(isMac: true, reviewsFirst: false)
        let phone = QuickAddOutcome.ninaFooter(isMac: false, reviewsFirst: false)
        #expect(mac.hasPrefix("Return sends it to Nina"))
        #expect(mac.contains("Click a line"))
        #expect(!mac.contains("Tap a line"))
        #expect(phone.contains("Tap a line"))
        #expect(phone.contains("\u{2726}"))
        #expect(phone.contains("logged as shown"))
    }

    /// Round 10, Review before adding (on by default): nothing is "logged as shown" – the
    /// suggestion, the foods found too, waits for Add.
    @Test func theNinaFooterSaysTheSuggestionComesFirst() {
        let mac = QuickAddOutcome.ninaFooter(isMac: true, reviewsFirst: true)
        #expect(mac.hasPrefix("Return sends it to Nina"))
        #expect(mac.contains("before it\u{2019}s added"))
        #expect(mac.contains("\u{2726}"))
        #expect(mac.contains("Click a line"))
        #expect(!mac.contains("logged as shown"))
        #expect(!mac.contains(" it added"))
        // The field at the bottom: only how to change a line (its hint says what Return does).
        #expect(QuickAddOutcome.ninaFooter(isMac: false, reviewsFirst: true, inComposer: true) == "Tap a line for other foods.")
        #expect(QuickAddOutcome.ninaFooter(isMac: false, reviewsFirst: false, inComposer: true) == "Tap a line for other foods.")
    }

    @Test func whatIsLeftStaysInTheSearchField() {
        let lines = QuickParser.parse("2 Eier, 1 Wurstsemmel, 2 Leberkäse")
        #expect(lines.count == 3)
        #expect(QuickAddOutcome.leftoverText([lines[1]]) == "Wurstsemmel")
        #expect(QuickAddOutcome.leftoverText([lines[1], lines[2]]) == "1 Wurstsemmel, 2 Leberkäse")
        #expect(QuickAddOutcome.leftoverText([]) == "")
        // A line without food words is named as typed.
        let bare = QuickItem(original: "2 x", quantity: 2, unit: nil, query: "")
        #expect(QuickAddOutcome.missingName(bare) == "2 x")
    }

    @Test func theToastNamesWhatWasNotFound() {
        #expect(QuickAddOutcome.missingNote([]) == "")
        #expect(QuickAddOutcome.missingNote(["Wurstsemmel"]) == " · \u{201C}Wurstsemmel\u{201D} not found")
        #expect(QuickAddOutcome.missingNote(["Wurstsemmel", "Leberkäse"]) == " · 2 lines not found")
        #expect(QuickAddOutcome.missingNote([""]) == " · 1 line not found")
        let message = QuickAddOutcome.message(names: ["Eggs", "Coffee"], plansEaten: 0, verb: "Added", destination: "to Breakfast",
                                              energy: "160 kcal", missing: ["Wurstsemmel"])
        #expect(message == "Added 2 foods to Breakfast · 160 kcal · \u{201C}Wurstsemmel\u{201D} not found")
    }

    @Test func aPlannedSavedMealIsEatenAsPlanned() {
        #expect(QuickAddOutcome.message(names: ["Usual breakfast"], plansEaten: 1, verb: "Added", destination: "to Breakfast",
                                        energy: "512 kcal", missing: []) == "Usual breakfast eaten as planned · 512 kcal")
        // With another line it is one of the foods added.
        #expect(QuickAddOutcome.message(names: ["Usual breakfast", "Coffee"], plansEaten: 1, verb: "Added", destination: "to Breakfast",
                                        energy: "530 kcal", missing: []) == "Added 2 foods to Breakfast · 530 kcal")
        // The watch names no meal.
        #expect(QuickAddOutcome.message(names: ["Skyr"], plansEaten: 0, verb: "Added", destination: "", energy: "180 kcal",
                                        missing: []) == "Added Skyr · 180 kcal")
    }

    @Test func aPlannedFoodEatenWithAnotherAmountIsNotAsPlanned() {
        // "150 g Banane" onto a planned banana: eaten, but not as planned.
        #expect(QuickAddOutcome.message(names: ["Banana"], plansEaten: 1, plansResized: 1, verb: "Added",
                                        destination: "to Breakfast", energy: "134 kcal", missing: []) == "Banana eaten · 134 kcal")
        #expect(QuickAddOutcome.message(names: ["Banana"], plansEaten: 1, plansResized: 0, verb: "Added",
                                        destination: "to Breakfast", energy: "107 kcal", missing: []) == "Banana eaten as planned · 107 kcal")
    }
}

@Suite("Copying entries and saving them as a meal")
struct CopyAndSaveEntriesTests {
    let today = DayKey(year: 2030, month: 5, day: 14)

    @Test func aCopyStartsOnTheNextDayGoingForward() {
        #expect(DiaryEntryEdits.copyStartDay(from: today, today: today) == DayKey(year: 2030, month: 5, day: 15))
        #expect(DiaryEntryEdits.copyStartDay(from: DayKey(year: 2030, month: 5, day: 16), today: today) == DayKey(year: 2030, month: 5, day: 17))
        // From a past day: today.
        #expect(DiaryEntryEdits.copyStartDay(from: DayKey(year: 2030, month: 5, day: 10), today: today) == today)
    }

    @Test func aCopyToADayAheadIsPlanned() {
        #expect(DiaryEntryEdits.copyStatus(to: DayKey(year: 2030, month: 5, day: 15), today: today) == .planned)
        #expect(DiaryEntryEdits.copyStatus(to: today, today: today) == .eaten)
        #expect(DiaryEntryEdits.copyStatus(to: DayKey(year: 2030, month: 5, day: 1), today: today) == .eaten)
    }

    @Test func foodLoggedOnADayAheadIsPlanned() {
        // Every log path's default: tomorrow and later plan, today and before are eaten.
        #expect(DiaryEntryEdits.logStatus(day: DayKey(year: 2030, month: 5, day: 15), today: today) == .planned)
        #expect(DiaryEntryEdits.logStatus(day: DayKey(year: 2030, month: 6, day: 2), today: today) == .planned)
        #expect(DiaryEntryEdits.logStatus(day: today, today: today) == .eaten)
        #expect(DiaryEntryEdits.logStatus(day: DayKey(year: 2030, month: 5, day: 13), today: today) == .eaten)
        // Across a year's end.
        let newYearsEve = DayKey(year: 2030, month: 12, day: 31)
        #expect(DiaryEntryEdits.logStatus(day: DayKey(year: 2031, month: 1, day: 1), today: newYearsEve) == .planned)
    }

    @Test func healthNeverReceivesADayAhead() {
        #expect(DiaryEntryEdits.mayReachHealth(day: "2030-05-14", today: today))
        #expect(DiaryEntryEdits.mayReachHealth(day: "2030-05-01", today: today))
        // Tomorrow, also when it says eaten (logged before the rule, or on another device).
        #expect(!DiaryEntryEdits.mayReachHealth(day: "2030-05-15", today: today))
        #expect(!DiaryEntryEdits.mayReachHealth(day: "2031-01-01", today: today))
        // A day that doesn't read as one.
        #expect(!DiaryEntryEdits.mayReachHealth(day: "", today: today))
        #expect(!DiaryEntryEdits.mayReachHealth(day: "soon", today: today))
    }

    @Test func plannedFoodSaysPlannedInItsToast() {
        let one = QuickAddOutcome.message(names: ["Oatmeal"], plansEaten: 0, verb: "Planned",
                                          destination: "for tomorrow's Breakfast", energy: "350 kcal", missing: [])
        #expect(one == "Planned Oatmeal for tomorrow's Breakfast · 350 kcal")
        let two = QuickAddOutcome.message(names: ["Egg", "Toast"], plansEaten: 0, verb: "Planned",
                                          destination: "for tomorrow's Breakfast", energy: "240 kcal", missing: [])
        #expect(two == "Planned 2 foods for tomorrow's Breakfast · 240 kcal")
    }

    @Test func saveAsMealTakesEatenFood() {
        #expect(DiaryEntryEdits.mealParts([.eaten, .skipped, .planned, .eaten]) == [0, 3])
        // Nothing eaten yet (a day still ahead): the planned food.
        #expect(DiaryEntryEdits.mealParts([.planned, .skipped, .planned]) == [0, 2])
        #expect(DiaryEntryEdits.mealParts([.skipped]) == [])
        #expect(DiaryEntryEdits.mealParts([]) == [])
    }
}

@Suite("Edit Meal from an entry's menu")
struct LoggedTogetherTests {
    let groups = ["g1", "g1", "", "g1", "g2", "g2"]
    let meals = ["breakfast", "breakfast", "breakfast", "snack", "lunch", "lunch"]

    @Test func oneEntryOpensItsWholeGroupInItsMeal() {
        // The third "g1" entry was moved to Snacks: not part of breakfast's group.
        #expect(MealAdjust.loggedTogether(chosen: [1], groupIDs: groups, meals: meals) == [0, 1])
        #expect(MealAdjust.loggedTogether(chosen: [0, 1], groupIDs: groups, meals: meals) == [0, 1])
        #expect(MealAdjust.loggedTogether(chosen: [5], groupIDs: groups, meals: meals) == [4, 5])
    }

    @Test func nothingForSingleOrMixedEntries() {
        // On its own, or a group of one in its meal.
        #expect(MealAdjust.loggedTogether(chosen: [2], groupIDs: groups, meals: meals) == [])
        #expect(MealAdjust.loggedTogether(chosen: [3], groupIDs: groups, meals: meals) == [])
        // Entries of two groups.
        #expect(MealAdjust.loggedTogether(chosen: [0, 4], groupIDs: groups, meals: meals) == [])
        #expect(MealAdjust.loggedTogether(chosen: [], groupIDs: groups, meals: meals) == [])
        #expect(MealAdjust.loggedTogether(chosen: [9], groupIDs: groups, meals: meals) == [])
    }
}

@Suite("Own versions of built-in foods")
struct FoodCustomizationTests {
    let catalog = FoodRecord(ref: FoodRef("catalog:oats-test"), name: "Oats", nameDE: "Haferflocken", category: .grains,
                             nutrients: NutrientValues([.energy: 372.4, .protein: 13.5, .carbs: 58.7, .fat: 7, .sodium: 6]),
                             servings: [Serving(en: "cup", de: "Tasse", amount: 80)], source: .catalog)

    func copy() -> FoodRecord {
        var own = catalog
        own.recordID = UUID()
        return own
    }

    @Test func aFavouriteOrTagsAloneIsNoCustomization() {
        var own = copy()
        own.isFavorite = true
        own.tags = ["breakfast"]
        own.usualAmount = 50
        #expect(!own.isCustomized(from: catalog))
    }

    @Test func theEditorsRoundingIsNoCustomization() {
        var own = copy()
        own.nutrients = NutrientValues([.energy: 372, .protein: 13.5, .carbs: 58.7, .fat: 7, .sodium: 8])
        #expect(!own.isCustomized(from: catalog))
    }

    @Test func newValuesPortionsOrNamesAre() {
        var values = copy()
        values.nutrients = NutrientValues([.energy: 380, .protein: 13.5, .carbs: 58.7, .fat: 7, .sodium: 6])
        #expect(values.isCustomized(from: catalog))
        var extra = copy()
        extra.nutrients[.fiber] = 10
        #expect(extra.isCustomized(from: catalog))
        var portion = copy()
        portion.servings.append(Serving(en: "bowl", amount: 60))
        #expect(portion.isCustomized(from: catalog))
        var name = copy()
        name.brand = "Made-up Mills"
        #expect(name.isCustomized(from: catalog))
    }
}
