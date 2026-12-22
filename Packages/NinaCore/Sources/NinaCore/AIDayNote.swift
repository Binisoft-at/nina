import Foundation
import BinisoftKitCore

/// The evening "Your day" summary written by Ask Nina (round 8, Settings → AI → "Evening summary
/// with AI", off by default): three to five sentences – on plan or not, what the day means for the
/// plan, what it means for general health (from the nutrient markers), one concrete tip.
///
/// One request a day, no tools, a medium depth: Nina sends the day's facts as JSON – its
/// `DaySummary`, what was eaten per meal, the 7-day markers and the plan's phase – and keeps the
/// answer on this device (never iCloud), with a fingerprint of the day's own data. The card shows the note
/// while the fingerprint matches; when the day's data changed it offers "Update", and only a tap
/// writes it again. While a note is written, or without AI, the card shows Nina's own summary.
///
/// No dates or times in `system` (byte-stable), no model names anywhere; Apple Health values are
/// in the facts only when "Share Apple Health values" is on (the app decides what it passes).
public struct AIDayNote: Codable, Equatable, Sendable, Identifiable {
    public var day: DayKey
    /// `AIDayNote.fingerprint(_:)` of the facts it was written from.
    public var fingerprint: String
    public var text: String
    public var written: Date

    public init(day: DayKey, fingerprint: String, text: String, written: Date = Date()) {
        self.day = day
        self.fingerprint = fingerprint
        self.text = text
        self.written = written
    }

    public var id: String { day.rawValue }
}

extension AIDayNote {
    // MARK: The request

    /// One short text: a medium depth is plenty.
    public static let effort: AIEffort = .medium
    /// Room for the thinking and the few sentences (streamed, so no time-out).
    public static let maxTokens = 16_000
    /// Notes older than this many days are dropped from the device file.
    public static let keepDays = 60
    /// The longest note the card shows (a runaway answer is cut at a sentence).
    public static let maxCharacters = 900

    /// The note's instructions. Byte-stable: no dates, times or data (they are in the facts).
    public static let system: [String] = [systemText]

    static let systemText = """
    You write the evening summary of one day in Nina, a nutrition diary, for the one person who \
    keeps it. Nina gives you the day's facts as JSON in <day_facts>: the day against its goals and day \
    type (day_summary, with what the week so far means for the plan), what was eaten per meal, carbs, \
    fat, fiber and water against the goals, the nutrient markers of the 7 days through that day \
    (averages from the food log against reference values for healthy adults) and the plan.

    Write 3 to 5 short sentences of plain text – no Markdown, no lists, no headings, no greeting, no \
    sign-off:
    1. Whether the day was on plan, with the key numbers (kcal and protein against the goal).
    2. What it means for the plan: the week so far and the phase's goal.
    3. What it means for general health, from the markers and the day's foods – only what the \
    numbers show.
    4. One concrete tip for tomorrow, with a food, an amount or a meal.

    Use only these facts and round like Nina does (kcal and grams whole). Write as Nina, \
    "Your Nutrition Buddy": warm, adult, concrete and brief, talking to the person as "you". Say what \
    went well; name what didn't without judging. Never call food good or bad, a sin, a cheat or a \
    reward, never suggest exercise or eating less to make up for a day, and treat a day with little \
    logged calmly – no guilt, no pressure. No emoji. The markers come from the food log, not from \
    blood tests – write "your log suggests", never diagnose. For worrying signs (eating very little \
    for days, symptoms) suggest a doctor or a registered dietitian. If the day is today, more may \
    still be logged. Write in English; keep food names as given. Energy is always kcal.
    """

    // MARK: The facts

    /// A meal of the day: what was eaten, and what is still planned there.
    public struct Meal: Equatable, Sendable {
        public var name: String
        public var eaten: NutrientValues
        /// "Skyr natur, 150 g" – the eaten foods in order.
        public var foods: [String]
        /// kcal still planned at this meal (not eaten yet).
        public var plannedEnergy: Double

        public init(name: String, eaten: NutrientValues = NutrientValues(), foods: [String] = [], plannedEnergy: Double = 0) {
            self.name = name
            self.eaten = eaten
            self.foods = foods
            self.plannedEnergy = max(0, plannedEnergy)
        }
    }

