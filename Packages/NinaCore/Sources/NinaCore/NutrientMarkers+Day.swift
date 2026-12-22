import Foundation

/// One diary day as the nutrient markers, the nutrition patterns and the day summary read it: what
/// was eaten (with how much of the energy came from foods that list each nutrient), when, at which
/// meal, the water log, the meals planned for the day and the plan's view of the day (targets, day
/// type, training, pause). Built from plain diary values (`NutritionDay.days`); nothing is stored.
public struct NutritionDay: Equatable, Sendable, Identifiable {
    /// One diary entry of the day as the builder needs it.
    public struct Entry: Sendable {
        public var facts: EntryFacts
        /// "rule:<uuid>:<day>" for food a routine planned (`LogEntry.planKey`), "" otherwise.
        public var planKey: String

        public init(_ facts: EntryFacts, planKey: String = "") {
            self.facts = facts
            self.planKey = planKey
        }
    }

    /// Something eaten: when on the diary clock (minutes after midnight; past midnight before the
    /// day starts counts on, 1,500 = 1:00 the next morning), at which meal, its energy and protein.
    public struct Bite: Equatable, Sendable {
        public var minutes: Int
        public var meal: String
        public var energy: Double
        public var protein: Double

        public init(minutes: Int, meal: String, energy: Double, protein: Double = 0) {
            self.minutes = minutes
            self.meal = meal
            self.energy = energy
            self.protein = protein
        }
    }

    /// A meal planned for the day: a routine's meal (all its foods share one plan key) or food
    /// still planned by hand at a meal. Eaten once any of its food is eaten; skipped when all of
    /// it was skipped; open while some of it is still planned.
    public struct PlannedMeal: Equatable, Sendable, Identifiable {
        public enum State: String, Codable, Sendable, CaseIterable {
            case eaten, open, skipped
        }

        /// The plan key, or "meal:<slot id>" for food planned by hand.
        public var id: String
        /// The meal slot id.
        public var meal: String
        /// The first food's name ("Oats"), for texts.
        public var name: String
        /// Planned by a routine (only these are remembered once eaten).
        public var isRoutine: Bool
        public var state: State

        public init(id: String, meal: String, name: String, isRoutine: Bool, state: State) {
            self.id = id
            self.meal = meal
            self.name = name
            self.isRoutine = isRoutine
            self.state = state
        }
    }

    public var day: DayKey
    /// What was eaten (planned and skipped food left out).
    public var eaten: NutrientValues
    /// Per nutrient: kcal of the eaten entries that list a value for it. Coverage = this ÷ energy.
    public var knownEnergy: [Nutrient: Double]
    public var eatenCount: Int
    /// Eaten nutrients per meal slot id.
    public var byMeal: [String: NutrientValues]
    /// Eaten entries in time order.
    public var bites: [Bite]
    /// Eaten entries from the vegetables and legumes groups.
    public var vegetableEntries: Int
    /// Eaten entries of a single food group (not dishes, recipes or quick entries).
    public var groupedEntries: Int
    /// ml from the water log.
    public var water: Double
    public var plannedMeals: [PlannedMeal]
    /// Marked "Log Is Incomplete": it doesn't count in averages.
    public var isIncomplete: Bool

    // The plan's view of the day (the store fills it in; defaults without a plan).

    /// The targets that applied (day type in the active phase, else the profile's).
    public var targets: DailyTargets
    public var dayTypeID: String?
    /// The day type's name ("Gym"), "" without day types.
    public var dayTypeName: String
    /// A day with more to eat (any day type but Rest, or a training weekday).
    public var isTrainingDay: Bool
    /// Coaching was paused: left out of the patterns.
    public var isPaused: Bool
    /// g of protein from which a meal counts as a protein meal (the plan's, else 25 g).
    public var proteinMealMinimum: Double

    public var id: String { day.rawValue }

    public init(day: DayKey, eaten: NutrientValues = NutrientValues(), knownEnergy: [Nutrient: Double] = [:], eatenCount: Int = 0,
                byMeal: [String: NutrientValues] = [:], bites: [Bite] = [], vegetableEntries: Int = 0, groupedEntries: Int = 0,
                water: Double = 0,
                plannedMeals: [PlannedMeal] = [], isIncomplete: Bool = false, targets: DailyTargets = .standard,
                dayTypeID: String? = nil, dayTypeName: String = "", isTrainingDay: Bool = false, isPaused: Bool = false,
                proteinMealMinimum: Double = NutritionDay.defaultProteinMealMinimum) {
        self.day = day
        self.eaten = eaten
        self.knownEnergy = knownEnergy
        self.eatenCount = eatenCount
        self.byMeal = byMeal
        self.bites = bites.sorted { $0.minutes < $1.minutes }
        self.vegetableEntries = vegetableEntries
        self.groupedEntries = groupedEntries
        self.water = max(0, water)
        self.plannedMeals = plannedMeals
        self.isIncomplete = isIncomplete
        self.targets = targets
        self.dayTypeID = dayTypeID
        self.dayTypeName = dayTypeName
        self.isTrainingDay = isTrainingDay
        self.isPaused = isPaused
        self.proteinMealMinimum = proteinMealMinimum
    }

    /// A protein meal without a plan minimum: 25 g.
    public static let defaultProteinMealMinimum = 25.0

