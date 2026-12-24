import Foundation
import Testing
@testable import NinaCore

/// Round 9: what Log Food's send does. Local only when Nina really knows the food; else Nina in
/// one request, or – without Nina – the found lines and Create. Questions go to the chat.
@Suite("Log Food's route")
struct OmniRouteTests {
    typealias Line = OmniRoute.Line

    static let exact = Line(isResolved: true, strength: .exact)
    static let close = Line(isResolved: true, strength: .close)
    static let loose = Line(isResolved: true, strength: .loose)
    static let missing = Line(isResolved: false, strength: nil)
    static let energy = Line(isResolved: true, strength: nil, isEnergyOnly: true)

    func route(_ food: String = "Banane", question: Bool = false, quick: Bool = false, lines: [Line] = [],
               top: MatchStrength? = nil, nina: Bool, library: Bool = true, force: Bool = false) -> OmniRoute {
        OmniRoute.route(OmniRoute.Input(food: food, isQuestion: question, isQuickAdd: quick, lines: lines, top: top,
                                        ninaReady: nina, libraryReady: library, forceNina: force))
    }

    @Test func emptyTextSendsNothing() {
        for nina in [true, false] {
            #expect(route("", top: .exact, nina: nina) == .none)
            #expect(route("  \n", quick: true, lines: [Self.exact], nina: nina) == .none)
        }
        // The ✦ chip with nothing typed: still nothing.
        #expect(route(" ", nina: true, force: true) == .none)
    }

    @Test func theLibraryNotReadyWaits() {
        #expect(route(top: .exact, nina: true, library: false) == .wait)
        #expect(route(top: .exact, nina: false, library: false) == .wait)
        #expect(route(quick: true, lines: [Self.exact, Self.missing], nina: true, library: false) == .wait)
        // A question doesn't need the library.
        #expect(route("Wie viel Protein hatte ich gestern?", question: true, nina: true, library: false) == .chat)
    }

    @Test func questions() {
        #expect(route("Wie viel Protein hatte ich gestern?", question: true, nina: true) == .chat)
        // Without Nina a question is plain search text.
        #expect(route("Wie viel Protein hatte ich gestern?", question: true, nina: false) == .create(name: "Wie viel Protein hatte ich gestern?"))
        #expect(route("is it", question: true, top: .close, nina: false) == .logTop)
        // Forced to Nina, a question is still logged by Nina.
        #expect(route("Was ist ein Verlängerter?", question: true, nina: true, force: true) == .nina(found: 0, missing: 1))
    }

    @Test func plainText() {
        for nina in [true, false] {
            #expect(route(top: .exact, nina: nina) == .logTop)
            #expect(route(top: .close, nina: nina) == .logTop)
        }
        #expect(route("Zwetschkenfleck", top: .loose, nina: true) == .nina(found: 0, missing: 1))
        #expect(route("Zwetschkenfleck", top: nil, nina: true) == .nina(found: 0, missing: 1))
        #expect(route("Zwetschkenfleck", top: .loose, nina: false) == .create(name: "Zwetschkenfleck"))
        #expect(route("Zwetschkenfleck", top: nil, nina: false) == .create(name: "Zwetschkenfleck"))
        // The ✦ chip: Nina logs it even when the top hit is exact.
        #expect(route(top: .exact, nina: true, force: true) == .nina(found: 0, missing: 1))
        // Without Nina the chip does nothing.
        #expect(route(top: .exact, nina: false, force: true) == .logTop)
    }

