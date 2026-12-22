#if os(watchOS)
import WidgetKit
import SwiftUI
import NinaCore

// The watch face's launchers (round 7): Log opens the watch's log screen on the meal of the hour;
// Water shows the day's water, and a tap adds a glass (your glass size, with Undo on the watch –
// nina://water, `WatchLinkAction`). Both read the watch's own today snapshot
// (`TodayProvider`, the same timeline as the Today complication). Faces:
// Shared/UI/WidgetFaces+Watch.swift.

/// "Log": one tap to the watch's log screen.
struct WatchLogLauncher: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.log, provider: TodayProvider()) { entry in
            WatchLogLauncherView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Log Food")
        .description("Opens Nina's log on the meal of the hour.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}

struct WatchLogLauncherView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: TodayEntry

    private var url: URL {
        entry.isEmpty ? WidgetFace.url("add") : WidgetFace.ninaURL(entry.snapshot.addLink(at: entry.date))
    }

    var body: some View {
        content
            .widgetURL(url)
    }

    @ViewBuilder
    private var content: some View {
        if family == .accessoryCorner {
            Image(systemName: "fork.knife")
                .font(.title3.weight(.semibold))
                .widgetAccentable()
                .widgetLabel {
                    Text(entry.snapshot.mealOfTheHour(at: entry.date)?.name ?? "Log")
                }
                .accessibilityLabel("Log food")
        } else {
            WatchLogFace(mode: WidgetFaceMode(renderingMode))
        }
    }
}

/// "Water": the day's water as a gauge.
struct WatchWaterComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.water, provider: TodayProvider()) { entry in
            WatchWaterView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Water")
        .description("Today's water against your goal; a tap adds a glass, with Undo.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}

struct WatchWaterView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    let entry: TodayEntry

    var body: some View {
        content
            .widgetURL(WidgetFace.url("water"))
    }

    @ViewBuilder
    private var content: some View {
        if family == .accessoryCorner {
            corner
        } else {
            WatchWaterFace(snapshot: entry.snapshot, mode: WidgetFaceMode(renderingMode), isDimmed: isLuminanceReduced)
        }
    }

    /// "1.25 l" on the curve, the gauge along the edge.
    private var corner: some View {
        let text = WaterFaceText(snapshot: entry.snapshot)
        return Text(text.amount)
            .widgetCurvesContent()
            .widgetLabel {
                cornerGauge(text)
            }
            .accessibilityLabel(text.spoken)
    }

    @ViewBuilder
    private func cornerGauge(_ text: WaterFaceText) -> some View {
        let gauge = Gauge(value: text.fraction) { Image(systemName: "drop.fill") }
        if renderingMode == .fullColor {
            gauge.tint(isLuminanceReduced ? NinaColor.water.opacity(0.6) : NinaColor.water)
        } else {
            gauge.widgetAccentable()
        }
    }
}
#endif
