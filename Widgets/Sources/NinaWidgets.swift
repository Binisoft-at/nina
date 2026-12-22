import WidgetKit
import SwiftUI
import NinaCore

/// Today's numbers on the Home Screen, Lock Screen and watch face. Widgets only read the small
/// snapshots the app writes to the shared App Group (WidgetBridge) – never the diary itself.
/// The same source builds the iPhone widget extension and the watch complications: Today, Coach
/// and Nutrient on both; Water, Week, Quick Log and the controls (Control Center, Lock Screen,
/// Action button) on the iPhone; the Log and Water launchers on the watch. The faces themselves
/// are plain views in Shared/UI/WidgetFaces*.swift (the app shows them on
/// `-Demo -DemoScreen widgets`). Buttons on the iPhone's faces run intents the app
/// applies (Shared/Store/WidgetActions.swift); a tap that waits for the app is drawn as done
/// (`TodaySnapshot.applying`).
@main
struct NinaWidgets: WidgetBundle {
    var body: some Widget {
        #if os(iOS)
        TodayWidget()
        WaterWidget()
        CoachWidget()
        NutrientWidget()
        WeekWidget()
        QuickLogWidget()
        NinaControlsBundle().body
        #else
        TodayWidget()
        CoachWidget()
        NutrientWidget()
        WatchLogLauncher()
        WatchWaterComplication()
        #endif
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: TodaySnapshot
    /// The coach's next open check at that moment (iPhone); nil without one.
    var nextCheck: CoachSnapshot.Check? = nil
    /// The coach's morning weigh-in is open then (iPhone); nil when the coach doesn't say.
    var weighIn: Bool? = nil
    /// Undo for a food just logged from a widget, while it lasts.
    var undo: WidgetUndoOffer? = nil
    /// Nothing written by the app yet (installed, not opened since).
    var isEmpty = false
    /// How much the widget matters then (Smart Stack).
    var relevance: TimelineEntryRelevance? = nil
}

/// Today's snapshot as the widgets draw it: the app's file with the taps that wait for the app,
/// the coach's checks with theirs, the last change made from a widget (for Undo). Read once per
/// timeline.
struct TodayWidgetData {
    let snapshot: TodaySnapshot
    let coach: CoachSnapshot?
    let pending: [WidgetAction]
    let last: LastExternalAction?
    let isEmpty: Bool

    static func read(now: Date = Date()) -> TodayWidgetData {
        let pending = WidgetBridge.pendingActions(now: now)
        let last = WidgetBridge.lastAction()
        let stored = WidgetBridge.read()
        var base = stored ?? TodaySnapshot.placeholder
        // A file of an earlier day (Nina hasn't run since the day started): today's empty day, so
        // a tap that waits for the app shows on it (taps count on their own day only).
        let today = base.today(now: now)
        if stored != nil, base.day < today.rawValue {
            base = base.current(today: today)
        }
        let snapshot = base.applying(pending, last: last)
        // The watch writes its own coach.json too (round 7), so its Today complication shows the
        // next check and the weigh-in as well.
        let coach = WidgetBridge.readCoach()?.applying(pending)
        return TodayWidgetData(snapshot: snapshot, coach: coach, pending: pending, last: last, isEmpty: stored == nil)
    }

    /// The entry for `date`, showing `shown` (the snapshot as it is then).
    func entry(at date: Date, showing shown: TodaySnapshot) -> TodayEntry {
        let coachShown = coach.map { $0.shown(at: date) }
        let active = coachShown.map { $0.isSetUp && !$0.isOutdated && !$0.isPaused } ?? false
        let score = WidgetRelevance.today(at: date, snapshot: shown)
        return TodayEntry(date: date, snapshot: shown, nextCheck: active ? coachShown?.openChecks.first : nil,
                          weighIn: active ? coachShown?.needsWeighIn : nil,
                          undo: WidgetUndoOffer.current(at: date, day: shown.day, pending: pending, last: last),
                          isEmpty: isEmpty,
                          relevance: isEmpty ? nil : TimelineEntryRelevance(score: score.score, duration: score.duration(from: date)))
    }

