import Foundation

/// The meal the watch's Log page logs to (round 7): the meal of the hour (`NinaStore.suggestedMeal`),
/// unless one was picked – by hand, by Up next's "Log Lunch" or a link – in the last 45 minutes.
/// Before, a meal picked once stayed for hours: the Log page opened at breakfast still said
/// Breakfast at dinner.
public enum MealChoice {
    /// A pick holds this long.
    public static let hold: TimeInterval = 45 * 60

    /// The meal to log to now. `picked`/`pickedAt`: the last pick and when; `suggested`: the meal of
    /// the hour; `known`: the person's meal ids (a pick no longer among them is dropped; nil: no
    /// check). A clock set back since the pick counts as no time.
    public static func current(picked: String?, pickedAt: Date?, suggested: String, now: Date, known: [String]? = nil) -> String {
        guard let picked, !picked.isEmpty, let pickedAt else { return suggested }
        if let known, !known.contains(picked) { return suggested }
        let age = now.timeIntervalSince(pickedAt)
        return age < hold ? picked : suggested
    }

    /// The pick still holds at `now`.
    public static func holds(pickedAt: Date?, now: Date) -> Bool {
        guard let pickedAt else { return false }
        return now.timeIntervalSince(pickedAt) < hold
    }
}
