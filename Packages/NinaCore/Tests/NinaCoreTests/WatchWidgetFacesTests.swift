import Foundation
import Testing
@testable import NinaCore

// Round 6, the watch pages and the widget faces: the Coach page's tiles, the pace corridor the
// watch and the Coach widget draw, and the day-type symbols for tinted faces. Made-up numbers.

private var facesUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func facesDay(_ raw: String) -> DayKey { DayKey(raw)! }

private func facesPhase(goal: WeightGoal, rateMin: Double = 0.15, rateMax: Double = 0.25) -> CoachPlan.Phase {
    let start = facesDay("2030-01-01")
    return CoachPlan.Phase(id: "1", name: "Phase", goal: goal, start: start, end: facesDay("2030-03-31"), rateMin: rateMin,
                           rateMax: rateMax, startedAt: start.date(minutes: 8 * 60, calendar: facesUTC), status: .active)
}

struct WatchCoachTileTests {
    private let day = facesDay("2030-01-07")

    private func weighIn() -> CoachBoard.StripItem {
        CoachBoard.StripItem(id: "weighIn", kind: .weighIn, title: "Weigh in", symbol: "scalemass", action: .weighIn)
    }

    private func full() -> CoachBoard.StripItem {
        let due = BodyDueItem(kind: .full, dueDay: day, sites: [.waist, .hip])
        return CoachBoard.StripItem(id: "body.full", kind: .body, title: due.title, action: .measure(due))
    }

    private func waist() -> CoachBoard.StripItem {
        let due = BodyDueItem(kind: .weekly, dueDay: day, sites: [.waist])
        return CoachBoard.StripItem(id: "body.weekly", kind: .body, title: due.title, action: .measure(due))
    }

    private func check(_ id: String, _ state: CoachBoard.StripItem.State) -> CoachBoard.StripItem {
        CoachBoard.StripItem(id: "check.\(id)", kind: .check, title: id, emoji: "💊", state: state, action: .check(id))
    }

    @Test func doneChecksKeepTheirTiles() {
        let strip = [weighIn(), full(), waist(), check("creatine", .done), check("omega", .skipped), check("zinc", .open)]
        #expect(WatchCoach.tiles(strip, weighedInOnPhone: false).map(\.id)
            == ["weighIn", "body.weekly", "check.creatine", "check.omega", "check.zinc"])
        // The pills hide nothing that is open; the tiles keep the done ones too.
        #expect(WatchCoach.pills(strip).count == 5)
        #expect(WatchCoach.tiles([check("creatine", .done)], weighedInOnPhone: false).map(\.id) == ["check.creatine"])
        #expect(WatchCoach.pills([check("creatine", .done)]).isEmpty)
    }

    @Test func theWeighInTileGoesAfterAHealthWeighIn() {
        let strip = [weighIn(), check("creatine", .open)]
        #expect(WatchCoach.tiles(strip, weighedInOnPhone: true).map(\.id) == ["check.creatine"])
        #expect(WatchCoach.tiles(strip, weighedInOnPhone: false).map(\.id) == ["weighIn", "check.creatine"])
        #expect(WatchCoach.tiles([full()], weighedInOnPhone: false).isEmpty)
    }

    @Test func allDone() {
        #expect(WatchCoach.allDone([check("creatine", .done), check("omega", .skipped)]))
        #expect(!WatchCoach.allDone([check("creatine", .done), check("omega", .open)]))
        #expect(!WatchCoach.allDone([]))
    }
}

struct CoachPaceTests {
    @Test func gainLossAndMaintain() throws {
        let gain = try #require(CoachSnapshot.Pace(phase: facesPhase(goal: .gain), tolerance: 0.03))
        #expect(gain.planned == 0.15...0.25)
        #expect(abs(gain.corridorLow - 0.12) < 1e-9 && abs(gain.corridorHigh - 0.28) < 1e-9)
        let loss = try #require(CoachSnapshot.Pace(phase: facesPhase(goal: .lose, rateMin: 0.3, rateMax: 0.5), tolerance: 0.05))
        #expect(loss.planned == -0.5...(-0.3))
        #expect(abs(loss.corridorLow + 0.55) < 1e-9 && abs(loss.corridorHigh + 0.25) < 1e-9)
        // Maintaining: at least ±0.1 kg a week, as the status judges it.
        let maintain = try #require(CoachSnapshot.Pace(phase: facesPhase(goal: .maintain, rateMin: 0, rateMax: 0), tolerance: 0))
        #expect(maintain.planned == -WeightSignal.maintainBand...WeightSignal.maintainBand)
        // A gain without a rate has nothing to draw.
        #expect(CoachSnapshot.Pace(phase: facesPhase(goal: .gain, rateMin: 0, rateMax: 0), tolerance: 0.03) == nil)
        // A negative tolerance never narrows the corridor.
        let tight = try #require(CoachSnapshot.Pace(phase: facesPhase(goal: .gain), tolerance: -1))
        #expect(tight.corridor == tight.planned)
    }

