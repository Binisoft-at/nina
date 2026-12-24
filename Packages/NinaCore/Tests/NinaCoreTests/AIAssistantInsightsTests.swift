import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

// Ask Nina's tools for Nina's own analyses: get_markers, get_patterns, get_day_summary – their
// input checks, their answers, their chips – and the questions the app prepares ("Ask Nina about
// this day", "Explain with Nina"). Made-up days around Thursday, 2030-03-14 (AITestData.today).

private let insightCalendar = AITestData.calendar
private let insightToday = AITestData.today

/// A logged day `offset` days before today with these nutrients (energy 2,000 unless given), all of
/// the energy from foods that list them.
private func insightDay(_ offset: Int, _ values: [Nutrient: Double], water: Double = 0, goal: Double = 2000) -> NutritionDay {
    var all = values
    if all[.energy] == nil { all[.energy] = 2000 }
    let energy = all[.energy] ?? 0
    var known: [Nutrient: Double] = [:]
    for nutrient in all.keys where nutrient != .energy { known[nutrient] = energy }
    return NutritionDay(day: insightToday.adding(days: -offset, calendar: insightCalendar), eaten: NutrientValues(all),
                        knownEnergy: known, eatenCount: 4, water: water,
                        targets: DailyTargets(energy: goal, protein: 120, carbs: 230, fat: 70, fiber: 30))
}

private func insightJSON(_ text: String) -> AIJSON { AITestData.json(text) }

@Suite("Ask Nina: markers, patterns and day summaries")
struct AIAssistantInsightsTests {
    let calendar = insightCalendar
    let today = insightToday

    // MARK: Input

    @Test func theNewToolsCheckTheirInput() {
        let markers = AIAssistant.schema(of: .getMarkers)
        #expect(AISchemaCheck.problems(in: .emptyObject, schema: markers).isEmpty)
        #expect(AISchemaCheck.problems(in: insightJSON(#"{"days":28}"#), schema: markers).isEmpty)
        #expect(AISchemaCheck.problems(in: insightJSON(#"{"days":14}"#), schema: markers) == ["input.days: must be one of 7, 28"])
        #expect(!AISchemaCheck.problems(in: insightJSON(#"{"days":"7"}"#), schema: markers).isEmpty)
        #expect(!AISchemaCheck.problems(in: insightJSON(#"{"weeks":4}"#), schema: markers).isEmpty)

        let patterns = AIAssistant.schema(of: .getPatterns)
        #expect(AISchemaCheck.problems(in: .emptyObject, schema: patterns).isEmpty)

        let summary = AIAssistant.schema(of: .getDaySummary)
        #expect(AISchemaCheck.problems(in: insightJSON(#"{"day":"2030-03-13"}"#), schema: summary).isEmpty)
        #expect(AISchemaCheck.problems(in: .emptyObject, schema: summary) == ["input.day: missing"])
    }

    @Test func theMarkerWindow() {
        #expect(AIAssistant.markerWindow(.emptyObject) == .week)
        #expect(AIAssistant.markerWindow(insightJSON(#"{"days":7}"#)) == .week)
        #expect(AIAssistant.markerWindow(insightJSON(#"{"days":28}"#)) == .month)
        #expect(AIAssistant.markerWindows == [7, 28])
    }

