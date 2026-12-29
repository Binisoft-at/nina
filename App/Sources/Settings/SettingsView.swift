import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// What a screen does differently in the Mac Settings window (`SettingsWindowContent`, its tabs in
/// SettingsMacTabs.swift): Replay the Tour starts in the main window, and "Set Up Your Plan"
/// (Reminders) opens the window's My Plan tab instead of pushing a second plan editor. Nil
/// everywhere else.
struct SettingsWindowActions {
    var replayTour: @MainActor () -> Void
    var showPlan: @MainActor () -> Void
}

private struct SettingsWindowActionsKey: EnvironmentKey {
    static let defaultValue: SettingsWindowActions? = nil
}

extension EnvironmentValues {
    var settingsWindowActions: SettingsWindowActions? {
        get { self[SettingsWindowActionsKey.self] }
        set { self[SettingsWindowActionsKey.self] = newValue }
    }
}

/// Settings on iPhone and iPad (on the Mac only as a sheet), round 6: a summary row on top
/// ("Lean gain · 2,400 kcal · Gym day" → Goals & Plan) and Meals; Show nutrition score; Diary; Apple Health and
/// Reminders; Thalia (German, the owner's choice) and Hera; appearance and Nina on screen; the menu bar (Mac);
/// Data (iCloud with its status, Import & Export, Back Up Everything, Recently Deleted, Hidden
/// Foods); Help (the tour by chapter, hints); the app log; About (Nina, "Your Nutrition Buddy" and the
/// version on top). Every row leads with an icon tile in one of the four category hues
/// (SettingsRows.swift). The Mac's Settings window shows the same parts in tabs
/// (SettingsMacTabs.swift), sharing the sections below.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            goalsSection
            // Round 10: Show nutrition score (SettingsScore.swift).
            SettingsScoreSection()
            SettingsDiarySection()
            healthSection
            ThaliaSettingsSection()
            // Round 10: the nutrition score for Hera (HeraSettingsSection.swift).
            HeraSettingsSection()
            // Appearance and Nina on screen (SettingsBuddy.swift).
            SettingsLookSection()
            #if os(macOS)
            // Settings → Menu Bar (MenuBar.swift): Nina's menu bar extra on this Mac.
            NinaMenuBarSettingsSection()
            #endif
            SettingsDataSection()
            SettingsHelpSection { app.startTour() }
            #if os(iOS)
            // Round 12: testing notes (test builds, or while notes are kept; Testing/TestingSettings.swift).
            TestingSettingsSection()
            #endif
            diagnosticsSection
            aboutSection
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle("Settings")
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .ninaConfirmTint()
            }
        }
        #endif
    }

    /// The summary row (→ Goals & Plan) and Meals.
    private var goalsSection: some View {
        Section {
            NavigationLink {
                GoalsView(showsDone: false)
            } label: {
                SettingsTileRow("Goals & Plan", symbol: "target", hue: .food, detail: SettingsSummary.goals(app))
            }
            NavigationLink {
                MealsSettingsView()
            } label: {
                SettingsTileRow("Meals", symbol: "fork.knife", hue: .food)
            }
        }
        .ninaRowSurface()
    }

    /// Apple Health (iPhone and iPad), Reminders, and Siri & Shortcuts.
    private var healthSection: some View {
        Section {
            #if os(iOS)
            NavigationLink {
                HealthSettingsView()
            } label: {
                SettingsTileRow("Apple Health", symbol: "heart.fill", hue: .body, value: app.health.isConnected ? "On" : "Off")
            }
            #endif
            NavigationLink {
                RemindersView()
            } label: {
                SettingsTileRow("Reminders", symbol: "bell.fill", hue: .app)
            }
            NavigationLink {
                SiriShortcutsView()
            } label: {
                SettingsTileRow("Siri & Shortcuts", symbol: "waveform", hue: .app)
            }
            // Round 8: Ask Nina's key, model and switches (AISettings.swift).
            NavigationLink {
                AISettingsView()
            } label: {
                SettingsTileRow("AI", symbol: "sparkles", hue: .app, value: AskNina.isOn(app) ? "On" : "Off")
            }
            #if os(iOS)
            // Round 10: the evening check-in, Nina's voice (CallSettings.swift; this device only).
            NavigationLink {
                CallSettingsView()
            } label: {
                CallSettingsRow()
            }
            #endif
        }
        .ninaRowSurface()
    }

    private var diagnosticsSection: some View {
        Section {
            NavigationLink {
                // The kit's page, on Nina's surfaces through BinisoftSurfaces (NinaApp.init).
                LogView(appName: AppInfo.name, mode: app.mode)
            } label: {
                SettingsTileRow("App Log", symbol: "doc.text.magnifyingglass", hue: .app)
            }
        } header: {
            Text("Diagnostics")
        } footer: {
            Text(SettingsView.diagnosticsFooter)
        }
        .ninaRowSurface()
    }

    /// Nina, "Your Nutrition Buddy" and the version on top (`SettingsAboutHeader`).
    private var aboutSection: some View {
        Section("About") {
            SettingsAboutHeader()
            LabeledContent("Storage", value: app.mode.title)
            LabeledContent("Built-in foods", value: "\(app.library.catalog.foods.count)")
            NavigationLink {
                AboutDataView()
            } label: {
                SettingsTileRow("Food data and licences", symbol: "books.vertical.fill", hue: .app)
            }
        }
        .ninaRowSurface()
    }

    /// Under iCloud & Data.
    static let syncFooter = "\(AppInfo.name) has no servers or accounts. Your diary, foods and meals sync through your own private iCloud between iPhone, iPad, Mac and Apple Watch."

    /// Under the app log.
    static let diagnosticsFooter = "If something doesn't work: App Log → Copy log, and paste it into the chat."

    /// "Where your data lives": the kit's facts with Nina's backup in place of its "CSV of
    /// everything" (Nina's CSVs don't hold photos, check-ins, water or routines).
    static var dataSections: [DataSection] {
        var sections = DataSection.standard(appName: AppInfo.name, dataNoun: "diary, foods and meals").map { section in
            DataSection(section.title, section.facts.map { fact in
                fact.title == "Export" ? Self.backupFact : fact
            })
        }
        sections.insert(DataSection("Apple Health", [
            DataFact("heart.fill", "Written to Health, on this iPhone", "If you allow it, \(AppInfo.name) writes what you eat and drink to Apple Health on this iPhone. Health keeps it in its own encrypted store."),
            DataFact("scalemass", "Read live, never synced by \(AppInfo.name)", "Weight and active energy from Health are read on each device when needed and never stored in \(AppInfo.name)'s iCloud."),
        ]), at: 1)
        sections.insert(DataSection("Barcodes", [
            DataFact("barcode.viewfinder", "Open Food Facts", "Scanning sends only the barcode number to Open Food Facts to look the product up. Nothing about you is sent."),
        ]), at: 2)
        sections.insert(DataSection("Thalia", [
            DataFact("arrow.up.forward.app", "Day values, on this device", "While Settings → Thalia → An Thalia liefern is on (one switch for all your devices), \(AppInfo.name) puts each day's calories, protein, carbs, fat and water of the last 62 days, your morning weight from the weigh-ins in \(AppInfo.name), the daily checks you met and – while it's shown – the nutrition score into a folder on this device that Binisoft's apps share, where Thalia picks them up and keeps them in its own iCloud. Nothing from Apple Health goes there."),
            DataFact("list.bullet.rectangle", "More day values, for Hera", "The same day files also hold each day's fiber, sugar, saturated fat and sodium, the caffeine and alcohol of each entry with its time, the times of your first and last meal and the day's calorie and protein targets. Hera, Binisoft's health app, reads them there; Thalia shows only what it knows. Never a food's name."),
        ]), at: 3)
        sections.insert(DataSection("Hera", [
            DataFact("heart.text.square", "Nutrition score, on this device", "While Deliver to Hera (Settings → Hera) and Show nutrition score are on – both for all your devices – and Hera is on this device, \(AppInfo.name) puts the nutrition score of each of the last 62 days, with its parts and today's tip, into the same shared folder, where Hera reads it. Nothing from Apple Health goes there."),
        ]), at: 4)
        return sections
    }

    /// The backup: by hand (Import & Export, on the Mac also File → Back Up Nina…) or every week.
    private static let backupFact = DataFact(
        "externaldrive", "Back up",
        "iCloud sync isn't a backup: a deletion reaches every device. Import & Export → Back Up Everything saves one folder with all your \(AppInfo.name) data – your progress photos too if you like, nothing from Apple Health – where you choose. With \u{201C}Back Up Automatically Every Week\u{201D} on – on iPhone from the start – \(AppInfo.name) saves one by itself once a week and keeps the last four – in \(AppInfo.name)'s own folder (on iPhone: Files → On My iPhone → \(AppInfo.name)) or a folder you choose; locked progress photos are left out. The CSV exports cover goals & plan, foods, diary, meals & recipes and weight & body."
    )
}

