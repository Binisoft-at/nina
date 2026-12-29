import SwiftUI
import SwiftData
import BinisoftKit
#if os(macOS)
import AppKit
#endif

@main
struct NinaApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MainWindowGuard.self) private var windowGuard
    #endif
    #if os(iOS)
    // Home Screen quick actions (QuickActions.swift).
    @UIApplicationDelegateAdaptor(NinaAppDelegate.self) private var appDelegate
    #endif
    @Environment(\.scenePhase) private var scenePhase
    @State private var app: AppModel

    init() {
        AppLog.bootstrap(appName: AppInfo.name)
        BinisoftTips.configure()
        #if os(iOS)
        // Unison's paper white and navy for the kit's pages, lists and cards too (Create sheet, App
        // Log, Where Your Data Lives, the AI settings, consent and model list). The Mac keeps the
        // system's colours, as Nina's own screens do there.
        BinisoftSurfaces.page = NinaColor.screen
        BinisoftSurfaces.card = NinaColor.card
        #endif
        // The kit's prominent buttons (the tour card's Continue, Next and Done; the AI setup's Show
        // What Is Sent, Agree and Check and Save) carry white labels: on Nina's fill, as Nina's own
        // (white on the dark mint accent is 2.35 : 1).
        BinisoftSurfaces.actionFill = NinaColor.actionFill
        NotificationScheduler.shared.activate()
        #if os(macOS)
        // One window: no tab bar (and no tab "+" that would open a second window on the same state).
        NSWindow.allowsAutomaticWindowTabbing = false
        // Which window is key (toasts), and the main window when Nina becomes active without one.
        MacWindowState.shared.start()
        #endif
        let opened = Persistence.shared
        let model = AppModel(container: opened.container, mode: opened.mode)
        _app = State(initialValue: model)
        #if os(iOS)
        // Widget and control buttons write through the app from now on; taps that waited apply.
        WidgetActionRunner.install(app: model)
        #endif
        #if os(macOS)
        // Nina in the menu bar (MenuBar.swift): an AppKit status item, set up once launching is
        // done. Not a SwiftUI MenuBarExtra scene – with one, macOS didn't open the main window.
        NinaMenuBarController.shared.start(app: model)
        #endif
    }

    var body: some Scene {
        // One main window: every window would share AppModel's sheet, tour and sidebar, so CSV
        // files and nina:// links go to the open window (a new one only when none is open). iPad
        // runs one scene (UIApplicationSupportsMultipleScenes is off).
        WindowGroup(id: "main") {
            RootView()
                .environment(app)
                .modelContainer(app.container)
                .appearanceFromSettings()
                // Nina's green for every control, also where the window lost the asset's accent.
                .tint(NinaColor.accent)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        app.becameActive()
                        #if os(iOS)
                        // Taps on widgets that waited, and the toast with Undo for the last one.
                        WidgetActionRunner.becameActive()
                        #endif
                    }
                }
        }
        .defaultSize(width: 1120, height: 780)
        #if os(macOS)
        // macOS may otherwise finish launching without the main window (see MainWindowGuard).
        .defaultLaunchBehavior(.presented)
        #endif
        .handlesExternalEvents(matching: ["*"])
        #if os(iOS)
        // The nightly background refresh (BackgroundRefresh.swift).
        .backgroundTask(.appRefresh(NinaRefresh.identifier)) { [app] in
            await NinaRefresh.run(app)
        }
        #endif
        .commands {
            NinaCommands(app: app)
        }

        #if os(macOS)
        // Settings window: a tab per topic (SettingsMacTabs.swift; SettingsWindowContent in
        // MainWindow.swift: its own toasts and sheets).
        Settings {
            SettingsWindowContent()
                .environment(app)
                .modelContainer(app.container)
                .appearanceFromSettings()
                .tint(NinaColor.accent)
                .frame(minWidth: 580, minHeight: 520)
        }

        // Round 12: testing notes (Help → Add Testing Note…, test builds only; Testing/).
        Window("Testing Notes", id: TestingNotesWindow.id) {
            TestingNotesWindow()
                .environment(app)
                .modelContainer(app.container)
                .appearanceFromSettings()
                .tint(NinaColor.accent)
        }
        .defaultSize(width: 520, height: 640)
        .commandsRemoved()
        #endif
    }
}
