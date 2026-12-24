import Foundation

/// The nutrition score of one day (`NutritionScore`): Σ weight × quality ÷ Σ weight over the parts
/// that can be judged, minus the alcohol deduction, 0–100.
///
/// - Today ("so far"): from a third of the kcal target on. Only the food is judged (nutrients per
///   1,000 kcal or as a share of the energy, so half a day can be read, and the food groups of the
///   7 days before); energy, protein, protein per meal and training fuel wait for the end of the day
///   and show as "left". Needs 22 judged points (about 40 % of what a running day can judge).
/// - A past day ("final"): DaySummary's rule – logged, not marked incomplete, at least half the
///   kcal target – and 40 judged points.
/// - A day marked "Log Is Incomplete" (today included) and anything else has no score ("not
///   scored"), never 0.
///
/// The plan parts need goals and no pause. Pure and deterministic: the same input gives the same
/// number on every device.
public enum NutritionScoreEngine {
    /// Rises when the calculation changes (Hera's file then rewrites every day).
    public static let version = 1
    /// Today's score starts at a third of the kcal target (as Hera's).
    public static let startShare = 1.0 / 3
    /// A past day counts from half its kcal target (DaySummary's "not enough logged" line).
    public static let completeShare = 0.5
    /// Judged points a final score needs.
    public static let minimumPoints = 40.0
    /// Judged points today's score needs: about 40 % of the 60 a running day can judge, so the
    /// nutrients of a usual label give a score before the evening even without the food groups.
    public static let minimumPointsSoFar = 22.0
    /// A nutrient counts when foods carrying at least this share of the kcal list it.
    public static let minimumKnownShare = 0.8
    /// The gates' kcal without a target.
    public static let referenceEnergy = 2_000.0
    /// mg of sodium allowed on top on a training day: about an hour of sweat (Nina knows no duration).
    public static let trainingSodium = 460.0
    /// Points off per g of alcohol, at most 15 (Hera's rule).
    public static let alcoholPerGram = 0.3
    public static let alcoholMaximum = 15.0
    /// From this quality on a part has no tip: nothing worth changing.
    public static let tipBelow = 85.0

    public static func score(_ input: NutritionScoreInput, weights: NutritionWeights = .nina) -> NutritionScore {
        let target = positive(input.targets.energy) ?? referenceEnergy
        let energy = usable(input.energy) ?? 0
        let alcohol = usable(input.nutrients[.alcohol]?.value) ?? 0
        var result = NutritionScore(state: .notYet, alcoholGrams: alcohol, energy: energy)

        switch input.timing {
        case .ahead:
            result.state = .notScored(.dayAhead)
            return result
        case .running:
            result.left = left(input, energy: energy)
            // Marked "Log Is Incomplete" today too: the person says the log isn't the day, so
            // there is no score so far either (as Your day and Hera read such a day).
            guard !input.isMarkedIncomplete else {
                result.state = .notScored(.markedIncomplete)
                return result
            }
            guard energy > 0, energy >= target * startShare else {
                result.state = .notYet
                result.needed = (target * startShare).rounded(.up)
                return result
            }
        case .over:
            guard energy > 0 else {
                result.state = .notScored(.nothingLogged)
                return result
            }
            guard !input.isMarkedIncomplete else {
                result.state = .notScored(.markedIncomplete)
                return result
            }
            // DaySummary's rule, to the kcal: under half the goal is "not enough logged".
            guard energy >= target * completeShare else {
                result.state = .notScored(.tooLittleLogged)
                result.needed = (target * completeShare).rounded(.up)
                return result
            }
        }

        let whole = input.timing == .over
        let judged = judge(input, energy: energy, whole: whole, weights: weights)
        let coverage = judged.found.map(\.weight).reduce(0, +)
        result.coverage = coverage
        result.notJudged = judged.skipped
        result.parts = judged.found.map { found in
            let share = coverage > 0 ? found.weight / coverage * 100 : 0
            return NutritionScore.Part(id: found.id, quality: found.quality, weight: found.weight, maxPoints: share,
                                       points: share * found.quality / 100, measured: found.measured, amount: found.amount,
                                       goal: found.goal, roomKey: found.quality < tipBelow ? found.roomKey : nil)
        }
        guard coverage + 1e-9 >= (whole ? minimumPoints : minimumPointsSoFar) else {
            result.state = .notScored(.fewFacts)
            return result
        }
        let raw = result.parts.map(\.points).reduce(0, +)
        result.alcoholPoints = min(alcoholMaximum, alcoholPerGram * alcohol)
        result.value = min(100, max(0, raw - result.alcoholPoints))
        result.state = whole ? .final : .soFar
        return result
    }