    @Test func theSummaryDay() throws {
        func day(_ text: String) -> Result<DayKey, AIAssistant.InputProblem> {
            AIAssistant.summaryDay(insightJSON(#"{"day":"\#(text)"}"#), today: today, calendar: calendar)
        }
        #expect(try day("today").get() == today)
        #expect(try day("yesterday").get() == DayKey(year: 2030, month: 3, day: 13))
        #expect(try day("2030-01-01").get() == DayKey(year: 2030, month: 1, day: 1))
        // Never a day ahead, never more than 90 days back, never a day that doesn't exist.
        #expect(throws: AIAssistant.InputProblem.self) { try day("tomorrow").get() }
        #expect(throws: AIAssistant.InputProblem.self) { try day("2029-12-01").get() }
        #expect(throws: AIAssistant.InputProblem.self) { try day("2030-02-30").get() }
        if case .failure(let problem) = day("2030-03-20") {
            #expect(problem.message.contains("hasn't started yet"))
        } else {
            Issue.record("a day ahead must fail")
        }
    }

    // MARK: get_markers

    @Test func markersAnswerWithTheirWindowAndReference() throws {
        // Seven days of 15 g fiber and 120 g protein; nothing about vitamin D.
        let days = (0...7).map { insightDay($0, [.fiber: 15, .protein: 120, .sodium: 2400]) }
        let through = today.adding(days: -1, calendar: calendar)
        let markers = NutrientMarkers.markers(days, through: through, current: today,
                                              person: NutrientMarkers.Person(sex: .male, age: 40, weightKg: 80, proteinTarget: 140),
                                              calendar: calendar)
        let week = AIAssistant.markers(markers, window: .week, through: through, current: today)
        #expect(week["window"] == "last 7 days")
        #expect(week["through"] == "2030-03-13")
        #expect(week["today"] == "2030-03-14")
        #expect(week["about"]?.stringValue?.contains("not blood values") == true)
        let list = try #require(week["markers"]?.arrayValue)
        let fiber = try #require(list.first { $0["id"] == "fiber" })
        #expect(fiber["status"] == "low")
        #expect(fiber["per_day"] == "15 g")
        #expect(fiber["reference"] == "at least 25 g")
        #expect(fiber["days"] == .number(7))
        #expect(fiber["coverage_percent"] == .number(100))
        #expect(fiber["today_so_far"] == "15 g")
        let salt = try #require(list.first { $0["id"] == "salt" })
        #expect(salt["status"] == "high")
        #expect(salt["per_day"] == "6 g")
        #expect(salt["today_status"] == "high")
        let protein = try #require(list.first { $0["id"] == "protein" })
        #expect(protein["plan_target_g"] == .number(140))
        #expect(protein["g_per_kg"] == .number(1.5))
        // Without data: only named.
        #expect(!list.contains { $0["id"] == "vitaminD" })
        let thin = try #require(week["not_enough_data"]?.arrayValue)
        #expect(thin.contains("Vitamin D"))

        // 28 days: the month's averages (the same 7 logged days), and no "today" without a current day.
        let month = AIAssistant.markers(markers, window: .month, through: through)
        #expect(month["window"] == "last 28 days")
        #expect(month["today"] == nil)
        let monthFiber = try #require(month["markers"]?.arrayValue?.first { $0["id"] == "fiber" })
        #expect(monthFiber["days"] == .number(7))
        #expect(monthFiber["today_so_far"] == nil)
        // Stable bytes: the same markers give the same answer.
        #expect(week.jsonString == AIAssistant.markers(markers, window: .week, through: through, current: today).jsonString)
    }

    // MARK: get_patterns

    @Test func patternsSayWhenThereIsTooLittle() {
        let thin = AIAssistant.patterns(NutritionPatterns.Result(countedDays: 9), through: today)
        #expect(thin["counted_days"] == .number(9))
        #expect(thin["note"]?.stringValue?.contains("at least 14") == true)
        #expect(thin["good"] == nil)

        let quiet = AIAssistant.patterns(NutritionPatterns.Result(countedDays: 30), through: today)
        #expect(quiet["note"]?.stringValue?.hasPrefix("Nothing stands out") == true)
    }

    @Test func patternsCarryTheirNumbers() throws {
        let weekend = NutritionPatterns.Pattern(
            id: "weekendEnergy", kind: .weekendEnergy, isPositive: false, title: "Weekends run higher",
            finding: "On weekends you eat 500 kcal more than on weekdays (8 weekends).", suggestion: "Plan the weekend.",
            strength: 0.8, evidenceDays: [DayKey(year: 2030, month: 3, day: 10), DayKey(year: 2030, month: 3, day: 9)],
            figures: [NutritionPatterns.Figure(label: "Weekends", value: 2500, text: "2,500 kcal", detail: "16 days")],
            method: "Average kcal on weekends against weekdays.")
        let streak = NutritionPatterns.Pattern(id: "proteinStreak", kind: .proteinStreak, isPositive: true, title: "Protein streak",
                                               finding: "Protein reached 12 days in a row.", suggestion: "Keep it up.",
                                               strength: 0.5, evidenceDays: [today])
        let answer = AIAssistant.patterns(NutritionPatterns.Result(positive: [streak], negative: [weekend], countedDays: 40),
                                          through: today)
        let worth = try #require(answer["worth_a_look"]?.arrayValue?.first)
        #expect(worth["id"] == "weekendEnergy")
        #expect(worth["how_clear"] == "strong")
        #expect(worth["days"] == .number(2))
        #expect(worth["from"] == "2030-03-09")
        #expect(worth["to"] == "2030-03-10")
        #expect(worth["numbers"]?[0]?["value"] == "2,500 kcal")
        #expect(worth["method"] != nil)
        let good = try #require(answer["good"]?.arrayValue?.first)
        #expect(good["how_clear"] == "clear")
        #expect(good["numbers"] == nil)
        #expect(AIAssistant.clearness(0.2) == "mild")
    }

    // MARK: get_day_summary

    @Test func aDaySummaryAnswers() throws {
        let week = (0...3).reversed().map { insightDay($0, [.protein: 125]) }
        let summary = DaySummary.summary(DaySummary.Input(day: week[3], week: week, checksDone: 1, checksDue: 2, plannedRate: -0.4),
                                         calendar: calendar)
        let answer = AIAssistant.daySummary(summary, today: today, calendar: calendar)
        #expect(answer["day"] == "2030-03-14")
        #expect(answer["weekday"] == "Thursday")
        #expect(answer["so_far"] != nil)
        #expect(answer["verdict"] == "on plan")
        #expect(answer["energy"]?["eaten_kcal"] == .number(2000))
        #expect(answer["energy"]?["difference_kcal"] == .number(0))
        #expect(answer["protein"]?["goal_g"] == .number(120))
        #expect(answer["daily_checks"]?["done"] == .number(1))
        #expect(answer["week_so_far"]?["plan_kg_per_week"] == .number(-0.4))
        #expect(answer["week_so_far"]?["text"]?.stringValue?.contains("on track") == true)
        #expect(answer["tip_for_next_day"]?.stringValue?.isEmpty == false)
        // A past day (or no "today") says nothing about the day still running.
        #expect(AIAssistant.daySummary(summary, today: nil, calendar: calendar)["so_far"] == nil)
    }

    // MARK: The chat

    @Test func chipsForTheNewTools() {
        func chip(_ name: String, _ input: String) -> String {
            AIAssistant.activity(name: name, input: insightJSON(input), today: today, calendar: calendar)
        }
        #expect(chip("get_markers", "{}") == "Checked nutrient markers")
        #expect(chip("get_markers", #"{"days":28}"#) == "Checked 4-week markers")
        #expect(chip("get_patterns", "{}") == "Looked at patterns")
        #expect(chip("get_day_summary", #"{"day":"today"}"#) == "Summed up today")
        #expect(chip("get_day_summary", #"{"day":"2030-03-10"}"#) == "Summed up Sun 10 Mar")
        #expect(AIAssistant.activity(name: "get_day_summary", input: insightJSON(#"{"day":"today"}"#)) == "Summed up a day")
        #expect(AIAssistant.activitySymbol(name: "get_markers") == "gauge.with.dots.needle.67percent")
        #expect(AIAssistant.activitySymbol(name: "get_patterns") == "repeat")
        #expect(AIAssistant.activitySymbol(name: "get_day_summary") == "moon.stars")
    }

    @Test func theSystemPromptNamesTheAnalyses() {
        let text = AIAssistant.system.joined(separator: "\n")
        #expect(text.contains("get_markers"))
        #expect(text.contains("get_patterns"))
        #expect(text.contains("get_day_summary"))
        #expect(text.contains("not blood values"))
        // Still nothing that changes with the day.
        #expect(!text.contains("2030"))
        #expect(AIAssistant.description(of: .getMarkers).hasPrefix("Call this"))
    }

    @Test func preparedQuestions() {
        #expect(AIAssistant.dayQuestion(today, today: today, calendar: calendar)
            == "How did today (2030-03-14) go? Is it on plan, what does it mean for my plan and my health, "
            + "and what's one thing to do tomorrow?")
        #expect(AIAssistant.dayQuestion(DayKey(year: 2030, month: 3, day: 13), today: today, calendar: calendar)
            .hasPrefix("How did yesterday (2030-03-13) go?"))
        #expect(AIAssistant.dayQuestion(DayKey(year: 2030, month: 3, day: 10), today: today, calendar: calendar)
            .hasPrefix("How did Sunday, 10 March (2030-03-10) go?"))
        let pattern = NutritionPatterns.Pattern(id: "lateEating", kind: .lateEating, isPositive: false, title: "Late evenings",
                                                finding: "On 9 days you ate 600 kcal after 21:00.", suggestion: "",
                                                strength: 0.5, evidenceDays: [])
        let question = AIAssistant.patternQuestion(pattern)
        #expect(question.contains("\u{201C}Late evenings\u{201D}"))
        #expect(question.contains("On 9 days you ate 600 kcal after 21:00."))
        #expect(AIAssistant.patternsQuestion.contains("last 8 weeks"))
    }

    @Test func notesThatGoWithExplainWithNina() {
        let weekend = NutritionPatterns.Pattern(
            id: "weekendEnergy", kind: .weekendEnergy, isPositive: false, title: "Weekends run higher",
            finding: "On weekends you eat 500 kcal more.", suggestion: "Plan the weekend.", strength: 0.8,
            evidenceDays: [DayKey(year: 2030, month: 3, day: 9), DayKey(year: 2030, month: 3, day: 10)],
            figures: [NutritionPatterns.Figure(label: "Weekends", value: 2500, text: "2,500 kcal", detail: "16 days")],
            method: "Average kcal on weekends against weekdays.")
        let streak = NutritionPatterns.Pattern(id: "proteinStreak", kind: .proteinStreak, isPositive: true, title: "Protein streak",
                                               finding: "Protein reached 12 days in a row.", suggestion: "Keep it up.",
                                               strength: 0.5, evidenceDays: [today])
        let all = AIAssistant.patternsNote(NutritionPatterns.Result(positive: [streak], negative: [weekend], countedDays: 40))
        #expect(all == """
            The person tapped Explain with Nina on Insights → Patterns (last 8 weeks, 40 days counted). Nina shows:
            - Good – Protein streak: Protein reached 12 days in a row. Keep it up.
            - Worth a look – Weekends run higher: On weekends you eat 500 kcal more. Plan the weekend.
            """)
        let one = AIAssistant.patternNote(weekend)
        #expect(one.hasPrefix("The person tapped Explain with Nina on one of Nina's patterns (worth a look, strong, 2 days): "
            + "Weekends run higher: On weekends you eat 500 kcal more. Plan the weekend."))
        #expect(one.contains("\n- Weekends: 2,500 kcal (16 days)\n"))
        #expect(one.hasSuffix("How Nina works it out: Average kcal on weekends against weekdays."))
        // It goes as an app note, which the chat never shows.
        let message = AIMessage.user([AIBlock.text(AIAssistant.note(one)), AIBlock.text("Explain it")])
        #expect(AIAssistant.question(in: message) == "Explain it")
    }
}