/// Settings → Diary (iPhone, iPad; the Mac's General tab): food names, the day start and the water
/// glass, each with its ⓘ.
struct SettingsDiarySection: View {
    @Environment(AppModel.self) private var app
    /// Show foods in Spotlight (this device; `NinaSpotlight`).
    @State private var spotlight = NinaSpotlight.isOn
    /// Round 10: Today's log field is ready to type when Nina opens (this device; `LogFieldStart`).
    @AppStorage(LogFieldStart.storageKey) private var startInField = false

    var body: some View {
        Section {
            SettingsInfoRow("Food names", info: SettingsInfo.foodNames) {
                Picker("Food names", selection: Binding(get: { app.settings.language }, set: { value in
                    app.updateSettings { $0.foodLanguage = value.rawValue }
                })) {
                    ForEach(FoodLanguage.allCases) { language in Text(language.title).tag(language) }
                }
            }
            SettingsInfoRow("Day starts at", info: SettingsInfo.dayStart) {
                Picker("Day starts at", selection: Binding(get: { app.settings.dayStartHour }, set: { value in
                    app.updateSettings { $0.dayStartHour = value }
                })) {
                    Text("Midnight").tag(0)
                    ForEach(1...5, id: \.self) { hour in Text("\(hour):00").tag(hour) }
                }
            }
            SettingsInfoRow("Water glass", info: SettingsInfo.waterGlass) {
                Picker("Water glass", selection: Binding(get: { app.settings.waterGlass }, set: { value in
                    app.updateSettings { $0.waterGlass = value }
                })) {
                    ForEach([150.0, 200, 250, 300, 330, 500], id: \.self) { amount in Text(Fmt.milliliters(amount)).tag(amount) }
                }
            }
            if TodayLogBar.replacesAccessory {
                SettingsInfoRow("Start with the log field", info: SettingsDiarySection.startInFieldInfo) {
                    Toggle("Start with the log field", isOn: $startInField)
                        .labelsHidden()
                }
            }
            Toggle("Show foods in Spotlight", isOn: $spotlight)
                .onChange(of: spotlight) { _, on in
                    NinaSpotlight.isOn = on
                    if on { NinaSpotlight.update(app: app) } else { NinaSpotlight.removeAll() }
                }
        } header: {
            Text("Diary")
        } footer: {
            Text(SettingsDiarySection.spotlightFooter)
        }
        .ninaRowSurface()
    }

