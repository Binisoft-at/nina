import Foundation
import Testing
@testable import NinaCore

// The nutrition score engine: the weights, reweighting when parts drop out, rest and training
// days, the alcohol cap, the gates and states (not yet, so far, final, not scored), no goals, a
// pause, vitamins and minerals (unknown is never low), variety, and that the same day always gives
// the same number. All numbers are made up.

/// EFSA's references without a sex or an age (the lower values), as the glue passes them.
let scoreReferences = NutritionScoreGlue.references(sex: .unspecified, age: nil)

/// A full, well-balanced day: 2,000 kcal on a 2,000 kcal target, everything listed. `micros`: every
/// vitamin and mineral at this share of its reference (nil: none listed), known from foods with
/// `microShare` of the kcal (default: `share`).
func scoreDay(_ timing: NutritionScoreInput.Timing = .over, energy: Double = 2_000, protein: Double? = 150, carbs: Double? = 250,
              fibre: Double? = 30, sugar: Double? = 60, saturated: Double? = 16, mono: Double? = 25, poly: Double? = 15,
              sodium: Double? = 2_000, alcohol: Double? = nil, share: Double = 1, targets: NutritionScoreInput.Targets? = nil,
              hasGoals: Bool = true, isPaused: Bool = false, isTraining: Bool = false, incomplete: Bool = false,
              meals: NutritionScoreInput.ProteinMealCount? = .init(reached: 4, count: 4),
              pattern: FoodPattern? = .balanced, wholeGrainGoal: Double = 90, micros: Double? = 1,
              microShare: Double? = nil) -> NutritionScoreInput {
    var nutrients: [NutritionScoreInput.Nutrient: NutritionScoreInput.Amount] = [:]
    let values: [(NutritionScoreInput.Nutrient, Double?)] = [
        (.protein, protein), (.carbs, carbs), (.fibre, fibre), (.sugar, sugar), (.saturatedFat, saturated), (.monoFat, mono),
        (.polyFat, poly), (.sodium, sodium), (.alcohol, alcohol),
    ]
    for (key, value) in values {
        if let value { nutrients[key] = NutritionScoreInput.Amount(value, share: share) }
    }
    var micronutrients: [NutritionScoreInput.Micronutrient: NutritionScoreInput.Amount] = [:]
    if let micros {
        // The amount eaten: the share of the reference times the share of the kcal that lists it.
        let known = microShare ?? share
        for (id, reference) in scoreReferences { micronutrients[id] = NutritionScoreInput.Amount(micros * reference * known, share: known) }
    }
    return NutritionScoreInput(timing: timing, isMarkedIncomplete: incomplete, energy: energy, nutrients: nutrients,
                               targets: targets ?? NutritionScoreInput.Targets(energy: 2_000, protein: 150, carbs: 250),
                               hasGoals: hasGoals, isPaused: isPaused, isTrainingDay: isTraining, proteinMeals: meals,
                               pattern: pattern, wholeGrainGoal: wholeGrainGoal, micronutrients: micronutrients,
                               references: scoreReferences)
}

extension FoodPattern {
    /// Seven days with every food group at its full-points line: 5 food groups on the day and a
    /// usual day, 20 different foods.
    static let balanced = FoodPattern(loggedDays: 7, tellingShare: 0.9, vegetableGrams: 240, fruitGrams: 160, wholeGrainGrams: 90,
                                      nutLegumeServings: 1, redMeatServings: 0, differentPlants: 30, differentFoods: 20,
                                      dayGroups: [.grains, .dairy, .meatFish, .vegetables, .fruit], usualGroups: 5)

    /// `balanced` with some of it changed.
    func with(_ change: (inout FoodPattern) -> Void) -> FoodPattern {
        var copy = self
        change(&copy)
        return copy
    }
}

