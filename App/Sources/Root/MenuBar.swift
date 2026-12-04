#if os(macOS)
import AppKit
import Observation
import SwiftUI
import BinisoftKit
import NinaCore

// Nina in the Mac's menu bar: a ring that fills as the day's calories are eaten (round 6; the
// fork and knife without a calorie target) with "1,234 left" next to it, and a menu with today's
// calories, protein and water, Today's Checks (a click ticks one off or opens it again, with Undo),
// a glass of water, Log Food…, Weigh In…, Open Nina and Settings… – also while Nina is in the
// background. Settings → Menu Bar turns it off (this Mac only, on by default); ⌘-dragging it out
// of the menu bar turns the switch off too.
//
// An AppKit status item (`NinaMenuBarController`), not a SwiftUI `MenuBarExtra` scene: with that
// scene in the app, macOS finished launching without the main window (and the reopen event of
// `MainWindowGuard` didn't open one either). The app's scenes stay the main window and Settings.
//
// It always shows and acts on the real diary's today (never the tour's practice page). Log Food…
// and Weigh In… bring the main window forward first (MainWindow.swift) – opened again after ⌘W –
// and open the sheet there; a sheet or the tour that is already open stays, so nothing half-filled
// is replaced. Adding water doesn't bring Nina forward.

/// The switches and the numbers behind the menu bar item.
enum NinaMenuBar {
    /// "Show in menu bar" (UserDefaults, this Mac only).
    static let showKey = "nina.mac.menuBar"
    /// "Calories left next to the icon" (UserDefaults, this Mac only).
    static let titleKey = "nina.mac.menuBar.title"
    static let symbol = "fork.knife"

    /// Today's numbers. The same sum as Today's ring (TodayView `progress`), so both always say
    /// the same.
    @MainActor
    static func summary(_ app: AppModel) -> NinaMenuBarSummary {
        let day = app.today
        let settings = app.settings
        let store = app.store
        let water: Double = store.water(on: day).map(\.amount).reduce(0, +)
        let totals = DayTotals(day: day, entries: store.entries(on: day).map(\.facts), water: water)
        // Read live like Today does (never stored); the Mac has no Apple Health, so this is 0 there.
        let bonus: Double = app.health.activeEnergyToday * settings.activityBonusShare
        let progress = DayProgress(totals: totals, targets: settings.targets(for: day), activityBonus: bonus)
        return NinaMenuBarSummary(progress: progress, emoji: settings.todayCoachEmoji(for: day))
    }

    /// Today's daily checks of the plan (NinaCore `NinaMenuBarChecks`): open, done and skipped.
    @MainActor
    static func checks(_ app: AppModel) -> [NinaMenuBarCheck] {
        let day = app.today
        let settings = app.settings
        return NinaMenuBarChecks.items(plan: settings.plan, day: day, dayTypeMarks: settings.dayTypeMarks,
                                       states: app.store.checkStates(on: day), mealSlots: settings.meals)
    }
}

/// The menu bar's ring: a 16 pt template image – the track at 30 % alpha, the arc for the share of
/// today's calories eaten at full alpha, so macOS tints it like any menu bar icon (light, dark,
/// selected). Drawn once per step of `NinaMenuBarSummary.ringSteps`.
@MainActor
enum NinaMenuBarRing {
    private static var images: [Int: NSImage] = [:]

    static func image(step: Int) -> NSImage {
        if let made = images[step] { return made }
        let fraction = Double(min(max(step, 0), NinaMenuBarSummary.ringSteps)) / Double(NinaMenuBarSummary.ringSteps)
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            NinaMenuBarRing.draw(fraction: fraction, in: rect)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = AppInfo.name
        images[step] = image
        return image
    }

