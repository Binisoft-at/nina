import SwiftUI
import NinaCore

// Round 7's Coach faces: the large Home Screen face (the day, the average, four weeks of the trend
// with the plan's corridor, the lines to tick), the round face for the Lock Screen and the watch
// (what matters now: the weigh-in, the checks as a gauge, a measurement due, the day type) and the
// rectangular face's check dots. The texts are NinaCore's (`CoachSnapshot.Shown.glance`,
// `CoachTrendChart`); see WidgetFaces+Coach.swift for the other faces.

/// Lock Screen and watch face, circular: the weigh-in while it is open, else the checks as a
/// gauge (handled of total), a measurement due, the day type – a tap opens that place in Nina.
struct CoachCircularFace: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    var body: some View {
        face
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text.shown.glanceSpoken)
    }

    @ViewBuilder
    private var face: some View {
        switch text.shown.glance {
        case .empty:
            CoachRoundSymbol(symbol: "figure", caption: nil, mode: mode)
        case .paused:
            CoachRoundSymbol(symbol: "pause.circle", caption: "Paused", mode: mode)
        case .weighIn:
            CoachRoundSymbol(symbol: "scalemass", caption: "Weigh", mode: mode)
        case .checks(let handled, let total):
            checksGauge(handled: handled, total: total)
        case .measure(let symbol):
            CoachRoundSymbol(symbol: symbol, caption: "Today", mode: mode)
        case .dayType:
            CoachRoundSymbol(symbol: text.daySymbol, caption: text.shown.dayType?.name, mode: mode)
        }
    }

    @ViewBuilder
    private func checksGauge(handled: Int, total: Int) -> some View {
        let fraction = total > 0 ? Double(handled) / Double(total) : 0
        let base = Gauge(value: min(max(fraction, 0), 1)) {
            Image(systemName: handled == total ? "checkmark" : "checklist")
        } currentValueLabel: {
            Text("\(handled)/\(total)")
                .minimumScaleFactor(0.6)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        if mode.isFullColor {
            base.tint(ForestStyle.brand)
        } else {
            base.faceAccentable()
        }
    }
}

/// A symbol over a short word on the round backdrop.
private struct CoachRoundSymbol: View {
    let symbol: String
    let caption: String?
    let mode: WidgetFaceMode

    var body: some View {
        ZStack {
            AccessoryWidgetBackdrop()
            VStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
                if let caption {
                    Text(caption)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .padding(NinaSpace.xs)
        }
    }
}

/// The rectangular face's checks: "●●○○ 2/4 checks", at most six dots and "+2".
struct CoachCheckDots: View {
    let shown: CoachSnapshot.Shown
    let mode: WidgetFaceMode

    var body: some View {
        let dots = shown.checkDots(limit: 6)
        return HStack(spacing: 3) {
            ForEach(0..<dots.dots.count, id: \.self) { (index: Int) in
                dot(done: dots.dots[index])
            }
            if dots.more > 0 {
                Text("+\(dots.more)")
                    .font(.caption2.weight(.semibold))
            }
            Text(dotsLabel)
                .font(.caption2)
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
                .padding(.leading, NinaSpace.xxs)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.glanceSpoken)
    }

    private var dotsLabel: String {
        let progress = shown.checksProgress
        return "\(progress.handled)/\(progress.total) " + (progress.total == 1 ? "check" : "checks")
    }

    @ViewBuilder
    private func dot(done: Bool) -> some View {
        if done {
            Circle()
                .fill(mode.isFullColor ? ForestStyle.brand : Color.primary)
                .frame(width: 7, height: 7)
                .faceAccentable()
        } else {
            Circle()
                .strokeBorder(Color.primary.opacity(0.6), lineWidth: 1.2)
                .frame(width: 7, height: 7)
        }
    }
}

// MARK: - Large

/// Home Screen, large: the day and the average with its status, four weeks of the trend with the
/// plan's corridor, then the lines – the weigh-in and a measurement open Nina, the checks tick here.
/// The lines take the height they need; the chart takes the rest (at least 84 pt).
struct CoachLargeFace: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            CoachLargeHeader(text: text, mode: mode)
            CoachTrendBlock(text: text, mode: mode)
            CoachRowsColumn(text: text, mode: mode, slots: 4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// "🏋️ Gym / 2,500 kcal" on the left; "74.6 kg" over "↗ +0.15 kg/wk · In range" on the right.
private struct CoachLargeHeader: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }

    var body: some View {
        HStack(alignment: .top, spacing: NinaSpace.s) {
            CoachDayHeader(text: text, mode: mode)
            Spacer(minLength: NinaSpace.xs)
            if let average = text.average {
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs) {
                        Text(average)
                            .font(NinaFont.hero(24))
                            .foregroundStyle(Color.primary)
                            .privacySensitive()
                        Text("kg")
                            .font(NinaFont.unit)
                            .foregroundStyle(secondary)
                    }
                    .lineLimit(1)
                    if let status = text.status {
                        HStack(spacing: NinaSpace.xxs) {
                            Image(systemName: text.toneSymbol)
                                .foregroundStyle(mode.isFullColor ? ForestStyle.symbol(text.tone) : Color.primary)
                            Text(status)
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .privacySensitive()
                        }
                        .font(.caption2.weight(.semibold))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(["7-day average \(average) kilograms", text.status].compactMap { $0 }.joined(separator: ", "))
            }
        }
    }
}

/// The trend line over the corridor with its caption; a hint while there are too few weigh-ins.
private struct CoachTrendBlock: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }
    private var chart: CoachTrendChart? {
        CoachTrendChart(trend: text.shown.trend, pace: text.pace)
    }

    var body: some View {
        if let chart {
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                CoachTrendChartView(chart: chart, mode: mode)
                    .frame(minHeight: 84, maxHeight: .infinity)
                    .privacySensitive()
                caption(chart)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(chart.spoken(word: text.word, number: CoachFaceText.number))
        } else if text.shown.isSetUp, !text.shown.isPaused {
            Label("Weigh in a few mornings to see your trend here.", systemImage: "chart.xyaxis.line")
                .font(.caption2)
                .foregroundStyle(secondary)
                .lineLimit(2)
        }
    }

    private func caption(_ chart: CoachTrendChart) -> some View {
        let weeks = max(1, Int((Double(chart.days) / 7).rounded()))
        return HStack(spacing: NinaSpace.xs) {
            Text("Last \(weeks) \(weeks == 1 ? "week" : "weeks")")
            Spacer(minLength: NinaSpace.xs)
            if !chart.bandLow.isEmpty {
                RoundedRectangle(cornerRadius: 2)
                    .fill(bandColor)
                    .frame(width: 10, height: 6)
                Text("Planned pace")
            }
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(secondary)
        .lineLimit(1)
    }

    private var bandColor: Color { mode.isFullColor ? ForestStyle.fill : Color.primary.opacity(0.18) }
}

/// The 7-day averages as a line, the plan's corridor as a widening band from the first point, the
/// last point as a dot. Plain shapes: nothing to animate, nothing interactive.
struct CoachTrendChartView: View {
    let chart: CoachTrendChart
    let mode: WidgetFaceMode

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                if chart.bandLow.count == 2, chart.bandHigh.count == 2 {
                    band(in: size)
                        .fill(mode.isFullColor ? ForestStyle.fill : Color.primary.opacity(0.18))
                }
                line(in: size)
                    .stroke(lineColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .faceAccentable()
                if let last = chart.line.last {
                    Circle()
                        .fill(lineColor)
                        .frame(width: 7, height: 7)
                        .position(point(last, in: size))
                        .faceAccentable()
                }
            }
            .clipped()
        }
    }

    private var lineColor: Color { mode.isFullColor ? ForestStyle.brand : Color.primary }

    /// A chart point in the view (y up).
    private func point(_ value: CoachTrendChart.Point, in size: CGSize) -> CGPoint {
        CGPoint(x: value.x * size.width, y: (1 - value.y) * size.height)
    }

    private func line(in size: CGSize) -> Path {
        var path = Path()
        guard let first = chart.line.first else { return path }
        path.move(to: point(first, in: size))
        for value in chart.line.dropFirst() {
            path.addLine(to: point(value, in: size))
        }
        return path
    }

    private func band(in size: CGSize) -> Path {
        var path = Path()
        path.move(to: point(chart.bandLow[0], in: size))
        path.addLine(to: point(chart.bandLow[1], in: size))
        path.addLine(to: point(chart.bandHigh[1], in: size))
        path.addLine(to: point(chart.bandHigh[0], in: size))
        path.closeSubpath()
        return path
    }
}
