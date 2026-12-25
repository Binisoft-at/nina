import Foundation
import Testing
@testable import NinaCore

/// Round 10: what a still from the food camera leads to – a barcode or a product QR code (no AI),
/// a Nina link (its card first), a nutrition label (no AI) or the ask for a photo of it, a code
/// that isn't food, Nina, setting Nina up, search – and the fallbacks, the live camera's pick and
/// the words. Values are made up.
@Suite("Photo route")
struct PhotoRouteTests {
    static let label = NutritionLabelText.Reading(per100: NutrientValues([.energy: 250, .fat: 9, .carbs: 31, .protein: 10]),
                                                  lines: [.energy, .fat, .carbs, .protein], confidence: .medium)

    func code(_ text: String, _ symbology: FoodCode.Symbology = .qr, area: Double = 0.05) -> PhotoRoute.Code {
        PhotoRoute.Code(FoodCode.read(text, symbology: symbology), area: area)
    }

    @Test func aBarcodeNeedsNoAI() {
        let route = PhotoRoute.plan(codes: [code("9501101542112", .linear)], label: Self.label, ai: .ready)
        #expect(route.steps == [.product("9501101542112"), .label(Self.label), .ai, .search])
        #expect(route.first.needsNoAI)
        #expect(PhotoRoute.headline(route.first) == "No AI needed – here's the data")
        #expect(route.offersNina)
        #expect(route.mayUseAI)
        // Open Food Facts doesn't know it: the label on the same photo, then Nina, then search.
        #expect(route.after(.product("9501101542112")).steps == [.label(Self.label), .ai, .search])
        #expect(route.after(.label(Self.label)).steps == [.ai, .search])
        #expect(route.after(.search).steps == [.search])
    }

    @Test func aProductQRCodeIsABarcodeToo() {
        let route = PhotoRoute.plan(codes: [code("https://example.com/menu", area: 0.2),
                                            code("https://id.gs1.org/01/09506000134352", area: 0.01)],
                                    label: nil, ai: .ready)
        #expect(route.first == .product("9506000134352"))
    }

    @Test func aLabelNeedsNoAI() {
        let route = PhotoRoute.plan(codes: [], label: Self.label, ai: .ready)
        #expect(route.steps == [.label(Self.label), .ai, .search])
        #expect(PhotoRoute.headline(route.first) == "No AI needed – read from the label")
        #expect(PhotoRoute.headline(route.first) == PhotoRoute.noAINeededLabel)
        #expect(PhotoRoute.detail(route.first) == NutritionLabelText.notes)
        var warned = Self.label
        warned.warnings = ["Sugar is more than the carbohydrate – check both."]
        #expect(PhotoRoute.detail(.label(warned)) == "Sugar is more than the carbohydrate – check both.")
    }

    @Test func aMealGoesToNina() {
        let route = PhotoRoute.plan(codes: [], label: nil, ai: .ready)
        #expect(route.steps == [.ai, .search])
        #expect(!route.first.needsNoAI)
        #expect(!route.offersNina)
        #expect(PhotoRoute.headline(.ai) == "Nina is looking at your meal…")
        // A small QR code in the background (a menu's) doesn't stop Nina.
        let menu = PhotoRoute.plan(codes: [code("https://example.com/menu", area: 0.005)], label: nil, ai: .ready)
        #expect(menu.steps == [.ai, .search])
    }

