import Foundation

/// Nina's diary and plan → the nutrition score (`NutritionScoreEngine`). The days come from
/// `NinaStore.nutritionDays` (eaten food with its coverage, the plan's targets for the day – never
/// the Health activity bonus –, day type, training, pause), the food groups from the same entries
/// (`FoodPatternBuilder`). Only Nina's own synced data goes in, so every device gets the same number.
///
/// - The plan parts need goals (`Context.hasGoals`), no pause and a finished day.
/// - Protein per meal is judged only when the plan sets a minimum per meal, with Today's meal-pill
///   rule (`ProteinMeals.Rule`: the plan's meals or every meal slot, `effectiveCount`), no weight.
/// - The food groups read the scored day and the 6 days before it; today they read the 7 days
///   before (today is still being eaten) – the variety part also today's groups and foods so far,
///   which can only add. Days marked incomplete are left out.
/// - Vitamins and minerals are measured against the markers' references (`NutrientMarkers`, EFSA)
///   for the profile's sex and age.
public enum NutritionScoreGlue {
    /// What the score needs beyond the days.
    public struct Context: Sendable {
        /// Today on the diary clock (`NinaSettings.today`, with the day-start hour).
        public var today: DayKey
        public var plan: CoachPlan
        /// The meal slot ids, in order (Settings → Meals).
        public var mealSlots: [String]
        /// Goals are set (a profile with targets, or a plan); without them the plan parts aren't judged.
        public var hasGoals: Bool
        /// For the whole-grain line (75 g for women, else 90 g) and the vitamins' and minerals'
        /// references.
        public var sex: Sex
        /// Years, for the references of calcium and iron; nil = unknown (adult values).
        public var age: Int?
        /// Own foods tagged whole grain (`NutritionFoodGroups.isWholeGrainTag`).
        public var wholeGrainFoods: Set<FoodRef>
        public var calendar: Calendar

        public init(today: DayKey, plan: CoachPlan = CoachPlan(), mealSlots: [String] = MealSlot.defaults.map(\.id),
                    hasGoals: Bool = true, sex: Sex = .unspecified, age: Int? = nil, wholeGrainFoods: Set<FoodRef> = [],
                    calendar: Calendar = .current) {
            self.today = today
            self.plan = plan
            self.mealSlots = mealSlots
            self.hasGoals = hasGoals
            self.sex = sex
            self.age = age.flatMap { $0 > 0 ? $0 : nil }
            self.wholeGrainFoods = wholeGrainFoods
            self.calendar = calendar
        }
    }

    /// Days the food groups look back: the window is 7 days.
    public static let windowDays = 7

    /// The first day to read for scores from `first` on: the food groups need the 6 days before.
    public static func readStart(for first: DayKey, calendar: Calendar = .current) -> DayKey {
        first.adding(days: -windowDays, calendar: calendar)
    }

    /// The food groups' days for `day`: the day and the 6 before; today the 7 before. Empty for a day ahead.
    public static func window(for day: DayKey, today: DayKey, calendar: Calendar = .current) -> [DayKey] {
        guard day <= today else { return [] }
        let end = day == today ? day.adding(days: -1, calendar: calendar) : day
        return DayKey.range(end.adding(days: -(windowDays - 1), calendar: calendar), through: end, calendar: calendar)
    }

    // MARK: Scores

