import SwiftUI
import NinaCore

// Shared gauges: the macro meters (Today's hero, the Mac sidebar, widgets, the Portion page's
// impact preview) and the pace gauge (Body, the check-in, phase review, the watch, the Coach
// widget). Same look on every device; tokens from NinaTheme.swift. No BinisoftKit.

// MARK: - Macro meters

/// One column of `MacroMeters`: a nutrient against its target.
struct MacroMeter: Identifiable {
    /// What a meter means when it passes its target.
    enum Kind: Sendable {
        /// Something to reach (protein, fiber, water): a small ✓ once reached, never a warning.
        case goal
        /// A limit (sugar, salt, saturated fat) or energy: past it the bar turns `outside` and the
        /// amount over shows in `outsideInk`.
        case limit
        /// Neither (carbs, fat): the bar simply fills.
        case plain
    }

    let id: String
    let title: String
    let value: Double
    let target: Double
    let fill: Color
    let ink: Color
    /// "96"
    let valueText: String
    /// "/125 g"
    let targetText: String
    /// "+12 g" (shown instead of the target once a limit is passed).
    let overText: String?
    let kind: Kind
    /// The part of `value` just added (the Portion page's "after this"): drawn brighter.
    let added: Double
    /// VoiceOver: "Protein, 96 of 125 g".
    let spoken: String
    /// Dots after the label: Today's band shows the protein meals in the protein meter
    /// ("Protein ● ● ○"); nil = none.
    var dots: Dots? = nil

    /// A row of dots: `filled` of `total` filled.
    struct Dots: Equatable, Sendable {
        var filled: Int
        var total: Int
        /// VoiceOver: "protein meals 1 of 3".
        var spoken: String
    }

    /// VoiceOver: the value, then the dots.
    var spokenText: String {
        guard let dots else { return spoken }
        return "\(spoken), \(dots.spoken)"
    }

    init(id: String, title: String, value: Double, target: Double, fill: Color, ink: Color,
         valueText: String, targetText: String, overText: String? = nil, kind: Kind = .plain,
         added: Double = 0, spoken: String) {
        self.id = id
        self.title = title
        self.value = value
        self.target = target
        self.fill = fill
        self.ink = ink
        self.valueText = valueText
        self.targetText = targetText
        self.overText = overText
        self.kind = kind
        self.added = added
        self.spoken = spoken
    }

    /// A nutrient's meter, formatted the way labels show it ("96", "/125 g", salt from sodium).
    init(_ nutrient: Nutrient, value: Double, target: Double, added: Double = 0) {
        let isSalt = nutrient == .sodium
        let current = isSalt ? MacroMeter.saltNumber(value) : Fmt.nutrient(value, nutrient, showUnit: false)
        let goal = isSalt ? Fmt.salt(fromSodium: target) : Fmt.nutrient(target, nutrient)
        let kind: Kind
        if nutrient.isLimit || nutrient == .energy {
            kind = .limit
        } else if nutrient == .protein || nutrient == .fiber || nutrient == .water {
            kind = .goal
        } else {
            kind = .plain
        }
        var over: String? = nil
        if kind == .limit, target > 0, value > target {
            let extra = value - target
            over = "+" + (isSalt ? Fmt.salt(fromSodium: extra) : Fmt.nutrient(extra, nutrient))
        }
        self.init(id: nutrient.rawValue, title: isSalt ? "Salt" : nutrient.shortTitle, value: value, target: target,
                  fill: NutrientStyle.color(nutrient), ink: NutrientStyle.ink(nutrient),
                  valueText: current, targetText: "/" + goal, overText: over, kind: kind, added: added,
                  spoken: "\(isSalt ? "Salt" : nutrient.title), \(current) of \(goal)")
    }

    /// Salt in g from sodium in mg, without the unit.
    private static func saltNumber(_ sodium: Double) -> String {
        Fmt.salt(fromSodium: sodium).replacingOccurrences(of: " g", with: "")
    }