    @Test func aCodeThatIsntFood() {
        let route = PhotoRoute.plan(codes: [code("https://example.com/menu", area: 0.1)], label: nil, ai: .ready)
        #expect(route.steps == [.notFood(.other(host: "example.com")), .ai, .search])
        #expect(PhotoRoute.headline(route.first) == "This code isn't for food")
        #expect(PhotoRoute.detail(route.first) == "It links to example.com.")
        let book = PhotoRoute.plan(codes: [code("9783161484100", .linear, area: 0.03)], label: nil, ai: .off)
        #expect(book.steps == [.notFood(.book), .search])
        // A link that would change the diary is said – what it would do, too – never opened.
        let water = PhotoRoute.plan(codes: [code("nina://water?ml=500")], label: nil, ai: .ready)
        #expect(water.first == .notFood(.closedLink(.water(ml: "500"))))
        #expect(PhotoRoute.headline(water.first) == "Nina doesn't open this link from the camera")
        #expect(PhotoRoute.detail(water.first)
                == "This link adds 500 ml of water. Links that change your diary or start the microphone only open when you tap them.")
        #expect(PhotoRoute.detail(.notFood(.closedLink(.savedMeal(id: "x", meal: nil))))?.hasPrefix("This link logs a saved meal") == true)
    }

    @Test func aNinaLinkShowsItsCardFirst() {
        let route = PhotoRoute.plan(codes: [code("nina://add?meal=lunch")], label: nil, ai: .ready)
        #expect(route.steps == [.link(.add(meal: "lunch", day: nil, text: nil)), .ai, .search])
        // The card says where it goes; it opens only with a tap on Open.
        #expect(PhotoRoute.headline(route.first) == "A Nina link")
        #expect(PhotoRoute.detail(route.first) == "Opens Log Food.")
        #expect(PhotoRoute.detail(.link(.today(day: nil))) == "Opens Today.")
        #expect(PhotoRoute.detail(.link(.score(day: nil))) == "Opens your nutrition score.")
        #expect(!route.first.needsNoAI)
        // Nina is offered instead on a photo.
        #expect(route.offersNina)
        // A product wins over a link on the same photo.
        let both = PhotoRoute.plan(codes: [code("nina://today"), code("96385074", .linear)], label: nil, ai: .ready)
        #expect(both.first == .product("96385074"))
        #expect(!both.steps.contains(.link(.today(day: nil))))
        // A link to the camera itself: the person is there already – Nina looks at the photo.
        let camera = PhotoRoute.plan(codes: [code("nina://photo?meal=lunch"), code("nina://scan")], label: nil, ai: .ready)
        #expect(camera.steps == [.ai, .search])
        #expect(PhotoRoute.isCamera(.photo(meal: nil, day: nil)))
        #expect(PhotoRoute.isCamera(.scan))
        #expect(!PhotoRoute.isCamera(.today(day: nil)))
    }

    @Test func aBarcodeWithoutALabelAsksForOneWhenNobodyKnowsIt() {
        let route = PhotoRoute.plan(codes: [code("9501101542112", .linear)], label: nil, ai: .ready)
        #expect(route.steps == [.product("9501101542112"), .labelPhoto("9501101542112"), .ai, .search])
        #expect(route.after(.product("9501101542112")).first == .labelPhoto("9501101542112"))
        // Nina stays one tap away on that page.
        #expect(route.after(.product("9501101542112")).offersNina)
        #expect(PhotoRoute.headline(.labelPhoto("9501101542112")) == "Nina doesn't know this barcode yet")
        #expect(PhotoRoute.detail(.labelPhoto("9501101542112"))?.contains("keeps this barcode, so the next scan finds it") == true)
        #expect(!PhotoRoute.Step.labelPhoto("9501101542112").needsNoAI)
        // A label on the same photo: no ask – the label is read straight away (unchanged).
        let both = PhotoRoute.plan(codes: [code("9501101542112", .linear)], label: Self.label, ai: .ready)
        #expect(both.steps == [.product("9501101542112"), .label(Self.label), .ai, .search])
    }

    @Test func theProductLineNamesNoSourceBeforeTheLookup() {
        // Own foods with that barcode come first, so the line before the lookup names both.
        let detail = PhotoRoute.detail(.product("96385074"))
        #expect(detail?.contains("your own foods first, then Open Food Facts") == true)
        #expect(PhotoRoute.headline(.product("96385074")) == "No AI needed – here's the data")
    }

    @Test func withoutAskNina() {
        #expect(PhotoRoute.plan(codes: [], label: nil, ai: .off).steps == [.search])
        #expect(PhotoRoute.plan(codes: [], label: nil, ai: .unavailable).steps == [.search])
        let key = PhotoRoute.plan(codes: [], label: nil, ai: .needsKey)
        #expect(key.steps == [.setUpAI(.needsKey), .search])
        #expect(!key.mayUseAI)
        #expect(PhotoRoute.headline(key.first) == "To read a meal photo, set up Ask Nina")
        #expect(PhotoRoute.detail(.setUpAI(.needsKey))?.contains("Settings → AI") == true)
        #expect(PhotoRoute.detail(.setUpAI(.needsConsent))?.contains("your OK") == true)
        #expect(PhotoRoute.detail(.setUpAI(.needsModel))?.contains("Choose a model") == true)
        // A barcode still works without AI (and a photo of its label when nobody knows it).
        let barcode = PhotoRoute.plan(codes: [code("96385074", .linear)], label: nil, ai: .off)
        #expect(barcode.steps == [.product("96385074"), .labelPhoto("96385074"), .search])
        #expect(!barcode.offersNina)
        #expect(PhotoRoute(steps: []).steps == [.search])
    }

    @Test func theLiveCamerasPick() {
        let product = FoodCode.product("96385074")
        let link = FoodCode.link(.today(day: nil))
        #expect(PhotoRoute.liveCode([.other(host: "example.com"), product]) == product)
        #expect(PhotoRoute.liveCode([.other(host: "example.com"), link]) == link)
        // Codes that aren't food only show their hint.
        #expect(PhotoRoute.liveCode([.other(host: "example.com"), .book, .closedLink(.water(ml: nil))]) == nil)
        // A link to the camera itself doesn't open it again; a product next to it still counts.
        #expect(PhotoRoute.liveCode([.link(.photo(meal: nil, day: nil))]) == nil)
        #expect(PhotoRoute.liveCode([.link(.scan), product]) == product)
        #expect(PhotoRoute.liveCode([]) == nil)
    }
}