@Suite("Nutrition score engine")
struct NutritionScoreEngineTests {
    @Test func theWeightsAddUpTo100() {
        let weights = NutritionWeights.nina
        #expect(weights.total == 100)
        // The owner's split: plan 40, food 60.
        #expect(weights.total(.plan) == 40)
        #expect(weights.total(.nutrients) + weights.total(.foods) == 60)
        #expect(weights.total(.nutrients) == 35 && weights.total(.foods) == 25)
        #expect(weights[.energy] == 14 && weights[.protein] == 16 && weights[.proteinMeals] == 5 && weights[.trainingFuel] == 5)
        #expect(weights[.fibre] == 9 && weights[.sugar] == 3 && weights[.saturatedFat] == 5 && weights[.sodium] == 5)
        #expect(weights[.fatQuality] == 3 && weights[.vegetables] == 5)
        #expect([NutritionScore.PartID.fruit, .wholeGrains, .nutsLegumes, .redMeat, .diversity].allSatisfy { weights[$0] == 3 })
        // The new parts: vitamins and minerals 10, variety 5.
        #expect(weights[.micronutrients] == 10 && weights[.variety] == 5)
        #expect(weights.freeSugar == 2 * weights[.sugar])
        // Every part has a weight; every part belongs to exactly one group.
        #expect(NutritionScore.PartID.allCases.allSatisfy { weights[$0] > 0 })
        #expect(NutritionScore.Group.allCases.flatMap(\.parts).count == NutritionScore.PartID.allCases.count)
        #expect(NutritionScore.PartID.micronutrients.group == .nutrients && NutritionScore.PartID.variety.group == .foods)
    }

