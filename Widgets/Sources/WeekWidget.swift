#if os(iOS)
import WidgetKit
import SwiftUI
import NinaCore

/// The Week widget (round 7): Monday to Sunday as seven small rings with the week's average and
/// the days on target (NinaCore `WidgetWeek`). Today's ring comes from today's snapshot – so a
/// glass or a usual logged from a widget shows at once – the other days from the week the app
/// writes into it (`TodaySnapshot.week`). Same timeline as Today: a new diary day joins the week
/// on its own. A day opens Today on that day. Faces: Shared/UI/WidgetFaces+Week.swift.
struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.week, provider: TodayProvider()) { entry in
            WeekWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Week")
        .description("Your week at a glance: each day's calories against its goal, the week's average and the days on target.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct WeekWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: TodayEntry

    var body: some View {
        WeekFace(snapshot: entry.snapshot, family: WidgetFaceFamily(family), mode: WidgetFaceMode(renderingMode),
                 surface: showsBackground ? NinaColor.forest : nil, isEmpty: entry.isEmpty)
            .widgetURL(WidgetFace.ninaURL(.today(day: nil)))
    }
}
#endif
