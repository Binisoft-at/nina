import Foundation

/// What the watch does with a nina:// link (round 7: a tap on a watch complication or widget, a
/// Shortcut): the same links as the iPhone (`NinaLink`), each mapped to what the watch can do –
/// its three pages, a glass of water, the weigh-in, a daily check, the day type. What only the
/// iPhone has (the barcode camera, Import, Settings, the plan editor) opens the closest page.
public enum WatchLinkAction: Equatable, Sendable {
    /// The Today page.
    case today
    /// The Log page, on `meal` (nil: the meal of the hour).
    case log(meal: String?)
    /// What dictation would have understood ("2 eggs and a toast"), to confirm on `meal`.
    case confirm(text: String, meal: String?)
    /// One food's or saved meal's amount (`FoodRef` raw value), on `meal`.
    case logItem(item: String, meal: String?)
    /// Water: `milliliters` (nil: the glass from Settings).
    case water(milliliters: Double?)
    /// The weigh-in with the Digital Crown.
    case weighIn
    /// The Coach page (the tape, the check-in and the review stay on the iPhone; the page shows
    /// the tiles and the pace).
    case coach
    /// A daily check of today set to `state` (nil: open again).
    case check(id: String, state: CheckState?)
    /// Today's day type (nil: back to the schedule).
    case dayType(id: String?)

    /// The action for a link; nil or a link the watch can't use opens Today. Water that isn't an
    /// amount ("abc", "-250") adds nothing.
    public static func action(for link: NinaLink?) -> WatchLinkAction {
        guard let link else { return .today }
        switch link {
        case .today, .importCSV, .settings, .foods, .search, .ask, .call:
            return .today
        case .score:
            // The score's detail lives on the iPhone; the watch shows its Today page.
            return .today
        case .savedMeal(_, let meal):
            // A saved meal is logged on the iPhone; the watch opens its Log page for that meal.
            return .log(meal: meal)
        case .add(let meal, _, let text):
            if let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                return .confirm(text: text, meal: meal)
            }
            return .log(meal: meal)
        case .log(let item, let meal):
            return .logItem(item: item, meal: meal)
        case .quick, .scan:
            return .log(meal: nil)
        case .photo(let meal, _):
            // No camera on the watch: the Log page for that meal.
            return .log(meal: meal)
        case .water(let ml):
            guard let ml else { return .water(milliliters: nil) }
            guard let amount = WaterAmount.parse(ml) else { return .today }
            return .water(milliliters: amount)
        case .weigh:
            return .weighIn
        case .measure, .checkIn, .plan, .progress, .review:
            return .coach
        case .dayType(let id):
            return .dayType(id: id)
        case .check(let id, let state):
            guard let id, !id.isEmpty else { return .today }
            return .check(id: id, state: state)
        }
    }

    /// The page it ends on: "today", "log" or "coach" (`WatchPage`'s raw values).
    public var page: String {
        switch self {
        case .today, .water, .dayType: "today"
        case .log, .confirm, .logItem: "log"
        case .weighIn, .coach, .check: "coach"
        }
    }
}
