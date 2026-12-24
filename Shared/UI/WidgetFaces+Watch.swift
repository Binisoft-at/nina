import SwiftUI
import NinaCore

// The watch face's launchers (round 7): Log – one tap opens the watch's log screen on the meal of
// the hour – and Water, the day's water as a gauge; a tap adds a glass on the watch, with Undo.
// Plain views, so the iPhone's widget gallery draws them too; the watch's widget extension wraps
// them (Widgets/Sources/WatchLaunchers.swift).
// With the face dimmed (always on, `isLuminanceReduced`) the gauge's colour is dimmed too.

/// The Log launcher, circular: a fork and knife with a plus on the round backdrop.
struct WatchLogFace: View {
    var mode: WidgetFaceMode = .fullColor

    init(mode: WidgetFaceMode = .fullColor) {
        self.mode = mode
    }

    var body: some View {
        ZStack {
            AccessoryWidgetBackdrop()
            Image(systemName: "fork.knife")
                .font(.title3.weight(.semibold))
                .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                .faceAccentable()
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                .offset(x: 11, y: 11)
                .faceAccentable()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Log food")
    }
}

/// The Water complication, circular: the day's water as an open gauge, the amount in the middle and
/// the drop under it (as Protein and Fiber carry their letters) – the closed capacity ring drew no
/// label, so "1.2" stood there without a unit.
struct WatchWaterFace: View {
    let snapshot: TodaySnapshot
    var mode: WidgetFaceMode = .fullColor
    /// The face is dimmed (always on).
    var isDimmed: Bool = false

    init(snapshot: TodaySnapshot, mode: WidgetFaceMode = .fullColor, isDimmed: Bool = false) {
        self.snapshot = snapshot
        self.mode = mode
        self.isDimmed = isDimmed
    }

    private var text: WaterFaceText { WaterFaceText(snapshot: snapshot) }

    /// "1.2" (litres) from a litre on, "750" (ml) below – the gauge's centre has room for 3–4 digits.
    private var amount: String {
        snapshot.water >= 1000 ? Fmt.number(snapshot.water / 1000, decimals: 1) : Fmt.number(snapshot.water, decimals: 0)
    }

    var body: some View {
        gauge
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text.spoken)
            .accessibilityHint("Adds a glass of water in Nina.")
    }

    @ViewBuilder
    private var gauge: some View {
        let base = Gauge(value: text.fraction) {
            Image(systemName: "drop.fill")
        } currentValueLabel: {
            Text(amount)
                .minimumScaleFactor(0.5)
        }
        .gaugeStyle(.accessoryCircular)
        if mode.isFullColor {
            base.tint(isDimmed ? NinaColor.water.opacity(0.6) : NinaColor.water)
        } else {
            base.faceAccentable()
        }
    }
}
