import SwiftUI
import SwiftData
import TipKit
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

/// The diary of the selected day. Rebuilt per day so its queries only load that day.
struct TodayView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        DayView(day: app.selectedDay)
            .id(app.selectedDay)
            .sensoryFeedback(NinaHaptic.selection, trigger: app.selectedDay)
    }
}

/// One day of the diary (round 6, §6 Today): the week strip, the hero (day type, phase, ring,
/// macros, protein meals and today's checks in one card), the one coach card, the meals (with
/// one-tap suggestions while empty), water and the day tools.
///
/// On a wide Mac window or an iPad in regular width the day itself (hero, coach card, water, day
/// tools) is a column of its own on the left and the meals list fills the rest; the week strip
/// runs over both. The meals list keeps selection, drag and drop, edit mode, swipe actions, the
/// context menu, ⌫ / ⌘C / ⌘V and the primary action (Edit…) in either layout.
struct DayView: View {
    let day: DayKey

    @Environment(AppModel.self) private var app
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @Query private var entries: [LogEntry]
    @Query private var water: [WaterLog]
    /// The saved meals for every meal's + menu: one query for the day, not one per meal.
    @Query(filter: #Predicate<Recipe> { $0.deletedAt == nil && $0.kind == "meal" }, sort: \Recipe.sortOrder)
    private var savedMeals: [Recipe]
    @State private var selection = Set<UUID>()
    @State private var showCalendar = false
    @State private var pickedDate = Date()
    /// The coach parts of the day (chip, checks, card, week average, protein rule).
    @State private var coach = TodayCoachState.empty
    /// Ticks every few minutes so time-bound coach parts (the weigh-in until the morning cutoff,
    /// the check-in card from it) update without a data change.
    @State private var clock = 0
    /// The empty meals' one-tap suggestions (today only): meal id → suggestions.
    @State private var suggestions: [String: [TodayMealSuggestion]] = [:]
    /// The day's width: two columns on a wide Mac window or iPad, a readable width otherwise.
    @State private var width: CGFloat = DayView.initialWidth
    /// "Not now" / "Don't show again" on the "Set your goal" card (device-only).
    @AppStorage(TodayGoalCard.storageKey) private var goalCardChoice = ""
    /// "Not Today" on a meal's suggestions (device-only, `MealSuggestions.Hidden`).
    @AppStorage(TodayMealSuggestion.hiddenKey) private var hiddenSuggestions = ""
    #if os(iOS)
    @State private var editMode: EditMode = .inactive
    #endif

    init(day: DayKey) {
        self.day = day
        let key = day.rawValue
        _entries = Query(filter: #Predicate<LogEntry> { $0.day == key && $0.deletedAt == nil },
                         sort: [SortDescriptor(\LogEntry.time), SortDescriptor(\LogEntry.sortOrder)])
        _water = Query(filter: #Predicate<WaterLog> { $0.day == key && $0.deletedAt == nil }, sort: \WaterLog.time)
    }

    /// From this width the day gets its own column (the Mac's detail area in a 1,024 pt window is
    /// about 790 pt).
    static let twoColumnWidth: CGFloat = 760

    /// The Mac starts wide (no one-column flash in a normal window), iPhone and iPad narrow.
    private static var initialWidth: CGFloat {
        #if os(macOS)
        return 1000
        #else
        return 0
        #endif
    }

    private var settings: NinaSettings { app.settings }

    private var totals: DayTotals {
        DayTotals(day: day, entries: entries.map(\.facts), water: water.map(\.amount).reduce(0, +))
    }

    private var progress: DayProgress {
        let bonus = day == app.today ? app.health.activeEnergyToday * settings.activityBonusShare : 0
        return DayProgress(totals: totals, targets: settings.targets(for: day), activityBonus: bonus)
    }

    /// The person's meals, plus any meal id used by an entry but no longer configured.
    private var slots: [MealSlot] {
        var result = settings.meals
        for id in Set(entries.map(\.meal)) where !result.contains(where: { $0.id == id }) {
            result.append(settings.meal(id))
        }
        return result
    }

    private var selectedEntries: [LogEntry] {
        entries.filter { selection.contains($0.uuid) }
    }

    /// Protein by meal for the meal-header pills; nil without a protein rule.
    private var proteinDay: ProteinMeals.Day? {
        guard let rule = coach.proteinRule else { return nil }
        return ProteinMeals.day(day, entries: entries.map(\.facts), rule: rule)
    }

    private var coachKey: String { "\(app.dataVersion)-\(day.rawValue)-\(clock)" }

    private var suggestionsKey: String {
        "\(app.dataVersion)-\(app.library.version)-\(day.rawValue)-\(hiddenSuggestions)-\(clock)"
    }

    /// The day-type chip, straight from the settings (the same chip as the board's): it is there
    /// on the first frame of a day and always matches the targets on the hero.
    private var chip: CoachBoard.Chip? {
        settings.todayCoachChip(for: day, today: app.today)
    }

    /// The day has its own column (not on the tour's practice page, whose steps point at the
    /// single column).
    private var isTwoColumn: Bool {
        guard !app.isSandbox, width >= DayView.twoColumnWidth else { return false }
        #if os(iOS)
        return sizeClass == .regular
        #else
        return true
        #endif
    }

    var body: some View {
        layout
            .navigationTitle(Fmt.dayTitle(day, today: app.today))
            #if os(macOS)
            .navigationSubtitle(subtitle)
            #endif
            .toolbar { toolbar }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                width = newWidth
            }
            .onChange(of: entries.map(\.uuid)) { _, ids in
                selection = selection.intersection(ids)
            }
            .task(id: coachKey) {
                coach = TodayCoachState.load(app: app, day: day)
            }
            .task(id: suggestionsKey) {
                loadSuggestions()
            }
            .task {
                await tickClock()
            }
    }

    @ViewBuilder
    private var layout: some View {
        if isTwoColumn {
            twoColumns
        } else {
            diaryList(includesDay: true)
        }
    }

    // MARK: One column

    /// The diary as one list; `includesDay` false leaves the day's own parts to the day column.
    private func diaryList(includesDay: Bool) -> some View {
        let protein = proteinDay
        return List(selection: $selection) {
            if includesDay {
                summarySection(protein: protein)
                if hasCoachCard {
                    Section {
                        coachCard
                            .ninaListCard()
                    }
                    .listSectionSeparator(.hidden)
                }
                TodayCoachSyncSection(change: coach.missingChange) // "didn't stick" card (TodayCoachSync.swift)
                YourDaySection(day: day, tick: clock) // the evening "Your day" card (DaySummaryCard.swift)
            }

            if entries.isEmpty, day == app.today {
                Section {
                    TipView(NinaTips.TypeItTip())
                        .listRowBackground(Color.clear)
                }
            }

            ForEach(slots) { slot in
                MealSection(slot: slot, day: day, entries: entries.filter { $0.meal == slot.id },
                            protein: protein?.meal(slot.id), savedMeals: savedMeals,
                            suggestions: shownSuggestions(for: slot), hideSuggestions: { hideSuggestions(slot.id) })
            }

            if includesDay {
                Section {
                    waterMeter
                        .ninaListCard(vertical: NinaSpace.s - 2)
                    dayTools
                        .ninaListCard(vertical: NinaSpace.s - 2)
                }
                .listSectionSeparator(.hidden)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .environment(\.editMode, $editMode)
        .onChange(of: editMode.isEditing, initial: true) { _, editing in
            reportSelecting(editing)
        }
        .onDisappear { reportSelecting(false) }
        #else
        .listStyle(.inset)
        .contentMargins(.horizontal, includesDay ? macSideMargin : nil, for: .scrollContent)
        .onDeleteCommand(perform: deleteSelection)
        .onCopyCommand(perform: copySelection)
        .onPasteCommand(of: [UTType.plainText], perform: pasteEntries)
        #endif
        .contextMenu(forSelectionType: UUID.self) { ids in
            selectionMenu(ids)
        } primaryAction: { ids in
            guard ids.count == 1, let id = ids.first, let entry = entries.first(where: { $0.uuid == id }) else { return }
            app.sheet = .editEntry(entry)
        }
    }

    /// The week strip and the hero.
    private func summarySection(protein: ProteinMeals.Day?) -> some View {
        Section {
            WeekStrip(selected: day, slide: app.weekStripSlide)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            VStack(alignment: .leading, spacing: 0) {
                hero(protein: protein, isWide: false)
                #if os(macOS)
                activityBonusNote
                #endif
            }
            .ninaListCard()
        }
        .listSectionSeparator(.hidden)
    }

    // MARK: Two columns

    /// The week strip over both columns, the day on the left (it scrolls on its own), the meals on
    /// the right.
    private var twoColumns: some View {
        VStack(spacing: 0) {
            WeekStrip(selected: day, slide: app.weekStripSlide)
                .frame(maxWidth: NinaSpace.diaryWidth)
                .padding(.horizontal, NinaSpace.l)
            Divider()
            HStack(alignment: .top, spacing: 0) {
                dayColumn
                    .frame(width: width >= 1000 ? 360 : 340)
                Divider()
                diaryList(includesDay: false)
            }
        }
        .background(NinaColor.screen)
    }

    private var dayColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                hero(protein: proteinDay, isWide: true)
                #if os(macOS)
                activityBonusNote
                #endif
                if hasCoachCard {
                    coachCard
                }
                TodayCoachSyncSection(change: coach.missingChange, inList: false)
                YourDaySection(day: day, tick: clock, inList: false)
                waterMeter
                dayTools
            }
            .padding(NinaSpace.l)
        }
        .background(NinaColor.screen)
    }