    /// The ⓘ of "Start with the log field".
    static var startInFieldInfo: SettingsInfo.Item {
        #if os(macOS)
        let text = "When Nina opens on Today, the field at the bottom is ready to type \u{2013} just start with what you ate. This Mac only."
        #else
        let text = "When Nina opens on Today \u{2013} or comes back after 10 minutes away \u{2013} the field at the bottom is ready to type, keyboard up. This device only."
        #endif
        return (title: "Start with the log field", text: text)
    }

    /// Under the Diary section.
    static var spotlightFooter: String {
        #if os(macOS)
        let how = "press ⌘-Space and type \u{201C}Skyr\u{201D}"
        #else
        let how = "swipe down on the Home Screen and type \u{201C}Skyr\u{201D}"
        #endif
        return "Spotlight finds your foods and saved meals on this device: \(how) – it opens in Nina, ready to log. Only foods go to Spotlight, never your diary."
    }
}

/// Settings → Help (iPhone, iPad; the Mac's General tab): Replay the Tour – a menu of its chapters
/// (Basics, The Coach, Everywhere, Everything; `AppModel.tourChapter` tells the tour which) – and
/// Show Hints Again.
struct SettingsHelpSection: View {
    /// Starts the tour (from the Mac Settings window: in the main window).
    let replayTour: () -> Void
    @Environment(AppModel.self) private var app
    @State private var hintsReset = false

