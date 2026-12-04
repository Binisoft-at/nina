import WidgetKit
import SwiftUI
import NinaCore

/// Today's numbers on the Home Screen, Lock Screen and watch face. Widgets only read the small
/// snapshots the app writes to the shared App Group (WidgetBridge) – never the diary itself.
/// The same source builds the iPhone widget extension and the watch complications; the coach
/// widget and the controls (Control Center, Lock Screen, Action button) are iPhone only. The
/// faces themselves are plain views in Shared/UI/WidgetFaces.swift (the app shows them on
/// `-Demo -DemoScreen widgets`).
@main
struct NinaWidgets: WidgetBundle {
    var body: some Widget {
        #if os(iOS)
        TodayWidget()
        CoachWidget()
        NinaLogFoodControl()
        NinaWeighInControl()
        NinaAddWaterControl()
        #else
        TodayWidget()
        #endif
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: TodaySnapshot
    /// The coach's next open check at that moment (iPhone, Home Screen medium); nil without one.
    var nextCheck: CoachSnapshot.Check? = nil
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: Date(), snapshot: .placeholder, nextCheck: Self.placeholderCheck)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let now = Date()
        guard !context.isPreview else {
            completion(TodayEntry(date: now, snapshot: .placeholder, nextCheck: Self.placeholderCheck))
            return
        }
        completion(TodayEntry(date: now, snapshot: stored.current(now: now), nextCheck: nextCheck(at: now, in: storedCoach)))
    }

    /// The app reloads timelines when the numbers change (and when the coach's next open check
    /// changes). In between, the "next planned" line moves on at each planned time, and the day
    /// changes when the diary's day starts (Settings → Day starts at), not at midnight
    /// (`TodaySnapshot.timeline`).
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date()
        let snapshot = stored
        let coach = storedCoach
        let entries = snapshot.timeline(now: now).map { (point: TodaySnapshot.TimelinePoint) -> TodayEntry in
            TodayEntry(date: point.date, snapshot: point.snapshot, nextCheck: nextCheck(at: point.date, in: coach))
        }
        let reload = snapshot.nextDayStart(after: now).addingTimeInterval(60)
        completion(Timeline(entries: entries, policy: .after(reload)))
    }

    /// What the app wrote last; before its first write an empty day with sample goals.
    private var stored: TodaySnapshot {
        WidgetBridge.read() ?? TodaySnapshot.placeholder
    }

    /// The coach widget's snapshot (iPhone only; the watch writes none).
    private var storedCoach: CoachSnapshot? {
        #if os(iOS)
        WidgetBridge.readCoach()
        #else
        nil
        #endif
    }

    /// The first check still open at `date` (none while paused or when the snapshot is outdated).
    private func nextCheck(at date: Date, in coach: CoachSnapshot?) -> CoachSnapshot.Check? {
        guard let shown = coach?.shown(at: date), shown.isSetUp, !shown.isOutdated, !shown.isPaused else { return nil }
        return shown.openChecks.first
    }

    private static var placeholderCheck: CoachSnapshot.Check? {
        CoachSnapshot.placeholderShown.openChecks.first
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetFace.todayKind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Today")
        .description("Calories left with today's day type, your priorities (protein, carbs, fat unless you chose others), water and the next open check.")
        .supportedFamilies(families)
    }

    private var families: [WidgetFamily] {
        #if os(watchOS)
        [.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner]
        #else
        [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #endif
    }
}

extension WidgetFaceFamily {
    /// The face for a widget family (the watch's corner has its own face below).
    init(_ family: WidgetFamily) {
        switch family {
        case .accessoryCircular: self = .circular
        case .accessoryRectangular: self = .rectangular
        case .accessoryInline: self = .inline
        default:
            #if os(iOS)
            self = family == .systemMedium ? .medium : .small
            #else
            self = .small
            #endif
        }
    }
}

extension WidgetFaceMode {
    /// The face's mode for the system's rendering mode.
    init(_ mode: WidgetRenderingMode) {
        if mode == .accented {
            self = .accented
        } else if mode == .vibrant {
            self = .vibrant
        } else {
            self = .fullColor
        }
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: TodayEntry

    private var snapshot: TodaySnapshot { entry.snapshot }
    private var faceFamily: WidgetFaceFamily { WidgetFaceFamily(family) }

    var body: some View {
        #if os(watchOS)
        if family == .accessoryCorner {
            corner
        } else {
            face
        }
        #else
        face
        #endif
    }

    @ViewBuilder
    private var face: some View {
        let view = TodayFace(snapshot: snapshot, family: faceFamily, mode: WidgetFaceMode(renderingMode), nextCheck: entry.nextCheck)
        switch faceFamily {
        case .small: view.widgetURL(WidgetFace.url("add"))
        case .medium: view.widgetURL(WidgetFace.url("today"))
        default: view
        }
    }

    #if os(watchOS)
    /// The watch's corner: what's left on the curve, the ring as a gauge along the edge.
    private var corner: some View {
        let text = TodayFaceText(snapshot: snapshot)
        // The day type's emoji in front in colour; tinted faces would draw it grey.
        let prefix = renderingMode == .fullColor ? snapshot.dayTypePrefix : ""
        return Text(prefix + text.signed)
            .widgetCurvesContent()
            .widgetLabel {
                cornerGauge(text)
            }
    }

    @ViewBuilder
    private func cornerGauge(_ text: TodayFaceText) -> some View {
        let gauge = Gauge(value: min(max(text.fraction, 0), 1)) { Text("kcal") }
        if renderingMode == .fullColor {
            gauge.tint(Gradient(colors: NinaColor.ringColors))
        } else {
            gauge.widgetAccentable()
        }
    }
    #endif
}
