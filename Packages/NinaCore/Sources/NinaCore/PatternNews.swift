import Foundation

/// Telling the person when a new pattern shows up (`NutritionPatterns`): the evening "Your day"
/// card names one pattern they haven't been told about yet – the strongest – until they open it,
/// close it with ✕ or look at the Patterns page (which tells them about all it shows).
///
/// What they were told is a set of keys, kept on the device (UserDefaults `storageKey`, never in
/// iCloud): a pattern's id plus its sign, because the same id can turn from good news into worth a
/// look ("Steady weekends" → "Weekends run higher") and that is news again. A key whose pattern is
/// gone is forgotten, so a pattern that goes away and comes back is news again – but only when the
/// patterns were really worked out: with too few days (`Result.isThin`) nothing is forgotten.
public enum PatternNews {
    /// The UserDefaults key of the stored set (`encoded`).
    public static let storageKey = "nina.patterns.told"

    /// "weekendEnergy+" for good news, "weekendEnergy-" for worth a look.
    public static func key(_ pattern: NutritionPatterns.Pattern) -> String {
        pattern.id + (pattern.isPositive ? "+" : "-")
    }

    /// Whether the person has been told about `pattern` (with this sign).
    public static func isTold(_ pattern: NutritionPatterns.Pattern, told: Set<String>) -> Bool {
        told.contains(key(pattern))
    }

    /// The pattern to tell about: the strongest one not told yet; on a tie worth a look before good
    /// news, then by id. nil when every pattern has been told.
    public static func news(patterns: [NutritionPatterns.Pattern], told: Set<String>) -> NutritionPatterns.Pattern? {
        patterns.filter { !isTold($0, told: told) }.min(by: ranksBefore)
    }

    /// The news of a result (nil when it is too thin to say anything).
    public static func news(result: NutritionPatterns.Result, told: Set<String>) -> NutritionPatterns.Pattern? {
        guard !result.isThin else { return nil }
        return news(patterns: result.all, told: told)
    }

    /// `told` without the keys of patterns that are no longer among `current`.
    public static func remembered(told: Set<String>, current: [NutritionPatterns.Pattern]) -> Set<String> {
        told.intersection(current.map(key))
    }

    /// `remembered(told:current:)` for a worked-out result; a thin one (too few days to look for
    /// patterns at all) keeps everything, so a few unlogged days don't make old patterns news again.
    public static func remembered(told: Set<String>, result: NutritionPatterns.Result) -> Set<String> {
        guard !result.isThin else { return told }
        return remembered(told: told, current: result.all)
    }

    /// `told` with `pattern` added (opened, or closed with ✕).
    public static func telling(_ pattern: NutritionPatterns.Pattern, told: Set<String>) -> Set<String> {
        told.union([key(pattern)])
    }

    /// What the Patterns page leaves: everything it shows told, the keys of gone patterns
    /// forgotten (a thin result changes nothing).
    public static func seen(_ result: NutritionPatterns.Result, told: Set<String>) -> Set<String> {
        guard !result.isThin else { return told }
        return remembered(told: told, current: result.all).union(result.all.map(key))
    }

    // MARK: Storing

    /// The set as a JSON array of strings, sorted ("[]" when empty).
    public static func encoded(_ told: Set<String>) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(told.sorted()), let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    /// The stored set; anything unreadable (or nothing stored yet) is "nothing told".
    public static func decoded(_ stored: String) -> Set<String> {
        guard let data = stored.data(using: .utf8), let keys = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(keys.filter { !$0.isEmpty })
    }

    // MARK: Order

    /// Stronger first; on a tie worth a look first, then by id.
    static func ranksBefore(_ a: NutritionPatterns.Pattern, _ b: NutritionPatterns.Pattern) -> Bool {
        if a.strength != b.strength { return a.strength > b.strength }
        if a.isPositive != b.isPositive { return !a.isPositive }
        return a.id < b.id
    }
}
