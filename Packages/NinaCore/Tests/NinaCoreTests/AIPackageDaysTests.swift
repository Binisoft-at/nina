import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

/// The days of a request in the package and the README's instructions for them. Made-up entries,
/// goals and dates.
@Suite("AI Package days")
struct AIPackageDaysTests {
    static let utc = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar
    }

    /// Wednesday 9 January 2030, 08:15 UTC.
    static let created = Date(timeIntervalSince1970: 1_894_176_900)
    static let today = DayKey(year: 2030, month: 1, day: 9)
    static let tomorrow = DayKey(year: 2030, month: 1, day: 10)
    static let dayAfter = DayKey(year: 2030, month: 1, day: 11)

    static func values(_ kcal: Double, _ protein: Double, _ carbs: Double = 0, _ fat: Double = 0) -> NutrientValues {
        NutrientValues([.energy: kcal, .protein: protein, .carbs: carbs, .fat: fat])
    }

    static let goals = DailyTargets(energy: 2150, protein: 130, carbs: 240, fat: 70, fiber: 30, water: 2500)
    static let gymGoals = DailyTargets(energy: 2400, protein: 140, carbs: 280, fat: 72, fiber: 30, water: 3000)

    static var planning: AIPackage.Planning {
        let days = [
            AIPackageDay(day: today, targets: goals, entries: [
                DiaryDraft(day: today, minutes: 450, meal: "breakfast", name: "Rolled oats", quantity: 60, unitLabel: "g", amount: 60,
                           nutrients: values(228, 8, 36, 4)),
                DiaryDraft(day: today, minutes: 452, meal: "breakfast", name: "Banana", quantity: 1, unitLabel: "medium", amount: 118,
                           nutrients: values(105, 1.3, 27, 0.4)),
                DiaryDraft(day: today, minutes: 455, meal: "breakfast", name: "Milk", quantity: 200, unitLabel: "ml", amount: 200,
                           unit: .milliliter, nutrients: values(87, 6.8, 9.6, 2)),
                DiaryDraft(day: today, minutes: 750, meal: "lunch", name: "Lentil soup", quantity: 1, unitLabel: "bowl", amount: 350,
                           nutrients: values(320, 18, 45, 6), status: .planned),
            ], water: 750),
            AIPackageDay(day: tomorrow, dayType: "Gym day", targets: gymGoals),
            AIPackageDay(day: dayAfter, targets: goals, entries: [
                DiaryDraft(day: dayAfter, meal: "breakfast", name: "Breakfast", quantity: 1, amount: 0, unit: .serving,
                           nutrients: NutrientValues(), status: .skipped),
            ]),
        ]
        return AIPackage.Planning(text: "Plan the next 3 days\nHigh protein, no fish.", days: days,
                                  meals: MealSlot.defaults, today: today)
    }

    @Test func eachDayInOneLine() {
        let planning = Self.planning
        let lines = planning.days.map { AIPackage.daySummary($0, meals: planning.meals, calendar: Self.calendar) }
        #expect(lines[0] == "Wednesday 2030-01-09: Breakfast logged (420 kcal); Lunch planned (320 kcal); Dinner, Snacks empty; "
                + "1,410 kcal left of 2,150; 96 g protein left of 130; water 750 of 2,500 ml.")
        #expect(lines[1] == "Thursday 2030-01-10 · Gym day: Breakfast, Lunch, Dinner, Snacks empty; 2,400 kcal left of 2,400; "
                + "140 g protein left of 140; water 0 of 3,000 ml.")
        #expect(lines[2].hasPrefix("Friday 2030-01-11: Breakfast skipped; Lunch, Dinner, Snacks empty; 2,150 kcal left of 2,150;"))
        // Over the goal, and a meal that is no slot any more.
        var over = planning.days[0]
        over.entries.append(DiaryDraft(day: Self.today, meal: "meal-old", name: "Cake", nutrients: Self.values(2000, 140)))
        let line = AIPackage.daySummary(over, meals: planning.meals, calendar: Self.calendar)
        #expect(line.contains("Other meal logged (2,000 kcal)"))
        #expect(line.contains("590 kcal over 2,150"))
        #expect(line.contains("protein goal of 130 g reached"))
    }

    @Test func daysCSVHasTheGoalsAndWhatIsLeft() throws {
        let table = CSV.parse(AIPackage.daysCSV(Self.planning, calendar: Self.calendar))
        #expect(table.count == 4)
        #expect(table[0] == ["date", "weekday", "day_type", "kcal_goal", "protein_goal_g", "carbs_goal_g", "fat_goal_g", "fiber_goal_g",
                             "water_goal_ml", "eaten_kcal", "planned_kcal", "kcal_left", "protein_left_g", "water_ml", "empty_meals"])
        #expect(table[1] == ["2030-01-09", "Wednesday", "", "2150", "130", "240", "70", "30", "2500", "420", "320", "1410", "96", "750",
                             "Dinner;Snacks"])
        #expect(table[2][2] == "Gym day")
        #expect(table[2][14] == "Breakfast;Lunch;Dinner;Snacks")
        #expect(table[3][14] == "Lunch;Dinner;Snacks", "a skipped meal isn't empty")
        // Only the plan's goals: nothing read from Health.
        let header = table[0].joined(separator: ",")
        for word in ["active", "burned", "steps", "weight", "health"] { #expect(!header.contains(word), "\(word)") }
    }

    @Test func diaryCSVIsNinasDiaryWithoutIDs() throws {
        let text = AIPackage.diaryCSV(Self.planning)
        let parsed = DiaryCSV.parse(text)
        #expect(parsed.skipped.isEmpty)
        #expect(parsed.rows.count == 5)
        #expect(parsed.rows.allSatisfy { !$0.key.hasPrefix("id:") })
        #expect(CSV.parse(text).dropFirst().allSatisfy { $0.first == "" })
        // Meals by name, statuses kept, amounts as logged.
        #expect(parsed.rows.map(\.draft.meal) == ["Breakfast", "Breakfast", "Breakfast", "Lunch", "Breakfast"])
        #expect(parsed.rows.map(\.draft.status) == [.eaten, .eaten, .eaten, .planned, .skipped])
        #expect(parsed.rows[2].draft.unit == .milliliter)
        #expect(parsed.rows[1].draft.quantity == 1)
        #expect(parsed.rows[1].draft.unitLabel == "medium")
        // An AI answer that repeats them all adds nothing.
        var live: [DiaryImportMerge.Live] = []
        for day in Self.planning.days {
            for entry in day.entries { live.append(DiaryImportMerge.Live(keys: [], draft: entry)) }
        }
        let merged = DiaryImportMerge.merge(DiaryCSV.plan(parsed, existing: [:]), statusKeys: parsed.statusKeys, live: live, mode: .addOnly,
                                            today: Self.today)
        #expect(merged.addCount == 0)
        #expect(merged.alreadyThere == 5)
    }

    static var inventory: AIPackage.Inventory {
        AIPackage.Inventory(myFoods: "id,name\n", mealsAndRecipes: "recipe,kind,ingredient\n",
                            builtInFoods: AIPackage.catalogCSV(FoodCatalog.bundled.foods),
                            settings: "setting,value\nmeals,Breakfast 07:30;Lunch 12:30;Dinner 18:30;Snacks 15:30\n")
    }

    @Test func thePackageWithARequest() throws {
        let entries = AIPackage.entries(items: [], inventory: Self.inventory, appName: "Nina", created: Self.created, timeZone: Self.utc,
                                        planning: Self.planning)
        let paths = entries.map(\.path)
        #expect(paths == [AIPackage.readmePath, AIPackage.daysPath, AIPackage.diaryPath, AIPackage.myFoodsPath, AIPackage.mealsPath,
                          AIPackage.builtInPath, AIPackage.settingsPath])
        // With photos too: items.csv and the photos come first.
        let photo = AIPackageItem(kind: .label, note: "Front", added: Self.created, hasPhoto: true, bytes: 1000)
        let both = AIPackage.entries(items: [photo], inventory: Self.inventory, appName: "Nina", created: Self.created, timeZone: Self.utc,
                                     planning: Self.planning)
        #expect(Array(both.map(\.path).prefix(5)) == [AIPackage.readmePath, AIPackage.itemsPath, "photos/01.jpg", AIPackage.daysPath,
                                                      AIPackage.diaryPath])
        // Without a request: as before, no days.
        let plain = AIPackage.entries(items: [photo], inventory: Self.inventory, appName: "Nina", created: Self.created, timeZone: Self.utc)
        #expect(!plain.map(\.path).contains(AIPackage.daysPath))
        #expect(plain.map(\.path).contains(AIPackage.itemsPath))
    }

    static func readme(items photos: Int = 0, notes: Int = 0, planning: AIPackage.Planning? = Self.planning) -> String {
        AIPackage.readme(AIPackage.ReadmeInfo(appName: "Nina", created: created, timeZone: utc, photos: photos, notes: notes, myFoods: 4,
                                              mealsAndRecipes: 2, builtInFoods: 1081, planning: planning))
    }

    @Test func theReadmeAsksForWhatIsMissing() {
        let readme = Self.readme()
        // The request first, word for word, with its days and what they have.
        #expect(readme.contains("## My request – the main task\n\n> Plan the next 3 days\n> High protein, no fish.\n"))
        #expect(readme.contains("The days: Wednesday 2030-01-09 to Friday 2030-01-11 (3 days). Today is Wednesday 2030-01-09, 08:15."))
        #expect(readme.contains("- Wednesday 2030-01-09: Breakfast logged (420 kcal); Lunch planned (320 kcal); Dinner, Snacks empty;"))
        #expect(readme.contains("**Add only what is missing.**"))
        #expect(readme.contains("never change or remove one"))
        #expect(readme.contains("Package made 2030-01-09: my request, no photos or notes."))
        #expect(readme.contains("- No photos or notes this time – only my request."))
        #expect(!readme.contains("## What to do with each row of items.csv"), "nothing to describe without photos and notes")
        // The diary part: the exact header and every column.
        #expect(readme.contains("## Part 3 – diary rows"))
        #expect(readme.contains("    " + DiaryCSV.header.joined(separator: ",") + "\n"))
        for column in DiaryCSV.columns { #expect(readme.contains("| \(column.name) | \(column.meaning) |"), "\(column.name)") }
        #expect(readme.contains("only the days of my request (2030-01-09, 2030-01-10, 2030-01-11)"))
        #expect(readme.contains("Breakfast (07:30), Lunch (12:30), Dinner (18:30), Snacks (15:30)"))
        #expect(readme.contains("status: planned"))
        for path in [AIPackage.daysPath, AIPackage.diaryPath] { #expect(readme.contains("`\(path)`"), "\(path)") }
        // Parts 1 and 2 stay, the answer is still last and ends the same.
        #expect(readme.contains("    " + FoodCSV.header.joined(separator: ",") + "\n"))
        #expect(readme.contains("    " + RecipeCSV.header.joined(separator: ",") + "\n"))
        let last = readme.components(separatedBy: "\n## ").last ?? ""
        #expect(last.hasPrefix("Your answer: one file, nina-import.csv"))
        #expect(last.contains("then part 3 (diary rows)"))
        #expect(readme.hasSuffix("No units in number cells.\n"))
        for word in ["ChatGPT", "Claude", "Gemini", "OpenAI", "Anthropic", "{app}"] { #expect(!readme.contains(word), "\(word)") }
        // The order: request, zip, names, parts 1 and 2, their example, part 3, checks, answer.
        let order = ["## My request", "## What is in this zip", "## Use the names", "## Part 1", "## Part 2", "## Example of parts 1 and 2",
                     "## Part 3", "## Check before you answer", "## Your answer"]
        let positions = order.compactMap { readme.range(of: $0)?.lowerBound }
        #expect(positions.count == order.count)
        #expect(positions == positions.sorted())
    }

    @Test func photosAndARequestTogether() {
        let readme = Self.readme(items: 2, notes: 1)
        #expect(readme.contains("I have a request for you – it is right below. I also added photos and notes of foods."))
        #expect(readme.contains("Package made 2030-01-09: my request, 2 photos and 1 note."))
        #expect(readme.contains("## What to do with each row of items.csv"))
        #expect(readme.contains("`\(AIPackage.itemsPath)`"))
    }

    @Test func withoutARequestTheReadmeIsAsBefore() {
        let readme = Self.readme(items: 2, notes: 1, planning: nil)
        #expect(!readme.contains("My request"))
        #expect(!readme.contains("Part 3"))
        #expect(!readme.contains(AIPackage.daysPath))
        #expect(readme.contains("## Example\n"))
        #expect(readme.contains("Part 1 (foods) first, then exactly one empty line, then part 2 (meals & recipes). Each part"))
    }

    @Test func theExampleAnswerIsThreeParts() throws {
        let answer = AIPackage.exampleAnswer + "\n" + AIPackage.exampleDiary
        let split = ImportBundle.split(answer)
        #expect(split.parts.map(\.kind) == [.foods, .recipes, .diary])
        #expect(split.unrecognised.isEmpty)
        let diary = DiaryCSV.parse(try #require(split.parts.last).text)
        #expect(diary.skipped.isEmpty)
        #expect(diary.rows.count == 7)
        #expect(diary.rows.allSatisfy { $0.draft.status == .planned })
        #expect(diary.rows.allSatisfy { $0.draft.amount > 0 }, "every row has its grams")
        // Every food without values is a built-in food or one of part 1's.
        let catalog = Set(FoodCatalog.bundled.foods.map(\.name))
        let partOne = Set(FoodCSV.parse(split.parts[0].text).rows.map(\.draft.name))
        for row in diary.rows where row.draft.needsLookup {
            #expect(catalog.contains(row.draft.name) || partOne.contains(row.draft.name), "\(row.draft.name)")
        }
        // The restaurant dish has its totals.
        let dish = try #require(diary.rows.first { !$0.draft.needsLookup })
        #expect(dish.draft.nutrients.energy == 620)
        #expect(MealSlot.matching(dish.draft.meal, in: MealSlot.defaults)?.id == "dinner")
        // The README shows it.
        #expect(Self.readme().contains(AIPackage.exampleDiary.trimmingCharacters(in: .newlines)))
    }
}
