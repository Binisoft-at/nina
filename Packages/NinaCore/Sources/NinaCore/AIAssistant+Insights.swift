import Foundation
import BinisoftKitCore

// Ask Nina's tools for Nina's own analyses (round 8): `get_markers` (NutrientMarkers – fiber, salt,
// vitamins … over 7 or 28 days against reference values), `get_patterns` (NutritionPatterns – what
// repeats in the last 8 weeks) and `get_day_summary` (DaySummary – one day against its plan). The
// engines do the arithmetic; these tools hand their results to the assistant as compact JSON, so
// its analyses rest on the same numbers the app shows. The app gathers the values
// (`App/Sources/AI/NinaToolbox+Insights.swift`); everything here is pure.
//
// Apple Health: the markers' body weight (protein per kg) and the measured maintenance behind a
// day's "this week means …" can come from Health – the app passes Health's readings only while
// "Share Apple Health values" is on.

extension AIAssistant {
    // MARK: Limits

    /// `get_markers`: the averaging windows the tool offers, in days.
    public static let markerWindows = [NutrientMarkers.Window.week.days, NutrientMarkers.Window.month.days]
    /// `get_day_summary`: how far back a day may be.
    public static let summaryPastDays = 90

    // MARK: Descriptions

    static let markersDescription = """
    Call this for questions about health, vitamins, minerals, fiber, salt, saturated fat, sugar, \
    caffeine, alcohol, water or whether protein is enough: returns Nina's nutrient markers – the \
    average a day over the last 7 or 28 finished days (days: 7 or 28, default 7) against reference \
    values for healthy adults (EFSA, WHO), with low / in range / high, the days counted, how much of \
    the logged energy lists the nutrient, today so far for limits, and a short explanation. They are \
    food-log averages, not blood values.
    """

    static let patternsDescription = """
    Call this for questions about habits, what repeats, what goes well or is worth a look, or what \
    to change first: returns the patterns Nina found in the last 8 weeks – up to three good ones and \
    three worth a look (weekends against weekdays, eating late, skipped breakfasts, protein over the \
    day, logging streaks and gaps, fiber and vegetables, water on training days, the day after \
    drinking, planned meals, day types, streaks), each with its finding, a suggestion, how clear it \
    is, the days it rests on and the numbers behind it.
    """

    static let daySummaryDescription = """
    Call this when the person asks how a day went or about a day against the plan: returns Nina's \
    summary of one day (today or up to 90 days back) – a verdict (on plan, close, off plan, not \
    enough logged), kcal and protein against that day's goals and day type, planned meals eaten, \
    daily checks done, what the week so far means for the plan in kg a week, health notes from the \
    nutrient markers and one tip for the next day. Use get_days for the day's entries.
    """

    // MARK: Schemas

    static var markersSchema: AIJSON {
        objectSchema([
            ("days", .object([
                AIJSON.Member("type", "integer"),
                AIJSON.Member("description", "Average over the last 7 or 28 finished days (default 7)."),
                AIJSON.Member("enum", .array(markerWindows.map { .number(Double($0)) })),
            ])),
        ], required: [])
    }

    static var daySummarySchema: AIJSON {
        objectSchema([
            ("day", stringSchema("yyyy-mm-dd (or today, yesterday); today or up to 90 days back.", minLength: 5, maxLength: 10)),
        ], required: ["day"])
    }

    // MARK: Reading the input

    /// `get_markers`: the window (`days` 28 → four weeks, anything else → 7 days).
    public static func markerWindow(_ input: AIJSON) -> NutrientMarkers.Window {
        input["days"]?.intValue == NutrientMarkers.Window.month.days ? .month : .week
    }

    /// `get_day_summary`: the day – today or up to `summaryPastDays` back, never a day ahead.
    public static func summaryDay(_ input: AIJSON, today: DayKey, calendar: Calendar = .current) -> Result<DayKey, InputProblem> {
        let text = input["day"]?.stringValue ?? ""
        guard let day = day(text, today: today, calendar: calendar) else {
            return .failure(InputProblem("day: \"\(text)\" is not a day – write yyyy-mm-dd."))
        }
        guard day <= today else {
            return .failure(InputProblem("day: \(day.rawValue) hasn't started yet – a summary is for today or a day before."))
        }
        guard today.days(to: day, calendar: calendar) >= -summaryPastDays else {
            return .failure(InputProblem("day: \(day.rawValue) is more than \(summaryPastDays) days back – use get_history_summary for older weeks."))
        }
        return .success(day)
    }

    // MARK: get_markers

