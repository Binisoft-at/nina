import SwiftUI
import BinisoftKit
import NinaCore

/// Today's water (§5.3): "💧 Water · 1.25 l of 2.4 l", a segmented capsule with one segment per
/// glass filling up, and − / "+250 ml". A tap on + adds a glass; touch and hold it (its arrow on
/// the Mac) for other amounts; − takes the last one back (both with Undo).
struct WaterMeter: View {
    let day: DayKey
    let logs: [WaterLog]
    let goal: Double
    let glass: Double

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var total: Double { logs.map(\.amount).reduce(0, +) }
    private var glassSize: Double { max(glass, 50) }
    private var glassCount: Int { max(4, min(14, Int((goal / glassSize).rounded(.up)))) }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            header
            segments
            buttons
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaCard()
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                title
                Spacer(minLength: NinaSpace.s)
                amount
            }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                title
                amount
            }
        }
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            Image(systemName: "drop.fill")
                .foregroundStyle(NinaColor.water)
                .symbolEffect(.bounce, value: logs.count)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)
            Text("Water")
                .font(NinaFont.cardTitle)
                .accessibilityAddTraits(.isHeader)
            InfoButton(TodayInfo.water.title, TodayInfo.water.text)
        }
    }

    /// "1.25 l of 2.4 l"
    private var amount: some View {
        MetricText(value: Fmt.volume(total), unit: "of \(Fmt.volume(goal))", font: NinaFont.metricXS, numericValue: total)
            .lineLimit(1)
            .accessibilityLabel("\(Fmt.volume(total)) of \(Fmt.volume(goal))")
    }

    /// One capsule segment per glass; the glass being drunk fills part of its segment.
    private var segments: some View {
        HStack(spacing: 3) {
            ForEach(0..<glassCount, id: \.self) { (index: Int) in
                WaterMeterSegment(fraction: min(max(total / glassSize - Double(index), 0), 1))
            }
        }
        .frame(height: 10)
        .ninaAnimation(NinaMotion.settle, value: total)
        .accessibilityHidden(true)
    }

    private var buttons: some View {
        HStack(spacing: NinaSpace.s + 2) {
            Button {
                app.removeLastWater(on: day)
            } label: {
                Image(systemName: "minus")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 30)
            }
            .buttonStyle(.bordered)
            .tint(NinaColor.waterInk)
            .disabled(logs.isEmpty)
            .accessibilityLabel("Remove the last water")
            Menu {
                ForEach([100.0, 150, 200, 300, 330, 500, 750, 1000], id: \.self) { (amount: Double) in
                    Button(Fmt.milliliters(amount)) { app.addWater(amount, day: day) }
                }
                Button("Other Amount…") { app.sheet = .water(day) }
            } label: {
                Label("+\(Fmt.milliliters(glass))", systemImage: "drop.fill")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 30)
            } primaryAction: {
                app.addWater(glass, day: day)
            }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .tint(NinaColor.waterInk)
            .sensoryFeedback(NinaHaptic.water, trigger: logs.count) { old, new in new > old }
            .accessibilityLabel("Add \(Fmt.milliliters(glass)) water")
            #if os(iOS)
            .accessibilityHint("Touch and hold for other amounts")
            #endif
        }
    }
}

/// A capsule segment of the water meter, filled by `fraction` (0…1).
private struct WaterMeterSegment: View {
    let fraction: Double

    var body: some View {
        Capsule()
            .fill(NinaColor.water.opacity(0.16))
            .overlay(alignment: .leading) {
                GeometryReader { (proxy: GeometryProxy) in
                    Capsule()
                        .fill(NinaColor.water)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .clipShape(Capsule())
    }
}
