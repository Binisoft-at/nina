import SwiftUI
import BinisoftKit
import NinaCore

/// Insights' "Patterns" card: what repeats in the last 8 weeks (NinaCore `NutritionPatterns`) –
/// up to three good ones and three worth a look, strongest first, each with its numbers in one
/// sentence. A row opens its detail (`PatternsPage`); with too little data the card says how much
/// more it needs instead of guessing.
struct PatternsCard: View {
    @Environment(AppModel.self) private var app
    @State private var insights: NutritionInsights?

    var body: some View {
        NinaCard("Patterns", symbol: "sparkles", info: NinaInfo("Patterns", PatternsText.info)) {
            if let insights {
                content(insights.patterns)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 100)
            }
        }
        .task(id: NutritionInsights.key(app)) {
            let loaded = await NutritionInsights.load(app: app)
            guard !Task.isCancelled else { return }
            insights = loaded
        }
    }

    @ViewBuilder
    private func content(_ result: NutritionPatterns.Result) -> some View {
        if result.isEmpty {
            Text(PatternsText.empty(result))
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: NinaSpace.l) {
                if !result.positive.isEmpty {
                    group(PatternsText.good, symbol: "hand.thumbsup.fill", result.positive)
                }
                if !result.negative.isEmpty {
                    group(PatternsText.worthALook, symbol: "eye", result.negative)
                }
                if app.asksNina {
                    PatternsExplainButton(question: AIAssistant.patternsQuestion, note: AIAssistant.patternsNote(result))
                }
            }
        }
    }

    private func group(_ title: String, symbol: String, _ patterns: [NutritionPatterns.Pattern]) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Label(title, systemImage: symbol)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(patterns) { pattern in
                Button {
                    app.sheet = .patterns(pattern.id)
                } label: {
                    PatternRow(pattern: pattern)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows the numbers behind it")
            }
        }
    }
}

/// A pattern: its symbol, title and finding, and a chevron to its detail.
struct PatternRow: View {
    let pattern: NutritionPatterns.Pattern
    var showsChevron = true

    var body: some View {
        HStack(alignment: .top, spacing: NinaSpace.m) {
            PatternBadge(pattern: pattern)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(pattern.title)
                    .font(NinaFont.row.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Text(pattern.finding)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(NinaFont.label)
                    .foregroundStyle(.tertiary)
                    .padding(.top, NinaSpace.xxs)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pattern.isPositive ? PatternsText.good : PatternsText.worthALook): \(pattern.title). \(pattern.finding)")
    }
}

/// The pattern's symbol on its tone's tint: green for good news, warm for worth a look.
struct PatternBadge: View {
    let pattern: NutritionPatterns.Pattern
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 30

    var body: some View {
        Image(systemName: pattern.kind.symbol)
            .font(NinaFont.label)
            .foregroundStyle(pattern.tone.ink)
            .frame(width: side, height: side)
            .ninaTinted(pattern.tone.fill, in: RoundedRectangle(cornerRadius: NinaRadius.tile, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension NutritionPatterns.Pattern {
    var tone: NinaTone { isPositive ? .onTrack : .outside }

    /// "Strong", "Clear", "Mild" – how well the numbers back it.
    var strengthTitle: String {
        if strength >= 0.7 { return "Strong" }
        if strength >= 0.4 { return "Clear" }
        return "Mild"
    }
}

extension NutritionPatterns.Kind {
    var symbol: String {
        switch self {
        case .weekendEnergy: "calendar"
        case .lateEating: "moon.fill"
        case .skippedBreakfast: "sunrise.fill"
        case .proteinSpread: "fork.knife"
        case .loggingStreak: "checklist"
        case .loggingGaps: "calendar.badge.clock"
        case .fiberDays: "leaf.fill"
        case .vegetableDays: "carrot.fill"
        case .waterTraining: "drop.fill"
        case .alcoholNextDay: "wineglass.fill"
        case .plannedMeals: "list.bullet.clipboard"
        case .dayTypeAdherence: "flag.fill"
        case .proteinStreak: "flame.fill"
        case .calorieStreak: "target"
        }
    }
}

/// "Explain with Nina": opens Ask Nina in a new chat with the question ready and the patterns as
/// context (`note`, unseen in the chat). The person sends it; nothing goes out on its own. The
/// assistant can read more with get_patterns.
struct PatternsExplainButton: View {
    let question: String
    let note: String

    @Environment(AppModel.self) private var app

    var body: some View {
        Button {
            app.askNina(question, newChat: true, note: note)
        } label: {
            Label(PatternsText.explain, systemImage: "sparkles")
        }
        .ninaLink()
        .accessibilityHint("Opens Ask Nina with a question about your patterns, ready to send")
    }
}

enum PatternsText {
    static let good = "Good"
    static let worthALook = "Worth a look"
    static let explain = "Explain with Nina"

    static let info = "What repeats in your last 8 weeks: weekends, late evenings, breakfast, protein over the day, "
        + "logging, fiber and vegetables, water on training days, the day after drinking, planned meals and day types. "
        + "Each needs enough days and a clear difference, so a pattern only shows when the numbers back it."

    static func empty(_ result: NutritionPatterns.Result) -> String {
        if result.isThin {
            let days = result.countedDays
            return "Patterns show up after \(NutritionPatterns.minimumDays) logged days – "
                + (days == 1 ? "1 so far." : "\(days) so far.")
        }
        return "Nothing stands out in the last 8 weeks – a steady diary looks like this."
    }
}
