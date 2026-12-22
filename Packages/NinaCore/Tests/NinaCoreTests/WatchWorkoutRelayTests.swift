import Foundation
import Testing
@testable import NinaCore

// Made-up plan: rest by default, tennis listing the tennis workout.

@Suite("A Health workout's day type on the watch")
struct WatchWorkoutRelayTests {
    let today = "2030-03-14"
    let noon = Date(timeIntervalSinceReferenceDate: 946_000_000)

    var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    var plan: CoachPlan {
        let start = DayKey("2030-02-01")!
        let phase = CoachPlan.Phase(id: "1", name: "Lean gain", goal: .gain, start: start, end: DayKey("2030-05-31")!, rateMin: 0.15,
                                    rateMax: 0.25, startedAt: start.date(minutes: 8 * 60, calendar: utc), status: .active)
        var tennis = CoachPlan.DayType(id: "tennis", name: "Tennis", schedule: .flexible)
        tennis.workouts = ["tennis"]
        return CoachPlan(dayTypes: [CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default), tennis], phases: [phase])
    }

    var suggestion: WorkoutSuggestion {
        WorkoutSuggestion(day: DayKey(today)!, typeID: "tennis", typeName: "Tennis", emoji: "🎾", activity: "tennis", energy: 2_600)
    }

    func coach(workout: WatchSnapshotRelay.PhoneCoach.Workout?) -> WatchSnapshotRelay.PhoneCoach {
        WatchSnapshotRelay.PhoneCoach(day: today, freshness: noon, healthWeighIns: false, healthMorning: nil, status: nil,
                                      activeEnergy: 300, activeEnergyDay: today, workout: workout)
    }

    @Test func theWorkoutTravelsAndOlderMessagesStillRead() throws {
        let part = coach(workout: WatchSnapshotRelay.PhoneCoach.Workout(suggestion))
        let data = try #require(part.encoded())
        let back = try #require(WatchSnapshotRelay.PhoneCoach(encoded: data))
        #expect(back == part)
        #expect(back.workout?.typeID == "tennis")
        #expect(back.workout?.found == "Tennis workout found")

        // A coach part written by an older iPhone: no workout key.
        let old = coach(workout: nil)
        let oldEncoded = try #require(old.encoded())
        var json = try #require(JSONSerialization.jsonObject(with: oldEncoded) as? [String: Any])
        json.removeValue(forKey: "workout")
        let oldData = try JSONSerialization.data(withJSONObject: json)
        let read = try #require(WatchSnapshotRelay.PhoneCoach(encoded: oldData))
        #expect(read.workout == nil)
        #expect(read.activeEnergy == 300)
    }

    @Test func theMessageCarriesIt() throws {
        let snapshot = TodaySnapshot(day: today, energy: 1_200, energyGoal: 2_300, protein: 60, proteinGoal: 150, carbs: 200,
                                     carbsGoal: 260, fat: 50, fatGoal: 75, water: 750, waterGoal: 2_500, updatedAt: noon)
        let payload = WatchSnapshotRelay.Payload(snapshot: snapshot, freshness: noon, sentAt: noon,
                                                 coach: coach(workout: WatchSnapshotRelay.PhoneCoach.Workout(suggestion)))
        let message = try #require(WatchSnapshotRelay.message(payload))
        let back = try #require(WatchSnapshotRelay.payload(from: message))
        #expect(back.coach?.workout == payload.coach?.workout)
        // The watch keeps the newest coach part, and with it the newest word on the workout.
        let answered = WatchSnapshotRelay.Payload(snapshot: snapshot, freshness: noon, sentAt: noon.addingTimeInterval(60),
                                                  coach: coach(workout: nil))
        #expect(WatchSnapshotRelay.keptCoach(answered, previous: payload.coach)?.workout == nil)
    }

    @Test func theIPhoneSendsOnlyTodaysWithAPlan() {
        let day = DayKey(today)!
        let signal = WeightSignal([], calendar: utc)
        let part = WatchSnapshotRelay.phoneCoach(signal: signal, plan: plan, checkIns: [], today: day, freshness: noon,
                                                 activeEnergy: 0, activeEnergyDay: day, workout: suggestion, calendar: utc)
        #expect(part.workout == WatchSnapshotRelay.PhoneCoach.Workout(suggestion))
        var yesterday = suggestion
        yesterday.day = day.adding(days: -1, calendar: utc)
        #expect(WatchSnapshotRelay.phoneCoach(signal: signal, plan: plan, checkIns: [], today: day, freshness: noon, activeEnergy: 0,
                                              activeEnergyDay: day, workout: yesterday, calendar: utc).workout == nil)
        #expect(WatchSnapshotRelay.phoneCoach(signal: signal, plan: CoachPlan(), checkIns: [], today: day, freshness: noon,
                                              activeEnergy: 0, activeEnergyDay: day, workout: suggestion, calendar: utc).workout == nil)
        #expect(WatchSnapshotRelay.phoneCoach(signal: signal, plan: plan, checkIns: [], today: day, freshness: noon, activeEnergy: 0,
                                              activeEnergyDay: day, calendar: utc).workout == nil)
    }

    @Test func theWatchOffersItWhileTheDayFollowsItsDefaultType() {
        let part = coach(workout: WatchSnapshotRelay.PhoneCoach.Workout(suggestion))
        #expect(WatchSnapshotRelay.workoutOffer(part, watchToday: today, currentTypeID: "rest", currentIsDefault: true)?.typeID == "tennis")
        // Picked already – here or anywhere.
        #expect(WatchSnapshotRelay.workoutOffer(part, watchToday: today, currentTypeID: "tennis", currentIsDefault: false) == nil)
        #expect(WatchSnapshotRelay.workoutOffer(part, watchToday: today, currentTypeID: "gym", currentIsDefault: false) == nil)
        // Another day on the watch, or nothing from the iPhone.
        #expect(WatchSnapshotRelay.workoutOffer(part, watchToday: "2030-03-15", currentTypeID: "rest", currentIsDefault: true) == nil)
        #expect(WatchSnapshotRelay.workoutOffer(nil, watchToday: today, currentTypeID: "rest", currentIsDefault: true) == nil)
        #expect(WatchSnapshotRelay.workoutOffer(coach(workout: nil), watchToday: today, currentTypeID: "rest",
                                                currentIsDefault: true) == nil)
    }
}