    @Test func sides() {
        let pace = CoachSnapshot.Pace(plannedLow: 0.15, plannedHigh: 0.25, corridorLow: 0.12, corridorHigh: 0.28)
        #expect(pace.side(of: 0.05) == -1)
        #expect(pace.side(of: 0.12) == 0)
        #expect(pace.side(of: 0.2) == 0)
        #expect(pace.side(of: 0.3) == 1)
        // Built the wrong way round, it still orders its edges.
        let swapped = CoachSnapshot.Pace(plannedLow: 0.25, plannedHigh: 0.15, corridorLow: 0.28, corridorHigh: 0.12)
        #expect(swapped.planned == 0.15...0.25 && swapped.corridor == 0.12...0.28)
    }

    @Test func fromThePlan() throws {
        let plan = CoachPlan(dayTypes: [CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default)],
                             phases: [facesPhase(goal: .gain)])
        let pace = try #require(CoachSnapshot.Pace(plan: plan, on: facesDay("2030-01-14")))
        #expect(pace.planned == 0.15...0.25)
        #expect(abs(pace.corridorHigh - (0.25 + plan.adjust.tolerance)) < 1e-9)
        // Before the phase started there is none.
        #expect(CoachSnapshot.Pace(plan: plan, on: facesDay("2029-12-20")) == nil)
        #expect(CoachSnapshot.Pace(plan: CoachPlan(), on: facesDay("2030-01-14")) == nil)
    }

    @Test func theSnapshotCarriesIt() throws {
        let start = facesDay("2030-01-01")
        let plan = CoachPlan(dayTypes: [CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default)],
                             phases: [facesPhase(goal: .gain)])
        let readings = (0...20).map { offset -> WeightSignal.Reading in
            let day = start.adding(days: offset, calendar: facesUTC)
            return WeightSignal.Reading(day: day, time: day.date(minutes: 7 * 60, calendar: facesUTC), kilograms: 74 + 0.2 / 7 * Double(offset))
        }
        let today = facesDay("2030-01-21")
        var input = CoachSnapshot.Input(plan: plan, today: today, now: today.date(minutes: 9 * 60, calendar: facesUTC), calendar: facesUTC)
        input.summary = WeightSignal(readings, calendar: facesUTC).summary(on: today, plan: plan)
        let weight = try #require(CoachSnapshot(input).weight)
        #expect(weight.pace?.planned == 0.15...0.25)
        let rate = try #require(weight.rate)
        #expect(weight.pace?.side(of: rate) == 0)

        // Paused: no corridor (and no rate).
        var paused = input
        paused.plan.pauses = [CoachPlan.Pause(start: facesDay("2030-01-20"), end: facesDay("2030-01-31"))]
        #expect(CoachSnapshot(paused).weight?.pace == nil)
    }

    @Test func olderFilesStillRead() throws {
        // A weight part written before round 6 (no pace) decodes, with the pace nil.
        let json = """
        {"average":74.6,"rate":0.15,"word":"In range","line":"In range","tone":"good","phaseName":"Lean gain"}
        """
        let weight = try JSONDecoder().decode(CoachSnapshot.Weight.self, from: Data(json.utf8))
        #expect(weight.average == 74.6 && weight.pace == nil)
        let again = try JSONDecoder().decode(CoachSnapshot.Weight.self, from: try JSONEncoder().encode(CoachSnapshot.placeholder.weight))
        #expect(again == CoachSnapshot.placeholder.weight)
        #expect(again.pace != nil)
    }
}

struct DayTypeSymbolTests {
    @Test func fromTheEmoji() {
        #expect(DayTypeSymbol.symbol(emoji: "🎾", name: "Tennis") == "figure.tennis")
        #expect(DayTypeSymbol.symbol(emoji: "🏋️", name: "Anything") == "dumbbell.fill")
        #expect(DayTypeSymbol.symbol(emoji: "🏋", name: nil) == "dumbbell.fill")
        #expect(DayTypeSymbol.symbol(emoji: "🛋️", name: "Rest") == "sofa.fill")
        #expect(DayTypeSymbol.symbol(emoji: "🏃‍♀️", name: "Run") == "figure.run")
        #expect(DayTypeSymbol.symbol(emoji: "⚽️", name: "") == "figure.soccer")
    }

    @Test func fromTheName() {
        #expect(DayTypeSymbol.symbol(emoji: "", name: "Padel") == "figure.tennis")
        #expect(DayTypeSymbol.symbol(emoji: nil, name: "Ruhetag") == "sofa.fill")
        #expect(DayTypeSymbol.symbol(emoji: "", name: "Schwimmen") == "figure.pool.swim")
        // Neither tells: the calendar.
        #expect(DayTypeSymbol.symbol(emoji: "🦄", name: "Special") == DayTypeSymbol.fallback)
        #expect(DayTypeSymbol.symbol(emoji: "", name: "Day off work") == "sofa.fill")
    }

    @Test func noDayType() {
        #expect(DayTypeSymbol.symbol(emoji: nil, name: nil) == nil)
        #expect(DayTypeSymbol.symbol(emoji: " ", name: "") == nil)
    }
}
