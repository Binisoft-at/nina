import Foundation
import Testing
@testable import NinaCore

// Widget buttons: a tap becomes a `WidgetAction` for the widget's diary day; until the app applied
// it the widgets draw it as done (water never below 0, other days untouched, checks flip only
// between open and done). All numbers are made up.

private var actionUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private let actionDay = DayKey(year: 2030, month: 5, day: 14)

private func actionTime(_ minutes: Int, day: DayKey = actionDay) -> Date { day.date(minutes: minutes, calendar: actionUTC) }

@Suite("Widget actions")
struct WidgetActionTests {
    var snapshot: TodaySnapshot {
        var snapshot = TodaySnapshot(day: actionDay.rawValue, energy: 1240, energyGoal: 2100, protein: 82, proteinGoal: 140,
                                     carbs: 130, carbsGoal: 230, fat: 41, fatGoal: 70, water: 500, waterGoal: 2250,
                                     updatedAt: actionTime(12 * 60))
        snapshot.waterGlass = 300
        snapshot.plannedEnergy = 620
        snapshot.focus = [TodaySnapshot.FocusItem(nutrient: .water, value: 500, goal: 2250)]
        snapshot.mealSlots = MealSlot.defaults
        snapshot.loggedMeals = ["breakfast"]
        snapshot.meals = [TodaySnapshot.MealLine(id: "breakfast", eaten: 456, isLogged: true),
                          TodaySnapshot.MealLine(id: "dinner", planned: 620)]
        snapshot.quick = [TodaySnapshot.QuickItem(id: "usda:09003", name: "Apple", emoji: "🍎", energy: 95, meal: "snack",
                                                  link: NinaLink.log(item: "usda:09003", meal: "snack").string)]
        return snapshot
    }

    func action(_ kind: WidgetAction.Kind, minutes: Int = 12 * 60 + 5, day: DayKey = actionDay) -> WidgetAction {
        WidgetAction(day: day, at: actionTime(minutes, day: day), kind: kind)
    }

    // MARK: The file

    @Test func everyKindRoundTrips() throws {
        let kinds: [WidgetAction.Kind] = [
            .addWater(milliliters: 0), .addWater(milliliters: 330), .removeLastWater, .setCheck(id: "creatine", done: true),
            .logItem(item: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: "breakfast", name: "Usual breakfast",
                     amount: nil, energy: 456),
            .eatPlanned(id: "planned:dinner", meal: "dinner", name: "Dinner", energy: 620), .undo(action: UUID()),
        ]
        for kind in kinds {
            let original = action(kind)
            let data = try #require(WidgetActionQueue.encode(original))
            #expect(WidgetActionQueue.decode(data) == original)
        }
    }

    @Test func theSourceIsKeptAndDefaultsToTheWidget() throws {
        let control = WidgetAction(day: actionDay, at: actionTime(9 * 60), kind: .addWater(milliliters: 0), source: .control)
        let data = try #require(WidgetActionQueue.encode(control))
        #expect(WidgetActionQueue.decode(data)?.origin == .control)
        let json = """
        {"id":"\(UUID().uuidString)","day":"2030-05-14","at":"2030-05-14T12:00:00Z","kind":{"removeLastWater":{}}}
        """
        let plain = try #require(WidgetActionQueue.decode(Data(json.utf8)))
        #expect(plain.source == nil)
        #expect(plain.origin == .widget)
        #expect(plain.kind == .removeLastWater)
    }

    @Test func fileNamesCarryTheID() {
        let id = UUID()
        let name = WidgetActionQueue.fileName(for: id)
        #expect(name == "\(id.uuidString).json")
        #expect(WidgetActionQueue.id(fromFileName: name) == id)
        #expect(WidgetActionQueue.id(fromFileName: "notes.txt") == nil)
        #expect(WidgetActionQueue.id(fromFileName: "nope.json") == nil)
    }

    @Test func aFileANewerBuildWroteIsLeftAlone() {
        let json = """
        {"id":"\(UUID().uuidString)","day":"2030-05-14","at":"2030-05-14T12:00:00Z","kind":{"stretch":{"minutes":5}}}
        """
        #expect(WidgetActionQueue.decode(Data(json.utf8)) == nil)
    }

    // MARK: The day

