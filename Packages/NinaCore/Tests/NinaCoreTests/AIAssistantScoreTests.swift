import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

// Ask Nina's get_nutrition_score (round 10): Nina's own numbers with every part, the parts left
// out, never a number for a day without a score, a note when the score is switched off – and the
// quick log's and photo log's byte-stable prompts don't know the tool.

@Suite("Ask Nina: nutrition score")
struct AIAssistantScoreTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    @Test func theToolIsInTheListAndThePrompt() {
        #expect(AIAssistant.Tool(rawValue: "get_nutrition_score") == .getNutritionScore)
        #expect(AIAssistant.description(of: .getNutritionScore).hasPrefix("Call this"))
        #expect(AIAssistant.description(of: .getNutritionScore).contains("don't work out a score of your own"))
        // The same input as get_day_summary: one day.
        #expect(AIAssistant.schema(of: .getNutritionScore) == AIAssistant.schema(of: .getDaySummary))
        #expect(AIAssistant.system.joined(separator: "\n").contains("get_nutrition_score"))
        #expect(AIAssistant.activitySymbol(name: "get_nutrition_score") == "gauge.with.needle")
        func chip(_ input: String) -> String {
            AIAssistant.activity(name: "get_nutrition_score", input: AITestData.json(input), today: today, calendar: calendar)
        }
        #expect(chip(#"{"day":"today"}"#) == "Checked today's nutrition score")
        #expect(chip(#"{"day":"2030-03-10"}"#) == "Checked the score of Sun 10 Mar")
        #expect(AIAssistant.activity(name: "get_nutrition_score", input: AITestData.json("{}")) == "Checked a nutrition score")
    }

    @Test func quickLogAndPhotoLogPromptsDontChange() {
        // Their system prompts carry only the proposal schema, never the chat's tool list.
        let quick = AIQuickLog.system.joined(separator: "\n")
        #expect(!quick.contains("get_nutrition_score"))
        #expect(!AIAssistant.proposalSchema.jsonString.contains("nutrition_score"))
    }

    @Test func aFinalDayWithEveryPart() {
        let score = NutritionScoreEngine.score(scoreDay(fibre: 12, alcohol: 20))
        let day = today.adding(days: -1, calendar: calendar)
        let week = NutritionWeek(value: 71.6, scoredDays: 5, days: 7)
        let answer = AIAssistant.nutritionScore(score, day: day, today: today, week: week, calendar: calendar)
        #expect(answer["day"] == .string("2030-03-13"))
        #expect(answer["weekday"] == .string("Wednesday"))
        #expect(answer["state"] == .string("final"))
        #expect(answer["score"] == .number(Double(score.rounded ?? -1)))
        #expect(answer["band"]?.stringValue == NutritionScoreCopy.title(score.band ?? .good).lowercased())
        let parts = answer["parts"]?.arrayValue ?? []
        #expect(parts.count == score.parts.count)
        let fibre = parts.first { $0["id"] == .string("fibre") }
        #expect(fibre?["name"] == .string("Fiber"))
        #expect(fibre?["group"] == .string("Food quality"))
        #expect(fibre?["measured"] == .string("12 g"))
        #expect(fibre?["tip"]?.stringValue?.isEmpty == false)
        #expect(answer["not_judged"]?[0]?["id"] == .string("trainingFuel"))
        #expect(answer["not_judged"]?[0]?["why"] == .string("rest day"))
        #expect(answer["alcohol"]?["grams"] == .number(20))
        #expect(answer["alcohol"]?["points_off"] == .number(6))
        #expect(answer["most_room"]?.stringValue?.hasPrefix("Fiber: ") == true)
        #expect(answer["left_today"] == nil)
        #expect(answer["week"]?["mean"] == .number(72))
        #expect(answer["week"]?["scored_days"] == .number(5))
        #expect(answer["about"]?.stringValue?.contains("not a medical instrument") == true)
        // Stable: the same day gives the same bytes.
        #expect(answer.jsonString == AIAssistant.nutritionScore(score, day: day, today: today, week: week, calendar: calendar).jsonString)
    }

    @Test func aDayWithoutAScoreHasNoNumber() {
        let little = NutritionScoreEngine.score(scoreDay(energy: 700))
        let answer = AIAssistant.nutritionScore(little, day: today.adding(days: -2, calendar: calendar), today: today,
                                                week: NutritionWeek(value: nil, scoredDays: 2, days: 3), calendar: calendar)
        #expect(answer["state"] == .string("not scored"))
        #expect(answer["score"] == nil && answer["band"] == nil && answer["parts"] == nil)
        #expect(answer["why_no_score"] == .string("less than half of the day's target is logged"))
        #expect(answer["note"] == nil) // "Add what's missing?" is a button, not a fact
        #expect(answer["week"]?["mean"] == nil)
        #expect(answer["week"]?["note"] == .string("A week's score needs 4 scored days – 2 so far."))
        // A value the arithmetic left on a not-scored day never reaches the assistant.
        let stray = NutritionScore(state: .notScored(.fewFacts), value: 55)
        #expect(AIAssistant.nutritionScore(stray, day: today, today: today, week: nil, calendar: calendar)["score"] == nil)
    }

    @Test func todaySoFarSaysWhatIsLeft() {
        let soFar = NutritionScoreEngine.score(scoreDay(.running, energy: 900, protein: 60))
        let answer = AIAssistant.nutritionScore(soFar, day: today, today: today, week: nil, calendar: calendar)
        #expect(answer["state"]?.stringValue?.hasPrefix("so far") == true)
        #expect(answer["score"] != nil)
        #expect(answer["left_today"]?.stringValue?.hasPrefix("1,100 kcal and 90 g protein left") == true)
        #expect(answer["note"] == .string("The plan parts count once the day is over."))
        #expect(answer["not_judged"]?.arrayValue?.contains { $0["why"] == .string("counts once the day is over") } == true)
        #expect(answer["week"] == nil)
    }

    @Test func switchedOffSaysSo() {
        let off = AIAssistant.nutritionScoreOff(day: today)
        #expect(off["day"] == .string("2030-03-14"))
        #expect(off["note"]?.stringValue?.contains("turned the nutrition score off") == true)
        #expect(off["score"] == nil)
    }
}
