import Foundation
import BinisoftKitCore

// What Ask Nina's reading tools answer: compact JSON with members in a fixed order, numbers
// rounded the way Nina shows them (kcal whole, grams to one decimal). The app gathers plain facts
// from the store (`App/Sources/AI/NinaToolbox*.swift`); everything here is pure. Values read
// live from Apple Health come in only when "Share Apple Health values" is on – the app leaves
// them out of the facts otherwise.

extension AIAssistant {
    // MARK: get_profile_and_plan

    /// The person's goals, plan and meal slots.
    public struct ProfileFacts: Equatable, Sendable {
        /// One day ahead: its day type and goals.
        public struct Upcoming: Equatable, Sendable {
            public var day: DayKey
            public var dayType: String?
            public var goals: DailyTargets

            public init(day: DayKey, dayType: String? = nil, goals: DailyTargets) {
                self.day = day
                self.dayType = dayType
                self.goals = goals
            }
        }

        /// What Nina knows about the body (typed values; the weight from Health only when shared).
        public struct Body: Equatable, Sendable {
            public var sex: String
            public var age: Int?
            public var heightCm: Double?
            public var weightKg: Double?
            /// "7-day average", "trend", "latest weigh-in".
            public var weightBasis: String

            public init(sex: String, age: Int? = nil, heightCm: Double? = nil, weightKg: Double? = nil, weightBasis: String = "") {
                self.sex = sex
                self.age = age
                self.heightCm = heightCm
                self.weightKg = weightKg
                self.weightBasis = weightBasis
            }
        }

        public var today: DayKey
        /// The profile's goals (days without a day type).
        public var goals: DailyTargets
        /// "Lose weight", "Keep my weight", "Gain weight", with the rate – without a plan.
        public var weightGoal: String?
        public var plan: CoachPlan
        /// The active revision's goals per day type id.
        public var dayTypeGoals: [String: DailyTargets]
        public var upcoming: [Upcoming]
        public var meals: [MealSlot]
        public var focus: [Nutrient]
        public var language: FoodLanguage
        public var dayStartHour: Int
        public var body: Body?
        /// Active energy from Health counts towards the energy goal (share 0…1); only when shared.
        public var activityBonusShare: Double?

        public init(today: DayKey, goals: DailyTargets, weightGoal: String? = nil, plan: CoachPlan = CoachPlan(),
                    dayTypeGoals: [String: DailyTargets] = [:], upcoming: [Upcoming] = [], meals: [MealSlot],
                    focus: [Nutrient] = [], language: FoodLanguage = .english, dayStartHour: Int = 0, body: Body? = nil,
                    activityBonusShare: Double? = nil) {
            self.today = today
            self.goals = goals
            self.weightGoal = weightGoal
            self.plan = plan
            self.dayTypeGoals = dayTypeGoals
            self.upcoming = upcoming
            self.meals = meals
            self.focus = focus
            self.language = language
            self.dayStartHour = dayStartHour
            self.body = body
            self.activityBonusShare = activityBonusShare
        }
    }

