import SwiftUI
import SwiftData
import CoreData
import BinisoftKit
import NinaCore

/// The watch app syncs on its own through the app's iCloud container (same store code as the phone)
/// and feeds the complications through the watch's App Group snapshot. The iPhone also sends its
/// snapshot device to device (`WatchPhoneLink`), so the face follows what is logged on the iPhone
/// or the Mac while this app isn't running. Its screen is three pages the Digital Crown scrolls
/// through – Today, Log and Coach (`WatchHomeView`). nina:// links (complications, Shortcuts) open
/// the matching page or write right away (`WatchModel.open`).
@main
struct NinaWatchApp: App {
    @State private var model: WatchModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppLog.bootstrap(appName: AppInfo.name)
        let opened = Persistence.shared
        let model = WatchModel(container: opened.container, mode: opened.mode)
        _model = State(initialValue: model)
        WatchModel.current = model
        WatchPhoneLink.activate()
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                WatchHomeView()
            }
            // The page titles ("Coach", "Log") and back chevrons follow the watch's AccentColor
            // asset, which is the mint #8DDDC0 (4.60 : 1 on forest). A `.tint` here would fill the
            // toolbar's glass buttons with it instead (and hide the + on Today).
            .environment(model)
            .modifier(WatchDemoLook(demo: model.demo))
            .onOpenURL { (url: URL) in
                model.open(url)
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active {
                    model.becameActive()
                } else {
                    model.wentInactive()
                }
            }
        }
        .modelContainer(model.container)
        // The iPhone's snapshot arrived while the app wasn't running: write it for the face, then
        // the system suspends the app again.
        .backgroundTask(.watchConnectivity) {
            await WatchPhoneLink.finishPendingTransfers()
        }
    }
}

/// The watch's pages, top to bottom: the Digital Crown scrolls from one to the next. Log sits right
/// under Today – logging is the most common thing done on the wrist.
enum WatchPage: String, Hashable, CaseIterable, Sendable {
    /// The rings with what's left, Up next and the priorities.
    case today
    /// Dictation, saved meals, recent foods, planned meals and today's entries.
    case log
    /// The checks as tiles, the weigh-in and the pace (with a set-up coach plan).
    case coach
}

