import Foundation

/// Writes and removes Nina's file for Hera, `<group>/Nina/hera/score.json` (`HeraScoreFile`, agreed
/// with Hera's session). Foundation only, so it is tested on Linux in temporary folders – the app
/// passes its file protection in (iOS: complete until the first unlock), keeps the file out of
/// backups and posts the Darwin notification `HeraScoreFile.notification` after a change
/// (App/Sources/Services/HeraDelivery.swift).
///
/// The rule (Serena's sleep file works the same way):
/// - Written only while "Show nutrition score" and "Deliver to Hera" are on AND Hera's folder
///   `<group>/Hera/` exists (Hera makes it at its first start); otherwise a file Nina wrote earlier
///   is removed, with the then empty `hera/` folder.
/// - Only when the scores changed – compared without `writtenAt` – or once a day, so Hera sees a
///   fresh `writtenAt` every day.
/// - Atomically (a temporary file, then rename). The file is the whole state: a day missing from it
///   has no score from Nina.
public enum HeraScoreWriter {
    /// What a pass did to the file.
    public enum Change: Equatable, Sendable {
        /// New scores, or the first write of the day.
        case written
        /// The same scores, already written today.
        case unchanged
        /// Switched off, or Hera isn't on this device (any more): the file was removed.
        case removed
        /// No file and nothing to write.
        case nothing

        /// Something changed on disk: Hera should hear about it.
        public var notifies: Bool { self == .written || self == .removed }
    }

    /// `<group>/Nina/hera/score.json`
    public static func fileURL(groupRoot: URL) -> URL {
        groupRoot.appendingPathComponent(HeraScoreFile.path, isDirectory: false)
    }

    /// `<group>/Nina/hera`
    public static func folder(groupRoot: URL) -> URL {
        fileURL(groupRoot: groupRoot).deletingLastPathComponent()
    }

    /// Hera is set up on this device: its folder `<group>/Hera/` exists.
    public static func isHeraSetUp(groupRoot: URL) -> Bool {
        var isFolder: ObjCBool = false
        let path = groupRoot.appendingPathComponent(HeraScoreFile.heraFolder, isDirectory: true).path
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }

    /// Brings the file in line: `file` nil (switched off) or Hera not set up → removed; else
    /// written when the scores changed or the last write was on another day.
    /// - Parameter options: `.atomic` at least; the app adds its file protection.
    @discardableResult
    public static func sync(_ file: HeraScoreFile?, groupRoot: URL, options: Data.WritingOptions = [.atomic]) throws -> Change {
        guard let file, isHeraSetUp(groupRoot: groupRoot) else {
            return try remove(groupRoot: groupRoot) ? .removed : .nothing
        }
        return try write(file, groupRoot: groupRoot, options: options) ? .written : .unchanged
    }

    /// Writes `file` (atomically, making the folders) unless the file on disk holds the same scores
    /// and was written the same local day (the first ten characters of `writtenAt`). Whether it wrote.
    @discardableResult
    public static func write(_ file: HeraScoreFile, groupRoot: URL, options: Data.WritingOptions = [.atomic]) throws -> Bool {
        let url = fileURL(groupRoot: groupRoot)
        let data = file.data
        if let old = try? Data(contentsOf: url), isSame(file, as: old) { return false }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: options.union(.atomic))
        return true
    }

    /// Removes the file and the then empty `hera/` folder. Whether a file was removed.
    @discardableResult
    public static func remove(groupRoot: URL) throws -> Bool {
        let manager = FileManager.default
        let url = fileURL(groupRoot: groupRoot)
        var removed = false
        if manager.fileExists(atPath: url.path) {
            try manager.removeItem(at: url)
            removed = true
        }
        let ninaHera = Self.folder(groupRoot: groupRoot)
        if let rest = try? manager.contentsOfDirectory(atPath: ninaHera.path), rest.isEmpty {
            try? manager.removeItem(at: ninaHera)
        }
        return removed
    }

    /// `old` holds the same bytes as `file` with its own `writtenAt`, and that was the same local day.
    static func isSame(_ file: HeraScoreFile, as old: Data) -> Bool {
        guard let stamp = writtenAt(in: old), let date = ExchangeDate.parse(stamp) else { return false }
        let now = HeraScoreFile.timestamp(file.writtenAt, timeZone: file.timeZone)
        guard stamp.prefix(10) == now.prefix(10) else { return false }
        var same = file
        same.writtenAt = date
        return same.data == old
    }

    /// The `writtenAt` text of a file Nina wrote ("2030-03-14T08:00:00+01:00"), nil when it has none.
    static func writtenAt(in data: Data) -> String? {
        let text = String(decoding: data.prefix(512), as: UTF8.self)
        let key = "\"writtenAt\":\""
        guard let start = text.range(of: key)?.upperBound, let end = text[start...].firstIndex(of: "\"") else { return nil }
        return String(text[start..<end])
    }

    // MARK: Settings → Hera

    /// The line under "Deliver to Hera": "Off while the nutrition score is hidden", "Off", "Hera
    /// isn't on this device", "Nothing written yet" or "Last written Dec 24, 2030 at 9:15 PM".
    /// `heraFound` nil: not checked yet on this launch.
    public static func statusLine(scoreShown: Bool, isOn: Bool, heraFound: Bool?, lastWritten: Date?,
                                  locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        guard scoreShown else { return "Off while the nutrition score is hidden" }
        guard isOn else { return "Off" }
        if heraFound == false { return "Hera isn't on this device" }
        guard let lastWritten else { return "Nothing written yet" }
        let style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale,
                                     calendar: Calendar(identifier: .gregorian), timeZone: timeZone)
        return "Last written \(lastWritten.formatted(style))"
    }
}
