import Foundation
import BinisoftKitCore

// Ask Nina's `get_nutrition_score` (round 10): one day's nutrition score as Nina shows it – the
// number and its band, final or so far, every part with its points, what was measured and its tip,
// the parts left out and why, the alcohol deduction, what's left today and the week's mean, and
// (score version 2) each vitamin and mineral against its reference – low, fine or unknown – and
// the day's food groups with the week's different foods, so the assistant can suggest foods that
// fill the gaps within the calories and protein left. The
// engine (`NutritionScoreEngine`) does the arithmetic; the assistant explains it and never works
// out a score of its own. Only Nina's own data goes into the score – never Apple Health – so the
// tool needs no Health switch. The app reads the day (`App/Sources/AI/NinaToolbox+Insights.swift`).

extension AIAssistant {
    static let nutritionScoreDescription = """
    Call this when the person asks about their nutrition score, how good or varied a day's food was, \
    which vitamins or minerals are short, or what would improve it most: returns Nina's nutrition \
    score of one day (today or up to 90 days back) – 0 to 100 with its band, final for a past day or \
    so far for today, every part with its points of the maximum, what was measured and a tip, the \
    parts left out and why, the alcohol deduction, what is left of today's targets, the week's mean, \
    each vitamin and mineral against its reference (low, fine or unknown) and the day's food groups \
    with the week's different foods. A day without a score has none (never 0). Explain with these \
    numbers; don't work out a score of your own.
    """

    /// The same input as `get_day_summary`: one day, today or up to 90 days back.
    static var nutritionScoreSchema: AIJSON { daySummarySchema }

    /// What a score of 0–100 means, for the assistant (fixed text).
    static let nutritionScoreAbout = "40 points for how the day fits the plan (calories, protein, protein per meal, "
        + "training fuel; judged once the day is over) and 60 for the food (fiber, sugar, saturated fat, salt, healthy fats, "
        + "vitamins and minerals; over 7 days vegetables, fruit, whole grains, nuts and beans, red and processed meat, "
        + "variety of plants, variety of food groups and foods). "
        + "A part that can't be judged is left out and the others count more; alcohol takes points off. "
        + "Bands: 80 excellent, 65 good, 50 fair, below that room to grow. Built on published research, weighed by Nina; "
        + "not a medical instrument. To suggest what helps: foods that bring the low vitamins and minerals or a missing "
        + "food group and fit what is left of the day's calories and protein – the goals come first. Unknown means too "
        + "few of the day's foods list the nutrient, not that it is low."

    /// The tool's answer when the person switched the score off (Settings → Show nutrition score).
    public static func nutritionScoreOff(day: DayKey) -> AIJSON {
        .object([
            AIJSON.Member("day", .string(day.rawValue)),
            AIJSON.Member("note", .string("The person turned the nutrition score off in Settings, so Nina shows none. "
                + "Don't work one out; get_day_summary and get_markers still work.")),
        ])
    }

    /// One day's score. `week`: the mean of the day's week (Monday to Sunday); `today` marks a day
    /// that isn't over yet.
    public static func nutritionScore(_ score: NutritionScore, day: DayKey, today: DayKey, week: NutritionWeek?,
                                      calendar: Calendar = .current) -> AIJSON {
        var members: [AIJSON.Member] = [
            AIJSON.Member("day", .string(day.rawValue)),
            AIJSON.Member("weekday", .string(Weekdays.longNames[day.weekday(calendar: calendar) - 1])),
            AIJSON.Member("state", .string(stateText(score))),
        ]
        if let value = score.shownValue {
            let band = NutritionScore.Band(value: value)
            members.append(AIJSON.Member("score", .number(Double(value))))
            members.append(AIJSON.Member("band", .string(NutritionScoreCopy.title(band).lowercased())))
        }
        if case .notScored(let reason) = score.state {
            members.append(AIJSON.Member("why_no_score", .string(NutritionScoreCopy.reason(reason))))
        }
        if let detail = NutritionScoreCopy.detail(score), score.state != .notScored(.tooLittleLogged),
           score.state != .notScored(.nothingLogged) {
            members.append(AIJSON.Member("note", .string(detail)))
        }
        if !score.parts.isEmpty {
            members.append(AIJSON.Member("parts", .array(score.parts.map { scorePartJSON($0, of: score) })))
        }
        if !score.notJudged.isEmpty {
            members.append(AIJSON.Member("not_judged", .array(score.notJudged.map { item in
                .object([
                    AIJSON.Member("id", .string(item.id.rawValue)),
                    AIJSON.Member("name", .string(NutritionScoreCopy.title(item.id))),
                    AIJSON.Member("why", .string(NutritionScoreCopy.skip(item.reason))),
                ])
            })))
        }
        if score.alcoholGrams > 0 {
            members.append(AIJSON.Member("alcohol", .object([
                AIJSON.Member("grams", number(score.alcoholGrams, decimals: 1)),
                AIJSON.Member("points_off", number(score.alcoholPoints, decimals: 1)),
            ])))
        }
        if day == today, let left = NutritionScoreCopy.leftLine(score.left) {
            members.append(AIJSON.Member("left_today", .string(left + " (the plan's targets, without any activity bonus)")))
        }
        if score.shownValue != nil, let room = NutritionScoreCopy.roomLine(score) {
            members.append(AIJSON.Member("most_room", .string(room)))
        }
        if !score.micronutrients.isEmpty {
            members.append(AIJSON.Member("vitamins_minerals", micronutrientsJSON(score, isToday: day == today)))
        }
        if let variety = score.variety {
            members.append(AIJSON.Member("variety", varietyJSON(variety)))
        }
        if let week {
            var fields: [AIJSON.Member] = [
                AIJSON.Member("scored_days", .number(Double(week.scoredDays))),
                AIJSON.Member("days", .number(Double(week.days))),
            ]
            if let value = week.rounded { fields.append(AIJSON.Member("mean", .number(Double(value)))) }
            else { fields.append(AIJSON.Member("note", .string(NutritionScoreCopy.weekNeeds(week)))) }
            members.append(AIJSON.Member("week", .object(fields)))
        }
        members.append(AIJSON.Member("about", .string(nutritionScoreAbout)))
        return .object(members)
    }

