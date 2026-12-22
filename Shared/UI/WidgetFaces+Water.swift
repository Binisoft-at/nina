import SwiftUI
import NinaCore
#if os(iOS) || os(watchOS)
import WidgetKit
#endif

// The Water widget (round 7, iPhone): a glass that fills towards the day's goal, with "−" (the
// last glass to the trash) and "+ 250 ml" (a glass, Settings → Diary → Water glass) that work without opening
// Nina; on the Lock Screen a round gauge that adds a glass on a tap. Also the water line of the
// Today widget's medium face.

/// "1.25 of 2.4 litres" for VoiceOver.
struct WaterFaceText {
    let snapshot: TodaySnapshot

    var fraction: Double { snapshot.waterGoal > 0 ? min(max(snapshot.water / snapshot.waterGoal, 0), 1) : 0 }
    /// "1.25 l".
    var amount: String { Fmt.volume(snapshot.water) }
    /// "/ 2.4 l"; nil without a goal.
    var goal: String? { snapshot.waterGoal > 0 ? "/ " + Fmt.volume(snapshot.waterGoal) : nil }
    /// "+250 ml".
    var glass: String { "+" + Fmt.milliliters(snapshot.glass) }

    /// "Water, 1.25 of 2.4 litres".
    var spoken: String {
        let litres = { (value: Double) -> String in Fmt.number(value / 1000, decimals: 2) }
        guard snapshot.waterGoal > 0 else { return "Water, \(litres(snapshot.water)) litres" }
        return "Water, \(litres(snapshot.water)) of \(litres(snapshot.waterGoal)) litres"
    }

    /// "Add a glass of water, 250 millilitres".
    var addSpoken: String { "Add a glass of water, \(Fmt.number(snapshot.glass, decimals: 0)) millilitres" }
}

/// The Water widget: small (Home Screen) and circular (Lock Screen).
struct WaterFace: View {
    let snapshot: TodaySnapshot
    let family: WidgetFaceFamily
    var mode: WidgetFaceMode = .fullColor
    /// The surface behind (forest); nil where the system draws none (StandBy, clear glass).
    var surface: Color? = NinaColor.forest

    init(snapshot: TodaySnapshot, family: WidgetFaceFamily, mode: WidgetFaceMode = .fullColor, surface: Color? = NinaColor.forest) {
        self.snapshot = snapshot
        self.family = family
        self.mode = mode
        self.surface = surface
    }

    private var text: WaterFaceText { WaterFaceText(snapshot: snapshot) }

    var body: some View {
        Group {
            switch family {
            case .circular, .rectangular, .inline:
                WaterCircularFace(text: text, mode: mode)
            default:
                WaterSmallFace(text: text, mode: mode, surface: surface)
            }
        }
        .faceSurface()
    }
}

/// Home Screen, small: the glass with the amount, − and + below.
private struct WaterSmallFace: View {
    let text: WaterFaceText
    let mode: WidgetFaceMode
    let surface: Color?

    private var tint: Color { mode.isFullColor ? NinaColor.water : Color.primary }

