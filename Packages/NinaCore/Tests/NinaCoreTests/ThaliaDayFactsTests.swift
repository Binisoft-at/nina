import Foundation
import Testing
@testable import NinaCore

/// Nina 1.9.0: the facts beyond ExchangeFormat's v1 table in Nina's day files – the nutrition score
/// for Thalia, and for Hera fiber, sugar, saturated fat and sodium per day, caffeine and alcohol per
/// entry, the first and the last meal, the day's targets (hera/docs/SISTER-APPS.md, "Nina tells Hera").
/// Made-up records.
@Suite("Thalia exchange – the facts for Hera and the score")
struct ThaliaDayFactsTests {
    typealias Food = ThaliaFeed.FoodRecord
    static let vienna = ThaliaExchangeTests.vienna
    static let today = ThaliaExchangeTests.today

    static func time(_ text: String) -> Date { ThaliaExchangeTests.time(text) }

    static func facts(_ food: [Food], water: [ThaliaFeed.WaterRecord] = [], weights: [ThaliaFeed.WeightRecord] = [],
                      days: [String: ThaliaFeed.DayRule] = [:], scores: [String: Int] = [:], finalScores: Set<String> = [],
                      today: String = today) -> [String: [ExchangeFact]] {
        ThaliaFeed.facts(food: food, water: water, weights: weights, days: days, scores: scores, finalScores: finalScores,
                         today: today, timeZone: vienna)
    }

    static func metric(_ facts: [ExchangeFact]?, _ metric: String) -> [ExchangeFact] {
        (facts ?? []).filter { $0.metric == metric }
    }

    static func value(_ facts: [ExchangeFact]?, _ metric: String) -> Double? {
        Self.metric(facts, metric).first?.value
    }

    /// A made-up day: porridge, lunch, a beer at dinner, two coffees and a decaf.
    static let day: [Food] = [
        Food(id: "5D2E0000-0000-4000-8000-000000000001", day: today, time: time("2026-11-22T08:10:00+01:00"),
             energy: 4, protein: 0.3, carbs: 0, fat: 0, caffeine: 80),
        Food(id: "5D2E0000-0000-4000-8000-000000000002", day: today, time: time("2026-11-22T15:30:00+01:00"),
             energy: 2, protein: 0.2, carbs: 0, fat: 0, caffeine: 60.4),
        Food(id: "5D2E0000-0000-4000-8000-000000000003", day: today, time: time("2026-11-22T20:30:00+01:00"),
             energy: 3, protein: 0.2, carbs: 0.5, fat: 0, caffeine: 0),
        Food(id: "5D2E0000-0000-4000-8000-000000000010", day: today, time: time("2026-11-22T07:15:20.400+01:00"),
             energy: 380, protein: 14.2, carbs: 58, fat: 8.9, fiber: 7.84, sugar: 12.06, saturatedFat: 1.94, sodium: 120.4),
        Food(id: "5D2E0000-0000-4000-8000-000000000011", day: today, time: time("2026-11-22T12:40:00+01:00"),
             energy: 720, protein: 46, carbs: 70, fat: 24, fiber: 9.2, sugar: 6.5, saturatedFat: 7.2, sodium: 1_480.6),
        Food(id: "5D2E0000-0000-4000-8000-000000000012", day: today, time: time("2026-11-22T19:05:00+01:00"),
             energy: 215, protein: 2.5, carbs: 18, fat: 0, sugar: 0, alcohol: 19.76),
    ]

    // MARK: Caffeine and alcohol, one fact per entry

