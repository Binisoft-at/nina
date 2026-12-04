import Foundation
import Testing
@testable import NinaCore

// Round 5 – quick add and search pick the right food and amount. Every sentence the review tried
// (English and German/Austrian) plus everyday phrases, each with the food it must log and how much,
// the generic words people search for, and the rules behind them: a saved meal is never taken for
// one of its foods, grams of a per-serving recipe aren't servings, the unit settles close calls
// (a glass of milk is milk), "1/4 Wein" is a Viertel, "1 Pizza" is the pizza, and no guess logs
// more than 2,500 kcal (about a whole day) from one line. Foods come from the bundled catalog;
// the two saved meals and the recipe are made up.

/// The foods the tests search: the catalog, two saved meals (whose foods' names are `parts`, as
/// `Recipe.record` makes them) and a curry recipe counted in servings (4 servings, no weight).
enum QuickAddFixture {
    static func meal(_ name: String, parts: [String], kcal: Double, favorite: Bool = false) -> FoodRecord {
        FoodRecord(ref: .recipe(UUID()), recordID: UUID(), name: name, category: .dishes, unit: .serving,
                   nutrients: NutrientValues([.energy: kcal, .protein: 20, .carbs: 50, .fat: 15]),
                   isFavorite: favorite, source: .recipe, parts: parts)
    }

    static let records: [FoodRecord] = {
        var records = FoodCatalog.bundled.foods
        records.append(meal("Usual breakfast", parts: ["Oats", "Milk 1.5%", "Greek yogurt", "Banana"], kcal: 456))
        records.append(meal("Frühstück", parts: ["Ei", "Semmel", "Butter"], kcal: 600))
        records.append(RecipeMath.record(ref: .recipe(UUID()), recordID: UUID(), name: "Linsencurry",
                                         totals: NutrientValues([.energy: 2400, .protein: 160, .carbs: 200, .fat: 90]),
                                         servings: 4, weight: 0))
        return records
    }()

    static let english = FoodSearchIndex(records, language: .english)
    static let german = FoodSearchIndex(records, language: .german)

    static func index(_ language: FoodLanguage) -> FoodSearchIndex {
        language == .english ? english : german
    }

    /// A catalog id ("usda:01211") or the name of an own meal or recipe.
    static func isFood(_ food: FoodRecord, _ name: String) -> Bool {
        food.ref.rawValue == name || food.name == name
    }
}

/// What one part of a line must log.
enum QuickExpect: Sendable, CustomStringConvertible {
    /// This food, this amount in its base unit (g, ml or servings).
    case food(String, Double)
    /// This food and amount, marked as a guess (the preview asks for the amount).
    case guess(String, Double)
    case notFound
    /// A calorie-only entry.
    case kcal(Double)

    var description: String {
        switch self {
        case .food(let name, let amount): "\(name) \(amount)"
        case .guess(let name, let amount): "\(name) \(amount) (guess)"
        case .notFound: "not found"
        case .kcal(let value): "\(value) kcal"
        }
    }
}

/// One sentence and what each of its parts logs.
struct QuickLine: Sendable, CustomTestStringConvertible {
    let language: FoodLanguage
    let text: String
    let expected: [QuickExpect]

    init(_ language: FoodLanguage, _ text: String, _ expected: QuickExpect...) {
        self.language = language
        self.text = text
        self.expected = expected
    }

    var testDescription: String { "\(language.rawValue): \(text)" }
}

@Suite("Quick add regression")
struct QuickAddRegressionTests {
    typealias Line = QuickLine

    /// The amount matches when it is within 1 % (or half a gram).
    static func close(_ actual: Double, _ expected: Double) -> Bool {
        abs(actual - expected) <= max(0.5, expected * 0.01)
    }

