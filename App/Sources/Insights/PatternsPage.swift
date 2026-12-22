import SwiftUI
import BinisoftKit
import NinaCore

/// The patterns as a sheet (`AppSheet.patterns`): "Good" and "Worth a look", each opening its
/// detail (`PatternDetailView`) – opened straight on one when the card's row (or the Your day
/// card's "New pattern") was tapped. What it shows counts as told (`PatternNewsMemory`).
struct PatternsPage: View {
    /// The pattern to open first; nil starts on the list.
    let focus: String?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var insights: NutritionInsights?
    @State private var path: [String] = []
    @State private var openedFocus = false

    var body: some View {
        NavigationStack(path: $path) {
            list
                .navigationTitle("Patterns")
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            #if os(macOS)
                            .keyboardShortcut(.cancelAction)
                            #endif
                            .ninaConfirmTint()
                    }
                }
                .navigationDestination(for: String.self) { id in
                    if let pattern = insights?.pattern(id) {
                        PatternDetailView(pattern: pattern)
                    } else {
                        ProgressView()
                    }
                }
        }
        .task(id: NutritionInsights.key(app)) {
            let loaded = await NutritionInsights.load(app: app)
            guard !Task.isCancelled else { return }
            insights = loaded
            // Seen here: none of them is news on the Your day card any more (YourDayPatternNews.swift).
            PatternNewsMemory.current(app).seen(loaded.patterns)
            if !openedFocus, let focus, loaded.pattern(focus) != nil {
                openedFocus = true
                path = [focus]
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        if let result = insights?.patterns {
            List {
                if result.isEmpty {
                    Section {
                        Text(PatternsText.empty(result))
                            .font(NinaFont.rowDetail)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .ninaRowSurface()
                }
                section(PatternsText.good, result.positive)
                section(PatternsText.worthALook, result.negative)
                if app.asksNina, !result.isEmpty {
                    Section {
                        PatternsExplainButton(question: AIAssistant.patternsQuestion, note: AIAssistant.patternsNote(result))
                    }
                    .ninaRowSurface()
                }
                Section {
                    Text(PatternsText.info)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .ninaRowSurface()
            }
            .ninaListSurface()
            #if os(iOS)
            .listStyle(.insetGrouped)
            #else
            .listStyle(.inset)
            #endif
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ninaListSurface()
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ patterns: [NutritionPatterns.Pattern]) -> some View {
        if !patterns.isEmpty {
            Section(title) {
                ForEach(patterns) { pattern in
                    NavigationLink(value: pattern.id) {
                        PatternRow(pattern: pattern, showsChevron: false)
                            .padding(.vertical, NinaSpace.xxs)
                    }
                }
            }
            .ninaRowSurface()
        }
    }
}

/// One pattern with its numbers: the finding, what to try (or keep doing), the figures as bars,
/// the days it rests on and how it was worked out.
struct PatternDetailView: View {
    let pattern: NutritionPatterns.Pattern
    @Environment(AppModel.self) private var app
    @State private var showsAllDays = false

    /// Days listed before "Show All".
    private static let dayLimit = 12

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: NinaSpace.m) {
                    HStack(alignment: .center, spacing: NinaSpace.m) {
                        PatternBadge(pattern: pattern)
                        StatusPill(tone: pattern.tone, text: pattern.isPositive ? PatternsText.good : PatternsText.worthALook,
                                   symbol: pattern.isPositive ? "hand.thumbsup.fill" : "eye")
                        Spacer(minLength: 0)
                    }
                    Text(pattern.finding)
                        .font(NinaFont.row)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, NinaSpace.xs)
            }
            .ninaRowSurface()
            Section(pattern.isPositive ? "Keep it up" : "Try this") {
                Text(pattern.suggestion)
                    .font(NinaFont.rowDetail)
                    .fixedSize(horizontal: false, vertical: true)
                if app.asksNina {
                    PatternsExplainButton(question: AIAssistant.patternQuestion(pattern), note: AIAssistant.patternNote(pattern))
                }
            }
            .ninaRowSurface()
            if !pattern.figures.isEmpty {
                Section("The numbers") {
                    ForEach(pattern.figures) { figure in
                        PatternFigureRow(figure: figure, tone: pattern.tone)
                    }
                }
                .ninaRowSurface()
            }
            if !pattern.evidenceDays.isEmpty {
                Section {
                    ForEach(shownDays, id: \.self) { day in
                        Text(day.date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            .font(NinaFont.rowDetail)
                            .monospacedDigit()
                    }
                    if pattern.evidenceDays.count > Self.dayLimit {
                        Button(showsAllDays ? "Show Fewer" : "Show All \(pattern.evidenceDays.count)") {
                            showsAllDays.toggle()
                        }
                        .ninaLink()
                    }
                } header: {
                    Text(pattern.evidenceDays.count == 1 ? "1 day" : "\(pattern.evidenceDays.count) days")
                }
                .ninaRowSurface()
            }
            Section {
                Text(pattern.method)
                    .font(NinaFont.note)
                    .fixedSize(horizontal: false, vertical: true)
                ValueRow(label: "How clear", value: pattern.strengthTitle)
            } header: {
                Text("How it's worked out")
            } footer: {
                Text("From your food log of the last 8 weeks – a pattern, not a diagnosis.")
            }
            .ninaRowSurface()
        }
        .ninaListSurface()
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .navigationTitle(pattern.title)
        .inlineNavigationTitle()
    }

    /// Newest first.
    private var shownDays: [DayKey] {
        let days = Array(pattern.evidenceDays.reversed())
        return showsAllDays ? days : Array(days.prefix(Self.dayLimit))
    }
}

/// A figure: its label and value, what it rests on, and its bar (a share, or against the largest
/// figure of the pattern – none for a lone count).
struct PatternFigureRow: View {
    let figure: NutritionPatterns.Figure
    let tone: NinaTone

    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 7

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    Text(figure.label).font(NinaFont.row)
                    Spacer(minLength: NinaSpace.s)
                    Text(figure.text).font(NinaFont.metricXS)
                }
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text(figure.label).font(NinaFont.row)
                    Text(figure.text).font(NinaFont.metricXS)
                }
            }
            if let bar = figure.bar {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(tone.fill.opacity(0.16))
                        if bar > 0 {
                            Capsule()
                                .fill(tone.fill)
                                .frame(width: max(height, proxy.size.width * bar))
                        }
                    }
                }
                .frame(height: height)
                .accessibilityHidden(true)
            }
            if !figure.detail.isEmpty {
                Text(figure.detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, NinaSpace.xxs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(figure.label): \(figure.text)" + (figure.detail.isEmpty ? "" : ", \(figure.detail)"))
    }
}
