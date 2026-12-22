import Foundation
import Testing
@testable import NinaCore

// The last change made outside the app: the widget's Undo for two minutes, the app's toast for
// ten, once. All data is made up.

@Suite("Last action outside the app")
struct LastExternalActionTests {
    let at = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let day = DayKey(year: 2030, month: 5, day: 14)

    func record(_ change: LastExternalAction.Change, source: LastExternalAction.Source = .widget) -> LastExternalAction {
        LastExternalAction(id: UUID(), source: source, text: "Added Usual breakfast · 456 kcal", day: day, at: at,
                           effect: .init(energy: 456), change: change)
    }

    @Test func roundTrips() throws {
        let original = record(.ateEntries([.init(id: "E1", status: "planned", time: at, deletedAt: nil, modifiedAt: at)]))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let read = try decoder.decode(LastExternalAction.self, from: encoder.encode(original))
        #expect(read == original)
        for change: LastExternalAction.Change in [.addedEntries(["E1"]), .addedWater(["W1"]), .removedWater(["W1"]),
                                                  .setCheck(id: "creatine", previous: "skipped"), .setCheck(id: "omega", previous: nil),
                                                  .none] {
            let item = record(change)
            #expect(try decoder.decode(LastExternalAction.self, from: encoder.encode(item)) == item)
        }
    }

    @Test func theWidgetOffersUndoForFoodForTwoMinutes() {
        let food = record(.addedEntries(["E1"]))
        #expect(food.offersUndoInWidget(at: at))
        #expect(food.offersUndoInWidget(at: at.addingTimeInterval(119)))
        #expect(!food.offersUndoInWidget(at: at.addingTimeInterval(120)))
        // Water and checks are taken back by tapping again.
        #expect(!record(.addedWater(["W1"])).offersUndoInWidget(at: at))
        #expect(!record(.setCheck(id: "creatine", previous: nil)).offersUndoInWidget(at: at))
        // Nothing to undo, or undone already.
        #expect(!record(.addedEntries([])).offersUndoInWidget(at: at))
        var undone = food
        undone.isUndone = true
        #expect(!undone.offersUndoInWidget(at: at))
    }

    @Test func theAppShowsItsToastOnceWithinTenMinutes() {
        var item = record(.addedWater(["W1"]))
        #expect(item.offersToastInApp(at: at.addingTimeInterval(599)))
        #expect(!item.offersToastInApp(at: at.addingTimeInterval(600)))
        // A clock set back doesn't count.
        #expect(!item.offersToastInApp(at: at.addingTimeInterval(-120)))
        item.isShownInApp = true
        #expect(!item.offersToastInApp(at: at))
    }

    @Test func theToastNamesWhereItWasDone() {
        #expect(record(.addedEntries(["E1"])).toastText == "From the widget: Added Usual breakfast · 456 kcal")
        #expect(record(.addedWater(["W1"]), source: .control).toastText.hasPrefix("From Control Center: "))
    }

    @Test func checkStatesRoundTrip() {
        #expect(LastExternalAction.stateText(.done) == "done")
        #expect(LastExternalAction.stateText(nil) == nil)
        #expect(LastExternalAction.state("skipped") == .skipped)
        #expect(LastExternalAction.state(nil) == nil)
        #expect(LastExternalAction.state("unknown") == nil)
    }

    @Test func undoableOnlyWithSomethingToUndo() {
        #expect(LastExternalAction.Change.addedEntries(["E1"]).isUndoable)
        #expect(!LastExternalAction.Change.addedWater([]).isUndoable)
        #expect(!LastExternalAction.Change.none.isUndoable)
        #expect(LastExternalAction.Change.setCheck(id: "creatine", previous: nil).isUndoable)
        #expect(LastExternalAction.Change.ateEntries([]).isFood)
        #expect(!LastExternalAction.Change.removedWater(["W1"]).isFood)
    }
}
