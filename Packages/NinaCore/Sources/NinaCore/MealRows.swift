import Foundation

// Build 85 ("the meals collapsible, a saved meal one row"): the rows of a meal card on Today. A
// saved meal logged in one go – one tap, Adjust & Log, quick add ("usual breakfast"), Ask Nina,
// Siri, the watch or a routine: its foods share a group id that names it
// (`SavedMealUse.groupID`, "recipe:<meal uuid>#<uuid>") – is ONE row: the meal's name, its total,
// how many foods, and a chevron that opens the foods under it. Only within one meal of one day: a
// food moved to another meal or day is a food of its own there and leaves the group here. A group
// with one food left is a plain entry row; foods logged together otherwise (a quick add of several
// foods, a copy) stay rows of their own.

/// A meal card's rows: plain entries and logged saved meals.
public enum MealRows {
    /// One entry of the meal, as far as the rows go.
    public struct Item: Equatable, Sendable {
        /// The entry's own id (its row's identity).
        public var id: String
        public var groupID: String
        public var meal: String
        public var status: EntryStatus

        public init(id: String, groupID: String = "", meal: String, status: EntryStatus = .eaten) {
            self.id = id
            self.groupID = groupID
            self.meal = meal
            self.status = status
        }
    }

    /// Planned or eaten, for a logged saved meal as a whole.
    public enum State: Equatable, Sendable {
        /// Nothing of it still planned (eaten, or a food skipped).
        case eaten
        /// All of it still planned: the row is planned, and its ✓ eats every food at once.
        case planned
        /// Some foods eaten, some still planned: the row shows as eaten; the planned foods keep
        /// their dashed circle under it.
        case mixed
    }

    /// A saved meal logged in one go, in one meal: two foods or more.
    public struct Group: Equatable, Sendable, Identifiable {
        public var groupID: String
        public var meal: String
        /// The saved meal its group id names.
        public var mealRef: FoodRef
        /// Its foods: indexes into the items, in the meal's order.
        public var parts: [Int]
        /// Those of `parts` still planned.
        public var planned: [Int]
        /// Those of `parts` eaten.
        public var eaten: [Int]
        /// Those of `parts` whose values count in the row's total: all but skipped ones.
        public var counted: [Int]

        public init(groupID: String, meal: String, mealRef: FoodRef, parts: [Int], planned: [Int], eaten: [Int],
                    counted: [Int]) {
            self.groupID = groupID
            self.meal = meal
            self.mealRef = mealRef
            self.parts = parts
            self.planned = planned
            self.eaten = eaten
            self.counted = counted
        }

        public var state: State {
            if planned.isEmpty { return .eaten }
            return planned.count == parts.count ? .planned : .mixed
        }

        /// The row's key on this device: the group in this meal (`MealCollapse.OpenGroups`).
        public var key: String { MealRows.key(groupID: groupID, meal: meal) }

        /// The row's identity among the meal's rows.
        public var id: String { "group:" + key }

        /// The row's selection tag in Today's list – a UUID like the entries' own tags, the same
        /// for the same group in the same meal on every draw.
        public var rowID: UUID { MealRows.rowID(key) }
    }

    /// One row of a meal card.
    public enum Row: Equatable, Sendable, Identifiable {
        /// A plain entry: its index into the items and its id.
        case entry(index: Int, id: String)
        /// A logged saved meal.
        case group(Group)

        public var id: String {
            switch self {
            case .entry(_, let id): return id
            case .group(let group): return group.id
            }
        }
    }

    /// The meal's rows in its order (`items`: the meal's entries as the diary sorts them, by time
    /// and order). A logged saved meal takes the place of its first food; the other foods of it
    /// join that row. Only foods of one meal group together (`Item.meal`): the same group id in
    /// another meal is a group of its own there.
    public static func rows(_ items: [Item]) -> [Row] {
        let found = groups(items)
        var byFirst: [Int: Group] = [:]
        var grouped = Set<Int>()
        for group in found {
            guard let first = group.parts.first else { continue }
            byFirst[first] = group
            grouped.formUnion(group.parts)
        }
        var result: [Row] = []
        for (index, item) in items.enumerated() {
            if let group = byFirst[index] {
                result.append(.group(group))
            } else if !grouped.contains(index) {
                result.append(.entry(index: index, id: item.id))
            }
        }
        return result
    }

