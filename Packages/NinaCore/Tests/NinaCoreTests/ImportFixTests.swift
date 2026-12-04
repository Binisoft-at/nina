import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

// Import, backup and restore fixes: "1.050" read right, the diary rows an import reads, when a
// restore may run, its batches and message, foods' uses in meals, log lines without names.
// All data made up.

@Suite("Thousands in energy and gram columns")
struct ImportThousandsTests {
    @Test func oneNumberSaysHowAFileWritesDecimals() {
        #expect(ImportColumns.decimalMark(of: "4,5") == .comma)
        #expect(ImportColumns.decimalMark(of: "1.234,5") == .comma)
        #expect(ImportColumns.decimalMark(of: "0,125") == .comma)
        #expect(ImportColumns.decimalMark(of: "4.5") == .dot)
        #expect(ImportColumns.decimalMark(of: "1,234.5") == .dot)
        #expect(ImportColumns.decimalMark(of: "0.125") == .dot)
        #expect(ImportColumns.decimalMark(of: "1234.567") == .dot)
        #expect(ImportColumns.decimalMark(of: "1.050") == .unknown)
        #expect(ImportColumns.decimalMark(of: "1,050") == .unknown)
        #expect(ImportColumns.decimalMark(of: "52") == .unknown)
    }

    @Test func candidatesReadBothWays() throws {
        let candidate = try #require(ImportColumns.thousandsCandidate("1.050"))
        #expect(candidate.decimal == 1.05)
        #expect(candidate.thousands == 1050)
        #expect(ImportColumns.thousandsCandidate("12,500")?.thousands == 12500)
        #expect(ImportColumns.thousandsCandidate("0.125") == nil)
        #expect(ImportColumns.thousandsCandidate("1.05") == nil)
        #expect(ImportColumns.thousandsCandidate("1234.500") == nil)
        #expect(ImportColumns.thousandsCandidate("1050") == nil)
        // The plain reader is unchanged: only the import formats decide.
        #expect(ImportColumns.number("1,050") == 1.05)
        #expect(ImportColumns.number("1.050") == 1.05)
    }

    @Test func aCommaFileReadsDotsAsThousands() throws {
        let file = """
        date,meal,food,kcal,protein,carbs,fat
        2030-01-07,dinner,Pizza,1.050,"45,5",120,40
        2030-01-07,snack,Apple,52,"0,3","13,8","0,2"
        """
        let parsed = DiaryCSV.parse(file)
        #expect(parsed.rows.count == 2)
        #expect(parsed.rows[0].draft.nutrients[.energy] == 1050)
        #expect(parsed.rows[1].draft.nutrients[.energy] == 52)
        #expect(parsed.notes == ["Numbers like \u{201C}1.050\u{201D} are read as 1050 – this file writes decimals with a comma"])
        #expect(parsed.skipped.isEmpty)
    }

    @Test func aDotFileReadsCommasAsThousands() {
        let file = """
        date,meal,food,kcal,protein,carbs,fat
        2030-01-07,dinner,Pizza,"1,050",45.5,120,40
        2030-01-07,snack,Tea,1.050,0,0.2,0
        """
        let parsed = DiaryCSV.parse(file)
        #expect(parsed.rows[0].draft.nutrients[.energy] == 1050)
        #expect(parsed.rows[1].draft.nutrients[.energy] == 1.05)
        #expect(parsed.notes.count == 1)
    }

    @Test func otherwiseTheMacrosDecide() {
        let file = """
        date,meal,food,kcal,protein,carbs,fat
        2030-01-07,dinner,Pizza,1.050,45,120,40
        2030-01-07,snack,Sweetener,1.125,0,0,0
        """
        let parsed = DiaryCSV.parse(file)
        #expect(parsed.rows[0].draft.nutrients[.energy] == 1050)
        #expect(parsed.rows[1].draft.nutrients[.energy] == 1.125)
        #expect(parsed.notes == ["Row 2 (Pizza): \u{201C}1.050\u{201D} kcal read as 1050 kcal"])
    }

