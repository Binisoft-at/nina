import Foundation
import Testing
@testable import NinaCore

/// Round 9: foods Nina made in Log Food are marked "ai" until someone edits them.
@Suite("Food source")
struct FoodSourceTests {
    @Test func madeByNinaIsAi() throws {
        #expect(FoodSource.ai.rawValue == "ai")
        #expect(FoodSource(rawValue: "ai") == .ai)
        let data = try JSONEncoder().encode([FoodSource.ai])
        #expect(String(decoding: data, as: UTF8.self) == #"["ai"]"#)
        #expect(try JSONDecoder().decode([FoodSource].self, from: data) == [.ai])
    }

    @Test func editingMakesItYours() {
        #expect(FoodSource.ai.afterEdit == .custom)
        for source in [FoodSource.catalog, .custom, .barcode, .imported, .recipe] {
            #expect(source.afterEdit == source)
        }
    }

    /// The store reads an unknown raw value (a newer Nina's) as custom, as older builds read "ai".
    @Test func anUnknownSourceReadsAsCustom() {
        #expect((FoodSource(rawValue: "future") ?? .custom) == .custom)
        #expect((FoodSource(rawValue: "import") ?? .custom) == .imported)
    }
}
