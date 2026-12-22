import Foundation

/// The last change made outside the app – a widget button, a Control Center control, a
/// notification's "Eaten", Siri – which had no place to show "Undo". The writer records it as one
/// small file in the App Group folder (`record(in:)`); the next time Nina becomes active within
/// `freshness` (10 minutes) Today shows the usual toast, "Added from the widget: 250 ml water", with
/// Undo (`take(from:now:)` reads it once and removes the file). Undo works from what the record
/// holds: the records written (`ids`) and what a changed value was before (`previous`).
public struct LastExternalAction: Codable, Equatable, Sendable, Identifiable {
    /// What was done – and so how Undo reverses it.
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// Water logged (`ids`: the water logs; Undo moves them to the trash).
        case water
        /// Food logged (`ids`: the entries; Undo moves them to the trash).
        case logged
        /// Planned food marked eaten or skipped (`ids`: the entries; `previous`: their status
        /// before, an `EntryStatus` raw value – Undo puts it back).
        case status
        /// A daily check ticked or set back (`target`: the check id; `previous`: its state before,
        /// a `CheckState` raw value or "" for open).
        case check
        /// The day type set (`target`: the new type id; `previous`: the type marked before, "" for
        /// none).
        case dayType
        /// A weigh-in logged (`ids`: the weight entries; Undo moves them to the trash).
        case weight

        /// The verb of the message: "Added", "Marked", …
        var verb: String {
            switch self {
            case .water: "Added"
            case .logged, .weight: "Logged"
            case .status: "Changed"
            case .check: "Ticked"
            case .dayType: "Set"
            }
        }
    }

    /// Where it was done.
    public enum Source: String, Codable, Sendable, CaseIterable {
        case widget, control, notification, siri, shortcut, watch

        /// "from the widget", "with Siri", …
        public var phrase: String {
            switch self {
            case .widget: "from the widget"
            case .control: "from Control Center"
            case .notification: "from a notification"
            case .siri: "with Siri"
            case .shortcut: "from a shortcut"
            case .watch: "on your watch"
            }
        }
    }

    public var id: UUID
    public var kind: Kind
    public var source: Source
    /// What it was, for the message: "250 ml water", "Overnight Oats", "Vitamin D".
    public var what: String
    /// The diary day it changed (`DayKey.rawValue`).
    public var day: String
    public var at: Date
    /// The records written or changed (water logs, entries, weight entries).
    public var ids: [UUID]
    /// The value before the change (an entry status, a check state, a day type id; "" for none).
    public var previous: String
    /// The check or day type it was about ("" otherwise).
    public var target: String
    /// The verb, when the kind's own doesn't fit ("Marked as eaten", "Skipped", "Unticked").
    public var verb: String

    public init(id: UUID = UUID(), kind: Kind, source: Source, what: String, day: DayKey, at: Date,
                ids: [UUID] = [], previous: String = "", target: String = "", verb: String = "") {
        self.id = id
        self.kind = kind
        self.source = source
        self.what = what
        self.day = day.rawValue
        self.at = at
        self.ids = ids
        self.previous = previous
        self.target = target
        self.verb = verb
    }

    /// How long Undo is offered after the change: 10 minutes.
    public static let freshness: TimeInterval = 10 * 60

    /// Recent enough to offer Undo (and not from the future: a clock moved back never offers a
    /// stale one forever).
    public func isFresh(now: Date) -> Bool {
        let age = now.timeIntervalSince(at)
        return age >= -60 && age <= LastExternalAction.freshness
    }

    public var dayKey: DayKey? { DayKey(day) }

    /// "Added from the widget: 250 ml water", "Marked as eaten from a notification: Overnight Oats".
    public var message: String {
        let verb = self.verb.isEmpty ? kind.verb : self.verb
        let what = self.what.trimmingCharacters(in: .whitespacesAndNewlines)
        return what.isEmpty ? "\(verb) \(source.phrase)" : "\(verb) \(source.phrase): \(what)"
    }

    /// The SF Symbol of the toast.
    public var symbol: String {
        switch kind {
        case .water: "drop.fill"
        case .logged: "fork.knife"
        case .status: "checkmark.circle"
        case .check: "checklist"
        case .dayType: "calendar"
        case .weight: "scalemass"
        }
    }

    // MARK: The file

    /// The file's name in the App Group folder.
    public static let fileName = "last-external-action.json"

    public static func url(in folder: URL) -> URL {
        folder.appendingPathComponent(fileName)
    }

    /// Writes this action (replacing an older one). Atomic, so a reader never sees half a file.
    public func record(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(self).write(to: LastExternalAction.url(in: folder), options: .atomic)
    }

    /// The recorded action, if there is one that can be read (nil for a missing or broken file).
    public static func read(from folder: URL) -> LastExternalAction? {
        guard let data = try? Data(contentsOf: url(in: folder)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(LastExternalAction.self, from: data)
    }

    /// Reads the action once: the file is removed whatever it holds, and the action comes back
    /// only while it is fresh – so Undo is offered once, and never for an old change.
    public static func take(from folder: URL, now: Date) -> LastExternalAction? {
        let file = url(in: folder)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let action = read(from: folder)
        try? FileManager.default.removeItem(at: file)
        guard let action, action.isFresh(now: now) else { return nil }
        return action
    }
}
