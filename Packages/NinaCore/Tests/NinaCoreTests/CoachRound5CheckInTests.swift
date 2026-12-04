import Foundation
import Testing
@testable import NinaCore

// Round 5 check-in fixes. Made-up plan: a lean gain at +0.15 to +0.25 kg a week on 2,600 kcal
// from Mon 2030-01-07, a cut planned after it.

private var r5cUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func r5cDay(_ raw: String) -> DayKey { DayKey(raw)! }

private let r5cGain = DailyTargets(energy: 2600, protein: 160, carbs: 330, fat: 80, fiber: 30, water: 2500)
private let r5cCut = DailyTargets(energy: 2100, protein: 170, carbs: 215, fat: 65, fiber: 30, water: 2500)

/// The gain running since 7 Jan; the cut planned (not started).
private func r5cPlan() -> CoachPlan {
    let started = Date(timeIntervalSince1970: 1_893_974_400) // 2030-01-07
    return CoachPlan(phases: [
        CoachPlan.Phase(id: "1", name: "Lean gain", goal: .gain, start: r5cDay("2030-01-07"), rateMin: 0.15, rateMax: 0.25,
                        startedAt: started, status: .active,
                        revisions: [CoachPlan.Revision(from: r5cDay("2030-01-07"), baseline: r5cGain)]),
        CoachPlan.Phase(id: "2", name: "Fat loss", goal: .lose, start: r5cDay("2030-05-06"), rateMin: 0.3, rateMax: 0.5,
                        revisions: []),
    ])
}

/// A check-in on `day` whose rate (+0.05 kg a week) is below the gain's range, judged twice.
private func r5cInput(day: DayKey, plan: CoachPlan) -> CheckInInput {
    var earlier = CheckInSnapshot(day: day.adding(days: -7, calendar: r5cUTC))
    earlier.deviation = .below
    earlier.phaseID = "1"
    return CheckInInput(day: day, plan: plan, fallback: r5cGain, rate: 0.05, windowDays: 21, weighIns: 18, weightKg: 76,
                        countedDays: 21, loggedDays: 21, averageIntake: 2600, averageTarget: 2600, history: [earlier])
}

@Suite("Round 5: a new phase never takes a deleted phase's id")
struct CoachRound5PhaseIDTests {
    @Test("Ids are never reused, also of phases only the records remember")
    func newIDs() {
        var plan = r5cPlan()
        #expect(PlanEdits.newPhaseID(in: plan) == "3")
        // Phase 2 deleted: its check-ins and decisions still name it.
        plan.phases.removeLast()
        #expect(PlanEdits.newPhaseID(in: plan) == "2")
        #expect(PlanEdits.newPhaseID(in: plan, used: ["2", "2", ""]) == "3")
        #expect(PlanEdits.newPhaseID(in: plan, used: ["7", "x"]) == "8")
        #expect(PlanEdits.newPhaseID(in: CoachPlan()) == "1")
    }

    @Test("Check-ins and review decisions from before a phase started don't count for it")
    func recordsOfAnOlderPhaseWithTheSameID() {
        // Phase "1" was deleted and added again from 4 Mar; the old phase "1" saved check-ins in February.
        var plan = r5cPlan()
        plan.phases[0].start = r5cDay("2030-03-04")
        let day = r5cDay("2030-03-25")
        var old = CheckInSnapshot(day: r5cDay("2030-02-25"))
        old.deviation = .below
        old.phaseID = "1"
        var input = r5cInput(day: day, plan: plan)
        input.history = [old]
        input.windowDays = 21
        let result = CheckInEngine.evaluate(input, calendar: r5cUTC)
        #expect(result.outsideInARow == 1)
        #expect(result.rule == .confirming)
        let rate = WeightSignal.Rate(window: .init(start: r5cDay("2030-03-05"), end: day), kilogramsPerWeek: 0.05, weighIns: 18,
                                     tagged: 0, spanDays: 21)
        let line = WeightSignal.statusLine(on: day, plan: plan, rate: rate, checkIns: [old], calendar: r5cUTC)
        #expect(line?.state == .status(.slower))

        // A body-fat ceiling answered by the old phase doesn't answer the new one's.
        let decisions: [(phaseID: String, event: PhaseEvent, day: DayKey, ceilings: [BodyCeiling]?)] = [
            (phaseID: "1", event: .reviewKeep, day: r5cDay("2030-02-20"), ceilings: [.bodyFat]),
        ]
        #expect(PhaseReviews(decisions: decisions).ceilingIsOpen("1", ceilings: [.bodyFat]) == false)
        let reviews = PhaseReviews(decisions: decisions, plan: plan)
        #expect(reviews.ceilingIsOpen("1", ceilings: [.bodyFat]))
        #expect(!reviews.hasReview("1"))
        let later: [(phaseID: String, event: PhaseEvent, day: DayKey, ceilings: [BodyCeiling]?)] = [
            (phaseID: "1", event: .reviewKeep, day: r5cDay("2030-03-20"), ceilings: [.bodyFat]),
        ]
        #expect(!PhaseReviews(decisions: later, plan: plan).ceilingIsOpen("1", ceilings: [.bodyFat]))
    }

