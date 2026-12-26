import Foundation

// Build 85, Ask Nina's voice mode: her answer (Markdown in the chat) as words to say. Headings,
// paragraphs, list items and quotes become sentences; bold, italics, links and `code` lose their
// marks; tables and code blocks stay on screen ("The details are on screen."). A long answer stops
// at a sentence end near `limit` – the rest is on screen – so a voice never reads a page aloud
// (and ElevenLabs isn't paid for one). `CallLine` then makes the units and numbers speakable
// (`SpeakableText`).

/// Ask Nina's answer as text for a voice.
public enum SpokenReply {
    /// The most characters said of one answer (well below ElevenLabs' per-request limits).
    public static let limit = 600

    /// The last turn of a chat as voice mode reads it: the answer text after the last question
    /// (its parts joined) and the preview cards it brought, in order.
    public static func latest(_ lines: [AIChatLine]) -> (answer: String, proposals: [String]) {
        let start = (lines.lastIndex { $0.kind == .question }).map { $0 + 1 } ?? 0
        var parts: [String] = []
        var proposals: [String] = []
        for line in lines[start...] {
            switch line.kind {
            case .answer:
                let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { parts.append(text) }
            case .proposal:
                if let id = line.proposalID { proposals.append(id) }
            default:
                break
            }
        }
        return (parts.joined(separator: "\n\n"), proposals)
    }

    public static func text(_ markdown: String, language: CallLanguage, limit: Int = SpokenReply.limit) -> String {
        var sentences: [String] = []
        var skipped = false
        for block in AIMarkdown.blocks(markdown) {
            switch block {
            case .heading(_, let text), .quote(let text):
                sentences.append(sentence(plain(text)))
            case .paragraph(let text):
                sentences.append(sentence(plain(text)))
            case .bullet(let text, _), .numbered(_, let text, _):
                sentences.append(sentence(plain(text)))
            case .table, .code:
                skipped = true
            case .rule:
                break
            }
        }
        var text = sentences.filter { !$0.isEmpty }.joined(separator: " ")
        let german = language == .german
        if text.count > limit {
            text = cut(text, limit: limit) + " " + (german ? "Den Rest siehst du am Bildschirm." : "The rest is on screen.")
        } else if skipped {
            text += (text.isEmpty ? "" : " ") + (german ? "Die Details stehen am Bildschirm." : "The details are on screen.")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A block's text without Markdown marks, on one line.
    static func plain(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "\n", with: " ")
        // Images and links keep their words: "![alt](url)" → "alt", "[text](url)" → "text".
        result = SpeakableText.replacing(#"!?\[([^\]]*)\]\([^)]*\)"#, in: result, with: "$1")
        // Bare addresses aren't read out.
        result = SpeakableText.replacing(#"https?://\S+"#, in: result, with: "")
        // Emphasis and code marks; a lone "*" between words ("2 * 3") stays.
        result = SpeakableText.replacing(#"(\*\*|__|~~|`)"#, in: result, with: "")
        result = SpeakableText.replacing(#"(?<![\p{L}\d])[*_](?=\S)|(?<=\S)[*_](?![\p{L}\d])"#, in: result, with: "")
        result = SpeakableText.replacing(#"\s+"#, in: result, with: " ")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Ends with a full stop unless it ends with punctuation already ("Protein: 148 g" → "Protein: 148 g.").
    static func sentence(_ text: String) -> String {
        guard let last = text.last else { return "" }
        if ".!?:;…".contains(last) {
            // A heading or list lead-in ending with ":" is still a sentence end for the voice.
            return last == ":" ? String(text.dropLast()) + "." : text
        }
        return text + "."
    }

    /// The text up to the last sentence end within `limit` (else the last space).
    static func cut(_ text: String, limit: Int) -> String {
        let head = String(text.prefix(limit))
        if let end = head.lastIndex(where: { ".!?".contains($0) }), head.distance(from: head.startIndex, to: end) > limit / 3 {
            return String(head[...end])
        }
        if let space = head.lastIndex(of: " ") { return String(head[..<space]) + "…" }
        return head + "…"
    }
}
