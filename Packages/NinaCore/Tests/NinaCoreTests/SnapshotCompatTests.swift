import Foundation
import Testing
@testable import NinaCore

// Round 7's snapshot fields are optional: a today.json written by the build before them still
// reads, a new file reads in an older build (unknown keys are skipped), and the watch relay
// carries them. All numbers are made up.

@Suite("Today snapshot: round 7 fields")
struct SnapshotCompatTests {
    /// A today.json as the 1.6 build writes it (every field it has, none of round 7's).
    static let currentBuildFile = """
    {"day":"2030-05-14","energy":1240,"energyGoal":2100,"protein":82,"proteinGoal":140,"carbs":130,"carbsGoal":230,
     "fat":41,"fatGoal":70,"water":1250,"waterGoal":2250,"nextPlanned":"Dinner · 18:30","energyUnit":"kcal",
     "updatedAt":800000000,"dayTypeID":"gym","dayTypeName":"Gym","dayTypeEmoji":"🏋️","dayTypeIsManual":false,
     "tomorrow":{"day":"2030-05-15","energyGoal":2300,"proteinGoal":140,"carbsGoal":260,"fatGoal":70,"waterGoal":2250,
                 "dayTypeID":"rest","dayTypeName":"Rest","dayTypeEmoji":"🛋️"},
     "dayStartHour":3,
     "planned":[{"day":"2030-05-14","time":800020000,"text":"Dinner · 18:30"}],
     "focus":[{"nutrient":"protein","value":82,"goal":140},{"nutrient":"fiber","value":15,"goal":30}]}
    """

    /// The fields an older build reads (all it requires).
    struct OlderBuildSnapshot: Decodable {
        var day: String
        var energy: Double
        var energyGoal: Double
        var water: Double
        var energyUnit: String
        var updatedAt: Date
        var planned: [TodaySnapshot.PlannedItem]?
    }

    var filled: TodaySnapshot {
        var snapshot = TodaySnapshot(day: "2030-05-14", energy: 1240, energyGoal: 2100, protein: 82, proteinGoal: 140, carbs: 130,
                                     carbsGoal: 230, fat: 41, fatGoal: 70, water: 1250, waterGoal: 2250,
                                     updatedAt: Date(timeIntervalSinceReferenceDate: 800_000_000))
        let usual = NextUp.Usual(item: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", name: "Usual lunch", emoji: "🥗",
                                 energy: 610, isSavedMeal: true)
        let item = NextUp.Item(kind: .logUsual(meal: "lunch", item: usual.item), title: "Lunch – your usual",
                               subtitle: "Usual lunch · 610 kcal", symbol: "plus.circle", emoji: "🥗",
                               link: .log(item: usual.item, meal: "lunch"))
        snapshot.next = TodaySnapshot.Next(item)
        snapshot.waterGlass = 300
        snapshot.plannedEnergy = 720
        snapshot.quick = [TodaySnapshot.QuickItem(usual, meal: "lunch"),
                          TodaySnapshot.QuickItem(id: "usda:09003", name: "Apple", emoji: "🍎", energy: 95, meal: "snack",
                                                  amount: "1 medium", link: NinaLink.log(item: "usda:09003", meal: "snack").string)]
        return snapshot
    }

    @Test func aFileOfTheCurrentBuildStillReads() throws {
        let snapshot = try JSONDecoder().decode(TodaySnapshot.self, from: Data(Self.currentBuildFile.utf8))
        #expect(snapshot.energy == 1240)
        #expect(snapshot.dayStartHour == 3)
        #expect(snapshot.planned?.count == 1)
        #expect(snapshot.focus?.count == 2)
        #expect(snapshot.tomorrow?.dayTypeID == "rest")
        #expect(snapshot.next == nil)
        #expect(snapshot.waterGlass == nil)
        #expect(snapshot.plannedEnergy == nil)
        #expect(snapshot.quick == nil)
    }

    @Test func theNewFieldsRoundTrip() throws {
        let snapshot = filled
        let read = try JSONDecoder().decode(TodaySnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(read == snapshot)
        #expect(read.next?.kind == "logUsual")
        #expect(read.next?.meal == "lunch")
        #expect(read.next?.ninaLink == .log(item: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: "lunch"))
        #expect(read.quick?.first?.isSavedMeal == true)
        #expect(read.quick?.first?.link == "nina://log?item=recipe%3A6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B&meal=lunch")
        #expect(read.quick?.last?.amount == "1 medium")
    }

    @Test func aNewFileReadsInAnOlderBuild() throws {
        let data = try JSONEncoder().encode(filled)
        let old = try JSONDecoder().decode(OlderBuildSnapshot.self, from: data)
        #expect(old.energy == 1240)
        #expect(old.energyUnit == "kcal")
    }

    @Test func aNewDayKeepsOnlyTheGlass() {
        let next = filled.current(today: DayKey(year: 2030, month: 5, day: 15))
        #expect(next.energy == 0)
        #expect(next.waterGlass == 300)
        #expect(next.next == nil)
        #expect(next.plannedEnergy == nil)
        #expect(next.quick == nil)
        // The same day keeps everything.
        #expect(filled.current(today: DayKey(year: 2030, month: 5, day: 14)) == filled)
    }

    @Test func theWatchRelayCarriesThem() {
        let payload = WatchSnapshotRelay.Payload(snapshot: filled, freshness: nil, sentAt: Date(timeIntervalSinceReferenceDate: 800_000_100))
        guard let message = WatchSnapshotRelay.message(payload) else {
            Issue.record("The snapshot didn't encode")
            return
        }
        let read = WatchSnapshotRelay.payload(from: message)
        #expect(read?.snapshot == filled)
    }

    @Test func aKindANewerBuildAddsStillShows() throws {
        let json = """
        {"kind":"somethingNew","title":"Stretch","link":"nina://today"}
        """
        let next = try JSONDecoder().decode(TodaySnapshot.Next.self, from: Data(json.utf8))
        #expect(next.title == "Stretch")
        #expect(next.ninaLink == .today(day: nil))
        #expect(next.subtitle == nil)
    }
}
