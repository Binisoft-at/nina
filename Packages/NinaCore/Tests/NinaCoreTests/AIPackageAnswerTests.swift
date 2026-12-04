import Testing
import Foundation
import BinisoftKitCore
@testable import NinaCore

/// A sample package and the CSV a good AI answers to it, written by hand and read with the real
/// import parsers: the answer's parts are found however the AI wraps them (a file with Windows
/// line ends, a code block, no empty line between the parts), every food and every meal and recipe
/// row comes in as intended, and every ingredient without values finds the food it names. All
/// foods, brands and numbers are made up.
@Suite struct AIPackageAnswerTests {
    static let utc = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    static let created = Date(timeIntervalSince1970: 1_894_004_130)

    // MARK: What Nina already has

    static let yogurtID = UUID(uuidString: "6F1C2B0E-6A43-4C55-9D2B-1B6E7A3C9F01")!
    static let breadID = UUID(uuidString: "0B7D4E21-93F5-4A0C-8E3B-5C2D1F6A7B02")!

    static let myYogurt = FoodDraft(name: "Protein yogurt vanilla", nameDE: "Protein-Joghurt Vanille", brand: "Muster", category: .dairy,
                                    nutrients: NutrientValues([.energy: 72, .protein: 10, .carbs: 6.4, .fat: 0.5, .sugar: 6, .saturatedFat: 0.3]),
                                    servings: [Serving(en: "cup", amount: 200)])
    static let myBread = FoodDraft(name: "Spelt bread", nameDE: "Dinkelbrot", category: .bread,
                                   nutrients: NutrientValues([.energy: 240, .protein: 9, .carbs: 44, .fat: 2.2, .fiber: 6]),
                                   servings: [Serving(en: "slice", amount: 40)])
    static let usualLunch = RecipeDraft(name: "Usual lunch", kind: .meal, items: [
        RecipeItemDraft(name: "Spelt bread", quantity: 2, unitLabel: "slice", amount: 80,
                        nutrients: NutrientValues([.energy: 192, .protein: 7.2, .carbs: 35.2, .fat: 1.76, .fiber: 4.8])),
        RecipeItemDraft(name: "Tomato", quantity: 1, unitLabel: "piece", amount: 120,
                        nutrients: NutrientValues([.energy: 21.6, .protein: 1.06, .carbs: 4.67, .fat: 0.24])),
    ])

    static var myFoodsCSV: String {
        FoodCSV.export([(ImportColumns.idKey(yogurtID), myYogurt), (ImportColumns.idKey(breadID), myBread)])
    }

    static var mealsCSV: String { RecipeCSV.exportWithAllNutrients([usualLunch]) }

    // MARK: The package

    static let items: [AIPackageItem] = [
        AIPackageItem(kind: .label, note: "Protein yoghurt, I eat one cup most days", added: created, hasPhoto: true, bytes: 380_000),
        AIPackageItem(kind: .label, note: "Back of the same cup", added: created.addingTimeInterval(20), hasPhoto: true, bytes: 360_000),
        AIPackageItem(kind: .food, note: "Bakery roll from the corner shop, about 80 g", added: created.addingTimeInterval(60), hasPhoto: true, bytes: 420_000),
        AIPackageItem(kind: .meal, note: "Every weekday: 50 g oats, 150 g of the protein yoghurt (natural), 1 banana, 10 g chia seeds, 15 g almonds, cinnamon",
                      added: created.addingTimeInterval(120), hasPhoto: false),
        AIPackageItem(kind: .recipe, note: "Makes 4 portions, about 1.6 kg", added: created.addingTimeInterval(180), hasPhoto: true, bytes: 510_000),
        AIPackageItem(kind: .meal, note: "Afternoon snack: one Topfengolatsche and a cappuccino", added: created.addingTimeInterval(240), hasPhoto: true,
                      bytes: 300_000),
        AIPackageItem(kind: .food, note: "My vanilla protein yoghurt has a new recipe: 68 kcal, 5.2 g carbs, 4.9 g sugar per 100 g",
                      added: created.addingTimeInterval(300), hasPhoto: false),
        AIPackageItem(kind: .meal, note: "Usual lunch: the tomato is bigger now, about 150 g", added: created.addingTimeInterval(360), hasPhoto: false),
    ]

