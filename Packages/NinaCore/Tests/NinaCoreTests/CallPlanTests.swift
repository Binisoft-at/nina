import Foundation
import Testing
@testable import NinaCore

/// Round 10 ("Nina calls you"): when the evening check-in rings – one a day, only while main meals
/// are open or little is logged, never in the quiet hours or a coach pause, with the day start
/// respected, replacing that evening's "… logged?" reminder; off until switched on, iPhone and iPad
/// only. Days and numbers are made up.
@Suite("Check-in plan")
struct CallPlanTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    func day(_ offset: Int) -> DayKey { today.adding(days: offset, calendar: calendar) }

    func at(_ hour: Int, _ minute: Int = 0, day offset: Int = 0) -> Date {
        day(offset).date(minutes: hour * 60 + minute, calendar: calendar)
    }

    func input(now: Date? = nil, settings: CallSettings = CallSettings(ring: true), device: CallDevice = .phone,
               days: [CallPlan.Day] = [], paused: Set<DayKey> = [], dayStartHour: Int = 0, today: DayKey? = nil,
               canWorkOutMeals: Bool = true) -> CallPlan.Input {
        var byDay: [DayKey: CallPlan.Day] = [:]
        for item in days { byDay[item.day] = item }
        return CallPlan.Input(now: now ?? at(12), today: today ?? self.today, dayStartHour: dayStartHour, meals: MealSlot.defaults,
                              settings: settings, device: device, canWorkOutMeals: canWorkOutMeals, paused: paused, days: byDay)
    }

    /// Breakfast, lunch and dinner eaten, `eaten` kcal of a 2,400 kcal target.
    func complete(_ offset: Int, eaten: Double = 2_100) -> CallPlan.Day {
        CallPlan.Day(day: day(offset), logged: ["breakfast", "lunch", "dinner"], eaten: eaten, goal: 2_400)
    }

    // MARK: Off until switched on, iPhone and iPad only

    @Test func offUntilSwitchedOnAndOnlyWhereNinaCanTalk() {
        #expect(CallSettings().ring == false)
        #expect(CallSettings(reading: { _ in nil }).ring == false)
        #expect(CallSettings(reading: { _ in nil }) == CallSettings())
        #expect(CallPlan.plan(input(settings: CallSettings()), calendar: calendar).isEmpty)
        // Switched on: the iPhone (and an iPad switched on there) rings; the Mac and the watch never do.
        #expect(!CallPlan.plan(input(device: .phone), calendar: calendar).isEmpty)
        #expect(!CallPlan.plan(input(device: .pad), calendar: calendar).isEmpty)
        #expect(CallPlan.plan(input(device: .mac), calendar: calendar).isEmpty)
        #expect(CallPlan.plan(input(device: .watch), calendar: calendar).isEmpty)
        // Without AI Nina can't work out meals, so she doesn't ring.
        #expect(CallPlan.plan(input(canWorkOutMeals: false), calendar: calendar).isEmpty)
        // Every setting is this device's own (UserDefaults `nina.call.*`), never a synced setting.
        #expect(CallSettings.Key.all.allSatisfy { $0.hasPrefix("nina.call.") })
        #expect(Set(CallSettings.Key.all).count == CallSettings.Key.all.count)
    }

    @Test func settingsReadBackWhatWasStored() {
        let settings = CallSettings(ring: true, minutes: 21 * 60, quietStart: 23 * 60, quietEnd: 6 * 60, usesElevenLabs: true,
                                    voiceID: "voice1", modelID: "model1", snoozedUntil: Date(timeIntervalSince1970: 1_900_000_000),
                                    skippedDay: today, speechReady: .german, ringsWhenLittleLogged: false, spokenLanguage: .english,
                                    ringsAsAlarm: true)
        var store: [String: Any] = [:]
        for item in settings.stored { store[item.key] = item.value }
        #expect(CallSettings(reading: { store[$0] }) == settings)
        // Wrong types fall back to the defaults.
        let odd = CallSettings(reading: { key in key == CallSettings.Key.minutes ? "late" : nil })
        #expect(odd.minutes == CallSettings.defaultMinutes)
    }

    // MARK: When it rings

    @Test func ringsAtTheEveningTimeWhileMainMealsAreOpen() throws {
        let rings = CallPlan.plan(input(days: [CallPlan.Day(day: today, logged: ["breakfast"], eaten: 520, goal: 2_400)]),
                                  calendar: calendar)
        let ring = try #require(rings.first)
        #expect(ring.day == today)
        #expect(ring.date == at(20, 30))
        #expect(ring.id == "nina.call.2030-03-14")
        #expect(ring.open == ["lunch", "dinner"])
        #expect(ring.link == .call(reason: "evening"))
        #expect(ring.title == "Check-in with Nina")
        #expect(ring.body == "Lunch and Dinner are still open – got a minute to tell Nina?")
        #expect(CallPlan.day(ofID: ring.id) == today)
        #expect(CallPlan.day(ofID: "nina.remind.lunch.2030-03-14") == nil)
    }

    @Test func oneADayAndOnlyInTheWindow() {
        let rings = CallPlan.plan(input(), calendar: calendar)
        #expect(rings.map(\.day) == [day(0), day(1), day(2)])
        #expect(Set(rings.map(\.id)).count == rings.count)
        #expect(rings.count == CallPlan.windowDays)
        // Past the evening time today's is gone, the next days stay.
        let late = CallPlan.plan(input(now: at(21)), calendar: calendar)
        #expect(late.map(\.day) == [day(1), day(2)])
    }

    @Test func removedOnceTheMealsAreLogged() {
        let open = CallPlan.plan(input(days: [CallPlan.Day(day: today, logged: ["breakfast", "lunch"], eaten: 1_400, goal: 2_400)]),
                                 calendar: calendar)
        #expect(open.first?.day == today)
        // Dinner logged on any device: the next plan has no check-in for today.
        let logged = CallPlan.plan(input(days: [complete(0)]), calendar: calendar)
        #expect(!logged.contains { $0.day == today })
        #expect(CallPlan.standing(input(now: at(20, 40), days: [complete(0)]), calendar: calendar).isEmpty)
        #expect(CallPlan.standing(input(now: at(20, 40), days: [CallPlan.Day(day: today, logged: ["breakfast", "lunch"], eaten: 1_400,
                                                                             goal: 2_400)]),
                                  calendar: calendar) == ["nina.call.2030-03-14"])
        // Skipped counts as logged.
        let skipped = CallPlan.Day(day: today, logged: ["breakfast", "lunch", "dinner"], eaten: 1_300, goal: 2_400)
        #expect(!CallPlan.plan(input(days: [skipped]), calendar: calendar).contains { $0.day == today })
    }

    /// A delivered check-in isn't planned any more (its time has passed), yet it stays in the
    /// Notification Center while its meals are open – and goes once they are logged anywhere.
    @Test func aDeliveredCheckInStandsUntilTheMealsAreLogged() {
        let open = CallPlan.Day(day: today, logged: ["breakfast", "lunch"], eaten: 1_400, goal: 2_400)
        let after = input(now: at(20, 45), days: [open])
        #expect(!CallPlan.plan(after, calendar: calendar).contains { $0.day == today })
        #expect(CallPlan.standing(after, calendar: calendar) == ["nina.call.2030-03-14"])
        // Still standing at 23:30 (quiet hours stop new rings, not this one).
        #expect(CallPlan.standing(input(now: at(23, 30), days: [open]), calendar: calendar) == ["nina.call.2030-03-14"])
        // Dinner logged on another device: it goes.
        #expect(CallPlan.standing(input(now: at(20, 45), days: [complete(0)]), calendar: calendar).isEmpty)
        // A new diary day: yesterday's goes (the id names its day).
        let nextMorning = input(now: at(8, day: 1), days: [open], today: day(1))
        #expect(!CallPlan.standing(nextMorning, calendar: calendar).contains("nina.call.2030-03-14"))
        // Switched off, Not today, a pause, no AI or a Mac: nothing stands.
        #expect(CallPlan.standing(input(now: at(20, 45), settings: CallSettings(), days: [open]), calendar: calendar).isEmpty)
        let skipped = CallPlan.skipped(CallSettings(ring: true), day: today)
        #expect(CallPlan.standing(input(now: at(20, 45), settings: skipped, days: [open]), calendar: calendar).isEmpty)
        #expect(CallPlan.standing(input(now: at(20, 45), days: [open], paused: [today]), calendar: calendar).isEmpty)
        #expect(CallPlan.standing(input(now: at(20, 45), days: [open], canWorkOutMeals: false), calendar: calendar).isEmpty)
        #expect(CallPlan.standing(input(now: at(20, 45), device: .mac, days: [open]), calendar: calendar).isEmpty)
        // After midnight with the day starting at 3:00 it is still that diary day's.
        let late = input(now: at(0, 40, day: 1), days: [open], dayStartHour: 3)
        #expect(CallPlan.standing(late, calendar: calendar) == ["nina.call.2030-03-14"])
    }

    @Test func littleLoggedCanBeSwitchedOff() {
        let quiet = CallSettings(ring: true, ringsWhenLittleLogged: false)
        // Every main meal has food but little is logged: no check-in with the switch off.
        #expect(!CallPlan.plan(input(settings: quiet, days: [complete(0, eaten: 900)]), calendar: calendar).contains { $0.day == today })
        #expect(CallPlan.standing(input(now: at(20, 45), settings: quiet, days: [complete(0, eaten: 900)]), calendar: calendar).isEmpty)
        // Open meals still ring.
        let open = CallPlan.Day(day: today, logged: ["breakfast"], eaten: 400, goal: 2_400)
        #expect(CallPlan.plan(input(settings: quiet, days: [open]), calendar: calendar).first?.day == today)
        #expect(!CallPlan.stillNeeded(complete(0, eaten: 900), at: 20 * 60 + 40, meals: MealSlot.defaults, littleLogged: false))
        #expect(CallPlan.stillNeeded(complete(0, eaten: 900), at: 20 * 60 + 40, meals: MealSlot.defaults))
        #expect(CallSettings().ringsWhenLittleLogged)
    }

    @Test func theSpokenLanguageFollowsTheFoodLanguageUnlessPicked() {
        #expect(CallSettings().spokenLanguage == nil)
        #expect(CallSettings().language(food: .german) == .german)
        #expect(CallSettings().language(food: .english) == .english)
        #expect(CallSettings(spokenLanguage: .english).language(food: .german) == .english)
        #expect(CallSettings(spokenLanguage: .german).language(food: .english) == .german)
        // Stored as "" (follow), "en" or "de".
        let picked = CallSettings(spokenLanguage: .german)
        var store: [String: Any] = [:]
        for item in picked.stored { store[item.key] = item.value }
        #expect(store[CallSettings.Key.language] as? String == "de")
        #expect(CallSettings(reading: { store[$0] }).spokenLanguage == .german)
        #expect(CallSettings(reading: { $0 == CallSettings.Key.language ? "" : nil }).spokenLanguage == nil)
        #expect(CallSettings(reading: { $0 == CallSettings.Key.language ? "fr" : nil }).spokenLanguage == nil)
    }

    @Test func littleLoggedMeansMaybeSomethingIsMissingNeverTooMuch() throws {
        // All main meals have food but less than half the target: "is anything missing?"
        let little = try #require(CallPlan.plan(input(days: [complete(0, eaten: 900)]), calendar: calendar).first)
        #expect(little.day == today)
        #expect(little.open.isEmpty)
        #expect(little.body == "Is anything missing from today? Got a minute to tell Nina?")
        // Half or more: no check-in. Over the target: never.
        #expect(!CallPlan.plan(input(days: [complete(0, eaten: 1_200)]), calendar: calendar).contains { $0.day == today })
        #expect(!CallPlan.plan(input(days: [complete(0, eaten: 3_100)]), calendar: calendar).contains { $0.day == today })
        // Without a target only open meals count.
        let noGoal = CallPlan.Day(day: today, logged: ["breakfast", "lunch", "dinner"], eaten: 300, goal: 0)
        #expect(!CallPlan.plan(input(days: [noGoal]), calendar: calendar).contains { $0.day == today })
    }

    @Test func snacksAndLaterMealsDontCount() {
        // A meal after the evening time isn't open yet; snacks never are.
        var meals = MealSlot.defaults
        meals.append(MealSlot(id: "late", name: "Late snack", emoji: "", minutes: 22 * 60))
        let facts = CallPlan.Day(day: today, logged: ["breakfast", "lunch", "dinner"], eaten: 2_000, goal: 2_400)
        #expect(CallPlan.openMeals(facts, at: 20 * 60 + 30, meals: meals).isEmpty)
        let early = CallPlan.Day(day: today, logged: ["breakfast"], eaten: 400, goal: 2_400)
        #expect(CallPlan.openMeals(early, at: 13 * 60, meals: meals).map(\.id) == ["lunch"])
    }

    // MARK: Quiet hours, the day start, a pause

    @Test func quietHoursRunAcrossMidnight() {
        #expect(CallSettings.isQuiet(23 * 60 + 30, from: 22 * 60, to: 7 * 60))
        #expect(CallSettings.isQuiet(30, from: 22 * 60, to: 7 * 60))
        #expect(CallSettings.isQuiet(22 * 60, from: 22 * 60, to: 7 * 60))
        #expect(!CallSettings.isQuiet(7 * 60, from: 22 * 60, to: 7 * 60))
        #expect(!CallSettings.isQuiet(20 * 60 + 30, from: 22 * 60, to: 7 * 60))
        #expect(CallSettings.isQuiet(13 * 60 + 30, from: 13 * 60, to: 14 * 60))
        #expect(!CallSettings.isQuiet(12 * 60, from: 13 * 60, to: 14 * 60))
        // The same start and end: no quiet hours.
        #expect(!CallSettings.isQuiet(3 * 60, from: 5 * 60, to: 5 * 60))
        // A check-in time in the quiet hours never rings.
        let late = CallSettings(ring: true, minutes: 23 * 60)
        #expect(late.timeIsQuiet)
        #expect(CallPlan.plan(input(settings: late), calendar: calendar).isEmpty)
        let early = CallSettings(ring: true, minutes: 6 * 60 + 30)
        #expect(CallPlan.plan(input(now: at(5), settings: early), calendar: calendar).isEmpty)
        let fine = CallSettings(ring: true, minutes: 21 * 60 + 30)
        #expect(CallPlan.plan(input(settings: fine), calendar: calendar).first?.date == at(21, 30))
    }

    @Test func respectsTheDiaryDayStart() throws {
        // The diary day starts at 3:00: a 1:00 check-in belongs to the evening before.
        let settings = CallSettings(ring: true, minutes: 60, quietStart: 0, quietEnd: 0)
        let rings = CallPlan.plan(input(now: at(23), settings: settings, dayStartHour: 3), calendar: calendar)
        let ring = try #require(rings.first)
        #expect(ring.day == today)
        #expect(ring.date == at(1, day: 1))
        #expect(ring.open == ["breakfast", "lunch", "dinner"])
        // At 0:30 it is still that diary day, and its check-in still comes.
        let after = CallPlan.plan(input(now: at(0, 30, day: 1), settings: settings, dayStartHour: 3), calendar: calendar)
        #expect(after.first?.day == today)
        #expect(after.first?.date == at(1, day: 1))
    }

    @Test func noCheckInDuringACoachPause() {
        let rings = CallPlan.plan(input(paused: [day(0), day(1)]), calendar: calendar)
        #expect(rings.map(\.day) == [day(2)])
    }

    // MARK: Its buttons

    @Test func laterAndNotToday() throws {
        let now = at(20, 31)
        let snoozed = CallPlan.snoozed(CallSettings(ring: true), now: now)
        let ring = try #require(CallPlan.plan(input(now: now, settings: snoozed), calendar: calendar).first)
        #expect(ring.day == today)
        #expect(ring.date == at(21, 1))
        #expect(ring.id == "nina.call.2030-03-14")
        // Snoozed into the quiet hours: none tonight.
        let quiet = CallPlan.snoozed(CallSettings(ring: true), now: at(21, 45))
        #expect(!CallPlan.plan(input(now: at(21, 45), settings: quiet), calendar: calendar).contains { $0.day == today })
        // Not today: none today, tomorrow as usual.
        let skipped = CallPlan.skipped(snoozed, day: today)
        #expect(skipped.snoozedUntil == nil)
        #expect(CallPlan.plan(input(settings: skipped), calendar: calendar).map(\.day) == [day(1), day(2)])
        #expect(CallPlan.Action.allCases.map(\.title) == ["Talk to Nina", "In 30 min", "Not today"])
        #expect(CallPlan.Action.allCases.filter(\.opensApp) == [.talk])
    }

    // MARK: One notification, not two

    @Test func replacesThatEveningsMealReminder() throws {
        // Lunch and dinner open: dinner's "Dinner logged?" (19:30) is replaced, lunch's (13:30) stays.
        let facts = CallPlan.Day(day: today, logged: ["breakfast"], eaten: 520, goal: 2_400)
        let ring = try #require(CallPlan.plan(input(days: [facts]), calendar: calendar).first)
        #expect(ring.replaces == ["dinner"])
        let keys = CallPlan.replacedKeys(CallPlan.plan(input(days: [facts]), calendar: calendar))
        #expect(keys.contains("dinner|2030-03-14"))
        #expect(!keys.contains("lunch|2030-03-14"))
        #expect(CallPlan.replacedReminderIDs(CallPlan.plan(input(days: [facts]), calendar: calendar)).contains("nina.remind.dinner.2030-03-14"))
        // A later reminder delay moves lunch's reminder into the window too.
        var long = input(days: [facts])
        long.reminderDelay = 300
        #expect(CallPlan.plan(long, calendar: calendar).first?.replaces == ["lunch", "dinner"])
        // Little logged but nothing open: nothing to replace.
        #expect(CallPlan.plan(input(days: [complete(0, eaten: 900)]), calendar: calendar).first?.replaces == [])
    }

    @Test func stillNeededAnswersTheStaleRing() {
        let open = CallPlan.Day(day: today, logged: ["breakfast"], eaten: 520, goal: 2_400)
        #expect(CallPlan.stillNeeded(open, at: 20 * 60 + 40, meals: MealSlot.defaults))
        #expect(!CallPlan.stillNeeded(complete(0), at: 20 * 60 + 40, meals: MealSlot.defaults))
    }
}
