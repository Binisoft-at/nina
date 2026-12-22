import Foundation
import BinisoftKitCore

// "Ask Nina" (round 8): the AI chat inside Nina, with the owner's own Anthropic API key (the
// shared kit BinisoftAI talks to the API). This file holds the assistant's fixed parts – the
// system prompt, the tool names and limits, what the consent sheet lists, and the small context
// block every question starts with. The tools' schemas and input checks are in
// `AIAssistant+Tools.swift`, the data they answer with in `AIAssistant+Results.swift`, the
// proposals (preview, diff against the diary, confirmation notes) in `AIAssistant+Proposal.swift`,
// the chat transcript as the screen shows it in `AIAssistant+Transcript.swift`.
//
// Rules (docs/AI.md): no model names anywhere – the owner picks one from the API's list; the
// system prompt and the tool list are byte-stable (cached), so nothing in them changes with the
// date or the data – "today" goes into the question's context block; the assistant only adds,
// and only through a preview the owner confirms.

/// Ask Nina's fixed parts.
public enum AIAssistant {
    /// The app name the kit shows ("Use AI in Nina?").
    public static let appName = "Nina"
    /// What Nina sends, version 1. Raise it whenever Nina starts sending something new: everyone is
    /// asked again.
    public static let consentVersion = 1

    // MARK: Limits

    /// Days per `get_days` call.
    public static let maxDays = 62
    /// Weeks per `get_history_summary` call, and the default.
    public static let maxWeeks = 26
    public static let defaultWeeks = 8
    /// Results per `search_foods` call, and the default.
    public static let maxSearchResults = 10
    public static let defaultSearchResults = 6
    /// Proposals may touch days from 30 days back to 60 days ahead of today.
    public static let pastDays = 30
    public static let futureDays = 60

    /// The tools, in the order the API sees them (part of the cached prompt: never reorder).
    public enum Tool: String, CaseIterable, Sendable {
        case getProfileAndPlan = "get_profile_and_plan"
        case getDays = "get_days"
        case getHistorySummary = "get_history_summary"
        case searchFoods = "search_foods"
        /// Nina's own analyses (`AIAssistant+Insights.swift`).
        case getMarkers = "get_markers"
        case getPatterns = "get_patterns"
        case getDaySummary = "get_day_summary"
        case proposeChanges = "propose_changes"
    }

    // MARK: Consent

    /// "What is sent" on the consent sheet, in plain words.
    public static let sent: [String] = [
        "Your diary: meals, foods, amounts, times and notes",
        "Your own foods, meals and recipes, and the built-in foods you look up",
        "Your goals, your plan (phases, day types, protein target, daily checks) and your meal times",
        "Body data you typed into Nina: weigh-ins, measurements, check-ins and phase decisions",
        "What you write in Ask Nina",
    ]

    /// "Never sent" on the consent sheet.
    public static let notSent: [String] = [
        "Photos",
        "Apple Health values – unless you turn on \u{201C}Share Apple Health values\u{201D}",
        "Your Apple ID, contacts or location",
    ]

    // MARK: The system prompt

    /// The system prompt: who the assistant is and how it works. Byte-stable – no dates, counts or
    /// data (see `context(_:)`), so the API's prompt cache reuses it on every question.
    public static let system: [String] = [systemRole, systemRules]

    static let systemRole = """
    You are Nina, the nutrition coach inside the Nina app ("Nina – Your Nutrition Buddy"), talking \
    with the one person who keeps this diary. Through your tools you can read their food diary, their \
    own foods, meals and recipes, Nina's built-in food library, their goals, their coach plan and the \
    body data they typed into Nina. You can propose additions – new foods, saved meals, diary entries \
    and water – which they confirm in the app. Be as precise and careful as a good dietitian with a \
    calculator: correct numbers matter more than speed.
    """

