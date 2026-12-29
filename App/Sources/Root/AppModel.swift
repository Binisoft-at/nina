import SwiftUI
import SwiftData
import CoreData
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// App-wide state shared by all windows: navigation, the selected day, the food library and the
/// actions that show a toast with Undo. The tour's practice page gets its own instance on its own
/// in-memory store (`isSandbox`), so nothing done there touches real data.
@MainActor
@Observable
final class AppModel {
    let container: ModelContainer
    let mode: StorageMode
    let sync: SyncMonitor
    let toasts: ToastCenter
    let launch: LaunchOptions
    let isSandbox: Bool
    let library: FoodLibrary
    let health: HealthService
    /// Nina's day values for Thalia in the shared App Group (Settings → Thalia). Writes only for
    /// the real store – never the demo, the tour's practice page or an in-memory store.
    let thalia: ThaliaDelivery
    /// Nina's nutrition scores for Hera in the shared App Group (Settings → Hera, HeraDelivery.swift);
    /// the same rule as Thalia's.
    let hera: HeraDelivery

    private(set) var settings: NinaSettings
    /// The diary day it is now (Settings → Day starts at). Moves on by itself at the day start,
    /// after sleep or a clock change and when the app comes back (`checkDay`).
    private(set) var today: DayKey
    var tab: AppTab = .today
    var foodsPage: FoodsPage = .foods
    /// iPhone/iPad: the Progress tab's page (Body first once a plan is set up).
    var progressPage: ProgressPage = .body
    var sidebar: SidebarItem? = .today
    /// Bumped by Search Everything (⇧⌘F): the search field takes the keyboard focus again, also
    /// when Search is already showing.
    var searchFocusRequest = 0
    var selectedDay: DayKey {
        didSet { weekStripSlide = WeekStripSlide(from: oldValue, to: selectedDay) }
    }
    /// The last day change, for the week strip's selection disc: the rebuilt strip draws the disc
    /// on the day before and slides it over (`WeekStrip`). Taken once; not observed.
    @ObservationIgnored var weekStripSlide: WeekStripSlide?
    var sheet: AppSheet?
    var tour: TourRequest?
    /// The practice page's model while the tour is open: menu commands act there.
    var tourModel: AppModel?
    /// A CSV opened from Files / "Open in" – the import sheet picks it up.
    var pendingImport: URL?
    /// One of Nina's files found on the clipboard while an import sheet is open – it picks it up.
    var pendingPaste: ImportLoadedFile?
    /// A weight from `nina://weigh?value=` that needs a look (outside 25–300 kg or more than 3 kg
    /// from the 7-day average): `WeighInSheet` prefills it and sets it back to nil.
    var pendingWeighIn: Double?
    /// The coach cards this device put off with "Later": card key → the day it was tapped.
    /// Device-only (UserDefaults), never synced. Pass it to `CoachBoard` (`CoachContext` does).
    private(set) var coachDismissals: [String: DayKey] = [:]
    /// iPhone: Recently Deleted is pushed from Settings.
    var showTrash = false
    /// iPhone: "Turn on coach reminders?" is on screen (RootView shows it; asked once per device).
    var askCoachReminders = false
    /// Grows with every data change (views that compute from fetches refresh on it).
    private(set) var dataVersion = 0

    // MARK: Round 6

    /// Today is in selection mode: its bottom toolbar ("3 Selected") takes the place of the bar,
    /// so the window shows the toasts then.
    var todaySelecting = false
    /// The tour chapter to open (NinaCore `NinaTour` chapter id, e.g. "basics", "coach",
    /// "everywhere"); nil = the first run's Basics or the chapter chooser. Set by Settings → Help /
    /// the ••• menu before `startTour()`.
    var tourChapter: String? = nil
    /// `-DemoScreen portion`: the food the log sheet opens its Portion page for, once (FoodSearchView
    /// reads it on appear and sets it back to nil).
    var demoPortion: FoodRecord? = nil
    /// nina://add?text=…: what the log sheet types into its search when it opens, once
    /// (FoodSearchView reads it on appear and sets it back to nil – quick add then shows its lines).
    var pendingSearchText: String? = nil
    /// A diary entry opened from Search: its day's list scrolls to it and tints it for a moment
    /// (`showEntry`, AppModel+Diary.swift; rows read it with `.diaryHighlight(_:)`).
    var highlightedEntry: UUID? = nil

    // MARK: Round 9 (Log Food: the day and meal)

    /// How the log sheet about to open was reached (`openComposer`, AppModel+Log.swift):
    /// FoodSearchView takes it once when it starts (`takePendingLogEntry`).
    var pendingLogEntry: LogEntryPoint?
    /// The target `openComposer` presented the sheet for: an entry whose sheet never came up isn't
    /// handed to another one.
    @ObservationIgnored var pendingLogTarget: LogTarget?
    /// When the app last went into the background (iPhone/iPad): coming back after a while puts
    /// Today back on today (NinaCore `ReturnDay`, `becameActive`).
    @ObservationIgnored var backgroundedAt: Date?
    /// When a link or reminder last picked a day (`open(_:)`): one that arrived after leaving the
    /// app keeps its day when the app comes back.
    @ObservationIgnored var dayChosenAt: Date?
    /// A meal id Today scrolls to (the bar's "Show"): TodayView scrolls there and sets it to nil.
    var todayScrollTarget: String?
    /// The bar's last target (`logBarTarget`), worked out once per change.
    @ObservationIgnored var logBarMemo: LogBarMemo?
    /// The screenshots' time of day, in minutes after midnight (demo only, `applyLaunchOptions`),
    /// so the meal of the hour doesn't change with the time the CI Mac runs. nil: the clock.
    @ObservationIgnored var demoMinutes: Int?

    /// Now, for the meal of the hour (the bar's target, the next meal's chips, `suggestedMeal`):
    /// the clock, or in the demo today at `demoMinutes`.
    var now: Date {
        guard let demoMinutes else { return Date() }
        return today.date(minutes: demoMinutes, dayStartHour: settings.dayStartHour, calendar: store.calendar)
    }

    // MARK: Round 7 (Today)

    /// The last change with Undo: Today's ⋯ offers it for 2 minutes after its toast
    /// (`undoable`, `undoRecent`, NinaCore `RecentUndo`).
    private(set) var recentUndo: RecentUndo?
    @ObservationIgnored private var recentUndoAction: RunOnce?
    @ObservationIgnored private var recentUndoToastID: UUID?
    @ObservationIgnored private var recentUndoExpiry: Task<Void, Never>?
    /// One clock for Today and the bottom bar (`TodayClock`, `clockTick`).
    let clock: TodayClock
    /// Today's caches: each day's coach parts, the suggestions, the week strip's kcal (`TodayCaches`).
    let todayCaches: TodayCaches

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    /// A change from another device waits in the debounced refresh (a local save in between
    /// doesn't drop its plan clean-up).
    @ObservationIgnored private var pendingRemote = false
    /// A refresh is waiting in the debounce (the widget snapshot of the saves before it isn't
    /// written yet while the app is in front: `NinaStore.publishesWidgetOnSave`).
    @ObservationIgnored private var refreshPending = false
    @ObservationIgnored private var lastRefresh: Date?
    /// The Health weigh-ins as weight-signal readings, made once per new read of Apple Health
    /// (`healthWeightReadings`), with the samples and the day start they were made from.
    @ObservationIgnored private var readingsCache: (version: Int, dayStartHour: Int, readings: [WeightSignal.Reading])?
    /// Wakes the app at the next diary day start.
    @ObservationIgnored private var dayTask: Task<Void, Never>?
    @ObservationIgnored private var nextDayStart: Date?
    /// This launch planned the routines' meals (after its first iCloud import, or a while without).
    @ObservationIgnored private var launchPlansDone = false
    /// This launch may sweep the trash: after its first successful iCloud import, at once where
    /// nothing syncs (`TrashSweepTiming`) – never only because a while passed.
    @ObservationIgnored private var launchPurgeDone = false
    /// This launch's first iCloud import is in (or a while passed without one): the weekly backup may run.
    @ObservationIgnored private var launchSettled = false
    @ObservationIgnored private var coachQuestionPending = false