    /// The score of every day in `days` (or only those from `start` through `end`). `days` should
    /// reach back to `readStart` of the first day to score, `entries` cover the same days (the
    /// `NutritionRead` entries the days were built from).
    public static func scores(days: [NutritionDay], entries: [NutritionDay.Entry], context: Context,
                              from start: DayKey? = nil, through end: DayKey? = nil,
                              weights: NutritionWeights = .nina) -> [DayKey: NutritionScore] {
        let byDay = Dictionary(days.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
        let entriesByDay = Dictionary(grouping: entries.map(\.facts), by: \.day)
        var groups: [DayKey: FoodPatternBuilder.DayGroups] = [:]
        func dayGroups(_ key: DayKey) -> FoodPatternBuilder.DayGroups? {
            if let known = groups[key] { return known }
            guard let day = byDay[key], day.counts else { return nil }
            let made = FoodPatternBuilder.day(entriesByDay[key] ?? [], wholeGrainFoods: context.wholeGrainFoods)
            groups[key] = made
            return made
        }
        var result: [DayKey: NutritionScore] = [:]
        for day in days {
            if let start, day.day < start { continue }
            if let end, day.day > end { continue }
            let window = self.window(for: day.day, today: context.today, calendar: context.calendar)
            let pattern = FoodPatternBuilder.pattern(window.compactMap(dayGroups), scored: dayGroups(day.day),
                                                     isRunning: day.day == context.today)
            result[day.day] = NutritionScoreEngine.score(input(day, pattern: pattern, context: context), weights: weights)
        }
        return result
    }

    /// One day's score (`days` and `entries` as for `scores`). A day that isn't in `days` has
    /// nothing logged and the standard targets – pass the store's `nutritionDays` (every day of
    /// the range, unlogged ones included, with the plan's targets), or today's "left" line reads
    /// the standard targets instead of the person's.
    public static func score(for day: DayKey, days: [NutritionDay], entries: [NutritionDay.Entry], context: Context,
                             weights: NutritionWeights = .nina) -> NutritionScore {
        let list = days.contains { $0.day == day } ? days : days + [NutritionDay(day: day)]
        return scores(days: list, entries: entries, context: context, from: day, through: day, weights: weights)[day]
            ?? NutritionScoreEngine.score(input(NutritionDay(day: day), pattern: nil, context: context), weights: weights)
    }

    /// The engine's input for one day.
    public static func input(_ day: NutritionDay, pattern: FoodPattern?, context: Context) -> NutritionScoreInput {
        let timing: NutritionScoreInput.Timing = day.day < context.today ? .over : day.day == context.today ? .running : .ahead
        var nutrients: [NutritionScoreInput.Nutrient: NutritionScoreInput.Amount] = [:]
        for (key, nutrient) in nutrientMap {
            guard let value = day.eaten[nutrient] else { continue }
            nutrients[key] = NutritionScoreInput.Amount(value, share: day.coverage(nutrient))
        }
        let targets = NutritionScoreInput.Targets(energy: day.targets.energy, protein: day.targets.protein, carbs: day.targets.carbs)
        var micronutrients: [NutritionScoreInput.Micronutrient: NutritionScoreInput.Amount] = [:]
        for (key, nutrient) in micronutrientMap {
            guard let value = day.eaten[nutrient] else { continue }
            micronutrients[key] = NutritionScoreInput.Amount(value, share: day.coverage(nutrient))
        }
        return NutritionScoreInput(timing: timing, isMarkedIncomplete: day.isIncomplete, energy: day.energy, nutrients: nutrients,
                                   targets: targets, hasGoals: context.hasGoals, isPaused: day.isPaused,
                                   isTrainingDay: day.isTrainingDay, proteinMeals: proteinMeals(day, context: context),
                                   pattern: pattern, wholeGrainGoal: context.sex == .female ? 75 : 90,
                                   micronutrients: micronutrients, references: references(sex: context.sex, age: context.age))
    }

    /// The vitamins' and minerals' references (the markers' minimums, EFSA) for a sex and an age.
    public static func references(sex: Sex, age: Int?) -> [NutritionScoreInput.Micronutrient: Double] {
        let person = NutrientMarkers.Person(sex: sex, age: age)
        var references: [NutritionScoreInput.Micronutrient: Double] = [:]
        for (key, _) in micronutrientMap {
            guard let marker = NutrientMarkers.MarkerID(rawValue: key.rawValue),
                  let minimum = NutrientMarkers.reference(for: marker, person: person)?.min else { continue }
            references[key] = minimum
        }
        return references
    }

    /// The score's vitamins and minerals and Nina's nutrients (the same raw values).
    static let micronutrientMap: [(NutritionScoreInput.Micronutrient, Nutrient)] =
        NutritionScoreInput.Micronutrient.allCases.compactMap { key in Nutrient(rawValue: key.rawValue).map { (key, $0) } }

    /// Protein meals under Today's meal-pill rule, only when the plan sets a minimum per meal.
    public static func proteinMeals(_ day: NutritionDay, context: Context) -> NutritionScoreInput.ProteinMealCount? {
        guard context.plan.protein.isSet else { return nil }
        let rule = proteinRule(plan: context.plan, mealSlots: context.mealSlots)
        guard rule.isActive else { return nil }
        let reached = Adherence.proteinMeals(byMeal: day.byMeal, minimum: rule.minimum, meals: rule.meals)
        return NutritionScoreInput.ProteinMealCount(reached: reached, count: rule.count)
    }

    /// The plan's protein-per-meal rule as Today's pills use it, without a body weight (the plan's
    /// own minimum is the only one the score uses).
    public static func proteinRule(plan: CoachPlan, mealSlots: [String]) -> ProteinMeals.Rule {
        ProteinMeals.Rule(protein: plan.protein, weightKg: 0, mealSlots: mealSlots)
    }

    /// The engine's nutrients and Nina's.
    static let nutrientMap: [(NutritionScoreInput.Nutrient, Nutrient)] = [
        (.protein, .protein), (.carbs, .carbs), (.fibre, .fiber), (.sugar, .sugar), (.saturatedFat, .saturatedFat),
        (.monoFat, .monoFat), (.polyFat, .polyFat), (.sodium, .sodium), (.alcohol, .alcohol),
    ]

    // MARK: Weeks

    /// The week (Monday to Sunday) of `day`: the mean of its final days, with at least 4 of them.
    /// `days` is 7, or the days up to yesterday while the week runs.
    public static func week(containing day: DayKey, scores: [DayKey: NutritionScore], today: DayKey,
                            calendar: Calendar = .current) -> NutritionWeek {
        let monday = day.startOfWeek(calendar: calendar)
        let sunday = monday.adding(days: 6, calendar: calendar)
        let days = DayKey.range(monday, through: sunday, calendar: calendar)
        let finished = days.filter { $0 < today }.count
        return NutritionWeek(days.compactMap { scores[$0] }, days: sunday < today ? 7 : finished)
    }
}