    /// The moments the widget should redraw by itself besides the snapshot's own (planned times,
    /// the day start): relevance changes, the end of the Undo, the top of every hour (the meal of
    /// the hour moves on), the coach's weigh-in cutoff.
    func extraMoments(after now: Date) -> [Date] {
        var dates = WidgetRelevance.todayBoundaries(around: now, snapshot: snapshot)
        if let undo = WidgetUndoOffer.current(at: now, day: snapshot.day, pending: pending, last: last) {
            dates.append(undo.until)
        }
        dates += coach?.days.compactMap(\.weighInUntil) ?? []
        let calendar = Calendar.current
        if let hour = calendar.dateInterval(of: .hour, for: now)?.end {
            for step in 0..<24 {
                if let date = calendar.date(byAdding: .hour, value: step, to: hour) { dates.append(date) }
            }
        }
        return dates
    }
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
        let data = TodayWidgetData.read(now: now)
        completion(data.entry(at: now, showing: data.snapshot.current(now: now)))
    }

    /// The app reloads timelines when the numbers change (and when the coach's next open check
    /// changes). In between, the "next planned" line moves on at each planned time, the day
    /// changes when the diary's day starts (Settings → Day starts at), not at midnight
    /// (`TodaySnapshot.timeline`), and the next thing, the Undo and the Smart Stack relevance
    /// follow the clock.
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date()
        let data = TodayWidgetData.read(now: now)
        let points = data.snapshot.timeline(now: now, adding: data.extraMoments(after: now))
        let entries = points.map { (point: TodaySnapshot.TimelinePoint) -> TodayEntry in
            data.entry(at: point.date, showing: point.snapshot)
        }
        let reload = data.snapshot.nextDayStart(after: now).addingTimeInterval(60)
        completion(Timeline(entries: entries, policy: .after(reload)))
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
        .description("Calories left with today's day type, your priorities, water and the next thing – log your usual, confirm planned food or add a glass with one tap.")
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

extension WidgetFaceFamily {
    /// The face for a widget family (the watch's corner has its own face below).
    init(_ family: WidgetFamily) {
        switch family {
        case .accessoryCircular: self = .circular
        case .accessoryRectangular: self = .rectangular
        case .accessoryInline: self = .inline
        default:
            #if os(iOS)
            if family == .systemMedium {
                self = .medium
            } else if family == .systemLarge {
                self = .large
            } else {
                self = .small
            }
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
    /// False in StandBy and on iOS 26's clear glass: the forest background isn't there.
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: TodayEntry

    private var snapshot: TodaySnapshot { entry.snapshot }
    private var faceFamily: WidgetFaceFamily { WidgetFaceFamily(family) }

    var body: some View {
        #if os(watchOS)
        if family == .accessoryCorner {
            corner
                .widgetURL(addURL)
        } else {
            face
        }
        #else
        face
        #endif
    }

    private var face: some View {
        TodayFace(snapshot: snapshot, family: faceFamily, mode: WidgetFaceMode(renderingMode), nextCheck: entry.nextCheck,
                  weighIn: entry.weighIn, undo: entry.undo, date: entry.date,
                  surface: showsBackground ? NinaColor.forest : nil, isEmpty: entry.isEmpty)
            .widgetURL(url)
    }

    /// Where a tap outside the buttons goes: Log Food on the meal of the hour (small, circular),
    /// Today (the others).
    private var url: URL {
        guard !entry.isEmpty else { return WidgetFace.url("today") }
        switch faceFamily {
        case .small, .circular: return addURL
        case .medium, .large, .rectangular, .inline: return WidgetFace.url("today")
        }
    }

    private var addURL: URL {
        WidgetFace.ninaURL(snapshot.addLink(at: entry.date))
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
