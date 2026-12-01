import Foundation
import Testing
@testable import NinaCore

// A check-in change another device's plan save replaced (coach-11): when Today may say "Your
// +100 kcal didn't stick". Made-up plan and dates.

/// Mon 2030-01-07 09:00 UTC, when the phase started.
private let phaseStartedAt = Date(timeIntervalSince1970: 1_894_006_800)

private func syncDay(_ raw: String) -> DayKey { DayKey(raw)! }

private var syncUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private enum SyncFixture {
    static let gym = DailyTargets(energy: 2500, protein: 150, carbs: 300, fat: 75)
    static let rest = DailyTargets(energy: 2300, protein: 150, carbs: 250, fat: 75)
    static let profile = DailyTargets(energy: 2200, protein: 120, carbs: 250, fat: 70)
    /// Monday's check-in, applied at 10:00.
    static let checkInDay = syncDay("2030-02-04")
    static let appliedAt = Date(timeIntervalSince1970: 1_896_429_600) // 2030-02-04 10:00 UTC

    static func plan(pauses: [CoachPlan.Pause] = []) -> CoachPlan {
        CoachPlan(
            dayTypes: [.init(id: "gym", name: "Gym", schedule: .fixed, weekdays: Weekdays([1, 3, 5])),
                       .init(id: "rest", name: "Rest", schedule: .default)],
            phases: [.init(id: "1", name: "Lean gain", goal: .gain, start: syncDay("2030-01-07"), rateMin: 0.1, rateMax: 0.2,
                           startedAt: phaseStartedAt, status: .active,
                           revisions: [.init(from: syncDay("2030-01-07"), baseline: rest, byType: ["gym": gym, "rest": rest],
                                             reason: "import")]),
                     .init(id: "2", name: "Cut", goal: .lose, start: syncDay("2030-06-03"))],
            pauses: pauses
        )
    }

    /// The plan after "Apply from tomorrow" with `delta`.
    static func applied(_ delta: Double = 100) -> CoachPlan {
        CheckInEngine.applying(delta, to: plan(), from: checkInDay.adding(days: 1, calendar: syncUTC), weightKg: 75,
                               fallback: profile)
    }

    static func checkIn(day: DayKey = checkInDay, decision: CheckInDecision? = .applied, delta: Double? = 100,
                        phase: String = "1", savedAt: Date = appliedAt) -> CheckInEngine.SavedCheckIn {
        CheckInEngine.SavedCheckIn(snapshot: CheckInSnapshot(day: day, deltaKcal: delta, verdict: .slower, decision: decision,
                                                             phaseID: phase),
                                   savedAt: savedAt)
    }
}

@Suite("A check-in change that didn't stick")
struct MissingCheckInChangeTests {
    /// Wednesday, two hours after Monday's Apply, with the plan another device saved five minutes
    /// after it (without the change).
    private func missing(plan: CoachPlan = SyncFixture.plan(), checkIns: [CheckInEngine.SavedCheckIn] = [SyncFixture.checkIn()],
                         today: DayKey = syncDay("2030-02-06"), now: Date = SyncFixture.appliedAt.addingTimeInterval(7_200),
                         planSavedAt: Date? = SyncFixture.appliedAt.addingTimeInterval(300),
                         versions: [CheckInEngine.ReplacedPlan] = []) -> CheckInEngine.MissingChange? {
        CheckInEngine.missingApplied(plan: plan, checkIns: checkIns, today: today, now: now, planSavedAt: planSavedAt,
                                     calendar: syncUTC) { (since: Date) -> [CheckInEngine.ReplacedPlan] in
            versions.filter { $0.replacedAt >= since }
        }
    }

    @Test func aReplacedApplyIsFound() throws {
        let found = try #require(missing())
        #expect(found.delta == 100)
        #expect(found.checkIn.day == SyncFixture.checkInDay)
        #expect(found.id == "2030-02-04+100")
        // An edited change, and a lower one.
        let edited = missing(checkIns: [SyncFixture.checkIn(decision: .edited, delta: -150)])
        #expect(edited?.delta == -150)
        #expect(edited?.id == "2030-02-04-150")
    }

    @Test func nothingIsMissingWhenThePlanHasTheChange() {
        #expect(missing(plan: SyncFixture.applied()) == nil)
        // Apply Again (the same apply from tomorrow, Thursday) makes the card go.
        let again = CheckInEngine.applying(100, to: SyncFixture.plan(), from: syncDay("2030-02-07"), weightKg: 75,
                                           fallback: SyncFixture.profile)
        #expect(missing(plan: again) == nil)
        // Any targets from the check-in day on are a newer decision (an edit, a calculation).
        var edited = SyncFixture.plan()
        edited.phases[0].revisions.append(.init(from: SyncFixture.checkInDay, baseline: SyncFixture.gym, reason: "edit"))
        #expect(missing(plan: edited) == nil)
    }

