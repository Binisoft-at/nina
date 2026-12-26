import Foundation
import BinisoftKitCore

// Build 85: long chats stay cheap. Every question sends the chat again (cached while it goes on,
// read again in full after a pause), so a long chat costs more with every question. When a chat
// grows past `turnLimit` questions or `characterLimit` characters (tool results are most of it),
// its older turns are folded: the app writes a short record of them – each question, what Nina
// looked at, the start of her answer, what became of a preview – and sends that as a <so_far>
// block in place of those messages. The last turns stay word for word (`keepTurns`, fewer when
// they are very long, at least one); tool results of folded turns are never sent again. The
// record is written by the app from the transcript – no request, nothing that can fail – and kept
// in the chat's file (`AIChat.fold`), so the next fold adds to it. The screen shows every message
// as before.

/// The earlier part of a chat, summed up for the assistant.
public struct AIChatFold: Codable, Equatable, Sendable {
    /// One folded question and its answer.
    public struct Turn: Codable, Equatable, Sendable {
        /// The diary day the question was asked on (from its <context> block).
        public var day: DayKey?
        public var question: String
        /// The start of the answer's text.
        public var answer: String
        /// What Nina looked at ("Looked at 7 days", "Checked nutrient markers").
        public var did: [String]
        /// What became of its previews ("Preview: 6 entries on Wed 23 Dec – confirmed").
        public var outcomes: [String]

        public init(day: DayKey? = nil, question: String, answer: String, did: [String] = [], outcomes: [String] = []) {
            self.day = day
            self.question = question
            self.answer = answer
            self.did = did
            self.outcomes = outcomes
        }
    }

    /// How many of the chat's first messages the record stands for.
    public var messageCount: Int
    public var turns: [Turn]
    /// Older turns that no longer fit into the record.
    public var omitted: Int

    public init(messageCount: Int, turns: [Turn], omitted: Int = 0) {
        self.messageCount = messageCount
        self.turns = turns
        self.omitted = omitted
    }

    // MARK: The rule

    /// More questions than this since the last fold: fold.
    public static let turnLimit = 8
    /// The last questions kept word for word.
    public static let keepTurns = 4
    /// Characters (of the messages as sent, about 4 per token) since the last fold: fold.
    public static let characterLimit = 48_000
    /// The whole record at most (the oldest turns go first).
    public static let summaryLimit = 3_200
    static let questionLength = 220
    static let answerLength = 360
    static let maxDid = 4

    /// The opening tag of the record (the transcript hides it).
    public static let tag = "<so_far>"

    /// A message that starts a turn: the person's question (or Continue), not tool results.
    static func startsTurn(_ message: AIMessage) -> Bool {
        message.role == .user && !message.isToolResultsOnly
    }

    /// The indices of the messages that start a turn, from `start` on.
    static func turnStarts(_ messages: [AIMessage], from start: Int) -> [Int] {
        guard start < messages.count else { return [] }
        return (start..<messages.count).filter { startsTurn(messages[$0]) }
    }

    /// The messages' size as sent (their JSON).
    static func size(_ messages: ArraySlice<AIMessage>) -> Int {
        messages.reduce(0) { $0 + $1.json.jsonString.utf8.count }
    }

    /// Where the word-for-word part should start after a fold, or nil when the chat is short
    /// enough. Checked before a question is sent. `force` folds all but the last turn (after
    /// "This chat is full").
    public static func foldPoint(_ chat: AIChat, force: Bool = false) -> Int? {
        let starts = turnStarts(chat.messages, from: chat.foldedCount)
        guard starts.count > 1, let first = starts.first else { return nil }
        if !force, starts.count <= turnLimit, size(chat.messages[first...]) <= characterLimit { return nil }
        var keep = min(force ? 1 : keepTurns, starts.count - 1)
        while keep > 1, size(chat.messages[starts[starts.count - keep]...]) > characterLimit / 2 { keep -= 1 }
        return starts[starts.count - keep]
    }

    /// The chat's record with the turns before `point` added (the oldest go when it grows past
    /// `summaryLimit`).
    public static func folding(_ chat: AIChat, upTo point: Int, calendar: Calendar = .current) -> AIChatFold {
        let start = chat.foldedCount
        var turns = start > 0 ? chat.fold?.turns ?? [] : []
        var omitted = start > 0 ? chat.fold?.omitted ?? 0 : 0
        let starts = turnStarts(chat.messages, from: start).filter { $0 < point }
        for (index, first) in starts.enumerated() {
            let end = index + 1 < starts.count ? starts[index + 1] : point
            turns.append(turn(chat.messages[first..<end], proposals: chat.proposals, calendar: calendar))
        }
        var fold = AIChatFold(messageCount: point, turns: turns, omitted: omitted)
        while fold.turns.count > 1, fold.text(calendar: calendar).count > summaryLimit {
            fold.turns.removeFirst()
            omitted += 1
            fold.omitted = omitted
        }
        return fold
    }