    /// Everything a note is written from.
    public struct Facts: Equatable, Sendable {
        public var summary: DaySummary.Summary
        /// What was eaten that day, and its goals.
        public var eaten: NutrientValues
        public var goals: DailyTargets
        /// ml from the water log.
        public var water: Double
        /// The meal slots in order (empty ones left out).
        public var meals: [Meal]
        /// The markers of the 7 days through the day, with the day as "today so far".
        public var markers: [NutrientMarkers.Marker]
        /// The plan's phase on that day (nil without a plan or while it is paused).
        public var phase: CoachPlan.Phase?
        /// g of protein the plan asks for per meal (nil when not set).
        public var proteinPerMealMin: Double?
        public var tomorrow: DailyTargets
        /// "" without day types.
        public var tomorrowDayType: String
        public var language: FoodLanguage

        public init(summary: DaySummary.Summary, eaten: NutrientValues, goals: DailyTargets, water: Double = 0, meals: [Meal] = [],
                    markers: [NutrientMarkers.Marker] = [], phase: CoachPlan.Phase? = nil, proteinPerMealMin: Double? = nil,
                    tomorrow: DailyTargets, tomorrowDayType: String = "", language: FoodLanguage = .english) {
            self.summary = summary
            self.eaten = eaten
            self.goals = goals
            self.water = max(0, water)
            self.meals = meals
            self.markers = markers
            self.phase = phase
            self.proteinPerMealMin = proteinPerMealMin.flatMap { $0 > 0 ? $0 : nil }
            self.tomorrow = tomorrow
            self.tomorrowDayType = tomorrowDayType
            self.language = language
        }

        public var day: DayKey { summary.day }
    }

    /// The facts as JSON. `today` (when it is the facts' day) adds that the day isn't over.
    public static func factsJSON(_ facts: Facts, today: DayKey?, calendar: Calendar = .current) -> AIJSON {
        let day = facts.day
        var members: [AIJSON.Member] = [
            AIJSON.Member("day_summary", AIAssistant.daySummary(facts.summary, today: today, calendar: calendar)),
        ]
        members += dayMembers(facts)
        if !facts.markers.isEmpty {
            members.append(AIJSON.Member("markers_7_days", AIAssistant.markers(facts.markers, window: .week, through: day, current: day,
                                                                             currentName: "this_day")))
        }
        var plan: [AIJSON.Member] = []
        if let phase = facts.phase { plan.append(AIJSON.Member("phase", AIAssistant.phaseJSON(phase, today: day))) }
        if let minimum = facts.proteinPerMealMin {
            plan.append(AIJSON.Member("protein_per_meal_min_g", AIAssistant.number(minimum, decimals: 0)))
        }
        var tomorrow: [AIJSON.Member] = []
        if !facts.tomorrowDayType.isEmpty { tomorrow.append(AIJSON.Member("day_type", .string(facts.tomorrowDayType))) }
        tomorrow.append(AIJSON.Member("goals", AIAssistant.goalsJSON(facts.tomorrow)))
        plan.append(AIJSON.Member("tomorrow", .object(tomorrow)))
        members.append(AIJSON.Member("plan", .object(plan)))
        members.append(AIJSON.Member("food_names", .string(facts.language == .german ? "German" : "English")))
        return .object(members)
    }

    /// The day's own data: carbs, fat, fiber and water against the goals, and the meals.
    static func dayMembers(_ facts: Facts) -> [AIJSON.Member] {
        var members: [AIJSON.Member] = []
        var macros: [AIJSON.Member] = []
        for (key, nutrient, goal) in [("carbs", Nutrient.carbs, facts.goals.carbs), ("fat", Nutrient.fat, facts.goals.fat),
                                      ("fiber", Nutrient.fiber, facts.goals.fiber)] {
            guard facts.eaten.value(nutrient) > 0 || goal > 0 else { continue }
            macros.append(AIJSON.Member(key + "_g", AIAssistant.number(facts.eaten.value(nutrient), decimals: 0)))
            if goal > 0 { macros.append(AIJSON.Member(key + "_goal_g", AIAssistant.number(goal, decimals: 0))) }
        }
        if !macros.isEmpty { members.append(AIJSON.Member("macros", .object(macros))) }
        if facts.water > 0 || facts.goals.water > 0 {
            var water: [AIJSON.Member] = [AIJSON.Member("logged_ml", AIAssistant.number(facts.water, decimals: 0))]
            if facts.goals.water > 0 { water.append(AIJSON.Member("goal_ml", AIAssistant.number(facts.goals.water, decimals: 0))) }
            members.append(AIJSON.Member("water", .object(water)))
        }
        members.append(AIJSON.Member("meals", .array(facts.meals.map(mealJSON))))
        return members
    }

