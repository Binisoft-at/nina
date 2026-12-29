#if os(macOS)
import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

// The Mac Settings window (⌘,) as a Mac preferences window: one tab per topic, no pages pushed
// inside a tab. What iPhone and iPad push (Where Your Data Lives, Recently Deleted, Hidden Foods,
// App Log) opens as a sheet on this window; Goals has no link to a second plan editor, since My
// Plan is a tab of its own. The window itself (toasts, sheets, the tour) is `SettingsWindowContent`
// in MainWindow.swift. iPhone and iPad keep `SettingsView`, which shares these sections.

/// The tabs, the one shown last remembered on this Mac.
enum MacSettingsTab: String, CaseIterable, Hashable {
    case general, goals, plan, meals, reminders, siri, ai, data, about

    /// The tab shown last (UserDefaults, this Mac only).
    static let storageKey = "nina.mac.settingsTab"

    /// Settings opens on this tab (an open Settings window switches to it at once).
    static func select(_ tab: MacSettingsTab) {
        UserDefaults.standard.set(tab.rawValue, forKey: storageKey)
    }

    /// `-DemoScreen settings` (General) or `settings-<tab>` for the screenshots; nil for any other
    /// screen.
    static func demo(_ screen: String?) -> MacSettingsTab? {
        guard let screen, screen.hasPrefix("settings") else { return nil }
        let name = String(screen.dropFirst("settings".count).drop { $0 == "-" || $0 == ":" })
        return MacSettingsTab(rawValue: name) ?? .general
    }
}

/// The sheets of the Settings window: they open on it, not on the main window.
enum MacSettingsSheet: String, Identifiable {
    case importData, dataLocation, trash, hiddenFoods, appLog

    var id: String { rawValue }
}

/// The tabs: General, Goals, My Plan, Meals, Reminders, Siri, AI, Data, About – each page at most 640 pt
/// wide, centred, however wide the window is.
struct MacSettingsTabs: View {
    @Binding var tab: MacSettingsTab
    /// Opens one of the window's sheets.
    let open: (MacSettingsSheet) -> Void

    /// A tab page's readable width.
    static let pageWidth: CGFloat = 640

    var body: some View {
        TabView(selection: $tab) {
            Tab("General", systemImage: "gearshape", value: MacSettingsTab.general) {
                page { MacGeneralSettings() }
            }
            Tab("Goals", systemImage: "target", value: MacSettingsTab.goals) {
                page { GoalsView(showsDone: false, showsPlanLink: false, title: "Goals", inSettingsWindow: true) }
            }
            Tab("My Plan", systemImage: "list.bullet.clipboard", value: MacSettingsTab.plan) {
                page { PlanEditorView(showsDone: false) }
            }
            Tab("Meals", systemImage: "fork.knife", value: MacSettingsTab.meals) {
                page { MealsSettingsView(inSettingsWindow: true) }
            }
            Tab("Reminders", systemImage: "bell.badge", value: MacSettingsTab.reminders) {
                page { RemindersView() }
            }
            Tab("Siri", systemImage: "waveform", value: MacSettingsTab.siri) {
                page { SiriShortcutsView() }
            }
            Tab("AI", systemImage: "sparkles", value: MacSettingsTab.ai) {
                page { AISettingsView() }
            }
            Tab("Data", systemImage: "externaldrive", value: MacSettingsTab.data) {
                page { MacDataSettings(open: open) }
            }
            Tab("About", systemImage: "info.circle", value: MacSettingsTab.about) {
                page { MacAboutSettings() }
            }
        }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let root: Content = content()
        return NavigationStack {
            root.readableWidth(Self.pageWidth)
        }
    }
}

/// General: the diary (food names, day start, water glass), Show nutrition score, the look (Appearance, Nina on screen),
/// the menu bar and help.
struct MacGeneralSettings: View {
    @Environment(AppModel.self) private var app
    @Environment(\.settingsWindowActions) private var windowActions

    var body: some View {
        Form {
            SettingsDiarySection()
            // Round 10: Show nutrition score (SettingsScore.swift).
            SettingsScoreSection()
            // Appearance and Nina on screen (SettingsBuddy.swift).
            SettingsLookSection()
            NinaMenuBarSettingsSection()
            SettingsHelpSection { replayTour() }
        }
        .formStyle(.grouped)
        .navigationTitle("General")
    }

