import SwiftUI
import BinisoftKit
import NinaCore

// The rows of an Ask Nina chat: the person's question, the assistant's thinking (one calm row,
// open on a tap), what it looked at (chips), its answers (Markdown) and "Continued".

/// One row of the transcript (`AIChatLine`); a preview card is drawn by `AIProposalCard`.
struct AIChatRow: View {
    let line: AIChatLine
    let ask: AskNina

    var body: some View {
        switch line.kind {
        case .question:
            AIQuestionBubble(text: line.text)
        case .thinking:
            AIThinkingRow(text: line.text, isLive: false)
        case .activity:
            AIActivityChips(chips: line.chips)
        case .answer:
            AIAnswerText(text: line.text)
        case .proposal:
            if let id = line.proposalID, let proposal = ask.proposal(id) {
                AIProposalCard(proposal: proposal, ask: ask)
            }
        case .continued:
            Label(line.text, systemImage: "arrow.down.circle")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

/// The person's question, on the trailing side.
struct AIQuestionBubble: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: NinaSpace.xxl)
            Text(text)
                .font(NinaFont.row)
                .textSelection(.enabled)
                .padding(.horizontal, NinaSpace.l)
                .padding(.vertical, NinaSpace.m)
                .ninaTinted(NinaColor.accent, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
                .accessibilityLabel("You: \(text)")
        }
    }
}

/// "Thinking…" while the assistant thinks; afterwards "Thought it through", which opens to the
/// readable summary of its thinking. While it thinks, Nina (a 28 pt circle in her thinking state)
/// takes the spinner's place when the buddy is shown; the text stays.
struct AIThinkingRow: View {
    let text: String
    let isLive: Bool
    /// Buddy presence compact or full: Nina instead of the spinner while live.
    var showsBuddy = false

    @State private var isOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Button {
                NinaMotion.animate(NinaMotion.calm, reduceMotion: reduceMotion) { isOpen.toggle() }
            } label: {
                HStack(spacing: NinaSpace.s) {
                    if isLive, showsBuddy {
                        NinaBuddyAvatar(size: 28, state: .thinking, shape: .circle)
                    } else if isLive {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "lightbulb")
                            .foregroundStyle(NinaColor.accent)
                    }
                    Text(isLive ? "Thinking…" : "Thought it through")
                    if !text.isEmpty {
                        Image(systemName: "chevron.right")
                            .font(NinaFont.micro)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                    }
                }
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(text.isEmpty)
            .accessibilityHint(text.isEmpty ? "" : (isOpen ? "Hides what Nina thought" : "Shows what Nina thought"))
            if isOpen, !text.isEmpty {
                Text(text)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, NinaSpace.xl)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What the assistant looked at: "Looked at 14 days", "Searched foods: skyr".
struct AIActivityChips: View {
    let chips: [AIChatLine.Chip]
    var isLive = false

