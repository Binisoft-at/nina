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

/// One ring language for every surface: concentric rings outside in – energy (the calorie ring:
/// brand gradient, planned beads, the over lap), protein, then the third one (`RingSet`: the first
/// other priority, else water) in their nutrient colours. Sized by the caller: the rings fill the
/// square that fits the frame they get, with the line a share of its side, so the same view is a
/// 40 pt complication, a widget face and the iPhone's day band. Tokens only (Shared/UI rules:
/// compiles for the app, the watch and both widget extensions).
struct ConcentricRings: View {
    var rings: RingSet
    /// The line width as a share of the side (0.1: 10 %); at least 2 pt.
    var lineShare: CGFloat
    /// The space between two rings as a share of the line width.
    var spacingShare: CGFloat
    /// The surface behind the rings (the over lap's gap; `.clear` on glass or a tinted face).
    var gapColor: Color
    /// Planned food as beads on the energy ring.
    var showsPlanned: Bool

    init(_ rings: RingSet, lineShare: CGFloat = 0.1, spacingShare: CGFloat = 0.25, gapColor: Color = NinaColor.card,
         showsPlanned: Bool = true) {
        self.rings = rings
        self.lineShare = lineShare
        self.spacingShare = spacingShare
        self.gapColor = gapColor
        self.showsPlanned = showsPlanned
    }

    /// The day's rings from a snapshot (`RingSet.today`): `count` 1…3, outside in.
    init(_ snapshot: TodaySnapshot, count: Int = RingSet.maximum, lineShare: CGFloat = 0.1, spacingShare: CGFloat = 0.25,
         gapColor: Color = NinaColor.card, showsPlanned: Bool = true) {
        self.init(RingSet.today(snapshot, count: count), lineShare: lineShare, spacingShare: spacingShare, gapColor: gapColor,
                  showsPlanned: showsPlanned)
    }

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            let side = min(proxy.size.width, proxy.size.height)
            let line = max(2, side * lineShare)
            ZStack {
                ForEach(rings.rings.indices, id: \.self) { (index: Int) in
                    ring(at: index, line: line)
                }
            }
            .frame(width: side, height: side)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rings.spoken)
    }

    /// Ring `index` (0 = outside), inset so its stroke stays inside the square.
    private func ring(at index: Int, line: CGFloat) -> some View {
        let ring = rings.rings[index]
        let step = line * (1 + spacingShare)
        let isEnergy = ring.nutrient == .energy
        return ProgressRing(progress: ring.progress, lineWidth: line, tint: isEnergy ? nil : NutrientStyle.color(ring.nutrient),
                            planned: showsPlanned ? ring.plannedProgress : 0, gapColor: gapColor)
            .padding(line / 2 + step * CGFloat(index))
    }
}
