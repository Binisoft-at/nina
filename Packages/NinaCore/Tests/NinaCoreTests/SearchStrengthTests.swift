import Foundation
import Testing
@testable import NinaCore

/// Round 9: how well a hit matches what was typed. Return logs only exact and close hits; usage,
/// favourites and own foods order the list but never make a loose hit look close. Made-up foods.
@Suite("Search strength")
struct SearchStrengthTests {
    static func food(_ id: String, _ name: String, de: String = "", aliases: [String] = [], favorite: Bool = false,
                     source: FoodSource = .catalog) -> FoodRecord {
        FoodRecord(ref: FoodRef(id), name: name, nameDE: de, nutrients: NutrientValues([.energy: 100, .protein: 1]),
                   aliases: aliases, isFavorite: favorite, source: source)
    }

    static let banana = food("t:banana", "Banana", de: "Banane")
    static let chips = food("t:chips", "Banana chips", de: "Bananenchips")
    static let milk = food("t:milk", "Milk, whole", de: "Vollmilch", aliases: ["Milch"])
    static let tomato = food("t:tomato", "Tomato", de: "Tomate", aliases: ["Paradeiser"])
    static let roll = food("t:roll", "Bread roll", de: "Brötchen", aliases: ["Semmel"])
    static let seeds = food("t:seeds", "Pumpkin seeds", de: "Kürbiskerne")
    static let plums = food("t:plums", "Plums", de: "Zwetschken")
    static let weckerl = food("t:weckerl", "Weckerl", de: "Weckerl")
    static let records = [banana, chips, milk, tomato, roll, seeds, plums, weckerl]
    static let index = FoodSearchIndex(records, language: .english)

    func strength(_ food: FoodRecord, _ query: String) -> MatchStrength? {
        Self.index.strength(of: food.ref, for: query)
    }

    @Test func exactCloseAndLoose() {
        #expect(strength(Self.banana, "Banane") == .exact)
        #expect(strength(Self.banana, "Banana") == .exact)
        #expect(strength(Self.banana, "Banan") == .close)
        #expect(strength(Self.banana, "Bananna") == .close)
        #expect(strength(Self.banana, "bana") == .close)
        #expect(strength(Self.banana, "ba").map { $0 <= .loose } ?? true)
        #expect(strength(Self.chips, "Banana chips") == .exact)
        #expect(strength(Self.chips, "banana chip") == .close)
    }

    @Test func aliasesAreExact() {
        #expect(strength(Self.milk, "Milch") == .exact)
        #expect(strength(Self.milk, "milk whole") == .exact)
        #expect(strength(Self.milk, "Milk") == .close)
        #expect(strength(Self.tomato, "Paradeiser") == .exact)
        #expect(strength(Self.roll, "Semmel").map { $0 >= .close } == true)
        #expect(strength(Self.roll, "Semmel") == .exact)
    }

    @Test func compoundsAreLoose() {
        // The start of a compound is a hint, not a match.
        #expect(strength(Self.seeds, "Kürbis") == .loose)
        #expect(strength(Self.seeds, "Kürbiskerne") == .exact)
        // Nothing the library knows by these names.
        for query in ["Zwetschkenfleck", "Kürbiskernweckerl"] {
            let strong = Self.index.ranked(query).filter { $0.strength >= .close }
            #expect(strong.isEmpty, "\(query): \(strong.map(\.record.name))")
        }
    }

    @Test func boostsNeverMakeALooseHitClose() {
        let favorite = Self.food("t:seeds", "Pumpkin seeds", de: "Kürbiskerne", favorite: true, source: .custom)
        let index = FoodSearchIndex([Self.banana, favorite, Self.plums], language: .english)
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let usage = [favorite.ref: FoodUsage(count: 400, lastUsed: now.addingTimeInterval(-60), lastAmount: 30)]
        let ranked = index.ranked("Kürbis", usage: usage, now: now)
        let hit = ranked.first { $0.record.ref == favorite.ref }
        #expect(hit != nil)
        #expect(hit?.strength == .loose)
        let plain = FoodSearchIndex([Self.banana, Self.seeds, Self.plums], language: .english).ranked("Kürbis", now: now)
        #expect((hit?.score ?? 0) > (plain.first { $0.record.ref == Self.seeds.ref }?.score ?? 0))
    }

