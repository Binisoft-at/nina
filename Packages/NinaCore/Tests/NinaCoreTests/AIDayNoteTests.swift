import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

// The evening summary written by Ask Nina: its fixed instructions, the facts it is written from,
// their fingerprint, the cleaned answer, when it is written on its own, what the card shows, which
// notes are kept, and the demo's text. Made-up days around Thursday, 2030-03-14.

private let noteCalendar = AITestData.calendar
private let noteToday = AITestData.today

private func noteDay(_ offset: Int, energy: Double = 2000, protein: Double = 125, fiber: Double = 22) -> NutritionDay {
    let values: [Nutrient: Double] = [.energy: energy, .protein: protein, .fiber: fiber, .carbs: 230, .fat: 70]
    var known: [Nutrient: Double] = [:]
    for nutrient in values.keys where nutrient != .energy { known[nutrient] = energy }
    return NutritionDay(day: noteToday.adding(days: -offset, calendar: noteCalendar), eaten: NutrientValues(values),
                        knownEnergy: known, eatenCount: 4, water: 1800,
                        targets: DailyTargets(energy: 2000, protein: 120, carbs: 230, fat: 70, fiber: 30, water: 2500),
                        dayTypeName: "Gym")
}

private func noteFacts(energy: Double = 2000, day offset: Int = 0) -> AIDayNote.Facts {
    let week = (offset...(offset + 3)).reversed().map { noteDay($0) }
    var days = week
    days[days.count - 1] = noteDay(offset, energy: energy)
    let current = days[days.count - 1]
    let markers = NutrientMarkers.markers((offset...(offset + 8)).map { noteDay($0) }, through: current.day, current: current.day,
                                          person: NutrientMarkers.Person(), calendar: noteCalendar)
    let input = DaySummary.Input(day: current, week: days, markers: markers, plannedRate: -0.4,
                                 tomorrow: DailyTargets(energy: 1800, protein: 120, carbs: 180, fat: 65), tomorrowDayType: "Rest")
    let summary = DaySummary.summary(input, calendar: noteCalendar)
    let phase = CoachPlan.Phase(id: "cut", name: "Spring cut", goal: .lose, rateMin: 0.3, rateMax: 0.5)
    return AIDayNote.Facts(summary: summary, eaten: current.eaten, goals: current.targets, water: current.water,
                           meals: [
                               AIDayNote.Meal(name: "Breakfast", eaten: NutrientValues([.energy: 520, .protein: 38]),
                                              foods: ["Skyr natur, 300 g", "Haferflocken, 50 g"]),
                               AIDayNote.Meal(name: "Dinner", eaten: NutrientValues([.energy: 700, .protein: 45]),
                                              foods: ["Chicken breast, 200 g"], plannedEnergy: 150),
                           ],
                           markers: markers, phase: phase, proteinPerMealMin: 30,
                           tomorrow: input.tomorrow, tomorrowDayType: "Rest", language: .german)
}

@Suite("Ask Nina: the evening summary")
struct AIDayNoteTests {
    @Test func theInstructionsAreFixed() {
        let text = AIDayNote.system.joined(separator: "\n")
        #expect(AIDayNote.system == AIDayNote.system)
        #expect(text.contains("3 to 5 short sentences"))
        #expect(text.contains("never diagnose"))
        #expect(text.contains("<day_facts>"))
        // Nina's voice: no moral words for food, no making up for a day, no guilt.
        #expect(text.contains("\"Your Nutrition Buddy\""))
        #expect(text.contains("Never call food good or bad, a sin, a cheat or a reward"))
        #expect(text.contains("never suggest exercise or eating less to make up for a day"))
        #expect(text.contains("no guilt"))
        #expect(!text.contains("2030"))
        #expect(AIDayNote.effort == .medium)
    }

