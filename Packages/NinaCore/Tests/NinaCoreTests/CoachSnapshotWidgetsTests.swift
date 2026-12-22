import Foundation
import Testing
@testable import NinaCore

// Round 7, the coach's newer faces: the trend line with the plan's corridor, every check for the
// Daily Check control, the round face's priorities, the dots and rows, and the watch's own
// snapshot with the iPhone's status. Made-up plan and numbers.

private var cwUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func cwDay(_ raw: String) -> DayKey { DayKey(raw)! }

private func cwTime(_ raw: String, _ minutes: Int) -> Date { cwDay(raw).date(minutes: minutes, calendar: cwUTC) }

private func cwPlan() -> CoachPlan {
    let start = cwDay("2030-01-01")
    let phase = CoachPlan.Phase(id: "1", name: "Lean gain", goal: .gain, start: start, end: cwDay("2030-03-31"), rateMin: 0.15,
                                rateMax: 0.25, startedAt: start.date(minutes: 8 * 60, calendar: cwUTC), status: .active)
    let checks = [
        CoachPlan.Check(id: "omega", name: "Omega-3", emoji: "🐟", timing: .anytime),
        CoachPlan.Check(id: "creatine", name: "Creatine", emoji: "💊", dose: " 3–5 g ", timing: .meal("breakfast")),
        CoachPlan.Check(id: "electrolytes", name: "Electrolytes", emoji: "🧂", days: .dayTypes(["tennis"])),
    ]
    let types = [
        CoachPlan.DayType(id: "tennis", name: "Tennis", schedule: .flexible, perWeek: 2),
        CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default),
    ]
    return CoachPlan(dayTypes: types, phases: [phase], checks: checks)
}

private func cwInput(today: String = "2030-01-29", minutes: Int = 9 * 60,
                     configure: (inout CoachSnapshot.Input) -> Void = { _ in }) -> CoachSnapshot.Input {
    var input = CoachSnapshot.Input(plan: cwPlan(), today: cwDay(today), now: cwTime(today, minutes), energyToday: 2500,
                                    energyTomorrow: 2300, calendar: cwUTC)
    configure(&input)
    return input
}

/// Daily averages from 1 Jan 2030 rising 0.2 kg a week.
private func cwAverages(through raw: String = "2030-01-29") -> [WeightSignal.Point] {
    let start = cwDay("2030-01-01")
    let days = start.days(to: cwDay(raw), calendar: cwUTC)
    return (0...days).map { offset -> WeightSignal.Point in
        WeightSignal.Point(day: start.adding(days: offset, calendar: cwUTC), kilograms: 74 + 0.2 / 7 * Double(offset))
    }
}

@Suite("Coach widget snapshot: round 7")
struct CoachSnapshotWidgetsTests {
    // MARK: Trend

    @Test func theTrendKeepsTheLastFourWeeks() throws {
        let snapshot = CoachSnapshot(cwInput { $0.trend = cwAverages() })
        let trend = try #require(snapshot.trend)
        #expect(trend.count == CoachSnapshot.trendDays)
        #expect(trend.first?.day == "2030-01-02")
        #expect(trend.last?.day == "2030-01-29")
        // A point after today never shows; one point is no line.
        let future = cwAverages(through: "2030-02-03")
        #expect(CoachSnapshot(cwInput { $0.trend = future }).trend?.last?.day == "2030-01-29")
        #expect(CoachSnapshot(cwInput { $0.trend = [WeightSignal.Point(day: cwDay("2030-01-29"), kilograms: 74)] }).trend == nil)
        #expect(CoachSnapshot(cwInput()).trend == nil)
        // The widget shows it on every moment of the day.
        let shown = snapshot.shown(at: cwTime("2030-01-29", 12 * 60), calendar: cwUTC)
        #expect(shown.trend.count == CoachSnapshot.trendDays)
    }

