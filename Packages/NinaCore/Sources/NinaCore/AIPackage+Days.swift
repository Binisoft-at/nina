import Foundation
import BinisoftKitCore

// The days of the request in the package (round 8): for each day its day type, its goals, every
// entry it has (in Nina's own diary format, so the AI sees exactly what is there) and its water –
// `days/days.csv` and `days/diary.csv` – plus a short line per day in the README ("Thursday:
// Breakfast logged (420 kcal); Lunch, Dinner, Snacks empty; 1,730 kcal left of 2,150"). The AI
// answers with diary rows that only add what is missing (`DiaryImportMerge`). Values read live
// from Apple Health (active energy, Health weigh-ins) are never in it: the goals are the plan's.

/// One day of the request as the package shows it.
public struct AIPackageDay: Equatable, Sendable {
    public var day: DayKey
    /// The plan's day type ("Gym day"); empty without a plan.
    public var dayType: String
    public var targets: DailyTargets
    /// The day's live entries (meal = slot id), in diary order.
    public var entries: [DiaryDraft]
    /// ml from the water log.
    public var water: Double

    public init(day: DayKey, dayType: String = "", targets: DailyTargets, entries: [DiaryDraft] = [], water: Double = 0) {
        self.day = day
        self.dayType = dayType
        self.targets = targets
        self.entries = entries
        self.water = water
    }

    /// Eaten and planned food (skipped food doesn't count).
    public var eaten: NutrientValues { total(.eaten) }
    public var planned: NutrientValues { total(.planned) }

    func total(_ status: EntryStatus) -> NutrientValues {
        entries.filter { $0.status == status }.reduce(NutrientValues()) { $0 + $1.nutrients }
    }

    /// kcal still open: the goal minus eaten and planned (negative when over).
    public var kcalLeft: Double { targets.energy - eaten.energy - planned.energy }
    public var proteinLeft: Double { targets.protein - (eaten[.protein] ?? 0) - (planned[.protein] ?? 0) }
}

extension AIPackage {
    /// The request with its days, as it goes into the package.
    public struct Planning: Equatable, Sendable {
        /// The person's words.
        public var text: String
        public var days: [AIPackageDay]
        /// The meals in the order of Settings, with their usual times (their names are what diary rows use).
        public var meals: [MealSlot]
        public var today: DayKey

        public init(text: String, days: [AIPackageDay], meals: [MealSlot], today: DayKey) {
            self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            self.days = days.sorted { $0.day < $1.day }
            self.meals = meals.isEmpty ? MealSlot.defaults : meals
            self.today = today
        }

        public var first: DayKey? { days.first?.day }
        public var last: DayKey? { days.last?.day }
    }

    public static let daysPath = "days/days.csv"
    public static let diaryPath = "days/diary.csv"

    // MARK: The files

    /// One row per day: date, weekday, day type, the goals, what is eaten and planned, what is left,
    /// water and the meals still empty.
    public static func daysCSV(_ planning: Planning, calendar: Calendar = .current) -> String {
        var table = [["date", "weekday", "day_type", "kcal_goal", "protein_goal_g", "carbs_goal_g", "fat_goal_g", "fiber_goal_g",
                      "water_goal_ml", "eaten_kcal", "planned_kcal", "kcal_left", "protein_left_g", "water_ml", "empty_meals"]]
        for day in planning.days {
            let targets = day.targets
            table.append([
                day.day.rawValue, AIPackageRequest.weekdayName(day.day, calendar: calendar), day.dayType,
                cell(targets.energy), cell(targets.protein), cell(targets.carbs), cell(targets.fat), cell(targets.fiber),
                cell(targets.water), cell(day.eaten.energy), cell(day.planned.energy), cell(day.kcalLeft), cell(day.proteinLeft),
                cell(day.water), emptyMeals(day, meals: planning.meals).map(\.name).joined(separator: ";"),
            ])
        }
        return CSV.write(table)
    }

    /// Every entry of the days in Nina's diary format, without ids (the AI never writes them again).
    public static func diaryCSV(_ planning: Planning) -> String {
        let rows = planning.days.flatMap(\.entries).map { (key: "", draft: $0) }
        return DiaryCSV.export(rows, meals: planning.meals)
    }

    /// The meals with nothing on that day (eaten, planned or skipped).
    static func emptyMeals(_ day: AIPackageDay, meals: [MealSlot]) -> [MealSlot] {
        let used = Set(day.entries.map(\.meal))
        return meals.filter { !used.contains($0.id) }
    }

    // MARK: The README's lines

