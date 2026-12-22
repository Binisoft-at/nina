import Foundation
import BinisoftKitCore

// README-for-AI.md: the whole task for a chat AI that gets nothing but the zip. It says what is
// in the zip, what to make of each kind of item, how to reuse the names Nina already has, the two
// parts of the answer with the column rules of the foods and meals & recipes prompts
// (`FoodCSV.prompt`, `RecipeCSV.prompt`), an example, a check list, and – at the end – the exact
// output: one CSV file, foods first, one empty line, then meals & recipes.

extension AIPackage {
    /// What the README says about this package.
    public struct ReadmeInfo: Equatable, Sendable {
        public var appName: String
        public var created: Date
        public var timeZone: TimeZone
        public var photos: Int
        public var notes: Int
        public var myFoods: Int
        public var mealsAndRecipes: Int
        public var builtInFoods: Int
        /// The request with its days (round 8); nil: photos and notes only.
        public var planning: Planning?

        public init(appName: String, created: Date, timeZone: TimeZone = .current, photos: Int, notes: Int, myFoods: Int,
                    mealsAndRecipes: Int, builtInFoods: Int, planning: Planning? = nil) {
            self.appName = appName
            self.created = created
            self.timeZone = timeZone
            self.photos = photos
            self.notes = notes
            self.myFoods = myFoods
            self.mealsAndRecipes = mealsAndRecipes
            self.builtInFoods = builtInFoods
            self.planning = planning
        }

        /// Photos or notes are in the package.
        public var hasItems: Bool { photos + notes > 0 }
    }

    public static func readme(_ info: ReadmeInfo) -> String {
        let app = info.appName
        let foods = FoodCSV.prompt(appName: app)
        let recipes = RecipeCSV.prompt(appName: app, existingNames: [])
        let day = String(timestamp(info.created, timeZone: info.timeZone).prefix(10))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = info.timeZone
        let planning = info.planning
        var lines: [String] = []
        lines.append("# \(app) AI Package – instructions for the AI")
        lines.append("")
        if planning != nil {
            let extra = info.hasItems ? " I also added photos and notes of foods." : ""
            lines.append("I use the nutrition app \(app). I have a request for you – it is right below.\(extra) Answer with ONE CSV file that \(app) imports: new foods, my usual meals and recipes if my photos and notes have any, and the diary rows my request needs. Read this whole file first, then do exactly what it says. Don't ask me anything back – do your best, and write any doubt into the notes column of that row.")
        } else {
            lines.append("I use the nutrition app \(app). Instead of typing my foods in, I took photos and wrote notes. Turn them into ONE CSV file that \(app) imports: new foods, my usual meals and my recipes. Read this whole file first, then do exactly what it says. Don't ask me anything back – do your best, and write any doubt into the notes column of that row.")
        }
        lines.append("")
        if planning != nil {
            let what = info.hasItems ? "my request, \(countText(photos: info.photos, notes: info.notes))" : "my request, no photos or notes"
            lines.append("Package made \(day): \(what).")
        } else {
            lines.append("Package made \(day): \(countText(photos: info.photos, notes: info.notes)).")
        }
        lines.append("")
        if let planning {
            let clock = String(timestamp(info.created, timeZone: info.timeZone).dropFirst(11).prefix(5))
            lines.append(contentsOf: requestSection(planning, appName: app, clock: clock, calendar: calendar))
            lines.append("")
        }
        lines.append("## What is in this zip")
        lines.append("")
        lines.append("- `\(readmePath)` – this file: the whole task.")
        if info.hasItems || planning == nil {
            lines.append("- `\(itemsPath)` – one row per thing I added, in order. Columns: `file` (the photo in `photos/`; empty for a note without a photo), `kind` (\(AIPackageKind.allCases.map(\.fileValue).joined(separator: ", "))), `note` (my words: what it is, amounts), `added` (when I added it).")
            lines.append(info.photos > 0 ? "- `photos/` – my photos: `01.jpg`, `02.jpg` …" : "- No photos this time – only notes.")
        } else {
            lines.append("- No photos or notes this time – only my request.")
        }
        if planning != nil {
            lines.append("- `\(daysPath)` – one row per day of my request: its day type, its goals (kcal, protein, carbs, fat, fiber, water), what is eaten and planned, the kcal and protein left, water so far and the meals still empty.")
            lines.append("- `\(diaryPath)` – every entry those days already have, in \(app)'s diary format (the columns of part 3, and base – g, ml or serving – when some entry isn't in grams; nutrition values are the totals of each row; status empty means eaten). Never write them again.")
        }
        lines.append("- `\(myFoodsPath)` – the \(count(info.myFoods, "food")) I already have in \(app) (\(app)'s foods format, values per 100 g or 100 ml).")
        lines.append("- `\(mealsPath)` – my \(count(info.mealsAndRecipes, "saved meal or recipe", plural: "saved meals and recipes")) (\(app)'s meals & recipes format, one row per ingredient).")
        lines.append("- `\(builtInPath)` – the \(count(info.builtInFoods, "basic food")) built into \(app): name (English), name_de (German), aliases, category, unit, kcal, protein, carbs and fat per 100 g or 100 ml, and typical portions in g or ml.")
        lines.append("- `\(settingsPath)` – my goals, meals and meal times, only so you know me. Don't change them and don't answer with settings.")
        lines.append("")
        if info.hasItems || planning == nil {
            lines.append(contentsOf: itemsSection(app))
        }
        lines.append(contentsOf: namesSection(app, planning: planning != nil))
        lines.append(contentsOf: partsSection(foods: foods, recipes: recipes, app: app))
        lines.append(contentsOf: exampleSection(planning: planning != nil))
        if let planning {
            lines.append(contentsOf: diarySection(planning, appName: app, calendar: calendar))
            lines.append("")
        }
        lines.append(contentsOf: checkSection(planning: planning != nil))
        lines.append(contentsOf: answerSection(planning: planning != nil))
        return lines.joined(separator: "\n") + "\n"
    }

