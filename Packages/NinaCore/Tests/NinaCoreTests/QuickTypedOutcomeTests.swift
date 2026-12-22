import Foundation
import Testing
@testable import NinaCore

// A typed or dictated meal without a preview (Siri's Log Food, the reminder's "Type It…"): found
// lines are logged, a guessed amount is asked about, what wasn't found is named. Made-up food.

@Suite("Typed meals")
struct QuickTypedOutcomeTests {
    typealias Line = QuickTypedOutcome.Line

    @Test func everythingFound() {
        let result = QuickTypedOutcome.sort([Line(isResolved: true, query: "eggs"), Line(isResolved: true, query: "toast")])
        #expect(result.logged == [0, 1])
        #expect(result.unsure.isEmpty)
        #expect(result.missing.isEmpty)
        #expect(result.isComplete)
        #expect(QuickTypedOutcome.leftoverNote(result) == nil)
        #expect(QuickTypedOutcome.searchText(result) == nil)
        let body = QuickTypedOutcome.bannerBody(names: ["2 eggs", "Toast"], left: "890 kcal left", result: result)
        #expect(body == "2 eggs, Toast – 890 kcal left")
        #expect(QuickTypedOutcome.bannerTitle(meal: "Lunch", energy: "310 kcal") == "Added to Lunch · 310 kcal")
        #expect(QuickTypedOutcome.bannerTitle(meal: "Lunch", energy: "310 kcal", planned: true) == "Planned for Lunch · 310 kcal")
        #expect(QuickTypedOutcome.siriLogged(names: ["Eggs", "Toast"], meal: "Lunch", energy: "310 kcal", result: result)
                == "Logged Eggs, Toast to lunch – 310 kcal.")
    }

    @Test func oneLineMissing() {
        let result = QuickTypedOutcome.sort([Line(isResolved: true, query: "eggs"), Line(isResolved: false, query: "Kaiserschmarrn")])
        #expect(result.logged == [0])
        #expect(result.missing == ["Kaiserschmarrn"])
        #expect(!result.isEmpty)
        #expect(!result.isComplete)
        #expect(QuickTypedOutcome.leftoverNote(result) == "Couldn't find \u{201C}Kaiserschmarrn\u{201D} – tap to add it.")
        #expect(QuickTypedOutcome.searchText(result) == "Kaiserschmarrn")
        let body = QuickTypedOutcome.bannerBody(names: ["2 eggs"], left: "1,200 kcal left", result: result)
        #expect(body == "2 eggs – 1,200 kcal left. Couldn't find \u{201C}Kaiserschmarrn\u{201D} – tap to add it.")
        #expect(QuickTypedOutcome.siriLogged(names: ["Eggs"], meal: "Breakfast", energy: "156 kcal", result: result)
                == "Logged Eggs to breakfast – 156 kcal. Couldn't find \u{201C}Kaiserschmarrn\u{201D} – open Nina to add it.")
    }

    @Test func onlyAGuessLogsNothing() {
        let result = QuickTypedOutcome.sort([Line(isResolved: true, isGuess: true, query: "Lasagne")])
        #expect(result.isEmpty)
        #expect(result.unsure == ["Lasagne"])
        #expect(QuickTypedOutcome.nothingTitle(result, text: "300 g lasagne") == "How much \u{201C}Lasagne\u{201D}?")
        #expect(QuickTypedOutcome.nothingBody(result) == "Tap to add it in Nina with the amount.")
        #expect(QuickTypedOutcome.siriNothing(result, text: "300 g lasagne")
                == "I couldn't tell how much \u{201C}Lasagne\u{201D} was. Open Nina to add it with the amount.")
        #expect(QuickTypedOutcome.searchText(result) == "Lasagne")
    }

    @Test func nothingFound() {
        let result = QuickTypedOutcome.sort([Line(isResolved: false, query: "Kaiserschmarrn"), Line(isResolved: false, query: "Sturm")])
        #expect(result.isEmpty)
        #expect(QuickTypedOutcome.nothingTitle(result, text: "Kaiserschmarrn and Sturm")
                == "Couldn't find \u{201C}Kaiserschmarrn\u{201D}, \u{201C}Sturm\u{201D}")
        #expect(QuickTypedOutcome.nothingBody(result) == "Tap to add them in Nina.")
        #expect(QuickTypedOutcome.searchText(result) == "Kaiserschmarrn, Sturm")
        #expect(QuickTypedOutcome.siriNothing(result, text: " Kaiserschmarrn ") == "I couldn't find \u{201C}Kaiserschmarrn\u{201D} in Nina. Open the app to create it.")
    }

    @Test func emptyTextAndEmptyLines() {
        let empty = QuickTypedOutcome.sort([])
        #expect(empty.isEmpty)
        #expect(!empty.isComplete)
        #expect(QuickTypedOutcome.nothingTitle(empty, text: "  ") == "Nothing to add")
        // A stray comma finds nothing and names nothing.
        let stray = QuickTypedOutcome.sort([Line(isResolved: true, query: "eggs"), Line(isResolved: false, query: " ")])
        #expect(stray.logged == [0])
        #expect(stray.missing.isEmpty)
        #expect(stray.isComplete)
    }

    @Test func guessedAndMissingTogether() {
        let result = QuickTypedOutcome.sort([Line(isResolved: true, query: "Skyr"), Line(isResolved: true, isGuess: true, query: "Lasagne"),
                                             Line(isResolved: false, query: "Sturm")])
        #expect(result.logged == [0])
        #expect(result.leftover == ["Lasagne", "Sturm"])
        #expect(QuickTypedOutcome.leftoverNote(result)
                == "Couldn't find \u{201C}Sturm\u{201D}, couldn't tell how much \u{201C}Lasagne\u{201D} was – tap to add them.")
        let left = QuickTypedOutcome.bannerBody(names: ["Skyr"], left: nil, result: result)
        #expect(left.hasPrefix("Skyr. Couldn't find"))
    }
}