    public static func profile(_ facts: ProfileFacts, calendar: Calendar = .current) -> AIJSON {
        var members: [AIJSON.Member] = [
            AIJSON.Member("today", .string(facts.today.rawValue)),
            AIJSON.Member("energy_unit", "kcal"),
            AIJSON.Member("food_names", .string(facts.language == .german ? "German" : "English")),
            AIJSON.Member("goals", goalsJSON(facts.goals)),
        ]
        if let weightGoal = facts.weightGoal, !facts.plan.isSetUp {
            members.append(AIJSON.Member("weight_goal", .string(weightGoal)))
        }
        if let share = facts.activityBonusShare, share > 0 {
            members.append(AIJSON.Member("activity_bonus", .string(
                "\(Int((share * 100).rounded())) % of the active energy Apple Health measures is added to the day's energy goal")))
        }
        let plan = facts.plan
        if plan.isSetUp {
            members.append(AIJSON.Member("plan", planJSON(plan, goals: facts.dayTypeGoals, today: facts.today)))
        }
        if !facts.upcoming.isEmpty {
            members.append(AIJSON.Member("next_days", .array(facts.upcoming.map { day in
                var fields: [AIJSON.Member] = [
                    AIJSON.Member("day", .string(day.day.rawValue)),
                    AIJSON.Member("weekday", .string(Weekdays.shortNames[day.day.weekday(calendar: calendar) - 1])),
                ]
                if let type = day.dayType { fields.append(AIJSON.Member("day_type", .string(type))) }
                fields.append(AIJSON.Member("energy_kcal", number(day.goals.energy, decimals: 0)))
                fields.append(AIJSON.Member("protein_g", number(day.goals.protein, decimals: 0)))
                return .object(fields)
            })))
        }
        members.append(AIJSON.Member("meal_slots", .array(facts.meals.map { slot in
            .object([
                AIJSON.Member("id", .string(slot.id)),
                AIJSON.Member("name", .string(slot.name)),
                AIJSON.Member("time", .string(ClockTime.text(slot.minutes))),
            ])
        })))
        if facts.dayStartHour > 0 {
            members.append(AIJSON.Member("diary_day_starts", .string(ClockTime.text(facts.dayStartHour * 60))))
        }
        if !facts.focus.isEmpty {
            members.append(AIJSON.Member("focus_nutrients", .array(facts.focus.map { .string($0.title) })))
        }
        if let body = facts.body {
            var fields: [AIJSON.Member] = [AIJSON.Member("sex", .string(body.sex))]
            if let age = body.age { fields.append(AIJSON.Member("age", .number(Double(age)))) }
            if let height = body.heightCm { fields.append(AIJSON.Member("height_cm", number(height, decimals: 0))) }
            if let weight = body.weightKg {
                fields.append(AIJSON.Member("weight_kg", number(weight, decimals: 1)))
                if !body.weightBasis.isEmpty { fields.append(AIJSON.Member("weight_basis", .string(body.weightBasis))) }
            }
            members.append(AIJSON.Member("body", .object(fields)))
        }
        return .object(members)
    }

    static func planJSON(_ plan: CoachPlan, goals: [String: DailyTargets], today: DayKey) -> AIJSON {
        var members: [AIJSON.Member] = []
        if let phase = plan.activePhase(on: today) {
            members.append(AIJSON.Member("active_phase", phaseJSON(phase, today: today)))
        }
        let upcoming = plan.phases.filter { !$0.isStarted && $0.status != .done }
            .sorted { ($0.start?.rawValue ?? "9") < ($1.start?.rawValue ?? "9") }
        if let next = upcoming.first {
            members.append(AIJSON.Member("next_phase", phaseJSON(next, today: today)))
        }
        if !plan.dayTypes.isEmpty {
            members.append(AIJSON.Member("day_types", .array(plan.dayTypes.map { type in
                var fields: [AIJSON.Member] = [
                    AIJSON.Member("id", .string(type.id)),
                    AIJSON.Member("name", .string(type.emoji.isEmpty ? type.name : "\(type.name) \(type.emoji)")),
                    AIJSON.Member("when", .string(scheduleText(type))),
                ]
                if let own = goals[type.id] { fields.append(AIJSON.Member("goals", goalsJSON(own))) }
                return .object(fields)
            })))
        }
        let protein = plan.protein
        if protein.isSet || protein.count > 0 || !protein.meals.isEmpty {
            var fields: [AIJSON.Member] = []
            if protein.mealMin > 0 { fields.append(AIJSON.Member("per_meal_min_g", number(protein.mealMin, decimals: 0))) }
            if protein.mealMax > 0 { fields.append(AIJSON.Member("per_meal_max_g", number(protein.mealMax, decimals: 0))) }
            if protein.count > 0 { fields.append(AIJSON.Member("protein_meals_per_day", .number(Double(protein.count)))) }
            if !protein.meals.isEmpty {
                fields.append(AIJSON.Member("counting_meals", .array(protein.meals.map { .string($0) })))
            }
            members.append(AIJSON.Member("protein", .object(fields)))
        }
        if !plan.checks.isEmpty {
            members.append(AIJSON.Member("daily_checks", .array(plan.checks.map { check in
                var fields: [AIJSON.Member] = [AIJSON.Member("name", .string(check.name))]
                if !check.dose.isEmpty { fields.append(AIJSON.Member("dose", .string(check.dose))) }
                fields.append(AIJSON.Member("when", .string(timingText(check.timing))))
                fields.append(AIJSON.Member("days", .string(checkDaysText(check.days, plan: plan))))
                if check.isOptional { fields.append(AIJSON.Member("optional", true)) }
                return .object(fields)
            })))
        }
        if let pause = plan.pause(on: today) {
            members.append(AIJSON.Member("paused_today", .string(pause.reason.rawValue)))
        }
        let notes = plan.notes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !notes.isEmpty { members.append(AIJSON.Member("plan_notes", .array(notes.map { .string($0) }))) }
        return .object(members)
    }