    init(container: ModelContainer, mode: StorageMode, launch: LaunchOptions = .current, isSandbox: Bool = false) {
        self.container = container
        self.mode = mode
        self.launch = launch
        self.isSandbox = isSandbox
        self.sync = SyncMonitor(mode: isSandbox ? .demo : mode, appName: AppInfo.name)
        self.toasts = ToastCenter()
        self.clock = TodayClock()
        self.todayCaches = TodayCaches()
        self.library = FoodLibrary()
        self.health = HealthService(enabled: !isSandbox && !launch.isDemo, storeIsSaved: AppModel.keepsData(mode))
        self.thalia = ThaliaDelivery(container: container, canWrite: !isSandbox && !launch.isDemo && AppModel.keepsData(mode))
        self.hera = HeraDelivery(container: container, canWrite: !isSandbox && !launch.isDemo && AppModel.keepsData(mode))
        let store = NinaStore(context: container.mainContext)
        // The first frame without the whole weight signal: the body weight the last refresh
        // worked out (device only), corrected by the first refresh. The demo and the practice
        // page work it out as before, so their screens never change.
        let quickLaunch = !isSandbox && !launch.isDemo && AppModel.keepsData(mode)
        var settings = quickLaunch ? store.settings : store.coachSettings()
        if quickLaunch { settings.bodyWeightKg = LaunchBodyWeight.read() }
        self.settings = settings
        let today = settings.today()
        self.today = today
        self.selectedDay = today
        health.dayStartHour = settings.dayStartHour
        progressPage = settings.plan.isSetUp ? .body : .nutrition
        if !isSandbox, !launch.isDemo { coachDismissals = CoachLater.load(today: today) }
        if isSandbox || launch.isDemo {
            // The practice page and the screenshots need the library right away ("food" screen).
            library.rebuild(context: container.mainContext, language: settings.language)
        } else {
            // After the first frame: Today doesn't need the food library. The catalog is decoded
            // and the search index built off the main thread.
            Task { @MainActor [weak self] in
                guard let self else { return }
                // A launch in the background (a notification button, Apple Health, the nightly
                // refresh) leaves it for the front (BackgroundRefresh.swift).
                guard !NinaBackgroundLaunch.defersLibrary() else { return }
                self.library.rebuildInBackground(context: self.container.mainContext, language: self.settings.language)
            }
        }
        guard !isSandbox else {
            observeChanges(rebuildOnly: true)
            return
        }
        observeChanges(rebuildOnly: false)
        observeAppState()
        observeDayChanges()
        clock.start(clockInput()) // TodayClock.swift
        thalia.start()
        hera.start()
        applyLaunchOptions()
        if !launch.isDemo {
            startLaunchWork()
            // Nina jobs a quit or crash cut short come back as "interrupted" rows (never sent again),
            // before anything new can be sent.
            QuickLog.current(self).restorePending(app: self)
            // Waiting photo reviews get their thumbnails back; photos nothing needs go.
            PhotoLog.current(self).restore(app: self)
        }
        // The real body weight (typed and Health weigh-ins) right after the first frame.
        if quickLaunch { scheduleRefresh() }
        HealthBackgroundDelivery.start(app: self) // Health weigh-ins in the background (iPhone/iPad, HealthService+Background.swift)
    }

    var store: NinaStore { NinaStore(context: container.mainContext) }
    var language: FoodLanguage { settings.language }

    /// Where menu commands act: the practice page during the tour, otherwise this model.
    var commandTarget: AppModel { tourModel ?? self }

    // MARK: Data changes