    /// What to make of each kind of photo or note.
    static func itemsSection(_ app: String) -> [String] {
        var lines: [String] = []
        lines.append("## What to do with each row of items.csv")
        lines.append("")
        lines.append("Read the note, look at the photo, then:")
        lines.append("")
        lines.append("- **\(AIPackageKind.label.fileValue)** – a nutrition label or the package of a product. Write the product as a food in part 1 with the label's values per 100 g (per 100 ml for drinks), its name and the brand as printed. A serving or pack size on the package goes into portions (serving=30;pack=500). Copy the barcode digits if you can read them all.")
        lines.append("- **\(AIPackageKind.food.fileValue)** – a food without a label (fruit, a bakery item, a dish). If built-in-foods.csv or my-foods.csv has it, don't write it again. Otherwise write it as a food in part 1 with typical values from a food composition table (USDA, BLS) and start its notes with \"estimated\".")
        lines.append("- **\(AIPackageKind.recipe.fileValue)** – a recipe (a cookbook page, a screenshot, my notes). Write it in part 2 with kind recipe: one row per ingredient with its amount, how many servings it makes, and total_weight_g if the recipe gives the cooked weight.")
        lines.append("- **\(AIPackageKind.meal.fileValue)** – foods I eat together again and again, e.g. my breakfast. Write it in part 2 with kind meal: one row per part with its usual amount. \(app) logs these amounts every time and I change them there when I need to, so use my usual amounts from the note or the photo.")
        lines.append("")
        lines.append("Several rows can be one thing: the front and the back of the same pack, or a photo of my breakfast and a note with its amounts – combine them. If a kind doesn't fit what you see, follow the photo and the note and say so in notes. Leave out a photo you can't read; never guess label values.")
        lines.append("")
        return lines
    }

    /// Reusing Nina's names. `planning`: diary rows use them too.
    static func namesSection(_ app: String, planning: Bool) -> [String] {
        var lines: [String] = []
        lines.append("## Use the names \(app) already has – no duplicates")
        lines.append("")
        lines.append(planning
            ? "- Before you write a food in part 1, look for it in my-foods.csv and built-in-foods.csv (name, name_de and aliases). If it is there, don't write it again: use its name in part 2 and part 3."
            : "- Before you write a food in part 1, look for it in my-foods.csv and built-in-foods.csv (name, name_de and aliases). If it is there, don't write it again: use its name in part 2.")
        lines.append("- Each ingredient in part 2 must be exactly a name from the name column of built-in-foods.csv or my-foods.csv, or a food you write in part 1 – letter for letter, commas included. Only an ingredient that is in none of them and not worth a food of its own (a spice paste, a sauce) gets its own name – with its values filled in (see part 2).")
        lines.append("- Write one of my foods (my-foods.csv) again only when a photo or my note gives new values for it: copy its row, keep its id, name and brand, and change only what is new. \(app) then updates it instead of adding a second one.")
        lines.append("- A meal or recipe from meals-and-recipes.csv: write it only when my notes change it – with exactly the same recipe name and all of its rows, the unchanged ones copied as they are (the rows you write replace the old ones).")
        lines.append("- My notes may use German or Austrian words (Topfen, Paradeiser, Semmel, Erdäpfel, Schlagobers …): built-in-foods.csv has the German names and aliases to match them. A new food gets its English name in name and the German one in name_de.")
        lines.append("- Never invent a brand, a barcode or label values. Leave a cell empty when you don't know it.")
        lines.append("")
        return lines
    }