    @Test func theChartScalesTheLineAndProjectsTheCorridor() throws {
        let points = [
            CoachSnapshot.TrendPoint(day: cwDay("2030-01-01"), average: 74.0),
            CoachSnapshot.TrendPoint(day: cwDay("2030-01-15"), average: 74.2),
            CoachSnapshot.TrendPoint(day: cwDay("2030-01-29"), average: 74.6),
        ]
        let pace = CoachSnapshot.Pace(plannedLow: 0.1, plannedHigh: 0.2, corridorLow: 0.05, corridorHigh: 0.25)
        let chart = try #require(CoachTrendChart(trend: points, pace: pace, padding: 0.3, calendar: cwUTC))
        #expect(chart.days == 28)
        // Four weeks at 0.05…0.25 kg a week from 74.0: 74.2…75.0 at the end – the frame reaches
        // the corridor's end (75.0 + 0.3), so the band isn't cut flat at the top.
        #expect(abs(chart.low - 73.7) < 1e-9 && abs(chart.high - 75.3) < 1e-9)
        #expect(chart.line.map(\.x) == [0, 0.5, 1])
        #expect(abs(chart.line[0].y - 0.3 / 1.6) < 1e-9)
        #expect(abs(chart.line[2].y - 0.9 / 1.6) < 1e-9)
        #expect(abs(chart.bandLow[1].y - (74.2 - 73.7) / 1.6) < 1e-9)
        #expect(abs(chart.bandHigh[1].y - (75.0 - 73.7) / 1.6) < 1e-9)
        #expect(chart.bandLow[0] == chart.bandHigh[0])
        #expect(chart.endsInCorridor == true)
        #expect(chart.spoken(word: "In range") == "Weight trend over 4 weeks: from 74.0 to 74.6 kilograms, in range")
        // Without a pace no band; a single point (or one day) no chart.
        let plain = try #require(CoachTrendChart(trend: points, pace: nil, calendar: cwUTC))
        #expect(plain.bandLow.isEmpty && plain.endsInCorridor == nil)
        #expect(CoachTrendChart(trend: Array(points.prefix(1)), pace: pace, calendar: cwUTC) == nil)
    }

    @Test func theCorridorStaysInTheFrameOnACut() throws {
        // A cut losing more slowly than planned: 80.0 → 79.5 while the corridor runs to 76.0…79.0.
        let points = [
            CoachSnapshot.TrendPoint(day: cwDay("2030-01-01"), average: 80.0),
            CoachSnapshot.TrendPoint(day: cwDay("2030-01-29"), average: 79.5),
        ]
        let pace = CoachSnapshot.Pace(plannedLow: -0.75, plannedHigh: -0.5, corridorLow: -1.0, corridorHigh: -0.25)
        let chart = try #require(CoachTrendChart(trend: points, pace: pace, padding: 0.3, calendar: cwUTC))
        #expect(abs(chart.low - 75.7) < 1e-9 && abs(chart.high - 80.3) < 1e-9)
        let ys = chart.line.map(\.y) + chart.bandLow.map(\.y) + chart.bandHigh.map(\.y)
        #expect(ys.allSatisfy { $0 >= 0 && $0 <= 1 })
        #expect(chart.endsInCorridor == false)
    }

    // MARK: Every check

    @Test func everyCheckWithTodaysState() throws {
        let snapshot = CoachSnapshot(cwInput { $0.checkStates = ["omega": .done, "electrolytes": .skipped] })
        let all = try #require(snapshot.allChecks)
        // In the strip's order: meal-timed first, then anytime; not-due ones too.
        #expect(all.map(\.id) == ["creatine", "omega", "electrolytes"])
        #expect(all.map(\.state) == [.open, .done, .skipped])
        #expect(all[0].dose == "3–5 g")
        // Without a set-up plan, nothing.
        var input = cwInput()
        input.plan = CoachPlan()
        #expect(CoachSnapshot(input).allChecks == nil)
    }