    /// The review's sentences (English with the saved meal "Usual breakfast", German/Austrian with
    /// "Frühstück" and the curry), then everyday phrases. Before round 5 these logged, among
    /// others: "60 g oats" 27,360 kcal (60 × the meal), "300 g Linsencurry" 180,000 kcal,
    /// "250 ml milk" 1,338 kcal of milk chocolate, "1/4 Wein" 31 ml of alcohol-free wine,
    /// "1 Pizza Margherita" one slice.
    static let lines: [Line] = [
        Line(.english, "oats", .food("usda:20038", 10)),
        Line(.english, "60 g oats", .food("usda:20038", 60)),
        Line(.english, "rolled oats", .food("usda:20038", 10)),
        Line(.english, "milk", .food("usda:01211", 250)),
        Line(.english, "250 ml milk", .food("usda:01211", 250)),
        Line(.english, "150 g greek yogurt", .food("usda:01293", 150)),
        Line(.english, "300 g chili", .food("usda:16059", 300)),
        Line(.english, "1 chili", .food("usda:16059", 250)),
        Line(.english, "a bowl of chili", .food("usda:16059", 250)),
        Line(.english, "1 slice of pizza", .food("usda:21299", 105)),
        Line(.english, "half a pizza", .food("usda:21299", 300)),
        Line(.english, "200 grams of rice", .food("usda:20444", 200)),
        Line(.english, "1 cup of rice", .food("usda:20444", 240)),
        Line(.english, "2 cups coffee", .food("usda:14209", 300)),
        Line(.english, "3 eggs 2 toast", .food("usda:01123", 150), .food("usda:18069", 50)),
        Line(.english, "a banana", .food("usda:09040", 118)),
        Line(.english, "an apple", .food("usda:09003", 182)),
        Line(.english, "two eggs", .food("usda:01123", 100)),
        Line(.english, "1 large egg", .food("usda:01123", 50)),
        Line(.english, "3 medium eggs", .food("usda:01123", 150)),
        Line(.english, "2 big apples", .food("usda:09003", 446)),
        Line(.english, "coffee with milk", .food("usda:14209", 150), .food("usda:01211", 250)),
        Line(.english, "toast with butter and jam", .food("usda:18069", 25), .food("usda:01145", 14), .food("usda:19297", 7)),
        Line(.english, "2 slices of bread with butter", .food("usda:18060", 90), .food("usda:01145", 14)),
        Line(.english, "1 tbsp olive oil", .food("usda:04053", 14)),
        Line(.english, "a handful of almonds", .food("usda:12061", 25)),
        Line(.english, "1.5 cups of milk", .food("usda:01211", 225)),
        Line(.english, "8 oz steak", .food("usda:23611", 226.8)),
        Line(.english, "1 can of coke", .food("usda:14148", 330)),
        Line(.english, "a glass of wine", .food("usda:14106", 125)),
        Line(.english, "1 beer", .food("usda:14003", 500)),
        Line(.english, "2 beers", .food("usda:14003", 1000)),
        Line(.english, "pizza 800 kcal", .kcal(800)),
        Line(.english, "snack 350 kcal", .kcal(350)),
        Line(.english, "350 kcal", .kcal(350)),
        Line(.english, "1 apple, 1 banana", .food("usda:09003", 182), .food("usda:09040", 118)),
        Line(.english, "100 g chicken, 200 g rice and salad", .food("usda:05062", 100), .food("usda:20444", 200), .food("usda:11250", 250)),
        Line(.german, "Kaffee mit Milch", .food("nina:milchkaffee", 300)),
        Line(.german, "1/2 Avocado", .food("usda:09037", 75)),
        Line(.german, "ein Viertel Wein", .food("usda:14106", 250)),
        Line(.german, "1/4 Wein", .food("usda:14106", 250)),
        Line(.german, "200ml Cola", .food("usda:14148", 200)),
        Line(.german, "3 EL Olivenöl", .food("usda:04053", 42)),
        Line(.german, "2 TL Zucker", .food("usda:19335", 8.4)),
        Line(.german, "1 Becher Joghurt", .food("usda:01116", 180)),
        Line(.german, "2,5 dag Butter", .food("usda:01145", 25)),
        Line(.german, "100g Topfen", .food("nina:topfen-20", 100)),
        Line(.german, "eine Handvoll Nüsse", .food("usda:12155", 25)),
        Line(.german, "2 Stück Pizza", .food("usda:21299", 210)),
        Line(.german, "ein Achtel Rotwein", .food("usda:14096", 125)),
        Line(.german, "1 Krügerl Bier", .food("usda:14003", 500)),
        Line(.german, "1 Seidl Bier", .food("usda:14003", 300)),
        Line(.german, "Wurstsemmel", .notFound),
        Line(.german, "1 Leberkässemmel", .food("nina:leberkaessemmel", 167)),
        Line(.german, "Käsekrainer", .food("usda:07016", 110)),
        Line(.german, "Schnitzel mit Pommes", .food("nina:schnitzel-schwein", 150), .food("usda:21138", 80)),
        Line(.german, "Wiener Schnitzel mit Erdäpfelsalat", .food("nina:wiener-schnitzel-kalb", 150), .food("nina:erdaepfelsalat", 150)),
        Line(.german, "Spaghetti Bolognese 400 g", .food("usda:36630", 400)),
        Line(.german, "Müsli mit Milch", .food("usda:43218", 50), .food("usda:01211", 250)),
        Line(.german, "1 kleiner Apfel", .food("usda:09003", 149)),
        Line(.german, "200 g Hühnerbrust", .food("usda:05062", 200)),
        Line(.german, "Hendlbrust 200g", .food("usda:05062", 200)),
        Line(.german, "Erdäpfel 300g", .food("usda:11352", 300)),
        Line(.german, "Paradeiser 2", .food("usda:11529", 246)),
        Line(.german, "Semmel x2", .food("usda:18353", 114)),
        Line(.german, "2x Semmel", .food("usda:18353", 114)),
        Line(.german, "1½ Semmel", .food("usda:18353", 85.5)),
        Line(.german, "1 1/2 Semmeln", .food("usda:18353", 85.5)),
        Line(.german, "½ l Milch", .food("usda:01211", 500)),
        Line(.german, "1/2 l Milch", .food("usda:01211", 500)),
        Line(.german, "0,33 l Cola", .food("usda:14148", 330)),
        Line(.german, "1 Dose Cola", .food("usda:14148", 330)),
        Line(.german, "1 Flasche Wasser", .food("usda:14411", 500)),
        Line(.german, "1 Glas Orangensaft", .food("usda:09209", 250)),
        Line(.german, "1 Glas Wein", .food("usda:14106", 125)),
        Line(.german, "1 G'spritzter", .food("nina:spritzer", 250)),
        Line(.german, "1 Spritzer", .food("nina:spritzer", 250)),
        Line(.german, "1 Melange", .food("nina:cappuccino", 160)),
        Line(.german, "1 Verlängerter", .food("usda:14209", 150)),
        Line(.german, "2 Kaffee", .food("usda:14209", 300)),
        Line(.german, "1 Espresso", .food("usda:14210", 30)),
        Line(.german, "1 Cappuccino", .food("nina:cappuccino", 160)),
        Line(.german, "2 Eier und ein Toast", .food("usda:01123", 100), .food("usda:18069", 25)),
        Line(.german, "2 Eier und 1 Semmel mit Butter", .food("usda:01123", 100), .food("usda:18353", 57), .food("usda:01145", 14)),
        Line(.german, "Haferflocken 60g, Milch 200ml", .food("usda:20038", 60), .food("usda:01211", 200)),
        Line(.german, "60g Haferflocken mit 200 ml Milch", .food("usda:20038", 60), .food("usda:01211", 200)),
        Line(.german, "1 Banane, 1 Apfel", .food("usda:09040", 118), .food("usda:09003", 182)),
        Line(.german, "eine halbe Semmel", .food("usda:18353", 28.5)),
        Line(.german, "ein halbes Hendl", .food("usda:05009", 300)),
        Line(.german, "1 Joghurt", .food("usda:01116", 180)),
        Line(.german, "Joghurt", .food("usda:01116", 180)),
        Line(.german, "Milch", .food("usda:01211", 250)),
        Line(.german, "Brot", .food("usda:18060", 45)),
        Line(.german, "2 Scheiben Brot", .food("usda:18060", 90)),
        Line(.german, "1 Scheibe Schwarzbrot", .food("nina:schwarzbrot", 45)),
        Line(.german, "1 Stk Kuchen", .food("usda:18120", 60)),
        Line(.german, "Topfengolatsche", .food("usda:18245", 90)),
        Line(.german, "Apfelstrudel", .food("usda:18354", 150)),
        Line(.german, "Sachertorte", .food("nina:sachertorte", 85)),
        Line(.german, "1 Stück Sachertorte", .food("nina:sachertorte", 85)),
        Line(.german, "1 Kugel Eis", .food("usda:19095", 50)),
        Line(.german, "2 Kugeln Eis", .food("usda:19095", 100)),
        Line(.german, "Gulasch", .food("nina:rindsgulasch", 300)),
        Line(.german, "1 Portion Gulasch", .food("nina:rindsgulasch", 300)),
        Line(.german, "Kaiserschmarrn", .food("nina:kaiserschmarrn", 300)),
        Line(.german, "1 Bier", .food("usda:14003", 500)),
        Line(.german, "1 Radler", .food("nina:radler", 500)),
        Line(.german, "1 Cola Zero", .food("usda:14416", 250)),
        Line(.german, "Mineralwasser", .food("usda:14121", 250)),
        Line(.german, "1 Liter Wasser", .food("usda:14411", 1000)),
        Line(.german, "Fleischlaberl", .food("nina:fleischlaberl", 85)),
        Line(.german, "2 Frankfurter", .food("usda:07939", 90)),
        Line(.german, "Leberkäse 150 g", .food("nina:leberkaese", 150)),
        Line(.german, "Extrawurst 10 dag", .food("nina:extrawurst", 100)),
        Line(.german, "1 Butterbrot", .notFound),
        Line(.german, "Butterbrot", .notFound),
        Line(.german, "300 g Linsencurry", .guess("Linsencurry", 1)),
        Line(.german, "1 Linsencurry", .food("Linsencurry", 1)),
        Line(.german, "1/8 Rotwein", .food("usda:14096", 125)),
        Line(.german, "1/4 Weißwein", .food("usda:14106", 250)),
        Line(.german, "1/2 Bier", .food("usda:14003", 250)),
        Line(.german, "1/4 l Wein", .food("usda:14106", 250)),
        Line(.german, "1 Pizza Margherita", .food("usda:21299", 600)),
        Line(.german, "2 Pizza Salami", .food("usda:21302", 1260)),
        Line(.german, "eine halbe Pizza Margherita", .food("usda:21299", 300)),
        Line(.german, "1 Tiefkühlpizza", .food("usda:21224", 330)),
        Line(.german, "1 Pizza", .food("usda:21299", 600)),
        Line(.german, "Wiener Schnitzel", .food("nina:wiener-schnitzel-kalb", 150)),
        Line(.german, "1 Schnitzel", .food("nina:schnitzel-schwein", 150)),
        Line(.german, "1 Gulaschsuppe", .food("nina:gulaschsuppe", 150)),
        Line(.german, "2 Spiegeleier", .food("usda:01128", 92)),
        Line(.german, "3 Scheiben Toast", .food("usda:18069", 75)),
        Line(.german, "1 Becher Skyr", .food("nina:skyr", 150)),
        Line(.german, "1 großer Apfel", .food("usda:09003", 223)),
        Line(.german, "2 große Eier", .food("usda:01123", 100)),
        Line(.german, "1 Hand voll Nüsse", .food("usda:12155", 25)),
        Line(.german, "250g Magertopfen", .food("nina:topfen-mager", 250)),
        Line(.german, "1 EL Honig", .food("usda:19296", 21)),
        Line(.german, "1 TL Butter", .food("usda:01145", 5)),
        Line(.german, "ein Glas Milch", .food("usda:01211", 250)),
        Line(.german, "1 Tasse Kaffee mit Milch", .food("nina:milchkaffee", 200)),
        Line(.german, "200ml Hafermilch", .food("nina:haferdrink", 200)),
        Line(.german, "1,5 Semmeln", .food("usda:18353", 85.5)),
        Line(.german, "1.5 Semmeln", .food("usda:18353", 85.5)),
        Line(.german, "1/2 Semmel", .food("usda:18353", 28.5)),
        Line(.german, "2 Stk. Semmeln", .food("usda:18353", 114)),
        Line(.german, "2 Stk Semmel", .food("usda:18353", 114)),
        Line(.german, "Banane 120g", .food("usda:09040", 120)),
        Line(.german, "120g Banane", .food("usda:09040", 120)),
        Line(.english, "1 margherita pizza", .food("usda:21299", 600)),
        Line(.english, "1 pizza margherita", .food("usda:21299", 600)),
        Line(.english, "half a pizza margherita", .food("usda:21299", 300)),
        Line(.english, "2 slices pizza margherita", .food("usda:21299", 210)),
        Line(.english, "2 eggs, scrambled", .food("usda:01123", 100), .food("usda:01132", 60)),
        Line(.english, "1 tbsp peanut butter", .food("usda:16098", 16)),
        Line(.english, "a cup of milk", .food("usda:01211", 150)),
        Line(.english, "a glass of milk", .food("usda:01211", 250)),
        Line(.english, "1 bowl of oatmeal", .food("usda:20038", 50)),
        Line(.english, "1 scoop whey", .food("usda:14066", 30)),
        Line(.english, "1 scoop of whey protein", .food("usda:14066", 30)),
        Line(.english, "30 g whey", .food("usda:14066", 30)),
        Line(.english, "1 protein bar", .food("usda:25067", 50)),
        Line(.english, "1 bagel with cream cheese", .food("usda:18001", 100), .food("usda:01017", 15)),
        Line(.german, "Ei", .food("usda:01123", 50)),
        Line(.german, "Eier", .food("usda:01123", 50)),
        Line(.german, "60 g Haferflocken", .food("usda:20038", 60)),
        Line(.english, "2 eggs and a toast", .food("usda:01123", 100), .food("usda:18069", 25)),
        Line(.english, "a bowl of muesli with milk", .food("usda:43218", 50), .food("usda:01211", 250)),
        Line(.english, "a slice of cheese", .food("usda:01018", 20)),
        Line(.english, "2 slices of whole wheat bread", .food("usda:18075", 60)),
        Line(.english, "a glass of orange juice", .food("usda:09209", 250)),
        Line(.english, "a glass of red wine", .food("usda:14096", 125)),
        Line(.english, "200 g chicken breast", .food("usda:05062", 200)),
        Line(.english, "100 g rice", .food("usda:20444", 100)),
        Line(.english, "a banana and an apple", .food("usda:09040", 118), .food("usda:09003", 182)),
        Line(.english, "2 cups of tea", .food("usda:14355", 400)),
        Line(.english, "a can of coke", .food("usda:14148", 330)),
        Line(.english, "half an avocado", .food("usda:09037", 75)),
        Line(.english, "200 g pasta", .food("usda:20420", 200)),
        Line(.english, "2 scoops of ice cream", .food("usda:19095", 100)),
        Line(.english, "a beer", .food("usda:14003", 500)),
        Line(.english, "30 g oats with 200 ml milk", .food("usda:20038", 30), .food("usda:01211", 200)),
        Line(.english, "1 pizza", .food("usda:21299", 600)),
        Line(.english, "a slice of pizza", .food("usda:21299", 105)),
        Line(.english, "250 ml oat milk", .food("nina:haferdrink", 250)),
        Line(.english, "a cup of yogurt", .food("usda:01116", 180)),
        Line(.german, "250 ml Milch", .food("usda:01211", 250)),
        Line(.german, "ein Glas Wein", .food("usda:14106", 125)),
        Line(.german, "ein Achtel Weiß", .food("usda:14106", 125)),
        Line(.german, "ein Viertel Rot", .food("usda:14096", 250)),
        Line(.german, "1/8 Weiß", .food("usda:14106", 125)),
        Line(.german, "ein Krügerl", .food("usda:14003", 500)),
        Line(.german, "eine Halbe", .food("usda:14003", 500)),
        Line(.german, "0,5 Bier", .food("usda:14003", 500)),
        Line(.german, "0,33 Cola", .food("usda:14148", 330)),
        Line(.german, "eine Leberkässemmel", .food("nina:leberkaessemmel", 167)),
        Line(.german, "ein Paar Frankfurter", .food("usda:07939", 90)),
        Line(.german, "ein Stück Apfelstrudel", .food("usda:18354", 150)),
        Line(.german, "eine Portion Pommes", .food("usda:21138", 80)),
        Line(.german, "2 Palatschinken", .food("nina:palatschinken", 110)),
        Line(.german, "ein Schnitzel mit Erdäpfelsalat", .food("nina:schnitzel-schwein", 150), .food("nina:erdaepfelsalat", 150)),
        Line(.german, "200 g Topfen", .food("nina:topfen-20", 200)),
        Line(.german, "3 Scheiben Vollkornbrot", .food("nina:roggenvollkornbrot", 150)),
        Line(.german, "ein Häferl Kaffee", .food("usda:14209", 250)),
        Line(.german, "eine Handvoll Mandeln", .food("usda:12061", 25)),
        Line(.german, "ein Glas Most", .food("usda:14250", 250)),
        Line(.german, "ein Stamperl Schnaps", .food("usda:14037", 20)),
        Line(.german, "300 g Gulasch", .food("nina:rindsgulasch", 300)),
        Line(.german, "ein Glas Saft", .food("usda:09016", 250)),
        Line(.english, "Cinnamon", .food("usda:02010", 2.6)),
        Line(.german, "Cinnamon", .food("usda:02010", 2.6)),
        Line(.english, "Zimt", .food("usda:02010", 2.6)),
        Line(.english, "a mug of milk", .food("usda:01211", 250)),
        Line(.german, "ein Paar Würstel", .food("usda:07939", 90)),
        Line(.english, "300 g Linsencurry", .guess("Linsencurry", 1)),
        Line(.german, "250 ml Linsencurry", .guess("Linsencurry", 1)),
        Line(.german, "300 Linsencurry", .guess("Linsencurry", 1)),
        Line(.german, "12 Linsencurry", .guess("Linsencurry", 1)),
        Line(.english, "Nüsse 600", .guess("usda:12155", 25)),
        Line(.english, "1 bottle of olive oil", .guess("usda:04053", 14)),
        Line(.german, "Viertel", .food("usda:14106", 250)),
        Line(.german, "0,5 Milch", .food("usda:01211", 500)),
        Line(.german, "½ Spritzer", .food("nina:spritzer", 125)),
    ]