    /// Parts 1 and 2: foods, then meals & recipes, with their columns and rules.
    static func partsSection(foods: AIImportPrompt, recipes: AIImportPrompt, app: String) -> [String] {
        var lines: [String] = []
        lines.append("## Part 1 – foods (one row per food)")
        lines.append("")
        lines.append("Header line, exactly:")
        lines.append("")
        lines.append("    " + foods.header)
        lines.append("")
        lines.append(contentsOf: table(foods.columns))
        lines.append("")
        lines.append("Rules:")
        lines.append(contentsOf: foods.rules.map { "- " + $0 })
        lines.append("- For a food photo without a label, typical values from such a table are fine – start its notes with \"estimated\".")
        lines.append("")
        lines.append("## Part 2 – meals & recipes (one row per ingredient)")
        lines.append("")
        lines.append("Header line, exactly:")
        lines.append("")
        lines.append("    " + recipes.header)
        lines.append("")
        lines.append(contentsOf: table(recipes.columns))
        lines.append("")
        lines.append("Rules (these come first):")
        lines.append("- Rows of one meal or recipe share its name in the recipe column and stay together.")
        lines.append("- ingredient: exactly a name from built-in-foods.csv, my-foods.csv or part 1 (see above); any other name only with its values filled in.")
        lines.append("- grams on every row: the weight in g of that ingredient; for a drink the ml, with unit ml. For a count (1 banana, 2 eggs) write amount 1 or 2, unit piece and the total weight in grams – built-in-foods.csv has typical portion weights.")
        lines.append("- Leave kcal to salt empty for every ingredient that is one of those foods: \(app) takes the values from there, for exactly that amount. Fill them only for an ingredient that is in none of them, as totals for that amount (not per 100 g).")
        lines.append("- servings and total_weight_g only for kind recipe. notes only on the first row of a meal or recipe.")
        lines.append("")
        lines.append("Also:")
        lines.append(contentsOf: recipes.rules.map { "- " + $0 })
        lines.append("")
        return lines
    }

    /// The example answer of parts 1 and 2.
    static func exampleSection(planning: Bool) -> [String] {
        var lines: [String] = []
        lines.append(planning ? "## Example of parts 1 and 2" : "## Example")
        lines.append("")
        lines.append("Say items.csv has photos/01.jpg (package label), photos/02.jpg (food: a bakery roll), a note without a photo (usual meal: my breakfast), photos/03.jpg (recipe) and photos/04.jpg (usual meal: my afternoon snack). The answer:")
        lines.append("")
        lines.append("```csv")
        lines.append(exampleAnswer.trimmingCharacters(in: .newlines))
        lines.append("```")
        lines.append("")
        return lines
    }

    /// The check list. `planning`: also the diary rows'.
    static func checkSection(planning: Bool) -> [String] {
        var lines: [String] = []
        lines.append("## Check before you answer")
        lines.append("")
        lines.append("1. Every ingredient in part 2 with empty values is a name from built-in-foods.csv, my-foods.csv or part 1, letter for letter; any other ingredient has its kcal, protein, carbs and fat filled in.")
        lines.append("2. Every food in part 1 has kcal, protein, carbs and fat per 100 g (or 100 ml).")
        lines.append("3. Estimated values say \"estimated\" in notes, and every doubt is in notes too.")
        lines.append("4. Nothing from built-in-foods.csv or my-foods.csv is written again in part 1 without new values.")
        if planning {
            lines.append("5. Part 3 has rows only for the days of my request and only what is missing: nothing from days/diary.csv again, no skipped meal filled.")
            lines.append("6. Every diary row with empty values names a food from built-in-foods.csv, my-foods.csv, part 1 or a recipe of mine, letter for letter, and has grams; each day comes close to its kcal and protein left.")
            lines.append("7. Diary rows for what I haven't eaten yet say planned.")
        }
        lines.append("")
        return lines
    }

    /// The exact output, last. `planning`: three parts.
    static func answerSection(planning: Bool) -> [String] {
        var lines: [String] = []
        lines.append("## Your answer: one file, \(answerFileName)")
        lines.append("")
        lines.append("- One CSV file named `\(answerFileName)` for me to download. If you can't make files, answer with its whole text in ONE ```csv code block and nothing else.")
        if planning {
            lines.append("- Part 1 (foods) first, then exactly one empty line, then part 2 (meals & recipes), then exactly one empty line, then part 3 (diary rows). Each part starts with its header line exactly as above. Leave out a part, with its header, when there is nothing for it.")
        } else {
            lines.append("- Part 1 (foods) first, then exactly one empty line, then part 2 (meals & recipes). Each part starts with its header line exactly as above. Leave out a part, with its header, when there is nothing for it.")
        }
        lines.append("- No titles, comments or other lines in the file.")
        lines.append("- Comma separated, UTF-8. Put a value in \"double quotes\" when it contains a comma, a quote or a line break (\"Skyr, plain\"). Decimal point, not comma (4.5). No units in number cells.")
        return lines
    }