    var body: some View {
        VStack(spacing: NinaSpace.s) {
            HStack(alignment: .center, spacing: NinaSpace.m) {
                WaterGlassMeter(fraction: text.fraction, tint: tint, track: surface == nil ? Color.primary.opacity(0.12) : ForestStyle.track)
                    .frame(width: 38, height: 64)
                    .faceAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text(text.amount)
                        .font(NinaFont.hero(26))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText(value: text.snapshot.water))
                        .faceInvalidatable()
                    if let goal = text.goal {
                        Text(goal)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text.spoken)
            Spacer(minLength: 0)
            HStack(spacing: NinaSpace.s) {
                WidgetActionButton(.removeWater) {
                    WaterButtonLabel(title: "−", isMain: false, mode: mode)
                }
                .accessibilityLabel("Remove the last glass")
                WidgetActionButton(.addWater) {
                    WaterButtonLabel(title: text.glass, isMain: true, mode: mode)
                }
                .accessibilityLabel(text.addSpoken)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// A capsule button of the Water widget: "−" (narrow) or "+250 ml" (wide, the water colour).
private struct WaterButtonLabel: View {
    let title: String
    let isMain: Bool
    let mode: WidgetFaceMode

    private var fill: Color {
        guard mode.isFullColor else { return Color.primary.opacity(isMain ? 0.24 : 0.12) }
        return isMain ? NinaColor.water : ForestStyle.fill
    }

    var body: some View {
        Text(title)
            .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
            .foregroundStyle(isMain && mode.isFullColor ? NinaColor.forest : Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: isMain ? .infinity : 44, minHeight: 36)
            .background(fill, in: .capsule)
            .faceAccentable(isMain)
            .contentShape(.capsule)
    }
}

/// A glass filling from the bottom: a rounded outline with the water level inside.
struct WaterGlassMeter: View {
    let fraction: Double
    let tint: Color
    let track: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            let inner = max(0, proxy.size.height - 6)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(track)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(tint)
                    .frame(height: inner * min(max(fraction, 0), 1))
                    .padding(3)
            }
            .animation(NinaMotion.pick(NinaMotion.fill, reduceMotion: reduceMotion), value: fraction)
        }
        .accessibilityHidden(true)
    }
}

/// Lock Screen, circular: water as a capacity gauge with a drop; a tap adds a glass.
private struct WaterCircularFace: View {
    let text: WaterFaceText
    let mode: WidgetFaceMode

    var body: some View {
        WidgetActionButton(.addWater) {
            gauge
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken)
        .accessibilityHint("Adds a glass of water.")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var gauge: some View {
        let base = Gauge(value: text.fraction) {
            Image(systemName: "drop.fill")
        } currentValueLabel: {
            Image(systemName: "plus")
                .font(.caption.weight(.bold))
        }
        let styled = base.gaugeStyle(.accessoryCircularCapacity)
        if mode.isFullColor {
            styled.tint(NinaColor.water)
        } else {
            styled.faceAccentable()
        }
    }
}

/// The medium Today face's water line: "💧 1.25 / 2.25 l", a glass added with one tap (without
/// opening Nina on the iPhone), Log Food for the meal of the hour.
struct TodayWaterRow: View {
    let snapshot: TodaySnapshot
    let mode: WidgetFaceMode
    /// Log Food's link (the meal of the hour).
    var addURL: URL = WidgetFace.url("add")

    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }
    private var text: WaterFaceText { WaterFaceText(snapshot: snapshot) }

    var body: some View {
        HStack(spacing: NinaSpace.xs + 2) {
            // The amount opens Today (nina://water would add a glass in the app).
            Link(destination: WidgetFace.url("today")) {
                HStack(spacing: NinaSpace.xs + 2) {
                    Image(systemName: "drop.fill")
                        .foregroundStyle(mode.isFullColor ? NinaColor.water : Color.primary)
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        // Its own colour: inside the Link it took the tint (the app's accent).
                        Text(Fmt.volume(snapshot.water))
                            .font(.system(.footnote, design: .rounded, weight: .semibold).monospacedDigit())
                            .foregroundStyle(mode.isFullColor ? ForestStyle.primary : Color.primary)
                            .contentTransition(.numericText(value: snapshot.water))
                            .faceInvalidatable()
                        if snapshot.waterGoal > 0 {
                            Text(" / " + Fmt.volume(snapshot.waterGoal))
                                .font(.caption2)
                                .foregroundStyle(secondary)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text.spoken)
            Spacer(minLength: NinaSpace.xs)
            WidgetActionButton(.addWater) {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(mode.isFullColor ? NinaColor.water : Color.primary)
                    .frame(minWidth: 32, minHeight: 32)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(text.addSpoken)
            Link(destination: addURL) {
                Image(systemName: "fork.knife.circle.fill")
                    .font(.title3)
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
                    .frame(minWidth: 32, minHeight: 32)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Log Food")
        }
    }
}
