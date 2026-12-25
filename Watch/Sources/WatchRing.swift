import SwiftUI
import NinaCore

// The Today page's hero (round 7): the day's rings as big as the page allows – energy outside
// (the brand gradient, planned food as beads, the over lap), protein, and a third ring (the first
// other priority, else water) when there is room – with what's left in the middle. The same ring
// language as the iPhone, the widgets and the complications (`ConcentricRings`, NinaCore `RingSet`).

/// The rings with the day type's emoji (where the ring has room for it), the number left (or over),
/// "kcal left" and the activity bonus – all inside the innermost ring. A tap picks the day type
/// (with a set-up plan). Dimmed (Always On): bare arcs, the number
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

    /// The bright rings' line as a share of the diameter: 7.5 % from 64 pt (Today), thinning
    /// evenly to 6.5 % at 56 pt and below – with Up next under it or at larger text, so the number
    /// in the middle gets a little more room, without a jump while the ring changes size. `face`
    /// draws with it and `inset` measures with it, so the two stay in step.
    static func lineShare(diameter: CGFloat) -> CGFloat {
        let thin: CGFloat = 0.065
        let usual: CGFloat = 0.075
        let progress = min(1, max(0, (diameter - 56) / 8))
        return thin + (usual - thin) * progress
    }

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
                ConcentricRings(rings, lineShare: Self.lineShare(diameter: diameter), spacingShare: 2 / line,
                                gapColor: NinaColor.forestDeep)
                    .scaleEffect(1 + 0.04 * glow)
                    // The one-time glow; no shadow at rest.
                    .shadow(color: NinaColor.lime.opacity(0.55 * glow), radius: 10 * glow)
            }
            centre(inner: diameter - 2 * inset(rings: rings, line: line, diameter: diameter))
        }
        .frame(width: diameter, height: diameter)
    }

    /// The rings' width from the edge to the inside of the innermost one, as they are drawn:
    /// dimmed `line` wide and 2 pt apart; bright, `ConcentricRings` draws `lineShare` of the side
    /// (7.5 % from 64 pt, down to 6.5 % at 56 pt) with 2/`line` of that between them (less than `line` on a small ring).
    private func inset(rings: RingSet, line: CGFloat, diameter: CGFloat) -> CGFloat {
        let count = CGFloat(rings.rings.count)
        let drawn = isDimmed ? line : max(2, diameter * Self.lineShare(diameter: diameter))
        let spacing = isDimmed ? 2 : drawn * 2 / line
        return count * drawn + max(0, count - 1) * spacing
    }

    /// The emoji, the number and "kcal left" (and the bonus) inside the innermost ring, at every
    /// ring size (NinaCore `RingCentre`: the emoji goes first where there isn't room, then the
    /// bonus, then the number and the words shrink; where "kcal left" would be too small to read
    /// it says just "left" / "over", and the stack may sit a little low so the number gets the
    /// ring's wider middle). Each line keeps to the ring's inside at its height; the sizes follow
    /// the ring, not the text size.
    private func centre(inner: CGFloat) -> some View {
        let isOver = numbers.remaining < 0
        let number = Fmt.energy(abs(numbers.remaining), showUnit: false)
        let dayEmoji = chip?.emoji ?? ""
        let emoji: String? = isDimmed || dayEmoji.isEmpty ? nil : dayEmoji
        let bonus: String? = numbers.bonus >= 1 && !isDimmed ? "+\(Fmt.number(numbers.bonus))" : nil
        let fit = RingCentre.fit(inner: Double(inner), number: number, bonus: bonus, hasEmoji: emoji != nil)
        return VStack(spacing: 0) {
            if let emoji, let line = fit.emoji {
                Text(emoji)
                    .font(.system(size: CGFloat(line.size)))
                    .frame(width: CGFloat(line.width), height: CGFloat(line.height))
                    .accessibilityHidden(true)
            }
            Text(number)
                .font(isDimmed ? Font.system(size: CGFloat(fit.number.size), weight: .medium, design: .rounded).monospacedDigit()
                      : NinaFont.hero(CGFloat(fit.number.size)))
                .foregroundStyle(isDimmed ? Color.white.opacity(0.85) : ForestStyle.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: abs(numbers.remaining)))
                .frame(width: CGFloat(fit.number.width), height: CGFloat(fit.number.height))
            Text(fit.shortWords ? (isOver ? "over" : "left") : (isOver ? "kcal over" : "kcal left"))
                .font(.system(size: CGFloat(fit.words.size), weight: .semibold))
                .foregroundStyle(isOver && !isDimmed ? NinaColor.outside : ForestStyle.secondary)
                .lineLimit(1)
                .allowsTightening(true)
                .minimumScaleFactor(0.5)
                .frame(width: CGFloat(fit.words.width), height: CGFloat(fit.words.height))
            if let bonus, let line = fit.bonus {
                Label(bonus, systemImage: "flame.fill")
                    .font(.system(size: CGFloat(line.size), weight: .regular, design: .rounded).monospacedDigit())
                    .foregroundStyle(ForestStyle.secondary)
                    .labelStyle(.titleAndIcon)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: CGFloat(line.width), height: CGFloat(line.height))
            }
        }
        // A little higher with "left": the digits' tops and the word's baseline sit around the
        // offset, not the lines (`RingCentre.lift`).
        .offset(y: CGFloat(fit.offset - fit.lift))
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
