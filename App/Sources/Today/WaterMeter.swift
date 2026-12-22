import SwiftUI
import BinisoftKit
import NinaCore

/// Today's water (§5.3). `.full` (the iPad and Mac day column): "💧 Water · 1.25 l of 2.4 l", a
/// segmented capsule with one segment per glass filling up, and − / "+250 ml" in a card of its
/// own. `.compact` (the day's footer on iPhone, round 7): one line – the drop, "1.25 / 2.4 l" over
/// 8 pt segments (one bar past 12 glasses, none without a goal), − and + as 44 pt targets. A tap
/// on + adds a glass; touch and hold it (its arrow on the Mac) for other amounts; − takes the last
/// one back (both with Undo). VoiceOver: one adjustable element (swipe up adds a glass).
struct WaterMeter: View {
    enum Style: Sendable { case full, compact }

    let day: DayKey
    let logs: [WaterLog]
    let goal: Double
    let glass: Double
    var style: Style = .full

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var total: Double { logs.map(\.amount).reduce(0, +) }
    private var glassSize: Double { max(glass, 50) }
    private var glassCount: Int { max(4, min(14, Int((goal / glassSize).rounded(.up)))) }
    /// The glasses the goal takes (the compact line: past 12 the segments become one bar).
    private var goalGlasses: Int { goal > 0 ? max(1, Int((goal / glassSize).rounded(.up))) : 0 }

    var body: some View {
        if style == .compact {
            compact
        } else {
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                header
                segments
                buttons
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ninaCard()
        }
    }

    // MARK: Compact (the day's footer)

    private var compact: some View {
        HStack(alignment: .center, spacing: NinaSpace.s) {
            Image(systemName: "drop.fill")
                .font(.title3)
                .foregroundStyle(NinaColor.water)
                .symbolEffect(.bounce, value: logs.count)
                .symbolEffectsRemoved(reduceMotion)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xs + 2) {
                Text(compactAmount)
                    .font(NinaFont.metricXS)
                    .contentTransition(.numericText(value: total))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if goal > 0 {
                    compactBar
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            removeButton
            addMenu(compact: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Water")
        .accessibilityValue(spokenAmount)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: app.addWater(glass, day: day)
            case .decrement: if !logs.isEmpty { app.removeLastWater(on: day) }
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Other Amount") { app.sheet = .water(day) }
        .accessibilityHint("Swipe up to add \(Fmt.milliliters(glass)), down to take the last one back")
    }

    /// "1.25 / 2.4 l", "500 / 750 ml", "750 ml" without a goal.
    private var compactAmount: String {
        guard goal > 0 else { return Fmt.volume(total) }
        guard goal >= 1000 else { return "\(Fmt.number(total)) / \(Fmt.milliliters(goal))" }
        return "\(Fmt.number(total / 1000, decimals: 2)) / \(Fmt.number(goal / 1000, decimals: 2)) l"
    }

    /// "1.25 litres of 2.4 litres"
    private var spokenAmount: String {
        guard goal > 0 else { return Fmt.volume(total) }
        return "\(Fmt.volume(total)) of \(Fmt.volume(goal))"
    }

    /// One 8 pt segment per glass up to 12 glasses, else one bar.
    @ViewBuilder
    private var compactBar: some View {
        if goalGlasses > 12 {
            MeterBar(fraction: total / goal, fill: NinaColor.water, height: 8)
        } else {
            HStack(spacing: 3) {
                ForEach(0..<goalGlasses, id: \.self) { (index: Int) in
                    WaterMeterSegment(fraction: min(max(total / glassSize - Double(index), 0), 1))
                }
            }
            .frame(height: 8)
            .ninaAnimation(NinaMotion.settle, value: total)
            .accessibilityHidden(true)
        }
    }

    /// −: takes the last water back ("Remove 250 ml"), a 44 pt target.
    private var removeButton: some View {
        Button {
            app.removeLastWater(on: day)
        } label: {
            Image(systemName: "minus")
                .font(.body.weight(.semibold))
                .foregroundStyle(logs.isEmpty ? Color.secondary : NinaColor.waterInk)
                .frame(width: 32, height: 32)
                .background(NinaColor.water.opacity(0.14), in: .circle)
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .ninaPressable(plainOnMac: true)
        .disabled(logs.isEmpty)
        .accessibilityLabel(removeLabel)
    }

    /// "Remove 250 ml" (the last water logged).
    private var removeLabel: String {
        guard let last = logs.last else { return "Remove the last water" }
        return "Remove \(Fmt.milliliters(last.amount))"
    }

    /// The amounts menu behind + (touch and hold; the arrow on the Mac).
    @ViewBuilder
    private var amountItems: some View {
        ForEach([100.0, 150, 200, 300, 330, 500, 750, 1000], id: \.self) { (amount: Double) in
            Button(Fmt.milliliters(amount)) { app.addWater(amount, day: day) }
        }
        Button("Other Amount…") { app.sheet = .water(day) }
    }

    /// +: a tap adds a glass; `compact` a 44 pt circle, else "+250 ml".
    @ViewBuilder
    private func addMenu(compact: Bool) -> some View {
        if compact {
            Menu {
                amountItems
            } label: {
                Image(systemName: "plus")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 32, height: 32)
                    .background(NinaColor.actionFill, in: .circle)
                    .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                    .contentShape(.rect)
            } primaryAction: {
                app.addWater(glass, day: day)
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .sensoryFeedback(NinaHaptic.water, trigger: logs.count) { old, new in new > old }
            .accessibilityLabel("Add \(Fmt.milliliters(glass)) water")
        } else {
            Menu {
                amountItems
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

    // MARK: Full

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
                    // A 44 pt target around the small button.
                    .contentShape(Rectangle().inset(by: -7))
            }
            .buttonStyle(.bordered)
            .tint(NinaColor.waterInk)
            .disabled(logs.isEmpty)
            .accessibilityLabel(removeLabel)
            addMenu(compact: false)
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