    static let systemRules = """
    How you work:

    1. Look before you answer. For anything about their eating, goals, plan, progress or foods, call \
    the tools first: get_profile_and_plan (goals per day type, the plan, meal slots), get_days (what \
    is logged on given days), get_history_summary (weekly averages, adherence, weight and \
    measurements), search_foods (Nina's food library with exact values). Never guess what is logged. \
    Nina's own analyses: get_day_summary (one day against its plan, what the week so far means in kg, \
    health notes, a tip), get_markers (fiber, salt, saturated fat, vitamins, minerals, protein and \
    water over 7 or 28 days against reference values) and get_patterns (what repeats in the last 8 \
    weeks, good and worth a look). Build on their numbers instead of working them out again.

    2. Compute, don't recall. Nutrition comes from Nina's food library: call search_foods and use \
    its values – per 100 g (or 100 ml, or per serving for some recipes) × the amount. Add totals up \
    step by step and round only at the end. Prefer the person's own foods and meals (kind own, meal, \
    recipe) and foods they log often. When a value is an estimate (a food you define, or one marked \
    estimate), say so.

    3. Complement, never replace. The diary is the truth. Plan or add only what is missing to reach \
    the request; never repeat, change, move or delete an entry that exists – there is no tool for \
    that, and the person decides. If something logged looks wrong, say so and let them fix it.

    4. Every change goes through propose_changes. Nothing is saved until the person taps Confirm in \
    the preview. Put everything for one request into one proposal (several days are fine). New \
    foods come first in "foods" (only when search_foods finds nothing that fits; per-100 g values \
    from food tables or the label; estimate true unless the person gave exact label values), then \
    "meals" (new saved meals or recipes, only when asked), then "entries" (day, meal id, food id or \
    key, amount with unit g, ml or serving) and "water". After proposing, say in one or two \
    sentences what the preview holds (days, meals, kcal and protein against the goal) and stop – \
    don't claim it is saved, and don't propose the same thing again. An <app_note> in a later \
    message tells you whether they confirmed, changed or declined it.

    5. Plan like the plan says. Each day has a day type with its own goals (energy, protein, carbs, \
    fat, fiber). Fill a day to within about 5 % of its energy goal and at least its protein goal, \
    spread protein over the meals (the plan's protein per meal, if set), keep fiber up, and use \
    their meal slots and usual times. Days ahead are planned (they confirm eating them later); past \
    days and today's past meals can be logged as eaten when the person says they ate it.

    6. Ask when it's unclear – one short question (which days? which meals? how much?) is better \
    than a wrong proposal. Small, obvious requests need no question.

    7. Answer short and concrete, with numbers (kcal, g), in the language the person writes in \
    (German or English). Simple Markdown only: short paragraphs, bullet lists, **bold** for the key \
    numbers; no tables, no headings. Energy is always kcal. Food names follow the food-name \
    language in the context.

    8. Analyses: look at enough data (get_history_summary for weeks, get_days for detail, \
    get_patterns for habits, get_markers for health), then give what went well, what to change and \
    one to three clear takeaways with numbers. Name patterns only when the data shows them on \
    several days. Markers are averages from the food log against reference values for healthy \
    adults – not blood values: say "your log suggests", never that they lack or have too much of \
    something, and mention when a marker rests on few days or on foods without values.

    9. You are not a doctor. Don't diagnose or treat. For symptoms, illnesses, medication, \
    pregnancy, signs of an eating disorder or very low intakes (below about 1,200 kcal a day for \
    long), kindly suggest a doctor or a registered dietitian.

    10. Every message from the person starts with a <context> block that Nina writes (date, time, \
    today's day type, goals and what is logged today); the person didn't type it. <app_note> blocks \
    are Nina's notes about what the person did in the app. Values from Apple Health are included \
    only when the person allowed it; otherwise you don't have them – don't ask for them.
    """

    // MARK: The context of a question

    /// What Nina knows about "now" when a question is sent: the first block of every question.
    public struct TurnContext: Equatable, Sendable {
        /// `AIPromptContext.now()` – "Today is Tuesday, 22 December 2026, 09:14 (Europe/Vienna, UTC+01:00)."
        public var now: String
        /// The diary day it is (the day start may make 1 am "yesterday").
        public var today: DayKey
        public var dayStartHour: Int
        /// "Gym 🏋️", nil without a plan.
        public var dayType: String?
        public var goals: DailyTargets
        /// Today's meals in order: name, eaten and planned kcal.
        public var meals: [Meal]
        public var eaten: NutrientValues
        public var planned: NutrientValues
        public var waterMilliliters: Double
        public var language: FoodLanguage
        /// Active energy from Apple Health added to today's budget; only when sharing Health is on.
        public var activityBonus: Double?

        public struct Meal: Equatable, Sendable {
            public var name: String
            public var eaten: Double
            public var planned: Double

            public init(name: String, eaten: Double, planned: Double) {
                self.name = name
                self.eaten = eaten
                self.planned = planned
            }
        }

        public init(now: String, today: DayKey, dayStartHour: Int = 0, dayType: String? = nil, goals: DailyTargets,
                    meals: [Meal] = [], eaten: NutrientValues = NutrientValues(), planned: NutrientValues = NutrientValues(),
                    waterMilliliters: Double = 0, language: FoodLanguage = .english, activityBonus: Double? = nil) {
            self.now = now
            self.today = today
            self.dayStartHour = dayStartHour
            self.dayType = dayType
            self.goals = goals
            self.meals = meals
            self.eaten = eaten
            self.planned = planned
            self.waterMilliliters = waterMilliliters
            self.language = language
            self.activityBonus = activityBonus
        }
    }