    /// The markers of one window: each with its average, status and reference; markers without
    /// enough data in the window are only named.
    ///
    /// - Parameters:
    ///   - through: the last finished day the averages end on (usually yesterday).
    ///   - current: the day "today so far" is from (nil leaves it out).
    ///   - currentName: what that day is called in the JSON: "today" (the chat), "this_day" (a
    ///     summary of a day that may be over).
    public static func markers(_ markers: [NutrientMarkers.Marker], window: NutrientMarkers.Window, through: DayKey,
                               current: DayKey? = nil, currentName: String = "today") -> AIJSON {
        var members: [AIJSON.Member] = [
            AIJSON.Member("window", .string(window == .week ? "last 7 days" : "last 28 days")),
            AIJSON.Member("through", .string(through.rawValue)),
        ]
        if let current { members.append(AIJSON.Member(currentName, .string(current.rawValue))) }
        members.append(AIJSON.Member("about", .string(markersAbout)))
        let known = markers.filter { average($0, window).status != .notEnoughData }
        members.append(AIJSON.Member("markers", .array(known.map {
            markerJSON($0, window: window, current: current == nil ? nil : currentName)
        })))
        let thin = markers.filter { average($0, window).status == .notEnoughData }
        if !thin.isEmpty {
            members.append(AIJSON.Member("not_enough_data", .array(thin.map { .string($0.name) })))
            members.append(AIJSON.Member("not_enough_data_means", .string(
                "Fewer than \(NutrientMarkers.minimumDays) logged days in the window, or under "
                    + "\(Int(NutrientMarkers.minimumCoverage * 100)) % of the energy from foods that list the nutrient.")))
        }
        return .object(members)
    }

    static let markersAbout = "Averages a day from the food log against reference values for healthy adults – "
        + "not blood values and not a diagnosis. A food that doesn't list a nutrient counts as unknown; "
        + "coverage is the share of the logged energy from foods that list it."

    static func average(_ marker: NutrientMarkers.Marker, _ window: NutrientMarkers.Window) -> NutrientMarkers.Average {
        window == .week ? marker.week : marker.month
    }

    /// `current`: the current day's name in the JSON ("today"), nil without one.
    static func markerJSON(_ marker: NutrientMarkers.Marker, window: NutrientMarkers.Window, current: String?) -> AIJSON {
        let average = average(marker, window)
        var fields: [AIJSON.Member] = [
            AIJSON.Member("id", .string(marker.id.rawValue)),
            AIJSON.Member("name", .string(marker.name)),
            AIJSON.Member("group", .string(marker.group.title)),
        ]
        if let value = average.value {
            fields.append(AIJSON.Member("per_day", .string(NutrientMarkers.amountText(value, marker.unit)
                + (marker.unit == .percentOfEnergy ? " of energy" : ""))))
        }
        fields.append(AIJSON.Member("status", .string(average.status.title.lowercased())))
        let range = marker.rangeText
        if !range.isEmpty {
            fields.append(AIJSON.Member("reference", .string(range + (marker.unit == .percentOfEnergy ? " of energy" : ""))))
        }
        fields.append(AIJSON.Member("source", .string(marker.reference.source)))
        if !marker.reference.note.isEmpty { fields.append(AIJSON.Member("reference_note", .string(marker.reference.note))) }
        fields.append(AIJSON.Member("days", .number(Double(average.days))))
        if marker.id != .water {
            fields.append(AIJSON.Member("coverage_percent", .number((average.coverage * 100).rounded())))
        }
        if marker.id == .protein {
            if let target = marker.personalTarget { fields.append(AIJSON.Member("plan_target_g", number(target, decimals: 0))) }
            // `perKilogram` is for the status window's average; the body weight is the same for this one.
            if let value = average.value, let perKilogram = marker.perKilogram, let basis = marker.value, basis > 0 {
                fields.append(AIJSON.Member("g_per_kg", number(perKilogram * value / basis, decimals: 2)))
            }
        }
        if let current, let today = marker.today, marker.todayCoverage >= NutrientMarkers.minimumCoverage {
            fields.append(AIJSON.Member(current == "today" ? "today_so_far" : current,
                                        .string(NutrientMarkers.amountText(today, marker.unit))))
            if let status = marker.todayStatus { fields.append(AIJSON.Member(current + "_status", .string(status.title.lowercased()))) }
        }
        fields.append(AIJSON.Member("explanation", .string(marker.explanation)))
        return .object(fields)
    }

    // MARK: get_patterns

