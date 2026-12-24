import Foundation

/// The summary of one diary day (Today's evening "Your day" card and its detail): a verdict, energy
/// against the day's goal with the day type, protein against its target, planned meals eaten, checks
/// done, what the week so far means for the plan ("This week is on track for about −0.4 kg"),
/// health notes (markers clearly out of range today and over 7 days) and one tip for the next day
/// ("today" on yesterday's card).
///
/// Pure: built from `NutritionDay`s and markers. Plain English, short; numbers in the person's
/// format (`DisplayNumber`). Raw values stay available for the app's own layout.
public enum DaySummary {
    /// From 19:00 on, Today shows the card …
    public static let eveningMinutes = 19 * 60
    /// … or 30 minutes after the last meal slot's time.
    public static let afterLastMealMinutes = 30
    /// At most this many health notes.
    public static let maximumNotes = 3

    public enum Verdict: String, Codable, Sendable, CaseIterable {
        case onPlan, close, offPlan, notEnoughLogged

        public var title: String {
            switch self {
            case .onPlan: "On plan"
            case .close: "Close"
            case .offPlan: "Off plan"
            case .notEnoughLogged: "Not enough logged"
            }
        }
    }

    /// Eaten against a goal.
    public struct Measure: Equatable, Sendable {
        public var eaten: Double
        public var goal: Double

        public init(eaten: Double, goal: Double) {
            self.eaten = eaten
            self.goal = goal
        }

        /// eaten − goal.
        public var difference: Double { eaten - goal }
        /// eaten ÷ goal (0 without a goal).
        public var share: Double { goal > 0 ? eaten / goal : 0 }
    }

    /// A health note: a marker clearly out of range today or over the last 7 days.
    public struct Note: Equatable, Sendable, Identifiable {
        /// "salt.today", "fiber.week".
        public var id: String
        public var marker: NutrientMarkers.MarkerID
        /// The day alone (a limit passed today) or the 7 days.
        public var isToday: Bool
        public var isHigh: Bool
        public var text: String

        public init(marker: NutrientMarkers.MarkerID, isToday: Bool, isHigh: Bool, text: String) {
            self.id = marker.rawValue + (isToday ? ".today" : ".week")
            self.marker = marker
            self.isToday = isToday
            self.isHigh = isHigh
            self.text = text
        }
    }

    /// What the week so far means for the plan.
    public struct PlanEffect: Equatable, Sendable {
        /// kcal a day eaten on the counted days of the week so far.
        public var averageEnergy: Double
        /// kcal a day the plan set for those days.
        public var averageGoal: Double
        public var days: Int
        /// kg a week the plan aims for (signed; nil without a plan phase).
        public var plannedRate: Double?
        /// kg a week at this week's average (signed; nil when neither the plan's rate nor a
        /// measured maintenance is known).
        public var expectedRate: Double?
        public var text: String

        public init(averageEnergy: Double, averageGoal: Double, days: Int, plannedRate: Double?, expectedRate: Double?, text: String) {
            self.averageEnergy = averageEnergy
            self.averageGoal = averageGoal
            self.days = days
            self.plannedRate = plannedRate
            self.expectedRate = expectedRate
            self.text = text
        }
    }

    public struct Input: Sendable {
        /// The day (with its targets and day type filled in).
        public var day: NutritionDay
        /// The days of the day's week so far (Monday through `day`; others are ignored).
        public var week: [NutritionDay]
        /// Markers through the day, with the day as `current` (for the health notes).
        public var markers: [NutrientMarkers.Marker]
        public var checksDone: Int
        /// Checks due that day (optional ones left out).
        public var checksDue: Int
        /// kg a week the active plan phase aims for (signed: −0.4 to lose); nil without a phase.
        public var plannedRate: Double?
        /// Measured maintenance (kcal a day) when known.
        public var maintenance: Double?
        /// The next day's targets and day type name ("" without day types).
        public var tomorrow: DailyTargets
        public var tomorrowDayType: String
        /// The day is yesterday, so its next day is today: the tip says "today", not "tomorrow".
        public var nextDayIsToday: Bool

