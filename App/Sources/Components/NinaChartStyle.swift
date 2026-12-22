import SwiftUI
import Charts

// Chart grammar (round 6, §5.10): horizontal gridlines only, a trailing y axis with 3–4 values,
// lines 2.5 pt with round caps (monotone), corridors instead of single target lines, colour by
// verdict, a callout for the selected value, one sentence when there isn't enough data.
//
//     Chart { … }
//         .ninaChartAxes()                                       // gridlines + axes
//     AreaMark(x: .value("Day", d, unit: .day), yStart: .value("Low", lo), yEnd: .value("High", hi))
//         .foregroundStyle(NinaChart.corridorFill)               // the plan corridor / ±10 % goal band
//     LineMark(…).interpolationMethod(.monotone).lineStyle(NinaChart.line).foregroundStyle(NinaColor.accent)
//     BarMark(…).foregroundStyle(NinaChart.verdictColor(.outside))
//     NinaChartCallout(title: "Tue 4 Nov", value: "2,310", unit: "kcal")
//     NinaChartPlaceholder("3 more weigh-ins draw your trend")

/// Chart tokens (also reachable as `NinaChartStyle`).
enum NinaChart {
    /// Lines: 2.5 pt, round caps and joins.
    static let line = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
    /// The corridor's dashed edges (`RuleMark`/`LineMark` along its bounds).
    static let corridorEdge = StrokeStyle(lineWidth: 1, dash: [3, 3])
    /// Gridlines: 0.5 pt.
    static let grid = StrokeStyle(lineWidth: 0.5)
    /// Points: `symbolSize` area for a 4 pt dot.
    static let pointSize: CGFloat = 16
    static let barCornerRadius: CGFloat = 3
    /// Bars take about 60 % of their slot.
    static let barWidthRatio: Double = 0.6

    /// The corridor's fill (accent 10 %) and edges (accent 40 %).
    static let corridorFill = NinaColor.accent.opacity(0.10)
    static let corridorEdgeColor = NinaColor.accent.opacity(0.40)
    /// Today's (unfinished) bar; in focus (the last logged day, or scrubbed to) a step stronger.
    static let todayBar = NinaColor.accent.opacity(0.35)
    static let todayFocusBar = NinaColor.accent.opacity(0.6)
    /// Calorie bars out of focus that went as planned (on track) rest at this opacity, so the day
    /// in focus and the days over or under stand out (round 7).
    static let restingOpacity: Double = 0.55
    /// A period's average across a chart: 1.5 pt, solid, in the primary colour at 55 %.
    static let averageLine = StrokeStyle(lineWidth: 1.5, lineCap: .round)
    static let averageColor = Color.primary.opacity(0.55)
    /// The point in focus on a line chart.
    static let focusPointSize: CGFloat = 50
    /// Raw weigh-ins next to the 7-day average line.
    static let rawPoint = Color.secondary.opacity(0.6)

    /// Calorie bars by verdict: on track = accent, over = outside, under = under.
    static func verdictColor(_ tone: NinaTone) -> Color {
        switch tone {
        case .onTrack: NinaColor.accent
        case .outside: NinaColor.outside
        case .under: NinaColor.under
        case .alert: NinaColor.alert
        case .body: NinaColor.body
        case .neutral: Color.secondary.opacity(0.4)
        }
    }

    /// Gridline colour: secondary at 25 % (20 % in dark).
    static func gridColor(_ scheme: ColorScheme) -> Color {
        Color.secondary.opacity(scheme == .dark ? 0.2 : 0.25)
    }
}

typealias NinaChartStyle = NinaChart

/// Horizontal gridlines only, the y axis trailing with `yValues` values, x labels without grid.
/// At the accessibility sizes at most three x labels, and labels that would touch are left out, so
/// the large dates never run into each other.
struct NinaChartAxes: ViewModifier {
    let yValues: Int
    let xValues: Int
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var xCount: Int { typeSize.isAccessibilitySize ? min(xValues, 3) : xValues }

    func body(content: Content) -> some View {
        content
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: yValues)) { _ in
                    AxisGridLine(stroke: NinaChart.grid)
                        .foregroundStyle(NinaChart.gridColor(colorScheme))
                    AxisValueLabel()
                        .font(NinaFont.micro)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: xCount)) { _ in
                    // The count is only a hint for dates: labels that would touch are left out.
                    AxisValueLabel(collisionResolution: .greedy)
                        .font(NinaFont.micro)
                }
            }
    }
}

extension View {
    /// Nina's chart axes: horizontal gridlines, a trailing y axis with 3–4 values, x labels.
    func ninaChartAxes(yValues: Int = 4, xValues: Int = 5) -> some View {
        modifier(NinaChartAxes(yValues: yValues, xValues: xValues))
    }
}

/// The callout over a selected value: the date in `note`, the value in `metricXS`, on a card.
struct NinaChartCallout: View {
    let title: String
    let value: String
    let unit: String?

    init(title: String, value: String, unit: String? = nil) {
        self.title = title
        self.value = value
        self.unit = unit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(title)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
            MetricText(value: value, unit: unit, font: NinaFont.metricXS)
        }
        .padding(.horizontal, NinaSpace.s + 2)
        .padding(.vertical, NinaSpace.s)
        .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.callout, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: NinaRadius.callout, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Not enough data yet: a faint dashed line where the chart will be and one sentence.
struct NinaChartPlaceholder: View {
    let text: String
    let height: CGFloat

    init(_ text: String, height: CGFloat = 120) {
        self.text = text
        self.height = height
    }

    var body: some View {
        ZStack {
            GeometryReader { (proxy: GeometryProxy) in
                placeholderLine(size: proxy.size)
            }
            // On the card's colour: the dotted ghost line passes behind the words, not through them.
            Text(text)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, NinaSpace.s)
                .padding(.vertical, NinaSpace.xxs)
                .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.callout, style: .continuous))
                .padding(.horizontal, NinaSpace.s)
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private func placeholderLine(size: CGSize) -> some View {
        Path { path in
            let middle = size.height * 0.6
            path.move(to: CGPoint(x: 0, y: middle + 10))
            path.addCurve(to: CGPoint(x: size.width, y: middle - 18),
                          control1: CGPoint(x: size.width * 0.35, y: middle - 20),
                          control2: CGPoint(x: size.width * 0.65, y: middle + 16))
        }
        .stroke(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 6]))
    }
}

/// A legend entry: a short line, a dot or a band in the mark's colour, and its name.
struct NinaChartLegendItem: View {
    enum Mark: Sendable { case line, dot, band }

    let title: String
    let color: Color
    let mark: Mark

    init(_ title: String, color: Color, mark: Mark = .line) {
        self.title = title
        self.color = color
        self.mark = mark
    }

    var body: some View {
        HStack(spacing: NinaSpace.xs + 2) {
            swatch
            Text(title)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var swatch: some View {
        switch mark {
        case .line:
            Capsule().fill(color).frame(width: 14, height: 3)
        case .dot:
            Circle().fill(color).frame(width: 7, height: 7)
        case .band:
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(color).frame(width: 14, height: 8)
        }
    }
}
