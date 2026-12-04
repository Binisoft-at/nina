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

/// Morning weigh-ins at 07:00 on the given ISO weekdays from `start` through `end`, slowly going down.
private func r5cWeighIns(from start: String, through end: String, weekdays: Set<Int>) -> [WeightSignal.Reading] {
    DayKey.range(r5cDay(start), through: r5cDay(end), calendar: r5cUTC).enumerated().compactMap { offset, day in
        guard weekdays.contains(day.weekday(calendar: r5cUTC)) else { return nil }
        return WeightSignal.Reading(day: day, time: day.date(minutes: 7 * 60, calendar: r5cUTC), kilograms: 80 - Double(offset) * 0.06)
    }
}

private func r5cCut(start: String) -> CoachPlan {
    CoachPlan(phases: [CoachPlan.Phase(id: "1", name: "Fat loss", goal: .lose, start: r5cDay(start), rateMin: 0.3, rateMax: 0.5,
                                       startedAt: Date(timeIntervalSince1970: 1_900_000_000), status: .active)])
}

@Suite("Round 5: weighing in three times a week")
struct CoachRound5WeighInRhythmTests {
    @Test("Mon/Wed/Fri never gives a pace: the check-in says how often to weigh in, not a date")
    func threeTimesAWeek() {
        let plan = r5cCut(start: "2030-09-02")
        let readings = r5cWeighIns(from: "2030-09-02", through: "2030-11-30", weekdays: [1, 3, 5])
        let signal = WeightSignal(readings, calendar: r5cUTC)
        for monday in ["2030-09-23", "2030-09-30", "2030-10-14", "2030-11-11"] {
            var input = CheckInInput(day: r5cDay(monday), plan: plan)
            input.use(signal: signal)
            #expect(input.weighIns == 9)
            let result = CheckInEngine.evaluate(input, calendar: r5cUTC)
            #expect(result.rule == .gathering)
            #expect(result.firstAdjustmentCheck == nil)
            #expect(result.reason == "Gathering data – the pace needs 10 morning weigh-ins in the last 3 weeks (9 so far) – "
                    + "weigh in on at least 4 mornings a week.")
            #expect(signal.rate(on: r5cDay(monday), plan: plan).missingText(windowDays: 21)
                == "The pace needs 10 morning weigh-ins in the last 3 weeks (9 so far) – weigh in on at least 4 mornings a week.")
        }
        #expect(CheckInEngine.weighInsPerWeek(windowDays: 21) == 4)
        #expect(CheckInEngine.weighInsPerWeek(windowDays: 28) == 3)
        #expect(CheckInEngine.weighInsPerWeek(windowDays: 14) == 5)
    }

    @Test("A window that still grows keeps its date; too few days says how many weeks")
    func growingWindowKeepsTheDate() {
        // Two weeks into the phase, 8 of 14 mornings: next week's window holds more.
        let plan = r5cCut(start: "2030-09-02")
        let readings = r5cWeighIns(from: "2030-09-02", through: "2030-09-15", weekdays: [1, 3, 5, 7])
        var input = CheckInInput(day: r5cDay("2030-09-16"), plan: plan)
        input.use(signal: WeightSignal(readings, calendar: r5cUTC))
        #expect(input.weighIns < 10)
        let result = CheckInEngine.evaluate(input, calendar: r5cUTC)
        #expect(result.firstAdjustmentCheck == r5cDay("2030-09-23"))
        #expect(result.reason == "Gathering data – first adjustment check on Mon 23 Sep.")
        let short = WeightSignal(r5cWeighIns(from: "2030-09-02", through: "2030-09-08", weekdays: Set(1...7)), calendar: r5cUTC)
        #expect(short.rate(on: r5cDay("2030-09-08"), plan: plan).missingText(windowDays: 21)
            == "The rate needs 10 morning weigh-ins over 2 weeks (7 so far).")
    }
}

