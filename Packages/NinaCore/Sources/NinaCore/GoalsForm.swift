import Foundation

/// What Settings → Goals & Plan edits, as plain values. The page keeps the values it loaded (its
/// base) next to the edited ones, so that
/// - only the fields the person changed are written, and nothing is saved when nothing changed
///   (leaving the page never puts back an older value that another device, an Undo or the plan
///   editor wrote in the meantime, and an unchanged visit uploads nothing);
/// - fields left alone follow such changes while the page is open (`following`);
/// - the Undo of a save puts back exactly what was stored before, field by field (`Stored`).
public struct GoalsForm: Equatable, Sendable {
    /// One thing the page writes. Goal, pace, targets, training days and target weight belong to a
    /// running phase while there is one (`isPlanOwned`): the page shows the phase's values then and
    /// writes none of them.
    public enum Field: String, CaseIterable, Sendable {
        case sex, birthYear, height, activity, split, focus, activityShare
        case goal, pace, targets, training, targetWeight

        public var isPlanOwned: Bool {
            switch self {
            case .goal, .pace, .targets, .training, .targetWeight: true
            default: false
            }
        }
    }

    public static let defaultFocus: [Nutrient] = [.protein, .carbs, .fat]
    public static let defaultTrainingDays = Weekdays([1, 3, 5])
    public static let paceRange: ClosedRange<Double> = 0.05...1.0
    public static let trainingExtraRange: ClosedRange<Double> = 50...1500

    public var sex: Sex
    /// nil: not set (the formula then assumes an age).
    public var birthYear: Int?
    /// nil: not set.
    public var heightCm: Double?
    public var activity: ActivityLevel
    /// A `MacroSplit.presets` id.
    public var splitID: String
    /// The priorities ("Shown first"), at most four.
    public var focus: [Nutrient]
    /// The share of Apple Health's active energy added to the budget: 0, 0.5 or 1.
    public var activityShare: Double
    public var goal: WeightGoal
    /// kg a week, 0.05–1.
    public var ratePerWeek: Double
    public var targets: DailyTargets
    /// Different targets on training weekdays: the daily ones plus `trainingExtra` kcal.
    public var trainingOn: Bool
    public var trainingDays: Weekdays
    public var trainingExtra: Double
    /// kg, 0 = none.
    public var targetWeight: Double

    public init(sex: Sex = .unspecified, birthYear: Int? = nil, heightCm: Double? = nil, activity: ActivityLevel = .light,
                splitID: String = MacroSplit.balanced.id, focus: [Nutrient] = GoalsForm.defaultFocus, activityShare: Double = 0,
                goal: WeightGoal = .maintain, ratePerWeek: Double = 0.5, targets: DailyTargets = .standard,
                trainingOn: Bool = false, trainingDays: Weekdays = GoalsForm.defaultTrainingDays, trainingExtra: Double = 300,
                targetWeight: Double = 0) {
        self.sex = sex
        self.birthYear = birthYear
        self.heightCm = heightCm
        self.activity = activity
        self.splitID = splitID
        self.focus = focus
        self.activityShare = activityShare
        self.goal = goal
        self.ratePerWeek = ratePerWeek
        self.targets = targets
        self.trainingOn = trainingOn
        self.trainingDays = trainingDays
        self.trainingExtra = trainingExtra
        self.targetWeight = targetWeight
    }

    /// The page for the stored profile. With a running `phase`, goal, pace and target weight are
    /// the phase's.
    public init(stored: Stored, phase: CoachPlan.Phase? = nil) {
        self.init()
        sex = Sex(rawValue: stored.sex) ?? .unspecified
        birthYear = stored.birthYear > 0 ? stored.birthYear : nil
        heightCm = stored.heightCm > 0 ? stored.heightCm : nil
        activity = ActivityLevel(rawValue: stored.activity) ?? .light
        splitID = MacroSplit.presets.contains { $0.id == stored.macroSplit } ? stored.macroSplit : MacroSplit.balanced.id
        let focus = stored.focusNutrients.split(separator: ",").compactMap { Nutrient(rawValue: String($0)) }
        self.focus = focus.isEmpty ? GoalsForm.defaultFocus : focus
        activityShare = stored.activityBonusShare
        targets = stored.targets.isEmpty ? .standard : DailyTargets(encoded: stored.targets)
        let training: DailyTargets? = stored.trainingTargets.isEmpty ? nil : DailyTargets(encoded: stored.trainingTargets)
        trainingOn = training != nil
        let days = Weekdays(encoded: stored.trainingDays)
        trainingDays = days.isEmpty ? GoalsForm.defaultTrainingDays : days
        if let training { trainingExtra = max(GoalsForm.trainingExtraRange.lowerBound, training.energy - targets.energy) }
        if let phase {
            goal = phase.goal
            ratePerWeek = GoalsForm.pace(phase.rateMid)
            targetWeight = phase.targetWeight
        } else {
            goal = WeightGoal(rawValue: stored.goal) ?? .maintain
            ratePerWeek = GoalsForm.pace(stored.ratePerWeek)
            targetWeight = stored.targetWeight
        }
    }

    /// A stored pace as the page shows it: 0.05–1 kg a week, 0.5 when none is set.
    public static func pace(_ rate: Double) -> Double {
        rate > 0 ? min(paceRange.upperBound, max(paceRange.lowerBound, rate)) : 0.5
    }