    /// "Thursday 2030-01-10 · Gym day: Breakfast logged (420 kcal); Lunch planned (610 kcal); Dinner,
    /// Snacks empty; 1,120 kcal left of 2,150; 62 g protein left of 130; water 750 of 2,500 ml."
    public static func daySummary(_ day: AIPackageDay, meals: [MealSlot], calendar: Calendar = .current) -> String {
        var parts: [String] = []
        var empty: [String] = []
        var slots = meals
        // An own meal that was removed since: its entries still show.
        for meal in Set(day.entries.map(\.meal)) where !slots.contains(where: { $0.id == meal }) {
            slots.append(MealSlot(id: meal, name: "Other meal", emoji: "", minutes: 24 * 60))
        }
        for slot in slots {
            let entries = day.entries.filter { $0.meal == slot.id }
            guard !entries.isEmpty else {
                empty.append(slot.name)
                continue
            }
            let counted = entries.filter { $0.status != .skipped }
            let kcal = counted.reduce(0) { $0 + $1.nutrients.energy }
            if counted.isEmpty {
                parts.append("\(slot.name) skipped")
            } else if counted.allSatisfy({ $0.status == .planned }) {
                parts.append("\(slot.name) planned (\(whole(kcal)) kcal)")
            } else {
                parts.append("\(slot.name) logged (\(whole(kcal)) kcal)")
            }
        }
        if !empty.isEmpty { parts.append(empty.joined(separator: ", ") + " empty") }
        let left = day.kcalLeft
        let goal = whole(day.targets.energy)
        parts.append(left >= 0 ? "\(whole(left)) kcal left of \(goal)" : "\(whole(-left)) kcal over \(goal)")
        let protein = day.proteinLeft
        if day.targets.protein > 0 {
            parts.append(protein > 0 ? "\(whole(protein)) g protein left of \(whole(day.targets.protein))"
                : "protein goal of \(whole(day.targets.protein)) g reached")
        }
        if day.targets.water > 0 {
            parts.append("water \(whole(day.water)) of \(whole(day.targets.water)) ml")
        }
        let type = day.dayType.isEmpty ? "" : " · \(day.dayType)"
        return "\(AIPackageRequest.weekdayName(day.day, calendar: calendar)) \(day.day.rawValue)\(type): "
            + parts.joined(separator: "; ") + "."
    }

    /// "My request": the words, the days, what each day has, and what to do with it.
    /// `clock`: when the package was made ("08:15"), so the AI knows which meals of today are still ahead.
    static func requestSection(_ planning: Planning, appName: String, clock: String, calendar: Calendar) -> [String] {
        var lines: [String] = []
        lines.append("## My request – the main task")
        lines.append("")
        for line in planning.text.components(separatedBy: .newlines) { lines.append("> " + line) }
        lines.append("")
        let count = planning.days.count
        if let first = planning.first, let last = planning.last {
            let span = count == 1 ? "\(dayWithName(first, calendar: calendar)) (1 day)"
                : "\(dayWithName(first, calendar: calendar)) to \(dayWithName(last, calendar: calendar)) (\(count) days)"
            let now = clock.isEmpty ? "" : ", \(clock)"
            lines.append("The days: \(span). Today is \(dayWithName(planning.today, calendar: calendar))\(now).")
        }
        lines.append("")
        lines.append("What these days already have – every entry is in `\(diaryPath)`, the goals in `\(daysPath)`:")
        lines.append("")
        for day in planning.days { lines.append("- " + daySummary(day, meals: planning.meals, calendar: calendar)) }
        lines.append("")
        lines.append("Do what I ask with diary rows (part 3 below):")
        lines.append("")
        lines.append("- **Add only what is missing.** Never write an entry from `\(diaryPath)` again, and never change or remove one – \(appName) keeps everything I have and adds your rows. A row that repeats one of mine is skipped.")
        lines.append("- Fit each day to its goals in `\(daysPath)`: what you add should bring the day close to its kcal left and protein left, with carbs and fat near their goals. A day with nothing left gets nothing more unless I ask.")
        lines.append("- A meal I skipped stays empty. Spread food over the empty meals the way I usually eat; keep my request (foods I want or don't want, how much effort) above everything else.")
        lines.append("- Use \(appName)'s foods (built-in-foods.csv, my-foods.csv) and my saved meals and recipes (meals-and-recipes.csv) whenever they fit. A food that isn't there and that you need: define it first in part 1 with its values per 100 g, and say \"estimated\" in its notes when you estimated them.")
        lines.append("- Days ahead and meals later today are planned, not eaten: write status planned for them.")
        return lines
    }