    @Test func energyWithoutMacrosUnderTenIsThousands() throws {
        let file = """
        name,brand,kj
        Rye bread,Made-up Bakery,"2.512"
        Big soup,,12.500
        """
        let parsed = FoodCSV.parse(file)
        let bread = try #require(parsed.rows.first?.draft)
        #expect(abs((bread.nutrients[.energy] ?? 0) - 2512 / 4.184) < 0.001)
        // 12.5 kJ fits a food; 12,500 kJ per 100 g doesn't exist.
        #expect(abs((parsed.rows[1].draft.nutrients[.energy] ?? 0) - 12.5 / 4.184) < 0.001)
        #expect(parsed.notes == ["Row 2 (Rye bread): \u{201C}2.512\u{201D} kJ read as 2512 kJ"])
    }

    @Test func ninaExportRowsAreReadAsWritten() {
        let id = UUID(uuidString: "00000000-0000-0000-0000-00000000A001")!
        let file = """
        id,date,meal,food,amount,unit,grams,kcal,protein,carbs,fat
        \(id.uuidString),2030-01-07,snack,Espresso,1.125,g,,1.125,,,
        """
        let parsed = DiaryCSV.parse(file)
        #expect(parsed.rows.first?.draft.nutrients[.energy] == 1.125)
        #expect(parsed.rows.first?.draft.amount == 1.125)
        #expect(parsed.notes.isEmpty)
    }

    @Test func gramsFollowTheirEnergy() {
        let file = """
        date,meal,food,amount,unit,grams,kcal
        2030-01-07,lunch,Salad,1,bowl,1.050,150
        2030-01-07,breakfast,Creatine,5.000,g,,0
        2030-01-07,breakfast,Oil,,,"5.000",45
        """
        let parsed = DiaryCSV.parse(file)
        #expect(parsed.rows[0].draft.amount == 1050)
        #expect(parsed.rows[1].draft.amount == 5)
        #expect(parsed.rows[2].draft.amount == 5)
        #expect(parsed.notes.contains("Row 2 (Salad): \u{201C}1.050\u{201D} g read as 1050 g"))
        #expect(parsed.notes.contains("Row 3 (Creatine): \u{201C}5.000\u{201D} g read as 5 g"))
        #expect(!parsed.notes.contains { $0.hasPrefix("Row 4") })
    }

    @Test func aRecipesCookedWeightIsNeverAFewGrams() {
        let file = """
        recipe,kind,servings,total_weight_g,ingredient,amount,unit,grams,kcal,protein,carbs,fat
        Lentil soup,recipe,4,1.200,Lentils,250,g,,880,60,150,4
        Lentil soup,recipe,4,1.200,Water,1.000,ml,,0,0,0,0
        """
        let parsed = RecipeCSV.parse(file)
        let soup = parsed.rows.first?.draft
        #expect(soup?.totalWeight == 1200)
        // One note for the cooked weight (the second row repeats it), one for the water.
        #expect(parsed.notes == ["Row 2 (Lentil soup): \u{201C}1.200\u{201D} g read as 1200 g",
                                 "Row 3 (Lentil soup: Water): \u{201C}1.000\u{201D} ml read as 1 ml"])
    }

    @Test func manyRowsGiveAShortList() {
        var lines = ["date,meal,food,kcal"]
        for day in 1...5 { lines.append("2030-01-0\(day),dinner,Pizza,1.050") }
        let parsed = DiaryCSV.parse(lines.joined(separator: "\n"))
        #expect(parsed.rows.allSatisfy { $0.draft.nutrients[.energy] == 1050 })
        #expect(parsed.notes.count == 4)
        #expect(parsed.notes.last == "… and 2 more numbers like these")
    }
}