    var body: some View {
        Section {
            tourMenu
            Button(action: resetHints) {
                SettingsTileRow(hintsReset ? "Hints Come Back at the Next Launch" : "Show Hints Again", symbol: "lightbulb.fill",
                                hue: .app)
            }
            .settingsRowButton()
            .disabled(hintsReset)
        } header: {
            Text("Help")
        } footer: {
            Text("The tour runs on a practice day, so nothing you do there touches your diary. Basics takes about 2 minutes.")
        }
        .ninaRowSurface()
    }

    /// A row that opens the chapters; on the Mac drawn like the Show Hints Again row under it
    /// (a bare pop-up button sat indented, without its tile).
    @ViewBuilder
    private var tourMenu: some View {
        #if os(macOS)
        Menu {
            chapterItems
        } label: {
            SettingsTileRow("Replay the Tour", symbol: "graduationcap.fill", hue: .app, trailing: .menu)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityHint("Choose a chapter")
        #else
        Menu {
            chapterItems
        } label: {
            SettingsTileRow("Replay the Tour", symbol: "graduationcap.fill", hue: .app, trailing: .menu)
        }
        .accessibilityHint("Choose a chapter")
        #endif
    }

    @ViewBuilder
    private var chapterItems: some View {
        ForEach(NinaTour.chapters) { (chapter: NinaTourChapter) in
            Button {
                replay(chapter.id)
            } label: {
                Label("\(chapter.title) · \(NinaTour.stepCount(chapter: chapter.id)) Steps", systemImage: chapter.symbol)
            }
        }
        Divider()
        Button {
            replay(NinaTour.everything)
        } label: {
            Label("Everything · \(NinaTour.stepCount(chapter: NinaTour.everything)) Steps", systemImage: "list.bullet")
        }
    }

    private func replay(_ chapter: String) {
        app.tourChapter = chapter
        replayTour()
    }

    private func resetHints() {
        BinisoftTips.requestReset()
        // The coach's one-time tips (Body page, measuring guide) come back too.
        for key in ["nina.body.tip.highCarb", "nina.body.tip.glycogen", "nina.coach.measureGuideSeen"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        hintsReset = true
    }
}

/// "Set Up Your Plan" (Settings → Reminders while there is no plan): in the Mac Settings window it
/// opens the window's My Plan tab; elsewhere it pushes the plan editor.
struct SettingsPlanLink: View {
    @Environment(\.settingsWindowActions) private var windowActions

    var body: some View {
        if let windowActions {
            Button {
                windowActions.showPlan()
            } label: {
                label
            }
        } else {
            NavigationLink {
                PlanEditorView(showsDone: false)
            } label: {
                label
            }
        }
    }

    private var label: some View {
        Label("Set Up Your Plan", systemImage: "list.bullet.clipboard")
    }
}

/// The meals of the day: names, emoji and usual times; own meals like "Jause" or "Pre-workout".
/// Deleting an own meal that entries or routines still use asks first: move them to Snacks, or
/// keep them as they are (the diary lists them under "Other meal"). The toast's Undo brings the
/// meal back, and the moved entries and routines with it.
struct MealsSettingsView: View {
    /// In the Mac Settings window the Save button sits under the page (see GoalsView).
    let inSettingsWindow: Bool

    @Environment(AppModel.self) private var app
    @State private var meals: [MealSlot] = []
    @State private var removal: NinaMealRemoval?

    init(inSettingsWindow: Bool = false) {
        self.inSettingsWindow = inSettingsWindow
    }

    var body: some View {
        Form {
            Section {
                ForEach($meals) { $slot in
                    MealSlotRow(slot: $slot) { requestDelete(slot.id) }
                        .deleteDisabled(slot.isBuiltIn)
                }
                .onDelete { offsets in
                    if let index = offsets.first { requestDelete(meals[index].id) }
                }
                Button("Add a Meal", systemImage: "plus") {
                    meals.append(MealSlot(id: "meal-" + UUID().uuidString.prefix(8).lowercased(), name: "Jause", emoji: "🥪", minutes: 10 * 60))
                }
            } footer: {
                Text("The four standard meals can be renamed but not removed. Times are used to suggest the meal when you log and for reminders.")
            }
            .ninaRowSurface()
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle("Meals")
        .onAppear { meals = app.settings.meals }
        .onDisappear(perform: save)
        // An Undo (or a sync) changed the stored meals: show them, unless something here is unsaved.
        .onChange(of: app.settings.meals) { old, new in
            if meals == old { meals = new }
        }
        .confirmationDialog(removal?.question ?? "", isPresented: removalShown, titleVisibility: .visible, presenting: removal) { removal in
            Button(removal.moveTitle) { remove(removal, moving: true) }
            Button(removal.keepTitle) { remove(removal, moving: false) }
            Button("Cancel", role: .cancel) {}
        } message: { removal in
            Text(removal.detail)
        }
        .toolbar { saveToolbar }
        .safeAreaInset(edge: .bottom) {
            if inSettingsWindow {
                SettingsSaveBar(isEnabled: isChanged, action: save)
            }
        }
    }

    @ToolbarContentBuilder
    private var saveToolbar: some ToolbarContent {
        if !inSettingsWindow {
            // Greyed out while there is nothing to save, so a tap that did something shows.
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!isChanged).ninaConfirmTint() }
        }
    }

    /// Something here differs from the stored meals.
    private var isChanged: Bool { cleaned != app.settings.meals }

    private var removalShown: Binding<Bool> {
        Binding(get: { removal != nil }, set: { shown in
            if !shown { removal = nil }
        })
    }

    /// The list as it would be saved: empty names and emoji filled in.
    private var cleaned: [MealSlot] {
        meals.map { slot -> MealSlot in
            var copy = slot
            if copy.name.trimmingCharacters(in: .whitespaces).isEmpty { copy.name = MealSlot.defaults.first { $0.id == slot.id }?.name ?? "Meal" }
            if copy.emoji.isEmpty { copy.emoji = "🍽️" }
            return copy
        }
    }

    /// Writes the meals when they changed (also on leaving the page), with "Meals saved" and an
    /// Undo that brings the meals from before back.
    private func save() {
        let cleaned = self.cleaned
        let before = app.store.settings.meals
        guard cleaned != before else { return }
        meals = cleaned
        app.updateSettings { $0.meals = MealSlot.encode(cleaned) }
        let app = self.app
        app.toasts.show("Meals saved", symbol: "checkmark.circle.fill") {
            app.updateSettings { $0.meals = MealSlot.encode(before) }
        }
    }

    /// An unused meal goes at once (with Undo); a used one asks first.
    private func requestDelete(_ id: String) {
        guard let slot = cleaned.first(where: { $0.id == id }), !slot.isBuiltIn else { return }
        let uses = MealSlotUses(mealID: id, app: app)
        let removal = NinaMealRemoval(slot: slot, entries: uses.entries.count, routines: uses.rules.count, meals: cleaned)
        if removal.isUsed {
            self.removal = removal
        } else {
            remove(removal, moving: false)
        }
    }

    /// Deletes the meal (saving the rest of the page with it); `moving` puts its entries and
    /// routines into Snacks. One toast, whose Undo restores the list and what moved.
    private func remove(_ removal: NinaMealRemoval, moving: Bool) {
        let before = cleaned
        let after = before.filter { $0.id != removal.slot.id }
        let mealID = removal.slot.id
        var movedEntries: [LogEntry] = []
        var movedRules: [PlanRule] = []
        if moving {
            let uses = MealSlotUses(mealID: mealID, app: app)
            movedEntries = uses.entries
            movedRules = uses.rules
            let target = removal.target.id
            for rule in uses.rules {
                rule.meal = target
                rule.touch()
            }
            // Saves the routines too.
            app.store.move(uses.entries, to: target)
        }
        meals = after
        app.updateSettings { $0.meals = MealSlot.encode(after) }
        let app = self.app
        let entries = movedEntries
        let rules = movedRules
        app.toasts.show(removal.toast(moved: moving), symbol: "trash.fill") {
            // Everything that moved was in this meal.
            for rule in rules {
                rule.meal = mealID
                rule.touch()
            }
            if !entries.isEmpty { app.store.move(entries, to: mealID) }
            // Saves the routines too.
            app.updateSettings { $0.meals = MealSlot.encode(before) }
        }
    }
}

/// One meal: emoji, name, usual time; on the Mac a delete button for own meals (iPhone and iPad
/// swipe to delete).
private struct MealSlotRow: View {
    @Binding var slot: MealSlot
    let onDelete: () -> Void