/// Round 10: the food camera's way in – `nina://photo`, the watch's answer to it, and
/// `LogEntryPoint.photo` (the day and meal it logs to, and how the AI hears it). Days are made up.
@Suite("Photo link and entry point")
struct PhotoLinkTests {
    let calendar = AITestData.calendar
    let today = DayKey(year: 2026, month: 12, day: 23)

    func day(_ offset: Int) -> DayKey { today.adding(days: offset, calendar: calendar) }

    // MARK: nina://photo

    @Test(arguments: [
        NinaLink.photo(meal: nil, day: nil), .photo(meal: "lunch", day: nil),
        .photo(meal: "meal-jause", day: DayKey(year: 2030, month: 3, day: 14)), .photo(meal: nil, day: DayKey(year: 2030, month: 3, day: 14)),
    ])
    func photoLinksReadBack(_ link: NinaLink) {
        #expect(NinaLink.parse(link.url) == link)
        #expect(NinaLink.parse(link.string) == link)
        #expect(link.host == "photo")
    }

    @Test func photoLinksAsWritten() {
        #expect(NinaLink.photo(meal: nil, day: nil).string == "nina://photo")
        #expect(NinaLink.photo(meal: "lunch", day: DayKey(year: 2030, month: 3, day: 14)).string
                == "nina://photo?meal=lunch&day=2030-03-14")
        #expect(NinaLink.parse("nina://photo?day=garbage") == .photo(meal: nil, day: nil))
        #expect(NinaLink.parse("nina://photo?meal=dinner") == .photo(meal: "dinner", day: nil))
        // The camera only opens: a photo link from a code opens it again.
        #expect(FoodCode.opensFromCamera(.photo(meal: nil, day: nil)))
    }

    @Test func theWatchOpensItsLogPage() {
        #expect(WatchLinkAction.action(for: NinaLink.parse("nina://photo")) == .log(meal: nil))
        #expect(WatchLinkAction.action(for: NinaLink.parse("nina://photo?meal=lunch")) == .log(meal: "lunch"))
        #expect(WatchLinkAction.action(for: .photo(meal: nil, day: nil)).page == "log")
    }

    // MARK: LogEntryPoint.photo

    func base(_ entry: LogEntryPoint, at minutes: Int = 13 * 60,
              dayMeals: @escaping (DayKey) -> (logged: Set<String>, planned: Set<String>) = { _ in ([], []) }) -> LogTarget {
        LogTarget.base(entry, today: today, nowMinutes: minutes, meals: MealSlot.defaults, dayMeals: dayMeals, calendar: calendar)
    }

    @Test func aPhotoLogsLikeTheBarOrItsMealCard() {
        // From the bar: the day on screen, the meal of the hour (on a past day the first empty one).
        #expect(base(.photo(day: today, meal: nil)) == LogTarget(day: today, meal: "lunch", daySource: .screen, mealSource: .clock))
        #expect(base(.photo(day: today, meal: nil), at: 19 * 60).meal == "dinner")
        #expect(base(.photo(day: day(-1), meal: nil))
                == LogTarget(day: day(-1), meal: "breakfast", daySource: .screen, mealSource: .firstEmpty))
        // From a meal card: its meal.
        #expect(base(.photo(day: day(-2), meal: "dinner"))
                == LogTarget(day: day(-2), meal: "dinner", daySource: .screen, mealSource: .mealCard))
        // A meal the settings don't have: the meal of the hour.
        #expect(base(.photo(day: today, meal: "brunch")).meal == "lunch")
        // Within 30 days back and 60 ahead, as the bar.
        #expect(base(.photo(day: day(-45), meal: nil)).day == day(-30))
        #expect(base(.photo(day: day(90), meal: nil)).day == day(60))
        // Eaten today, planned on a day ahead.
        let ahead = base(.photo(day: day(1), meal: "lunch"))
        #expect(ahead.status(today: today, nowMinutes: 13 * 60, meals: MealSlot.defaults) == .planned)
        #expect(base(.photo(day: today, meal: "dinner")).status(today: today, nowMinutes: 13 * 60, meals: MealSlot.defaults) == .eaten)
    }

    @Test func theAIHearsWhereThePhotoCameFrom() {
        #expect(LogEntryPoint.photo(day: today, meal: nil).spoken(today: today, calendar: calendar)
                == "a photo from the food camera on Today, showing today")
        #expect(LogEntryPoint.photo(day: day(-1), meal: "dinner").spoken(today: today, calendar: calendar)
                == "a photo from the food camera for the dinner meal, showing yesterday")
        #expect(LogEntryPoint.photo(day: day(-3), meal: "").spoken(today: today, calendar: calendar)
                == "a photo from the food camera on Today, showing 2026-12-20 (Sunday)")
    }
}
