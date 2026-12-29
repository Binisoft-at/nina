import Foundation

/// The testing notes as they go out: one text written as if the owner had typed it into the chat
/// (the build and device once on top, then each note with where it happened and its files), the
/// zip's files (`notes.md`, `notes.json`, `attachments/note-1-1.png` …) and their names. The
/// notes are numbered in the order they were made; their files by note and place
/// (`note-2-1.png` is note 2's first).
public enum TestingReport {
    /// How a note's files are named in the text.
    public enum FileStyle: Equatable, Sendable {
        /// Their paths in the zip: "Files: attachments/note-1-1.png (screenshot)".
        case paths
        /// Pictures shown inline and videos linked, from a folder in a GitHub repository
        /// (`https://github.com/<owner>/<repo>/blob/<branch>/<folder>`).
        case links(base: String)
        /// Shared next to the text, in order: "Pictures 1–2 (shared with this text)".
        case sharedAlongside
    }

    /// What one file of the zip holds.
    public enum Content: Equatable, Sendable {
        case text(String)
        /// An attachment's file in the notes' folder.
        case attachment(fileName: String)
    }

    public struct Entry: Equatable, Sendable {
        public let path: String
        public let content: Content
    }

    public static let textFile = "notes.md"
    public static let jsonFile = "notes.json"
    public static let attachmentsFolder = "attachments"

    // MARK: Names

    /// "attachments/note-2-1.png"
    public static func attachmentPath(note: Int, attachment: Int, fileExtension: String) -> String {
        "\(attachmentsFolder)/note-\(note)-\(attachment).\(fileExtension)"
    }

    /// "Nina Testing Notes 2026-12-29 1530.zip"
    public static func zipName(appName: String, date: Date, timeZone: TimeZone) -> String {
        "\(appName) Testing Notes \(stamp(date, timeZone: timeZone, format: "yyyy-MM-dd HHmm")).zip"
    }

    // MARK: The text

