import SwiftUI
import Charts
import BinisoftKit
import NinaCore

// The big cards of Nutrition (InsightsView.swift): the calories with the ±10 % goal band, bars
// coloured by how each day went and a callout while you scrub; consistency as a calendar (seven
// columns, one row per week) next to the streaks; the macros as stacked bars per week.

/// How a day reads in the calories chart and the consistency calendar: the verdict's colour and,
/// with Differentiate Without Colour, a glyph.
enum InsightsVerdictStyle {
    static func tone(_ verdict: String) -> NinaTone {
        switch verdict {
        case InsightVerdict.onTrack: .onTrack
        case InsightVerdict.over: .outside
        case InsightVerdict.under: .under
        default: .neutral
        }
    }

    static func color(_ point: InsightData.DayPoint) -> Color {
        guard point.logged else { return Color.secondary.opacity(0.16) }
        if point.isToday { return NinaChart.todayBar }
        return NinaChart.verdictColor(tone(point.verdict))
    }

    /// ✓ on track, + over, − under (Differentiate Without Colour).
    static func glyph(_ point: InsightData.DayPoint) -> String? {
        guard point.logged, !point.isToday else { return nil }
        switch point.verdict {
        case InsightVerdict.onTrack: return "checkmark"
        case InsightVerdict.over: return "plus"
        case InsightVerdict.under: return "minus"
        default: return nil
        }
    }

    /// "1 day", "12 days".
    static func days(_ count: Int) -> String {
        count == 1 ? "1 day" : "\(count) days"
    }
}

// MARK: - Calories

/// Calories, led by the period's story (round 7): "avg 2,357 kcal" big, "97 % of your goal" under
/// it, then the chart with the average as a line, the last day pointed out, a one-line legend and
/// the balance.
struct InsightsCaloriesCard: View {
    let data: InsightData

    private var focus: CaloriesFocus {
        CaloriesFocus(average: data.stats.average.energy, target: data.stats.averageTarget, loggedDays: data.stats.loggedDays)
    }