    @Test func theSamplePackage() throws {
        let inventory = AIPackage.Inventory(myFoods: Self.myFoodsCSV, mealsAndRecipes: Self.mealsCSV,
                                            builtInFoods: AIPackage.catalogCSV(FoodCatalog.bundled.foods),
                                            settings: "setting,value\nmeals,Breakfast 07:00;Lunch 12:30;Snack 16:00;Dinner 19:00\n")
        let entries = AIPackage.entries(items: Self.items, inventory: inventory, appName: "Nina", created: Self.created, timeZone: Self.utc)
        #expect(entries.filter { $0.path.hasPrefix("photos/") }.map(\.path) == ["photos/01.jpg", "photos/02.jpg", "photos/03.jpg", "photos/04.jpg",
                                                                                "photos/05.jpg"])
        guard case .text(let itemsCSV) = try #require(entries.first { $0.path == AIPackage.itemsPath }).content else { return }
        let rows = CSV.parse(itemsCSV)
        #expect(rows.count == Self.items.count + 1)
        #expect(rows[4] == ["", "usual meal", Self.items[3].note, "2030-01-07 08:17"])
        #expect(rows[5][0] == "photos/04.jpg")
        guard case .text(let readme) = try #require(entries.first).content else { return }
        #expect(readme.contains("Package made 2030-01-07: 5 photos and 3 notes."))
        #expect(readme.contains("the 2 foods I already have"))
        #expect(readme.contains("my 1 saved meal or recipe"))
        // The inventory is the exports, so ids and names are the ones the import matches.
        guard case .text(let myFoods) = try #require(entries.first { $0.path == AIPackage.myFoodsPath }).content else { return }
        #expect(myFoods.contains(Self.yogurtID.uuidString))
    }

    // MARK: The answer

    static var answer: String {
        let lunchBread = CSV.parse(mealsCSV)[1].map { CSV.escape($0) }.joined(separator: ",") // copied unchanged from the inventory
        return """
        id,name,name_de,brand,category,tags,unit,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,portions,barcode,favorite,notes
        ,Protein yogurt natural,Protein-Joghurt Natur,Muster,dairy,,g,61,10,4.1,0.4,0,4.1,0.3,0.1,cup=200,9001234567897,yes,photos 01 and 02 (front and back of the cup)
        \(yogurtID.uuidString),Protein yogurt vanilla,Protein-Joghurt Vanille,Muster,dairy,,g,68,10,5.2,0.5,,4.9,0.3,,cup=200,,,new values from note 07
        ,Pumpkin seed roll,Kürbiskernweckerl,,bread,,g,300,11,42,9,6,2,1.2,1.3,piece=80,,,"estimated – photo 03, no label"

        recipe,kind,servings,total_weight_g,ingredient,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,notes
        Weekday breakfast,meal,,,Rolled oats,50,g,50,,,,,,,,,note 04
        Weekday breakfast,meal,,,Protein yogurt natural,150,g,150,,,,,,,,,
        Weekday breakfast,meal,,,Banana,1,piece,120,,,,,,,,,
        Weekday breakfast,meal,,,Chia seeds,10,g,10,,,,,,,,,
        Weekday breakfast,meal,,,Almonds,15,g,15,,,,,,,,,
        Weekday breakfast,meal,,,Cinnamon,1,g,1,,,,,,,,,
        Lentil soup with ginger,recipe,4,1600,"Red lentils, dry",250,g,250,,,,,,,,,photo 04 – cookbook page
        Lentil soup with ginger,recipe,4,1600,"Onion, raw",1,piece,110,,,,,,,,,
        Lentil soup with ginger,recipe,4,1600,"Carrot, raw",2,piece,120,,,,,,,,,
        Lentil soup with ginger,recipe,4,1600,"Ginger, fresh",10,g,10,,,,,,,,,
        Lentil soup with ginger,recipe,4,1600,Vegetable broth,1000,ml,1000,,,,,,,,,
        Lentil soup with ginger,recipe,4,1600,Olive oil,1,tbsp,14,,,,,,,,,
        Lentil soup with ginger,recipe,4,1600,Curry paste,20,g,20,30,0.5,2.3,2,0.7,1,0.2,1.4,
        Afternoon snack,meal,,,Cheese Danish,1,piece,90,,,,,,,,,photo 05 and its note
        Afternoon snack,meal,,,Cappuccino,1,cup,160,,,,,,,,,
        \(lunchBread)
        Usual lunch,meal,,,Tomato,1,piece,150,,,,,,,,,

        """
    }

    /// The stored foods by every key the app matches them with (ImportPreview.keys).
    static var existingFoods: [String: FoodDraft] {
        var keys: [String: FoodDraft] = [:]
        for (id, draft) in [(yogurtID, myYogurt), (breadID, myBread)] {
            keys[ImportColumns.idKey(id)] = draft
            keys[ImportPlan<FoodDraft>.contentKey([draft.name, draft.brand])] = draft
        }
        return keys
    }

    static var existingRecipes: [String: RecipeDraft] {
        [RecipeCSV.key(forName: usualLunch.name): usualLunch]
    }

    /// The same answer as a file from another system, pasted from a chat, or without the empty line.
    static var variants: [(name: String, text: String)] {
        let plain = answer
        let noBlank = plain.replacingOccurrences(of: "\n\nrecipe,kind", with: "\nrecipe,kind")
        let foodsPart = plain.components(separatedBy: "\n\n").first ?? ""
        let recipesPart = plain.components(separatedBy: "\n\n").dropFirst().joined(separator: "\n\n")
        return [
            ("file", plain),
            ("file with a byte order mark", "\u{FEFF}" + plain),
            ("Windows line ends", plain.replacingOccurrences(of: "\n", with: "\r\n")),
            ("old Mac line ends", plain.replacingOccurrences(of: "\n", with: "\r")),
            ("no empty line between the parts", noBlank),
            ("no empty line, Windows line ends", noBlank.replacingOccurrences(of: "\n", with: "\r\n")),
            ("one code block", "Here is your file nina-import.csv:\n\n```csv\n\(plain)```\n\nTell me if anything is off."),
            ("two code blocks", "```csv\n\(foodsPart)\n```\n\n```csv\n\(recipesPart)```\n"),
            ("one code block without the empty line", "```csv\n\(noBlank)```"),
        ]
    }

    @Test func everyWayTheAnswerArrivesIsSplitTheSame() throws {
        let reference = ImportBundle.split(Self.answer)
        #expect(reference.parts.map(\.kind) == [.foods, .recipes])
        #expect(reference.unrecognised.isEmpty)
        let foodRows = FoodCSV.parse(reference.parts[0].text).rows.count
        let recipeRows = RecipeCSV.parse(reference.parts[1].text).rows.map(\.draft.items.count)
        #expect(foodRows == 3)
        #expect(recipeRows == [6, 7, 2, 2])
        for variant in Self.variants {
            let split = ImportBundle.split(variant.text)
            #expect(split.parts.map(\.kind) == [.foods, .recipes], "\(variant.name)")
            guard split.parts.count == 2 else { continue }
            #expect(FoodCSV.parse(split.parts[0].text).rows.count == foodRows, "\(variant.name)")
            #expect(RecipeCSV.parse(split.parts[1].text).rows.map(\.draft.items.count) == recipeRows, "\(variant.name)")
            #expect(FoodCSV.parse(split.parts[0].text).skipped.isEmpty, "\(variant.name)")
            #expect(RecipeCSV.parse(split.parts[1].text).skipped.isEmpty, "\(variant.name)")
        }
    }

    @Test func theFoodsComeInAsIntended() throws {
        let parts = ImportBundle.parts(Self.answer)
        let plan = FoodCSV.plan(try #require(parts.first { $0.kind == .foods }).text, existing: Self.existingFoods)
        #expect(plan.skipped.isEmpty, "\(plan.skipped)")
        #expect(plan.creates == 2)
        #expect(plan.updates == 1)
        let natural = try #require(plan.entries.first { $0.record.name == "Protein yogurt natural" })
        #expect(natural.action == .create)
        #expect(natural.record.brand == "Muster")
        #expect(natural.record.nameDE == "Protein-Joghurt Natur")
        #expect(natural.record.nutrients[.energy] == 61)
        #expect(natural.record.barcode == "9001234567897")
        #expect(natural.record.servings == [Serving(en: "cup", amount: 200)])
        #expect(natural.record.isFavorite)
        // My own food keeps its id, name and brand: an update of only what the note changed.
        let vanilla = try #require(plan.entries.first { $0.key == ImportColumns.idKey(Self.yogurtID) })
        #expect(vanilla.action == .update)
        #expect(vanilla.record.name == Self.myYogurt.name)
        #expect(vanilla.record.nutrients[.energy] == 68)
        #expect(vanilla.record.nutrients[.carbs] == 5.2)
        #expect(vanilla.record.nutrients[.sugar] == 4.9)
        #expect(vanilla.record.nutrients[.saturatedFat] == 0.3)
        let roll = try #require(plan.entries.first { $0.record.name == "Pumpkin seed roll" })
        #expect(roll.record.category == .bread)
        #expect(roll.record.notes.hasPrefix("estimated"))
        #expect(roll.record.brand.isEmpty)
    }

    @Test func theMealsAndTheRecipeComeInAsIntended() throws {
        let parts = ImportBundle.parts(Self.answer)
        let text = try #require(parts.first { $0.kind == .recipes }).text
        let plan = RecipeCSV.planImport(text, existing: Self.existingRecipes)
        #expect(plan.skipped.isEmpty, "\(plan.skipped)")
        #expect(plan.creates == 3)
        #expect(plan.updates == 1)
        let breakfast = try #require(plan.entries.first { $0.record.name == "Weekday breakfast" }).record
        #expect(breakfast.kind == .meal)
        #expect(breakfast.items.map(\.name) == ["Rolled oats", "Protein yogurt natural", "Banana", "Chia seeds", "Almonds", "Cinnamon"])
        // The usual amounts, in grams, become the meal's defaults.
        #expect(breakfast.items.map(\.amount) == [50, 150, 120, 10, 15, 1])
        let allLookedUp = breakfast.items.allSatisfy { $0.needsLookup }
        #expect(allLookedUp)
        #expect(breakfast.items[2].quantity == 1)
        #expect(breakfast.items[2].unitLabel == "piece")
        #expect(breakfast.notes == "note 04")
        let soup = try #require(plan.entries.first { $0.record.name == "Lentil soup with ginger" }).record
        #expect(soup.kind == .recipe)
        #expect(soup.servings == 4)
        #expect(soup.totalWeight == 1600)
        #expect(soup.items.count == 7)
        let broth = try #require(soup.items.first { $0.name == "Vegetable broth" })
        #expect(broth.unit == .milliliter)
        #expect(broth.amount == 1000)
        // The one ingredient Nina doesn't have keeps the AI's totals.
        let paste = try #require(soup.items.first { $0.name == "Curry paste" })
        #expect(!paste.needsLookup)
        #expect(paste.nutrients[.energy] == 30)
        #expect(abs((paste.nutrients.salt ?? 0) - 1.4) < 0.01, "salt is stored as sodium")
        #expect(soup.items.filter(\.needsLookup).count == 6)
        // The changed usual meal: the copied row stays the stored one, the changed one is looked up again.
        let lunch = try #require(plan.entries.first { $0.record.name == "Usual lunch" })
        #expect(lunch.action == .update)
        #expect(lunch.record.items[0] == Self.usualLunch.items[0])
        #expect(lunch.record.items[1].amount == 150)
        #expect(lunch.record.items[1].needsLookup)
        #expect(RecipeCSV.keptIngredientIndices(of: lunch.record, in: Self.usualLunch) == [0, nil])
    }

    /// Every ingredient without values must find the food it names – in the built-in foods, my
    /// foods or the foods of the same answer – as the import looks it up (the library's best
    /// match), in English and in German.
    @Test func everyIngredientFindsItsFood() throws {
        let parts = ImportBundle.parts(Self.answer)
        let foods = FoodCSV.parse(try #require(parts.first { $0.kind == .foods }).text).rows.map(\.draft)
        let recipes = RecipeCSV.parse(try #require(parts.first { $0.kind == .recipes }).text).rows.map(\.draft)
        var records = FoodCatalog.bundled.foods
        for (index, draft) in ([Self.myYogurt, Self.myBread] + foods).enumerated() {
            records.append(FoodRecord(ref: FoodRef("own:\(index)"), name: draft.name, nameDE: draft.nameDE, brand: draft.brand,
                                      category: draft.category, unit: draft.unit, nutrients: draft.nutrients, servings: draft.servings))
        }
        let names = recipes.flatMap(\.items).filter(\.needsLookup).map(\.name)
        #expect(names.count == 6 + 6 + 2 + 1)
        for language in [FoodLanguage.english, .german] {
            let index = FoodSearchIndex(records, language: language)
            for name in names {
                let found = index.search(name, limit: 1).first
                #expect(found?.name == name, "\(name) → \(found?.name ?? "nothing") (\(language))")
            }
        }
    }

    /// The README's own example is an answer Nina reads without a skipped row, and its
    /// ingredients are built-in foods or foods of the example.
    @Test func theReadmeExampleImports() throws {
        let split = ImportBundle.split(AIPackage.exampleAnswer)
        #expect(split.parts.map(\.kind) == [.foods, .recipes])
        let foods = FoodCSV.parse(split.parts[0].text)
        #expect(foods.skipped.isEmpty, "\(foods.skipped)")
        #expect(foods.rows.map(\.draft.name) == ["Protein pudding chocolate", "Pumpkin seed roll"])
        let recipes = RecipeCSV.parse(split.parts[1].text)
        #expect(recipes.skipped.isEmpty, "\(recipes.skipped)")
        #expect(recipes.rows.map(\.draft.name) == ["Weekday breakfast", "Lentil curry", "Afternoon snack"])
        #expect(recipes.rows.map(\.draft.kind) == [.meal, .recipe, .meal])
        let catalogNames = Set(FoodCatalog.bundled.foods.map(\.name))
        let ownNames = Set(foods.rows.map(\.draft.name))
        for item in recipes.rows.flatMap(\.draft.items) {
            if item.needsLookup {
                #expect(catalogNames.contains(item.name) || ownNames.contains(item.name), "\(item.name)")
            } else {
                #expect(!catalogNames.contains(item.name), "\(item.name) has values but Nina knows it")
            }
            #expect(item.amount > 0, "\(item.name) has grams")
        }
        // Each example food's kcal fits its macros (the prompt's own check).
        for row in foods.rows {
            let values = row.draft.nutrients
            let macros = 4 * (values[.protein] ?? 0) + 4 * (values[.carbs] ?? 0) + 9 * (values[.fat] ?? 0)
            #expect(abs(macros - (values[.energy] ?? 0)) < 10, "\(row.draft.name)")
        }
        // The README shows it in one code block.
        let readme = AIPackage.readme(AIPackage.ReadmeInfo(appName: "Nina", created: Self.created, timeZone: Self.utc, photos: 3,
                                                          notes: 2, myFoods: 0, mealsAndRecipes: 0, builtInFoods: 1079))
        #expect(readme.contains("```csv\n" + AIPackage.exampleAnswer.trimmingCharacters(in: .newlines) + "\n```"))
    }

    /// With German food names, the whole English name still finds its food first – not a food
    /// whose alias only has the word in it ("Cinnamon" was "Cinnamon cereal squares").
    @Test func anEnglishNameFindsItsFoodInGerman() {
        let index = FoodSearchIndex(FoodCatalog.bundled.foods, language: .german)
        #expect(index.search("Cinnamon", limit: 1).first?.nameDE == "Zimt")
        #expect(index.search("Rolled oats", limit: 1).first?.nameDE == "Haferflocken")
        // Typing the German name works as before.
        #expect(index.search("Zimt", limit: 1).first?.name == "Cinnamon")
    }

    // MARK: The splitter on its own

    @Test func aHeaderOfAnotherFormatStartsAPartWithoutAnEmptyLine() {
        let text = "name,kcal,protein,carbs,fat\nSkyr,63,11,4,0.2\nrecipe,kind,ingredient,amount,unit,grams\nBreakfast,meal,Skyr,150,g,150\n"
        #expect(ImportBundle.parts(text).map(\.kind) == [.foods, .recipes])
        // A food named like a column, or a row that only shares a word or two, stays a row.
        let rows = "name,kcal,protein,carbs,fat,notes\nRecipe,100,1,1,1,ingredient\nMeal,120,2,2,2,g\n"
        #expect(ImportBundle.parts(rows).map(\.kind) == [.foods])
        #expect(FoodCSV.parse(ImportBundle.parts(rows)[0].text).rows.count == 2)
        // The same header twice is one part (the second is skipped as a row without kcal).
        let twice = "name,kcal,protein,carbs,fat\nSkyr,63,11,4,0.2\nname,kcal,protein,carbs,fat\nQuark,70,12,4,0.3\n"
        #expect(ImportBundle.parts(twice).map(\.kind) == [.foods])
        #expect(ImportBundle.strongHeader("setting,value") == .settings)
        #expect(ImportBundle.strongHeader("goal,lose") == nil)
        #expect(ImportBundle.strongHeader(RecipeCSV.header.joined(separator: ",")) == .recipes)
        #expect(ImportBundle.strongHeader(FoodCSV.header.joined(separator: ";")) == .foods)
        // A meal's row whose words are column names (food, meal, date, grams) has numbers.
        #expect(ImportBundle.strongHeader("Item,meal,,,Date,1,g,30,,,,,,,,,") == nil)
    }

    /// The splitter's new rules (CR LF, a header without an empty line) never cut an export of
    /// one format in two – also with names that read like a column ("Date", "Recipe", "Item",
    /// "Day"), with Windows line ends, a byte order mark or in a code block.
    @Test func singleFormatFilesStayOnePart() throws {
        let day = try #require(DayKey("2030-01-07"))
        let names = ["Date", "Recipe", "Item", "Name", "Food", "Day", "Product", "Title", "Key", "Ingredient"]
        let values = NutrientValues([.energy: 100, .protein: 5, .carbs: 10, .fat: 2])
        let foods = FoodCSV.export(names.map { name in
            (ImportColumns.idKey(UUID()), FoodDraft(name: name, nameDE: "Meal", brand: "Food", category: .other, nutrients: values,
                                                    servings: [Serving(en: "slice", amount: 30)]))
        })
        let recipes = RecipeCSV.exportWithAllNutrients(names.map { name in
            RecipeDraft(name: name, kind: name.count % 2 == 0 ? .meal : .recipe, items: [
                RecipeItemDraft(name: "Date", quantity: 1, unitLabel: "g", amount: 30, nutrients: values),
                RecipeItemDraft(name: "Name", quantity: 2, unitLabel: "ml", amount: 200, unit: .milliliter, nutrients: values),
            ])
        })
        let diary = DiaryCSV.export(names.map { name in
            (ImportColumns.idKey(UUID()), DiaryDraft(day: day, minutes: 480, meal: "Recipe", name: name, quantity: 1, unitLabel: "g",
                                                     amount: 100, unit: .gram, nutrients: values))
        })
        let body = BodyHistoryCSV.export((0..<10).map { BodyHistoryRecord.weight(day: day.adding(days: -$0), minutes: 420, kilograms: 80, note: "Date") })
        let settings = SettingsCSV.export(SettingsState(), today: day)
        let files: [(kind: ImportKind, text: String, rows: (String) -> Int)] = [
            (.foods, foods, { FoodCSV.parse($0).rows.count }),
            (.recipes, recipes, { RecipeCSV.parse($0).rows.count }),
            (.diary, diary, { DiaryCSV.parse($0).rows.count }),
            (.measurements, body, { BodyHistoryCSV.parse($0, today: day).records.count }),
            (.settings, settings, { SettingsCSV.parse($0).skipped.isEmpty ? 1 : 0 }),
        ]
        for file in files {
            let expected = file.rows(file.text)
            #expect(expected > 0, "\(file.kind)")
            for (variant, text) in [("plain", file.text), ("CR LF", file.text.replacingOccurrences(of: "\n", with: "\r\n")),
                                    ("byte order mark", "\u{FEFF}" + file.text), ("in a code block", "```csv\n" + file.text + "```\n")] {
                let split = ImportBundle.split(text)
                #expect(split.parts.map(\.kind) == [file.kind], "\(file.kind), \(variant)")
                #expect(split.unrecognised.isEmpty, "\(file.kind), \(variant)")
                #expect(split.parts.first.map { file.rows($0.text) } == expected, "\(file.kind), \(variant)")
            }
        }
    }
}
