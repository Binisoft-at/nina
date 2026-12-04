import Foundation

/// How often a saved meal is eaten. Logging a saved meal writes its foods, each with its own food
/// reference, so the meal's own use comes from the group id its entries share: it names the meal
/// ("recipe:<meal uuid>#<uuid>", unique per log) and counts once per eaten meal, at its meal slot.
/// Only eaten meals count: a routine planning the meal, or a meal planned and never eaten, adds
/// nothing. The log sheet's "Your meals" row lists and orders the saved meals by this use, so a
/// breakfast eaten every day leads at breakfast without being a favourite.
public enum SavedMealUse {
    /// The group id of a saved meal logged in one go: unique per log, and it names the meal.
    public static func groupID(meal: UUID, unique: UUID = UUID()) -> String {
        FoodRef.recipe(meal).rawValue + "#" + unique.uuidString
    }

    /// The saved meal a group id names; nil for any other group id (a quick add, a copy, an older
    /// log).
    public static func mealRef(groupID: String) -> FoodRef? {
        guard groupID.hasPrefix("recipe:"), let hash = groupID.firstIndex(of: "#") else { return nil }
        let ref = FoodRef(String(groupID[..<hash]))
        return ref.kind == .recipe && ref.uuid != nil ? ref : nil
    }

    /// One eaten diary entry with a group id.
    public struct Logged: Equatable, Sendable {
        public var groupID: String
        public var meal: String
        public var time: Date

        public init(groupID: String, meal: String, time: Date) {
            self.groupID = groupID
            self.meal = meal
            self.time = time
        }
    }

    /// `usage` (the foods' use from the diary) with the saved meals' use added: one use per eaten
    /// meal (however many foods it has), at the meal slot of its entries and its latest time.
    /// `logged` holds eaten entries only.
    public static func adding(_ logged: [Logged], to usage: [FoodRef: FoodUsage]) -> [FoodRef: FoodUsage] {
        var groups: [String: (ref: FoodRef, meal: String, time: Date)] = [:]
        for entry in logged {
            if let seen = groups[entry.groupID] {
                if entry.time > seen.time { groups[entry.groupID] = (ref: seen.ref, meal: seen.meal, time: entry.time) }
            } else if let ref = mealRef(groupID: entry.groupID) {
                groups[entry.groupID] = (ref: ref, meal: entry.meal, time: entry.time)
            }
        }
        var result = usage
        for group in groups.values {
            var use = result[group.ref] ?? FoodUsage()
            use.record(meal: group.meal, at: group.time, amount: 1)
            result[group.ref] = use
        }
        return result
    }

    /// The planned entries one log of a saved meal eats, from the entries of it still planned at
    /// that meal (`copies`: each entry's copy – its group id, else its plan key, else its own id –
    /// in diary order): the indexes of the first copy. A meal planned there twice (a routine and by
    /// hand) is eaten once; the other copy stays planned.
    public static func firstCopy(_ copies: [String]) -> [Int] {
        guard let first = copies.first else { return [] }
        return copies.indices.filter { copies[$0] == first }
    }

    /// The "Your meals" row: the saved meals mostly eaten at `meal` first (`RecentFoods`), then the
    /// others the most recently eaten first; never eaten ones (favourites) keep their order at the end.
    public static func rowOrder(_ refs: [FoodRef], usage: [FoodRef: FoodUsage], meal: String, now: Date = Date()) -> [FoodRef] {
        let used: [(offset: Int, ref: FoodRef, last: Date)] = refs.enumerated().compactMap { (item: (offset: Int, element: FoodRef)) -> (offset: Int, ref: FoodRef, last: Date)? in
            guard let last = usage[item.element]?.lastUsed else { return nil }
            return (offset: item.offset, ref: item.element, last: last)
        }
        let byRecency = used.sorted { $0.last != $1.last ? $0.last > $1.last : $0.offset < $1.offset }.map { $0.ref }
        let unused = refs.filter { usage[$0]?.lastUsed == nil }
        return RecentFoods.sortedForMeal(byRecency + unused, usage: usage, meal: meal, now: now)
    }
}