    @Test func theFactsHoldTheDayThePlanAndTheMarkers() throws {
        let facts = noteFacts()
        let json = AIDayNote.factsJSON(facts, today: noteToday, calendar: noteCalendar)
        #expect(json["day_summary"]?["verdict"] == "on plan")
        #expect(json["day_summary"]?["so_far"] != nil)
        #expect(json["day_summary"]?["day_type"] == "Gym")
        #expect(json["macros"]?["fiber_g"] == .number(22))
        #expect(json["macros"]?["fiber_goal_g"] == .number(30))
        #expect(json["water"]?["logged_ml"] == .number(1800))
        let meals = try #require(json["meals"]?.arrayValue)
        #expect(meals.count == 2)
        #expect(meals[0]["foods"]?[1] == "Haferflocken, 50 g")
        #expect(meals[0]["still_planned_kcal"] == nil)
        #expect(meals[1]["still_planned_kcal"] == .number(150))
        #expect(json["markers_7_days"]?["window"] == "last 7 days")
        #expect(json["markers_7_days"]?["this_day"] == "2030-03-14")
        let fiber = json["markers_7_days"]?["markers"]?.arrayValue?.first { $0["id"] == "fiber" }
        #expect(fiber?["this_day"] == "22 g")
        #expect(fiber?["this_day_status"] == nil) // only limits are judged on a single day
        #expect(fiber?["today_so_far"] == nil)
        #expect(json["plan"]?["phase"]?["name"] == "Spring cut")
        #expect(json["plan"]?["protein_per_meal_min_g"] == .number(30))
        #expect(json["plan"]?["tomorrow"]?["day_type"] == "Rest")
        #expect(json["plan"]?["tomorrow"]?["goals"]?["energy_kcal"] == .number(1800))
        #expect(json["food_names"] == "German")

        let request = AIDayNote.request(facts, today: noteToday, calendar: noteCalendar)
        #expect(request.hasPrefix("<day_facts>\n{"))
        #expect(request.hasSuffix("the day isn't over, so more may still be logged."))
        let yesterday = AIDayNote.request(facts, today: noteToday.adding(days: 1, calendar: noteCalendar), calendar: noteCalendar)
        #expect(yesterday.hasSuffix("Write the summary of this day."))
        #expect(!yesterday.contains("\"so_far\""))
    }

    @Test func theFingerprintFollowsTheData() {
        let facts = noteFacts()
        let print = AIDayNote.fingerprint(facts, calendar: noteCalendar)
        #expect(print == AIDayNote.fingerprint(noteFacts(), calendar: noteCalendar))
        // Not on the rest of the week, the markers or the plan (they change the next morning, or
        // with a weigh-in) …
        var week = facts
        week.markers = []
        week.phase = nil
        week.summary.planEffect = nil
        week.summary.tip = "Something else."
        #expect(AIDayNote.fingerprint(week, calendar: noteCalendar) == print)
        // … but on the day's data: what was eaten, planned, its foods, water, checks.
        #expect(print != AIDayNote.fingerprint(noteFacts(energy: 2300), calendar: noteCalendar))
        var planned = facts
        planned.meals[1].plannedEnergy = 0
        #expect(print != AIDayNote.fingerprint(planned, calendar: noteCalendar))
        var renamed = facts
        renamed.meals[0].foods[0] = "Skyr natur, 250 g"
        #expect(print != AIDayNote.fingerprint(renamed, calendar: noteCalendar))
        var water = facts
        water.water = 2300
        #expect(print != AIDayNote.fingerprint(water, calendar: noteCalendar))
        var checks = facts
        checks.summary.checksDone += 1
        #expect(print != AIDayNote.fingerprint(checks, calendar: noteCalendar))
    }

    @Test func theAnswerIsCleaned() {
        #expect(AIDayNote.cleaned("  **On plan:** 2,000 of 2,000 kcal.\n\nKeep going.  ") == "On plan: 2,000 of 2,000 kcal. Keep going.")
        #expect(AIDayNote.cleaned("## Your day\n- On plan.\n- Fiber low.\n1. Add oats.") == "Your day On plan. Fiber low. Add oats.")
        #expect(AIDayNote.cleaned("1.5 g of salt more than usual.") == "1.5 g of salt more than usual.")
        let long = String(repeating: "Sentence with some words here. ", count: 60)
        let cut = AIDayNote.cleaned(long)
        #expect(cut.count <= AIDayNote.maxCharacters)
        #expect(cut.hasSuffix("here."))
        let words = String(repeating: "word ", count: 400)
        #expect(AIDayNote.cleaned(words).hasSuffix("word…"))
    }