    var body: some View {
        NinaCard("Calories", symbol: "flame.fill",
                 info: NinaInfo("Calories", "Each bar is a day, coloured by how it went: on track within 10 % of that day's goal, over or under. The band is the goal ±10 %, the line your average over the finished days.")) {
            headline
            InsightsCaloriesChart(points: data.points, range: data.range, average: focus.showsLine ? focus.average : nil,
                                  focusSummary: headlineText)
            legend
            Text(balanceText)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "avg 2,357 kcal" and, with a goal, "97 % of your goal" with how that reads.
    @ViewBuilder
    private var headline: some View {
        if let average = focus.average {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
                    averageText(average)
                    Spacer(minLength: 0)
                    goalLine
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    averageText(average)
                    goalLine
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(headlineText)
        }
    }

    private func averageText(_ average: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
            Text("avg")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            MetricText(value: Fmt.energy(average, showUnit: false), unit: "kcal", font: NinaFont.metricL, numericValue: average)
        }
    }

    @ViewBuilder
    private var goalLine: some View {
        if let percent = focus.goalPercent, let lean = focus.lean {
            HStack(spacing: NinaSpace.s) {
                Text("\(percent) % of your goal")
                    .font(NinaFont.label)
                    .foregroundStyle(.secondary)
                StatusPill(tone: InsightsCaloriesCard.tone(lean), text: InsightsCaloriesCard.leanTitle(lean))
            }
        }
    }

    /// "Average 2,357 kcal a day, 97 % of your goal, on track."
    private var headlineText: String {
        guard let average = focus.average else { return "" }
        var text = "Average \(Fmt.energy(average)) a day"
        if let percent = focus.goalPercent, let lean = focus.lean {
            text += ", \(percent) % of your goal, \(InsightsCaloriesCard.leanTitle(lean).lowercased())"
        }
        return text + "."
    }

    static func tone(_ lean: CaloriesFocus.Lean) -> NinaTone {
        switch lean {
        case .onGoal: .onTrack
        case .over: .outside
        case .under: .under
        }
    }

    static func leanTitle(_ lean: CaloriesFocus.Lean) -> String {
        switch lean {
        case .onGoal: "On track"
        case .over: "Over"
        case .under: "Under"
        }
    }

    /// One line: what the bars' colours mean (the band and the average are labelled on the chart).
    private var legend: some View {
        NinaFlow(spacing: NinaSpace.m, lineSpacing: NinaSpace.xs) {
            // On-track bars rest softer (`InsightsCaloriesChart.barColor`): the swatch too.
            NinaChartLegendItem("On track", color: NinaChart.verdictColor(.onTrack).opacity(NinaChart.restingOpacity), mark: .band)
            NinaChartLegendItem("Over", color: NinaChart.verdictColor(.outside), mark: .band)
            NinaChartLegendItem("Under", color: NinaChart.verdictColor(.under), mark: .band)
            if data.showsToday {
                NinaChartLegendItem("Today", color: NinaChart.todayBar, mark: .band)
            }
        }
        .accessibilityHidden(true)
    }

    private var balanceText: String {
        let note = data.showsToday ? " Today counts once it's over." : ""
        guard data.stats.loggedDays > 0 else { return "Today counts once it's over." }
        let balance = data.stats.averageBalance
        let text = balance >= 0
            ? "On average \(Fmt.energy(balance)) above your goal per logged day."
            : "On average \(Fmt.energy(-balance)) below your goal per logged day."
        return text + note
    }
}

/// The days' calories: bars by verdict up to a month, a line beyond; the goal ±10 % as a soft band
/// (it steps with each day's own goal, "goal" on the axis next to it) – with dashed edges only
/// behind the line, where nothing covers the band. Round 7: the average as a line ("avg 2,357",
/// from 3 finished days), on-track bars softer so over and under stand out, and one day in focus
/// at full colour with its callout – the last logged day until you scrub to another. The callout
/// sits in its own row above the plot (it is always shown now, so over the plot it would cover the
/// tallest bars); the plot keeps its 200 pt.
struct InsightsCaloriesChart: View {
    let points: [InsightData.DayPoint]
    let range: InsightRange
    /// The average line's value (nil = no line).
    let average: Double?
    /// The headline, spoken first by VoiceOver.
    let focusSummary: String
    @State private var selection: Date?
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    init(points: [InsightData.DayPoint], range: InsightRange, average: Double? = nil, focusSummary: String = "") {
        self.points = points
        self.range = range
        self.average = average
        self.focusSummary = focusSummary
    }

    private var isBars: Bool { range.rawValue <= 30 }
    private var logged: [InsightData.DayPoint] { points.filter(\.logged) }
    private var goals: [InsightData.DayPoint] { points.filter { $0.target > 0 } }
    /// The last day's goal: where the axis says "goal".
    private var lastGoal: Double? { goals.last?.target }
    private var axisTop: Double {
        CaloriesFocus.axisTop(energies: logged.map(\.energy), targets: goals.map(\.target))
    }
    /// The numbers near the goal make way for its "goal" label – more of them at large text, where
    /// the labels grow and the plot doesn't (`CaloriesFocus.labelClearance`).
    private var axisValues: [Double] {
        let plotHeight = max(Self.chartHeight - axisLabelHeight - NinaSpace.s, 80)
        let clearance = CaloriesFocus.labelClearance(labelHeight: Double(axisLabelHeight), plotHeight: Double(plotHeight))
        return CaloriesFocus.axisTicks(top: axisTop, goal: lastGoal, clearance: clearance)
    }
    private var goalAxisValues: [Double] {
        guard let lastGoal else { return [] }
        return [lastGoal]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            callout
            chart
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories per day")
        .accessibilityValue(summary)
    }

    private var chart: some View {
        // Drawn in this order: the band, the bars or line, the average over them (its "avg" label
        // was painted under the bars), the selection on top.
        Chart {
            bandMarks
            valueMarks
            averageMarks
            selectionMarks
        }
        .chartYScale(domain: 0...max(axisTop, 100))
        .chartYAxis { yAxis }
        .chartXAxis { xAxis }
        .chartXSelection(value: $selection)
        .sensoryFeedback(NinaHaptic.selection, trigger: selectedDay)
        .frame(height: Self.chartHeight)
    }

    /// The chart's height with its x axis (the plot keeps its 200 pt).
    private static let chartHeight: CGFloat = 200

