import Foundation
import Testing
@testable import NinaCore

/// Build 85: the owner typed "how many calories do i have left?" into the check-in and Nina said
/// "I didn't hear any food in that". A question is a question: answered from the diary where it
/// can be (kcal and protein left, what is logged, a meal, what's open), otherwise Ask Nina.
@Suite("Check-in questions")
struct CallQuestionTests {
    let today = DayKey("2026-12-23")!

    /// 20:30, lunch logged (Schnitzel and potato salad, 840 kcal), breakfast logged, dinner open.
    func input(_ language: CallLanguage = .english, energy: Double = 1_457, energyGoal: Double = 2_200,
               protein: Double = 92, proteinGoal: Double = 140) -> CallQuestion.Input {
        let facts = CallScript.DayFacts(logged: ["breakfast", "lunch"], energy: energy, protein: protein, energyGoal: energyGoal,
                                        proteinGoal: proteinGoal)
        let script = CallScript.Input(language: language, meals: MealSlot.defaults, minutes: 20 * 60 + 30, today: facts)
        return CallQuestion.Input(script: script, today: today, entries: [
            CallDiary.Entry(meal: "breakfast", energy: 617, protein: 30, name: "Oats, rolled"),
            CallDiary.Entry(meal: "lunch", energy: 520, protein: 40, name: "Wiener Schnitzel"),
            CallDiary.Entry(meal: "lunch", energy: 320, protein: 22, name: "Potato salad"),
            CallDiary.Entry(meal: "dinner", status: .planned, energy: 600, name: "Pizza"),
            CallDiary.Entry(meal: "snack", status: .skipped),
        ])
    }

    func topic(_ text: String) -> CallQuestion.Topic? {
        CallQuestion.topic(text, today: today, meals: MealSlot.defaults)
    }

    @Test func questionsAreNotFood() {
        for text in ["how many calories do i have left?", "How many calories do I have left", "Wie viele Kalorien habe ich noch?",
                     "what did I have for lunch", "Was hatte ich zum Frühstück?", "do I have protein left", "Did I log lunch?",
                     "which meals are missing", "tell me what's left", "wieviel kann ich noch essen", "Is dinner still open?"] {
            #expect(CallQuestion.isQuestion(text), "\(text)")
        }
        for text in ["a pizza and an apple", "Breakfast was two eggs and a toast", "What I had was a pizza", "Was ich hatte: ein Schnitzel",
                     "Kaffee?", "zwei Semmeln mit Butter", ""] {
            #expect(!CallQuestion.isQuestion(text), "\(text)")
        }
    }

    @Test func whatTheQuestionIsAbout() {
        #expect(topic("how many calories do i have left?") == .energyLeft)
        #expect(topic("Wie viele Kalorien habe ich noch?") == .energyLeft)
        #expect(topic("How much can I still eat today?") == .energyLeft)
        #expect(topic("How many kcal have I eaten today?") == .eaten)
        #expect(topic("Was habe ich heute gegessen?") == .eaten)
        #expect(topic("How much protein do I have left?") == .protein)
        #expect(topic("Wie viel Eiweiß hatte ich heute?") == .protein)
        #expect(topic("What did I have for lunch?") == .meal("lunch"))
        #expect(topic("Was hatte ich zum Frühstück?") == .meal("breakfast"))
        #expect(topic("How many calories was dinner?") == .meal("dinner"))
        #expect(topic("Which meals are still missing?") == .openMeals)
        #expect(topic("Was fehlt noch?") == .openMeals)
        // Not the diary's: advice, a food's values, another day – Ask Nina answers those.
        #expect(topic("What should I eat for dinner?") == nil)
        #expect(topic("How many calories are in a banana?") == nil)
        #expect(topic("How much protein is in chicken?") == nil)
        #expect(topic("What did I have for lunch yesterday?") == nil)
        #expect(topic("Why is my weight going up?") == nil)
    }

