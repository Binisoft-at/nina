import Foundation

// Nina 1.9.0: the facts beyond ExchangeFormat's v1 table, in the same day files.
//
// - For Thalia: `nutrition_score`, the day's nutrition score (0–100) – today's so far, the days
//   before final – with `nutrition_final` (1) on the days whose score is final (the owner's choice:
//   the running score with a final flag), only while "Show nutrition score" is on.
// - For Hera (Binisoft's health app reads the same files; its order in hera/docs/SISTER-APPS.md):
//   fiber, sugar, saturated fat and sodium per day, caffeine and alcohol per entry with its time,
//   the first and the last meal, and the day's kcal and protein targets.
//
// The names are plain strings here, not entries of ExchangeFormat's table (Hera's order asks for
// that; the format file stays Thalia's copy). A reader that doesn't know them keeps them as unknown
// and uses nothing. Only eaten entries, never Apple Health, never food names. Owner docs:
// docs/THALIA.md, docs/HERA.md.

extension ThaliaFeed {
    /// The metrics beyond the v1 table, with how a day's values combine, the unit and the German
    /// title (`refTitle`).
    public enum Extra {
        /// The day's nutrition score, 0–100 (`NutritionScore.rounded`): today so far, the days before
        /// final; a day without a score has none (never 0). The latest counts.
        public static let nutritionScore = ExchangeMetric(id: "nutrition_score", agg: .last, unit: "", title: "Ernährungswert")
        /// 1 on a day whose `nutrition_score` is final (the day is over); none while it runs (today's
        /// "so far") – the final flag, so a reader can tell a running score from a final one.
        public static let nutritionFinal = ExchangeMetric(id: "nutrition_final", agg: .last, unit: "", title: "Ernährungswert endgültig")
        /// Day sums of the eaten entries with a value, like `kcal`.
        public static let fiber = ExchangeMetric(id: "fiber_g", agg: .sum, unit: "g", title: "Ballaststoffe")
        public static let sugar = ExchangeMetric(id: "sugar_g", agg: .sum, unit: "g", title: "Zucker")
        public static let saturatedFat = ExchangeMetric(id: "saturated_fat_g", agg: .sum, unit: "g", title: "Gesättigte Fette")
        public static let sodium = ExchangeMetric(id: "sodium_mg", agg: .sum, unit: "mg", title: "Natrium")
        /// One fact per eaten entry above 0, at the entry's time (the reader adds them up).
        public static let caffeine = ExchangeMetric(id: "caffeine_mg", agg: .sum, unit: "mg", title: "Koffein")
        public static let alcohol = ExchangeMetric(id: "alcohol_g", agg: .sum, unit: "g", title: "Alkohol")
        /// Clock times as minutes after midnight (0–1439) of the day's earliest and latest eaten entry
        /// of at least 50 kcal.
        public static let firstMeal = ExchangeMetric(id: "first_meal", agg: .last, unit: clockUnit, title: "Erste Mahlzeit")
        public static let lastMeal = ExchangeMetric(id: "last_meal", agg: .last, unit: clockUnit, title: "Letzte Mahlzeit")
        /// The day's own targets from the plan or the goals – never the activity bonus – on logged days.
        public static let kcalTarget = ExchangeMetric(id: "kcal_target", agg: .last, unit: "kcal", title: "Kalorien-Ziel")
        public static let proteinTarget = ExchangeMetric(id: "protein_target_g", agg: .last, unit: "g", title: "Protein-Ziel")

        /// In this order in `source.json` (after the six metrics and the five checks).
        public static let all: [ExchangeMetric] = [nutritionScore, nutritionFinal, fiber, sugar, saturatedFat, sodium, caffeine,
                                                   alcohol, firstMeal, lastMeal, kcalTarget, proteinTarget]
        /// The ids of `all`.
        public static var ids: [String] { all.map(\.id) }
        /// The score's two metrics: they go only while "Show nutrition score" is on.
        public static let scoreIDs: Set<String> = [nutritionScore.id, nutritionFinal.id]
        /// The metrics summed per day like the table's.
        static let daySums: [ExchangeMetric] = [fiber, sugar, saturatedFat, sodium]
        /// The unit of a clock time, as Thalia writes `bedtime`.
        public static let clockUnit = "Uhrzeit"
        /// An entry counts as a meal for `first_meal` and `last_meal` from this many kcal (a coffee
        /// with milk doesn't).
        public static let mealMinimum = 50.0
    }

    /// `source.json` → `refs`: the six metrics (kind "metric"), the five daily checks (kind
    /// "habit"), then `Extra.all` (kind "metric") – without `nutrition_score` and `nutrition_final`
    /// while the score is hidden (`score` false), so Thalia doesn't offer it.
    public static func sourceRefs(score: Bool) -> [ExchangeRef] {
        metrics.map { ExchangeRef(id: $0.id, title: $0.title, kind: "metric") }
            + Check.allCases.map { ExchangeRef(id: $0.rawValue, title: $0.title, kind: "habit") }
            + Extra.all.filter { score || !Extra.scoreIDs.contains($0.id) }
                .map { ExchangeRef(id: $0.id, title: $0.title, kind: "metric") }
    }

    /// The days with a nutrition score – so far (today) or final – as their whole number, keyed by
    /// the diary day: what `facts(…, scores:)` takes. Days not scored are left out (never 0).
    public static func scoreValues(_ scores: [DayKey: NutritionScore]) -> [String: Int] {
        var values: [String: Int] = [:]
        for (day, score) in scores where score.state == .soFar || score.state == .final {
            if let value = score.rounded { values[day.rawValue] = value }
        }
        return values
    }