@Suite("Round 5: the pace's window always fits 10 weigh-ins")
struct CoachRound5WindowTests {
    @Test("Window settings that could never give a pace are widened")
    func effectiveWindow() {
        func adjust(_ low: Int, _ high: Int) -> CoachPlan.Adjust { CoachPlan.Adjust(windowMinDays: low, windowMaxDays: high) }
        #expect(adjust(14, 21).effectiveMinDays == 14 && adjust(14, 21).effectiveMaxDays == 21)
        #expect(adjust(7, 7).effectiveMaxDays == 14)
        #expect(adjust(28, 21).effectiveMinDays == 28 && adjust(28, 21).effectiveMaxDays == 35)
        #expect(adjust(14, 14).effectiveMaxDays == 21)
        #expect(adjust(7, 42).effectiveMaxDays == 42)
        #expect(adjust(1, 1).normalizingWindow == adjust(7, 14))
        #expect(adjust(14, 21).normalizingWindow == adjust(14, 21))
    }

    @Test("Daily weigh-ins give a pace with every window setting, and it doesn't flicker")
    func paceWithOddWindows() {
        let readings = r5cWeighIns(from: "2030-09-02", through: "2030-11-30", weekdays: Set(1...7))
        let signal = WeightSignal(readings, calendar: r5cUTC)
        for (low, high) in [(14, 21), (7, 7), (28, 21), (14, 14)] {
            var plan = r5cCut(start: "2030-09-02")
            plan.adjust.windowMinDays = low
            plan.adjust.windowMaxDays = high
            let days = DayKey.range(r5cDay("2030-10-15"), through: r5cDay("2030-11-25"), calendar: r5cUTC)
            #expect(days.allSatisfy { signal.rate(on: $0, plan: plan).isValid }, "\(low)–\(high)")
        }
        // Every 5th morning missed with "14 to 14 days": no flicker any more.
        let gappy = WeightSignal(readings.enumerated().filter { $0.offset % 5 != 4 }.map(\.element), calendar: r5cUTC)
        var plan = r5cCut(start: "2030-09-02")
        plan.adjust.windowMinDays = 14
        plan.adjust.windowMaxDays = 14
        let days = DayKey.range(r5cDay("2030-10-15"), through: r5cDay("2030-11-25"), calendar: r5cUTC)
        #expect(days.allSatisfy { gappy.rate(on: $0, plan: plan).isValid })
    }

    @Test("A settings file with a one-week window is widened and says so")
    func importWidensTheWindow() throws {
        let csv = "setting,value\nphase.1.goal,lose\nphase.1.start,2030-01-07\ncheckin.adjust_after_weeks,1\n"
            + "measure.weigh_in,daily 11:30\nmeasure.morning_until,11:00\n"
        let result = SettingsCSV.apply(SettingsCSV.parse(csv), to: SettingsState(sex: .male), year: 2030, today: r5cDay("2030-01-07"),
                                       now: Date(timeIntervalSince1970: 1_894_003_200), calendar: r5cUTC)
        let plan = try #require(result.plan)
        #expect(plan.adjust.windowMinDays == 7 && plan.adjust.windowMaxDays == 14)
        #expect(result.notes.contains("checkin.adjust_after_weeks: the pace needs room for 10 morning weigh-ins – now 1–2 weeks"))
        #expect(result.notes.contains("measure.weigh_in: Weigh-ins at 11:30 come after your morning cutoff (11:00) and don't count as morning weights."))
    }
}