    /// The logged saved meals among the items: a group id that names a saved meal, two foods or
    /// more of it in one meal. In the order their first foods come.
    public static func groups(_ items: [Item]) -> [Group] {
        var order: [String] = []
        var members: [String: [Int]] = [:]
        var refs: [String: FoodRef] = [:]
        for (index, item) in items.enumerated() where !item.groupID.isEmpty {
            let key = key(groupID: item.groupID, meal: item.meal)
            if members[key] == nil {
                guard let ref = SavedMealUse.mealRef(groupID: item.groupID) else { continue }
                order.append(key)
                refs[key] = ref
            }
            members[key, default: []].append(index)
        }
        return order.compactMap { (key: String) -> Group? in
            guard let parts = members[key], parts.count >= 2, let ref = refs[key], let first = parts.first else { return nil }
            let item = items[first]
            return Group(groupID: item.groupID, meal: item.meal, mealRef: ref, parts: parts,
                         planned: parts.filter { items[$0].status == .planned },
                         eaten: parts.filter { items[$0].status == .eaten },
                         counted: parts.filter { items[$0].status != .skipped })
        }
    }

    /// A group's key: its group id in its meal.
    public static func key(groupID: String, meal: String) -> String {
        groupID + "@" + meal
    }

    /// A stable UUID for a key (FNV-1a over its bytes, twice with different seeds; RFC 9562
    /// version 8), so a group row keeps its selection tag from one draw to the next.
    public static func rowID(_ key: String) -> UUID {
        var first: UInt64 = 0xcbf2_9ce4_8422_2325
        var second: UInt64 = 0x8422_2325_cbf2_9ce4
        let prime: UInt64 = 0x0000_0100_0000_01b3
        for byte in key.utf8 {
            first = (first ^ UInt64(byte)) &* prime
            second = (second ^ UInt64(byte)) &* prime
        }
        var bytes = [UInt8](repeating: 0, count: 16)
        for index in 0..<8 {
            bytes[index] = UInt8(truncatingIfNeeded: first >> (UInt64(index) * 8))
            bytes[8 + index] = UInt8(truncatingIfNeeded: second >> (UInt64(index) * 8))
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x80
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: What the row says

    /// The row's name: the saved meal's, else (the meal was deleted since) its foods'
    /// ("Oats, Milk, Banana +1").
    public static func title(savedName: String?, partNames: [String]) -> String {
        let name = savedName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? MealAdjust.groupTitle(partNames) : name
    }

    /// The line under the name: "3 foods", "3 foods · planned 18:30" (all of it planned; the time
    /// joined to "planned", as on a planned entry), "3 foods · 1 planned" (some of it).
    /// `plannedTime`: the first planned food's time, formatted by the app.
    public static func detail(_ group: Group, plannedTime: String?) -> String {
        var parts = [group.parts.count == 1 ? "1 food" : "\(group.parts.count) foods"]
        switch group.state {
        case .eaten:
            break
        case .planned:
            if let plannedTime, !plannedTime.isEmpty {
                parts.append("planned\u{00A0}" + plannedTime)
            } else {
                parts.append("planned")
            }
        case .mixed:
            parts.append("\(group.planned.count) planned")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: The meal's header

    /// The header's "2 items · 1 planned": a logged saved meal counts once, as one row.
    public struct Counts: Equatable, Sendable {
        /// Rows with eaten food: eaten entries, saved meals with something eaten.
        public var eaten: Int
        /// Planned food: planned entries and saved meals still all planned, one each; the planned
        /// foods left in a saved meal partly eaten, one each.
        public var planned: Int

        public init(eaten: Int = 0, planned: Int = 0) {
            self.eaten = eaten
            self.planned = planned
        }
    }

    public static func counts(_ rows: [Row], items: [Item]) -> Counts {
        var counts = Counts()
        for row in rows {
            switch row {
            case .entry(let index, _):
                guard items.indices.contains(index) else { continue }
                switch items[index].status {
                case .eaten: counts.eaten += 1
                case .planned: counts.planned += 1
                case .skipped: break
                }
            case .group(let group):
                switch group.state {
                case .planned:
                    counts.planned += 1
                case .mixed:
                    counts.eaten += 1
                    counts.planned += group.planned.count
                case .eaten:
                    if !group.eaten.isEmpty { counts.eaten += 1 }
                }
            }
        }
        return counts
    }
}

// MARK: - Folded on this device

/// Build 85: which meal cards are folded on this device (per meal, not per day: a folded Snacks
/// stays folded tomorrow), and which logged saved meals on them are open (closed unless opened;
/// an opened one is forgotten after a day). Device-only UserDefaults, never iCloud.
public enum MealCollapse {
    /// The folded meals' ids, one per line.
    public static let mealsKey = "nina.today.collapsedMeals"
    /// The opened saved meals (`MealRows.Group.key`), each with the diary day it was opened on.
    public static let groupsKey = "nina.today.openGroups"
    /// An opened saved meal stays open on the day it was opened and the day after.
    public static let keepDays = 1

    /// A meal card offers to fold when there is something under its header: foods, or the next
    /// meal's one-tap chips. An empty meal is its header alone either way.
    public static func canCollapse(hasEntries: Bool, showsChips: Bool) -> Bool {
        hasEntries || showsChips
    }

    /// The folded meals.
    public struct Meals: Equatable, Sendable {
        public private(set) var ids: Set<String>

        public init(stored: String) {
            ids = Set(stored.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty })
        }

        public init(_ ids: Set<String>) {
            self.ids = ids
        }

        /// One id per line, sorted (the same text for the same meals).
        public var stored: String { ids.sorted().joined(separator: "\n") }

        public func isCollapsed(_ meal: String) -> Bool { ids.contains(meal) }

        public mutating func setCollapsed(_ meal: String, _ collapsed: Bool) {
            guard !meal.isEmpty else { return }
            if collapsed { ids.insert(meal) } else { ids.remove(meal) }
        }

        public mutating func toggle(_ meal: String) {
            setCollapsed(meal, !isCollapsed(meal))
        }
    }

    /// The opened saved meals and the day each was opened on.
    public struct OpenGroups: Equatable, Sendable {
        public private(set) var opened: [String: DayKey]

        /// From the stored text ("2026-12-26 <key>" per line), without those older than `keepDays`.
        public init(stored: String, today: DayKey, calendar: Calendar = .current) {
            var result: [String: DayKey] = [:]
            for line in stored.split(whereSeparator: \.isNewline) {
                let parts = line.split(separator: " ", maxSplits: 1)
                guard parts.count == 2, let day = DayKey(String(parts[0])) else { continue }
                let key = String(parts[1]).trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty else { continue }
                if let seen = result[key], seen >= day { continue }
                result[key] = day
            }
            opened = result
            prune(today: today, calendar: calendar)
        }

        public var stored: String {
            opened.sorted { $0.key < $1.key }.map { "\($0.value.rawValue) \($0.key)" }.joined(separator: "\n")
        }

        public func isOpen(_ key: String) -> Bool { opened[key] != nil }

        public mutating func setOpen(_ key: String, _ open: Bool, today: DayKey, calendar: Calendar = .current) {
            guard !key.isEmpty else { return }
            if open { opened[key] = today } else { opened[key] = nil }
            prune(today: today, calendar: calendar)
        }

        public mutating func toggle(_ key: String, today: DayKey, calendar: Calendar = .current) {
            setOpen(key, !isOpen(key), today: today, calendar: calendar)
        }

        /// Forgets those opened before yesterday.
        public mutating func prune(today: DayKey, calendar: Calendar = .current) {
            let oldest = today.adding(days: -MealCollapse.keepDays, calendar: calendar)
            opened = opened.filter { $0.value >= oldest }
        }
    }
}