    @Test func theControlsCheckFollowsTheDayAndTheTaps() throws {
        let snapshot = CoachSnapshot(cwInput { $0.checkStates = ["omega": .done] })
        let now = cwTime("2030-01-29", 10 * 60)
        #expect(snapshot.controlCheck(id: "omega", at: now, calendar: cwUTC)?.state == .done)
        #expect(snapshot.controlCheck(id: "gone", at: now, calendar: cwUTC) == nil)
        // A tap that waits for the app counts; its Undo takes it back.
        let tap = WidgetAction(day: cwDay("2030-01-29"), at: now, kind: .setCheck(id: "creatine", done: true))
        #expect(snapshot.controlCheck(id: "creatine", at: now, pending: [tap], calendar: cwUTC)?.state == .done)
        let undo = WidgetAction(day: cwDay("2030-01-29"), at: now, kind: .undo(action: tap.id))
        #expect(snapshot.controlCheck(id: "creatine", at: now, pending: [tap, undo], calendar: cwUTC)?.state == .open)
        // The next day starts open, whatever was ticked the day before.
        let tomorrow = cwTime("2030-01-30", 8 * 60)
        #expect(snapshot.controlCheck(id: "omega", at: tomorrow, calendar: cwUTC)?.state == .open)
        // A tap for yesterday doesn't count today.
        let old = WidgetAction(day: cwDay("2030-01-28"), at: now, kind: .setCheck(id: "creatine", done: true))
        #expect(snapshot.controlCheck(id: "creatine", at: now, pending: [old], calendar: cwUTC)?.state == .open)
        #expect(snapshot.controlChecks.count == 3)
    }

