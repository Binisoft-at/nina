import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

/// Diary rows coming in against what their days already have: nothing is doubled, nothing
/// existing changes in add-only mode, and days ahead come in planned. Made-up foods and numbers.
@Suite("Diary import merge")
struct DiaryImportMergeTests {
    static let today = DayKey(year: 2030, month: 1, day: 9) // a Wednesday
    static let tomorrow = DayKey(year: 2030, month: 1, day: 10)
    static let dayAfter = DayKey(year: 2030, month: 1, day: 11)
    static let yesterday = DayKey(year: 2030, month: 1, day: 8)

    static let oatsID = UUID(uuidString: "11111111-2222-4333-8444-555555555501")!
    static let bananaID = UUID(uuidString: "11111111-2222-4333-8444-555555555502")!
    static let skyrID = UUID(uuidString: "11111111-2222-4333-8444-555555555503")!
    static let coffeeID = UUID(uuidString: "11111111-2222-4333-8444-555555555504")!
    static let germanOatsID = UUID(uuidString: "11111111-2222-4333-8444-555555555505")!
    static let breadID = UUID(uuidString: "11111111-2222-4333-8444-555555555506")!

    static func values(_ kcal: Double, _ protein: Double = 0) -> NutrientValues {
        NutrientValues([.energy: kcal, .protein: protein, .carbs: 0, .fat: 0])
    }

    /// What the diary has: today's breakfast and snack, tomorrow's planned oats (logged under the
    /// German name), and two slices of bread on the day after.
    static let stored: [(id: UUID, draft: DiaryDraft, ref: String)] = [
        (oatsID, DiaryDraft(day: today, minutes: 450, meal: "breakfast", name: "Rolled oats", quantity: 50, unitLabel: "g", amount: 50,
                            unit: .gram, nutrients: values(190, 6.6)), "catalog:oats"),
        (bananaID, DiaryDraft(day: today, minutes: 452, meal: "breakfast", name: "Banana", quantity: 1, unitLabel: "medium", amount: 118,
                              unit: .gram, nutrients: values(105, 1.3)), "catalog:banana"),
        (skyrID, DiaryDraft(day: today, minutes: 960, meal: "snack", name: "Skyr, plain", quantity: 1, unitLabel: "pot", amount: 150,
                            unit: .gram, nutrients: values(95, 16.5)), "catalog:skyr"),
        (coffeeID, DiaryDraft(day: today, minutes: 962, meal: "snack", name: "Coffee", quantity: 1, unitLabel: "mug", amount: 250,
                              unit: .milliliter, nutrients: values(2)), "catalog:coffee"),
        (germanOatsID, DiaryDraft(day: tomorrow, minutes: 450, meal: "breakfast", name: "Haferflocken", quantity: 60, unitLabel: "g",
                                  amount: 60, unit: .gram, nutrients: values(228, 7.9), status: .planned), "catalog:oats"),
        (breadID, DiaryDraft(day: dayAfter, minutes: 455, meal: "breakfast", name: "Whole-grain bread", quantity: 2, unitLabel: "slice",
                             amount: 90, unit: .gram, nutrients: values(198, 7.2), status: .planned), "catalog:bread"),
    ]

    static var existing: [String: DiaryDraft] {
        var keys: [String: DiaryDraft] = [:]
        for entry in stored { keys[ImportColumns.idKey(entry.id)] = entry.draft }
        return keys
    }

    static var live: [DiaryImportMerge.Live] {
        stored.map { DiaryImportMerge.Live(keys: [ImportColumns.idKey($0.id)], draft: $0.draft, foodRef: $0.ref) }
    }