    var fraction: Double { target > 0 ? value / target : 0 }
    var isOverLimit: Bool { kind == .limit && target > 0 && value > target * 1.0001 }
    var isReached: Bool { kind == .goal && target > 0 && value >= target }
    var barColor: Color { isOverLimit ? NinaColor.outside : fill }
}

/// Protein, carbs, fat (and fiber) against their targets. `.regular` (the hero): 4-up columns that
/// become 2 × 2 and then stacked rows when the text doesn't fit (always rows at the accessibility
/// sizes); `.compact` (Mac sidebar, widgets): small columns with 4 pt bars; `.row`: full-width rows.
struct MacroMeters: View {
    enum Style: Sendable { case regular, compact, row }

    let meters: [MacroMeter]
    var style: Style = .regular

    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ meters: [MacroMeter], style: Style = .regular) {
        self.meters = meters
        self.style = style
    }

    var body: some View {
        if style == .row || typeSize.isAccessibilitySize {
            rows
        } else {
            ViewThatFits(in: .horizontal) {
                columns(meters)
                grid
                rows
            }
        }
    }

    private var isCompact: Bool { style == .compact }

    /// Equal columns 8 pt apart, as wide as the widest one needs: ViewThatFits takes them only when
    /// every value fits ("155 /315 g" never becomes "1…/315 g").
    private func columns(_ items: [MacroMeter], count: Int? = nil) -> some View {
        MacroMeterColumns(spacing: NinaSpace.s, count: count ?? items.count) {
            ForEach(items) { (meter: MacroMeter) in
                MacroMeterColumn(meter: meter, compact: isCompact)
            }
        }
    }

    /// Two per line (a last single meter keeps the width of one column).
    private var grid: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            ForEach(Array(stride(from: 0, to: meters.count, by: 2)), id: \.self) { (start: Int) in
                columns(Array(meters[start..<min(start + 2, meters.count)]), count: 2)
            }
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            ForEach(meters) { (meter: MacroMeter) in
                MacroMeterRow(meter: meter)
            }
        }
    }
}

/// Columns of one width side by side. Unlike an HStack of flexible columns (which reports the sum
/// of their ideal widths and then cuts the widest one), the ideal width is `count` times the widest
/// column, so a ViewThatFits around it falls back as soon as one column would be cut.
private struct MacroMeterColumns: Layout {
    var spacing: CGFloat
    var count: Int

    private func columns(_ subviews: Subviews) -> Int { max(count, subviews.count, 1) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let n = CGFloat(columns(subviews))
        let gaps = spacing * (n - 1)
        let width: CGFloat
        if let proposed = proposal.width, proposed.isFinite {
            width = proposed
        } else {
            let widest = subviews.map { (subview: LayoutSubview) -> CGFloat in subview.sizeThatFits(.unspecified).width }.max() ?? 0
            width = widest * n + gaps
        }
        let column = max(0, (width - gaps) / n)
        let height = subviews.map { (subview: LayoutSubview) -> CGFloat in
            subview.sizeThatFits(ProposedViewSize(width: column, height: nil)).height
        }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let n = CGFloat(columns(subviews))
        let column = max(0, (bounds.width - spacing * (n - 1)) / n)
        var x = bounds.minX
        for subview in subviews {
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: column, height: nil))
            x += column + spacing
        }
    }
}

/// A meter's value line: "96 /125 g", "96 ✓ /80 g" once reached, "34 +12 g" past a limit.
private struct MacroMeterValue: View {
    let meter: MacroMeter
    var font: Font = NinaFont.metricS

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs) {
            Text(meter.valueText)
                .font(font)
                .contentTransition(.numericText(value: meter.value))
            if meter.isReached {
                Image(systemName: "checkmark")
                    .font(NinaFont.micro)
                    .foregroundStyle(meter.ink)
            }
            if let over = meter.overText, meter.isOverLimit {
                Text(over)
                    .font(NinaFont.unit)
                    .foregroundStyle(NinaColor.outsideInk)
            } else {
                Text(meter.targetText)
                    .font(NinaFont.unit)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
    }
}

