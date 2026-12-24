import Foundation
import Testing
@testable import NinaCore

/// What Nina hands Thalia (Binisoft exchange, format v1): the day facts, the day files and
/// `source.json`. Neutral made-up records; the fixtures in Fixtures/exchange are Thalia's.
@Suite("Thalia exchange")
struct ThaliaExchangeTests {
    static let vienna = TimeZone(identifier: "Europe/Vienna") ?? .current
    static let utc = TimeZone(identifier: "UTC") ?? .current
    static let today = "2026-11-22"

    static func time(_ text: String) -> Date {
        ExchangeDate.parse(text) ?? Date(timeIntervalSince1970: 0)
    }

    /// Breakfast, lunch and dinner on the 22nd: 1,785.6 kcal, 104.56 g protein, 182.48 g carbs, 60.64 g fat.
    static let meals: [ThaliaFeed.FoodRecord] = [
        ThaliaFeed.FoodRecord(id: "entry-1", day: today, time: time("2026-11-22T07:15:00+01:00"),
                              energy: 410, protein: 21.3, carbs: 52.15, fat: 12.04),
        ThaliaFeed.FoodRecord(id: "entry-2", day: today, time: time("2026-11-22T12:30:00+01:00"),
                              energy: 655.4, protein: 38.26, carbs: 70, fat: 20.5),
        ThaliaFeed.FoodRecord(id: "entry-3", day: today, time: time("2026-11-22T19:00:30.250+01:00"),
                              energy: 720.2, protein: 45, carbs: 60.33, fat: 28.1),
    ]

    /// Three glasses on the 22nd: 1,080.4 ml.
    static let drinks: [ThaliaFeed.WaterRecord] = [
        ThaliaFeed.WaterRecord(id: "water-1", day: today, time: time("2026-11-22T08:00:00+01:00"), milliliters: 250),
        ThaliaFeed.WaterRecord(id: "water-2", day: today, time: time("2026-11-22T14:10:00+01:00"), milliliters: 500),
        ThaliaFeed.WaterRecord(id: "water-3", day: today, time: time("2026-11-22T21:00:00+01:00"), milliliters: 330.4),
    ]

    /// The facts of the six table metrics and the five checks – what Nina 1.6 to 1.8 wrote, and still
    /// writes unchanged. The facts beyond the table (Nina 1.9.0: the first and last meal of these
    /// meals, fiber, targets, the score …) have their own tests in ThaliaDayFactsTests.
    static func facts(_ food: [ThaliaFeed.FoodRecord] = meals, _ water: [ThaliaFeed.WaterRecord] = drinks,
                      today: String = today, timeZone: TimeZone = vienna) -> [String: [ExchangeFact]] {
        old(ThaliaFeed.facts(food: food, water: water, today: today, timeZone: timeZone))
    }

    /// Only the table metrics and the checks of each day; a day left with nothing is dropped.
    static func old(_ facts: [String: [ExchangeFact]]) -> [String: [ExchangeFact]] {
        facts.compactMapValues { list in
            let kept = list.filter { $0.kind == "habit.done" || ThaliaFeed.metricIDs.contains($0.metric ?? "") }
            return kept.isEmpty ? nil : kept
        }
    }

    static func value(_ facts: [ExchangeFact]?, _ metric: String) -> Double? {
        facts?.first { $0.metric == metric }?.value
    }

    // MARK: 1. Facts

