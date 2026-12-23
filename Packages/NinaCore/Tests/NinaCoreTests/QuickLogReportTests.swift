import Foundation
import Testing
@testable import NinaCore

/// Round 9: what Nina quick log says it did, built only from what was saved. The formatters stand
/// in for the app's; foods and numbers are made up.
@Suite("Nina quick log report")
struct QuickLogReportTests {
    typealias Logged = AIQuickLog.Logged

    static func energy(_ value: Double) -> String { "\(Int(value.rounded())) kcal" }
    static func number(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))" : String(format: "%.1f", value)
    }

    func report(_ logged: [Logged], leftOut: [String] = [], note: String = "", destination: String = "to yesterday's Dinner",
                planned: Bool = false) -> AIQuickLog.Report {
        AIQuickLog.report(logged, leftOut: leftOut, note: note, destination: destination, planned: planned,
                          energy: Self.energy, number: Self.number)
    }

    static let weckerl = Logged(name: "Kürbiskernweckerl", kind: .new, energy: 232, amountText: "1 piece (80 g)",
                                per100Energy: 290, per100Protein: 11, entryID: "e1", foodID: "food:1", mealName: "Dinner")
    static let eggs = Logged(name: "2 eggs", kind: .builtIn, energy: 143, amountText: "2 pieces (100 g)", entryID: "e2",
                             foodID: "usda:01123", mealName: "Dinner")
    static let skyr = Logged(name: "Skyr", kind: .yours, energy: 95, amountText: "150 g", entryID: "e3", foodID: "food:2",
                             mealName: "Dinner")
    static let bowl = Logged(name: "Breakfast bowl", kind: .savedMeal, energy: 480, amountText: "1 serving", entryID: "e4",
                             mealName: "Dinner")

    @Test func oneFood() {
        let one = report([Self.eggs])
        #expect(one.headline == "Nina added 2 eggs to yesterday's Dinner · 143 kcal")
        #expect(one.short == "Nina added 2 eggs to yesterday's Dinner")
        #expect(one.rows == [AIQuickLog.Report.Row(id: "e2", tag: "Built-in", title: "2 eggs", detail: "2 pieces (100 g) · 143 kcal",
                                                   entryID: "e2", foodID: "usda:01123", isRepeat: false)])
        #expect(one.energy == 143)
    }

    @Test func manyFoods() {
        let two = report([Self.weckerl, Self.eggs])
        #expect(two.headline == "Nina added Kürbiskernweckerl (new) and 2 eggs to yesterday's Dinner · 375 kcal")
        #expect(two.short == "Nina added 2 foods to yesterday's Dinner")
        let three = report([Self.weckerl, Self.eggs, Self.skyr])
        #expect(three.headline == "Nina added Kürbiskernweckerl (new), 2 eggs and Skyr to yesterday's Dinner · 470 kcal")
        let four = report([Self.weckerl, Self.eggs, Self.skyr, Self.bowl])
        #expect(four.headline == "Nina added Kürbiskernweckerl (new), 2 eggs and 2 more to yesterday's Dinner · 950 kcal")
        #expect(four.short == "Nina added 4 foods to yesterday's Dinner")
        #expect(four.rows.map(\.tag) == ["✦ New · Estimate", "Built-in", "Yours", "Saved meal"])
        #expect(four.rows.map(\.id) == ["e1", "e2", "e3", "e4"])
    }

    @Test func onlyFoundOnlyNewOrMixed() {
        let found = report([Self.eggs, Self.skyr])
        #expect(!found.headline.contains("(new)"))
        #expect(!found.rows.contains { $0.tag.hasPrefix("✦") })
        let new = report([Self.weckerl])
        #expect(new.rows.first?.detail == "290 kcal\u{00A0}· P\u{00A0}11\u{00A0}g per 100\u{00A0}g\u{00A0}· 1 piece (80 g)")
        #expect(new.rows.first?.tag == "✦ New · Estimate")
        #expect(new.headline == "Nina added Kürbiskernweckerl (new) to yesterday's Dinner · 232 kcal")
        #expect(new.short == "Nina added Kürbiskernweckerl to yesterday's Dinner")
        let mixed = report([Self.eggs, Self.weckerl])
        #expect(mixed.rows.map(\.title) == ["2 eggs", "Kürbiskernweckerl"])
        #expect(mixed.chatNote.contains("Kürbiskernweckerl (new, estimated"))
        #expect(mixed.chatNote.contains("2 eggs (2 pieces (100 g), 143 kcal)"))
        #expect(mixed.chatNote.contains("added to yesterday's Dinner"))
    }

    @Test func aNewDrinkIsPer100Millilitres() {
        let coffee = Logged(name: "Verlängerter", kind: .new, energy: 12, amountText: "1 cup (200 ml)", per100Energy: 6,
                            per100Protein: 0.3, entryID: "e7", foodID: "food:7", mealName: "Dinner", isLiquid: true)
        #expect(report([coffee]).rows.first?.detail == "6 kcal\u{00A0}· P\u{00A0}0.3\u{00A0}g per 100\u{00A0}ml\u{00A0}· 1 cup (200 ml)")
        #expect(report([Self.weckerl]).rows.first?.detail.contains("per 100\u{00A0}g") == true)
        #expect(Self.weckerl.isLiquid == false)
    }

    @Test func aRepeatSaysSo() {
        var again = Self.skyr
        again.isRepeat = true
        again.mealName = "Lunch"
        let row = report([again], destination: "to Lunch").rows.first
        #expect(row?.detail == "Already at Lunch – kept both")
        #expect(row?.isRepeat == true)
        #expect(row?.entryID == "e3")
    }

    @Test func leftOutLinesAndTheNote() {
        let result = report([Self.eggs], leftOut: ["5 kg pasta – more than 3,000 g"], note: " I counted the eggs as two. ")
        #expect(result.leftOut == ["5 kg pasta – more than 3,000 g"])
        #expect(result.note == "I counted the eggs as two.")
        #expect(result.chatNote.contains("Left out: 5 kg pasta – more than 3,000 g."))
        let nothing = report([], leftOut: ["5 kg pasta – more than 3,000 g"])
        #expect(nothing.headline == "Nothing was added")
        #expect(nothing.rows.isEmpty)
        #expect(nothing.energy == 0)
    }

    @Test func plannedSaysPlanned() {
        let plan = report([Self.weckerl, Self.eggs], destination: "to tomorrow's Breakfast", planned: true)
        #expect(plan.headline == "Nina planned Kürbiskernweckerl (new) and 2 eggs to tomorrow's Breakfast · 375 kcal")
        #expect(plan.short == "Nina planned 2 foods to tomorrow's Breakfast")
        #expect(report([], planned: true).headline == "Nothing was planned")
    }

    @Test func germanNamesAndTheCallersDestination() {
        let eier = Logged(name: "2 Eier", kind: .builtIn, energy: 143, amountText: "2 Stück (100 g)", entryID: "e9",
                          mealName: "Abendessen")
        let result = report([eier], destination: "to Monday's Abendessen")
        #expect(result.headline == "Nina added 2 Eier to Monday's Abendessen · 143 kcal")
        #expect(result.rows.first?.detail == "2 Stück (100 g) · 143 kcal")
        // Without a destination the sentence still reads.
        #expect(report([eier], destination: "").short == "Nina added 2 Eier")
    }
}
