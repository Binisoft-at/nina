import Foundation

/// The Quick Log widget's list (round 7, `<group>/Nina/quick-items.json`): the favourites, the
/// saved meals and the foods logged most in the last four weeks, each with what one tap logs –
/// a saved meal as saved, a food at the amount it was last eaten. The app writes it when they
/// change (`NinaStore.quickLogList`); the widget and the "Log a Favorite" control only read it.
/// Stays on this device (the App Group); nothing in it comes from Apple Health.
public struct QuickLogList: Codable, Equatable, Sendable {
    public static let fileName = "quick-items.json"
    /// At most this many items in the file.
    public static let limit = 40
    /// The most-logged foods taken in.
    public static let recentLimit = 10

    public var updatedAt: Date
    public var items: [Item]

    public init(updatedAt: Date, items: [Item]) {
        self.updatedAt = updatedAt
        self.items = items
    }

    /// Where an item comes from (its order in the list).
    public enum Source: String, Codable, Sendable {
        case favorite, savedMeal, recent
    }

    /// One tile.
    public struct Item: Codable, Equatable, Sendable, Identifiable {
        /// The `FoodRef` raw value ("recipe:<uuid>", "usda:09040", "food:<uuid>").
        public var id: String
        public var name: String
        public var emoji: String
        /// kcal of one tap; nil when not known (an item that only opens Nina).
        public var energy: Double?
        /// A food's amount as written ("2 slices", "150 g"); nil for a saved meal.
        public var amount: String?
        public var isSavedMeal: Bool
        public var source: Source
        /// One tap logs it without opening Nina: a saved meal, or a food eaten in the last four
        /// weeks (the app logs it at that amount). Else the tile opens Nina at the food.
        public var canLog: Bool

        public init(id: String, name: String, emoji: String, energy: Double?, amount: String? = nil, isSavedMeal: Bool = false,
                    source: Source, canLog: Bool) {
            self.id = id
            self.name = name
            self.emoji = emoji
            self.energy = energy.map { $0.isFinite ? max(0, $0) : 0 }
            self.amount = amount
            self.isSavedMeal = isSavedMeal
            self.source = source
            self.canLog = canLog && (isSavedMeal || amount != nil)
        }

        /// The link that opens it in the log sheet at `meal` (`NinaLink.log`).
        public func link(meal: String?) -> NinaLink {
            .log(item: id, meal: meal)
        }

        /// The item as a widget button logs it (`WidgetAction.Kind.logItem`) at `meal`.
        public func quickItem(meal: String?) -> TodaySnapshot.QuickItem {
            TodaySnapshot.QuickItem(id: id, name: name, emoji: emoji, energy: energy ?? 0, meal: meal, amount: amount,
                                    isSavedMeal: isSavedMeal, link: link(meal: meal).string)
        }
    }

    /// The list from its parts: favourites, then saved meals, then the most-logged foods – each
    /// item once (where it first appears), at most `limit`.
    public init(favorites: [Item], savedMeals: [Item], recent: [Item], updatedAt: Date, limit: Int = QuickLogList.limit) {
        var seen = Set<String>()
        var items: [Item] = []
        for item in favorites + savedMeals + recent where seen.insert(item.id).inserted {
            items.append(item)
            if items.count >= max(0, limit) { break }
        }
        self.init(updatedAt: updatedAt, items: items)
    }

    /// The item `id`; nil when it is no longer in the list (deleted in Nina).
    public func item(_ id: String) -> Item? {
        items.first { $0.id == id }
    }

    /// The widget's tiles when the person picked none: the first `count`.
    public func defaultItems(count: Int = 4) -> [Item] {
        Array(items.prefix(max(0, count)))
    }

    /// Equal apart from when it was made (nothing to write, no widget reload).
    public func hasSameContent(as other: QuickLogList?) -> Bool {
        guard let other else { return false }
        return items == other.items
    }

    /// Made-up items for the widget gallery and the placeholder.
    public static let placeholder = QuickLogList(updatedAt: Date(timeIntervalSince1970: 0), items: [
        Item(id: "recipe:00000000-0000-0000-0000-0000000000A1", name: "Protein shake", emoji: "🥤", energy: 180,
             isSavedMeal: true, source: .favorite, canLog: true),
        Item(id: "usda:14209", name: "Coffee", emoji: "☕️", energy: 5, amount: "1 cup", source: .favorite, canLog: true),
        Item(id: "usda:09003", name: "Apple", emoji: "🍎", energy: 95, amount: "1 medium", source: .recent, canLog: true),
        Item(id: "recipe:00000000-0000-0000-0000-0000000000A2", name: "Overnight oats", emoji: "🥣", energy: 410,
             isSavedMeal: true, source: .savedMeal, canLog: true),
    ])
}

// MARK: - The most-logged foods

extension QuickLogList {
    /// One eaten diary entry as the list counts it.
    public struct Logged: Equatable, Sendable {
        public var ref: String
        public var name: String
        public var emoji: String
        public var energy: Double
        /// The amount as written ("150 g").
        public var amount: String
        public var time: Date

        public init(ref: String, name: String, emoji: String, energy: Double, amount: String, time: Date) {
            self.ref = ref
            self.name = name
            self.emoji = emoji
            self.energy = energy
            self.amount = amount
            self.time = time
        }
    }

    /// The foods logged most often among `logged` (entries of saved meals left out by the caller),
    /// most first (the latest use breaks a tie), each at its latest amount, at most `limit`.
    public static func mostLogged(_ logged: [Logged], limit: Int = QuickLogList.recentLimit) -> [Item] {
        var counts: [String: Int] = [:]
        var latest: [String: Logged] = [:]
        for entry in logged where !entry.ref.isEmpty {
            counts[entry.ref, default: 0] += 1
            if let known = latest[entry.ref], known.time >= entry.time { continue }
            latest[entry.ref] = entry
        }
        let ranked = latest.values.sorted { (a: Logged, b: Logged) -> Bool in
            let left = counts[a.ref] ?? 0, right = counts[b.ref] ?? 0
            if left != right { return left > right }
            if a.time != b.time { return a.time > b.time }
            return a.ref < b.ref
        }
        return ranked.prefix(max(0, limit)).map { (entry: Logged) -> Item in
            Item(id: entry.ref, name: entry.name, emoji: entry.emoji, energy: entry.energy, amount: entry.amount,
                 source: .recent, canLog: true)
        }
    }

    /// A food's tile from its latest eaten entry (nil: not eaten lately – the tile opens Nina).
    public static func food(ref: String, name: String, emoji: String, latest: Logged?, source: Source) -> Item {
        guard let latest else {
            return Item(id: ref, name: name, emoji: emoji, energy: nil, source: source, canLog: false)
        }
        return Item(id: ref, name: name, emoji: emoji, energy: latest.energy, amount: latest.amount, source: source, canLog: true)
    }
}