/// One column: a dot and the label, the value, the bar.
private struct MacroMeterColumn: View {
    let meter: MacroMeter
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? NinaSpace.xxs : NinaSpace.xs) {
            HStack(spacing: 5) {
                Circle()
                    .fill(meter.fill)
                    .frame(width: 6, height: 6)
                Text(meter.title)
                    .font(NinaFont.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let dots = meter.dots {
                    MacroMeterDots(dots: dots, color: meter.fill)
                }
            }
            MacroMeterValue(meter: meter, font: compact ? NinaFont.metricXS : NinaFont.metricS)
            MeterBar(fraction: meter.fraction, added: meter.target > 0 ? meter.added / meter.target : 0,
                     fill: meter.barColor, height: compact ? 4 : 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meter.spokenText)
    }
}

/// The dots after a meter's label (or on their own, under Today's band – round 9): a ring each,
/// filled from the centre once reached.
struct MacroMeterDots: View {
    let dots: MacroMeter.Dots
    let color: Color

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(dots.total, 0), id: \.self) { (index: Int) in
                let filled = index < dots.filled
                ZStack {
                    Circle()
                        .strokeBorder(color.opacity(filled ? 0 : 0.55), lineWidth: 1.2)
                    Circle()
                        .fill(color)
                        .scaleEffect(filled ? 1 : 0.3)
                        .opacity(filled ? 1 : 0)
                }
                .frame(width: 7, height: 7)
            }
        }
        .ninaAnimation(NinaMotion.settle, value: dots.filled)
        .accessibilityHidden(true)
    }
}

/// One full-width row: label left, value right, the bar under both.
private struct MacroMeterRow: View {
    let meter: MacroMeter

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs + 1) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(meter.title)
                        .font(.subheadline.weight(.medium))
                    if let dots = meter.dots {
                        MacroMeterDots(dots: dots, color: meter.fill)
                    }
                    Spacer(minLength: NinaSpace.xs)
                    MacroMeterValue(meter: meter, font: NinaFont.metricXS)
                }
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text(meter.title)
                        .font(.subheadline.weight(.medium))
                    MacroMeterValue(meter: meter, font: NinaFont.metricXS)
                }
            }
            MeterBar(fraction: meter.fraction, added: meter.target > 0 ? meter.added / meter.target : 0,
                     fill: meter.barColor, height: 7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meter.spokenText)
    }
}

/// A capsule bar: the track (the fill at 16 %), the filled part, and a brighter segment for the
/// part just added. `fraction` and `added` are shares of the target (clamped to the bar).
struct MeterBar: View {
    let fraction: Double
    var added: Double = 0
    let fill: Color
    var height: CGFloat = 6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    init(fraction: Double, added: Double = 0, fill: Color, height: CGFloat = 6) {
        self.fraction = fraction
        self.added = added
        self.fill = fill
        self.height = height
    }

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            bar(width: proxy.size.width)
        }
        .frame(height: height)
        .animation(NinaMotion.pick(NinaMotion.fill, reduceMotion: reduceMotion), value: fraction)
        .accessibilityHidden(true)
    }

    private func bar(width: CGFloat) -> some View {
        let total = min(max(fraction, 0), 1)
        let new = min(max(added, 0), total)
        let filled = CGFloat(total) * width
        let before = CGFloat(total - new) * width
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(fill.opacity(NinaColor.trackOpacity(0.16, contrast: contrast)))
            if total > 0 {
                Capsule()
                    .fill(fill.mix(with: .white, by: 0.45))
                    .frame(width: max(height, filled))
                Capsule()
                    .fill(fill)
                    .frame(width: new > 0 ? max(0, before) : max(height, filled))
            }
        }
        .frame(width: width, height: height, alignment: .leading)
    }
}

// MARK: - Pace gauge

/// The span a pace gauge draws and where a value sits on it (0…1).
struct PaceGaugeScale: Equatable, Sendable {
    let lower: Double
    let upper: Double

