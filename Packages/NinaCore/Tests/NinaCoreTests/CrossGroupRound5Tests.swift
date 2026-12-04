import Foundation
import Testing
@testable import NinaCore

// Round 5's groups where they meet: quick add with saved meals, saved-meal group ids against their
// readers, the weigh-in's time-zone marker against Apple Health, the history file and Thalia, an
// Undo against Apple Health's versions, and a reset food against the meals that use it. Made-up
// foods, weights around 72–80 kg and days in 2030.

private func crossCalendar(_ zone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
}

@Suite("Round 5 across groups")
struct CrossGroupRound5Tests {
    static let start = Date(timeIntervalSinceReferenceDate: 915_200_000) // January 2030

    static func grams(_ value: Double) -> AmountText {
        AmountText(quantity: value, unitLabel: "g", unitAmount: 1, baseUnit: .gram)
    }

    // MARK: Quick add × saved meals × Adjust & Log

    /// A saved meal's foods (one a calorie-only entry without an amount) and the meal as
    /// `Recipe.record` makes it: one serving = all of it.
    static let mealParts: [MealAdjust.Part] = [
        MealAdjust.Part(id: "oats", name: "Oats", ref: FoodRef("usda:20038"), category: .cereals, amount: grams(50),
                        nutrients: NutrientValues([.energy: 190, .protein: 6.5, .carbs: 33, .fat: 3.4])),
        MealAdjust.Part(id: "yogurt", name: "Greek yogurt", ref: FoodRef("usda:01293"), category: .dairy, amount: grams(150),
                        nutrients: NutrientValues([.energy: 145, .protein: 15, .carbs: 6, .fat: 7])),
        MealAdjust.Part(id: "extra", name: "Granola bar", ref: FoodRef(""), category: .snacks,
                        amount: AmountText(quantity: 1, unitLabel: "serving", unitAmount: 0, baseUnit: .serving),
                        nutrients: NutrientValues([.energy: 120, .protein: 2, .carbs: 18, .fat: 4])),
    ]

    static let mealID = UUID(uuidString: "00000000-0000-0000-0000-0000000C0001")!

    static var meal: FoodRecord {
        FoodRecord(ref: .recipe(mealID), recordID: mealID, name: "Usual breakfast", category: .dishes, unit: .serving,
                   nutrients: MealAdjust.totals(mealParts), source: .recipe, parts: mealParts.map(\.name))
    }

    @Test("A saved meal's quick-add amount is how often its foods are logged, as the preview shows")
    func savedMealAmountScalesItsFoods() {
        let meal = Self.meal
        let index = FoodSearchIndex([meal], language: .english)
        let cases: [(text: String, servings: Double, guess: Bool)] = [
            ("usual breakfast", 1, false),
            ("2 usual breakfast", 2, false),
            ("½ usual breakfast", 0.5, false),
            // Grams of a meal counted in servings aren't servings: one, a guess (Siri leaves it out).
            ("300 g usual breakfast", 1, true),
            // Ten and more is no count anyone eats: past a day's energy it is one, a guess.
            ("12 usual breakfast", 1, true),
        ]
        for item in cases {
            let choice = index.quickChoices(for: item.text).first?.choice
            #expect(choice?.food?.ref == meal.ref, "\(item.text)")
            let amount = choice?.amount
            #expect(amount?.serving == nil, "\(item.text)")
            #expect(amount?.amount == item.servings, "\(item.text)")
            #expect(amount?.isGuess == item.guess, "\(item.text)")
            // The store logs the foods `amount` times (`logSavedMeal`, a plan eaten as planned) –
            // the food without an amount too – which is what the preview's energy says.
            var parts = Self.mealParts
            for index in parts.indices { parts[index].scale(by: amount?.amount ?? 0) }
            let logged = MealAdjust.totals(parts).energy
            let shown = meal.nutrients(forAmount: amount?.amount ?? 0).energy
            #expect(abs(logged - shown) < 1e-6, "\(item.text)")
        }
        // "oats" is the oats, never the breakfast that has oats in it.
        #expect(index.quickChoices(for: "60 g oats").first?.choice.food == nil)
    }

