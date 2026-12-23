import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

/// Round 9: Nina quick log's fixed parts – the system prompt, the one request, reading and checking
/// the answer, the names while it streams, reusing a food, the demo. Foods and numbers are made up.
@Suite("Nina quick log")
struct AIQuickLogTests {
    let calendar = AITestData.calendar
    let today = DayKey(year: 2026, month: 12, day: 23)

    func day(_ offset: Int) -> DayKey { today.adding(days: offset, calendar: calendar) }

    // MARK: The system prompt

    @Test func theSystemPromptIsByteStable() throws {
        #expect(AIQuickLog.system == AIQuickLog.system)
        #expect(AIQuickLog.system.count == 1)
        let text = try #require(AIQuickLog.system.first)
        #expect(text == AIQuickLog.systemText)
        #expect(text.contains(AIAssistant.proposalSchema.jsonString))
        #expect(text.contains("Answer with exactly one JSON object"))
        #expect(text.contains("{\"not_food\": true"))
        #expect(text.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) == nil)
        let lower = text.lowercased()
        for name in ["claude", "opus", "sonnet", "haiku"] {
            #expect(!lower.contains(name), "\(name)")
        }
        #expect(AIQuickLog.effort == .low)
        #expect(AIQuickLog.maxTokens == 4_000)
        #expect(AIQuickLog.softLimit == .seconds(12))
        #expect(AIQuickLog.giveUpAfter == .seconds(25))
        #expect(AIQuickLog.candidatesPerLine == 8)
        #expect(AIQuickLog.candidateTotal == 24)
        #expect(AIQuickLog.maxEntries == 20)
        #expect(AIQuickLog.maxNewFoods == 8)
    }

    // MARK: The request

    static let weckerl = FoodRecord(ref: FoodRef("usda:18350"), name: "Bread roll", nameDE: "Weckerl", category: .bread,
                                    nutrients: NutrientValues([.energy: 270, .protein: 9, .carbs: 52, .fat: 2]),
                                    servings: [Serving(en: "piece", de: "Stück", amount: 60)], source: .catalog)

    func facts(found: [AIQuickLog.FoundLine] = [], candidates: [AIQuickLog.CandidateSet] = [], reading: String = "",
               text: String = "gestern abend 2 eier und ein kürbiskernweckerl") -> AIQuickLog.Facts {
        let target = LogTarget(day: day(-1), meal: "dinner", daySource: .words, mealSource: .words)
        let read = OmniText.read(text, today: today, meals: MealSlot.defaults, calendar: calendar)
        return AIQuickLog.Facts(
            now: "Today is Wednesday, 23 December 2026, 21:14 (Europe/Vienna, UTC+01:00).", today: today, dayStartHour: 4,
            targetLine: target.reasonText(status: .eaten, reading: read, meals: MealSlot.defaults, today: today,
                                          calendar: calendar),
            cameFrom: LogEntryPoint.shown(day: today).spoken(today: today, calendar: calendar),
            meals: MealSlot.defaults, language: .german, reading: reading, found: found, candidates: candidates, text: text)
    }