    // MARK: Parts

    private struct Found {
        var id: NutritionScore.PartID
        var quality: Double
        var weight: Double
        var measured: Double
        var amount: Double
        var goal: Double?
        var roomKey: String
    }

    /// Every part's quality, or why it can't be judged, in `PartID` order.
    private static func judge(_ input: NutritionScoreInput, energy: Double, whole: Bool,
                              weights: NutritionWeights) -> (found: [Found], skipped: [NutritionScore.NotJudged]) {
        var found: [Found] = []
        var skipped: [NutritionScore.NotJudged] = []
        let thousands = energy / 1_000

        func add(_ id: NutritionScore.PartID, _ quality: Double, measured: Double, amount: Double, goal: Double?,
                 weight: Double? = nil, room: String? = nil) {
            let points = weight ?? weights[id]
            guard points > 0 else { return }
            found.append(Found(id: id, quality: min(100, max(0, quality)), weight: points, measured: measured, amount: amount,
                               goal: goal, roomKey: room ?? id.rawValue))
        }
        func skip(_ id: NutritionScore.PartID, _ reason: NutritionScore.Skip) {
            guard weights[id] > 0 else { return }
            skipped.append(NutritionScore.NotJudged(id: id, reason: reason))
        }
        /// A nutrient's total for the day, scaled up for the foods that don't list it; nil below 80 %.
        func known(_ nutrient: NutritionScoreInput.Nutrient) -> Double? {
            guard let amount = input.nutrients[nutrient], let value = usable(amount.value) else { return nil }
            let share = amount.share.isFinite ? amount.share : 0
            guard share + 1e-9 >= minimumKnownShare else { return nil }
            return value / min(1, share)
        }
        /// The plain eaten amount when enough foods list it (the plan parts compare it unscaled,
        /// as Today's rings and Adherence do) – or when it already reaches `target`: the foods that
        /// don't list it can only add to it, so the part is reached either way.
        func eaten(_ nutrient: NutritionScoreInput.Nutrient, target: Double) -> Double? {
            guard let value = usable(input.nutrients[nutrient]?.value) else { return nil }
            return known(nutrient) != nil || value + 1e-9 >= target ? value : nil
        }

        // Your plan.
        let planSkip: NutritionScore.Skip? = !input.hasGoals ? .noGoals : input.isPaused ? .paused : !whole ? .dayRunning : nil
        let targets = input.targets
        if let reason = planSkip {
            for id in NutritionScore.Group.plan.parts {
                skip(id, id == .trainingFuel && !input.isTrainingDay && reason == .dayRunning ? .restDay : reason)
            }
        } else {
            if let target = positive(targets.energy) {
                let off = abs(energy - target)
                // Adherence's band, with its tolerance: in the band is all points.
                let quality = off <= ScoreCurve.energyBand(target: target) + 1e-9 ? 100 : ScoreCurve.energy(target: target)(off)
                add(.energy, quality, measured: off, amount: energy, goal: target,
                    room: energy > target ? "energy.over" : "energy.under")
            } else {
                skip(.energy, .noGoals)
            }
            if let target = positive(targets.protein) {
                if let protein = eaten(.protein, target: target) {
                    let ratio = protein / target
                    add(.protein, ScoreCurve.protein(ratio), measured: ratio, amount: protein, goal: target)
                } else {
                    skip(.protein, .fewFacts)
                }
            } else {
                skip(.protein, .noGoals)
            }
            if let meals = input.proteinMeals, meals.count > 0 {
                let reached = min(meals.reached, meals.count)
                add(.proteinMeals, 100 * Double(reached) / Double(meals.count), measured: Double(reached), amount: Double(reached),
                    goal: Double(meals.count))
            } else {
                skip(.proteinMeals, .noProteinMealGoal)
            }
            if !input.isTrainingDay {
                skip(.trainingFuel, .restDay)
            } else if let target = positive(targets.carbs) {
                if let carbs = eaten(.carbs, target: target) {
                    let ratio = carbs / target
                    add(.trainingFuel, ScoreCurve.trainingFuel(ratio), measured: ratio, amount: carbs, goal: target)
                } else {
                    skip(.trainingFuel, .fewFacts)
                }
            } else {
                skip(.trainingFuel, .noCarbTarget)
            }
        }

        // Food quality: the day's nutrients.
        if let fibre = known(.fibre), thousands > 0 {
            let density = fibre / thousands
            add(.fibre, ScoreCurve.fibre(density), measured: density, amount: fibre, goal: 12.5 * thousands)
        } else {
            skip(.fibre, .fewFacts)
        }
        if input.nutrients[.freeSugar] != nil, let free = known(.freeSugar) {
            let percent = 400 * free / energy
            add(.sugar, ScoreCurve.freeSugar(percent), measured: percent, amount: free, goal: 0.05 * energy / 4,
                weight: weights.freeSugar, room: "sugar.free")
        } else if let sugar = known(.sugar) {
            let percent = 400 * sugar / energy
            add(.sugar, ScoreCurve.totalSugar(percent), measured: percent, amount: sugar, goal: 0.18 * energy / 4)
        } else {
            skip(.sugar, .fewFacts)
        }
        let saturated = known(.saturatedFat)
        if let saturated {
            let percent = 900 * saturated / energy
            add(.saturatedFat, ScoreCurve.saturatedFat(percent), measured: percent, amount: saturated, goal: 0.08 * energy / 9)
        } else {
            skip(.saturatedFat, .fewFacts)
        }
        if let sodium = known(.sodium), thousands > 0 {
            let allowance = input.isTrainingDay ? trainingSodium : 0
            let density = max(0, sodium - allowance) / thousands
            add(.sodium, ScoreCurve.sodium(density), measured: density, amount: sodium, goal: 1_100 * thousands + allowance)
        } else {
            skip(.sodium, .fewFacts)
        }
        if let saturated, let mono = known(.monoFat), let poly = known(.polyFat), saturated > 0 || mono + poly > 0 {
            let unsaturated = mono + poly
            // Almost no saturated fat at all: the ratio has nothing to fall short of.
            let ratio = saturated > 0 ? unsaturated / saturated : ScoreCurve.fatQuality.anchors.last?.x ?? 2.5
            add(.fatQuality, ScoreCurve.fatQuality(ratio), measured: ratio, amount: unsaturated, goal: 2.5 * saturated)
        } else {
            skip(.fatQuality, .fewFacts)
        }

        // This week's foods.
        let foodParts = NutritionScore.Group.foods.parts
        if let pattern = input.pattern, pattern.isUsable {
            add(.vegetables, ScoreCurve.vegetables(pattern.vegetableGrams), measured: pattern.vegetableGrams,
                amount: pattern.vegetableGrams, goal: 240)
            add(.fruit, ScoreCurve.fruit(pattern.fruitGrams), measured: pattern.fruitGrams, amount: pattern.fruitGrams, goal: 160)
            let grainGoal = positive(input.wholeGrainGoal) ?? 90
            add(.wholeGrains, ScoreCurve.wholeGrains(goal: grainGoal)(pattern.wholeGrainGrams), measured: pattern.wholeGrainGrams,
                amount: pattern.wholeGrainGrams, goal: grainGoal)
            add(.nutsLegumes, ScoreCurve.nutsLegumes(pattern.nutLegumeServings), measured: pattern.nutLegumeServings,
                amount: pattern.nutLegumeServings, goal: 1)
            add(.redMeat, ScoreCurve.redMeat(pattern.redMeatServings), measured: pattern.redMeatServings,
                amount: pattern.redMeatServings, goal: nil)
            add(.diversity, ScoreCurve.diversity(pattern.differentPlants), measured: pattern.differentPlants,
                amount: pattern.differentPlants, goal: 30)
        } else {
            let reason: NutritionScore.Skip = input.pattern.map { $0.hasEnoughDays ? .fewFoodGroups : .fewDays } ?? .fewDays
            foodParts.forEach { skip($0, reason) }
        }
        let order = NutritionScore.PartID.allCases
        return (found.sorted { order.firstIndex(of: $0.id) ?? 0 < order.firstIndex(of: $1.id) ?? 0 },
                skipped.sorted { order.firstIndex(of: $0.id) ?? 0 < order.firstIndex(of: $1.id) ?? 0 })
    }

    /// What is left of today's targets (nil without goals or with coaching paused).
    private static func left(_ input: NutritionScoreInput, energy: Double) -> NutritionScore.Left? {
        guard input.hasGoals, !input.isPaused else { return nil }
        let protein = usable(input.nutrients[.protein]?.value) ?? 0
        let kcal = positive(input.targets.energy).map { max(0, $0 - energy) }
        let grams = positive(input.targets.protein).map { max(0, $0 - protein) }
        guard kcal != nil || grams != nil else { return nil }
        return NutritionScore.Left(energy: kcal, protein: grams)
    }

    static func usable(_ value: Double?) -> Double? { value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } }
    static func positive(_ value: Double?) -> Double? { value.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } }
}
