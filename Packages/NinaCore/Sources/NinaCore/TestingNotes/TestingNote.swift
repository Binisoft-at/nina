import Foundation

// Testing notes (round 12, TestFlight builds): what the owner notices while trying a build – their
// words, the screen it happened on, screenshots, pictures and screen recordings – collected on the
// device and sent together: to Claude's chat through a private GitHub repository (`GitHubInbox`),
// as one zip file, or as text and pictures for any app (`TestingReport`). The notes and their files
// stay on the device (Application Support/Nina/Device only/Testing Notes, out of backups) until the
// owner sends them; never synced, never in the store.

/// One testing note: words, pictures and where it happened.
public struct TestingNote: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var created: Date
    public var changed: Date
    /// The owner's words, as typed (or dictated).
    public var text: String
    public var attachments: [TestingAttachment]
    /// Where the note was started: the screen, the day shown, the build, the device.
    public var context: TestingContext
    /// When the note last went out (sent or exported); nil while it waits.
    public var sent: Date?

    public init(id: UUID = UUID(), created: Date, text: String = "", attachments: [TestingAttachment] = [],
                context: TestingContext, sent: Date? = nil) {
        self.id = id
        self.created = created
        changed = created
        self.text = text
        self.attachments = attachments
        self.context = context
        self.sent = sent
    }

    /// The words without blank lines and spaces around them.
    public var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Nothing to send: no words and no attachment.
    public var isEmpty: Bool {
        trimmedText.isEmpty && attachments.isEmpty
    }

    public var isWaiting: Bool { sent == nil }

    /// The first line of the words, shortened for a list row ("Screenshot" when there are none).
    public func title(maxCharacters: Int = 80) -> String {
        let first = trimmedText.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        guard !first.isEmpty else {
            return attachments.first?.kind.title ?? "Empty note"
        }
        guard first.count > maxCharacters else { return first }
        return String(first.prefix(maxCharacters - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// A screenshot, picture or video of a note. The file is `fileName` in the notes' folder, its
/// small preview `thumbnailName` (none for a video whose first frame couldn't be read).
public struct TestingAttachment: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// Nina's own screen, taken when the note was started (or when the owner took a screenshot).
        case screen
        /// A picture from Photos or Files (a screenshot taken earlier, a photo).
        case image
        /// A video: usually a screen recording.
        case video

        public var title: String {
            switch self {
            case .screen: "Screenshot"
            case .image: "Picture"
            case .video: "Video"
            }
        }
    }

    public var id: UUID
    public var kind: Kind
    /// Lowercased, without the dot: "png", "jpg", "mov", "mp4".
    public var fileExtension: String
    public var bytes: Int

    public init(id: UUID = UUID(), kind: Kind, fileExtension: String, bytes: Int) {
        self.id = id
        self.kind = kind
        self.fileExtension = TestingAttachment.cleanExtension(fileExtension, kind: kind)
        self.bytes = max(0, bytes)
    }

    public var fileName: String { "\(id.uuidString).\(fileExtension)" }
    public var thumbnailName: String { "\(id.uuidString)-thumb.jpg" }
    public var isPicture: Bool { kind != .video }

    /// Letters and digits only (at most 5), lowercased; a kind's usual one when nothing is left.
    static func cleanExtension(_ raw: String, kind: Kind) -> String {
        let kept = raw.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        guard !kept.isEmpty, kept.count <= 5 else {
            switch kind {
            case .screen: return "png"
            case .image: return "jpg"
            case .video: return "mov"
            }
        }
        return kept
    }
}

/// Where a note was started. Plain words for the chat; nothing personal beyond the screen and day.
public struct TestingContext: Codable, Equatable, Sendable {
    /// "Today tab · sheet: aiChat" – what showed.
    public var screen: String
    /// The diary day shown ("2026-12-28"), when there is one.
    public var day: String?
    /// "1.9.0 (87)"
    public var app: String
    /// "iPhone17,1", "iPad16,3", "Mac"
    public var device: String
    /// "iOS 26.2"
    public var system: String
    /// "Light", "Dark"
    public var appearance: String
    /// "Large (default)", "Accessibility XL"
    public var textSize: String

    public init(screen: String, day: String? = nil, app: String, device: String, system: String,
                appearance: String, textSize: String) {
        self.screen = screen
        self.day = day
        self.app = app
        self.device = device
        self.system = system
        self.appearance = appearance
        self.textSize = textSize
    }

    /// One line for the editor and the list: "Today tab · Dark · 1.9.0 (87)".
    public var summary: String {
        [screen, appearance, app].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// "Today tab", "Today tab · sheet: aiChat", "Progress tab (nutrition) · tour" – the place
    /// (tab or sidebar item, with its page), the sheet's name and whether the tour showed.
    public static func screenText(place: String, page: String? = nil, sheet: String? = nil, tour: Bool = false) -> String {
        var parts: [String] = []
        let where_ = place.trimmingCharacters(in: .whitespaces)
        if let page, !page.isEmpty {
            parts.append("\(where_) (\(page))")
        } else {
            parts.append(where_)
        }
        if let sheet, !sheet.isEmpty { parts.append("sheet: \(sheet)") }
        if tour { parts.append("tour") }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The day as the chat reads it: "2026-12-28 (yesterday)", "2026-12-29 (today)".
    public static func dayText(_ day: DayKey, today: DayKey) -> String {
        let offset = today.days(to: day)
        switch offset {
        case 0: return "\(day.rawValue) (today)"
        case -1: return "\(day.rawValue) (yesterday)"
        case 1: return "\(day.rawValue) (tomorrow)"
        default: return day.rawValue
        }
    }
}

/// The notes on this device, oldest first, and what changes them.
public struct TestingNotebook: Codable, Equatable, Sendable {
    /// At most this many attachments a note.
    public static let maxAttachments = 12
    /// A video larger than this isn't added (the device keeps it; a smaller recording is enough).
    public static let maxVideoBytes = 300 * 1_024 * 1_024
    /// Notes sent more than this many days ago are removed (with their files) at launch.
    public static let keepSentDays = 30

    public private(set) var notes: [TestingNote]

    public init(notes: [TestingNote] = []) {
        self.notes = notes.sorted { $0.created < $1.created }
    }

    /// The notes not sent yet, oldest first.
    public var waiting: [TestingNote] { notes.filter(\.isWaiting) }
    /// The notes sent, newest sending first.
    public var sentNotes: [TestingNote] {
        notes.filter { !$0.isWaiting }.sorted { ($0.sent ?? $0.created) > ($1.sent ?? $1.created) }
    }

    public func note(_ id: UUID) -> TestingNote? {
        notes.first { $0.id == id }
    }

    /// Adds the note or replaces the one with its id. An empty note is removed instead; returns
    /// whether the notebook holds it now.
    @discardableResult
    public mutating func save(_ note: TestingNote, now: Date) -> Bool {
        var note = note
        if note.attachments.count > Self.maxAttachments {
            note.attachments = Array(note.attachments.prefix(Self.maxAttachments))
        }
        guard !note.isEmpty else {
            notes.removeAll { $0.id == note.id }
            return false
        }
        if let index = notes.firstIndex(where: { $0.id == note.id }) {
            if notes[index] != note { note.changed = now }
            notes[index] = note
        } else {
            note.changed = now
            notes.append(note)
            notes.sort { $0.created < $1.created }
        }
        return true
    }

    /// Takes the notes off the list and returns them (for Undo).
    @discardableResult
    public mutating func remove(_ ids: Set<UUID>) -> [TestingNote] {
        let removed = notes.filter { ids.contains($0.id) }
        notes.removeAll { ids.contains($0.id) }
        return removed
    }

    /// Puts removed notes back where they were (by when they were made).
    public mutating func restore(_ removed: [TestingNote]) {
        let known = Set(notes.map(\.id))
        notes += removed.filter { !known.contains($0.id) }
        notes.sort { $0.created < $1.created }
    }

    public mutating func markSent(_ ids: [UUID], at date: Date) {
        let set = Set(ids)
        for index in notes.indices where set.contains(notes[index].id) {
            notes[index].sent = date
        }
    }

    /// Back to waiting ("Send Again").
    public mutating func markWaiting(_ ids: Set<UUID>) {
        for index in notes.indices where ids.contains(notes[index].id) {
            notes[index].sent = nil
        }
    }

    /// Removes the notes sent more than `keepSentDays` before `now`; returns them.
    @discardableResult
    public mutating func sweepSent(now: Date) -> [TestingNote] {
        let cutoff = now.addingTimeInterval(-Double(Self.keepSentDays) * 86_400)
        let old = notes.filter { ($0.sent ?? .distantFuture) < cutoff }
        return remove(Set(old.map(\.id)))
    }

    /// The file names the notes use (attachments and their previews).
    public var fileNames: Set<String> {
        var names: Set<String> = []
        for note in notes {
            for attachment in note.attachments {
                names.insert(attachment.fileName)
                names.insert(attachment.thumbnailName)
            }
        }
        return names
    }

    /// Files in the attachments folder no note uses any more (left by removed notes, or by an
    /// editor that was cancelled), except those named in `keeping` (a note still being edited).
    public static func leftovers(files: [String], notebook: TestingNotebook, keeping: Set<String> = []) -> [String] {
        let used = notebook.fileNames.union(keeping)
        return files.filter { !used.contains($0) && !$0.hasPrefix(".") }.sorted()
    }

    /// "3 notes · 4 pictures · 1 video"
    public static func countText(_ notes: [TestingNote]) -> String {
        let pictures = notes.reduce(0) { $0 + $1.attachments.filter(\.isPicture).count }
        let videos = notes.reduce(0) { $0 + $1.attachments.filter { $0.kind == .video }.count }
        var parts = [notes.count == 1 ? "1 note" : "\(notes.count) notes"]
        if pictures > 0 { parts.append(pictures == 1 ? "1 picture" : "\(pictures) pictures") }
        if videos > 0 { parts.append(videos == 1 ? "1 video" : "\(videos) videos") }
        return parts.joined(separator: " · ")
    }

    // MARK: The file

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// The notebook in `data`; an empty one when there is none or it can't be read.
    public static func decode(_ data: Data?) -> TestingNotebook {
        guard let data else { return TestingNotebook() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return (try? decoder.decode(TestingNotebook.self, from: data)) ?? TestingNotebook()
    }
}