    /// The README's example: two foods, then two meals and a recipe, as Nina's import reads them.
    public static var exampleAnswer: String {
        CSV.write([FoodCSV.header] + exampleFoods) + "\n" + CSV.write([RecipeCSV.header] + exampleRecipes)
    }

    /// Made-up foods: a label (values per 100 g) and an estimated bakery roll.
    static let exampleFoods: [[String]] = [
        ["", "Protein pudding chocolate", "Protein-Pudding Schoko", "Muster", "dairy", "", "g", "74", "10", "5.6", "1.3", "0.6",
         "4.2", "0.8", "0.2", "cup=200", "", "", "photo 01"],
        ["", "Pumpkin seed roll", "Kürbiskernweckerl", "", "bread", "", "g", "300", "11", "42", "9", "6", "2", "1.2", "1.3",
         "piece=80", "", "", "estimated – photo 02, no label"],
    ]

    /// Made-up meals and a recipe: built-in foods and a part 1 food by name with empty values,
    /// one ingredient Nina doesn't have with its totals.
    static let exampleRecipes: [[String]] = [
        exampleRow("Weekday breakfast", "meal", "Rolled oats", "50", "g", "50", notes: "from my note"),
        exampleRow("Weekday breakfast", "meal", "Skyr, plain", "150", "g", "150"),
        exampleRow("Weekday breakfast", "meal", "Banana", "1", "piece", "120"),
        exampleRow("Weekday breakfast", "meal", "Chia seeds", "10", "g", "10"),
        exampleRow("Weekday breakfast", "meal", "Walnuts", "15", "g", "15"),
        exampleRow("Weekday breakfast", "meal", "Cinnamon", "1", "g", "1"),
        exampleRow("Lentil curry", "recipe", "Red lentils, dry", "250", "g", "250", servings: "4", weight: "1400",
                   notes: "photo 03 – simmer 20 minutes"),
        exampleRow("Lentil curry", "recipe", "Onion, raw", "1", "piece", "110", servings: "4", weight: "1400"),
        exampleRow("Lentil curry", "recipe", "Coconut milk", "400", "ml", "400", servings: "4", weight: "1400"),
        exampleRow("Lentil curry", "recipe", "Olive oil", "1", "tbsp", "14", servings: "4", weight: "1400"),
        exampleRow("Lentil curry", "recipe", "Curry paste", "30", "g", "30", servings: "4", weight: "1400",
                   values: ["45", "0.8", "3.5", "3", "1", "1.5", "0.3", "2.1"]),
        exampleRow("Afternoon snack", "meal", "Protein pudding chocolate", "1", "cup", "200", notes: "photo 04"),
        exampleRow("Afternoon snack", "meal", "Apple", "1", "piece", "180"),
    ]

    /// A meals & recipes row: recipe, kind, servings, total_weight_g, ingredient, amount, unit,
    /// grams, the eight nutrient cells (empty: Nina looks the food up), notes.
    static func exampleRow(_ recipe: String, _ kind: String, _ ingredient: String, _ amount: String, _ unit: String,
                           _ grams: String, servings: String = "", weight: String = "", values: [String] = [],
                           notes: String = "") -> [String] {
        let nutrients = values.count == 8 ? values : Array(repeating: "", count: 8)
        return [recipe, kind, servings, weight, ingredient, amount, unit, grams] + nutrients + [notes]
    }

    /// "| column | meaning | required |" with a row per column.
    static func table(_ columns: [AIImportPrompt.Column]) -> [String] {
        var lines = ["| column | meaning | required |", "|---|---|---|"]
        for column in columns {
            lines.append("| \(column.name) | \(column.meaning) | \(column.required ? "yes" : "no") |")
        }
        return lines
    }

    /// "23 foods", "1 food", "1,079 basic foods".
    static func count(_ value: Int, _ singular: String, plural: String? = nil) -> String {
        let digits = Array(String(max(0, value)))
        var number = ""
        for (index, digit) in digits.enumerated() {
            if index > 0, (digits.count - index) % 3 == 0 { number.append(",") }
            number.append(digit)
        }
        return value == 1 ? "1 \(singular)" : "\(number) \(plural ?? singular + "s")"
    }
}