    @Test(arguments: QuickAddRegressionTests.lines)
    func lineLogsTheRightFoodAndAmount(_ line: Line) {
        let found = QuickAddFixture.index(line.language).quickChoices(for: line.text)
        #expect(found.count == line.expected.count, "\(line.text): \(found.count) parts")
        for (part, expected) in zip(found, line.expected) {
            let what = "\(line.text) – \(part.item.original)"
            switch expected {
            case .kcal(let value):
                #expect(part.item.isEnergyOnly && part.item.kilocalories == value, "\(what)")
            case .notFound:
                #expect(part.choice.food == nil, "\(what): \(part.choice.food?.name ?? "")")
            case .food(let name, let amount), .guess(let name, let amount):
                var isGuess = false
                if case .guess = expected { isGuess = true }
                guard let food = part.choice.food, let logged = part.choice.amount else {
                    Issue.record("\(what): nothing found")
                    continue
                }
                #expect(QuickAddFixture.isFood(food, name), "\(what): \(food.ref) \(food.name)")
                #expect(Self.close(logged.amount, amount), "\(what): \(logged.amount) instead of \(amount)")
                #expect(logged.isGuess == isGuess, "\(what): guess \(logged.isGuess)")
            }
        }
    }

    /// The first result for the words people search for, in English and German. Before round 5:
    /// milk → Milk chocolate, rice → Rice cakes, cheese → Cheese puffs, tea → Tea biscuits,
    /// Wein → Wein, alkoholfrei, Saft → Thunfisch im eigenen Saft, Obst → Apfelessig.
    static let words: [(FoodLanguage, String, String?)] = [
        (.english, "milk", "usda:01211"),
        (.english, "rice", "usda:20444"),
        (.english, "wine", "usda:14106"),
        (.english, "oats", "usda:20038"),
        (.english, "chicken", "usda:05062"),
        (.english, "bread", "usda:18060"),
        (.english, "cheese", "usda:01018"),
        (.english, "yogurt", "usda:01116"),
        (.english, "potatoes", "usda:11352"),
        (.english, "potato", "usda:11352"),
        (.english, "pasta", "usda:20420"),
        (.english, "apple", "usda:09003"),
        (.english, "coffee", "usda:14209"),
        (.english, "tea", "usda:14355"),
        (.english, "beer", "usda:14003"),
        (.english, "juice", "usda:09209"),
        (.english, "orange juice", "usda:09209"),
        (.english, "salmon", "usda:15236"),
        (.english, "beef", "usda:23093"),
        (.english, "pork", "usda:10080"),
        (.english, "ham", "usda:07028"),
        (.english, "butter", "usda:01145"),
        (.english, "sugar", "usda:19335"),
        (.english, "water", "usda:14411"),
        (.english, "salad", "usda:11250"),
        (.english, "soup", "usda:06451"),
        (.english, "pizza", "usda:21299"),
        (.english, "burger", "usda:21108"),
        (.english, "fries", "usda:21138"),
        (.english, "chocolate", "usda:19120"),
        (.english, "nuts", "usda:12635"),
        (.english, "cereal", "usda:08001"),
        (.english, "granola", "usda:08054"),
        (.english, "muesli", "usda:43218"),
        (.english, "tuna", "usda:15127"),
        (.english, "tofu", "usda:16426"),
        (.english, "steak", "usda:23611"),
        (.english, "sausage", "usda:07059"),
        (.english, "bacon", "usda:10123"),
        (.english, "honey", "usda:19296"),
        (.english, "jam", "usda:19297"),
        (.english, "peanut butter", "usda:16098"),
        (.english, "avocado", "usda:09037"),
        (.english, "cream", "usda:01053"),
        (.english, "ice cream", "usda:19095"),
        (.english, "cake", "usda:18120"),
        (.english, "cookie", "usda:18155"),
        (.english, "sandwich", "usda:21126"),
        (.english, "noodles", "usda:20410"),
        (.english, "spaghetti", "usda:20420"),
        (.english, "quark", "nina:topfen-mager"),
        (.english, "cottage cheese", "usda:01012"),
        (.english, "protein shake", nil),
        (.english, "whey", "usda:14066"),
        (.english, "oatmeal", "usda:20038"),
        (.english, "porridge", "usda:08121"),
        (.english, "toast", "usda:18069"),
        (.english, "bagel", "usda:18001"),
        (.english, "croissant", "usda:18239"),
        (.english, "pretzel", "nina:laugenbrezel"),
        (.english, "hummus", "usda:16158"),
        (.english, "lentils", "usda:16069"),
        (.english, "beans", "usda:11052"),
        (.english, "corn", "usda:11168"),
        (.english, "peas", "usda:11313"),
        (.english, "carrot", "usda:11124"),
        (.english, "broccoli", "usda:11090"),
        (.english, "spinach", "usda:11457"),
        (.english, "tomato", "usda:11529"),
        (.english, "cucumber", "usda:11205"),
        (.english, "onion", "usda:11282"),
        (.english, "garlic", "usda:11215"),
        (.english, "mushrooms", "usda:11260"),
        (.english, "strawberries", "usda:09316"),
        (.english, "blueberries", "usda:09050"),
        (.english, "grapes", "usda:09132"),
        (.english, "orange", "usda:09200"),
        (.english, "pear", "usda:09252"),
        (.english, "kiwi", "usda:09148"),
        (.english, "mango", "usda:09176"),
        (.english, "pineapple", "usda:09266"),
        (.english, "melon", "usda:09184"),
        (.english, "watermelon", "usda:09326"),
        (.german, "Milch", "usda:01211"),
        (.german, "Reis", "usda:20444"),
        (.german, "Wein", "usda:14106"),
        (.german, "Hafer", "usda:20038"),
        (.german, "Huhn", "usda:05006"),
        (.german, "Hendl", "usda:05009"),
        (.german, "Brot", "usda:18060"),
        (.german, "Käse", "usda:01018"),
        (.german, "Joghurt", "usda:01116"),
        (.german, "Kartoffeln", "usda:11352"),
        (.german, "Erdäpfel", "usda:11352"),
        (.german, "Nudeln", "usda:20421"),
        (.german, "Apfel", "usda:09003"),
        (.german, "Kaffee", "usda:14209"),
        (.german, "Tee", "usda:14381"),
        (.german, "Bier", "usda:14003"),
        (.german, "Saft", "usda:09016"),
        (.german, "Orangensaft", "usda:09209"),
        (.german, "Lachs", "usda:15236"),
        (.german, "Rindfleisch", "usda:23093"),
        (.german, "Schwein", "nina:schnitzel-schwein"),
        (.german, "Schinken", "usda:07028"),
        (.german, "Butter", "usda:01145"),
        (.german, "Zucker", "usda:19335"),
        (.german, "Wasser", "usda:14411"),
        (.german, "Salat", "usda:11250"),
        (.german, "Suppe", "usda:27002"),
        (.german, "Pizza", "usda:21299"),
        (.german, "Pommes", "usda:21138"),
        (.german, "Schokolade", "usda:19120"),
        (.german, "Nüsse", "usda:12155"),
        (.german, "Müsli", "usda:43218"),
        (.german, "Granola", "usda:08054"),
        (.german, "Thunfisch", "usda:15127"),
        (.german, "Tofu", "usda:16426"),
        (.german, "Wurst", "usda:07059"),
        (.german, "Speck", "nina:tiroler-speck"),
        (.german, "Honig", "usda:19296"),
        (.german, "Marmelade", "usda:19297"),
        (.german, "Erdnussbutter", "usda:16098"),
        (.german, "Avocado", "usda:09037"),
        (.german, "Obers", "usda:01053"),
        (.german, "Schlagobers", "usda:01052"),
        (.german, "Sahne", "usda:01053"),
        (.german, "Eis", "usda:19095"),
        (.german, "Kuchen", "usda:18120"),
        (.german, "Keks", "usda:28351"),
        (.german, "Nudeln", "usda:20421"),
        (.german, "Topfen", "nina:topfen-20"),
        (.german, "Hüttenkäse", "usda:01012"),
        (.german, "Proteinshake", nil),
        (.german, "Porridge", "usda:08121"),
        (.german, "Toast", "usda:18069"),
        (.german, "Kipferl", "usda:18239"),
        (.german, "Brezel", "nina:laugenbrezel"),
        (.german, "Hummus", "usda:16158"),
        (.german, "Linsen", "usda:16070"),
        (.german, "Bohnen", "usda:11052"),
        (.german, "Mais", "usda:11168"),
        (.german, "Erbsen", "usda:11313"),
        (.german, "Karotte", "usda:11124"),
        (.german, "Brokkoli", "usda:11090"),
        (.german, "Spinat", "usda:11457"),
        (.german, "Paradeiser", "usda:11529"),
        (.german, "Gurke", "usda:11205"),
        (.german, "Zwiebel", "usda:11282"),
        (.german, "Knoblauch", "usda:11215"),
        (.german, "Champignons", "usda:11260"),
        (.german, "Erdbeeren", "usda:09316"),
        (.german, "Heidelbeeren", "usda:09050"),
        (.german, "Trauben", "usda:09132"),
        (.german, "Orange", "usda:09200"),
        (.german, "Birne", "usda:09252"),
        (.german, "Kiwi", "usda:09148"),
        (.german, "Mango", "usda:09176"),
        (.german, "Ananas", "usda:09266"),
        (.german, "Melone", "usda:09181"),
        (.german, "Wassermelone", "usda:09326"),
        (.german, "Most", "usda:14250"),
        (.german, "Sturm", nil),
        (.german, "Almdudler", "nina:kraeuterlimonade"),
        (.german, "Eistee", "usda:14199"),
        (.german, "Kakao", "usda:01103"),
        (.german, "Semmel", "usda:18353"),
        (.german, "Weckerl", "usda:18353"),
        (.german, "Gebäck", "usda:18246"),
        (.german, "Leberkäse", "nina:leberkaese"),
        (.german, "Würstel", "usda:07939"),
        (.german, "Gemüse", "usda:11584"),
        (.german, "Obst", "usda:09003"),
        (.german, "Fisch", "usda:15127"),
        (.german, "Fleisch", "usda:13350"),
        (.german, "Ei", "usda:01123"),
        (.german, "Eier", "usda:01123"),
        (.german, "Haferflocken", "usda:20038"),
        (.german, "Skyr", "nina:skyr"),
        (.german, "Kefir", "usda:01289"),
        (.german, "Buttermilch", "usda:01088"),
        (.german, "Rahm", "nina:sauerrahm-15"),
        (.german, "Sauerrahm", "nina:sauerrahm-15"),
        (.german, "Mozzarella", "usda:01026"),
        (.german, "Gouda", "usda:01022"),
        (.german, "Emmentaler", "usda:01040"),
        (.german, "Parmesan", "usda:01033"),
        (.german, "Frischkäse", "usda:01017"),
        (.german, "Philadelphia", "usda:01017"),
    ]

