import Foundation
import SwiftData
import NinaCore

/// The diary as the nutrient markers, the nutrition patterns and the day summary read it: the
/// entries with their plan keys and the water log, fetched in one go – off the main thread in a
/// context of its own (`raw(container:)`), on the main context for in-memory stores (the demo, the
/// tour's practice page) – handing back only plain values. The plan's view of each day comes from
/// the store afterwards (`NinaStore.nutritionDays`).
enum NutritionRead {
    struct Raw: Sendable {
        var entries: [NutritionDay.Entry] = []
        /// ml from the water log per day.
        var water: [DayKey: Double] = [:]
    }

    static func raw(context: ModelContext, from start: DayKey, through end: DayKey) -> Raw {
        guard start <= end else { return Raw() }
        let first = start.rawValue, last = end.rawValue
        let entries = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.day >= first && $0.day <= last && $0.deletedAt == nil },
            sortBy: [SortDescriptor(\.day), SortDescriptor(\.time)]
        )
        let list = ((try? context.fetch(entries)) ?? []).map { NutritionDay.Entry($0.facts, planKey: $0.planKey) }
        let water = FetchDescriptor<WaterLog>(
            predicate: #Predicate<WaterLog> { $0.day >= first && $0.day <= last && $0.deletedAt == nil }
        )
        var byDay: [DayKey: Double] = [:]
        for log in (try? context.fetch(water)) ?? [] {
            byDay[log.dayKey, default: 0] += log.amount
        }
        return Raw(entries: list, water: byDay)
    }

    /// The same, read off the main thread. Saves reach it after they are written (`dataVersion`),
    /// so a context of its own sees them.
    static func raw(container: ModelContainer, from start: DayKey, through end: DayKey) async -> Raw {
        let read = Task.detached(priority: .userInitiated) { () -> Raw in
            NutritionRead.raw(context: ModelContext(container), from: start, through: end)
        }
        return await read.value
    }
}

extension NinaStore {
    /// Every day from `start` through `end` with what was eaten and the plan's view of it: the
    /// targets that applied, the day type, training or rest, a pause, the protein-meal minimum.
    func nutritionDays(_ raw: NutritionRead.Raw, from start: DayKey, through end: DayKey,
                       settings: NinaSettings? = nil) -> [NutritionDay] {
        let settings = settings ?? self.settings
        let plan = settings.plan
        let hasPlan = plan.isSetUp
        let incomplete = incompleteDays(from: start, through: end)
        // A protein meal: the plan's minimum per meal, else 25 g.
        let mealMinimum = hasPlan && plan.protein.mealMin > 0 ? plan.protein.mealMin : NutritionDay.defaultProteinMealMinimum
        let days = NutritionDay.days(from: start, through: end, entries: raw.entries, water: raw.water, incomplete: incomplete,
                                     dayStartHour: settings.dayStartHour, calendar: calendar)
        return days.map { (read: NutritionDay) -> NutritionDay in
            var day = read
            day.targets = settings.targets(for: day.day, calendar: calendar)
            let type = settings.dayType(for: day.day, calendar: calendar)
            day.dayTypeID = type?.id
            day.dayTypeName = type?.name ?? ""
            day.isTrainingDay = settings.isTrainingDay(day.day, calendar: calendar)
            day.isPaused = hasPlan && plan.isPaused(on: day.day)
            day.proteinMealMinimum = mealMinimum
            return day
        }
    }

    /// Who the reference values are for: sex and age from the profile (neutral adult values
    /// without them), the latest weigh-in typed in Nina – or a newer one from Apple Health, only
    /// when the caller passes Health's readings (read live, never stored) – and the protein goal.
    func markerPerson(health: [WeightSignal.Reading] = [], proteinTarget: Double? = nil) -> NutrientMarkers.Person {
        let profile = profile()
        let sex = Sex(rawValue: profile?.sex ?? "") ?? .unspecified
        let birthYear = profile?.birthYear ?? 0
        let age = birthYear > 0 ? GoalCalculator.age(birthYear: birthYear, calendar: calendar) : nil
        var latest: (time: Date, kilograms: Double)?
        if let typed = weights().last(where: { $0.kilograms > 0 }) {
            latest = (typed.time, typed.kilograms)
        }
        if let read = health.filter({ $0.kilograms > 0 }).max(by: { $0.time < $1.time }),
           read.time > (latest?.time ?? .distantPast) {
            latest = (read.time, read.kilograms)
        }
        return NutrientMarkers.Person(sex: sex, age: age, weightKg: latest?.kilograms, proteinTarget: proteinTarget)
    }

