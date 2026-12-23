import Foundation

// Round 9: how well a search hit matches what was typed – the log sheet's Return logs a food only
// when Nina really knows it (an exact or close match), and the suggestion strip shows only those.
// The strength comes from the query and the food's names alone: the usage, recency, favourite and
// own-food boosts that order the list never make a loose hit look close.

/// How well a food matches the query, from its names only (never usage or favourites).
public enum MatchStrength: Int, Comparable, Sendable {
    /// A hit in details, sides, brand, tags, parts or category, inside a word, a compound start
    /// ("Kürbis" in "Kürbiskerne") or a short typo.
    case loose
    /// Every word matches a name word well: the word itself, its plural, a prefix, the end of a
    /// compound ("milch" in "Vollmilch"), or one typo in a word of 5 letters or more.
    case close
    /// The whole name, an alias phrase ("Milch", "Paradeiser") or the other language's whole name.
    case exact

    public static func < (a: MatchStrength, b: MatchStrength) -> Bool { a.rawValue < b.rawValue }
}

extension FoodSearchIndex {
    /// A search hit with its boosted score and its strength.
    public struct Ranked: Equatable, Sendable {
        public let record: FoodRecord
        /// The boosted score `scored` sorts by.
        public let score: Double
        /// From the query and the entry only – never usage, favourites or own-food boosts.
        public let strength: MatchStrength

        public init(record: FoodRecord, score: Double, strength: MatchStrength) {
            self.record = record
            self.score = score
            self.strength = strength
        }
    }

    /// `scored`'s hits in `scored`'s order, each with its strength.
    public func ranked(_ query: String, usage: [FoodRef: FoodUsage] = [:], now: Date = Date(), limit: Int = 60,
                       matchingParts: Bool = true) -> [Ranked] {
        guard let prepared = Query(query) else { return [] }
        var buffers = SearchText.DistanceBuffers()
        return hits(prepared, usage: usage, now: now, limit: limit, matchingParts: matchingParts).map { hit in
            Ranked(record: hit.entry.record, score: hit.score,
                   strength: Self.strength(prepared, entry: hit.entry, buffers: &buffers))
        }
    }

    /// The strength of one food for a query (quick-add lines); nil when it doesn't match at all.
    public func strength(of ref: FoodRef, for query: String) -> MatchStrength? {
        guard let prepared = Query(query), let entry = entries.first(where: { $0.record.ref == ref }) else { return nil }
        var buffers = SearchText.DistanceBuffers()
        guard Self.score(prepared, entry: entry, matchingParts: true, buffers: &buffers) != nil else { return nil }
        return Self.strength(prepared, entry: entry, buffers: &buffers)
    }

    /// Name words that never name a food on their own ("Hirsebrei ohne Milch", "Hühnerfleisch mit
    /// Haut", "Müsli selbst gemacht"): never a compound's tail ("Ackerbohne" isn't "ohne").
    static let tailStopWords: Set<Token> = Set(
        ["ohne", "without", "haut", "skin", "natur", "plain", "gemacht", "made"].map(SearchText.scalars)
    )

    /// The last part of a German compound that is a food name on its own: "kürbiskernweckerl" →
    /// "weckerl" when an entry has that token. Longest suffix of ≥ 4 letters starting at index ≥ 3
    /// (normalised: lower case, umlauts folded), never one of `tailStopWords`. nil if none.
    public func compoundTail(_ word: String) -> String? {
        guard let token = SearchText.tokens(word).last else { return nil }
        let scalars = SearchText.scalars(token)
        let shortest = 4, firstStart = 3
        guard scalars.count >= firstStart + shortest else { return nil }
        var names = Set<Token>()
        for entry in entries {
            for list in [entry.primary, entry.details, entry.secondary, entry.aliases] {
                for name in list where name.count >= shortest { names.insert(name) }
            }
        }
        for start in firstStart...(scalars.count - shortest) {
            let tail = Array(scalars[start...])
            if names.contains(tail), !Self.tailStopWords.contains(tail) {
                var text = String.UnicodeScalarView()
                for value in tail { if let scalar = Unicode.Scalar(value) { text.append(scalar) } }
                return String(text)
            }
        }
        return nil
    }

