import Foundation

/// The blocks of an Ask Nina answer (Markdown): headings, paragraphs, lists, quotes, code, tables
/// and rules. The chat draws each block; the text inside a block (bold, italics, links, `code`)
/// is left to `AttributedString(markdown:)`. Works on half-streamed text too: an open code fence
/// or table simply ends with the text.
public enum AIMarkdown {
    public enum Block: Equatable, Sendable {
        case heading(level: Int, text: String)
        /// Lines kept as they were written (the chat keeps single line breaks).
        case paragraph(String)
        /// `- item`, `* item`; `level` 0 at the margin, 1 indented once …
        case bullet(String, level: Int)
        /// `1. item`
        case numbered(Int, String, level: Int)
        case quote(String)
        case code(String)
        /// Rows of cells; the first row is the header. The `|---|` row is dropped.
        case table([[String]])
        case rule
    }

    public static func blocks(_ text: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var quote: [String] = []
        var table: [[String]] = []
        var code: [String]?

        func flush() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: "\n")))
                paragraph = []
            }
            if !quote.isEmpty {
                blocks.append(.quote(quote.joined(separator: "\n")))
                quote = []
            }
            if !table.isEmpty {
                blocks.append(.table(table))
                table = []
            }
        }

        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        for raw in lines {
            if var open = code {
                if raw.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    blocks.append(.code(open.joined(separator: "\n")))
                    code = nil
                } else {
                    open.append(raw)
                    code = open
                }
                continue
            }
            let line = raw.trimmingCharacters(in: .whitespaces)
            let indent = raw.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            let level = min(indent / 2, 3)

            if line.isEmpty {
                flush()
                continue
            }
            if line.hasPrefix("```") {
                flush()
                code = []
                continue
            }
            if let heading = heading(line) {
                flush()
                blocks.append(heading)
                continue
            }
            if isRule(line) {
                flush()
                blocks.append(.rule)
                continue
            }
            if line.hasPrefix("|") {
                // A table line after text: the text ends here (a table only follows a table line).
                if !paragraph.isEmpty || !quote.isEmpty { flush() }
                let cells = tableCells(line)
                if !cells.allSatisfy(isSeparatorCell) { table.append(cells) }
                continue
            }
            if !table.isEmpty { flush() }
            if line.hasPrefix(">") {
                if !paragraph.isEmpty { flush() }
                quote.append(String(line.dropFirst()).trimmingCharacters(in: .whitespaces))
                continue
            }
            if !quote.isEmpty { flush() }
            if let item = bullet(line) {
                flush()
                blocks.append(.bullet(item, level: level))
                continue
            }
            if let (number, item) = numbered(line) {
                flush()
                blocks.append(.numbered(number, item, level: level))
                continue
            }
            // An indented line right after a list item continues it.
            if paragraph.isEmpty, indent >= 2, let last = blocks.last {
                switch last {
                case .bullet(let item, let itemLevel):
                    blocks[blocks.count - 1] = .bullet(item + "\n" + line, level: itemLevel)
                    continue
                case .numbered(let number, let item, let itemLevel):
                    blocks[blocks.count - 1] = .numbered(number, item + "\n" + line, level: itemLevel)
                    continue
                default:
                    break
                }
            }
            paragraph.append(line)
        }
        if let open = code { blocks.append(.code(open.joined(separator: "\n"))) }
        flush()
        return blocks
    }

    static func heading(_ line: String) -> Block? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        guard rest.first == " " else { return nil }
        return .heading(level: hashes, text: rest.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#")).trimmingCharacters(in: .whitespaces))
    }

    static func isRule(_ line: String) -> Bool {
        let compact = line.replacingOccurrences(of: " ", with: "")
        guard compact.count >= 3, let first = compact.first, "-*_".contains(first) else { return false }
        return compact.allSatisfy { $0 == first }
    }

    static func bullet(_ line: String) -> String? {
        for marker in ["- ", "* ", "+ ", "• "] where line.hasPrefix(marker) {
            return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    static func numbered(_ line: String) -> (Int, String)? {
        let digits = line.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 3, let number = Int(digits) else { return nil }
        let rest = line.dropFirst(digits.count)
        guard let mark = rest.first, mark == "." || mark == ")", rest.dropFirst().first == " " else { return nil }
        return (number, rest.dropFirst(2).trimmingCharacters(in: .whitespaces))
    }

    static func tableCells(_ line: String) -> [String] {
        var body = line.trimmingCharacters(in: .whitespaces)
        if body.hasPrefix("|") { body.removeFirst() }
        if body.hasSuffix("|") { body.removeLast() }
        return body.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    static func isSeparatorCell(_ cell: String) -> Bool {
        !cell.isEmpty && cell.allSatisfy { $0 == "-" || $0 == ":" || $0 == " " }
    }
}