    // MARK: The day's parts

    private func hero(protein: ProteinMeals.Day?, isWide: Bool) -> some View {
        // Protein meals count what was eaten, so a day still ahead shows none; a past day's checks
        // are in the day tools.
        DaySummaryCard(day: day, progress: progress, focus: settings.focus, isTrainingDay: settings.isTrainingDay(day),
                       chip: chip, phase: coach.phaseLine, weekAverage: coach.weekAverageText,
                       protein: day <= app.today ? protein : nil, checks: day >= app.today ? coach.stripInput : nil,
                       isWide: isWide)
            .simultaneousGesture(daySwipe)
            .modifier(TodayHeroVisibility(isToday: day == app.today))
    }

    private var waterMeter: some View {
        WaterMeter(day: day, logs: water, goal: settings.targets(for: day).water, glass: settings.waterGlass)
    }

    private var dayTools: some View {
        TodayDayTools(day: day, entries: entries, dayChecks: coach.dayChecks,
                      showsIncompleteLog: coach.offersIncompleteLog && (!entries.isEmpty || coach.isIncompleteLog),
                      isIncompleteLog: incompleteLog)
    }

    /// Selection mode's toolbar takes the bottom bar's place on iPhone, so the window shows the
    /// toasts meanwhile (`AppChrome.accessoryShowsToasts`).
    private func reportSelecting(_ editing: Bool) {
        guard !app.isSandbox, app.todaySelecting != editing else { return }
        app.todaySelecting = editing
    }

