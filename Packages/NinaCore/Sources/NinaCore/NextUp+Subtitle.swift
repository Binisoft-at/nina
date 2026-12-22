import Foundation

// A next thing's subtitle where a line is short of room: a widget's row beside its ✓ cut
// "Dinner · Salmon, baked + 2 more · 577 kcal" to "Dinner · Salmon, baked + 2…" (the kcal and
// "more" gone), the watch's Up next took three lines at large text and squeezed the rings.

extension NextUp {
    /// The subtitle and shorter forms of it, longest first; a surface shows the first that fits.
    /// "Eaten as planned?" with its meal's emoji (the emoji says the meal): "Dinner · Salmon,
    /// baked + 2 more · 577 kcal", then "Salmon, baked + 2 more · 577 kcal", then "Salmon, baked
    /// + 2 more". Any other subtitle, or one without the meal's emoji, is its only form; no
    /// subtitle: no forms.
    public static func subtitleForms(_ subtitle: String?, kind: String, emoji: String?) -> [String] {
        guard let subtitle, !subtitle.isEmpty else { return [] }
        let parts = subtitle.components(separatedBy: subtitleSeparator)
        // [meal, food, kcal]: the meal's name only in front, the kcal only at the end.
        guard kind == "confirmPlanned", let emoji, !emoji.isEmpty, parts.count >= 3 else { return [subtitle] }
        let food = Array(parts.dropFirst())
        return [subtitle, food.joined(separator: subtitleSeparator), food.dropLast().joined(separator: subtitleSeparator)]
    }

    /// Between a subtitle's parts ("Dinner · Pasta · 650 kcal").
    static let subtitleSeparator = " · "
}

extension NextUp.Item {
    /// `NextUp.subtitleForms` of this item.
    public var subtitleForms: [String] {
        NextUp.subtitleForms(subtitle, kind: kind.name, emoji: emoji)
    }
}

extension TodaySnapshot.Next {
    /// `NextUp.subtitleForms` of this next thing (a widget's row).
    public var subtitleForms: [String] {
        NextUp.subtitleForms(subtitle, kind: kind, emoji: emoji)
    }
}