    @Test func rankedKeepsScoredOrder() {
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let usage = [Self.chips.ref: FoodUsage(count: 12, lastUsed: now.addingTimeInterval(-3600), lastAmount: 30),
                     Self.plums.ref: FoodUsage(count: 3, lastUsed: now.addingTimeInterval(-86_400), lastAmount: 100)]
        for query in ["ban", "Banane", "milch", "kern", "plum", "Semmel mit Butter", "w"] {
            let scored = Self.index.scored(query, usage: usage, now: now)
            let ranked = Self.index.ranked(query, usage: usage, now: now)
            #expect(ranked.map(\.record) == scored.map(\.record), "\(query)")
            #expect(ranked.map(\.score) == scored.map(\.score), "\(query)")
        }
        #expect(Self.index.ranked("").isEmpty)
        #expect(Self.index.strength(of: FoodRef("t:none"), for: "Banane") == nil)
        #expect(Self.index.strength(of: Self.banana.ref, for: "Paradeiser") == nil)
    }

    @Test func compoundTail() {
        #expect(Self.index.compoundTail("Kürbiskernweckerl") == "weckerl")
        #expect(Self.index.compoundTail("kürbiskernweckerl") == "weckerl")
        #expect(Self.index.compoundTail("banane") == nil)
        #expect(Self.index.compoundTail("Zwetschkenfleck") == nil)
        #expect(Self.index.compoundTail("") == nil)
        // Filler words in aliases and details never name a compound's last part.
        let soy = Self.food("t:soy", "Soy drink, unsweetened", de: "Sojadrink, ungesüßt",
                            aliases: ["Soja ohne Zucker"])
        let chicken = Self.food("t:chicken", "Whole chicken, raw", de: "Hähnchen, roh",
                                aliases: ["Hühnerfleisch mit Haut"])
        let fillers = FoodSearchIndex(Self.records + [soy, chicken], language: .german)
        #expect(fillers.compoundTail("Ackerbohne") == nil)
        #expect(fillers.compoundTail("Burenhaut") == nil)
        #expect(fillers.compoundTail("Kürbiskernweckerl") == "weckerl")
    }

    @Test func theCutKeepsStrongFirstAndCapsTheRest() {
        func hit(_ index: Int, _ strength: MatchStrength) -> FoodSearchIndex.Ranked {
            FoodSearchIndex.Ranked(record: Self.food("t:\(index)", "Food \(index)"), score: Double(100 - index),
                                   strength: strength)
        }
        let mixed = [hit(0, .loose), hit(1, .exact)] + (2..<14).map { hit($0, .loose) } + [hit(14, .close)]
        let cut = SuggestionCut.cut(mixed)
        #expect(cut.strong.map(\.record.ref.rawValue) == ["t:1", "t:14"])
        #expect(cut.returnDefault?.record.ref.rawValue == "t:1")
        #expect(cut.other.count == SuggestionCut.otherWithStrong)
        #expect(cut.other.first?.record.ref.rawValue == "t:0")
        let loose = SuggestionCut.cut((0..<10).map { hit($0, .loose) })
        #expect(loose.strong.isEmpty)
        #expect(loose.returnDefault == nil)
        #expect(loose.other.count == SuggestionCut.otherWithoutStrong)
        #expect(SuggestionCut.otherWithStrong == 8)
        #expect(SuggestionCut.otherWithoutStrong == 3)
        #expect(SuggestionCut.cut([]) == SuggestionCut.Cut())
    }