    /// `scale` when given; else the corridor and the rate with a quarter of their span (at least
    /// 0.05) on each side.
    init(rate: Double?, corridor: ClosedRange<Double>, planned: ClosedRange<Double>? = nil, scale: ClosedRange<Double>? = nil) {
        if let scale, scale.upperBound > scale.lowerBound {
            lower = scale.lowerBound
            upper = scale.upperBound
            return
        }
        var low = corridor.lowerBound
        var high = corridor.upperBound
        if let planned {
            low = min(low, planned.lowerBound)
            high = max(high, planned.upperBound)
        }
        if let rate, rate.isFinite {
            low = min(low, rate)
            high = max(high, rate)
        }
        let margin = max((high - low) * 0.25, 0.05)
        lower = low - margin
        upper = high + margin
    }

    /// Where `value` sits, 0 (left) … 1 (right), clamped.
    func fraction(_ value: Double) -> Double {
        let span = upper - lower
        guard span > 0, value.isFinite else { return 0.5 }
        return min(max((value - lower) / span, 0), 1)
    }
}

/// The plan corridor and you: a capsule track, the corridor as an accent band (the planned range
/// darker), your rate as a dot in the tone's colour with its value above, the edges labelled under.
/// `rate` nil (still gathering data) draws the corridor alone. `.compact` (watch, widgets): no
/// labels, a thinner track.
struct PaceGauge: View {
    enum Style: Sendable { case regular, compact }

    let rate: Double?
    let corridor: ClosedRange<Double>
    var planned: ClosedRange<Double>? = nil
    var scale: ClosedRange<Double>? = nil
    var tone: NinaTone = .onTrack
    var style: Style = .regular
    /// "kg a week" in the spoken text.
    var unit: String = "kg a week"
    /// The value under the dot and at the edges: "+0.15".
    var format: (Double) -> String = PaceGauge.signed
    /// The surface behind the gauge (the ring around the dot).
    var surface: Color = NinaColor.card

    /// Room above the track for the value and under it for the edge labels, growing with their
    /// text (fixed, the value sat on the dot at the large sizes).
    @ScaledMetric(relativeTo: .subheadline) private var valueRoom: CGFloat = 22
    @ScaledMetric(relativeTo: .caption2) private var labelRoom: CGFloat = 20
    /// How far a label's centre keeps from the ends, and how close the edges may come before
    /// their labels merge into one ("+0.15 to +0.25").
    @ScaledMetric(relativeTo: .subheadline) private var labelInset: CGFloat = 28
    @ScaledMetric(relativeTo: .caption2) private var edgeLabelGap: CGFloat = 64

    init(rate: Double?, corridor: ClosedRange<Double>, planned: ClosedRange<Double>? = nil,
         scale: ClosedRange<Double>? = nil, tone: NinaTone = .onTrack, style: Style = .regular,
         unit: String = "kg a week", surface: Color = NinaColor.card,
         format: @escaping (Double) -> String = PaceGauge.signed) {
        self.rate = rate
        self.corridor = corridor
        self.planned = planned
        self.scale = scale
        self.tone = tone
        self.style = style
        self.unit = unit
        self.surface = surface
        self.format = format
    }

    /// "+0.15", "−0.20", "0.00" (two decimals, a real minus sign).
    nonisolated static func signed(_ value: Double) -> String {
        let text = abs(value).formatted(.number.precision(.fractionLength(2)))
        if value > 0.0049 { return "+" + text }
        if value < -0.0049 { return "\u{2212}" + text }
        return text
    }