    static func mealJSON(_ meal: Meal) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("meal", .string(meal.name)),
            AIJSON.Member("kcal", AIAssistant.number(meal.eaten.energy, decimals: 0)),
            AIJSON.Member("protein_g", AIAssistant.number(meal.eaten.value(.protein), decimals: 0)),
        ]
        if !meal.foods.isEmpty { fields.append(AIJSON.Member("foods", .array(meal.foods.map { .string($0) }))) }
        if meal.plannedEnergy > 0 {
            fields.append(AIJSON.Member("still_planned_kcal", AIAssistant.number(meal.plannedEnergy, decimals: 0)))
        }
        return .object(fields)
    }

    /// The question the note answers: the facts and one line of instruction.
    public static func request(_ facts: Facts, today: DayKey, calendar: Calendar = .current) -> String {
        let json = factsJSON(facts, today: today, calendar: calendar).jsonString
        let ask = facts.day == today
            ? "Write the evening summary of today – the day isn't over, so more may still be logged."
            : "Write the summary of this day."
        return "<day_facts>\n\(json)\n</day_facts>\n\(ask)"
    }

    /// The fingerprint of the day's own data (FNV-1a and length): what was eaten and planned in
    /// each meal, water, the checks and the day's goals and day type. A note stays current while
    /// it matches – a change on another day of the week, a new weigh-in or the next morning's
    /// date doesn't make it out of date, a new entry on the day does.
    public static func fingerprint(_ facts: Facts, calendar: Calendar = .current) -> String {
        let summary = facts.summary
        var members: [AIJSON.Member] = [
            AIJSON.Member("day", .string(summary.day.rawValue)),
            AIJSON.Member("day_type", .string(summary.dayType)),
            AIJSON.Member("energy", .array([AIAssistant.number(summary.energy.eaten, decimals: 0),
                                            AIAssistant.number(summary.energy.goal, decimals: 0)])),
            AIJSON.Member("protein", .array([AIAssistant.number(summary.protein.eaten, decimals: 0),
                                             AIAssistant.number(summary.protein.goal, decimals: 0)])),
            AIJSON.Member("planned", .array([.number(Double(summary.plannedEaten)), .number(Double(summary.plannedTotal))])),
            AIJSON.Member("checks", .array([.number(Double(summary.checksDone)), .number(Double(summary.checksDue))])),
        ]
        members += dayMembers(facts)
        return ClipboardImport.fingerprint(AIJSON.object(members).jsonString)
    }

    // MARK: The answer

    /// The answer as the card shows it: one paragraph of plain text – Markdown marks, list bullets
    /// and headings removed, lines joined, at most `maxCharacters` (cut after a sentence).
    public static func cleaned(_ text: String) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").map { raw -> String in
            var line = raw.trimmingCharacters(in: .whitespaces)
            while line.hasPrefix("#") { line.removeFirst() }
            for bullet in ["- ", "* ", "• ", "– "] where line.hasPrefix(bullet) {
                line = String(line.dropFirst(bullet.count))
            }
            if let dot = line.firstIndex(of: "."), dot > line.startIndex, line[..<dot].allSatisfy(\.isNumber),
               line.index(after: dot) < line.endIndex, line[line.index(after: dot)] == " " {
                line = String(line[line.index(dot, offsetBy: 2)...])
            }
            return line.trimmingCharacters(in: .whitespaces)
        }
        var joined = lines.filter { !$0.isEmpty }.joined(separator: " ")
        for mark in ["**", "__", "`"] { joined = joined.replacingOccurrences(of: mark, with: "") }
        while joined.contains("  ") { joined = joined.replacingOccurrences(of: "  ", with: " ") }
        joined = joined.trimmingCharacters(in: .whitespacesAndNewlines)
        guard joined.count > maxCharacters else { return joined }
        let cut = String(joined.prefix(maxCharacters))
        // After the last full sentence, else after the last word.
        if let end = cut.range(of: ". ", options: .backwards), cut.distance(from: cut.startIndex, to: end.lowerBound) > maxCharacters / 3 {
            return String(cut[...end.lowerBound])
        }
        let word = cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? cut
        return word + "…"
    }

    // MARK: When

    /// Whether to write today's note on its own: today, from 19:00 on the diary clock, with enough
    /// logged to judge the day, not written yet and not tried in vain since the app started.
    public static func isDue(day: DayKey, today: DayKey, nowMinutes: Int, verdict: DaySummary.Verdict, hasNote: Bool,
                             triedToday: Bool) -> Bool {
        day == today && nowMinutes >= DaySummary.eveningMinutes && verdict != .notEnoughLogged && !hasNote && !triedToday
    }

    /// What the card shows.
    public struct Display: Equatable, Sendable {
        /// The note to show instead of Nina's own lines; nil shows those.
        public var note: AIDayNote?
        /// The day's data changed since the note was written.
        public var isStale: Bool
        /// A note is being written.
        public var isWriting: Bool
        /// Why the last try failed, in a few words.
        public var problem: String?

        public init(note: AIDayNote? = nil, isStale: Bool = false, isWriting: Bool = false, problem: String? = nil) {
            self.note = note
            self.isStale = isStale
            self.isWriting = isWriting
            self.problem = problem
        }

        /// "Your day changed since – Update".
        public var offersUpdate: Bool { note != nil && isStale && !isWriting }
        /// "Try Again" after a failed try.
        public var offersRetry: Bool { problem != nil && !isWriting }
    }

    /// The card's state. `isOn`: "Use AI in Nina" and "Evening summary with AI" are both on – off,
    /// the card shows only Nina's own summary. `fingerprint`: of the day's facts now (nil while
    /// they load – the note then counts as current).
    public static func display(isOn: Bool, note: AIDayNote?, fingerprint: String?, isWriting: Bool, problem: String?) -> Display {
        guard isOn else { return Display() }
        let stale = note != nil && fingerprint != nil && fingerprint != note?.fingerprint
        return Display(note: note, isStale: stale, isWriting: isWriting, problem: isWriting ? nil : problem)
    }

    // MARK: Keeping

    /// The notes worth keeping: one per day (the newest), from the last `keepDays` days, oldest first.
    public static func kept(_ notes: [AIDayNote], today: DayKey, calendar: Calendar = .current) -> [AIDayNote] {
        let oldest = today.adding(days: -keepDays, calendar: calendar)
        var byDay: [DayKey: AIDayNote] = [:]
        for note in notes where note.day >= oldest {
            if let other = byDay[note.day], other.written >= note.written { continue }
            byDay[note.day] = note
        }
        return byDay.values.sorted { $0.day < $1.day }
    }

    // MARK: Demo

    /// The demo's note (`-DemoScreen daysummary:ai`): made from the day's own summary, so its
    /// numbers match the card – nothing is sent.
    public static func demoText(_ summary: DaySummary.Summary) -> String {
        let kcal = DisplayNumber.grouped(summary.energy.eaten)
        let goal = DisplayNumber.grouped(summary.energy.goal)
        let protein = DisplayNumber.grouped(summary.protein.eaten)
        let type = summary.dayType.isEmpty ? "day" : "\(summary.dayType.lowercased()) day"
        var sentences: [String]
        switch summary.verdict {
        case .onPlan:
            sentences = ["A steady \(type): \(kcal) of \(goal) kcal and \(protein) g of protein – right on plan."]
        case .close:
            sentences = ["Close to plan on this \(type): \(kcal) of \(goal) kcal and \(protein) g of protein."]
        case .offPlan:
            sentences = ["This \(type) went off plan with \(kcal) of \(goal) kcal and \(protein) g of protein."]
        case .notEnoughLogged:
            sentences = ["Only \(kcal) kcal are logged for this \(type) – too early to say how it went."]
        }
        if let effect = summary.planEffect { sentences.append(effect.text) }
        if let note = summary.notes.first {
            sentences.append("Your log suggests one thing to watch. " + note.text)
        } else {
            sentences.append("Your markers over the last 7 days look fine, fiber and water included.")
        }
        sentences.append(summary.tip)
        return sentences.joined(separator: " ")
    }
}