    /// One turn: the question, the start of the answer, the tools, the previews.
    static func turn(_ messages: ArraySlice<AIMessage>, proposals: [AIProposal], calendar: Calendar) -> Turn {
        guard let first = messages.first else { return Turn(question: "", answer: "") }
        let day = contextDay(in: first)
        let question = AIAssistant.question(in: first) ?? "Continue"
        var answer: [String] = []
        var did: [String] = []
        var outcomes: [String] = []
        let byID = Dictionary(proposals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for message in messages where message.role == .assistant {
            for block in message.content {
                switch block.blockType {
                case "text":
                    answer.append(block["text"]?.stringValue ?? "")
                case "tool_use":
                    guard let call = AIToolCall(block: block) else { continue }
                    if call.name == AIAssistant.Tool.proposeChanges.rawValue {
                        if let proposal = byID[call.id] { outcomes.append(outcome(proposal, calendar: calendar)) }
                        continue
                    }
                    let title = AIAssistant.activity(name: call.name, input: call.input, today: day, calendar: calendar)
                    if !did.contains(title), did.count < maxDid { did.append(title) }
                default:
                    continue
                }
            }
        }
        return Turn(day: day, question: shortened(question, to: questionLength),
                    answer: shortened(answer.joined(separator: " "), to: answerLength), did: did, outcomes: outcomes)
    }

    /// "Preview: 6 entries on Wed 23 Dec – confirmed".
    static func outcome(_ proposal: AIProposal, calendar: Calendar) -> String {
        let state: String
        switch proposal.state {
        case .pending: state = "not answered yet"
        case .confirmed: state = "confirmed"
        case .declined: state = "declined"
        case .undone: state = "confirmed, then undone"
        }
        var all = proposal
        for food in all.foods { all.setIncluded(food.id, true) }
        for meal in all.meals { all.setIncluded(meal.id, true) }
        for fill in all.fills { all.setIncluded(fill.id, true) }
        for day in all.days {
            for item in day.groups.flatMap(\.items) { all.setIncluded(item.id, true) }
            for water in day.water { all.setIncluded(water.id, true) }
        }
        let held = proposal.state == .confirmed ? proposal.selection(calendar: calendar) : all.selection(calendar: calendar)
        return "Preview: " + AIAssistant.summary(held, calendar: calendar) + " – " + state
    }

    /// The diary day of a question's <context> block ("Diary day: 2026-12-22 (Tuesday)").
    static func contextDay(in message: AIMessage) -> DayKey? {
        for block in message.content {
            guard let text = block["text"]?.stringValue, text.hasPrefix(AIAssistant.contextTag),
                  let range = text.range(of: "Diary day: ") else { continue }
            return DayKey(String(text[range.upperBound...].prefix(10)))
        }
        return nil
    }

    /// One line, Markdown's bold marks dropped, at most `limit` characters (cut at a word, "…").
    static func shortened(_ text: String, to limit: Int) -> String {
        let line = text.replacingOccurrences(of: "**", with: "")
            .split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        guard line.count > limit else { return line }
        let cut = line.prefix(limit - 1)
        let word = cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut
        return word.trimmingCharacters(in: .whitespaces) + "…"
    }

    // MARK: The record

    /// The <so_far> block that goes in front of the first message sent word for word.
    public func text(calendar: Calendar = .current) -> String {
        var lines = [Self.tag, "The earlier part of this chat, summed up by Nina (those messages and their tool results aren't sent again):"]
        if omitted > 0 { lines.append("(\(omitted) earlier \(omitted == 1 ? "question" : "questions") left out.)") }
        for (index, turn) in turns.enumerated() {
            let day = turn.day.map { AIAssistant.shortDay($0, calendar: calendar) + " – " } ?? ""
            lines.append("\(index + 1). \(day)Asked: \(turn.question)")
            if !turn.did.isEmpty { lines.append("   You: " + turn.did.joined(separator: "; ") + ".") }
            if !turn.answer.isEmpty { lines.append("   Answer: " + turn.answer) }
            for outcome in turn.outcomes { lines.append("   " + outcome + ".") }
        }
        lines.append("</so_far>")
        return lines.joined(separator: "\n")
    }
}

extension AIChat {
    /// The messages the record stands for: 0 without one, or when it no longer fits the chat.
    public var foldedCount: Int {
        guard let fold, fold.messageCount > 0, fold.messageCount < messages.count,
              AIChatFold.startsTurn(messages[fold.messageCount]) else { return 0 }
        return fold.messageCount
    }

    /// Folds the older turns when the chat has grown past the limits (`AIChatFold.foldPoint`).
    /// True when it folded: the conversation has to start again from `requestHistory`.
    @discardableResult
    public mutating func foldIfNeeded(force: Bool = false, calendar: Calendar = .current) -> Bool {
        guard let point = AIChatFold.foldPoint(self, force: force), point > foldedCount else { return false }
        fold = AIChatFold.folding(self, upTo: point, calendar: calendar)
        return true
    }

    /// What the assistant gets of this chat: after a fold the record, in front of the first message
    /// kept word for word, and the messages from there; else every message.
    public func requestHistory(calendar: Calendar = .current) -> [AIMessage] {
        let count = foldedCount
        guard count > 0, let fold else { return messages }
        var kept = Array(messages[count...])
        let first = kept[0]
        kept[0] = AIMessage(role: .user, content: [AIBlock.text(fold.text(calendar: calendar))] + first.content)
        return kept
    }
}