    @Test func theRequestHasEveryBlock() throws {
        let found = AIQuickLog.FoundLine(line: "2 eier", food: "usda:01123", name: "Ei", amount: "2 Stück (100 g)", energy: 143.2)
        let candidates = AIAssistant.candidateJSON([AIAssistant.FoodMatch(record: Self.weckerl, kind: .builtIn)],
                                                   language: .german)
        let request = AIQuickLog.request(facts(
            found: [found],
            candidates: [AIQuickLog.CandidateSet(line: "ein kürbiskernweckerl", json: candidates,
                                                 names: ["usda:18350": "Weckerl"]),
                         AIQuickLog.CandidateSet(line: "6\" Zwetschkenfleck", json: [])],
            reading: "day word \u{201C}gestern\u{201D} → 2026-12-22; meal word \u{201C}abend\u{201D} → dinner"), calendar: calendar)
        #expect(request.hasPrefix("<context>\nToday is Wednesday, 23 December 2026"))
        #expect(request.contains("\nDiary day: 2026-12-23 (Wednesday); the diary day starts at 04:00.\n"))
        #expect(request.contains("\nTarget: 2026-12-22 (Tuesday, yesterday) · meal dinner (Dinner, usual 18:30) · eaten. Chosen from: the words \u{201C}gestern abend\u{201D}.\n"))
        #expect(request.contains("\nCame in: the bar on Today, showing today\n"))
        #expect(request.contains("\nMeals: breakfast (Breakfast, 07:30), lunch (Lunch, 12:30), snack (Snacks, 15:30), dinner (Dinner, 18:30).\n"))
        #expect(request.contains("\nRead by the app: day word \u{201C}gestern\u{201D} → 2026-12-22; meal word \u{201C}abend\u{201D} → dinner\n"))
        #expect(request.contains("\nFood names: German. Energy unit: kcal.\n</context>\n"))
        #expect(request.contains("<found>\n{\"line\":\"2 eier\",\"id\":\"usda:01123\",\"name\":\"Ei\",\"amount\":\"2 Stück (100 g)\",\"kcal\":143}\n</found>"))
        #expect(request.contains("<candidates line=\"ein kürbiskernweckerl\">\n[{"))
        #expect(request.contains("\"usda:18350\""))
        #expect(request.contains("<candidates line=\"6' Zwetschkenfleck\">\n[]\n</candidates>"))
        #expect(request.hasSuffix("<text>\ngestern abend 2 eier und ein kürbiskernweckerl\n</text>"))
        // The blocks in order.
        let order = ["<context>", "<found>", "<candidates", "<text>"].compactMap { request.range(of: $0)?.lowerBound }
        #expect(order.count == 4)
        #expect(order == order.sorted())
    }

    @Test func emptyPartsAreLeftOut() {
        let request = AIQuickLog.request(facts(text: "Zwetschkenfleck"), calendar: calendar)
        #expect(!request.contains("<found>"))
        #expect(!request.contains("<candidates"))
        #expect(!request.contains("Read by the app"))
        #expect(request.hasSuffix("<text>\nZwetschkenfleck\n</text>"))
        var english = facts(text: "pumpkin seed roll")
        english.dayStartHour = 0
        english.language = .english
        let text = AIQuickLog.request(english, calendar: calendar)
        #expect(text.contains("\nDiary day: 2026-12-23 (Wednesday).\n"))
        #expect(text.contains("Food names: English."))
        // The text goes verbatim, line breaks and all.
        let lines = AIQuickLog.request(facts(text: "2 Eier\n1 \"Kipferl\""), calendar: calendar)
        #expect(lines.hasSuffix("<text>\n2 Eier\n1 \"Kipferl\"\n</text>"))
    }

    // MARK: Reading the answer

    static let answer = #"{"note":"","foods":[{"key":"k1","name":"Pumpkin seed roll","name_de":"Kürbiskernweckerl","per_100":{"energy_kcal":290,"protein_g":11,"carbs_g":42,"fat_g":8},"servings":[{"name":"piece","amount":80}],"estimate":true}],"entries":[{"day":"2026-12-22","meal":"dinner","food":"k1","amount":1,"unit":"piece"}]}"#

