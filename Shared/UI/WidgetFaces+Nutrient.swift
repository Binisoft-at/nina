import SwiftUI
import NinaCore

// The Nutrient widget's faces (round 7): one nutrient the person picks – protein, fiber, sugar,
// salt … – against its goal, on the Home Screen (small), the Lock Screen and the watch face. The
// words are NinaCore's (`NutrientProgressText`): "34 g to go" → "✓ 125 g" for something to reach,
// "12 g left" → "+5 g over" for a limit. Salt shows from sodium, as the app's meters do. A tap
// opens Today.

/// What a Nutrient face shows, from today's snapshot.
struct NutrientFaceText {
    let nutrient: Nutrient
    let progress: NutrientProgressText
    /// The file carries the nutrient (a file of an older build has the macros only).
    let isKnown: Bool

    init(snapshot: TodaySnapshot, nutrient: Nutrient) {
        self.nutrient = nutrient
        let item = snapshot.value(of: nutrient)
        isKnown = item != nil
        progress = item.map { NutrientProgressText($0) } ?? NutrientProgressText(nutrient: nutrient, value: 0, goal: 0)
    }

    private var isSalt: Bool { nutrient == .sodium }

    /// "g", "mg"; salt in g.
    var unit: String { isSalt ? "g" : nutrient.measure.symbol }

    /// A value without its unit, as labels round it ("96", "1.2"); salt from sodium.
    func number(_ value: Double) -> String {
        let shown = isSalt ? value * 2.5 / 1000 : value
        let rounded = NumberText.label(shown)
        let decimals = abs(rounded) >= 10 ? 0 : (abs(rounded) >= 1 ? 1 : 2)
        return Fmt.number(rounded, decimals: decimals)
    }

    /// "34 g".
    func amount(_ value: Double) -> String { number(value) + " " + unit }

    var title: String { progress.title }
    var letters: String { progress.letters }
    /// "96".
    var value: String { number(progress.value) }
    /// "/125 g"; "g" without a goal.
    var goalTail: String { progress.hasGoal ? "/" + amount(progress.goal) : unit }
    /// "34 g to go", "+5 g over", "No goal set".
    var status: String { isKnown ? progress.status(amount: amount) : "Open Nina to update" }
    /// "Protein 96/125 g".
    var inline: String { progress.inline(number: number, unit: unit) }
    var spoken: String { progress.spoken(number: number, unitName: NutrientProgressText.unitName(of: nutrient)) }
    /// The ring's share (0…1).
    var gaugeValue: Double { min(max(progress.fraction, 0), 1) }

    /// The nutrient's colour; `outside` past a limit.
    var fill: Color { progress.isOver ? NinaColor.outside : NutrientStyle.color(nutrient) }

    /// The status line's colour on forest: lime once reached, `outside` past a limit.
    func statusColor(_ mode: WidgetFaceMode) -> Color {
        guard mode.isFullColor else { return Color.primary }
        if progress.isReached { return ForestStyle.brand }
        if progress.isOver { return NinaColor.outside }
        return ForestStyle.secondary
    }
}

/// The Nutrient widget. `isEmpty`: the app hasn't written a snapshot yet.
struct NutrientFace: View {
    let snapshot: TodaySnapshot
    let nutrient: Nutrient
    let family: WidgetFaceFamily
    var mode: WidgetFaceMode = .fullColor
    /// The surface behind the ring (nil: none, StandBy and clear glass).
    var surface: Color? = NinaColor.forest
    var isEmpty: Bool = false

    init(snapshot: TodaySnapshot, nutrient: Nutrient, family: WidgetFaceFamily, mode: WidgetFaceMode = .fullColor,
         surface: Color? = NinaColor.forest, isEmpty: Bool = false) {
        self.snapshot = snapshot
        self.nutrient = nutrient
        self.family = family
        self.mode = mode
        self.surface = surface
        self.isEmpty = isEmpty
    }

    private var text: NutrientFaceText { NutrientFaceText(snapshot: snapshot, nutrient: nutrient) }

    var body: some View {
        face
            .faceSurface()
    }

    @ViewBuilder
    private var face: some View {
        switch family {
        case .circular:
            NutrientCircularFace(text: text, mode: mode)
        case .rectangular:
            NutrientRectangularFace(text: text, mode: mode, isEmpty: isEmpty)
        case .inline:
            Text(isEmpty ? "Open Nina" : text.inline)
                .privacySensitive()
        case .small, .medium, .large:
            NutrientSmallFace(text: text, mode: mode, surface: surface, isEmpty: isEmpty)
        }
    }
}

/// Home Screen, small: the name with its colour, the ring with the number, the words under it.
private struct NutrientSmallFace: View {
    let text: NutrientFaceText
    let mode: WidgetFaceMode
    let surface: Color?
    let isEmpty: Bool

    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(spacing: NinaSpace.xs) {
                Circle()
                    .fill(mode.isFullColor ? NutrientStyle.color(text.nutrient) : Color.primary)
                    .frame(width: 8, height: 8)
                    .faceAccentable()
                Text(text.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer(minLength: 0)
                ring
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            Text(isEmpty ? "Open Nina once to fill this in." : text.status)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isEmpty ? secondary : text.statusColor(mode))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .privacySensitive()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isEmpty ? "\(text.title). Open Nina once to fill this in." : text.spoken)
    }

    private var ring: some View {
        ZStack {
            ProgressRing(progress: text.progress.fraction, lineWidth: 9,
                         tint: mode.isFullColor ? NutrientStyle.color(text.nutrient) : Color.primary,
                         gapColor: surface ?? .clear)
                .faceAccentable()
            VStack(spacing: 0) {
                Text(text.value)
                    .font(NinaFont.hero(24))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: text.progress.value))
                    .faceInvalidatable()
                    .privacySensitive()
                Text(text.goalTail)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 12)
        }
        .frame(width: 86, height: 86)
    }
}

/// Lock Screen and watch face, circular: the nutrient's letters, the number, the gauge.
struct NutrientCircularFace: View {
    let text: NutrientFaceText
    let mode: WidgetFaceMode

    var body: some View {
        gauge
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text.spoken)
    }

    @ViewBuilder
    private var gauge: some View {
        let base = Gauge(value: text.gaugeValue) {
            Text(text.letters)
        } currentValueLabel: {
            Text(text.value)
                .minimumScaleFactor(0.5)
                .privacySensitive()
        }
        .gaugeStyle(.accessoryCircular)
        if mode.isFullColor {
            base.tint(text.fill)
        } else {
            base.faceAccentable()
        }
    }
}

/// Lock Screen and watch face, rectangular: "Protein  96/125 g", the bar, "29 g to go".
private struct NutrientRectangularFace: View {
    let text: NutrientFaceText
    let mode: WidgetFaceMode
    let isEmpty: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                Text(text.title)
                    .font(.headline)
                    .lineLimit(1)
                    .faceAccentable()
                Spacer(minLength: NinaSpace.xs)
                Text(text.value + text.goalTail)
                    .font(.system(.caption, design: .rounded, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .privacySensitive()
            }
            bar
            Text(isEmpty ? "Open Nina once to fill this in." : text.status)
                .font(.caption2)
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
                .privacySensitive()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken)
    }

    @ViewBuilder
    private var bar: some View {
        let base = Gauge(value: text.gaugeValue) {
            EmptyView()
        }
        .gaugeStyle(.accessoryLinearCapacity)
        if mode.isFullColor {
            base.tint(text.fill)
        } else {
            base.faceAccentable()
        }
    }
}
