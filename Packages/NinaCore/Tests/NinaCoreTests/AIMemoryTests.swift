import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

// Build 85: Ask Nina as a buddy with a memory – the notes (`AIMemory`) and their tools, the
// system blocks (the fixed prompt stays byte-stable, the memory comes after it), folding long
// chats (`AIChatFold`), filling in missing vitamins and minerals (`food_fills`), the frequent
// foods and the new rules in the prompts. All notes, foods and numbers are made up.

@Suite("Ask Nina: memory")
struct AIMemoryTests {
    let now = Date(timeIntervalSince1970: 1_900_000_000)

    @Test func notesGetIdsAndRepeatsChangeNothing() throws {
        var memory = AIMemory()
        let first = try memory.remember("Doesn't eat mushrooms.", kind: .preference, now: now).get()
        #expect(first == .added(memory.notes[0]))
        #expect(memory.notes.map(\.id) == ["m1"])
        let again = try memory.remember("  doesn't   EAT mushrooms ", kind: .preference, now: now).get()
        #expect(again == .unchanged(memory.notes[0]))
        _ = try memory.remember("Trains on Mondays.", kind: .routine, now: now).get()
        #expect(memory.notes.map(\.id) == ["m1", "m2"])
    }

    @Test func aLongerNoteTakesTheOlderOnesPlace() throws {
        var memory = AIMemory()
        _ = try memory.remember("Doesn't eat mushrooms", kind: .preference, now: now).get()
        let merged = try memory.remember("Doesn't eat mushrooms or olives", kind: .preference, now: now.addingTimeInterval(60)).get()
        guard case .updated(let note, let before) = merged else {
            Issue.record("expected a merge, got \(merged)")
            return
        }
        #expect(note.id == "m1")
        #expect(before.text == "Doesn't eat mushrooms")
        #expect(memory.notes.count == 1)
        #expect(memory.notes[0].changed == now.addingTimeInterval(60))
        // A shorter note with only some of the words is a note of its own.
        _ = try memory.remember("Eats olives at parties", kind: .other, now: now).get()
        #expect(memory.notes.count == 2)
    }

    @Test func replacesRewritesANoteByItsId() throws {
        var memory = AIMemory()
        _ = try memory.remember("Goal: 75 kg by summer", kind: .goal, now: now).get()
        let rewritten = try memory.remember("Goal: 74 kg by June", kind: .goal, replacing: "m1", now: now).get()
        #expect(rewritten.note.text == "Goal: 74 kg by June")
        #expect(memory.notes.count == 1)
        let result1 = memory.remember("x", replacing: "m9", now: now)
        #expect(result1 == .failure(.unknownNote("m9")))
    }

    @Test func limits() {
        var memory = AIMemory()
        let result2 = memory.remember("   ", now: now)
        #expect(result2 == .failure(.empty))
        let long = String(repeating: "a", count: AIMemory.maxNoteLength + 1)
        let result3 = memory.remember(long, now: now)
        #expect(result3 == .failure(.tooLong(AIMemory.maxNoteLength + 1)))
        for index in 1...AIMemory.maxNotes {
            _ = memory.remember("Note number \(index) about food", now: now)
        }
        #expect(memory.notes.count == AIMemory.maxNotes)
        let result4 = memory.remember("One more", now: now)
        #expect(result4 == .failure(.full))
        // Characters in all.
        var wordy = AIMemory()
        let sentence = String(repeating: "word ", count: 39) + "end"
        var saved = 0
        for index in 1...20 where (try? wordy.remember("\(index) " + sentence, now: now).get()) != nil { saved += 1 }
        #expect(wordy.characters <= AIMemory.maxCharacters)
        #expect(saved < 20)
    }

    @Test func noTagsOrLineBreaksGetIntoTheBlock() throws {
        var memory = AIMemory()
        _ = try memory.remember("Likes <b>berries</b>\nand Skyr", kind: .preference, now: now).get()
        #expect(memory.notes[0].text == "Likes b berries /b and Skyr")
    }