    @Test func parseReadsOneObject() throws {
        guard case .proposal(let bare) = AIQuickLog.parse(Self.answer) else {
            Issue.record("bare JSON")
            return
        }
        #expect(bare.foods.map(\.nameDE) == ["Kürbiskernweckerl"])
        #expect(bare.entries.count == 1)
        #expect(AIQuickLog.parse("```json\n\(Self.answer)\n```") == .proposal(bare))
        #expect(AIQuickLog.parse("Here you go:\n\(Self.answer)\nEnjoy!") == .proposal(bare))
        #expect(AIQuickLog.parse("  \(Self.answer)  ") == .proposal(bare))
        // A missing note is empty.
        let noNote = #"{"entries":[{"day":"2026-12-22","meal":"dinner","food":"usda:1","amount":1,"unit":"g"}]}"#
        guard case .proposal(let read) = AIQuickLog.parse(noNote) else {
            Issue.record("no note")
            return
        }
        #expect(read.note == "")
        // Braces inside strings don't end the object.
        let braces = #"{"note":"a } and a { in the note","entries":[]}"#
        guard case .proposal(let tricky) = AIQuickLog.parse(braces + " trailing }") else {
            Issue.record("braces in strings")
            return
        }
        #expect(tricky.note == "a } and a { in the note")
    }