    var body: some View {
        NinaFlow(spacing: NinaSpace.xs, lineSpacing: NinaSpace.xs) {
            ForEach(chips) { chip in
                HStack(spacing: NinaSpace.xs) {
                    Image(systemName: chip.failed ? "exclamationmark.circle" : chip.symbol)
                        .foregroundStyle(chip.failed ? NinaColor.alertInk : NinaColor.accentInk)
                    Text(chip.title)
                        .lineLimit(1)
                }
                .font(NinaFont.note)
                .padding(.horizontal, NinaSpace.m)
                .padding(.vertical, NinaSpace.xs)
                // On the chat's page, not in a card: the card colour (inner would all but vanish
                // on paper white with Increase Contrast).
                .background(NinaColor.card, in: .capsule)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(chip.failed ? "\(chip.title), didn't work" : chip.title)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An answer: Markdown blocks – headings, paragraphs, lists, quotes, code and tables.
struct AIAnswerText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            // Blocks are drawn in order and only ever added at the end while an answer streams.
            ForEach(Array(AIMarkdown.blocks(text).enumerated()), id: \.offset) { _, block in
                AIAnswerBlock(block: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    /// Bold, italics, links and `code` inside a block; the line breaks stay.
    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

private struct AIAnswerBlock: View {
    let block: AIMarkdown.Block

    var body: some View {
        switch block {
        case .heading(let level, let text):
            Text(AIAnswerText.inline(text))
                .font(level <= 2 ? NinaFont.cardTitle : NinaFont.label)
                .padding(.top, NinaSpace.xs)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(AIAnswerText.inline(text))
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
        case .bullet(let text, let level):
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                Text(level == 0 ? "•" : "◦")
                    .foregroundStyle(NinaColor.accent)
                    .accessibilityHidden(true)
                Text(AIAnswerText.inline(text))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(NinaFont.row)
            .padding(.leading, CGFloat(level) * NinaSpace.l)
        case .numbered(let number, let text, let level):
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                Text("\(number).")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Text(AIAnswerText.inline(text))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(NinaFont.row)
            .padding(.leading, CGFloat(level) * NinaSpace.l)
        case .quote(let text):
            Text(AIAnswerText.inline(text))
                .font(NinaFont.row)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, NinaSpace.m)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(NinaColor.accent.opacity(0.5))
                        .frame(width: 3)
                }
        case .code(let text):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(text)
                    .font(.system(.callout, design: .monospaced))
                    .fixedSize()
            }
            .padding(NinaSpace.m)
            // On the chat's page: the card colour, in an inner panel's shape.
            .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        case .table(let rows):
            AIAnswerTable(rows: rows)
        case .rule:
            Divider()
        }
    }
}

/// A Markdown table: a grid that scrolls sideways when it is wider than the chat.
private struct AIAnswerTable: View {
    let rows: [[String]]

    var body: some View {
        let width = rows.map(\.count).max() ?? 0
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: NinaSpace.l, verticalSpacing: NinaSpace.xs) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    GridRow {
                        ForEach(0..<width, id: \.self) { column in
                            Text(AIAnswerText.inline(column < row.count ? row[column] : ""))
                                .font(index == 0 ? NinaFont.label : NinaFont.rowDetail)
                                .monospacedDigit()
                        }
                    }
                    if index == 0 {
                        Divider()
                            .gridCellUnsizedAxes(.horizontal)
                    }
                }
            }
            .padding(NinaSpace.m)
        }
        // On the chat's page: the card colour, in an inner panel's shape.
        .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }
}

