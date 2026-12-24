import Foundation
import Testing
@testable import NinaCore

/// Round 9: which day and meal Log Food logs to – how you came in, then the words, then a pick
/// by hand – and how the bar and the AI name it. Today is Wednesday 23 Dec 2026 (made up).
@Suite("Log target")
struct LogTargetTests {
    let calendar = AITestData.calendar
    let today = DayKey(year: 2026, month: 12, day: 23)
    let meals = MealSlot.defaults

    func day(_ offset: Int) -> DayKey { today.adding(days: offset, calendar: calendar) }

    static func nothing(_ day: DayKey) -> (logged: Set<String>, planned: Set<String>) { ([], []) }

    func base(_ entry: LogEntryPoint, at minutes: Int = 13 * 60,
              dayMeals: (DayKey) -> (logged: Set<String>, planned: Set<String>) = nothing) -> LogTarget {
        LogTarget.base(entry, today: today, nowMinutes: minutes, meals: meals, dayMeals: dayMeals, calendar: calendar)
    }

    func read(_ text: String) -> OmniText.Reading {
        OmniText.read(text, today: today, meals: meals, calendar: calendar)
    }

    func apply(_ text: String, to target: LogTarget, at minutes: Int = 13 * 60, pickedDay: Bool = false,
               pickedMeal: Bool = false,
               dayMeals: (DayKey) -> (logged: Set<String>, planned: Set<String>) = nothing) -> LogTarget {
        target.applying(read(text), pickedDay: pickedDay, pickedMeal: pickedMeal, today: today, nowMinutes: minutes,
                        meals: meals, dayMeals: dayMeals, calendar: calendar)
    }

    // MARK: How you came in

