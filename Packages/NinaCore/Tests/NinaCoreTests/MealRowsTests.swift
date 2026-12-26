import Foundation
import Testing
@testable import NinaCore

/// Build 85: a logged saved meal is one row on Today (its foods open under it), and the meal cards
/// fold. Made-up ids and days.
@Suite("Meal rows")
struct MealRowsTests {
    static let oats = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!
    static let salad = UUID(uuidString: "00000000-0000-0000-0000-0000000000A2")!
    static let breakfastGroup = SavedMealUse.groupID(meal: oats, unique: UUID(uuidString: "00000000-0000-0000-0000-0000000000B1")!)
    static let saladGroup = SavedMealUse.groupID(meal: salad, unique: UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")!)
    /// A quick add of several foods ("2 eggs and a toast"): a plain group id.
    static let quickGroup = "5D1B0C3E-0000-0000-0000-000000000001"

    static func item(_ id: String, _ group: String = "", meal: String = "breakfast", _ status: EntryStatus = .eaten) -> MealRows.Item {
        MealRows.Item(id: id, groupID: group, meal: meal, status: status)
    }

    // MARK: Rows

    /// The owner's case: "usual breakfast" logged – one row, not three.
    @Test func aLoggedSavedMealIsOneRow() {
        let items = [
            Self.item("coffee"),
            Self.item("oats", Self.breakfastGroup),
            Self.item("quark", Self.breakfastGroup),
            Self.item("berries", Self.breakfastGroup),
            Self.item("banana"),
        ]
        let rows = MealRows.rows(items)
        #expect(rows.map(\.id) == ["coffee", "group:" + Self.breakfastGroup + "@breakfast", "banana"])
        guard case .group(let group) = rows[1] else {
            Issue.record("no group row")
            return
        }
        #expect(group.parts == [1, 2, 3])
        #expect(group.mealRef == FoodRef.recipe(Self.oats))
        #expect(group.state == .eaten)
        #expect(group.counted == [1, 2, 3])
        #expect(MealRows.detail(group, plannedTime: nil) == "3 foods")
    }

    /// The row stands where its first food was, even when another food was logged in between.
    @Test func theGroupTakesItsFirstFoodsPlace() {
        let items = [
            Self.item("oats", Self.breakfastGroup),
            Self.item("coffee"),
            Self.item("quark", Self.breakfastGroup),
        ]
        let rows = MealRows.rows(items)
        #expect(rows.map(\.id) == ["group:" + Self.breakfastGroup + "@breakfast", "coffee"])
    }

    /// A quick add of several foods isn't a saved meal: each food keeps its row.
    @Test func quickAddsAndCopiesStaySeparate() {
        let items = [
            Self.item("eggs", Self.quickGroup),
            Self.item("toast", Self.quickGroup),
        ]
        #expect(MealRows.rows(items).map(\.id) == ["eggs", "toast"])
        #expect(MealRows.groups(items).isEmpty)
    }

    /// One food left of a saved meal (the others deleted or moved): a plain entry row.
    @Test func aSavedMealWithOneFoodLeftIsAPlainRow() {
        let items = [Self.item("oats", Self.breakfastGroup), Self.item("coffee")]
        #expect(MealRows.rows(items).map(\.id) == ["oats", "coffee"])
    }

    /// Foods moved to another meal are no longer part of the group here; two of them there are a
    /// group of their own.
    @Test func groupsAreByMeal() {
        let items = [
            Self.item("oats", Self.breakfastGroup),
            Self.item("quark", Self.breakfastGroup),
            Self.item("berries", Self.breakfastGroup, meal: "snack"),
            Self.item("milk", Self.breakfastGroup, meal: "snack"),
        ]
        let groups = MealRows.groups(items)
        #expect(groups.map(\.parts) == [[0, 1], [2, 3]])
        #expect(groups.map(\.meal) == ["breakfast", "snack"])
        #expect(groups[0].key != groups[1].key)
        #expect(groups[0].rowID != groups[1].rowID)
    }

    @Test func twoSavedMealsInOneMeal() {
        let items = [
            Self.item("lentils", Self.saladGroup, meal: "lunch"),
            Self.item("oats", Self.breakfastGroup, meal: "lunch"),
            Self.item("feta", Self.saladGroup, meal: "lunch"),
            Self.item("quark", Self.breakfastGroup, meal: "lunch"),
        ]
        let rows = MealRows.rows(items)
        #expect(rows.map(\.id) == ["group:" + Self.saladGroup + "@lunch", "group:" + Self.breakfastGroup + "@lunch"])
        #expect(MealRows.groups(items).map(\.parts) == [[0, 2], [1, 3]])
    }

    // MARK: Planned or eaten

    @Test func allPlannedIsAPlannedRow() {
        let items = [
            Self.item("lentils", Self.saladGroup, meal: "dinner", .planned),
            Self.item("feta", Self.saladGroup, meal: "dinner", .planned),
        ]
        let group = MealRows.groups(items)[0]
        #expect(group.state == .planned)
        #expect(group.planned == [0, 1])
        #expect(MealRows.detail(group, plannedTime: "18:30") == "2 foods · planned\u{00A0}18:30")
        #expect(MealRows.detail(group, plannedTime: nil) == "2 foods · planned")
        #expect(MealRows.counts(MealRows.rows(items), items: items) == MealRows.Counts(eaten: 0, planned: 1))
    }

    /// One food ticked off on its own: the row shows as eaten, the planned one is marked.
    @Test func partlyEatenShowsAsEatenWithThePlannedFoodsMarked() {
        let items = [
            Self.item("lentils", Self.saladGroup, meal: "dinner", .eaten),
            Self.item("feta", Self.saladGroup, meal: "dinner", .planned),
            Self.item("tomato", Self.saladGroup, meal: "dinner", .planned),
        ]
        let group = MealRows.groups(items)[0]
        #expect(group.state == .mixed)
        #expect(group.planned == [1, 2])
        #expect(group.eaten == [0])
        #expect(MealRows.detail(group, plannedTime: "18:30") == "3 foods · 2 planned")
        #expect(MealRows.counts(MealRows.rows(items), items: items) == MealRows.Counts(eaten: 1, planned: 2))
    }

    @Test func aSkippedFoodLeavesTheTotal() {
        let items = [
            Self.item("lentils", Self.saladGroup, meal: "lunch", .eaten),
            Self.item("feta", Self.saladGroup, meal: "lunch", .skipped),
        ]
        let group = MealRows.groups(items)[0]
        #expect(group.state == .eaten)
        #expect(group.counted == [0])
        // All of it skipped: no eaten item in the header.
        let skipped = items.map { MealRows.Item(id: $0.id, groupID: $0.groupID, meal: $0.meal, status: .skipped) }
        #expect(MealRows.counts(MealRows.rows(skipped), items: skipped) == MealRows.Counts())
    }

    /// The header counts rows: a saved meal is one item, as on the card.
    @Test func theHeaderCountsASavedMealOnce() {
        let items = [
            Self.item("coffee"),
            Self.item("oats", Self.breakfastGroup),
            Self.item("quark", Self.breakfastGroup),
            Self.item("berries", Self.breakfastGroup),
            Self.item("banana", "", .planned),
            Self.item("skipped", "", .skipped),
        ]
        #expect(MealRows.counts(MealRows.rows(items), items: items) == MealRows.Counts(eaten: 2, planned: 1))
    }

    // MARK: Names and tags

    @Test func theRowIsNamedByTheSavedMeal() {
        #expect(MealRows.title(savedName: "Usual breakfast", partNames: ["Oats", "Milk"]) == "Usual breakfast")
        // The saved meal was deleted since: its foods name it.
        #expect(MealRows.title(savedName: nil, partNames: ["Oats", "Milk", "Banana", "Coffee"]) == "Oats, Milk, Banana +1")
        #expect(MealRows.title(savedName: "  ", partNames: ["Oats", "Milk"]) == "Oats, Milk")
    }

    @Test func theRowTagIsStable() {
        let key = MealRows.key(groupID: Self.breakfastGroup, meal: "breakfast")
        #expect(MealRows.rowID(key) == MealRows.rowID(key))
        #expect(MealRows.rowID(key) != MealRows.rowID(MealRows.key(groupID: Self.breakfastGroup, meal: "lunch")))
        #expect(MealRows.rowID(key) != MealRows.rowID(MealRows.key(groupID: Self.saladGroup, meal: "breakfast")))
        // Version 8 (RFC 9562), the RFC variant.
        let text = MealRows.rowID(key).uuidString
        let characters = Array(text)
        #expect(characters[14] == "8")
        #expect(["8", "9", "A", "B"].contains(characters[19]))
    }

    // MARK: Folding

    @Test func foldedMealsAreKeptPerMeal() {
        var meals = MealCollapse.Meals(stored: "")
        #expect(!meals.isCollapsed("breakfast"))
        meals.toggle("snack")
        meals.toggle("breakfast")
        #expect(meals.stored == "breakfast\nsnack")
        let again = MealCollapse.Meals(stored: meals.stored)
        #expect(again.isCollapsed("snack") && again.isCollapsed("breakfast") && !again.isCollapsed("lunch"))
        var opened = again
        opened.toggle("snack")
        #expect(opened.stored == "breakfast")
        #expect(MealCollapse.Meals(stored: " \nlunch\n\n").ids == ["lunch"])
    }

    @Test func onlyAMealWithSomethingUnderItsHeaderFolds() {
        #expect(MealCollapse.canCollapse(hasEntries: true, showsChips: false))
        #expect(MealCollapse.canCollapse(hasEntries: false, showsChips: true))
        #expect(!MealCollapse.canCollapse(hasEntries: false, showsChips: false))
    }

    @Test func anOpenedSavedMealIsForgottenAfterADay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let today = DayKey(year: 2026, month: 12, day: 26)
        let key = MealRows.key(groupID: Self.breakfastGroup, meal: "breakfast")
        var groups = MealCollapse.OpenGroups(stored: "", today: today, calendar: calendar)
        #expect(!groups.isOpen(key))
        groups.toggle(key, today: today, calendar: calendar)
        #expect(groups.isOpen(key))
        #expect(groups.stored == "2026-12-26 " + key)
        // Tomorrow it is still open; the day after, closed again.
        let tomorrow = today.adding(days: 1, calendar: calendar)
        #expect(MealCollapse.OpenGroups(stored: groups.stored, today: tomorrow, calendar: calendar).isOpen(key))
        let later = today.adding(days: 2, calendar: calendar)
        #expect(!MealCollapse.OpenGroups(stored: groups.stored, today: later, calendar: calendar).isOpen(key))
        // Closed again by hand.
        groups.toggle(key, today: today, calendar: calendar)
        #expect(!groups.isOpen(key))
        #expect(groups.stored.isEmpty)
    }

    @Test func storedOpenGroupsSurviveOddLines() {
        let today = DayKey(year: 2026, month: 12, day: 26)
        let stored = "nonsense\n2026-12-26 \n2026-12-25 a@lunch\n2026-12-26 a@lunch\n2026-12-26 b c@snack"
        let groups = MealCollapse.OpenGroups(stored: stored, today: today)
        #expect(groups.opened == ["a@lunch": today, "b c@snack": today])
    }
}
