#if os(iOS)
import WidgetKit
import SwiftUI
import NinaCore

/// The coach on the Home Screen and the Lock Screen: the day type with its kcal, the 7-day
/// average with the pace gauge and the status words, the weigh-in while it is open, the next body
/// measurement and the open daily checks. It reads only the small snapshot the app writes to the
/// App Group (`WidgetBridge.readCoach`, `CoachSnapshot`) – never the diary – and moves past the
/// morning cutoff and into the next day on its own. Taps open Nina where it helps (the widget
/// never writes the diary itself): nina://weigh, nina://measure, nina://check/<id> (ticks it in
/// Nina, with Undo), nina://progress (iPhone only). The faces are in Shared/UI/WidgetFaces+Coach.swift.
struct CoachWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetBridge.coachKind, provider: CoachProvider()) { entry in
            CoachWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Coach")
        .description("Today's day type, your 7-day average and pace, the next measurement and the checks still open.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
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

    /// What a tap on the widget opens (the rows of the medium widget have their own links).
    private var primaryURL: URL {
        entry.isEmpty ? WidgetFace.url("today") : CoachFaceText(shown: entry.shown).primaryURL
    }

    var body: some View {
        CoachFace(shown: entry.shown, family: WidgetFaceFamily(family), mode: WidgetFaceMode(renderingMode), isEmpty: entry.isEmpty)
            .widgetURL(primaryURL)
    }
}
#endif