    static func phaseJSON(_ phase: CoachPlan.Phase, today: DayKey) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("name", .string(phase.name)),
            AIJSON.Member("goal", .string(phase.goal.rawValue)),
        ]
        if let start = phase.start { fields.append(AIJSON.Member("start", .string(start.rawValue))) }
        if let end = phase.end { fields.append(AIJSON.Member("end", .string(end.rawValue + (phase.endApprox ? " (about)" : "")))) }
        if phase.rateMin > 0 || phase.rateMax > 0, phase.goal != .maintain {
            let sign = phase.goal == .lose ? "-" : "+"
            let range = phase.rateMin == phase.rateMax || phase.rateMax == 0
                ? "\(sign)\(NumberText.plain(phase.rateMin, decimals: 2))"
                : "\(sign)\(NumberText.plain(phase.rateMin, decimals: 2)) to \(sign)\(NumberText.plain(phase.rateMax, decimals: 2))"
            fields.append(AIJSON.Member("rate_kg_per_week", .string(range)))
        }
        if phase.targetWeight > 0 { fields.append(AIJSON.Member("target_weight_kg", number(phase.targetWeight, decimals: 1))) }
        if let week = phase.weekText(on: today) { fields.append(AIJSON.Member("week", .string(week))) }
        if !phase.note.isEmpty { fields.append(AIJSON.Member("note", .string(phase.note))) }
        return .object(fields)
    }

    static func scheduleText(_ type: CoachPlan.DayType) -> String {
        switch type.schedule {
        case .fixed: type.weekdays.summary
        case .flexible: type.perWeek > 0 ? "picked by hand, about \(type.perWeek) per week" : "picked by hand"
        case .default: "every other day"
        }
    }

    static func timingText(_ timing: CoachPlan.CheckTiming) -> String {
        switch timing {
        case .anytime: "anytime"
        case .meal(let id): "with \(id)"
        case .time(let minutes): ClockTime.text(minutes)
        }
    }

    static func checkDaysText(_ days: CoachPlan.CheckDays, plan: CoachPlan) -> String {
        switch days {
        case .daily: "daily"
        case .weekdays(let weekdays): weekdays.summary
        case .dayTypes(let ids): "on " + ids.map { plan.dayType(id: $0)?.name ?? $0 }.joined(separator: ", ") + " days"
        }
    }

    /// Goals as numbers with their units in the keys.
    static func goalsJSON(_ goals: DailyTargets) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("energy_kcal", number(goals.energy, decimals: 0)),
            AIJSON.Member("protein_g", number(goals.protein, decimals: 0)),
            AIJSON.Member("carbs_g", number(goals.carbs, decimals: 0)),
            AIJSON.Member("fat_g", number(goals.fat, decimals: 0)),
        ]
        if goals.fiber > 0 { fields.append(AIJSON.Member("fiber_g", number(goals.fiber, decimals: 0))) }
        if goals.sugarMax > 0 { fields.append(AIJSON.Member("sugar_max_g", number(goals.sugarMax, decimals: 0))) }
        if goals.saturatedFatMax > 0 {
            fields.append(AIJSON.Member("saturated_fat_max_g", number(goals.saturatedFatMax, decimals: 0)))
        }
        if goals.sodiumMax > 0 { fields.append(AIJSON.Member("sodium_max_mg", number(goals.sodiumMax, decimals: 0))) }
        if goals.water > 0 { fields.append(AIJSON.Member("water_ml", number(goals.water, decimals: 0))) }
        return .object(fields)
    }

    // MARK: get_days

    /// One diary entry as the assistant sees it.
    public struct EntryFact: Equatable, Sendable {
        public var id: String
        public var meal: String
        /// The food's id (`FoodRef` raw value), "" for a quick entry without a food.
        public var food: String
        public var name: String
        public var brand: String
        /// "150 g", "2 × slice (60 g)".
        public var amount: String
        public var nutrients: NutrientValues
        public var status: EntryStatus
        /// Minutes after midnight.
        public var minutes: Int?
        public var note: String

        public init(id: String, meal: String, food: String = "", name: String, brand: String = "", amount: String,
                    nutrients: NutrientValues, status: EntryStatus = .eaten, minutes: Int? = nil, note: String = "") {
            self.id = id
            self.meal = meal
            self.food = food
            self.name = name
            self.brand = brand
            self.amount = amount
            self.nutrients = nutrients
            self.status = status
            self.minutes = minutes
            self.note = note
        }
    }

    /// One day of the diary.
    public struct DayFact: Equatable, Sendable {
        public var day: DayKey
        public var dayType: String?
        public var goals: DailyTargets
        public var entries: [EntryFact]
        public var water: Double
        public var checksDone: [String]
        public var checksOpen: [String]
        /// "ill", "travel", a plan pause …
        public var marks: [String]
        /// kcal added to the energy goal from Apple Health; only when shared.
        public var activityBonus: Double?

        public init(day: DayKey, dayType: String? = nil, goals: DailyTargets, entries: [EntryFact] = [], water: Double = 0,
                    checksDone: [String] = [], checksOpen: [String] = [], marks: [String] = [], activityBonus: Double? = nil) {
            self.day = day
            self.dayType = dayType
            self.goals = goals
            self.entries = entries
            self.water = water
            self.checksDone = checksDone
            self.checksOpen = checksOpen
            self.marks = marks
            self.activityBonus = activityBonus
        }
    }

    /// The nutrients a day answer lists per entry and in the totals.
    static let dayNutrients: [Nutrient] = [.energy, .protein, .carbs, .fat, .fiber]

    public static func days(_ days: [DayFact], meals: [MealSlot], today: DayKey, calendar: Calendar = .current) -> AIJSON {
        let order = Dictionary(meals.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        return .object([
            AIJSON.Member("days", .array(days.map { day in
                dayJSON(day, order: order, today: today, calendar: calendar)
            })),
        ])
    }

    static func dayJSON(_ fact: DayFact, order: [String: Int], today: DayKey, calendar: Calendar) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("day", .string(fact.day.rawValue)),
            AIJSON.Member("weekday", .string(Weekdays.shortNames[fact.day.weekday(calendar: calendar) - 1])),
        ]
        if fact.day == today { fields.append(AIJSON.Member("is_today", true)) }
        if let type = fact.dayType { fields.append(AIJSON.Member("day_type", .string(type))) }
        fields.append(AIJSON.Member("goals", goalsJSON(fact.goals)))
        if let bonus = fact.activityBonus, bonus > 0 {
            fields.append(AIJSON.Member("activity_bonus_kcal", number(bonus, decimals: 0)))
        }
        let eaten = NutrientValues.sum(fact.entries.filter { $0.status == .eaten }.map(\.nutrients))
        let planned = NutrientValues.sum(fact.entries.filter { $0.status == .planned }.map(\.nutrients))
        fields.append(AIJSON.Member("eaten", nutrientsJSON(eaten, dayNutrients, all: true)))
        if !planned.isEmpty { fields.append(AIJSON.Member("planned", nutrientsJSON(planned, dayNutrients, all: true))) }
        fields.append(AIJSON.Member("water_ml", number(fact.water, decimals: 0)))
        let sorted = fact.entries.filter { $0.status != .skipped }.sorted { lhs, rhs in
            let left = order[lhs.meal] ?? Int.max, right = order[rhs.meal] ?? Int.max
            if left != right { return left < right }
            return (lhs.minutes ?? 0) < (rhs.minutes ?? 0)
        }
        fields.append(AIJSON.Member("entries", .array(sorted.map(entryJSON))))
        if !fact.checksDone.isEmpty { fields.append(AIJSON.Member("checks_done", .array(fact.checksDone.map { .string($0) }))) }
        if !fact.checksOpen.isEmpty { fields.append(AIJSON.Member("checks_open", .array(fact.checksOpen.map { .string($0) }))) }
        if !fact.marks.isEmpty { fields.append(AIJSON.Member("marked", .array(fact.marks.map { .string($0) }))) }
        return .object(fields)
    }

    static func entryJSON(_ entry: EntryFact) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("id", .string(entry.id)),
            AIJSON.Member("meal", .string(entry.meal)),
        ]
        if !entry.food.isEmpty { fields.append(AIJSON.Member("food", .string(entry.food))) }
        fields.append(AIJSON.Member("name", .string(entry.brand.isEmpty ? entry.name : "\(entry.name) (\(entry.brand))")))
        fields.append(AIJSON.Member("amount", .string(entry.amount)))
        for nutrient in dayNutrients {
            guard let value = entry.nutrients[nutrient] else { continue }
            fields.append(AIJSON.Member(nutrient == .energy ? "kcal" : key(for: nutrient), number(value, for: nutrient)))
        }
        fields.append(AIJSON.Member("status", .string(entry.status.rawValue)))
        if let minutes = entry.minutes { fields.append(AIJSON.Member("time", .string(ClockTime.text(minutes)))) }
        if !entry.note.isEmpty { fields.append(AIJSON.Member("note", .string(entry.note))) }
        return .object(fields)
    }

    /// `{"energy_kcal": 512, "protein_g": 32.5, …}`: the known values among `nutrients` (all of
    /// them as 0 when unknown with `all`).
    static func nutrientsJSON(_ values: NutrientValues, _ nutrients: [Nutrient], all: Bool = false) -> AIJSON {
        .object(nutrients.compactMap { nutrient in
            guard let value = values[nutrient] ?? (all ? 0 : nil) else { return nil }
            return AIJSON.Member(key(for: nutrient), number(value, for: nutrient))
        })
    }

    // MARK: get_history_summary

    /// One day for the history: what was eaten against the goals.
    public struct HistoryDay: Equatable, Sendable {
        public var day: DayKey
        /// Something eaten was logged (planned-only days don't count).
        public var isLogged: Bool
        /// A plan pause (illness, travel): not counted against the plan.
        public var isPaused: Bool
        public var eaten: NutrientValues
        public var goals: DailyTargets
        public var water: Double

        public init(day: DayKey, isLogged: Bool, isPaused: Bool = false, eaten: NutrientValues = NutrientValues(),
                    goals: DailyTargets, water: Double = 0) {
            self.day = day
            self.isLogged = isLogged
            self.isPaused = isPaused
            self.eaten = eaten
            self.goals = goals
            self.water = water
        }
    }

    /// A weigh-in.
    public struct WeighIn: Equatable, Sendable {
        public var day: DayKey
        public var kilograms: Double
        public var fromHealth: Bool

        public init(day: DayKey, kilograms: Double, fromHealth: Bool = false) {
            self.day = day
            self.kilograms = kilograms
            self.fromHealth = fromHealth
        }
    }

    /// A body measurement (tape, body fat …) as plain values.
    public struct Measurement: Equatable, Sendable {
        public var day: DayKey
        /// "tape", "assessment", "bodyFat".
        public var kind: String
        /// Site or value name → number ("waist" → 82.5).
        public var values: [String: Double]

        public init(day: DayKey, kind: String, values: [String: Double]) {
            self.day = day
            self.kind = kind
            self.values = values
        }
    }

    /// A phase decision (started, postponed, a review's choice, ended).
    public struct PhaseDecision: Equatable, Sendable {
        public var day: DayKey
        public var phase: String
        public var event: String

        public init(day: DayKey, phase: String, event: String) {
            self.day = day
            self.phase = phase
            self.event = event
        }
    }

    public struct HistoryFacts: Equatable, Sendable {
        public var today: DayKey
        public var weeks: Int
        public var days: [HistoryDay]
        public var weighIns: [WeighIn]
        public var measurements: [Measurement]
        public var checkIns: [CheckInSnapshot]
        public var decisions: [PhaseDecision]
        /// Health weigh-ins are part of `weighIns` (only when shared).
        public var includesHealth: Bool

        public init(today: DayKey, weeks: Int, days: [HistoryDay], weighIns: [WeighIn] = [], measurements: [Measurement] = [],
                    checkIns: [CheckInSnapshot] = [], decisions: [PhaseDecision] = [], includesHealth: Bool = false) {
            self.today = today
            self.weeks = weeks
            self.days = days
            self.weighIns = weighIns
            self.measurements = measurements
            self.checkIns = checkIns
            self.decisions = decisions
            self.includesHealth = includesHealth
        }
    }

    /// The first day of the history: the Monday `weeks - 1` weeks before this week's.
    public static func historyStart(today: DayKey, weeks: Int, calendar: Calendar = .current) -> DayKey {
        today.startOfWeek(calendar: calendar).adding(days: -7 * (max(1, weeks) - 1), calendar: calendar)
    }

    public static func history(_ facts: HistoryFacts, calendar: Calendar = .current) -> AIJSON {
        let start = historyStart(today: facts.today, weeks: facts.weeks, calendar: calendar)
        var weeks: [AIJSON] = []
        let byDay = Dictionary(facts.days.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
        let weights = facts.weighIns.filter { $0.day >= start && $0.day <= facts.today }
        for index in 0..<max(1, facts.weeks) {
            let monday = start.adding(days: 7 * index, calendar: calendar)
            let end = min(monday.adding(days: 6, calendar: calendar), facts.today)
            guard monday <= end else { continue }
            let days = DayKey.range(monday, through: end, calendar: calendar).compactMap { byDay[$0] }
            weeks.append(weekJSON(monday: monday, end: end, days: days,
                                  weights: weights.filter { $0.day >= monday && $0.day <= end }))
        }
        var members: [AIJSON.Member] = [
            AIJSON.Member("from", .string(start.rawValue)),
            AIJSON.Member("to", .string(facts.today.rawValue)),
            AIJSON.Member("weeks", .array(weeks)),
        ]
        let counted = facts.days.filter { $0.day >= start && !$0.isPaused }
        let logged = counted.filter(\.isLogged)
        if !logged.isEmpty {
            let onPlan = logged.filter(isOnPlan).count
            members.append(AIJSON.Member("all_weeks", .object([
                AIJSON.Member("logged_days", .number(Double(logged.count))),
                AIJSON.Member("days_on_plan", .number(Double(onPlan))),
                AIJSON.Member("average", averageJSON(logged)),
                AIJSON.Member("average_goal_kcal", number(logged.map(\.goals.energy).reduce(0, +) / Double(logged.count), decimals: 0)),
            ])))
        }
        if !weights.isEmpty {
            var fields: [AIJSON.Member] = [
                AIJSON.Member("weigh_ins", .number(Double(weights.count))),
                AIJSON.Member("first", weighInJSON(weights.first!)),
                AIJSON.Member("last", weighInJSON(weights.last!)),
            ]
            if let slope = weeklySlope(weights, calendar: calendar) {
                fields.append(AIJSON.Member("trend_kg_per_week", number(slope, decimals: 2)))
            }
            fields.append(AIJSON.Member("source", .string(facts.includesHealth
                ? "typed into Nina and from Apple Health" : "typed into Nina (Apple Health values not shared)")))
            members.append(AIJSON.Member("weight", .object(fields)))
        } else if !facts.includesHealth {
            members.append(AIJSON.Member("weight", .object([
                AIJSON.Member("weigh_ins", 0),
                AIJSON.Member("source", "typed into Nina (Apple Health values not shared)"),
            ])))
        }
        let measured = facts.measurements.filter { $0.day >= start }.sorted { $0.day < $1.day }
        if !measured.isEmpty {
            members.append(AIJSON.Member("measurements", .array(measured.map { item in
                .object([
                    AIJSON.Member("day", .string(item.day.rawValue)),
                    AIJSON.Member("kind", .string(item.kind)),
                    AIJSON.Member("values", .object(item.values.keys.sorted().map { key in
                        AIJSON.Member(key, number(item.values[key] ?? 0, decimals: 1))
                    })),
                ])
            })))
        }
        let checkIns = facts.checkIns.filter { $0.day >= start }.sorted { $0.day < $1.day }
        if !checkIns.isEmpty {
            members.append(AIJSON.Member("check_ins", .array(checkIns.map { checkInJSON($0, includesHealth: facts.includesHealth) })))
        }
        let decisions = facts.decisions.filter { $0.day >= start }.sorted { $0.day < $1.day }
        if !decisions.isEmpty {
            members.append(AIJSON.Member("phase_decisions", .array(decisions.map { decision in
                .object([
                    AIJSON.Member("day", .string(decision.day.rawValue)),
                    AIJSON.Member("phase", .string(decision.phase)),
                    AIJSON.Member("decision", .string(decision.event)),
                ])
            })))
        }
        return .object(members)
    }

    static func isOnPlan(_ day: HistoryDay) -> Bool {
        Adherence.isInKcalBand(eaten: day.eaten.energy, target: day.goals.energy)
            && Adherence.isProteinReached(eaten: day.eaten.protein, target: day.goals.protein)
    }

    static func weekJSON(monday: DayKey, end: DayKey, days: [HistoryDay], weights: [WeighIn]) -> AIJSON {
        let counted = days.filter { !$0.isPaused }
        let logged = counted.filter(\.isLogged)
        var fields: [AIJSON.Member] = [
            AIJSON.Member("week_of", .string(monday.rawValue)),
            AIJSON.Member("days", .number(Double(monday.days(to: end) + 1))),
            AIJSON.Member("logged_days", .number(Double(logged.count))),
        ]
        let paused = days.filter(\.isPaused).count
        if paused > 0 { fields.append(AIJSON.Member("paused_days", .number(Double(paused)))) }
        if !logged.isEmpty {
            fields.append(AIJSON.Member("average", averageJSON(logged)))
            let goal = logged.map(\.goals.energy).reduce(0, +) / Double(logged.count)
            let protein = logged.map(\.goals.protein).reduce(0, +) / Double(logged.count)
            fields.append(AIJSON.Member("average_goal", .object([
                AIJSON.Member("energy_kcal", number(goal, decimals: 0)),
                AIJSON.Member("protein_g", number(protein, decimals: 0)),
            ])))
            fields.append(AIJSON.Member("days_on_plan", .number(Double(logged.filter(isOnPlan).count))))
            fields.append(AIJSON.Member("days_kcal_in_range", .number(Double(logged.filter {
                Adherence.isInKcalBand(eaten: $0.eaten.energy, target: $0.goals.energy)
            }.count))))
            fields.append(AIJSON.Member("days_protein_reached", .number(Double(logged.filter {
                Adherence.isProteinReached(eaten: $0.eaten.protein, target: $0.goals.protein)
            }.count))))
        }
        if !weights.isEmpty {
            let average = weights.map(\.kilograms).reduce(0, +) / Double(weights.count)
            fields.append(AIJSON.Member("weight_avg_kg", number(average, decimals: 1)))
            fields.append(AIJSON.Member("weigh_ins", .number(Double(weights.count))))
        }
        return .object(fields)
    }

    static func averageJSON(_ days: [HistoryDay]) -> AIJSON {
        let count = Double(max(days.count, 1))
        var fields: [AIJSON.Member] = []
        for nutrient in dayNutrients {
            let total = days.map { $0.eaten.value(nutrient) }.reduce(0, +)
            fields.append(AIJSON.Member(key(for: nutrient), number(total / count, for: nutrient)))
        }
        fields.append(AIJSON.Member("water_ml", number(days.map(\.water).reduce(0, +) / count, decimals: 0)))
        return .object(fields)
    }

    static func weighInJSON(_ weighIn: WeighIn) -> AIJSON {
        .object([
            AIJSON.Member("day", .string(weighIn.day.rawValue)),
            AIJSON.Member("kg", number(weighIn.kilograms, decimals: 1)),
        ])
    }

    /// Least-squares slope of the weigh-ins in kg per week; nil with fewer than 2 days or under a week.
    static func weeklySlope(_ weights: [WeighIn], calendar: Calendar) -> Double? {
        guard let first = weights.first?.day, weights.count >= 2 else { return nil }
        let points = weights.map { (x: Double(first.days(to: $0.day, calendar: calendar)), y: $0.kilograms) }
        guard let span = points.map(\.x).max(), span >= 7 else { return nil }
        let meanX = points.map(\.x).reduce(0, +) / Double(points.count)
        let meanY = points.map(\.y).reduce(0, +) / Double(points.count)
        let numerator = points.map { ($0.x - meanX) * ($0.y - meanY) }.reduce(0, +)
        let denominator = points.map { ($0.x - meanX) * ($0.x - meanX) }.reduce(0, +)
        guard denominator > 0 else { return nil }
        return numerator / denominator * 7
    }

    static func checkInJSON(_ snapshot: CheckInSnapshot, includesHealth: Bool) -> AIJSON {
        var fields: [AIJSON.Member] = [AIJSON.Member("day", .string(snapshot.day.rawValue))]
        if !snapshot.usesHealthWeights || includesHealth {
            if let avg = snapshot.avg7 { fields.append(AIJSON.Member("weight_avg7_kg", number(avg, decimals: 1))) }
            if let rate = snapshot.rate { fields.append(AIJSON.Member("rate_kg_per_week", number(rate, decimals: 2))) }
        }
        if let kcal = snapshot.kcalAvg { fields.append(AIJSON.Member("kcal_avg", number(kcal, decimals: 0))) }
        if let target = snapshot.kcalTarget { fields.append(AIJSON.Member("kcal_goal", number(target, decimals: 0))) }
        if let logged = snapshot.logged, let days = snapshot.days {
            fields.append(AIJSON.Member("logged_days", .string("\(logged) of \(days)")))
        }
        if let onPlan = snapshot.onPlan { fields.append(AIJSON.Member("days_on_plan", .number(Double(onPlan)))) }
        if let waist = snapshot.waist { fields.append(AIJSON.Member("waist_cm", number(waist, decimals: 1))) }
        if let verdict = snapshot.verdict { fields.append(AIJSON.Member("verdict", .string(verdict.rawValue))) }
        if let decision = snapshot.decision { fields.append(AIJSON.Member("decision", .string(decisionText(decision)))) }
        if let delta = snapshot.deltaKcal, delta != 0 {
            fields.append(AIJSON.Member("change_kcal_per_day", number(delta, decimals: 0)))
        }
        return .object(fields)
    }

    static func decisionText(_ decision: CheckInDecision) -> String {
        switch decision {
        case .applied: "applied the change"
        case .kept: "kept the calories"
        case .edited: "applied an edited change"
        }
    }

    // MARK: search_foods

    /// What kind of food a search match is.
    public enum FoodKind: String, Sendable {
        case builtIn = "built-in"
        case own
        case meal
        case recipe
    }

    public struct FoodMatch: Equatable, Sendable {
        public var record: FoodRecord
        public var kind: FoodKind

        public init(record: FoodRecord, kind: FoodKind) {
            self.record = record
            self.kind = kind
        }
    }

    public static func foods(_ matches: [FoodMatch], query: String, language: FoodLanguage) -> AIJSON {
        var members: [AIJSON.Member] = [
            AIJSON.Member("query", .string(query)),
            AIJSON.Member("matches", .array(matches.map { foodJSON($0, language: language, showsMissing: true) })),
        ]
        if matches.isEmpty {
            members.append(AIJSON.Member("hint", "Nothing found. Try another name (English or German), a simpler word, or define the food in propose_changes."))
        }
        return .object(members)
    }

    /// The foods Log Food's quick log offers Nina for a line it couldn't find (`AIQuickLog`): each
    /// in search_foods' shape, so the model reads the same fields in the chat and in quick log.
    public static func candidateJSON(_ matches: [FoodMatch], language: FoodLanguage) -> [AIJSON] {
        matches.map { foodJSON($0, language: language) }
    }

    /// `showsMissing` (search_foods, Build 85): the tracked values the food lacks, so Nina can offer
    /// to fill them in (quick log's candidates leave it out).
    static func foodJSON(_ match: FoodMatch, language: FoodLanguage, showsMissing: Bool = false) -> AIJSON {
        let record = match.record
        var fields: [AIJSON.Member] = [
            AIJSON.Member("id", .string(record.ref.rawValue)),
            AIJSON.Member("name", .string(record.displayName(language))),
        ]
        let other = language == .german ? record.name : record.nameDE
        if !other.isEmpty, other != record.displayName(language) {
            fields.append(AIJSON.Member(language == .german ? "name_en" : "name_de", .string(other)))
        }
        if !record.brand.isEmpty { fields.append(AIJSON.Member("brand", .string(record.brand))) }
        fields.append(AIJSON.Member("kind", .string(match.kind.rawValue)))
        let per: String
        switch record.unit {
        case .gram: per = "100 g"
        case .milliliter: per = "100 ml"
        case .serving: per = match.kind == .meal ? "the whole meal (1 serving)" : "1 serving"
        }
        fields.append(AIJSON.Member("per", .string(per)))
        fields.append(AIJSON.Member("nutrients", nutrientsJSON(record.nutrients, Nutrient.allCases)))
        if showsMissing {
            let missing = missingNutrients(of: match)
            if !missing.isEmpty { fields.append(AIJSON.Member("missing", .array(missing.map { .string(key(for: $0)) }))) }
        }
        if !record.servings.isEmpty {
            fields.append(AIJSON.Member("portions", .array(record.servings.map { serving in
                .object([
                    AIJSON.Member("name", .string(serving.label(language))),
                    AIJSON.Member(record.unit == .milliliter ? "ml" : (record.unit == .serving ? "servings" : "g"),
                                  number(serving.amount, decimals: 1)),
                ])
            })))
        }
        if record.usualAmount > 0 {
            fields.append(AIJSON.Member("usual_amount", .string("\(NumberText.plain(record.usualAmount, decimals: 1)) \(record.unit.symbol)")))
        }
        if !record.parts.isEmpty, match.kind == .meal || match.kind == .recipe {
            fields.append(AIJSON.Member("contains", .array(record.parts.prefix(12).map { .string($0) })))
        }
        return .object(fields)
    }
}