    @Test func factsHaveTheExchangeShape() throws {
        let day = try #require(Self.facts()[Self.today])
        #expect(day.map(\.id).sorted() == ["carbs_g-2026-11-22", "fat_g-2026-11-22", "kcal-2026-11-22", "protein_g-2026-11-22",
                                           "water_ml-2026-11-22"])
        let pattern = try Regex(#"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(Z|[+-]\d{2}:\d{2})"#)
        for fact in day {
            let metric = try #require(fact.knownMetric)
            #expect(fact.kind == "value")
            #expect(fact.knownKind == .value)
            #expect(fact.ref == metric.id)
            #expect(fact.metric == metric.id)
            #expect(fact.refTitle == metric.title)
            #expect(fact.unit == metric.unit)
            #expect(fact.origin == "app")
            #expect(fact.isFromApp)
            #expect(fact.title == nil)
            #expect(fact.thalia == nil)
            let at = try #require(fact.at)
            #expect(at.wholeMatch(of: pattern) != nil, "\(at)")
            #expect(!at.contains("."))
        }
        #expect(day.first { $0.metric == "kcal" }?.refTitle == "Kalorien")
        #expect(day.first { $0.metric == "carbs_g" }?.refTitle == "Kohlenhydrate")
        #expect(day.first { $0.metric == "fat_g" }?.refTitle == "Fett")
        #expect(day.first { $0.metric == "water_ml" }?.refTitle == "Wasser")
    }

    @Test func factsAreStableOnEveryDevice() throws {
        let first = Self.facts()
        let again = Self.facts()
        // Another device fetches the same records in another order.
        let shuffled = Self.facts(Self.meals.reversed(), [Self.drinks[1], Self.drinks[2], Self.drinks[0]])
        #expect(first == again)
        #expect(first == shuffled)
        let file = ExchangeDayFile(source: "nina", day: Self.today, generatedAt: "2026-11-22T21:15:00+01:00", facts: first[Self.today] ?? [])
        let other = ExchangeDayFile(source: "nina", day: Self.today, generatedAt: "2026-11-22T21:15:00+01:00", facts: shuffled[Self.today] ?? [])
        #expect(try file.encoded() == other.encoded())
    }

    @Test func atIsTheLatestRecordOfTheMetric() throws {
        let day = try #require(Self.facts()[Self.today])
        // The dinner at 19:00:30.250 without its fraction; water has its own latest time.
        #expect(day.first { $0.metric == "kcal" }?.at == "2026-11-22T19:00:30+01:00")
        #expect(day.first { $0.metric == "fat_g" }?.at == "2026-11-22T19:00:30+01:00")
        #expect(day.first { $0.metric == "water_ml" }?.at == "2026-11-22T21:00:00+01:00")
        // Sorted by at, then id.
        #expect(day.map(\.metric) == ["carbs_g", "fat_g", "kcal", "protein_g", "water_ml"])
    }

    @Test func atIsCutToTheWholeSecond() {
        // This device holds the dinner at …30.9996; another one got it through iCloud to the
        // millisecond (…30.999). Both write :30 – never :31 on one of them.
        var here = Self.meals
        here[2].time = Self.time("2026-11-22T19:00:30.9996+01:00")
        var there = Self.meals
        there[2].time = Self.time("2026-11-22T19:00:30.999+01:00")
        let mine = Self.facts(here, Self.drinks)
        #expect(mine == Self.facts(there, Self.drinks))
        #expect(mine[Self.today]?.first { $0.metric == "kcal" }?.at == "2026-11-22T19:00:30+01:00")
        // The same for the day of a record without a stored day: 23:59:59.9996 stays on its day.
        let late = ThaliaFeed.FoodRecord(id: "late", day: "", time: Self.time("2026-11-22T23:59:59.9996+01:00"),
                                         energy: 100, protein: 1, carbs: 2, fat: 3)
        #expect(Self.facts([late], [])[Self.today]?.first?.at == "2026-11-22T23:59:59+01:00")
    }

    /// The exact bytes: keys sorted, compact, numbers without ".0", dates without fractions, facts
    /// by (at, id) – what every device writes for the same diary.
    @Test func theFilesAreTheseBytes() throws {
        let folder = TemporaryFolder()
        let now = Self.time("2026-11-22T21:15:00.700+01:00")
        try ThaliaExchangeWriter.sync(Self.facts(), source: ThaliaFeed.source, appFolder: folder.app, today: Self.today, now: now,
                                      timeZone: Self.vienna)
        let day = try String(decoding: Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today)),
                             as: UTF8.self)
        func fact(_ metric: String, _ title: String, _ unit: String, _ value: String, at: String) -> String {
            #"{"at":"\#(at)","id":"\#(metric)-2026-11-22","kind":"value","metric":"\#(metric)","origin":"app","ref":"\#(metric)","refTitle":"\#(title)","unit":"\#(unit)","value":\#(value)}"#
        }
        let dinner = "2026-11-22T19:00:30+01:00"
        let facts = [
            fact("carbs_g", "Kohlenhydrate", "g", "182.5", at: dinner), fact("fat_g", "Fett", "g", "60.6", at: dinner),
            fact("kcal", "Kalorien", "kcal", "1786", at: dinner), fact("protein_g", "Protein", "g", "104.6", at: dinner),
            fact("water_ml", "Wasser", "ml", "1080", at: "2026-11-22T21:00:00+01:00"),
        ]
        #expect(day == #"{"day":"2026-11-22","facts":["# + facts.joined(separator: ",")
            + #"],"generatedAt":"2026-11-22T21:15:00+01:00","source":"nina","v":1}"#)

        try ThaliaExchangeWriter.syncSource(ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: now, timeZone: Self.vienna),
                                            appFolder: folder.app, today: Self.today, timeZone: Self.vienna)
        let source = try String(decoding: Data(contentsOf: BinisoftExchange.exchangeFolder(appFolder: folder.app)
            .appendingPathComponent("source.json")), as: UTF8.self)
        let refs = [("kcal", "Kalorien"), ("protein_g", "Protein"), ("carbs_g", "Kohlenhydrate"), ("fat_g", "Fett"), ("water_ml", "Wasser"),
                    ("body_weight_kg", "Gewicht")]
            .map { #"{"id":"\#($0.0)","kind":"metric","title":"\#($0.1)"}"# }
            + [("logged", "Tag erfasst"), ("kcal_in_band", "Kalorien im Zielbereich"), ("protein_target", "Protein-Ziel erreicht"),
               ("on_plan", "Nach Plan"), ("water_target", "Wasser-Ziel erreicht")]
            .map { #"{"id":"\#($0.0)","kind":"habit","title":"\#($0.1)"}"# }
            // Nina 1.9.0: the metrics beyond the v1 table (the score for Thalia, the rest for Hera).
            + [("nutrition_score", "Ernährungswert"), ("nutrition_final", "Ernährungswert endgültig"),
               ("fiber_g", "Ballaststoffe"), ("sugar_g", "Zucker"),
               ("saturated_fat_g", "Gesättigte Fette"), ("sodium_mg", "Natrium"), ("caffeine_mg", "Koffein"),
               ("alcohol_g", "Alkohol"), ("first_meal", "Erste Mahlzeit"), ("last_meal", "Letzte Mahlzeit"),
               ("kcal_target", "Kalorien-Ziel"), ("protein_target_g", "Protein-Ziel")]
            .map { #"{"id":"\#($0.0)","kind":"metric","title":"\#($0.1)"}"# }
        #expect(source == #"{"app":"Nina","appVersion":"1.1.0","generatedAt":"2026-11-22T21:15:00+01:00","refs":["#
            + refs.joined(separator: ",") + #"],"source":"nina","v":1}"#)
    }

    @Test func valuesAreRoundedTheSameEverywhere() {
        #expect(ThaliaFeed.rounded(1785.6, unit: "kcal") == 1786)
        #expect(ThaliaFeed.rounded(104.56, unit: "g") == 104.6)
        #expect(ThaliaFeed.rounded(182.46, unit: "g") == 182.5)
        #expect(ThaliaFeed.rounded(1080.4, unit: "ml") == 1080)
        #expect(ThaliaFeed.rounded(-0.01, unit: "g").sign == .plus)
        #expect(ThaliaFeed.rounded(.nan, unit: "kcal") == 0)
        let day = Self.facts()[Self.today]
        #expect(Self.value(day, "kcal") == 1786)
        #expect(Self.value(day, "water_ml") == 1080)
    }

    // MARK: 2. The day in the device's time zone

    @Test func theDayFollowsTheTimeZone() throws {
        let late = Self.time("2026-11-22T23:30:00Z")
        #expect(ExchangeDate.day(late, timeZone: Self.vienna) == "2026-11-23")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.vienna
        // The diary day Nina stores for it when it is logged in Vienna.
        #expect(DayKey(date: late, calendar: calendar).rawValue == "2026-11-23")

        // A record without a stored day falls back to the time's day.
        let snack = ThaliaFeed.FoodRecord(id: "late", day: "", time: late, energy: 200, protein: 4, carbs: 30, fat: 7)
        let inVienna = Self.facts([snack], [], today: "2026-11-23")
        #expect(inVienna["2026-11-22"] == nil)
        #expect(inVienna["2026-11-23"]?.first { $0.metric == "kcal" }?.at == "2026-11-23T00:30:00+01:00")
        let inUTC = Self.facts([snack], [], today: "2026-11-23", timeZone: Self.utc)
        #expect(inUTC["2026-11-22"]?.first { $0.metric == "kcal" }?.at == "2026-11-22T23:30:00Z")

        // A stored diary day wins (the day-start hour already chose it).
        let stored = ThaliaFeed.FoodRecord(id: "late", day: "2026-11-22", time: late, energy: 200, protein: 4, carbs: 30, fat: 7)
        #expect(Self.facts([stored], [], today: "2026-11-23")["2026-11-22"]?.count == 4)
    }

    // MARK: 3. Write and read back

    @Test func writtenFilesReadBack() throws {
        let folder = TemporaryFolder()
        let facts = Self.facts()
        let now = Self.time("2026-11-22T21:15:00.700+01:00")
        #expect(try ThaliaExchangeWriter.sync(facts, source: ThaliaFeed.source, appFolder: folder.app, today: Self.today, now: now,
                                              timeZone: Self.vienna))
        let data = try Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today))
        let read = try ExchangeReader.dayFile(data, folder: "Nina", fileName: "2026-11-22.json").get()
        #expect(read.skipped.isEmpty)
        #expect(read.file.source == "nina")
        #expect(read.file.day == Self.today)
        #expect(read.file.v == 1)
        #expect(read.file.generatedAt == "2026-11-22T21:15:00+01:00")
        #expect(read.file.facts == facts[Self.today])
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("\n"))
        #expect(!text.contains("\\/"))

        let info = ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: now, timeZone: Self.vienna)
        #expect(try ThaliaExchangeWriter.syncSource(info, appFolder: folder.app, today: Self.today, timeZone: Self.vienna))
        let sourceURL = BinisoftExchange.exchangeFolder(appFolder: folder.app).appendingPathComponent("source.json")
        let source = try ExchangeReader.source(try Data(contentsOf: sourceURL), folder: "Nina").get()
        #expect(source.source == "nina")
        #expect(source.app == "Nina")
        #expect(source.appVersion == "1.1.0")
        #expect(source.refs == ThaliaFeed.refs)
    }

    @Test func sourceRefsAreTheSixMetricsThenTheFiveChecks() {
        #expect(ThaliaFeed.source == "nina")
        // Six metrics, five checks, then (Nina 1.9.0) the twelve metrics beyond the table.
        #expect(ThaliaFeed.refs.count == 23)
        let metrics = Array(ThaliaFeed.refs.prefix(6))
        #expect(metrics.map(\.id) == ["kcal", "protein_g", "carbs_g", "fat_g", "water_ml", "body_weight_kg"])
        #expect(metrics.map(\.title) == ["Kalorien", "Protein", "Kohlenhydrate", "Fett", "Wasser", "Gewicht"])
        #expect(metrics.allSatisfy { $0.kind == "metric" })
        #expect(metrics.last == ExchangeRef(id: "body_weight_kg", title: "Gewicht", kind: "metric"))
        let checks = Array(ThaliaFeed.refs.dropFirst(6).prefix(5))
        #expect(checks.map(\.id) == ["logged", "kcal_in_band", "protein_target", "on_plan", "water_target"])
        #expect(checks.map(\.title) == ["Tag erfasst", "Kalorien im Zielbereich", "Protein-Ziel erreicht", "Nach Plan",
                                        "Wasser-Ziel erreicht"])
        #expect(checks.allSatisfy { $0.kind == "habit" })
    }

    // MARK: 4. Syncing the day files

    @Test func unchangedFactsLeaveTheFileAlone() throws {
        let folder = TemporaryFolder()
        let url = BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today)
        try ThaliaExchangeWriter.sync(Self.facts(), source: "nina", appFolder: folder.app, today: Self.today,
                                      now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
        let before = try Data(contentsOf: url)
        let changed = try ThaliaExchangeWriter.sync(Self.facts(), source: "nina", appFolder: folder.app, today: Self.today,
                                                    now: Self.time("2026-11-22T21:00:00+01:00"), timeZone: Self.vienna)
        #expect(!changed)
        let after = try Data(contentsOf: url)
        #expect(after == before)
        #expect(try ExchangeReader.dayFile(after).get().file.generatedAt == "2026-11-22T20:00:00+01:00")
    }

    @Test func aRemovedFactIsGoneFromTheFile() throws {
        let folder = TemporaryFolder()
        try ThaliaExchangeWriter.sync(Self.facts(), source: "nina", appFolder: folder.app, today: Self.today,
                                      now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
        // The water logs were deleted.
        let changed = try ThaliaExchangeWriter.sync(Self.facts(Self.meals, []), source: "nina", appFolder: folder.app,
                                                    today: Self.today, now: Self.time("2026-11-22T21:00:00+01:00"), timeZone: Self.vienna)
        #expect(changed)
        let file = try ExchangeReader.dayFile(Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today))).get().file
        #expect(file.facts.count == 4)
        #expect(!file.facts.contains { $0.metric == "water_ml" })
        #expect(file.generatedAt == "2026-11-22T21:00:00+01:00")
    }

    @Test func daysWithoutFactsOrFileGetNoFile() throws {
        let folder = TemporaryFolder()
        try ThaliaExchangeWriter.sync(Self.facts(), source: "nina", appFolder: folder.app, today: Self.today,
                                      now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
        let names = try FileManager.default.contentsOfDirectory(atPath: BinisoftExchange.daysFolder(appFolder: folder.app).path)
        #expect(names == ["2026-11-22.json"])
        // Nothing at all: no folder either.
        let empty = TemporaryFolder()
        #expect(try !ThaliaExchangeWriter.sync([:], source: "nina", appFolder: empty.app, today: Self.today, now: Date()))
        #expect(!FileManager.default.fileExists(atPath: BinisoftExchange.daysFolder(appFolder: empty.app).path))
    }

    @Test func aDayThatLostItsFactsGetsAnEmptyList() throws {
        let folder = TemporaryFolder()
        let url = BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today)
        try ThaliaExchangeWriter.sync(Self.facts(), source: "nina", appFolder: folder.app, today: Self.today,
                                      now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
        #expect(try ThaliaExchangeWriter.sync([:], source: "nina", appFolder: folder.app, today: Self.today,
                                              now: Self.time("2026-11-22T21:00:00+01:00"), timeZone: Self.vienna))
        let data = try Data(contentsOf: url)
        #expect(String(decoding: data, as: UTF8.self).contains("\"facts\":[]"))
        #expect(try ExchangeReader.dayFile(data, folder: "Nina", fileName: "2026-11-22.json").get().file.facts.isEmpty)
        // Switched off stays off: the next empty pass writes nothing.
        #expect(try !ThaliaExchangeWriter.sync([:], source: "nina", appFolder: folder.app, today: Self.today,
                                               now: Self.time("2026-11-22T22:00:00+01:00"), timeZone: Self.vienna))
        #expect(try Data(contentsOf: url) == data)
    }

    @Test func expiredDayFilesAreDeleted() throws {
        let names = ["2026-09-20.json", "2026-09-21.json", "2026-11-22.json", ".x.json"]
        #expect(BinisoftExchange.expiredDayFiles(names, today: "2026-11-22") == ["2026-09-20.json"])

        let folder = TemporaryFolder()
        let days = BinisoftExchange.daysFolder(appFolder: folder.app)
        try FileManager.default.createDirectory(at: days, withIntermediateDirectories: true)
        for name in names {
            try Data("{}".utf8).write(to: days.appendingPathComponent(name))
        }
        #expect(try ThaliaExchangeWriter.sync(Self.facts(), source: "nina", appFolder: folder.app, today: Self.today,
                                              now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna))
        let left = try FileManager.default.contentsOfDirectory(atPath: days.path).sorted()
        #expect(left == [".x.json", "2026-09-21.json", "2026-11-22.json"])
        #expect(try !ThaliaExchangeWriter.removeExpired(appFolder: folder.app, today: Self.today))
    }

    @Test func aDayThatCantBeWrittenDoesntStopTheOthers() throws {
        let folder = TemporaryFolder()
        let yesterday = "2026-11-21"
        // A folder (not a file) sits where yesterday's file goes, so it can't be written.
        let blocked = BinisoftExchange.dayFileURL(appFolder: folder.app, day: yesterday)
        try FileManager.default.createDirectory(at: blocked.appendingPathComponent("x", isDirectory: true),
                                                withIntermediateDirectories: true)
        let old = BinisoftExchange.dayFileURL(appFolder: folder.app, day: "2026-09-01")
        try Data("{}".utf8).write(to: old)
        var records = Self.meals
        records.append(ThaliaFeed.FoodRecord(id: "entry-0", day: yesterday, time: Self.time("2026-11-21T13:00:00+01:00"),
                                             energy: 500, protein: 30, carbs: 50, fat: 15))
        do {
            try ThaliaExchangeWriter.sync(Self.facts(records, []), source: "nina", appFolder: folder.app, today: Self.today,
                                          now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
            Issue.record("yesterday's file can't be written")
        } catch let failure as ThaliaExchangeWriter.SyncFailure {
            #expect(failure.changed, "today was written, so the notification is still due")
            #expect(failure.reason.hasPrefix("2026-11-21.json"), "\(failure.reason)")
        }
        // Today was written and the expired file deleted all the same.
        let today = try ExchangeReader.dayFile(Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today))).get()
        #expect(today.file.facts.count == 4)
        #expect(!FileManager.default.fileExists(atPath: old.path))
    }

    @Test func factsOutsideTheWindowAreIgnored() throws {
        let folder = TemporaryFolder()
        let fact = ExchangeFact(id: "kcal-2026-12-01", kind: "value", ref: "kcal", refTitle: "Kalorien", value: 100, unit: "kcal",
                                metric: "kcal", origin: .app)
        #expect(try !ThaliaExchangeWriter.sync(["2026-12-01": [fact], "2026-09-01": [fact]], source: "nina", appFolder: folder.app,
                                               today: Self.today, now: Date()))
    }

    // MARK: 5. Thalia's fixtures

    @Test func thaliasFixturesRead() throws {
        let nina = try ExchangeReader.dayFile(Fixture.data("Nina/exchange/days/2026-11-22.json"), folder: "Nina",
                                              fileName: "2026-11-22.json").get()
        #expect(nina.skipped.isEmpty)
        #expect(nina.file.source == "nina")
        #expect(nina.file.facts.count == 5)
        #expect(nina.file.generatedDate != nil)
        #expect(nina.file.facts.first { $0.metric == "fiber_g" }?.isKnown == false)
        #expect(nina.file.facts.first { $0.id == "kcal-hk" }?.isFromApp == false)

        for name in ["Theo", "George", "Demo"] {
            let info = try ExchangeReader.source(Fixture.data("\(name)/exchange/source.json"), folder: name).get()
            #expect(!info.refs.isEmpty)
            #expect(info.displayName == name)
        }

        let catalog = try #require(ThaliaFeed.catalog(try Fixture.data("Thalia/exchange/catalog.json")))
        #expect(catalog.source == "thalia")
        #expect(catalog.measures.count == 3)
        #expect(catalog.categories.count == 3)
        // Found where Nina looks for it.
        let url = ThaliaFeed.catalogURL(groupRoot: try Fixture.root())
        #expect(url.path.hasSuffix("Thalia/exchange/catalog.json"))
        #expect(ThaliaFeed.catalog(try? Data(contentsOf: url)) == catalog)
        #expect(ThaliaFeed.catalog(nil) == nil)
        #expect(ThaliaFeed.catalog(Data("no".utf8)) == nil)
    }

    @Test func ninasFilesHaveTheShapeOfTheFixtures() throws {
        // The demo day's dinner: 1,850 kcal and 120 g protein at 19:00.
        let dinner = ThaliaFeed.FoodRecord(id: "dinner", day: Self.today, time: Self.time("2026-11-22T19:00:00+01:00"),
                                           energy: 1850, protein: 120, carbs: 0, fat: 0)
        let folder = TemporaryFolder()
        try ThaliaExchangeWriter.sync(Self.facts([dinner], []), source: ThaliaFeed.source, appFolder: folder.app, today: Self.today,
                                      now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
        let ours = try Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today))
        let demo = try Fixture.data("Demo/exchange/days/2026-11-22.json")
        #expect(try Fixture.keys(ours) == Fixture.keys(demo))
        #expect(try Fixture.factKeys(ours) == Fixture.factKeys(demo))

        let mine = try ExchangeReader.dayFile(ours, folder: "Nina").get().file.facts
        let theirs = try ExchangeReader.dayFile(demo).get().file.facts
        for metric in ["kcal", "protein_g"] {
            var expected = try #require(theirs.first { $0.metric == metric })
            expected.id = "\(metric)-2026-11-22"
            #expect(mine.first { $0.metric == metric } == expected)
        }
        // A real 0 (no carbs, no fat) is written as 0.
        #expect(Self.value(mine, "carbs_g") == 0)
        #expect(Self.value(mine, "fat_g") == 0)

        let info = ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
        let source = try BinisoftExchange.encode(info)
        let theo = try Fixture.data("Theo/exchange/source.json")
        #expect(try Fixture.keys(source) == Fixture.keys(theo))
        #expect(try Fixture.refKeys(source) == Fixture.refKeys(theo))
    }

    // MARK: 6. No Apple Health values

    @Test func healthRecordsGiveNoFacts() {
        let fromHealth = ThaliaFeed.FoodRecord(id: "entry-hk", day: Self.today, time: Self.time("2026-11-22T22:00:00+01:00"),
                                               energy: 300, protein: 10, carbs: 40, fat: 9, isFromHealth: true)
        let waterFromHealth = ThaliaFeed.WaterRecord(id: "water-hk", day: Self.today, time: Self.time("2026-11-22T22:00:00+01:00"),
                                                     milliliters: 400, isFromHealth: true)
        #expect(Self.facts(Self.meals + [fromHealth], Self.drinks + [waterFromHealth]) == Self.facts())
        // A day with only Health records has no facts.
        var otherDay = fromHealth
        otherDay.day = "2026-11-20"
        var otherWater = waterFromHealth
        otherWater.day = "2026-11-20"
        #expect(Self.facts([otherDay], [otherWater]).isEmpty)
        #expect(Self.facts().values.joined().allSatisfy { $0.origin == "app" })

        #expect(ThaliaFeed.isHealthSource("health"))
        #expect(ThaliaFeed.isHealthSource("HealthKit"))
        for source in ["", "search", "quick", "barcode", "plan", "watch", "import", "copy", "recipe", "shortcut"] {
            #expect(!ThaliaFeed.isHealthSource(source), "\(source)")
        }
    }

    // MARK: 7. FNV-1a

    @Test func fnv1aHashes() {
        #expect(ExchangeHash.hex("") == "cbf29ce484222325")
        #expect(ExchangeHash.hex("a") == "af63dc4c8601ec8c")
        #expect(ExchangeHash.hex("foobar") == "85944171f73967e8")
    }

    // MARK: 8. Nina's diary

    @Test func threeMealsGiveOneSumPerMetric() throws {
        let day = try #require(Self.facts()[Self.today])
        for metric in ThaliaFeed.metricIDs where metric != "body_weight_kg" {
            #expect(day.filter { $0.metric == metric }.count == 1, "\(metric)")
        }
        #expect(Self.value(day, "kcal") == 1786)
        #expect(Self.value(day, "protein_g") == 104.6)
        #expect(Self.value(day, "carbs_g") == 182.5)
        #expect(Self.value(day, "fat_g") == 60.6)
        #expect(Self.value(day, "water_ml") == 1080)
    }

    @Test func onlyEatenEntriesCount() {
        var planned = Self.meals[0]
        planned.id = "planned"
        planned.isEaten = false
        var deleted = Self.meals[1]
        deleted.id = "deleted"
        deleted.isDeleted = true
        var deletedWater = Self.drinks[0]
        deletedWater.id = "water-deleted"
        deletedWater.isDeleted = true
        #expect(Self.facts(Self.meals + [planned, deleted], Self.drinks + [deletedWater]) == Self.facts())
        // A day with only planned food and no water has nothing.
        var plannedOnly = planned
        plannedOnly.day = "2026-11-21"
        #expect(Self.facts([plannedOnly], []).isEmpty)
    }

    @Test func eachMetricNeedsItsOwnRecords() throws {
        let onlyWater = Self.facts([], Self.drinks)
        #expect(onlyWater[Self.today]?.map(\.metric) == ["water_ml"])
        let onlyFood = Self.facts(Self.meals, [])
        #expect(onlyFood[Self.today]?.compactMap(\.metric).sorted() == ["carbs_g", "fat_g", "kcal", "protein_g"])
        // A day without entries has no facts.
        #expect(Self.facts()["2026-11-21"] == nil)
        // A real 0 with records present stays 0.
        let glass = ThaliaFeed.WaterRecord(id: "w0", day: Self.today, time: Self.time("2026-11-22T09:00:00+01:00"), milliliters: 0)
        let tea = ThaliaFeed.FoodRecord(id: "f0", day: Self.today, time: Self.time("2026-11-22T09:00:00+01:00"),
                                        energy: 0, protein: 0, carbs: 0, fat: 0)
        let zero = try #require(Self.facts([tea], [glass])[Self.today])
        #expect(zero.count == 5)
        #expect(zero.allSatisfy { $0.value == 0 })
    }

    @Test func daysAfterTodayAndBeforeTheWindowAreLeftOut() {
        var tomorrow = Self.meals[0]
        tomorrow.day = "2026-11-23"
        var lastDay = Self.meals[0]
        lastDay.day = "2026-09-21"
        var tooOld = Self.meals[0]
        tooOld.day = "2026-09-20"
        let facts = Self.facts([tomorrow, lastDay, tooOld], [])
        #expect(Array(facts.keys) == ["2026-09-21"])
        #expect(Self.facts(today: "not a day").isEmpty)
    }

    @Test func aMovedMealRewritesBothDays() throws {
        let folder = TemporaryFolder()
        let yesterday = "2026-11-21"
        var records = Self.meals
        records.append(ThaliaFeed.FoodRecord(id: "entry-0", day: yesterday, time: Self.time("2026-11-21T13:00:00+01:00"),
                                             energy: 500, protein: 30, carbs: 50, fat: 15))
        try ThaliaExchangeWriter.sync(Self.facts(records, []), source: "nina", appFolder: folder.app, today: Self.today,
                                      now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
        // The dinner moves to yesterday.
        records[2].day = yesterday
        let moved = Self.facts(records, [])
        #expect(try ThaliaExchangeWriter.sync(moved, source: "nina", appFolder: folder.app, today: Self.today,
                                              now: Self.time("2026-11-22T21:00:00+01:00"), timeZone: Self.vienna))
        for day in [Self.today, yesterday] {
            let file = try ExchangeReader.dayFile(Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: folder.app, day: day))).get().file
            #expect(file.generatedAt == "2026-11-22T21:00:00+01:00", "\(day)")
            #expect(file.facts == moved[day])
        }
        #expect(Self.value(moved[Self.today], "kcal") == 1065)
        #expect(Self.value(moved[yesterday], "kcal") == 1220)
        // The dinner's time is the later one on yesterday's file.
        #expect(moved[yesterday]?.first { $0.metric == "kcal" }?.at == "2026-11-22T19:00:30+01:00")
    }

    /// The six metrics of the v1 table stay as they were; everything else Nina sends (Nina 1.9.0) is
    /// one of `ThaliaFeed.Extra`'s metrics, none of them in the table – a v1 reader keeps them as
    /// unknown and counts nothing (until Thalia lists them).
    @Test func tableMetricsAndTheMetricsBeyondIt() {
        // Entries with only the four table nutrients: the table metrics, all known to Thalia – and
        // the first and the last meal for Hera, which Thalia doesn't know.
        let plain = ThaliaFeed.facts(food: Self.meals, water: Self.drinks, today: Self.today, timeZone: Self.vienna).values.joined()
        #expect(!plain.isEmpty)
        for fact in plain where ThaliaFeed.metricIDs.contains(fact.metric ?? "") {
            #expect(fact.isKnown)
        }
        #expect(Set(plain.compactMap(\.metric)).subtracting(ThaliaFeed.metricIDs) == ["first_meal", "last_meal"])
        #expect(plain.filter(\.isKnown).count == 5)
        #expect(ThaliaFeed.metrics.count == 6)
        #expect(ThaliaFeed.metrics.map(\.id) == ThaliaFeed.metricIDs)
        #expect(ThaliaFeed.metrics.dropLast().allSatisfy { $0.agg == .sum })
        #expect(ThaliaFeed.metrics.last?.agg == .last)
        #expect(ThaliaFeed.metrics.last?.unit == "kg")

        // With fiber, caffeine, targets and a score: every other metric is one of `Extra`.
        var coffee = Self.meals[0]
        coffee.fiber = 6
        coffee.caffeine = 80
        let facts = ThaliaFeed.facts(food: [coffee] + Self.meals.dropFirst(), water: Self.drinks, days: [Self.today: Self.targets],
                                     scores: [Self.today: 71], finalScores: [Self.today], today: Self.today, timeZone: Self.vienna)
        let values = (facts[Self.today] ?? []).filter { $0.kind == "value" }
        let beyond = values.filter { !ThaliaFeed.metricIDs.contains($0.metric ?? "") }
        #expect(Set(beyond.compactMap(\.metric)) == ["fiber_g", "caffeine_mg", "first_meal", "last_meal", "kcal_target",
                                                     "protein_target_g", "nutrition_score", "nutrition_final"])
        for fact in beyond {
            #expect(!fact.isKnown, "\(fact.id)")
            #expect(ExchangeMetric.named(fact.metric ?? "") == nil)
            #expect(ThaliaFeed.Extra.ids.contains(fact.metric ?? ""))
        }
        #expect(Set(ThaliaFeed.Extra.ids).isDisjoint(with: ExchangeMetric.table.map(\.id)))
        #expect(Set(ThaliaFeed.Extra.ids).count == ThaliaFeed.Extra.all.count)
    }

    // MARK: Metrics without a value (owner decision B)

    @Test func aMetricNoEntryHasIsLeftOut() throws {
        // A quick entry with calories only and a coffee with a known 0 g fat.
        let quick = ThaliaFeed.FoodRecord(id: "quick", day: Self.today, time: Self.time("2026-11-22T10:00:00+01:00"),
                                          energy: 350, protein: nil, carbs: nil, fat: nil)
        let coffee = ThaliaFeed.FoodRecord(id: "coffee", day: Self.today, time: Self.time("2026-11-22T09:00:00+01:00"),
                                           energy: 5, protein: nil, carbs: 0.4, fat: 0)
        let day = try #require(Self.facts([quick, coffee], [])[Self.today])
        #expect(day.compactMap(\.metric).sorted() == ["carbs_g", "fat_g", "kcal"])
        #expect(Self.value(day, "kcal") == 355)
        #expect(Self.value(day, "carbs_g") == 0.4)
        // An entered 0 stays 0.
        #expect(Self.value(day, "fat_g") == 0)
        // `at` is the latest record with a value for the metric: the quick entry has no fat.
        #expect(day.first { $0.metric == "kcal" }?.at == "2026-11-22T10:00:00+01:00")
        #expect(day.first { $0.metric == "fat_g" }?.at == "2026-11-22T09:00:00+01:00")

        // Calories only: no protein, carbs or fat fact that day.
        let onlyQuick = try #require(Self.facts([quick], [])[Self.today])
        #expect(onlyQuick.compactMap(\.metric) == ["kcal"])
        // No value at all: no fact, no day.
        let empty = ThaliaFeed.FoodRecord(id: "empty", day: Self.today, time: Self.time("2026-11-22T11:00:00+01:00"),
                                          energy: nil, protein: nil, carbs: nil, fat: nil)
        #expect(Self.facts([empty], []).isEmpty)
    }

    @Test func entriesWithAValueAreSummed() throws {
        // Protein on two of the three meals only: their sum, not a gap counted as anything.
        var meals = Self.meals
        meals[1].protein = nil
        let day = try #require(Self.facts(meals, [])[Self.today])
        #expect(Self.value(day, "protein_g") == 66.3)
        // Its `at` is the dinner, the latest with protein.
        #expect(day.first { $0.metric == "protein_g" }?.at == "2026-11-22T19:00:30+01:00")
        // A non-finite value is no value.
        var broken = Self.meals[0]
        broken.id = "broken"
        broken.protein = .nan
        broken.energy = .infinity
        broken.carbs = nil
        broken.fat = nil
        #expect(Self.facts([broken], []).isEmpty)
    }

    // MARK: Body weight (owner decision A)

    static func weighIn(_ id: String, _ time: String, _ kilograms: Double, day: String = today,
                        isDeleted: Bool = false, isImported: Bool = false, isFromHealth: Bool = false) -> ThaliaFeed.WeightRecord {
        ThaliaFeed.WeightRecord(id: id, day: day, time: Self.time(time), kilograms: kilograms, isDeleted: isDeleted,
                                isImported: isImported, isFromHealth: isFromHealth)
    }

    static func weights(_ weights: [ThaliaFeed.WeightRecord], rule: ThaliaFeed.WeighInRule = ThaliaFeed.WeighInRule(),
                        today: String = today) -> [String: [ExchangeFact]] {
        ThaliaFeed.facts(food: [], water: [], weights: weights, rule: rule, today: today, timeZone: vienna)
    }

    @Test func bodyWeightIsTheMorningWeighIn() throws {
        let day = try #require(Self.weights([
            Self.weighIn("w-late", "2026-11-22T19:30:00+01:00", 76.9),
            Self.weighIn("w-second", "2026-11-22T07:40:00+01:00", 75.1),
            Self.weighIn("w-first", "2026-11-22T06:45:12.400+01:00", 74.83),
        ])[Self.today])
        #expect(day.count == 1)
        let fact = try #require(day.first)
        #expect(fact.id == "body_weight_kg-2026-11-22")
        #expect(fact.kind == "value")
        #expect(fact.metric == "body_weight_kg")
        #expect(fact.ref == "body_weight_kg")
        #expect(fact.refTitle == "Gewicht")
        #expect(fact.unit == "kg")
        #expect(fact.origin == "app")
        #expect(fact.knownMetric?.agg == .last)
        // The earliest before 11:00, to 0.1 kg, at its own time without the fraction.
        #expect(fact.value == 74.8)
        #expect(fact.at == "2026-11-22T06:45:12+01:00")
    }

    @Test func withoutAMorningWeighInTheDaysEarliestCounts() throws {
        let day = try #require(Self.weights([
            Self.weighIn("w-evening", "2026-11-22T20:15:00+01:00", 76.4),
            Self.weighIn("w-noon", "2026-11-22T13:05:00+01:00", 75.96),
        ])[Self.today])
        #expect(Self.value(day, "body_weight_kg") == 76.0)
        #expect(day.first?.at == "2026-11-22T13:05:00+01:00")

        // The plan's own cutoff (08:00): 09:00 isn't a morning weigh-in any more, but still the
        // earliest; a 07:30 one would win.
        let rule = ThaliaFeed.WeighInRule(cutoffMinutes: 8 * 60, dayStartHour: 0)
        let late = Self.weighIn("w-nine", "2026-11-22T09:00:00+01:00", 75.2)
        #expect(Self.value(Self.weights([late, Self.weighIn("w-ten", "2026-11-22T10:00:00+01:00", 75.0)], rule: rule)[Self.today],
                           "body_weight_kg") == 75.2)
        let early = Self.weighIn("w-seven", "2026-11-22T07:30:00+01:00", 74.6)
        #expect(Self.value(Self.weights([late, early], rule: rule)[Self.today], "body_weight_kg") == 74.6)
    }

    @Test func theMorningRuleWinsOverTheEarliestTime() throws {
        // Typed in later for the 22nd: last night's 22:30 reading is earlier in time but no
        // morning weigh-in; the 22nd's 07:05 one is the day's weight.
        let day = try #require(Self.weights([
            Self.weighIn("w-typed-later", "2026-11-21T22:30:00+01:00", 76.2),
            Self.weighIn("w-morning", "2026-11-22T07:05:00+01:00", 75.4),
        ])[Self.today])
        #expect(Self.value(day, "body_weight_kg") == 75.4)
        #expect(day.first?.at == "2026-11-22T07:05:00+01:00")
    }

    @Test func aNightWeighInBelongsToTheEveningBefore() throws {
        // "Day starts at 3:00": 01:30 on the 23rd is still the 22nd, as its last weigh-in – the
        // 23rd's weight is its own morning one.
        let rule = ThaliaFeed.WeighInRule(cutoffMinutes: 660, dayStartHour: 3)
        let evening = Self.weighIn("w-evening", "2026-11-22T21:00:00+01:00", 76.4, day: "2026-11-22")
        let night = Self.weighIn("w-night", "2026-11-23T01:30:00+01:00", 76.0, day: "2026-11-22")
        let morning = Self.weighIn("w-morning", "2026-11-23T07:10:00+01:00", 75.5, day: "2026-11-23")
        let facts = Self.weights([night, morning, evening], rule: rule, today: "2026-11-23")
        #expect(Self.value(facts["2026-11-22"], "body_weight_kg") == 76.4)
        #expect(Self.value(facts["2026-11-23"], "body_weight_kg") == 75.5)
    }

    @Test func bodyWeightIsRoundedToATenth() {
        #expect(ThaliaFeed.rounded(74.83, unit: "kg") == 74.8)
        #expect(ThaliaFeed.rounded(74.86, unit: "kg") == 74.9)
        #expect(ThaliaFeed.rounded(80, unit: "kg") == 80)
        let fact = Self.weights([Self.weighIn("w", "2026-11-22T07:00:00+01:00", 79.96)])[Self.today]
        #expect(Self.value(fact, "body_weight_kg") == 80)
    }

    @Test func bodyWeightNeverFromHealthAndImportedCounts() throws {
        // A Health weight (never stored in Nina – should one ever be marked) never counts, even
        // as the earlier morning weigh-in.
        let health = Self.weighIn("w-health", "2026-11-22T06:00:00+01:00", 74.0, isFromHealth: true)
        let typed = Self.weighIn("w-typed", "2026-11-22T07:00:00+01:00", 75.0)
        #expect(Self.value(Self.weights([health, typed])[Self.today], "body_weight_kg") == 75.0)
        #expect(Self.weights([health]).isEmpty)
        // Imported history is the person's own weigh-in: it counts (unlike for Apple Health).
        let imported = Self.weighIn("w-imported", "2026-11-20T08:00:00+01:00", 76.3, day: "2026-11-20", isImported: true)
        #expect(Self.value(Self.weights([imported])["2026-11-20"], "body_weight_kg") == 76.3)
        // Deleted, implausible and broken weigh-ins don't count.
        let deleted = Self.weighIn("w-deleted", "2026-11-22T06:30:00+01:00", 74.5, isDeleted: true)
        let typo = Self.weighIn("w-typo", "2026-11-22T06:40:00+01:00", 7.5)
        let broken = Self.weighIn("w-nan", "2026-11-22T06:50:00+01:00", .nan)
        #expect(Self.value(Self.weights([deleted, typo, broken, typed])[Self.today], "body_weight_kg") == 75.0)
        #expect(Self.weights([deleted, typo, broken]).isEmpty)
    }

    @Test func bodyWeightIsStableAndSortedWithTheRest() throws {
        let weights = [
            Self.weighIn("w-b", "2026-11-22T07:00:00.300+01:00", 75.0),
            Self.weighIn("w-a", "2026-11-22T07:00:00.900+01:00", 75.2),
            Self.weighIn("w-old", "2026-09-20T07:00:00+02:00", 77.0, day: "2026-09-20"),
            Self.weighIn("w-future", "2026-11-23T07:00:00+01:00", 74.0, day: "2026-11-23"),
        ]
        let facts = Self.old(ThaliaFeed.facts(food: Self.meals, water: Self.drinks, weights: weights, today: Self.today,
                                              timeZone: Self.vienna))
        let reversed = Self.old(ThaliaFeed.facts(food: Self.meals.reversed(), water: Self.drinks.reversed(),
                                                 weights: weights.reversed(), today: Self.today, timeZone: Self.vienna))
        #expect(facts == reversed)
        // Only the window: not before it, not after today.
        #expect(Array(facts.keys) == [Self.today])
        let day = try #require(facts[Self.today])
        #expect(day.count == 6)
        // Two in the same second: the id decides, the same on every device.
        #expect(Self.value(day, "body_weight_kg") == 75.2)
        // Sorted by at, then id: the 07:00 weigh-in comes first.
        #expect(day.map(\.metric) == ["body_weight_kg", "carbs_g", "fat_g", "kcal", "protein_g", "water_ml"])
        // The day file reads back in Thalia's reader with nothing skipped.
        let folder = TemporaryFolder()
        try ThaliaExchangeWriter.sync(facts, source: ThaliaFeed.source, appFolder: folder.app, today: Self.today,
                                      now: Self.time("2026-11-22T21:00:00+01:00"), timeZone: Self.vienna)
        let data = try Data(contentsOf: BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today))
        let read = try ExchangeReader.dayFile(data, folder: "Nina", fileName: "2026-11-22.json").get()
        #expect(read.skipped.isEmpty)
        #expect(read.file.facts == day)
        #expect(String(decoding: data, as: UTF8.self).contains(#""unit":"kg","value":75.2}"#))
    }

    @Test func aWeighInWithoutADiaryDayCountsOnTheDayOfItsTime() throws {
        // 23:30 UTC on the 22nd is 00:30 on the 23rd in Vienna.
        let weighIn = Self.weighIn("w-no-day", "2026-11-22T23:30:00Z", 75.34, day: "")
        let vienna = Self.weights([weighIn], today: "2026-11-23")
        #expect(Array(vienna.keys) == ["2026-11-23"])
        #expect(vienna["2026-11-23"]?.first?.at == "2026-11-23T00:30:00+01:00")
        #expect(Self.value(vienna["2026-11-23"], "body_weight_kg") == 75.3)
        // In UTC it is still the 22nd, and `at` ends in Z.
        let utc = ThaliaFeed.facts(food: [], water: [], weights: [weighIn], today: "2026-11-23", timeZone: Self.utc)
        #expect(Array(utc.keys) == ["2026-11-22"])
        #expect(utc["2026-11-22"]?.first?.at == "2026-11-22T23:30:00Z")
    }

    @Test func aDeletedWeighInLeavesItsDayFile() throws {
        let folder = TemporaryFolder()
        let url = BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today)
        let weighIn = Self.weighIn("w-only", "2026-11-22T07:00:00+01:00", 75.0)
        #expect(try ThaliaExchangeWriter.sync(Self.weights([weighIn]), source: ThaliaFeed.source, appFolder: folder.app,
                                              today: Self.today, now: Self.time("2026-11-22T08:00:00+01:00"),
                                              timeZone: Self.vienna))
        let written = try ExchangeReader.dayFile(Data(contentsOf: url), folder: "Nina", fileName: "2026-11-22.json").get()
        #expect(written.file.facts.map(\.id) == ["body_weight_kg-2026-11-22"])
        // Deleted (here or on another device): the day had a file, so it is rewritten empty and
        // Thalia removes the weight.
        var deleted = weighIn
        deleted.isDeleted = true
        #expect(try ThaliaExchangeWriter.sync(Self.weights([deleted]), source: ThaliaFeed.source, appFolder: folder.app,
                                              today: Self.today, now: Self.time("2026-11-22T09:00:00+01:00"),
                                              timeZone: Self.vienna))
        let emptied = try ExchangeReader.dayFile(Data(contentsOf: url), folder: "Nina", fileName: "2026-11-22.json").get()
        #expect(emptied.file.facts.isEmpty)
        #expect(emptied.skipped.isEmpty)
    }

    @Test func aMetricIsLeftOutPerDay() throws {
        // The 21st has a quick entry with calories only, the 22nd the full meals.
        let quick = ThaliaFeed.FoodRecord(id: "quick-21", day: "2026-11-21", time: Self.time("2026-11-21T12:00:00+01:00"),
                                          energy: 600, protein: nil, carbs: nil, fat: nil)
        let facts = Self.facts(Self.meals + [quick], [])
        #expect(facts["2026-11-21"]?.compactMap(\.metric) == ["kcal"])
        #expect(facts["2026-11-22"]?.compactMap(\.metric).sorted() == ["carbs_g", "fat_g", "kcal", "protein_g"])
        // A planned entry's protein that day doesn't bring the protein back.
        var planned = Self.meals[0]
        planned.id = "planned-21"
        planned.day = "2026-11-21"
        planned.time = Self.time("2026-11-21T18:00:00+01:00")
        planned.isEaten = false
        #expect(Self.facts([quick, planned], [])["2026-11-21"]?.compactMap(\.metric) == ["kcal"])
    }

    // MARK: Settings → Thalia (German)

    @Test func theStatusLineIsGerman() {
        #expect(ThaliaFeed.statusLine(isOn: false, lastWritten: Self.time("2026-11-22T21:15:00+01:00")) == "Aus")
        #expect(ThaliaFeed.statusLine(isOn: true, lastWritten: nil) == "Noch nichts geschrieben")
        let line = ThaliaFeed.statusLine(isOn: true, lastWritten: Self.time("2026-11-22T21:15:00+01:00"), timeZone: Self.vienna)
        #expect(line.hasPrefix("Zuletzt geschrieben: "), "\(line)")
        #expect(line.contains("22."), "\(line)")
        #expect(line.contains("2026"), "\(line)")
        #expect(line.contains("21:15"), "\(line)")
        #expect(!line.contains("PM") && !line.contains("Nov 22"), "\(line)")
    }

    // MARK: source.json heartbeat

    @Test func sourceIsWrittenOnChangesAndOnceADay() throws {
        let now = Self.time("2026-11-22T08:00:00+01:00")
        let info = ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: now, timeZone: Self.vienna)
        let written = try BinisoftExchange.encode(info)
        func needs(_ next: ExchangeSourceInfo, today: String = Self.today, existing: Data? = written) -> Bool {
            ThaliaExchangeWriter.needsSourceWrite(next, existing: existing, today: today, timeZone: Self.vienna)
        }
        let later = ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: Self.time("2026-11-22T22:00:00+01:00"), timeZone: Self.vienna)
        #expect(!needs(later))
        #expect(needs(later, existing: nil))
        #expect(needs(later, existing: Data("broken".utf8)))
        #expect(needs(ThaliaFeed.sourceInfo(appVersion: "1.2.0", now: now, timeZone: Self.vienna)))
        var fewerRefs = later
        fewerRefs.refs.removeLast()
        #expect(needs(fewerRefs))
        // The next day: the heartbeat.
        #expect(needs(later, today: "2026-11-23"))

        let folder = TemporaryFolder()
        #expect(try ThaliaExchangeWriter.syncSource(info, appFolder: folder.app, today: Self.today, timeZone: Self.vienna))
        #expect(try !ThaliaExchangeWriter.syncSource(later, appFolder: folder.app, today: Self.today, timeZone: Self.vienna))
        let tomorrow = ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: Self.time("2026-11-23T08:00:00+01:00"), timeZone: Self.vienna)
        #expect(try ThaliaExchangeWriter.syncSource(tomorrow, appFolder: folder.app, today: "2026-11-23", timeZone: Self.vienna))
    }

    // MARK: Daily checks (habit.done, Thalia 1.12)

    /// The made-up targets of the 22nd: 1,800 kcal (band ±180), 100 g protein, 1,000 ml water.
    static let targets = ThaliaFeed.DayRule(energy: 1800, protein: 100, water: 1000)

    static func checks(_ facts: [String: [ExchangeFact]], _ day: String = today) -> [String] {
        (facts[day] ?? []).filter { $0.kind == "habit.done" }.map(\.ref).sorted()
    }

    @Test func aLoggedDayOnPlanMeetsEveryCheck() throws {
        let facts = ThaliaFeed.facts(food: Self.meals, water: Self.drinks, days: [Self.today: Self.targets], today: Self.today,
                                     timeZone: Self.vienna)
        #expect(Self.checks(facts) == ["kcal_in_band", "logged", "on_plan", "protein_target", "water_target"])
        let day = try #require(facts[Self.today])
        for fact in day where fact.kind == "habit.done" {
            #expect(fact.knownKind == .habitDone)
            #expect(fact.id == "\(fact.ref)-2026-11-22")
            #expect(fact.origin == "app")
            #expect(fact.value == nil)
            #expect(fact.unit == nil)
            #expect(fact.metric == nil)
            #expect(fact.title == nil)
            #expect(fact.refTitle == ThaliaFeed.Check(rawValue: fact.ref)?.title)
            // The food checks at dinner, the water check at the last glass.
            #expect(fact.at == (fact.ref == "water_target" ? "2026-11-22T21:00:00+01:00" : "2026-11-22T19:00:30+01:00"))
        }
        // The day's table figures are the same as without the checks; the rule adds only the day's
        // targets for Hera (Nina 1.9.0).
        #expect(day.filter { $0.kind == "value" && ThaliaFeed.metricIDs.contains($0.metric ?? "") } == Self.facts()[Self.today])
        #expect(day.filter { $0.kind == "value" && !ThaliaFeed.metricIDs.contains($0.metric ?? "") }.map(\.id).sorted()
            == ["first_meal-2026-11-22", "kcal_target-2026-11-22", "last_meal-2026-11-22", "protein_target_g-2026-11-22"])
    }

    @Test func aDayWithoutLoggingMeetsNoFoodCheck() {
        let yesterday = "2026-11-21"
        let facts = ThaliaFeed.facts(food: Self.meals, water: [], days: [yesterday: Self.targets, Self.today: Self.targets],
                                     today: Self.today, timeZone: Self.vienna)
        #expect(Self.checks(facts, yesterday).isEmpty)
        #expect(facts[yesterday] == nil)
        // Planned or skipped food isn't logged either.
        var planned = Self.meals
        for index in planned.indices { planned[index].isEaten = false }
        #expect(Self.checks(ThaliaFeed.facts(food: planned, water: [], days: [Self.today: Self.targets], today: Self.today,
                                             timeZone: Self.vienna)).isEmpty)
    }

    @Test func aPausedDayHasNoChecks() {
        var paused = Self.targets
        paused.isPaused = true
        let facts = ThaliaFeed.facts(food: Self.meals, water: Self.drinks, days: [Self.today: paused], today: Self.today,
                                     timeZone: Self.vienna)
        #expect(Self.checks(facts).isEmpty)
        // Its figures are still delivered – and its targets, which still apply in a pause.
        #expect(facts[Self.today]?.filter { ThaliaFeed.metricIDs.contains($0.metric ?? "") } == Self.facts()[Self.today])
        #expect(Self.value(facts[Self.today], "kcal_target") == 1800)
        #expect(Self.value(facts[Self.today], "protein_target_g") == 100)
    }

    @Test func aMealAddedLaterOverTheBandDropsKcalAndOnPlan() {
        let late = ThaliaFeed.FoodRecord(id: "entry-4", day: Self.today, time: Self.time("2026-11-22T22:15:00+01:00"),
                                         energy: 420, protein: 6, carbs: 48, fat: 21)
        let facts = ThaliaFeed.facts(food: Self.meals + [late], water: Self.drinks, days: [Self.today: Self.targets],
                                     today: Self.today, timeZone: Self.vienna)
        // 2,205.6 kcal is over 1,800 + 180.
        #expect(Self.checks(facts) == ["logged", "protein_target", "water_target"])
        #expect(facts[Self.today]?.first { $0.ref == "logged" }?.at == "2026-11-22T22:15:00+01:00")
    }

    @Test func checksFollowTheTargetsAndTheIncompleteMark() {
        func checks(_ rule: ThaliaFeed.DayRule, food: [ThaliaFeed.FoodRecord] = Self.meals,
                    water: [ThaliaFeed.WaterRecord] = Self.drinks) -> [String] {
            Self.checks(ThaliaFeed.facts(food: food, water: water, days: [Self.today: rule], today: Self.today, timeZone: Self.vienna))
        }
        // Protein under 90 % of 125 g: in band, but not on plan.
        #expect(checks(ThaliaFeed.DayRule(energy: 1800, protein: 125, water: 1000)) == ["kcal_in_band", "logged", "water_target"])
        // Under the band: protein reached, not on plan.
        #expect(checks(ThaliaFeed.DayRule(energy: 2200, protein: 100, water: 1000)) == ["logged", "protein_target", "water_target"])
        // Water 1,080.4 ml of 1,100: not reached.
        #expect(checks(ThaliaFeed.DayRule(energy: 1800, protein: 100, water: 1100)) == ["kcal_in_band", "logged", "on_plan",
                                                                                        "protein_target"])
        // No targets: only "logged".
        #expect(checks(ThaliaFeed.DayRule(energy: 0, protein: 0, water: 0)) == ["logged"])
        // Marked "Log Is Incomplete": no food checks, the water still counts.
        var incomplete = Self.targets
        incomplete.isIncomplete = true
        #expect(checks(incomplete) == ["water_target"])
        // An entry without values still makes the day logged.
        let bare = ThaliaFeed.FoodRecord(id: "entry-9", day: Self.today, time: Self.time("2026-11-22T10:00:00+01:00"),
                                         energy: nil, protein: nil, carbs: nil, fat: nil)
        #expect(checks(Self.targets, food: [bare], water: []) == ["logged"])
        // From targets as Nina resolves them.
        let rule = ThaliaFeed.DayRule(targets: DailyTargets(energy: 1800, protein: 100, carbs: 200, fat: 60, water: 1000))
        #expect(rule == Self.targets)
    }

    @Test func checksOnlyForDaysOfTheWindowAndInAnyOrder() {
        let old = "2026-09-01"
        let tomorrow = "2026-11-23"
        let days = [old: Self.targets, tomorrow: Self.targets, "broken": Self.targets, Self.today: Self.targets]
        let facts = ThaliaFeed.facts(food: Self.meals, water: Self.drinks, days: days, today: Self.today, timeZone: Self.vienna)
        #expect(Set(facts.keys) == [Self.today])
        let reversed = ThaliaFeed.facts(food: Self.meals.reversed(), water: Self.drinks.reversed(), days: days, today: Self.today,
                                        timeZone: Self.vienna)
        #expect(reversed == facts)
    }

    @Test func dayFileWithChecksReadsBackInThalia() throws {
        let folder = TemporaryFolder()
        let now = Self.time("2026-11-22T21:15:00+01:00")
        let facts = ThaliaFeed.facts(food: Self.meals, water: Self.drinks, days: [Self.today: Self.targets], today: Self.today,
                                     timeZone: Self.vienna)
        #expect(try ThaliaExchangeWriter.sync(facts, source: ThaliaFeed.source, appFolder: folder.app, today: Self.today, now: now,
                                              timeZone: Self.vienna))
        let url = BinisoftExchange.dayFileURL(appFolder: folder.app, day: Self.today)
        let read = try ExchangeReader.dayFile(try Data(contentsOf: url), folder: "Nina", fileName: "\(Self.today).json").get()
        #expect(read.skipped.isEmpty)
        #expect(read.file.facts.filter { $0.knownKind == .habitDone }.count == 5)
        // The five figures, and for Hera the first and the last meal and the day's two targets.
        #expect(read.file.facts.filter { $0.knownKind == .value }.count == 9)
        #expect(read.file.facts.filter(\.isKnown).count == 10)
    }

    @Test func sourceIsRewrittenAtOnceWhenTheRefsChange() throws {
        // The source.json of the version before: five refs, written this morning.
        let folder = TemporaryFolder()
        let url = BinisoftExchange.exchangeFolder(appFolder: folder.app).appendingPathComponent("source.json")
        var before = ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: Self.time("2026-11-22T08:00:00+01:00"), timeZone: Self.vienna)
        before.refs = Array(ThaliaFeed.refs.prefix(5))
        try BinisoftExchange.write(try BinisoftExchange.encode(before), to: url)

        // The same day and version: rewritten all the same, because the refs changed.
        let now = ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: Self.time("2026-11-22T09:00:00+01:00"), timeZone: Self.vienna)
        #expect(ThaliaExchangeWriter.needsSourceWrite(now, existing: try Data(contentsOf: url), today: Self.today, timeZone: Self.vienna))
        #expect(try ThaliaExchangeWriter.syncSource(now, appFolder: folder.app, today: Self.today, timeZone: Self.vienna))
        let written = try ExchangeReader.source(try Data(contentsOf: url), folder: "Nina").get()
        #expect(written.refs == ThaliaFeed.refs)
        #expect(written.refs.map(\.id).contains("body_weight_kg"))
        #expect(written.refs.map(\.id).contains("on_plan"))
        #expect(written.generatedAt == "2026-11-22T09:00:00+01:00")
        // Then the heartbeat rule again: nothing more that day.
        let later = ThaliaFeed.sourceInfo(appVersion: "1.1.0", now: Self.time("2026-11-22T20:00:00+01:00"), timeZone: Self.vienna)
        #expect(try !ThaliaExchangeWriter.syncSource(later, appFolder: folder.app, today: Self.today, timeZone: Self.vienna))
    }
}

