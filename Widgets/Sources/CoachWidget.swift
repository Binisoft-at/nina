import WidgetKit
import SwiftUI
import NinaCore

/// The coach on the Home Screen, the Lock Screen and the watch face: the day type with its kcal,
/// the 7-day average with the pace gauge and the status words, four weeks of the trend (large),
/// the weigh-in while it is open, the next body measurement and the day's checks – ticked right
/// on the medium and large widgets (`WidgetCheckToggle`; the app writes the tick, with Undo). It
/// reads only the small snapshot the app writes to the App Group (`WidgetBridge.readCoach`,
/// `CoachSnapshot`) – never the diary – and moves past the morning cutoff and into the next day on
/// its own. On the watch the watch app writes its own snapshot (typed weigh-ins, the iPhone's
/// status line; never Apple Health). Taps open Nina where it helps: nina://weigh, nina://measure,
/// nina://check/<id>, nina://progress. The faces are in Shared/UI/WidgetFaces+Coach*.swift.
struct CoachWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetBridge.coachKind, provider: CoachProvider()) { entry in
            CoachWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Coach")
        .description("Today's day type, your 7-day average, trend and pace, the next measurement and your daily checks – tick them right here.")
        .supportedFamilies(families)
    }

    private var families: [WidgetFamily] {
        #if os(watchOS)
        [.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner]
        #else
        [.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #endif
    }
}

struct CoachEntry: TimelineEntry {
    let date: Date
    let shown: CoachSnapshot.Shown
    /// The app hasn't written a coach snapshot yet (installed, not opened since).
    let isEmpty: Bool
    /// How much the widget matters then (Smart Stack: the weigh-in, a measurement day, evening checks).
    var relevance: TimelineEntryRelevance? = nil
}

struct CoachProvider: TimelineProvider {
    func placeholder(in context: Context) -> CoachEntry {
        CoachEntry(date: Date(), shown: CoachSnapshot.placeholderShown, isEmpty: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (CoachEntry) -> Void) {
        let now = Date()
        guard !context.isPreview, let snapshot = WidgetBridge.readCoach() else {
            completion(CoachEntry(date: now, shown: CoachSnapshot.placeholderShown, isEmpty: !context.isPreview))
            return
        }
        completion(CoachEntry(date: now, shown: snapshot.applying(WidgetBridge.pendingActions(now: now)).shown(at: now), isEmpty: false))
    }

    /// The app reloads the timeline whenever the coach data changes. In between, the weigh-in
    /// leaves at the morning cutoff and the next diary day starts with its own day type and
    /// checks (`CoachSnapshot.timeline`).
    func getTimeline(in context: Context, completion: @escaping (Timeline<CoachEntry>) -> Void) {
        let now = Date()
        guard let snapshot = WidgetBridge.readCoach() else {
            let entry = CoachEntry(date: now, shown: CoachSnapshot.placeholderShown, isEmpty: true)
            completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(3600))))
            return
        }
        // Ticks made on a widget that the app hasn't applied yet show as done (WidgetActions.swift).
        let coach = snapshot.applying(WidgetBridge.pendingActions(now: now))
        let extra = WidgetRelevance.coachBoundaries(around: now, snapshot: coach)
        let entries = coach.timeline(now: now, adding: extra).map { (point: CoachSnapshot.TimelinePoint) -> CoachEntry in
            let score = WidgetRelevance.coach(at: point.date, snapshot: coach)
            return CoachEntry(date: point.date, shown: point.shown, isEmpty: false,
                              relevance: TimelineEntryRelevance(score: score.score, duration: score.duration(from: point.date)))
        }
        completion(Timeline(entries: entries, policy: .after(coach.nextReload(after: now))))
    }
}

struct CoachWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: CoachEntry

    /// What a tap on the widget opens (the lines of the medium and large widgets have their own).
    private var primaryURL: URL {
        entry.isEmpty ? WidgetFace.url("today") : CoachFaceText(shown: entry.shown).primaryURL
    }

    var body: some View {
        #if os(watchOS)
        if family == .accessoryCorner {
            CoachCornerView(entry: entry, isFullColor: renderingMode == .fullColor)
                .widgetURL(primaryURL)
        } else {
            face
        }
        #else
        face
        #endif
    }

    private var face: some View {
        CoachFace(shown: entry.shown, family: WidgetFaceFamily(family), mode: WidgetFaceMode(renderingMode), isEmpty: entry.isEmpty)
            .widgetURL(primaryURL)
    }
}

#if os(watchOS)
/// The watch's corner: the checks ("2/4") on the curve with a gauge along the edge; else the
/// weigh-in, a measurement due or the day type, with the status word.
private struct CoachCornerView: View {
    let entry: CoachEntry
    let isFullColor: Bool

    private var shown: CoachSnapshot.Shown { entry.shown }

    private var curved: String {
        if entry.isEmpty { return "Coach" }
        switch shown.glance {
        case .empty: return "Coach"
        case .paused: return "Paused"
        case .weighIn: return "Weigh in"
        case .checks(let handled, let total): return "\(handled)/\(total)"
        case .measure: return shown.measurement?.title ?? "Measure"
        case .dayType: return shown.dayType?.name ?? "Coach"
        }
    }

    var body: some View {
        Text(curved)
            .widgetCurvesContent()
            .widgetLabel {
                label
            }
            .accessibilityLabel(shown.glanceSpoken)
    }

    @ViewBuilder
    private var label: some View {
        if case .checks(let handled, let total) = shown.glance, total > 0 {
            let gauge = Gauge(value: Double(handled) / Double(total)) { Text("Checks") }
            if isFullColor {
                gauge.tint(NinaColor.lime)
            } else {
                gauge.widgetAccentable()
            }
        } else {
            Text(PaceSymbol.shortWord(shown.weight?.word) ?? "Nina")
        }
    }
}
#endif
