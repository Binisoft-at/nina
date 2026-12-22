#if os(iOS)
import UIKit
import SwiftUI
import BinisoftKit
import NinaCore

// Home Screen quick actions (iPhone and iPad): touch and hold Nina's icon for Log Food, your
// usual of the meal of the hour ("Log Overnight Oats"), Add Water and Weigh In (or Quick
// Calories) – NinaCore `QuickActionPlan`. Each is a nina:// link the app opens like any other
// (`NinaIntentRoute` → `AppModel.open`); on a cold start it waits until the app is ready.
// SwiftUI has no quick-action API: the app delegate hands SwiftUI's window scene a scene delegate
// of Nina's that only takes the quick actions (nothing else: links and files keep arriving at
// `.onOpenURL`). The Mac keeps BinisoftKit's MainWindowGuard.

/// NinaApp's `@UIApplicationDelegateAdaptor`: a quick action that started Nina, and the scene
/// delegate for the ones that come while it runs.
final class NinaAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Cold start: the quick action comes with the scene.
        if let item = options.shortcutItem {
            NinaQuickActions.handle(item)
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = NinaSceneDelegate.self
        return configuration
    }
}

/// Only the quick actions while Nina runs (warm start). No `scene(_:openURLContexts:)` or
/// `scene(_:continue:)` here: SwiftUI keeps delivering links, files and Handoff to the views.
final class NinaSceneDelegate: UIResponder, UIWindowSceneDelegate {
    /// A scene delegate of the app's own takes the window's tint from the system, not from the
    /// AccentColor asset: set it again, so UIKit-drawn parts (tab bar, pickers, the tour card's
    /// `Color.accentColor`) stay Nina's green.
    func sceneWillEnterForeground(_ scene: UIScene) { Self.tint(scene) }
    func sceneDidBecomeActive(_ scene: UIScene) { Self.tint(scene) }

    private static func tint(_ scene: UIScene) {
        guard let accent = UIColor(named: "AccentColor") else { return }
        for window in (scene as? UIWindowScene)?.windows ?? [] where window.tintColor != accent {
            window.tintColor = accent
        }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(NinaQuickActions.handle(shortcutItem))
    }
}

@MainActor
enum NinaQuickActions {
    /// The link a quick action carries.
    static let urlKey = "url"

    /// Opens a quick action's link; false for one that isn't Nina's.
    @discardableResult
    static func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard let link = item.userInfo?[urlKey] as? String, NinaLink.parse(link, scheme: AppInfo.urlScheme) != nil else { return false }
        AppLog.info("Quick action: \(item.type)", category: "app")
        NinaIntentRoute.open(link)
        return true
    }

    /// Sets the quick actions for now (Nina goes to the background; the nightly refresh): the
    /// meal of the hour, its usual while it's still empty, the glass size, whether the morning
    /// weigh-in is missing. The demo and the practice page show none.
    static func update(app: AppModel, now: Date = Date()) {
        guard NinaRefresh.isAllowed(app) else {
            UIApplication.shared.shortcutItems = []
            return
        }
        let items = plan(app: app, now: now)
        let prefix = (Bundle.main.bundleIdentifier ?? "at.binisoft.nina") + "."
        UIApplication.shared.shortcutItems = items.map { item in
            UIApplicationShortcutItem(type: prefix + item.type, localizedTitle: item.title, localizedSubtitle: item.subtitle,
                                      icon: UIApplicationShortcutIcon(systemImageName: item.symbol),
                                      userInfo: [urlKey: item.link.string(scheme: AppInfo.urlScheme) as NSString])
        }
    }

    /// The four actions (`QuickActionPlan`).
    static func plan(app: AppModel, now: Date = Date()) -> [QuickActionPlan.Item] {
        let store = app.store
        let settings = app.settings
        let today = settings.today(now: now)
        let meal = store.suggestedMeal(now: now)
        let empty = !store.entries(on: today).contains { $0.meal == meal.id }
        let usual = empty ? store.usualMeals([meal.id], before: today, limit: 1)[meal.id]?.first : nil
        var weighInDue = false
        if settings.plan.isSetUp {
            let signal = store.weightSignal(adding: app.healthWeightReadings, settings: settings)
            weighInDue = signal.morning(on: today) == nil
        }
        return QuickActionPlan.items(meal: meal, usual: usual, glass: settings.waterGlass, weighInDue: weighInDue,
                                     energy: { Fmt.energy($0) })
    }
}
#endif
