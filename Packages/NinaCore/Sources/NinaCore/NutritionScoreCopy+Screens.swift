import Foundation

// The nutrition score's words for its screens (round 10, wave 2): the row on Your day's card and
// detail, the score sheet's header, groups and footer, Insights' card with the weeks, and the
// Settings switch. The parts' own words (titles, points, values, tips, ⓘ) are in
// NutritionScoreCopy.swift. Same voice: missing points are room, a day without a score is never 0.
extension NutritionScoreCopy {
    // MARK: Rows

    /// The row's title (Your day, its detail, Insights' latest day): "Nutrition score 74 · Good",
    /// "Nutrition score 68 so far", "Log a bit more to see today's score", "Not scored – nothing logged".
    /// `named: false` under a title that already says "Nutrition score" (Insights' card): "74 · Good",
    /// "68 so far" – the other lines stay as they are.
    public static func rowTitle(_ score: NutritionScore, named: Bool = true) -> String {
        if !named, let value = score.rounded {
            switch score.state {
            case .final:
                if let band = score.band { return "\(value) · \(title(band))" }
            case .soFar:
                return "\(value) so far"
            default:
                break
            }
        }
        if score.state == .soFar, let value = score.rounded { return "\(scoreName) \(value) so far" }
        return headline(score)
    }

    /// The row's second line: the part with the most room; without a score what would bring one.
    /// Not "Add what's missing?" on a row (it has no button there).
    public static func rowDetail(_ score: NutritionScore) -> String? {
        switch score.state {
        case .final:
            return roomLine(score)
        case .soFar:
            return roomLine(score) ?? detail(score)
        case .notYet:
            return detail(score)
        case .notScored(.fewFacts):
            return detail(score)
        case .notScored:
            return nil
        }
    }

    // MARK: The sheet

    /// The sheet's navigation title.
    public static let sheetTitle = "Nutrition Score"

    /// The word next to the big number: "Good", "Good so far", "Not yet", "Not scored".
    public static func headerTitle(_ score: NutritionScore) -> String {
        switch score.state {
        case .final:
            return score.band.map { title($0) } ?? scoreName
        case .soFar:
            return score.band.map { title($0) + " so far" } ?? "So far"
        case .notYet:
            return "Not yet"
        case .notScored:
            return "Not scored"
        }
    }

    /// The lines under it: what the number is, and without one why not and what would bring one.
    public static func headerLines(_ score: NutritionScore) -> [String] {
        switch score.state {
        case .final:
            return [finalLine]
        case .soFar:
            return [soFarLine] + [detail(score)].compactMap { $0 }
        case .notYet:
            return [detail(score), leftLine(score.left)].compactMap { $0 }
        case .notScored(let reason):
            let because = sentence(self.reason(reason))
            switch reason {
            case .fewFacts: return [because] + [detail(score)].compactMap { $0 }
            default: return [because]
            }
        }
    }

    static let finalLine = "The whole day counts – this is its final score."
    static let soFarLine = "So far – it changes as you log."

    /// "Most room" above the part with the most points left on the table.
    public static let roomTitle = "Most room"

    /// The button on a day without a score because too little is logged (and on today before its score).
    public static let addMissing = "Add What's Missing"

    /// A group's points over its judged parts: "31 of 40".
    public static func groupPoints(_ points: Double, of maximum: Double) -> String {
        "\(Int(points.rounded())) of \(Int(maximum.rounded()))"
    }

    /// When no part of a group is judged for one reason, the group says it once.
    public static func groupSkip(_ reason: NutritionScore.Skip) -> String {
        switch reason {
        case .dayRunning: "These count once the day is over."
        case .noGoals: "Set your goals to include these."
        case .paused: "Coaching is paused, so these wait."
        case .restDay: "A rest day leaves these out."
        case .noCarbTarget: "No carbs target for the day."
        case .noProteinMealGoal: "Set a minimum per meal in My Plan to include these."
        case .fewFacts: "Your foods don't list these."
        case .fewDays: "No data yet – these need 3 logged days in the week."
        case .fewFoodGroups: "Most of the week's foods don't say their food group or weight."
        case .fewMicronutrients: "Too few foods list vitamins and minerals – unknown, not low."
        }
    }