    /// The patterns of the 8 weeks through `through`: good ones and ones worth a look.
    public static func patterns(_ result: NutritionPatterns.Result, through: DayKey) -> AIJSON {
        var members: [AIJSON.Member] = [
            AIJSON.Member("window", .string("last \(NutritionPatterns.windowDays / 7) weeks")),
            AIJSON.Member("through", .string(through.rawValue)),
            AIJSON.Member("counted_days", .number(Double(result.countedDays))),
        ]
        if result.isThin {
            members.append(AIJSON.Member("note", .string(
                "Patterns need at least \(NutritionPatterns.minimumDays) complete logged days in the last 8 weeks; "
                    + "there are \(result.countedDays). Don't guess patterns from too little data.")))
            return .object(members)
        }
        if result.isEmpty {
            members.append(AIJSON.Member("note", .string("Nothing stands out: no pattern passed the checks for enough days and a clear difference.")))
            return .object(members)
        }
        members.append(AIJSON.Member("good", .array(result.positive.map(patternJSON))))
        members.append(AIJSON.Member("worth_a_look", .array(result.negative.map(patternJSON))))
        members.append(AIJSON.Member("about", .string(
            "Each pattern needs a minimum of days and a clear difference; paused days and days marked incomplete are left out.")))
        return .object(members)
    }