    #if os(macOS)
    /// The activity bonus comes from Apple Health, which only the iPhone reads: the Mac's budget
    /// leaves it out.
    @ViewBuilder
    private var activityBonusNote: some View {
        if day == app.today, settings.activityBonusShare > 0 {
            Text("Activity bonus shows on iPhone.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .padding(.top, NinaSpace.s)
                .padding(.horizontal, NinaSpace.l)
        }
    }

    /// Side margins that keep the diary about 840 pt wide and centred in a wide window; nil keeps
    /// the list's own margins.
    private var macSideMargin: CGFloat? {
        width >= 880 ? (width - NinaSpace.diaryWidth) / 2 : nil
    }

    /// "Tuesday, 1 December" under the title (the title says "Today", "Yesterday" …).
    private var subtitle: String {
        day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    /// ⌫ and Edit → Delete: the selected entries go to Recently Deleted (with Undo).
    private func deleteSelection() {
        let chosen = selectedEntries
        guard !chosen.isEmpty else { return }
        app.trash(chosen)
        selection = []
    }

    /// ⌘C: the selected entries as readable lines; ⌘V on any day copies them there.
    private func copySelection() -> [NSItemProvider] {
        TodayEntryClipboard.providers(for: selectedEntries)
    }

    /// ⌘V: copies the entries Nina put on the pasteboard to this day (Undo in the toast).
    private func pasteEntries(_ providers: [NSItemProvider]) {
        app.todayPaste(TodayEntryClipboard.pastedIDs(), on: day)
    }
    #endif

    /// "Not Everything Is Logged": the day stays out of check-ins and adherence (with a plan, up
    /// to today, once something is logged).
    private var incompleteLog: Binding<Bool> {
        Binding<Bool>(
            get: { coach.isIncompleteLog },
            set: { (isOn: Bool) in
                // Shown at once; the reload after the save confirms it.
                coach.isIncompleteLog = isOn
                app.setIncompleteLog(isOn, on: day)
            }
        )
    }

    /// At most one coach card above the meals (only on today); without a plan, "Set your goal"
    /// while the goal isn't set.
    private var hasCoachCard: Bool {
        coach.board.card != nil || goalCardReason != nil
    }

    @ViewBuilder
    private var coachCard: some View {
        if let card = coach.board.card {
            TodayCoachCard(card: card, day: day, targets: coach.cardTargets)
        } else if let reason = goalCardReason {
            TodayGoalCard(reason: reason, choice: $goalCardChoice)
        }
    }

    /// Why "Set your goal" shows today; nil when it doesn't.
    private var goalCardReason: GoalSetupPrompt.Reason? {
        TodayGoalCard.reason(settings: settings, choice: goalCardChoice, day: day, today: app.today, isSandbox: app.isSandbox)
    }

    /// Bumps `clock` every 5 minutes while the day is shown.
    private func tickClock() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled else { return }
            clock += 1
        }
    }

