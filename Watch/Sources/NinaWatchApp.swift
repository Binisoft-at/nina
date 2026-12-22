import SwiftUI
import SwiftData
import CoreData
import BinisoftKit
import NinaCore

/// The watch app syncs on its own through the app's iCloud container (same store code as the phone)
/// and feeds the complications through the watch's App Group snapshot. The iPhone also sends its
/// snapshot device to device (`WatchPhoneLink`), so the face follows what is logged on the iPhone
/// or the Mac while this app isn't running. Its screen is three pages the Digital Crown scrolls
/// through – Today, Coach and Log (`WatchHomeView`).
@main
struct NinaWatchApp: App {
    @State private var model: WatchModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppLog.bootstrap(appName: AppInfo.name)
        let opened = Persistence.shared
        _model = State(initialValue: WatchModel(container: opened.container))
        WatchPhoneLink.activate()
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                WatchHomeView()
            }
            // The page titles ("Coach", "Log") and back chevrons follow the watch's AccentColor
            // asset, which is lime (5.13 : 1 on forest). A `.tint` here would fill the toolbar's
            // glass buttons with lime instead (and hide the + on Today).
            .environment(model)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { model.becameActive() }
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

/// The watch's pages, top to bottom: the Digital Crown scrolls from one to the next.
enum WatchPage: String, Hashable, CaseIterable, Sendable {
    /// What's left, the day type and the priorities.
    case today
    /// The checks as tiles, the weigh-in and the pace (with a set-up coach plan).
    case coach
    /// Dictation, saved meals, recent foods, planned meals and today's entries.
    case log

    /// `-Demo -DemoScreen today|coach|log` (CI screenshots) opens that page – only with the demo
    /// store, like the iPhone's demo screens.
    static func demo(_ launch: LaunchOptions) -> WatchPage? {
        guard launch.isDemo, let screen = launch.screen else { return nil }
        return WatchPage(rawValue: screen)
    }
}

/// State for the watch: settings, the food library and logging with haptics and a short Undo.
/// Plans are made on the iPhone, iPad or Mac (they reach the watch through iCloud), so the watch
/// never creates planned meals itself.
@MainActor
@Observable
final class WatchModel {
    let container: ModelContainer
    /// The page on screen. Logging from the Log page moves to Today (`showToday`), where the ring
    /// shows the new "left" number and the Undo.
    var page: WatchPage = WatchPage.demo(LaunchOptions.current) ?? .today
    /// The foods for the Log screen: built the first time it opens (`prepareLibrary`), not at
    /// launch – the Today page doesn't need it.
    private(set) var library: FoodLibrary? = nil
    private(set) var settings: NinaSettings
    /// The day the pages show: set on every refresh, so it moves on to a new day when the
    /// app comes back after midnight (settings alone don't change then).
    private(set) var homeDay: DayKey
    /// Bumped on every refresh: the coach on the pages reloads on it.
    private(set) var dataVersion = 0
    /// What the home day's budget gains from activity (kcal): the iPhone's active energy from Apple
    /// Health times "Add to my budget", as on the iPhone (`WatchPhoneLink.activeEnergy`). Never
    /// stored in the synced store.
    private(set) var activityBonus: Double
    /// The last write the pages offer to undo for a few seconds (`WatchModel+Coach`).
    var undo: WatchUndo?
    /// The Log screen is on screen: refreshes keep the library current right away.
    @ObservationIgnored var logIsVisible = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    /// A change came from iCloud since the last refresh (its snapshot isn't written yet).
    @ObservationIgnored private var pendingRemote = false
    /// Saves of the main context and saves through NinaStore since the last refresh: a save that
    /// didn't go through NinaStore (which writes the snapshot itself) has the refresh write it.
    @ObservationIgnored private var contextSaves = 0
    @ObservationIgnored private var storeSaves = 0
    @ObservationIgnored private var libraryIsStale = false
    @ObservationIgnored private var isPreparingLibrary = false