    @Test func writtenOnItsOwnOnceAfterSevenInTheEvening() {
        func due(_ day: DayKey = noteToday, minutes: Int = 19 * 60 + 5, verdict: DaySummary.Verdict = .onPlan,
                 hasNote: Bool = false, tried: Bool = false) -> Bool {
            AIDayNote.isDue(day: day, today: noteToday, nowMinutes: minutes, verdict: verdict, hasNote: hasNote, triedToday: tried)
        }
        #expect(due())
        #expect(!due(minutes: 18 * 60 + 59))
        #expect(due(minutes: 25 * 60)) // 1 am, still the diary day
        #expect(!due(noteToday.adding(days: -1, calendar: noteCalendar)))
        #expect(!due(verdict: .notEnoughLogged))
        #expect(!due(hasNote: true))
        #expect(!due(tried: true))
    }

    @Test func whatTheCardShows() {
        let note = AIDayNote(day: noteToday, fingerprint: "a", text: "A steady day.")
        let off = AIDayNote.display(isOn: false, note: note, fingerprint: "a", isWriting: false, problem: nil)
        #expect(off == AIDayNote.Display())
        let current = AIDayNote.display(isOn: true, note: note, fingerprint: "a", isWriting: false, problem: nil)
        #expect(current.note == note)
        #expect(!current.isStale)
        #expect(!current.offersUpdate)
        let changed = AIDayNote.display(isOn: true, note: note, fingerprint: "b", isWriting: false, problem: nil)
        #expect(changed.isStale)
        #expect(changed.offersUpdate)
        // While the facts load, the note counts as current.
        #expect(!AIDayNote.display(isOn: true, note: note, fingerprint: nil, isWriting: false, problem: nil).isStale)
        let writing = AIDayNote.display(isOn: true, note: note, fingerprint: "b", isWriting: true, problem: "Offline")
        #expect(!writing.offersUpdate)
        #expect(writing.problem == nil)
        let failed = AIDayNote.display(isOn: true, note: nil, fingerprint: "b", isWriting: false, problem: "You're offline.")
        #expect(failed.note == nil)
        #expect(failed.offersRetry)
    }

    @Test func notesKeptOnePerDayForSixtyDays() {
        let old = AIDayNote(day: noteToday.adding(days: -61, calendar: noteCalendar), fingerprint: "x", text: "old")
        let first = AIDayNote(day: noteToday, fingerprint: "a", text: "first", written: Date(timeIntervalSince1970: 100))
        let second = AIDayNote(day: noteToday, fingerprint: "b", text: "second", written: Date(timeIntervalSince1970: 200))
        let monday = AIDayNote(day: noteToday.adding(days: -3, calendar: noteCalendar), fingerprint: "m", text: "monday")
        let kept = AIDayNote.kept([second, old, monday, first], today: noteToday, calendar: noteCalendar)
        #expect(kept.map(\.text) == ["monday", "second"])
    }

    @Test func theDemoTextMatchesTheCard() {
        let facts = noteFacts()
        let text = AIDayNote.demoText(facts.summary)
        #expect(text.hasPrefix("A steady gym day: 2,000 of 2,000 kcal and 125 g of protein – right on plan."))
        #expect(text.contains("on track"))
        #expect(text.hasSuffix(facts.summary.tip))
    }

    @Test func aNoteSurvivesTheTripToTheFile() throws {
        let note = AIDayNote(day: noteToday, fingerprint: "ab-12", text: "A steady day.", written: Date(timeIntervalSince1970: 1_900_000_000))
        let data = try JSONEncoder().encode([note])
        #expect(try JSONDecoder().decode([AIDayNote].self, from: data) == [note])
    }
}
