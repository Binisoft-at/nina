import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

/// Round 10: quick log for a spoken check-in – the "spoken, may be misheard" note, candidates for
/// every spoken line, larger limits so a whole day fits, a four-meal demo answer, and the same
/// byte-stable system prompt. Foods and numbers are made up.
@Suite("Nina quick log for check-ins")
struct AIQuickLogCallTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    // MARK: The spoken note

    @Test func aCheckInSaysItIsSpokenAndMayBeMisheard() {
        let spoken = LogEntryPoint.call(day: today).spoken(today: today, calendar: calendar)
        #expect(spoken.hasPrefix("a spoken check-in with Nina about today. "))
        #expect(spoken.contains("speech recognition and may be misheard"))
        #expect(spoken.contains("log each part to the meal or day it names"))
        let yesterday = LogEntryPoint.call(day: today.adding(days: -1, calendar: calendar)).spoken(today: today, calendar: calendar)
        #expect(yesterday.hasPrefix("a spoken check-in with Nina about yesterday. "))
    }

    @Test func aCheckInIsAboutTodayOrADayBefore() {
        let none: (DayKey) -> (logged: Set<String>, planned: Set<String>) = { _ in ([], []) }
        let base = LogTarget.base(.call(day: today), today: today, nowMinutes: 20 * 60 + 30, meals: MealSlot.defaults,
                                  dayMeals: none, calendar: calendar)
        #expect(base.day == today)
        #expect(base.daySource == .call)
        // Never a day ahead.
        let ahead = LogTarget.base(.call(day: today.adding(days: 3, calendar: calendar)), today: today, nowMinutes: 600,
                                   meals: MealSlot.defaults, dayMeals: none, calendar: calendar)
        #expect(ahead.day == today)
        let before = LogTarget.base(.call(day: today.adding(days: -1, calendar: calendar)), today: today, nowMinutes: 600,
                                    meals: MealSlot.defaults, dayMeals: none, calendar: calendar)
        #expect(before.day == today.adding(days: -1, calendar: calendar))
    }

    // MARK: Spoken lines and their candidates

    @Test func aFourMealTranscriptBecomesOneLinePerFood() {
        let english = AIQuickLog.spokenLines(AIQuickLog.demoTranscript(.english), today: today, meals: MealSlot.defaults,
                                             calendar: calendar)
        #expect(english == ["two eggs", "a toast", "a schnitzel with potato salad", "a pizza margherita", "an apple"])
        let german = AIQuickLog.spokenLines(AIQuickLog.demoTranscript(.german), today: today, meals: MealSlot.defaults,
                                            calendar: calendar)
        #expect(german == ["zwei Eier", "ein Toast", "ein Schnitzel mit Erdäpfelsalat", "eine Pizza Margherita", "einen Apfel"])
        // Speech often comes without commas.
        let runOn = AIQuickLog.spokenLines("for breakfast I had two eggs and toast and for lunch a schnitzel then dinner a pizza",
                                           today: today, meals: MealSlot.defaults, calendar: calendar)
        #expect(runOn == ["two eggs and toast", "a schnitzel", "a pizza"])
        // Decimals and times don't end a sentence; filler alone is no line.
        let odd = AIQuickLog.spokenLines("um, 1.5 l water. At 20:30 a soup. That's all.", today: today, meals: MealSlot.defaults,
                                         calendar: calendar)
        #expect(odd.contains("1.5 l water"))
        #expect(!odd.contains { $0.lowercased().contains("that") })
        #expect(AIQuickLog.spokenLines("", today: today, meals: MealSlot.defaults, calendar: calendar).isEmpty)
    }

    @Test func aLongTranscriptIsCapped() {
        let transcript = (1...30).map { "food number \($0)" }.joined(separator: ", ")
        let lines = AIQuickLog.spokenLines(transcript, today: today, meals: MealSlot.defaults, calendar: calendar)
        #expect(lines.count == AIQuickLog.maxSpokenLines)
        #expect(lines.last?.hasSuffix("food number 30") == true)
    }

    @Test func everyLineGetsCandidates() {
        let lines = AIQuickLog.spokenLines(AIQuickLog.demoTranscript(.english), today: today, meals: MealSlot.defaults,
                                           calendar: calendar)
        let budget = AIQuickLog.candidateBudget(lines: lines.count, limits: .call)
        #expect(budget.count == lines.count)
        #expect(budget.allSatisfy { $0 >= 2 })
        #expect(budget.reduce(0, +) <= AIQuickLog.Limits.call.candidateTotal)
        // Sixteen lines still all get some; typed text too (round 9 gave the first lines all 24).
        #expect(AIQuickLog.candidateBudget(lines: 16, limits: .call).allSatisfy { $0 >= 2 })
        #expect(AIQuickLog.candidateBudget(lines: 5, limits: .typed) == [4, 4, 4, 4, 4])
        #expect(AIQuickLog.candidateBudget(lines: 40, limits: .call).allSatisfy { $0 == 2 })
        #expect(AIQuickLog.candidateBudget(lines: 0, limits: .call).isEmpty)
        // The request carries a block for every spoken line and the note.
        let candidate = AIAssistant.candidateJSON([AIAssistant.FoodMatch(record: AITestData.skyr, kind: .builtIn)], language: .english)
        let facts = AIQuickLog.Facts(now: "Today is Thursday, 14 March 2030, 20:31 (Europe/Vienna, UTC+01:00).", today: today,
                                     targetLine: "2030-03-14 (Thursday, today) · meal dinner (Dinner, usual 18:30) · eaten.",
                                     cameFrom: LogEntryPoint.call(day: today).spoken(today: today, calendar: calendar),
                                     meals: MealSlot.defaults, language: .english,
                                     candidates: lines.map { AIQuickLog.CandidateSet(line: $0, json: candidate) },
                                     text: AIQuickLog.demoTranscript(.english))
        let request = AIQuickLog.request(facts, calendar: calendar)
        for line in lines {
            #expect(request.contains("<candidates line=\"\(line)\">"), "\(line)")
        }
        #expect(request.contains("\nCame in: a spoken check-in with Nina about today. The text is speech recognition and may be misheard"))
        #expect(request.hasSuffix("<text>\n" + AIQuickLog.demoTranscript(.english) + "\n</text>"))
    }

    // MARK: Limits

    @Test func aCheckInHasItsOwnLimits() {
        let typed = AIQuickLog.Limits.typed
        #expect(typed.maxTokens == AIQuickLog.maxTokens && typed.softLimit == AIQuickLog.softLimit)
        #expect(typed.giveUpAfter == AIQuickLog.giveUpAfter && typed.candidateTotal == AIQuickLog.candidateTotal)
        #expect(typed.maxEntries == AIQuickLog.maxEntries && typed.maxNewFoods == AIQuickLog.maxNewFoods)
        let call = AIQuickLog.Limits.call
        #expect(call.maxTokens > typed.maxTokens)
        #expect(call.giveUpAfter > typed.giveUpAfter && call.softLimit >= typed.softLimit)
        #expect(call.candidateTotal > typed.candidateTotal)
        #expect(call.maxEntries > typed.maxEntries && call.maxNewFoods > typed.maxNewFoods)
        // The flow's own failsafe waits longer than quick log gives Nina.
        #expect(Duration.seconds(CallFlow.Timing.ninaFailsafe) > call.giveUpAfter)
        #expect(AIQuickLog.Limits.for(.call(day: today)) == call)
        #expect(AIQuickLog.Limits.for(.elsewhere) == typed)
        #expect(AIQuickLog.Limits.for(.shown(day: today)) == typed)
    }

    @Test func theSystemPromptStaysTheSame() throws {
        // A check-in uses quick log's one system prompt as it is: what is new travels in the request.
        #expect(AIQuickLog.system == [AIQuickLog.systemText])
        let text = try #require(AIQuickLog.system.first)
        #expect(!text.contains("check-in"))
        #expect(!text.contains("speech recognition"))
        #expect(text.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) == nil)
    }

    // MARK: Four meals

    func demoInput() throws -> AIAssistant.ProposalInput {
        guard case .proposal(let input) = AIQuickLog.parse(AIQuickLog.demoCallAnswer(day: today)) else {
            Issue.record("the demo answer doesn't parse")
            throw CancellationError()
        }
        return input
    }

    @Test func theFourMealDemoAnswer() throws {
        let input = try demoInput()
        #expect(input.foods.count == 5)
        #expect(input.foods.map(\.nameDE) == ["Ei, gekocht", "Toast", "Wiener Schnitzel mit Erdäpfelsalat", "Pizza Margherita", "Apfel"])
        #expect(Set(input.entries.map(\.meal)) == ["breakfast", "lunch", "dinner", "snack"])
        #expect(input.entries.allSatisfy { $0.day == today.rawValue })
        // It passes the preview's checks like a real answer, four meals in one batch.
        var world = AITestData.world()
        world.days = [today: AIAssistant.ProposalWorld.Day(goals: AITestData.goals)]
        let outcome = AIAssistant.preview(input, id: "call-demo", world: world, calendar: calendar, repeats: .allowed)
        let proposal = try #require(outcome.proposal)
        #expect(proposal.foods.count == 5)
        #expect(proposal.days.count == 1)
        #expect(proposal.days.flatMap(\.groups).count == 4)
        #expect(proposal.days.flatMap(\.groups).flatMap(\.items).count == 5)
        // Own meal ids get the answer by position.
        let own = [MealSlot(id: "fruh", name: "Früh", emoji: "", minutes: 420), MealSlot(id: "mittag", name: "Mittag", emoji: "", minutes: 720),
                   MealSlot(id: "abend", name: "Abend", emoji: "", minutes: 1080), MealSlot(id: "jause", name: "Jause", emoji: "", minutes: 960)]
        guard case .proposal(let mapped) = AIQuickLog.parse(AIQuickLog.demoCallAnswer(day: today, meals: own)) else {
            Issue.record("own meals")
            return
        }
        #expect(mapped.entries.map(\.meal) == ["fruh", "fruh", "mittag", "abend", "jause"])
    }

    @Test func checkedKeepsFourMeals() throws {
        let input = try demoInput()
        let (checked, notes) = AIQuickLog.checked(input, found: [], targetDay: today, targetMeal: "dinner", status: .eaten,
                                                  limits: .call)
        #expect(notes.isEmpty)
        #expect(checked.entries.count == 5)
        #expect(Set(checked.entries.map(\.meal)) == ["breakfast", "lunch", "dinner", "snack"])
        #expect(checked.entries.allSatisfy { $0.status == .eaten })
        // A whole day with many new foods fits a check-in's limits, not typed text's.
        var big = AIAssistant.ProposalInput(note: "")
        big.foods = (1...12).map { AIAssistant.ProposalInput.Food(key: "k\($0)", name: "Food \($0)", per100: NutrientValues([.energy: 100])) }
        big.entries = (1...12).map { index in
            AIAssistant.ProposalInput.Entry(day: today.rawValue, meal: MealSlot.defaults[index % 4].id,
                                            item: .init(food: "k\(index)", amount: 1, unit: "serving"))
        } + (0..<13).map { _ in
            AIAssistant.ProposalInput.Entry(day: today.rawValue, meal: "snack", item: .init(food: "usda:01999", amount: 1, unit: "cup"))
        }
        let call = AIQuickLog.checked(big, found: [], targetDay: today, targetMeal: "dinner", status: .eaten, limits: .call)
        #expect(call.input.foods.count == 12)
        #expect(call.input.entries.count == 25)
        #expect(call.notes.isEmpty)
        let typed = AIQuickLog.checked(big, found: [], targetDay: today, targetMeal: "dinner", status: .eaten)
        #expect(typed.input.foods.count == AIQuickLog.maxNewFoods)
        #expect(typed.input.entries.count <= AIQuickLog.maxEntries)
    }
}