    // MARK: Axes

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    /// An axis label's height (`NinaFont.micro`, caption2), growing with the text: its point size
    /// (11), the glyphs' height – not the 14 pt line box, which at the accessibility sizes took
    /// away 3,000 as well as the number that really touched "goal".
    @ScaledMetric(relativeTo: .caption2) private var axisLabelHeight: CGFloat = 11

    /// Round numbers on the trailing side; "goal" beside the band (numbers too close to it make way).
    @AxisContentBuilder
    private var yAxis: some AxisContent {
        AxisMarks(position: .trailing, values: axisValues) { _ in
            AxisGridLine(stroke: NinaChart.grid)
                .foregroundStyle(NinaChart.gridColor(colorScheme))
            AxisValueLabel()
                .font(NinaFont.micro)
        }
        // No goal: no values, nothing drawn.
        AxisMarks(position: .trailing, values: goalAxisValues) { _ in
            AxisValueLabel {
                Text("goal")
                    .font(NinaFont.micro)
                    .foregroundStyle(NinaColor.accentInk)
            }
        }
    }

    @AxisContentBuilder
    private var xAxis: some AxisContent {
        AxisMarks(values: .automatic(desiredCount: typeSize.isAccessibilitySize ? 3 : (range == .week ? 7 : 5))) { _ in
            AxisValueLabel(collisionResolution: .greedy)
                .font(NinaFont.micro)
        }
    }

    // MARK: Marks

    @ChartContentBuilder
    private var bandMarks: some ChartContent {
        ForEach(goals) { (point: InsightData.DayPoint) in
            AreaMark(x: .value("Day", point.date, unit: .day),
                     yStart: .value("Goal from", point.target * 0.9), yEnd: .value("Goal to", point.target * 1.1))
                .interpolationMethod(.stepCenter)
                .foregroundStyle(NinaChart.corridorFill)
        }
        if !isBars {
            ForEach(goals) { (point: InsightData.DayPoint) in
                LineMark(x: .value("Day", point.date, unit: .day), y: .value("Goal low", point.target * 0.9),
                         series: .value("Line", "Goal low"))
                    .interpolationMethod(.stepCenter)
                    .lineStyle(NinaChart.corridorEdge)
                    .foregroundStyle(NinaChart.corridorEdgeColor)
            }
            ForEach(goals) { (point: InsightData.DayPoint) in
                LineMark(x: .value("Day", point.date, unit: .day), y: .value("Goal high", point.target * 1.1),
                         series: .value("Line", "Goal high"))
                    .interpolationMethod(.stepCenter)
                    .lineStyle(NinaChart.corridorEdge)
                    .foregroundStyle(NinaChart.corridorEdgeColor)
            }
        }
    }

    /// The average across the chart, "avg 2,357" at its start – above the line at or over the
    /// goal, under it below, away from the band's middle.
    @ChartContentBuilder
    private var averageMarks: some ChartContent {
        if let average {
            RuleMark(y: .value("Average", average))
                .lineStyle(NinaChart.averageLine)
                .foregroundStyle(NinaChart.averageColor)
                .annotation(position: averageLabelPosition(average), alignment: .leading, spacing: 2) {
                    averageLabel(average)
                }
        }
    }

    /// Above the line at or over the goal, under it below.
    private func averageLabelPosition(_ average: Double) -> AnnotationPosition {
        CaloriesFocus.averageLabelAbove(average: average, goal: lastGoal) ? AnnotationPosition.top : AnnotationPosition.bottom
    }

