import Foundation

/// The notification after a workout (Settings → Apple Health → Body → Workouts suggest the day
/// type): "🎾 Tennis workout found" – "Make today a tennis day? 2,600 kcal instead of 2,200 kcal –
/// today's targets follow it.", with Make It Tennis and Not Now right in the banner. The same
/// suggestion as Today's card (`HealthWorkouts.suggestion`): answering on one surface answers it
/// everywhere (the day type is a `DayMark`; Not Now is the card's "Later"). Each suggestion is
/// announced once on this device (`notified`, device-only), never in the quiet hours (it waits for
/// the morning), and a delivered one leaves once the day type is picked or the day is over.
public enum WorkoutNudge {
    /// The notification's id prefix ("nina.workout.<suggestion key>").
    public static let idPrefix = "nina.workout."
    /// Its category per day type ("nina.workout.<type id>"): Make It <Type> and Not Now.
    public static let categoryPrefix = "nina.workout."
    /// Not Now's action id (Make It … is the coach's "daytype:<id>", `makeItAction`).
    public static let notNowAction = "workout.notnow"
    /// No banner from 22:00 to 7:00: it comes at 7:00.
    public static let quietStart = 22 * 60
    public static let quietEnd = 7 * 60
    /// Announced suggestions are remembered this long.
    public static let keepDays = 7

    /// The notification id of a suggestion key ("workout.2030-01-07.tennis").
    public static func id(key: String) -> String { idPrefix + key }

    /// The category of a day type.
    public static func category(typeID: String) -> String { categoryPrefix + typeID }

    /// "Make It Tennis"'s action id: the coach's day-type button (`CoachReminders.command` reads it).
    public static func makeItAction(typeID: String) -> String { CoachReminders.dayTypePrefix + typeID }

    /// The suggestion key of a notification id; nil for another id.
    public static func key(id: String) -> String? {
        guard id.hasPrefix(idPrefix) else { return nil }
        let key = String(id.dropFirst(idPrefix.count))
        return key.isEmpty ? nil : key
    }

    /// The day of a suggestion key ("workout.2030-01-07.tennis" → 7 Jan 2030).
    public static func day(key: String) -> DayKey? {
        let parts = key.split(separator: ".", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count >= 2, parts[0] == "workout" else { return nil }
        return DayKey(String(parts[1]))
    }

    /// Whether to announce `key` now: not announced on this device before, not put off with
    /// "Later" on Today (`dismissed`).
    public static func shouldNotify(key: String, notified: [String: Date], dismissed: Set<String> = []) -> Bool {
        notified[key] == nil && !dismissed.contains(key)
    }

    /// When the banner comes, as minutes on the clock: nil for now; 7:00 in the quiet hours
    /// (`deliverNextDay` is then true when 7:00 is tomorrow's).
    public static func delivery(nowMinutes: Int, quietStart: Int = WorkoutNudge.quietStart,
                                quietEnd: Int = WorkoutNudge.quietEnd) -> (minutes: Int, nextDay: Bool)? {
        let now = ((nowMinutes % 1440) + 1440) % 1440
        if now >= quietStart { return (quietEnd, true) }
        if now < quietEnd { return (quietEnd, false) }
        return nil
    }

    /// The announced keys without those older than `keepDays`.
    public static func pruned(_ notified: [String: Date], now: Date, keepDays: Int = WorkoutNudge.keepDays) -> [String: Date] {
        let oldest = now.addingTimeInterval(-Double(keepDays) * 86_400)
        return notified.filter { $0.value >= oldest }
    }

    /// A delivered notification still stands: its day is today, today still follows its default day
    /// type (none other was picked – by the notification, Today or Siri) and it wasn't put off with
    /// "Later".
    public static func stands(key: String, today: DayKey, followsDefault: Bool, dismissed: Set<String> = []) -> Bool {
        day(key: key) == today && followsDefault && !dismissed.contains(key)
    }

    // MARK: Texts

    /// "🎾 Tennis workout found".
    public static func title(_ suggestion: WorkoutSuggestion) -> String {
        let emoji = suggestion.emoji.trimmingCharacters(in: .whitespaces)
        return (emoji.isEmpty ? "" : emoji + " ") + suggestion.found
    }

    /// "Make today a tennis day? 2,600 kcal instead of 2,200 kcal – today's targets follow it."
    /// `current`: today's kcal now (nil or the same: the kcal part is left out); `energy` writes
    /// kcal ("2,600 kcal").
    public static func body(_ suggestion: WorkoutSuggestion, current: Double?, energy: (Double) -> String) -> String {
        let question = "Make today a \(HealthWorkouts.dayName(suggestion.typeName))?"
        if let current, abs(current - suggestion.energy) >= 1 {
            return question + " \(energy(suggestion.energy)) instead of \(energy(current)) – today's targets follow it."
        }
        return question + " Today's targets follow it."
    }

    /// The button: "Make It Tennis" ("Make It Rest Day").
    public static func actionTitle(typeName: String) -> String {
        let name = typeName.trimmingCharacters(in: .whitespacesAndNewlines)
        return "Make It " + (name.isEmpty ? "a Workout Day" : name)
    }
}
