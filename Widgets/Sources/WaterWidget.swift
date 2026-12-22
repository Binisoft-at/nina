#if os(iOS)
import WidgetKit
import SwiftUI
import NinaCore

/// Water on the Home Screen and the Lock Screen (iPhone, iPad): how much today has, towards its
/// goal, with "−" and "+ 250 ml" (the glass from Settings → Diary → Water glass) that work without opening
/// Nina. The numbers come from today's snapshot like the Today widget's, with taps that wait for
/// the app already counted (`TodaySnapshot.applying`). Faces: Shared/UI/WidgetFaces+Water.swift.
struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetFace.waterKind, provider: WaterProvider()) { entry in
            WaterWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Water")
        .description("Today's water towards your goal. Add a glass – or take the last one back – without opening Nina.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct WaterEntry: TimelineEntry {
    let date: Date
    let snapshot: TodaySnapshot
    var relevance: TimelineEntryRelevance? = nil
}

struct WaterProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterEntry {
        WaterEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (WaterEntry) -> Void) {
        let now = Date()
        guard !context.isPreview else {
            completion(WaterEntry(date: now, snapshot: .placeholder))
            return
        }
        completion(WaterEntry(date: now, snapshot: TodayWidgetData.read(now: now).snapshot.current(now: now)))
    }

    /// Now and the next diary day's start (an empty glass); the app reloads it on every change.
    /// It rises in the Smart Stack in the evening while water is behind.
    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterEntry>) -> Void) {
        let now = Date()
        let snapshot = TodayWidgetData.read(now: now).snapshot
        let change = snapshot.nextDayStart(after: now)
        let evening = WidgetRelevance.todayBoundaries(around: now, snapshot: snapshot)
        let dates = ([now, change] + evening.filter { $0 > now && $0 < change }).sorted()
        let entries = Set(dates).sorted().map { (date: Date) -> WaterEntry in
            let shown = snapshot.current(now: date)
            let behind = WidgetRelevance.isWaterBehind(at: date, snapshot: shown)
            return WaterEntry(date: date, snapshot: shown,
                              relevance: TimelineEntryRelevance(score: behind ? WidgetRelevance.waterScore : WidgetRelevance.baseline))
        }
        completion(Timeline(entries: entries, policy: .after(change.addingTimeInterval(60))))
    }
}

struct WaterWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: WaterEntry

    var body: some View {
        WaterFace(snapshot: entry.snapshot, family: family == .accessoryCircular ? .circular : .small,
                  mode: WidgetFaceMode(renderingMode), surface: showsBackground ? NinaColor.forest : nil)
            .widgetURL(WidgetFace.url("today"))
    }
}
#endif
