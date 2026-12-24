import Foundation

// Round 9: what Nina quick log says it did – the toast's headline, the meal row's short line and
// one row per food ("✦ Estimate · New", "Yours", "Built-in", "Saved meal"). Built only from what
// was saved, so it never claims more than the diary holds.

extension AIQuickLog {
    /// One food as saved.
    public struct Logged: Equatable, Sendable {
        public enum Kind: String, Sendable { case yours, builtIn, savedMeal, new }

        /// The food's name in the food-name language.
        public var name: String
        public var kind: Kind
        /// kcal of the entry.
        public var energy: Double
        /// "1 piece (80 g)".
        public var amountText: String
        /// A new food's values per 100 g or ml.
        public var per100Energy: Double?
        public var per100Protein: Double?
        /// The meal already held the same food: kept both, with Remove.
        public var isRepeat: Bool
        public var entryID: String
        public var foodID: String?
        /// The meal's name ("Lunch"), for "Already at Lunch – kept both".
        public var mealName: String
        /// A drink or a soup: a new food's values are per 100 ml, not per 100 g.
        public var isLiquid: Bool

        public init(name: String, kind: Kind, energy: Double, amountText: String, per100Energy: Double? = nil,
                    per100Protein: Double? = nil, isRepeat: Bool = false, entryID: String, foodID: String? = nil,
                    mealName: String, isLiquid: Bool = false) {
            self.name = name
            self.kind = kind
            self.energy = energy
            self.amountText = amountText
            self.per100Energy = per100Energy
            self.per100Protein = per100Protein
            self.isRepeat = isRepeat
            self.entryID = entryID
            self.foodID = foodID
            self.mealName = mealName
            self.isLiquid = isLiquid
        }
    }

    public struct Report: Equatable, Sendable {
        public struct Row: Equatable, Sendable, Identifiable {
            public var id: String
            /// "✦ Estimate · New", "Yours", "Built-in", "Saved meal".
            public var tag: String
            public var title: String
            /// "260 kcal · P 5 g per 100 g · 1 piece (120 g)" ("per 100 ml" for a drink), "2 pieces (100 g) · 143 kcal",
            /// "Already at Lunch – kept both".
            public var detail: String
            public var entryID: String?
            public var foodID: String?
            public var isRepeat: Bool

            public init(id: String, tag: String, title: String, detail: String, entryID: String? = nil,
                        foodID: String? = nil, isRepeat: Bool = false) {
                self.id = id
                self.tag = tag
                self.title = title
                self.detail = detail
                self.entryID = entryID
                self.foodID = foodID
                self.isRepeat = isRepeat
            }
        }

        /// "Nina added Kürbiskernweckerl (new) and 2 eggs to yesterday's Dinner · 412 kcal".
        public var headline: String
        /// "Nina added 2 foods to yesterday's Dinner".
        public var short: String
        public var rows: [Row]
        /// "5 kg pasta – more than 3,000 g".
        public var leftOut: [String]
        public var note: String
        /// For "Open in Ask Nina": what quick log already logged.
        public var chatNote: String
        /// kcal of everything saved.
        public var energy: Double

        public init(headline: String, short: String, rows: [Row] = [], leftOut: [String] = [], note: String = "",
                    chatNote: String = "", energy: Double = 0) {
            self.headline = headline
            self.short = short
            self.rows = rows
            self.leftOut = leftOut
            self.note = note
            self.chatNote = chatNote
            self.energy = energy
        }
    }

    /// The report of one quick log. `destination`: the app's wording ("to yesterday's Dinner");
    /// `planned`: the entries are planned ("Nina planned …"); `energy`/`number`: the app's formatters.
    public static func report(_ logged: [Logged], leftOut: [String], note: String, destination: String,
                              planned: Bool, energy: (Double) -> String, number: (Double) -> String) -> Report {
        let verb = planned ? "Nina planned" : "Nina added"
        let place = destination.trimmingCharacters(in: .whitespaces)
        let total = logged.reduce(0) { $0 + max(0, $1.energy) }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !logged.isEmpty else {
            let headline = planned ? "Nothing was planned" : "Nothing was added"
            return Report(headline: headline, short: headline, leftOut: leftOut, note: trimmedNote,
                          chatNote: chatNote([], leftOut: leftOut, place: place, verb: verb, energy: energy), energy: 0)
        }
        let names = logged.map { $0.kind == .new ? "\($0.name) (new)" : $0.name }
        let listed: String
        if names.count > 3 {
            listed = names.prefix(2).joined(separator: ", ") + " and \(names.count - 2) more"
        } else {
            listed = list(names)
        }
        let headline = joined(verb, listed, place) + " · " + energy(total)
        let short = joined(verb, logged.count == 1 ? logged[0].name : "\(logged.count) foods", place)
        let rows = logged.enumerated().map { index, item in
            Report.Row(id: item.entryID.isEmpty ? "row\(index)" : item.entryID, tag: tag(item.kind), title: item.name,
                       detail: detail(item, energy: energy, number: number),
                       entryID: item.entryID.isEmpty ? nil : item.entryID, foodID: item.foodID, isRepeat: item.isRepeat)
        }
        return Report(headline: headline, short: short, rows: rows, leftOut: leftOut, note: trimmedNote,
                      chatNote: chatNote(logged, leftOut: leftOut, place: place, verb: verb, energy: energy), energy: total)
    }

    static func tag(_ kind: Logged.Kind) -> String {
        switch kind {
        case .new: "✦ Estimate · New"
        case .yours: "Yours"
        case .builtIn: "Built-in"
        case .savedMeal: "Saved meal"
        }
    }

    static func detail(_ item: Logged, energy: (Double) -> String, number: (Double) -> String) -> String {
        if item.isRepeat { return "Already at \(item.mealName) – kept both" }
        if item.kind == .new, let per100 = item.per100Energy {
            var parts = [energy(per100)]
            // No-break spaces keep "P", the number and "g"/"ml" together and each dot with the part
            // before it, so a wrapped line never starts with "g" or "·" (as Ask Nina's proposal card).
            if let protein = item.per100Protein { parts.append("P\u{00A0}\(number(protein))\u{00A0}g") }
            let values = parts.joined(separator: "\u{00A0}· ") + (item.isLiquid ? " per 100\u{00A0}ml" : " per 100\u{00A0}g")
            return item.amountText.isEmpty ? values : values + "\u{00A0}· " + item.amountText
        }
        return item.amountText.isEmpty ? energy(item.energy) : "\(item.amountText) · \(energy(item.energy))"
    }

    /// "A", "A and B", "A, B and C".
    static func list(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }

    static func joined(_ parts: String...) -> String {
        parts.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// One plain paragraph for Ask Nina's chat, so it doesn't log the same food again.
    static func chatNote(_ logged: [Logged], leftOut: [String], place: String, verb: String,
                         energy: (Double) -> String) -> String {
        var sentences: [String] = []
        if logged.isEmpty {
            sentences.append("Quick log saved nothing.")
        } else {
            let items = logged.map { item -> String in
                var facts = [item.amountText, energy(item.energy)].filter { !$0.isEmpty }
                if item.kind == .new { facts.insert("new, estimated", at: 0) }
                return facts.isEmpty ? item.name : "\(item.name) (\(facts.joined(separator: ", ")))"
            }
            sentences.append("Quick log already saved this – \(joined(verb.replacingOccurrences(of: "Nina ", with: ""), place)): "
                + items.joined(separator: "; ") + ".")
        }
        if !leftOut.isEmpty { sentences.append("Left out: " + leftOut.joined(separator: "; ") + ".") }
        return sentences.joined(separator: " ")
    }
}
