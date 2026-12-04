import Foundation

/// An SF Symbol for a day type, for the places where an emoji can't be shown in colour: the Lock
/// Screen and tinted Home Screen widgets, and tinted watch faces render emoji grey, so they show
/// the symbol instead ("🎾 Tennis" → `figure.tennis`). The type's own emoji decides; a type without
/// one is matched by its name, the same words `CoachPlan.DayType.suggestedEmoji` knows.
public enum DayTypeSymbol {
    /// The symbol for a day type without a better match.
    public static let fallback = "calendar"
    /// The symbol for "no day type" on the Today faces (Nina's own: food).
    public static let food = "fork.knife"

    /// Emoji (without the variation selector) → symbol.
    private static let table: [String: String] = [
        "🎾": "figure.tennis",
        "🏸": "figure.badminton",
        "🏋": "dumbbell.fill",
        "💪": "dumbbell.fill",
        "🛋": "sofa.fill",
        "😴": "bed.double.fill",
        "🏃": "figure.run",
        "🏊": "figure.pool.swim",
        "🚴": "figure.outdoor.cycle",
        "🥾": "figure.hiking",
        "⛷": "figure.skiing.downhill",
        "⚽": "figure.soccer",
        "🧘": "figure.yoga",
        "🚶": "figure.walk",
        "🧗": "figure.climbing",
        "🏀": "figure.basketball",
        "🥊": "figure.boxing",
    ]

    /// The day type's symbol: from its emoji, else from its name, else `fallback`. nil when there
    /// is no day type (both empty or nil).
    public static func symbol(emoji: String?, name: String?) -> String? {
        let emoji = (emoji ?? "").trimmingCharacters(in: .whitespaces)
        let name = (name ?? "").trimmingCharacters(in: .whitespaces)
        guard !emoji.isEmpty || !name.isEmpty else { return nil }
        if let symbol = table[plain(emoji)] { return symbol }
        let suggested = CoachPlan.DayType.suggestedEmoji(for: name)
        return table[plain(suggested)] ?? fallback
    }

    /// The emoji without variation selectors and skin tones, so "🏋️" and "🏋" match.
    static func plain(_ emoji: String) -> String {
        let kept = emoji.unicodeScalars.filter { scalar in
            scalar.value != 0xFE0F && scalar.value != 0xFE0E && !(0x1F3FB...0x1F3FF).contains(scalar.value)
                && scalar.value != 0x200D && scalar.value != 0x2640 && scalar.value != 0x2642
        }
        return String(String.UnicodeScalarView(kept))
    }
}