    init(container: ModelContainer) {
        self.container = container
        let settings = NinaStore(context: container.mainContext).settings
        self.settings = settings
        let day = settings.today()
        homeDay = day
        activityBonus = WatchPhoneLink.activeEnergy(on: day) * settings.activityBonusShare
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
        // the weigh-in pill and the activity bonus follow.
        observers.append(NotificationCenter.default.addObserver(forName: .ninaWatchPhoneMessage, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh(remote: false) }
        })
    }

    var store: NinaStore { NinaStore(context: container.mainContext) }
    var today: DayKey { settings.today() }

    /// Back to the Today page after logging (the ring shows the new number, the Undo sits below).
    func showToday() {
        page = .today
    }

    // MARK: Refresh

    /// Coalesces saves and imports into one refresh, after the tap that caused it.
    func scheduleRefresh(remote: Bool) {
        if remote { pendingRemote = true }
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(remote ? 600 : 150))
            guard !Task.isCancelled, let self else { return }
            let publish = self.pendingRemote || self.contextSaves > self.storeSaves
            self.pendingRemote = false
            self.contextSaves = 0
            self.storeSaves = 0
            self.refresh(publish: publish)
        }
    }

    /// The app came to the front: a new day may have started.
    func becameActive() {
        refreshTask?.cancel()
        pendingRemote = false
        contextSaves = 0
        storeSaves = 0
        refresh(publish: true)
    }

    /// Settings, the coach (`dataVersion`), the library when the Log screen needs it, and – after
    /// an import or at activation – the complications' snapshot.
    func refresh(publish: Bool = true) {
        let store = self.store
        let newSettings = store.settings
        if newSettings != settings { settings = newSettings }
        let day = newSettings.today()
        if day != homeDay { homeDay = day }
        let activeEnergy = WatchPhoneLink.activeEnergy(on: day)
        let bonus = activeEnergy * newSettings.activityBonusShare
        if bonus != activityBonus { activityBonus = bonus }
        dataVersion += 1
        if library != nil {
            if logIsVisible { rebuildLibrary() } else { libraryIsStale = true }
        } else if isPreparingLibrary {
            // The first build read the store before this change: build again once it is in.
            libraryIsStale = true
        }
        if publish { publishSnapshot(store: store, activeEnergy: activeEnergy) }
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
        guard !isPreparingLibrary else { return }
        isPreparingLibrary = true
        libraryIsStale = false
        let made = FoodLibrary()
        made.rebuildInBackground(context: container.mainContext, language: settings.language)
        await made.ready()
        library = made
        isPreparingLibrary = false
        if libraryIsStale { rebuildLibrary() }
    }

    /// Brings the library up to date; the Log screen shows the new foods once the index is in.
    private func rebuildLibrary() {
        library?.rebuildInBackground(context: container.mainContext, language: settings.language)
        libraryIsStale = false
    }

    // MARK: Logging (each with a short Undo)
    // Each lands as the store's today sees it (`NinaStore.logStatus`): eaten on today, planned should
    // the watch's day still be ahead of it (a day start changed on the iPhone) – never eaten early.

    func log(_ record: FoodRecord, amount: AmountText, meal: String) {
        let entry = store.log(record, amount: amount, day: today, meal: meal, status: store.logStatus(on: today), source: "watch",
                              language: settings.language)
        WKHaptics.success()
        offerAdded([entry], name: entry.displayName)
    }

    /// Logs the dictated lines found (NinaStore+Diary: a saved meal still planned there is eaten as
    /// planned); lines not found are named in the Undo bar. One Undo takes it all back.
    func logMatches(_ matches: [QuickMatch], meal: String) {
        let logged = store.logQuickMatches(matches, day: today, meal: meal, source: "watch", language: settings.language)
        WKHaptics.success()
        guard !logged.isEmpty else { return }
        let missing = matches.filter { !$0.isResolved }.map { QuickAddOutcome.missingName($0.item) }
        let message = QuickAddOutcome.message(names: logged.names, plansEaten: logged.plans.count, verb: "Added", destination: "",
                                              energy: Fmt.energy(logged.energy), missing: missing)
        let created = logged.created
        let plans = logged.plans
        offerUndo(message, symbol: "checkmark.circle.fill") { [weak self] in
            for plan in plans.reversed() { self?.store.undo(plan) }
            self?.store.purge(created)
        }
    }

    func logRecipe(_ recipe: Recipe, meal: String) {
        // Planned there already (a routine): eaten as planned, not logged twice.
        let planned = recipe.recipeKind == .meal ? store.plannedCopy(of: recipe.uuid, on: today, meal: meal) : []
        guard planned.isEmpty else {
            recipe.lastUsedAt = Date()
            confirm(planned)
            return
        }
        let entries = store.logRecipe(recipe, day: today, meal: meal, status: store.logStatus(on: today), source: "watch",
                                      language: settings.language)
        WKHaptics.success()
        offerAdded(entries, name: recipe.displayName)
    }

    func addWater(_ milliliters: Double) {
        let log = store.addWater(milliliters, day: today)
        WKHaptics.click()
        offerUndo("+\(Fmt.milliliters(milliliters)) water", symbol: "drop.fill") { [weak self] in
            self?.store.purge([log])
        }
    }

    func quick(_ kilocalories: Double, meal: String) {
        let entry = store.logQuick(name: "Quick entry", nutrients: NutrientValues([.energy: kilocalories, .protein: 0, .carbs: 0, .fat: 0]),
                                   day: today, meal: meal, status: store.logStatus(on: today), source: "watch")
        WKHaptics.success()
        offerAdded([entry], name: entry.displayName)
    }

    /// A meal's planned foods → eaten in one tap; Undo puts them back exactly as they were
    /// (planned, at their times, a routine's still untouched – NinaStore+Diary).
    func confirm(_ entries: [LogEntry]) {
        let planned = entries.filter { !$0.isEaten }
        guard !planned.isEmpty else { return }
        let energy = planned.map(\.energy).reduce(0, +)
        let change = store.eat(planned)
        WKHaptics.success()
        offerUndo("Eaten · \(Fmt.energy(energy))", symbol: "checkmark.circle.fill") { [weak self] in
            self?.store.undo(change)
        }
    }

    /// Swipe to delete: to Recently Deleted, with Undo.
    func delete(_ entry: LogEntry) {
        let name = entry.displayName
        let trashed = store.trash([entry])
        WKHaptics.click()
        offerUndo("Deleted \u{201C}\(name)\u{201D}", symbol: "trash.fill") { [weak self] in
            self?.store.restore(trashed)
        }
    }

    /// "Added Skyr · 180 kcal"; Undo deletes what was just added.
    private func offerAdded(_ entries: [LogEntry], name: String) {
        let energy = entries.map(\.energy).reduce(0, +)
        offerUndo("Added \(name) · \(Fmt.energy(energy))", symbol: "checkmark.circle.fill") { [weak self] in
            self?.store.purge(entries)
        }
    }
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