/// What is streaming in: thinking, the tools it is using, the text so far, a retry notice.
struct AIChatLiveRows: View {
    let live: AskNina.LiveAnswer
    /// Buddy presence compact or full: Nina thinks in the "Thinking…" row.
    var showsBuddy = false

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            if let question = live.question {
                AIQuestionBubble(text: question)
            }
            if live.step == .waiting || live.step == .thinking || !live.thinking.isEmpty {
                AIThinkingRow(text: live.thinking, isLive: live.step == .waiting || live.step == .thinking, showsBuddy: showsBuddy)
            }
            if !live.chips.isEmpty {
                AIActivityChips(chips: live.chips, isLive: true)
            }
            if !live.text.isEmpty {
                AIAnswerText(text: live.text)
            }
            if let notice = live.notice {
                Label(notice, systemImage: "arrow.clockwise")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// How the last turn ended when it needs a word: an error (the kit's card with its one action),
/// cut off or stopped (Continue).
struct AIChatEnding: View {
    let ending: AITurnEnding
    let ask: AskNina
    let openSettings: () -> Void

    @Environment(AppModel.self) private var app

    var body: some View {
        if let error = ending.error {
            AIErrorCard(error, retry: { ask.retry(app: app) }, openSettings: openSettings, newChat: { ask.newChat() })
        } else if let message = ending.message {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                Text(message)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if ending.canContinue || ask.canContinueAfterStop {
                    Button {
                        ask.continueAnswer(app: app)
                    } label: {
                        Label("Continue", systemImage: "arrow.down.circle")
                    }
                    .ninaCardAction()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ninaCard(padding: NinaSpace.m)
        }
    }
}

/// A new chat: what Ask Nina can do, and four questions to start with. With the buddy shown
/// (Settings: compact or full) Nina greets you above them – a 72 pt circle (full: 120), smaller at
/// the accessibility text sizes, leaning in a little while you type; quiet keeps the plain heading.
struct AIChatWelcome: View {
    var presence: BuddyPresence = .quiet
    /// The question field has the focus: Nina listens.
    var isListening = false
    /// Round 10: the question of where Ask Nina was opened from (Today's coach card), listed first.
    var lead: String? = nil
    let onPick: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    struct Suggestion: Identifiable {
        let text: String
        let symbol: String
        var id: String { text }
    }

    static let suggestions = [
        Suggestion(text: "How did my week go?", symbol: "calendar"),
        Suggestion(text: "Plan tomorrow like my plan says", symbol: "calendar.badge.plus"),
        Suggestion(text: "Fill today's missing meals", symbol: "fork.knife"),
        Suggestion(text: "Am I eating enough protein?", symbol: "bolt.heart"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.l) {
            if presence.showsFigure {
                greeting
            } else {
                heading
            }
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                ForEach(shownSuggestions) { suggestion in
                    Button {
                        onPick(suggestion.text)
                    } label: {
                        HStack(spacing: NinaSpace.m) {
                            Image(systemName: suggestion.symbol)
                                .foregroundStyle(NinaColor.accentInk)
                                .frame(width: NinaSpace.xl)
                            Text(suggestion.text)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.circle")
                                .foregroundStyle(.secondary)
                        }
                        .font(NinaFont.row)
                        .padding(NinaSpace.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
                        .contentShape(.rect(cornerRadius: NinaRadius.inner, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Asks Nina")
                }
            }
        }
    }

    /// The lead question first, then the usual four (without a repeat of it).
    private var shownSuggestions: [Suggestion] {
        guard let lead, !lead.isEmpty else { return Self.suggestions }
        return [Suggestion(text: lead, symbol: "figure.run")] + Self.suggestions.filter { $0.text != lead }
    }

    /// Quiet: the plain heading and what Ask Nina can do.
    private var heading: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Label("Ask Nina", systemImage: "sparkles")
                .font(NinaFont.cardTitle)
                .foregroundStyle(NinaColor.accentInk)
            Text(AIChatWelcomeText.about)
                .font(NinaFont.rowDetail)
                // On the paper page `.secondary` is 3.34 : 1; this keeps 4.5 : 1.
                .foregroundStyle(NinaColor.neutralInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Compact and full: Nina and her hello, in her own words.
    private var greeting: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            // A circle, so she can lean in while you type (a tile stays upright).
            NinaBuddyAvatar(size: figureSize, state: isListening ? .listening : .idle, shape: .circle)
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text(AIChatWelcomeText.hello)
                    .font(NinaFont.cardTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(AIChatWelcomeText.whatToAsk)
                    .font(NinaFont.rowDetail)
                    // On the paper page `.secondary` is 3.34 : 1; this keeps 4.5 : 1.
                    .foregroundStyle(NinaColor.neutralInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The figure gives way first when the text grows.
    private var figureSize: CGFloat {
        if typeSize.isAccessibilitySize { return 48 }
        return presence == .full ? 120 : 72
    }
}

enum AIChatWelcomeText {
    /// Quiet: what Ask Nina can do (about Nina, not in her voice).
    static let about = "Ask about your diary, your plan and your progress – or let Nina plan meals. Nothing is saved until you confirm it."
    /// Compact and full: Nina's hello …
    static let hello = "Hi, I'm Nina, your nutrition buddy."
    /// … and what to ask her, in her words.
    static let whatToAsk = "Ask me about your diary, your plan and your progress – or let me plan meals. Nothing is saved until you confirm it."
}
