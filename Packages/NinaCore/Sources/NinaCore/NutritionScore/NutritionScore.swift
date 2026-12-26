import Foundation

// The nutrition score (round 10). This folder is Foundation only and knows nothing else of Nina:
// plain numbers in (`NutritionScoreInput`, `FoodPattern`), the score out. Nina's own types are
// turned into the input outside it (`NutritionScoreGlue`, `FoodPatternBuilder`), the words are in
// `NutritionScoreCopy`. Owner doc: docs/NUTRITION.md.

/// One day's nutrition score, 0–100: how the day fits the plan (energy, protein, protein per meal,
/// training fuel – 40 points) and the food itself (fiber, sugar, fats, salt, vitamins and minerals
/// over the day; the food groups and the variety over 7 days – 60 points). A part that can't be
/// judged drops out and the others count more; missing data never counts as 0. Alcohol takes a few
/// points off.
public struct NutritionScore: Equatable, Sendable {
    /// The parts. Raw values are Hera's `NutritionPart` ids where both apps have the part, so the
    /// exchange (`HeraScoreFile`) and Hera use the same names; `proteinMeals`, `trainingFuel`,
    /// `micronutrients` (vitamins and minerals) and `variety` (food groups and different foods, from
    /// score version 2) are Nina's own.
    public enum PartID: String, CaseIterable, Codable, Sendable, Identifiable {
        case energy, protein, proteinMeals, trainingFuel
        case fibre, sugar, saturatedFat, sodium, fatQuality, micronutrients
        case vegetables, fruit, wholeGrains, nutsLegumes, redMeat, diversity, variety

        public var id: String { rawValue }

        public var group: Group {
            switch self {
            case .energy, .protein, .proteinMeals, .trainingFuel: .plan
            case .fibre, .sugar, .saturatedFat, .sodium, .fatQuality, .micronutrients: .nutrients
            case .vegetables, .fruit, .wholeGrains, .nutsLegumes, .redMeat, .diversity, .variety: .foods
            }
        }

        /// Measured against the person's own plan (judged once the day is over).
        public var isPlan: Bool { group == .plan }

        /// Less is better: the part gives all its points up to a line ("up to …").
        public var isLimit: Bool {
            switch self {
            case .sugar, .saturatedFat, .sodium, .redMeat: true
            default: false
            }
        }
    }

    /// The three groups of the detail page: "Your plan", "Food quality", "This week's foods".
    public enum Group: String, CaseIterable, Codable, Sendable, Identifiable {
        case plan, nutrients, foods

        public var id: String { rawValue }

        public var parts: [PartID] { PartID.allCases.filter { $0.group == self } }
    }

    /// The id of the alcohol deduction in exchanges and lists (it is not a weighted part).
    public static let alcoholID = "alcohol"

    /// The word next to the number, the same lines as Hera's: 80 Excellent, 65 Good, 50 Fair.
    public enum Band: String, CaseIterable, Codable, Sendable {
        case excellent, good, fair, roomToGrow

        public init(value: Int) {
            self = value >= 80 ? .excellent : value >= 65 ? .good : value >= 50 ? .fair : .roomToGrow
        }
    }

    /// Why a day has no score.
    public enum Reason: String, CaseIterable, Codable, Sendable {
        /// Nothing eaten was logged (planned food doesn't count).
        case nothingLogged
        /// The day is over with less than half of the day's kcal target logged.
        case tooLittleLogged
        /// Marked "Log Is Incomplete".
        case markedIncomplete
        /// Fewer judged points than needed: the foods list too few nutrition facts, or no goals
        /// and fewer than 3 logged days leave too little to judge (`notJudged` says which).
        case fewFacts
        /// A day still ahead.
        case dayAhead
    }

    public enum State: Equatable, Sendable {
        /// Today, with less than a third of the day's kcal target logged.
        case notYet
        /// Today: a score that still changes. The plan parts wait for the end of the day.
        case soFar
        /// The day is over and it was logged enough.
        case final
        /// No score: never 0, and left out of the week.
        case notScored(Reason)

        /// "notYet", "soFar", "final", "notScored.fewFacts".
        public var key: String {
            switch self {
            case .notYet: "notYet"
            case .soFar: "soFar"
            case .final: "final"
            case .notScored(let reason): "notScored." + reason.rawValue
            }
        }
    }

    /// How much of the score could be judged (for Hera's file).
    public enum Confidence: String, CaseIterable, Codable, Sendable {
        case low, medium, high
    }

    /// Why a part wasn't judged on a day.
    public enum Skip: String, CaseIterable, Codable, Sendable {
        /// A plan part on a day that isn't over (shown as "left" instead).
        case dayRunning
        /// No goals are set up, so there is no plan to measure against.
        case noGoals
        /// Coaching is paused on the day.
        case paused
        /// Training fuel on a day without training.
        case restDay
        /// Training fuel without a carbs target.
        case noCarbTarget
        /// Protein per meal without a minimum in the plan.
        case noProteinMealGoal
        /// Less than 80 % of the day's kcal come from foods that list the nutrient.
        case fewFacts
        /// Fewer than three logged days in the 7 days.
        case fewDays
        /// Under 60 % of the 7 days' kcal come from foods with a food group and a weight.
        case fewFoodGroups
        /// Vitamins and minerals: fewer than 5 of them are listed by foods carrying 60 % of the
        /// day's kcal – unknown, not low.
        case fewMicronutrients
    }