    /// The training-day targets: the daily ones plus the extra calories, 70 % from carbs and 30 %
    /// from protein; nil while training days are off.
    public var trainingTargets: DailyTargets? {
        guard trainingOn else { return nil }
        var copy = targets
        copy.energy += trainingExtra
        copy.carbs += (trainingExtra * 0.7 / 4).rounded()
        copy.protein += (trainingExtra * 0.3 / 4).rounded()
        return copy
    }

    // MARK: Changes

    /// Whether `field` has the same value here and in `other`. Training days that are off are the
    /// same whatever their weekdays and extra calories.
    public func same(_ field: Field, as other: GoalsForm) -> Bool {
        switch field {
        case .sex: sex == other.sex
        case .birthYear: birthYear == other.birthYear
        case .height: heightCm == other.heightCm
        case .activity: activity == other.activity
        case .split: splitID == other.splitID
        case .focus: focus == other.focus
        case .activityShare: activityShare == other.activityShare
        case .goal: goal == other.goal
        case .pace: ratePerWeek == other.ratePerWeek
        case .targets: targets == other.targets
        case .training:
            trainingOn == other.trainingOn && (!trainingOn || (trainingDays == other.trainingDays && trainingExtra == other.trainingExtra))
        case .targetWeight: targetWeight == other.targetWeight
        }
    }

    /// `other`'s value of `field`.
    public mutating func take(_ field: Field, from other: GoalsForm) {
        switch field {
        case .sex: sex = other.sex
        case .birthYear: birthYear = other.birthYear
        case .height: heightCm = other.heightCm
        case .activity: activity = other.activity
        case .split: splitID = other.splitID
        case .focus: focus = other.focus
        case .activityShare: activityShare = other.activityShare
        case .goal: goal = other.goal
        case .pace: ratePerWeek = other.ratePerWeek
        case .targets: targets = other.targets
        case .training:
            trainingOn = other.trainingOn
            trainingDays = other.trainingDays
            trainingExtra = other.trainingExtra
        case .targetWeight: targetWeight = other.targetWeight
        }
    }

    /// The fields changed since `base`, in `Field` order: what a save writes. Training-day targets
    /// are worked out from the daily ones, so changed targets rewrite them while training days are
    /// on. With a running phase (`followsPlan`) the plan's fields are left out.
    public func changes(since base: GoalsForm, followsPlan: Bool) -> [Field] {
        var changed = Set(Field.allCases.filter { !same($0, as: base) })
        if changed.contains(.targets), trainingOn { changed.insert(.training) }
        if followsPlan { changed = changed.filter { !$0.isPlanOwned } }
        return Field.allCases.filter { changed.contains($0) }
    }

    /// The page after the stored values changed elsewhere (`stored`, read again): fields still
    /// as they were loaded (`base`) take the new value, edited ones stay as typed.
    public func following(_ stored: GoalsForm, base: GoalsForm) -> GoalsForm {
        var result = self
        for field in Field.allCases where same(field, as: base) {
            result.take(field, from: stored)
        }
        return result
    }

    // MARK: Stored values

    /// The profile fields the page reads and writes, exactly as stored (`NinaProfile`), with its
    /// defaults. The Undo of a save writes the values from before back, so an imported
    /// training-day split or an unset birth year returns as it was.
    public struct Stored: Equatable, Sendable {
        public var sex = "unspecified"
        public var birthYear = 0
        public var heightCm = 0.0
        public var activity = "light"
        public var macroSplit = "balanced"
        public var focusNutrients = "protein,carbs,fat"
        public var activityBonusShare = 0.0
        public var goal = "maintain"
        public var ratePerWeek = 0.5
        public var targets = ""
        public var trainingTargets = ""
        public var trainingDays = ""
        public var targetWeight = 0.0

        public init() {}

        /// These values with `fields` taken from `other`.
        public func replacing(_ fields: [Field], from other: Stored) -> Stored {
            var result = self
            for field in fields {
                switch field {
                case .sex: result.sex = other.sex
                case .birthYear: result.birthYear = other.birthYear
                case .height: result.heightCm = other.heightCm
                case .activity: result.activity = other.activity
                case .split: result.macroSplit = other.macroSplit
                case .focus: result.focusNutrients = other.focusNutrients
                case .activityShare: result.activityBonusShare = other.activityBonusShare
                case .goal: result.goal = other.goal
                case .pace: result.ratePerWeek = other.ratePerWeek
                case .targets: result.targets = other.targets
                case .training:
                    result.trainingTargets = other.trainingTargets
                    result.trainingDays = other.trainingDays
                case .targetWeight: result.targetWeight = other.targetWeight
                }
            }
            return result
        }
    }

    /// The page as stored values (an unset birth year or height is 0; training days that are off
    /// store no weekdays).
    public var stored: Stored {
        var values = Stored()
        values.sex = sex.rawValue
        values.birthYear = birthYear ?? 0
        values.heightCm = heightCm ?? 0
        values.activity = activity.rawValue
        values.macroSplit = splitID
        values.focusNutrients = focus.map(\.rawValue).joined(separator: ",")
        values.activityBonusShare = activityShare
        values.goal = goal.rawValue
        values.ratePerWeek = ratePerWeek
        values.targets = targets.encoded
        values.trainingTargets = trainingTargets?.encoded ?? ""
        values.trainingDays = trainingOn ? trainingDays.encoded : ""
        values.targetWeight = targetWeight
        return values
    }
}
