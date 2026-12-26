import Foundation

/// What the screens show of one day's nutrition score (round 10, wave 2): the row on Your day's
/// card and detail and on Insights, the ring, the score sheet's header, its three groups with every
/// part, the parts that weren't judged and why, and the alcohol line. Built from the
/// `NutritionScore` alone, so every place says the same; the words are `NutritionScoreCopy`'s.
/// A day without a score never shows as 0: its ring is an empty track without a number.
public enum NutritionScoreDisplay {
    // MARK: Ring

    /// The score's ring: the number of 100 as an arc, dashed while today's score still changes.
    public struct Ring: Equatable, Sendable {
        /// 0–100; nil: no score – an empty track and a dash, never 0.
        public var value: Int?
        /// Today's score so far: drawn dashed.
        public var isRunning: Bool

        public init(value: Int?, isRunning: Bool = false) {
            self.value = value.map { min(100, max(0, $0)) }
            self.isRunning = value != nil && isRunning
        }

        public init(_ score: NutritionScore) {
            self.init(value: score.shownValue, isRunning: score.state == .soFar)
        }

        /// How much of the ring is drawn, 0–1 (0 without a score).
        public var fraction: Double { Double(value ?? 0) / 100 }

        /// The number in the middle: "74"; "–" without a score.
        public var text: String { value.map(String.init) ?? "\u{2013}" }

        /// For VoiceOver: "74 of 100", "68 of 100 so far", "no score".
        public var spoken: String {
            guard let value else { return "no score" }
            return isRunning ? "\(value) of 100 so far" : "\(value) of 100"
        }
    }

    // MARK: Row

    /// One row: the ring, the title and one more line.
    public struct Row: Equatable, Sendable {
        public var ring: Ring
        /// "Nutrition score 74 · Good", "Nutrition score 68 so far", "Not scored – nothing logged"
        /// ("74 · Good", "68 so far" unnamed).
        public var title: String
        /// The most room ("Fiber: 16 g – …"), or what would bring a score.
        public var detail: String?
        /// No score: the row reads quieter.
        public var isQuiet: Bool
        /// The whole row for VoiceOver.
        public var spoken: String
    }

    /// `named: false` under a title that already names the score (Insights' card); VoiceOver
    /// still hears "Nutrition score".
    public static func row(_ score: NutritionScore, named: Bool = true) -> Row {
        let title = NutritionScoreCopy.rowTitle(score, named: named)
        let detail = NutritionScoreCopy.rowDetail(score)
        return Row(ring: Ring(score), title: title, detail: detail, isQuiet: score.shownValue == nil,
                   spoken: spoken([NutritionScoreCopy.rowTitle(score), detail]))
    }

    // MARK: Header

    /// The sheet's top: the big ring, the word next to it, what the number is, the most room.
    public struct Header: Equatable, Sendable {
        public var ring: Ring
        /// "Good", "Good so far", "Not yet", "Not scored".
        public var title: String
        /// "The whole day counts – this is its final score.", or why there is no score.
        public var lines: [String]
        /// "Fiber: 16 g – beans, oats … lift it"; nil when nothing has room worth a tip.
        public var room: String?
        /// "Add What's Missing": no score because too little (or nothing) is logged, or today not yet.
        public var offersLog: Bool
        public var spoken: String
    }

    public static func header(_ score: NutritionScore) -> Header {
        let title = NutritionScoreCopy.headerTitle(score)
        let lines = NutritionScoreCopy.headerLines(score)
        let room = score.shownValue != nil ? NutritionScoreCopy.roomLine(score) : nil
        let offersLog: Bool
        switch score.state {
        case .notYet, .notScored(.tooLittleLogged), .notScored(.nothingLogged): offersLog = true
        default: offersLog = false
        }
        let ring = Ring(score)
        let roomText = room.map { NutritionScoreCopy.roomTitle + ": " + $0 }
        return Header(ring: ring, title: title, lines: lines, room: room, offersLog: offersLog,
                      spoken: spoken([NutritionScoreCopy.scoreName + (ring.value == nil ? "" : " " + ring.spoken), title] + lines + [roomText]))
    }

    /// Whether "Add What's Missing" can open Log Food on `day`: only for a day Log Food can log
    /// to (`LogTarget.pastLimit` days back at most) – an older day would open on another one.
    public static func canLog(on day: DayKey, today: DayKey, calendar: Calendar = .current) -> Bool {
        day <= today && day >= today.adding(days: -LogTarget.pastLimit, calendar: calendar)
    }

    // MARK: Groups

    /// A part on the sheet: judged (points, value, tip) or not (why).
    public struct PartRow: Equatable, Sendable, Identifiable {
        public var id: NutritionScore.PartID
        public var title: String
        /// "7 of 12"; nil when the part isn't judged.
        public var points: String?
        /// Points earned of the part's points, 0–1; nil when the part isn't judged.
        public var fraction: Double?
        /// What was measured: "22 g", "11 % of calories".
        public var value: String?
        /// A second line for the parts that have one: the low and unknown vitamins and minerals,
        /// or the food groups that would add one to the day.
        public var detail: String?
        /// The tip, when the part has room worth one.
        public var tip: String?
        /// Why it isn't in the day's score: "rest day".
        public var notJudged: String?
        /// The ⓘ: what the part looks at, the line for all points, the source.
        public var about: String
        public var spoken: String