    /// One judged part.
    public struct Part: Equatable, Sendable, Identifiable {
        public var id: PartID
        /// 0–100: how well the part did.
        public var quality: Double
        /// Points of 100 when every part is judged (the weights table).
        public var weight: Double
        /// Points of this day's 100: the weight scaled up for the parts that dropped out.
        public var maxPoints: Double
        /// Points earned of `maxPoints`.
        public var points: Double
        /// What the curve read: kcal off the target (energy), eaten ÷ target (protein, training
        /// fuel), protein meals (protein per meal), g per 1,000 kcal (fiber), % of the energy
        /// (sugar, saturated fat), mg per 1,000 kcal after the training allowance (salt),
        /// unsaturated ÷ saturated fat, the known vitamins' and minerals' mean share of their
        /// reference (0–1, each capped at 1), g a day (vegetables, fruit, whole grains), portions a
        /// day (nuts and beans, red meat), different plants in 7 days, different foods in 7 days
        /// (variety; its food groups are in `NutritionScore.variety`).
        public var measured: Double
        /// The plain amount: kcal, g or mg of the day (scaled up for foods without the value),
        /// meals, the 7 days' daily average, the vitamins and minerals known, or different foods.
        public var amount: Double
        /// Where all points start, in the amount's unit (for a limit: the most that still gives
        /// all points); nil when there is no such amount (red meat: the fewer the better).
        public var goal: Double?
        /// The key of the "room" tip (`NutritionScoreCopy.room`); nil from a quality of 85 on, where
        /// there is nothing worth changing.
        public var roomKey: String?

        public init(id: PartID, quality: Double, weight: Double, maxPoints: Double, points: Double, measured: Double,
                    amount: Double, goal: Double?, roomKey: String?) {
            self.id = id
            self.quality = quality
            self.weight = weight
            self.maxPoints = maxPoints
            self.points = points
            self.measured = measured
            self.amount = amount
            self.goal = goal
            self.roomKey = roomKey
        }

        /// Points left on the table.
        public var room: Double { max(0, maxPoints - points) }
    }

    /// A part that wasn't judged, and why.
    public struct NotJudged: Equatable, Sendable, Identifiable {
        public var id: PartID
        public var reason: Skip

        public init(id: PartID, reason: Skip) {
            self.id = id
            self.reason = reason
        }
    }

    /// One vitamin or mineral of the "Vitamins & minerals" part (every one with a reference, known
    /// or not, so the sheet and Ask Nina can say which are low and which unknown).
    public struct Micronutrient: Equatable, Sendable, Identifiable {
        public var id: NutritionScoreInput.Micronutrient
        /// What the part read, in the reference's unit (mg; vitamin D, B12 and folate µg): the
        /// day's amount scaled up for the foods that don't list it – today at the day's pace, up to
        /// the kcal target. nil: unknown (too few foods list it), never 0.
        public var amount: Double?
        /// At least this much a day (EFSA, for the person's sex and age).
        public var reference: Double
        /// 0…1: share of the day's kcal from foods that list it.
        public var known: Double
        /// 0–100 (`ScoreCurve.micronutrient`); nil when unknown.
        public var quality: Double?

        public init(id: NutritionScoreInput.Micronutrient, amount: Double?, reference: Double, known: Double, quality: Double?) {
            self.id = id
            self.amount = amount
            self.reference = reference
            self.known = known
            self.quality = quality
        }

        /// amount ÷ reference, not capped; nil when unknown.
        public var share: Double? {
            guard let amount, reference > 0 else { return nil }
            return amount / reference
        }

        public var isKnown: Bool { amount != nil }

        /// Under 70 % of the reference (the markers' "clearly low" line).
        public var isLow: Bool { (share ?? 1) < NutritionScoreEngine.micronutrientLowShare - 1e-9 }
    }

    /// The food groups and different foods behind the "Variety" part.
    public struct Variety: Equatable, Sendable {
        /// The day's food groups (today: so far), in `FoodPattern.FoodGroup` order; nil when the
        /// day's foods don't say their group.
        public var dayGroups: [FoodPattern.FoodGroup]?
        /// Food groups on a usual day of the 7 days (their mean); nil without such days.
        public var usualGroups: Double?
        /// The groups the part read: the day's – today never fewer than a usual day's, since a
        /// running day can only gain; nil when neither is known.
        public var groups: Double?
        /// Today: `groups` is the usual day's (today has fewer so far).
        public var isUsualDay: Bool
        /// Different foods in the 7 days (today: and today's so far).
        public var differentFoods: Double

