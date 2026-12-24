import SwiftUI
import NinaCore

/// The nutrition score's ring (round 10), one of the gauges (NinaGauges.swift): the score of 100
/// as an arc in the brand gradient – the same for every band, no traffic lights – dashed while
/// today's score still changes as more is logged. A day without a score has only the track and a
/// dash in the middle, never a 0 (NinaCore `NutritionScoreDisplay.Ring`). Sized by the caller:
/// the line and the number scale with the ring; pass a `@ScaledMetric` size so it grows with the
/// text. Tokens only, so it works in the app, the watch and the widgets alike.
struct ScoreRing: View {
    let ring: NutritionScoreDisplay.Ring
    /// nil: a tenth of the ring's diameter (at least 3 pt).
    var lineWidth: CGFloat?
    /// The number in the middle (off for a small ring next to a title that already says it).
    var showsNumber: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ ring: NutritionScoreDisplay.Ring, lineWidth: CGFloat? = nil, showsNumber: Bool = true) {
        self.ring = ring
        self.lineWidth = lineWidth
        self.showsNumber = showsNumber
    }

    init(score: NutritionScore, lineWidth: CGFloat? = nil, showsNumber: Bool = true) {
        self.init(NutritionScoreDisplay.Ring(score), lineWidth: lineWidth, showsNumber: showsNumber)
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let width = lineWidth ?? max(3, side / 10)
            ZStack {
                Circle()
                    .inset(by: width / 2)
                    .stroke(NinaColor.ringTrack, lineWidth: width)
                if ring.value != nil {
                    arc(width: width)
                }
                if showsNumber {
                    number(side: side, width: width)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(NinaMotion.pick(NinaMotion.fill, reduceMotion: reduceMotion), value: ring.fraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NutritionScoreCopy.scoreName)
        .accessibilityValue(ring.spoken)
    }

    /// The score's arc from the top, clockwise; while it runs, in dashes.
    private func arc(width: CGFloat) -> some View {
        let fraction = max(ring.fraction, 0.005)
        let style = ring.isRunning
            ? StrokeStyle(lineWidth: width, lineCap: .butt, dash: [width * 0.9, width * 0.55])
            : StrokeStyle(lineWidth: width, lineCap: .round)
        return Circle()
            .inset(by: width / 2)
            .trim(from: 0, to: fraction)
            .stroke(AngularGradient(colors: NinaColor.ringColors, center: .center, startAngle: .degrees(0),
                                    endAngle: .degrees(360 * max(fraction, 0.01))),
                    style: style)
            .rotationEffect(.degrees(-90))
    }

    private func number(side: CGFloat, width: CGFloat) -> some View {
        let style: AnyShapeStyle = ring.value == nil ? AnyShapeStyle(HierarchicalShapeStyle.secondary)
            : AnyShapeStyle(HierarchicalShapeStyle.primary)
        return Text(ring.text)
            .font(NinaFont.hero(max(9, side * 0.36)))
            .foregroundStyle(style)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, width + side * 0.06)
    }
}
