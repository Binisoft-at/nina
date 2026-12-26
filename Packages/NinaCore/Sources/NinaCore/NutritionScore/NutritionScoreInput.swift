import Foundation

/// One day for `NutritionScoreEngine`, in plain numbers: what was eaten (with how much of the
/// energy came from foods that list each nutrient), the vitamins and minerals with their reference
/// values, the plan's targets for the day (never the Health activity bonus), whether it is a
/// training day, and the 7 days' food groups. Only eaten food counts; nothing from Apple Health
/// goes in, so the score is the same on every device.
public struct NutritionScoreInput: Equatable, Sendable {
    /// Where the day stands.
    public enum Timing: String, CaseIterable, Sendable {
        /// Today (on the diary clock): the log still grows.
        case running
        /// A past day.
        case over
        /// A day still ahead.
        case ahead
    }

    /// The nutrients the score reads besides the energy.
    public enum Nutrient: String, CaseIterable, Sendable {
        case protein, carbs, fibre, sugar, freeSugar, saturatedFat, monoFat, polyFat, sodium, alcohol
    }

    /// The vitamins and minerals of the "Vitamins & minerals" part (raw values are Nina's nutrient
    /// and marker ids). Amounts in mg; vitamin D, B12 and folate in µg.
    public enum Micronutrient: String, CaseIterable, Sendable {
        case vitaminC, vitaminD, vitaminE, vitaminB12, folate
        case calcium, iron, magnesium, zinc, potassium

        public var isVitamin: Bool {
            switch self {
            case .vitaminC, .vitaminD, .vitaminE, .vitaminB12, .folate: true
            case .calcium, .iron, .magnesium, .zinc, .potassium: false
            }
        }
    }

    /// A nutrient's total (g; sodium mg) and the share of the day's kcal from foods that list it
    /// (0…1). Below 80 % the nutrient counts as unknown: an unknown value would look like a low one
    /// (vitamins and minerals: below 60 %, the markers' line).
    public struct Amount: Equatable, Sendable {
        public var value: Double
        public var share: Double

        public init(_ value: Double, share: Double = 1) {
            self.value = value
            self.share = share
        }
    }

    /// The day's targets from the plan (the day type in the active phase) or the goals.
    public struct Targets: Equatable, Sendable {
        /// kcal. Also the base of the gates (a third for "so far", half for "final").
        public var energy: Double
        /// g; 0 = no protein target.
        public var protein: Double
        /// g; 0 = no carbs target (training fuel isn't judged).
        public var carbs: Double

        public init(energy: Double, protein: Double = 0, carbs: Double = 0) {
            self.energy = energy
            self.protein = protein
            self.carbs = carbs
        }
    }

    /// Protein meals of the day under the plan's rule (Today's meal pills).
    public struct ProteinMealCount: Equatable, Sendable {
        /// Meals that reached the plan's minimum.
        public var reached: Int
        /// Protein meals the plan asks for.
        public var count: Int

        public init(reached: Int, count: Int) {
            self.reached = max(0, reached)
            self.count = max(0, count)
        }
    }

    public var timing: Timing
    /// Marked "Log Is Incomplete".
    public var isMarkedIncomplete: Bool
    /// kcal eaten.
    public var energy: Double
    public var nutrients: [Nutrient: Amount]
    public var targets: Targets
    /// Goals are set up; without them the plan parts aren't judged (the gates use `targets`
    /// anyway, which are then the standard ones).
    public var hasGoals: Bool
    /// Coaching is paused: the plan parts aren't judged.
    public var isPaused: Bool
    /// A day type with training (any but the rest type), or a training weekday: training fuel is
    /// judged and salt gets an allowance.
    public var isTrainingDay: Bool
    /// nil without a protein minimum per meal in the plan.
    public var proteinMeals: ProteinMealCount?
    /// The 7 days' food groups; nil without any.
    public var pattern: FoodPattern?
    /// g of whole grain a day for all points (AHEI-2010: 75 for women, else 90).
    public var wholeGrainGoal: Double
    /// The day's vitamins and minerals (a missing one: no food lists it).
    public var micronutrients: [Micronutrient: Amount]
    /// At least this much of each a day (EFSA's reference for the person's sex and age, in the
    /// amount's unit). One without a reference isn't judged; none at all leaves the part out.
    public var references: [Micronutrient: Double]

    public init(timing: Timing, isMarkedIncomplete: Bool = false, energy: Double, nutrients: [Nutrient: Amount] = [:],
                targets: Targets, hasGoals: Bool = true, isPaused: Bool = false, isTrainingDay: Bool = false,
                proteinMeals: ProteinMealCount? = nil, pattern: FoodPattern? = nil, wholeGrainGoal: Double = 90,
                micronutrients: [Micronutrient: Amount] = [:], references: [Micronutrient: Double] = [:]) {
        self.timing = timing
        self.isMarkedIncomplete = isMarkedIncomplete
        self.energy = energy
        self.nutrients = nutrients
        self.targets = targets
        self.hasGoals = hasGoals
        self.isPaused = isPaused
        self.isTrainingDay = isTrainingDay
        self.proteinMeals = proteinMeals
        self.pattern = pattern
        self.wholeGrainGoal = wholeGrainGoal
        self.micronutrients = micronutrients
        self.references = references
    }
}
