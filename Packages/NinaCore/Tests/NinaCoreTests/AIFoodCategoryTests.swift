import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

/// Round 10: a food the assistant defines names its category (Ask Nina's propose_changes and
/// quick log) – read leniently, checked, carried into the preview and the food Nina saves – and
/// the quick-log prompt that asks for it (version and fingerprint). Foods are made up.
@Suite("AI food categories")
struct AIFoodCategoryTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    @Test func theSchemaListsEveryCategory() throws {
        let food = try #require(AIAssistant.proposalSchema["properties"]?["foods"]?["items"])
        let category = try #require(food["properties"]?["category"])
        #expect(category["enum"]?.arrayValue?.compactMap(\.stringValue) == FoodCategory.allCases.map(\.rawValue))
        // Optional: the required list stays as it was.
        #expect(food["required"]?.arrayValue?.compactMap(\.stringValue) == ["key", "name", "per_100"])
        // The chat's propose_changes is the same schema with food_fills after it (Build 85).
        let chat = try #require(AIAssistant.schema(of: .proposeChanges)["properties"]?.members)
        let shared = try #require(AIAssistant.proposalSchema["properties"]?.members)
        #expect(Array(chat.dropLast()) == shared)
        #expect(chat.last?.key == "food_fills")
    }

    @Test func readingACategory() {
        #expect(AIAssistant.category("bread") == .bread)
        #expect(AIAssistant.category(" plantProtein ") == .plantProtein)
        #expect(AIAssistant.category("PLANTPROTEIN") == .plantProtein)
        #expect(AIAssistant.category("Bread & Bakery") == nil)
        #expect(AIAssistant.category("pastry") == nil)
        #expect(AIAssistant.category("") == nil)
        let input = AIAssistant.ProposalInput(AITestData.json("""
        {"note":"","foods":[{"key":"a","name":"Roll","category":"bread","per_100":{"energy_kcal":270,"protein_g":9,"carbs_g":52,"fat_g":2}},
        {"key":"b","name":"Thing","category":"spaceFood","per_100":{"energy_kcal":100,"protein_g":1,"carbs_g":1,"fat_g":1}},
        {"key":"c","name":"Plain","per_100":{"energy_kcal":100,"protein_g":1,"carbs_g":1,"fat_g":1}}]}
        """))
        #expect(input.foods.map(\.category) == [.bread, nil, nil])
    }

    @Test func thePreviewAndTheSavedFoodKeepIt() throws {
        let input = AIAssistant.ProposalInput(AITestData.json("""
        {"note":"","foods":[{"key":"t1","name":"Tofu, smoked","category":"plantProtein","per_100":{"energy_kcal":150,"protein_g":16,"carbs_g":2,"fat_g":9}}],
        "entries":[{"day":"\(today.rawValue)","meal":"dinner","food":"t1","amount":100,"unit":"g"}]}
        """))
        let outcome = AIAssistant.preview(input, id: "c", world: AITestData.world(), calendar: calendar)
        let proposal = try #require(outcome.proposal)
        #expect(proposal.foods.first?.category == .plantProtein)
        #expect(proposal.foods.first?.record.category == .plantProtein)
        #expect(proposal.days.first?.groups.first?.items.first?.category == "plantProtein")
        // Without one: "Other", as before.
        let plain = AIProposal.NewFood(id: "x", name: "X", per100: NutrientValues([.energy: 10]))
        #expect(plain.category == nil)
        #expect(plain.record.category == .other)
    }

    @Test func quickLogDropsACategoryNinaDoesntHave() throws {
        let answer = """
        {"note":"","foods":[{"key":"k1","name":"Roll","category":"pastry","per_100":{"energy_kcal":290,"protein_g":11,"carbs_g":42,"fat_g":8}},
        {"key":"k2","name":"Soup","category":"DISHES","unit":"ml","per_100":{"energy_kcal":40,"protein_g":2,"carbs_g":5,"fat_g":1}}],
        "entries":[{"day":"\(today.rawValue)","meal":"lunch","food":"k1","amount":80,"unit":"g"}]}
        """
        guard case .proposal(let input) = AIQuickLog.parse(answer) else {
            Issue.record("not read: \(AIQuickLog.parse(answer))")
            return
        }
        #expect(input.foods.map(\.category) == [nil, .dishes])
        // The chat's tool check still names a wrong one (the model tries again).
        let problems = AISchemaCheck.problems(in: AITestData.json(answer), schema: AIAssistant.proposalSchema)
        #expect(problems.contains { $0.contains("category") })
        // Cleaning leaves an answer without categories exactly as it was.
        let plain = AITestData.json(#"{"note":"","foods":[{"key":"a","name":"A","per_100":{"energy_kcal":1,"protein_g":0,"carbs_g":0,"fat_g":0}}]}"#)
        #expect(AIAssistant.withKnownCategories(plain) == plain)
        #expect(AIAssistant.withKnownCategories(.string("x")) == .string("x"))
    }

    @Test func theDemoAnswerNamesCategories() {
        let answer = AIQuickLog.demoAnswer(text: "Kürbiskernweckerl und ein Verlängerter", day: today, meal: "breakfast")
        guard case .proposal(let input) = AIQuickLog.parse(answer) else {
            Issue.record("the demo answer didn't read")
            return
        }
        #expect(input.foods.map(\.category) == [.bread, .beverages])
    }

    @Test func olderStoredProposalsStillRead() throws {
        // A chat saved before round 10: no "category" on foods, no "customNutrients" on items.
        let food = #"{"id":"f1","name":"Roll","nameDE":"","brand":"","unit":"g","per100":{"energy":270},"servings":[],"isEstimate":true,"isIncluded":true}"#
        let decoded = try JSONDecoder().decode(AIProposal.NewFood.self, from: Data(food.utf8))
        #expect(decoded.category == nil)
        let item = #"{"id":"e1","name":"Roll","brand":"","food":"new:f1","category":"other","amount":{"quantity":1,"unitLabel":"g","unitAmount":1,"baseUnit":"g"},"nutrients":{"energy":270},"status":"eaten","isEstimate":true,"isIncluded":true}"#
        let read = try JSONDecoder().decode(AIProposal.Item.self, from: Data(item.utf8))
        #expect(read.customNutrients == nil)
        // And a new one round-trips.
        var copy = read
        copy.customNutrients = NutrientValues([.energy: 300])
        let back = try JSONDecoder().decode(AIProposal.Item.self, from: JSONEncoder().encode(copy))
        #expect(back.customNutrients?.energy == 300)
    }

    @Test func theQuickLogPromptAsksForIt() {
        let text = AIQuickLog.systemText
        #expect(text.contains("its category when one fits"))
        #expect(text.contains("\"category\""))
        #expect(AIAssistant.system.joined(separator: "\n").contains("its category when one fits"))
        // Changed on purpose: raise `promptVersion` and pin the new fingerprint.
        #expect(AIQuickLog.promptVersion == 3)
        let fingerprint = ExchangeHash.hex(text)
        #expect(fingerprint == Self.quickLogFingerprint, "quick log prompt changed: \(fingerprint), \(text.utf8.count) bytes")
    }

    /// `ExchangeHash.hex(AIQuickLog.systemText)` of prompt version 3.
    static let quickLogFingerprint = "23433738ad273ec9"
}
