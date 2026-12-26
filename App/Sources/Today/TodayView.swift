import SwiftUI
import SwiftData
import TipKit
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

/// The diary of the selected day. Rebuilt per day so its queries only load that day; the day's
/// coach parts start from what was worked out for it before (`TodayCaches`), so going back and
/// forth in the week strip shows the chip, the checks and the card on the first frame. Round 10:
/// the log field at the bottom (`TodayLogBar`) sits outside the day, so what is typed stays when
/// the day changes.
struct TodayView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        DayView(day: app.selectedDay, coach: app.cachedCoachState(for: app.selectedDay))
            .id(app.selectedDay)
            .sensoryFeedback(NinaHaptic.selection, trigger: app.selectedDay)
            .handoffDay(app.selectedDay) // Handoff: the day shown continues on the other devices (Handoff.swift)
            .modifier(TodayLogBarHost())
    }
}

/// One day of the diary (round 6, §6 Today; round 7; round 9 calmer; round 10 lean): the week
/// strip, the summary card (the band or the full card, `TodayHero`), the compact coach card, the
/// meals as cards (an empty meal is one row; only today's next meal offers one-tap chips; an empty
/// past day is one card with a row to copy the day before and every meal's header), then a workout
/// from Apple Health to answer, "Set your goal", Your day and the day's footer (water and the day
/// tools in one card) – `TodayLayout`.
///
/// On a wide Mac window or an iPad in regular width the day itself (hero, coach card, water, day
/// tools) is a column of its own on the left and the meals list fills the rest; the week strip
/// runs over both. The meals list keeps selection, drag and drop, edit mode, swipe actions, the
/// context menu, ⌫ / ⌘C / ⌘V and the primary action (Edit…) in either layout.
struct DayView: View {
    let day: DayKey

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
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
    @State private var coach: TodayCoachState
    /// The next meal's one-tap suggestions (today only, while it is empty): meal id → suggestions.
    @State private var suggestions: [String: [TodayMealSuggestion]] = [:]
    /// Today's next meal (`MealSlot.suggested(atMinutes:in:logged:)`): the only one with chips.
    @State private var nextMealID: String?
    /// The day's width: two columns on a wide Mac window or iPad, a readable width otherwise.
    @State private var width: CGFloat = DayView.initialWidth
    /// "Not now" / "Don't show again" on the "Set your goal" card (device-only).
    @AppStorage(TodayGoalCard.storageKey) private var goalCardChoice = ""
    /// "Not Today" on a meal's suggestions (device-only, `MealSuggestions.Hidden`).
    @AppStorage(TodayMealSuggestion.hiddenKey) private var hiddenSuggestions = ""
    /// "Not Now" on Nina's first-meal invitation: gone at once (TipKit keeps it closed after that).
    @State private var firstMealClosed = false
    #if os(iOS)
    @State private var editMode: EditMode = .inactive
    #endif

