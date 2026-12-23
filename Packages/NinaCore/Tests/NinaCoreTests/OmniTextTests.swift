import Foundation
import Testing
@testable import NinaCore

/// Round 9: the day, meal, time and lead-in words in Log Food's text. Today is Wednesday
/// 23 Dec 2026 (made up); whole words only, so food names that contain a meal or a day stay food.
@Suite("Words in Log Food's text")
struct OmniTextTests {
    let calendar = AITestData.calendar
    let today = DayKey(year: 2026, month: 12, day: 23)
    let meals = MealSlot.defaults

    func day(_ offset: Int) -> DayKey { today.adding(days: offset, calendar: calendar) }

    func read(_ text: String, today: DayKey? = nil, meals: [MealSlot]? = nil) -> OmniText.Reading {
        OmniText.read(text, today: today ?? self.today, meals: meals ?? self.meals, calendar: calendar)
    }

    @Test func dayWords() {
        let cases: [(String, Int, String)] = [
            ("gestern 2 Eier", -1, "gestern"), ("Yesterday toast", -1, "Yesterday"), ("heute Linsen", 0, "heute"),
            ("today pasta", 0, "today"), ("vorgestern Pizza", -2, "vorgestern"),
            ("day before yesterday pizza", -2, "day before yesterday"), ("morgen Müsli", 1, "morgen"),
            ("tomorrow oats", 1, "tomorrow"), ("übermorgen Linsen", 2, "übermorgen"),
            ("the day after tomorrow rice", 2, "the day after tomorrow"),
        ]
        for (text, offset, word) in cases {
            let reading = read(text)
            #expect(reading.day == day(offset), "\(text)")
            #expect(reading.dayWord == word, "\(text)")
            #expect(reading.meal == nil, "\(text)")
            #expect(!reading.food.isEmpty, "\(text)")
        }
        #expect(read("gestern 2 Eier").food == "2 Eier")
        #expect(read("2 Eier gestern").food == "2 Eier")
        #expect(read("Uebermorgen Linsen").day == day(2))
    }

    /// On a Wednesday: bare = the latest one up to today, last = before today, next = after today.
    @Test func weekdays() {
        #expect(today.weekday(calendar: calendar) == 3)
        #expect(read("Montag Pizza").day == day(-2))
        #expect(read("am Montag Pizza").food == "Pizza")
        #expect(read("Mittwoch Pizza").day == today)
        #expect(read("Donnerstag Pizza").day == day(-6))
        #expect(read("Sunday pasta").day == day(-3))
        #expect(read("on Sunday pasta").food == "pasta")
        #expect(read("letzten Mittwoch Pizza").day == day(-7))
        #expect(read("last Wednesday pizza").day == day(-7))
        #expect(read("letzten Montag Pizza").day == day(-2))
        #expect(read("vergangenen Freitag Fisch").day == day(-5))
        #expect(read("nächsten Freitag Fisch").day == day(2))
        #expect(read("next Wednesday pizza").day == day(7))
        #expect(read("kommenden Montag Linsen").day == day(5))
        #expect(read("letzten Montag Pizza").dayWord == "letzten Montag")
        #expect(read("letzten Montag Pizza").food == "Pizza")
        // Short names only with a dot or "am"/"on"/a qualifier: "so" and "do" are words too.
        #expect(read("Mo. Pizza").day == day(-2))
        #expect(read("am So Schnitzel").day == day(-3))
        #expect(read("letzten Fr Fisch").day == day(-5))
        #expect(read("so ein Kuchen").day == nil)
        #expect(read("so ein Kuchen").food == "so ein Kuchen")
    }

    @Test func dates() {
        #expect(read("21.12. Pizza").day == day(-2))
        #expect(read("21.12. Pizza").food == "Pizza")
        #expect(read("21.12.2026 Pizza").day == day(-2))
        #expect(read("2026-12-21 Pizza").day == day(-2))
        #expect(read("21. Dezember Pizza").day == day(-2))
        #expect(read("21. Dezember Pizza").food == "Pizza")
        #expect(read("21 Dez Pizza").day == day(-2))
        #expect(read("Dec 21 pizza").day == day(-2))
        #expect(read("Dec 21st pizza").day == day(-2))
        #expect(read("am 2.1. Raclette").day == day(10))
        // Typed on 2 Jan: 30 Dec is last year's.
        let january = DayKey(year: 2027, month: 1, day: 2)
        #expect(read("30.12. Raclette", today: january).day == DayKey(year: 2026, month: 12, day: 30))
        // Out of 30 days back and 60 ahead: not a day, the text stays food.
        let june = read("1.6. Pizza")
        #expect(june.day == nil)
        #expect(june.food == "1.6. Pizza")
        #expect(read("2026-09-01 Pizza").day == nil)
        #expect(read("31.02. Pizza").day == nil)
        // Amounts aren't dates.
        #expect(read("1.5 l Wasser").day == nil)
        #expect(read("1.5 l Wasser").food == "1.5 l Wasser")
    }

