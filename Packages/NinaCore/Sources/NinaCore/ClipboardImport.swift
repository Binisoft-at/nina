import Foundation

/// Whether text on the clipboard is something to import in Nina: one or more of Nina's CSV formats
/// (goals & settings, foods, meals & recipes, diary, weight & body) as Nina exports them or as an AI
/// writes them with Nina's prompts – also in ```csv blocks with a line or two around them.
///
/// Stricter than the import itself, which reads whatever it is given: Nina only offers the import
/// on its own when every part starts with a header it surely knows (`ImportBundle.strongHeader`:
/// four or more of the format's columns, no numbers; settings: `setting,value` or rows of known
/// settings keys) and has at least one row, and the parts are most of the text. A message that only
/// quotes a header (one of Nina's prompts, a recipe with commas) is never offered.
public enum ClipboardImport {
    /// What was found.
    public struct Found: Equatable, Sendable {
        /// The formats, in the order of the text.
        public var kinds: [ImportKind]
        /// Rows of data, headers not counted.
        public var rows: Int

        public init(kinds: [ImportKind], rows: Int) {
            self.kinds = kinds
            self.rows = rows
        }
    }

    /// Longer text isn't looked at: 20 MB of UTF-8 (a diary export of many years is far less).
    public static let maximumBytes = 20_000_000

    /// The formats and rows of `text`, or nil when it isn't clearly one of Nina's files.
    public static func find(_ text: String) -> Found? {
        guard text.utf8.count <= maximumBytes,
              text.contains(where: { $0 == "," || $0 == ";" || $0 == "\t" }) else { return nil }
        let split = ImportBundle.split(text)
        guard !split.parts.isEmpty else { return nil }
        var rows = 0
        var partLines = 0
        for part in split.parts {
            let lines = nonEmptyLines(part.text)
            guard let first = lines.first else { return nil }
            let header = ImportBundle.strongHeader(first)
            let data: Int
            if part.kind == .settings {
                guard header == .settings || SettingsCSV.looksLikeSettings(Array(lines.prefix(12))) else { return nil }
                data = header == .settings ? lines.count - 1 : lines.count
            } else {
                guard header == part.kind else { return nil }
                data = lines.count - 1
            }
            guard data >= 1 else { return nil }
            rows += data
            partLines += lines.count
        }
        // The parts are at least half of the text's lines (the code fences aside).
        let all = nonEmptyLines(ImportBundle.lineEnds(text)).filter { !$0.hasPrefix("```") }.count
        guard partLines * 2 >= all else { return nil }
        return Found(kinds: split.parts.map(\.kind), rows: rows)
    }

    /// A short fingerprint of a text (FNV-1a over its UTF-8, then its length in bytes), to remember
    /// which clipboard text was offered already, or copied by Nina itself, without keeping the text.
    public static func fingerprint(_ text: String) -> String {
        "\(ExchangeHash.hex(text))-\(text.utf8.count)"
    }

    static func nonEmptyLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