    // MARK: Suggestions

    /// A meal's one-tap suggestions: today, while it is empty.
    private func shownSuggestions(for slot: MealSlot) -> [TodayMealSuggestion] {
        guard day == app.today else { return [] }
        return suggestions[slot.id] ?? []
    }

    /// The suggestions of today's empty meals that aren't put away for today.
    private func loadSuggestions() {
        guard day == app.today else {
            suggestions = [:]
            return
        }
        let hidden = MealSuggestions.Hidden(stored: hiddenSuggestions)
        let logged = Set(entries.map(\.meal))
        let empty: [String] = slots.map(\.id).filter { !logged.contains($0) && !hidden.isHidden($0, on: day) }
        suggestions = app.mealSuggestions(for: empty, on: day)
    }

    /// "Not Today": this meal's suggestions go until tomorrow (this device); Undo brings them back.
    private func hideSuggestions(_ meal: String) {
        let previous = hiddenSuggestions
        let stored = $hiddenSuggestions
        hiddenSuggestions = MealSuggestions.Hidden(stored: previous).hiding(meal, on: day).stored
        app.toasts.show("Suggestions hidden for today", symbol: "eye.slash") {
            stored.wrappedValue = previous
        }
    }

    // MARK: Gestures

    /// Swipe the hero left/right for the next/previous day.
    private var daySwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let horizontal = value.translation.width
                guard abs(horizontal) > 70, abs(horizontal) > abs(value.translation.height) * 1.5 else { return }
                withAnimation(NinaMotion.snappy) {
                    app.selectedDay = day.adding(days: horizontal < 0 ? 1 : -1)
                }
            }
    }

    // MARK: Menus

    @ViewBuilder
    private func selectionMenu(_ ids: Set<UUID>) -> some View {
        let chosen = entries.filter { ids.contains($0.uuid) }
        if !chosen.isEmpty {
            EntryActions(entries: chosen, day: day, together: loggedTogether(chosen))
        }
    }

    /// The meal the chosen entries were logged together with (a saved meal in one tap, a quick
    /// add): its entries for "Edit Meal…" (`MealAdjust.loggedTogether`), else none.
    private func loggedTogether(_ chosen: [LogEntry]) -> [LogEntry] {
        let all = entries
        let ids = Set(chosen.map(\.uuid))
        let indexes = all.indices.filter { ids.contains(all[$0].uuid) }
        return MealAdjust.loggedTogether(chosen: indexes, groupIDs: all.map(\.groupID), meals: all.map(\.meal)).map { all[$0] }
    }

    private var logFoodButton: some View {
        Button {
            app.sheet = .addFood(day: day, meal: nil)
        } label: {
            Label("Log Food", systemImage: "plus")
        }
        .popoverTip(NinaTips.LogTip())
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        #if os(iOS)
        // While selecting, a visible Done takes the + button's place.
        if editMode.isEditing {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { withAnimation { editMode = .inactive; selection = [] } }
            }
        }
        ToolbarItem(placement: .topBarLeading) {
            Button {
                pickedDate = day.date()
                showCalendar = true
            } label: {
                Label("Choose Day", systemImage: "calendar")
            }
            .popover(isPresented: $showCalendar) {
                calendarPicker
            }
        }
        // Round 8: Ask Nina (AIChatView), while "Use AI in Nina" is on.
        if AskNina.isOn(app), !editMode.isEditing {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    app.askNina()
                } label: {
                    Label("Ask Nina", systemImage: "sparkles")
                }
            }
        }
        if !editMode.isEditing {
            // The screen's one prominent action, apart from the ••• menu.
            ToolbarItem(placement: .topBarTrailing) {
                logFoodButton
                    .buttonStyle(.glassProminent)
                    .tint(NinaColor.actionFill)
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            moreMenu
        }
        if editMode.isEditing, !selection.isEmpty {
            ToolbarItem(placement: .bottomBar) {
                Menu {
                    EntryActions(entries: selectedEntries, day: day, together: loggedTogether(selectedEntries))
                } label: {
                    Label("\(selection.count) Selected", systemImage: "checklist")
                }
            }
        }
        #else
        ToolbarItem(placement: .navigation) {
            HStack(spacing: 2) {
                Button { app.selectedDay = day.adding(days: -1) } label: { Image(systemName: "chevron.left") }
                    .help("Previous day (⌘[)")
                    .accessibilityLabel("Previous Day")
                Button("Today") { app.selectedDay = app.today }
                    .disabled(day == app.today)
                Button { app.selectedDay = day.adding(days: 1) } label: { Image(systemName: "chevron.right") }
                    .help("Next day (⌘])")
                    .accessibilityLabel("Next Day")
            }
        }
        ToolbarItem(placement: .primaryAction) {
            logFoodButton
                .help("Log Food (⌘N)")
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            Button {
                pickedDate = day.date()
                showCalendar = true
            } label: {
                Label("Choose Day", systemImage: "calendar")
            }
            .popover(isPresented: $showCalendar) { calendarPicker }
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                app.sheet = .create
            } label: {
                Label("Create", systemImage: "square.grid.2x2")
            }
            .help("Create (⇧⌘N)")
        }
        #endif
    }

    #if os(iOS)
    /// •••: select entries, create, the day's nutrients, Goals & Plan, the tour and Settings.
    private var moreMenu: some View {
        Menu {
            if editMode.isEditing {
                Button("Done Selecting", systemImage: "checkmark") { withAnimation { editMode = .inactive; selection = [] } }
            } else {
                Button("Select Entries", systemImage: "checkmark.circle") { withAnimation { editMode = .active } }
            }
            Button("Create…", systemImage: "plus.square.on.square") { app.sheet = .create }
            Button("Import CSV…", systemImage: "doc.on.clipboard") { app.sheet = .quickImport(nil) }
            Button("Nutrients of the Day", systemImage: "list.bullet.rectangle") { app.sheet = .dayNutrition(day) }
            Divider()
            Button("Goals & Plan", systemImage: "target") { app.sheet = .goals }
            if !app.isSandbox {
                Button("\(AppInfo.name) Tour", systemImage: "graduationcap") { app.startTour() }
            }
            Button("Settings", systemImage: "gear") { app.sheet = .settings }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
    }
    #endif

    private var calendarPicker: some View {
        VStack(spacing: NinaSpace.m) {
            DatePicker("Day", selection: $pickedDate, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                Button("Today") {
                    app.selectedDay = app.today
                    showCalendar = false
                }
                Spacer()
                Button("Show") {
                    app.selectedDay = DayKey(date: pickedDate)
                    showCalendar = false
                }
                .buttonStyle(.borderedProminent)
                .tint(NinaColor.actionFill)
            }
        }
        .padding()
        .frame(minWidth: 320)
        .presentationCompactAdaptation(.popover)
    }
}