    @Test func mealWords() {
        let cases: [(String, String, String)] = [
            ("zum Frühstück Müsli", "breakfast", "Müsli"), ("Müsli zum Frühstück", "breakfast", "Müsli"),
            ("breakfast: oats", "breakfast", "oats"), ("oats for breakfast", "breakfast", "oats"),
            ("in der Früh Kaffee", "breakfast", "Kaffee"), ("morgens Kaffee", "breakfast", "Kaffee"),
            ("Mittagessen Schnitzel", "lunch", "Schnitzel"), ("zu Mittag Suppe", "lunch", "Suppe"),
            ("Suppe mittags", "lunch", "Suppe"), ("Abendessen: Pizza", "dinner", "Pizza"),
            ("Pizza abends", "dinner", "Pizza"), ("am Abend Brot", "dinner", "Brot"), ("supper pasta", "dinner", "pasta"),
            ("Nachtmahl Gulasch", "dinner", "Gulasch"), ("Jause Brot", "snack", "Brot"),
            ("zwischendurch Apfel", "snack", "Apfel"), ("nachmittags Kuchen", "snack", "Kuchen"),
        ]
        for (text, meal, food) in cases {
            let reading = read(text)
            #expect(reading.meal == meal, "\(text)")
            #expect(reading.food == food, "\(text)")
            #expect(reading.day == nil, "\(text)")
        }
        // A meal noun inside a food name stays food.
        #expect(read("Protein Snack").meal == nil)
        #expect(read("Protein Snack").food == "Protein Snack")
        // Only meals that exist.
        let noSnacks = [MealSlot.breakfast, .lunch, .dinner]
        #expect(read("Jause Brot", meals: noSnacks).meal == nil)
        #expect(read("Jause Brot", meals: noSnacks).food == "Jause Brot")
    }

    @Test func ownMealNames() {
        let preworkout = MealSlot(id: "meal-pre", name: "Pre-workout", emoji: "🏋️", minutes: 17 * 60)
        let jause = MealSlot(id: "meal-jause", name: "Zehnerjause", emoji: "🥨", minutes: 10 * 60)
        let own = MealSlot.defaults + [preworkout, jause]
        let reading = read("Pre-workout Banane", meals: own)
        #expect(reading.meal == "meal-pre")
        #expect(reading.mealWord == "Pre-workout")
        #expect(reading.food == "Banane")
        #expect(read("Banane pre workout", meals: own).meal == "meal-pre")
        #expect(read("zur Zehnerjause Semmel", meals: own).meal == "meal-jause")
        #expect(read("zur Zehnerjause Semmel", meals: own).food == "Semmel")
    }

    @Test func dayAndMealTogether() {
        let cases: [(String, Int, String, String)] = [
            ("heute Morgen Müsli", 0, "breakfast", "Müsli"), ("heute früh Kaffee", 0, "breakfast", "Kaffee"),
            ("this morning oats", 0, "breakfast", "oats"), ("morgen früh Müsli", 1, "breakfast", "Müsli"),
            ("tomorrow morning oats", 1, "breakfast", "oats"), ("gestern Abend Pizza", -1, "dinner", "Pizza"),
            ("last night pizza", -1, "dinner", "pizza"), ("morgen Abend Raclette", 1, "dinner", "Raclette"),
            ("tomorrow night curry", 1, "dinner", "curry"), ("heute Abend Pizza", 0, "dinner", "Pizza"),
            ("tonight pasta", 0, "dinner", "pasta"), ("gestern Mittag Schnitzel", -1, "lunch", "Schnitzel"),
        ]
        for (text, offset, meal, food) in cases {
            let reading = read(text)
            #expect(reading.day == day(offset), "\(text)")
            #expect(reading.meal == meal, "\(text)")
            #expect(reading.food == food, "\(text)")
        }
        let evening = read("gestern Abend Pizza")
        #expect(evening.dayWord == "gestern")
        #expect(evening.mealWord == "Abend")
        // "morgen" alone is tomorrow, never breakfast.
        let tomorrow = read("morgen Linsen")
        #expect(tomorrow.day == day(1))
        #expect(tomorrow.meal == nil)
        // The first day and the first meal count; the rest stays food.
        let two = read("gestern Abend Pizza und heute Mittag Salat")
        #expect(two.day == day(-1))
        #expect(two.meal == "dinner")
        #expect(two.food.contains("Salat"))
    }