        public init(day: NutritionDay, week: [NutritionDay] = [], markers: [NutrientMarkers.Marker] = [], checksDone: Int = 0,
                    checksDue: Int = 0, plannedRate: Double? = nil, maintenance: Double? = nil, tomorrow: DailyTargets? = nil,
                    tomorrowDayType: String = "", nextDayIsToday: Bool = false) {
            self.day = day
            self.week = week
            self.markers = markers
            self.checksDone = max(0, checksDone)
            self.checksDue = max(0, checksDue)
            self.plannedRate = plannedRate.flatMap { $0.isFinite ? $0 : nil }
            self.maintenance = maintenance.flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
            self.tomorrow = tomorrow ?? day.targets
            self.tomorrowDayType = tomorrowDayType
            self.nextDayIsToday = nextDayIsToday
        }
    }

    public struct Summary: Equatable, Sendable, Identifiable {
        public var day: DayKey
        public var verdict: Verdict
        /// "1,850 of 1,900 kcal and protein reached."
        public var headline: String
        public var energy: Measure
        public var protein: Measure
        /// The day type's name ("Gym"), "" without day types.
        public var dayType: String
        /// Planned meals eaten, of those planned.
        public var plannedEaten: Int
        public var plannedTotal: Int
        public var checksDone: Int
        public var checksDue: Int
        public var planEffect: PlanEffect?
        public var notes: [Note]
        /// One tip for the next day ("today" on yesterday's card).
        public var tip: String

        public var id: String { day.rawValue }

        /// The card's two or three lines: the headline, then what it means for the week (or the
        /// first health note), then the tip.
        public var cardLines: [String] {
            var lines = [headline]
            if let effect = planEffect?.text {
                lines.append(effect)
            } else if let note = notes.first {
                lines.append(note.text)
            }
            lines.append(tip)
            return Array(lines.prefix(3))
        }

        /// Everything in a few sentences (VoiceOver, the AI chat).
        public var text: String {
            ([verdict.title + ".", headline] + (planEffect.map { [$0.text] } ?? []) + notes.map(\.text) + [tip])
                .joined(separator: " ")
        }
    }

    // MARK: Building

    public static func summary(_ input: Input, calendar: Calendar = .current) -> Summary {
        let day = input.day
        let energy = Measure(eaten: day.energy, goal: day.targets.energy)
        let protein = Measure(eaten: day.eaten.value(.protein), goal: day.targets.protein)
        let verdict = self.verdict(day)
        let planned = day.plannedMeals
        let notes = self.notes(input.markers, day: day)
        let effect = planEffect(input, calendar: calendar)
        return Summary(day: day.day, verdict: verdict, headline: headline(day, verdict: verdict, energy: energy, protein: protein),
                       energy: energy, protein: protein, dayType: day.dayTypeName,
                       plannedEaten: planned.filter { $0.state == .eaten }.count, plannedTotal: planned.count,
                       checksDone: min(input.checksDone, max(input.checksDue, input.checksDone)), checksDue: input.checksDue,
                       planEffect: effect, notes: notes, tip: tip(input, verdict: verdict, notes: notes))
    }

    /// Not enough logged: nothing eaten, marked incomplete, or under half the goal. On plan:
    /// calories within the day band (10 %, at least 150 kcal) and protein at 90 % or more. Close:
    /// calories within twice the band, or in the band with protein short. Off plan otherwise.
    public static func verdict(_ day: NutritionDay) -> Verdict {
        let goal = day.targets.energy
        guard day.isLogged, !day.isIncomplete, goal <= 0 || day.energy >= goal * 0.5 else { return .notEnoughLogged }
        guard goal > 0 else { return .notEnoughLogged }
        let band = Adherence.kcalBand(target: goal)
        let off = abs(day.energy - goal)
        if off <= band + 1e-9 { return day.isProteinReached ? .onPlan : .close }
        return off <= 2 * band + 1e-9 ? .close : .offPlan
    }