    /// The protein goal of the person's last 7 days (nil without a profile: the standard targets
    /// aren't anyone's goal).
    func markerProteinTarget(through day: DayKey, settings: NinaSettings? = nil) -> Double? {
        guard profile() != nil else { return nil }
        let settings = settings ?? self.settings
        let start = day.adding(days: -6, calendar: calendar)
        let targets = DayKey.range(start, through: day, calendar: calendar).map { settings.targets(for: $0, calendar: calendar).protein }
        let average = targets.reduce(0, +) / Double(max(targets.count, 1))
        return average > 0 ? average.rounded() : nil
    }

    /// The maintenance measured from the 4 weeks through `day` (the coach's rule: paused and
    /// incomplete days left out); nil when the weigh-ins or the log don't allow it.
    func measuredMaintenance(_ raw: NutritionRead.Raw, through day: DayKey, today: DayKey, health: [WeightSignal.Reading] = [],
                             settings: NinaSettings? = nil) -> Double? {
        let settings = settings ?? self.settings
        let start = day.adding(days: -27, calendar: calendar)
        let byDay = Dictionary(grouping: raw.entries.map(\.facts).filter { $0.day >= start && $0.day <= day }, by: \.day)
        let totals = DayKey.range(start, through: day, calendar: calendar).map { DayTotals(day: $0, entries: byDay[$0] ?? []) }
        let signal = weightSignal(adding: health, settings: settings)
        return CoachMaintenance.measured(totals: totals, weights: signal.morningWeights, through: day, today: today,
                                         incomplete: incompleteDays(from: start, through: day), plan: settings.plan,
                                         calendar: calendar)?.kilocalories
    }

    /// What the day summary of `day` needs, from days read through at least `day` (its week and
    /// the 4 weeks before for the markers): the checks due and done, the phase's weekly rate (or,
    /// without a phase, `maintenance`), tomorrow's goal and day type.
    func daySummaryInput(for day: DayKey, days: [NutritionDay], person: NutrientMarkers.Person, maintenance: Double? = nil,
                         settings: NinaSettings? = nil) -> DaySummary.Input {
        let settings = settings ?? self.settings
        let plan = settings.plan
        let current = days.first { $0.day == day } ?? NutritionDay(day: day, targets: settings.targets(for: day, calendar: calendar))
        let markers = NutrientMarkers.markers(days, through: day, current: day, person: person, calendar: calendar)
        let weekStart = day.startOfWeek(calendar: calendar)
        let week = days.filter { $0.day >= weekStart && $0.day <= day }
        let type = settings.dayType(for: day, calendar: calendar)
        let due = plan.isSetUp
            ? plan.checks.filter { !$0.isOptional && $0.isDue(on: day, dayTypeID: type?.id, calendar: calendar) }
            : []
        let states = due.isEmpty ? [:] : checkStates(on: day)
        let done = due.filter { states[$0.id] == .done }.count
        let phase = plan.isSetUp && !plan.isPaused(on: day) ? plan.activePhase(on: day) : nil
        let tomorrow = day.adding(days: 1, calendar: calendar)
        return DaySummary.Input(day: current, week: week, markers: markers, checksDone: done, checksDue: due.count,
                                plannedRate: phase?.signedRateMid, maintenance: phase == nil ? maintenance : nil,
                                tomorrow: settings.targets(for: tomorrow, calendar: calendar),
                                tomorrowDayType: settings.dayType(for: tomorrow, calendar: calendar)?.name ?? "")
    }
}