    /// The rules of `MatchStrength` for one entry.
    static func strength(_ query: Query, entry: Entry, buffers: inout SearchText.DistanceBuffers) -> MatchStrength {
        // The three whole-name conditions that add +1.0 in `score`.
        if entry.primaryJoined == query.joined { return .exact }
        if !entry.aliasPhrases.isEmpty, entry.aliasPhrases.contains(query.joinedText) { return .exact }
        if !entry.secondaryJoined.isEmpty, entry.secondaryJoined == query.joined { return .exact }
        for word in query.words {
            guard isClose(word, in: entry.primary, buffers: &buffers)
                    || isClose(word, in: entry.secondary, buffers: &buffers)
                    || isClose(word, in: entry.aliases, buffers: &buffers) else { return .loose }
        }
        return .close
    }

    /// One query word matches one of the name words well enough to be close (each word judged on
    /// its own, unweighted, with `bestMatch`'s qualities).
    static func isClose(_ word: Word, in tokens: [Token], buffers: inout SearchText.DistanceBuffers) -> Bool {
        for token in tokens {
            let quality = bestMatch(word, in: [token], floor: 0, buffers: &buffers)
            if qualityIsClose(quality, letters: word.count) { return true }
        }
        return false
    }

    /// `bestMatch`'s quality → close: 0.75 or more (the word, its plural, a prefix, a compound's
    /// end), but never a compound start (0.65); a typo (0.4) only in a word of 5 letters or more; a
    /// word of 1–2 letters only when it is the whole name word.
    static func qualityIsClose(_ quality: Double, letters: Int) -> Bool {
        if letters <= 2 { return quality == 1 }
        if quality == 0.65 { return false }
        if quality >= 0.75 { return true }
        return quality == 0.4 && letters >= 5
    }
}

/// The log sheet's suggestions: the strong hits (exact and close, in the boosted order) first – the
/// first is what Return logs – then a few loose ones under "Other foods".
public enum SuggestionCut {
    public struct Cut: Equatable, Sendable {
        /// Exact and close hits, boosted order.
        public var strong: [FoodSearchIndex.Ranked]
        /// Loose hits, capped.
        public var other: [FoodSearchIndex.Ranked]
        /// What Return logs (nil: nothing strong).
        public var returnDefault: FoodSearchIndex.Ranked? { strong.first }

        public init(strong: [FoodSearchIndex.Ranked] = [], other: [FoodSearchIndex.Ranked] = []) {
            self.strong = strong
            self.other = other
        }
    }

    /// Loose hits shown when there are strong ones …
    public static let otherWithStrong = 8
    /// … and when there are none.
    public static let otherWithoutStrong = 3

    public static func cut(_ ranked: [FoodSearchIndex.Ranked]) -> Cut {
        let strong = ranked.filter { $0.strength >= .close }
        let loose = ranked.filter { $0.strength == .loose }
        let cap = strong.isEmpty ? otherWithoutStrong : otherWithStrong
        return Cut(strong: strong, other: Array(loose.prefix(cap)))
    }

    /// A cut with nothing at all for a German compound ("Kürbiskernstangerl"): the hits for its
    /// last part (`FoodSearchIndex.compoundTail`, "stangerl") as "Other foods" – only those exact or
    /// close for the tail (never "Semmelbrösel" for "semmel"), each one loose for the whole word,
    /// so Return goes to Nina or Create and never logs the tail's food for the whole word. At most
    /// `otherWithoutStrong`. Any other cut stays.
    public static func withCompoundTail(_ cut: Cut, tail: [FoodSearchIndex.Ranked]) -> Cut {
        guard cut.strong.isEmpty, cut.other.isEmpty else { return cut }
        let loose = tail.filter { $0.strength >= .close }.prefix(otherWithoutStrong).map { hit in
            FoodSearchIndex.Ranked(record: hit.record, score: hit.score, strength: .loose)
        }
        return Cut(strong: [], other: Array(loose))
    }
}
