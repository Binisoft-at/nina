import Foundation
import Testing
@testable import NinaCore

/// A saved meal's own use (round 5, DIARY-05): the group id that names the meal, one use per
/// eaten meal, the planned copy one log eats, and the "Your meals" order. Made-up ids and dates.
@Suite("Saved meal use")
struct SavedMealUseTests {
    static let breakfast = UUID(uuidString: "00000000-0000-0000-0000-00000000B001")!
    static let lunch = UUID(uuidString: "00000000-0000-0000-0000-00000000B002")!
    static let start = Date(timeIntervalSinceReferenceDate: 950_000_000) // 2031
    static func day(_ offset: Int, hour: Int = 8) -> Date {
        start.addingTimeInterval(Double(offset) * 86_400 + Double(hour) * 3_600)
    }

    @Test func groupIDNamesTheMeal() {
        let id = SavedMealUse.groupID(meal: Self.breakfast, unique: Self.lunch)
        #expect(id == "recipe:00000000-0000-0000-0000-00000000B001#00000000-0000-0000-0000-00000000B002")
        #expect(SavedMealUse.mealRef(groupID: id) == FoodRef.recipe(Self.breakfast))
        // Unique per log.
        #expect(SavedMealUse.groupID(meal: Self.breakfast) != SavedMealUse.groupID(meal: Self.breakfast))
    }

    @Test func otherGroupIDsNameNoMeal() {
        #expect(SavedMealUse.mealRef(groupID: "") == nil)
        #expect(SavedMealUse.mealRef(groupID: UUID().uuidString) == nil)
        #expect(SavedMealUse.mealRef(groupID: "recipe:not-a-uuid#x") == nil)
        #expect(SavedMealUse.mealRef(groupID: "recipe:" + Self.breakfast.uuidString) == nil)
        #expect(SavedMealUse.mealRef(groupID: "food:" + Self.breakfast.uuidString + "#x") == nil)
    }

    @Test func aLoggedMealCountsOnceWhateverItsFoods() {
        let group = SavedMealUse.groupID(meal: Self.breakfast)
        let logged = (0..<5).map { SavedMealUse.Logged(groupID: group, meal: "breakfast", time: Self.day(0).addingTimeInterval(Double($0))) }
        let usage = SavedMealUse.adding(logged, to: [:])
        let use = usage[FoodRef.recipe(Self.breakfast)]
        #expect(use?.count == 1)
        #expect(use?.meals["breakfast"]?.count == 1)
        #expect(use?.lastUsed == Self.day(0).addingTimeInterval(4))
    }

    @Test func aDailyBreakfastIsMostlyAtBreakfast() {
        var logged: [SavedMealUse.Logged] = []
        for offset in 0..<3 {
            let group = SavedMealUse.groupID(meal: Self.breakfast)
            logged.append(.init(groupID: group, meal: "breakfast", time: Self.day(offset)))
            logged.append(.init(groupID: group, meal: "breakfast", time: Self.day(offset)))
        }
        logged.append(.init(groupID: "plain-quick-add", meal: "lunch", time: Self.day(1, hour: 12)))
        let usage = SavedMealUse.adding(logged, to: [:])
        let ref = FoodRef.recipe(Self.breakfast)
        #expect(usage[ref]?.count == 3)
        #expect(usage.count == 1)
        let isMostlyAt = usage[ref].map { RecentFoods.isMostlyAt("breakfast", $0, now: Self.day(3)) } ?? false
        #expect(isMostlyAt)
    }

    @Test func addsToTheFoodsUse() {
        let ref = FoodRef.recipe(Self.breakfast)
        var earlier = FoodUsage()
        earlier.record(meal: "breakfast", at: Self.day(0), amount: 1)
        let logged = [SavedMealUse.Logged(groupID: SavedMealUse.groupID(meal: Self.breakfast), meal: "breakfast", time: Self.day(1))]
        let oats = FoodRef("usda:08120")
        var oatsUse = FoodUsage()
        oatsUse.record(meal: "breakfast", at: Self.day(1), amount: 60)
        let usage = SavedMealUse.adding(logged, to: [ref: earlier, oats: oatsUse])
        #expect(usage[ref]?.count == 2)
        #expect(usage[ref]?.lastUsed == Self.day(1))
        #expect(usage[oats] == oatsUse)
    }

    @Test func oneLogEatsTheFirstPlannedCopy() {
        // A routine's copy (group g1) and the same meal planned by hand (g2): only g1 is eaten.
        #expect(SavedMealUse.firstCopy(["g1", "g1", "g2", "g1", "g2"]) == [0, 1, 3])
        #expect(SavedMealUse.firstCopy(["rule:x:2031-02-07", "rule:x:2031-02-07"]) == [0, 1])
        #expect(SavedMealUse.firstCopy([]) == [])
    }

    @Test func rowOrderPutsTheUsualMealFirst() {
        let breakfast = FoodRef.recipe(Self.breakfast)
        let lunch = FoodRef.recipe(Self.lunch)
        let favourite = FoodRef("recipe:00000000-0000-0000-0000-00000000B003")
        var logged: [SavedMealUse.Logged] = []
        for offset in 0..<3 {
            logged.append(.init(groupID: SavedMealUse.groupID(meal: Self.breakfast), meal: "breakfast", time: Self.day(offset)))
        }
        logged.append(.init(groupID: SavedMealUse.groupID(meal: Self.lunch), meal: "lunch", time: Self.day(3, hour: 12)))
        let usage = SavedMealUse.adding(logged, to: [:])
        let refs = [favourite, lunch, breakfast]
        #expect(SavedMealUse.rowOrder(refs, usage: usage, meal: "breakfast", now: Self.day(3, hour: 13)) == [breakfast, lunch, favourite])
        // At lunch (one log there isn't a habit yet): the most recent first.
        #expect(SavedMealUse.rowOrder(refs, usage: usage, meal: "lunch", now: Self.day(3, hour: 13)) == [lunch, breakfast, favourite])
        // No meal: by recency, unused ones keep their order at the end.
        #expect(SavedMealUse.rowOrder([favourite, breakfast], usage: usage, meal: "") == [breakfast, favourite])
    }
}