    @Test func everydayWordsFindThePlainFood() {
        for (language, word, expected) in Self.words {
            let first = QuickAddFixture.index(language).search(word).first
            #expect(first?.ref.rawValue == expected, "\(language.rawValue) \(word): \(first?.name ?? "nothing")")
        }
    }
}

@Suite("Quick add rules")
struct QuickAddRuleTests {
    let catalog = FoodCatalog.bundled

    func first(_ text: String, _ index: FoodSearchIndex) -> (item: QuickItem, choice: QuickChoice)? {
        index.quickChoices(for: text).first
    }

    // MARK: DIARY-01 – a saved meal's foods

    @Test func aMealIsNeverTakenForOneOfItsFoods() throws {
        // Even a favourite meal logged every day loses "oats" to the oats in quick add …
        let meal = QuickAddFixture.meal("Usual breakfast", parts: ["Oats", "Greek yogurt", "Banana"], kcal: 456, favorite: true)
        let index = FoodSearchIndex(catalog.foods + [meal], language: .english)
        let usage = [meal.ref: FoodUsage(count: 200, lastUsed: Date(), lastAmount: 1)]
        for text in ["oats", "60 g oats", "150 g greek yogurt", "a banana"] {
            let line = try #require(index.quickChoices(for: text, usage: usage).first)
            #expect(line.choice.food?.ref != meal.ref, "\(text)")
            #expect(line.choice.alternatives.allSatisfy { $0.ref != meal.ref }, "\(text)")
            #expect((line.choice.food.map { $0.nutrients(forAmount: line.choice.amount?.amount ?? 0).energy } ?? 0) < 500, "\(text)")
        }
        // … and in "the food this name means" (import rows, recipe ingredients).
        #expect(index.search("oats", usage: usage, matchingParts: false).allSatisfy { $0.ref != meal.ref })
        // Search still finds the meal by its foods, below the foods themselves.
        let results = index.search("oats").map(\.ref)
        let mealPlace = try #require(results.firstIndex(of: meal.ref))
        #expect(results.first == FoodRef("usda:20038"))
        #expect(mealPlace > 0)
        // Its own name still finds it, in quick add too.
        #expect(index.quickChoices(for: "Usual breakfast").first?.choice.food?.ref == meal.ref)
    }