    /// The notes as one text for the chat. `sentAt` and `timeZone` date it; each note keeps its own
    /// time. Notes whose build, device or system differ from the header's say theirs.
    public static func text(_ notes: [TestingNote], appName: String, sentAt: Date, timeZone: TimeZone,
                            files: FileStyle) -> String {
        guard let header = notes.last?.context else {
            return "Testing notes from \(appName): none."
        }
        var lines: [String] = []
        lines.append("Testing notes from \(appName) \(header.app) – \(TestingNotebook.countText(notes))")
        lines.append("\(header.device) · \(header.system) · sent \(stamp(sentAt, timeZone: timeZone, format: "yyyy-MM-dd HH:mm")) (\(offsetText(timeZone, at: sentAt)))")
        var shared = 0
        for (index, note) in notes.enumerated() {
            let number = index + 1
            lines.append("")
            lines.append("\(number)) " + noteLine(note, header: header, timeZone: timeZone))
            let words = note.trimmedText
            lines.append(words.isEmpty ? "(no words – see the files)" : words)
            guard !note.attachments.isEmpty else { continue }
            switch files {
            case .paths:
                let named = note.attachments.enumerated().map { place, attachment in
                    "\(attachmentPath(note: number, attachment: place + 1, fileExtension: attachment.fileExtension)) (\(attachment.kind.title.lowercased()))"
                }
                lines.append("Files: " + named.joined(separator: ", "))
            case .links(let base):
                for (place, attachment) in note.attachments.enumerated() {
                    let path = attachmentPath(note: number, attachment: place + 1, fileExtension: attachment.fileExtension)
                    let name = "note-\(number)-\(place + 1) (\(attachment.kind.title.lowercased()))"
                    if attachment.isPicture {
                        lines.append("![\(name)](\(base)/\(path)?raw=true)")
                    } else {
                        lines.append("[\(name)](\(base)/\(path))")
                    }
                }
            case .sharedAlongside:
                let first = shared + 1
                shared += note.attachments.count
                let range = first == shared ? "\(first)" : "\(first)–\(shared)"
                let noun = note.attachments.count == 1 ? "File" : "Files"
                lines.append("\(noun) \(range) (shared with this text, in order)")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// "2026-12-29 14:02 · Today tab · sheet: aiChat · day 2026-12-28 (yesterday) · Dark · text Large"
    /// – plus the build, device and system when they differ from the header's.
    static func noteLine(_ note: TestingNote, header: TestingContext, timeZone: TimeZone) -> String {
        let context = note.context
        var parts = [stamp(note.created, timeZone: timeZone, format: "yyyy-MM-dd HH:mm")]
        if !context.screen.isEmpty { parts.append(context.screen) }
        if let day = context.day, !day.isEmpty { parts.append("day \(day)") }
        if !context.appearance.isEmpty { parts.append(context.appearance) }
        if !context.textSize.isEmpty { parts.append("text \(context.textSize)") }
        if context.app != header.app { parts.append("build \(context.app)") }
        if context.device != header.device || context.system != header.system {
            parts.append("\(context.device) \(context.system)")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: The zip

    /// The zip's files: the text, the same notes as JSON, and every attachment.
    public static func zipEntries(_ notes: [TestingNote], appName: String, sentAt: Date, timeZone: TimeZone) -> [Entry] {
        var entries = [
            Entry(path: textFile, content: .text(text(notes, appName: appName, sentAt: sentAt, timeZone: timeZone, files: .paths) + "\n")),
            Entry(path: jsonFile, content: .text(json(notes, appName: appName, sentAt: sentAt, timeZone: timeZone))),
        ]
        entries += attachmentEntries(notes)
        return entries
    }

    /// Each attachment under its numbered path.
    public static func attachmentEntries(_ notes: [TestingNote]) -> [Entry] {
        var entries: [Entry] = []
        for (index, note) in notes.enumerated() {
            for (place, attachment) in note.attachments.enumerated() {
                entries.append(Entry(path: attachmentPath(note: index + 1, attachment: place + 1, fileExtension: attachment.fileExtension),
                                     content: .attachment(fileName: attachment.fileName)))
            }
        }
        return entries
    }

    struct JSONFile: Codable, Equatable {
        struct Note: Codable, Equatable {
            let number: Int
            let created: String
            let text: String
            let context: TestingContext
            let files: [File]
        }

        struct File: Codable, Equatable {
            let path: String
            let kind: String
            let bytes: Int
        }

        let app: String
        let sent: String
        let notes: [Note]
    }

    /// The notes for a program: numbers, times (ISO 8601 with the offset), words, context, files.
    public static func json(_ notes: [TestingNote], appName: String, sentAt: Date, timeZone: TimeZone) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions = [.withInternetDateTime]
        let file = JSONFile(app: appName, sent: formatter.string(from: sentAt), notes: notes.enumerated().map { index, note in
            JSONFile.Note(number: index + 1, created: formatter.string(from: note.created), text: note.trimmedText, context: note.context,
                          files: note.attachments.enumerated().map { place, attachment in
                              JSONFile.File(path: attachmentPath(note: index + 1, attachment: place + 1, fileExtension: attachment.fileExtension),
                                            kind: attachment.kind.rawValue, bytes: attachment.bytes)
                          })
        })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(file) else { return "{}" }
        return String(decoding: data, as: UTF8.self) + "\n"
    }

    // MARK: Helpers

    static func stamp(_ date: Date, timeZone: TimeZone, format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    /// "UTC+01:00", "UTC−05:00", "UTC"
    static func offsetText(_ timeZone: TimeZone, at date: Date) -> String {
        let seconds = timeZone.secondsFromGMT(for: date)
        guard seconds != 0 else { return "UTC" }
        let sign = seconds > 0 ? "+" : "−"
        let minutes = abs(seconds) / 60
        return String(format: "UTC%@%02d:%02d", sign, minutes / 60, minutes % 60)
    }
}
