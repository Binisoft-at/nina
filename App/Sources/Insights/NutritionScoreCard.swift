import SwiftUI
import BinisoftKit
import NinaCore

/// Insights' "Nutrition score" card on the Nutrition page (round 10): this week's mean (last week's
/// while this one has fewer than 4 scored days) with its band, the last 8 weeks as bars – a week
/// without a score has no bar, never 0 – and the newest day (today's score so far, else
/// yesterday's) as a row that opens the score's sheet. Hidden with Settings → Show nutrition score
/// off. NinaCore `NutritionScoreTrend`.
struct NutritionScoreCard: View {
    @Environment(AppModel.self) private var app
    @State private var trend: NutritionScoreTrend?

    /// `-DemoScreen score-week` scrolls here (InsightsView).
    static let cardID = "nutrition-score-card"

    var body: some View {
        NinaCard(NutritionScoreCopy.scoreName, symbol: "gauge.with.needle",
                 info: NinaInfo(NutritionScoreCopy.scoreName, NutritionScoreCopy.about)) {
            if let trend {
                content(trend)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 160)
            }
        }
        .task(id: NutritionScoreData.key(app, day: app.today)) {
            let today = app.today
            let first = NutritionScoreTrend.firstDay(today: today, calendar: app.store.calendar)
            let scores = await NutritionScoreData.scores(app, from: first, through: today)
            guard !Task.isCancelled else { return }
            trend = NutritionScoreTrend(scores: scores, today: today, calendar: app.store.calendar)
        }
    }

    @ViewBuilder
    private func content(_ trend: NutritionScoreTrend) -> some View {
        if trend.isEmpty {
            Text(NutritionScoreCopy.trendEmpty)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(trend.title)
                    .font(NinaFont.label)
                    .foregroundStyle(.secondary)
                if let shown = trend.shown, let value = NutritionScoreCopy.weekValue(shown.week) {
                    Text(value)
                        .font(NinaFont.metricL)
                }
                Text(trend.detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            NutritionScoreWeekBars(weeks: trend.weeks, spoken: trend.spoken)
            Divider()
            Button {
                app.sheet = .nutritionScore(day: trend.latestDay)
            } label: {
                // The card is titled "Nutrition score": the row says "92 so far" under "Today".
                NutritionScoreRowView(row: NutritionScoreDisplay.row(trend.latest, named: false),
                                      dayTitle: Fmt.dayTitle(trend.latestDay, today: app.today))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows every part of the score")
        }
    }
}

/// The 8 weeks as bars of 100, oldest first: this week lighter while it runs, a week without a
/// score only its track; its number over each bar, every other week's date under it (in the
/// device's date format, like the Calories chart above). The labels never shrink: a shrunk one
/// is shorter, which pushed its column – bar and number – down (`.bottom`); a date wider than
/// its column runs into the unlabelled neighbours instead (`minWidth: 0`: with `maxWidth` alone a
/// fixed-size date made its column – and its bar – wider than the others).
struct NutritionScoreWeekBars: View {
    let weeks: [NutritionScoreTrend.Week]
    let spoken: String

    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 88

    var body: some View {
        HStack(alignment: .bottom, spacing: NinaSpace.s) {
            ForEach(Array(weeks.enumerated()), id: \.element.id) { index, week in
                column(week, labelled: (weeks.count - 1 - index) % 2 == 0)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NutritionScoreCopy.chartLabel)
        .accessibilityValue(spoken)
    }

    private func column(_ week: NutritionScoreTrend.Week, labelled: Bool) -> some View {
        VStack(spacing: NinaSpace.xxs) {
            Text(week.week.rounded.map(String.init) ?? " ")
                .font(NinaFont.micro.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                // `minWidth: 0`: the column keeps its even share however wide the text is.
                .frame(minWidth: 0, maxWidth: .infinity)
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: NinaChart.barCornerRadius)
                        .fill(NinaColor.ringTrack)
                    if let value = week.week.rounded {
                        RoundedRectangle(cornerRadius: NinaChart.barCornerRadius)
                            .fill(week.isCurrent ? NinaChart.todayBar : NinaColor.accent)
                            .frame(height: max(3, proxy.size.height * CGFloat(value) / 100))
                    }
                }
            }
            .frame(height: height)
            Text(labelled ? Fmt.shortDay(week.monday) : " ")
                .font(NinaFont.micro)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                // `minWidth: 0`: the column keeps its even share however wide the text is.
                .frame(minWidth: 0, maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
    }
}