        public init(dayGroups: [FoodPattern.FoodGroup]?, usualGroups: Double?, groups: Double?, isUsualDay: Bool,
                    differentFoods: Double) {
            self.dayGroups = dayGroups
            self.usualGroups = usualGroups
            self.groups = groups
            self.isUsualDay = isUsualDay
            self.differentFoods = differentFoods
        }

        /// The groups the day doesn't have (yet), in `FoodPattern.FoodGroup` order; empty when
        /// the day's groups aren't known.
        public var missingGroups: [FoodPattern.FoodGroup] {
            guard let dayGroups else { return [] }
            return FoodPattern.FoodGroup.allCases.filter { !dayGroups.contains($0) }
        }
    }

    /// What is left of the plan's targets today (the same targets the score uses: never the
    /// Health activity bonus). nil values: no such target.
    public struct Left: Equatable, Sendable {
        /// kcal to the day's target (0 once reached).
        public var energy: Double?
        /// g of protein to the target (0 once reached).
        public var protein: Double?

        public init(energy: Double?, protein: Double?) {
            self.energy = energy
            self.protein = protein
        }
    }

    public var state: State
    /// 0–100, unrounded; nil unless so far or final.
    public var value: Double?
    /// The judged parts, in `PartID` order.
    public var parts: [Part]
    public var notJudged: [NotJudged]
    /// Weights of the judged parts: points of 100 that could be judged.
    public var coverage: Double
    /// g of alcohol eaten and the points it took off (at most 15).
    public var alcoholGrams: Double
    public var alcoholPoints: Double
    /// kcal eaten.
    public var energy: Double
    /// kcal from which there is a score (not yet, too little logged).
    public var needed: Double?
    /// Today: what is left of the plan's targets.
    public var left: Left?
    /// Every vitamin and mineral with a reference, known or not (`NutritionScoreInput.Micronutrient`
    /// order); empty on a day the engine didn't judge.
    public var micronutrients: [Micronutrient]
    /// The food groups and different foods, when the variety part was judged.
    public var variety: Variety?
    /// `NutritionScoreEngine.version` of the calculation.
    public var version: Int

    public init(state: State, value: Double? = nil, parts: [Part] = [], notJudged: [NotJudged] = [], coverage: Double = 0,
                alcoholGrams: Double = 0, alcoholPoints: Double = 0, energy: Double = 0, needed: Double? = nil,
                left: Left? = nil, micronutrients: [Micronutrient] = [], variety: Variety? = nil,
                version: Int = NutritionScoreEngine.version) {
        self.state = state
        self.value = value
        self.parts = parts
        self.notJudged = notJudged
        self.coverage = coverage
        self.alcoholGrams = alcoholGrams
        self.alcoholPoints = alcoholPoints
        self.energy = energy
        self.needed = needed
        self.left = left
        self.micronutrients = micronutrients
        self.variety = variety
        self.version = version
    }

    // MARK: Reading

    /// The number shown: 0–100, whole.
    public var rounded: Int? { value.map { Int(min(100, max(0, $0)).rounded()) } }

    /// The band of the number shown.
    public var band: Band? { rounded.map(Band.init(value:)) }

    public var isFinal: Bool { state == .final }

    /// A score to show (so far or final).
    public var hasValue: Bool { value != nil }

    /// Counts in a week's mean.
    public var countsInWeek: Bool { state == .final && value != nil }

    public func part(_ id: PartID) -> Part? { parts.first { $0.id == id } }

    public func skip(_ id: PartID) -> Skip? { notJudged.first { $0.id == id }?.reason }

    /// The vitamins and minerals clearly short today (under 70 % of the reference), lowest first.
    public var lowMicronutrients: [Micronutrient] {
        micronutrients.filter { $0.isKnown && $0.isLow }.sorted { ($0.share ?? 0) < ($1.share ?? 0) }
    }

    /// The vitamins and minerals too few of the day's foods list: unknown, not low.
    public var unknownMicronutrients: [Micronutrient] { micronutrients.filter { !$0.isKnown } }

    /// The part with the most points left on the table, if it has a tip (quality under 85).
    public var mostRoom: Part? { mostRoom { _ in true } }

    /// The same among the parts `include` lets in (Hera's tip leaves calories out: a day above or
    /// below the range has no next step to offer).
    public func mostRoom(where include: (Part) -> Bool) -> Part? {
        parts.filter { $0.roomKey != nil && $0.room > 0 && include($0) }
            .max { $0.room < $1.room || ($0.room == $1.room && $0.id.order > $1.id.order) }
    }

    /// As Hera rates it: low while the day runs or under 50 judged points, medium under 75.
    public var confidence: Confidence {
        if state == .soFar || coverage < 50 { return .low }
        return coverage < 75 ? .medium : .high
    }
}

extension NutritionScore.PartID {
    /// Position in `allCases` (ties in "most room" go to the earlier part).
    var order: Int { NutritionScore.PartID.allCases.firstIndex(of: self) ?? 0 }
}
