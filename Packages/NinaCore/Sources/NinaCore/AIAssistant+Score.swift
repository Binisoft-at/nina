import Foundation
import BinisoftKitCore

// Ask Nina's `get_nutrition_score` (round 10): one day's nutrition score as Nina shows it – the
// number and its band, final or so far, every part with its points, what was measured and its tip,
// the parts left out and why, the alcohol deduction, what's left today and the week's mean. The
// engine (`NutritionScoreEngine`) does the arithmetic; the assistant explains it and never works
// out a score of its own. Only Nina's own data goes into the score – never Apple Health – so the
// tool needs no Health switch. The app reads the day (`App/Sources/AI/NinaToolbox+Insights.swift`).

extension AIAssistant {
    static let nutritionScoreDescription = """
    Call this when the person asks about their nutrition score, how good a day's food was or what \
    would improve it most: returns Nina's nutrition score of one day (today or up to 90 days back) \
    – 0 to 100 with its band, final for a past day or so far for today, every part with its points \
    of the maximum, what was measured and a tip, the parts left out and why, the alcohol deduction, \
    what is left of today's targets and the week's mean. A day without a score has none (never 0). \
    Explain with these numbers; don't work out a score of your own.
    """

    /// The same input as `get_day_summary`: one day, today or up to 90 days back.
    static var nutritionScoreSchema: AIJSON { daySummarySchema }

    /// What a score of 0–100 means, for the assistant (fixed text).
    static let nutritionScoreAbout = "40 points for how the day fits the plan (calories, protein, protein per meal, "
        + "training fuel; judged once the day is over) and 60 for the food (fiber, sugar, saturated fat, salt, healthy fats; "
        + "over 7 days vegetables, fruit, whole grains, nuts and beans, red and processed meat, variety of plants). "
        + "A part that can't be judged is left out and the others count more; alcohol takes points off. "
        + "Bands: 80 excellent, 65 good, 50 fair, below that room to grow. Built on published research, weighed by Nina; "
        + "not a medical instrument."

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
            members.append(AIJSON.Member("parts", .array(score.parts.map(scorePartJSON))))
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

    static func scorePartJSON(_ part: NutritionScore.Part) -> AIJSON {
        var fields: [AIJSON.Member] = [
            AIJSON.Member("id", .string(part.id.rawValue)),
            AIJSON.Member("name", .string(NutritionScoreCopy.title(part.id))),
            AIJSON.Member("group", .string(NutritionScoreCopy.title(part.id.group))),
            AIJSON.Member("points", number(part.points, decimals: 1)),
            AIJSON.Member("max_points", number(part.maxPoints, decimals: 1)),
            AIJSON.Member("quality_percent", number(part.quality, decimals: 0)),
            AIJSON.Member("measured", .string(NutritionScoreCopy.value(part))),
        ]
        if let key = part.roomKey { fields.append(AIJSON.Member("tip", .string(NutritionScoreCopy.room(key)))) }
        return .object(fields)
    }
}