    /// The track, then the arc clockwise from 12 o'clock with round ends (a full ring when done).
    nonisolated static func draw(fraction: Double, in rect: NSRect) {
        let lineWidth: CGFloat = 2.5
        let ring = rect.insetBy(dx: lineWidth / 2 + 0.75, dy: lineWidth / 2 + 0.75)
        let track = NSBezierPath(ovalIn: ring)
        track.lineWidth = lineWidth
        NSColor.black.withAlphaComponent(0.3).setStroke()
        track.stroke()
        guard fraction > 0 else { return }
        let arc = NSBezierPath()
        if fraction >= 1 {
            arc.appendOval(in: ring)
        } else {
            let center = NSPoint(x: ring.midX, y: ring.midY)
            arc.appendArc(withCenter: center, radius: ring.width / 2, startAngle: 90,
                          endAngle: 90 - 360 * CGFloat(fraction), clockwise: true)
        }
        arc.lineWidth = lineWidth
        arc.lineCapStyle = .round
        NSColor.black.setStroke()
        arc.stroke()
    }
}

/// The menu bar item: an `NSStatusItem` with the icon and the calories left, and its menu, filled
/// again each time it opens. Started once from `NinaApp.init`; the item itself is made after
/// launch, once the main window is up (3 s at most), so it never stands in the way of that window.
/// The title follows the data (`AppModel.dataVersion`, the day, the settings) and the two switches
/// in Settings.
@MainActor
final class NinaMenuBarController: NSObject, NSMenuDelegate {
    static let shared = NinaMenuBarController()

    /// The two switches in Settings → Menu Bar.
    private struct Switches: Equatable {
        var shows: Bool
        var showsTitle: Bool

        static var current: Switches {
            let defaults = UserDefaults.standard
            return Switches(shows: defaults.object(forKey: NinaMenuBar.showKey) as? Bool ?? true,
                            showsTitle: defaults.object(forKey: NinaMenuBar.titleKey) as? Bool ?? true)
        }
    }

    private var app: AppModel?
    private var item: NSStatusItem?
    private var switches = Switches(shows: true, showsTitle: true)
    private var visibility: NSKeyValueObservation?
    private var observers: [NSObjectProtocol] = []
    private var isInstalled = false
    private var updateQueued = false

    /// Where the item sits in the menu bar (and whether macOS shows it) is remembered under this.
    private static let autosaveName = NSStatusItem.AutosaveName("nina.menuBar")