    @Test("The review reminder planned for an older phase with the same id doesn't swallow this one")
    func reviewReminderPlannedForAnOlderCrossing() throws {
        var plan = r5cPlan()
        plan.phases[0].start = r5cDay("2030-03-04")
        plan.phases[0].reviewMin = 79
        let now = r5cDay("2030-03-25").date(minutes: 12 * 60, calendar: r5cUTC)
        var input = CoachReminders.Input(plan: plan, now: now, today: r5cDay("2030-03-25"), calendar: r5cUTC)
        input.checkpoint = r5cDay("2030-03-24")
        input.reviewPlannedAt = ["1": r5cDay("2029-11-02").date(minutes: 12 * 60, calendar: r5cUTC)]
        let request = try #require(CoachReminders.review(input))
        #expect(request.date > now)
        // A time planned for this crossing stays.
        let planned = r5cDay("2030-03-24").date(minutes: 18 * 60, calendar: r5cUTC)
        input.reviewPlannedAt = ["1": planned]
        #expect(CoachReminders.review(input)?.date == planned)
    }
}

@Suite("Round 5: a check-in's change never lands on the next phase")
struct CoachRound5PhaseSwitchTests {
    @Test("Without a switch the check-in proposes its change for the running phase")
    func proposalWithoutSwitch() {
        let day = r5cDay("2030-03-04")
        let result = CheckInEngine.evaluate(r5cInput(day: day, plan: r5cPlan()), calendar: r5cUTC)
        #expect(result.rule == .proposal)
        #expect(result.delta > 0)
    }

    @Test("A cut started from tomorrow by the review: no proposal, and Apply changes nothing")
    func switchFromTomorrow() {
        let day = r5cDay("2030-03-04"), tomorrow = r5cDay("2030-03-05")
        // "Start Fat loss" in the review: from tomorrow, with its own starting targets.
        var plan = r5cPlan().starting(phase: "2", on: tomorrow, now: Date(timeIntervalSince1970: 1_899_000_000), calendar: r5cUTC)
        plan = plan.addingRevision(phase: "2", from: tomorrow, baseline: r5cCut, byType: [:], reason: "transition")
        #expect(plan.activePhase(on: day)?.id == "1")
        #expect(plan.activePhase(on: tomorrow)?.id == "2")

        let result = CheckInEngine.evaluate(r5cInput(day: day, plan: plan), calendar: r5cUTC)
        #expect(result.rule == .phaseChange)
        #expect(result.delta == 0)
        #expect(result.reason == "Fat loss starts Tue 5 Mar with its own targets – nothing to change here.")
        // The verdict on the gain still stands.
        #expect(result.verdict == .offTarget)

        // Apply (or Apply Again) with the judged phase leaves the cut's starting targets alone.
        let applied = CheckInEngine.applying(100, to: plan, from: tomorrow, weightKg: 76, fallback: r5cGain, phaseID: "1")
        #expect(applied == plan)
        #expect(CheckInEngine.preview(100, plan: plan, from: tomorrow, fallback: r5cGain, phaseID: "1")
            .allSatisfy { $0.energyChange == 0 })
        // The same phase going on still takes it.
        let same = CheckInEngine.applying(100, to: r5cPlan(), from: tomorrow, weightKg: 76, fallback: r5cGain, phaseID: "1")
        #expect(same.revision(on: tomorrow)?.baseline?.energy == 2700)
    }

    @Test("A gathering check-in on the old phase's last day doesn't promise a first adjustment check")
    func gatheringBeforeSwitch() {
        let day = r5cDay("2030-03-04"), tomorrow = r5cDay("2030-03-05")
        let plan = r5cPlan().starting(phase: "2", on: tomorrow, now: Date(timeIntervalSince1970: 1_899_000_000), calendar: r5cUTC)
        var input = r5cInput(day: day, plan: plan)
        input.weighIns = 4
        let result = CheckInEngine.evaluate(input, calendar: r5cUTC)
        #expect(result.rule == .phaseChange)
        #expect(result.firstAdjustmentCheck == nil)
        // A phase that ends without a next one.
        var ended = r5cPlan()
        ended.phases[0].status = .done
        ended.phases[0].end = day
        ended.phases.removeLast()
        #expect(CheckInEngine.evaluate(r5cInput(day: day, plan: ended), calendar: r5cUTC).reason
            == "Lean gain has ended – nothing to change here.")
    }
}