    @Test func times() {
        #expect(read("um 19:30 Pizza").minutes == 19 * 60 + 30)
        #expect(read("um 19:30 Pizza").food == "Pizza")
        #expect(read("um 8 Müsli").minutes == 8 * 60)
        #expect(read("um 8 Uhr Müsli").food == "Müsli")
        #expect(read("um 19.30 Pizza").minutes == 19 * 60 + 30)
        #expect(read("Pizza at 7 pm").minutes == 19 * 60)
        #expect(read("Pizza at 7 pm").food == "Pizza")
        #expect(read("pizza at 7pm").minutes == 19 * 60)
        #expect(read("toast at 7:15am").minutes == 7 * 60 + 15)
        #expect(read("lunch at 13:00 soup").minutes == 13 * 60)
        #expect(read("lunch at 13:00 soup").meal == "lunch")
        #expect(read("um 25 Pizza").minutes == nil)
        #expect(read("2 Eier").minutes == nil)
    }

    @Test func leadInsAtTheStartOrTheEndOnly() {
        #expect(read("Ich hatte 2 Eier").food == "2 Eier")
        #expect(read("I had 2 eggs and a toast").food == "2 eggs and a toast")
        #expect(read("I've had oats").food == "oats")
        #expect(read("just had a banana").food == "a banana")
        #expect(read("es gab Schnitzel").food == "Schnitzel")
        #expect(read("2 Eier gegessen").food == "2 Eier")
        #expect(read("ein Achtel Rotwein getrunken").food == "ein Achtel Rotwein")
        #expect(read("Gestern hatte ich Pizza").food == "Pizza")
        #expect(read("Gestern hatte ich Pizza").day == day(-1))
        #expect(read("ich hab gestern zum Frühstück 2 Semmeln gegessen").food == "2 Semmeln")
        #expect(read("ich hab gestern zum Frühstück 2 Semmeln gegessen").meal == "breakfast")
        // Not from the middle.
        #expect(read("Kaffee, ich hatte Kuchen").food == "Kaffee, ich hatte Kuchen")
    }

    @Test func foodWordsStayFood() {
        for text in ["Frühstücksei", "Sonntagsbraten", "Brettljause", "Mittagsmenü", "Morgenmüsli", "Snack-Gurken",
                     "Abendbrotbrot mit Butter", "Montagskuchen"] {
            let reading = read(text)
            #expect(reading.food == text, "\(text)")
            #expect(reading.day == nil, "\(text)")
            #expect(reading.meal == nil, "\(text)")
            #expect(reading.minutes == nil, "\(text)")
        }
        #expect(read("2 Frühstückseier gestern").food == "2 Frühstückseier")
    }

    /// A diary day that starts at 4:00: at 1:00 on Thursday it's still Wednesday, and "gestern" is Tuesday.
    @Test func aDiaryDayThatStartsAtFour() throws {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 24
        components.hour = 1
        let night = try #require(calendar.date(from: components))
        let diaryToday = DayKey(date: night, calendar: calendar, dayStartHour: 4)
        #expect(diaryToday == today)
        #expect(read("gestern Pizza", today: diaryToday).day == day(-1))
        #expect(read("heute Pizza", today: diaryToday).day == today)
    }

    @Test func questions() {
        #expect(!OmniText.isQuestion("Kaffee?"))
        #expect(!OmniText.isQuestion("2 Eier?"))
        #expect(OmniText.isQuestion("Wie viel Protein hatte ich gestern?"))
        #expect(OmniText.isQuestion("wieviel kcal hat ein Apfel"))
        #expect(OmniText.isQuestion("What should I eat tonight"))
        #expect(OmniText.isQuestion("Hab ich genug Protein"))
        #expect(OmniText.isQuestion("Reicht das Eiweiß heute?"))
        #expect(!OmniText.isQuestion("can of tuna"))
        #expect(!OmniText.isQuestion("Is"))
        #expect(!OmniText.isQuestion("2 Eier und ein Toast"))
        #expect(!OmniText.isQuestion(""))
        #expect(read("Wie viel Protein hatte ich gestern?").isQuestion)
        #expect(!read("gestern 2 Eier").isQuestion)
    }

    /// What is left goes to quick add as if typed alone.
    @Test func foodPassesOnUnchanged() {
        let plain = read("2 Semmeln mit Butter")
        #expect(plain.food == "2 Semmeln mit Butter")
        #expect(plain == OmniText.Reading(food: "2 Semmeln mit Butter"))
        #expect(QuickParser.parse(plain.food) == QuickParser.parse("2 Semmeln mit Butter"))
        let lines = read("gestern Abend\n2 Eier\n1 Toast")
        #expect(lines.food == "2 Eier\n1 Toast")
        #expect(QuickParser.parse(lines.food) == QuickParser.parse("2 Eier\n1 Toast"))
        #expect(read("2 Eier gestern, 1 Toast").food == "2 Eier, 1 Toast")
        #expect(read("gestern abend 2 eier und toast").food == "2 eier und toast")
        #expect(read("  ").food == "")
    }

    @Test func theSummaryForTheAI() {
        #expect(read("gestern Abend um 19:30 Pizza").summary()
                == "day word \u{201C}gestern\u{201D} → 2026-12-22; meal word \u{201C}Abend\u{201D} → dinner; time 19:30")
        #expect(read("Pizza").summary() == "")
    }
}
