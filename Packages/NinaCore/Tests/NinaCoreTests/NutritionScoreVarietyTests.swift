import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

// The nutrition score's "Variety" (score version 2): the mean of the day's food groups (1 nothing,
// 5 all points) and the different foods of the 7 days (5 nothing, 20 all). A past day reads its
// own groups; today its groups so far, never fewer than a usual day of the 7 days before; groups
// nobody can tell leave that half out; the week's food rules (3 days, 60 %) apply; the sheet and
// Ask Nina name the groups that would add one. Made-up numbers.

@Suite("Nutrition score: variety")
struct NutritionScoreVarietyTests {
    private func variety(_ timing: NutritionScoreInput.Timing = .over, _ change: (inout FoodPattern) -> Void) -> NutritionScore {
        NutritionScoreEngine.score(scoreDay(timing, energy: timing == .running ? 1_200 : 2_000, pattern: FoodPattern.balanced.with(change)))
    }

    @Test func theCurves() {
        #expect(ScoreCurve.foodGroups(1) == 0)
        #expect(ScoreCurve.foodGroups(3) == 50)
        #expect(ScoreCurve.foodGroups(5) == 100)
        #expect(ScoreCurve.foodGroups(8) == 100)
        #expect(ScoreCurve.differentFoods(5) == 0)
        #expect(ScoreCurve.differentFoods(12.5) == 50)
        #expect(ScoreCurve.differentFoods(20) == 100)
        #expect(ScoreCurve.differentFoods(45) == 100)
    }

    @Test func aPastDayReadsItsOwnGroupsAndTheWeeksFoods() {
        let score = variety {
            $0.dayGroups = [.grains, .dairy, .meatFish]
            $0.differentFoods = 12.5
        }
        let part = score.part(.variety)
        #expect(part?.quality == 50)
        #expect(part?.weight == 5)
        #expect(part?.measured == 12.5 && part?.amount == 12.5 && part?.goal == 20)
        #expect(score.variety?.groups == 3)
        #expect(score.variety?.isUsualDay == false)
        #expect(score.variety?.missingGroups == [.pulses, .nutsSeeds, .eggs, .vegetables, .fruit])
        // A tie: the foods' tip; fewer groups than foods: the groups' tip.
        #expect(part?.roomKey == "variety.foods")
        let groups = variety {
            $0.dayGroups = [.grains, .dairy, .meatFish]
            $0.differentFoods = 20
        }
        #expect(groups.part(.variety)?.quality == 75)
        #expect(groups.part(.variety)?.roomKey == "variety.groups")
        // Everything there: all points, no tip.
        #expect(NutritionScoreEngine.score(scoreDay()).part(.variety)?.quality == 100)
        #expect(NutritionScoreEngine.score(scoreDay()).part(.variety)?.roomKey == nil)
    }

    @Test func todayCountsItsGroupsSoFarNeverFewerThanAUsualDay() {
        // Two groups by lunch, a usual day has 4.5: today reads 4.5 – a morning isn't punished.
        let morning = variety(.running) {
            $0.dayGroups = [.grains, .dairy]
            $0.usualGroups = 4.5
        }
        #expect(morning.state == .soFar)
        #expect(morning.variety?.groups == 4.5)
        #expect(morning.variety?.isUsualDay == true)
        #expect(abs((morning.part(.variety)?.quality ?? 0) - (87.5 + 100) / 2) < 1e-9)
        // The same groups on a past day are the day's.
        let past = variety {
            $0.dayGroups = [.grains, .dairy]
            $0.usualGroups = 4.5
        }
        #expect(past.variety?.groups == 2 && past.variety?.isUsualDay == false)
        #expect(abs((past.part(.variety)?.quality ?? 0) - (25 + 100) / 2) < 1e-9)
        // More than a usual day today: today's own.
        let good = variety(.running) {
            $0.dayGroups = [.grains, .dairy, .fruit, .vegetables, .eggs, .pulses]
            $0.usualGroups = 4
        }
        #expect(good.variety?.groups == 6 && good.variety?.isUsualDay == false)
        // Today's groups unknown so far: a usual day stands in.
        let unknown = variety(.running) {
            $0.dayGroups = nil
            $0.usualGroups = 4
        }
        #expect(unknown.variety?.groups == 4 && unknown.variety?.isUsualDay == true)
    }

    @Test func groupsNobodyCanTellLeaveThatHalfOut() {
        let score = variety {
            $0.dayGroups = nil
            $0.usualGroups = nil
            $0.differentFoods = 12.5
        }
        #expect(score.part(.variety)?.quality == 50)
        #expect(score.variety?.groups == nil)
        #expect(score.variety?.missingGroups == [])
        #expect(score.part(.variety)?.roomKey == "variety.foods")
    }

