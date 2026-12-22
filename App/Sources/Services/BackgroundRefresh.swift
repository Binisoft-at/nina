import Foundation
import SwiftData
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
import BackgroundTasks
#endif

// Nina without a window: a notification button ("Log My Usual", "+ 250 ml", "Make It Tennis"),
// Apple Health waking it after a weigh-in or a workout, and the nightly background refresh. Those
// launches write through the store and keep the widgets and reminders current, but don't build
// the food library (nothing searches there) – it is built when Nina comes to the front.

/// Whether this launch runs in the background, and the food library it leaves for later.
@MainActor
enum NinaBackgroundLaunch {
    /// Nina runs without a window in front (iPhone and iPad; the Mac never says so).
    static var isInBackground: Bool {
        #if os(iOS)
        return UIApplication.shared.applicationState == .background
        #else
        return false
        #endif
    }

    /// The food library was left for later by a background launch.
    private(set) static var libraryWaits = false

    /// In the background the food library isn't built: true then (and it is built when Nina
    /// comes to the front, `buildWaitingLibrary`). Siri and "Type It…" build their own when they
    /// need one (`NinaIntentContext.readyLibrary`).
    static func defersLibrary() -> Bool {
        guard isInBackground else { return false }
        libraryWaits = true
        return true
    }

    /// Nina came to the front: the library a background launch left for later is built now, off
    /// the main thread.
    static func buildWaitingLibrary(_ app: AppModel) {
        guard libraryWaits else { return }
        libraryWaits = false
        app.library.rebuildInBackground(context: app.container.mainContext, language: app.settings.language)
    }
}

/// The nightly background refresh (iPhone and iPad): shortly after the diary day starts, iOS may
/// wake Nina for a moment – a new day, the routines' meals planned for it, Apple Health read
/// again, the widgets, the watch and the reminders made current – so the Lock Screen and the
/// watch face show the new day before Nina is opened. iOS decides if and when (it learns from
/// how Nina is used); nothing depends on it.
@MainActor
enum NinaRefresh {
    /// The task's id: the app's bundle id + ".refresh" (Info.plist BGTaskSchedulerPermittedIdentifiers
    /// lists "$(APP_BUNDLE_ID).refresh").
    static var identifier: String { (Bundle.main.bundleIdentifier ?? "at.binisoft.nina") + ".refresh" }

    /// The task runs and asks for the next one only for the real diary: never for the demo, the
    /// tour's practice page or a store that isn't saved.
    static func isAllowed(_ app: AppModel) -> Bool {
        !app.isSandbox && !app.launch.isDemo && !app.store.isInMemory
    }

    /// Asks iOS for the next background refresh: twenty minutes after the next diary day starts
    /// (Nina goes to the background). A request made again replaces the one before.
    static func schedule(_ app: AppModel) {
        #if os(iOS)
        guard isAllowed(app) else { return }
        let start = app.today.adding(days: 1).start(dayStartHour: app.settings.dayStartHour)
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = start.addingTimeInterval(20 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            AppLog.debug("Background refresh not scheduled: \(error.localizedDescription)", category: "app")
        }
        #endif
    }

    /// The background refresh itself (NinaApp's `.backgroundTask(.appRefresh(…))`).
    static func run(_ app: AppModel) async {
        guard isAllowed(app) else { return }
        PerfTrace.note("background refresh")
        schedule(app)
        // A new day: the routines' meals for it are planned (once this launch may plan) and
        // everything refreshes; the food library waits for the front (`NinaBackgroundLaunch`).
        app.checkDay()
        #if os(iOS)
        // Apple Health can only be read while the iPhone is unlocked.
        if UIApplication.shared.isProtectedDataAvailable, app.health.isAvailable {
            await app.health.refreshReadings()
        }
        #endif
        app.refresh(reason: "background", libraryInBackground: true)
        #if os(iOS)
        NinaQuickActions.update(app: app)
        #endif
        AppLog.info("Background refresh done", category: "app")
    }
}

/// Into the background (iPhone and iPad): the Home Screen quick actions follow the time of day,
/// and the next nightly refresh is asked for. AppModel calls it when the app leaves the front.
@MainActor
enum NinaSystemHooks {
    /// The app's model (not the tour's practice page): notification buttons answered in the
    /// background write through it when it is there (its toast, Undo and Apple Health), even
    /// before its first refresh. Set at launch (`HealthBackgroundDelivery.start`).
    static weak var app: AppModel?

    static func enteredBackground(_ app: AppModel) {
        #if os(iOS)
        NinaQuickActions.update(app: app)
        NinaRefresh.schedule(app)
        #endif
    }

    /// Nina came to the front: the library a background launch left out, Spotlight's foods, and
    /// the meal names and saved meals Siri knows.
    static func becameActive(_ app: AppModel) {
        NinaBackgroundLaunch.buildWaitingLibrary(app)
        NinaSpotlight.update(app: app)
        NinaShortcutNames.update(app: app)
    }
}
