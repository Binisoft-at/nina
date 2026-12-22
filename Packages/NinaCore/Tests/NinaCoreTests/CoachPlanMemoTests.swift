import Foundation
import Testing
@testable import NinaCore

// Round 7 performance: the stored plan and the synced settings are decoded once per text, not on
// every settings read (`CoachPlan.decoded`, `SyncedSettings.decoded`, `RecentMemo`). Made-up
// plans: 2,200–2,900 kcal, days in 2030.

private func memoDay(_ raw: String) -> DayKey { DayKey(raw)! }

/// A plan the size of a year of coaching: day types, many phases with revisions, checks, pauses
/// and notes.
private func largePlan(seed: Int = 0) -> CoachPlan {
    let rest = DailyTargets(energy: 2400 + Double(seed), protein: 160, carbs: 255, fat: 80, fiber: 30, water: 2500)
    let gym = DailyTargets(energy: 2900 + Double(seed), protein: 160, carbs: 380, fat: 80, fiber: 30, water: 2500)
    var phases: [CoachPlan.Phase] = []
    var start = memoDay("2030-01-07")
    for index in 0..<12 {
        let revisions = (0..<6).map { step -> CoachPlan.Revision in
            CoachPlan.Revision(from: start.adding(days: step * 14), baseline: rest, byType: ["gym": gym, "rest": rest])
        }
        phases.append(CoachPlan.Phase(id: "p\(index)", name: "Phase \(index)", goal: index.isMultiple(of: 2) ? .gain : .lose,
                                      start: start, rateMin: 0.15, rateMax: 0.25, revisions: revisions))
        start = start.adding(days: 84)
    }
    let checks = (0..<8).map { CoachPlan.Check(id: "c\($0)", name: "Check \($0)") }
    return CoachPlan(dayTypes: [
        CoachPlan.DayType(id: "gym", name: "Gym", schedule: .fixed, weekdays: Weekdays([1, 3, 5])),
        CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default),
    ], phases: phases, checks: checks, notes: (0..<20).map { "Note \($0): eat enough protein at every meal." })
}

@Suite("Round 7: the plan and the synced settings are decoded once per text")
struct CoachPlanMemoTests {
    @Test("The same text gives an equal plan, decoded once")
    func sameTextDecodesOnce() {
        let memo = RecentMemo<String, CoachPlan>(capacity: 4)
        let text = largePlan().encoded
        let first = CoachPlan.decoded(text, in: memo)
        let again = CoachPlan.decoded(String(text), in: memo)
        #expect(first == again)
        #expect(first == CoachPlan(encoded: text))
        #expect(memo.buildCount == 1)
        // The shared memo gives the same as decoding.
        #expect(CoachPlan.decoded(text) == CoachPlan(encoded: text))
    }

    @Test("A changed text decodes anew; an empty one is an empty plan without a decode")
    func changedTextDecodesAgain() {
        let memo = RecentMemo<String, CoachPlan>(capacity: 4)
        let one = largePlan(seed: 0).encoded
        let two = largePlan(seed: 10).encoded
        #expect(one != two)
        let first = CoachPlan.decoded(one, in: memo)
        let second = CoachPlan.decoded(two, in: memo)
        #expect(first != second)
        #expect(second.phases.first?.revisions.first?.baseline?.energy == 2410)
        #expect(memo.buildCount == 2)
        // Back to the first text (an Undo): still kept.
        #expect(CoachPlan.decoded(one, in: memo) == first)
        #expect(memo.buildCount == 2)
        #expect(CoachPlan.decoded("", in: memo) == CoachPlan())
        #expect(memo.buildCount == 2)
        // A broken text is an empty plan, as `init(encoded:)` reads it.
        #expect(CoachPlan.decoded("{broken", in: memo) == CoachPlan())
    }

    @Test("A value handed out is a copy: changing it doesn't change the kept plan")
    func copiesAreIndependent() {
        let memo = RecentMemo<String, CoachPlan>(capacity: 4)
        let text = largePlan().encoded
        var plan = CoachPlan.decoded(text, in: memo)
        plan.notes = []
        #expect(CoachPlan.decoded(text, in: memo).notes.count == 20)
    }