    private func averageLabel(_ average: Double) -> some View {
        Text("avg \(Fmt.energy(average, showUnit: false))")
            .font(NinaFont.micro.monospacedDigit())
            .foregroundStyle(Color.primary)
            .padding(.horizontal, NinaSpace.xs)
            .padding(.vertical, 1)
            .background(NinaColor.card, in: .capsule)
            // Inside the plot it covers bars as it grows (a third of a month's at large text); the
            // headline above says the average in big type.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ChartContentBuilder
    private var valueMarks: some ChartContent {
        if isBars {
            ForEach(logged) { (point: InsightData.DayPoint) in
                if differentiate, let glyph = InsightsVerdictStyle.glyph(point) {
                    BarMark(x: .value("Day", point.date, unit: .day), y: .value("Energy", point.energy))
                        .foregroundStyle(barColor(point))
                        .cornerRadius(NinaChart.barCornerRadius)
                        .annotation(position: .top) {
                            Image(systemName: glyph)
                                .font(.system(size: 7, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                } else {
                    BarMark(x: .value("Day", point.date, unit: .day), y: .value("Energy", point.energy))
                        .foregroundStyle(barColor(point))
                        .cornerRadius(NinaChart.barCornerRadius)
                }
            }
        } else {
            ForEach(logged) { (point: InsightData.DayPoint) in
                LineMark(x: .value("Day", point.date, unit: .day), y: .value("Energy", point.energy),
                         series: .value("Line", "Energy"))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(NinaColor.accent)
            }
            if let point = focusPoint, point.logged {
                PointMark(x: .value("Day", point.date, unit: .day), y: .value("Energy", point.energy))
                    .symbolSize(NinaChart.focusPointSize)
                    .foregroundStyle(InsightsVerdictStyle.color(point))
            }
        }
    }

    /// The day in focus at full colour; other on-track days softer, so over and under stand out.
    /// Today keeps its own light fill, in focus too, as its legend swatch shows it: a step stronger
    /// it was the on-track bars' colour.
    private func barColor(_ point: InsightData.DayPoint) -> Color {
        let isFocus = point.day == focusPoint?.day
        if point.isToday { return NinaChart.todayBar }
        if point.verdict == InsightVerdict.onTrack, !isFocus {
            return NinaChart.verdictColor(.onTrack).opacity(NinaChart.restingOpacity)
        }
        return InsightsVerdictStyle.color(point)
    }

    @ChartContentBuilder
    private var selectionMarks: some ChartContent {
        if let selection {
            RuleMark(x: .value("Selected", selection))
                .lineStyle(StrokeStyle(lineWidth: 1))
                .foregroundStyle(Color.secondary.opacity(0.5))
        }
    }

    // MARK: Focus

    private var selectedDay: DayKey? {
        selection.map { DayKey(date: $0) }
    }

    /// The scrubbed day, else the last logged one.
    private var focusPoint: InsightData.DayPoint? {
        if let day = selectedDay, let point = points.first(where: { $0.day == day }) { return point }
        guard let index = CaloriesFocus.defaultIndex(logged: points.map(\.logged)) else { return nil }
        return points[index]
    }

    @ViewBuilder
    private var callout: some View {
        if let point = focusPoint {
            NinaChartCallout(title: calloutTitle(point), value: point.logged ? Fmt.energy(point.energy, showUnit: false) : "–",
                             unit: point.logged ? "kcal" : nil)
                .allowsHitTesting(false)
        }
    }

    /// "8 Jan · goal 2,400 · over".
    private func calloutTitle(_ point: InsightData.DayPoint) -> String {
        var parts = [Fmt.shortDay(point.day)]
        if point.target > 0 { parts.append("goal " + Fmt.energy(point.target, showUnit: false)) }
        parts.append(point.verdict.lowercased())
        return parts.joined(separator: " · ")
    }

    /// "Average 2,357 kcal a day, 97 % of your goal, on track. 21 days logged: 15 on track, 3 over,
    /// 3 under. 8 Jan: 2,510 kcal, over."
    private var summary: String {
        func count(_ verdict: String) -> Int { points.filter { $0.verdict == verdict }.count }
        let parts = ["\(count(InsightVerdict.onTrack)) on track", "\(count(InsightVerdict.over)) over",
                     "\(count(InsightVerdict.under)) under"]
        var sentences: [String] = []
        if !focusSummary.isEmpty { sentences.append(focusSummary) }
        sentences.append("\(InsightsVerdictStyle.days(logged.count)) logged: " + parts.joined(separator: ", ") + ".")
        if let point = focusPoint, point.logged {
            sentences.append("\(Fmt.shortDay(point.day)): \(Fmt.energy(point.energy)), \(point.verdict.lowercased()).")
        }
        return sentences.joined(separator: " ")
    }
}

// MARK: - Consistency

/// The logged days as a calendar (on track / over / under / not logged) next to the streaks.
struct InsightsConsistencyCard: View {
    let data: InsightData

    /// The Year page shows the latest weeks only.
    private static let yearWeeks = 16

    var body: some View {
        NinaCard("Consistency", symbol: "calendar", value: "\(data.loggedDays) of \(InsightsVerdictStyle.days(data.points.count))",
                 info: BodyPageInfo.consistency.ninaInfo) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: NinaSpace.xxl) {
                    grid
                    VStack(alignment: .leading, spacing: NinaSpace.m) {
                        stats
                    }
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: NinaSpace.l) {
                    grid
                    NinaFlow(spacing: NinaSpace.xxl, lineSpacing: NinaSpace.m, alignment: .top) {
                        stats
                    }
                }
            }
            legend
            if data.range == .year {
                Text("The latest \(InsightsConsistencyCard.yearWeeks) weeks.")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var grid: some View {
        InsightsConsistencyGrid(weeks: weeks, points: pointsByDay)
    }

    @ViewBuilder
    private var stats: some View {
        StatTile(title: "Streak", value: InsightsVerdictStyle.days(data.streak.current), tint: NinaColor.accent)
        StatTile(title: "Best streak", value: InsightsVerdictStyle.days(data.streak.best))
        StatTile(title: "On track", value: Fmt.percent(data.stats.onTrackShare), detail: "within ±10 % of the goal")
    }

    private var weeks: [[DayKey?]] {
        guard let first = data.points.first?.day, let last = data.points.last?.day else { return [] }
        let all = ConsistencyGrid.weeks(from: first, through: last)
        return data.range == .year ? ConsistencyGrid.latest(all, count: InsightsConsistencyCard.yearWeeks) : all
    }

    private var pointsByDay: [DayKey: InsightData.DayPoint] {
        var byDay: [DayKey: InsightData.DayPoint] = [:]
        for point in data.points { byDay[point.day] = point }
        return byDay
    }

    private var legend: some View {
        NinaFlow(spacing: NinaSpace.m, lineSpacing: NinaSpace.xs) {
            NinaChartLegendItem("On track", color: NinaChart.verdictColor(.onTrack), mark: .band)
            NinaChartLegendItem("Over", color: NinaChart.verdictColor(.outside), mark: .band)
            NinaChartLegendItem("Under", color: NinaChart.verdictColor(.under), mark: .band)
            NinaChartLegendItem("Not logged", color: Color.secondary.opacity(0.16), mark: .band)
        }
        .accessibilityHidden(true)
    }
}

/// Seven columns (Monday first) under their weekday letters, one row per week, a rounded square
/// per day. VoiceOver reads it as one summary.
struct InsightsConsistencyGrid: View {
    let weeks: [[DayKey?]]
    let points: [DayKey: InsightData.DayPoint]
    @ScaledMetric(relativeTo: .caption) private var side: CGFloat = 14
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    /// A Monday (made up) for the weekday letters.
    private static let monday = DayKey(year: 2030, month: 1, day: 7)

    var body: some View {
        Grid(horizontalSpacing: NinaSpace.xs, verticalSpacing: NinaSpace.xs) {
            GridRow {
                ForEach(0..<7, id: \.self) { (column: Int) in
                    Text(Fmt.weekdayLetter(InsightsConsistencyGrid.monday.adding(days: column)))
                        .font(NinaFont.micro)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(weeks.indices, id: \.self) { (row: Int) in
                GridRow {
                    ForEach(0..<7, id: \.self) { (column: Int) in
                        cell(weeks[row][column])
                    }
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Logged days")
        .accessibilityValue(summary)
    }

    @ViewBuilder
    private func cell(_ day: DayKey?) -> some View {
        if let day, let point = points[day] {
            RoundedRectangle(cornerRadius: side * 0.25, style: .continuous)
                .fill(InsightsVerdictStyle.color(point))
                .frame(width: side, height: side)
                .overlay {
                    if differentiate, let glyph = InsightsVerdictStyle.glyph(point) {
                        // Cut out in the card's colour: white on the deep light fills, near black on
                        // the bright dark ones (white on the dark accent would be 2.35 : 1).
                        Image(systemName: glyph)
                            .font(.system(size: side * 0.55, weight: .bold))
                            .foregroundStyle(NinaColor.card)
                    }
                }
                .help("\(Fmt.shortDay(point.day)): \(point.logged ? Fmt.energy(point.energy) : "not logged")")
        } else {
            Color.clear
                .frame(width: side, height: side)
        }
    }

    /// "21 of 30 days logged: 15 on track, 3 over, 3 under."
    private var summary: String {
        let shown = weeks.flatMap { $0 }.compactMap { $0 }.compactMap { points[$0] }
        func count(_ verdict: String) -> Int { shown.filter { $0.verdict == verdict }.count }
        var parts = ["\(count(InsightVerdict.onTrack)) on track", "\(count(InsightVerdict.over)) over",
                     "\(count(InsightVerdict.under)) under"]
        if count(InsightVerdict.today) > 0 { parts.append("today not over yet") }
        let logged = shown.filter(\.logged).count
        return "\(logged) of \(InsightsVerdictStyle.days(shown.count)) logged: " + parts.joined(separator: ", ")
    }
}

// MARK: - Macros

/// "Macros · 25 / 45 / 30 %": the macros per week as stacked bars (kcal from protein, carbs, fat),
/// the averages against the targets, the target split and the protein meals.
struct InsightsMacrosCard: View {
    let data: InsightData

    var body: some View {
        NinaCard("Macros", symbol: "chart.bar.fill", value: "\(data.stats.macroShares.percentText) %") {
            if data.macroBuckets.count >= 1 {
                InsightsMacroChart(buckets: data.macroBuckets, weekly: data.range != .week)
                    .frame(height: 150)
                legend
            }
            VStack(spacing: NinaSpace.m) {
                ForEach(Nutrient.macros, id: \.self) { (nutrient: Nutrient) in
                    NutrientBar(nutrient: nutrient, value: data.stats.average.value(nutrient),
                                target: data.targets.target(for: nutrient) ?? 0)
                }
            }
            Text("Your target split is \(data.targets.split.percentText) % (protein / carbs / fat). Averages are per logged day, each day against its own targets.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let protein = data.proteinMeals {
                Divider()
                ProgressProteinMealsRow(protein: protein)
            }
        }
    }

    private var legend: some View {
        NinaFlow(spacing: NinaSpace.m, lineSpacing: NinaSpace.xs) {
            NinaChartLegendItem("Protein", color: NutrientStyle.color(.protein), mark: .band)
            NinaChartLegendItem("Carbs", color: NutrientStyle.color(.carbs), mark: .band)
            NinaChartLegendItem("Fat", color: NutrientStyle.color(.fat), mark: .band)
        }
        .accessibilityHidden(true)
    }
}

/// One bar per week (per day on the Week page), stacked protein / carbs / fat in kcal.
struct InsightsMacroChart: View {
    let buckets: [Insights.MacroBucket]
    let weekly: Bool

    var body: some View {
        Chart {
            ForEach(buckets) { (bucket: Insights.MacroBucket) in
                BarMark(x: .value("Period", bucket.start.date(), unit: unit), y: .value("kcal", bucket.proteinKcal))
                    .foregroundStyle(by: .value("Macro", "Protein"))
                BarMark(x: .value("Period", bucket.start.date(), unit: unit), y: .value("kcal", bucket.carbsKcal))
                    .foregroundStyle(by: .value("Macro", "Carbs"))
                BarMark(x: .value("Period", bucket.start.date(), unit: unit), y: .value("kcal", bucket.fatKcal))
                    .foregroundStyle(by: .value("Macro", "Fat"))
            }
        }
        .chartForegroundStyleScale(domain: ["Protein", "Carbs", "Fat"],
                                   range: [NutrientStyle.color(.protein), NutrientStyle.color(.carbs), NutrientStyle.color(.fat)])
        .chartLegend(.hidden)
        .ninaChartAxes(yValues: 3, xValues: weekly ? 5 : 7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(weekly ? "Macros per week" : "Macros per day")
        .accessibilityValue(summary)
    }

    private var unit: Calendar.Component { weekly ? .weekOfYear : .day }

    /// The latest bucket in grams: "Week of 7 Jan: protein 120 g, carbs 220 g, fat 70 g".
    private var summary: String {
        guard let last = buckets.last else { return "" }
        let name = weekly ? "Week of " + Fmt.shortDay(last.start) : Fmt.shortDay(last.start)
        return "\(name): protein \(Fmt.grams(last.protein)), carbs \(Fmt.grams(last.carbs)), fat \(Fmt.grams(last.fat))"
    }
}