    /// In the main window: the Settings window closes first.
    private func replayTour() {
        if let windowActions {
            windowActions.replayTour()
        } else {
            app.startTour()
        }
    }
}

/// Data: iCloud sync, Import & Export, Back Up Everything, Recently Deleted, Hidden Foods, Thalia
/// and the app log – rows with a chevron, each opening its page as a sheet on the Settings window.
struct MacDataSettings: View {
    let open: (MacSettingsSheet) -> Void

    var body: some View {
        Form {
            MacSyncSection { open(.dataLocation) }
            Section("Your data") {
                row("Import & Export", symbol: "square.and.arrow.up.on.square.fill") { open(.importData) }
                // Import & Export opens and starts Back Up Everything (the folder picker follows).
                row("Back Up Everything", symbol: "externaldrive.fill") {
                    ImportBackupRequest.request()
                    open(.importData)
                }
                row("Recently Deleted", symbol: "trash.fill") { open(.trash) }
                row("Hidden Foods", symbol: "eye.slash.fill") { open(.hiddenFoods) }
            }
            ThaliaSettingsSection()
            HeraSettingsSection()
            // Round 12: testing notes (test builds, or while notes are kept; Testing/TestingSettings.swift).
            TestingMacSettingsSection()
            Section {
                row("App Log", symbol: "doc.text.magnifyingglass") { open(.appLog) }
            } header: {
                Text("Diagnostics")
            } footer: {
                Text(SettingsView.diagnosticsFooter)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Data")
    }

    private func row(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            SettingsTileRow(title, symbol: symbol, hue: .app, trailing: .chevron)
        }
        .settingsRowButton()
        .accessibilityHint("Opens \(title)")
    }
}

/// iCloud & Data as on iPhone (the kit's `SyncStatusSection`), with "Where Your Data Lives" as a
/// sheet instead of a pushed page.
private struct MacSyncSection: View {
    let showDataLocation: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        let monitor = app.sync
        Section {
            SettingsTileRow("iCloud sync", symbol: "icloud.fill", hue: .app, detail: monitor.summary,
                            status: SettingsSummary.syncTone(monitor))
            if monitor.state.mode.isSynced {
                LabeledContent("iCloud account", value: monitor.state.account.title)
            }
            if let error = monitor.state.lastError {
                Label(error, systemImage: NinaTone.alert.symbol)
                    .font(NinaFont.note)
                    .foregroundStyle(NinaColor.alertInk)
            }
            Button(action: showDataLocation) {
                SettingsTileRow("Where Your Data Lives", symbol: "lock.icloud.fill", hue: .app, trailing: .chevron)
            }
            .settingsRowButton()
        } header: {
            Text("iCloud & Data")
        } footer: {
            Text(SettingsView.syncFooter)
        }
        .task { await monitor.refreshAccount() }
    }
}

/// About: Nina with the version (`SettingsAboutHeader`), where the data is kept, and the food data
/// with its sources and licences.
struct MacAboutSettings: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Form {
            Section {
                SettingsAboutHeader()
                LabeledContent("Storage", value: app.mode.title)
                LabeledContent("Built-in foods", value: "\(app.library.catalog.foods.count)")
            }
            AboutDataSections()
        }
        .formStyle(.grouped)
        .navigationTitle("About")
    }
}

/// A sheet of the Settings window. The pages get a Done button (Esc closes them too); Import &
/// Export has its own Close.
struct MacSettingsSheetContent: View {
    let sheet: MacSettingsSheet
    let close: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        switch sheet {
        case .importData:
            ImportView(initialKind: nil)
        case .dataLocation:
            page { DataLocationView(sections: SettingsView.dataSections, monitor: app.sync) }
        case .trash:
            page { TrashView() }
        case .hiddenFoods:
            page { HiddenFoodsView() }
        case .appLog:
            page { LogView(appName: AppInfo.name, mode: app.mode) }
        }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let root: Content = content()
        return NavigationStack {
            root
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { close() }
                            .keyboardShortcut(.cancelAction)
                            .ninaConfirmTint()
                    }
                }
        }
        .sheetFrame(minWidth: 520, minHeight: 480)
    }
}
#endif