    @Test("Synced settings: the same text decodes once, a new one anew")
    func syncedSettings() {
        let memo = RecentMemo<String, SyncedSettings>(capacity: 4)
        let off = #"{"thaliaDeliver":false,"v":1}"#
        let on = #"{"thaliaDeliver":true,"v":1}"#
        #expect(SyncedSettings.decoded(off, in: memo).thaliaDeliver == false)
        #expect(SyncedSettings.decoded(off, in: memo) == SyncedSettings(encoded: off))
        #expect(memo.buildCount == 1)
        #expect(SyncedSettings.decoded(on, in: memo).thaliaDeliver == true)
        #expect(memo.buildCount == 2)
        #expect(SyncedSettings.decoded("", in: memo) == SyncedSettings())
        #expect(SyncedSettings.decoded(off) == SyncedSettings(encoded: off))
    }

    @Test("Many threads at once read the same plans")
    func concurrentReads() {
        let memo = RecentMemo<String, CoachPlan>(capacity: 4)
        let texts = (0..<3).map { largePlan(seed: $0).encoded }
        let expected = texts.map { CoachPlan(encoded: $0) }
        let lock = NSLock()
        var mismatches = 0
        DispatchQueue.concurrentPerform(iterations: 200) { index in
            let pick = index % texts.count
            let plan = CoachPlan.decoded(texts[pick], in: memo)
            if plan != expected[pick] {
                lock.lock()
                mismatches += 1
                lock.unlock()
            }
        }
        #expect(mismatches == 0)
        #expect(memo.count == 3)
        // Two threads may decode the same text at once at the start; after that it is kept.
        #expect(memo.buildCount <= 200)
        let before = memo.buildCount
        for text in texts { _ = CoachPlan.decoded(text, in: memo) }
        #expect(memo.buildCount == before)
    }

    @Test("1,000 reads of a large plan take a moment, not a decode each")
    func thousandReadsAreFast() {
        let memo = RecentMemo<String, CoachPlan>(capacity: 4)
        let text = largePlan().encoded
        let started = Date()
        var phases = 0
        for _ in 0..<1_000 { phases += CoachPlan.decoded(text, in: memo).phases.count }
        let elapsed = Date().timeIntervalSince(started)
        #expect(phases == 12_000)
        #expect(memo.buildCount == 1)
        // A decode of this plan takes milliseconds on the CI machine; 1,000 of them would take
        // seconds. Generous bound.
        #expect(elapsed < 1.5, "1,000 reads took \(elapsed) s")
    }
}

@Suite("Round 7: the last few values of a memo")
struct RecentMemoTests {
    @Test("The least recently used value goes when the memo is full")
    func leastRecentlyUsedGoes() {
        let memo = RecentMemo<Int, String>(capacity: 3)
        var calls = 0
        func value(_ input: Int) -> String {
            memo.value(for: input) { calls += 1; return "v\($0)" }
        }
        #expect(value(1) == "v1")
        #expect(value(2) == "v2")
        #expect(value(3) == "v3")
        #expect(calls == 3)
        // 1 is used again, so 2 is the least recent when 4 comes.
        #expect(value(1) == "v1")
        #expect(value(4) == "v4")
        #expect(calls == 4)
        #expect(memo.count == 3)
        #expect(memo.lookUp(2) == nil)
        #expect(memo.lookUp(1) == "v1")
        #expect(value(2) == "v2")
        #expect(calls == 5)
        #expect(memo.buildCount == 5)
    }

    @Test("A capacity below one keeps one value")
    func smallestCapacity() {
        let memo = RecentMemo<String, Int>(capacity: 0)
        #expect(memo.capacity == 1)
        #expect(memo.value(for: "a") { $0.count } == 1)
        #expect(memo.value(for: "bb") { $0.count } == 2)
        #expect(memo.count == 1)
        #expect(memo.lookUp("a") == nil)
    }
}