    private func observeChanges(rebuildOnly: Bool) {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .ninaDataChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh() }
        })
        guard !rebuildOnly else { return }
        // CloudKit imports from other devices (`RemoteChanges`, SYNC-8: the store's notifications
        // for this app's own saves too, unless this device turned the filter on).
        observers.append(center.addObserver(forName: .ninaRemoteChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh(remote: true) }
        })
        // Saves that don't go through NinaStore – ⌘Z and shake to undo work on the main context –
        // refresh widgets, the coach, reminders and Apple Health too.
        observers.append(center.addObserver(forName: ModelContext.didSave, object: container.mainContext, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh() }
        })
    }

    /// Coalesces bursts of saves (an import, a meal of five foods) into one refresh. A change
    /// from another device in the burst keeps its longer wait and its plan clean-up.
    func scheduleRefresh(remote: Bool = false) {
        if remote { pendingRemote = true }
        refreshPending = true
        refreshTask?.cancel()
        let delay = pendingRemote ? 600 : 150
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(delay))
            guard !Task.isCancelled, let self else { return }
            let remote = self.pendingRemote
            self.pendingRemote = false
            if remote, !self.isSandbox, !self.launch.isDemo {
                self.store.removeDuplicatePlans(from: self.today, through: self.today.adding(days: 3))
            }
            self.refresh(reason: remote ? "remote" : "local", libraryInBackground: true)
        }
    }

    /// Reads the settings again and refreshes the library, widgets, Apple Health and reminders.
    /// Logs its reason and time (App Log, category "perf"). Called directly (an import between its
    /// parts, a saved or hidden food, a restored backup), the library is current when it returns –
    /// the next part of an import matches the foods the last one added. The refresh after a burst
    /// of saves and the one at a new day build the search index off the main thread instead.
    func refresh(reason: String = "app", libraryInBackground: Bool = false) {
        let started = Date()
        // The wave's App Log line ("perf"): what this refresh and the work it starts cost.
        PerfTrace.note(reason)
        let trace = PerfTrace.begin("refresh")
        defer { PerfTrace.end(trace) }
        refreshPending = false
        let store = self.store
        // The plan, the day-type marks and the real body weight (typed and Health weigh-ins); the
        // weight signal built for it also plans the coach's reminders.
        let readings = healthWeightReadings
        let (newSettings, signal) = store.coachSettingsAndSignal(adding: readings)
        if newSettings != settings { settings = newSettings }
        if health.dayStartHour != newSettings.dayStartHour {
            // Today's active energy counts from the diary day start: read it again from the new one
            // (and give the widget the new budget).
            health.dayStartHour = newSettings.dayStartHour
            let health = self.health
            Task { @MainActor [weak self] in
                await health.refreshReadings()
                self?.scheduleRefresh()
            }
        }
        // A changed day start can make it another day.
        rollDay()
        if libraryInBackground {
            // Reads what changed now; the search index follows off the main thread (`library.version`).
            // In the background it waits for the front (BackgroundRefresh.swift).
            if !NinaBackgroundLaunch.defersLibrary() {
                library.rebuildInBackground(context: container.mainContext, language: settings.language)
            }
        } else {
            library.rebuild(context: container.mainContext, language: settings.language)
        }
        dataVersion += 1
        lastRefresh = Date()
        clock.update(clockInput())
        defer { AppLog.debug("Refresh (\(reason)): \(Int(Date().timeIntervalSince(started) * 1000)) ms", category: "perf") }
        // Nothing outside the store is touched by the practice page, the demo or a store that
        // isn't saved (an empty in-memory fallback would empty the widget, reminders and Health).
        guard !isSandbox, !launch.isDemo, AppModel.keepsData(mode) else { return }
        CoachContext.latestHealthReadings = readings
        LaunchBodyWeight.keep(newSettings.bodyWeightKg)
        #if os(iOS)
        // Once per burst of saves while the app is in front (`NinaStore.publishesWidgetOnSave`),
        // and after anything that didn't go through NinaStore: ⌘Z or shake to undo, an import
        // from another device, a new day, a new read of Apple Health. The Mac has no widgets.
        let snapshot = store.todaySnapshot()
        WidgetBridge.publish(snapshot)
        // The one send to the watch per change, with what was just built (new Health weigh-ins
        // reach the watch right after they are read).
        PhoneWatchLink.refreshed(snapshot: snapshot, settings: newSettings, signal: signal, health: readings)
        #endif
        CoachWidgetFeed.publish(app: self)
        health.scheduleSync(container: container)
        NotificationScheduler.shared.reschedule(context: container.mainContext, settings: settings, signal: signal)
        offerCoachRemindersIfNeeded()
    }

    /// The app came to the foreground: a new day may have started, plans and Health need a look.
    /// Coming back within half a minute on the same day doesn't refresh again.
    func becameActive() {
        guard !isSandbox, !launch.isDemo else { return }
        // Apple Health is read again now: its weigh-ins are made into readings once more.
        readingsCache = nil
        // Belt and braces: whatever another process wrote while Nina was away is read afresh.
        StoreReads.forgetAll()
        // `today` before it moves on: a new diary day puts Today back on today (ReturnDay).
        let previousToday = today
        let newDay = rollDay()
        #if os(iOS)
        // Back after a while (or on a new diary day): Today shows today again – unless a link or a
        // reminder picked a day after Nina was left (`dayChosenAt`); one arriving later sets its own.
        let returned = ReturnDay.day(selected: selectedDay, previousToday: previousToday, today: today,
                                     backgroundedAt: backgroundedAt, chosenAt: dayChosenAt, now: Date())
        if returned != selectedDay { selectedDay = returned }
        // Round 10: "Start with the log field" – back after a while, the field is ready to type.
        startLogFieldIfAsked(.returned(backgroundedAt: backgroundedAt, chosenAt: dayChosenAt, newDay: today != previousToday))
        backgroundedAt = nil
        // Nina's ElevenLabs sentences of earlier check-ins go after a day, also without a new check-in.
        Task.detached(priority: .utility) { CallVoice.sweepCache() }
        #endif
        if !newDay, launchPlansDone { store.materializePlans(today: today) }
        thalia.becameActive()
        hera.becameActive()
        clock.fire()
        if launchSettled { ImportAutoBackup.shared.runIfDue(app: self) } // weekly backup, in the background
        checkClipboardForImport()
        NinaSystemHooks.becameActive(self) // the library a background launch left, Spotlight, Siri's names
        let health = self.health
        Task { @MainActor [weak self] in
            let weights = health.weightsVersion
            let active = health.activeEnergyToday
            await health.refreshReadings()
            // New Health weigh-ins change the body weight, the weight signal and the coach board;
            // new active energy the budget on the widget.
            if health.weightsVersion != weights || health.activeEnergyToday != active { self?.scheduleRefresh() }
        }
        if newDay || !refreshedRecently { scheduleRefresh() }
    }

    /// Nina came to the front: a new clipboard text that is one of Nina's files (`ImportClipboard`)
    /// opens Import CSV with its preview, or goes into the import sheet that is open. Never over
    /// another sheet or the tour (the clipboard isn't even read then, so it is looked at next time).
    func checkClipboardForImport() {
        guard !isSandbox, !launch.isDemo, ImportClipboard.isOn else { return }
        Task { @MainActor [weak self] in
            // Let the window come up first, and at launch the tour's offer (0.9 s, RootView): with
            // the tour on screen the clipboard waits for its end (`finishTour`).
            try? await Task.sleep(for: .milliseconds(1200))
            guard let self, self.canOfferClipboard, let offer = await ImportClipboard.newImport(),
                  self.canOfferClipboard else { return }
            ImportClipboard.offered(offer)
            if sheet == nil {
                sheet = .quickImport(offer.file)
            } else {
                pendingPaste = offer.file
            }
        }
    }

    /// No tour, and no sheet or an import sheet that takes a file.
    private var canOfferClipboard: Bool {
        tour == nil && (sheet == nil || sheetTakesImports)
    }

    /// Import & Export or Import CSV is open: a file opened in Nina or found on the clipboard goes
    /// into it (instead of the sheet closing and opening again and losing its state).
    var sheetTakesImports: Bool {
        switch sheet {
        case .importData?, .quickImport?: true
        default: false
        }
    }

    private var refreshedRecently: Bool {
        guard let lastRefresh else { return false }
        return Date().timeIntervalSince(lastRefresh) < 30
    }

    /// iPhone: while the app is in front, a save leaves the widget snapshot to the refresh after
    /// the burst (written once, `refresh`); in the background every save writes it at once, since
    /// the app may be suspended right after. Mac: nothing reads the snapshot (no widgets).
    private func observeAppState() {
        guard !launch.isDemo, AppModel.keepsData(mode) else { return }
        #if os(iOS)
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { NinaStore.publishesWidgetOnSave = false }
        })
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil,
                                            queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.enteredBackground() }
        })
        #elseif os(macOS)
        NinaStore.publishesWidgetOnSave = false
        #endif
    }

    #if os(iOS)
    /// Into the background: saves write the widget snapshot themselves again, and the one a
    /// waiting refresh would write goes out now.
    private func enteredBackground() {
        backgroundedAt = Date()
        NinaStore.publishesWidgetOnSave = true
        NinaSystemHooks.enteredBackground(self) // quick actions, the nightly refresh (BackgroundRefresh.swift)
        guard refreshPending else { return }
        WidgetBridge.publish(store.todaySnapshot())
    }
    #endif

    // MARK: The day

    /// The clock moved on (the day start, a day change, a clock or time-zone change, waking from
    /// sleep, the Mac app coming to the front): a new day refreshes everything.
    func checkDay() {
        guard rollDay() else { return }
        refresh(reason: "day", libraryInBackground: true)
        // Today's active energy starts again with the new diary day: read it, so Today and the
        // widget add the new day's (the app was open at the day start; coming back reads it anyway).
        guard !isSandbox, !launch.isDemo, health.isAvailable else { return }
        let health = self.health
        Task { @MainActor [weak self] in
            await health.refreshReadings()
            self?.scheduleRefresh()
        }
    }

    /// Moves `today` on when the diary day changed – and the shown day with it when it was the old
    /// today – and plans the routines' meals for the new days. True when the day changed.
    @discardableResult
    private func rollDay() -> Bool {
        let newToday = settings.today()
        scheduleDayChange(after: newToday)
        guard newToday != today else { return false }
        let old = today
        today = newToday
        if selectedDay == old { selectedDay = newToday }
        AppLog.info("New day: \(newToday.rawValue)", category: "app")
        guard !isSandbox, !launch.isDemo else { return true }
        // Yesterday's nutrition score is final now: Thalia's and Hera's files follow (with a late day
        // start no midnight trigger falls at this moment).
        thalia.becameActive()
        hera.becameActive()
        if launchPlansDone { store.materializePlans(today: newToday) }
        if launchPurgeDone { sweepTrashIfDue() }
        return true
    }

    /// A one-off wake-up at the next diary day start (sleep pauses it; waking checks anyway).
    private func scheduleDayChange(after day: DayKey) {
        let start = day.adding(days: 1).start(dayStartHour: settings.dayStartHour)
        guard start != nextDayStart else { return }
        nextDayStart = start
        dayTask?.cancel()
        let wait = max(1, start.timeIntervalSinceNow + 1)
        dayTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }
            self.nextDayStart = nil
            self.checkDay()
        }
    }

    private func observeDayChanges() {
        let center = NotificationCenter.default
        var names: [Notification.Name] = [.NSCalendarDayChanged]
        #if os(iOS)
        names.append(UIApplication.significantTimeChangeNotification)
        #elseif os(macOS)
        // The Mac window stays active overnight: coming to the front checks the day too.
        names.append(NSApplication.didBecomeActiveNotification)
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                                           queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkDay() }
        })
        #endif
        for name in names {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkDay() }
            })
        }
        scheduleDayChange(after: today)
    }

    // MARK: After the launch's first sync

    /// Planning the routines' meals and sweeping the trash wait for this launch's first iCloud
    /// import: a device that was off for a while would otherwise plan meals again that another
    /// device planned or deleted, or delete for good a record another device restored. Plans (and
    /// the weekly backup) go ahead after a while without an import; the trash sweep only after a
    /// successful one – or at once where nothing syncs: a store on this device only, or no iCloud
    /// account (`TrashSweepTiming`).
    private func startLaunchWork() {
        guard mode.isSynced else {
            runLaunchPlans()
            runLaunchPurge()
            return
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                                                object: nil, queue: .main) { [weak self] note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event, event.type == .import, event.endDate != nil else { return }
            let succeeded = event.succeeded
            MainActor.assumeIsolated {
                // Changes from another device: an older Undo may not fit any more.
                self?.forgetRecentUndo()
                self?.runLaunchPlans()
                if succeeded { self?.runLaunchPurge() }
            }
        })
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(20))
            self?.runLaunchPlans()
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(60))
            self?.settleLaunch()
        }
        // Signed out of iCloud (or restricted): nothing syncs, so nothing can come back from
        // another device – the trash may be emptied as on a device without iCloud.
        let sync = self.sync
        Task { @MainActor [weak self] in
            await sync.refreshAccount()
            guard TrashSweepTiming.mayPurge(synced: true, account: sync.state.account, importSucceeded: false) else { return }
            self?.runLaunchPurge()
        }
    }

    private func runLaunchPlans() {
        guard !launchPlansDone else { return }
        launchPlansDone = true
        let store = self.store
        store.materializePlans(today: today)
        // Also without routines: copies made by other devices.
        store.removeDuplicatePlans(from: today, through: today.adding(days: 3))
    }

    private func runLaunchPurge() {
        guard !launchPurgeDone else { return }
        launchPurgeDone = true
        sweepTrashIfDue()
        settleLaunch()
    }

    /// After the launch's first sync (or a while without one): the weekly backup, if due.
    private func settleLaunch() {
        guard !launchSettled else { return }
        launchSettled = true
        ImportAutoBackup.shared.runIfDue(app: self)
    }

    /// Empties the trash of what is past its time, at most once a day.
    private func sweepTrashIfDue() {
        let key = "nina.trash.sweptDay"
        guard UserDefaults.standard.string(forKey: key) != today.rawValue else { return }
        UserDefaults.standard.set(today.rawValue, forKey: key)
        store.purgeExpired()
    }

    // MARK: Logging with Undo

    /// How food logged on `day` lands when nobody chose (`DiaryEntryEdits.logStatus`): planned on
    /// a day still ahead – tomorrow's dinner isn't eaten yet, so it doesn't count and never reaches
    /// Apple Health early – eaten up to today. The default of every log path below.
    func defaultStatus(on day: DayKey) -> EntryStatus {
        DiaryEntryEdits.logStatus(day: day, today: today)
    }

    /// Logs a food; a saved meal logs all its foods (with the time and amount given, if any).
    /// `status` nil: `defaultStatus(on:)` – planned on a day ahead, eaten up to today.
    @discardableResult
    func log(_ record: FoodRecord, amount: AmountText, day: DayKey, meal: String, time: Date? = nil,
             status: EntryStatus? = nil, source: String = "search") -> LogEntry? {
        if record.ref.kind == .recipe, let id = record.recordID, let recipe = store.recipe(id), recipe.recipeKind == .meal {
            logRecipe(recipe, amount: amount, day: day, meal: meal, time: time, status: status)
            return nil
        }
        let chosen = status ?? defaultStatus(on: day)
        // An own food remembers the amount as its usual one; Undo puts the old one back too.
        let usual = store.remember(usualAmount: amount.total, for: record)
        let entry = store.log(record, amount: amount, day: day, meal: meal, time: time, status: chosen, source: source, language: language)
        let verb = chosen == .planned ? "Planned" : "Added"
        let undoLog = undoAdding([entry])
        undoable("\(verb) \(entry.displayName) \(destination(day, meal, chosen)) · \(Fmt.energy(entry.energy))",
                 symbol: "checkmark.circle.fill") { [weak self] in
            undoLog()
            if let usual { self?.store.undo(usual) }
        }
        return entry
    }

    /// A saved meal (all its foods) or a recipe portion; `time` nil: the meal's usual time (now on today).
    /// `status` nil: `defaultStatus(on:)` – planned on a day ahead, eaten up to today.
    func logRecipe(_ recipe: Recipe, amount: AmountText? = nil, day: DayKey, meal: String, time: Date? = nil,
                   status: EntryStatus? = nil) {
        let chosen = status ?? defaultStatus(on: day)
        // Planned there already (a routine): eaten as planned, not logged twice (AppModel+MealAdjust).
        if chosen == .eaten, confirmPlannedMeal(recipe, day: day, meal: meal) { return }
        // A day ahead where its routine plans it already: not planned twice (as a planned copy).
        if status == nil, chosen == .planned, recipe.recipeKind == .meal,
           !store.plannedCopy(of: recipe.uuid, on: day, meal: meal).isEmpty {
            toasts.show("\(recipe.displayName) is already planned \(destination(day, meal, .planned))", symbol: "calendar")
            return
        }
        let entries = store.logRecipe(recipe, amount: amount, day: day, meal: meal, time: time, status: chosen,
                                      source: "recipe", language: language)
        if chosen == .eaten { NinaDonations.savedMeal(recipe, app: self) } // Siri learns it (Intents+Meals.swift)
        let energy = entries.map(\.energy).reduce(0, +)
        let verb = chosen == .planned ? "Planned" : "Added"
        let undo = undoAdding(entries)
        undoable("\(verb) \(recipe.displayName) \(destination(day, meal, chosen)) · \(Fmt.energy(energy))",
                 symbol: "checkmark.circle.fill", undo: undo)
    }

    /// Where something was logged, for its toast: "to Breakfast", "to yesterday's Lunch",
    /// "for tomorrow's Dinner", "to Lunch on Mon, 17 Nov".
    func destination(_ day: DayKey, _ meal: String, _ status: EntryStatus = .eaten) -> String {
        let name = settings.meal(meal).name
        let word = status == .planned ? "for" : "to"
        switch today.days(to: day) {
        case 0: return "\(word) \(name)"
        case -1: return "\(word) yesterday's \(name)"
        case 1: return "\(word) tomorrow's \(name)"
        default: return "\(word) \(name) on \(Fmt.dayTitle(day, today: today))"
        }
    }

    /// "today", "yesterday", "tomorrow" or "Mon, 17 Nov" inside a sentence.
    private func dayPhrase(_ day: DayKey) -> String {
        abs(today.days(to: day)) <= 1 ? Fmt.dayTitle(day, today: today).lowercased() : Fmt.dayTitle(day, today: today)
    }

    /// Logs every resolved line of a quick-add preview (NinaStore+Diary: a saved meal still planned
    /// there is eaten as planned) with one toast and one Undo for all of it. `missing`: the lines
    /// that found nothing, named in the toast. Returns what was logged.
    /// `status` nil: `defaultStatus(on:)` – planned on a day ahead, eaten up to today. `time`: a
    /// clock time typed with it ("um 19:30"); nil gives each entry the meal's usual time (now on today).
    @discardableResult
    func logMatches(_ matches: [QuickMatch], day: DayKey, meal: String, time: Date? = nil, status: EntryStatus? = nil,
                    source: String = "quick", missing: [String] = []) -> QuickLogResult {
        let chosen = status ?? defaultStatus(on: day)
        let logged = store.logQuickMatches(matches, day: day, meal: meal, time: time, status: chosen, source: source,
                                           language: language)
        guard !logged.isEmpty else { return logged }
        let message = QuickAddOutcome.message(names: logged.names, plansEaten: logged.plans.count,
                                              plansResized: logged.plansResized,
                                              verb: chosen == .planned ? "Planned" : "Added",
                                              destination: destination(day, meal, chosen), energy: Fmt.energy(logged.energy),
                                              missing: missing)
        let undoLog = undoAdding(logged.created)
        let plans = logged.plans
        undoable(message, symbol: "checkmark.circle.fill") { [weak self] in
            for plan in plans.reversed() { self?.store.undo(plan) }
            undoLog()
        }
        return logged
    }

    /// Quick Calories: kcal (and macros) without a food. `status` nil: `defaultStatus(on:)`.
    func logQuick(name: String, nutrients: NutrientValues, day: DayKey, meal: String, status: EntryStatus? = nil) {
        let chosen = status ?? defaultStatus(on: day)
        let entry = store.logQuick(name: name, nutrients: nutrients, day: day, meal: meal, status: chosen)
        let undo = undoAdding([entry])
        let verb = chosen == .planned ? "Planned" : "Added"
        undoable("\(verb) \(entry.displayName) \(destination(day, meal, chosen)) · \(Fmt.energy(entry.energy))",
                 symbol: "checkmark.circle.fill", undo: undo)
    }

    func logAgain(_ entries: [LogEntry]) {
        guard !entries.isEmpty else { return }
        let meal = entries.count == 1 ? store.suggestedMeal().id : nil
        let copies = store.copy(entries, to: today, meal: meal)
        let energy = copies.map(\.energy).reduce(0, +)
        undoable("Logged again · \(Fmt.energy(energy))", symbol: "arrow.clockwise.circle.fill",
                 undo: undoAdding(copies))
    }

    func trash(_ entries: [LogEntry]) {
        guard !entries.isEmpty else { return }
        let label = entries.count == 1 ? "Deleted \u{201C}\(entries[0].displayName)\u{201D}" : "Deleted \(entries.count) entries"
        // Undo puts them back exactly (a routine's planned entry stays untouched).
        let change = store.trashEntries(entries)
        undoable(label, symbol: "trash.fill") { [weak self] in
            self?.store.undo(change)
        }
    }

    func move(_ entries: [LogEntry], to meal: String) {
        // Undo puts the meal and a planned entry's change date back (a routine's plan stays untouched).
        let previous = entries.map { ($0, $0.meal, $0.modifiedAt) }
        store.move(entries, to: meal)
        undoable("Moved to \(settings.meal(meal).name)", symbol: "arrow.left.arrow.right") { [weak self] in
            guard let self else { return }
            let now = Date()
            for (entry, meal, modified) in previous {
                entry.meal = meal
                entry.modifiedAt = HealthMapping.changeDateAfterUndo(previous: modified, isEaten: entry.isEaten,
                                                                     isTrashed: entry.deletedAt != nil, now: now)
            }
            self.store.save()
        }
    }

    /// Copies entries to a day (into `meal` when given, else each into its own meal). A planned
    /// copy leaves out what a routine already plans there.
    func copy(_ entries: [LogEntry], to day: DayKey, meal: String? = nil, status: EntryStatus = .eaten) {
        guard !entries.isEmpty else { return }
        let copies = store.copy(entries, to: day, meal: meal, status: status)
        guard !copies.isEmpty else {
            toasts.show("Already planned for \(dayPhrase(day))", symbol: "calendar")
            return
        }
        let what = copies.count == 1 ? copies[0].displayName : "\(copies.count) entries"
        undoable("Copied \(what) to \(dayPhrase(day))", symbol: "doc.on.doc.fill", undo: undoAdding(copies))
    }

    /// "Plan the Week Like Last Week": what was eaten 7 days earlier, planned on each of `days`
    /// that has nothing planned yet (a routine's meals are left out where the routine plans them).
    /// One Undo takes it all out again.
    func planLikeLastWeek(_ days: [DayKey]) {
        let store = self.store
        var created: [LogEntry] = []
        for day in days where !store.entries(on: day).contains(where: \.isPlanned) {
            let source = store.entries(on: day.adding(days: -7)).filter(\.isEaten)
            guard !source.isEmpty else { continue }
            created += store.copy(source, to: day, status: .planned)
        }
        guard !created.isEmpty else {
            toasts.show("Nothing to copy from last week", symbol: "calendar.badge.plus")
            return
        }
        let what = created.count == 1 ? "1 food" : "\(created.count) foods"
        undoable("Planned \(what) like last week", symbol: "calendar.badge.plus", undo: undoAdding(created))
    }

    /// Planned entries eaten, with Undo. `name`: a saved meal eaten as planned ("Usual breakfast
    /// eaten as planned · 512 kcal").
    func confirm(_ entries: [LogEntry], name: String? = nil) {
        let planned = entries.filter { !$0.isEaten }
        guard !planned.isEmpty else { return }
        let energy = planned.map(\.energy).reduce(0, +)
        // Undo puts status, time and change date back: a routine's planned entry stays untouched.
        let change = store.eat(planned)
        let message = name.map { "\($0) eaten as planned · \(Fmt.energy(energy))" } ?? "Eaten · \(Fmt.energy(energy))"
        undoable(message, symbol: "checkmark.circle.fill") { [weak self] in
            self?.store.undo(change)
        }
    }

    /// "Mark as Planned" (or another status), with Undo.
    func setStatus(_ entries: [LogEntry], _ status: EntryStatus) {
        let changing = entries.filter { $0.entryStatus != status }
        guard !changing.isEmpty else { return }
        let change = store.mark(changing, status)
        let what = changing.count == 1 ? changing[0].displayName : "\(changing.count) entries"
        undoable("Marked \(what) as \(status.rawValue)", symbol: status == .planned ? "circle.dashed" : "checkmark.circle") { [weak self] in
            self?.store.undo(change)
        }
    }

    // MARK: Undo history

    /// A toast with Undo whose Undo stays reachable for 2 minutes from Today's ⋯ (and VoiceOver's
    /// Undo action) after the toast is gone. The undo runs once, whichever way it is reached.
    func undoable(_ message: String, symbol: String = "checkmark.circle.fill", undo: @escaping () -> Void) {
        let once = RunOnce(undo)
        let recent = RecentUndo(message: message, symbol: symbol, createdAt: Date())
        toasts.show(message, symbol: symbol) { [weak self] in
            once.run()
            if self?.recentUndo?.id == recent.id { self?.forgetRecentUndo() }
        }
        recentUndo = recent
        recentUndoAction = once
        recentUndoToastID = toasts.current?.id
        recentUndoExpiry?.cancel()
        recentUndoExpiry = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(RecentUndo.lifetime))
            guard !Task.isCancelled, let self, self.recentUndo?.id == recent.id else { return }
            self.forgetRecentUndo()
        }
    }

    /// The last change's Undo, if it is still offered (Today's ⋯ → Undo "…").
    var offeredUndo: RecentUndo? {
        guard let recentUndo, recentUndo.isAvailable(now: Date()), recentUndoAction?.hasRun == false else { return nil }
        return recentUndo
    }

    /// Today's ⋯ → Undo "…" and VoiceOver's Undo: undoes the last change (once) and takes its
    /// toast away if it is still showing.
    func undoRecent() {
        guard offeredUndo != nil, let action = recentUndoAction else {
            forgetRecentUndo()
            return
        }
        if let id = recentUndoToastID, toasts.current?.id == id { toasts.dismiss() }
        forgetRecentUndo()
        action.run()
    }

    /// No Undo offered any more.
    func forgetRecentUndo() {
        recentUndoExpiry?.cancel()
        recentUndoExpiry = nil
        recentUndoAction = nil
        recentUndoToastID = nil
        if recentUndo != nil { recentUndo = nil }
    }

    /// The Undo of entries just added: they go for good, and what the Apple Health pass wrote of
    /// them meanwhile leaves Health at once (the ids are taken now, while the entries exist).
    func undoAdding(_ entries: [LogEntry]) -> () -> Void {
        let ids = entries.map(\.uuid.uuidString)
        let health = self.health
        return { [weak self] in
            self?.store.purge(entries)
            Task { await health.removeUndone(entryIDs: ids, waterIDs: []) }
        }
    }

    // MARK: Water and weight

    func addWater(_ milliliters: Double, day: DayKey? = nil) {
        // 1–5,000 ml (`WaterAmount`): a typo or a broken link never subtracts water or adds nonsense.
        guard WaterAmount.isValid(milliliters) else {
            toasts.show("Add \(WaterAmount.rangeText) of water at a time", symbol: "questionmark.circle")
            return
        }
        let log = store.addWater(milliliters, day: day ?? selectedDay, time: (day ?? selectedDay) == today ? Date() : (day ?? selectedDay).date(minutes: 12 * 60))
        NinaDonations.water(milliliters, app: self) // Siri learns it (Intents+Meals.swift)
        let waterID = log.uuid.uuidString
        let health = self.health
        undoable("+\(Fmt.milliliters(milliliters)) water", symbol: "drop.fill") { [weak self] in
            self?.store.purge([log])
            Task { await health.removeUndone(entryIDs: [], waterIDs: [waterID]) }
        }
    }

    func removeLastWater(on day: DayKey) {
        guard let last = store.water(on: day).last else { return }
        let trashed = store.trash([last])
        undoable("−\(Fmt.milliliters(last.amount)) water", symbol: "drop") { [weak self] in
            self?.store.restore(trashed)
        }
    }

    // MARK: Foods and recipes

    func toggleFavorite(_ record: FoodRecord) {
        store.setFavorite(record, !record.isFavorite)
        toasts.show(record.isFavorite ? "Removed from favorites" : "Added to favorites", symbol: record.isFavorite ? "star.slash" : "star.fill")
    }

    func trash(_ food: Food) {
        let trashed = store.trash([food])
        undoable("Deleted \u{201C}\(food.name)\u{201D}", symbol: "trash.fill") { [weak self] in
            self?.store.restore(trashed)
        }
    }

    func trash(_ recipe: Recipe) {
        let trashed = store.trash([recipe])
        undoable("Deleted \u{201C}\(recipe.displayName)\u{201D}", symbol: "trash.fill") { [weak self] in
            self?.store.restore(trashed)
        }
    }

    // MARK: Routines

    /// Deletes a routine and its planned meals the person hasn't touched, from today on (their
    /// reminders go with them). One Undo brings both back.
    func trash(_ rule: PlanRule) {
        let store = self.store
        let retired = store.retirePlans(store.untouchedPlans(of: rule, from: today), saveNow: false)
        let trashed = store.trash([rule])
        undoable(retired.isEmpty ? "Routine deleted" : "Routine and its planned meals deleted", symbol: "trash.fill") { [weak self] in
            guard let self else { return }
            let store = self.store
            store.bringBack(retired, saveNow: false)
            store.restore(trashed)
        }
    }

    /// Pauses or resumes a routine. Paused, its untouched planned meals from today on go too (Undo
    /// brings them and the routine back); resumed, it plans its meals again.
    func setActive(_ rule: PlanRule, _ active: Bool) {
        guard rule.isActive != active else { return }
        let store = self.store
        guard !active else {
            store.setActive(rule, true)
            store.materializePlans(today: today)
            return
        }
        let retired = store.retirePlans(store.untouchedPlans(of: rule, from: today), saveNow: false)
        store.setActive(rule, false)
        undoable(retired.isEmpty ? "Routine paused" : "Routine paused · its planned meals are gone",
                 symbol: "pause.circle") { [weak self] in
            guard let self else { return }
            let store = self.store
            store.bringBack(retired, saveNow: false)
            store.setActive(rule, true)
        }
    }

    /// Saves a routine from its editor and plans its meals. Changing what it plans (meal, time,
    /// days) replaces its planned meals that aren't confirmed yet; Undo puts the routine and those
    /// meals back. Asks for notification permission only where planned meals are announced.
    func saveRoutine(_ rule: PlanRule?, recipe: Recipe, meal: String, minutes: Int, weekdays: Weekdays, notify: Bool) {
        let store = self.store
        let before = rule.map { NinaStore.RoutineFields($0) }
        let saved = store.savePlanRule(rule, recipe: recipe, meal: meal, minutes: minutes, weekdays: weekdays,
                                       notify: notify, startDay: rule?.start ?? today)
        var retired = NinaStore.RetiredPlans()
        if let before, before.plansDiffer(from: NinaStore.RoutineFields(saved)) {
            retired = store.retirePlans(store.untouchedPlans(of: saved, from: today))
        }
        let prefix = PlanSchedule.keyPrefix(rule: saved.uuid)
        let planned = store.materializePlans(today: today).filter { $0.planKey.hasPrefix(prefix) }
        let scheduler = NotificationScheduler.shared
        if notify, scheduler.plannedEnabled { Task { _ = await scheduler.requestAuthorization() } }
        guard let before, !retired.isEmpty else {
            toasts.show("Routine saved · \(weekdays.summary)", symbol: "calendar.badge.clock")
            return
        }
        undoable("Routine saved · planned meals updated", symbol: "calendar.badge.clock") { [weak self] in
            guard let self else { return }
            let store = self.store
            store.retirePlans(planned, saveNow: false)
            store.bringBack(retired, saveNow: false)
            before.write(to: saved)
            store.save()
        }
    }

    // MARK: Coach and body

    /// The weigh-ins read live from Apple Health as weight-signal readings (never stored). Made
    /// once per new read of Health (up to 2,000 samples) and day start, not on every access: the
    /// cache goes when the samples change – whoever read them again – and when the app comes to
    /// the front.
    var healthWeightReadings: [WeightSignal.Reading] {
        // Keyed on Health's version number, not by comparing up to 2,000 samples on every access.
        let version = health.weightsVersion
        let dayStartHour = settings.dayStartHour
        if let cache = readingsCache, cache.dayStartHour == dayStartHour, cache.version == version {
            return cache.readings
        }
        let readings = health.weightSamples.map {
            WeightSignal.Reading(time: $0.date, kilograms: $0.kilograms, source: .health, dayStartHour: dayStartHour)
        }
        readingsCache = (version: version, dayStartHour: dayStartHour, readings: readings)
        return readings
    }

    /// Shows a toast whose Undo puts back what a coach write changed (`store.undo`).
    func showUndo(_ change: CoachUndo, _ message: String, symbol: String = "checkmark.circle.fill") {
        guard !change.isEmpty else { return }
        undoable(message, symbol: symbol) { [weak self] in
            self?.store.undo(change)
        }
    }

    /// Saves the plan (and its mirror in the profile) with a toast; Undo restores the plan before.
    @discardableResult
    func updatePlan(_ plan: CoachPlan, message: String, symbol: String = "checkmark.circle.fill") -> CoachUndo {
        let change = store.updatePlan(plan, on: today)
        showUndo(change, message, symbol: symbol)
        return change
    }

    /// Picks a day's type by hand; nil goes back to the schedule.
    @discardableResult
    func setDayType(_ typeID: String?, on day: DayKey, toast: Bool = true) -> CoachUndo {
        let plan = settings.plan
        let change = store.setDayType(day: day, typeID: typeID)
        if day == today { NinaDonations.dayType(typeID, app: self) } // Siri learns it (Intents+Meals.swift)
        guard toast else { return change }
        if let typeID, let type = plan.dayType(id: typeID) {
            let emoji = type.emoji.isEmpty ? CoachPlan.DayType.suggestedEmoji(for: type.name) : type.emoji
            let label = [emoji, type.name].filter { !$0.isEmpty }.joined(separator: " ")
            showUndo(change, "\(label) · \(Fmt.dayTitle(day, today: today))", symbol: "calendar")
        } else {
            showUndo(change, "Back to the schedule", symbol: "calendar")
        }
        return change
    }

    /// Ticks a daily check done or skipped ("Not today"); nil opens it again.
    @discardableResult
    func setCheck(_ checkID: String, on day: DayKey, state: CheckState?, toast: Bool = true) -> CoachUndo {
        let name = settings.plan.check(id: checkID)?.name ?? "Check"
        let change = store.setCheck(day: day, checkID: checkID, state: state)
        if day == today, state == .done { NinaDonations.check(checkID, app: self) } // Siri learns it (Intents+Meals.swift)
        guard toast else { return change }
        switch state {
        case .done?: showUndo(change, "\(name) done", symbol: "checkmark.circle.fill")
        case .skipped?: showUndo(change, "\(name) – not today", symbol: "minus.circle")
        case nil: showUndo(change, "\(name) open again", symbol: "circle")
        }
        return change
    }

    /// A tap on a check pill: open or skipped → done, done → open.
    @discardableResult
    func toggleCheck(_ checkID: String, on day: DayKey, toast: Bool = true) -> CoachUndo {
        let current = store.checkStates(on: day)[checkID]
        return setCheck(checkID, on: day, state: current == .done ? nil : .done, toast: toast)
    }

    /// Logs a weigh-in (also to Apple Health when that's on) with Undo; Undo takes it out of
    /// Apple Health again. HealthService decides what is written (never imported history).
    @discardableResult
    func logWeight(_ kilograms: Double, day: DayKey? = nil, time: Date = Date(), bodyFat: Double = 0, note: String = "") -> WeightEntry {
        let entry = store.addWeight(kilograms, day: day ?? DayKey.today(now: time, dayStartHour: settings.dayStartHour),
                                    time: time, bodyFat: bodyFat, note: note)
        let health = self.health
        let weight = entry.healthWeight
        let write: Task<Void, Never> = Task { await health.writeWeight(weight) }
        undoable("Weight \(Fmt.kilograms(kilograms)) saved", symbol: "scalemass.fill") { [weak self] in
            _ = self?.store.trash([entry])
            Task {
                await write.value
                await health.deleteWeight(weight)
            }
        }
        return entry
    }

    /// Deletes a weigh-in (30-day trash) and the sample Nina wrote for it in Apple Health; Undo
    /// brings both back (the Health sample only when there was one; imported history never).
    func trash(_ weight: WeightEntry) {
        let before = weight.healthWeight
        let trashed = store.trash([weight])
        let health = self.health
        let delete: Task<Bool, Never> = Task { await health.deleteWeight(before) }
        undoable("Weigh-in deleted", symbol: "trash.fill") { [weak self] in
            self?.store.restore(trashed)
            let restored = weight.healthWeight
            Task {
                guard await delete.value else { return }
                await health.replaceWeight(old: (before.kilograms, before.time), with: restored)
            }
        }
    }

    /// Brings a weigh-in back from Recently Deleted, and its sample back to Apple Health (written
    /// once: one that is still there is replaced). Imported history stays out of Health.
    func restore(_ weight: WeightEntry) {
        let kilograms = weight.kilograms, time = weight.time
        store.restore([weight])
        let restored = weight.healthWeight
        let health = self.health
        Task { await health.replaceWeight(old: (kilograms, time), with: restored) }
    }

    /// The store keeps what is saved (iCloud or this device), not the in-memory fallback or the demo.
    private static func keepsData(_ mode: StorageMode) -> Bool {
        switch mode {
        case .iCloud, .local: true
        case .memory, .demo: false
        }
    }

    /// Adds a body measurement, or changes `editing`, with Undo.
    @discardableResult
    func saveMeasurement(_ draft: BodyMeasurementDraft, editing measurement: BodyMeasurement? = nil,
                         message: String? = nil) -> BodyMeasurement {
        let store = self.store
        let noun = draft.kind == .assessment ? "Body fat" : "Measurements"
        if let measurement {
            let previous = store.update(measurement, to: draft)
            undoable(message ?? "\(noun) updated", symbol: "checkmark.circle.fill") { [weak self] in
                _ = self?.store.update(measurement, to: previous)
            }
            return measurement
        }
        let added = store.addMeasurement(draft)
        undoable("\(noun) saved", symbol: "ruler.fill") { [weak self] in
            _ = self?.store.trash([added])
        }
        return added
    }

    func trash(_ measurement: BodyMeasurement) {
        let trashed = store.trash([measurement])
        let label = measurement.recordKind == .assessment ? "Assessment deleted" : "Measurement deleted"
        undoable(label, symbol: "trash.fill") { [weak self] in
            self?.store.restore(trashed)
        }
    }

    /// "Later" on a coach card (device-only): today only; the review for 7 days, "Welcome back" for good.
    func dismissCard(_ key: String) {
        coachDismissals[key] = today
        if !isSandbox, !launch.isDemo { CoachLater.save(coachDismissals) }
        dataVersion += 1
    }

    /// Does what a checks-strip pill or a coach-card button asks for (`CoachBoard.Action`).
    /// `card`: the card the button belongs to (for `.dismiss`).
    func perform(_ action: CoachBoard.Action, on day: DayKey, card: CoachBoard.Card? = nil) {
        switch action {
        case .weighIn:
            present(.weight(nil))
        case .measure(let item):
            present(.measure(MeasureMode(item), nil))
        case .assessment:
            present(.assessment(nil))
        case .check(let id):
            toggleCheck(id, on: day)
        case .startPhase(let id):
            startPhase(id)
        case .postponePhase(let id):
            postponePhase(id)
        case .editPhase(let id):
            present(.phase(id))
        case .editPlan:
            present(.plan)
        case .review(let id):
            present(.phaseReview(id))
        case .checkIn(let checkInDay):
            present(.checkIn(checkInDay.startOfWeek()))
        case .dismiss:
            if let card { dismissCard(card.key) }
        }
    }

    /// "Start" on a phase: it starts today; a phase without targets gets the transition
    /// proposal (`CoachContext.startingPlan`). One Undo puts the plan back.
    func startPhase(_ id: String) {
        let store = self.store
        // The stored plan, read now: `settings` is refreshed a moment after a save or a sync, and
        // a stale copy written back would undo what just arrived.
        let context = CoachContext.load(store: store, settings: store.coachSettings(adding: healthWeightReadings),
                                        health: healthWeightReadings, dismissed: coachDismissals, day: today)
        guard let plan = context.startingPlan(phase: id) else { return }
        var change = store.updatePlan(plan, on: today)
        change.merge(store.recordPhaseEvent(phaseID: id, event: .started, day: today))
        let name = plan.phase(id: id)?.name ?? "Phase"
        showUndo(change, "\(name.isEmpty ? "Phase" : name) started", symbol: "flag.fill")
    }

    /// "In a week" on a phase that is due to start: its start moves 7 days on.
    func postponePhase(_ id: String) {
        let store = self.store
        let stored = store.settings.plan
        let plan = stored.postponing(phase: id, by: 7, from: today)
        guard plan != stored else { return }
        var change = store.updatePlan(plan, on: today)
        change.merge(store.recordPhaseEvent(phaseID: id, event: .postponed, day: today))
        let start = plan.phase(id: id)?.start.map { Fmt.shortDay($0) } ?? "next week"
        showUndo(change, "Moved to \(start)", symbol: "calendar.badge.clock")
    }

    /// "Apply from tomorrow" (or an edited change) on a check-in: the active phase moves by
    /// `delta` kcal a day from tomorrow, and the check-in is saved with the decision.
    func applyCheckIn(_ evaluation: CheckInEvaluation, delta: Double, decision: CheckInDecision = .applied) {
        let change = store.applyCheckIn(evaluation.snapshot, delta: delta, from: evaluation.applyFrom,
                                        weightKg: evaluation.input.weightKg, decision: decision)
        let sign = delta > 0 ? "+" : "−"
        showUndo(change, "\(sign)\(Fmt.energy(abs(delta))) a day from tomorrow", symbol: "checkmark.circle.fill")
    }

    /// Saves a check-in without a plan change ("Keep for now", or no proposal).
    func saveCheckIn(_ snapshot: CheckInSnapshot, message: String = "Check-in saved") {
        showUndo(store.saveCheckIn(snapshot), message, symbol: "checkmark.circle.fill")
    }

    /// The Monday of the latest check-in week: this week from the plan's check-in weekday on,
    /// else last week (what "Weekly Check-in…" and nina://checkin open).
    var currentCheckInWeek: DayKey {
        BodySchedule.onOrBefore(weekday: settings.plan.routine.checkInWeekday, today).startOfWeek()
    }

    /// The Progress tab on its body page (Mac and iPad sidebar: Body).
    func showProgress(_ page: ProgressPage = .body) {
        progressPage = page
        tab = .insights
        sidebar = page == .body ? .body : .insights
    }

    /// The measure sheet for today's due set: the full set when one is due, else the weekly sites.
    func measureNow() {
        let due = CoachContext.load(app: self, day: today).dueItems
        let mode: MeasureMode = due.contains(where: { $0.kind == .full }) ? .full : .weekly
        present(.measure(mode, nil))
    }

    /// The settings as the goals & settings import and export see them (with the latest weight).
    var settingsState: SettingsState {
        let store = self.store
        return SettingsState(profile: store.profile(), weight: store.weights().last?.kilograms ?? health.latestWeight ?? 0)
    }

    func updateSettings(_ change: (NinaProfile) -> Void) {
        store.updateProfile(change)
    }

    // MARK: Navigation helpers

    func show(day: DayKey) {
        selectedDay = day
        tab = .today
        sidebar = .today
    }

    func addFood(meal: String? = nil, day: DayKey? = nil) {
        sheet = .addFood(day: day ?? selectedDay, meal: meal)
    }

    /// Opens a sheet after the current one closed (one sheet at a time).
    func present(_ next: AppSheet) {
        guard sheet != nil else {
            sheet = next
            return
        }
        sheet = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            self?.sheet = next
        }
    }

    // MARK: Tour

    /// Opens the tour once after install, and the What's new steps after an update that added some.
    func offerTourIfNeeded() {
        guard !isSandbox, !launch.isDemo, tour == nil else { return }
        let steps = TourSchedule().stepsToOffer(NinaTour.catalog)
        guard !steps.isEmpty else { return }
        AppLog.info("Tour offered (\(steps.count) steps)", category: "tour")
        tour = TourRequest(steps: steps)
    }

    /// Replay from Settings or Help → Nina Tour. A sheet has to close first.
    func startTour() {
        guard sheet != nil else {
            tour = TourRequest(steps: NinaTour.catalog.allSteps)
            return
        }
        sheet = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            self?.tour = TourRequest(steps: NinaTour.catalog.allSteps)
        }
    }

    func finishTour() {
        TourSchedule().markSeen(NinaTour.catalog)
        tour = nil
        tourModel = nil
        offerCoachRemindersIfNeeded()
        // Still on the starting targets after the first tour: the guided goal setup, once.
        offerGoalSetupIfNeeded()
        // What's new after an update came first; a CSV copied before opening Nina is offered now.
        checkClipboardForImport()
    }

    // MARK: Coach reminders

    /// iPhone, which sends the coach's reminders by default: asks once per device "Turn on coach
    /// reminders?" (and with it for notification permission) as soon as a plan is set up – also a
    /// plan set up on another device and synced, or before this question existed. Waits until no
    /// sheet or tour is on screen (RootView calls it again when a sheet closes). The settings
    /// import and the plan editor ask on their own; the answer counts on every path.
    func offerCoachRemindersIfNeeded() {
        guard wantsCoachRemindersQuestion, !coachQuestionPending else { return }
        coachQuestionPending = true
        Task { @MainActor [weak self] in
            // Once a closing sheet is gone.
            try? await Task.sleep(for: .milliseconds(1200))
            guard let self else { return }
            self.coachQuestionPending = false
            if self.wantsCoachRemindersQuestion { self.askCoachReminders = true }
        }
    }

    /// Nothing else on screen or about to open (the tour or its "What's new" comes first).
    private var wantsCoachRemindersQuestion: Bool {
        guard PlatformInfo.isPhone, !isSandbox, !launch.isDemo, !askCoachReminders,
              sheet == nil, tour == nil, tourModel == nil,
              NotificationScheduler.shared.shouldOfferCoachReminders(before: CoachPlan(), after: settings.plan) else { return false }
        return TourSchedule().stepsToOffer(NinaTour.catalog).isEmpty
    }

    // MARK: URLs

    /// A nina:// link (`NinaLink`, where every route is listed and tested; docs/SIRI.md lists them
    /// for Shortcuts) or a CSV opened from Files. A nina:// host Nina doesn't know shows Today.
    func open(_ url: URL) {
        if url.scheme == AppInfo.urlScheme {
            if let link = NinaLink.parse(url, scheme: AppInfo.urlScheme) {
                open(link)
            } else {
                show(day: today)
            }
            return
        }
        // Not its name: a file's name can name the person (the log is copied for support).
        AppLog.info("Opened a file", category: "import")
        pendingImport = url
        // Import & Export or Import CSV is open already: the file goes into that sheet (ImportView
        // picks it up), instead of the sheet closing and opening again and losing its state.
        if sheetTakesImports { return }
        // The AI package is open: its answer goes there (AIPackageView picks it up).
        if case .aiPackage? = sheet { return }
        present(.importData(nil))
    }

    /// Opens a link: add (a meal the settings have; a day up to today; typed text goes into the
    /// search), log (a food's page, a saved meal's Adjust & Log), water (no ml: the glass size),
    /// weigh (check: always show the sheet first), measure (assessment: the body-fat sheet; a site
    /// key: that site only), daytype (no id: back to the schedule), check (an id the plan doesn't
    /// have only says so), review (an unknown phase shows Today) and the plain pages.
    func open(_ link: NinaLink) {
        switch link {
        case .add(let meal, let linkDay, let text):
            // A reminder's "Log Now" says which meal and day it was about (LogTarget: a day up to
            // today, at most 30 days back); typed text goes into the field.
            let day = linkDay.map { min($0, today) } ?? today
            if linkDay != nil { dayChosenAt = Date() }
            show(day: day)
            openComposer(meal != nil || linkDay != nil ? .link(day: linkDay, meal: knownMeal(meal)) : .elsewhere, text: text)
        case .log(let item, let meal):
            openLog(FoodRef(item), meal: knownMeal(meal))
        case .today(let linkDay):
            if linkDay != nil { dayChosenAt = Date() }
            show(day: linkDay ?? today)
        case .water(let ml):
            show(day: today)
            // No ml: the glass size. One that isn't an amount of water adds nothing and says so.
            guard let text = ml else {
                addWater(settings.waterGlass, day: today)
                return
            }
            guard let amount = WaterAmount.parse(text) else {
                toasts.show("\u{201C}\(text)\u{201D} isn't an amount of water – \(WaterAmount.rangeText) works", symbol: "questionmark.circle")
                return
            }
            addWater(amount, day: today)
        case .quick:
            present(.quickCalories(day: today, meal: nil))
        case .scan:
            show(day: today)
            present(.scanBarcode(day: today, meal: nil))
        case .photo(let meal, let linkDay):
            // The food camera (round 10, NinaCore `PhotoRoute`, `PhotoLogSheet`): a day up to
            // today, a meal the settings have.
            let day = linkDay.map { min($0, today) } ?? today
            if linkDay != nil { dayChosenAt = Date() }
            show(day: day)
            openPhotoLog(day: day, meal: knownMeal(meal))
        case .weigh(let value, let check):
            openWeighIn(value: value, confirm: check)
        case .measure(let raw):
            if raw == "assessment" {
                present(.assessment(nil))
            } else if let mode = raw.flatMap(MeasureMode.init(rawValue:)) {
                present(.measure(mode, nil))
            } else {
                measureNow()
            }
        case .checkIn:
            present(.checkIn(currentCheckInWeek))
        case .dayType(let typeID):
            show(day: today)
            // A missing id means back to the schedule; an id the plan doesn't have writes nothing.
            if let id = typeID, settings.plan.dayType(id: id) == nil {
                toasts.show("No day type \u{201C}\(id)\u{201D} in your plan", symbol: "questionmark.circle")
                return
            }
            setDayType(typeID, on: today)
        case .check(let checkID, let state):
            show(day: today)
            guard let id = checkID else { return }
            // An id the plan doesn't have (a typo in a Shortcut, a deleted check) writes nothing.
            guard settings.plan.check(id: id) != nil else {
                toasts.show("No daily check \u{201C}\(id)\u{201D} in your plan", symbol: "questionmark.circle")
                return
            }
            setCheck(id, on: today, state: state)
        case .importCSV:
            present(.quickImport(nil))
        case .plan:
            present(.plan)
        case .progress:
            showProgress(.body)
        case .review(let phaseID):
            if let phase = phaseID, settings.plan.phase(id: phase) != nil {
                present(.phaseReview(phase))
            } else {
                show(day: today)
            }
        case .foods:
            foodsPage = .foods
            tab = .foods
            sidebar = .foods
        case .settings:
            present(.settings)
        case .search:
            // A quick action (QuickActions.swift): Search, its field ready to type.
            sheet = nil
            tab = .search
            sidebar = .search
            searchFocusRequest += 1
        case .savedMeal(let id, let meal):
            // A quick action's usual saved meal (QuickActions.swift): logged right away, with Undo.
            show(day: today)
            guard let uuid = UUID(uuidString: id), let recipe = store.recipe(uuid), recipe.deletedAt == nil,
                  recipe.recipeKind == .meal else {
                toasts.show("That saved meal isn't in Nina any more", symbol: "questionmark.circle")
                return
            }
            logRecipe(recipe, day: today, meal: knownMeal(meal) ?? suggestedMeal().id)
        case .ask(let text):
            askNina(text) // AppModel+AskNina.swift
        case .score(let linkDay):
            // The day's nutrition score sheet (NutritionScoreSheet.swift); Today when the score is
            // switched off (Settings → Show nutrition score) or the day is still ahead.
            let day = linkDay ?? today
            guard settings.synced.nutritionScore, day <= today else {
                show(day: today)
                return
            }
            if linkDay != nil { dayChosenAt = Date() }
            show(day: day)
            present(.nutritionScore(day: day))
        case .call(let reason):
            // Round 10: a check-in (AppModel+Call.swift; the Mac opens Log Food). A plain link shows
            // Start – the microphone waits for a tap; right after Talk to Nina it starts at once.
            startCall(reason: reason, origin: CallLaunch.linkOrigin())
        }
    }

    /// A meal id the settings have; nil for any other.
    private func knownMeal(_ id: String?) -> String? {
        guard let id else { return nil }
        return settings.meals.contains(where: { $0.id == id }) ? id : nil
    }

    /// nina://log: a saved meal opens Adjust & Log, a food its Portion page in the log sheet
    /// (today, `meal` or the meal of the hour); one that is gone (or a library still loading at
    /// launch) the log sheet.
    private func openLog(_ ref: FoodRef, meal: String?) {
        show(day: today)
        let slot = meal ?? suggestedMeal().id
        if ref.kind == .recipe, let id = ref.uuid, let recipe = store.recipe(id), recipe.deletedAt == nil,
           recipe.recipeKind == .meal {
            adjustAndLog(recipe, day: today, meal: slot)
        } else if let record = library.record(ref) {
            openPortion(record, day: today, meal: slot)
        } else {
            present(.addFood(day: today, meal: slot))
        }
    }

    /// nina://weigh: a plausible value is saved right away (Undo in the toast); anything else
    /// opens the weigh-in sheet, prefilled with the value when there is one. `confirm` (the "is that
    /// right?" notification) always opens the sheet first, whatever this launch can compare with.
    private func openWeighIn(value text: String?, confirm: Bool = false) {
        guard let text, let kilograms = NumberText.parse(text.replacingOccurrences(of: "kg", with: "")
            .trimmingCharacters(in: .whitespaces)) else {
            present(.weight(nil))
            return
        }
        if confirm {
            pendingWeighIn = kilograms
            present(.weight(nil))
            return
        }
        let signal = store.weightSignal(adding: healthWeightReadings, settings: settings)
        if case .ok = signal.sanity(kilograms, on: today) {
            show(day: today)
            logWeight(kilograms, day: today)
        } else {
            pendingWeighIn = kilograms
            present(.weight(nil))
        }
    }

    // MARK: Launch arguments (screenshots in CI)

    /// `-Demo -DemoScreen <name>` opens a screen; `-Tour` / `-TourStep <id>` open the tour.
    private func applyLaunchOptions() {
        if launch.resetTour { TourSchedule().reset() }
        if launch.isDemo { BodyPhotosDemo.seed(container.mainContext, today: today) }
        if launch.isDemo { TodayHeroStyle.prepareDemo(screen: launch.screen) } // the band, unless `today-full`
        // One time of day for every screenshot: 7:30 for the morning, else 12:30 (the bar says
        // "Today's Lunch", Log Food opens on Lunch) – the same whenever the CI Mac runs.
        if launch.isDemo { demoMinutes = launch.screen == "today-morning" ? 7 * 60 + 30 : 12 * 60 + 30 }
        switch launch.screen {
        case "foods":
            tab = .foods
            sidebar = .foods
        case "plan":
            tab = .plan
            sidebar = .plan
        case "insights":
            showProgress(.nutrition)
        case "recipes":
            sidebar = .recipes
            tab = .foods
            foodsPage = .recipes
        case "mealadjust":
            sheet = demoMealAdjustSheet // AppModel+MealAdjust.swift
        case "body":
            showProgress(.body)
        case "measure":
            sheet = .measure(.full, nil)
        case "checkin":
            sheet = .checkIn(currentCheckInWeek)
        case "myplan":
            sheet = .plan
        case "photos":
            sheet = .photos(.compare(.front))
        case "phase":
            sheet = .phase(demoPhaseID)
        case "review":
            if let id = demoPhaseID { sheet = .phaseReview(id) }
        case "create":
            sheet = .create
        case "add":
            sheet = .addFood(day: today, meal: "dinner")
        case "add-quick":
            // The log sheet with a typed meal (FoodSearchView fills it in), so the quick-add card shows.
            sheet = .addFood(day: today, meal: "lunch")
        case "quick":
            sheet = .addFood(day: today, meal: "snack")
        case "food":
            if let banana = library.record(FoodRef("usda:09040")) ?? library.records.first { sheet = .food(banana) }
        case "goals":
            sheet = .goals
        case "import":
            sheet = .importData(.foods)
        case "importbody":
            sheet = .importData(.measurements)
        case "quickimport":
            sheet = .quickImport(ImportLoadedFile(name: "Clipboard", text: ImportClipboard.demoText))
        case "aipackage":
            sheet = .aiPackage
        case "settings":
            // The Mac shows its Settings window for this shot (MacRoot), not the iPhone's sheet.
            #if os(macOS)
            break
            #else
            sheet = .settings
            #endif
        case "nutrition":
            sheet = .dayNutrition(today)
        // Round 6: the gallery, the widget faces and the screens the groups restyle.
        case "portion":
            if let banana = library.record(FoodRef("usda:09040")) ?? library.records.first {
                demoPortion = banana
                sheet = .addFood(day: today, meal: "dinner")
            }
        case "weighin":
            sheet = .weight(nil)
        case "checkin-next":
            // Straight to the last step ("Next week"), as a draft the sheet picks up on open.
            let week = currentCheckInWeek
            CheckInSheetDraft.byWeek[week] = CheckInSheetDraft(ratings: CheckInRatings(), note: "", page: 3, redo: false)
            sheet = .checkIn(week)
        // Round 7.
        case "add-tomorrow":
            // The log sheet on tomorrow: "Plan Food" – what is added there is planned.
            sheet = .addFood(day: today.adding(days: 1), meal: "dinner")
        case "today-full", "today-end", "today-morning":
            // The full summary card, the end of the day (water, the day's tools), an empty morning
            // with the usual meals as chips (TodayDemo.swift).
            prepareTodayDemo(launch.screen ?? "")
        case "add-notfound":
            // The log sheet with a food Nina doesn't know: Create, Scan and Quick Calories right there.
            sheet = .addFood(day: today, meal: "dinner")
        case "goalsetup":
            // The guided goal setup on its first page (GoalSetupFlow.swift).
            sheet = .goalSetup(start: .about)
        case "goalsetup:result":
            // The guided goal setup's last page: the targets it worked out.
            sheet = .goalSetup(start: .targets)
        case let screen? where screen.hasPrefix("search:"):
            // `search:egg`: Search with "egg" typed in (GlobalSearchView reads the text).
            tab = .search
            sidebar = .search
        case "siri":
            // Settings → Siri & Shortcuts: the phrases and the snippets (SiriShortcutsView.swift).
            sheet = .siriShortcuts
        case "reminders":
            // Settings → Reminders with the water reminders (HealthAndReminders.swift).
            sheet = .reminders
        // Round 8: an AI Package answer in the import preview – only adds, day by day.
        case "aipackageanswer":
            sheet = .quickImport(ImportLoadedFile(name: AIPackage.answerFileName, text: AIPackageDemo.answer(today: today)))
        // Round 8: nutrient markers, patterns and the "Your day" detail (of yesterday, a full day).
        case "markers":
            sheet = .markers(nil)
        case "patterns":
            sheet = .patterns(nil)
        case "daysummary":
            selectedDay = today.adding(days: -1)
            sheet = .daySummary(today.adding(days: -1))
        // Round 8: Ask Nina's made-up chat (no network) and Settings → AI.
        case "aichat", "aichat:new":
            // aichat:new – an empty chat: Nina's greeting and the suggestions (Unison Buddy).
            AskNina.demoStartsEmpty = launch.screen == "aichat:new"
            #if os(macOS)
            sidebar = .ask
            #else
            sheet = .aiChat
            #endif
        case "aisettings":
            sheet = .aiSettings
        // Round 12: testing notes with made-up notes (`TestingNotesDemo`): the list, the editor
        // with a drawn screen, and Today with the floating testing button (iPhone and iPad).
        case "testing-notes":
            TestingSession.shared.showsList = true
        case "testing-note":
            TestingSession.shared.draft = TestingNotesDemo.draft()
        case "testing-button":
            break
        // Round 11: Settings → AI → What Nina Remembers with made-up notes (`AIAssistant.demoMemory`).
        case "ai-memory":
            AISettingsView.demoOpensMemory = true
            sheet = .aiSettings
        // Round 8: the "Your day" card (and its detail) with a made-up evening summary from Ask
        // Nina – nothing is sent (NinaCore `AIDayNote.demoText`).
        case "daysummary:ai":
            AIDayNotes.demo.showsDemoNote = true
            selectedDay = today.adding(days: -1)
        case "daysummary:aidetail":
            AIDayNotes.demo.showsDemoNote = true
            selectedDay = today.adding(days: -1)
            sheet = .daySummary(today.adding(days: -1))
        // Round 9: the bar that names the day, the calmer meals, the field at the bottom of Log Food
        // and Nina's quick log (all made-up demo data; nothing is sent).
        case "today-yesterday", "today-protein", "today-scrolled":
            // Yesterday with nothing logged (one copy row), the protein pills with Snacks counting,
            // Today scrolled to Dinner (TodayDemo.swift; TodayView does the scrolling).
            prepareTodayDemo(launch.screen ?? "")
        case "add-omni", "add-words", "add-ask", "add-nina":
            // Log Food as the bar opens it: the field at the bottom, the day and meal above it
            // (FoodSearchView types the demo text of add-words, add-ask and add-nina).
            openComposer(.shown(day: today))
        case "add-meals":
            // The Your meals tiles (DemoData's saved meals).
            sheet = .addFood(day: today, meal: "breakfast")
        case "quicklog", "quicklog-error", "quicklog-working":
            // Nina's rows in the meal cards: one logging, one done – or one that couldn't reach Nina.
            // `quicklog` shows the done report, `quicklog-working` the same rows at Lunch (the
            // names streaming in, Stop; TodayView scrolls).
            prepareTodayDemo(launch.screen ?? "")
            QuickLog.demo.seedDemo(app: self, failed: launch.screen == "quicklog-error")
        default:
            // Round 10: each package's own screens (they return false for any other name) – the
            // review, the lean Today, the score, the food camera and the check-in (which moves
            // `demoMinutes` to 20:30, so it runs after the line above). Then "gallery",
            // "gallery:<section>", "widgets" (ComponentGallery.swift).
            guard let screen = launch.screen else { break }
            if demoScreenReview(screen) || demoScreenToday(screen) || demoScreenScore(screen)
                || demoScreenPhoto(screen) || demoScreenCall(screen) {
                break
            }
            if let page = DemoPage.demo(screen) { sheet = .demo(page) }
        }
        if launch.startTour { startTour() }
    }

    /// The phase the `phase` and `review` screenshots show: the active one, else the first.
    private var demoPhaseID: String? {
        settings.plan.activePhase(on: today)?.id ?? settings.plan.phases.first?.id
    }
}

/// The device's "Later" taps on coach cards (UserDefaults, never synced): card key → day.
enum CoachLater {
    static let key = "nina.coach.later"
    /// Older taps no longer matter (the longest snooze is 7 days; "Welcome back" ends 3 days
    /// after a pause).
    static let keepDays = 60

    static func load(today: DayKey, defaults: UserDefaults = .standard) -> [String: DayKey] {
        let stored = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        let oldest = today.adding(days: -keepDays)
        var result: [String: DayKey] = [:]
        for (card, raw) in stored {
            if let day = DayKey(raw), day >= oldest { result[card] = day }
        }
        return result
    }

    static func save(_ dismissals: [String: DayKey], defaults: UserDefaults = .standard) {
        defaults.set(dismissals.mapValues(\.rawValue), forKey: key)
    }
}
