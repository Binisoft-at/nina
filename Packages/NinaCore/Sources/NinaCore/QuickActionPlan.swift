import Foundation

/// The Home Screen quick actions (touch and hold Nina's icon, iPhone and iPad): at most four, each
/// a nina:// link the app opens (`NinaLink`). Set again whenever Nina goes to the background, so
/// they follow the time of day and what was logged:
/// 1. **Log Food** – "Lunch now": the log sheet; the meal is chosen when it opens, so a subtitle
///    that went stale never logs to the wrong meal.
/// 2. **Log <your usual>** of the meal of the hour while it is still empty ("Log Overnight Oats" –
///    "Your usual breakfast · 420 kcal"): a saved meal is logged at once (Undo in the message), a
///    food opens its amount page. Without one: **Search**.
/// 3. **Add Water** – "250 ml": a glass (your glass size) with Undo in the message.
/// 4. **Weigh In** while the plan is set up and there's no morning weigh-in yet, else **Quick
///    Calories**.
public enum QuickActionPlan {
    /// One quick action.
    public struct Item: Equatable, Hashable, Sendable, Identifiable {
        /// The shortcut item's type ("log", "usual", "search", "water", "weigh", "quick").
        public var type: String
        public var title: String
        public var subtitle: String?
        /// An SF Symbol.
        public var symbol: String
        public var link: NinaLink

        public init(type: String, title: String, subtitle: String? = nil, symbol: String, link: NinaLink) {
            self.type = type
            self.title = title
            self.subtitle = subtitle
            self.symbol = symbol
            self.link = link
        }

        public var id: String { type }
    }

    /// The most quick actions Nina offers (iOS shows four).
    public static let maximum = 4

    /// The quick actions. `meal`: the meal of the hour (its id and name); `usual`: its usual while
    /// it is still empty (nil: none, or something is logged there already); `glass` in ml;
    /// `weighInDue`: the plan is set up and today's morning weigh-in is missing. `energy` writes
    /// kcal ("420 kcal").
    public static func items(meal: MealSlot, usual: NextUp.Usual?, glass: Double, weighInDue: Bool,
                             energy: (Double) -> String = NextUp.kcal) -> [Item] {
        var items: [Item] = []
        items.append(Item(type: "log", title: "Log Food", subtitle: "\(meal.name) now", symbol: "fork.knife",
                          link: .add(meal: nil, day: nil, text: nil)))
        if let usual, !usual.name.trimmingCharacters(in: .whitespaces).isEmpty {
            let detail = ["Your usual \(meal.name.lowercased())", usual.amount, energy(usual.energy)]
                .compactMap { $0 }.filter { !$0.isEmpty }
            let ref = FoodRef(usual.item)
            let link: NinaLink
            if usual.isSavedMeal, ref.kind == .recipe, let id = ref.uuid {
                link = .savedMeal(id: id.uuidString, meal: meal.id)
            } else {
                link = .log(item: usual.item, meal: meal.id)
            }
            items.append(Item(type: "usual", title: "Log " + usual.name, subtitle: detail.joined(separator: " · "),
                              symbol: usual.isSavedMeal ? "takeoutbag.and.cup.and.straw" : "plus.circle", link: link))
        } else {
            items.append(Item(type: "search", title: "Search", subtitle: "Foods and meals", symbol: "magnifyingglass",
                              link: .search))
        }
        let glassText = glass > 0 ? DisplayNumber.grouped(glass) + " ml" : nil
        items.append(Item(type: "water", title: "Add Water", subtitle: glassText, symbol: "drop.fill", link: .water(ml: nil)))
        if weighInDue {
            items.append(Item(type: "weigh", title: "Weigh In", subtitle: "Morning weigh-in", symbol: "scalemass",
                              link: .weigh(value: nil, check: false)))
        } else {
            items.append(Item(type: "quick", title: "Quick Calories", subtitle: "Just the kcal", symbol: "flame",
                              link: .quick))
        }
        return Array(items.prefix(maximum))
    }
}