    static func patternJSON(_ pattern: NutritionPatterns.Pattern) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("id", .string(pattern.id)),
            AIJSON.Member("title", .string(pattern.title)),
            AIJSON.Member("finding", .string(pattern.finding)),
            AIJSON.Member("suggestion", .string(pattern.suggestion)),
            AIJSON.Member("how_clear", .string(clearness(pattern.strength))),
            AIJSON.Member("days", .number(Double(pattern.evidenceDays.count))),
        ]
        if let first = pattern.evidenceDays.first, let last = pattern.evidenceDays.last {
            fields.append(AIJSON.Member("from", .string(first.rawValue)))
            fields.append(AIJSON.Member("to", .string(last.rawValue)))
        }
        if !pattern.figures.isEmpty {
            fields.append(AIJSON.Member("numbers", .array(pattern.figures.map { figure in
                var parts: [AIJSON.Member] = [AIJSON.Member("label", .string(figure.label)), AIJSON.Member("value", .string(figure.text))]
                if !figure.detail.isEmpty { parts.append(AIJSON.Member("detail", .string(figure.detail))) }
                return .object(parts)
            })))
        }
        if !pattern.method.isEmpty { fields.append(AIJSON.Member("method", .string(pattern.method))) }
        return .object(fields)
    }

    /// "strong", "clear", "mild" – the app's words for a pattern's strength.
    public static func clearness(_ strength: Double) -> String {
        if strength >= 0.7 { return "strong" }
        if strength >= 0.4 { return "clear" }
        return "mild"
    }

    // MARK: get_day_summary

    /// One day's summary. `today` marks a day that isn't over yet (nil: don't say).
    public static func daySummary(_ summary: DaySummary.Summary, today: DayKey?, calendar: Calendar = .current) -> AIJSON {
        var members: [AIJSON.Member] = [
            AIJSON.Member("day", .string(summary.day.rawValue)),
            AIJSON.Member("weekday", .string(Weekdays.longNames[summary.day.weekday(calendar: calendar) - 1])),
        ]
        if summary.day == today { members.append(AIJSON.Member("so_far", .string("today – the day isn't over yet"))) }
        members.append(AIJSON.Member("verdict", .string(summary.verdict.title.lowercased())))
        members.append(AIJSON.Member("headline", .string(summary.headline)))
        if !summary.dayType.isEmpty { members.append(AIJSON.Member("day_type", .string(summary.dayType))) }
        var energy: [AIJSON.Member] = [AIJSON.Member("eaten_kcal", number(summary.energy.eaten, decimals: 0))]
        if summary.energy.goal > 0 {
            energy.append(AIJSON.Member("goal_kcal", number(summary.energy.goal, decimals: 0)))
            energy.append(AIJSON.Member("difference_kcal", number(summary.energy.difference, decimals: 0)))
        }
        members.append(AIJSON.Member("energy", .object(energy)))
        var protein: [AIJSON.Member] = [AIJSON.Member("eaten_g", number(summary.protein.eaten, decimals: 0))]
        if summary.protein.goal > 0 { protein.append(AIJSON.Member("goal_g", number(summary.protein.goal, decimals: 0))) }
        members.append(AIJSON.Member("protein", .object(protein)))
        if summary.plannedTotal > 0 {
            members.append(AIJSON.Member("planned_meals", .object([
                AIJSON.Member("eaten", .number(Double(summary.plannedEaten))),
                AIJSON.Member("planned", .number(Double(summary.plannedTotal))),
            ])))
        }
        if summary.checksDue > 0 {
            members.append(AIJSON.Member("daily_checks", .object([
                AIJSON.Member("done", .number(Double(summary.checksDone))),
                AIJSON.Member("due", .number(Double(summary.checksDue))),
            ])))
        }
        if let effect = summary.planEffect { members.append(AIJSON.Member("week_so_far", planEffectJSON(effect))) }
        if !summary.notes.isEmpty {
            members.append(AIJSON.Member("health_notes", .array(summary.notes.map { note in
                .object([
                    AIJSON.Member("marker", .string(note.marker.rawValue)),
                    AIJSON.Member("basis", .string(note.isToday ? "this day" : "7-day average")),
                    AIJSON.Member("direction", .string(note.isHigh ? "high" : "low")),
                    AIJSON.Member("text", .string(note.text)),
                ])
            })))
        }
        members.append(AIJSON.Member("tip_for_next_day", .string(summary.tip)))
        return .object(members)
    }

    static func planEffectJSON(_ effect: DaySummary.PlanEffect) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("days", .number(Double(effect.days))),
            AIJSON.Member("average_kcal", number(effect.averageEnergy, decimals: 0)),
            AIJSON.Member("goal_kcal", number(effect.averageGoal, decimals: 0)),
        ]
        if let planned = effect.plannedRate { fields.append(AIJSON.Member("plan_kg_per_week", number(planned, decimals: 2))) }
        if let expected = effect.expectedRate { fields.append(AIJSON.Member("at_this_pace_kg_per_week", number(expected, decimals: 2))) }
        fields.append(AIJSON.Member("text", .string(effect.text)))
        return .object(fields)
    }

    // MARK: Questions the app prepares

    /// "Ask Nina about this day" (the "Your day" card and its detail): ready in the question field,
    /// sent only when the person taps Send.
    public static func dayQuestion(_ day: DayKey, today: DayKey, calendar: Calendar = .current) -> String {
        let name: String
        if day == today {
            name = "today"
        } else if day == today.adding(days: -1, calendar: calendar) {
            name = "yesterday"
        } else {
            name = longDay(day, calendar: calendar)
        }
        return "How did \(name) (\(day.rawValue)) go? Is it on plan, what does it mean for my plan and my health, "
            + "and what's one thing to do tomorrow?"
    }

    /// "Explain with Nina" on the Patterns card and page.
    public static let patternsQuestion = "Explain my patterns of the last 8 weeks: what's behind them in my diary, "
        + "what they mean for my plan and my health, and what should I change first?"

    /// "Explain with Nina" on one pattern: its title and finding are the context.
    public static func patternQuestion(_ pattern: NutritionPatterns.Pattern) -> String {
        "Explain this pattern from my last 8 weeks – \u{201C}\(pattern.title)\u{201D}: \(pattern.finding) "
            + "What's behind it in my diary, what does it mean for my plan, and what should I try?"
    }

    /// The note that goes with "Explain with Nina" on the Patterns card and page (an `<app_note>`,
    /// hidden in the chat): the patterns as the person sees them.
    public static func patternsNote(_ result: NutritionPatterns.Result) -> String {
        var lines = ["The person tapped Explain with Nina on Insights → Patterns (last 8 weeks, "
            + "\(result.countedDays) days counted). Nina shows:"]
        lines += result.positive.map { "- Good – " + $0.summary }
        lines += result.negative.map { "- Worth a look – " + $0.summary }
        return lines.joined(separator: "\n")
    }

    /// The note that goes with "Explain with Nina" on one pattern: the pattern and its numbers.
    public static func patternNote(_ pattern: NutritionPatterns.Pattern) -> String {
        let kind = pattern.isPositive ? "good" : "worth a look"
        let days = pattern.evidenceDays.count == 1 ? "1 day" : "\(pattern.evidenceDays.count) days"
        var lines = ["The person tapped Explain with Nina on one of Nina's patterns (\(kind), \(clearness(pattern.strength)), "
            + "\(days)): \(pattern.summary)"]
        lines += pattern.figures.map { "- \($0.label): \($0.text)" + ($0.detail.isEmpty ? "" : " (\($0.detail))") }
        if !pattern.method.isEmpty { lines.append("How Nina works it out: " + pattern.method) }
        return lines.joined(separator: "\n")
    }

    /// "Tuesday, 10 March".
    static func longDay(_ day: DayKey, calendar: Calendar) -> String {
        let weekday = Weekdays.longNames[day.weekday(calendar: calendar) - 1]
        return "\(weekday), \(day.day) \(longMonthNames[max(0, min(11, day.month - 1))])"
    }

    static let longMonthNames = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                                 "October", "November", "December"]
}