    /// An AI's answer for three days: some rows repeat what is there (in other units, plural
    /// portion words, the other language), two coffees where the diary has one, a row whose food
    /// Nina doesn't know, and statuses written or not.
    static let answer = """
    id,date,time,meal,food,brand,amount,unit,grams,kcal,protein,carbs,fat,note,status
    ,2030-01-09,07:30,breakfast,Rolled oats,,50,g,50,,,,,,
    ,2030-01-09,07:30,breakfast,Banana,,1,medium,,,,,,,
    ,2030-01-09,12:30,lunch,"Chicken breast, roasted",,150,g,150,,,,,for protein,
    ,2030-01-09,18:30,dinner,Salmon,,1,fillet,154,320,34,0,20,,planned
    ,2030-01-09,16:00,Snacks,"Skyr, plain",,0.15,kg,,,,,,,
    ,2030-01-09,16:00,snack,Coffee,,1,mug,250,,,,,,
    ,2030-01-09,16:00,snack,Coffee,,1,mug,250,,,,,,
    ,2030-01-10,07:30,Frühstück,Rolled oats,,60,g,60,,,,,,
    ,2030-01-10,12:30,lunch,"White rice, cooked",,200,g,200,,,,,,
    ,2030-01-10,19:00,dinner,Spaghetti,,250,g,250,395,14,77,2,,eaten
    ,2030-01-11,07:30,breakfast,Whole-grain bread,,2,slices,,,,,,,
    ,2030-01-11,12:30,lunch,Grandma's mystery stew,,1,plate,400,,,,,,
    ,2030-01-11,16:00,snack,Rolled oats,,100,g,100,,,,,,
    """

    static func merged(_ text: String = answer, mode: DiaryImportMerge.Mode = .addOnly, unavailable names: Set<String> = [],
                       refs: [String: String] = [:]) -> DiaryImportMerge.Result {
        let parsed = DiaryCSV.parse(text)
        let plan = DiaryCSV.plan(parsed, existing: existing)
        let missing = Set(parsed.rows.filter { names.contains($0.draft.name) }.map(\.key))
        var refsByKey: [String: String] = [:]
        for row in parsed.rows { if let ref = refs[row.draft.name] { refsByKey[row.key] = ref } }
        return DiaryImportMerge.merge(plan, statusKeys: parsed.statusKeys, live: live, mode: mode, today: today,
                                      unavailable: missing, refs: refsByKey)
    }

    static func outcome(_ result: DiaryImportMerge.Result, _ day: DayKey, _ name: String, number: Int = 1)
        -> DiaryImportMerge.Outcome? {
        let rows = result.rows.filter { $0.record.day == day && $0.record.name == name }
        return number <= rows.count ? rows[number - 1].outcome : nil
    }

    @Test func severalPartlyFilledDays() {
        let result = Self.merged(unavailable: ["Grandma's mystery stew"], refs: ["Rolled oats": "catalog:oats"])
        #expect(result.rows.count == 13)
        // Today: breakfast and the snack's skyr are there; lunch and dinner are added.
        #expect(Self.outcome(result, Self.today, "Rolled oats") == .alreadyThere)
        #expect(Self.outcome(result, Self.today, "Banana") == .alreadyThere, "1 medium without grams is the 1 × medium (118 g) entry")
        #expect(Self.outcome(result, Self.today, "Chicken breast, roasted") == .add)
        #expect(Self.outcome(result, Self.today, "Salmon") == .add)
        #expect(Self.outcome(result, Self.today, "Skyr, plain") == .alreadyThere, "0.15 kg is the 150 g pot")
        // Tomorrow: the planned oats are there under their German name (the same food).
        #expect(Self.outcome(result, Self.tomorrow, "Rolled oats") == .alreadyThere)
        #expect(Self.outcome(result, Self.tomorrow, "White rice, cooked") == .add)
        #expect(Self.outcome(result, Self.tomorrow, "Spaghetti") == .add)
        // The day after: "2 slices" are the 2 × slice entry; the unknown stew is left out;
        // 100 g oats as a snack are new (no entry of that meal and amount).
        #expect(Self.outcome(result, Self.dayAfter, "Whole-grain bread") == .alreadyThere)
        #expect(Self.outcome(result, Self.dayAfter, "Grandma's mystery stew") == .notFound)
        #expect(Self.outcome(result, Self.dayAfter, "Rolled oats") == .add)
        #expect(result.addCount == 6)
        #expect(result.alreadyThere == 6)
        #expect(result.notFound == 1)
        #expect(result.addedDays == [Self.today, Self.tomorrow, Self.dayAfter])
        #expect(result.summary == "Adds 6 entries on 3 days · 6 already there · 1 not found")
        #expect(result.hasChanges)
    }