/// State for the watch: settings, the food library and logging with haptics and a short Undo.
/// Plans are made on the iPhone, iPad or Mac (they reach the watch through iCloud), so the watch
/// never creates planned meals itself.
@MainActor
@Observable
final class WatchModel {
    let container: ModelContainer
    /// `-Demo -DemoScreen <name>[:aod|:ax|:workout]` (CI screenshots): only with the demo store.
    let demo: WatchDemoScreen?
    /// iCloud sync on this watch (nil when the store doesn't sync: demo, local, in memory).
    let sync: SyncMonitor?
    /// The page on screen. Logging from the Log page moves to Today (`showToday`), where the ring
    /// shows the new "left" number and the Undo. Back to Today after a break (`WatchReturn`).
    var page: WatchPage
    /// A screen pushed over the pages (day types, weigh-in, tape, a food's amount, dictation).
    var route: WatchRoute?
    /// The meal the Log page opens on when something chose it (Up next's "Log Lunch", a link),
    /// and when; the Log page decides how long that choice holds.
    var logMeal: String?
    var logMealPickedAt: Date?
    /// The foods for the Log screen: built the first time it opens (`prepareLibrary`) or a few
    /// seconds after the app comes to the front (`warmUpLibrary`) – the Today page doesn't need it.
    private(set) var library: FoodLibrary? = nil
    private(set) var settings: NinaSettings
    /// The day the pages show: set on every refresh, so it moves on to a new day when the
    /// app comes back after midnight (settings alone don't change then).
    private(set) var homeDay: DayKey
    /// Bumped on every refresh.
    private(set) var dataVersion = 0
    /// What the home day's budget gains from activity (kcal): the iPhone's active energy from Apple
    /// Health times "Add to my budget", as on the iPhone (`WatchPhoneLink.activeEnergy`). Never
    /// stored in the synced store.
    private(set) var activityBonus: Double
    /// The last write the pages offer to undo for a few seconds (`WatchModel+Coach`).
    var undo: WatchUndo?
    /// The coach for the home day; nil without a set-up plan (`reloadCoachIfChanged`).
    var coach: WatchCoachData?
    /// The tape records while the weekly tape is open (`openMeasure`).
    var tapeRecords: [BodyTapeRecord] = []
    /// Today's one next thing (`WatchModel+NextUp`); nil before the first look and for a day
    /// other than today.
    var nextUp: NextUp.Item?
    /// The workout the iPhone found that Up next asks about ("Tennis workout found").
    var workoutOffer: WatchSnapshotRelay.PhoneCoach.Workout?
    /// Bumped when a write reaches a goal (protein, fiber, water): the ring celebrates once.
    var celebration = 0
    /// The first launch with iCloud: nothing has arrived yet ("Getting your diary from iCloud…"),
    /// until the profile is in, the first sync finished or a minute passed.
    var isAwaitingFirstImport: Bool
    /// The Log screen is on screen: refreshes keep the library current right away.
    @ObservationIgnored var logIsVisible = false
    /// What the coach was last loaded from (`WatchCoachToken`).
    @ObservationIgnored var coachToken: WatchCoachToken?
    /// When the app left the front (wrist down, another app): back to Today after a break.
    @ObservationIgnored var inactiveSince: Date?
    /// The usual meals Up next last read, with what they were read for (day, data, quarter hour).
    @ObservationIgnored var usualCache: (key: String, usual: [String: NextUp.Usual])?
    /// The demo's made-up workout (`today:workout`).
    @ObservationIgnored var demoWorkout: WatchSnapshotRelay.PhoneCoach.Workout?
    @ObservationIgnored var demoApplied = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var derivedTask: Task<Void, Never>?
    @ObservationIgnored private var warmUpTask: Task<Void, Never>?
    /// A change came from iCloud since the last refresh (its snapshot isn't written yet).
    @ObservationIgnored private var pendingRemote = false
    /// The next look at the coach reads it whatever its token says: a change from iCloud can edit
    /// an older record (a check opened again on the iPhone before the last tick here), which the
    /// token's counts and newest dates don't see.
    @ObservationIgnored private var coachReloadPending = false
    /// Saves of the main context and saves through NinaStore since the last refresh: a save that
    /// didn't go through NinaStore (which writes the snapshot itself) has the refresh write it.
    @ObservationIgnored private var contextSaves = 0
    @ObservationIgnored private var storeSaves = 0
    @ObservationIgnored private var libraryIsStale = false
    @ObservationIgnored private var isPreparingLibrary = false
    @ObservationIgnored private var libraryWarmedUp = false