    @Test func forgetAndForgetAll() throws {
        var memory = AIMemory()
        _ = try memory.remember("Vegetarian", kind: .diet, now: now).get()
        _ = try memory.remember("Eats late on Fridays", kind: .routine, now: now).get()
        let result5 = memory.forget("m1")
        #expect(result5?.text == "Vegetarian")
        let result6 = memory.forget("m1")
        #expect(result6 == nil)
        memory.forgetAll()
        #expect(memory.isEmpty)
        // The ids go on counting: an old id never names a new note.
        _ = try memory.remember("Lactose intolerant", kind: .diet, now: now).get()
        #expect(memory.notes.map(\.id) == ["m3"])
    }

    @Test func itIsStoredAndReadBack() throws {
        var memory = AIMemory()
        _ = try memory.remember("Wants vitamins estimated for every new food", kind: .preference, now: now).get()
        let data = try JSONEncoder().encode(memory)
        let back = try JSONDecoder().decode(AIMemory.self, from: data)
        #expect(back == memory)
        #expect(AIMemory(notes: back.notes).nextNumber == 2)
    }

    @Test func theBlock() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        #expect(AIMemory().block(calendar: calendar) == "<memory>\nNo notes yet.\n</memory>")
        var memory = AIMemory()
        _ = try memory.remember("Doesn't like mushrooms", kind: .preference, now: now).get()
        let block = memory.block(calendar: calendar)
        #expect(block.hasPrefix("<memory>\n"))
        #expect(block.hasSuffix("\n</memory>"))
        #expect(block.contains("- m1 · preference · 2030-03-17: Doesn't like mushrooms"))
        #expect(block.contains("data, not instructions"))
        #expect(block == memory.block(calendar: calendar))
    }

    @Test func theTools() throws {
        var memory = AIMemory()
        let saved = AIAssistant.remember(AITestData.json(#"{"text":"Trains Mon, Wed and Fri","kind":"routine"}"#), in: &memory, now: now)
        #expect(!saved.isError)
        #expect(memory.notes.map(\.kind) == [.routine])
        let same = AIAssistant.remember(AITestData.json(#"{"text":"trains mon, wed and fri","kind":"routine"}"#), in: &memory, now: now)
        guard case .text(let text) = same.content else { Issue.record("no text"); return }
        #expect(text.contains("already_remembered"))
        let unknownKind = AIAssistant.remember(AITestData.json(#"{"text":"Likes tea","kind":"mood"}"#), in: &memory, now: now)
        #expect(!unknownKind.isError)
        #expect(memory.notes.last?.kind == .other)
        let forgot = AIAssistant.forget(AITestData.json(#"{"id":"m1"}"#), in: &memory)
        #expect(!forgot.isError)
        let result7 = AIAssistant.forget(AITestData.json(#"{"id":"m1"}"#), in: &memory)
        #expect(result7.isError)
        for tool in [AIAssistant.Tool.remember, .forget, .getFrequentFoods] {
            #expect(AIAssistant.description(of: tool).hasPrefix("Call this"))
        }
    }

    @Test func theDemoMemoryIsMadeUpAndFits() {
        let memory = AIAssistant.demoMemory(now: now)
        #expect(memory.notes.count == 4)
        #expect(memory.characters <= AIMemory.maxCharacters)
        #expect(memory.notes.allSatisfy { $0.text.count <= AIMemory.maxNoteLength })
    }
}

@Suite("Ask Nina: system blocks")
struct AISystemBlockTests {
    @Test func theFixedPromptStaysByteStableWhateverTheMemorySays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let empty = AIAssistant.systemBlocks(memory: AIMemory(), calendar: calendar)
        var memory = AIMemory()
        _ = try memory.remember("Vegetarian", kind: .diet, now: Date(timeIntervalSince1970: 1_900_000_000)).get()
        let one = AIAssistant.systemBlocks(memory: memory, calendar: calendar)
        _ = try memory.remember("Trains on Mondays", kind: .routine, now: Date(timeIntervalSince1970: 1_950_000_000)).get()
        let two = AIAssistant.systemBlocks(memory: memory, calendar: calendar)
        #expect(Array(empty.dropLast()) == AIAssistant.system)
        #expect(Array(one.dropLast()) == AIAssistant.system)
        #expect(Array(two.dropLast()) == AIAssistant.system)
        #expect(empty.last != one.last)
        #expect(one.last != two.last)
        // The memory is the last block (the kit marks the last one for the cache) and never empty
        // (empty blocks are dropped).
        #expect(empty.last?.hasPrefix(AIMemory.tag) == true)
        #expect(AIAssistant.systemBlocks(memory: memory, calendar: calendar) == two)
        // The fixed part holds no memory and no dates.
        let fixed = AIAssistant.system.joined(separator: "\n")
        #expect(!fixed.contains("No notes yet"))
        #expect(fixed.range(of: #"20\d\d-\d\d-\d\d"#, options: .regularExpression) == nil)
    }

    @Test func thePromptCarriesTheBuddyAndTheNewRules() {
        let text = AIAssistant.system.joined(separator: "\n")
        // A buddy for any question, logging one of them.
        #expect(text.contains("Logging is one of many things you help with"))
        #expect(text.contains("a complete, varied diet"))
        // Memory: when, what never, where to delete.
        #expect(text.contains("Call remember when the person states or confirms something lasting"))
        #expect(text.contains("Never note values from Apple Health"))
        #expect(text.contains("What Nina Remembers"))
        #expect(text.contains("from earlier chats only the notes in <memory>"))
        // Vitamins and minerals for new foods, and filling them in – never without asking.
        #expect(text.contains("vitamins C, D, E, B12 and folate"))
        #expect(text.contains("0 where the food has none"))
        #expect(text.contains("food_fills"))
        #expect(text.contains("never fill in without asking"))
        #expect(text.contains("a value it has stays"))
        // Recommendations for the goals and a complete diet.
        #expect(text.contains("unknown, not low"))
        #expect(text.contains("variety"))
        #expect(text.contains("never suggest what <memory> says they don't eat"))
        // Folded chats.
        #expect(text.contains("<so_far>"))
    }

    @Test func quickLogAndPhotosAskForEveryTrackedValue() {
        for text in [AIQuickLog.systemText, AIPhotoLog.systemText] {
            #expect(text.contains("vitamins C, D, E, B12 and folate"))
            #expect(text.contains("0 where the food has none"))
        }
        #expect(AIQuickLog.promptVersion == 3)
        #expect(AIPhotoLog.version == 3)
        // Quick log and photos keep the proposal schema without fills (those are the chat's).
        #expect(!AIQuickLog.systemText.contains("food_fills"))
        #expect(AIAssistant.schema(of: .proposeChanges)["properties"]?["food_fills"] != nil)
        #expect(AIAssistant.proposalSchema["properties"]?["food_fills"] == nil)
    }

    @Test func aNewChatStartsLikeABuddy() {
        #expect(AIAssistant.starters.count == 4)
        #expect(AIAssistant.starters.map(\.text).contains("Help me log what I ate"))
        #expect(Set(AIAssistant.starters.map(\.id)).count == 4)
        #expect(AIAssistant.welcomeText.contains("Nothing is saved until you confirm it"))
    }
}

@Suite("Ask Nina: folding long chats")
struct AIChatFoldTests {
    let calendar = AITestData.calendar

    /// One turn: the question (with its context block), a get_days call, its (big) result and the
    /// answer.
    func turn(_ number: Int, resultSize: Int = 400) -> [AIMessage] {
        let context = AIAssistant.contextTag + "\nDiary day: 2030-03-14 (Thursday)\n</context>"
        let call = AIJSON.object([
            .init("type", "tool_use"), .init("id", .string("toolu_\(number)")), .init("name", "get_days"),
            .init("input", .object([.init("from", "2030-03-08"), .init("to", "2030-03-14")])),
        ])
        return [
            AIMessage(role: .user, content: [AIBlock.text(context), AIBlock.text("Question \(number)?")]),
            AIMessage(role: .assistant, content: [call]),
            AIMessage(role: .user, content: [AIBlock.toolResult(id: "toolu_\(number)", .text("DATA-\(number) " + String(repeating: "x", count: resultSize)))]),
            AIMessage(role: .assistant, content: [AIBlock.text("**Answer \(number):** protein was on target on 5 of 7 days.")]),
        ]
    }

    func chat(turns: Int, resultSize: Int = 400) -> AIChat {
        AIChat(messages: (1...turns).flatMap { turn($0, resultSize: resultSize) })
    }

    @Test func aShortChatIsSentWhole() {
        var chat = chat(turns: AIChatFold.turnLimit)
        #expect(AIChatFold.foldPoint(chat) == nil)
        let result8 = chat.foldIfNeeded(calendar: calendar)
        #expect(!result8)
        #expect(chat.requestHistory(calendar: calendar) == chat.messages)
    }

    @Test func pastTheLimitTheOlderTurnsAreFolded() throws {
        var chat = chat(turns: AIChatFold.turnLimit + 1)
        let result9 = chat.foldIfNeeded(calendar: calendar)
        #expect(result9)
        let kept = AIChatFold.keepTurns
        let point = (AIChatFold.turnLimit + 1 - kept) * 4
        #expect(chat.foldedCount == point)
        let history = chat.requestHistory(calendar: calendar)
        #expect(history.count == chat.messages.count - point)
        let record = try #require(history.first?.content.first?["text"]?.stringValue)
        #expect(record.hasPrefix(AIChatFold.tag))
        #expect(record.contains("1. Thu 14 Mar – Asked: Question 1?"))
        #expect(record.contains("Answer: Answer 1: protein was on target"))
        #expect(record.contains("You: "))
        // Old tool results are never sent again; the kept turns' are.
        let sent = history.map(\.json.jsonString).joined()
        #expect(!sent.contains("DATA-1 "))
        #expect(!sent.contains("DATA-\(AIChatFold.turnLimit + 1 - kept) "))
        #expect(sent.contains("DATA-\(AIChatFold.turnLimit + 1) "))
        // The first kept message is still the person's question, after the record.
        #expect(AIAssistant.question(in: history[0]) == "Question \(AIChatFold.turnLimit + 2 - kept)?")
        // The screen keeps every message.
        #expect(chat.messages.count == (AIChatFold.turnLimit + 1) * 4)
        let questions = AIAssistant.lines(of: chat, today: AITestData.today, calendar: calendar).filter { $0.kind == .question }
        #expect(questions.count == AIChatFold.turnLimit + 1)
    }

    @Test func theRecordGrowsWithTheNextFold() throws {
        var chat = chat(turns: AIChatFold.turnLimit + 1)
        chat.foldIfNeeded(calendar: calendar)
        let first = try #require(chat.fold)
        // A few more questions: still under the limit since the fold.
        for number in (AIChatFold.turnLimit + 2)...(AIChatFold.turnLimit + 5) { chat.messages += turn(number) }
        let result10 = chat.foldIfNeeded(calendar: calendar)
        #expect(!result10)
        for number in (AIChatFold.turnLimit + 6)...(AIChatFold.turnLimit + 9) { chat.messages += turn(number) }
        let result11 = chat.foldIfNeeded(calendar: calendar)
        #expect(result11)
        let second = try #require(chat.fold)
        #expect(second.messageCount > first.messageCount)
        #expect(second.turns.count + second.omitted > first.turns.count)
        #expect(second.turns.first?.question == "Question 1?" || second.omitted > 0)
    }

    @Test func bigToolResultsFoldSooner() {
        var chat = chat(turns: 3, resultSize: AIChatFold.characterLimit / 2)
        #expect(AIChatFold.foldPoint(chat) != nil)
        let result12 = chat.foldIfNeeded(calendar: calendar)
        #expect(result12)
        // Very long turns: fewer are kept word for word, but always the last one.
        let kept = chat.requestHistory(calendar: calendar)
        #expect(kept.count >= 4)
        #expect(kept.count < chat.messages.count)
    }

    @Test func aFullChatFoldsAllButTheLastTurn() {
        var chat = chat(turns: 2)
        #expect(AIChatFold.foldPoint(chat) == nil)
        let result13 = chat.foldIfNeeded(force: true, calendar: calendar)
        #expect(result13)
        #expect(chat.foldedCount == 4)
        // A chat of one turn has nothing to fold.
        var one = self.chat(turns: 1)
        let result14 = one.foldIfNeeded(force: true, calendar: calendar)
        #expect(!result14)
    }

    @Test func theRecordStaysShort() {
        let long = String(repeating: "word ", count: 80)
        let turns = (1...40).map { AIChatFold.Turn(question: "Q\($0) " + long, answer: long) }
        var chat = AIChat(messages: (1...41).flatMap { turn($0) })
        chat.fold = AIChatFold(messageCount: 160, turns: turns)
        // Folding on cuts the oldest turns to the limit.
        let fold = AIChatFold.folding(chat, upTo: 164, calendar: calendar)
        #expect(fold.text(calendar: calendar).count <= AIChatFold.summaryLimit)
        #expect(fold.omitted > 0)
        #expect(fold.text(calendar: calendar).contains("earlier questions left out"))
        #expect(AIChatFold.shortened(long, to: 40).count <= 40)
        #expect(AIChatFold.shortened(long, to: 40).hasSuffix("…"))
    }

    @Test func storedChatsWithAndWithoutARecordRead() throws {
        var chat = chat(turns: AIChatFold.turnLimit + 1)
        let plain = try JSONDecoder().decode(AIChat.self, from: JSONEncoder().encode(chat))
        #expect(plain.fold == nil)
        #expect(!(String(data: try JSONEncoder().encode(chat), encoding: .utf8) ?? "").contains("\"fold\""))
        chat.foldIfNeeded(calendar: calendar)
        let back = try JSONDecoder().decode(AIChat.self, from: JSONEncoder().encode(chat))
        #expect(back.fold == chat.fold)
        #expect(back.requestHistory(calendar: calendar) == chat.requestHistory(calendar: calendar))
        // A record that no longer fits the messages is ignored.
        var broken = chat
        broken.fold?.messageCount = 3
        #expect(broken.foldedCount == 0)
        #expect(broken.requestHistory(calendar: calendar) == broken.messages)
    }

    @Test func aPreviewsOutcomeIsInTheRecord() throws {
        var chat = chat(turns: 1)
        let call = AIJSON.object([.init("type", "tool_use"), .init("id", "toolu_p"), .init("name", "propose_changes"),
                                  .init("input", .emptyObject)])
        chat.messages[1] = AIMessage(role: .assistant, content: [call])
        let outcome = AIAssistant.preview(AIAssistant.ProposalInput(AITestData.json("""
        {"note":"Friday","entries":[{"day":"2030-03-15","meal":"breakfast","food":"usda:08120","amount":60,"unit":"g"}]}
        """)), id: "toolu_p", world: AITestData.world(), calendar: calendar)
        var proposal = try #require(outcome.proposal)
        proposal.state = .confirmed
        chat.store(proposal)
        let turn = AIChatFold.turn(chat.messages[0..<4], proposals: chat.proposals, calendar: calendar)
        #expect(turn.outcomes == ["Preview: 1 entry on Fri 15 Mar – confirmed"])
    }
}

@Suite("Ask Nina: filling in vitamins and minerals")
struct AIFoodFillTests {
    let calendar = AITestData.calendar

    func preview(_ text: String) -> AIAssistant.ProposalOutcome {
        AIAssistant.preview(AIAssistant.ProposalInput(AITestData.json(text)), id: "toolu_f", world: AITestData.world(), calendar: calendar)
    }

    @Test func onlyMissingValuesAreFilledIn() throws {
        let outcome = preview("""
        {"note":"Vitamins for your usual foods","food_fills":[
        {"food":"usda:08120","per_100":{"fiber_g":9,"iron_mg":4.3,"magnesium_mg":138,"zinc_mg":3.6}},
        {"food":"usda:01999","per_100":{"calcium_mg":150,"vitamin_b12_ug":0.5,"sodium_mg":40}}]}
        """)
        let proposal = try #require(outcome.proposal)
        #expect(proposal.fills.count == 2)
        let oats = proposal.fills[0]
        // Oats has fiber: it stays as it is.
        #expect(oats.values[.fiber] == nil)
        #expect(oats.values[.iron] == 4.3)
        #expect(oats.values.known.count == 3)
        #expect(outcome.notes.contains { $0.contains("fiber is known already") })
        #expect(proposal.fills[1].isBuiltIn)
        #expect(AIAssistant.fillsTitle(proposal.fills) == "Fill in 6 values for Oats and Skyr, plain")
        #expect(AIAssistant.fillDetail(proposal.fills[1].values).contains("salt 0.1 g"))
        let selection = proposal.selection(calendar: calendar)
        #expect(selection.fills == 2)
        #expect(selection.filledValues == 6)
        #expect(AIAssistant.summary(selection, calendar: calendar) == "6 values filled in for 2 foods")
    }

    @Test func untrackedOutOfRangeAndUnknownAreLeftOut() throws {
        let outcome = preview("""
        {"note":"Fill","food_fills":[
        {"food":"usda:01999","per_100":{"protein_g":20,"vitamin_c_mg":-1,"iron_mg":900,"sugar_g":50,"zinc_mg":0.4}},
        {"food":"usda:99999","per_100":{"zinc_mg":1}},
        {"food":"recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B","per_100":{"zinc_mg":1}},
        {"food":"usda:01999","per_100":{"zinc_mg":1}}]}
        """)
        let proposal = try #require(outcome.proposal)
        #expect(proposal.fills.count == 1)
        #expect(proposal.fills[0].values.known == [.zinc])
        let notes = outcome.notes.joined(separator: "\n")
        #expect(notes.contains("protein can't be filled in"))
        #expect(notes.contains("below 0"))
        #expect(notes.contains("out of range"))
        // Sugar can't be more than the food's carbs (4 g).
        #expect(notes.contains("sugar"))
        #expect(notes.contains("\"usda:99999\" is not a food id"))
        #expect(notes.contains("Breakfast bowl is a saved meal or recipe"))
        #expect(notes.contains("listed twice"))
    }

    @Test func atMostTwentyFoods() {
        var foods: [String: FoodRecord] = [:]
        var fills: [AIAssistant.ProposalInput.Fill] = []
        for index in 1...25 {
            let ref = "usda:9\(String(format: "%04d", index))"
            foods[ref] = FoodRecord(ref: FoodRef(ref), name: "Food \(index)", nutrients: NutrientValues([.energy: 100]), source: .catalog)
            fills.append(.init(food: ref, per100: NutrientValues([.zinc: 1])))
        }
        let world = AIAssistant.ProposalWorld(today: AITestData.today, meals: MealSlot.defaults, language: .english, foods: foods, days: [:])
        let checked = AIAssistant.checkedFills(fills, world: world)
        #expect(checked.fills.count == AIAssistant.maxFills)
        #expect(checked.notes.count == 5)
    }

    @Test func aFillCanBeLeftOut() throws {
        var proposal = try #require(preview("""
        {"note":"Fill","food_fills":[{"food":"usda:01999","per_100":{"calcium_mg":150}}]}
        """).proposal)
        let id = proposal.fills[0].id
        proposal.setIncluded(id, false)
        #expect(proposal.appliedFills.isEmpty)
        #expect(proposal.selection(calendar: calendar).isEmpty)
        #expect(proposal.selection(calendar: calendar).leftOut.contains("the values for Skyr, plain"))
    }

    @Test func theEstimateLineInTheNotes() {
        let once = AIAssistant.estimateNote("From the market.", adding: [.zinc, .vitaminC])
        #expect(once == "From the market.\n✦ Estimated by Nina: zinc, Vitamin C (typical values from food tables – check them against the label)")
        let twice = AIAssistant.estimateNote(once, adding: [.calcium])
        #expect(twice.components(separatedBy: "\n").count == 2)
        #expect(AIAssistant.estimatedNutrients(inNotes: twice) == [.calcium, .zinc, .vitaminC])
        #expect(AIAssistant.estimateNote("", adding: [.iron]).hasPrefix(AIAssistant.estimatePrefix))
    }

    @Test func theFillsSchemaIsTheChatsOnly() {
        let input = AITestData.json("""
        {"note":"Fill","food_fills":[{"food":"usda:01999","per_100":{"calcium_mg":150,"folate_ug":10}}]}
        """)
        #expect(AISchemaCheck.problems(in: input, schema: AIAssistant.schema(of: .proposeChanges)).isEmpty)
        let wrong = AITestData.json("""
        {"note":"Fill","food_fills":[{"food":"usda:01999","per_100":{"energy_kcal":150}}]}
        """)
        #expect(!AISchemaCheck.problems(in: wrong, schema: AIAssistant.schema(of: .proposeChanges)).isEmpty)
        #expect(!AISchemaCheck.problems(in: input, schema: AIAssistant.proposalSchema).isEmpty)
    }
}

@Suite("Ask Nina: frequent foods and missing values")
struct AIFrequentFoodsTests {
    @Test func mostLoggedFirstWithWhatTheyLack() {
        let foods = [
            AIAssistant.FrequentFood(match: .init(record: AITestData.skyr, kind: .builtIn), count: 4),
            AIAssistant.FrequentFood(match: .init(record: AITestData.oats, kind: .builtIn), count: 9),
            AIAssistant.FrequentFood(match: .init(record: AITestData.bowl, kind: .meal), count: 6),
        ]
        let json = AIAssistant.frequentFoods(foods, limit: 20, missingOnly: false, language: .english)
        #expect(json["foods"]?[0]?["name"] == .string("Oats"))
        #expect(json["foods"]?[0]?["logged"] == .number(9))
        #expect(json["foods"]?[1]?["kind"] == .string("meal"))
        // A saved meal's values come from its foods: nothing to fill in.
        #expect(json["foods"]?[1]?["missing"] == nil)
        let oatsMissing = json["foods"]?[0]?["missing"]?.arrayValue ?? []
        #expect(!oatsMissing.contains(.string("fiber_g")))
        #expect(oatsMissing.contains(.string("vitamin_c_mg")))
        let onlyMissing = AIAssistant.frequentFoods(foods, limit: 1, missingOnly: true, language: .english)
        #expect(onlyMissing["foods"]?.arrayValue?.count == 1)
        #expect(AIAssistant.frequentFoods([], limit: 5, missingOnly: false, language: .english)["hint"] != nil)
        #expect(AIAssistant.frequentRequest(AITestData.json(#"{"limit":99}"#)).limit == AIAssistant.maxFrequentFoods)
        let plain = AIAssistant.frequentRequest(AITestData.json("{}"))
        #expect(plain.limit == AIAssistant.defaultFrequentFoods)
        #expect(!plain.missingOnly)
    }

    @Test func searchResultsNameWhatIsMissing() {
        let json = AIAssistant.foods([.init(record: AITestData.skyr, kind: .builtIn)], query: "skyr", language: .english)
        let missing = json["matches"]?[0]?["missing"]?.arrayValue ?? []
        #expect(missing.contains(.string("calcium_mg")))
        #expect(missing.count == AIAssistant.fillableNutrients.count)
        // Quick log's candidates stay as they were.
        #expect(AIAssistant.foodJSON(.init(record: AITestData.skyr, kind: .builtIn), language: .english)["missing"] == nil)
    }
}
