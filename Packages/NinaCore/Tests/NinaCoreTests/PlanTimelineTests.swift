import Foundation
import Testing
@testable import NinaCore

// Made-up plans in 2030: a finished cut, a running lean gain and a planned maintenance.

private var timelineUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func timelineDay(_ raw: String) -> DayKey { DayKey(raw)! }

private func started(_ id: String, _ goal: WeightGoal, start: String, end: String? = nil, done: Bool = false) -> CoachPlan.Phase {
    let first = timelineDay(start)
    return CoachPlan.Phase(id: id, goal: goal, start: first, end: end.map(timelineDay),
                           startedAt: first.date(calendar: timelineUTC), status: done ? .done : .active)
}

@Suite("Plan timeline")
struct PlanTimelineTests {
    @Test func noPhasesNoBar() {
        #expect(PlanTimeline.layout(CoachPlan(), today: timelineDay("2030-03-01"), calendar: timelineUTC) == nil)
    }

    @Test func doneRunningAndPlannedInOrder() throws {
        let plan = CoachPlan(phases: [
            CoachPlan.Phase(id: "hold", goal: .maintain, start: timelineDay("2030-06-01"), end: timelineDay("2030-06-30")),
            started("gain", .gain, start: "2030-03-01", end: "2030-05-31"),
            started("cut", .lose, start: "2030-01-01", end: "2030-02-28", done: true),
        ])
        let today = timelineDay("2030-04-15")
        let bar = try #require(PlanTimeline.layout(plan, today: today, calendar: timelineUTC))
        #expect(bar.segments.map(\.id) == ["cut", "gain", "hold"])
        #expect(bar.segments[0].stage == .done)
        #expect(bar.segments[2].stage == .planned)
        guard case .running(let progress) = bar.segments[1].stage else {
            Issue.record("the gain phase should be running")
            return
        }
        // 46 of 92 days.
        #expect(abs(progress - 0.5) < 0.01)
        #expect(bar.first == timelineDay("2030-01-01"))
        #expect(bar.last == timelineDay("2030-06-30"))
        #expect(bar.segments[0].start == 0)
        #expect(bar.segments[2].end == 1)
        // Back to back: each phase starts where the one before it ends.
        #expect(abs(bar.segments[0].end - bar.segments[1].start) < 1e-9)
        #expect(abs(bar.segments[1].end - bar.segments[2].start) < 1e-9)
        #expect(bar.today > bar.segments[1].start && bar.today < bar.segments[1].end)
    }

    @Test func openEndsFillInFromTheNextPhase() throws {
        let plan = CoachPlan(phases: [
            started("gain", .gain, start: "2030-03-01"),
            CoachPlan.Phase(id: "cut", goal: .lose, start: timelineDay("2030-07-01")),
        ])
        let bar = try #require(PlanTimeline.layout(plan, today: timelineDay("2030-03-10"), calendar: timelineUTC))
        #expect(bar.segments[0].through == timelineDay("2030-06-30"))
        #expect(!bar.segments[0].hasEnd)
        // Nothing after the last open phase: 12 weeks.
        #expect(bar.segments[1].through == timelineDay("2030-07-01").adding(days: 83, calendar: timelineUTC))
    }

    @Test func aRunningOpenPhaseReachesPastToday() throws {
        let plan = CoachPlan(phases: [started("gain", .gain, start: "2030-01-01")])
        let today = timelineDay("2030-05-01")
        let bar = try #require(PlanTimeline.layout(plan, today: today, calendar: timelineUTC))
        #expect(bar.segments[0].through == today.adding(days: PlanTimeline.runningLookAheadDays, calendar: timelineUTC))
        #expect(bar.today < 1)
        guard case .running(let progress) = bar.segments[0].stage else {
            Issue.record("the gain phase should be running")
            return
        }
        #expect(progress < 1)
    }

    @Test func aPhaseWithoutStartFollowsTheOneBefore() throws {
        let plan = CoachPlan(phases: [
            started("gain", .gain, start: "2030-03-01", end: "2030-05-31"),
            CoachPlan.Phase(id: "next", goal: .maintain),
        ])
        let bar = try #require(PlanTimeline.layout(plan, today: timelineDay("2030-03-05"), calendar: timelineUTC))
        #expect(bar.segments[1].from == timelineDay("2030-06-01"))
        #expect(bar.segments[1].stage == .planned)
    }

    @Test func todayBeforeThePlanStaysOnTheBar() throws {
        let plan = CoachPlan(phases: [CoachPlan.Phase(id: "gain", goal: .gain, start: timelineDay("2030-09-01"),
                                                      end: timelineDay("2030-11-30"))])
        let bar = try #require(PlanTimeline.layout(plan, today: timelineDay("2030-08-01"), calendar: timelineUTC))
        #expect(bar.first == timelineDay("2030-08-01"))
        #expect(bar.today < bar.segments[0].start)
        #expect(bar.segments[0].stage == .planned)
    }

    @Test func startedForTomorrowIsStillPlanned() throws {
        let plan = CoachPlan(phases: [
            started("gain", .gain, start: "2030-03-01", end: "2030-05-31"),
            started("hold", .maintain, start: "2030-05-02"),
        ])
        let bar = try #require(PlanTimeline.layout(plan, today: timelineDay("2030-05-01"), calendar: timelineUTC))
        #expect(bar.segments.map(\.id) == ["gain", "hold"])
        #expect(bar.segments[1].stage == .planned)
    }

    @Test func atMostSixPhasesOldestFinishedFirst() throws {
        var phases: [CoachPlan.Phase] = []
        for month in 1...6 {
            let start = String(format: "2029-%02d-01", month)
            let end = String(format: "2029-%02d-28", month)
            phases.append(started("old\(month)", .maintain, start: start, end: end, done: true))
        }
        phases.append(started("now", .gain, start: "2030-01-01"))
        let bar = try #require(PlanTimeline.layout(CoachPlan(phases: phases), today: timelineDay("2030-01-10"),
                                                   calendar: timelineUTC))
        #expect(bar.segments.count == PlanTimeline.maxPhases)
        #expect(bar.segments.first?.id == "old2")
        #expect(bar.segments.last?.id == "now")
        #expect(bar.segments.allSatisfy { $0.start >= 0 && $0.end <= 1 && $0.start <= $0.end })
    }
}