    @Test func version1sFoodPartsWereScaledDownTo45() {
        let old = NutritionWeights.version1, new = NutritionWeights.nina
        #expect(old.total == 100 && old[.micronutrients] == 0 && old[.variety] == 0)
        let food = NutritionScore.PartID.allCases.filter { !$0.isPlan && $0 != .micronutrients && $0 != .variety }
        #expect(food.map { new[$0] }.reduce(0, +) == 45)
        #expect(food.map { old[$0] }.reduce(0, +) == 60)
        // Each × 0.75 in whole points (at most half a point off).
        for id in food { #expect(abs(new[id] - 0.75 * old[id]) <= 0.5, "\(id)") }
        // The plan's parts are untouched.
        for id in NutritionScore.Group.plan.parts { #expect(new[id] == old[id], "\(id)") }
        #expect(NutritionScoreEngine.version == 2)
    }

    @Test func aDayWithEverythingAtItsLineIs100() {
        // Saturated fat 7.2 % and a ratio of 2.5: all points; a training day judges fuel too.
        let score = NutritionScoreEngine.score(scoreDay(saturated: 16, mono: 25, poly: 15, isTraining: true))
        #expect(score.state == .final)
        #expect(score.coverage == 100)
        #expect(score.parts.count == 17)
        #expect(score.notJudged.isEmpty)
        #expect(score.rounded == 100)
        #expect(score.band == .excellent)
        #expect(score.confidence == .high)
        #expect(score.mostRoom == nil)
        #expect(score.parts.map(\.id) == NutritionScore.PartID.allCases)
    }

    @Test func partsThatCantBeJudgedDropOutAndTheRestCountMore() {
        // Today, no food groups: only the day's nutrients and the vitamins (35 points). Fiber at
        // 7.75 g per 1,000 kcal is 50.
        let score = NutritionScoreEngine.score(scoreDay(.running, fibre: 15.5, pattern: nil))
        #expect(score.state == .soFar)
        #expect(score.coverage == 35)
        let fibre = score.part(.fibre)
        #expect(fibre?.quality == 50)
        #expect(abs((fibre?.maxPoints ?? 0) - 9.0 / 35 * 100) < 1e-9)
        #expect(abs((fibre?.points ?? 0) - 4.5 / 35 * 100) < 1e-9)
        let expected: Double = (9.0 * 50 + 26.0 * 100) / 35.0
        #expect(abs((score.value ?? 0) - expected) < 1e-9)
        // The parts' points add up to the score, and their shares to 100.
        #expect(abs(score.parts.map(\.points).reduce(0, +) - (score.value ?? 0)) < 1e-9)
        #expect(abs(score.parts.map(\.maxPoints).reduce(0, +) - 100) < 1e-9)
        #expect(score.skip(.vegetables) == .fewDays)
        #expect(score.skip(.energy) == .dayRunning)
    }

    @Test func restDaysLeaveTrainingFuelOutAndTrainingDaysJudgeIt() {
        let rest = NutritionScoreEngine.score(scoreDay(carbs: 150))
        #expect(rest.part(.trainingFuel) == nil)
        #expect(rest.skip(.trainingFuel) == .restDay)
        #expect(rest.coverage == 95)
        let training = NutritionScoreEngine.score(scoreDay(carbs: 175, isTraining: true))
        // 175 of 250 g is 70 %: halfway between 50 % and 90 %.
        #expect(abs((training.part(.trainingFuel)?.quality ?? 0) - 50) < 1e-9)
        #expect(training.coverage == 100)
        let noTarget = NutritionScoreEngine.score(scoreDay(targets: .init(energy: 2_000, protein: 150, carbs: 0), isTraining: true))
        #expect(noTarget.skip(.trainingFuel) == .noCarbTarget)
    }

    @Test func trainingDaysAllowMoreSalt() {
        // 2,920 mg at 2,000 kcal: 1,460 mg per 1,000 kcal (60) on a rest day; 2,460 → 1,230 (about 85.6) after training.
        let rest = NutritionScoreEngine.score(scoreDay(sodium: 2_920))
        let training = NutritionScoreEngine.score(scoreDay(sodium: 2_920, isTraining: true))
        #expect(abs((rest.part(.sodium)?.quality ?? 0) - 60) < 1e-9)
        #expect(abs((training.part(.sodium)?.quality ?? 0) - (2_000 - 1_230) / 900.0 * 100) < 1e-9)
        let sodiumGoal: Double = 1_100 * 2 + 460
        #expect(abs((training.part(.sodium)?.goal ?? 0) - sodiumGoal) < 1e-9)
    }

    @Test func alcoholTakesPointsOffUpTo15() {
        let base = NutritionScoreEngine.score(scoreDay(isTraining: true))
        let glass = NutritionScoreEngine.score(scoreDay(alcohol: 20, isTraining: true))
        #expect(abs(glass.alcoholPoints - 6) < 1e-9)
        #expect(abs((base.value ?? 0) - (glass.value ?? 0) - 6) < 1e-9)
        let lots = NutritionScoreEngine.score(scoreDay(alcohol: 120, isTraining: true))
        #expect(lots.alcoholPoints == 15)
        #expect(lots.rounded == 85)
        #expect(lots.alcoholGrams == 120)
        // Never below 0.
        // 1,200 of 2,000 kcal (enough logged, 40 % off the target), little of anything else.
        let low = NutritionScoreEngine.score(scoreDay(energy: 1_200, protein: 40, fibre: 4, sugar: 200, saturated: 40, sodium: 6_000,
                                                      alcohol: 200, meals: .init(reached: 0, count: 4),
                                                      pattern: FoodPattern(loggedDays: 7, tellingShare: 1, redMeatServings: 3),
                                                      micros: 0.2))
        #expect(low.value == 0)
        #expect(low.state == .final)
    }

    // MARK: Gates and states

    @Test func todayUnderAThirdIsNotYet() {
        let score = NutritionScoreEngine.score(scoreDay(.running, energy: 600, protein: 40))
        #expect(score.state == .notYet)
        #expect(score.value == nil)
        #expect(score.needed == 667)
        #expect(score.left == NutritionScore.Left(energy: 1_400, protein: 110))
        // Nothing logged yet today is also "not yet", never "not scored".
        #expect(NutritionScoreEngine.score(scoreDay(.running, energy: 0)).state == .notYet)
    }

    @Test func todayMarkedIncompleteHasNoScoreSoFar() {
        // "Log Is Incomplete" on today: the person says the log isn't the day – no "so far" either.
        let score = NutritionScoreEngine.score(scoreDay(.running, energy: 1_500, incomplete: true))
        #expect(score.state == .notScored(.markedIncomplete))
        #expect(score.value == nil)
        #expect(score.parts.isEmpty)
        // What is left of the plan still shows.
        #expect(score.left == NutritionScore.Left(energy: 500, protein: 0))
        #expect(NutritionScoreCopy.headline(score) == "Not scored – the day is marked as incomplete")
        #expect(HeraScoreFile.entry(day: DayKey(year: 2030, month: 3, day: 14), score) == nil)
    }

    @Test func todayFromAThirdOnIsSoFarWithThePlanAsLeft() {
        let score = NutritionScoreEngine.score(scoreDay(.running, energy: 700, protein: 60))
        #expect(score.state == .soFar)
        #expect(score.left == NutritionScore.Left(energy: 1_300, protein: 90))
        for id in NutritionScore.Group.plan.parts where id != .trainingFuel {
            #expect(score.skip(id) == .dayRunning)
        }
        #expect(score.skip(.trainingFuel) == .restDay)
        #expect(score.coverage == 60)
        #expect(score.confidence == .low)
    }

    @Test func theSoFarGateWithAndWithoutFoodGroups() {
        // Without food groups and without healthy fats (own foods often lack mono/poly fat): 32 points, a score.
        let noFats = NutritionScoreEngine.score(scoreDay(.running, mono: nil, poly: nil, pattern: nil))
        #expect(noFats.coverage == 32)
        #expect(noFats.state == .soFar)
        // A usual label – fiber, sugar, saturated fat and salt, no vitamins: 22 points, still a score.
        let label = NutritionScoreEngine.score(scoreDay(.running, mono: nil, poly: nil, pattern: nil, micros: nil))
        #expect(label.coverage == 22)
        #expect(label.state == .soFar)
        #expect(label.skip(.micronutrients) == .fewMicronutrients)
        // Fiber, sugar and saturated fat: 17 – too few facts.
        let three = NutritionScoreEngine.score(scoreDay(.running, mono: nil, poly: nil, sodium: nil, pattern: nil, micros: nil))
        #expect(three.coverage == 17)
        #expect(three.state == .notScored(.fewFacts))
        #expect(three.value == nil)
        // Fiber, sugar and the vitamins: 22, a score.
        let vitamins = NutritionScoreEngine.score(scoreDay(.running, saturated: nil, mono: nil, poly: nil, sodium: nil, pattern: nil))
        #expect(vitamins.coverage == 22)
        #expect(vitamins.state == .soFar)
        // With the food groups, sugar alone is enough (3 + 25).
        let groups = NutritionScoreEngine.score(scoreDay(.running, fibre: nil, saturated: nil, mono: nil, poly: nil, sodium: nil,
                                                         micros: nil))
        #expect(groups.coverage == 28)
        #expect(groups.state == .soFar)
    }

    @Test func aPastDayNeedsHalfItsTargetAndFortyPoints() {
        let little = NutritionScoreEngine.score(scoreDay(energy: 999))
        #expect(little.state == .notScored(.tooLittleLogged))
        #expect(little.needed == 1_000)
        // Exactly half is DaySummary's "enough".
        #expect(NutritionScoreEngine.score(scoreDay(energy: 1_000)).state == .final)
        #expect(NutritionScoreEngine.score(scoreDay(incomplete: true)).state == .notScored(.markedIncomplete))
        #expect(NutritionScoreEngine.score(scoreDay(energy: 0)).state == .notScored(.nothingLogged))
        #expect(NutritionScoreEngine.score(scoreDay(.ahead)).state == .notScored(.dayAhead))
        // Only the nutrients and no goals: 35 points, not enough for a final score.
        let few = NutritionScoreEngine.score(scoreDay(hasGoals: false, pattern: nil))
        #expect(few.coverage == 35)
        #expect(few.state == .notScored(.fewFacts))
        // The parts that were judged are still there to explain it.
        #expect(few.parts.count == 6)
    }

    @Test func withoutGoalsThePlanPartsAreNotJudged() {
        let score = NutritionScoreEngine.score(scoreDay(energy: 3_400, protein: 20, hasGoals: false))
        #expect(score.state == .final)
        #expect(score.coverage == 60)
        for id in NutritionScore.Group.plan.parts { #expect(score.skip(id) == .noGoals) }
        #expect(score.left == nil)
        // The gates use the targets the day has (the standard ones): 3,400 is above half of 2,000.
        #expect(NutritionScoreEngine.score(scoreDay(.running, energy: 900, hasGoals: false)).left == nil)
    }

    @Test func aPausedDayLeavesThePlanOut() {
        let score = NutritionScoreEngine.score(scoreDay(energy: 2_900, isPaused: true))
        #expect(score.state == .final)
        for id in NutritionScore.Group.plan.parts { #expect(score.skip(id) == .paused) }
        #expect(score.part(.energy) == nil)
        #expect(NutritionScoreEngine.score(scoreDay(.running, energy: 900, isPaused: true)).left == nil)
    }

    @Test func energyIsSymmetricAroundTheTarget() {
        let over = NutritionScoreEngine.score(scoreDay(energy: 2_500)).part(.energy)
        let under = NutritionScoreEngine.score(scoreDay(energy: 1_500)).part(.energy)
        #expect(over?.quality == under?.quality)
        #expect(abs((over?.quality ?? 0) - 50) < 1e-9)
        #expect(over?.roomKey == "energy.over")
        #expect(under?.roomKey == "energy.under")
        #expect(over?.measured == 500)
        // Inside the band: all points.
        #expect(NutritionScoreEngine.score(scoreDay(energy: 2_200)).part(.energy)?.quality == 100)
    }

    @Test func proteinMealsCountUpToThePlansNumber() {
        #expect(NutritionScoreEngine.score(scoreDay(meals: .init(reached: 3, count: 4))).part(.proteinMeals)?.quality == 75)
        #expect(NutritionScoreEngine.score(scoreDay(meals: .init(reached: 6, count: 4))).part(.proteinMeals)?.quality == 100)
        let none = NutritionScoreEngine.score(scoreDay(meals: nil))
        #expect(none.skip(.proteinMeals) == .noProteinMealGoal)
        #expect(NutritionScoreEngine.score(scoreDay(meals: .init(reached: 2, count: 0))).skip(.proteinMeals) == .noProteinMealGoal)
    }

    @Test func aNutrientNeeds80PercentOfTheEnergyAndIsScaledUp() {
        let below = NutritionScoreEngine.score(scoreDay(.running, share: 0.79))
        #expect(below.part(.fibre) == nil)
        #expect(below.skip(.fibre) == .fewFacts)
        // 80 %: 10 g of fiber stand for 12.5 g, which is 6.25 g per 1,000 kcal.
        let enough = NutritionScoreEngine.score(scoreDay(.running, fibre: 10, share: 0.8))
        #expect(abs((enough.part(.fibre)?.amount ?? 0) - 12.5) < 1e-9)
        #expect(abs((enough.part(.fibre)?.measured ?? 0) - 6.25) < 1e-9)
        // The plan parts compare the plain amount (as Today's ring and Adherence do).
        let protein = NutritionScoreEngine.score(scoreDay(protein: 135, share: 0.9)).part(.protein)
        #expect(protein?.amount == 135)
        #expect(abs((protein?.quality ?? 0) - 90) < 1e-9)
        // Under 80 %, protein that already reaches the target is reached anyway (a quick "500 kcal"
        // entry can only add to it); short of it, the part can't be told.
        let reached = NutritionScoreEngine.score(scoreDay(protein: 160, share: 0.6, pattern: .balanced))
        #expect(reached.part(.protein)?.quality == 100)
        #expect(reached.part(.fibre) == nil)
        let short = NutritionScoreEngine.score(scoreDay(protein: 120, share: 0.6, pattern: .balanced))
        #expect(short.part(.protein) == nil)
        #expect(short.skip(.protein) == .fewFacts)
        let fuel = NutritionScoreEngine.score(scoreDay(carbs: 260, share: 0.6, isTraining: true, pattern: .balanced))
        #expect(fuel.part(.trainingFuel)?.quality == 100)
    }

    @Test func freeSugarCountsDoubleWhenKnown() {
        var input = scoreDay(.running, pattern: nil)
        input.nutrients[.freeSugar] = NutritionScoreInput.Amount(50)
        let score = NutritionScoreEngine.score(input)
        // 10 % of the energy from free sugar is 75, with 6 points instead of 3.
        #expect(score.part(.sugar)?.weight == 6)
        #expect(score.part(.sugar)?.quality == 75)
        #expect(score.part(.sugar)?.roomKey == "sugar.free")
        #expect(score.coverage == 38)
    }

    @Test func healthyFatsNeedTheSaturatedFat() {
        let none = NutritionScoreEngine.score(scoreDay(saturated: nil))
        #expect(none.part(.fatQuality) == nil)
        #expect(none.skip(.fatQuality) == .fewFacts)
        let noSaturated = NutritionScoreEngine.score(scoreDay(saturated: 0, mono: 20, poly: 10))
        #expect(noSaturated.part(.fatQuality)?.quality == 100)
        // 1.85 times as much unsaturated: 50.
        let half = NutritionScoreEngine.score(scoreDay(saturated: 20, mono: 25, poly: 12))
        #expect(abs((half.part(.fatQuality)?.quality ?? 0) - 50) < 1e-9)
    }

    @Test func foodGroupsNeedThreeDaysAndSixtyPercent() {
        let twoDays = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern(loggedDays: 2, tellingShare: 1, vegetableGrams: 300)))
        #expect(NutritionScore.Group.foods.parts.allSatisfy { twoDays.skip($0) == .fewDays })
        let vague = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern(loggedDays: 7, tellingShare: 0.59, vegetableGrams: 300)))
        #expect(NutritionScore.Group.foods.parts.allSatisfy { vague.skip($0) == .fewFoodGroups })
        let enough = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern(loggedDays: 3, tellingShare: 0.6, vegetableGrams: 120,
                                                                            redMeatServings: 0.75)))
        #expect(enough.part(.vegetables)?.quality == 50)
        #expect(enough.part(.redMeat)?.quality == 50)
        #expect(enough.part(.redMeat)?.goal == nil)
        #expect(enough.part(.diversity)?.quality == 0)
        // Women: 75 g of whole grain for all points.
        let women = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern(loggedDays: 7, tellingShare: 1, wholeGrainGrams: 75),
                                                        wholeGrainGoal: 75))
        #expect(women.part(.wholeGrains)?.quality == 100)
    }

    @Test func theMostRoomIsThePartThatLeftTheMostPoints() {
        // Fiber at 50 leaves 4.5 of 9 points; vegetables at 50 leave 2.5 of 5.
        let pattern = FoodPattern.balanced.with { $0.vegetableGrams = 120 }
        let score = NutritionScoreEngine.score(scoreDay(fibre: 15.5, pattern: pattern))
        #expect(score.mostRoom?.id == .fibre)
        #expect(score.part(.vegetables)?.roomKey == "vegetables")
        // From 85 on there is no tip.
        let fine = NutritionScoreEngine.score(scoreDay(fibre: 24))
        #expect((fine.part(.fibre)?.quality ?? 0) >= 85)
        #expect(fine.part(.fibre)?.roomKey == nil)
    }

    @Test func bandsAreOnTheNumberShown() {
        #expect(NutritionScore.Band(value: 80) == .excellent)
        #expect(NutritionScore.Band(value: 79) == .good)
        #expect(NutritionScore.Band(value: 65) == .good)
        #expect(NutritionScore.Band(value: 64) == .fair)
        #expect(NutritionScore.Band(value: 50) == .fair)
        #expect(NutritionScore.Band(value: 49) == .roomToGrow)
        let score = NutritionScore(state: .final, value: 79.6)
        #expect(score.rounded == 80)
        #expect(score.band == .excellent)
    }

    @Test func confidenceFollowsTheJudgedPoints() {
        #expect(NutritionScoreEngine.score(scoreDay(isTraining: true)).confidence == .high)
        #expect(NutritionScoreEngine.score(scoreDay(pattern: nil)).confidence == .medium)
        #expect(NutritionScoreEngine.score(scoreDay(hasGoals: false)).confidence == .medium)
        #expect(NutritionScoreEngine.score(scoreDay(.running)).confidence == .low)
        #expect(NutritionScore(state: .final, value: 70, coverage: 45).confidence == .low)
    }

    @Test func theSameDayAlwaysGivesTheSameScore() {
        let inputs = [scoreDay(), scoreDay(.running, energy: 1_234, fibre: 9, share: 0.83), scoreDay(alcohol: 13, isTraining: true),
                      scoreDay(energy: 2_777, protein: 99, hasGoals: false)]
        for input in inputs {
            let first = NutritionScoreEngine.score(input)
            for _ in 0..<20 { #expect(NutritionScoreEngine.score(input) == first) }
        }
    }

    @Test func brokenNumbersNeverTrap() {
        let score = NutritionScoreEngine.score(scoreDay(energy: .nan, protein: .infinity, fibre: -3, share: .nan))
        #expect(score.state == .notScored(.nothingLogged))
        let target = NutritionScoreEngine.score(scoreDay(.running, energy: 900, targets: .init(energy: .nan)))
        // Without a usable target the gates use 2,000 kcal.
        #expect(target.state == .soFar)
        #expect(target.left?.energy == nil)
    }
}