    /// "final", "so far – today, the day isn't over", "not yet – too little logged today", "not scored".
    static func stateText(_ score: NutritionScore) -> String {
        switch score.state {
        case .final: "final"
        case .soFar: "so far – today, the day isn't over; the plan parts count once it is"
        case .notYet: "not yet – too little logged today for a score"
        case .notScored: "not scored"
        }
    }

    static func scorePartJSON(_ part: NutritionScore.Part, of score: NutritionScore) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("id", .string(part.id.rawValue)),
            AIJSON.Member("name", .string(NutritionScoreCopy.title(part.id))),
            AIJSON.Member("group", .string(NutritionScoreCopy.title(part.id.group))),
            AIJSON.Member("points", number(part.points, decimals: 1)),
            AIJSON.Member("max_points", number(part.maxPoints, decimals: 1)),
            AIJSON.Member("quality_percent", number(part.quality, decimals: 0)),
            AIJSON.Member("measured", .string(NutritionScoreCopy.value(part, of: score))),
        ]
        if let detail = NutritionScoreCopy.detail(part, of: score) { fields.append(AIJSON.Member("detail", .string(detail))) }
        if let key = part.roomKey { fields.append(AIJSON.Member("tip", .string(NutritionScoreCopy.room(key)))) }
        return .object(fields)
    }

    /// Every vitamin and mineral of the day against its reference: "low" under 70 %, "fine" from
    /// there, "unknown" when too few of the day's foods list it (never a number then).
    static func micronutrientsJSON(_ score: NutritionScore, isToday: Bool) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("scored", .bool(score.part(.micronutrients) != nil)),
        ]
        if let reason = score.skip(.micronutrients) {
            fields.append(AIJSON.Member("why_not_scored", .string(NutritionScoreCopy.skip(reason))))
        }
        let low = score.lowMicronutrients.map { NutritionScoreCopy.name($0.id) }
        let unknown = score.unknownMicronutrients.map { NutritionScoreCopy.name($0.id) }
        if !low.isEmpty { fields.append(AIJSON.Member("low", .array(low.map { .string($0) }))) }
        if !unknown.isEmpty { fields.append(AIJSON.Member("unknown", .array(unknown.map { .string($0) }))) }
        fields.append(AIJSON.Member("nutrients", .array(score.micronutrients.map { micro -> AIJSON in
            let unit = NutrientMarkers.MarkerID(rawValue: micro.id.rawValue)?.unit ?? .milligrams
            var item: [AIJSON.Member] = [
                AIJSON.Member("id", .string(micro.id.rawValue)),
                AIJSON.Member("name", .string(NutritionScoreCopy.name(micro.id))),
                AIJSON.Member("reference", .string(NutrientMarkers.amountText(micro.reference, unit))),
            ]
            if let amount = micro.amount, let share = micro.share {
                item.append(AIJSON.Member("amount", .string(NutrientMarkers.amountText(amount, unit))))
                item.append(AIJSON.Member("percent_of_reference", number(100 * share, decimals: 0)))
                item.append(AIJSON.Member("status", .string(micro.isLow ? "low" : "fine")))
            } else {
                item.append(AIJSON.Member("status", .string("unknown")))
            }
            return .object(item)
        })))
        var note = "Amounts are the day's, scaled up for foods that don't list the nutrient; unknown means too few "
            + "of the day's foods list it – not that it is low."
        if isToday { note += " Today's are read at the day's pace: what was eaten so far, as if the rest of the calorie target brings the same." }
        fields.append(AIJSON.Member("note", .string(note)))
        return .object(fields)
    }

    /// The day's food groups and the 7 days' different foods.
    static func varietyJSON(_ variety: NutritionScore.Variety) -> AIJSON {
        var fields: [AIJSON.Member] = []
        if let groups = variety.dayGroups {
            fields.append(AIJSON.Member("food_groups_of_the_day", .array(groups.map { .string(NutritionScoreCopy.name($0)) })))
            fields.append(AIJSON.Member("missing_groups", .array(variety.missingGroups.map { .string(NutritionScoreCopy.name($0)) })))
        } else {
            fields.append(AIJSON.Member("food_groups_of_the_day", .string("unknown – the day's foods don't say their group")))
        }
        if let usual = variety.usualGroups {
            fields.append(AIJSON.Member("groups_on_a_usual_day", number(usual, decimals: 1)))
        }
        fields.append(AIJSON.Member("different_foods_in_7_days", number(variety.differentFoods, decimals: 0)))
        fields.append(AIJSON.Member("full_points_at", .string("5 food groups a day and 20 different foods in 7 days")))
        return .object(fields)
    }
}