    /// Part 3 of the answer: the diary rows, with the columns, rules and an example.
    static func diarySection(_ planning: Planning, appName: String, calendar: Calendar) -> [String] {
        var lines: [String] = []
        lines.append("## Part 3 – diary rows (one row per food, only for the days of my request)")
        lines.append("")
        lines.append("Header line, exactly:")
        lines.append("")
        lines.append("    " + DiaryCSV.header.joined(separator: ","))
        lines.append("")
        lines.append(contentsOf: table(DiaryCSV.columns))
        lines.append("")
        lines.append("Rules (these come first):")
        let dates = planning.days.map(\.day.rawValue)
        lines.append("- date: only the days of my request (\(dates.joined(separator: ", "))). id: always empty.")
        let meals = planning.meals.map { "\($0.name) (\(ClockTime.text($0.minutes)))" }.joined(separator: ", ")
        lines.append("- meal: exactly one of my meal names – \(meals). time: when I would eat it (HH:MM), near the meal's usual time.")
        lines.append("- food: exactly a name from built-in-foods.csv, my-foods.csv or part 1, letter for letter – then leave kcal to salt empty: \(appName) takes the values from there, for exactly that amount. Only a food that is in none of them (a dish at a restaurant) gets its values: kcal, protein, carbs and fat as totals for that row, \"estimated\" in note.")
        lines.append("- One of my saved meals (kind meal in meals-and-recipes.csv): one row per ingredient, same meal and time, with its amount. One of my recipes (kind recipe): one row with its exact name, amount in servings and unit serving.")
        lines.append("- amount, unit and grams: the amount in g or ml (amount 150, unit g, grams 150), or a count with a portion word and its total weight (amount 2, unit slice, grams 90). Fill grams on every row but a recipe in servings – built-in-foods.csv has typical portions.")
        lines.append("- status: planned for everything I haven't eaten yet (every row on a day ahead, meals later today), eaten only for what I told you I ate. Empty means eaten up to today and planned on a day ahead.")
        lines.append("- note: why you chose it, in a few words, if it helps me (\"for protein\", \"estimated\").")
        lines.append("")
        lines.append("Example (a made-up day and foods – not one of my days):")
        lines.append("")
        lines.append("```csv")
        lines.append(exampleDiary.trimmingCharacters(in: .newlines))
        lines.append("```")
        return lines
    }

    /// "Thursday 2030-01-10".
    static func dayWithName(_ day: DayKey, calendar: Calendar) -> String {
        "\(AIPackageRequest.weekdayName(day, calendar: calendar)) \(day.rawValue)"
    }

    /// The example of part 3: a planned day of built-in foods and a food of part 1's example, with
    /// empty values, and one restaurant dish with its totals.
    public static var exampleDiary: String {
        CSV.write([DiaryCSV.header] + exampleDiaryRows)
    }

    static let exampleDiaryRows: [[String]] = [
        exampleDiaryRow("07:30", "Breakfast", "Rolled oats", "50", "g", "50"),
        exampleDiaryRow("07:30", "Breakfast", "Skyr, plain", "150", "g", "150"),
        exampleDiaryRow("07:30", "Breakfast", "Banana", "1", "piece", "120"),
        exampleDiaryRow("12:30", "Lunch", "Pumpkin seed roll", "1", "piece", "80", note: "from part 1"),
        exampleDiaryRow("12:30", "Lunch", "Chicken breast, roasted", "150", "g", "150", note: "for protein"),
        exampleDiaryRow("16:00", "Snacks", "Protein pudding chocolate", "1", "cup", "200"),
        exampleDiaryRow("19:00", "Dinner", "Vegetable curry with rice (restaurant)", "1", "plate", "450",
                        values: ["620", "16", "82", "24"], note: "estimated"),
    ]

    static func exampleDiaryRow(_ time: String, _ meal: String, _ food: String, _ amount: String, _ unit: String, _ grams: String,
                                values: [String] = [], note: String = "") -> [String] {
        let nutrients = values + Array(repeating: "", count: max(0, 8 - values.count))
        return ["", "2030-01-09", time, meal, food, "", amount, unit, grams] + nutrients + [note, "planned"]
    }

    /// A whole number with "," grouping for the README: "2,150".
    static func whole(_ value: Double) -> String {
        value.isFinite && abs(value) < 1e12 ? SettingsCSV.grouped(value) : "0"
    }

    /// A whole number for a CSV cell: "2150".
    static func cell(_ value: Double) -> String {
        value.isFinite && abs(value) < 1e12 ? NumberText.plain(value.rounded() + 0, decimals: 0) : "0"
    }
}
