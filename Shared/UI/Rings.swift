import SwiftUI
import NinaCore

// Shared by the iPhone/iPad/Mac app, the watch app and the widgets (no BinisoftKit here, so the
// widget extensions can compile it too). Colours come from NinaTheme.swift.

/// One colour per nutrient, the same everywhere (rings, bars, charts, watch): `color` fills marks,
/// `ink` is text of the same hue (on a card or its own tinted background).
enum NutrientStyle {
    static func color(_ nutrient: Nutrient) -> Color {
        switch nutrient {
        case .energy: NinaColor.accent
        case .protein: NinaColor.protein
        case .carbs: NinaColor.carbs
        case .fat: NinaColor.fat
        case .fiber: NinaColor.fiber
        case .sugar: NinaColor.sugar
        case .saturatedFat, .transFat: NinaColor.saturatedFat
        case .sodium: NinaColor.salt
        case .water: NinaColor.water
        case .alcohol: NinaColor.alcohol
        case .caffeine: NinaColor.caffeine
        default: NinaColor.under
        }
    }

    /// Text in the nutrient's hue: "P" "C" "F" letters, values in pills.
    static func ink(_ nutrient: Nutrient) -> Color {
        switch nutrient {
        case .energy: NinaColor.accentInk
        case .protein: NinaColor.proteinInk
        case .carbs: NinaColor.carbsInk
        case .fat: NinaColor.fatInk
        case .fiber: NinaColor.fiberInk
        case .sugar: NinaColor.sugarInk
        case .saturatedFat, .transFat: NinaColor.saturatedFatInk
        case .sodium: NinaColor.saltInk
        case .water: NinaColor.waterInk
        case .alcohol: NinaColor.alcohol
        case .caffeine: NinaColor.caffeine
        default: NinaColor.underInk
        }
    }

    static var water: Color { color(.water) }
}

/// The calorie ring: eaten / budget. Without a `tint` the arc is the icon's lime → green gradient
/// on the brand track; planned food shows as round beads; over budget a second lap in the warm
/// `outside` colour starts with a thin gap in `gapColor` (the surface behind the ring), so the lap
/// reads as a lap. Animates with `NinaMotion.fill` (a cross-fade with Reduce Motion).
struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 14
    /// nil: the brand gradient (`NinaColor.ringStart` → `ringEnd`) on `ringTrack`. A colour: that
    /// colour's own gradient on a 16 % track (nutrient rings).
    var tint: Color? = nil
    var planned: Double = 0
    /// The surface behind the ring, drawn as a 2 pt gap around the over lap (`.clear` for none:
    /// glass, the watch face, a forest widget pass their own).
    var gapColor: Color = NinaColor.card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(progress: Double, lineWidth: CGFloat = 14, tint: Color? = nil, planned: Double = 0, gapColor: Color = NinaColor.card) {
        self.progress = progress
        self.lineWidth = lineWidth
        self.tint = tint
        self.planned = planned
        self.gapColor = gapColor
    }

    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(trackColor, lineWidth: lineWidth)
            if planned > progress {
                plannedBeads
            }
            arc
            if progress > 1 {
                overLap
            }
        }
        .animation(NinaMotion.pick(NinaMotion.fill, reduceMotion: reduceMotion), value: progress)
        .animation(NinaMotion.pick(NinaMotion.fill, reduceMotion: reduceMotion), value: planned)
    }

    private var trackColor: Color {
        if let tint { return tint.opacity(0.16) }
        return NinaColor.ringTrack
    }

    /// The planned part as separate round dots: zero-length dashes with round caps, spaced a little
    /// more than one line width apart so they never merge.
    private var plannedBeads: some View {
        Circle()
            .trim(from: 0, to: min(planned, 1))
            .stroke(tint.map { $0.opacity(0.35) } ?? NinaColor.planned,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [0, lineWidth * 1.45]))
            .rotationEffect(.degrees(-90))
    }

    private var arcColors: [Color] {
        if let tint { return [tint.opacity(0.75), tint] }
        return NinaColor.ringColors
    }

    private var arc: some View {
        Circle()
            .trim(from: 0, to: clamped)
            .stroke(
                AngularGradient(colors: arcColors, center: .center, startAngle: .degrees(0),
                                endAngle: .degrees(360 * min(max(progress, 0.01), 1))),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
    }

    /// The second lap: first a slightly wider stroke in the surface colour (the gap where it starts
    /// and ends), then the lap itself.
    private var overLap: some View {
        let end = min(progress - 1, 1)
        return ZStack {
            Circle()
                .trim(from: 0, to: end)
                .stroke(gapColor, style: StrokeStyle(lineWidth: lineWidth + 4, lineCap: .round))
            Circle()
                .trim(from: 0, to: end)
                .stroke(NinaColor.outside, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
        }
        .rotationEffect(.degrees(-90))
    }
}