    var body: some View {
        HStack {
            TextField("🍽️", text: $slot.emoji)
                .frame(width: 36)
                .multilineTextAlignment(.center)
            TextField("Name", text: $slot.name)
            DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
                .labelsHidden()
            #if os(macOS)
            if !slot.isBuiltIn {
                Button(action: onDelete) {
                    Image(systemName: "minus.circle.fill")
                        .foregroundStyle(NinaColor.alert)
                }
                .buttonStyle(.borderless)
                .help("Delete Meal")
                .accessibilityLabel("Delete \(slot.name)")
            }
            #endif
        }
    }

    private var time: Binding<Date> {
        Binding(
            get: { DayKey.today().date(minutes: slot.minutes) },
            set: { slot.minutes = ClockTime.minutes(of: $0) }
        )
    }
}

/// The live entries (eaten and planned) and routines in a meal.
@MainActor
private struct MealSlotUses {
    let entries: [LogEntry]
    let rules: [PlanRule]

    init(mealID: String, app: AppModel) {
        let key = mealID
        let descriptor = FetchDescriptor<LogEntry>(predicate: #Predicate<LogEntry> { $0.meal == key && $0.deletedAt == nil })
        entries = (try? app.container.mainContext.fetch(descriptor)) ?? []
        rules = app.store.planRules().filter { $0.meal == mealID }
    }
}

/// Catalog foods hidden from search, to bring back.
struct HiddenFoodsView: View {
    @Environment(AppModel.self) private var app
    @Query(filter: #Predicate<Food> { $0.isHidden && $0.deletedAt == nil }) private var hidden: [Food]

    var body: some View {
        List {
            ForEach(hidden) { food in
                HStack {
                    Text(food.name)
                    Spacer()
                    Button("Show Again") {
                        food.isHidden = false
                        food.touch()
                        app.store.save()
                    }
                    .buttonStyle(.borderless)
                }
            }
            .ninaRowSurface()
        }
        .ninaListSurface()
        .overlay {
            if hidden.isEmpty {
                ContentUnavailableView("No hidden foods", systemImage: "eye", description: Text("Foods you hide from search show up here."))
            }
        }
        .navigationTitle("Hidden Foods")
    }
}

/// Where the built-in food values come from.
struct AboutDataView: View {
    var body: some View {
        Form {
            AboutDataSections()
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle("Food Data")
    }
}

/// The built-in foods, the barcode database and the methods, with their sources and licences
/// (Food data and licences; the Mac's About tab).
struct AboutDataSections: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Section("Built-in foods") {
            Text("\(app.library.catalog.foods.count) everyday foods with English and German names. Most values are from the USDA National Nutrient Database for Standard Reference, Release 28 (U.S. Department of Agriculture, Agricultural Research Service) – public domain. A few Austrian and German staples use typical label values or are calculated from USDA ingredients; their detail page says so.")
        }
        .ninaRowSurface()
        Section("Barcodes") {
            Text("Barcode lookups use Open Food Facts (openfoodfacts.org), a free, collaborative database. Its data is available under the Open Database License (ODbL); © Open Food Facts contributors. Values entered by volunteers can be wrong – check the package.")
        }
        .ninaRowSurface()
        Section("Methods") {
            Text("Goals: Mifflin–St Jeor equation × activity factor (PAL), ±7,700 kcal per kg. Reference intakes: EU Regulation 1169/2011. Limits for sugar, saturated fat and salt: WHO. Badges: EU nutrition claims (Regulation 1924/2006), simplified.")
        }
        .ninaRowSurface()
    }
}

/// The Save button under a page of the Mac Settings window (Goals, Meals), where a toolbar button
/// would sit among the tabs. ⌘S saves too. Greyed out while there is nothing to save; a save shows
/// a toast with Undo. The same footer as a Mac sheet's (`SheetActionBar`): a hairline, then the
/// button on the right in `actionFill`.
struct SettingsSaveBar: View {
    var isEnabled = true
    let action: @MainActor () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Spacer(minLength: 0)
                Button("Save", action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(NinaColor.actionFill)
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(!isEnabled)
            }
            .padding(.horizontal, NinaSpace.xl)
            .padding(.vertical, NinaSpace.m)
        }
        .background(.bar)
    }
}
