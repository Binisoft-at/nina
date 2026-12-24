import Foundation

/// Nina's nutrition scores for Hera (agreed with Hera's session, 2026-12-24): one small JSON file
/// in the shared app group, `<group.at.binisoft.shared>/Nina/hera/score.json`, on this device only.
/// Hera shows Nina's number on every day that has one ("Rated by Nina") and uses its own nutrition
/// score only for days without Nina.
///
/// ```
/// {"v":1,"source":"nina","appVersion":"1.9.0","writtenAt":"2026-12-24T08:00:00+01:00","scoreVersion":1,"scores":[
/// {"kind":"nutrition","day":"2026-12-24","value":72,"confidence":"low","isRunning":true,"parts":[{"id":"protein",
///  "value":80,"weight":30,"en":"Protein","de":"Eiweiß"}],"tip":{"en":"…","de":"…","url":"nina://score?day=2026-12-24"}}
/// ]}
/// ```
///
/// - Days with a score only (so far or final; never 0 for a day without one), the last 62, one
///   entry per kind and day, oldest first, one per line. At most 128 KB (older days drop first).
/// - `value` 0–100 whole; `isRunning` only on today's ("so far"); `confidence` from the judged
///   points; `parts` the judged parts: quality 0–100 and weight in percent of the day's score,
///   English and German names of at most 24 characters.
/// - `tip` only on the newest day: one next step, at most 90 characters, with the nina:// link.
/// - Times ISO 8601 with the offset ("+00:00" in UTC), no fractions. Keys in this fixed order, so
///   the same scores give the same bytes on every device. `scoreVersion` is the engine's version.
///
/// Writing it (only with "Show nutrition score" and "Deliver to Hera" on and Hera's folder
/// present; atomic, excluded from backups, then the Darwin notification) is the app's business.
public struct HeraScoreFile: Equatable, Sendable {
    /// The format ("v").
    public static let formatVersion = 1
    public static let source = "nina"
    public static let kind = "nutrition"
    public static let maximumBytes = 128 * 1024
    /// Today and the 61 days before.
    public static let keepDays = 62
    public static let tipLimit = 90
    public static let nameLimit = 24
    /// The file in the shared app group, and Hera's folder there (no folder: Hera isn't installed).
    public static let path = "Nina/hera/score.json"
    public static let heraFolder = "Hera"
    /// Posted (Darwin notification) after a write.
    public static let notification = "at.binisoft.nina.hera.changed"

    public struct Part: Equatable, Sendable {
        public var id: String
        /// Quality 0–100.
        public var value: Int
        /// Percent of the day's score.
        public var weight: Int
        public var en: String
        public var de: String

        public init(id: String, value: Int, weight: Int, en: String, de: String) {
            self.id = id
            self.value = value
            self.weight = weight
            self.en = HeraScoreFile.cut(en, to: HeraScoreFile.nameLimit)
            self.de = HeraScoreFile.cut(de, to: HeraScoreFile.nameLimit)
        }
    }

    public struct Tip: Equatable, Sendable {
        public var en: String
        public var de: String
        /// A nina:// link that opens the step in Nina.
        public var url: String

        public init(en: String, de: String, url: String) {
            self.en = HeraScoreFile.cut(en, to: HeraScoreFile.tipLimit)
            self.de = HeraScoreFile.cut(de, to: HeraScoreFile.tipLimit)
            self.url = url
        }
    }

    public struct Score: Equatable, Sendable {
        public var kind: String
        public var day: DayKey
        public var value: Int
        public var confidence: NutritionScore.Confidence
        public var isRunning: Bool
        public var parts: [Part]
        public var tip: Tip?

        public init(kind: String = HeraScoreFile.kind, day: DayKey, value: Int, confidence: NutritionScore.Confidence,
                    isRunning: Bool = false, parts: [Part] = [], tip: Tip? = nil) {
            self.kind = kind
            self.day = day
            self.value = min(100, max(0, value))
            self.confidence = confidence
            self.isRunning = isRunning
            self.parts = parts
            self.tip = tip
        }
    }

    public var appVersion: String
    public var writtenAt: Date
    public var timeZone: TimeZone
    public var scoreVersion: Int
    /// Oldest first, one per kind and day, the tip only on the newest.
    public private(set) var scores: [Score]

    /// `scores` in any order: the last one of a kind and day wins; sorted, and tips other than the
    /// newest day's dropped.
    public init(appVersion: String, writtenAt: Date, timeZone: TimeZone = .current,
                scoreVersion: Int = NutritionScoreEngine.version, scores: [Score]) {
        self.appVersion = appVersion
        self.writtenAt = writtenAt
        self.timeZone = timeZone
        self.scoreVersion = scoreVersion
        var seen: [String: Int] = [:]
        var unique: [Score] = []
        for score in scores {
            let key = score.kind + "|" + score.day.rawValue
            if let index = seen[key] {
                unique[index] = score
            } else {
                seen[key] = unique.count
                unique.append(score)
            }
        }
        unique.sort { ($0.day, $0.kind) < ($1.day, $1.kind) }
        if let newest = unique.last?.day {
            for index in unique.indices where unique[index].day != newest { unique[index].tip = nil }
        }
        self.scores = unique
    }

