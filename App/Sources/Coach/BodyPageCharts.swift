import SwiftUI
import Charts
import Observation
import BinisoftKit
import NinaCore

// The weight card (F4) and the body composition card (F7) of the body page, with their charts
// (round 6: the chart grammar of `NinaChart` – horizontal gridlines, a trailing y axis, the plan
// corridor as a band instead of a line, a callout while you scrub).

// MARK: - Weight

/// The 7-day average (the big number) with the change against last week and the rate, then the
/// chart: morning weigh-ins, the 7-day average, the phase corridor, the target and review lines,
/// tagged readings and paused spans. One ⓘ in the header explains the numbers and the chart.
struct BodyPageWeightCard: View {
    let weight: BodyPageWeight
    /// The newest weigh-in for the header ("Today 67.3 kg"); the 7-day average is the big number.
    var latest: String?
    @Environment(AppModel.self) private var app
    @AppStorage("nina.body.weightRange") private var range: BodyPageRange = .month
    @AppStorage("nina.body.tip.highCarb") private var tipSeen = false

    var body: some View {
        NinaCard("Weight", symbol: "scalemass.fill", tint: NinaColor.body, value: trailing, info: info) {
            if weight.hasWeighIns {
                BodyPageWeightStats(weight: weight)
                Picker("Range", selection: $range) {
                    ForEach(BodyPageRange.allCases) { range in
                        Text(range.title).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                chartSection
                notes
            } else {
                empty
            }
        }
    }

    @ViewBuilder
    private var chartSection: some View {
        if let chart = weight.chart(range) {
            if chart.isEmpty {
                NinaChartPlaceholder(weight.averagePrompt ?? "No weigh-ins in this range yet")
            } else {
                BodyPageWeightChartView(chart: chart, summary: weight.summaryText)
                    .frame(height: 220)
                    // Room for the labels over the plot ("Creatine started", "Phase end"): they
                    // sit above it and touched the range picker.
                    .padding(.top, NinaSpace.s)
                BodyPageWeightLegend(chart: chart)
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            Text("Weigh yourself in the morning, after the bathroom and before breakfast. Nina shows your 7-day average and how fast it moves – single days swing with water.")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Log Weight", systemImage: "plus") {
                app.sheet = .weight(nil)
            }
            .ninaCardAction()
            if let note = macHealthNote {
                Text(note)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The average, the rate and the chart in one ⓘ.
    private var info: NinaInfo {
        let hasCorridor = weight.chart(range)?.corridor.isEmpty == false
        return BodyPageInfo.combined([BodyPageInfo.average, weight.rateInfo, BodyPageInfo.chart(hasCorridor: hasCorridor)],
                                     title: "Weight").ninaInfo
    }

    /// Mac: a scale's weigh-ins reach Apple Health on the iPhone only (Health isn't on the Mac,
    /// and Health data never goes to iCloud), so the Mac says so while its typed weigh-ins don't
    /// make a 7-day average.
    private var macHealthNote: String? {
        #if os(macOS)
        weight.average == nil ? "Weigh-ins from Apple Health count on iPhone and iPad only." : nil
        #else
        nil
        #endif
    }

    /// The newest weigh-in when it is from today or yesterday (the average is the big number).
    private var trailing: String? {
        weight.hasWeighIns ? latest : nil
    }

    @ViewBuilder
    private var notes: some View {
        ForEach(noteLines, id: \.self) { line in
            Text(line)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if !tipSeen {
            BodyPageTip(text: "The morning after a high-carb day often reads 0.3–0.6 kg heavier; the 7-day average evens it out.") {
                tipSeen = true
            }
        }
    }

    private var noteLines: [String] {
        var lines: [String] = weight.eventNotes.map { $0 + "." }
        if let prompt = weight.averagePrompt { lines.append(prompt + ".") }
        if let note = weight.rateNote { lines.append(note) }
        if let crossCheck = weight.crossCheck {
            lines.append("Cross-check (2-week change of the average): " + BodyPageText.signed(crossCheck, decimals: 2) + " kg a week.")
        }
        if let noise = weight.noise {
            lines.append("Your normal day-to-day swing: ±\(Fmt.kilograms(noise)).")
        }
        if weight.usesHealth {
            lines.append("Includes weigh-ins from Apple Health, read on this device and never stored by Nina.")
        }
        if let note = macHealthNote { lines.append(note) }
        return lines
    }
}

/// A one-time tip: a lightbulb, the sentence and OK.
struct BodyPageTip: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            Image(systemName: "lightbulb")
                .foregroundStyle(NinaColor.accent)
                .accessibilityHidden(true)
            Text(text)
                .font(NinaFont.note)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: NinaSpace.xs)
            Button("OK", action: dismiss)
                .font(.footnote.weight(.semibold))
                .ninaLink()
                .accessibilityLabel("Got it")
        }
        .ninaInner()
    }
}

/// The 7-day average as the card's big number with this week's change as a pill under it, and
/// the rate beside it (under it when narrow).
struct BodyPageWeightStats: View {
    let weight: BodyPageWeight

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: NinaSpace.xxl) {
                average
                rate
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                average
                rate
            }
        }
    }

    private var average: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text(weight.average == nil && weight.estimate != nil ? "Estimate" : "7-day average")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            MetricText(value: averageText, unit: averageValue == nil ? nil : "kg", font: NinaFont.metricL,
                       numericValue: averageValue)
            if let change = weight.weeklyChange {
                StatusPill(tone: .neutral, text: weekText(change), symbol: weekSymbol(change.kilograms))
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var rate: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text("Rate")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            if let value = weight.rate {
                MetricText(value: BodyPageText.signed(value, decimals: 2), unit: "kg a week", font: NinaFont.metricM,
                           numericValue: value)
            } else {
                Text("Learning")
                    .font(NinaFont.metricM)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var averageValue: Double? {
        weight.average ?? weight.estimate
    }

    private var averageText: String {
        guard let value = averageValue else { return "–" }
        return value.formatted(.number.precision(.fractionLength(1)))
    }

    /// "+0.01 kg vs last week" (with "+0.4 %" when it reads more than 0.0 %).
    private func weekText(_ change: WeightSignal.Change) -> String {
        var text = BodyPageText.signed(change.kilograms, decimals: 2) + " kg vs last week"
        if abs(change.percent) >= 0.05 {
            text += " · " + BodyPageText.signed(change.percent, decimals: 1) + " %"
        }
        return text
    }

    private func weekSymbol(_ kilograms: Double) -> String {
        if kilograms > 0.005 { return "arrow.up.right" }
        if kilograms < -0.005 { return "arrow.down.right" }
        return "arrow.right"
    }
}

/// The weight chart of one range. Scrub (drag, or hover on the Mac) to read a day: a rule and a
/// callout with that day's 7-day average and morning weight (over six months, the week's).
///
/// The scrubbed day lives in its own observable object (`BodyPageChartSelection`) that only the
/// layer over the chart reads (the rule, the callout, the tick): scrubbing redraws that layer, not
/// the hundreds of marks underneath.
struct BodyPageWeightChartView: View {
    let chart: BodyPageWeightChart
    /// What VoiceOver reads for the chart.
    var summary: String = ""
    @State private var selection = BodyPageChartSelection()

    var body: some View {
        Chart {
            pauseMarks
            reviewMarks
            corridorMarks
            otherMarks
            morningMarks
            averageMarks
            lineMarks
        }
        .chartXScale(domain: chart.start...chart.end)
        .chartYScale(domain: chart.yDomain)
        .ninaChartAxes()
        .chartXSelection(value: $selection.date)
        .chartOverlay { proxy in
            BodyPageChartSelectionLayer(chart: chart, selection: selection, proxy: proxy)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weight chart")
        .accessibilityValue(accessibilitySummary)
    }

    /// Over six months the chart shows weekly values: VoiceOver says so.
    private var accessibilitySummary: String {
        guard chart.isThinned else { return summary }
        let note = "Beyond six months, the chart shows one value per week."
        return summary.isEmpty ? note : summary + " " + note
    }

    // MARK: Marks

    @ChartContentBuilder
    private var pauseMarks: some ChartContent {
        ForEach(chart.pauses) { span in
            RectangleMark(xStart: .value("Paused from", span.start), xEnd: .value("Paused until", span.end),
                          yStart: .value("Low", chart.yDomain.lowerBound), yEnd: .value("High", chart.yDomain.upperBound))
                .foregroundStyle(Color.secondary.opacity(0.1))
        }
    }

    @ChartContentBuilder
    private var reviewMarks: some ChartContent {
        if let review = chart.review {
            RectangleMark(xStart: .value("From", chart.start), xEnd: .value("To", chart.end),
                          yStart: .value("Review from", review.lowerBound), yEnd: .value("Review to", review.upperBound))
                .foregroundStyle(NinaColor.body.opacity(0.08))
            RuleMark(y: .value("Review", review.lowerBound))
                .lineStyle(NinaChart.corridorEdge)
                .foregroundStyle(NinaColor.body.opacity(0.7))
                .annotation(position: .bottom, alignment: .leading) {
                    Text("Review").font(NinaFont.micro).foregroundStyle(.secondary)
                }
        }
    }

    /// The plan corridor: a band with dashed edges.
    @ChartContentBuilder
    private var corridorMarks: some ChartContent {
        ForEach(chart.corridor) { band in
            AreaMark(x: .value("Day", band.date, unit: .day),
                     yStart: .value("Corridor from", band.low), yEnd: .value("Corridor to", band.high))
                .foregroundStyle(NinaChart.corridorFill)
        }
        ForEach(chart.corridor) { band in
            LineMark(x: .value("Day", band.date, unit: .day), y: .value("Corridor low", band.low),
                     series: .value("Line", "Corridor low"))
                .lineStyle(NinaChart.corridorEdge)
                .foregroundStyle(NinaChart.corridorEdgeColor)
        }
        ForEach(chart.corridor) { band in
            LineMark(x: .value("Day", band.date, unit: .day), y: .value("Corridor high", band.high),
                     series: .value("Line", "Corridor high"))
                .lineStyle(NinaChart.corridorEdge)
                .foregroundStyle(NinaChart.corridorEdgeColor)
        }
    }

    @ChartContentBuilder
    private var otherMarks: some ChartContent {
        ForEach(chart.others) { dot in
            PointMark(x: .value("Day", dot.date, unit: .day), y: .value("Later weigh-in", dot.kilograms))
                .foregroundStyle(Color.secondary.opacity(0.25))
                .symbolSize(12)
        }
    }

    @ChartContentBuilder
    private var morningMarks: some ChartContent {
        ForEach(chart.plainMornings) { dot in
            PointMark(x: .value("Day", dot.date, unit: .day), y: .value("Morning weight", dot.kilograms))
                .foregroundStyle(NinaChart.rawPoint)
                .symbolSize(NinaChart.pointSize)
        }
        ForEach(chart.taggedMornings) { dot in
            PointMark(x: .value("Day", dot.date, unit: .day), y: .value("Tagged weight", dot.kilograms))
                .foregroundStyle(NinaColor.outside)
                .symbol(.diamond)
                .symbolSize(36)
        }
    }

    @ChartContentBuilder
    private var averageMarks: some ChartContent {
        ForEach(chart.trend) { point in
            LineMark(x: .value("Day", point.date, unit: .day), y: .value("Trend", point.kilograms),
                     series: .value("Line", "Trend"))
                .interpolationMethod(.monotone)
                .foregroundStyle(Color.secondary.opacity(0.7))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
        }
        ForEach(chart.averages) { point in
            LineMark(x: .value("Day", point.date, unit: .day), y: .value("7-day average", point.kilograms),
                     series: .value("Line", "7-day average"))
                .interpolationMethod(.monotone)
                .foregroundStyle(NinaColor.accent)
                .lineStyle(NinaChart.line)
        }
    }

    @ChartContentBuilder
    private var lineMarks: some ChartContent {
        if let target = chart.target {
            RuleMark(y: .value("Target", target))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .foregroundStyle(Color.secondary)
                .annotation(position: .top, alignment: .leading) {
                    Text("Target \(Fmt.kilograms(target))").font(NinaFont.micro).foregroundStyle(.secondary)
                }
        }
        if let end = chart.phaseEnd {
            RuleMark(x: .value("Phase end", end))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .foregroundStyle(Color.secondary)
                .annotation(position: .top, alignment: .trailing) {
                    Text("Phase end").font(NinaFont.micro).foregroundStyle(.secondary)
                }
        }
        ForEach(chart.events) { event in
            RuleMark(x: .value("Started", event.date))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                .foregroundStyle(BodyPageStyle.event)
                .annotation(position: .top, alignment: .leading) {
                    Text(event.title).font(NinaFont.micro).foregroundStyle(.secondary)
                }
        }
    }
}

/// The day being scrubbed on a weight chart (nil while nobody scrubs). Observed only by the layer
/// over the chart (`BodyPageChartSelectionLayer`).
@Observable
final class BodyPageChartSelection {
    var date: Date?

    /// The scrubbed day.
    var day: DayKey? { date.map { DayKey(date: $0) } }
}

/// The scrubbed day over the chart: a thin rule, the callout and a tick per new day. Passes every
/// touch through to the chart underneath.
private struct BodyPageChartSelectionLayer: View {
    let chart: BodyPageWeightChart
    let selection: BodyPageChartSelection
    let proxy: ChartProxy

    var body: some View {
        // Read here, in the body, so every scrub step redraws this layer (not only once the
        // geometry closure runs).
        let selected = selection.date
        GeometryReader { geometry in
            if let date = selected, let plotFrame = proxy.plotFrame, let x = proxy.position(forX: date) {
                let frame = geometry[plotFrame]
                Rectangle()
                    .fill(Color.secondary.opacity(0.5))
                    .frame(width: 1, height: frame.height)
                    .position(x: frame.minX + x, y: frame.midY)
            }
        }
        .overlay(alignment: .topLeading) {
            if let day = selection.day, let reading = BodyPageChartReading(chart: chart, day: day) {
                NinaChartCallout(title: reading.title, value: reading.value, unit: "kg")
                    .padding(NinaSpace.xs)
                    .transition(.opacity)
            }
        }
        .sensoryFeedback(NinaHaptic.selection, trigger: selection.day)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The values of one day under the scrubbing finger: the 7-day average (else the morning weight).
/// On a chart thinned per week, the week's: its average, and its lightest and heaviest morning.
struct BodyPageChartReading {
    let title: String
    let value: String

    init?(chart: BodyPageWeightChart, day: DayKey) {
        if chart.isThinned {
            self.init(week: day, chart: chart)
            return
        }
        let average = chart.averages.first { DayKey(date: $0.date) == day }?.kilograms
        let morning = chart.mornings.first { $0.day == day }?.kilograms
        let dayText = Fmt.shortDay(day)
        if let average {
            var title = dayText + " · 7-day average"
            if let morning { title += " · morning " + Fmt.kilograms(morning) }
            self.init(title: title, value: average.formatted(.number.precision(.fractionLength(1))))
        } else if let morning {
            self.init(title: dayText + " · morning", value: morning.formatted(.number.precision(.fractionLength(1))))
        } else {
            return nil
        }
    }

    /// The week `day` falls in (Monday to Sunday), on a chart thinned per week.
    private init?(week day: DayKey, chart: BodyPageWeightChart) {
        let week = day.startOfWeek()
        let average = chart.averages.first { DayKey(date: $0.date).startOfWeek() == week }?.kilograms
        let mornings = chart.mornings.filter { $0.day.startOfWeek() == week }.map(\.kilograms)
        let weekText = "Week of " + Fmt.shortDay(week)
        var range: String?
        if let low = mornings.min(), let high = mornings.max() {
            range = low == high ? "morning " + Fmt.kilograms(low) : "mornings " + Fmt.kilograms(low) + "–" + Fmt.kilograms(high)
        }
        if let average {
            let title = [weekText + " · average", range].compactMap { $0 }.joined(separator: " · ")
            self.init(title: title, value: average.formatted(.number.precision(.fractionLength(1))))
        } else if let low = mornings.min() {
            let title = [weekText, range].compactMap { $0 }.joined(separator: " · ")
            self.init(title: title, value: low.formatted(.number.precision(.fractionLength(1))))
        } else {
            return nil
        }
    }

    init(title: String, value: String) {
        self.title = title
        self.value = value
    }
}

/// What the marks mean, wrapping onto a second line when narrow.
struct BodyPageWeightLegend: View {
    let chart: BodyPageWeightChart

    var body: some View {
        NinaFlow(spacing: NinaSpace.m, lineSpacing: NinaSpace.xs) {
            NinaChartLegendItem("7-day average", color: NinaColor.accent)
            NinaChartLegendItem("Morning", color: NinaChart.rawPoint, mark: .dot)
            if !chart.trend.isEmpty {
                NinaChartLegendItem("Trend", color: Color.secondary.opacity(0.7))
            }
            if !chart.corridor.isEmpty {
                NinaChartLegendItem("Your corridor", color: NinaColor.accent.opacity(0.25), mark: .band)
            }
            if chart.hasTagged {
                NinaChartLegendItem("Tagged", color: NinaColor.outside, mark: .dot)
            }
            if !chart.pauses.isEmpty {
                NinaChartLegendItem("Paused", color: Color.secondary.opacity(0.25), mark: .band)
            }
            if !chart.events.isEmpty {
                NinaChartLegendItem("Check started", color: BodyPageStyle.event)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Composition

/// Body fat by method with error bands, lean and fat mass, the waist ratios, FFMI and the next
/// full measurement.
struct BodyPageCompositionCard: View {
    let composition: BodyPageComposition
    let today: DayKey
    @AppStorage("nina.body.tip.glycogen") private var glycogenSeen = false
    /// Device-only, shared with the measure sheet; the page reloads when it changes.
    @AppStorage(BodyPageKeys.navyFormula) private var navyFormula = ""

    var body: some View {
        BodyPageInfoSection(title: "Body composition", symbol: "percent", trailing: composition.latestTitle,
                            about: BodyPageInfo.composition, tint: NinaColor.body) {
            if composition.hasBodyFat {
                BodyPageFatChart(points: composition.points)
                    .frame(height: 180)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Body fat chart")
                    .accessibilityValue(chartSummary)
                ForEach(composition.series) { series in
                    BodyPageFatSeriesRow(series: series)
                }
            } else {
                Text("No body-fat value yet. Add one from a scale, a DEXA scan or a BIA device, or measure your waist and neck for the free tape estimate.")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let latest = composition.latest {
                BodyPageLeanFatBar(composition: latest, day: composition.latestDay)
            }
            ForEach(changeLines, id: \.self) { line in
                Text(line)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if showsGlycogenNote {
                BodyPageTip(text: BodyComposition.glycogenNote) {
                    glycogenSeen = true
                }
            }
            if composition.needsFormula {
                formulaPicker
            }
            ratios
            ForEach(footLines, id: \.self) { line in
                Text(line)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var ratios: some View {
        if composition.waistToHeight != nil || composition.ffmi != nil || composition.waistToHip != nil {
            // Stat tiles: their titles on one line, also next to one with a detail line.
            NinaFlow(spacing: NinaSpace.xl, lineSpacing: NinaSpace.m, alignment: .top) {
                if let ratio = composition.waistToHeight {
                    BodyPageInfoStat(title: "Waist-to-height", value: ratio.formatted(.number.precision(.fractionLength(2))),
                                     detail: BodyComposition.waistToHeightNote, about: BodyPageInfo.waistToHeight)
                }
                if let ratio = composition.waistToHip {
                    StatTile(title: "Waist-to-hip", value: ratio.formatted(.number.precision(.fractionLength(2))))
                }
                if let ffmi = composition.ffmi {
                    BodyPageInfoStat(title: "FFMI", value: ffmi.formatted(.number.precision(.fractionLength(1))), detail: ffmiDetail,
                                     about: BodyPageInfo.ffmi)
                }
            }
        }
    }

    /// Shown once, during a gain phase, next to the lean change (F7).
    private var showsGlycogenNote: Bool {
        composition.isGainPhase && composition.change != nil && !glycogenSeen
    }

    /// Sex "Prefer not to say": asks once which tape formula to use and remembers it on this device.
    private var formulaPicker: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Text("Pick a formula for the tape estimate (your sex is set to “Prefer not to say”). Nina remembers it on this device.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Picker("Tape formula", selection: $navyFormula) {
                ForEach(NavyBodyFat.Formula.allCases) { formula in
                    Text(formula.title).tag(formula.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var ffmiDetail: String? {
        composition.normalisedFFMI.map { "normalised " + $0.formatted(.number.precision(.fractionLength(1))) }
    }

    private var chartSummary: String {
        composition.series.map { "\($0.title) \(BodyPageText.percent($0.latest)) on \(Fmt.shortDay($0.latestDay))" }
            .joined(separator: ", ")
    }

    /// The change since the tracking series' previous value, in lean and fat mass.
    private var changeLines: [String] {
        guard let change = composition.change else { return [] }
        var lean = "lean " + BodyPageText.signed(change.lean, decimals: 1) + " kg"
        if change.isLeanWithinError { lean += " (" + CompositionChange.withinErrorText + ")" }
        var fat = "fat " + BodyPageText.signed(change.fat, decimals: 1) + " kg"
        if change.isFatWithinError { fat += " (" + CompositionChange.withinErrorText + ")" }
        var lines = ["Since the value before: \(lean), \(fat)."]
        if let share = change.leanShare {
            lines.append("Lean share of the gain: \(Fmt.percent(share)) (\(Fmt.percent(LeanShareRating.goodShare)) or more is good).")
        }
        return lines
    }

    private var footLines: [String] {
        var lines: [String] = []
        if composition.series.count > 1 {
            lines.append("Each method and device is its own series, never averaged with another – compare like with like.")
        }
        if composition.series.contains(where: { $0.isHealth }) { lines.append(HealthBody.liveNote) }
        if let note = composition.tapeNote { lines.append(note) }
        if let next = composition.nextFull {
            let overdue = next.overdueDays(on: today)
            if next.day == today {
                lines.append("Full measurement due today")
            } else if overdue > 0 {
                lines.append("Full measurement due since \(Fmt.shortDay(next.day))")
            } else {
                lines.append("Next full measurement \(Fmt.shortDay(next.day))")
            }
        }
        return lines
    }
}

/// The body-fat values per method and device, with each method's error band; one colour per
/// series from the body palette.
struct BodyPageFatChart: View {
    let points: [BodyPageFatPoint]

    var body: some View {
        Chart {
            bandMarks
            valueMarks
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartForegroundStyleScale(domain: seriesNames, range: seriesColors)
        .chartLegend(position: .bottom)
        .ninaChartAxes(yValues: 3, xValues: 4)
    }

    /// The series in the order they first appear.
    private var seriesNames: [String] {
        var names: [String] = []
        for point in points where !names.contains(point.series) {
            names.append(point.series)
        }
        return names
    }

    private var seriesColors: [Color] {
        let palette: [Color] = [NinaColor.body, NinaColor.accent, NinaColor.water, NinaColor.carbs, NinaColor.under]
        return seriesNames.indices.map { palette[$0 % palette.count] }
    }

    @ChartContentBuilder
    private var bandMarks: some ChartContent {
        ForEach(points) { point in
            if let low = point.low, let high = point.high {
                RuleMark(x: .value("Day", point.date, unit: .day),
                         yStart: .value("Band from", low), yEnd: .value("Band to", high))
                    .lineStyle(StrokeStyle(lineWidth: 8, lineCap: .round))
                    .foregroundStyle(by: .value("Method", point.series))
                    .opacity(0.2)
            }
        }
    }

    @ChartContentBuilder
    private var valueMarks: some ChartContent {
        ForEach(points) { point in
            LineMark(x: .value("Day", point.date, unit: .day), y: .value("Body fat", point.bodyFat),
                     series: .value("Method", point.series))
                .foregroundStyle(by: .value("Method", point.series))
                .interpolationMethod(.monotone)
                .lineStyle(NinaChart.line)
            PointMark(x: .value("Day", point.date, unit: .day), y: .value("Body fat", point.bodyFat))
                .foregroundStyle(by: .value("Method", point.series))
                .symbolSize(24)
        }
    }
}

/// "DEXA scan  18.4 % · ±1.5 · 12 Jan", the tracking series marked.
struct BodyPageFatSeriesRow: View {
    let series: BodyPageFatSeries

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(series.title)
                    .font(NinaFont.row)
                    .lineLimit(1)
                Text(detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: NinaSpace.xs)
            Text(BodyPageText.percent(series.latest))
                .font(NinaFont.metricS)
        }
        .accessibilityElement(children: .combine)
    }

    /// `series.band` is the method's error text, which already has its sign ("±1.5", "±4–5").
    private var detail: String {
        let band = series.band == "unknown" ? "error unknown" : series.band + " points"
        var parts = [band, Fmt.shortDay(series.latestDay), "\(series.count) \(series.count == 1 ? "value" : "values")"]
        if let lean = series.leanKg { parts.append("lean " + Fmt.kilograms(lean)) }
        if series.isTracking { parts.append("tracks your goal") }
        return parts.joined(separator: " · ")
    }
}

/// Lean and fat mass as one split bar: lean in the body tint, fat a calm slate.
struct BodyPageLeanFatBar: View {
    let composition: BodyComposition
    let day: DayKey?

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            HStack(alignment: .firstTextBaseline) {
                MetricText(value: Fmt.number(composition.leanKg, decimals: 1), unit: "kg lean", font: NinaFont.metricS,
                           tint: NinaColor.bodyInk)
                Spacer(minLength: NinaSpace.s)
                MetricText(value: Fmt.number(composition.fatKg, decimals: 1), unit: "kg fat", font: NinaFont.metricS,
                           tint: NinaColor.underInk)
            }
            GeometryReader { (proxy: GeometryProxy) in
                HStack(spacing: 2) {
                    Capsule()
                        .fill(NinaColor.body)
                        .frame(width: max(4, proxy.size.width * CGFloat(leanShare) - 1))
                    Capsule()
                        .fill(NinaColor.under)
                }
            }
            .frame(height: 10)
            if let source {
                Text(source)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lean and fat mass")
        .accessibilityValue("Lean \(Fmt.kilograms(composition.leanKg)), fat \(Fmt.kilograms(composition.fatKg))")
    }

    /// "From the value on 12 Jan, as measured by the device".
    private var source: String? {
        guard let day else { return nil }
        let text = "From the value on " + Fmt.shortDay(day)
        return composition.isMeasured ? text + ", as measured by the device" : text
    }

    private var leanShare: Double {
        let total = composition.leanKg + composition.fatKg
        guard total > 0 else { return 0.5 }
        return min(0.98, max(0.02, composition.leanKg / total))
    }
}