@Suite("Diary rows an import reads")
struct DiaryLookupTests {
    @Test func onlyWhatTheFileCanMatch() {
        let id = UUID(uuidString: "00000000-0000-0000-0000-00000000B001")!
        let file = """
        id,date,meal,food,amount,unit,kcal
        \(id.uuidString),2030-01-07,breakfast,Oats,50,g,190
        7,2030-01-08,snack,Coffee,1,cup,2
        ,2030-01-08,snack,Coffee,1,cup,2
        ,2030-01-09,lunch,Soup,1,bowl,300
        """
        let parsed = DiaryCSV.parse(file)
        let lookup = DiaryCSV.lookup(parsed.rows)
        #expect(lookup.uuids == [id])
        #expect(lookup.days == ["2030-01-08", "2030-01-09"])
        #expect(lookup.keys.count == 4)
        #expect(lookup.keys.contains("id:" + id.uuidString))
        #expect(lookup.keys.contains { $0.hasSuffix("#2") })
    }
}

@Suite("When a restore may run")
struct BackupRestoreReadinessTests {
    let now = Date(timeIntervalSince1970: 1_900_000_000)

    func synced(lastSync: Date? = nil, isSyncing: Bool = false, account: ICloudAccount = .available) -> SyncState {
        SyncState(mode: .iCloud(container: "iCloud.example"), account: account, isSyncing: isSyncing, lastSync: lastSync)
    }

    @Test func withoutICloudAtOnce() {
        #expect(BackupRestoreReadiness(SyncState(mode: .local(reason: nil)), now: now) == .ready)
        #expect(BackupRestoreReadiness(synced(account: .noAccount), now: now) == .ready)
        #expect(BackupRestoreReadiness(synced(account: .restricted), now: now) == .ready)
    }

    @Test func waitsForTheFirstSync() {
        #expect(BackupRestoreReadiness(synced(), now: now) == .waiting)
        #expect(BackupRestoreReadiness(synced(isSyncing: true), now: now) == .waiting)
        #expect(BackupRestoreReadiness(synced(lastSync: now.addingTimeInterval(-30)), now: now) == .ready)
        #expect(BackupRestoreReadiness(synced(lastSync: now.addingTimeInterval(-30)), now: now).message == nil)
    }

    @Test func aRoutineSyncDoesntBlockButCatchingUpDoes() {
        #expect(BackupRestoreReadiness(synced(lastSync: now.addingTimeInterval(-60), isSyncing: true), now: now) == .ready)
        let asleep = synced(lastSync: now.addingTimeInterval(-7 * 86_400), isSyncing: true)
        #expect(BackupRestoreReadiness(asleep, now: now) == .waiting)
        #expect(BackupRestoreReadiness(synced(lastSync: now.addingTimeInterval(-7 * 86_400)), now: now) == .ready)
    }

    @Test func problemsSaySo() {
        var failing = synced(lastSync: now)
        failing.importError = "Couldn't reach iCloud"
        #expect(BackupRestoreReadiness(failing, now: now) == .notSyncing)
        var exportOnly = synced()
        exportOnly.exportError = "Quota exceeded"
        #expect(BackupRestoreReadiness(exportOnly, now: now) == .notSyncing)
        #expect(BackupRestoreReadiness(synced(account: .temporarilyUnavailable), now: now) == .notSyncing)
        #expect(BackupRestoreReadiness(exportOnly, now: now).message?.contains("twice") == true)
    }
}

@Suite("Restore batches and message")
struct BackupRestoreRunTests {
    @Test func photosGoInSmallBatchesInOrder() {
        var records: [BackupRecord] = []
        for _ in 0..<5 { records.append(BackupRecord(.food, uuid: UUID())) }
        for _ in 0..<3 { records.append(BackupRecord(.photo, uuid: UUID())) }
        for _ in 0..<4 { records.append(BackupRecord(.entry, uuid: UUID())) }
        let plan = BackupRestorePlan(records, existing: [:], currentProfile: nil)
        let batches = plan.batches(records: 4, photos: 2)
        #expect(batches.map(\.count) == [4, 4, 1, 2, 1])
        #expect(batches.flatMap { $0 } == plan.inserts)
        #expect(batches[3].allSatisfy { $0.kind == .photo })
        #expect(batches[4].allSatisfy { $0.kind == .photo })
        #expect(BackupRestorePlan([], existing: [:], currentProfile: nil).batches().isEmpty)
    }