    @Test func quickAddAllFound() {
        let lines = [Self.exact, Self.close, Self.energy]
        #expect(route("2 Eier, 1 Semmel, 350 kcal", quick: true, lines: lines, nina: true) == .logAll(count: 3))
        #expect(route("2 Eier, 1 Semmel, 350 kcal", quick: true, lines: lines, nina: false) == .logAll(count: 3))
        // Forced: every line goes to Nina.
        #expect(route("2 Eier, 1 Semmel, 350 kcal", quick: true, lines: lines, nina: true, force: true)
                == .nina(found: 0, missing: 3))
    }

    @Test func quickAddSomeFound() {
        let lines = [Self.exact, Self.missing, Self.loose]
        // A loose line is missing only when Nina can do better.
        #expect(route("2 Eier, Kürbiskernweckerl, Verlängerter", quick: true, lines: lines, nina: true)
                == .nina(found: 1, missing: 2))
        #expect(route("2 Eier, Kürbiskernweckerl, Verlängerter", quick: true, lines: lines, nina: false)
                == .logFound(found: 2, missing: 1))
        #expect(route("2 Eier, Kürbiskernweckerl", quick: true, lines: lines, nina: true, force: true)
                == .nina(found: 1, missing: 2))
    }

    @Test func quickAddNoneFound() {
        let lines = [Self.missing, Self.missing]
        #expect(route("Kürbiskernweckerl, Zwetschkenfleck", quick: true, lines: lines, nina: true)
                == .nina(found: 0, missing: 2))
        #expect(route("Kürbiskernweckerl, Zwetschkenfleck", quick: true, lines: lines, nina: false)
                == .create(name: "Kürbiskernweckerl, Zwetschkenfleck"))
        // Quick add with no lines yet (still parsing): the plain-text rules.
        #expect(route("2 Eier", quick: true, lines: [], top: .exact, nina: true) == .logTop)
    }

    @Test func whichLineIsFound() {
        #expect(OmniRoute.lineIsFound(Self.exact, ninaReady: true))
        #expect(OmniRoute.lineIsFound(Self.close, ninaReady: true))
        #expect(!OmniRoute.lineIsFound(Self.loose, ninaReady: true))
        #expect(OmniRoute.lineIsFound(Self.loose, ninaReady: false))
        #expect(!OmniRoute.lineIsFound(Self.missing, ninaReady: false))
        #expect(!OmniRoute.lineIsFound(Line(isResolved: true, strength: nil), ninaReady: true))
        #expect(OmniRoute.lineIsFound(Line(isResolved: true, strength: nil), ninaReady: false))
        // "350 kcal" needs no food.
        #expect(OmniRoute.lineIsFound(Self.energy, ninaReady: true))
        #expect(OmniRoute.lineIsFound(Self.energy, ninaReady: false))
    }

    @Test func symbols() {
        #expect(OmniRoute.none.symbol == "arrow.up")
        #expect(OmniRoute.logTop.symbol == "arrow.up")
        #expect(OmniRoute.wait.symbol == "hourglass")
        #expect(OmniRoute.logAll(count: 2).symbol == "checkmark")
        #expect(OmniRoute.logFound(found: 1, missing: 1).symbol == "checkmark")
        #expect(OmniRoute.nina(found: 0, missing: 1).symbol == "sparkles")
        #expect(OmniRoute.chat.symbol == "sparkles")
        #expect(OmniRoute.create(name: "Fleck").symbol == "plus")
    }

    @Test func titles() {
        #expect(OmniRoute.logTop.title == "Add")
        #expect(OmniRoute.logAll(count: 1).title == "Add")
        #expect(OmniRoute.logAll(count: 3).title == "Add 3")
        #expect(OmniRoute.logFound(found: 2, missing: 1).title == "Add 2")
        #expect(OmniRoute.nina(found: 1, missing: 2).title == "Let Nina log it")
        #expect(OmniRoute.chat.title == "Ask Nina")
        #expect(OmniRoute.create(name: "Zwetschkenfleck").title == "Create \u{201C}Zwetschkenfleck\u{201D}")
    }

    @Test func hints() {
        #expect(OmniRoute.none.hint(topName: "Banana") == nil)
        #expect(OmniRoute.logTop.hint(topName: "Banana") == "Return adds Banana")
        #expect(OmniRoute.nina(found: 0, missing: 1).hint(topName: "Zwetschkenfleck") == "Nina logs \u{201C}Zwetschkenfleck\u{201D}")
        #expect(OmniRoute.nina(found: 0, missing: 1).hint(topName: nil) == "Nina logs this")
        #expect(OmniRoute.nina(found: 0, missing: 1).hint(topName: "  ") == "Nina logs this")
        #expect(OmniRoute.create(name: "Zwetschkenfleck").hint(topName: nil) == "Not in Nina yet")
        #expect(OmniRoute.chat.hint(topName: nil) == "Return asks Nina")
        #expect(OmniRoute.logAll(count: 3).hint(topName: nil) == "Return adds all 3")
        #expect(OmniRoute.logAll(count: 2).hint(topName: nil) == "Return adds both")
        #expect(OmniRoute.logAll(count: 1).hint(topName: nil) == "Return adds it")
        #expect(OmniRoute.logFound(found: 2, missing: 1).hint(topName: nil) == "Return adds 2 – 1 not in Nina yet")
        #expect(OmniRoute.wait.hint(topName: nil) != nil)
    }
}