    /// `coach`: the day's coach parts when they are cached (else they load right after).
    init(day: DayKey, coach: TodayCoachState? = nil) {
        self.day = day
        let key = day.rawValue
        _entries = Query(filter: #Predicate<LogEntry> { $0.day == key && $0.deletedAt == nil },
                         sort: [SortDescriptor(\LogEntry.time), SortDescriptor(\LogEntry.sortOrder)])
        _water = Query(filter: #Predicate<WaterLog> { $0.day == key && $0.deletedAt == nil }, sort: \WaterLog.time)
        _coach = State(initialValue: coach ?? .empty)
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

    /// The footer row's id (the `today-end` screenshot scrolls to it).
    private static let footerID = "today-footer"

    /// The compact coach card's row (the `today-coach-open` screenshot at the accessibility sizes
    /// scrolls to it).
    private static let coachID = "today-coach"

    /// A meal's scroll target: its header row (`MealSection`). `today-morning` and
    /// `today-scrolled` scroll there, and so does Nina's "Show" (`AppModel.todayScrollTarget`).
    static func mealID(_ slot: String) -> String {
        "today-meal-" + slot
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

    /// The selected entries; a logged saved meal's row stands for all its foods (build 85).
    private var selectedEntries: [LogEntry] {
        TodayMealRows.entries(for: selection, in: entries)
    }

    /// Protein by meal for the meal-header pills; nil without a protein rule. Worked out once per
    /// draw (`body`) and handed to both columns.
    private var proteinDay: ProteinMeals.Day? {
        guard let rule = coach.proteinRule else { return nil }
        return ProteinMeals.day(day, entries: entries.map(\.facts), rule: rule)
    }

    /// The day's coach parts change with the data, the clock (`AppModel.clockTick`) and "Later".
    private var coachKey: TodayCaches.CoachKey { app.coachKey(for: day) }

    private var suggestionsKey: String {
        "\(app.dataVersion)-\(app.library.version)-\(day.rawValue)-\(hiddenSuggestions)-\(app.clockTick)"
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

    /// iPhone (and iPad in compact width): the title sits inline with the toolbar.
    private var isCompactWidth: Bool {
        #if os(iOS)
        return sizeClass == .compact
        #else
        return false
        #endif
    }

    /// A workout from Apple Health waiting for an answer (today only).
    private var workout: WorkoutSuggestion? {
        TodayWorkoutCard.suggestion(app: app, day: day)
    }

    var body: some View {
        let protein = proteinDay
        layout(protein: protein)
            .navigationTitle(Fmt.dayTitle(day, today: app.today))
            #if os(macOS)
            .navigationSubtitle(subtitle)
            #else
            .navigationSubtitle(relativeSubtitle)
            .toolbarTitleDisplayMode(isCompactWidth ? .inlineLarge : .automatic)
            .toolbarTitleMenu { titleMenu }
            #endif
            .toolbar { toolbar }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                width = newWidth
            }
            .onChange(of: entries.map(\.uuid)) { _, ids in
                // A logged saved meal's row keeps its tag while it is there (`MealRows.Group.rowID`).
                guard !selection.isEmpty else { return }
                selection = selection.intersection(Set(ids).union(TodayMealRows.groupTags(entries)))
            }
            #if os(iOS)
            // Edit → Delete Selected Entries (⌘⌫) and Copy Selected to Today on an iPad's keyboard.
            .focusedSceneValue(\.diarySelection, diarySelection)
            #endif
            .task(id: coachKey) {
                let state = app.coachState(for: day)
                if state != coach { coach = state }
            }
            .task {
                // The days on either side, once per day shown (not again after every change, which
                // would load two more days' coach parts on the main thread each time).
                app.todayCaches.prefetchNeighbours(of: day, app: app)
            }
            .task(id: suggestionsKey) {
                loadSuggestions()
            }
    }

    @ViewBuilder
    private func layout(protein: ProteinMeals.Day?) -> some View {
        if isTwoColumn {
            twoColumns(protein: protein)
        } else {
            ScrollViewReader { proxy in
                diaryList(includesDay: true, protein: protein)
                    .task {
                        // `-DemoScreen today-end`: the end of the day (water, the day's tools);
                        // `today-morning`: the first meal and the next meal's chips;
                        // `today-scrolled`: Dinner at the top, the bar at the bottom while scrolled;
                        // `today-protein`: Lunch (empty, no pill), Snacks with its pill and Dinner;
                        // `daysummary:ai`: the whole Your day card, with its new pattern;
                        // `quicklog`: Nina's report; `quicklog-error`: the meal with the failed row;
                        // `quicklog-working`: the meal with Nina's working row (names, Stop);
                        // `today-coach-open` at the accessibility sizes: the opened coach card;
                        // `today-groups` (build 85): Breakfast with its saved meal open, Lunch folded.
                        switch app.launch.screen {
                        case "today-end":
                            try? await Task.sleep(for: .milliseconds(600))
                            proxy.scrollTo(DayView.footerID, anchor: .bottom)
                        case "today-morning", "today-groups":
                            try? await Task.sleep(for: .milliseconds(600))
                            proxy.scrollTo(DayView.mealID(slots.first?.id ?? MealSlot.breakfast.id), anchor: .top)
                        case "today-scrolled":
                            try? await Task.sleep(for: .milliseconds(600))
                            proxy.scrollTo(DayView.mealID(MealSlot.dinner.id), anchor: .top)
                        case "today-protein":
                            try? await Task.sleep(for: .milliseconds(600))
                            proxy.scrollTo(DayView.mealID(MealSlot.lunch.id), anchor: .top)
                        case "daysummary:ai", "today-score":
                            // (`today-score`, round 10: the card with its nutrition score row.)
                            // The card fills itself in (its note, the pattern) only once its row is
                            // in the list: bring it in, let the rows between be laid out (the
                            // footer), then scroll to it again once it has its full height.
                            try? await Task.sleep(for: .milliseconds(1200))
                            proxy.scrollTo(YourDaySection.cardID, anchor: .top)
                            try? await Task.sleep(for: .milliseconds(1200))
                            proxy.scrollTo(DayView.footerID, anchor: .bottom)
                            try? await Task.sleep(for: .milliseconds(600))
                            proxy.scrollTo(YourDaySection.cardID, anchor: .top)
                        case "today-coach-open":
                            // At the accessibility sizes the opened card starts below the first
                            // screen (the summary card fills it): the card at the top.
                            if typeSize.isAccessibilitySize {
                                try? await Task.sleep(for: .milliseconds(600))
                                proxy.scrollTo(DayView.coachID, anchor: .top)
                            }
                        case "quicklog", "quicklog-error", "quicklog-working":
                            // At the accessibility sizes the report is taller than the screen: its
                            // headline at the top.
                            await scrollToQuickLogDemo(proxy, reportAnchor: typeSize.isAccessibilitySize ? .top : .center)
                        default:
                            break
                        }
                    }
                    .modifier(TodayMealScroll(proxy: proxy))
            }
        }
    }

    // MARK: One column

    /// The diary as one list; `includesDay` false leaves the day's own parts to the day column.
    /// Round 10 (`TodayLayout`): the summary card, the compact coach card, the meals right after
    /// them, then the workout, the sync card, "Set your goal", Your day and the footer – what you
    /// log comes first on every day; check-ins and phases wait in the coach card's one line.
    private func diaryList(includesDay: Bool, protein: ProteinMeals.Day?) -> some View {
        List(selection: $selection) {
            ForEach(TodayLayout.list(layoutInput(twoColumns: !includesDay))) { (part: TodayLayout.Part) in
                listPart(part, protein: protein)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        // A scroll puts the log field's keyboard away (round 10).
        .scrollDismissesKeyboard(.immediately)
        // A little air over the week strip; no hard edge at the bottom (the bar floats on the cards).
        .contentMargins(.top, NinaSpace.s, for: .scrollContent)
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
            guard ids.count == 1, let id = ids.first else { return }
            if let entry = entries.first(where: { $0.uuid == id }) {
                app.sheet = .editEntry(entry)
            } else if let parts = TodayMealRows.groupParts(entries)[id], parts.count >= 2 {
                // A logged saved meal's row (build 85): Edit Meal – its foods' amounts, one left
                // out today, one added (MealAdjustSheet).
                app.editMeal(parts)
            }
        }
        // VoiceOver: the last change's Undo, for 2 minutes after its message (also ⋯ → Undo).
        .accessibilityActions {
            if let undo = app.offeredUndo {
                Button(undo.accessibilityName) { app.undoRecent() }
            }
        }
        .ninaListSurface()
    }

    /// Which parts Today shows (`TodayLayout`). Nina's first-meal invitation only where there is
    /// no log field at the bottom to invite (round 10).
    private func layoutInput(twoColumns: Bool) -> TodayLayout.Input {
        // "Set your goal" as before: only while no coach card waits (one card at a time).
        TodayLayout.Input(isTwoColumn: twoColumns, showsCoach: coachSummary.isShown,
                          showsGoalCard: goalCardReason != nil && coach.board.card == nil,
                          showsWorkout: workout != nil,
                          invitesFirstMeal: entries.isEmpty && day == app.today && !isCompactWidth && !TodayLogBar.isShown(app))
    }

    /// One part of the list.
    @ViewBuilder
    private func listPart(_ part: TodayLayout.Part, protein: ProteinMeals.Day?) -> some View {
        switch part {
        case .summary:
            summarySection(protein: protein)
        case .coach:
            Section {
                coachCard
                    .ninaListCard()
                    .id(DayView.coachID)
            }
            .listSectionSeparator(.hidden)
        case .firstMeal:
            firstMealSection
        case .meals:
            mealSections(protein: protein)
        case .workout:
            if let workout {
                Section {
                    TodayWorkoutCard(suggestion: workout)
                        .ninaListCard()
                }
                .listSectionSeparator(.hidden)
            }
        case .sync:
            TodayCoachSyncSection(change: coach.missingChange) // "didn't stick" card (TodayCoachSync.swift)
        case .goal:
            if let reason = goalCardReason {
                Section {
                    TodayGoalCard(reason: reason, choice: $goalCardChoice)
                        .ninaListCard()
                }
                .listSectionSeparator(.hidden)
            }
        case .yourDay:
            YourDaySection(day: day, tick: app.clockTick) // the evening "Your day" card (DaySummaryCard.swift)
        case .footer:
            Section {
                dayFooter
                    .ninaListCard(vertical: NinaSpace.s - 2)
                    .id(DayView.footerID)
            }
            .listSectionSeparator(.hidden)
        }
    }

    /// iPad (regular width) and the Mac without the log field: Nina's first-meal invitation or the tip.
    @ViewBuilder
    private var firstMealSection: some View {
        if invitesFirstMeal {
            Section {
                firstMealCard
                    .ninaListCard()
            }
            .listSectionSeparator(.hidden)
        } else {
            Section {
                TipView(NinaTips.TypeItTip())
                    #if os(iOS)
                    // On the page like Today's cards, so in their colour.
                    .tipBackground(NinaColor.card)
                    #endif
                    .listRowBackground(Color.clear)
            }
        }
    }

    /// The meal cards; an empty past day: one card – the row to copy the day before (in place of a
    /// copy button per meal), then each meal's header – so the four meals fit on one screen with the
    /// hero (EmptyDaySection, DayParts.swift).
    @ViewBuilder
    private func mealSections(protein: ProteinMeals.Day?) -> some View {
        if isEmptyPastDay {
            EmptyDaySection(day: day, slots: slots, copyEnergy: copyDayEnergy, savedMeals: savedMeals)
        } else {
            ForEach(slots) { slot in
                let mealEntries = entries.filter { $0.meal == slot.id }
                MealSection(slot: slot, day: day, entries: mealEntries,
                            protein: shownProtein(protein, slot: slot, hasFood: !mealEntries.isEmpty),
                            savedMeals: savedMeals, suggestions: shownSuggestions(for: slot),
                            isNextMeal: isNextMeal(slot), hideSuggestions: { hideSuggestions(slot.id) })
            }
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

    /// Water and the day's tools in one card at the end of the day (round 7): one line of water,
    /// then three small tools.
    private var dayFooter: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            if hasWater {
                waterMeter(.compact)
                Divider()
            }
            dayTools(.row)
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.vertical, NinaSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
    }

    /// The water line shows with a water goal or water logged (none without either).
    private var hasWater: Bool {
        settings.targets(for: day).water > 0 || !water.isEmpty
    }

    // MARK: Two columns

    /// The week strip over both columns, the day on the left (it scrolls on its own), the meals on
    /// the right.
    private func twoColumns(protein: ProteinMeals.Day?) -> some View {
        VStack(spacing: 0) {
            WeekStrip(selected: day, slide: app.weekStripSlide)
                .frame(maxWidth: NinaSpace.diaryWidth)
                .padding(.horizontal, NinaSpace.l)
            Divider()
            HStack(alignment: .top, spacing: 0) {
                dayColumn(protein: protein)
                    .frame(width: width >= 1000 ? 360 : 340)
                Divider()
                ScrollViewReader { proxy in
                    diaryList(includesDay: false, protein: protein)
                        .task {
                            // `-DemoScreen quicklog` / `quicklog-error` / `quicklog-working` (the
                            // Mac, a wide iPad): Nina's report at the top, or the meal with the
                            // failed or the working row.
                            guard ["quicklog", "quicklog-error", "quicklog-working"].contains(app.launch.screen ?? "") else { return }
                            await scrollToQuickLogDemo(proxy, reportAnchor: .top)
                        }
                        .modifier(TodayMealScroll(proxy: proxy))
                }
            }
        }
        .background(NinaColor.screen)
    }

    /// The quick-log screenshots: `quicklog` scrolls to Nina's done report, `quicklog-error` and
    /// `quicklog-working` to the header of the meal with the failed or the working row (the job
    /// seeded first). The report is saved once the food library is in (up to about 10 s), and
    /// Breakfast grows by it, so `quicklog-working` waits for it too before it scrolls to Lunch.
    private func scrollToQuickLogDemo(_ proxy: ScrollViewProxy, reportAnchor: UnitPoint) async {
        let quickLog = QuickLog.demo
        let screen = app.launch.screen
        if screen == "quicklog-error" {
            try? await Task.sleep(for: .milliseconds(600))
        } else {
            for _ in 0..<66 where !quickLog.jobs.contains(where: { $0.report != nil }) {
                try? await Task.sleep(for: .milliseconds(150))
            }
            // The report's rows join the list a moment after the report itself.
            try? await Task.sleep(for: .milliseconds(400))
        }
        let target: String
        let anchor: UnitPoint
        if screen == "quicklog" {
            guard let id = quickLog.jobs.first(where: { $0.report != nil })?.id else { return }
            target = QuickLogRows.rowID(id)
            anchor = reportAnchor
        } else {
            guard let meal = quickLog.jobs.first?.request.target.meal else { return }
            target = DayView.mealID(meal)
            anchor = .top
        }
        proxy.scrollTo(target, anchor: anchor)
        // Once more after the rows above it have been laid out at their real height (a row the
        // list hasn't drawn yet is only estimated, so the first scroll can fall short).
        try? await Task.sleep(for: .milliseconds(300))
        proxy.scrollTo(target, anchor: anchor)
    }

    /// The day column (`TodayLayout.dayColumn`): the summary card and the coach card, then the
    /// workout, the sync card, "Set your goal", Your day, water and the day tools.
    private func dayColumn(protein: ProteinMeals.Day?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                ForEach(TodayLayout.dayColumn(layoutInput(twoColumns: true))) { (part: TodayLayout.Part) in
                    columnPart(part, protein: protein)
                }
            }
            .padding(NinaSpace.l)
        }
        #if os(iOS)
        .scrollDismissesKeyboard(.immediately)
        #endif
        .background(NinaColor.screen)
    }

    /// One part of the day column.
    @ViewBuilder
    private func columnPart(_ part: TodayLayout.Part, protein: ProteinMeals.Day?) -> some View {
        switch part {
        case .summary:
            VStack(alignment: .leading, spacing: 0) {
                hero(protein: protein, isWide: true)
                #if os(macOS)
                activityBonusNote
                #endif
            }
        case .coach:
            coachCard
        case .workout:
            if let workout {
                TodayWorkoutCard(suggestion: workout)
            }
        case .sync:
            TodayCoachSyncSection(change: coach.missingChange, inList: false)
        case .goal:
            if let reason = goalCardReason {
                TodayGoalCard(reason: reason, choice: $goalCardChoice)
            }
        case .yourDay:
            YourDaySection(day: day, tick: app.clockTick, inList: false)
        case .footer:
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                waterMeter(.full)
                dayTools(.tiles)
            }
        case .firstMeal, .meals:
            EmptyView()
        }
    }

    // MARK: The day's parts

    private func hero(protein: ProteinMeals.Day?, isWide: Bool) -> some View {
        // Protein meals count what was eaten, so a day still ahead shows none; a past day's checks
        // are in the day tools.
        // Round 10: with the compact coach card under it, the day type, the phase, the checks and
        // the week average are in that card (the chip still names the goal: "Gym day goal").
        let inCard = coachSummary.isShown
        return TodayHero(day: day, progress: progress, focus: settings.focus, isTrainingDay: settings.isTrainingDay(day),
                         chip: chip, phase: inCard ? nil : coach.phaseLine, weekAverage: inCard ? nil : coach.weekAverageText,
                         protein: day <= app.today ? protein : nil,
                         checks: !inCard && day >= app.today ? coach.stripInput : nil,
                         isWide: isWide, showsCoach: !inCard)
            .simultaneousGesture(daySwipe)
    }

    private func waterMeter(_ style: WaterMeter.Style) -> some View {
        WaterMeter(day: day, logs: water, goal: settings.targets(for: day).water, glass: settings.waterGlass, style: style)
    }

    private func dayTools(_ style: TodayDayTools.Style) -> some View {
        TodayDayTools(day: day, entries: entries, dayChecks: coach.dayChecks,
                      showsIncompleteLog: offersIncompleteLog, isIncompleteLog: incompleteLog, style: style)
    }

    /// "Not Everything Is Logged" is offered (a set-up plan, today or earlier, something logged or
    /// already marked): the day tools' switch, ⋯ and Nutrients of the Day.
    private var offersIncompleteLog: Bool {
        coach.offersIncompleteLog && (!entries.isEmpty || coach.isIncompleteLog)
    }

    /// Selection mode's toolbar takes the bottom bar's place on iPhone, so the window shows the
    /// toasts meanwhile (`AppChrome.accessoryShowsToasts`). The practice page too: its log field
    /// steps aside the same way (`TodayLogBar.isShown`; the sandbox has its own model).
    private func reportSelecting(_ editing: Bool) {
        guard app.todaySelecting != editing else { return }
        app.todaySelecting = editing
    }

    #if os(iOS)
    /// The selection for the Edit menu's commands (`FocusedValues.diarySelection`); nil without one.
    private var diarySelection: DiarySelection? {
        let chosen = selectedEntries
        guard !chosen.isEmpty else { return nil }
        return DiarySelection(
            count: chosen.count, day: day,
            delete: {
                app.trash(chosen)
                selection = []
            },
            copyToToday: { app.copy(chosen, to: app.today) }
        )
    }
    #endif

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

    /// Round 10: the coach in one compact card under the summary card (`TodayCoachCompactCard`):
    /// the day type, the phase, the next check or what waits ("Check-in due · Open"), opened in
    /// place for the rest. Without a plan, "Set your goal" comes after the meals.
    private var coachCard: some View {
        TodayCoachCompactCard(day: day, coach: coach, chip: chip)
    }

    /// What the compact coach card says (shown or not).
    private var coachSummary: CoachCardSummary {
        TodayCoachCompactCard.summary(coach: coach, chip: chip, day: day, today: app.today)
    }

    /// Why "Set your goal" shows today; nil when it doesn't.
    private var goalCardReason: GoalSetupPrompt.Reason? {
        TodayGoalCard.reason(settings: settings, choice: goalCardChoice, day: day, today: app.today, isSandbox: app.isSandbox)
    }

    // MARK: The buddy

    /// Today with nothing logged yet: Nina's invitation (buddy presence compact or full) in place
    /// of the "Type it like a message" tip, for as long as that tip would show – "Not Now" closes
    /// both for good, like the tip's ✕ (Settings → Show Hints Again brings them back). Quiet and
    /// the tour's practice page keep the tip; the demo shows the card (TipKit hides tips there).
    private var invitesFirstMeal: Bool {
        guard !app.isSandbox, !firstMealClosed, BuddyPresence.current(app).showsProactiveHints else { return false }
        return app.launch.isDemo || NinaTips.TypeItTip().shouldDisplay
    }

    /// "Log today's first meal" – the log sheet, where a meal can simply be typed out. Nina stands
    /// beside it unless she is already the toolbar's Ask Nina button (one Nina per screen).
    private var firstMealCard: some View {
        BuddyCard(variant: .invitation, title: "Log today\u{2019}s first meal",
                  message: "Just describe it in one line, like \u{201C}2 eggs and a toast\u{201D}.",
                  presence: BuddyPresence.showsInTodayCards(app) ? BuddyPresence.current(app) : .quiet) {
            Button {
                app.sheet = .addFood(day: day, meal: nil)
            } label: {
                NinaButtonLabel("Log a Meal", symbol: "plus")
            }
            .ninaCardAction()
            .accessibilityHint("Opens Log Food, where you can search or just type what you ate")
            Button("Not Now") {
                NinaTips.TypeItTip().invalidate(reason: .tipClosed)
                firstMealClosed = true
            }
            .ninaLink()
        }
    }

    // MARK: Meals: protein, the next meal, suggestions

    /// The meal's protein for its pill: only on a meal with food that counts
    /// (`MealCardContent.showsProtein`) – never "0 / 35 g" on an empty meal.
    private func shownProtein(_ protein: ProteinMeals.Day?, slot: MealSlot, hasFood: Bool) -> ProteinMeals.Meal? {
        let meal = protein?.meal(slot.id)
        guard MealCardContent.showsProtein(hasFood: hasFood, counts: meal != nil) else { return nil }
        return meal
    }

    /// A past day with nothing on it: its meals go in one card (`EmptyDaySection`).
    private var isEmptyPastDay: Bool {
        entries.isEmpty && day < app.today
    }

    /// The day before's eaten kcal for the copy row: an empty past day whose day before has eaten
    /// food (`MealCardContent.copyDayOffer`); nil otherwise. From the week strip's cached kcal.
    private var copyDayEnergy: Double? {
        guard entries.isEmpty, day < app.today else { return nil }
        let before = day.adding(days: -1)
        let eaten = app.weekEnergies(weekStart: before.startOfWeek())[before] ?? 0
        return MealCardContent.copyDayOffer(day: day, today: app.today, dayIsEmpty: true, dayBeforeEaten: eaten)
    }

    /// Today's next meal (the only one with chips).
    private func isNextMeal(_ slot: MealSlot) -> Bool {
        day == app.today && slot.id == nextMealID
    }

    /// A meal's one-tap suggestions: only today's next meal, while it is empty.
    private func shownSuggestions(for slot: MealSlot) -> [TodayMealSuggestion] {
        guard isNextMeal(slot) else { return [] }
        return suggestions[slot.id] ?? []
    }

    /// Today's next meal (the late-breakfast rule: a main meal whose time passed with nothing
    /// logged stays next) and its suggestions, unless it has food or they are put away for today.
    private func loadSuggestions() {
        guard day == app.today else {
            suggestions = [:]
            nextMealID = nil
            return
        }
        let calendar = app.store.calendar
        let logged = entries.filter { !$0.isPlanned }.map(\.meal)
        let next = MealSlot.suggested(atMinutes: ClockTime.minutes(of: app.now, calendar: calendar), in: settings.meals,
                                      logged: logged).id
        if nextMealID != next { nextMealID = next }
        let hidden = MealSuggestions.Hidden(stored: hiddenSuggestions)
        let hasFood = entries.contains { $0.meal == next }
        let wanted: [String] = hasFood || hidden.isHidden(next, on: day) ? [] : [next]
        suggestions = app.mealSuggestions(for: wanted, on: day)
    }

    /// "Not Today": this meal's suggestions go until tomorrow (this device); Undo brings them back.
    private func hideSuggestions(_ meal: String) {
        let previous = hiddenSuggestions
        let stored = $hiddenSuggestions
        hiddenSuggestions = MealSuggestions.Hidden(stored: previous).hiding(meal, on: day).stored
        app.undoable("Suggestions hidden for today", symbol: "eye.slash") {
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
                NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
                    app.selectedDay = day.adding(days: horizontal < 0 ? 1 : -1)
                }
            }
    }

    // MARK: Menus

    /// A logged saved meal's row stands for all its foods (build 85).
    @ViewBuilder
    private func selectionMenu(_ ids: Set<UUID>) -> some View {
        let chosen = TodayMealRows.entries(for: ids, in: entries)
        if !chosen.isEmpty {
            EntryActions(entries: chosen, day: day, together: loggedTogether(chosen), savedMeal: savedMealName(chosen))
        }
    }

    /// The name of the logged saved meal the chosen entries are – all of its foods in its meal, as
    /// its row on Today (build 85): "Log Again Now" and "Delete" act on it as one; nil otherwise.
    private func savedMealName(_ chosen: [LogEntry]) -> String? {
        let groups = MealRows.groups(TodayMealRows.items(chosen))
        guard groups.count == 1, let group = groups.first, group.parts.count == chosen.count,
              TodayMealRows.groupParts(entries)[group.rowID]?.count == chosen.count else { return nil }
        return TodayMealGroup(group: group, entries: chosen, savedMeals: savedMeals).title
    }

    /// The meal the chosen entries were logged together with (a saved meal in one tap, a quick
    /// add): its entries for "Edit Meal…" (`MealAdjust.loggedTogether`), else none.
    private func loggedTogether(_ chosen: [LogEntry]) -> [LogEntry] {
        let all = entries
        let ids = Set(chosen.map(\.uuid))
        let indexes = all.indices.filter { ids.contains(all[$0].uuid) }
        return MealAdjust.loggedTogether(chosen: indexes, groupIDs: all.map(\.groupID), meals: all.map(\.meal)).map { all[$0] }
    }

    // MARK: Toolbar

    /// The + in the toolbar: a tap opens Log Food; touch and hold (its arrow on the Mac) for the
    /// other ways in – Quick Calories, a barcode, water, a weigh-in, measurements, the check-in and
    /// Create… (the same sheets as everywhere else).
    private var logFoodMenu: some View {
        Menu {
            plusMenuItems
        } label: {
            Label("Log Food", systemImage: "plus")
        } primaryAction: {
            app.sheet = .addFood(day: day, meal: nil)
        }
        .menuStyle(.button)
        .popoverTip(NinaTips.LogTip())
        .accessibilityHint("Opens Log Food. Touch and hold for more ways to log.")
        .accessibilityActions {
            Button("Quick Calories") { app.sheet = .quickCalories(day: day, meal: nil) }
            Button("Photo of a Meal") { app.openPhotoLog(day: day, meal: nil) }
            Button("Add Water") { app.addWater(settings.waterGlass, day: day) }
            Button("Log Weight") { app.sheet = .weight(nil) }
        }
    }

    @ViewBuilder
    private var plusMenuItems: some View {
        Button("Quick Calories…", systemImage: "bolt") { app.sheet = .quickCalories(day: day, meal: nil) }
        Button("Photo of a Meal…", systemImage: "camera") { app.openPhotoLog(day: day, meal: nil) }
        #if os(iOS)
        Button("Scan Barcode…", systemImage: "barcode.viewfinder") { app.sheet = .scanBarcode(day: day, meal: nil) }
        #endif
        Menu("Water", systemImage: "drop") {
            ForEach(waterPresets, id: \.self) { (amount: Double) in
                Button(amount == settings.waterGlass ? "\(Fmt.milliliters(amount)) (your glass)" : Fmt.milliliters(amount)) {
                    app.addWater(amount, day: day)
                }
            }
            Button("Other Amount…") { app.sheet = .water(day) }
        }
        Button("Log Weight…", systemImage: "scalemass") { app.sheet = .weight(nil) }
        Button("Measurements…", systemImage: "ruler") { app.measureNow() }
        if settings.plan.isSetUp {
            Button("Check-in…", systemImage: "checkmark.seal") { app.sheet = .checkIn(app.currentCheckInWeek) }
        }
        Divider()
        Button("Create…", systemImage: "plus.square.on.square") { app.sheet = .create }
    }

    /// The glass first, then a few common amounts.
    private var waterPresets: [Double] {
        var amounts: [Double] = [settings.waterGlass]
        for amount in [250.0, 330, 500] where !amounts.contains(amount) { amounts.append(amount) }
        return amounts
    }

    private var calendarButton: some View {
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

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        #if os(iOS)
        // While selecting, a visible Done takes the + button's place.
        if editMode.isEditing {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { withAnimation { editMode = .inactive; selection = [] } }
                    .ninaConfirmTint()
            }
        }
        if !isCompactWidth {
            ToolbarItem(placement: .topBarLeading) {
                calendarButton
            }
        }
        // Round 8: Ask Nina (AIChatView), while "Use AI in Nina" is on – Nina's avatar, or ✦ with
        // the buddy quiet. iPad: at the leading edge; iPhone: with the calendar and ••• (beside the
        // inline title iOS would fold it into a second ••• menu).
        if AskNina.isOn(app), !editMode.isEditing, !isCompactWidth {
            ToolbarItem(placement: .topBarLeading) {
                askNinaButton
            }
        }
        if !editMode.isEditing {
            // Round 9: plain – the bar at the bottom is where you log; the + opens the same sheet
            // and keeps its menu. The toolbar's own glass draws it once, in a capsule of its own
            // (a glass button style on it drew a second glass inside that one).
            ToolbarItem(placement: .topBarTrailing) {
                logFoodMenu
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        if isCompactWidth {
            // iPhone: the title is inline and only two buttons fit beside •••; a third is folded
            // into a second ••• by iOS. With Ask Nina on, ✦ takes the calendar's place (Pick a Date…
            // stays in the title's menu); without it, the calendar. At large text the date under
            // the title is short (`relativeSubtitle`), so ✦ keeps its room; ••• has Ask Nina too
            // at the accessibility sizes.
            if AskNina.isOn(app), !editMode.isEditing {
                ToolbarItem(placement: .topBarTrailing) {
                    askNinaButton
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    calendarButton
                }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            moreMenu
        }
        if editMode.isEditing, !selection.isEmpty {
            ToolbarItem(placement: .bottomBar) {
                Menu {
                    EntryActions(entries: selectedEntries, day: day, together: loggedTogether(selectedEntries),
                                 savedMeal: savedMealName(selectedEntries))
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
            logFoodMenu
                .help("Log Food (⌘N)")
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            calendarButton
        }
        ToolbarItem(placement: .primaryAction) {
            shareDayLink
                .help("Share this day as text")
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
    /// Ask Nina, the AI chat (a sheet on iPhone and iPad): Nina herself in a 28 pt circle (buddy
    /// presence compact or full), ✦ when quiet and on the tour's practice page. The circle is one
    /// bitmap (`NinaBuddyAvatar.toolbarImage`): a bar button takes only a real image as its icon –
    /// with the drawn avatar view there, iOS showed neither her nor the button.
    private var askNinaButton: some View {
        Button {
            app.askNina()
        } label: {
            if showsBuddyButton, let avatar = NinaBuddyAvatar.toolbarImage() {
                Label {
                    Text("Ask Nina")
                } icon: {
                    Image(uiImage: avatar)
                        .renderingMode(.original)
                }
            } else {
                Label("Ask Nina", systemImage: "sparkles")
            }
        }
        .accessibilityLabel("Ask Nina")
    }

    /// The toolbar's Ask Nina shows the buddy: not quiet, not the practice page. Today's cards then
    /// go without her (`BuddyPresence.showsInTodayCards`).
    private var showsBuddyButton: Bool {
        BuddyPresence.isOnTodayToolbar(app)
    }

    /// •••: Undo the last change (for 2 minutes), select entries, share the day, create, the day's
    /// nutrients, "Not Everything Is Logged", Goals & Plan, the tour and Settings.
    private var moreMenu: some View {
        Menu {
            if let undo = app.offeredUndo {
                Button(undo.menuTitle, systemImage: "arrow.uturn.backward") { app.undoRecent() }
                Divider()
            }
            if editMode.isEditing {
                Button("Done Selecting", systemImage: "checkmark") { withAnimation { editMode = .inactive; selection = [] } }
            } else {
                Button("Select Entries", systemImage: "checkmark.circle") { withAnimation { editMode = .active } }
            }
            // At the accessibility sizes iOS may fold ✦ out of the toolbar: Ask Nina stays here.
            if isCompactWidth, typeSize.isAccessibilitySize, AskNina.isOn(app), !editMode.isEditing {
                Button("Ask Nina", systemImage: "sparkles") { app.askNina() }
            }
            shareDayLink
            // Round 10: the food camera for the day shown (the meal of the hour).
            Button("Photo of a Meal…", systemImage: "camera") { app.openPhotoLog(day: day, meal: nil) }
            Button("Create…", systemImage: "plus.square.on.square") { app.sheet = .create }
            Button("Import CSV…", systemImage: "doc.on.clipboard") { app.sheet = .quickImport(nil) }
            Button("Nutrients of the Day", systemImage: "list.bullet.rectangle") { app.sheet = .dayNutrition(day) }
            if offersIncompleteLog {
                Toggle(isOn: incompleteLog) {
                    Label("Not Everything Is Logged", systemImage: "exclamationmark.circle")
                }
            }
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

    /// Today, Yesterday or another day from the title (iPhone and iPad).
    @ViewBuilder
    private var titleMenu: some View {
        Button("Today", systemImage: "sun.max") { app.selectedDay = app.today }
            .disabled(day == app.today)
        Button("Yesterday", systemImage: "arrow.uturn.backward") { app.selectedDay = app.today.adding(days: -1) }
            .disabled(day == app.today.adding(days: -1))
        Button("Pick a Date…", systemImage: "calendar") {
            pickedDate = day.date()
            showCalendar = true
        }
    }

    /// The date under a relative title ("Today" → "Tuesday, 16 December"); none under a date. On
    /// iPhone at large text it is short ("Wed, 23 Dec"): the long one left no room for ✦ beside +
    /// and ••• on some days ("Wednesday, December 23"), and iOS dropped it.
    private var relativeSubtitle: String {
        guard abs(app.today.days(to: day)) <= 1 else { return "" }
        if isCompactWidth, typeSize >= .xLarge {
            return day.date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
        return day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
    #endif

    /// "Share Day…": the day as plain text (`DaySummaryText`) for a message, a note or a coach.
    private var shareDayLink: some View {
        ShareLink(item: daySummaryText, subject: Text("My day in \(AppInfo.name)"),
                  preview: SharePreview("\(Fmt.dayTitle(day, today: app.today)) in \(AppInfo.name)", image: Image(systemName: "fork.knife"))) {
            Label("Share Day…", systemImage: "square.and.arrow.up")
        }
    }

    /// The day as text: each meal with its foods, the totals against the goal, water (TodayShare.swift).
    private var daySummaryText: String {
        app.daySummaryText(for: day, entries: entries, water: water)
    }

    /// The month calendar: picking a day shows it at once.
    private var calendarPicker: some View {
        VStack(spacing: NinaSpace.m) {
            DatePicker("Day", selection: $pickedDate, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .onChange(of: pickedDate) { _, date in
                    show(DayKey(date: date))
                }
            HStack {
                Button("Today") { show(app.today) }
                    .disabled(day == app.today)
                Spacer()
            }
        }
        .padding()
        .frame(minWidth: 320)
        .presentationCompactAdaptation(.popover)
    }

    /// Shows `target` and closes the calendar; VoiceOver hears which day it is.
    private func show(_ target: DayKey) {
        showCalendar = false
        guard target != day else { return }
        app.selectedDay = target
        AccessibilityNotification.Announcement("Showing \(Fmt.dayTitle(target, today: app.today))").post()
    }
}

/// Scrolls the meals list to a meal when the app asks for it (`AppModel.todayScrollTarget`: Nina's
/// "Show" on the bar, a report's day link), then clears the request. On appear too: "Show" may
/// switch the day first, which builds a new day view with the request already waiting.
private struct TodayMealScroll: ViewModifier {
    let proxy: ScrollViewProxy

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .task(id: app.todayScrollTarget) {
                guard let meal = app.todayScrollTarget, !app.isSandbox else { return }
                // Let the list lay out its rows first (a new day's view has just appeared).
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, app.todayScrollTarget == meal else { return }
                NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
                    proxy.scrollTo(DayView.mealID(meal), anchor: .top)
                }
                app.todayScrollTarget = nil
            }
    }
}

/// Everything you can do with one or more entries (context menu, selection menu).
struct EntryActions: View {
    let entries: [LogEntry]
    let day: DayKey
    /// The meal these entries were logged together with (two or more foods): "Edit Meal…".
    var together: [LogEntry] = []
    /// The logged saved meal these entries are, as one row (build 85): its name – "Log Again Now"
    /// logs it again as one meal, "Delete Meal" takes all of it with one toast.
    var savedMeal: String? = nil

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
            Button("Mark as Eaten", systemImage: "checkmark.circle") { app.confirm(planned, name: savedMeal) }
        }
        Button("Log Again Now", systemImage: "arrow.clockwise") {
            if let savedMeal {
                app.logSavedMealAgain(entries, name: savedMeal)
            } else {
                app.logAgain(entries)
            }
        }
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
        if let savedMeal {
            Button("Delete Meal", systemImage: "trash", role: .destructive) {
                app.trashSavedMeal(entries, name: savedMeal)
            }
        } else {
            Button(entries.count == 1 ? "Delete" : "Delete \(entries.count) Entries", systemImage: "trash", role: .destructive) {
                app.trash(entries)
            }
        }
    }
}