    /// Whether Today shows the card: past days with food logged; today from 19:00 on or 30 minutes
    /// after the last meal slot, once something is logged; never days ahead. `nowMinutes` and
    /// `lastMealMinutes` are on the diary clock (`ClockTime.diaryMinutes`).
    public static func isShown(day: DayKey, today: DayKey, nowMinutes: Int, lastMealMinutes: Int?, eatenCount: Int) -> Bool {
        guard eatenCount > 0, day <= today else { return false }
        if day < today { return true }
        if nowMinutes >= eveningMinutes { return true }
        if let last = lastMealMinutes, nowMinutes >= last + afterLastMealMinutes { return true }
        return false
    }

    // MARK: Texts

    static func kcal(_ value: Double) -> String { DisplayNumber.grouped(value) + " kcal" }
    static func grams(_ value: Double) -> String { DisplayNumber.grouped(value) + " g" }

    static func headline(_ day: NutritionDay, verdict: Verdict, energy: Measure, protein: Measure) -> String {
        if day.isIncomplete { return "Marked as not everything logged, so the day isn't compared with the plan." }
        guard day.isLogged else { return "Nothing eaten is logged for this day." }
        let calories = energy.goal > 0 ? "\(DisplayNumber.grouped(energy.eaten)) of \(kcal(energy.goal))" : kcal(energy.eaten)
        if verdict == .notEnoughLogged {
            return "Only \(kcal(energy.eaten)) logged – too little to say how the day went."
        }
        let proteinShort = protein.goal > 0 && !day.isProteinReached
        let proteinText = protein.goal <= 0 ? "" :
            proteinShort ? "protein \(grams(max(0, -protein.difference))) short" : "protein reached"
        let band = Adherence.kcalBand(target: energy.goal)
        let calorieText: String
        if abs(energy.difference) <= band + 1e-9 {
            calorieText = calories
        } else {
            let gap = kcal((abs(energy.difference) / 10).rounded() * 10)
            calorieText = "\(calories) – \(gap) \(energy.difference > 0 ? "over" : "under")"
        }
        return proteinText.isEmpty ? calorieText + "." : "\(calorieText), \(proteinText)."
    }

    /// Markers clearly out of range: limits passed today (salt, saturated and trans fat, caffeine,
    /// alcohol from 10 g), then the 7-day averages under 70 % of a minimum or over 125 % of a limit.
    static func notes(_ markers: [NutrientMarkers.Marker], day: NutritionDay) -> [Note] {
        var notes: [Note] = []
        for marker in markers {
            guard let today = marker.today, marker.todayCoverage >= NutrientMarkers.minimumCoverage else { continue }
            if marker.id == .alcohol {
                if today >= 10 { notes.append(Note(marker: .alcohol, isToday: true, isHigh: true,
                                                   text: "\(NutrientMarkers.amountText(today, .grams)) of alcohol – less is better.")) }
                continue
            }
            guard marker.reference.max != nil, marker.isClearlyOut(today) else { continue }
            notes.append(Note(marker: marker.id, isToday: true, isHigh: true,
                              text: "\(marker.name): \(NutrientMarkers.amountText(today, marker.unit)) – \(marker.rangeText) is advised."))
        }
        let week = markers.filter { $0.basis == .week && $0.status.isOut && ($0.value.map($0.isClearlyOut) ?? false) }
            .sorted { NutrientMarkers.distance($0) > NutrientMarkers.distance($1) }
        for marker in week where !notes.contains(where: { $0.marker == marker.id }) {
            guard let value = marker.valueText else { continue }
            let high = marker.status == .high
            notes.append(Note(marker: marker.id, isToday: false, isHigh: high,
                              text: high
                                ? "\(marker.name) over 7 days: \(value) a day – \(marker.rangeText) is advised."
                                : "\(marker.name) over 7 days: \(value) a day – aim for \(marker.rangeText)."))
        }
        return Array(notes.prefix(maximumNotes))
    }