    @Test func twoCoffeesGiveTwoFactsWithTheirTimes() throws {
        let facts = Self.facts(Self.day)[Self.today]
        let coffees = Self.metric(facts, "caffeine_mg")
        #expect(coffees.map(\.id) == ["caffeine_mg-5D2E0000-0000-4000-8000-000000000001",
                                      "caffeine_mg-5D2E0000-0000-4000-8000-000000000002"])
        #expect(coffees.map(\.value) == [80, 60])
        #expect(coffees.map(\.at) == ["2026-11-22T08:10:00+01:00", "2026-11-22T15:30:00+01:00"])
        for fact in coffees {
            #expect(fact.kind == "value")
            #expect(fact.ref == "caffeine_mg")
            #expect(fact.refTitle == "Koffein")
            #expect(fact.unit == "mg")
            #expect(fact.origin == "app")
            #expect(fact.title == nil)
        }
        // The decaf with 0 mg gives none; neither do entries without a caffeine value.
        #expect(!coffees.contains { $0.id.hasSuffix("000000000003") })
    }

    @Test func alcoholPerEntryToATenth() {
        var tiny = Self.day[5]
        tiny.id = "5D2E0000-0000-4000-8000-000000000013"
        tiny.alcohol = 0.04
        let facts = Self.facts(Self.day + [tiny])[Self.today]
        let alcohol = Self.metric(facts, "alcohol_g")
        // 0.04 g rounds to 0: no fact.
        #expect(alcohol.map(\.id) == ["alcohol_g-5D2E0000-0000-4000-8000-000000000012"])
        #expect(alcohol.first?.value == 19.8)
        #expect(alcohol.first?.unit == "g")
        #expect(alcohol.first?.refTitle == "Alkohol")
        #expect(alcohol.first?.at == "2026-11-22T19:05:00+01:00")
    }

    // MARK: Day sums

    @Test func fiberSugarSaturatedFatAndSodiumAreDaySums() throws {
        let facts = try #require(Self.facts(Self.day)[Self.today])
        #expect(Self.value(facts, "fiber_g") == 17)     // 7.84 + 9.2 = 17.04
        #expect(Self.value(facts, "sugar_g") == 18.6)   // 12.06 + 6.5 + 0
        #expect(Self.value(facts, "saturated_fat_g") == 9.1)
        #expect(Self.value(facts, "sodium_mg") == 1601) // whole mg
        for metric in ["fiber_g", "sugar_g", "saturated_fat_g", "sodium_mg"] {
            let list = Self.metric(facts, metric)
            #expect(list.count == 1, "\(metric)")
            #expect(list.first?.id == "\(metric)-2026-11-22")
            #expect(list.first?.ref == metric)
        }
        #expect(Self.metric(facts, "saturated_fat_g").first?.refTitle == "Gesättigte Fette")
        #expect(Self.metric(facts, "sodium_mg").first?.unit == "mg")
        // `at` is the latest entry with a value: lunch for fiber, the beer (a real 0 g) for sugar.
        #expect(Self.metric(facts, "fiber_g").first?.at == "2026-11-22T12:40:00+01:00")
        #expect(Self.metric(facts, "sugar_g").first?.at == "2026-11-22T19:05:00+01:00")
    }

    @Test func aNutrientNoEntryHasIsLeftOutAndARealZeroStays() throws {
        // Only the coffees: no fiber, sugar, fat or sodium value anywhere.
        let coffees = try #require(Self.facts(Array(Self.day.prefix(3)))[Self.today])
        for metric in ["fiber_g", "sugar_g", "saturated_fat_g", "sodium_mg"] {
            #expect(Self.metric(coffees, metric).isEmpty, "\(metric)")
        }
        // A water with an entered 0 g sugar.
        let water = Food(id: "w", day: Self.today, time: Self.time("2026-11-22T10:00:00+01:00"), energy: 0, protein: 0, carbs: 0,
                         fat: 0, sugar: 0, sodium: 0)
        let zero = try #require(Self.facts([water])[Self.today])
        #expect(Self.value(zero, "sugar_g") == 0)
        #expect(Self.value(zero, "sodium_mg") == 0)
        #expect(Self.metric(zero, "fiber_g").isEmpty)
    }

    // MARK: First and last meal

    @Test func firstAndLastMealAreClockMinutesOfMealsFrom50Kcal() throws {
        let facts = try #require(Self.facts(Self.day)[Self.today])
        // The coffees (2–4 kcal) don't count: breakfast 07:15:20 and the beer 19:05.
        let first = try #require(Self.metric(facts, "first_meal").first)
        let last = try #require(Self.metric(facts, "last_meal").first)
        #expect(first.value == 435)
        #expect(first.id == "first_meal-2026-11-22")
        #expect(first.unit == "Uhrzeit")
        #expect(first.refTitle == "Erste Mahlzeit")
        #expect(first.at == "2026-11-22T07:15:20+01:00")
        #expect(last.value == 1145)
        #expect(last.id == "last_meal-2026-11-22")
        #expect(last.refTitle == "Letzte Mahlzeit")
        #expect(last.at == "2026-11-22T19:05:00+01:00")

        // Exactly 50 kcal counts; 49 kcal, no energy value or a broken one don't.
        let late = Food(id: "late", day: Self.today, time: Self.time("2026-11-22T22:00:00+01:00"), energy: 50, protein: nil,
                        carbs: nil, fat: nil)
        let small = Food(id: "small", day: Self.today, time: Self.time("2026-11-22T23:00:00+01:00"), energy: 49, protein: nil,
                         carbs: nil, fat: nil)
        let unknown = Food(id: "unknown", day: Self.today, time: Self.time("2026-11-22T05:00:00+01:00"), energy: nil, protein: 20,
                           carbs: nil, fat: nil)
        let broken = Food(id: "broken", day: Self.today, time: Self.time("2026-11-22T04:00:00+01:00"), energy: .infinity,
                          protein: nil, carbs: nil, fat: nil)
        let more = Self.facts(Self.day + [late, small, unknown, broken])[Self.today]
        #expect(Self.value(more, "first_meal") == 435)
        #expect(Self.value(more, "last_meal") == 1320)
        // A day with only small entries has neither.
        #expect(Self.metric(Self.facts(Array(Self.day.prefix(3)))[Self.today], "first_meal").isEmpty)
        #expect(Self.metric(Self.facts([small])[Self.today], "last_meal").isEmpty)
    }

    @Test func aSnackAfterMidnightIsTheLastMealOfTheDayBefore() throws {
        // "Day starts at 3:00": the snack at 00:30 on the 23rd belongs to the 22nd (its diary day).
        let snack = Food(id: "snack", day: "2026-11-22", time: Self.time("2026-11-23T00:30:00+01:00"), energy: 240, protein: 6,
                         carbs: 30, fat: 10)
        let facts = Self.facts(Self.day + [snack], today: "2026-11-23")
        let day = try #require(facts["2026-11-22"])
        let last = try #require(Self.metric(day, "last_meal").first)
        #expect(last.value == 30)
        // The real time: the next calendar date, in the diary day's file.
        #expect(last.at == "2026-11-23T00:30:00+01:00")
        #expect(Self.value(day, "first_meal") == 435)
        #expect(facts["2026-11-23"] == nil)
    }

    @Test func tiesInTheSameSecondGoByID() {
        let a = Food(id: "a", day: Self.today, time: Self.time("2026-11-22T12:00:00.900+01:00"), energy: 400, protein: nil,
                     carbs: nil, fat: nil)
        let b = Food(id: "b", day: Self.today, time: Self.time("2026-11-22T12:00:00.100+01:00"), energy: 300, protein: nil,
                     carbs: nil, fat: nil)
        let facts = Self.facts([a, b])[Self.today]
        #expect(Self.metric(facts, "first_meal").first?.at == "2026-11-22T12:00:00+01:00")
        #expect(Self.facts([b, a]) == Self.facts([a, b]))
    }

    // MARK: Never planned, skipped, deleted or Health

    @Test func plannedSkippedDeletedAndHealthEntriesNeverCount() {
        var planned = Self.day[4]
        planned.id = "planned"
        planned.isEaten = false
        planned.caffeine = 120
        var skipped = Self.day[5]
        skipped.id = "skipped"
        skipped.isEaten = false
        var deleted = Self.day[0]
        deleted.id = "deleted"
        deleted.isDeleted = true
        deleted.time = Self.time("2026-11-22T06:00:00+01:00")
        deleted.energy = 300
        var health = Self.day[4]
        health.id = "health"
        health.isFromHealth = true
        health.time = Self.time("2026-11-22T23:30:00+01:00")
        health.alcohol = 12
        #expect(Self.facts(Self.day + [planned, skipped, deleted, health]) == Self.facts(Self.day))
        // A day of only those has no file at all.
        var otherDay = [planned, skipped, deleted, health]
        for index in otherDay.indices { otherDay[index].day = "2026-11-20" }
        #expect(Self.facts(otherDay, days: ["2026-11-20": ThaliaExchangeTests.targets]).isEmpty)
    }

    // MARK: Targets

    static let rule = ThaliaFeed.DayRule(energy: 2_250.4, protein: 152.46, water: 2_000)

    @Test func targetsGoOutOnLoggedDaysWithGoals() throws {
        let facts = try #require(Self.facts(Self.day, days: [Self.today: Self.rule])[Self.today])
        let kcal = try #require(Self.metric(facts, "kcal_target").first)
        let protein = try #require(Self.metric(facts, "protein_target_g").first)
        #expect(kcal.id == "kcal_target-2026-11-22")
        #expect(kcal.value == 2250)
        #expect(kcal.unit == "kcal")
        #expect(kcal.refTitle == "Kalorien-Ziel")
        #expect(protein.id == "protein_target_g-2026-11-22")
        #expect(protein.value == 152.5)
        #expect(protein.unit == "g")
        #expect(protein.refTitle == "Protein-Ziel")
        // A target has no time (Hera's sample).
        #expect(kcal.at == nil && protein.at == nil)
    }

    @Test func noTargetsWithoutLoggingGoalsOrWithTheIncompleteMark() {
        let water = ThaliaFeed.WaterRecord(id: "w", day: Self.today, time: Self.time("2026-11-22T09:00:00+01:00"), milliliters: 500)
        // Only water: not logged.
        let onlyWater = Self.facts([], water: [water], days: [Self.today: Self.rule])[Self.today]
        #expect(Self.metric(onlyWater, "kcal_target").isEmpty)
        // Planned food only: not logged either.
        var planned = Self.day[4]
        planned.isEaten = false
        #expect(Self.facts([planned], days: [Self.today: Self.rule]).isEmpty)
        // Marked "Log Is Incomplete".
        var incomplete = Self.rule
        incomplete.isIncomplete = true
        #expect(Self.metric(Self.facts(Self.day, days: [Self.today: incomplete])[Self.today], "kcal_target").isEmpty)
        // No goals set: the standard 2,000 kcal are nobody's target – the checks still go.
        let standard = ThaliaFeed.DayRule(targets: .standard, hasGoals: false)
        let noGoals = Self.facts(Self.day, days: [Self.today: standard])[Self.today]
        #expect(Self.metric(noGoals, "kcal_target").isEmpty)
        #expect(Self.metric(noGoals, "protein_target_g").isEmpty)
        #expect(noGoals?.contains { $0.ref == "logged" } == true)
        // A target of 0 has no fact.
        let noProtein = ThaliaFeed.DayRule(energy: 1_900, protein: 0, water: 2_000)
        let day = Self.facts(Self.day, days: [Self.today: noProtein])[Self.today]
        #expect(Self.value(day, "kcal_target") == 1900)
        #expect(Self.metric(day, "protein_target_g").isEmpty)
    }

    // MARK: The nutrition score

    @Test func theScoreIsOneFactPerScoredDay() throws {
        let facts = Self.facts(Self.day, scores: [Self.today: 74, "2026-11-21": 68, "2026-11-23": 90, "2026-09-20": 50])
        let score = try #require(Self.metric(facts[Self.today], "nutrition_score").first)
        #expect(score.id == "nutrition_score-2026-11-22")
        #expect(score.value == 74)
        // No unit: a score is a plain number (an empty unit reads as none anyway).
        #expect(score.unit == nil)
        #expect(score.refTitle == "Ernährungswert")
        #expect(score.kind == "value")
        // At the day's latest eaten entry (the decaf at 20:30).
        #expect(score.at == "2026-11-22T20:30:00+01:00")
        // A day with a score but no entries read in this pass: the score without a time.
        #expect(facts["2026-11-21"]?.map(\.id) == ["nutrition_score-2026-11-21"])
        #expect(facts["2026-11-21"]?.first?.at == nil)
        // Not after today, not before the window.
        #expect(facts["2026-11-23"] == nil)
        #expect(facts["2026-09-20"] == nil)
        #expect(Self.facts([], scores: ["2026-09-21": 50])["2026-09-21"]?.count == 1)
        // Clamped to 0–100.
        #expect(Self.value(Self.facts([], scores: [Self.today: 140])[Self.today], "nutrition_score") == 100)
    }

    @Test func aFinalScoreCarriesTheFinalFlag() throws {
        // Yesterday is over (final), today runs (so far): only yesterday gets `nutrition_final` 1.
        let yesterday = "2026-11-21"
        var dinner = Self.day[4]
        dinner.id = "5D2E0000-0000-4000-8000-000000000020"
        dinner.day = yesterday
        dinner.time = Self.time("2026-11-21T19:30:00+01:00")
        let facts = Self.facts(Self.day + [dinner], scores: [Self.today: 74, yesterday: 81], finalScores: [yesterday])
        let flag = try #require(Self.metric(facts[yesterday], "nutrition_final").first)
        #expect(flag.id == "nutrition_final-2026-11-21")
        #expect(flag.value == 1)
        #expect(flag.unit == nil)
        #expect(flag.refTitle == "Ernährungswert endgültig")
        #expect(flag.kind == "value" && flag.origin == "app")
        // At the same time as the score: the day's latest eaten entry.
        #expect(flag.at == "2026-11-21T19:30:00+01:00")
        #expect(Self.metric(facts[yesterday], "nutrition_score").first?.at == flag.at)
        // Today's running score has no flag.
        #expect(Self.metric(facts[Self.today], "nutrition_final").isEmpty)
        #expect(Self.value(facts[Self.today], "nutrition_score") == 74)
        // A final day without a score (not scored) gets neither.
        let none = Self.facts(Self.day, scores: [:], finalScores: [Self.today])[Self.today]
        #expect(Self.metric(none, "nutrition_final").isEmpty)
        #expect(Self.metric(none, "nutrition_score").isEmpty)
    }

    @Test func finalScoreDaysAreTheFinalOnes() {
        let scores: [DayKey: NutritionScore] = [
            DayKey(year: 2026, month: 11, day: 22): NutritionScore(state: .soFar, value: 67.6),
            DayKey(year: 2026, month: 11, day: 21): NutritionScore(state: .final, value: 81.4),
            DayKey(year: 2026, month: 11, day: 20): NutritionScore(state: .notScored(.tooLittleLogged)),
            DayKey(year: 2026, month: 11, day: 18): NutritionScore(state: .notScored(.markedIncomplete), value: 70),
        ]
        #expect(ThaliaFeed.finalScoreDays(scores) == ["2026-11-21"])
        #expect(ThaliaFeed.finalScoreDays(scores).isSubset(of: Set(ThaliaFeed.scoreValues(scores).keys)))
    }

    @Test func onlySoFarAndFinalDaysHaveAScoreValue() {
        let scores: [DayKey: NutritionScore] = [
            DayKey(year: 2026, month: 11, day: 22): NutritionScore(state: .soFar, value: 67.6),
            DayKey(year: 2026, month: 11, day: 21): NutritionScore(state: .final, value: 81.4),
            DayKey(year: 2026, month: 11, day: 20): NutritionScore(state: .notScored(.tooLittleLogged)),
            DayKey(year: 2026, month: 11, day: 19): NutritionScore(state: .notYet),
            DayKey(year: 2026, month: 11, day: 18): NutritionScore(state: .notScored(.markedIncomplete), value: 70),
        ]
        #expect(ThaliaFeed.scoreValues(scores) == ["2026-11-22": 68, "2026-11-21": 81])
        #expect(ThaliaFeed.scoreValues([:]).isEmpty)
    }

    // MARK: The old facts stay as they were

    @Test func theSixMetricsAndTheFiveChecksAreUnchanged() throws {
        // The same day without the new nutrients, targets or score.
        let plain = Self.day.map { record -> Food in
            Food(id: record.id, day: record.day, time: record.time, energy: record.energy, protein: record.protein,
                 carbs: record.carbs, fat: record.fat)
        }
        let water = ThaliaExchangeTests.drinks
        let check = ThaliaFeed.DayRule(energy: 1_300, protein: 60, water: 1_000)
        let before = try #require(Self.facts(plain, water: water, days: [Self.today: check])[Self.today])
        let after = try #require(Self.facts(Self.day, water: water, days: [Self.today: check], scores: [Self.today: 72])[Self.today])
        func old(_ facts: [ExchangeFact]) -> [ExchangeFact] {
            facts.filter { $0.kind == "habit.done" || ThaliaFeed.metricIDs.contains($0.metric ?? "") }
        }
        #expect(old(after) == old(before))
        #expect(old(after).filter { $0.kind == "habit.done" }.map(\.ref).sorted()
            == ["kcal_in_band", "logged", "on_plan", "protein_target", "water_target"])
        #expect(Self.value(after, "kcal") == 1324)
        // Everything else is new.
        #expect(Set(after.compactMap(\.metric)).subtracting(ThaliaFeed.metricIDs).isSubset(of: Set(ThaliaFeed.Extra.ids)))
    }

    // MARK: The same bytes on every device

    @Test func theDayFileIsTheseBytes() throws {
        let folder = TemporaryFolder()
        let now = Self.time("2026-11-22T21:10:00+01:00")
        let facts = Self.facts(Self.day, days: [Self.today: Self.rule], scores: [Self.today: 74])
        try ThaliaExchangeWriter.sync(facts, source: ThaliaFeed.source, appFolder: folder.app, today: Self.today, now: now,
                                      timeZone: Self.vienna)
        let text = try String(decoding: Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today)),
                              as: UTF8.self)
        func fact(_ id: String, _ metric: String, _ title: String, _ unit: String, _ value: String, at: String?) -> String {
            let time = at.map { #""at":"\#($0)","# } ?? ""
            let unitKey = unit.isEmpty ? "" : #""unit":"\#(unit)","#
            return #"{\#(time)"id":"\#(id)","kind":"value","metric":"\#(metric)","origin":"app","ref":"\#(metric)","refTitle":"\#(title)",\#(unitKey)"value":\#(value)}"#
        }
        let uuid = "5D2E0000-0000-4000-8000-0000000000"
        let lines = [
            fact("kcal_target-2026-11-22", "kcal_target", "Kalorien-Ziel", "kcal", "2250", at: nil),
            fact("protein_target_g-2026-11-22", "protein_target_g", "Protein-Ziel", "g", "152.5", at: nil),
            fact("first_meal-2026-11-22", "first_meal", "Erste Mahlzeit", "Uhrzeit", "435", at: "2026-11-22T07:15:20+01:00"),
            fact("caffeine_mg-\(uuid)01", "caffeine_mg", "Koffein", "mg", "80", at: "2026-11-22T08:10:00+01:00"),
            fact("fiber_g-2026-11-22", "fiber_g", "Ballaststoffe", "g", "17", at: "2026-11-22T12:40:00+01:00"),
            fact("saturated_fat_g-2026-11-22", "saturated_fat_g", "Gesättigte Fette", "g", "9.1", at: "2026-11-22T12:40:00+01:00"),
            fact("sodium_mg-2026-11-22", "sodium_mg", "Natrium", "mg", "1601", at: "2026-11-22T12:40:00+01:00"),
            fact("caffeine_mg-\(uuid)02", "caffeine_mg", "Koffein", "mg", "60", at: "2026-11-22T15:30:00+01:00"),
            fact("alcohol_g-\(uuid)12", "alcohol_g", "Alkohol", "g", "19.8", at: "2026-11-22T19:05:00+01:00"),
            fact("last_meal-2026-11-22", "last_meal", "Letzte Mahlzeit", "Uhrzeit", "1145", at: "2026-11-22T19:05:00+01:00"),
            fact("sugar_g-2026-11-22", "sugar_g", "Zucker", "g", "18.6", at: "2026-11-22T19:05:00+01:00"),
        ]
        // The table's figures and the checks sit among them, sorted by (at, id); check the new ones
        // in their order and the whole file's shape.
        let new = lines.compactMap { line in text.range(of: line)?.lowerBound }
        #expect(new.count == lines.count, "\(text)")
        #expect(new == new.sorted())
        #expect(text.contains(fact("nutrition_score-2026-11-22", "nutrition_score", "Ernährungswert", "", "74",
                                   at: "2026-11-22T20:30:00+01:00")))
        #expect(text.hasPrefix(#"{"day":"2026-11-22","facts":[{"id":"kcal_target-2026-11-22""#))
        #expect(text.hasSuffix(#"],"generatedAt":"2026-11-22T21:10:00+01:00","source":"nina","v":1}"#))

        // Another device fetches the same records in another order: the same bytes.
        let other = TemporaryFolder()
        let shuffled = Self.facts(Self.day.reversed(), days: [Self.today: Self.rule], scores: [Self.today: 74])
        try ThaliaExchangeWriter.sync(shuffled, source: ThaliaFeed.source, appFolder: other.app, today: Self.today, now: now,
                                      timeZone: Self.vienna)
        let again = try Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: other.app, day: Self.today))
        #expect(again == Data(text.utf8))
        // Thalia's reader takes every fact, skips none and counts only what it knows.
        let read = try ExchangeReader.dayFile(again, folder: "Nina", fileName: "2026-11-22.json").get()
        #expect(read.skipped.isEmpty)
        #expect(read.file.facts == facts[Self.today])
        #expect(read.file.facts.filter(\.isKnown).compactMap(\.metric).sorted() == ["carbs_g", "fat_g", "kcal", "protein_g"])
    }

    @Test func dayFilesStayTheSameWhenOnlyAHealthWeightChanges() throws {
        let folder = TemporaryFolder()
        let weighIn = ThaliaFeed.WeightRecord(id: "typed", day: Self.today, time: Self.time("2026-11-22T07:00:00+01:00"), kilograms: 78.2)
        let facts = Self.facts(Self.day, weights: [weighIn], days: [Self.today: Self.rule], scores: [Self.today: 74])
        #expect(try ThaliaExchangeWriter.sync(facts, source: ThaliaFeed.source, appFolder: folder.app, today: Self.today,
                                              now: Self.time("2026-11-22T21:00:00+01:00"), timeZone: Self.vienna))
        // Apple Health brings an earlier weigh-in (never stored in Nina – should one ever be marked,
        // it never counts): the same facts, no file written.
        let health = ThaliaFeed.WeightRecord(id: "health", day: Self.today, time: Self.time("2026-11-22T06:00:00+01:00"),
                                             kilograms: 77.1, isFromHealth: true)
        let withHealth = Self.facts(Self.day, weights: [weighIn, health], days: [Self.today: Self.rule], scores: [Self.today: 74])
        #expect(withHealth == facts)
        #expect(try !ThaliaExchangeWriter.sync(withHealth, source: ThaliaFeed.source, appFolder: folder.app, today: Self.today,
                                               now: Self.time("2026-11-22T22:00:00+01:00"), timeZone: Self.vienna))
    }

    @Test func aScoreOn62DaysAndNothingOlder() throws {
        var scores: [String: Int] = [:]
        for offset in 0...70 {
            if let day = BinisoftExchange.day(Self.today, adding: -offset) { scores[day] = 60 + offset % 30 }
        }
        let facts = Self.facts([], scores: scores)
        // Today and the 62 days before – the files' window.
        #expect(facts.count == BinisoftExchange.keepDays + 1)
        #expect(facts["2026-09-21"] != nil)
        #expect(facts["2026-09-20"] == nil)
        #expect(facts.values.allSatisfy { $0.count == 1 && $0.first?.metric == "nutrition_score" })
    }

    // MARK: source.json

    @Test func sourceRefsListTheNewMetricsAndTheScoreOnlyWhenShown() throws {
        let shown = ThaliaFeed.sourceRefs(score: true)
        #expect(shown == ThaliaFeed.refs)
        let extra = Array(shown.dropFirst(11))
        #expect(extra.map(\.id) == ["nutrition_score", "nutrition_final", "fiber_g", "sugar_g", "saturated_fat_g", "sodium_mg",
                                    "caffeine_mg", "alcohol_g", "first_meal", "last_meal", "kcal_target", "protein_target_g"])
        #expect(extra.allSatisfy { $0.kind == "metric" })
        #expect(extra.map(\.title) == ThaliaFeed.Extra.all.map(\.title))
        let hidden = ThaliaFeed.sourceRefs(score: false)
        #expect(hidden.count == shown.count - 2)
        #expect(!hidden.contains { $0.id == "nutrition_score" || $0.id == "nutrition_final" })
        #expect(hidden.map(\.id) == shown.map(\.id).filter { $0 != "nutrition_score" && $0 != "nutrition_final" })
        #expect(Array(hidden.prefix(11)) == Array(shown.prefix(11)))

        // Hiding the score rewrites source.json at once (the refs changed), on the same day.
        let now = Self.time("2026-11-22T08:00:00+01:00")
        let written = try BinisoftExchange.encode(ThaliaFeed.sourceInfo(appVersion: "1.9.0", now: now, timeZone: Self.vienna))
        let later = Self.time("2026-11-22T09:00:00+01:00")
        #expect(!ThaliaExchangeWriter.needsSourceWrite(ThaliaFeed.sourceInfo(appVersion: "1.9.0", now: later, timeZone: Self.vienna),
                                                       existing: written, today: Self.today, timeZone: Self.vienna))
        #expect(ThaliaExchangeWriter.needsSourceWrite(ThaliaFeed.sourceInfo(appVersion: "1.9.0", now: later, timeZone: Self.vienna,
                                                                            score: false),
                                                      existing: written, today: Self.today, timeZone: Self.vienna))
    }

    @Test func theMetricsHaveTheirAggregationAndUnit() {
        let metrics = Dictionary(uniqueKeysWithValues: ThaliaFeed.Extra.all.map { ($0.id, $0) })
        #expect(metrics["nutrition_score"]?.agg == .last)
        #expect(metrics["nutrition_score"]?.unit == "")
        #expect(metrics["nutrition_final"]?.agg == .last)
        #expect(metrics["nutrition_final"]?.unit == "")
        #expect(ThaliaFeed.Extra.scoreIDs == ["nutrition_score", "nutrition_final"])
        for id in ["fiber_g", "sugar_g", "saturated_fat_g", "alcohol_g"] { #expect(metrics[id]?.unit == "g", "\(id)") }
        for id in ["sodium_mg", "caffeine_mg"] { #expect(metrics[id]?.unit == "mg", "\(id)") }
        for id in ["fiber_g", "sugar_g", "saturated_fat_g", "sodium_mg", "caffeine_mg", "alcohol_g"] {
            #expect(metrics[id]?.agg == .sum, "\(id)")
        }
        for id in ["first_meal", "last_meal", "kcal_target", "protein_target_g"] { #expect(metrics[id]?.agg == .last, "\(id)") }
        #expect(metrics["first_meal"]?.unit == "Uhrzeit")
        #expect(metrics["kcal_target"]?.unit == "kcal")
        #expect(ThaliaFeed.clockMinutes(Self.time("2026-11-22T23:59:59.900+01:00"), timeZone: Self.vienna) == 1439)
        #expect(ThaliaFeed.clockMinutes(Self.time("2026-11-22T00:00:00+01:00"), timeZone: Self.vienna) == 0)
    }
}