    @Test func caloriesLeftAreExact() {
        let line = CallQuestion.answer("how many calories do i have left?", input: input())
        #expect(line?.caption == "You have 743\u{00A0}kcal left today.")
        #expect(line?.spoken == "You have 743 calories left today.")
        #expect(line?.kind == .answer)
        let german = CallQuestion.answer("Wie viele Kalorien habe ich noch?", input: input(.german))
        #expect(german?.caption == "Du hast heute noch 743\u{00A0}kcal übrig.")
        // The target reached: no judgement, just the numbers.
        let reached = CallQuestion.answer(.energyLeft, input: input(energy: 2_350))
        #expect(reached.caption == "You've reached today's target of 2,200\u{00A0}kcal – 2,350\u{00A0}kcal are logged.")
        let noGoal = CallQuestion.answer(.energyLeft, input: input(energyGoal: 0))
        #expect(noGoal.caption == "There's no calorie target for today – 1,457\u{00A0}kcal are logged so far.")
    }

    @Test func proteinEatenAndMeals() {
        #expect(CallQuestion.answer(.protein, input: input()).caption == "You have 48\u{00A0}g protein left today – 92\u{00A0}g so far.")
        #expect(CallQuestion.answer(.protein, input: input(protein: 150)).caption
            == "You've reached today's protein target of 140\u{00A0}g – 150\u{00A0}g so far.")
        #expect(CallQuestion.answer(.eaten, input: input()).caption
            == "You've logged 1,457\u{00A0}kcal and 92\u{00A0}g protein today. 743\u{00A0}kcal left.")
        #expect(CallQuestion.answer(.meal("lunch"), input: input()).caption
            == "Lunch: Wiener Schnitzel and Potato salad – 840\u{00A0}kcal.")
        // The first part of a name ("Oats, rolled" → "Oats"); planned food isn't logged yet.
        #expect(CallQuestion.answer(.meal("breakfast"), input: input()).caption == "Breakfast: Oats – 617\u{00A0}kcal.")
        #expect(CallQuestion.answer(.meal("dinner"), input: input()).caption == "Nothing is logged for dinner yet.")
        #expect(CallQuestion.answer(.meal("snack"), input: input()).caption == "Snack is marked as skipped.")
        #expect(CallQuestion.answer(.meal("lunch"), input: input(.german)).caption
            == "Mittagessen: Wiener Schnitzel und Potato salad – 840\u{00A0}kcal.")
        #expect(CallQuestion.answer(.openMeals, input: input()).caption
            == "Dinner isn't logged yet. 740\u{00A0}kcal and 48\u{00A0}g protein left.")
        #expect(CallQuestion.answer(.openMeals, input: input(.german)).caption
            == "Noch nicht eingetragen: Abendessen. Offen sind noch 740\u{00A0}kcal und 48\u{00A0}g Eiweiß.")
    }

    @Test func withoutAnAnswerAskNina() {
        #expect(CallQuestion.answer("What should I eat for dinner?", input: input()) == nil)
        let line = CallQuestion.needsAskNina(.english)
        #expect(line.caption == "I can answer that once Ask Nina is set up in Settings → AI.")
        #expect(line.spoken == "I can answer that once Ask Nina is set up in Settings, AI.")
        #expect(CallQuestion.needsAskNina(.german).spoken.hasSuffix("in Settings, AI."))
    }

    @Test func answersUseNinasVoice() {
        var lines: [CallLine] = [CallQuestion.needsAskNina(.english), CallQuestion.needsAskNina(.german)]
        for language in CallLanguage.allCases {
            for day in [input(language), input(language, energy: 2_600, protein: 160), input(language, energyGoal: 0, proteinGoal: 0),
                        input(language, energy: 0, protein: 0)] {
                for topic in [CallQuestion.Topic.energyLeft, .protein, .eaten, .meal("lunch"), .meal("dinner"), .openMeals] {
                    lines.append(CallQuestion.answer(topic, input: day))
                }
            }
        }
        for line in lines {
            #expect(!VoiceLint.isLoaded(line.caption), "\(line.caption)")
            #expect(!VoiceLint.isLoaded(line.caption, patterns: VoiceLint.germanPatterns), "\(line.caption)")
        }
    }
}
