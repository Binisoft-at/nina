import Foundation

/// Nutrient markers: what the food log says about fiber, salt, saturated fat, minerals, vitamins,
/// protein, water, caffeine and alcohol, against reference values for healthy adults (EFSA's
/// Dietary Reference Values and WHO guidelines; each marker names its source). Averages over the
/// last 7 and 28 finished days and the current day so far. Not a diagnosis: no blood values, only
/// the diary – and a food that doesn't list a nutrient counts as unknown, so a marker needs at
/// least 4 logged days and 60 % of the energy from foods with a value for it.
///
/// Pure functions over plain values (`NutritionDay`); the texts are plain English with numbers in
/// the person's format (`DisplayNumber`). Ids are stable: the AI chat and the UI refer to them.
public enum NutrientMarkers {
    /// Logged days a window needs.
    public static let minimumDays = 4
    /// Share of the energy that must come from foods listing the nutrient.
    public static let minimumCoverage = 0.6
    /// A minimum counts as clearly missed below 70 % of it …
    public static let clearlyLowShare = 0.7
    /// … a limit as clearly passed above 125 % of it.
    public static let clearlyHighShare = 1.25

    // MARK: Types

    /// Every marker, in the order the full list shows them.
    public enum MarkerID: String, CaseIterable, Codable, Sendable, Identifiable {
        case protein, fiber, water
        case salt, saturatedFat, transFat, sugar, caffeine, alcohol
        case potassium, calcium, iron, magnesium, zinc
        case vitaminA, vitaminC, vitaminD, vitaminE, vitaminB12, folate

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .salt: "Salt"
            case .water: "Water"
            default: nutrient.title
            }
        }

        /// The nutrient it is read from (salt from sodium; water also counts the water log).
        public var nutrient: Nutrient {
            switch self {
            case .protein: .protein
            case .fiber: .fiber
            case .water: .water
            case .salt: .sodium
            case .saturatedFat: .saturatedFat
            case .transFat: .transFat
            case .sugar: .sugar
            case .caffeine: .caffeine
            case .alcohol: .alcohol
            case .potassium: .potassium
            case .calcium: .calcium
            case .iron: .iron
            case .magnesium: .magnesium
            case .zinc: .zinc
            case .vitaminA: .vitaminA
            case .vitaminC: .vitaminC
            case .vitaminD: .vitaminD
            case .vitaminE: .vitaminE
            case .vitaminB12: .vitaminB12
            case .folate: .folate
            }
        }

        public var group: Group {
            switch self {
            case .protein, .fiber, .water: .basics
            case .salt, .saturatedFat, .transFat, .sugar, .caffeine, .alcohol: .limits
            case .potassium, .calcium, .iron, .magnesium, .zinc: .minerals
            case .vitaminA, .vitaminC, .vitaminD, .vitaminE, .vitaminB12, .folate: .vitamins
            }
        }

        public var unit: Unit {
            switch self {
            case .protein, .fiber, .salt, .alcohol: .grams
            case .water: .liters
            case .saturatedFat, .transFat, .sugar: .percentOfEnergy
            case .caffeine, .potassium, .calcium, .iron, .magnesium, .zinc, .vitaminC, .vitaminE: .milligrams
            case .vitaminA, .vitaminD, .vitaminB12, .folate: .micrograms
            }
        }

        /// Shown for information, never judged: total sugar (WHO's limit is for free sugars, which
        /// a food log can't tell apart) and alcohol (WHO: no safe amount, so no range).
        public var isInfoOnly: Bool { self == .sugar || self == .alcohol }

        /// The card's order among markers of the same standing (most useful first).
        public var priority: Int {
            let order: [MarkerID] = [.fiber, .salt, .saturatedFat, .protein, .potassium, .calcium, .vitaminD, .iron, .magnesium,
                               .folate, .vitaminC, .zinc, .vitaminA, .vitaminE, .vitaminB12, .water, .transFat, .caffeine,
                               .sugar, .alcohol]
            return order.firstIndex(of: self) ?? order.count
        }
    }

    /// Where a value stands.
    public enum Status: String, Codable, Sendable, CaseIterable {
        case low, inRange, high, notEnoughData, info

        public var title: String {
            switch self {
            case .low: "Low"
            case .inRange: "In range"
            case .high: "High"
            case .notEnoughData: "Not enough data"
            case .info: "Information"
            }
        }

        /// Low or high.
        public var isOut: Bool { self == .low || self == .high }
    }

    public enum Unit: String, Codable, Sendable, CaseIterable {
        case grams, milligrams, micrograms, percentOfEnergy, liters

        /// "g", "mg", "µg", "%", "l".
        public var symbol: String {
            switch self {
            case .grams: "g"
            case .milligrams: "mg"
            case .micrograms: "µg"
            case .percentOfEnergy: "%"
            case .liters: "l"
            }
        }
    }

    /// The sections of the full list.
    public enum Group: String, Codable, Sendable, CaseIterable, Identifiable {
        case basics, limits, minerals, vitamins

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .basics: "Protein, fiber & water"
            case .limits: "Less is better"
            case .minerals: "Minerals"
            case .vitamins: "Vitamins"
            }
        }
    }

    /// The averaging windows: the last 7 and 28 days.
    public enum Window: String, Codable, Sendable, CaseIterable {
        case week, month

        public var days: Int { self == .week ? 7 : 28 }

        /// "7-day average", "4-week average".
        public var title: String { self == .week ? "7-day average" : "4-week average" }
    }

    /// Who the reference values are for: the profile's sex and age (neutral adult values without
    /// them), the body weight (the latest weigh-in typed in Nina; one from Apple Health only when
    /// the caller passes it) and the plan's own protein target.
    public struct Person: Equatable, Sendable {
        public var sex: Sex
        /// Years; nil = unknown.
        public var age: Int?
        /// kg; nil = unknown (protein then can't be compared).
        public var weightKg: Double?
        /// g a day from the person's goals or plan; nil = none.
        public var proteinTarget: Double?

        public init(sex: Sex = .unspecified, age: Int? = nil, weightKg: Double? = nil, proteinTarget: Double? = nil) {
            self.sex = sex
            self.age = age.flatMap { $0 > 0 ? $0 : nil }
            self.weightKg = weightKg.flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
            self.proteinTarget = proteinTarget.flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
        }
    }

    /// A reference value: at least `min`, at most `max` (one of them; neither for information).
    public struct Reference: Equatable, Sendable {
        public var min: Double?
        public var max: Double?
        /// "EFSA 2010"
        public var source: String
        /// One sentence for the sources list: who says what.
        public var detail: String
        /// Who the value applies to ("women before menopause", "the lower value (men: 350 mg)"), ""
        /// when it is the same for every adult.
        public var note: String

        public init(min: Double? = nil, max: Double? = nil, source: String, detail: String, note: String = "") {
            self.min = min
            self.max = max
            self.source = source
            self.detail = detail
            self.note = note
        }
    }

    /// One window's average.
    public struct Average: Equatable, Sendable {
        /// The average a day over the counted days (nil without one).
        public var value: Double?
        /// Counted days: logged and not marked incomplete (water: days with water logged).
        public var days: Int
        /// Share of the energy from foods listing the nutrient (water: share of the days with
        /// water logged), 0…1.
        public var coverage: Double
        public var status: Status

        public init(value: Double?, days: Int, coverage: Double, status: Status) {
            self.value = value
            self.days = days
            self.coverage = coverage
            self.status = status
        }
    }

    /// Where the value and the reference sit on a bar from 0 to `upper` (fractions 0…1).
    public struct Scale: Equatable, Sendable {
        /// The value at the bar's right end, in the marker's unit.
        public var upper: Double
        /// The good zone: from `bandStart` to `bandEnd` (both 0 for information).
        public var bandStart: Double
        public var bandEnd: Double
        /// The value's place; nil without a value.
        public var position: Double?
        /// The reference line (the minimum or the limit); nil for information.
        public var line: Double?
    }

    public struct Marker: Equatable, Sendable, Identifiable {
        public var id: MarkerID
        public var reference: Reference
        public var week: Average
        public var month: Average
        /// The current day so far (nil when nothing is logged or no day was asked for).
        public var today: Double?
        /// Share of the current day's energy from foods listing the nutrient (0…1).
        public var todayCoverage: Double
        /// The window the status and the text go by: the 7 days, else the 28 when the week has
        /// too little data.
        public var basis: Window
        public var status: Status
        /// One or two plain sentences: the value, the reference and what helps.
        public var explanation: String
        /// The plan's protein target (protein only).
        public var personalTarget: Double?
        /// g per kg body weight (protein only, with a known weight).
        public var perKilogram: Double?

        public init(id: MarkerID, reference: Reference, week: Average, month: Average, today: Double?, todayCoverage: Double,
                    basis: Window, status: Status, explanation: String, personalTarget: Double? = nil, perKilogram: Double? = nil) {
            self.id = id
            self.reference = reference
            self.week = week
            self.month = month
            self.today = today
            self.todayCoverage = todayCoverage
            self.basis = basis
            self.status = status
            self.explanation = explanation
            self.personalTarget = personalTarget
            self.perKilogram = perKilogram
        }

        public var name: String { id.title }
        public var unit: Unit { id.unit }
        public var group: Group { id.group }
        public var source: String { reference.source }
        /// The average the status goes by.
        public var average: Average { basis == .week ? week : month }
        public var value: Double? { average.value }
        public var coverage: Double { average.coverage }

        /// "18 g", "12 %", "1.6 l" (nil without a value).
        public var valueText: String? { value.map { NutrientMarkers.amountText($0, id.unit) } }

        /// "at least 25 g", "under 5 g", "" for information.
        public var rangeText: String { NutrientMarkers.rangeText(id, reference: reference) }

        /// A value clearly outside the reference: under 70 % of a minimum, over 125 % of a limit.
        public func isClearlyOut(_ value: Double) -> Bool {
            guard !id.isInfoOnly else { return false }
            if let min = reference.min, value < min * NutrientMarkers.clearlyLowShare - 1e-9 { return true }
            if let max = reference.max, value > max * NutrientMarkers.clearlyHighShare + 1e-9 { return true }
            return false
        }

        /// The current day against a limit (only limits are judged on a single day; a day short of
        /// a minimum is normal). nil without enough of the day's food listing the nutrient.
        public var todayStatus: Status? {
            guard let today, todayCoverage >= NutrientMarkers.minimumCoverage, !id.isInfoOnly,
                  let max = reference.max else { return nil }
            return NutrientMarkers.rounded(today) > max + 1e-9 ? .high : .inRange
        }

        /// The bar's geometry.
        public var scale: Scale { NutrientMarkers.scale(value: value, reference: reference) }

        /// One line with everything (for the AI chat and VoiceOver): "Fiber: 18 g a day (7-day
        /// average) – low; reference at least 25 g (EFSA 2010). 85 % of calories from foods with a
        /// fiber value."
        public var summary: String {
            guard let text = valueText, status != .notEnoughData else {
                return "\(name): not enough data. \(explanation)"
            }
            var line = "\(name): \(text) a day (\(basis.title.lowercased())) – \(status.title.lowercased())"
            let range = rangeText
            if !range.isEmpty { line += "; reference \(range) (\(reference.source))" }
            return line + "."
        }
    }

    // MARK: Computing

    /// Every marker, in `MarkerID` order. `days`: the diary days (unlogged and incomplete ones are left
    /// out of the averages); the windows end on `end` (the last finished day: yesterday while
    /// today is being logged, or the day a summary is for). `current`: the day whose value so far
    /// is reported as `today`.
    public static func markers(_ days: [NutritionDay], through end: DayKey, current: DayKey? = nil, person: Person,
                               calendar: Calendar = .current) -> [Marker] {
        let weekStart = end.adding(days: -(Window.week.days - 1), calendar: calendar)
        let monthStart = end.adding(days: -(Window.month.days - 1), calendar: calendar)
        var seen = Set<DayKey>()
        let counted = days.filter { $0.counts && $0.day <= end && $0.day >= monthStart && seen.insert($0.day).inserted }
        let week = counted.filter { $0.day >= weekStart }
        let currentDay = current.flatMap { day in days.first { $0.day == day } }
        return MarkerID.allCases.map { marker($0, week: week, month: counted, current: currentDay, person: person) }
    }

    /// The card's markers: the ones out of range first (furthest out first, at most `maximumOut`
    /// of them, so the card also shows what goes well), then the rest in `MarkerID.priority`
    /// order; information after them; never one without enough data. With fewer in range, more
    /// out of range fill the card.
    public static func top(_ markers: [Marker], count: Int = 6, maximumOut: Int = 4) -> [Marker] {
        let sorted = ranked(markers)
        let out = sorted.filter(\.status.isOut), other = sorted.filter { !$0.status.isOut }
        let outShown = max(min(out.count, maximumOut), count - other.count)
        let chosen = Array(out.prefix(max(0, outShown))) + other
        return Array(chosen.prefix(max(0, count)))
    }

    /// Markers out of range that `top` leaves off the card (they are in "All Markers").
    public static func hiddenOutOfRange(_ markers: [Marker], count: Int = 6, maximumOut: Int = 4) -> Int {
        let shown = top(markers, count: count, maximumOut: maximumOut).filter(\.status.isOut).count
        return markers.filter(\.status.isOut).count - shown
    }

    /// Out of range first (furthest out first), then in range, information, not enough data
    /// dropped; ties in `MarkerID.priority` order.
    static func ranked(_ markers: [Marker]) -> [Marker] {
        markers.filter { $0.status != .notEnoughData }.sorted { lhs, rhs in
            let left = tier(lhs.status), right = tier(rhs.status)
            if left != right { return left < right }
            if lhs.status.isOut {
                let a = distance(lhs), b = distance(rhs)
                if abs(a - b) > 1e-9 { return a > b }
            }
            return lhs.id.priority < rhs.id.priority
        }
    }

    /// Low and high first, then in range, then information, then not enough data.
    static func tier(_ status: Status) -> Int {
        switch status {
        case .low, .high: 0
        case .inRange: 1
        case .info: 2
        case .notEnoughData: 3
        }
    }

    /// How far out of range (0 in range): 1 − value ÷ minimum, value ÷ limit − 1.
    static func distance(_ marker: Marker) -> Double {
        guard let value = marker.value else { return 0 }
        if marker.status == .low, let min = marker.reference.min, min > 0 { return max(0, 1 - value / min) }
        if marker.status == .high, let max = marker.reference.max, max > 0 { return Swift.max(0, value / max - 1) }
        return 0
    }

    static func marker(_ id: MarkerID, week: [NutritionDay], month: [NutritionDay], current: NutritionDay?, person: Person) -> Marker {
        let reference = self.reference(for: id, person: person)
        let weekSample = sample(id, week)
        let monthSample = sample(id, month)
        let weekAverage = Average(value: weekSample.value, days: weekSample.days, coverage: weekSample.coverage,
                                  status: status(id, weekSample, reference: reference))
        let monthAverage = Average(value: monthSample.value, days: monthSample.days, coverage: monthSample.coverage,
                                   status: status(id, monthSample, reference: reference))
        let basis: Window = weekAverage.status == .notEnoughData && monthAverage.status != .notEnoughData ? .month : .week
        let chosen = basis == .week ? weekAverage : monthAverage
        var today: Double?
        var todayCoverage = 0.0
        if let current, current.isLogged || (id == .water && current.water > 0) {
            let one = sample(id, [current])
            today = one.value
            todayCoverage = one.coverage
        }
        let resolved = reference ?? Reference(source: "EFSA 2012", detail: proteinDetail)
        let perKilogram: Double?
        if id == .protein, let weight = person.weightKg, let value = chosen.value { perKilogram = value / weight } else { perKilogram = nil }
        let marker = Marker(id: id, reference: resolved, week: weekAverage, month: monthAverage, today: today,
                            todayCoverage: todayCoverage, basis: basis, status: chosen.status, explanation: "",
                            personalTarget: id == .protein ? person.proteinTarget : nil, perKilogram: perKilogram)
        var explained = marker
        explained.explanation = explanation(marker, hasReference: reference != nil)
        return explained
    }

    /// A window's value: the average a day (salt in g from sodium; water in l from the water log
    /// and food; fats and sugar as a share of the energy of the foods that list them).
    static func sample(_ id: MarkerID, _ days: [NutritionDay]) -> (value: Double?, days: Int, coverage: Double) {
        let nutrient = id.nutrient
        let energy = days.map(\.energy).reduce(0, +)
        let known = days.map { $0.knownEnergy[nutrient] ?? 0 }.reduce(0, +)
        let coverage = energy > 0 ? min(1, known / energy) : 0
        switch id {
        case .water:
            // The water log is the base: days without a glass logged say nothing about drinking.
            let logged = days.filter { $0.water > 0 }
            guard !logged.isEmpty else { return (nil, 0, 0) }
            let liters = logged.map { ($0.water + $0.eaten.value(.water)) / 1000 }.reduce(0, +) / Double(logged.count)
            return (liters, logged.count, Double(logged.count) / Double(max(days.count, 1)))
        case .saturatedFat, .transFat, .sugar:
            guard known > 0 else { return (nil, days.count, coverage) }
            // kcal per gram: 4 for sugar, 9 for fats (`Nutrient.kilocaloriesPerGram` covers macros only).
            let perGram: Double = nutrient == .sugar ? 4 : 9
            let grams = days.map { $0.eaten.value(nutrient) }.reduce(0, +)
            return (100 * perGram * grams / known, days.count, coverage)
        default:
            guard !days.isEmpty else { return (nil, 0, coverage) }
            let factor = id == .salt ? 2.5 / 1000 : 1
            let total = days.map { $0.eaten.value(nutrient) }.reduce(0, +) * factor
            return (total / Double(days.count), days.count, coverage)
        }
    }

    static func status(_ id: MarkerID, _ sample: (value: Double?, days: Int, coverage: Double), reference: Reference?) -> Status {
        guard let value = sample.value, sample.days >= minimumDays else { return .notEnoughData }
        // Water goes by the days with water logged; everything else by the foods' coverage.
        if id != .water, sample.coverage + 1e-9 < minimumCoverage { return .notEnoughData }
        guard let reference else { return .notEnoughData }
        if id.isInfoOnly { return .info }
        let shown = rounded(value)
        if let min = reference.min, shown < min - 1e-9 { return .low }
        if let max = reference.max, shown > max + 1e-9 { return .high }
        return .inRange
    }

    /// The value as the texts show it: whole numbers from 10, one decimal from 1, two below.
    public static func rounded(_ value: Double) -> Double {
        let places = decimals(value)
        let factor = pow(10, Double(places))
        return (value * factor).rounded() / factor
    }

    static func decimals(_ value: Double) -> Int {
        let magnitude = abs(value)
        if magnitude >= 10 { return 0 }
        if magnitude >= 1 { return 1 }
        return 2
    }

    static func scale(value: Double?, reference: Reference) -> Scale {
        let line = reference.min ?? reference.max
        let top = max(line.map { $0 * 1.6 } ?? 0, (value ?? 0) * 1.1, 1e-6)
        let position = value.map { min(1, max(0, $0 / top)) }
        if let min = reference.min {
            return Scale(upper: top, bandStart: min / top, bandEnd: 1, position: position, line: min / top)
        }
        if let max = reference.max {
            return Scale(upper: top, bandStart: 0, bandEnd: max / top, position: position, line: max / top)
        }
        return Scale(upper: top, bandStart: 0, bandEnd: 0, position: position, line: nil)
    }
}