    /// The file from Nina's day scores: the days with a score from `today` − 61 through `today`,
    /// the tip on the newest (`NutritionScoreCopy.heraTip`).
    public static func make(scores: [DayKey: NutritionScore], today: DayKey, appVersion: String, writtenAt: Date,
                            timeZone: TimeZone = .current, calendar: Calendar = .current) -> HeraScoreFile {
        let first = today.adding(days: -(keepDays - 1), calendar: calendar)
        let days = scores.keys.filter { $0 >= first && $0 <= today && scores[$0]?.hasValue == true }.sorted()
        let newest = days.last
        let entries = days.compactMap { day -> Score? in
            guard let score = scores[day] else { return nil }
            return entry(day: day, score, tip: day == newest ? NutritionScoreCopy.heraTip(score, day: day) : nil)
        }
        return HeraScoreFile(appVersion: appVersion, writtenAt: writtenAt, timeZone: timeZone, scores: entries)
    }

    /// One day's entry; nil without a score.
    public static func entry(day: DayKey, _ score: NutritionScore, tip: Tip? = nil) -> Score? {
        guard let value = score.rounded, score.state == .soFar || score.state == .final else { return nil }
        let weights = percents(score.parts.map(\.maxPoints))
        let parts = zip(score.parts, weights).map { part, weight in
            Part(id: part.id.rawValue, value: Int(part.quality.rounded()), weight: weight,
                 en: NutritionScoreCopy.title(part.id), de: NutritionScoreCopy.title(part.id, .german))
        }
        return Score(day: day, value: value, confidence: score.confidence, isRunning: score.state == .soFar, parts: parts, tip: tip)
    }

    // MARK: Writing

    /// The file's bytes, at most 128 KB: the oldest days are left out until it fits.
    public var data: Data { Data(text.utf8) }

    /// The file's text (UTF-8, one day per line, ending in a newline).
    public var text: String {
        let head = "{\"v\":\(Self.formatVersion),\"source\":\(Self.json(Self.source)),\"appVersion\":\(Self.json(appVersion)),"
            + "\"writtenAt\":\(Self.json(Self.timestamp(writtenAt, timeZone: timeZone))),\"scoreVersion\":\(scoreVersion),"
        let lines = scores.map(Self.encode)
        // head + "scores":[\n + lines joined by ",\n" + \n]}\n – the oldest lines go until it fits.
        var first = 0
        var bytes = head.utf8.count + 11 + lines.map(\.utf8.count).reduce(0, +) + 2 * max(0, lines.count - 1) + 4
        while bytes > Self.maximumBytes, first < lines.count {
            bytes -= lines[first].utf8.count + (first < lines.count - 1 ? 2 : 0)
            first += 1
        }
        guard first < lines.count else { return head + "\"scores\":[]}\n" }
        return head + "\"scores\":[\n" + lines[first...].joined(separator: ",\n") + "\n]}\n"
    }

    private static func encode(_ score: Score) -> String {
        var text = "{\"kind\":\(json(score.kind)),\"day\":\(json(score.day.rawValue)),\"value\":\(score.value),"
        text += "\"confidence\":\(json(score.confidence.rawValue))"
        if score.isRunning { text += ",\"isRunning\":true" }
        if !score.parts.isEmpty {
            let parts = score.parts.map { part in
                "{\"id\":\(json(part.id)),\"value\":\(part.value),\"weight\":\(part.weight),\"en\":\(json(part.en)),\"de\":\(json(part.de))}"
            }
            text += ",\"parts\":[" + parts.joined(separator: ",") + "]"
        }
        if let tip = score.tip {
            text += ",\"tip\":{\"en\":\(json(tip.en)),\"de\":\(json(tip.de)),\"url\":\(json(tip.url))}"
        }
        return text + "}"
    }

    // MARK: Helpers

    /// Whole percents that add up to the rounded total (100 for a score's parts): each share rounded
    /// down, the rest to the largest remainders, earlier parts first on a tie.
    static func percents(_ shares: [Double]) -> [Int] {
        let clean = shares.map { $0.isFinite ? max(0, $0) : 0 }
        var result = clean.map { Int($0.rounded(.down)) }
        let total = Int(clean.reduce(0, +).rounded())
        let order = clean.indices.sorted { lhs, rhs in
            let left = clean[lhs] - Double(result[lhs]), right = clean[rhs] - Double(result[rhs])
            return left == right ? lhs < rhs : left > right
        }
        var missing = total - result.reduce(0, +)
        var index = 0
        while missing > 0, !order.isEmpty {
            result[order[index % order.count]] += 1
            missing -= 1
            index += 1
        }
        return result
    }

    /// "2026-12-24T08:00:00+01:00": whole seconds, always with the offset.
    public static func timestamp(_ date: Date, timeZone: TimeZone) -> String {
        let whole = Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: whole)
        let offset = timeZone.secondsFromGMT(for: whole)
        let minutes = abs(offset) / 60
        func two(_ value: Int?) -> String { String(format: "%02d", value ?? 0) }
        let day = String(format: "%04d", c.year ?? 0) + "-" + two(c.month) + "-" + two(c.day)
        let time = two(c.hour) + ":" + two(c.minute) + ":" + two(c.second)
        return day + "T" + time + (offset < 0 ? "-" : "+") + two(minutes / 60) + ":" + two(minutes % 60)
    }

    /// A JSON string: quotes, backslashes and control characters escaped, everything else as it is.
    static func json(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            default:
                if scalar.value < 0x20 {
                    result += String(format: "\\u%04x", scalar.value)
                } else {
                    result.unicodeScalars.append(scalar)
                }
            }
        }
        return result + "\""
    }

    /// At most `limit` characters, cut at a word with "…" when longer.
    static func cut(_ text: String, to limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        let head = String(trimmed.prefix(limit - 1))
        let word = head.lastIndex(of: " ").map { String(head[..<$0]) } ?? head
        return word.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)) + "…"
    }
}
