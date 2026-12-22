import Foundation
import Testing
@testable import NinaCore

// Made-up patterns: only the id, the sign and the strength matter here.

private func pattern(_ id: String, positive: Bool, strength: Double, kind: NutritionPatterns.Kind = .weekendEnergy) -> NutritionPatterns.Pattern {
    NutritionPatterns.Pattern(id: id, kind: kind, isPositive: positive, title: "Title \(id)", finding: "Finding \(id).",
                              suggestion: "Suggestion \(id).", strength: strength, evidenceDays: [])
}

private let steadyWeekends = pattern("weekendEnergy", positive: true, strength: 0.6)
private let higherWeekends = pattern("weekendEnergy", positive: false, strength: 0.6)
private let lateEating = pattern("lateEating", positive: false, strength: 0.8, kind: .lateEating)
private let fiber = pattern("fiberDays", positive: true, strength: 0.4, kind: .fiberDays)
private let restDays = pattern("dayTypeAdherence.rest", positive: true, strength: 0.4, kind: .dayTypeAdherence)

private func result(_ patterns: [NutritionPatterns.Pattern], countedDays: Int = 40) -> NutritionPatterns.Result {
    NutritionPatterns.Result(positive: patterns.filter(\.isPositive), negative: patterns.filter { !$0.isPositive },
                             countedDays: countedDays)
}

@Suite("Pattern news")
struct PatternNewsTests {
    @Test func theKeyIsTheIdAndItsSign() {
        #expect(PatternNews.key(steadyWeekends) == "weekendEnergy+")
        #expect(PatternNews.key(higherWeekends) == "weekendEnergy-")
        #expect(PatternNews.key(restDays) == "dayTypeAdherence.rest+")
        #expect(PatternNews.storageKey == "nina.patterns.told")
    }

    @Test func theNewsIsTheStrongestNotToldYet() {
        let patterns = [fiber, steadyWeekends, lateEating]
        #expect(PatternNews.news(patterns: patterns, told: []) == lateEating)
        #expect(PatternNews.news(patterns: patterns, told: ["lateEating-"]) == steadyWeekends)
        #expect(PatternNews.news(patterns: patterns, told: ["lateEating-", "weekendEnergy+"]) == fiber)
        #expect(PatternNews.news(patterns: patterns, told: ["lateEating-", "weekendEnergy+", "fiberDays+"]) == nil)
        #expect(PatternNews.news(patterns: [], told: []) == nil)
    }

    @Test func onATieWorthALookComesFirstThenTheId() {
        #expect(PatternNews.news(patterns: [steadyWeekends, higherWeekends], told: []) == higherWeekends)
        #expect(PatternNews.news(patterns: [higherWeekends, steadyWeekends], told: []) == higherWeekends)
        // Both good news, as strong: by id.
        #expect(PatternNews.news(patterns: [restDays, fiber], told: []) == restDays)
        #expect(PatternNews.news(patterns: [fiber, restDays], told: []) == restDays)
    }

    /// The same pattern turning from good news into worth a look is news again.
    @Test func aFlippedSignIsNewsAgain() {
        let told = PatternNews.telling(steadyWeekends, told: [])
        #expect(PatternNews.news(patterns: [steadyWeekends], told: told) == nil)
        #expect(PatternNews.news(patterns: [higherWeekends], told: told) == higherWeekends)
        #expect(PatternNews.isTold(steadyWeekends, told: told))
        #expect(!PatternNews.isTold(higherWeekends, told: told))
    }

    @Test func tellingAddsTheKey() {
        let once = PatternNews.telling(lateEating, told: ["fiberDays+"])
        #expect(once == ["fiberDays+", "lateEating-"])
        #expect(PatternNews.telling(lateEating, told: once) == once)
    }

    /// A pattern that went away and comes back is news again.
    @Test func goneKeysAreForgotten() {
        let told: Set<String> = ["lateEating-", "weekendEnergy+", "fiberDays+"]
        let kept = PatternNews.remembered(told: told, current: [lateEating, higherWeekends])
        #expect(kept == ["lateEating-"])
        #expect(PatternNews.remembered(told: told, current: []) == [])
        #expect(PatternNews.news(patterns: [lateEating, fiber], told: kept) == fiber)
    }

    /// Too few days to look for patterns: nothing is forgotten (and nothing is news).
    @Test func aThinResultForgetsNothing() {
        let told: Set<String> = ["lateEating-", "weekendEnergy+"]
        let thin = NutritionPatterns.Result(countedDays: NutritionPatterns.minimumDays - 1)
        #expect(thin.isThin)
        #expect(PatternNews.remembered(told: told, result: thin) == told)
        #expect(PatternNews.seen(thin, told: told) == told)
        #expect(PatternNews.news(result: thin, told: []) == nil)
        // Worked out, nothing stands out: the patterns are gone, so are their keys.
        let steady = result([], countedDays: 30)
        #expect(!steady.isThin)
        #expect(PatternNews.remembered(told: told, result: steady) == [])
        // Worked out with patterns.
        let found = result([lateEating, fiber])
        #expect(PatternNews.remembered(told: told, result: found) == ["lateEating-"])
        #expect(PatternNews.news(result: found, told: told) == fiber)
    }

    /// The Patterns page tells about everything it shows and forgets what's gone.
    @Test func thePageTellsAboutAllItShows() {
        let found = result([lateEating, fiber, steadyWeekends])
        let after = PatternNews.seen(found, told: ["vegetableDays+"])
        #expect(after == ["lateEating-", "fiberDays+", "weekendEnergy+"])
        #expect(PatternNews.news(result: found, told: after) == nil)
    }

    @Test func storedAsASortedJSONArray() {
        let told: Set<String> = ["weekendEnergy-", "dayTypeAdherence.rest+", "lateEating-"]
        let text = PatternNews.encoded(told)
        #expect(text == "[\"dayTypeAdherence.rest+\",\"lateEating-\",\"weekendEnergy-\"]")
        #expect(PatternNews.decoded(text) == told)
        #expect(PatternNews.encoded([]) == "[]")
        #expect(PatternNews.decoded("[]") == [])
    }

    @Test func unreadableStoredTextIsNothingTold() {
        #expect(PatternNews.decoded("") == [])
        #expect(PatternNews.decoded("weekendEnergy+") == [])
        #expect(PatternNews.decoded("{\"a\":1}") == [])
        #expect(PatternNews.decoded("[1,2]") == [])
        #expect(PatternNews.decoded("[\"\",\"fiberDays+\"]") == ["fiberDays+"])
    }
}