    @Test func aMealsFoodsAreNotItsAliases() {
        let meal = QuickAddFixture.meal("Frühstück", parts: ["Ei", "Semmel"], kcal: 600)
        let index = FoodSearchIndex(catalog.foods + [meal], language: .german)
        #expect(index.search("Ei").first?.ref == FoodRef("usda:01123"))
        #expect(index.search("Semmel").first?.ref == FoodRef("usda:18353"))
        #expect(index.search("Frühstück").first?.ref == meal.ref)
    }

    // MARK: DIARY-02 – grams of a recipe counted in servings

    @Test func gramsOfAPerServingRecipeAreOneServingAndAGuess() throws {
        let curry = RecipeMath.record(ref: .recipe(UUID()), recordID: UUID(), name: "Linsencurry",
                                      totals: NutrientValues([.energy: 2400, .protein: 160, .carbs: 200, .fat: 90]),
                                      servings: 4, weight: 0)
        #expect(curry.unit == .serving)
        for text in ["300 g Linsencurry", "0,3 kg Linsencurry", "250 ml Linsencurry", "0,5 l Linsencurry", "10 dag Linsencurry"] {
            let amount = QuickParser.amount(for: try #require(QuickParser.parse(text).first), food: curry)
            #expect(amount.amount == 1, "\(text)")
            #expect(amount.isGuess, "\(text)")
        }
        // Counts are servings, as before.
        let one = QuickParser.amount(for: try #require(QuickParser.parse("1 Linsencurry").first), food: curry)
        #expect(one.amount == 1 && !one.isGuess)
        let two = QuickParser.amount(for: try #require(QuickParser.parse("2 Linsencurry").first), food: curry)
        #expect(two.amount == 2 && !two.isGuess)
        // A recipe with a weight takes grams.
        let weighed = RecipeMath.record(ref: .recipe(UUID()), recordID: UUID(), name: "Linsencurry",
                                        totals: NutrientValues([.energy: 2400, .protein: 160, .carbs: 200, .fat: 90]),
                                        servings: 4, weight: 1600)
        let grams = QuickParser.amount(for: try #require(QuickParser.parse("300 g Linsencurry").first), food: weighed)
        #expect(grams.amount == 300 && !grams.isGuess)
    }

    // MARK: DIARY-03 and DIARY-06 – the plain food first

    @Test func aWordThatOnlyStartsALongerNameIsAModifier() {
        // No aliases involved: the plain food beats the products named after it.
        let records = [
            FoodRecord(ref: FoodRef("t:choc"), name: "Milk chocolate", nutrients: NutrientValues([.energy: 535, .protein: 8, .carbs: 59, .fat: 30])),
            FoodRecord(ref: FoodRef("t:milk"), name: "Milk, whole", unit: .milliliter, nutrients: NutrientValues([.energy: 63, .protein: 3.3, .carbs: 4.8, .fat: 3.5])),
            FoodRecord(ref: FoodRef("t:dish"), name: "Chicken with vegetables", nutrients: NutrientValues([.energy: 95, .protein: 9, .carbs: 5, .fat: 4])),
            FoodRecord(ref: FoodRef("t:chicken"), name: "Chicken, raw", nutrients: NutrientValues([.energy: 120, .protein: 22, .carbs: 0, .fat: 3])),
        ]
        let index = FoodSearchIndex(records, language: .english)
        #expect(index.search("milk").first?.ref == FoodRef("t:milk"))
        #expect(index.search("chicken").first?.ref == FoodRef("t:chicken"))
        // The whole name still finds the product, and an unfinished word still prefers what starts with it.
        #expect(index.search("milk chocolate").first?.ref == FoodRef("t:choc"))
        #expect(index.search("milk choc").first?.ref == FoodRef("t:choc"))
        #expect(index.search("chick").first?.ref == FoodRef("t:dish"))
    }

    @Test func aVariantComesFirstOnlyWhenAskedFor() {
        let german = QuickAddFixture.german
        #expect(german.search("Wein").first?.ref == FoodRef("usda:14106"))
        #expect(german.search("Wein alkoholfrei").first?.ref == FoodRef("usda:14553"))
        #expect(german.search("Cola").first?.ref == FoodRef("usda:14148"))
        #expect(german.search("Cola light").first?.ref == FoodRef("usda:14416"))
        #expect(QuickAddFixture.english.search("non-alcoholic beer").first?.ref == FoodRef("usda:14305"))
    }

    /// The other language's whole name finds the food (from the AI package work, kept here).
    @Test func theOtherLanguagesNameFindsTheFood() {
        #expect(QuickAddFixture.german.search("Cinnamon").first?.ref == FoodRef("usda:02010"))
        #expect(QuickAddFixture.english.search("Cinnamon").first?.ref == FoodRef("usda:02010"))
        #expect(QuickAddFixture.english.search("Zimt").first?.ref == FoodRef("usda:02010"))
        #expect(QuickAddFixture.english.search("Bier").first?.ref == FoodRef("usda:14003"))
    }

    // MARK: DIARY-04 – the unit settles close calls

    @Test func aDrinkMeasureTakesTheDrink() throws {
        // Without a curated alias the chocolate scores a little higher; the glass decides.
        let records = [
            FoodRecord(ref: FoodRef("t:choc"), name: "Milk chocolate", nutrients: NutrientValues([.energy: 535, .protein: 8, .carbs: 59, .fat: 30])),
            FoodRecord(ref: FoodRef("t:goat"), name: "Goat milk, fresh, whole", unit: .milliliter, nutrients: NutrientValues([.energy: 71, .protein: 3.7, .carbs: 4.6, .fat: 4.2]),
                       servings: [Serving(en: "glass (250 ml)", amount: 250)]),
        ]
        let index = FoodSearchIndex(records, language: .english)
        #expect(try #require(first("milk", index)).choice.food?.ref == FoodRef("t:choc"))
        for text in ["a glass of milk", "250 ml milk", "a cup of milk", "1 Flasche milk", "a mug of milk"] {
            let line = try #require(first(text, index))
            #expect(line.choice.food?.ref == FoodRef("t:goat"), "\(text)")
            #expect(line.choice.alternatives.map(\.ref) == [FoodRef("t:choc")], "\(text)")
        }
        // A weight takes what can be weighed: a chili by weight, not the own one counted in servings …
        let perServing = RecipeMath.record(ref: .recipe(UUID()), recordID: UUID(), name: "Chili", totals: NutrientValues([.energy: 2400]),
                                           servings: 4, weight: 0)
        let weighed = FoodRecord(ref: FoodRef("t:chili"), name: "Chili", nutrients: NutrientValues([.energy: 105]))
        let chilis = FoodSearchIndex([perServing, weighed], language: .english)
        #expect(try #require(first("300 g chili", chilis)).choice.food?.ref == FoodRef("t:chili"))
        #expect(try #require(first("300 g chili", chilis)).choice.amount?.amount == 300)
        #expect(try #require(first("1 chili", chilis)).choice.food?.ref == perServing.ref)
        // … but an own recipe named exactly so, against a weaker match, stays: one serving, a guess.
        let lentils = FoodRecord(ref: FoodRef("t:curry"), name: "Curry, lentil", nutrients: NutrientValues([.energy: 150]))
        let curry = RecipeMath.record(ref: .recipe(UUID()), recordID: UUID(), name: "Curry", totals: NutrientValues([.energy: 2400]),
                                      servings: 4, weight: 0)
        let line = try #require(first("300 g curry", FoodSearchIndex([curry, lentils], language: .english)))
        #expect(line.choice.food?.ref == curry.ref)
        #expect(line.choice.amount?.amount == 1 && line.choice.amount?.isGuess == true)
    }

    @Test func aMuchBetterMatchKeepsItsPlace() throws {
        // "a cup of rice" is rice, not the rice drink: the words decide when they are clear.
        let line = try #require(first("1 cup of rice", QuickAddFixture.english))
        #expect(line.choice.food?.ref == FoodRef("usda:20444"))
        let oats = try #require(first("200 ml oats", QuickAddFixture.english))
        #expect(oats.choice.food?.ref == FoodRef("usda:20038"))
    }

    // MARK: DIARY-07 – Austrian drink measures

    @Test func quartersAndEighthsOfADrinkAreLitres() throws {
        let wine = try #require(catalog[FoodRef("usda:14106")])
        func ml(_ text: String, _ food: FoodRecord) throws -> Double {
            QuickParser.amount(for: try #require(QuickParser.parse(text).first), food: food).amount
        }
        #expect(try ml("1/4 Wein", wine) == 250)
        #expect(try ml("¼ Wein", wine) == 250)
        #expect(try ml("1/8 Wein", wine) == 125)
        #expect(try ml("⅛ Wein", wine) == 125)
        #expect(try ml("0,25 Wein", wine) == 250)
        let beer = try #require(catalog[FoodRef("usda:14003")])
        #expect(try ml("0,5 Bier", beer) == 500)
        #expect(try ml("Bier 0,5", beer) == 500)
        #expect(abs(try ml("0.33 Bier", beer) - 330) < 0.001)
        // "½ Bier" stays half the bottle; "½ Spritzer" half the glass.
        #expect(try ml("½ Bier", beer) == 250)
        #expect(try ml("1/2 Bier", beer) == 250)
        // Not a drink: a quarter of it.
        let pizza = try #require(catalog[FoodRef("usda:21299")])
        #expect(try ml("1/4 Pizza Margherita", pizza) == 150)
        let avocado = try #require(catalog[FoodRef("usda:09037")])
        #expect(try ml("1/2 Avocado", avocado) == 75)
    }

    @Test func austrianMeasuresNameTheirDrink() {
        #expect(QuickParser.parse("ein Krügerl").first == QuickItem(original: "ein Krügerl", quantity: 1, unit: .volume(500), query: "Bier"))
        #expect(QuickParser.parse("a Seidl").first?.query == "Bier")
        #expect(QuickParser.parse("2 Achtel").first?.query == "Wein")
        #expect(QuickParser.parse("Viertel").first?.unit == .volume(250))
        #expect(QuickParser.parse("eine Halbe").first == QuickItem(original: "eine Halbe", quantity: 1, unit: .volume(500), query: "Bier"))
        #expect(QuickParser.parse("zwei Halbe").first?.quantity == 2)
        #expect(QuickParser.parse("ein Achtel Weiß").first?.query == "Weißwein")
        #expect(QuickParser.parse("ein Viertel Rot").first?.query == "Rotwein")
        #expect(QuickParser.parse("1/8 Weiß").first?.query == "Weißwein")
        // Unchanged: "eine halbe Semmel", "Rot" without a wine measure.
        #expect(QuickParser.parse("eine halbe Semmel").first?.quantity == 0.5)
        #expect(QuickParser.parse("2 Rote Rüben").first?.query == "Rote Rüben")
        #expect(QuickParser.parse("0,5 Bier").first?.writtenAsDecimal == true)
        #expect(QuickParser.parse("½ Bier").first?.writtenAsDecimal == false)
        #expect(QuickParser.parse("1,5 Semmeln").first?.writtenAsDecimal == true)
    }

    @Test func pairsHandfulsAndMugs() throws {
        let frankfurter = try #require(catalog[FoodRef("usda:07939")])
        let pair = QuickParser.amount(for: try #require(QuickParser.parse("ein Paar Frankfurter").first), food: frankfurter)
        #expect(pair.amount == 90)
        let roll = try #require(catalog[FoodRef("usda:18353")])
        let rolls = QuickParser.amount(for: try #require(QuickParser.parse("ein Paar Semmeln").first), food: roll)
        #expect(rolls.amount == 114)
        #expect(QuickParser.parse("1 Hand voll Nüsse").first?.unit == .portion(group: "handful", fallbackMilliliters: nil))
        let coffee = try #require(catalog[FoodRef("usda:14209")])
        let mug = QuickParser.amount(for: try #require(QuickParser.parse("ein Häferl Kaffee").first), food: coffee)
        #expect(mug.amount == 250)
        let oats = try #require(catalog[FoodRef("usda:20038")])
        let bowl = QuickParser.amount(for: try #require(QuickParser.parse("a bowl of oats").first), food: oats)
        #expect(bowl.amount == 50)
    }

    // MARK: DIARY-08 – the whole pizza

    @Test func aCountOfAFoodThatComesInSlicesIsTheWholeOne() throws {
        let pizza = try #require(catalog[FoodRef("usda:21299")])
        func grams(_ text: String) throws -> Double {
            QuickParser.amount(for: try #require(QuickParser.parse(text).first), food: pizza).amount
        }
        #expect(try grams("1 Pizza Margherita") == 600)
        #expect(try grams("2 pizza margherita") == 1200)
        #expect(try grams("eine halbe Pizza Margherita") == 300)
        #expect(try grams("half a pizza margherita") == 300)
        // Slices are still slices.
        #expect(try grams("2 slices pizza margherita") == 210)
        #expect(try grams("2 Scheiben Pizza") == 210)
        #expect(try grams("2 Stück Pizza") == 210)
        #expect(try grams("Pizza Margherita") == 105)
        let baguette = try #require(catalog[FoodRef("usda:18029")])
        #expect(QuickParser.amount(for: try #require(QuickParser.parse("1 Baguette").first), food: baguette).amount == 250)
        // Foods without a slice keep their count portion.
        let melon = try #require(catalog[FoodRef("usda:09184")])
        #expect(QuickParser.amount(for: try #require(QuickParser.parse("1 Honigmelone").first), food: melon).amount == 125)
        let pineapple = try #require(catalog[FoodRef("usda:09266")])
        #expect(QuickParser.amount(for: try #require(QuickParser.parse("1 Ananas").first), food: pineapple).amount == 85)
    }

    // MARK: The guard: a guess never logs a whole day (2,500 kcal) from one line

    @Test func aGuessNeverLogsMoreThanTheLimit() throws {
        let curry = RecipeMath.record(ref: .recipe(UUID()), recordID: UUID(), name: "Curry", totals: NutrientValues([.energy: 2400]),
                                      servings: 4, weight: 0)
        let walnuts = try #require(catalog[FoodRef("usda:12155")])
        let oil = try #require(catalog[FoodRef("usda:04053")])
        let cases: [(String, FoodRecord)] = [
            ("300 Curry", curry), ("12 Curry", curry), ("Nüsse 600", walnuts), ("2500 walnuts", walnuts),
            ("1 bottle of olive oil", oil), ("3 Flaschen Olivenöl", oil),
        ]
        for (text, food) in cases {
            let amount = QuickParser.amount(for: try #require(QuickParser.parse(text).first), food: food)
            #expect(food.nutrients(forAmount: amount.amount).energy <= QuickParser.guessLimit, "\(text)")
            #expect(amount.isGuess, "\(text)")
        }
        // Every catalog food, read from words that are no amount of it, stays under the limit.
        let phrasings = ["", "15", "600", "2500", "1 glass", "3 bottles", "1 can", "2 cups", "a bowl", "a handful", "5 Flaschen", "x40"]
        for food in catalog.foods {
            for phrasing in phrasings {
                guard let item = QuickParser.parse((phrasing + " " + food.name).trimmingCharacters(in: .whitespaces)).first else { continue }
                let (reading, typed) = QuickParser.reading(item, food: food)
                let logged = QuickParser.amount(for: item, food: food)
                guard !typed else {
                    #expect(logged == reading)
                    continue
                }
                #expect(food.nutrients(forAmount: logged.amount).energy <= QuickParser.guessLimit, "\(phrasing) \(food.name)")
            }
        }
    }

    @Test func whatWasTypedIsNeverCapped() throws {
        let salami = try #require(catalog[FoodRef("usda:21302")])
        let pizzas = QuickParser.amount(for: try #require(QuickParser.parse("2 Pizza Salami").first), food: salami)
        #expect(pizzas.amount == 1260 && !pizzas.isGuess)
        #expect(salami.nutrients(forAmount: pizzas.amount).energy > QuickParser.guessLimit)
        let pasta = try #require(catalog[FoodRef("usda:20420")])
        let kilo = QuickParser.amount(for: try #require(QuickParser.parse("1 kg Nudeln").first), food: pasta)
        #expect(kilo.amount == 1000 && !kilo.isGuess)
        let walnuts = try #require(catalog[FoodRef("usda:12155")])
        let weighed = QuickParser.amount(for: try #require(QuickParser.parse("600 g Walnüsse").first), food: walnuts)
        #expect(weighed.amount == 600 && !weighed.isGuess)
        let wine = try #require(catalog[FoodRef("usda:14106")])
        let bottles = QuickParser.amount(for: try #require(QuickParser.parse("5 Flaschen Wein").first), food: wine)
        #expect(bottles.amount == 3750 && !bottles.isGuess)
    }
}