    /// One day from its diary entries (other days' entries are ignored). `dayStartHour`: the hour
    /// the diary day starts, so a 1 am snack that still counts for the day is late, not early.
    public init(day: DayKey, entries: [Entry], water: Double = 0, isIncomplete: Bool = false, dayStartHour: Int = 0,
                calendar: Calendar = .current) {
        var eaten = NutrientValues()
        var known: [Nutrient: Double] = [:]
        var count = 0
        var byMeal: [String: NutrientValues] = [:]
        var bites: [Bite] = []
        var vegetables = 0
        var grouped = 0
        var planned: [String: (meal: String, name: String, routine: Bool, states: [EntryStatus])] = [:]
        var plannedOrder: [String] = []
        for entry in entries where entry.facts.day == day {
            let facts = entry.facts
            if !entry.planKey.isEmpty || facts.status == .planned {
                let key = entry.planKey.isEmpty ? "meal:" + facts.meal : entry.planKey
                if planned[key] == nil {
                    planned[key] = (facts.meal, facts.name, !entry.planKey.isEmpty, [])
                    plannedOrder.append(key)
                }
                planned[key]?.states.append(facts.status)
            }
            guard facts.status == .eaten else { continue }
            count += 1
            eaten += facts.nutrients
            byMeal[facts.meal, default: NutrientValues()] += facts.nutrients
            let energy = facts.nutrients.energy
            for nutrient in facts.nutrients.known where nutrient != .energy {
                known[nutrient, default: 0] += energy
            }
            let minutes = ClockTime.diaryMinutes(ClockTime.minutes(of: facts.time, calendar: calendar), dayStartHour: dayStartHour)
            bites.append(Bite(minutes: minutes, meal: facts.meal, energy: energy, protein: facts.nutrients.value(.protein)))
            // Recipes are "dishes" and quick entries "other": they say nothing about vegetables.
            if facts.category != .other, facts.category != .dishes {
                grouped += 1
                if facts.category == .vegetables || facts.category == .legumes { vegetables += 1 }
            }
        }
        let meals: [PlannedMeal] = plannedOrder.compactMap { key in
            guard let group = planned[key] else { return nil }
            let state: PlannedMeal.State
            if group.states.contains(.eaten) {
                state = .eaten
            } else if group.states.contains(.planned) {
                state = .open
            } else {
                state = .skipped
            }
            return PlannedMeal(id: key, meal: group.meal, name: group.name, isRoutine: group.routine, state: state)
        }
        self.init(day: day, eaten: eaten, knownEnergy: known, eatenCount: count, byMeal: byMeal, bites: bites,
                  vegetableEntries: vegetables, groupedEntries: grouped, water: water, plannedMeals: meals, isIncomplete: isIncomplete)
    }

    /// Every day from `start` through `end` (unlogged days included), from entries of any days.
    /// `water`: ml per day; `incomplete`: the days marked "Log Is Incomplete".
    public static func days(from start: DayKey, through end: DayKey, entries: [Entry], water: [DayKey: Double] = [:],
                            incomplete: Set<DayKey> = [], dayStartHour: Int = 0, calendar: Calendar = .current) -> [NutritionDay] {
        guard start <= end else { return [] }
        let byDay = Dictionary(grouping: entries, by: { $0.facts.day })
        return DayKey.range(start, through: end, calendar: calendar).map { day in
            NutritionDay(day: day, entries: byDay[day] ?? [], water: water[day] ?? 0, isIncomplete: incomplete.contains(day),
                         dayStartHour: dayStartHour, calendar: calendar)
        }
    }

    // MARK: Reading

    /// Something eaten was logged.
    public var isLogged: Bool { eatenCount > 0 }
    /// Counts in averages: logged and not marked incomplete.
    public var counts: Bool { isLogged && !isIncomplete }
    public var energy: Double { eaten.energy }
    /// Eaten minus the day's energy target (negative = under).
    public var balance: Double { energy - targets.energy }

    /// Share of the day's energy from foods that list `nutrient` (0…1; 0 without energy).
    public func coverage(_ nutrient: Nutrient) -> Double {
        guard energy > 0 else { return 0 }
        return min(1, (knownEnergy[nutrient] ?? 0) / energy)
    }

    /// kcal eaten from `minutes` on (diary clock).
    public func energy(from minutes: Int) -> Double {
        bites.filter { $0.minutes >= minutes }.map(\.energy).reduce(0, +)
    }

    /// kcal eaten before `minutes` (diary clock).
    public func energy(before minutes: Int) -> Double {
        bites.filter { $0.minutes < minutes }.map(\.energy).reduce(0, +)
    }

    /// Meals with at least `minimum` g of protein (whole grams, as the meal header pill counts).
    public func proteinMeals(minimum: Double) -> Int {
        byMeal.values.filter { ProteinMeals.reaches($0.value(.protein), minimum: minimum) }.count
    }

    /// Within the day band of the energy target (±10 % or ±150 kcal, whichever is larger).
    public var isEnergyInBand: Bool { Adherence.isInKcalBand(eaten: energy, target: targets.energy) }

    /// Over the band's top.
    public var isEnergyOver: Bool { energy > targets.energy + Adherence.kcalBand(target: targets.energy) + 1e-9 }

    /// At least 90 % of the protein target.
    public var isProteinReached: Bool { Adherence.isProteinReached(eaten: eaten.value(.protein), target: targets.protein) }
}