    @Test func duplicatesWithinTheFileCountOneByOne() {
        // Two coffees in the file, one in the diary: one is there, one is added.
        let result = Self.merged()
        #expect(Self.outcome(result, Self.today, "Coffee", number: 1) == .alreadyThere)
        #expect(Self.outcome(result, Self.today, "Coffee", number: 2) == .add)
        // Three coffees in the file: two added.
        let three = Self.answer + "\n,2030-01-09,16:00,snack,Coffee,,1,mug,250,,,,,,\n"
        let more = Self.merged(three)
        #expect(more.rows.filter { $0.record.name == "Coffee" && $0.outcome == .add }.count == 2)
        // The same food twice in one file on an empty day: both added.
        let twice = "date,meal,food,amount,unit,grams\n2030-01-12,lunch,Apple,1,piece,180\n2030-01-12,lunch,Apple,1,piece,180\n"
        let apples = Self.merged(twice)
        #expect(apples.addCount == 2)
        #expect(apples.summary == "Adds 2 entries")
    }

    @Test func amountsInOtherUnitsAndWords() {
        func entry(_ quantity: Double, _ label: String, _ amount: Double, _ unit: BaseUnit = .gram) -> DiaryImportMerge.Live {
            DiaryImportMerge.Live(keys: [], day: Self.today, meal: "lunch", name: "Rice", quantity: quantity, unitLabel: label, amount: amount,
                                  unit: unit)
        }
        func row(_ quantity: Double, _ label: String, _ amount: Double, _ unit: BaseUnit = .gram) -> DiaryDraft {
            DiaryDraft(day: Self.today, meal: "lunch", name: "Rice", quantity: quantity, unitLabel: label, amount: amount, unit: unit)
        }
        // By weight in the same unit, within 1 g or 1 %.
        #expect(DiaryImportMerge.sameAmount(row(0.2, "kg", 200), entry(200, "g", 200)))
        #expect(DiaryImportMerge.sameAmount(row(1, "cup", 200.6), entry(200, "g", 200)))
        #expect(!DiaryImportMerge.sameAmount(row(220, "g", 220), entry(200, "g", 200)))
        // Explicit weights decide even when the portion words match.
        #expect(!DiaryImportMerge.sameAmount(row(1, "piece", 200), entry(1, "piece", 118)))
        // Without a weight: the count of the same portion word, plural or not.
        #expect(DiaryImportMerge.sameAmount(row(2, "slices", 0), entry(2, "slice", 90)))
        #expect(DiaryImportMerge.sameAmount(row(2, "glasses", 0, .milliliter), entry(2, "glass", 500, .milliliter)))
        #expect(!DiaryImportMerge.sameAmount(row(3, "slices", 0), entry(2, "slice", 90)))
        #expect(!DiaryImportMerge.sameAmount(row(1, "piece", 0), entry(118, "g", 118)))
        // A serving without a word is a serving; a drink logged as 200 g (its base is ml) is 200 g.
        #expect(DiaryImportMerge.sameAmount(row(1, "", 0, .serving), entry(1, "serving", 0, .serving)))
        #expect(DiaryImportMerge.sameAmount(row(200, "g", 200), entry(200, "g", 194, .milliliter)))
        #expect(!DiaryImportMerge.sameAmount(row(150, "ml", 150, .milliliter), entry(150, "g", 150)))
    }