    private var isCompact: Bool { style == .compact }
    private var trackHeight: CGFloat { isCompact ? 6 : 10 }
    private var dotSize: CGFloat { isCompact ? 10 : 14 }
    /// Room above the track for the value, and under it for the edge labels.
    private var top: CGFloat { isCompact ? 2 : valueRoom }
    private var bottom: CGFloat { isCompact ? 2 : labelRoom }
    private var height: CGFloat { top + max(trackHeight, dotSize) + bottom }
    private var gaugeScale: PaceGaugeScale { PaceGaugeScale(rate: rate, corridor: corridor, planned: planned, scale: scale) }

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            gauge(width: proxy.size.width)
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
    }

    private func x(_ value: Double, _ width: CGFloat) -> CGFloat {
        CGFloat(gaugeScale.fraction(value)) * width
    }

    private func gauge(width: CGFloat) -> some View {
        let middle: CGFloat = top + max(trackHeight, dotSize) / 2
        let labelsY: CGFloat = middle + max(trackHeight, dotSize) / 2 + bottom / 2 + 1
        let valueY: CGFloat = top / 2 - 1
        return ZStack(alignment: .topLeading) {
            Capsule()
                .fill(Color.secondary.opacity(0.15))
                .frame(width: width, height: trackHeight)
                .offset(y: middle - trackHeight / 2)
            band(corridor, opacity: 0.35, width: width, middle: middle)
            if let planned {
                band(planned, opacity: 0.7, width: width, middle: middle)
            }
            if let rate {
                dot(at: x(rate, width), width: width, middle: middle)
                if !isCompact {
                    label(format(rate), at: x(rate, width), width: width, y: valueY, emphasised: true)
                }
            }
            if !isCompact {
                edgeLabels(width: width, y: labelsY)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }

    private func band(_ range: ClosedRange<Double>, opacity: Double, width: CGFloat, middle: CGFloat) -> some View {
        let low: CGFloat = x(range.lowerBound, width)
        let high: CGFloat = x(range.upperBound, width)
        let bandWidth: CGFloat = max(trackHeight, high - low)
        let left: CGFloat = min(low, width - trackHeight)
        let y: CGFloat = middle - trackHeight / 2
        return Capsule()
            .fill(NinaColor.accent.opacity(opacity))
            .frame(width: bandWidth, height: trackHeight)
            .offset(x: left, y: y)
    }

    /// The dot with a 2 pt ring in the surface colour.
    private func dot(at center: CGFloat, width: CGFloat, middle: CGFloat) -> some View {
        let size: CGFloat = dotSize + 4
        let left: CGFloat = min(max(0, center - size / 2), width - size)
        let y: CGFloat = middle - size / 2
        return Circle()
            .fill(tone.fill)
            .overlay { Circle().strokeBorder(surface, lineWidth: 2) }
            .frame(width: size, height: size)
            .offset(x: left, y: y)
    }

    /// The planned range's edges (else the corridor's), one label when they're too close.
    @ViewBuilder
    private func edgeLabels(width: CGFloat, y: CGFloat) -> some View {
        let range = planned ?? corridor
        let low = x(range.lowerBound, width)
        let high = x(range.upperBound, width)
        if high - low < edgeLabelGap {
            label("\(format(range.lowerBound)) to \(format(range.upperBound))", at: (low + high) / 2, width: width, y: y, emphasised: false)
        } else {
            label(format(range.lowerBound), at: low, width: width, y: y, emphasised: false)
            label(format(range.upperBound), at: high, width: width, y: y, emphasised: false)
        }
    }

    private func label(_ text: String, at center: CGFloat, width: CGFloat, y: CGFloat, emphasised: Bool) -> some View {
        let inset: CGFloat = labelInset
        let clamped: CGFloat = min(max(center, inset), max(inset, width - inset))
        let style: AnyShapeStyle = emphasised ? AnyShapeStyle(tone.ink) : AnyShapeStyle(HierarchicalShapeStyle.secondary)
        return Text(text)
            .font(emphasised ? NinaFont.metricXS : NinaFont.micro)
            .foregroundStyle(style)
            .lineLimit(1)
            .fixedSize()
            .position(x: clamped, y: y)
    }

    private var spokenText: String {
        let range = planned ?? corridor
        var text = "Plan \(format(range.lowerBound)) to \(format(range.upperBound)) \(unit)."
        if let rate {
            text = "Your rate \(format(rate)) \(unit). " + text
        } else {
            text += " Still gathering data."
        }
        return text
    }
}