        public var isJudged: Bool { points != nil }
    }

    /// One of the three groups: "Your plan", "Food quality", "This week's foods".
    public struct Section: Equatable, Sendable, Identifiable {
        public var id: NutritionScore.Group
        public var title: String
        /// "31 of 40" over the judged parts; nil when none is.
        public var points: String?
        /// The judged parts first (in their order), then the ones left out.
        public var rows: [PartRow]
        /// Nothing in the group is judged: the commonest reason, said once ("These count once the
        /// day is over."); `rows` then holds only the parts left out for another reason.
        public var note: String?
        /// Your plan while the day runs: what is left of its targets ("820 kcal and 45 g protein left").
        public var footer: String?
    }

    /// The groups, in order. A day the engine didn't judge at all (nothing or too little logged,
    /// marked incomplete, a day ahead, today before its score) has none.
    public static func sections(_ score: NutritionScore) -> [Section] {
        guard !score.parts.isEmpty || !score.notJudged.isEmpty else { return [] }
        return NutritionScore.Group.allCases.compactMap { group in
            section(group, score: score)
        }
    }

    static func section(_ group: NutritionScore.Group, score: NutritionScore) -> Section? {
        let judged = score.parts.filter { $0.id.group == group }
        let skipped = score.notJudged.filter { $0.id.group == group }
        guard !judged.isEmpty || !skipped.isEmpty else { return nil }
        var note: String?
        var shownSkips = skipped
        if judged.isEmpty, let common = commonest(skipped.map(\.reason)) {
            note = NutritionScoreCopy.groupSkip(common)
            shownSkips = skipped.filter { $0.reason != common }
        }
        let rows = judged.map { partRow($0, of: score) } + shownSkips.map(skippedRow)
        let earned = judged.map(\.points).reduce(0, +)
        let maximum = judged.map(\.maxPoints).reduce(0, +)
        let footer = group == .plan && score.state == .soFar ? NutritionScoreCopy.leftLine(score.left) : nil
        return Section(id: group, title: NutritionScoreCopy.title(group),
                       points: judged.isEmpty ? nil : NutritionScoreCopy.groupPoints(earned, of: maximum),
                       rows: rows, note: note, footer: footer)
    }

    /// The reason most parts share (ties: the first part's).
    static func commonest(_ reasons: [NutritionScore.Skip]) -> NutritionScore.Skip? {
        var best: NutritionScore.Skip?
        var bestCount = 0
        for reason in reasons {
            let count = reasons.filter { $0 == reason }.count
            if count > bestCount {
                best = reason
                bestCount = count
            }
        }
        return best
    }

    static func partRow(_ part: NutritionScore.Part, of score: NutritionScore) -> PartRow {
        let title = NutritionScoreCopy.title(part.id)
        let points = NutritionScoreCopy.points(part)
        let value = NutritionScoreCopy.value(part, of: score)
        let detail = NutritionScoreCopy.detail(part, of: score)
        let tip = part.roomKey.map { NutritionScoreCopy.room($0) }
        let fraction = part.maxPoints > 0 ? min(1, max(0, part.points / part.maxPoints)) : 0
        return PartRow(id: part.id, title: title, points: points, fraction: fraction, value: value, detail: detail, tip: tip,
                       notJudged: nil, about: NutritionScoreCopy.about(part.id),
                       spoken: spoken(["\(title), \(points) points", value, detail, tip]))
    }

    static func skippedRow(_ item: NutritionScore.NotJudged) -> PartRow {
        let title = NutritionScoreCopy.title(item.id)
        let reason = NutritionScoreCopy.skip(item.reason)
        return PartRow(id: item.id, title: title, points: nil, fraction: nil, value: nil, detail: nil, tip: nil, notJudged: reason,
                       about: NutritionScoreCopy.about(item.id), spoken: "\(title), not judged: \(reason).")
    }

    // MARK: Alcohol

    /// The alcohol deduction's row.
    public struct Alcohol: Equatable, Sendable {
        public var title: String
        /// "20 g".
        public var amount: String
        /// "−6 points".
        public var points: String
        public var about: String
        public var spoken: String
    }

    /// Only on a day with alcohol logged and a score it came off.
    public static func alcohol(_ score: NutritionScore) -> Alcohol? {
        guard score.shownValue != nil, score.alcoholGrams > 0 else { return nil }
        let amount = NutritionScoreCopy.alcoholAmount(score.alcoholGrams)
        let points = NutritionScoreCopy.alcoholPoints(score.alcoholPoints)
        return Alcohol(title: NutritionScoreCopy.alcoholTitle, amount: amount, points: points,
                       about: NutritionScoreCopy.aboutAlcohol,
                       spoken: "\(NutritionScoreCopy.alcoholTitle), \(amount), \(points.replacingOccurrences(of: "\u{2212}", with: "minus "))")
    }

    // MARK: Helpers

    /// Sentences for VoiceOver, each ending in a full stop.
    static func spoken(_ parts: [String?]) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.map { text in
            text.hasSuffix(".") || text.hasSuffix("?") ? text : text + "."
        }.joined(separator: " ")
    }
}

extension NutritionScore {
    /// The number the screens show: only a final score or today's so far – never a value a day
    /// without a score might carry from the arithmetic.
    public var shownValue: Int? {
        switch state {
        case .final, .soFar: rounded
        case .notYet, .notScored: nil
        }
    }
}