    init(container: ModelContainer, mode: StorageMode? = nil, launch: LaunchOptions = .current) {
        self.container = container
        let demo = launch.isDemo ? WatchDemoScreen.parse(launch.screen) : nil
        self.demo = demo
        page = demo.flatMap { WatchPage(rawValue: $0.page) } ?? .today
        let store = NinaStore(context: container.mainContext)
        let settings = store.settings
        self.settings = settings
        let day = settings.today()
        homeDay = day
        activityBonus = WatchPhoneLink.activeEnergy(on: day) * settings.activityBonusShare
        var awaiting = false
        if let mode, mode.isSynced {
            let monitor = SyncMonitor(mode: mode, appName: AppInfo.name)
            sync = monitor
            awaiting = store.profile() == nil
            Task { await monitor.refreshAccount() }
        } else {
            sync = nil
        }
        isAwaitingFirstImport = awaiting
        if awaiting {
            // Never longer than a minute: a new watch without anything in iCloud starts empty.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(60))
                self?.isAwaitingFirstImport = false
            }
        }
        // A save on the watch: its snapshot is already written (NinaStore.save); the rest follows
        // after the tap.
        observers.append(NotificationCenter.default.addObserver(forName: .ninaDataChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                WatchLinkLocalChange.record()
                self?.storeSaves += 1
                self?.scheduleRefresh(remote: false)
            }
        })
        // Any save of this watch's main context (also one that didn't go through NinaStore), so a
        // save refreshes even where the store's own notification for it is filtered (`RemoteChanges`).
        observers.append(NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: container.mainContext,
                                                                queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.contextSaves += 1
                self?.scheduleRefresh(remote: false)
            }
        })
        // Changes from the iPhone, iPad or Mac arriving through iCloud while the app runs: new
        // targets, day types, plans, and the numbers for the face (`RemoteChanges`, SYNC-8).
        observers.append(NotificationCenter.default.addObserver(forName: .ninaRemoteChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh(remote: true) }
        })
        // A message from the iPhone (its snapshot is already written): the coach's status line,
        // the weigh-in tile, the workout and the activity bonus follow.
        observers.append(NotificationCenter.default.addObserver(forName: .ninaWatchPhoneMessage, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh(remote: false) }
        })
    }

    var store: NinaStore { NinaStore(context: container.mainContext) }
    var today: DayKey { settings.today() }

    /// Back to the Today page after logging (the ring shows the new number, the Undo sits below).
    func showToday() {
        route = nil
        page = .today
    }

    /// The Log page on `meal` (nil or a meal the settings don't have: the meal of the hour, so an
    /// earlier pick doesn't linger), as Up next's "Log Lunch", the + button or a link asks.
    func openLog(meal: String?) {
        if let meal, settings.meals.contains(where: { $0.id == meal }) {
            logMeal = meal
            logMealPickedAt = clock()
        } else {
            logMeal = nil
            logMealPickedAt = nil
        }
        route = nil
        page = .log
    }

    // MARK: Refresh

    /// Coalesces saves and imports into one refresh, after the tap that caused it.
    func scheduleRefresh(remote: Bool) {
        if remote { pendingRemote = true }
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(remote ? 600 : 150))
            guard !Task.isCancelled, let self else { return }
            let fromICloud = self.pendingRemote
            let publish = fromICloud || self.contextSaves > self.storeSaves
            self.pendingRemote = false
            self.contextSaves = 0
            self.storeSaves = 0
            self.refresh(publish: publish, forceCoach: fromICloud)
        }
    }

    /// The app came to the front: a new day may have started; after a break of 8 minutes or more
    /// the pages start on Today again (not while a screen like the weigh-in is open).
    func becameActive() {
        let now = Date()
        if demo == nil, WatchReturn.resetsToToday(inactiveSince: inactiveSince, now: now, screenIsOpen: route != nil) {
            page = .today
        }
        inactiveSince = nil
        refreshTask?.cancel()
        let fromICloud = pendingRemote
        pendingRemote = false
        contextSaves = 0
        storeSaves = 0
        refresh(publish: true, forceCoach: fromICloud)
        warmUpLibrary()
    }

    /// The app left the front (wrist down, Always On, another app).
    func wentInactive() {
        if inactiveSince == nil { inactiveSince = Date() }
        warmUpTask?.cancel()
    }

    /// Settings, the coach and Up next (`refreshDerived`), the library when the Log screen needs
    /// it, and – after an import or at activation – the complications' snapshot. `forceCoach`: a
    /// change from iCloud – the coach is read again whatever its token says.
    func refresh(publish: Bool = true, forceCoach: Bool = false) {
        let store = self.store
        let newSettings = store.settings
        if newSettings != settings { settings = newSettings }
        let day = newSettings.today()
        if day != homeDay { homeDay = day }
        let activeEnergy = WatchPhoneLink.activeEnergy(on: day)
        let bonus = activeEnergy * newSettings.activityBonusShare
        if bonus != activityBonus { activityBonus = bonus }
        dataVersion += 1
        if isAwaitingFirstImport, store.profile() != nil { isAwaitingFirstImport = false }
        if library != nil {
            if logIsVisible { rebuildLibrary() } else { libraryIsStale = true }
        } else if isPreparingLibrary {
            // The first build read the store before this change: build again once it is in.
            libraryIsStale = true
        }
        if publish { publishSnapshot(store: store, activeEnergy: activeEnergy) }
        scheduleDerived(forceCoach: forceCoach)
    }

    /// The coach (only when what it rests on changed) and Up next, 200 ms after the last refresh.
    /// A forced coach read stays asked for when a later call replaces this one.
    func scheduleDerived(forceCoach: Bool = false) {
        if forceCoach { coachReloadPending = true }
        derivedTask?.cancel()
        derivedTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, let self else { return }
            self.refreshDerived()
        }
    }

    /// The coach and Up next now (the pages' clock calls it every minute while the screen is up).
    func refreshDerived(forceCoach: Bool = false) {
        let force = forceCoach || coachReloadPending
        coachReloadPending = false
        reloadCoachIfChanged(force: force)
        updateNextUp()
        applyDemoRouteOnce()
    }

    /// The complications' snapshot from this watch's store, with the iPhone's active energy for the
    /// activity bonus (`WatchPhoneLink.activeEnergy`) – unless the iPhone sent fresher numbers and
    /// this store hasn't caught up with them yet (`WatchSnapshotRelay.acceptsOwn`).
    private func publishSnapshot(store: NinaStore, activeEnergy: Double) {
        let snapshot = store.todaySnapshot(activityBonus: activeEnergy)
        guard let day = DayKey(snapshot.day) else { return }
        let freshness = store.watchLinkFreshness(on: day)
        guard WatchSnapshotRelay.acceptsOwn(day: snapshot.day, freshness: freshness, phone: WatchPhoneLink.lastPhoneMark) else { return }
        WidgetBridge.publish(snapshot)
    }

    // MARK: Food library

    /// The Log screen appeared: builds the library the first time, or brings it up to date. The
    /// store is read on the main actor; the bundled catalog is decoded and the search index built
    /// off the main thread (`FoodLibrary.rebuildInBackground`). The Log screen gets the library
    /// once its index is in, so dictation never matches against an empty one.
    func prepareLibrary() async {
        if library != nil {
            if libraryIsStale { rebuildLibrary() }
            return
        }
        guard !isPreparingLibrary else {
            // Built by someone else right now (the warm-up): wait for it.
            while isPreparingLibrary, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }
            return
        }
        isPreparingLibrary = true
        libraryIsStale = false
        let made = FoodLibrary()
        made.rebuildInBackground(context: container.mainContext, language: settings.language)
        await made.ready()
        library = made
        isPreparingLibrary = false
        if libraryIsStale { rebuildLibrary() }
    }

    /// Once per launch, two seconds after the app comes to the front, the library is built in the
    /// background, so the Log page and Up next's usual food are ready when they're wanted – not
    /// in Low Power Mode (then it waits for the Log page) and not in the demo.
    private func warmUpLibrary() {
        guard !libraryWarmedUp, library == nil, demo == nil, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        warmUpTask?.cancel()
        warmUpTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.libraryWarmedUp = true
            await self.prepareLibrary()
        }
    }

    /// Brings the library up to date; the Log screen shows the new foods once the index is in.
    private func rebuildLibrary() {
        library?.rebuildInBackground(context: container.mainContext, language: settings.language)
        libraryIsStale = false
    }

    // MARK: Logging (each with a short Undo)
    // Each lands as the store's today sees it (`NinaStore.logStatus`): eaten on today, planned should
    // the watch's day still be ahead of it (a day start changed on the iPhone) – never eaten early.
    // A write that reaches a goal (protein, fiber, water) says so, with the goal haptic and the
    // ring's one celebration (`GoalCrossing`); going over the energy budget never does.

    func log(_ record: FoodRecord, amount: AmountText, meal: String) {
        let before = goalTotals()
        let entry = store.log(record, amount: amount, day: today, meal: meal, status: store.logStatus(on: today), source: "watch",
                              language: settings.language)
        offerAdded([entry], name: entry.displayName, reached: reachedGoals(since: before))
    }

    /// Logs the dictated lines found (NinaStore+Diary: a saved meal still planned there is eaten as
    /// planned); lines not found are named in the Undo bar. One Undo takes it all back. Returns
    /// what was logged (Siri says it, `WatchIntents`).
    @discardableResult
    func logMatches(_ matches: [QuickMatch], meal: String) -> QuickLogResult {
        let before = goalTotals()
        let logged = store.logQuickMatches(matches, day: today, meal: meal, source: "watch", language: settings.language)
        guard !logged.isEmpty else {
            WatchHaptics.play(.success)
            return logged
        }
        let reached = reachedGoals(since: before)
        WatchHaptics.play(reached.isEmpty ? .success : .goal)
        let missing = matches.filter { !$0.isResolved }.map { QuickAddOutcome.missingName($0.item) }
        let message = QuickAddOutcome.message(names: logged.names, plansEaten: logged.plans.count,
                                              plansResized: logged.plansResized, verb: "Added", destination: "",
                                              energy: Fmt.energy(logged.energy), missing: missing)
        let created = logged.created
        let plans = logged.plans
        offerUndo(goalMessage(reached, message), symbol: reached.isEmpty ? "checkmark.circle.fill" : "star.fill") { [weak self] in
            for plan in plans.reversed() { self?.store.undo(plan) }
            self?.store.purge(created)
        }
        return logged
    }

    func logRecipe(_ recipe: Recipe, meal: String) {
        // Planned there already (a routine): eaten as planned, not logged twice.
        let planned = recipe.recipeKind == .meal ? store.plannedCopy(of: recipe.uuid, on: today, meal: meal) : []
        guard planned.isEmpty else {
            recipe.lastUsedAt = Date()
            confirm(planned)
            return
        }
        let before = goalTotals()
        let entries = store.logRecipe(recipe, day: today, meal: meal, status: store.logStatus(on: today), source: "watch",
                                      language: settings.language)
        offerAdded(entries, name: recipe.displayName, reached: reachedGoals(since: before))
    }

    func addWater(_ milliliters: Double) {
        let before = goalTotals()
        let log = store.addWater(milliliters, day: today)
        let reached = reachedGoals(since: before)
        WatchHaptics.play(reached.isEmpty ? .water : .goal)
        offerUndo(goalMessage(reached, "+\(Fmt.milliliters(milliliters)) water"), symbol: reached.isEmpty ? "drop.fill" : "star.fill") { [weak self] in
            self?.store.purge([log])
        }
    }

    func quick(_ kilocalories: Double, meal: String) {
        let entry = store.logQuick(name: "Quick entry", nutrients: NutrientValues([.energy: kilocalories, .protein: 0, .carbs: 0, .fat: 0]),
                                   day: today, meal: meal, status: store.logStatus(on: today), source: "watch")
        offerAdded([entry], name: entry.displayName, reached: [])
    }

    /// A meal's planned foods → eaten in one tap; Undo puts them back exactly as they were
    /// (planned, at their times, a routine's still untouched – NinaStore+Diary).
    func confirm(_ entries: [LogEntry]) {
        let planned = entries.filter { !$0.isEaten }
        guard !planned.isEmpty else { return }
        let before = goalTotals()
        let energy = planned.map(\.energy).reduce(0, +)
        let change = store.eat(planned)
        let reached = reachedGoals(since: before)
        WatchHaptics.play(reached.isEmpty ? .success : .goal)
        offerUndo(goalMessage(reached, "Eaten · \(Fmt.energy(energy))"), symbol: reached.isEmpty ? "checkmark.circle.fill" : "star.fill") { [weak self] in
            self?.store.undo(change)
        }
    }

    /// Swipe to delete: to Recently Deleted, with Undo.
    func delete(_ entry: LogEntry) {
        let name = entry.displayName
        let trashed = store.trash([entry])
        WatchHaptics.play(.click)
        offerUndo("Deleted \u{201C}\(name)\u{201D}", symbol: "trash.fill") { [weak self] in
            self?.store.restore(trashed)
        }
    }

    /// "Added Skyr · 180 kcal · 710 left" (or "Protein goal reached · Added Skyr · 180 kcal");
    /// Undo deletes what was just added.
    private func offerAdded(_ entries: [LogEntry], name: String, reached: [Nutrient]) {
        WatchHaptics.play(reached.isEmpty ? .success : .goal)
        let energy = entries.map(\.energy).reduce(0, +)
        // What's left after it, for food eaten today (`WatchModel+Log`); a goal reached says that instead.
        let left = reached.isEmpty && !entries.isEmpty && entries.allSatisfy(\.isEaten) ? " · \(leftNote())" : ""
        offerUndo(goalMessage(reached, "Added \(name) · \(Fmt.energy(energy))\(left)"),
                  symbol: reached.isEmpty ? "checkmark.circle.fill" : "star.fill") { [weak self] in
            self?.store.purge(entries)
        }
    }

    // MARK: Goals reached

    /// Today's eaten totals and water, before a write.
    private func goalTotals() -> (eaten: NutrientValues, water: Double) {
        let store = self.store
        let day = today
        let eaten = NutrientValues.sum(store.entries(on: day).filter(\.isEaten).map(\.values))
        return (eaten, store.water(on: day).map(\.amount).reduce(0, +))
    }

    /// The goals the write since `before` reached; the ring celebrates once when there are any.
    private func reachedGoals(since before: (eaten: NutrientValues, water: Double)) -> [Nutrient] {
        let after = goalTotals()
        let reached = GoalCrossing.crossed(before: before.eaten, after: after.eaten, water: (before.water, after.water),
                                           targets: settings.targets(for: today), focus: settings.focus)
        if !reached.isEmpty { celebration += 1 }
        return reached
    }

    /// "Protein goal reached · Added Skyr · 180 kcal".
    private func goalMessage(_ reached: [Nutrient], _ message: String) -> String {
        guard let goal = GoalCrossing.message(reached) else { return message }
        return "\(goal) · \(message)"
    }
}

extension WatchModel {
    /// The running model, for App Intents and the like (set when the app starts).
    static weak var current: WatchModel?
}

/// Haptics without importing WatchKit everywhere.
enum WKHaptics {
    static func success() {
        WatchHaptics.play(.success)
    }

    static func click() {
        WatchHaptics.play(.click)
    }
}

/// The demo screens' look: dimmed as with the wrist down (`:aod`, with the weights hidden as the
/// watch hides `privacySensitive` views then), a large text size (`:ax`).
struct WatchDemoLook: ViewModifier {
    let demo: WatchDemoScreen?

    @ViewBuilder
    func body(content: Content) -> some View {
        switch (demo?.isDimmed ?? false, demo?.largeText ?? false) {
        case (true, true):
            content
                .environment(\.isLuminanceReduced, true)
                .redacted(reason: .privacy)
                .dynamicTypeSize(.accessibility2)
        case (true, false):
            content
                .environment(\.isLuminanceReduced, true)
                .redacted(reason: .privacy)
        case (false, true):
            content.dynamicTypeSize(.accessibility2)
        case (false, false):
            content
        }
    }
}
