import Foundation
import Testing
@testable import NinaCore

// The nina:// route table: every link the app understands reads back to itself, the links the app
// and its widgets, notifications and Shortcuts have always written read exactly as before, and
// anything else is nil. All values are made up.

@Suite("nina:// links")
struct NinaLinkTests {
    static let day = DayKey(year: 2030, month: 3, day: 14)

    static let all: [NinaLink] = [
        .today(day: nil), .today(day: day),
        .add(meal: nil, day: nil, text: nil), .add(meal: "lunch", day: day, text: nil),
        .add(meal: "meal-jause", day: nil, text: "2 eggs and a toast & 200 ml milk"),
        .add(meal: nil, day: nil, text: "Café-Latte + 1/2 Semmel = 300 kcal?#"),
        .log(item: "usda:09040", meal: nil), .log(item: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: "dinner"),
        .quick, .scan,
        .water(ml: nil), .water(ml: "250"), .water(ml: "abc"), .water(ml: ""),
        .weigh(value: nil, check: false), .weigh(value: "74.2", check: false), .weigh(value: "74,2 kg", check: true),
        .weigh(value: nil, check: true),
        .measure(mode: nil), .measure(mode: "weekly"), .measure(mode: "assessment"), .measure(mode: "arm_l"),
        .checkIn,
        .dayType(id: nil), .dayType(id: "gym"), .dayType(id: "rest day"),
        .check(id: nil, state: .done), .check(id: "creatine", state: .done), .check(id: "steps", state: .skipped),
        .check(id: "10k steps/walk", state: nil), .check(id: "Kreatin ✓", state: .done),
        .importCSV, .plan, .progress,
        .review(phase: nil), .review(phase: "cut-1"),
        .foods, .settings, .search,
        .savedMeal(id: "6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: nil),
        .savedMeal(id: "6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: "breakfast"),
        .foods, .settings,
        .ask(text: nil), .ask(text: "How did my week go?"), .ask(text: "Plan Thu & Fri: 2400 kcal, 160 g protein?"),
        .call(reason: nil), .call(reason: "evening"),
    ]

    @Test(arguments: all)
    func everyLinkReadsBackToItself(_ link: NinaLink) {
        #expect(NinaLink.parse(link.url) == link)
        #expect(NinaLink.parse(link.string) == link)
        #expect(link.url.absoluteString == link.string)
        #expect(link.string.hasPrefix("nina://\(link.host)"))
    }

    @Test func anotherSchemeWorksBothWays() {
        let link = NinaLink.add(meal: "lunch", day: Self.day, text: nil)
        #expect(link.string(scheme: "ninadev") == "ninadev://add?meal=lunch&day=2030-03-14")
        #expect(NinaLink.parse(link.url(scheme: "ninadev"), scheme: "ninadev") == link)
        // Nina's own scheme isn't the other one's.
        #expect(NinaLink.parse(link.url(scheme: "ninadev")) == nil)
    }

    @Test func theLinksNinaHasAlwaysWrittenReadAsBefore() {
        func parse(_ text: String) -> NinaLink? { NinaLink.parse(text) }
        #expect(parse("nina://add") == .add(meal: nil, day: nil, text: nil))
        // A reminder's "Log Now" (Notifications: meal, then day).
        #expect(parse("nina://add?meal=lunch&day=2030-03-14") == .add(meal: "lunch", day: Self.day, text: nil))
        #expect(parse("nina://add?day=garbage") == .add(meal: nil, day: nil, text: nil))
        #expect(parse("nina://today") == .today(day: nil))
        #expect(parse("nina://today?day=2030-03-14") == .today(day: Self.day))
        #expect(parse("nina://water") == .water(ml: nil))
        #expect(parse("nina://water?ml=250") == .water(ml: "250"))
        // Not an amount: kept as written, so the app can say so.
        #expect(parse("nina://water?ml=lots") == .water(ml: "lots"))
        #expect(parse("nina://quick") == .quick)
        #expect(parse("nina://weigh") == .weigh(value: nil, check: false))
        #expect(parse("nina://weigh?value=74.2") == .weigh(value: "74.2", check: false))
        #expect(parse("nina://weigh?value=74.25&check=1") == .weigh(value: "74.25", check: true))
        #expect(parse("nina://measure?mode=weekly") == .measure(mode: "weekly"))
        #expect(parse("nina://measure?mode=full") == .measure(mode: "full"))
        #expect(parse("nina://measure?mode=assessment") == .measure(mode: "assessment"))
        #expect(parse("nina://measure?mode=waist") == .measure(mode: "waist"))
        #expect(parse("nina://measure") == .measure(mode: nil))
        #expect(parse("nina://checkin") == .checkIn)
        #expect(parse("nina://daytype/gym") == .dayType(id: "gym"))
        #expect(parse("nina://daytype") == .dayType(id: nil))
        #expect(parse("nina://daytype/") == .dayType(id: nil))
        #expect(parse("nina://check/creatine") == .check(id: "creatine", state: .done))
        #expect(parse("nina://check/creatine?state=done") == .check(id: "creatine", state: .done))
        #expect(parse("nina://check/creatine?state=skipped") == .check(id: "creatine", state: .skipped))
        #expect(parse("nina://check/creatine?state=open") == .check(id: "creatine", state: nil))
        // A state Nina doesn't know ticks it, as before.
        #expect(parse("nina://check/creatine?state=maybe") == .check(id: "creatine", state: .done))
        #expect(parse("nina://check") == .check(id: nil, state: .done))
        #expect(parse("nina://import") == .importCSV)
        #expect(parse("nina://plan") == .plan)
        #expect(parse("nina://progress") == .progress)
        #expect(parse("nina://review/cut-1") == .review(phase: "cut-1"))
        #expect(parse("nina://review") == .review(phase: nil))
    }

    @Test func theCoachWidgetsLinksAreTheSame() {
        // CoachSnapshot.Link writes these; NinaLink reads each one.
        let pairs: [(CoachSnapshot.Link, NinaLink)] = [
            (.weighIn, .weigh(value: nil, check: false)),
            (.measure(.weekly), .measure(mode: "weekly")),
            (.measure(.full), .measure(mode: "full")),
            (.measure(.assessment), .measure(mode: "assessment")),
            (.check("creatine"), .check(id: "creatine", state: .done)),
            (.check("10k steps"), .check(id: "10k steps", state: .done)),
            (.progress, .progress), (.plan, .plan), (.today, .today(day: nil)),
        ]
        for (coach, link) in pairs {
            #expect(NinaLink.parse(coach.url(scheme: "nina")) == link)
        }
    }

    @Test func newRoutes() {
        #expect(NinaLink.scan.string == "nina://scan")
        #expect(NinaLink.foods.string == "nina://foods")
        #expect(NinaLink.settings.string == "nina://settings")
        #expect(NinaLink.log(item: "usda:09040", meal: "lunch").string == "nina://log?item=usda%3A09040&meal=lunch")
        // A log link without its item opens the log sheet.
        #expect(NinaLink.parse("nina://log?meal=lunch") == .add(meal: "lunch", day: nil, text: nil))
        #expect(NinaLink.add(meal: nil, day: nil, text: "2 eggs & toast").string == "nina://add?text=2%20eggs%20%26%20toast")
    }

    @Test func quickActionRoutes() {
        #expect(NinaLink.search.string == "nina://search")
        let id = "6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B"
        #expect(NinaLink.savedMeal(id: id, meal: "breakfast").string == "nina://savedmeal?id=\(id)&meal=breakfast")
        // Without its id: the log sheet.
        #expect(NinaLink.parse("nina://savedmeal?meal=lunch") == .add(meal: "lunch", day: nil, text: nil))
        #expect(NinaLink.parse("nina://savedmeal?id=") == .add(meal: nil, day: nil, text: nil))
    }

    @Test func askNina() {
        #expect(NinaLink.ask(text: nil).string == "nina://ask")
        #expect(NinaLink.ask(text: "Am I eating enough protein?").string == "nina://ask?text=Am%20I%20eating%20enough%20protein%3F")
        #expect(NinaLink.parse("nina://ask") == .ask(text: nil))
        #expect(NinaLink.parse("nina://ask?text=Wie%20war%20meine%20Woche%3F") == .ask(text: "Wie war meine Woche?"))
        // The question is only typed in, never sent by the link: an empty one is none.
        #expect(NinaLink.parse("nina://ask?text=") == .ask(text: ""))
    }

    @Test func numbersAreWrittenPlainly() {
        #expect(NinaLink.water(milliliters: 250).string == "nina://water?ml=250")
        #expect(NinaLink.water(milliliters: 330.4).string == "nina://water?ml=330")
        #expect(NinaLink.weigh(kilograms: 74.25, check: true).string == "nina://weigh?value=74.25&check=1")
        #expect(NinaLink.weigh(kilograms: 80).string == "nina://weigh?value=80")
    }

    @Test func anythingElseIsNil() {
        #expect(NinaLink.parse("nina://") == nil)
        #expect(NinaLink.parse("nina://unknown") == nil)
        #expect(NinaLink.parse("https://example.com/add") == nil)
        #expect(NinaLink.parse(URL(fileURLWithPath: "/tmp/foods.csv")) == nil)
        #expect(NinaLink.parse("") == nil)
        #expect(NinaLink.parse("not a link") == nil)
    }

    // MARK: In words (the food camera's link card)

    @Test(arguments: all)
    func everyLinkSaysWhatItDoes(_ link: NinaLink) {
        let words = link.inWords
        #expect(!words.isEmpty)
        #expect(words.first?.isUppercase == true)
        #expect(!words.hasSuffix("."))
        #expect(!words.contains("nina://"))
        // A link the camera may open only shows something: its card says where it goes.
        if FoodCode.opensFromCamera(link) {
            #expect(words.hasPrefix("Opens "), "\(link): \(words)")
        }
    }

    @Test func linksInPlainWords() {
        #expect(NinaLink.today(day: nil).inWords == "Opens Today")
        #expect(NinaLink.today(day: Self.day).inWords == "Opens Today on 14 Mar 2030")
        #expect(NinaLink.add(meal: "lunch", day: nil, text: nil).inWords == "Opens Log Food")
        #expect(NinaLink.add(meal: nil, day: nil, text: "2 eggs").inWords == "Opens Log Food with \u{201C}2 eggs\u{201D} typed in")
        #expect(NinaLink.add(meal: nil, day: nil, text: "  ").inWords == "Opens Log Food")
        #expect(NinaLink.log(item: "usda:09040", meal: nil).inWords == "Opens a food in Log Food")
        #expect(NinaLink.log(item: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: nil).inWords == "Opens a saved meal in Log Food")
        #expect(NinaLink.score(day: nil).inWords == "Opens your nutrition score")
        #expect(NinaLink.score(day: Self.day).inWords == "Opens your nutrition score for 14 Mar 2030")
        #expect(NinaLink.ask(text: nil).inWords == "Opens Ask Nina")
        #expect(NinaLink.measure(mode: "assessment").inWords == "Opens the body-fat measurement")
        #expect(NinaLink.photo(meal: nil, day: nil).inWords == "Opens the food camera")
        // Long typed text is shortened.
        let long = NinaLink.ask(text: String(repeating: "a", count: 80)).inWords
        #expect(long.count < 80)
        #expect(long.contains("\u{2026}"))
        // Links that would change something say what they would change.
        #expect(NinaLink.water(ml: nil).inWords == "Adds a glass of water")
        #expect(NinaLink.water(ml: "250").inWords == "Adds 250 ml of water")
        #expect(NinaLink.water(ml: "abc").inWords == "Adds water")
        #expect(NinaLink.weigh(value: "74.2", check: false).inWords == "Saves a weigh-in of 74.2 kg")
        #expect(NinaLink.weigh(value: "74.2", check: true).inWords == "Opens the weigh-in with 74.2 kg")
        #expect(NinaLink.weigh(value: nil, check: false).inWords == "Opens the weigh-in")
        #expect(NinaLink.check(id: "creatine", state: .done).inWords == "Ticks \u{201C}creatine\u{201D} for today")
        #expect(NinaLink.check(id: "steps", state: .skipped).inWords == "Marks \u{201C}steps\u{201D} as not today")
        #expect(NinaLink.dayType(id: "gym").inWords == "Sets today's day type to \u{201C}gym\u{201D}")
        #expect(NinaLink.dayType(id: nil).inWords == "Sets today back to your schedule")
        #expect(NinaLink.savedMeal(id: "x", meal: nil).inWords == "Logs a saved meal right away")
        #expect(NinaLink.call(reason: nil).inWords == "Opens Talk to Nina")
    }

    @Test func emptyPathIdsMeanNone() {
        #expect(NinaLink.parse(NinaLink.check(id: "", state: .done).url) == .check(id: nil, state: .done))
        #expect(NinaLink.parse(NinaLink.review(phase: "").url) == .review(phase: nil))
    }
}
