import Foundation
import Testing
@testable import NinaCore

// Round 7 performance: what the app reads from the store is kept for one store generation
// (`GenerationCache`, used by the app's `StoreReads`). Every save and every change from another
// device moves the generation on, so a read after a change is never an old one.

@Suite("Round 7: values kept for one store generation")
struct GenerationCacheTests {
    @Test("Asked again in the same generation, the kept value comes back")
    func sameGenerationHits() {
        let cache = GenerationCache<String, [Int]>()
        var reads = 0
        func weights() -> [Int] {
            cache.value(for: "weights", generation: 1) { reads += 1; return [72, 73] }
        }
        #expect(weights() == [72, 73])
        #expect(weights() == [72, 73])
        #expect(reads == 1)
        #expect(cache.builds == 1)
        #expect(cache.generation == 1)
        #expect(cache.cached("weights", generation: 1) == [72, 73])
    }

    @Test("A new generation drops every kept value")
    func newGenerationDropsAll() {
        let cache = GenerationCache<String, Int>()
        _ = cache.value(for: "a", generation: 1) { 1 }
        _ = cache.value(for: "b", generation: 1) { 2 }
        #expect(cache.count == 2)
        // A save moved the generation on: the next read builds again, and "b" is gone too.
        #expect(cache.value(for: "a", generation: 2) { 10 } == 10)
        #expect(cache.count == 1)
        #expect(cache.cached("b", generation: 2) == nil)
        #expect(cache.cached("a", generation: 1) == nil)
        #expect(cache.builds == 3)
        // An older generation (another reader that started earlier) never gets a newer value.
        #expect(cache.value(for: "a", generation: 1) { 1 } == 1)
        #expect(cache.generation == 1)
    }

    @Test("Different keys are kept side by side")
    func keysAreSeparate() {
        let cache = GenerationCache<String, String>()
        #expect(cache.value(for: "checkIn", generation: 5) { "marks" } == "marks")
        #expect(cache.value(for: "phase", generation: 5) { "decisions" } == "decisions")
        #expect(cache.value(for: "checkIn", generation: 5) { "other" } == "marks")
        #expect(cache.builds == 2)
    }

    @Test("A read inside a build is kept; a build that saw a newer generation isn't")
    func nestedReads() {
        let cache = GenerationCache<String, Int>()
        // Settings read the day-type marks while they are built: both are kept.
        let settings = cache.value(for: "settings", generation: 3) {
            cache.value(for: "marks", generation: 3) { 4 } + 1
        }
        #expect(settings == 5)
        #expect(cache.cached("settings", generation: 3) == 5)
        #expect(cache.cached("marks", generation: 3) == 4)
        // A build that saved meanwhile (a duplicate profile merged): the generation moved on, so
        // what was built from the old one isn't kept under the new one.
        let merged = cache.value(for: "profile", generation: 4) {
            _ = cache.value(for: "marks", generation: 5) { 6 }
            return 7
        }
        #expect(merged == 7)
        #expect(cache.generation == 5)
        #expect(cache.cached("profile", generation: 5) == nil)
        #expect(cache.cached("marks", generation: 5) == 6)
    }

    @Test("Forgetting everything")
    func removeAll() {
        let cache = GenerationCache<Int, Int>()
        _ = cache.value(for: 1, generation: 1) { 1 }
        cache.removeAll()
        #expect(cache.count == 0)
        #expect(cache.generation == nil)
        #expect(cache.cached(1, generation: 1) == nil)
    }
}