    /// The days of `scoreValues` whose score is final (the day is over): what `facts(…, finalScores:)`
    /// takes for `nutrition_final`.
    public static func finalScoreDays(_ scores: [DayKey: NutritionScore]) -> Set<String> {
        Set(scores.compactMap { day, score in score.state == .final && score.rounded != nil ? day.rawValue : nil })
    }

    // MARK: The facts

    /// Per entry (`<metric>-<entry id>`, `at` = its time): caffeine (whole mg) and alcohol (0.1 g)
    /// of each eaten entry whose rounded value is above 0 – a decaf with 0 mg gives none. Per day:
    /// `first_meal` and `last_meal`, the clock minutes in `timeZone` of the earliest and the latest
    /// eaten entry of at least 50 kcal (`at` = that entry's real time – after midnight, before the
    /// day start, the next calendar date, while the fact stays in its diary day's file). Ties in the
    /// same second go by id, so every device picks the same entry.
    static func entryFacts(_ food: [FoodRecord], timeZone: TimeZone, day: (String, Date) -> String?) -> [String: [ExchangeFact]] {
        var result: [String: [ExchangeFact]] = [:]
        var meals: [String: (first: FoodRecord, last: FoodRecord)] = [:]
        func earlier(_ lhs: FoodRecord, _ rhs: FoodRecord) -> Bool {
            (wholeSecond(lhs.time), lhs.id) < (wholeSecond(rhs.time), rhs.id)
        }
        for record in food.sorted(by: { $0.id < $1.id }) where record.counts {
            guard let key = day(record.day, record.time) else { continue }
            for (metric, value) in [(Extra.caffeine, record.caffeine), (Extra.alcohol, record.alcohol)] {
                guard let value, value.isFinite else { continue }
                let amount = rounded(value, unit: metric.unit)
                guard amount > 0 else { continue }
                result[key, default: []].append(valueFact(metric, id: "\(metric.id)-\(record.id)", value: amount,
                                                          at: record.time, timeZone: timeZone))
            }
            guard let energy = record.energy, energy.isFinite, energy >= Extra.mealMinimum else { continue }
            if let known = meals[key] {
                meals[key] = (earlier(record, known.first) ? record : known.first, earlier(known.last, record) ? record : known.last)
            } else {
                meals[key] = (record, record)
            }
        }
        for (key, meal) in meals {
            for (metric, record) in [(Extra.firstMeal, meal.first), (Extra.lastMeal, meal.last)] {
                result[key, default: []].append(valueFact(metric, id: "\(metric.id)-\(key)",
                                                          value: Double(clockMinutes(record.time, timeZone: timeZone)),
                                                          at: record.time, timeZone: timeZone))
            }
        }
        return result
    }

    /// `kcal_target` and `protein_target_g` of a logged day (something eaten, not marked "Log Is
    /// Incomplete") whose person set goals: the day's own targets as Today shows them without the
    /// activity bonus (day type > phase > profile, `DayRule`), each only above 0. A coaching pause
    /// keeps them (the targets still apply; only the checks pause). No `at`: a target has no time.
    static func targetFacts(day key: String, rule: DayRule, isLogged: Bool) -> [ExchangeFact] {
        guard isLogged, rule.hasGoals, !rule.isIncomplete else { return [] }
        var facts: [ExchangeFact] = []
        for (metric, target) in [(Extra.kcalTarget, rule.energy), (Extra.proteinTarget, rule.protein)] {
            guard target.isFinite else { continue }
            let value = rounded(target, unit: metric.unit)
            guard value > 0 else { continue }
            facts.append(valueFact(metric, id: "\(metric.id)-\(key)", value: value, at: nil, timeZone: .current))
        }
        return facts
    }

    /// The day's `nutrition_score` (0–100), `at` = the day's latest eaten entry, like the checks;
    /// with `isFinal` also `nutrition_final` 1 at the same time.
    static func scoreFacts(day key: String, value: Int, isFinal: Bool, at: Date?, timeZone: TimeZone) -> [ExchangeFact] {
        var facts = [valueFact(Extra.nutritionScore, id: "\(Extra.nutritionScore.id)-\(key)", value: Double(min(100, max(0, value))),
                               at: at, timeZone: timeZone)]
        if isFinal {
            facts.append(valueFact(Extra.nutritionFinal, id: "\(Extra.nutritionFinal.id)-\(key)", value: 1, at: at, timeZone: timeZone))
        }
        return facts
    }

    /// A `value` fact of `metric` with its own id; `at` cut to the whole second, none without a time;
    /// no `unit` for a plain number (the score – an empty unit reads as none).
    static func valueFact(_ metric: ExchangeMetric, id: String, value: Double, at: Date?, timeZone: TimeZone) -> ExchangeFact {
        ExchangeFact(id: id, kind: ExchangeKind.value.rawValue, ref: metric.id, refTitle: metric.title,
                     value: rounded(value, unit: metric.unit), unit: metric.unit.isEmpty ? nil : metric.unit, metric: metric.id,
                     at: at.map { ExchangeDate.string(wholeSecond($0), timeZone: timeZone) }, origin: .app)
    }

    /// Minutes after midnight (0–1439) of `date` on the clock of `timeZone`, to the whole minute.
    static func clockMinutes(_ date: Date, timeZone: TimeZone) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: wholeSecond(date))
        return min(1439, max(0, (parts.hour ?? 0) * 60 + (parts.minute ?? 0)))
    }
}