    @Test func daysAheadComeInPlannedUnlessTheRowSaysEaten() {
        let result = Self.merged()
        func status(_ day: DayKey, _ name: String) -> EntryStatus? {
            result.rows.first { $0.record.day == day && $0.record.name == name }?.record.status
        }
        // Today without a status: eaten; with one: as written.
        #expect(status(Self.today, "Chicken breast, roasted") == .eaten)
        #expect(status(Self.today, "Salmon") == .planned)
        // A day ahead without a status: planned; "eaten" stays eaten.
        #expect(status(Self.tomorrow, "White rice, cooked") == .planned)
        #expect(status(Self.tomorrow, "Spaghetti") == .eaten)
        #expect(status(Self.dayAfter, "Rolled oats") == .planned)
        // A past day: eaten.
        let past = Self.merged("date,meal,food,amount,unit,grams\n2030-01-08,dinner,Apple,1,piece,180\n")
        #expect(past.rows.first?.record.status == .eaten)
        #expect(past.rows.first?.record.day == Self.yesterday)
        // A planned row in the past stays planned.
        let planned = Self.merged("date,meal,food,amount,unit,grams,status\n2030-01-08,dinner,Apple,1,piece,180,planned\n")
        #expect(planned.rows.first?.record.status == .planned)
    }

    @Test func addOnlyNeverChangesAnEntry() {
        // An export row of tomorrow's oats with a new amount, and today's banana unchanged.
        let text = """
        id,date,time,meal,food,brand,amount,unit,grams,kcal,protein,carbs,fat,note,status
        \(Self.germanOatsID.uuidString),2030-01-10,07:30,breakfast,Haferflocken,,80,g,80,,,,,,planned
        \(Self.bananaID.uuidString),2030-01-09,07:32,breakfast,Banana,,1,medium,118,105,1.3,0,0,,
        ,2030-01-10,12:30,lunch,Apple,,1,piece,180,94,0.5,25,0.3,,
        """
        let addOnly = Self.merged(text, mode: .addOnly)
        #expect(addOnly.rows.map(\.outcome) == [.keptAsIs, .alreadyThere, .add])
        #expect(addOnly.updates == 0)
        #expect(addOnly.summary == "Adds 1 entry · 1 already there · 1 left as it is")
        // Update mode (an export edited in Numbers) changes the entry, as imports always did.
        let update = Self.merged(text, mode: .update)
        #expect(update.rows.map(\.outcome) == [.update, .alreadyThere, .add])
        #expect(update.summary == "Adds 1 entry · 1 updated · 1 already there")
        #expect(update.rows[0].record.amount == 80)
        // An entry a row names by its id never also counts as "already there" for another row.
        let claimed = text + "\n,2030-01-09,07:32,breakfast,Banana,,1,medium,118,,,,,,\n"
        let rows = Self.merged(claimed, mode: .addOnly).rows
        #expect(rows.last?.outcome == .add)
    }

    @Test func otherMealOrFoodIsNew() {
        let text = """
        date,meal,food,amount,unit,grams
        2030-01-09,lunch,Rolled oats,50,g,50
        2030-01-09,breakfast,Oat bran,50,g,50
        2030-01-08,breakfast,Rolled oats,50,g,50
        """
        let result = Self.merged(text)
        #expect(result.rows.map(\.outcome) == [.add, .add, .add])
        #expect(result.summary == "Adds 3 entries on 2 days")
    }

    @Test func aRefOnlyCountsForTheExactFood() throws {
        let catalog = FoodCatalog.bundled.foods
        let oats = try #require(catalog.first { $0.name == "Rolled oats" })
        #expect(DiaryImportMerge.exactRef(name: "Rolled oats", record: oats) == oats.ref.rawValue)
        #expect(DiaryImportMerge.exactRef(name: "rolled OATS", record: oats) == oats.ref.rawValue)
        #expect(DiaryImportMerge.exactRef(name: oats.nameDE, record: oats) == oats.ref.rawValue)
        // A search's best match that only resembles the name doesn't count.
        #expect(DiaryImportMerge.exactRef(name: "Oat cookies with raisins", record: oats) == nil)
        #expect(DiaryImportMerge.exactRef(name: "Rolled oats", record: nil) == nil)
        // Without the ref, the German entry isn't the English row.
        let result = Self.merged()
        #expect(Self.outcome(result, Self.tomorrow, "Rolled oats") == .add)
    }

