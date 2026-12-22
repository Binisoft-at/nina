import Foundation

// What the AI should do with the package (round 8): the person's words ("Plan the next 3 days,
// high protein") and the days they are about. A quick pick keeps its days relative to today
// ("Plan tomorrow" is always tomorrow); a range set by hand stays on its dates. Device-only: it
// is kept in items.json next to the photos (`AIPackageList.request`).

/// The request of the AI Package.
public struct AIPackageRequest: Codable, Equatable, Sendable {
    /// The quick picks under the field.
    public enum Pick: String, CaseIterable, Codable, Sendable, Identifiable {
        case fillToday, planTomorrow, planNextDays, planWeek, logYesterday

        public var id: String { rawValue }

        /// What goes into the field.
        public var title: String {
            switch self {
            case .fillToday: "Fill the missing meals of today"
            case .planTomorrow: "Plan tomorrow"
            case .planNextDays: "Plan the next 3 days"
            case .planWeek: "Plan this week"
            case .logYesterday: "Log what I ate yesterday"
            }
        }

        /// The chip: "Today", "Tomorrow", "Next 3 Days", "This Week", "Yesterday".
        public var chip: String {
            switch self {
            case .fillToday: "Fill Today"
            case .planTomorrow: "Tomorrow"
            case .planNextDays: "Next 3 Days"
            case .planWeek: "This Week"
            case .logYesterday: "Yesterday"
            }
        }

        public var symbol: String {
            switch self {
            case .fillToday: "square.dashed"
            case .planTomorrow: "sunrise"
            case .planNextDays: "calendar"
            case .planWeek: "calendar.badge.clock"
            case .logYesterday: "clock.arrow.circlepath"
            }
        }

        /// The days it means: today; tomorrow; the 3 days from tomorrow; today through Sunday
        /// (on Saturday and Sunday through the Sunday after); yesterday.
        public func range(today: DayKey, calendar: Calendar = .current) -> AIPackageRequest.DayRange {
            switch self {
            case .fillToday:
                return DayRange(start: today, days: 1, calendar: calendar)
            case .planTomorrow:
                return DayRange(start: today.adding(days: 1, calendar: calendar), days: 1, calendar: calendar)
            case .planNextDays:
                return DayRange(start: today.adding(days: 1, calendar: calendar), days: 3, calendar: calendar)
            case .planWeek:
                let weekday = today.weekday(calendar: calendar)
                let toSunday = 7 - weekday
                return DayRange(start: today, days: (weekday >= 6 ? toSunday + 7 : toSunday) + 1, calendar: calendar)
            case .logYesterday:
                return DayRange(start: today.adding(days: -1, calendar: calendar), days: 1, calendar: calendar)
            }
        }
    }

    /// The days of a request: `days` days from `start`.
    public struct DayRange: Equatable, Sendable {
        public let start: DayKey
        public let days: Int
        public let all: [DayKey]

        public init(start: DayKey, days: Int, calendar: Calendar = .current) {
            self.start = start
            self.days = AIPackageRequest.clamped(days)
            all = (0..<self.days).map { start.adding(days: $0, calendar: calendar) }
        }

        public var end: DayKey { all.last ?? start }
    }

    /// The longest range: two weeks.
    public static let maxDays = 14
    /// How far back a range may start ("log what I ate" last month) and ahead.
    public static let daysBack = 30
    public static let daysAhead = 30

    /// The person's words; nothing goes into the package without them.
    public var text: String
    /// The quick pick the days follow; nil for days set by hand.
    public var pick: Pick?
    /// The first day set by hand; nil: today.
    public var start: DayKey?
    /// How many days set by hand (1…14).
    public var days: Int
    /// The request as it last went into a package (`fingerprint`).
    public var sentAs: String?

    public init(text: String = "", pick: Pick? = nil, start: DayKey? = nil, days: Int = 1, sentAs: String? = nil) {
        self.text = text
        self.pick = pick
        self.start = start
        self.days = AIPackageRequest.clamped(days)
        self.sentAs = sentAs
    }

    private enum CodingKeys: String, CodingKey { case text, pick, start, days, sentAs }

