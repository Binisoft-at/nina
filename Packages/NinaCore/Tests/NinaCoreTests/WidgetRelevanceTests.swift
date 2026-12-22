import Foundation
import Testing
@testable import NinaCore

// The Smart Stack: Today rises around unlogged main meals and on evenings with little water,
// Coach during the weigh-in, on measurement days and on evenings with open checks. Made-up data.

private var relevanceUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private let relevanceDay = DayKey(year: 2030, month: 5, day: 14)

private func relevanceTime(_ minutes: Int) -> Date { relevanceDay.date(minutes: minutes, calendar: relevanceUTC) }

@Suite("Widget relevance")
struct WidgetRelevanceTests {
    // Breakfast 7:30, lunch 12:30, snack 15:30, dinner 18:30.
    func today(logged: [String] = [], water: Double = 2000, dayStartHour: Int? = nil, slots: [MealSlot]? = MealSlot.defaults) -> TodaySnapshot {
        var snapshot = TodaySnapshot(day: relevanceDay.rawValue, energy: 900, energyGoal: 2100, protein: 60, proteinGoal: 140,
                                     carbs: 100, carbsGoal: 230, fat: 30, fatGoal: 70, water: water, waterGoal: 2400,
                                     updatedAt: relevanceTime(6 * 60))
        snapshot.mealSlots = slots
        snapshot.loggedMeals = slots == nil ? nil : logged
        snapshot.dayStartHour = dayStartHour
        return snapshot
    }

    func score(_ snapshot: TodaySnapshot, _ minutes: Int) -> Float {
        WidgetRelevance.today(at: relevanceTime(minutes), snapshot: snapshot, calendar: relevanceUTC).score
    }

    @Test func aroundAnUnloggedMeal() {
        let snapshot = today()
        #expect(score(snapshot, 6 * 60 + 44) == 0.1)
        #expect(score(snapshot, 6 * 60 + 45) == 0.8)
        #expect(score(snapshot, 8 * 60 + 29) == 0.8)
        #expect(score(snapshot, 8 * 60 + 30) == 0.1)
        #expect(score(snapshot, 12 * 60) == 0.8)
        // Snacks don't count.
        #expect(score(snapshot, 15 * 60 + 30) == 0.1)
    }

    @Test func aLoggedMealDoesntRise() {
        #expect(score(today(logged: ["lunch"]), 12 * 60 + 30) == 0.1)
    }

    @Test func eveningWaterWhileFarBehind() {
        let dry = today(logged: ["breakfast", "lunch", "dinner"], water: 1000)
        #expect(score(dry, 16 * 60 + 59) == 0.1)
        #expect(score(dry, 17 * 60) == 0.5)
        #expect(score(dry, 23 * 60) == 0.5)
        let wet = today(logged: ["breakfast", "lunch", "dinner"], water: 1300)
        #expect(score(wet, 20 * 60) == 0.1)
    }

    @Test func anOlderFileOnlyKnowsWater() {
        let old = today(water: 500, slots: nil)
        #expect(score(old, 12 * 60) == 0.1)
        #expect(score(old, 18 * 60) == 0.5)
    }

    @Test func theScoreHoldsUntilTheNextChange() {
        let snapshot = today()
        let early = WidgetRelevance.today(at: relevanceTime(6 * 60), snapshot: snapshot, calendar: relevanceUTC)
        #expect(early.until == relevanceTime(6 * 60 + 45))
        #expect(early.duration(from: relevanceTime(6 * 60)) == 45 * 60)
        let breakfast = WidgetRelevance.today(at: relevanceTime(7 * 60), snapshot: snapshot, calendar: relevanceUTC)
        #expect(breakfast.until == relevanceTime(8 * 60 + 30))
    }

    @Test func aLateDayStartKeepsTheNightOnTheDay() {
        // The day starts at 4:00 and dinner is at 1:00 at night: 0:30 is in its window, on the 14th.
        var slots = MealSlot.defaults
        if let index = slots.firstIndex(where: { $0.id == "dinner" }) { slots[index].minutes = 60 }
        let night = today(logged: ["breakfast", "lunch"], dayStartHour: 4, slots: slots)
        let late = relevanceDay.date(minutes: 24 * 60 + 30, calendar: relevanceUTC)
        #expect(WidgetRelevance.today(at: late, snapshot: night, calendar: relevanceUTC).score == 0.8)
        let boundaries = WidgetRelevance.todayBoundaries(around: relevanceTime(20 * 60), snapshot: night, calendar: relevanceUTC)
        #expect(boundaries.contains(relevanceDay.date(minutes: 24 * 60 + 15, calendar: relevanceUTC)))
    }