    @Test func theDaysListWhatIsAddedFirst() {
        let result = Self.merged(unavailable: ["Grandma's mystery stew"], refs: ["Rolled oats": "catalog:oats"])
        let days = result.byDay()
        #expect(days.map(\.day) == [Self.today, Self.tomorrow, Self.dayAfter])
        let today = days[0].rows
        #expect(today.prefix(3).map(\.outcome) == [.add, .add, .add])
        // Added rows by meal (breakfast, lunch, dinner, snacks), then what is there.
        #expect(today.prefix(3).map(\.record.name) == ["Chicken breast, roasted", "Salmon", "Coffee"])
        #expect(today.dropFirst(3).allSatisfy { $0.outcome == .alreadyThere })
        #expect(DiaryImportMerge.dayDetail(today) == "3 to add · 4 already there")
        #expect(DiaryImportMerge.dayDetail(days[2].rows) == "1 to add · 1 already there · 1 not found")
        #expect(DiaryImportMerge.dayDetail([]) == "Nothing to add")
    }

    @Test func words() {
        let result = Self.merged()
        // Without the exact food, tomorrow's oats are new; without the lookups, the stew is too.
        #expect(DiaryImportMerge.headline(diary: result, newFoods: 1) == "Adds 8 entries on 3 days · 5 already there · 1 new food")
        #expect(DiaryImportMerge.headline(diary: nil, newFoods: 2, updatedFoods: 1, newRecipes: 1)
                == "2 new foods · 1 food updated · 1 new meal or recipe")
        #expect(DiaryImportMerge.headline(diary: nil, newFoods: 0) == "Nothing new")
        // The parts the app draws whole (no line starts with "·"): the diary's first.
        #expect(DiaryImportMerge.headlineParts(diary: result, newFoods: 1)
                == ["Adds 8 entries on 3 days", "5 already there", "1 new food"])
        #expect(DiaryImportMerge.headlineParts(diary: nil, newFoods: 0, newRecipes: 2)
                == ["2 new meals and recipes"])
        #expect(DiaryImportMerge.headlineParts(diary: nil, newFoods: 0) == ["Nothing new"])
        #expect(DiaryImportMerge.addsText(0, days: 0) == "Nothing new")
        #expect(DiaryImportMerge.addsText(1, days: 1) == "Adds 1 entry")
        #expect(DiaryImportMerge.importedText(added: 9, days: 3) == "Added 9 entries on 3 days")
        #expect(DiaryImportMerge.importedText(added: 1, days: 1, updated: 2, notFound: 1) == "Added 1 entry · 2 updated · 1 not found")
        #expect(DiaryImportMerge.importedText(added: 0, days: 0) == "No entries added")
        #expect(DiaryImportMerge.label(.alreadyThere) == "already there")
        // An export of the diary imported again adds nothing.
        let export = DiaryCSV.export(Self.stored.map { (ImportColumns.idKey($0.id), $0.draft) })
        let again = Self.merged(export, mode: .update)
        #expect(again.summary == "Nothing new · 6 already there")
        #expect(!again.hasChanges)
        // Nothing for the diary but a new food: the title doesn't say "Nothing new" over it.
        #expect(DiaryImportMerge.headlineParts(diary: again, newFoods: 1)
                == ["No new entries", "6 already there", "1 new food"])
        #expect(DiaryImportMerge.headline(diary: again, newFoods: 0, updatedRecipes: 1)
                == "No new entries · 6 already there · 1 meal or recipe updated")
        #expect(DiaryImportMerge.headlineParts(diary: again, newFoods: 0) == ["Nothing new", "6 already there"])
    }

    @Test func portionWords() {
        #expect(DiaryImportMerge.portionWord("Slices", base: .gram, amount: 0) == "slice")
        #expect(DiaryImportMerge.portionWord("glasses", base: .milliliter, amount: 0) == "glass")
        #expect(DiaryImportMerge.portionWord("glass", base: .milliliter, amount: 0) == "glass")
        #expect(DiaryImportMerge.portionWord("pieces", base: .gram, amount: 0) == "piece")
        #expect(DiaryImportMerge.portionWord("Portion", base: .serving, amount: 0) == "serving")
        #expect(DiaryImportMerge.portionWord("", base: .serving, amount: 0) == "serving")
        #expect(DiaryImportMerge.portionWord("", base: .milliliter, amount: 250) == "ml")
        #expect(DiaryImportMerge.portionWord("grams", base: .gram, amount: 50) == "g")
        #expect(DiaryImportMerge.portionWord("tbsp", base: .gram, amount: 0) == "tbsp")
    }

    @Test func anEmptyStatusOnADayAheadKeepsTheEntrysStatus() {
        // A file without statuses imported again: its rows for a day ahead came in planned and stay so.
        let text = "date,time,meal,food,amount,unit,grams,kcal,protein,carbs,fat,status\n2030-01-10,12:30,lunch,Apple,1,piece,180,94,0.5,25,0.3,\n"
        let parsed = DiaryCSV.parse(text)
        let first = DiaryImportMerge.merge(DiaryCSV.plan(parsed, existing: [:], today: Self.today), statusKeys: parsed.statusKeys,
                                           live: [], mode: .update, today: Self.today)
        let added = first.rows.first
        #expect(added?.outcome == .add)
        #expect(added?.record.status == .planned)
        var stored: [String: DiaryDraft] = [:]
        if let added { stored[added.key] = added.record }
        let again = DiaryCSV.plan(parsed, existing: stored, today: Self.today)
        #expect(again.entries.map(\.action) == [.unchanged])
        // Without today the old reading (empty is eaten) changes it.
        #expect(DiaryCSV.plan(parsed, existing: stored).entries.map(\.action) == [.update])
        // An export's eaten entry on a day ahead (empty status cell) stays eaten.
        let eaten = DiaryDraft(day: Self.tomorrow, minutes: 600, meal: "snack", name: "Pear", quantity: 1, unitLabel: "piece", amount: 170,
                               nutrients: Self.values(97, 0.6), status: .eaten)
        let pearID = UUID(uuidString: "11111111-2222-4333-8444-555555555507")!
        let export = DiaryCSV.export([(ImportColumns.idKey(pearID), eaten)])
        let back = DiaryCSV.plan(DiaryCSV.parse(export), existing: [ImportColumns.idKey(pearID): eaten], today: Self.today)
        #expect(back.entries.map(\.action) == [.unchanged])
        // A status written in the file still counts.
        let written = DiaryCSV.parse(text.replacingOccurrences(of: ",0.3,\n", with: ",0.3,eaten\n"))
        #expect(DiaryCSV.plan(written, existing: stored, today: Self.today).entries.first?.record.status == .eaten)
    }

    @Test func statusKeysFollowTheLastRowOfAKey() {
        let text = """
        id,date,meal,food,amount,unit,grams,status
        \(Self.bananaID.uuidString),2030-01-10,breakfast,Banana,1,medium,118,planned
        \(Self.bananaID.uuidString),2030-01-10,breakfast,Banana,1,medium,118,
        ,2030-01-10,lunch,Apple,1,piece,180,eaten
        ,2030-01-10,lunch,Pear,1,piece,180,
        """
        let parsed = DiaryCSV.parse(text)
        #expect(parsed.statusKeys == [parsed.rows[2].key])
    }
}