    /// Missing or unknown values get their defaults (a newer Nina's pick reads as days by hand).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let words: String? = try? container.decodeIfPresent(String.self, forKey: .text)
        text = words ?? ""
        let pickText: String? = try? container.decodeIfPresent(String.self, forKey: .pick)
        pick = pickText.flatMap { Pick(rawValue: $0) }
        let startText: String? = try? container.decodeIfPresent(String.self, forKey: .start)
        start = startText.flatMap { DayKey($0) }
        let count: Int? = try? container.decodeIfPresent(Int.self, forKey: .days)
        days = AIPackageRequest.clamped(count ?? 1)
        sentAs = try? container.decodeIfPresent(String.self, forKey: .sentAs)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        try container.encodeIfPresent(pick?.rawValue, forKey: .pick)
        try container.encodeIfPresent(start?.rawValue, forKey: .start)
        try container.encode(days, forKey: .days)
        try container.encodeIfPresent(sentAs, forKey: .sentAs)
    }

    static func clamped(_ days: Int) -> Int { min(maxDays, max(1, days)) }

    /// The words, trimmed.
    public var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Something to do: the package carries the days and the README asks for diary rows.
    public var isActive: Bool { !trimmedText.isEmpty }

    /// The days it is about today.
    public func range(today: DayKey, calendar: Calendar = .current) -> DayRange {
        if let pick { return pick.range(today: today, calendar: calendar) }
        return DayRange(start: start ?? today, days: days, calendar: calendar)
    }

    // MARK: Changing it

    /// A quick pick: its days, and its words when the field is empty or holds another pick's words
    /// (words of one's own stay).
    public mutating func choose(_ pick: Pick) {
        self.pick = pick
        let words = trimmedText
        if words.isEmpty || Pick.allCases.contains(where: { $0.title == words }) { text = pick.title }
    }

    /// Days set by hand: they stay on these dates (no quick pick any more), within the limits.
    public mutating func setRange(start: DayKey, days: Int, today: DayKey, calendar: Calendar = .current) {
        let earliest = today.adding(days: -AIPackageRequest.daysBack, calendar: calendar)
        let latest = today.adding(days: AIPackageRequest.daysAhead, calendar: calendar)
        pick = nil
        self.start = min(max(start, earliest), latest)
        self.days = AIPackageRequest.clamped(days)
    }

    /// Empty again (the quick picks stay offered).
    public mutating func clear() {
        self = AIPackageRequest()
    }

    // MARK: Sent

    /// What makes it the same request: the words and the days it means today.
    public func fingerprint(today: DayKey, calendar: Calendar = .current) -> String {
        let range = range(today: today, calendar: calendar)
        return "\(range.start.rawValue)+\(range.days)|\(trimmedText)"
    }

    /// It went into a package as it reads now (other words, or other days, need a new package).
    public func isSent(today: DayKey, calendar: Calendar = .current) -> Bool {
        isActive && sentAs == fingerprint(today: today, calendar: calendar)
    }

    // MARK: Words

    /// "Today, Tue 22 Dec", "Tomorrow, Wed 23 Dec", "Yesterday, Mon 21 Dec", "Wed 23 – Fri 25 Dec",
    /// "Mon 28 Dec – Sun 3 Jan", "Wed 30 Dec 2026 – Sat 2 Jan 2027" (another year: with years).
    public static func rangeText(_ range: DayRange, today: DayKey, calendar: Calendar = .current) -> String {
        let start = range.start
        let end = range.end
        if range.days == 1 {
            let name = dayName(start, calendar: calendar)
            if start == today { return "Today, \(name)" }
            if start == today.adding(days: 1, calendar: calendar) { return "Tomorrow, \(name)" }
            if start == today.adding(days: -1, calendar: calendar) { return "Yesterday, \(name)" }
            return name + (start.year == today.year ? "" : " \(start.year)")
        }
        let withYears = start.year != end.year || start.year != today.year
        if !withYears, start.month == end.month {
            return "\(shortWeekday(start, calendar: calendar)) \(start.day) – \(dayName(end, calendar: calendar))"
        }
        let first = dayName(start, calendar: calendar) + (withYears ? " \(start.year)" : "")
        let last = dayName(end, calendar: calendar) + (withYears ? " \(end.year)" : "")
        return "\(first) – \(last)"
    }

    /// "3 days", "1 day".
    public static func daysText(_ count: Int) -> String {
        count == 1 ? "1 day" : "\(count) days"
    }

    /// "Wed 23 Dec".
    public static func dayName(_ day: DayKey, calendar: Calendar = .current) -> String {
        "\(shortWeekday(day, calendar: calendar)) \(day.day) \(monthNames[max(0, min(11, day.month - 1))])"
    }

    /// "Wednesday".
    public static func weekdayName(_ day: DayKey, calendar: Calendar = .current) -> String {
        weekdayNames[max(0, min(6, day.weekday(calendar: calendar) - 1))]
    }

    static func shortWeekday(_ day: DayKey, calendar: Calendar) -> String {
        Weekdays.shortNames[max(0, min(6, day.weekday(calendar: calendar) - 1))]
    }

    static let monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
}

extension AIPackage {
    /// What to write to the chat with the zip; with a request its words and days first.
    public static func message(appName: String, request: AIPackageRequest?, today: DayKey, calendar: Calendar = .current) -> String {
        guard let request, request.isActive else { return message(appName: appName) }
        let range = request.range(today: today, calendar: calendar)
        let words = request.trimmedText
        let ending = words.hasSuffix(".") || words.hasSuffix("!") || words.hasSuffix("?") ? "" : "."
        return "Here is my \(appName) AI package. My request: \(words)\(ending) Days: \(AIPackageRequest.rangeText(range, today: today, calendar: calendar)). "
            + "Open README-for-AI.md in the zip and do exactly what it says. Answer with one CSV file."
    }

    /// The AI's answer file by its name: "nina-import.csv", also as a browser or the AI saves it
    /// again ("nina-import (1).csv", "nina-import-2.csv"). Its diary rows only add (`DiaryImportMerge.Mode.addOnly`).
    public static func isAnswerFile(_ name: String?) -> Bool {
        guard let name else { return false }
        let base = answerFileName.replacingOccurrences(of: ".csv", with: "")
        let file = (name as NSString).lastPathComponent.lowercased().trimmingCharacters(in: .whitespaces)
        guard file.hasPrefix(base) else { return false }
        let rest = file.dropFirst(base.count)
        let stem = rest.hasSuffix(".csv") ? rest.dropLast(4) : (rest.hasSuffix(".txt") ? rest.dropLast(4) : rest)
        // Nothing, or a copy's number: " (1)", "-2", "_3", " 2".
        let allowed = CharacterSet(charactersIn: " ()-_0123456789")
        return stem.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}
