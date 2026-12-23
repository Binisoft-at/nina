import SwiftUI
import SwiftData
import TipKit
import BinisoftKit
import NinaCore

/// The interactive tour: the real diary on a throwaway practice day, with the coach card on top.
/// Each step watches the page and ticks itself off once you've done what it describes. The whole
/// tour runs in chapters (NinaCore `NinaTour.run`): Basics first, with the other chapters on its
/// welcome step; a chapter picked in Settings (`AppModel.tourChapter`) straight away; "What's new"
/// as it comes (TourChapters.swift).
struct TourView: View {
    let steps: [TourStep<NinaTourSnapshot>]
    /// The real app's model: its menu commands are pointed at the practice page meanwhile.
    let host: AppModel
    let onFinish: () -> Void

    @State private var sandbox: AppModel?
    @State private var run: NinaTourRun?

    var body: some View {
        Group {
            if let sandbox, let run {
                // The person's buddy presence (the practice store has its own settings).
                PracticePage(run: run, presence: BuddyPresence.current(host), onFinish: onFinish)
                    .environment(sandbox)
                    .modelContainer(sandbox.container)
                    .modifier(AppChrome(app: sandbox))
            } else {
                ProgressView()
            }
        }
        .onAppear {
            guard sandbox == nil else { return }
            // The chapter Settings asked for counts once.
            let picked: NinaTourRun = NinaTour.run(requested: steps, chapter: host.tourChapter, startAt: host.launch.tourStep)
            host.tourChapter = nil
            run = picked
            AppLog.info("Tour opened: \(picked.chapterID ?? "what's new"), \(picked.steps.count) steps", category: "tour")
            let model = AppModel(container: Persistence.practiceStore(), mode: .demo, isSandbox: true)
            // The screenshots' fixed time of day (nil outside the demo: the clock).
            model.demoMinutes = host.demoMinutes
            sandbox = model
            host.tourModel = model
        }
        .onDisappear { host.tourModel = nil }
    }
}

private struct PracticePage: View {
    let run: NinaTourRun
    /// Nina on the welcome step (compact or full).
    let presence: BuddyPresence
    let onFinish: () -> Void

    @Environment(AppModel.self) private var app
    @Query(filter: #Predicate<LogEntry> { $0.deletedAt == nil }) private var entries: [LogEntry]
    @Query(filter: #Predicate<LogEntry> { $0.deletedAt != nil }) private var trashed: [LogEntry]
    @Query(filter: #Predicate<WaterLog> { $0.deletedAt == nil }) private var water: [WaterLog]
    @Query(filter: #Predicate<DayMark> { $0.deletedAt == nil }) private var marks: [DayMark]
    @Query(filter: #Predicate<BodyMeasurement> { $0.deletedAt == nil }) private var measurements: [BodyMeasurement]
    @Query(filter: #Predicate<WeightEntry> { $0.deletedAt == nil }) private var weights: [WeightEntry]

    var body: some View {
        NavigationStack {
            // Inside the stack, so the coach sits below the navigation bar and the + stays reachable.
            DayView(day: app.today)
                #if os(iOS)
                .modifier(PracticeLogBar())
                #endif
                .modifier(NinaTourCoach(start: run, snapshot: snapshot, presence: presence, onClose: onFinish))
        }
    }

    private var snapshot: NinaTourSnapshot {
        var snapshot = NinaTourSnapshot()
        snapshot.eatenCount = entries.filter(\.isEaten).count
        snapshot.plannedCount = entries.filter(\.isPlanned).count
        snapshot.trashedCount = trashed.count
        snapshot.mealLayout = Dictionary(grouping: entries, by: \.meal)
            .map { "\($0.key):\($0.value.count)" }
            .sorted()
            .joined(separator: "|")
        snapshot.water = water.map(\.amount).reduce(0, +)
        fillCoach(&snapshot)
        switch app.sheet {
        case .create?: snapshot.isCreateOpen = true
        case .addFood?: snapshot.isAddOpen = true
        default: break
        }
        return snapshot
    }

    /// The coach parts of the practice day: today's day type, days planned ahead in the week
    /// strip, ticked checks, weigh-ins and saved measurements.
    private func fillCoach(_ snapshot: inout NinaTourSnapshot) {
        let today = app.today
        let dayTypes: [String: String] = marks.dayTypeMap
        snapshot.dayType = app.settings.plan.dayType(on: today, marks: dayTypes)?.id ?? ""
        snapshot.plannedDayTypes = dayTypes.keys.filter { $0 != today.rawValue }.count
        snapshot.checksDone = marks.filter { $0.markKind == .check && $0.checkState == .done }.count
        snapshot.measureCount = measurements.count
        snapshot.weighIns = weights.count
    }
}

#if os(iOS)
/// The log bar at the bottom of the practice page, as Today has it above the tab bar: the tour's
/// steps point at it ("Tell Nina what you ate", the compact band, Undo), but the practice page has
/// no tab bar to carry it (RootView's `tabViewBottomAccessory`). The same `TodayAccessory` on a
/// glass capsule of the system bar's height; the practice model is a sandbox, so it stays the way
/// in (the kit's toast shows the Undo there) and a tap opens the practice Log Food.
private struct PracticeLogBar: ViewModifier {
    func body(content: Content) -> some View {
        content.safeAreaBar(edge: .bottom) {
            TodayAccessory()
                .frame(height: NinaSpace.hitTarget + NinaSpace.xs)
                .ninaGlass(in: Capsule(), interactive: true)
                .frame(maxWidth: NinaSpace.formWidth)
                .padding(.horizontal, NinaSpace.l)
                .padding(.bottom, NinaSpace.xs)
        }
    }
}
#endif

/// Contextual hints (TipKit). Each shows once until dismissed; Settings → Show Hints Again.
enum NinaTips {
    struct LogTip: Tip {
        var title: Text { Text("Log anything here") }
        var message: Text? { Text("Search about 1,000 foods, scan a barcode, or type \u{201C}2 eggs and a toast\u{201D}.") }
        var image: Image? { Image(systemName: "plus.circle.fill") }
    }

    struct TypeItTip: Tip {
        var title: Text { Text("Type it like a message") }
        var message: Text? { Text("Write everything you ate in one line – \u{201C}200 g Skyr, 1 Banane, Kaffee mit Milch\u{201D} – and log it at once. \(TypeItTip.yesterdayHint)") }
        var image: Image? { Image(systemName: "text.bubble") }

        /// The ring swipes right for the day before; the Mac has a shortcut for it.
        private static var yesterdayHint: String {
            #if os(macOS)
            return "Press \u{2318}[ for yesterday."
            #else
            return "Swipe right on the ring to see yesterday."
            #endif
        }
    }
}