    @Test func onlyWhenItIsCertain() {
        // Too soon: the plan from the same save may still be on its way.
        #expect(missing(now: SyncFixture.appliedAt.addingTimeInterval(1_800)) == nil)
        #expect(missing(now: SyncFixture.appliedAt.addingTimeInterval(3_600)) != nil)
        // The plan wasn't saved after the check-in (the plan of that save hasn't arrived yet).
        #expect(missing(planSavedAt: SyncFixture.appliedAt.addingTimeInterval(-0.01)) == nil)
        #expect(missing(planSavedAt: SyncFixture.appliedAt.addingTimeInterval(0.5)) == nil)
        #expect(missing(planSavedAt: nil) == nil)
        // Kept, no decision, or no change.
        #expect(missing(checkIns: [SyncFixture.checkIn(decision: .kept)]) == nil)
        #expect(missing(checkIns: [SyncFixture.checkIn(decision: nil)]) == nil)
        #expect(missing(checkIns: [SyncFixture.checkIn(delta: nil)]) == nil)
        #expect(missing(checkIns: [SyncFixture.checkIn(delta: 0.4)]) == nil)
    }

    @Test func onlyTheLatestCheckInOfTheRunningPhase() {
        // A later check-in (any decision) judged the targets as they were.
        let next = SyncFixture.checkIn(day: syncDay("2030-02-11"), decision: nil, delta: nil,
                                       savedAt: SyncFixture.appliedAt.addingTimeInterval(7 * 86_400))
        #expect(missing(checkIns: [SyncFixture.checkIn(), next], today: syncDay("2030-02-12"),
                        now: SyncFixture.appliedAt.addingTimeInterval(8 * 86_400)) == nil)
        // An older applied check-in under a later kept one doesn't count either.
        let older = SyncFixture.checkIn(day: syncDay("2030-01-28"), savedAt: SyncFixture.appliedAt.addingTimeInterval(-7 * 86_400))
        #expect(missing(checkIns: [older, SyncFixture.checkIn(decision: .kept)]) == nil)
        // A check-in of another phase, a paused plan, a phase that isn't running.
        #expect(missing(checkIns: [SyncFixture.checkIn(phase: "2")]) == nil)
        #expect(missing(plan: SyncFixture.plan(pauses: [.init(start: syncDay("2030-02-06"), reason: .holiday)])) == nil)
        var ended = SyncFixture.plan()
        ended.phases[0].status = .done
        ended.phases[0].end = syncDay("2030-02-05")
        #expect(missing(plan: ended) == nil)
        // Two weeks on, the card is gone (the next check-in decides).
        #expect(missing(today: syncDay("2030-02-18"), now: SyncFixture.appliedAt.addingTimeInterval(14 * 86_400)) != nil)
        #expect(missing(today: syncDay("2030-02-19"), now: SyncFixture.appliedAt.addingTimeInterval(15 * 86_400)) == nil)
    }

    @Test func aChangeTakenOutOnPurposeIsNotMissing() {
        // The plan with the change was replaced after the check-in on a device that had it (an
        // older version restored, the change edited away): not a sync loss.
        let withChange = CheckInEngine.ReplacedPlan(replacedAt: SyncFixture.appliedAt.addingTimeInterval(1_200),
                                                    encoded: SyncFixture.applied().encoded)
        #expect(missing(versions: [withChange]) == nil)
        // The other device's own earlier version (without the change), and versions from before
        // the check-in, don't count.
        let stale = CheckInEngine.ReplacedPlan(replacedAt: SyncFixture.appliedAt.addingTimeInterval(300),
                                               encoded: SyncFixture.plan().encoded)
        let before = CheckInEngine.ReplacedPlan(replacedAt: SyncFixture.appliedAt.addingTimeInterval(-60),
                                                encoded: SyncFixture.applied().encoded)
        #expect(missing(versions: [stale, before]) != nil)

        // The versions are read only when everything else says the change is missing.
        var asked = 0
        _ = CheckInEngine.missingApplied(plan: SyncFixture.applied(), checkIns: [SyncFixture.checkIn()], today: syncDay("2030-02-06"),
                                         now: SyncFixture.appliedAt.addingTimeInterval(7_200),
                                         planSavedAt: SyncFixture.appliedAt.addingTimeInterval(300),
                                         calendar: syncUTC) { (_: Date) -> [CheckInEngine.ReplacedPlan] in
            asked += 1
            return []
        }
        #expect(asked == 0)
    }
}
