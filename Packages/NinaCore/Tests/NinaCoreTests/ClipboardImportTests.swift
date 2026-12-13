import Foundation
import Testing
@testable import NinaCore

/// Nina offers an import on its own only for text that is clearly one of its files. Made-up data.
@Suite("Clipboard import")
struct ClipboardImportTests {
    static let day = DayKey("2030-01-07") ?? DayKey.today()
    static let values = NutrientValues([.energy: 120, .protein: 6, .carbs: 14, .fat: 3])

    static var foods: String {
        FoodCSV.export(["Oat bar", "Plain yogurt", "Rye bread"].map { name in
            (ImportColumns.idKey(UUID()), FoodDraft(name: name, nameDE: name, category: .other, nutrients: values,
                                                    servings: [Serving(en: "piece", amount: 40)]))
        })
    }

    static var recipes: String {
        RecipeCSV.exportWithAllNutrients([RecipeDraft(name: "Breakfast bowl", kind: .meal, items: [
            RecipeItemDraft(name: "Plain yogurt", quantity: 1, unitLabel: "g", amount: 150, nutrients: values),
            RecipeItemDraft(name: "Oat bar", quantity: 1, unitLabel: "piece", amount: 40, nutrients: values),
        ])])
    }

    static var diary: String {
        DiaryCSV.export((0..<4).map { index in
            (ImportColumns.idKey(UUID()), DiaryDraft(day: day.adding(days: -index), minutes: 480, meal: "Breakfast", name: "Oat bar",
                                                     quantity: 1, unitLabel: "piece", amount: 40, unit: .gram, nutrients: values))
        })
    }

    static var body: String {
        BodyHistoryCSV.export((0..<5).map { BodyHistoryRecord.weight(day: day.adding(days: -$0), minutes: 420, kilograms: 72.5, note: "") })
    }

    static var settings: String { SettingsCSV.export(SettingsState(), today: day) }

    @Test func everyExportIsFound() throws {
        for (kind, text) in [(ImportKind.foods, Self.foods), (.recipes, Self.recipes), (.diary, Self.diary), (.measurements, Self.body),
                             (.settings, Self.settings)] {
            let found = try #require(ClipboardImport.find(text), "\(kind)")
            #expect(found.kinds == [kind])
            #expect(found.rows >= 1)
            // As an AI hands it over: in a code block with a line before and after, CR LF, a byte order mark.
            for variant in ["Here is your file:\n\n```csv\n" + text + "```\n\nImport it in Nina.",
                            text.replacingOccurrences(of: "\n", with: "\r\n"), "\u{FEFF}" + text] {
                #expect(ClipboardImport.find(variant)?.kinds == [kind], "\(kind)")
            }
        }
        #expect(ClipboardImport.find(Self.foods)?.rows == 3)
        #expect(ClipboardImport.find(Self.diary)?.rows == 4)
    }

    @Test func anAnswerWithSeveralFilesIsFound() {
        let answer = "```csv\n" + Self.foods + "```\n\n```csv\n" + Self.recipes + "```\n\n```csv\n" + Self.body + "```\n"
        #expect(ClipboardImport.find(answer)?.kinds == [.foods, .recipes, .measurements])
    }

    @Test func otherTextIsNotOffered() {
        let texts = [
            "",
            "Shopping: eggs, milk, bread",
            "https://example.com/recipes?id=1,2,3",
            "Meeting moved to 3 pm, room 2.",
            // A CSV of another kind.
            "city,country,population\nGraz,Austria,290000\nLinz,Austria,210000\n",
            // A loose header with too few of Nina's columns.
            "name,kcal\nApple,52\n",
            // Only the header, no rows.
            FoodCSV.header.joined(separator: ",") + "\n",
        ]
        for text in texts {
            #expect(ClipboardImport.find(text) == nil, "\(text.prefix(30))")
        }
    }

    @Test func ninasPromptsAreNotOffered() {
        // Nina's own prompts quote headers and example rows – they are mostly words.
        #expect(ClipboardImport.find(SetupPrompt.text(appName: "Nina")) == nil)
        #expect(ClipboardImport.find(FoodCSV.prompt(appName: "Nina").text) == nil)
        #expect(ClipboardImport.find(SettingsCSV.prompt(appName: "Nina")) == nil)
        #expect(ClipboardImport.find(BodyHistoryCSV.prompt(appName: "Nina").text) == nil)
        // A long message around a short file isn't one either.
        let story = (0..<30).map { "Line \($0) of a long message about the week, with a comma." }.joined(separator: "\n")
        #expect(ClipboardImport.find(story + "\n\n" + Self.foods) == nil)
    }

    @Test func fingerprintIsStableAndShort() {
        let text = Self.foods
        #expect(ClipboardImport.fingerprint(text) == ClipboardImport.fingerprint(String(text)))
        #expect(ClipboardImport.fingerprint(text) != ClipboardImport.fingerprint(text + " "))
        #expect(ClipboardImport.fingerprint("abc") == "e71fa2190541574b-3")
        #expect(!ClipboardImport.fingerprint(text).contains("Oat"))
    }
}
