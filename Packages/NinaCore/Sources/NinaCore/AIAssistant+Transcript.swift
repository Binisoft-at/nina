import Foundation
import BinisoftKitCore

// An Ask Nina chat as Nina keeps it (a device-only file, never iCloud): the raw messages exactly
// as the API sent them (they go back unchanged), the previews the assistant proposed, and the
// notes about what the person did with them (sent along with the next question). The screen shows
// `AIAssistant.lines(of:)`: questions without Nina's context block, one "Thought" and one row of
// tool chips per answer, the answer text and the preview cards.

/// One chat.
public struct AIChat: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var created: Date
    public var updated: Date
    public var messages: [AIMessage]
    public var proposals: [AIProposal]
    /// Notes for the assistant ("Confirmed: …") that go with the next question.
    public var pendingNotes: [String]
    /// Build 85: the chat's first messages, summed up for the assistant (`AIChatFold`): sent as a
    /// short <so_far> record instead of those messages. The screen still shows every message.
    /// Optional, so chats stored before still read.
    public var fold: AIChatFold?

    public init(id: UUID = UUID(), title: String = "", created: Date = Date(), messages: [AIMessage] = [],
                proposals: [AIProposal] = [], pendingNotes: [String] = [], fold: AIChatFold? = nil) {
        self.id = id
        self.title = title
        self.created = created
        updated = created
        self.messages = messages
        self.proposals = proposals
        self.pendingNotes = pendingNotes
        self.fold = fold
    }

    public var isEmpty: Bool { messages.isEmpty }

    public func proposal(_ id: String) -> AIProposal? {
        proposals.first { $0.id == id }
    }

    /// Adds or replaces a proposal.
    public mutating func store(_ proposal: AIProposal) {
        if let index = proposals.firstIndex(where: { $0.id == proposal.id }) {
            proposals[index] = proposal
        } else {
            proposals.append(proposal)
        }
    }

    /// A message the conversation added; the first question names the chat.
    public mutating func append(_ message: AIMessage, now: Date = Date()) {
        messages.append(message)
        updated = now
        if title.isEmpty, message.role == .user, let question = AIAssistant.question(in: message) {
            title = AIAssistant.title(for: question)
        }
    }

    public var summary: AIChatSummary {
        AIChatSummary(id: id, title: title.isEmpty ? "New chat" : title, updated: updated)
    }
}

/// A chat in the list of past chats.
public struct AIChatSummary: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var updated: Date

    public init(id: UUID, title: String, updated: Date) {
        self.id = id
        self.title = title
        self.updated = updated
    }
}

/// One row of the chat screen.
public struct AIChatLine: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        /// What the person typed.
        case question
        /// The readable summary of the assistant's thinking for one answer.
        case thinking
        /// The tools one answer used, as chips.
        case activity
        /// Answer text (Markdown).
        case answer
        /// A preview card (`proposalID`).
        case proposal
        /// "Continue" was tapped.
        case continued
    }

    /// A tool the assistant used.
    public struct Chip: Equatable, Hashable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var symbol: String
        public var failed: Bool

        public init(id: String, title: String, symbol: String, failed: Bool = false) {
            self.id = id
            self.title = title
            self.symbol = symbol
            self.failed = failed
        }
    }

    public var id: String
    public var kind: Kind
    public var text: String
    public var chips: [Chip]
    public var proposalID: String?

    public init(id: String, kind: Kind, text: String = "", chips: [Chip] = [], proposalID: String? = nil) {
        self.id = id
        self.kind = kind
        self.text = text
        self.chips = chips
        self.proposalID = proposalID
    }
}

extension AIAssistant {
    /// What `AIConversation.continueAnswer()` sends (shown as a small "Continued" line).
    public static let continueText = "Please continue exactly where you stopped."

    /// The person's own words in a user message: the text blocks that aren't Nina's context or
    /// notes. Nil for tool results and for "Continue".
    public static func question(in message: AIMessage) -> String? {
        guard message.role == .user, !message.isToolResultsOnly else { return nil }
        let texts = message.content.compactMap { block -> String? in
            guard block.blockType == "text", let text = block["text"]?.stringValue else { return nil }
            if text.hasPrefix(contextTag) || text.hasPrefix(noteTag) || text.hasPrefix(AIChatFold.tag) { return nil }
            return text
        }
        let joined = texts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !joined.isEmpty, joined != continueText else { return nil }
        return joined
    }

    /// The chat's name: the first question's first line, at most 48 characters.
    public static func title(for question: String) -> String {
        let line = question.split(whereSeparator: \.isNewline).first.map(String.init) ?? question
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 48 else { return trimmed }
        let cut = trimmed.prefix(47)
        let word = cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut
        return word.trimmingCharacters(in: .whitespaces) + "…"
    }

    /// The rows of a chat. Per answer (everything after a question until the next one): its
    /// thinking in one row, its tools in one row of chips, then its text and preview cards in
    /// order.
    public static func lines(of chat: AIChat, today: DayKey? = nil, calendar: Calendar = .current) -> [AIChatLine] {
        var failed = Set<String>()
        for message in chat.messages where message.isToolResultsOnly {
            for block in message.content where block["is_error"]?.boolValue == true {
                if let id = block["tool_use_id"]?.stringValue { failed.insert(id) }
            }
        }
        let proposals = Set(chat.proposals.map(\.id))
        var lines: [AIChatLine] = []
        var thinking: [String] = []
        var chips: [AIChatLine.Chip] = []
        var content: [AIChatLine] = []
        var turn = "start"

        func flush() {
            let text = thinking.filter { !$0.isEmpty }.joined(separator: "\n\n")
            if !text.isEmpty { lines.append(AIChatLine(id: "\(turn)-thinking", kind: .thinking, text: text)) }
            if !chips.isEmpty { lines.append(AIChatLine(id: "\(turn)-activity", kind: .activity, chips: chips)) }
            lines += content
            thinking = []
            chips = []
            content = []
        }

        for (index, message) in chat.messages.enumerated() {
            switch message.role {
            case .user:
                guard !message.isToolResultsOnly else { continue }
                flush()
                turn = "m\(index)"
                if let question = question(in: message) {
                    lines.append(AIChatLine(id: turn, kind: .question, text: question))
                } else if message.content.contains(where: { $0["text"]?.stringValue == continueText }) {
                    lines.append(AIChatLine(id: turn, kind: .continued, text: "Continued"))
                }
            case .assistant:
                var text = ""
                func endText(_ blockIndex: Int) {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        content.append(AIChatLine(id: "m\(index)-b\(blockIndex)", kind: .answer, text: trimmed))
                    }
                    text = ""
                }
                for (blockIndex, block) in message.content.enumerated() {
                    switch block.blockType {
                    case "text":
                        text += block["text"]?.stringValue ?? ""
                    case "thinking":
                        thinking.append(block["thinking"]?.stringValue ?? "")
                    case "tool_use":
                        endText(blockIndex)
                        guard let call = AIToolCall(block: block) else { continue }
                        chips.append(AIChatLine.Chip(id: call.id,
                                                     title: activity(name: call.name, input: call.input, today: today, calendar: calendar),
                                                     symbol: activitySymbol(name: call.name), failed: failed.contains(call.id)))
                        if call.name == Tool.proposeChanges.rawValue, proposals.contains(call.id) {
                            content.append(AIChatLine(id: "p-\(call.id)", kind: .proposal, proposalID: call.id))
                        }
                    default:
                        continue
                    }
                }
                endText(message.content.count)
            }
        }
        flush()
        return lines
    }
}