    // MARK: Saved-meal group ids × their readers

    @Test("A saved meal's group id works for every reader of group ids")
    func savedMealGroupIDs() {
        let first = SavedMealUse.groupID(meal: Self.mealID)
        let second = SavedMealUse.groupID(meal: Self.mealID)
        let quick = UUID().uuidString
        // Edit Meal: each log of the meal is its own group; a food on its own is none.
        let ids = [first, first, quick, second, first, "", second]
        #expect(MealAdjust.groups(ids) == [[0, 1, 4], [3, 6]])
        // The entry menu's Edit Meal takes the whole group in that diary meal, not a part moved away.
        let meals = ["breakfast", "breakfast", "breakfast", "breakfast", "snack", "breakfast", "breakfast"]
        #expect(MealAdjust.loggedTogether(chosen: [1], groupIDs: ids, meals: meals) == [0, 1])
        #expect(MealAdjust.loggedTogether(chosen: [4], groupIDs: ids, meals: meals) == [])
        // A food Edit Meal added joins the group: the meal still counts once.
        let time = Self.start
        let logged = [first, first, first].enumerated().map { SavedMealUse.Logged(groupID: $0.element, meal: "breakfast",
                                                                                  time: time.addingTimeInterval(Double($0.offset))) }
        #expect(SavedMealUse.adding(logged, to: [:])[FoodRef.recipe(Self.mealID)]?.count == 1)
    }

    @Test("Two devices' plans of a routine's saved meal are told apart by their group ids")
    func routineCopiesOfASavedMeal() {
        let rule = UUID(uuidString: "00000000-0000-0000-0000-0000000C0002")!
        let key = PlanSchedule.key(rule: rule, day: DayKey("2030-01-14")!)
        let older = SavedMealUse.groupID(meal: Self.mealID)
        let newer = SavedMealUse.groupID(meal: Self.mealID)
        let made = Self.start
        func item(_ id: String, _ group: String, created: Date, modified: Date? = nil, key itemKey: String? = nil) -> PlanSchedule.Item {
            PlanSchedule.Item(id: id, key: itemKey ?? key, groupID: group, createdAt: created, modifiedAt: modified)
        }
        // Both untouched: the older copy stays, the other goes.
        let untouched = [item("a1", older, created: made), item("a2", older, created: made),
                         item("b1", newer, created: made.addingTimeInterval(60)), item("b2", newer, created: made.addingTimeInterval(60))]
        #expect(PlanSchedule.duplicates(untouched) == ["b1", "b2"])
        // Edit Meal on the newer copy (its planned foods touched, one added without a key): it wins,
        // and the food it added is no copy of its own.
        let edited = [item("a1", older, created: made), item("a2", older, created: made),
                      item("b1", newer, created: made.addingTimeInterval(60), modified: made.addingTimeInterval(600)),
                      item("b2", newer, created: made.addingTimeInterval(60), modified: made.addingTimeInterval(600)),
                      item("b3", newer, created: made.addingTimeInterval(600), key: "")]
        #expect(PlanSchedule.duplicates(edited) == ["a1", "a2"])
        // One log of the meal there eats one copy: the first in the diary, whole.
        #expect(SavedMealUse.firstCopy([newer, newer, newer, older, older]) == [0, 1, 2])
    }

    // MARK: Weigh-ins × the time-zone marker