    @Test func varietyFollowsTheWeeksFoodRules() {
        let early = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern.balanced.with { $0.loggedDays = 2 }))
        #expect(early.skip(.variety) == .fewDays)
        #expect(early.variety == nil)
        let vague = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern.balanced.with { $0.tellingShare = 0.5 }))
        #expect(vague.skip(.variety) == .fewFoodGroups)
        #expect(NutritionScoreEngine.score(scoreDay(pattern: nil)).skip(.variety) == .fewDays)
    }

    @Test func aMonotoneWeekCostsAtMostVarietysFivePoints() {
        let full = NutritionScoreEngine.score(scoreDay(isTraining: true))
        let monotone = NutritionScoreEngine.score(scoreDay(isTraining: true, pattern: FoodPattern.balanced.with {
            $0.dayGroups = [.grains]
            $0.differentFoods = 4
        }))
        #expect(monotone.part(.variety)?.quality == 0)
        #expect(abs((full.value ?? 0) - (monotone.value ?? 0) - 5) < 1e-9)
    }

    @Test func thePatternKeepsItsGroupsInOrder() {
        let pattern = FoodPattern(loggedDays: 3, tellingShare: 1, dayGroups: [.fruit, .grains, .fruit, .eggs], usualGroups: Double.nan)
        #expect(pattern.dayGroups == [.grains, .eggs, .fruit])
        #expect(pattern.usualGroups == nil)
        #expect(FoodPattern(loggedDays: 3, tellingShare: 1, differentFoods: -4).differentFoods == 0)
    }

    // MARK: On screen and for Ask Nina

    @Test func theSheetSaysTheGroupsAndWhatWouldAddOne() {
        let past = variety {
            $0.dayGroups = [.grains, .dairy, .meatFish]
            $0.differentFoods = 14
        }
        guard let part = past.part(.variety) else {
            Issue.record("variety is judged")
            return
        }
        #expect(abs(part.quality - 55) < 1e-9)
        #expect(NutritionScoreCopy.value(part) == "14 different foods in 7 days")
        #expect(NutritionScoreCopy.value(part, of: past) == "3 food groups · 14 different foods in 7 days")
        // Plants first.
        #expect(NutritionScoreCopy.detail(part, of: past) == "Vegetables, fruit or beans & lentils would add a group.")
        #expect(NutritionScoreCopy.roomLine(past)
            == "Variety: 3 food groups – grains, vegetables, fruit, dairy and a protein food make a varied day.")
        let row = NutritionScoreDisplay.sections(past).flatMap(\.rows).first { $0.id == .variety }
        #expect(row?.value == "3 food groups · 14 different foods in 7 days")
        #expect(row?.detail == "Vegetables, fruit or beans & lentils would add a group.")

        // Today with fewer groups than a usual day so far: it says whose groups it read.
        let morning = variety(.running) {
            $0.dayGroups = [.grains, .vegetables]
            $0.usualGroups = 4.2
        }
        if let part = morning.part(.variety) {
            #expect(NutritionScoreCopy.value(part, of: morning) == "4 food groups on a usual day · 20 different foods in 7 days")
            #expect(NutritionScoreCopy.detail(part, of: morning) == "Fruit, beans & lentils or nuts & seeds would add a group.")
        }
        let lunch = variety(.running) {
            $0.dayGroups = [.grains, .vegetables, .fruit, .dairy, .eggs, .meatFish]
            $0.usualGroups = 4.2
        }
        if let part = lunch.part(.variety) {
            #expect(NutritionScoreCopy.value(part, of: lunch) == "6 food groups so far · 20 different foods in 7 days")
            #expect(NutritionScoreCopy.detail(part, of: lunch) == nil)
        }
        // Groups unknown: only the foods.
        let vague = variety {
            $0.dayGroups = nil
            $0.usualGroups = nil
            $0.differentFoods = 12
        }
        if let part = vague.part(.variety) {
            #expect(NutritionScoreCopy.value(part, of: vague) == "12 different foods in 7 days")
            #expect(NutritionScoreCopy.detail(part, of: vague) == nil)
        }
        #expect(NutritionScoreCopy.about(.variety).contains("Source:"))
    }

    @Test func askNinaGetsTheGroupsAndTheFoods() {
        let calendar = AITestData.calendar, today = AITestData.today
        let past = variety {
            $0.dayGroups = [.grains, .dairy, .meatFish]
            $0.differentFoods = 14
        }
        let answer = AIAssistant.nutritionScore(past, day: today.adding(days: -1, calendar: calendar), today: today, week: nil,
                                                calendar: calendar)
        let facts = answer["variety"]
        #expect(facts?["food_groups_of_the_day"] == .array([.string("grains"), .string("dairy"), .string("meat & fish")]))
        #expect(facts?["missing_groups"]?.arrayValue?.count == 5)
        #expect(facts?["groups_on_a_usual_day"] == .number(5))
        #expect(facts?["different_foods_in_7_days"] == .number(14))
        #expect(facts?["full_points_at"] == .string("5 food groups a day and 20 different foods in 7 days"))
        let part = answer["parts"]?.arrayValue?.first { $0["id"] == .string("variety") }
        #expect(part?["measured"] == .string("3 food groups · 14 different foods in 7 days"))
        #expect(part?["detail"] == .string("Vegetables, fruit or beans & lentils would add a group."))
        #expect(part?["tip"] == .string(NutritionScoreCopy.room("variety.groups")))
        // Groups unknown: said in words; no variety at all before 3 logged days.
        let vague = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern.balanced.with { $0.dayGroups = nil }))
        let unknown = AIAssistant.nutritionScore(vague, day: today.adding(days: -1, calendar: calendar), today: today, week: nil,
                                                 calendar: calendar)["variety"]
        #expect(unknown?["food_groups_of_the_day"]?.stringValue?.hasPrefix("unknown") == true)
        #expect(unknown?["missing_groups"] == nil)
        let early = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern.balanced.with { $0.loggedDays = 2 }))
        #expect(AIAssistant.nutritionScore(early, day: today, today: today, week: nil, calendar: calendar)["variety"] == nil)
    }
}
