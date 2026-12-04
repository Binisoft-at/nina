import Foundation

/// The clock a weigh-in had where it was weighed. A typed weigh-in stores its moment (`time`) and
/// its diary day; the UTC offset of the time zone it was typed in goes into its note as Nina's own
/// marker ("#utc+01:00", like the import tag), so a 07:00 weigh-in typed in Vienna stays a morning
/// weight when the weight signal is built in Tokyo or New York (`WeightSignal.Reading.utcOffset`).
/// No new field in the database: the note already syncs. People never see the marker – the
/// weigh-in sheet, the lists and the history file leave it out (`visible`), and an edit keeps it
/// (`keeping`).
public enum WeighInZone {
    static let prefix = "#utc"
    /// Offsets further from UTC than this are no time zone (UTC−12 … UTC+14).
    static let maximumSeconds = 15 * 3600

    /// "#utc+01:00", "#utc-05:00", "#utc+05:45" (whole minutes).
    public static func marker(offsetSeconds: Int) -> String {
        let minutes = Int((Double(offsetSeconds) / 60).rounded())
        let sign = minutes < 0 ? "-" : "+"
        let hours = abs(minutes) / 60, rest = abs(minutes) % 60
        return prefix + sign + (hours < 10 ? "0" : "") + String(hours) + ":" + (rest < 10 ? "0" : "") + String(rest)
    }

    /// A word is the marker ("#UTC+01:00" too).
    public static func isMarker<Word: StringProtocol>(_ word: Word) -> Bool {
        offset(ofWord: word) != nil
    }

    /// The UTC offset (seconds) of the marker in a note; nil without one (weigh-ins typed before
    /// Nina kept it, imports of the settings file, Apple Health).
    public static func offset(in note: String) -> Int? {
        guard note.contains("#") else { return nil }
        for word in note.split(whereSeparator: \.isWhitespace) {
            if let offset = offset(ofWord: word) { return offset }
        }
        return nil
    }

    /// The note without the marker: what people see and edit.
    public static func visible(_ note: String) -> String {
        guard offset(in: note) != nil else { return note }
        return note.split(separator: " ", omittingEmptySubsequences: false)
            .filter { !isMarker($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The note with the marker of `offsetSeconds` (replacing one it has). The settings file's
    /// weight (note "import") stays as it is: that note marks it as history.
    public static func stamped(_ note: String, offsetSeconds: Int) -> String {
        guard note.trimmingCharacters(in: .whitespaces).lowercased() != "import",
              abs(offsetSeconds) <= maximumSeconds else { return note }
        let text = visible(note)
        let mark = marker(offsetSeconds: offsetSeconds)
        return text.isEmpty ? mark : text + " " + mark
    }

    /// The note with the marker of the time zone a weigh-in at `time` was typed in.
    public static func stamped(_ note: String, time: Date, timeZone: TimeZone) -> String {
        stamped(note, offsetSeconds: timeZone.secondsFromGMT(for: time))
    }

    /// `edited` (a note as typed, without a marker) with the marker `original` had: an edit of the
    /// note, the weight or the body fat keeps where the weigh-in was typed. A marker in `edited`
    /// wins (Undo puts the old note back as it was).
    public static func keeping(markerOf original: String, in edited: String) -> String {
        guard offset(in: edited) == nil, let offset = offset(in: original) else { return edited }
        return stamped(edited, offsetSeconds: offset)
    }

    /// Minutes after midnight on the clock where the weigh-in was typed (the marker's), else on
    /// `calendar`'s.
    public static func clockMinutes(of time: Date, note: String, calendar: Calendar = .current) -> Int {
        guard let offset = offset(in: note) else { return ClockTime.minutes(of: time, calendar: calendar) }
        return local(time, offsetSeconds: offset).minutes
    }

    /// The calendar day and the minutes after midnight of `time` on a clock `offsetSeconds` from UTC.
    static func local(_ time: Date, offsetSeconds: Int) -> (day: DayKey, minutes: Int) {
        let seconds = (time.timeIntervalSince1970 + Double(offsetSeconds)).rounded(.down)
        let days = (seconds / 86_400).rounded(.down)
        let minutes = Int((seconds - days * 86_400) / 60)
        return (DayKey(dayNumber: Int(days)), min(1439, max(0, minutes)))
    }

    private static func offset<Word: StringProtocol>(ofWord word: Word) -> Int? {
        let lower = word.lowercased()
        guard lower.hasPrefix(prefix) else { return nil }
        let rest = Array(lower.dropFirst(prefix.count))
        guard rest.count == 6, rest[0] == "+" || rest[0] == "-", rest[3] == ":",
              let hours = Int(String(rest[1...2])), let minutes = Int(String(rest[4...5])), minutes < 60 else { return nil }
        let seconds = (hours * 60 + minutes) * 60
        guard seconds <= maximumSeconds else { return nil }
        return rest[0] == "-" ? -seconds : seconds
    }
}