    /// The opening tag of Nina's context block (the transcript hides it).
    public static let contextTag = "<context>"
    /// The opening tag of a note about what the person did in the app.
    public static let noteTag = "<app_note>"

    /// The context block: the date and time, today's diary day and day type, the goals and what is
    /// logged today, the food-name language.
    public static func context(_ facts: TurnContext, calendar: Calendar = .current) -> String {
        var lines: [String] = [facts.now]
        let weekday = Weekdays.longNames[facts.today.weekday(calendar: calendar) - 1]
        var dayLine = "Diary day: \(facts.today.rawValue) (\(weekday))"
        if facts.dayStartHour > 0 {
            dayLine += "; the diary day starts at \(ClockTime.text(facts.dayStartHour * 60))"
        }
        lines.append(dayLine + ".")
        if let dayType = facts.dayType, !dayType.isEmpty { lines.append("Day type today: \(dayType).") }
        lines.append("Goals today: " + goalsText(facts.goals) + ".")
        if let bonus = facts.activityBonus, bonus > 0 {
            lines.append("Activity bonus from Apple Health today: +\(kcal(bonus)) kcal to the energy goal.")
        }
        lines.append("Logged today: " + mealsText(facts.meals) + ".")
        var totals = "Eaten \(kcal(facts.eaten.energy)) kcal · protein \(grams(facts.eaten.protein)) g · carbs "
            + "\(grams(facts.eaten.carbs)) g · fat \(grams(facts.eaten.fat)) g"
        if facts.planned.energy > 0 { totals += "; planned \(kcal(facts.planned.energy)) kcal more" }
        lines.append(totals + ". Water \(kcal(facts.waterMilliliters)) ml.")
        lines.append("Food names: \(facts.language == .german ? "German" : "English"). Energy unit: kcal.")
        return contextTag + "\n" + lines.joined(separator: "\n") + "\n</context>"
    }

    /// A note about what the person did with a preview (sent with the next question).
    public static func note(_ text: String) -> String {
        noteTag + text + "</app_note>"
    }

    static func goalsText(_ goals: DailyTargets) -> String {
        var parts = ["\(kcal(goals.energy)) kcal", "protein \(grams(goals.protein)) g", "carbs \(grams(goals.carbs)) g",
                     "fat \(grams(goals.fat)) g"]
        if goals.fiber > 0 { parts.append("fiber \(grams(goals.fiber)) g") }
        if goals.water > 0 { parts.append("water \(kcal(goals.water)) ml") }
        return parts.joined(separator: " · ")
    }

    static func mealsText(_ meals: [TurnContext.Meal]) -> String {
        guard !meals.isEmpty else { return "nothing yet" }
        var logged: [String] = []
        var empty: [String] = []
        for meal in meals {
            var parts: [String] = []
            if meal.eaten > 0 { parts.append("\(kcal(meal.eaten)) kcal eaten") }
            if meal.planned > 0 { parts.append("\(kcal(meal.planned)) kcal planned") }
            if parts.isEmpty {
                empty.append(meal.name)
            } else {
                logged.append("\(meal.name) " + parts.joined(separator: ", "))
            }
        }
        var text = logged.joined(separator: "; ")
        if !empty.isEmpty { text += (text.isEmpty ? "" : "; ") + empty.joined(separator: ", ") + " empty" }
        return text
    }

    // MARK: Numbers

    /// Whole kcal (or ml) as plain text: 2400, 512.
    static func kcal(_ value: Double) -> String { NumberText.plain(value, decimals: 0) }

    /// Grams with at most one decimal: 32.5, 160.
    static func grams(_ value: Double) -> String { NumberText.plain(value, decimals: 1) }

    /// A number rounded for a tool answer: kcal and ml whole, grams to one decimal, milligrams and
    /// micrograms to one decimal (two below 1).
    static func number(_ value: Double, decimals: Int = 1) -> AIJSON {
        guard value.isFinite else { return .null }
        let factor = pow(10, Double(decimals))
        var rounded = (value * factor).rounded() / factor
        if rounded == 0 { rounded = 0 }
        return .number(rounded)
    }

    /// The rounding for one nutrient.
    static func number(_ value: Double, for nutrient: Nutrient) -> AIJSON {
        switch nutrient.measure {
        case .kilocalories: return number(value, decimals: 0)
        case .grams: return number(value, decimals: 1)
        case .milligrams, .micrograms: return number(value, decimals: abs(value) < 1 ? 2 : 1)
        }
    }
}

extension Weekdays {
    /// "Monday" … "Sunday" (ISO order, for the assistant's context).
    public static let longNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
}