@Suite("Round 5: a weigh-in reminder after the morning cutoff")
struct CoachRound5ReminderCutoffTests {
    @Test("The warning and the cutoff that fixes it")
    func warning() {
        var routine = CoachPlan.Routine()
        routine.weighInMinutes = 7 * 60
        routine.morningCutoffMinutes = 11 * 60
        #expect(routine.weighInWarning == nil && routine.suggestedCutoff == nil)
        routine.weighInMinutes = 11 * 60 + 30
        #expect(routine.weighInWarning == "Weigh-ins at 11:30 come after your morning cutoff (11:00) and don't count as morning weights.")
        #expect(routine.suggestedCutoff == 12 * 60 + 30)
        routine.weighInMinutes = 7 * 60
        routine.morningCutoffMinutes = 6 * 60
        #expect(routine.suggestedCutoff == 8 * 60)
        routine.weighInMinutes = 23 * 60
        #expect(routine.suggestedCutoff == 23 * 60 + 30)
        routine.weighInMinutes = 6 * 60
        #expect(routine.weighInWarning != nil) // equal: a weigh-in right at the cutoff doesn't count either
    }
}

@Suite("Round 5: creatine started again gets its hold again")
struct CoachRound5CreatineTests {
    private func plan() -> CoachPlan {
        var plan = r5cPlan()
        plan.checks = [CoachPlan.Check(id: "creatine", name: "Creatine", affectsWeight: true),
                       CoachPlan.Check(id: "fish", name: "Fish oil")]
        return plan
    }

    /// Daily ticks from `start` for `days` days.
    private func ticks(_ id: String, from start: String, days: Int) -> [(day: DayKey, checkID: String)] {
        (0..<days).map { (day: r5cDay(start).adding(days: $0, calendar: r5cUTC), checkID: id) }
    }

    @Test("A break of more than 28 days makes the next tick a new start")
    func restartAfterABreak() {
        // Creatine through January, nothing in February and March, again from 1 April.
        let all = ticks("creatine", from: "2030-01-01", days: 31) + ticks("creatine", from: "2030-04-01", days: 20)
            + ticks("fish", from: "2030-01-01", days: 100)
        #expect(CheckInEngine.starts(of: all.filter { $0.checkID == "creatine" }.map(\.day), calendar: r5cUTC)
            == [r5cDay("2030-01-01"), r5cDay("2030-04-01")])
        // A short break (28 days or less) is the same run.
        #expect(CheckInEngine.starts(of: [r5cDay("2030-01-01"), r5cDay("2030-01-29")], calendar: r5cUTC) == [r5cDay("2030-01-01")])
        #expect(CheckInEngine.starts(of: [r5cDay("2030-01-01"), r5cDay("2030-01-30")], calendar: r5cUTC).count == 2)

        let check = CheckInEngine.weightCheck(in: plan(), ticks: all, on: r5cDay("2030-04-10"), calendar: r5cUTC)
        #expect(check == .init(name: "Creatine", firstTick: r5cDay("2030-04-01")))
        #expect(CheckInEngine.weightCheck(in: plan(), ticks: all, on: r5cDay("2030-03-01"), calendar: r5cUTC)?.firstTick
            == r5cDay("2030-01-01"))
        #expect(CheckInEngine.weightCheck(in: plan(), ticks: all, on: r5cDay("2029-12-01"), calendar: r5cUTC) == nil)

        // The check-in 9 days after the restart holds "faster than planned" again.
        let events = ProgressWeightEvent.events(in: plan(), ticks: all, calendar: r5cUTC)
        #expect(events.map(\.day) == [r5cDay("2030-01-01"), r5cDay("2030-04-01")])
        #expect(Set(events.map(\.id)).count == 2)
        #expect(events.last?.note(on: r5cDay("2030-04-10"), calendar: r5cUTC) == "Creatine started 9 days ago – up to ~1 kg may be water")
        #expect(events.first?.note(on: r5cDay("2030-04-10"), calendar: r5cUTC) == nil)
    }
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
        // The same week looked at later, when the cut has started already.
        var later = r5cInput(day: day, plan: plan)
        later.applyFrom = r5cDay("2030-03-07")
        #expect(CheckInEngine.evaluate(later, calendar: r5cUTC).reason == "Fat loss has started with its own targets – nothing to change here.")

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