    @Test func theMessageSaysWhatHappened() {
        #expect(BackupRestorePlan.restoredText(records: 1, profile: false, missingPhotos: 0) == "Restored 1 record")
        #expect(BackupRestorePlan.restoredText(records: 1204, profile: true, missingPhotos: 2)
            == "Restored 1,204 records · goals & plan · 2 photos missing")
        #expect(BackupRestorePlan.restoredText(records: 0, profile: true, missingPhotos: 0) == "Goals & plan restored")
        #expect(BackupRestorePlan.restoredText(records: 0, profile: false, missingPhotos: 1) == "Nothing restored · 1 photo missing")
        #expect(BackupRestorePlan.restoredText(records: 0, profile: false, missingPhotos: 0)
            == "Nothing to restore – Nina has everything in this backup")
    }
}

@Suite("A corrected food in meals and recipes")
struct FoodUsesTests {
    let yogurt = FoodRecord(ref: .food(UUID()), name: "Greek yogurt", unit: .gram,
                            nutrients: NutrientValues([.energy: 63, .protein: 10, .carbs: 3.6, .fat: 0.4]))

    @Test func aPartGetsTheFoodsValuesForItsAmount() throws {
        let pot = AmountText(quantity: 1, unitLabel: "pot", unitAmount: 150, baseUnit: .gram)
        let old = NutrientValues([.energy: 109.5, .protein: 15, .carbs: 5.4, .fat: 3])
        let values = try #require(FoodUses.updatedValues(amount: pot, stored: old, food: yogurt))
        #expect(values[.energy] == 94.5)
        #expect(values[.protein] == 15)
    }

    @Test func unchangedOrOtherUnitsStay() {
        let grams = AmountText(quantity: 150, unitLabel: "g", unitAmount: 1, baseUnit: .gram)
        #expect(FoodUses.updatedValues(amount: grams, stored: yogurt.nutrients(forAmount: 150), food: yogurt) == nil)
        let milliliters = AmountText(quantity: 150, unitLabel: "ml", unitAmount: 1, baseUnit: .milliliter)
        #expect(FoodUses.updatedValues(amount: milliliters, stored: NutrientValues([.energy: 1]), food: yogurt) == nil)
        let nothing = AmountText(quantity: 0, unitLabel: "g", unitAmount: 1, baseUnit: .gram)
        #expect(FoodUses.updatedValues(amount: nothing, stored: NutrientValues([.energy: 1]), food: yogurt) == nil)
    }

    @Test func theMessageCountsMealsAndRecipes() {
        #expect(FoodUses.text(meals: 0, recipes: 0) == nil)
        #expect(FoodUses.text(meals: 1, recipes: 0) == "also in 1 meal")
        #expect(FoodUses.text(meals: 2, recipes: 0) == "also in 2 meals")
        #expect(FoodUses.text(meals: 1, recipes: 2) == "also in 1 meal and 2 recipes")
    }
}

@Suite("Log lines without names")
struct LogTextTests {
    @Test func errorsByDomainAndCode() {
        let underlying = NSError(domain: NSPOSIXErrorDomain, code: 2)
        let error = NSError(domain: NSCocoaErrorDomain, code: 260,
                            userInfo: [NSUnderlyingErrorKey: underlying, NSFilePathErrorKey: "/Users/someone/Diary.csv"])
        #expect(LogText.error(error) == "NSCocoaErrorDomain 260 (NSPOSIXErrorDomain 2)")
        #expect(LogText.error(NSError(domain: "Example", code: 1)) == "Example 1")
    }

    @Test func filesByKindAndSize() {
        #expect(LogText.file(name: "Someone's MyFitnessPal export.csv", bytes: 12_000) == "CSV, 12 KB")
        #expect(LogText.file(name: "Pasted answer", bytes: 10) == "text, 1 KB")
        #expect(LogText.file(name: "notes.TXT", bytes: 0) == "text, 1 KB")
        #expect(LogText.file(name: "photo.jpg", bytes: 1_572_864) == "file, 1.5 MB")
    }
}