    /// The week so far against the plan. Needs 2 counted days; with the plan's rate (or a measured
    /// maintenance) it says what the week means in kg.
    static func planEffect(_ input: Input, calendar: Calendar) -> PlanEffect? {
        let end = input.day.day
        let start = end.startOfWeek(calendar: calendar)
        var seen = Set<DayKey>()
        let days = input.week.filter { $0.day >= start && $0.day <= end && $0.counts && !$0.isPaused && seen.insert($0.day).inserted }
        guard days.count >= 2 else { return nil }
        let average = days.map(\.energy).reduce(0, +) / Double(days.count)
        let goal = days.map(\.targets.energy).reduce(0, +) / Double(days.count)
        guard goal > 0 else { return nil }
        let delta = average - goal
        let expected: Double?
        if let planned = input.plannedRate {
            expected = planned + delta * 7 / GoalCalculator.kilocaloriesPerKilogram
        } else if let maintenance = input.maintenance {
            expected = (average - maintenance) * 7 / GoalCalculator.kilocaloriesPerKilogram
        } else {
            expected = nil
        }
        let gap = (abs(delta) / 10).rounded() * 10
        let onGoal = gap <= 100
        let text: String
        if let expected {
            let kg = rateText(expected)
            if onGoal {
                text = abs(expected) < 0.05 ? "This week is on track to hold your weight." : "This week is on track for about \(kg) a week."
            } else if let planned = input.plannedRate {
                text = "This week averages \(kcal(gap)) \(delta > 0 ? "over" : "under") your goal – about \(kg) a week instead of \(rateText(planned))."
            } else {
                text = "This week averages \(kcal(gap)) \(delta > 0 ? "over" : "under") your goal – about \(kg) a week."
            }
        } else {
            text = onGoal
                ? "This week averages \(kcal(average)) a day – on your goal."
                : "This week averages \(kcal(average)) a day – \(kcal(gap)) \(delta > 0 ? "over" : "under") your goal."
        }
        return PlanEffect(averageEnergy: average, averageGoal: goal, days: days.count, plannedRate: input.plannedRate,
                          expectedRate: expected, text: text)
    }

    /// "−0.4 kg", "+0.2 kg", "0.0 kg".
    static func rateText(_ kilograms: Double) -> String { DisplayNumber.signed(kilograms, decimals: 1) + " kg" }

    /// One tip for the next day, the most useful first: log more, protein, don't compensate an over
    /// day, don't under-eat, fiber, planned meals, else "keep it going" with the next day's goal.
    /// Yesterday's card says "today" (`Input.nextDayIsToday`).
    static func tip(_ input: Input, verdict: Verdict, notes: [Note]) -> String {
        let day = input.day
        let tomorrow = input.tomorrow
        let when = input.nextDayIsToday ? "today" : "tomorrow"
        if verdict == .notEnoughLogged {
            return (input.nextDayIsToday ? "Today" : "Tomorrow") + ", log as you go – right after each meal is easiest."
        }
        if day.targets.protein > 0, !day.isProteinReached {
            let gap = max(0, day.targets.protein - day.eaten.value(.protein))
            return "Add a protein food to breakfast \(when) – you were \(grams((gap / 5).rounded() * 5)) short."
        }
        let band = Adherence.kcalBand(target: day.targets.energy)
        if day.energy > day.targets.energy + band {
            return "No need to eat less \(when) – just go back to your \(kcal(tomorrow.energy))."
        }
        if day.targets.energy > 0, day.energy < day.targets.energy - band {
            return "Eat your full \(kcal(tomorrow.energy)) \(when) – eating far below the plan tends to backfire."
        }
        if let fiber = input.markers.first(where: { $0.id == .fiber }), fiber.status == .low, fiber.basis == .week {
            return "Add whole grains, beans or vegetables \(when) – fiber has been low this week."
        }
        let missed = day.plannedMeals.filter { $0.isRoutine && $0.state != .eaten }.count
        if missed > 0 {
            return missed == 1
                ? "One planned meal wasn't eaten – if the routine doesn't fit, change it in the plan."
                : "\(missed) planned meals weren't eaten – if the routine doesn't fit, change it in the plan."
        }
        let type = input.tomorrowDayType.isEmpty ? "" : " on a \(input.tomorrowDayType) day"
        // "Keep it going", not "Same again": the next day's goal can differ from this day's.
        if tomorrow.protein > 0 {
            return "Keep it going \(when): \(kcal(tomorrow.energy)) and \(grams(tomorrow.protein)) of protein\(type)."
        }
        return "Keep it going \(when): \(kcal(tomorrow.energy))\(type)."
    }
}