    @Test func parseSaysWhatIsWrong() {
        #expect(AIQuickLog.parse(#"{"not_food": true, "note": "That reads like a question about sleep."}"#)
                == .notFood("That reads like a question about sleep."))
        #expect(AIQuickLog.parse(#"{"not_food":true}"#) == .notFood(""))
        func isInvalid(_ text: String) -> Bool {
            if case .invalid(let reason) = AIQuickLog.parse(text) { return !reason.isEmpty }
            return false
        }
        #expect(isInvalid("[\(Self.answer)]"))
        #expect(isInvalid(String(Self.answer.dropLast(12))))
        #expect(isInvalid("I couldn't find anything."))
        #expect(isInvalid(""))
        #expect(isInvalid(#"{"note": "x", "entries": [{"day":"2026-12-22","meal":"dinner","food":"k1","amount":"one","unit":"piece"}]}"#))
        #expect(isInvalid(#"{"note": "x", "entries": [{"day":"2026-12-22","meal":"dinner","food":"k1"}]}"#))
        #expect(isInvalid(#"{"note": "x", "entries": [1, 2,]}"#))
    }

    // MARK: Checking the answer

    func entry(_ food: String, day: DayKey? = nil, meal: String = "dinner", status: EntryStatus? = nil)
        -> AIAssistant.ProposalInput.Entry {
        AIAssistant.ProposalInput.Entry(day: (day ?? self.day(-1)).rawValue, meal: meal,
                                        item: .init(food: food, amount: 1, unit: "serving"), status: status)
    }

    func newFood(_ key: String) -> AIAssistant.ProposalInput.Food {
        AIAssistant.ProposalInput.Food(key: key, name: "Food \(key)", per100: NutrientValues([.energy: 100]))
    }

    @Test func checkedCapsAndCleans() {
        let found = [AIQuickLog.FoundLine(line: "2 Eier", food: "usda:01123", name: "Ei", amount: "2 Stück", energy: 143)]
        var input = AIAssistant.ProposalInput(note: "")
        input.foods = (1...10).map { newFood("k\($0)") }
        input.entries = [entry("usda:01123"), entry("usda:01123", meal: "lunch"), entry("new:k9"), entry("k10"),
                         entry("k1", status: .planned), entry("k2", day: day(1))]
            + (0..<25).map { _ in entry("usda:2") }
        input.meals = [.init(key: "m1", name: "Weckerl plate", items: [.init(food: "k1", amount: 1, unit: "piece")])]
        input.entries.append(entry("m1"))
        let (checked, notes) = AIQuickLog.checked(input, found: found, targetDay: day(-1), targetMeal: "dinner", status: .eaten)
        // 8 new foods; the entries of the two left out go too.
        #expect(checked.foods.map(\.key) == (1...8).map { "k\($0)" })
        #expect(!checked.entries.contains { $0.item.food == "new:k9" || $0.item.food == "k10" })
        // No saved meals.
        #expect(checked.meals.isEmpty)
        #expect(!checked.entries.contains { $0.item.food == "m1" })
        // The found egg at the target is the app's; at lunch it's another entry.
        #expect(!checked.entries.contains { $0.item.food == "usda:01123" && $0.meal == "dinner" })
        #expect(checked.entries.contains { $0.item.food == "usda:01123" && $0.meal == "lunch" })
        // At most 20 entries.
        #expect(checked.entries.count == AIQuickLog.maxEntries)
        // The target's status where none is named, on the target day only.
        #expect(checked.entries.first { $0.item.food == "k1" }?.status == .planned)
        #expect(checked.entries.first { $0.item.food == "k2" }?.status == nil)
        #expect(checked.entries.filter { $0.day == day(-1).rawValue && $0.item.food != "k1" }.allSatisfy { $0.status == .eaten })
        #expect(notes.contains("Ei is already in your text – logged once."))
        #expect(notes.contains { $0.contains("Food k9") && $0.contains("at most 8") })
        #expect(notes.contains { $0.contains("Weckerl plate") })
        #expect(notes.contains { $0.hasPrefix("Only the first 20 foods") })
    }

    @Test func checkedLeavesAGoodAnswerAlone() throws {
        guard case .proposal(let input) = AIQuickLog.parse(Self.answer) else {
            Issue.record("parse")
            return
        }
        let (checked, notes) = AIQuickLog.checked(input, found: [], targetDay: day(-1), targetMeal: "dinner", status: .eaten)
        #expect(notes.isEmpty)
        #expect(checked.foods == input.foods)
        #expect(checked.entries.map(\.status) == [.eaten])
    }

    // MARK: While it streams

    @Test func namesWhileItStreams() {
        let candidates = [AIQuickLog.CandidateSet(line: "Verlängerter", json: [], names: ["usda:14209": "Verlängerter"])]
        #expect(AIQuickLog.streamedNames("", candidates: candidates).isEmpty)
        #expect(AIQuickLog.streamedNames(#"{"note":"","foods":[{"key":"k1","name":"Kürbisk"#, candidates: candidates).isEmpty)
        let partial = #"{"note":"","foods":[{"key":"k1","name":"Kürbiskernweckerl","name_de":"Kürb"#
        #expect(AIQuickLog.streamedNames(partial, candidates: candidates) == ["Kürbiskernweckerl"])
        let more = #"{"note":"I counted one piece.","foods":[{"key":"k1","name":"Kürbiskernweckerl","per_100":{"energy_kcal":290}}],"entries":[{"day":"2026-12-22","meal":"dinner","food":"k1","amount":1},{"day":"2026-12-22","meal":"dinner","food":"usda:14209","am"#
        #expect(AIQuickLog.streamedNames(more, candidates: candidates) == ["Kürbiskernweckerl", "Verlängerter"])
        // Escapes inside strings, and a name only once.
        let escaped = #"{"foods":[{"key":"k1","name":"Topfen \"mager\""},{"key":"k2","name":"Topfen \"mager\""}],"entries":[{"food":"new:k1"}]}"#
        #expect(AIQuickLog.streamedNames(escaped, candidates: []) == ["Topfen \"mager\""])
        // A "name" in another place (a serving) isn't a food's name.
        let serving = #"{"foods":[{"key":"k1","servings":[{"name":"piece","amount":80}],"name":"Weckerl"}]}"#
        #expect(AIQuickLog.streamedNames(serving, candidates: []) == ["Weckerl"])
    }

    // MARK: Reusing a food

    @Test func theSameFoodIsReused() {
        #expect(AIQuickLog.isSameFood(name: "Kürbiskernweckerl", brand: "", existingName: "Pumpkin seed roll",
                                      existingNameDE: "Kürbiskernweckerl", existingBrand: ""))
        #expect(AIQuickLog.isSameFood(name: "pumpkin seed roll", brand: "", existingName: "Pumpkin Seed Roll",
                                      existingNameDE: "", existingBrand: "Ströck"))
        #expect(AIQuickLog.isSameFood(name: "Kurbiskernweckerl", brand: "Ströck", existingName: "Kürbiskernweckerl",
                                      existingNameDE: "", existingBrand: "Stroeck"))
        #expect(!AIQuickLog.isSameFood(name: "Kürbiskernweckerl", brand: "Ströck", existingName: "Kürbiskernweckerl",
                                       existingNameDE: "", existingBrand: "Anker"))
        #expect(!AIQuickLog.isSameFood(name: "Kürbiskernweckerl", brand: "", existingName: "Weckerl",
                                       existingNameDE: "Weckerl", existingBrand: ""))
        #expect(!AIQuickLog.isSameFood(name: "", brand: "", existingName: "", existingNameDE: "", existingBrand: ""))
    }

    // MARK: Into the preview

    /// Quick log allows a repeat (a second coffee is a second coffee); the chat leaves it out.
    @Test func aSecondCoffeeIsKept() throws {
        let today = AITestData.today
        let existing: [DayKey: [AIAssistant.ProposalWorld.Existing]] = [
            today: [.init(meal: "breakfast", food: AITestData.milk.ref.rawValue, name: "Milk 1.5 %", amount: "250 ml",
                          nutrients: NutrientValues([.energy: 118]))],
        ]
        let answer = #"{"note":"","entries":[{"day":"\#(today.rawValue)","meal":"breakfast","food":"\#(AITestData.milk.ref.rawValue)","amount":1,"unit":"glass"}]}"#
        guard case .proposal(let input) = AIQuickLog.parse(answer) else {
            Issue.record("parse")
            return
        }
        let (checked, _) = AIQuickLog.checked(input, found: [], targetDay: today, targetMeal: "breakfast", status: .eaten)
        let world = AITestData.world(entries: existing)
        let allowed = AIAssistant.preview(checked, id: "q", world: world, calendar: AITestData.calendar, repeats: .allowed)
        let proposal = try #require(allowed.proposal)
        #expect(proposal.days.flatMap(\.groups).flatMap(\.items).count == 1)
        let chat = AIAssistant.preview(checked, id: "q", world: world, calendar: AITestData.calendar)
        #expect(chat.proposal == nil)
        #expect(chat.notes.contains { $0.contains("already there") })
        // Listed twice in one answer is still one.
        var twice = checked
        twice.entries += checked.entries
        let doubled = AIAssistant.preview(twice, id: "q", world: world, calendar: AITestData.calendar, repeats: .allowed)
        #expect(doubled.proposal?.days.flatMap(\.groups).flatMap(\.items).count == 1)
    }

    // MARK: The demo

    @Test func theDemoAnswerParses() throws {
        let plain = AIQuickLog.demoAnswer(text: "Kürbiskernweckerl", day: today, meal: "breakfast")
        guard case .proposal(let one) = AIQuickLog.parse(plain) else {
            Issue.record("demo")
            return
        }
        #expect(one.foods.map(\.nameDE) == ["Kürbiskernweckerl"])
        #expect(one.foods.first?.per100[.energy] == 290)
        #expect(one.entries.map(\.day) == [today.rawValue])
        #expect(one.entries.map(\.meal) == ["breakfast"])
        let coffee = AIQuickLog.demoAnswer(text: "Kürbiskernweckerl und ein Verlängerter", day: today, meal: "breakfast")
        guard case .proposal(let two) = AIQuickLog.parse(coffee) else {
            Issue.record("demo with coffee")
            return
        }
        #expect(two.foods.map(\.nameDE) == ["Kürbiskernweckerl", "Verlängerter"])
        #expect(two.entries.count == 2)
        // It passes the preview's checks like a real answer.
        var world = AITestData.world()
        world.today = today
        world.days = [today: AIAssistant.ProposalWorld.Day(goals: AITestData.goals)]
        let outcome = AIAssistant.preview(two, id: "demo", world: world, calendar: calendar, repeats: .allowed)
        let proposal = try #require(outcome.proposal)
        #expect(proposal.foods.count == 2)
        #expect(proposal.days.flatMap(\.groups).flatMap(\.items).count == 2)
    }
}
