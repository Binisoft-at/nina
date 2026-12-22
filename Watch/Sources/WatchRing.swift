import SwiftUI
import NinaCore

// The Today page's hero (round 7): the day's rings as big as the page allows – energy outside
// (the brand gradient, planned food as beads, the over lap), protein, and a third ring (the first
// other priority, else water) when there is room – with what's left in the middle. The same ring
// language as the iPhone, the widgets and the complications (`ConcentricRings`, NinaCore `RingSet`).

/// The rings with the day type's emoji, the number left (or over), "kcal left" and the activity
/// bonus. A tap picks the day type (with a set-up plan). Dimmed (Always On): bare arcs, the number
/// in a quieter weight. A goal reached gets one short celebration (not with Reduce Motion).
struct WatchRingHero: View {
    let numbers: WatchDayNumbers
    /// The priorities (the third ring is the first other one with a goal, else water).
    let focus: [Nutrient]
    /// The day type ("Rest day", "🛋️"); nil without a set-up plan.
    let chip: CoachBoard.Chip?
    let pickDayType: () -> Void

    @Environment(WatchModel.self) private var model
    @Environment(\.isLuminanceReduced) private var isDimmed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = 0.0

    /// The third ring only from this diameter on (a 40 mm watch at large text has less room).
    static let thirdRingDiameter: CGFloat = 120

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            let diameter = min(proxy.size.width, proxy.size.height)
            let rings = ringSet(diameter: diameter)
            tappable(face(rings: rings, diameter: diameter))
                .frame(width: proxy.size.width, height: proxy.size.height)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(rings))
        }
        .onChange(of: model.celebration) { _, _ in
            celebrate()
        }
    }

    private func ringSet(diameter: CGFloat) -> RingSet {
        RingSet.day(eaten: numbers.eaten, water: numbers.water, targets: numbers.targets, budget: numbers.budget,
                    planned: numbers.plannedEnergy, focus: focus, count: diameter >= Self.thirdRingDiameter ? 3 : 2)
    }

    @ViewBuilder
    private func tappable(_ content: some View) -> some View {
        if chip != nil {
            Button(action: pickDayType) {
                content.contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Choose the day type")
        } else {
            content
        }
    }

    private func face(rings: RingSet, diameter: CGFloat) -> some View {
        let line = max(6, diameter * 0.075)
        return ZStack {
            if isDimmed {
                WatchDimmedRings(rings: rings, line: line, spacing: 2)
            } else {
                ConcentricRings(rings, lineShare: 0.075, spacingShare: 2 / line, gapColor: NinaColor.forestDeep)
                    .scaleEffect(1 + 0.04 * glow)
                    // The one-time glow; no shadow at rest.
                    .shadow(color: NinaColor.lime.opacity(0.55 * glow), radius: 10 * glow)
            }
            centre(diameter: diameter, inset: inset(rings: rings, line: line))
        }
        .frame(width: diameter, height: diameter)
    }

    /// The rings' width from the edge to the inside of the innermost one.
    private func inset(rings: RingSet, line: CGFloat) -> CGFloat {
        CGFloat(rings.rings.count) * line + CGFloat(max(0, rings.rings.count - 1)) * 2
    }

    private func centre(diameter: CGFloat, inset: CGFloat) -> some View {
        let isOver = numbers.remaining < 0
        let inner = max(40, diameter - 2 * inset)
        return VStack(spacing: 0) {
            if let emoji = chip?.emoji, !emoji.isEmpty, !isDimmed {
                Text(emoji)
                    .font(.system(size: max(12, inner * 0.16)))
                    .accessibilityHidden(true)
            }
            Text(Fmt.energy(abs(numbers.remaining), showUnit: false))
                .font(isDimmed ? Font.system(size: max(20, inner * 0.3), weight: .medium, design: .rounded).monospacedDigit()
                      : NinaFont.hero(max(20, inner * 0.3)))
                .foregroundStyle(isDimmed ? Color.white.opacity(0.85) : ForestStyle.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: abs(numbers.remaining)))
            Text(isOver ? "kcal over" : "kcal left")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isOver && !isDimmed ? NinaColor.outside : ForestStyle.secondary)
                .lineLimit(1)
                .allowsTightening(true)
                .minimumScaleFactor(0.5) // the 41 mm ring cut it to "kcal l…" at 0.7
            if numbers.bonus >= 1, !isDimmed {
                Label("+\(Fmt.number(numbers.bonus))", systemImage: "flame.fill")
                    .font(.system(.caption2, design: .rounded).monospacedDigit())
                    .foregroundStyle(ForestStyle.secondary)
                    .labelStyle(.titleAndIcon)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(width: inner * 0.82)
        // The number grows with the rings; the words under it stop at xLarge – at the
        // accessibility sizes "kcal left" didn't fit a small ring even at half size ("kcal l…").
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// One short celebration of the rings: a lime glow and a slight swell that fade over a second.
    private func celebrate() {
        guard !reduceMotion, !isDimmed else { return }
        Task { @MainActor in
            withAnimation(NinaMotion.snappy) { glow = 1 }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(NinaMotion.celebrate) { glow = 0 }
        }
    }

    /// "890 kilocalories left of 2,150, Protein 96 g of 125 g, Water 1.25 l of 2.4 l, Rest day,
    /// including 310 from activity".
    private func spoken(_ rings: RingSet) -> String {
        let remaining = numbers.remaining
        var parts = ["\(Fmt.number(abs(remaining))) kilocalories \(remaining >= 0 ? "left" : "over") of \(Fmt.number(numbers.budget))"]
        for ring in rings.rings where ring.nutrient != .energy {
            let value = ring.nutrient == .water ? Fmt.volume(ring.value) : Fmt.nutrient(ring.value, ring.nutrient)
            let goal = ring.nutrient == .water ? Fmt.volume(ring.goal) : Fmt.nutrient(ring.goal, ring.nutrient)
            parts.append(ring.hasGoal ? "\(ring.nutrient.title) \(value) of \(goal)" : "\(ring.nutrient.title) \(value)")
        }
        if let chip { parts.append(chip.title) }
        if numbers.bonus >= 1 { parts.append("including \(Fmt.number(numbers.bonus)) from activity") }
        return parts.joined(separator: ", ")
    }
}

/// The rings while the screen is dimmed (Always On): the arcs alone at 55 %, no track, no beads,
/// no gradient – little light, the same shape.
private struct WatchDimmedRings: View {
    let rings: RingSet
    let line: CGFloat
    let spacing: CGFloat

    var body: some View {
        ZStack {
            ForEach(rings.rings.indices, id: \.self) { (index: Int) in
                arc(rings.rings[index])
                    .padding(line / 2 + (line + spacing) * CGFloat(index))
            }
        }
    }

    private func arc(_ ring: RingSet.Ring) -> some View {
        let color = ring.nutrient == .energy ? (ring.progress > 1 ? NinaColor.outside : NinaColor.lime) : NutrientStyle.color(ring.nutrient)
        return Circle()
            .trim(from: 0, to: min(max(ring.progress, 0), 1))
            .stroke(color.opacity(0.55), style: StrokeStyle(lineWidth: line, lineCap: .round))
            .rotationEffect(.degrees(-90))
    }
}