    @Test func theDayFollowsTheDayStart() {
        var early = snapshot
        early.dayStartHour = 4
        // 02:00 on the 15th with the day starting at 4:00: still the 14th.
        let night = actionTime(26 * 60)
        let tap = WidgetAction(kind: .addWater(milliliters: 0), now: night, snapshot: early, calendar: actionUTC)
        #expect(tap.day == "2030-05-14")
        #expect(tap.at == night)
        // Without a day start it is the calendar day.
        let plain = WidgetAction(kind: .addWater(milliliters: 0), now: night, snapshot: nil, calendar: actionUTC)
        #expect(plain.day == "2030-05-15")
    }

    @Test func oldActionsAreDropped() {
        let now = actionTime(12 * 60)
        let fresh = action(.removeLastWater, minutes: 11 * 60)
        let old = WidgetAction(day: actionDay.adding(days: -4, calendar: actionUTC), at: now.addingTimeInterval(-3.5 * 86_400),
                               kind: .removeLastWater)
        let future = WidgetAction(day: actionDay.adding(days: 2, calendar: actionUTC), at: now.addingTimeInterval(2 * 86_400),
                                  kind: .removeLastWater)
        #expect(!fresh.isStale(now: now))
        #expect(old.isStale(now: now))
        #expect(future.isStale(now: now))
        #expect(WidgetActionQueue.pending([old, fresh, future, fresh], now: now) == [fresh])
    }

    @Test func pendingRunsInTapOrder() {
        let first = action(.addWater(milliliters: 0), minutes: 9 * 60)
        let second = action(.removeLastWater, minutes: 10 * 60)
        #expect(WidgetActionQueue.pending([second, first], now: actionTime(12 * 60)) == [first, second])
    }

    // MARK: Drawing water

    @Test func waterAddsTheGlass() {
        let shown = snapshot.applying([action(.addWater(milliliters: 0)), action(.addWater(milliliters: 200))])
        #expect(shown.water == 1000)
        #expect(shown.focus?.first?.value == 1000)
    }

    @Test func waterNeverGoesBelowZero() {
        let shown = snapshot.applying([action(.removeLastWater), action(.removeLastWater)])
        #expect(shown.water == 0)
    }

    @Test func anotherDayChangesNothing() {
        let yesterday = actionDay.adding(days: -1, calendar: actionUTC)
        let shown = snapshot.applying([action(.addWater(milliliters: 0), day: yesterday),
                                       action(.logItem(item: "usda:09003", meal: "snack", name: "Apple", amount: nil, energy: 95),
                                              day: yesterday)])
        #expect(shown == snapshot)
    }

    @Test func withoutAGlassItIs250() {
        var old = snapshot
        old.waterGlass = nil
        #expect(old.glass == 250)
        #expect(old.applying([action(.addWater(milliliters: 0))]).water == 750)
    }

    // MARK: Drawing food

    @Test func aUsualAddsItsKcalAndLeavesTheQuickList() {
        let shown = snapshot.applying([action(.logItem(item: "usda:09003", meal: "snack", name: "Apple", amount: "1 medium", energy: 95))])
        #expect(shown.energy == 1335)
        #expect(shown.loggedMeals == ["breakfast", "snack"])
        #expect(shown.quick == [])
        #expect(shown.plannedEnergy == 620)
    }

    @Test func eatenAsPlannedMovesPlannedToEaten() {
        let shown = snapshot.applying([action(.eatPlanned(id: nil, meal: "dinner", name: "Dinner", energy: 620))])
        #expect(shown.energy == 1860)
        #expect(shown.plannedEnergy == 0)
        let dinner = shown.meals?.first { $0.id == "dinner" }
        #expect(dinner?.eaten == 620)
        #expect(dinner?.planned == 0)
        #expect(dinner?.isLogged == true)
    }

    @Test func anActionAndItsUndoCancelOut() {
        let log = action(.logItem(item: "usda:09003", meal: "snack", name: "Apple", amount: nil, energy: 95))
        let undo = action(.undo(action: log.id), minutes: 12 * 60 + 6)
        #expect(snapshot.applying([log, undo]) == snapshot)
    }

    @Test func anUndoOfWhatTheAppAppliedTakesItBack() {
        // The app logged the apple (its snapshot has it); the Undo waits.
        var applied = snapshot
        applied.energy = 1335
        let last = LastExternalAction(id: UUID(), text: "Added Apple · 95 kcal", day: actionDay, at: actionTime(12 * 60),
                                      effect: .init(energy: 95), change: .addedEntries(["E1"]))
        let undo = action(.undo(action: last.id))
        #expect(applied.applying([undo], last: last).energy == 1240)
        // Once the app has undone it, its snapshot is right as it is.
        var done = last
        done.isUndone = true
        #expect(applied.applying([undo], last: done).energy == 1335)
    }