    @Test("The time-zone marker never shows, never makes a weigh-in history and survives an edit")
    func weighInMarkerAcrossReaders() {
        let typed = WeighInZone.stamped("Hotel scale #salty", offsetSeconds: 3600)
        #expect(typed == "Hotel scale #salty #utc+01:00")
        // The weigh-in sheet's field, the list's tags and the history file's note.
        #expect(WeighInZone.visible(HealthWeightSync.editableNote(typed)) == "Hotel scale #salty")
        #expect(WeightSignal.Tag.parse(typed) == [.salty])
        #expect(WeightSignal.Tag.note(typed, setting: []) == "Hotel scale")
        #expect(WeighInZone.visible(HealthWeightSync.noteWithoutImportTag(typed)) == "Hotel scale #salty")
        // Typed in Nina: Apple Health gets it (the note is never part of the sample).
        #expect(!HealthWeightSync.isImported(note: typed))
        #expect(HealthWeightSync.writes(HealthWeightSync.Item(id: "w1", kilograms: 76.2, time: Self.start, version: 1,
                                                              isImported: HealthWeightSync.isImported(note: typed))))

        // Imported history with its marker: hidden in the field, kept on save, never written to Health.
        let imported = WeighInZone.stamped(HealthWeightSync.importedNote("Old scale"), offsetSeconds: -18_000)
        #expect(imported == "Old scale #import #utc-05:00")
        #expect(HealthWeightSync.isImported(note: imported))
        let field = WeighInZone.visible(HealthWeightSync.editableNote(imported))
        #expect(field == "Old scale")
        let saved = WeighInZone.keeping(markerOf: imported, in: HealthWeightSync.savedNote(field + " #travel", imported: true))
        #expect(saved == "Old scale #travel #import #utc-05:00")
        #expect(HealthWeightSync.isImported(note: saved))
        #expect(WeighInZone.offset(in: saved) == -18_000)
        #expect(WeighInZone.visible(HealthWeightSync.noteWithoutImportTag(saved)) == "Old scale #travel")
        #expect(!HealthWeightSync.writes(HealthWeightSync.Item(id: "w2", kilograms: 75.8, time: Self.start, version: 1,
                                                               isImported: HealthWeightSync.isImported(note: saved))))

        // The settings file's weight ("import") gets no marker and stays history when edited.
        #expect(WeighInZone.stamped("import", offsetSeconds: 3600) == "import")
        #expect(HealthWeightSync.editableNote("import") == "")
        let resaved = WeighInZone.keeping(markerOf: "import", in: HealthWeightSync.savedNote("", imported: true))
        #expect(HealthWeightSync.isImported(note: resaved))
        #expect(WeighInZone.offset(in: resaved) == nil)
    }

    @Test("Thalia's day weight reads each weigh-in on the clock it was typed by, like the coach")
    func thaliaMorningRuleUsesTheMarker() throws {
        // Two weigh-ins typed in Tokyo on 14 January: 07:00 (74.6) and 13:00 (75.4). Written from
        // Vienna, 07:00 in Tokyo is 23:00 the evening before and 13:00 is 05:00.
        let tokyo = crossCalendar("Asia/Tokyo")
        let vienna = TimeZone(identifier: "Europe/Vienna")!
        let day = try #require(DayKey("2030-01-14"))
        let offset = tokyo.timeZone.secondsFromGMT(for: day.date(calendar: tokyo))
        func weighIn(_ id: String, hour: Int, _ kilograms: Double, zone: Int?) -> ThaliaFeed.WeightRecord {
            ThaliaFeed.WeightRecord(id: id, day: day.rawValue, time: day.date(minutes: hour * 60, calendar: tokyo),
                                    kilograms: kilograms, utcOffset: zone)
        }
        func dayWeight(_ zone: Int?) -> Double? {
            let facts = ThaliaFeed.facts(food: [], water: [], weights: [weighIn("w-morning", hour: 7, 74.6, zone: zone),
                                                                        weighIn("w-noon", hour: 13, 75.4, zone: zone)],
                                         today: "2030-01-20", timeZone: vienna)
            return facts[day.rawValue]?.first { $0.metric == "body_weight_kg" }?.value
        }
        #expect(dayWeight(offset) == 74.6)
        // Without the marker the clock is Vienna's: the noon weigh-in would pass for the morning one.
        #expect(dayWeight(nil) == 75.4)
        // The coach agrees.
        let readings = [
            WeightSignal.Reading(day: day, time: day.date(minutes: 7 * 60, calendar: tokyo), kilograms: 74.6,
                                 note: WeighInZone.marker(offsetSeconds: offset)),
            WeightSignal.Reading(day: day, time: day.date(minutes: 13 * 60, calendar: tokyo), kilograms: 75.4,
                                 note: WeighInZone.marker(offsetSeconds: offset)),
        ]
        var viennaCalendar = Calendar(identifier: .gregorian)
        viennaCalendar.timeZone = vienna
        #expect(WeightSignal(readings, calendar: viennaCalendar).mornings[day]?.kilograms == 74.6)
    }

    // MARK: An exact Undo × Apple Health's versions

    @Test("An Undo that leaves an entry eaten gives Apple Health a higher version, not the old one")
    func undoKeepsHealthVersionsGrowing() {
        let logged = Self.start
        let edited = logged.addingTimeInterval(600)
        let undone = edited.addingTimeInterval(20)
        let id = "entry-1"
        let written = HealthMapping.syncVersion(modifiedAt: edited)
        // Edit Meal changed the amount (Health has the edit's version); Undo puts the amount back.
        let date = HealthMapping.changeDateAfterUndo(previous: logged, isEaten: true, isTrashed: false, now: undone)
        let version = HealthMapping.syncVersion(modifiedAt: date)
        #expect(version > written)
        #expect(HealthMapping.syncVersion(modifiedAt: logged) < written)
        let plan = HealthDiarySync.plan([HealthDiarySync.Record(id: id, version: version, wanted: true)], versions: [id: written])
        #expect(plan.delete == [id])
        #expect(plan.write.map(\.version) == [version])
        // A delete undone the same way (back from the trash, eaten): written again, above the old one.
        let restored = HealthMapping.changeDateAfterUndo(previous: logged, isEaten: true, isTrashed: false, now: undone)
        #expect(HealthMapping.syncVersion(modifiedAt: restored) > HealthMapping.syncVersion(modifiedAt: logged))
    }

    @Test("An Undo that leaves a routine's entry planned keeps it untouched")
    func undoKeepsPlansUntouched() {
        let created = Self.start
        let eaten = created.addingTimeInterval(3_600)
        let undone = eaten.addingTimeInterval(10)
        let date = HealthMapping.changeDateAfterUndo(previous: created, isEaten: false, isTrashed: false, now: undone)
        #expect(date == created)
        #expect(PlanSchedule.isUntouched(status: EntryStatus.planned.rawValue, createdAt: created, modifiedAt: date))
        // Health had the eaten version: it leaves Health.
        let plan = HealthDiarySync.plan([HealthDiarySync.Record(id: "p", version: HealthMapping.syncVersion(modifiedAt: date),
                                                                wanted: false)],
                                        versions: ["p": HealthMapping.syncVersion(modifiedAt: eaten)])
        #expect(plan.delete == ["p"])
        #expect(plan.forget == ["p"])
        #expect(plan.write.isEmpty)
        // Still in the trash after the Undo: its date as it was.
        #expect(HealthMapping.changeDateAfterUndo(previous: created, isEaten: true, isTrashed: true, now: undone) == created)
    }

    // MARK: Customize / Reset × the meals that use a food

    @Test("Reset to built-in values gives the meals that use the food the built-in values back")
    func resetReachesMealParts() throws {
        let builtIn = FoodRecord(ref: FoodRef("usda:01293"), name: "Greek yogurt", category: .dairy, unit: .gram,
                                 nutrients: NutrientValues([.energy: 97, .protein: 9, .carbs: 4, .fat: 5]))
        var label = builtIn
        label.nutrients = NutrientValues([.energy: 60, .protein: 10, .carbs: 4, .fat: 0.2])
        // The own version keeps the built-in food's reference, so the meal's part is linked to both.
        #expect(label.ref == builtIn.ref)
        let amount = Self.grams(150)
        let original = builtIn.nutrients(forAmount: 150)
        // Customized: the part takes the label's values.
        let customized = try #require(FoodUses.updatedValues(amount: amount, stored: original, food: label))
        #expect(customized[.energy] == 90)
        // Reset: back to the built-in values; a part that has them already stays as it is.
        let reset = try #require(FoodUses.updatedValues(amount: amount, stored: customized, food: builtIn))
        #expect(reset.encoded == original.encoded)
        #expect(FoodUses.updatedValues(amount: amount, stored: original, food: builtIn) == nil)
    }
}
