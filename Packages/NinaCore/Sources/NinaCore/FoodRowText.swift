import Foundation

/// The second line of a food row (round 7): "Brand · 1 medium (118 g)". The food's other name –
/// the other language's ("Banane" next to "Banana") or an Austrian one ("Paradeiser") – shows only
/// when the search found the food by it, not on every row: it is the reason the row is there, and
/// otherwise it only pushes the portion onto another line. Food detail and the portion page still
/// show it; VoiceOver still reads it (the row's value).
public enum FoodRowText {
    /// "Brand · alias · portion"; the alias only when `query` matches it and not `name`.
    /// - Parameters:
    ///   - brand: "" without one.
    ///   - name: the name the row shows.
    ///   - aliases: the food's other names, the most useful first (the other language's name, then
    ///     its aliases).
    ///   - portion: "1 medium (118 g)", "per serving".
    ///   - query: what was typed in the search field ("" = not searching).
    public static func detail(brand: String, name: String, aliases: [String], portion: String, query: String) -> String {
        var parts: [String] = []
        let brand = brand.trimmingCharacters(in: .whitespaces)
        if !brand.isEmpty { parts.append(brand) }
        if let alias = matchedAlias(name: name, aliases: aliases, query: query) { parts.append(alias) }
        if !portion.isEmpty { parts.append(portion) }
        return parts.joined(separator: " · ")
    }

    /// The first of `aliases` the search matched, when it didn't match `name` itself; nil while
    /// not searching.
    public static func matchedAlias(name: String, aliases: [String], query: String) -> String? {
        let words = SearchText.tokens(query)
        guard !words.isEmpty else { return nil }
        if matches(words, name) { return nil }
        let shown = SearchText.normalize(name)
        for alias in aliases where !alias.isEmpty && SearchText.normalize(alias) != shown {
            if matches(words, alias) { return alias }
        }
        return nil
    }

    /// Every typed word starts a word of `text` ("parad" → "Paradeiser") or, from three letters on,
    /// sits inside one ("milch" → "Vollmilch", as German compounds are searched).
    static func matches(_ words: [String], _ text: String) -> Bool {
        let tokens = SearchText.tokens(text)
        guard !tokens.isEmpty else { return false }
        return words.allSatisfy { (word: String) -> Bool in
            tokens.contains { (token: String) -> Bool in
                token.hasPrefix(word) || (word.count >= 3 && token.contains(word))
            }
        }
    }
}

extension FoodRecord {
    /// The food's other names for `FoodRowText`: the other language's name, then its aliases.
    public func otherNames(_ language: FoodLanguage) -> [String] {
        var names: [String] = []
        if let other = secondaryName(language) { names.append(other) }
        names.append(contentsOf: aliases)
        return names
    }

    /// A food row's second line for `query`: "Brand · portion", with the other name that matched.
    public func rowDetail(language: FoodLanguage, portion: String, query: String) -> String {
        FoodRowText.detail(brand: brand, name: displayName(language), aliases: otherNames(language),
                           portion: portion, query: query)
    }
}