    /// A compound nothing matches ("Kürbiskernstangerl"): its last part's foods under "Other
    /// foods", each loose even when exact for the tail – Return goes to Nina or Create, never logs
    /// a French roll for the whole word. Any cut with hits of its own stays as it is.
    @Test func aCompoundsTailIsOnlyOtherFoods() {
        let stangerl = Self.food("t:stangerl", "French roll", de: "Baguettebrötchen", aliases: ["Stangerl"])
        let index = FoodSearchIndex(Self.records + [stangerl], language: .german)
        let query = "Kürbiskernstangerl"
        #expect(SuggestionCut.cut(index.ranked(query)).strong.isEmpty)
        let tail = index.compoundTail(query)
        #expect(tail == "stangerl")
        let tailHits = index.ranked(tail ?? "")
        #expect(tailHits.first?.record.ref == stangerl.ref)
        #expect(tailHits.first?.strength == .exact)
        let cut = SuggestionCut.withCompoundTail(SuggestionCut.Cut(), tail: tailHits)
        #expect(cut.strong.isEmpty)
        #expect(cut.returnDefault == nil)
        #expect(cut.other.first?.record.ref == stangerl.ref)
        #expect(!cut.other.isEmpty)
        #expect(cut.other.allSatisfy { $0.strength == .loose })
        let top = cut.returnDefault?.strength ?? cut.other.first?.strength
        let withNina = OmniRoute.route(OmniRoute.Input(food: query, isQuestion: false, isQuickAdd: false, top: top,
                                                        ninaReady: true))
        #expect(withNina == OmniRoute.nina(found: 0, missing: 1))
        let withoutNina = OmniRoute.route(OmniRoute.Input(food: query, isQuestion: false, isQuickAdd: false, top: top,
                                                           ninaReady: false))
        #expect(withoutNina == OmniRoute.create(name: query))

        func hit(_ number: Int, _ strength: MatchStrength) -> FoodSearchIndex.Ranked {
            FoodSearchIndex.Ranked(record: Self.food("t:\(number)", "Food \(number)"), score: Double(100 - number),
                                   strength: strength)
        }
        let many = SuggestionCut.withCompoundTail(SuggestionCut.Cut(), tail: (0..<10).map { hit($0, .exact) })
        #expect(many.other.map(\.record.ref.rawValue) == ["t:0", "t:1", "t:2"])
        #expect(many.other.count == SuggestionCut.otherWithoutStrong)
        let found = SuggestionCut.cut(index.ranked("Banane"))
        #expect(!found.strong.isEmpty)
        #expect(SuggestionCut.withCompoundTail(found, tail: tailHits) == found)
        let looseOnly = SuggestionCut.Cut(other: [hit(20, .loose)])
        #expect(SuggestionCut.withCompoundTail(looseOnly, tail: tailHits) == looseOnly)
        #expect(SuggestionCut.withCompoundTail(SuggestionCut.Cut(), tail: []) == SuggestionCut.Cut())
        // A hit that is only loose for the tail itself ("Semmelbrösel" for "semmel") stays out.
        let mixed = SuggestionCut.withCompoundTail(SuggestionCut.Cut(),
                                                   tail: [hit(1, .exact), hit(2, .loose), hit(3, .close)])
        #expect(mixed.other.map(\.record.ref.rawValue) == ["t:1", "t:3"])
        let looseTail = SuggestionCut.withCompoundTail(SuggestionCut.Cut(), tail: [hit(4, .loose)])
        #expect(looseTail == SuggestionCut.Cut())
    }

    /// The bundled catalog in German: the usual words are exact, the round's two examples aren't
    /// there at all.
    @Test func theBundledCatalogInGerman() {
        let index = FoodSearchIndex(FoodCatalog.bundled.foods, language: .german)
        for query in ["Banane", "Milch", "Paradeiser"] {
            #expect(index.ranked(query, limit: 5).first?.strength == .exact, "\(query)")
        }
        for query in ["Zwetschkenfleck", "Kürbiskernweckerl"] {
            let strong = index.ranked(query).filter { $0.strength >= .close }
            #expect(strong.isEmpty, "\(query): \(strong.map(\.record.name))")
        }
        let ranked = index.ranked("Banane")
        #expect(ranked.map(\.record) == index.search("Banane"))
        // `-DemoScreen add-nina`: nothing for the whole word, the "Stangerl" foods under "Other foods".
        let plain = SuggestionCut.cut(index.ranked("Kürbiskernstangerl", limit: 80))
        #expect(plain.strong.isEmpty)
        #expect(plain.other.isEmpty, "\(plain.other.map(\.record.name))")
        let tail = index.compoundTail("Kürbiskernstangerl")
        #expect(tail == "stangerl")
        let withTail = SuggestionCut.withCompoundTail(plain, tail: index.ranked(tail ?? "", limit: 20))
        #expect(withTail.strong.isEmpty)
        #expect(!withTail.other.isEmpty)
        #expect(withTail.other.allSatisfy { $0.strength == .loose })
        #expect(withTail.other.first?.record.name == "French roll")
        // As FoodSearchView does it: no Other foods from a filler word ("ohne", "haut") …
        func otherFoods(_ query: String) -> [String] {
            let cut = SuggestionCut.cut(index.ranked(query, limit: 80))
            guard let tail = index.compoundTail(query) else { return cut.other.map(\.record.name) }
            return SuggestionCut.withCompoundTail(cut, tail: index.ranked(tail, limit: 20)).other.map(\.record.name)
        }
        for query in ["Ackerbohne", "Limabohne", "Burenhaut", "Selbstgemacht"] {
            #expect(otherFoods(query).isEmpty, "\(query): \(otherFoods(query))")
        }
        // … and none that are only loose for the tail (breadcrumbs for "semmel", currants for "curry").
        #expect(!otherFoods("Wurstsemmel").contains("Breadcrumbs"), "\(otherFoods("Wurstsemmel"))")
        #expect(!otherFoods("Kichererbsencurry").contains("Currants, dried"), "\(otherFoods("Kichererbsencurry"))")
        #expect(!otherFoods("Matchalatte").contains("Puff pastry"), "\(otherFoods("Matchalatte"))")
        #expect(otherFoods("Matchalatte").first == "Latte macchiato")
    }
}
