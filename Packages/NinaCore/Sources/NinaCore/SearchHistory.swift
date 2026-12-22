import Foundation

/// The Search tab's recent searches (device-only, kept in the device's settings as one line per
/// search): the newest first, each search once (case and spacing don't count), at most
/// `limit`. A search counts once results were opened from it or logged from it – not every
/// keystroke.
public enum SearchHistory {
    /// How many searches are kept.
    public static let limit = 8
    /// The longest search kept (longer text is a paste, not a search).
    public static let maxLength = 60

    /// `query` on top of `list` (moved up when it was there already); blank, #-only and very
    /// long queries leave the list as it is.
    public static func adding(_ query: String, to list: [String], limit: Int = SearchHistory.limit) -> [String] {
        let text = clean(query)
        guard !text.isEmpty, text != "#", text.count <= maxLength else { return list }
        let key = text.lowercased()
        var result = [text]
        for item in list where clean(item).lowercased() != key {
            result.append(item)
            if result.count >= limit { break }
        }
        return Array(result.prefix(max(0, limit)))
    }

    /// `query` taken out of `list` (its swipe-to-delete).
    public static func removing(_ query: String, from list: [String]) -> [String] {
        let key = clean(query).lowercased()
        return list.filter { clean($0).lowercased() != key }
    }

    /// The stored text as a list (empty lines dropped, at most `limit`).
    public static func decode(_ stored: String) -> [String] {
        let items = stored.split(separator: "\n").map { clean(String($0)) }.filter { !$0.isEmpty }
        return Array(items.prefix(limit))
    }

    /// The list as stored text.
    public static func encode(_ list: [String]) -> String {
        list.map(clean).filter { !$0.isEmpty }.prefix(limit).joined(separator: "\n")
    }

    /// Trimmed, with runs of spaces and line breaks as one space.
    static func clean(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}

/// The day choices of the log sheet's "To 🍝 Dinner ⌄" menu: Yesterday, Today and Tomorrow, then
/// "Other Day…" (a calendar), which carries the tick when the day is none of the three.
public enum LogDayChoice: String, CaseIterable, Identifiable, Sendable {
    case yesterday, today, tomorrow, other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .yesterday: "Yesterday"
        case .today: "Today"
        case .tomorrow: "Tomorrow"
        case .other: "Other Day\u{2026}"
        }
    }

    /// The day this choice stands for; nil for "Other Day…".
    public func day(today: DayKey, calendar: Calendar = .current) -> DayKey? {
        switch self {
        case .yesterday: today.adding(days: -1, calendar: calendar)
        case .today: today
        case .tomorrow: today.adding(days: 1, calendar: calendar)
        case .other: nil
        }
    }

    /// The choice that carries the tick for `day`.
    public static func selected(_ day: DayKey, today: DayKey, calendar: Calendar = .current) -> LogDayChoice {
        switch today.days(to: day, calendar: calendar) {
        case -1: .yesterday
        case 0: .today
        case 1: .tomorrow
        default: .other
        }
    }
}