/// Tells the app whether today's hero is on screen (iPhone and iPad): while it shows, the bottom
/// bar offers the meal of the hour instead of repeating the numbers (`TodayAccessory`).
private struct TodayHeroVisibility: ViewModifier {
    let isToday: Bool

    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .onScrollVisibilityChange(threshold: 0.3) { (visible: Bool) in
                report(visible)
            }
            .onAppear { report(true) }
            .onDisappear { report(false) }
        #else
        content
        #endif
    }

    private func report(_ visible: Bool) {
        guard !app.isSandbox else { return }
        let value = visible && isToday
        if app.todayHeroVisible != value { app.todayHeroVisible = value }
    }
}

/// Everything you can do with one or more entries (context menu, selection menu).
struct EntryActions: View {
    let entries: [LogEntry]
    let day: DayKey
    /// The meal these entries were logged together with (two or more foods): "Edit Meal…".
    var together: [LogEntry] = []

    @Environment(AppModel.self) private var app

    var body: some View {
        let planned = entries.filter { !$0.isEaten }
        if entries.count == 1, let entry = entries.first {
            Button("Edit…", systemImage: "pencil") { app.sheet = .editEntry(entry) }
        }
        if together.count >= 2 {
            Button("Edit Meal…", systemImage: "slider.horizontal.3") { app.editMeal(together) }
        }
        if !planned.isEmpty {
            Button("Mark as Eaten", systemImage: "checkmark.circle") { app.confirm(planned) }
        }
        Button("Log Again Now", systemImage: "arrow.clockwise") { app.logAgain(entries) }
        Menu("Move to Meal", systemImage: "arrow.left.arrow.right") {
            ForEach(app.settings.meals) { slot in
                Button("\(slot.emoji) \(slot.name)") { app.move(entries, to: slot.id) }
            }
        }
        Button("Move to Day…", systemImage: "calendar") { app.todayOpenDaySheet(entries, move: true) }
        Menu("Copy to", systemImage: "doc.on.doc") {
            Button("Today") { app.copy(entries, to: app.today) }
            Button("Tomorrow (planned)") { app.copy(entries, to: app.today.adding(days: 1), status: .planned) }
            Button("Another Day…") { app.todayOpenDaySheet(entries, move: false) }
        }
        Button("Save as Meal…", systemImage: "square.and.arrow.down.on.square") { app.sheet = .saveAsMeal(entries) }
        if entries.count == 1, let entry = entries.first, let record = app.library.record(entry.ref) {
            Button(record.isFavorite ? "Remove from Favorites" : "Add Food to Favorites", systemImage: record.isFavorite ? "star.slash" : "star") {
                app.toggleFavorite(record)
            }
            Button("Food Details", systemImage: "info.circle") { app.sheet = .food(record) }
        }
        if entries.contains(where: \.isEaten) {
            Button("Mark as Planned", systemImage: "circle.dashed") { app.setStatus(entries, .planned) }
        }
        Divider()
        Button(entries.count == 1 ? "Delete" : "Delete \(entries.count) Entries", systemImage: "trash", role: .destructive) {
            app.trash(entries)
        }
    }
}