    /// The words in front of why a part isn't in the day's score.
    public static let notJudgedTitle = "Not judged"

    /// Under a part left out of the day's score: "Not judged – rest day."
    public static func notJudgedLine(_ reason: String) -> String {
        let text = reason.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return notJudgedTitle + "." }
        return notJudgedTitle + " – " + (text.hasSuffix(".") ? text : text + ".")
    }

    /// The alcohol row.
    public static let alcoholTitle = "Alcohol"

    /// "20 g".
    public static func alcoholAmount(_ value: Double) -> String {
        value >= 10 || value == value.rounded() ? Self.grams(value) : DisplayNumber.fixed(value, decimals: 1) + " g"
    }

    /// "−6 points", "−1 point", "No points off" (under half a point).
    public static func alcoholPoints(_ points: Double) -> String {
        let whole = Int(points.rounded())
        guard whole >= 1 else { return "No points off" }
        return "\u{2212}\(whole) " + (whole == 1 ? "point" : "points")
    }

    /// "How it works": a section of its own on a day without parts.
    public static let howItWorks = "How it works"

    /// Its text: the ⓘ's first part, without the sources, Apple Health and "not a medical
    /// instrument" – the sheet's footer says those right under it.
    public static let howItWorksText = "The nutrition score rates a day from 0 to 100: 40 points for how it fits your plan "
        + "(calories, protein, protein per meal, training fuel) and 60 for the food itself (fiber, sugar, fats, salt, "
        + "vitamins and minerals, and over 7 days vegetables, fruit, whole grains, nuts and beans, red meat and the variety "
        + "of plants and foods). Parts your log can't tell are left out and the others count more – missing data never "
        + "counts as 0. Today gets a score once a third of your target is logged; the plan parts count when the day is over."

    /// Under the sheet.
    public static let footer = "Built on published nutrition research (HEI-2020, AHEI-2010, ISSN, ACSM, WHO, EFSA, FAO); how the parts are weighed is Nina's own choice. Only what you log in Nina counts. Not a medical instrument."

    // MARK: Insights

    /// "This week", "Last week".
    public static func weekTitle(isCurrent: Bool) -> String {
        isCurrent ? "This week" : "Last week"
    }

    /// "72 · Good"; nil without a week's score.
    public static func weekValue(_ week: NutritionWeek) -> String? {
        guard let value = week.rounded, let band = week.band else { return nil }
        return "\(value) · \(title(band))"
    }

    /// "5 of 7 days scored", "1 of 3 days scored".
    public static func scoredDays(_ week: NutritionWeek) -> String {
        "\(week.scoredDays) of \(week.days) " + (week.days == 1 ? "day scored" : "days scored")
    }

    /// While no week has a score yet.
    public static let noWeekYet = "No week scored yet"

    /// "A week's score needs 4 scored days – 2 so far."
    public static func weekNeeds(_ week: NutritionWeek) -> String {
        let count = week.scoredDays == 1 ? "1 so far" : "\(week.scoredDays) so far"
        return "A week's score needs \(NutritionWeek.minimumDays) scored days – \(count)."
    }

    /// Insights' card before any day has a score.
    public static let trendEmpty = "Log a few full days and your score shows up here – a week's score needs 4 scored days."

    /// The chart's VoiceOver label.
    public static let chartLabel = "Nutrition score by week"

    /// "Week of 3 Nov: 72", "Week of 10 Nov: not scored".
    public static func chartValue(_ label: String, _ week: NutritionWeek) -> String {
        "Week of \(label): " + (week.rounded.map(String.init) ?? "not scored")
    }

    // MARK: Settings

    /// The switch (all devices: `SyncedSettings.nutritionScore`).
    public static let settingTitle = "Show nutrition score"

    /// Under it.
    public static let settingFooter = "A score from 0 to 100 for each day, on Your day and in Insights: how the day fits your plan and what the food brought. Off hides it on all your devices, and Nina stops passing it on to Hera and Thalia."

    // MARK: Helpers

    /// "less than half … is logged" → "Less than half … is logged." (a part's "rest day" → "Rest day.")
    public static func sentence(_ text: String) -> String {
        guard let first = text.first else { return text }
        let capitalised = first.uppercased() + text.dropFirst()
        return capitalised.hasSuffix(".") ? capitalised : capitalised + "."
    }
}