    func start(app: AppModel) {
        guard self.app == nil else { return }
        self.app = app
        if NSRunningApplication.current.isFinishedLaunching {
            installAfterMainWindow()
            return
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.installAfterMainWindow() }
        })
    }

    /// Waits for the main window macOS opens at launch (or `MainWindowGuard`'s reopen event opens
    /// 1.5 s later), then makes the item – after 3 s at most, as Nina may start hidden.
    private func installAfterMainWindow() {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        Task { @MainActor [weak self] in
            var waited = 0
            while MainWindow.existing == nil, waited < 30 {
                try? await Task.sleep(for: .milliseconds(100))
                waited += 1
            }
            self?.install()
        }
    }

    private func install() {
        guard !isInstalled, app != nil else { return }
        isInstalled = true
        // The switches in Settings (any change of the defaults; only these two count).
        observers.append(NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.switchesMayHaveChanged() }
        })
        observeData()
        update()
    }

    // MARK: Updating

    /// Calls `setNeedsUpdate` once when the numbers behind the title may have changed: every
    /// refresh grows `dataVersion`; the day and the settings move with it.
    private func observeData() {
        guard let app else { return }
        withObservationTracking {
            _ = app.dataVersion
            _ = app.today
            _ = app.settings
            _ = app.health.activeEnergyToday
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.observeData()
                self.setNeedsUpdate()
            }
        }
    }

    private func switchesMayHaveChanged() {
        guard Switches.current != switches else { return }
        setNeedsUpdate()
    }

    /// One update for a burst of changes.
    private func setNeedsUpdate() {
        guard !updateQueued else { return }
        updateQueued = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.updateQueued = false
            self.update()
        }
    }

    /// Shows or removes the item and sets its title.
    private func update() {
        guard let app else { return }
        switches = Switches.current
        guard switches.shows else {
            removeItem()
            return
        }
        let summary = NinaMenuBar.summary(app)
        let item: NSStatusItem
        if let existing = self.item {
            item = existing
        } else {
            item = makeItem()
            // Filled right away as well, so the menu is never empty; it is filled again on opening.
            if let menu = item.menu { fill(menu, summary: summary, app: app) }
        }
        showTitle(summary, on: item)
    }

    /// The ring (the fork and knife without a calorie target) and the calories left next to it
    /// (unless that switch is off).
    private func showTitle(_ summary: NinaMenuBarSummary, on item: NSStatusItem) {
        guard let button = item.button else { return }
        let image = summary.hasEnergyTarget ? NinaMenuBarRing.image(step: summary.ringStep) : Self.symbolImage
        if button.image !== image { button.image = image }
        let title = switches.showsTitle ? summary.title : ""
        if button.title != title { button.title = title }
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        button.setAccessibilityLabel(summary.accessibilityLabel(appName: AppInfo.name))
    }

    private func makeItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = Self.autosaveName
        // ⌘-drag out of the menu bar: allowed, and it turns the switch off (`removedByUser`).
        item.behavior = .removalAllowed
        // Switched on again after a ⌘-drag: macOS remembers the item as hidden under its name.
        if !item.isVisible { item.isVisible = true }
        if let button = item.button {
            button.image = Self.symbolImage
            button.imagePosition = .imageLeading
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        visibility = item.observe(\.isVisible, options: [.new]) { [weak self] _, change in
            guard change.newValue == false else { return }
            Task { @MainActor [weak self] in self?.removedByUser() }
        }
        self.item = item
        return item
    }

    /// The fork and knife, without a calorie target to fill a ring with.
    private static let symbolImage: NSImage? = {
        let image = NSImage(systemSymbolName: NinaMenuBar.symbol, accessibilityDescription: AppInfo.name)
        image?.isTemplate = true
        return image
    }()

    private func removeItem() {
        visibility?.invalidate()
        visibility = nil
        guard let item else { return }
        self.item = nil
        NSStatusBar.system.removeStatusItem(item)
    }

    /// ⌘-dragged out of the menu bar: Settings → Menu Bar → "Show in menu bar" goes off.
    private func removedByUser() {
        guard let item, !item.isVisible else { return }
        AppLog.info("Menu bar item removed – switching it off", category: "app")
        UserDefaults.standard.set(false, forKey: NinaMenuBar.showKey)
        update()
    }

    // MARK: The menu

    nonisolated func menuNeedsUpdate(_ menu: NSMenu) {
        MainActor.assumeIsolated { self.refreshMenu(menu) }
    }

    /// The menu opens: today's numbers again, and the title says the same. Never removes the
    /// item (that waits for `update`), so nothing changes under the open menu but its text.
    private func refreshMenu(_ menu: NSMenu) {
        guard let app else { return }
        let summary = NinaMenuBar.summary(app)
        fill(menu, summary: summary, app: app)
        if let item { showTitle(summary, on: item) }
    }

    /// Today's numbers (grey, not clickable), Today's Checks, then the actions.
    private func fill(_ menu: NSMenu, summary: NinaMenuBarSummary, app: AppModel) {
        menu.removeAllItems()
        for line in [summary.energyLine, summary.proteinLine, summary.waterLine] {
            let row = NSMenuItem(title: line, action: nil, keyEquivalent: "")
            row.isEnabled = false
            menu.addItem(row)
        }
        menu.addItem(NSMenuItem.separator())
        addChecks(NinaMenuBar.checks(app), to: menu)
        menu.addItem(actionItem("Add a Glass of Water (\(Fmt.milliliters(app.settings.waterGlass)))", #selector(addGlassOfWater)))
        menu.addItem(actionItem("Log Food…", #selector(logFood)))
        menu.addItem(actionItem("Weigh In…", #selector(weighIn)))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(actionItem("Open \(AppInfo.name)", #selector(openNina)))
        menu.addItem(actionItem("Settings…", #selector(showSettings)))
    }

    private func actionItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
        menuItem.target = self
        menuItem.isEnabled = true
        return menuItem
    }

    /// "Today's Checks": one item per daily check due today – ✓ when done, – when skipped – and
    /// "All done today" once none is open. Nothing without a plan.
    private func addChecks(_ checks: [NinaMenuBarCheck], to menu: NSMenu) {
        guard !checks.isEmpty else { return }
        let header = NSMenuItem(title: "Today's Checks", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for check in checks {
            let row = NSMenuItem(title: check.title, action: #selector(toggleCheck(_:)), keyEquivalent: "")
            row.target = self
            row.representedObject = check.id
            row.isEnabled = true
            row.indentationLevel = 1
            switch check.state {
            case .done: row.state = .on
            case .skipped: row.state = .mixed
            case .open: row.state = .off
            }
            menu.addItem(row)
        }
        if let done = NinaMenuBarChecks.allDoneText(checks) {
            let row = NSMenuItem(title: done, action: nil, keyEquivalent: "")
            row.isEnabled = false
            row.indentationLevel = 1
            menu.addItem(row)
        }
        menu.addItem(NSMenuItem.separator())
    }

    /// A check clicked: open or skipped → done, done → open again – the same as its pill on Today,
    /// with the toast and its Undo in the main window. Nina stays in the background.
    @objc private func toggleCheck(_ sender: NSMenuItem) {
        guard let app, let id = sender.representedObject as? String else { return }
        app.toggleCheck(id, on: app.today)
    }

    /// One glass on today, with the usual toast (and its Undo) in the main window.
    @objc private func addGlassOfWater() {
        guard let app else { return }
        app.addWater(app.settings.waterGlass, day: app.today)
    }

    @objc private func logFood() {
        guard let app else { return }
        present(.addFood(day: app.today, meal: app.suggestedMeal().id), in: app)
    }

    @objc private func weighIn() {
        guard let app else { return }
        present(.weight(nil), in: app)
    }

    @objc private func openNina() {
        MainWindow.bringForward()
    }

    /// The Settings window (⌘,): in front when it is open, else through the app menu's Settings…
    /// item, the way ⌘, opens it.
    @objc private func showSettings() {
        NSApp.activate()
        if let window = MainWindow.settingsWindow, window.isVisible || window.isMiniaturized {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            return
        }
        if let settingsItem = Self.settingsMenuItem(), let appMenu = settingsItem.menu {
            let index = appMenu.index(of: settingsItem)
            if index >= 0 {
                appMenu.performActionForItem(at: index)
                return
            }
        }
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }

    /// The app menu's Settings… (⌘,), which SwiftUI's Settings scene adds.
    private static func settingsMenuItem() -> NSMenuItem? {
        guard let appMenu = NSApp.mainMenu?.items.first?.submenu else { return nil }
        return appMenu.items.first { candidate in
            candidate.keyEquivalent == "," && candidate.keyEquivalentModifierMask.contains(.command) && candidate.action != nil
        }
    }

    /// The main window comes forward and shows the sheet; one that is already open (or the tour)
    /// stays in front instead.
    private func present(_ sheet: AppSheet, in app: AppModel) {
        MainWindow.bringForward()
        guard app.sheet == nil, app.tour == nil else { return }
        app.sheet = sheet
    }
}

/// Settings → Menu Bar (the Mac's Settings window, General): the menu bar item on or off, and the
/// calories next to its icon. This Mac only. `NinaMenuBarController` follows both switches.
struct NinaMenuBarSettingsSection: View {
    @AppStorage(NinaMenuBar.showKey) private var showsMenuBar = true
    @AppStorage(NinaMenuBar.titleKey) private var showsTitle = true

    var body: some View {
        Section {
            Toggle(isOn: $showsMenuBar) {
                Label("Show in menu bar", systemImage: "menubar.rectangle")
            }
            if showsMenuBar {
                Toggle("Calories left next to the icon", isOn: $showsTitle)
            }
        } header: {
            Text("Menu Bar")
                .info(SettingsInfo.menuBar.title, SettingsInfo.menuBar.text)
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        "A ring that fills as you eat, calories, protein and water today, Today's Checks, a glass of water, Log Food… and Weigh In… right from the menu bar – also while \(AppInfo.name) is in the background. This Mac only."
    }
}
#endif