    @Test func eachEntryPoint() {
        let shown = base(.shown(day: day(-1)))
        #expect(shown == LogTarget(day: day(-1), meal: "breakfast", daySource: .screen, mealSource: .firstEmpty))
        let shownToday = base(.shown(day: today))
        #expect(shownToday == LogTarget(day: today, meal: "lunch", daySource: .screen, mealSource: .clock))
        #expect(base(.meal(day: day(-1), meal: "dinner"))
                == LogTarget(day: day(-1), meal: "dinner", daySource: .mealCard, mealSource: .mealCard))
        #expect(base(.link(day: nil, meal: nil)) == LogTarget(day: today, meal: "lunch", daySource: .today, mealSource: .clock))
        #expect(base(.link(day: day(-2), meal: "snack"))
                == LogTarget(day: day(-2), meal: "snack", daySource: .link, mealSource: .link))
        #expect(base(.elsewhere) == LogTarget(day: today, meal: "lunch", daySource: .today, mealSource: .clock))
        #expect(base(.elsewhere, at: 7 * 60).meal == "breakfast")
        #expect(base(.elsewhere, at: 19 * 60).meal == "dinner")
        // The day on screen stays within 30 days back and 60 ahead.
        #expect(base(.shown(day: day(-45))).day == day(-30))
        #expect(base(.shown(day: day(90))).day == day(60))
    }

    @Test func yesterdayOnScreenAndPizza() {
        let logged: (DayKey) -> (logged: Set<String>, planned: Set<String>) = { day in
            day == self.day(-1) ? (["breakfast"], []) : ([], [])
        }
        let target = base(.shown(day: day(-1)), dayMeals: logged)
        let pizza = apply("Pizza", to: target, dayMeals: logged)
        #expect(pizza.day == day(-1))
        #expect(pizza.meal == "lunch")
        #expect(pizza.mealSource == .firstEmpty)
        #expect(pizza.status(today: today, nowMinutes: 13 * 60, meals: meals) == .eaten)
        // All main meals logged: by the clock.
        let full: (DayKey) -> (logged: Set<String>, planned: Set<String>) = { _ in (["breakfast", "lunch", "dinner"], []) }
        let clock = base(.shown(day: day(-1)), at: 16 * 60, dayMeals: full)
        #expect(clock.meal == "snack")
        #expect(clock.mealSource == .clock)
    }

    @Test func aMealCardBeatsTheClock() {
        let target = base(.meal(day: today, meal: "dinner"), at: 8 * 60)
        #expect(target.meal == "dinner")
        #expect(apply("2 Eier", to: target, at: 8 * 60).meal == "dinner")
    }

    @Test func wordsBeatTheScreenAndAPickBeatsWords() {
        let target = base(.shown(day: today))
        let words = apply("gestern Abend Pizza", to: target)
        #expect(words == LogTarget(day: day(-1), meal: "dinner", daySource: .words, mealSource: .words))
        // A day word alone: the meal is worked out again for that day.
        let dayOnly = apply("gestern Pizza", to: target)
        #expect(dayOnly.day == day(-1))
        #expect(dayOnly.meal == "breakfast")
        #expect(dayOnly.mealSource == .firstEmpty)
        // The same day in words keeps the meal.
        let same = apply("heute Pizza", to: target)
        #expect(same.meal == "lunch")
        #expect(same.daySource == .words)
        // Picked by hand: the words don't move it.
        let picked = LogTarget(day: day(1), meal: "lunch", daySource: .screen, mealSource: .clock)
        let both = apply("gestern Abend Pizza", to: picked, pickedDay: true, pickedMeal: true)
        #expect(both == LogTarget(day: day(1), meal: "lunch", daySource: .picked, mealSource: .picked))
        let dayPicked = apply("gestern Abend Pizza", to: picked, pickedDay: true)
        #expect(dayPicked.day == day(1))
        #expect(dayPicked.meal == "dinner")
        #expect(dayPicked.mealSource == .words)
        let mealPicked = apply("gestern Abend Pizza", to: picked, pickedMeal: true)
        #expect(mealPicked.day == day(-1))
        #expect(mealPicked.meal == "lunch")
    }

    @Test func aTimePicksTheMeal() {
        let target = base(.shown(day: today), at: 9 * 60)
        let timed = apply("um 19:30 Pizza", to: target, at: 9 * 60)
        #expect(timed.meal == "dinner")
        #expect(timed.mealSource == .time)
        #expect(timed.minutes == 19 * 60 + 30)
        #expect(timed.status(today: today, nowMinutes: 9 * 60, meals: meals) == .planned)
        // A meal word wins over the time; the time stays the entry's time.
        let both = apply("zum Frühstück um 10:15 Semmel", to: target, at: 11 * 60)
        #expect(both.meal == "breakfast")
        #expect(both.minutes == 10 * 60 + 15)
    }

    @Test func aDayAheadIsPlannedAtTheFirstUnplannedMeal() {
        let planned: (DayKey) -> (logged: Set<String>, planned: Set<String>) = { day in
            day == self.day(1) ? ([], ["breakfast"]) : ([], [])
        }
        let target = base(.shown(day: day(1)), dayMeals: planned)
        #expect(target.meal == "lunch")
        #expect(target.mealSource == .firstUnplanned)
        #expect(target.status(today: today, nowMinutes: 13 * 60, meals: meals) == .planned)
        // Every meal planned: by the clock.
        let all: (DayKey) -> (logged: Set<String>, planned: Set<String>) = { _ in ([], ["breakfast", "lunch", "dinner", "snack"]) }
        #expect(base(.shown(day: day(1)), at: 19 * 60, dayMeals: all).mealSource == .clock)
        // Words for tomorrow plan too.
        let words = apply("morgen Mittag Linsen", to: base(.shown(day: today)))
        #expect(words.day == day(1))
        #expect(words.meal == "lunch")
        #expect(words.status(today: today, nowMinutes: 13 * 60, meals: meals) == .planned)
    }

    @Test func aLinkDayIsClamped() {
        let ahead = base(.link(day: day(5), meal: "lunch"))
        #expect(ahead.day == today)
        #expect(ahead.daySource == .link)
        #expect(base(.link(day: day(-40), meal: nil)).day == day(-30))
        #expect(base(.link(day: day(-3), meal: nil)).day == day(-3))
    }

    @Test func anUnknownMealFallsBack() {
        let card = base(.meal(day: today, meal: "brunch"))
        #expect(card.meal == "lunch")
        #expect(card.mealSource == .clock)
        #expect(card.daySource == .mealCard)
        let link = base(.link(day: day(-1), meal: "gone"))
        #expect(link.meal == "breakfast")
        #expect(link.mealSource == .firstEmpty)
        // No meals set up: the defaults.
        let none = LogTarget.base(.elsewhere, today: today, nowMinutes: 13 * 60, meals: [], dayMeals: Self.nothing,
                                  calendar: calendar)
        #expect(none.meal == "lunch")
    }

    /// "heute Abend Pizza" at 10:00 is a plan; at 18:00 it's dinner now; Dinner's ⊕ at 10:00 is eaten.
    @Test func tonightIsPlannedUntilItsTime() {
        let morning = apply("heute Abend Pizza", to: base(.shown(day: today), at: 10 * 60), at: 10 * 60)
        #expect(morning.day == today)
        #expect(morning.meal == "dinner")
        #expect(morning.status(today: today, nowMinutes: 10 * 60, meals: meals) == .planned)
        let evening = apply("heute Abend Pizza", to: base(.shown(day: today), at: 18 * 60), at: 18 * 60)
        #expect(evening.status(today: today, nowMinutes: 18 * 60, meals: meals) == .eaten)
        let card = base(.meal(day: today, meal: "dinner"), at: 10 * 60)
        #expect(card.status(today: today, nowMinutes: 10 * 60, meals: meals) == .eaten)
        #expect(base(.shown(day: day(-1))).status(today: today, nowMinutes: 10 * 60, meals: meals) == .eaten)
    }

    /// A partial quick add without Nina: the lines found are logged and the rest stays in the field,
    /// without its day and meal words. The log sheet keeps the target the words made as its base,
    /// so the text left still goes there, with the same status and time.
    @Test func theTextLeftKeepsWhereItGoes() {
        let start = base(.shown(day: today))
        let words = apply("gestern abend 2 eier und zwetschkenfleck", to: start)
        #expect(words.day == day(-1))
        #expect(words.meal == "dinner")
        #expect(apply("zwetschkenfleck", to: words) == words)
        // From where it started, the text left would move back to today: why the sheet keeps it.
        #expect(apply("zwetschkenfleck", to: start).day == today)
        // Tonight's plan with a time stays a plan at that time.
        let tonight = apply("heute abend um 19:30 2 eier und zwetschkenfleck", to: base(.shown(day: today), at: 10 * 60),
                            at: 10 * 60)
        let left = apply("zwetschkenfleck", to: tonight, at: 10 * 60)
        #expect(left == tonight)
        #expect(left.meal == "dinner")
        #expect(left.minutes == 19 * 60 + 30)
        #expect(left.status(today: today, nowMinutes: 10 * 60, meals: meals) == .planned)
        // New words in the text left still move it; a pick by hand still holds.
        #expect(apply("heute zwetschkenfleck", to: words).day == today)
        #expect(apply("heute zwetschkenfleck", to: words, pickedDay: true).day == day(-1))
    }

    // MARK: Words

    @Test func theBarNamesTheDay() {
        func target(_ offset: Int, _ meal: String) -> LogTarget {
            LogTarget(day: day(offset), meal: meal, daySource: .screen, mealSource: .clock)
        }
        #expect(target(0, "lunch").barPrompt(today: today, meals: meals, calendar: calendar) == "Today's Lunch – what did you eat?")
        #expect(target(-1, "breakfast").barPrompt(today: today, meals: meals, calendar: calendar)
                == "Yesterday's Breakfast – what did you eat?")
        #expect(target(-3, "dinner").barPrompt(today: today, meals: meals, calendar: calendar)
                == "Sunday's Dinner – what did you eat?")
        #expect(target(-10, "breakfast").barPrompt(today: today, meals: meals, calendar: calendar)
                == "13 Dec · Breakfast – what did you eat?")
        #expect(target(1, "dinner").barPrompt(today: today, meals: meals, calendar: calendar) == "Plan tomorrow's Dinner…")
        #expect(target(3, "dinner").barPrompt(today: today, meals: meals, calendar: calendar) == "Plan Saturday's Dinner…")
        #expect(target(10, "lunch").barPrompt(today: today, meals: meals, calendar: calendar) == "Plan 2 Jan · Lunch…")

        // The middle step, when the question doesn't fit: still names the day, still a way in.
        #expect(target(0, "breakfast").barMedium(today: today, meals: meals, calendar: calendar) == "Log today's Breakfast…")
        #expect(target(-1, "breakfast").barMedium(today: today, meals: meals, calendar: calendar)
                == "Log yesterday's Breakfast…")
        #expect(target(-3, "dinner").barMedium(today: today, meals: meals, calendar: calendar) == "Log Sunday's Dinner…")
        #expect(target(-10, "breakfast").barMedium(today: today, meals: meals, calendar: calendar)
                == "Log 13 Dec · Breakfast…")
        #expect(target(1, "dinner").barMedium(today: today, meals: meals, calendar: calendar) == "Plan tomorrow's Dinner…")
        #expect(target(3, "dinner").barMedium(today: today, meals: meals, calendar: calendar) == "Plan Saturday's Dinner…")
        #expect(target(10, "lunch").barMedium(today: today, meals: meals, calendar: calendar) == "Plan 2 Jan · Lunch…")
        #expect(target(0, "snack").barMedium(today: today, meals: meals, calendar: calendar) == "Log today's Snacks…")
        // Round 10: the step before the shortest – the day and the meal, still "…".
        #expect(target(0, "lunch").barCompact(today: today, meals: meals, calendar: calendar) == "Today's Lunch…")
        #expect(target(-1, "breakfast").barCompact(today: today, meals: meals, calendar: calendar)
                == "Yesterday's Breakfast…")
        #expect(target(-3, "dinner").barCompact(today: today, meals: meals, calendar: calendar) == "Sunday's Dinner…")
        #expect(target(-10, "breakfast").barCompact(today: today, meals: meals, calendar: calendar)
                == "13 Dec · Breakfast…")
        #expect(target(1, "dinner").barCompact(today: today, meals: meals, calendar: calendar) == "Tomorrow's Dinner…")
        #expect(target(3, "dinner").barCompact(today: today, meals: meals, calendar: calendar) == "Saturday's Dinner…")
        #expect(target(10, "lunch").barCompact(today: today, meals: meals, calendar: calendar) == "2 Jan · Lunch…")
        #expect(target(0, "snack").barCompact(today: today, meals: meals, calendar: calendar) == "Today's Snacks…")
        // Each step is shorter than the one before (on days before; ahead the plan line is short already).
        for offset in [0, -1, -3, -10] {
            let one = target(offset, "breakfast")
            let prompt = one.barPrompt(today: today, meals: meals, calendar: calendar)
            let medium = one.barMedium(today: today, meals: meals, calendar: calendar)
            let compact = one.barCompact(today: today, meals: meals, calendar: calendar)
            let short = one.barShort(today: today, meals: meals, calendar: calendar)
            #expect(prompt.count > medium.count)
            #expect(medium.count > compact.count)
            #expect(compact.count > short.count)
        }
        // Ahead too, from the plan line down to the shortest.
        for offset in [1, 3, 10] {
            let one = target(offset, "dinner")
            let medium = one.barMedium(today: today, meals: meals, calendar: calendar)
            let compact = one.barCompact(today: today, meals: meals, calendar: calendar)
            let short = one.barShort(today: today, meals: meals, calendar: calendar)
            #expect(medium.count > compact.count)
            #expect(compact.count > short.count)
        }

        #expect(target(0, "lunch").barShort(today: today, meals: meals, calendar: calendar) == "Today · Lunch")
        #expect(target(-1, "breakfast").barShort(today: today, meals: meals, calendar: calendar) == "Yesterday · Breakfast")
        #expect(target(-3, "dinner").barShort(today: today, meals: meals, calendar: calendar) == "Sun · Dinner")
        #expect(target(-10, "breakfast").barShort(today: today, meals: meals, calendar: calendar) == "13 Dec · Breakfast")
        #expect(target(1, "dinner").barShort(today: today, meals: meals, calendar: calendar) == "Tomorrow · Dinner")
        #expect(target(3, "dinner").barShort(today: today, meals: meals, calendar: calendar) == "Sat · Dinner")
        #expect(target(10, "lunch").barShort(today: today, meals: meals, calendar: calendar) == "2 Jan · Lunch")
        // The meal's own name ("Snacks"), not its id.
        #expect(target(0, "snack").barShort(today: today, meals: meals, calendar: calendar) == "Today · Snacks")
    }

    @Test func theReasonNamesItsSource() {
        let words = apply("gestern Abend Pizza", to: base(.shown(day: today)))
        #expect(words.reasonText(status: .eaten, reading: read("gestern Abend Pizza"), meals: meals, today: today,
                                 calendar: calendar)
                == "2026-12-22 (Tuesday, yesterday) · meal dinner (Dinner, usual 18:30) · eaten. Chosen from: the words \u{201C}gestern Abend\u{201D}.")
        let screen = base(.shown(day: day(-1)))
        #expect(screen.reasonText(status: .eaten, reading: nil, meals: meals, today: today, calendar: calendar)
                .hasSuffix("Chosen from: the day on screen and the first meal with nothing logged that day."))
        let card = base(.meal(day: today, meal: "lunch"))
        #expect(card.reasonText(status: .eaten, reading: nil, meals: meals, today: today, calendar: calendar)
                == "2026-12-23 (Wednesday, today) · meal lunch (Lunch, usual 12:30) · eaten. Chosen from: the Lunch card.")
        let link = base(.link(day: day(-2), meal: "snack"))
        #expect(link.reasonText(status: .eaten, reading: nil, meals: meals, today: today, calendar: calendar)
                .hasSuffix("Chosen from: a reminder or link."))
        let clock = base(.elsewhere)
        #expect(clock.reasonText(status: .eaten, reading: nil, meals: meals, today: today, calendar: calendar)
                .contains("the time of day"))
        let timed = apply("um 19:30 Pizza", to: base(.shown(day: today), at: 9 * 60), at: 9 * 60)
        let timedText = timed.reasonText(status: .planned, reading: read("um 19:30 Pizza"), meals: meals, today: today,
                                         calendar: calendar)
        #expect(timedText.contains("· at 19:30 · planned."))
        #expect(timedText.contains("the time typed (19:30)"))
        let ahead = LogTarget(day: day(2), meal: "dinner", daySource: .picked, mealSource: .picked)
        #expect(ahead.reasonText(status: .planned, reading: nil, meals: meals, today: today, calendar: calendar)
                .hasPrefix("2026-12-25 (Friday) · meal dinner"))
    }

    @Test func howYouCameInForTheAI() {
        #expect(LogEntryPoint.shown(day: day(-1)).spoken(today: today, calendar: calendar) == "the bar on Today, showing yesterday")
        #expect(LogEntryPoint.shown(day: today).spoken(today: today, calendar: calendar) == "the bar on Today, showing today")
        #expect(LogEntryPoint.meal(day: day(-3), meal: "dinner").spoken(today: today, calendar: calendar)
                == "the dinner meal card on Today, showing 2026-12-20 (Sunday)")
        #expect(LogEntryPoint.link(day: nil, meal: nil).spoken(today: today, calendar: calendar) == "a reminder or link")
        #expect(LogEntryPoint.link(day: today, meal: "lunch").spoken(today: today, calendar: calendar)
                == "a reminder or link (day today, meal lunch)")
        #expect(LogEntryPoint.elsewhere.spoken(today: today, calendar: calendar).contains("today"))
    }
}