    // MARK: Coach

    func coach(weighInUntil: Date? = nil, open: Bool = true, measurementDue: DayKey? = nil, paused: Bool = false) -> CoachSnapshot {
        let check = CoachSnapshot.Check(id: "creatine", name: "Creatine", emoji: "💊", dose: "", state: open ? .open : .done,
                                        isOptional: false)
        let day = CoachSnapshot.Day(day: relevanceDay, dayType: nil, checks: [check], weighInUntil: weighInUntil, isPaused: paused)
        let measurement = measurementDue.map { CoachSnapshot.NextMeasurement(kind: .weekly, title: "Waist", dueDay: $0) }
        return CoachSnapshot(day: relevanceDay, updatedAt: relevanceTime(6 * 60), dayStartHour: 0, isSetUp: true, days: [day],
                             weight: nil, measurement: measurement)
    }

    func coachScore(_ snapshot: CoachSnapshot, _ minutes: Int) -> Float {
        WidgetRelevance.coach(at: relevanceTime(minutes), snapshot: snapshot, calendar: relevanceUTC).score
    }

    @Test func theWeighInComesFirst() {
        let snapshot = coach(weighInUntil: relevanceTime(10 * 60))
        #expect(coachScore(snapshot, 7 * 60) == 0.9)
        #expect(coachScore(snapshot, 10 * 60) == 0.1)
        let score = WidgetRelevance.coach(at: relevanceTime(7 * 60), snapshot: snapshot, calendar: relevanceUTC)
        #expect(score.until == relevanceTime(10 * 60))
    }

    @Test func aMeasurementDayAndEveningChecks() {
        #expect(coachScore(coach(measurementDue: relevanceDay), 12 * 60) == 0.7)
        #expect(coachScore(coach(measurementDue: relevanceDay.adding(days: 2, calendar: relevanceUTC)), 12 * 60) == 0.1)
        #expect(coachScore(coach(), 18 * 60 + 59) == 0.1)
        #expect(coachScore(coach(), 19 * 60) == 0.5)
        #expect(coachScore(coach(open: false), 21 * 60) == 0.1)
    }

    @Test func pausedOrOutdatedStaysLow() {
        #expect(coachScore(coach(weighInUntil: relevanceTime(10 * 60), paused: true), 7 * 60) == 0.1)
        // The next day isn't in the file.
        let tomorrow = relevanceDay.adding(days: 1, calendar: relevanceUTC).date(minutes: 20 * 60, calendar: relevanceUTC)
        #expect(WidgetRelevance.coach(at: tomorrow, snapshot: coach(), calendar: relevanceUTC).score == 0.1)
    }

    // MARK: Timelines

    @Test func extraMomentsJoinTheTimeline() {
        let snapshot = today()
        let now = relevanceTime(6 * 60)
        let extra = WidgetRelevance.todayBoundaries(around: now, snapshot: snapshot, calendar: relevanceUTC)
        let points = snapshot.timeline(now: now, adding: extra + [relevanceTime(5 * 60)], calendar: relevanceUTC)
        let dates = points.map(\.date)
        #expect(dates.first == now)
        #expect(dates.contains(relevanceTime(6 * 60 + 45)))
        #expect(dates.contains(relevanceTime(17 * 60)))
        #expect(!dates.contains(relevanceTime(5 * 60)))
        #expect(dates == dates.sorted())
        #expect(Set(dates).count == dates.count)
        // Not past the next day's start (the last entry of the plain timeline).
        let horizon = snapshot.timeline(now: now, calendar: relevanceUTC).map(\.date).max()
        #expect(dates.max() == horizon)
    }

    @Test func coachTimelineTakesTheEvening() {
        let snapshot = coach()
        let now = relevanceTime(8 * 60)
        let extra = WidgetRelevance.coachBoundaries(around: now, snapshot: snapshot, calendar: relevanceUTC)
        let dates = snapshot.timeline(now: now, adding: extra, calendar: relevanceUTC).map(\.date)
        #expect(dates.contains(relevanceTime(19 * 60)))
        #expect(dates == dates.sorted())
    }

    @Test func theKindsAreNamedOnce() {
        #expect(Set(WidgetKinds.todayData).count == WidgetKinds.todayData.count)
        #expect(WidgetKinds.todayData.contains(WidgetKinds.today))
        #expect(WidgetKinds.todayData.contains(WidgetKinds.water))
        #expect(!WidgetKinds.todayData.contains(WidgetKinds.coach))
        #expect(WidgetKinds.today == "NinaToday")
        #expect(WidgetKinds.coach == "NinaCoach")
        #expect(WidgetKinds.todayControls == ["NinaControl.addWater"])
    }
}