    @Test func anOlderFileStillReads() throws {
        // A coach.json of the build before round 7: no trend, no allChecks.
        let file = """
        {"v":1,"day":"2030-01-14","updatedAt":"2030-01-14T07:00:00Z","dayStartHour":0,"isSetUp":true,
         "days":[{"day":"2030-01-14","checks":[{"id":"omega","name":"Omega-3","emoji":"🐟","dose":"","state":"open","isOptional":false}],
                  "isPaused":false}]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot = try decoder.decode(CoachSnapshot.self, from: Data(file.utf8))
        #expect(snapshot.trend == nil && snapshot.allChecks == nil)
        // The control falls back to the day's checks.
        #expect(snapshot.controlChecks.map(\.id) == ["omega"])
        #expect(snapshot.controlCheck(id: "omega", at: cwTime("2030-01-14", 9 * 60), calendar: cwUTC)?.state == .open)
        // And a new file round-trips.
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let new = CoachSnapshot(cwInput { $0.trend = cwAverages() })
        let back = try decoder.decode(CoachSnapshot.self, from: encoder.encode(new))
        #expect(back.trend == new.trend && back.allChecks == new.allChecks)
    }

    // MARK: The watch's snapshot

    @Test func theWatchTakesThePhonesStatus() throws {
        let own = CoachSnapshot(cwInput { input in
            input.trend = cwAverages()
            input.summary = WeightSignal(cwAverages().map { point -> WeightSignal.Reading in
                WeightSignal.Reading(day: point.day, time: point.day.date(minutes: 7 * 60, calendar: cwUTC), kilograms: point.kilograms)
            }, calendar: cwUTC).summary(on: cwDay("2030-01-29"), plan: cwPlan())
        })
        let phone = WatchCoach.Status(average: 75.1, rate: 0.3, word: "Faster than planned", tone: .watch)
        let merged = own.usingPhoneStatus(phone)
        #expect(merged.weight?.average == 75.1)
        #expect(merged.weight?.rate == 0.3)
        #expect(merged.weight?.word == "Faster than planned")
        #expect(merged.weight?.tone == .watch)
        #expect(merged.weight?.pace == own.weight?.pace)
        #expect(merged.weight?.phaseName == "Lean gain")
        // The typed-only trend would disagree with the iPhone's average.
        #expect(merged.trend == nil)
        #expect(merged.days == own.days)
    }

    @Test func theShortWordOfALine() {
        #expect(CoachSnapshot.word(fromLine: "New targets since Tue · first look Mon 21 Jan") == "New targets")
        #expect(CoachSnapshot.word(fromLine: "Paused · until 12 Feb") == "Paused")
        #expect(CoachSnapshot.word(fromLine: "In range") == "In range")
        #expect(CoachSnapshot.word(fromLine: "Off track") == "Off track")
        #expect(CoachSnapshot.word(fromLine: "") == nil)
        #expect(CoachSnapshot.word(fromLine: nil) == nil)
    }

    @Test func aHealthWeighInOnThePhoneClosesTheWeighIn() {
        let plan = cwPlan()
        let snapshot = CoachSnapshot(cwInput(minutes: 7 * 60) { input in
            input.schedule = BodySchedule(plan: plan, start: BodySchedule.setUpDay(of: plan, calendar: cwUTC), tape: [],
                                          assessmentDays: [])
        })
        #expect(snapshot.days[0].weighInUntil != nil)
        let weighed = snapshot.weighedIn(on: cwDay("2030-01-29"))
        #expect(weighed.days[0].weighInUntil == nil)
        #expect(weighed.days[1].weighInUntil == snapshot.days[1].weighInUntil)
    }

    // MARK: The round face, the dots and the rows

    private func shown(checks: [CoachBoard.StripItem.State], weighIn: Bool = false, paused: Bool = false,
                       measureDue: Bool = false, setUp: Bool = true, outdated: Bool = false) -> CoachSnapshot.Shown {
        let items = checks.enumerated().map { index, state in
            CoachSnapshot.Check(id: "c\(index)", name: "Check \(index)", emoji: "", dose: "", state: state, isOptional: false)
        }
        let day = cwDay("2030-01-29")
        let measurement = CoachSnapshot.NextMeasurement(kind: .weekly, title: "Waist", dueDay: measureDue ? day : day.adding(days: 3, calendar: cwUTC))
        return CoachSnapshot.Shown(day: day, isSetUp: setUp, isOutdated: outdated, isPaused: paused, dayType: nil, needsWeighIn: weighIn,
                                   checks: items, weight: nil, measurement: measurement)
    }

    @Test func theRoundFacePicksWhatMattersNow() {
        #expect(shown(checks: [.open], setUp: false).glance == .empty)
        #expect(shown(checks: [.open], outdated: true).glance == .empty)
        #expect(shown(checks: [.open], weighIn: true, paused: true).glance == .paused)
        #expect(shown(checks: [.open], weighIn: true).glance == .weighIn)
        #expect(shown(checks: [.done, .open, .skipped, .open], measureDue: true).glance == .checks(handled: 2, total: 4))
        #expect(shown(checks: [.done, .done], measureDue: true).glance == .measure(symbol: "ruler"))
        #expect(shown(checks: [.done, .skipped]).glance == .checks(handled: 2, total: 2))
        #expect(shown(checks: []).glance == .dayType)
        #expect(shown(checks: [.done, .open, .open, .open]).glanceSpoken == "1 of 4 checks done")
        #expect(shown(checks: [.done]).glanceSpoken == "All 1 check done")
        #expect(shown(checks: [.open], weighIn: true).glanceSpoken == "Weigh in this morning")
        #expect(shown(checks: [.done, .open]).checksFraction == "1/2")
        #expect(shown(checks: []).checksFraction == nil)
    }

    @Test func dotsAndRows() {
        let many = shown(checks: [.done, .open, .open, .done, .open, .skipped, .open, .open])
        let dots = many.checkDots(limit: 6)
        #expect(dots.dots == [true, false, false, true, false, true])
        #expect(dots.more == 2)
        // Four slots: the open ones first, back in the strip's order.
        #expect(many.checkRows(slots: 4).map(\.id) == ["c1", "c2", "c4", "c6"])
        // Room for all: all, in order.
        let few = shown(checks: [.done, .open])
        #expect(few.checkRows(slots: 4).map(\.id) == ["c0", "c1"])
        // Two open, three slots: one done one fills up.
        let mixed = shown(checks: [.done, .done, .open, .open])
        #expect(mixed.checkRows(slots: 3).map(\.id) == ["c0", "c2", "c3"])
        #expect(mixed.checkRows(slots: 0).isEmpty)
    }

    @Test func thePlaceholderHasATrendAndChecks() throws {
        let placeholder = CoachSnapshot.placeholder
        #expect(placeholder.trend?.count == 28)
        #expect(placeholder.allChecks?.count == 3)
        #expect(CoachSnapshot.placeholderShown.trend.count == 28)
        let chart = try #require(CoachTrendChart(trend: CoachSnapshot.placeholderShown.trend, pace: placeholder.weight?.pace))
        #expect(chart.days == 27)
    }
}