    // MARK: Checks

    var coach: CoachSnapshot {
        let checks = [
            CoachSnapshot.Check(id: "creatine", name: "Creatine", emoji: "💊", dose: "", state: .open, isOptional: false),
            CoachSnapshot.Check(id: "omega", name: "Omega-3", emoji: "🐟", dose: "", state: .done, isOptional: false),
            CoachSnapshot.Check(id: "vitd", name: "Vitamin D", emoji: "☀️", dose: "", state: .skipped, isOptional: false),
        ]
        let today = CoachSnapshot.Day(day: actionDay, dayType: nil, checks: checks, weighInUntil: nil, isPaused: false)
        let tomorrow = CoachSnapshot.Day(day: actionDay.adding(days: 1, calendar: actionUTC), dayType: nil, checks: checks,
                                         weighInUntil: nil, isPaused: false)
        return CoachSnapshot(day: actionDay, updatedAt: actionTime(8 * 60), dayStartHour: 0, isSetUp: true, days: [today, tomorrow],
                             weight: nil, measurement: nil)
    }

    @Test func aCheckFlipsOnItsDayOnly() {
        let shown = coach.applying([action(.setCheck(id: "creatine", done: true)), action(.setCheck(id: "omega", done: false))])
        #expect(shown.days[0].checks.map(\.state) == [.done, .open, .skipped])
        #expect(shown.days[1].checks.map(\.state) == [.open, .done, .skipped])
    }

    @Test func skippedAndUnknownChecksStay() {
        let shown = coach.applying([action(.setCheck(id: "vitd", done: true)), action(.setCheck(id: "zinc", done: true)),
                                    action(.setCheck(id: "creatine", done: true), day: DayKey(year: 2030, month: 6, day: 1))])
        #expect(shown == coach)
    }

    // MARK: The widget's Undo

    @Test func theWidgetOffersUndoForAWaitingLog() {
        let log = action(.logItem(item: "recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: "breakfast", name: "Usual breakfast",
                                  amount: nil, energy: 456), minutes: 8 * 60)
        let offer = WidgetUndoOffer.current(at: actionTime(8 * 60 + 1), day: actionDay.rawValue, pending: [log], last: nil)
        #expect(offer?.actionID == log.id)
        #expect(offer?.text == "Added Usual breakfast · 456 kcal")
        #expect(offer?.until == actionTime(8 * 60 + 2))
        // Two minutes later it is gone; water never offers one.
        #expect(WidgetUndoOffer.current(at: actionTime(8 * 60 + 3), day: actionDay.rawValue, pending: [log], last: nil) == nil)
        #expect(WidgetUndoOffer.current(at: actionTime(8 * 60), day: actionDay.rawValue,
                                        pending: [action(.addWater(milliliters: 0), minutes: 8 * 60)], last: nil) == nil)
        // Once its Undo waits, no offer.
        let undo = action(.undo(action: log.id), minutes: 8 * 60 + 1)
        #expect(WidgetUndoOffer.current(at: actionTime(8 * 60 + 1), day: actionDay.rawValue, pending: [log, undo], last: nil) == nil)
    }

    @Test func theWidgetOffersUndoForWhatTheAppApplied() {
        let last = LastExternalAction(id: UUID(), text: "Added Dinner · 620 kcal", day: actionDay, at: actionTime(18 * 60),
                                      effect: .init(energy: 620, planned: 620),
                                      change: .ateEntries([.init(id: "E1", status: "planned", time: actionTime(18 * 60),
                                                                 deletedAt: nil, modifiedAt: actionTime(9 * 60))]))
        let offer = WidgetUndoOffer.current(at: actionTime(18 * 60 + 1), day: actionDay.rawValue, pending: [], last: last)
        #expect(offer?.text == "Added Dinner · 620 kcal")
        #expect(offer?.actionID == last.id)
        // Another day's: none.
        #expect(WidgetUndoOffer.current(at: actionTime(18 * 60 + 1), day: "2030-05-15", pending: [], last: last) == nil)
    }
}
