import Foundation
import BinisoftKit
import NinaCore

// Ask Nina's tools for Nina's own analyses (NinaCore `AIAssistant+Insights`): get_markers,
// get_patterns, get_day_summary and (round 10, `AIAssistant+Score`) get_nutrition_score. They answer with the same numbers Insights and the "Your day"
// card show – worked out by NutrientMarkers, NutritionPatterns and DaySummary – so the assistant
// builds on them instead of adding things up again.
//
// Apple Health: the markers' protein per kg and a day's "this week means …" can use Health's
// weigh-ins. Those go in only while "Share Apple Health values" is on; otherwise the tools work
// with what is typed in Nina.

extension NinaToolbox {
    /// The four analysis tools, in their fixed order (after search_foods, before propose_changes).
    static func insights(app: AppModel, ask: AskNina) -> [any AITool] {
        [
            AIFunctionTool(name: AIAssistant.Tool.getMarkers.rawValue, description: AIAssistant.description(of: .getMarkers),
                           inputSchema: AIAssistant.schema(of: .getMarkers)) { call in
                await markers(call.input, app: app, ask: ask)
            },
            AIFunctionTool(name: AIAssistant.Tool.getPatterns.rawValue, description: AIAssistant.description(of: .getPatterns),
                           inputSchema: AIAssistant.schema(of: .getPatterns)) { _ in
                await patterns(app: app)
            },
            AIFunctionTool(name: AIAssistant.Tool.getDaySummary.rawValue, description: AIAssistant.description(of: .getDaySummary),
                           inputSchema: AIAssistant.schema(of: .getDaySummary)) { call in
                await daySummary(call.input, app: app, ask: ask)
            },
            AIFunctionTool(name: AIAssistant.Tool.getNutritionScore.rawValue,
                           description: AIAssistant.description(of: .getNutritionScore),
                           inputSchema: AIAssistant.schema(of: .getNutritionScore)) { call in
                await nutritionScore(call.input, app: app)
            },
        ]
    }

    @MainActor
    static func markers(_ input: AIJSON, app: AppModel, ask: AskNina) async -> AIToolResult {
        let insights = await NutritionInsights.load(app: app, includeHealth: ask.sharesHealth)
        return .json(AIAssistant.markers(insights.markers, window: AIAssistant.markerWindow(input), through: insights.through,
                                         current: app.today))
    }

    @MainActor
    static func patterns(app: AppModel) async -> AIToolResult {
        // Patterns rest on the diary alone (no Health values), so Insights' shared read does.
        let insights = await NutritionInsights.load(app: app)
        return .json(AIAssistant.patterns(insights.patterns, through: insights.through))
    }

    @MainActor
    static func daySummary(_ input: AIJSON, app: AppModel, ask: AskNina) async -> AIToolResult {
        let calendar = app.store.calendar
        switch AIAssistant.summaryDay(input, today: app.today, calendar: calendar) {
        case .failure(let problem):
            return .error(problem.message)
        case .success(let day):
            let summary = await DaySummaryData.summary(app: app, day: day, includeHealth: ask.sharesHealth)
            return .json(AIAssistant.daySummary(summary, today: app.today, calendar: calendar))
        }
    }

    /// One day's nutrition score as the score's sheet shows it, with its week. Nina's own data
    /// only (never Apple Health), so no Health switch; with the score switched off, a note.
    @MainActor
    static func nutritionScore(_ input: AIJSON, app: AppModel) async -> AIToolResult {
        let calendar = app.store.calendar
        switch AIAssistant.summaryDay(input, today: app.today, calendar: calendar) {
        case .failure(let problem):
            return .error(problem.message)
        case .success(let day):
            guard NutritionScoreData.isOn(app) else { return .json(AIAssistant.nutritionScoreOff(day: day)) }
            let read = await NutritionScoreData.dayAndWeek(app, day: day)
            return .json(AIAssistant.nutritionScore(read.score, day: day, today: app.today, week: read.week, calendar: calendar))
        }
    }
}