/// A folder in the temporary directory, removed again; `app` is `<folder>/Nina`.
final class TemporaryFolder {
    let url: URL
    var app: URL { url.appendingPathComponent(ThaliaFeed.folderName, isDirectory: true) }

    init() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("nina-exchange-\(UUID().uuidString)", isDirectory: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

/// Thalia's exchange fixtures (Fixtures/exchange, laid out like the App Group).
enum Fixture {
    struct Missing: Error {}

    static func root() throws -> URL {
        guard let fixtures = Bundle.module.url(forResource: "Fixtures", withExtension: nil) else { throw Missing() }
        return fixtures.appendingPathComponent("exchange", isDirectory: true)
    }

    static func data(_ path: String) throws -> Data {
        try Data(contentsOf: root().appendingPathComponent(path))
    }

    static func object(_ data: Data) throws -> [String: Any] {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Missing() }
        return object
    }

    static func keys(_ data: Data) throws -> Set<String> { Set(try object(data).keys) }

    static func factKeys(_ data: Data) throws -> Set<String> {
        let facts = try object(data)["facts"] as? [[String: Any]] ?? []
        return Set(facts.flatMap(\.keys))
    }

    static func refKeys(_ data: Data) throws -> Set<String> {
        let refs = try object(data)["refs"] as? [[String: Any]] ?? []
        return Set(refs.flatMap(\.keys))
    }
}
