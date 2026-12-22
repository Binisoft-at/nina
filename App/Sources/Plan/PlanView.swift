import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// The week ahead (round 6, §6 Plan tab): My Plan, then a week board – each of the next 7 days
/// with what's planned (the foods' emoji, "577 planned of 2,400 kcal" and a thin bar) or, with
/// nothing planned, the day's target ("Gym day · 2,450 kcal") – the quick ways to plan, and the routines
/// that plan themselves. Planned food counts once confirmed – logging becomes one tap. Built from
/// `app.today` (with "Day starts at"), so its seven days move on with the day.
///
/// Round 7: the week at a glance on top (`PlanWeekGlance`: day types and planned against the
/// goal), a day's swipe and menu plan food there ("Plan Food…", "Copy Today Here", "Like Last
/// Week"), the + is a menu (plan tomorrow, a new routine), and iPhone has the ••• menu.
struct PlanView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        PlanWeekView(today: app.today)
            .id(app.today)
    }
}

/// The Plan page for one diary day: its seven days and their planned foods are fetched for it.
private struct PlanWeekView: View {
    @Environment(AppModel.self) private var app
    @Query(filter: #Predicate<PlanRule> { $0.deletedAt == nil }, sort: \PlanRule.minutes) private var rules: [PlanRule]
    /// The seven days' entries (planned, and what today has eaten for the week glance).
    @Query private var weekEntries: [LogEntry]
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    /// At the accessibility sizes the week glance leaves its bars out: so does its footer.
    @Environment(\.dynamicTypeSize) private var typeSize
    private let today: DayKey
    private let days: [DayKey]

    init(today: DayKey) {
        self.today = today
        let end = today.adding(days: 6)
        days = DayKey.range(today, through: end)
        let first = today.rawValue, last = end.rawValue
        _weekEntries = Query(filter: #Predicate<LogEntry> { $0.day >= first && $0.day <= last && $0.deletedAt == nil },
                             sort: [SortDescriptor(\LogEntry.day), SortDescriptor(\LogEntry.time), SortDescriptor(\LogEntry.sortOrder)])
    }

    /// The planned food of the seven days.
    private var planned: [LogEntry] {
        weekEntries.filter { $0.entryStatus == .planned }
    }

    var body: some View {
        List {
            myPlanSection
            weekSection
            daysSection
            quickSection
            routinesSection
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .ninaListSurface()
        .navigationTitle("Plan")
        .toolbar { toolbar }
    }

    /// + (plan food for tomorrow, tomorrow like today, a new routine); iPhone: then •••.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            addMenu
        }
        #if os(iOS)
        if sizeClass == .compact {
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                NinaAppMenu()
            }
        }
        #endif
    }

    private var addMenu: some View {
        Menu {
            Button("Plan Food for Tomorrow\u{2026}", systemImage: "fork.knife") {
                app.sheet = .addFood(day: today.adding(days: 1), meal: nil)
            }
            Button("Plan Tomorrow Like Today", systemImage: "calendar.badge.plus") {
                planTomorrowLikeToday()
            }
            Divider()
            Button("New Routine\u{2026}", systemImage: "repeat") {
                app.sheet = .planRule(nil, recipe: nil)
            }
        } label: {
            Label("Add", systemImage: "plus")
        }
        .accessibilityHint("Plan food or set up a routine")
        #if os(macOS)
        .help("Plan food or set up a routine")
        #endif
    }

    // MARK: My Plan

    /// The coach plan (phases, day types, checks) from the tab named Plan – also before it is set
    /// up, so it can be found here.
    private var myPlanSection: some View {
        Section {
            Button {
                app.sheet = .plan
            } label: {
                PlanMyPlanRow(detail: planLine)
            }
            .buttonStyle(.plain)
        }
        .ninaRowSurface()
    }

    /// "Lean gain · week 4 of 15" – the running phase, else what the plan holds.
    private var planLine: String {
        let plan = app.settings.plan
        guard plan.isSetUp else { return "Set up phases, day types and daily checks" }
        if let running = plan.activePhase(on: today) {
            // "Running · week 4 of 15" → "week 4 of 15"; without weeks just "running".
            let status: String = PlanEditorData.phaseStatus(running, plan: plan, today: today)
            let prefix = "Running · "
            let detail: String = status.hasPrefix(prefix) ? String(status.dropFirst(prefix.count)) : status.lowercased()
            return "\(PlanEditorData.phaseName(running)) · \(detail)"
        }
        return "Phases, day types and daily checks"
    }

    // MARK: The week at a glance

    /// The seven days side by side: day types and planned against each day's goal. Left out when
    /// there is neither a goal nor a day type to show.
    @ViewBuilder
    private var weekSection: some View {
        let summary = weekSummary
        if summary.hasGoals || summary.hasDayTypes {
            Section {
                PlanWeekGlance(summary: summary) { day in app.show(day: day) }
            } footer: {
                Text(weekFooter(summary))
            }
            .ninaRowSurface()
        }
    }

    /// What the glance shows; at the accessibility sizes (no bars) only the day types or the tap.
    private func weekFooter(_ summary: WeekSummary) -> String {
        if summary.hasGoals, !typeSize.isAccessibilitySize {
            return "Each bar is a day\u{2019}s goal; the green part is planned (today: eaten, then planned)."
        }
        return summary.hasDayTypes ? "Each day\u{2019}s type at a glance." : "Tap a day to open it."
    }

    private var weekSummary: WeekSummary {
        let settings = app.settings
        let entries = weekEntries.compactMap { (entry: LogEntry) -> WeekSummary.Entry? in
            let status = entry.entryStatus
            guard status != .skipped else { return nil }
            return WeekSummary.Entry(day: entry.dayKey, energy: entry.energy, isPlanned: status == .planned)
        }
        return WeekSummary(days: days, today: today, entries: entries, goal: { settings.targets(for: $0).energy }) { day in
            guard let chip = settings.todayCoachChip(for: day, today: today) else { return nil }
            return WeekSummary.DayType(id: chip.id, name: chip.name, emoji: chip.emoji,
                                       source: chip.isManual ? .manual : .schedule)
        }
    }

    // MARK: The week board

    private var daysSection: some View {
        Section {
            ForEach(days) { day in
                dayRow(day)
            }
        } header: {
            Text("Next 7 days")
                .info(daysInfo.title, daysInfo.text)
        }
        .ninaRowSurface()
    }

    /// A day: tap to open it; with plan day types its type on the right sets the type. Swipe right
    /// (or the menu) to plan food there.
    private func dayRow(_ day: DayKey) -> some View {
        let entries = planned.filter { $0.day == day.rawValue }
        let chip: CoachBoard.Chip? = app.settings.todayCoachChip(for: day, today: today)
        return HStack(spacing: NinaSpace.s) {
            Button {
                app.show(day: day)
            } label: {
                PlanBoardDayRow(day: day, today: today, entries: entries, chip: chip,
                                target: app.settings.targets(for: day).energy)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens this day on Today")
            if let chip {
                PlanDayTypeButton(chip: chip, day: day, today: today)
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button(planFoodTitle(day), systemImage: "plus") { planFood(on: day) }
                .ninaConfirmTint()
        }
        .contextMenu {
            dayMenu(day, entries: entries, chip: chip)
        }
    }

    /// "Plan Food" on a day ahead, "Log Food" on today (it is eaten there).
    private func planFoodTitle(_ day: DayKey) -> String {
        day > today ? "Plan Food" : "Log Food"
    }

    /// The log sheet for `day`: food added there is planned on a day ahead (`defaultStatus`).
    private func planFood(on day: DayKey) {
        app.sheet = .addFood(day: day, meal: nil)
    }

    /// Touch and hold (right-click on the Mac): plan food there, the day type, then the planned food.
    @ViewBuilder
    private func dayMenu(_ day: DayKey, entries: [LogEntry], chip: CoachBoard.Chip?) -> some View {
        Button("\(planFoodTitle(day))\u{2026}", systemImage: "plus") { planFood(on: day) }
        if day > today {
            Button("Copy Today Here", systemImage: "doc.on.doc") { copyToday(to: day) }
            if entries.isEmpty {
                // Fills a day with nothing planned yet (`planLikeLastWeek`).
                Button("Plan Like Last Week", systemImage: "calendar") { app.planLikeLastWeek([day]) }
            }
        }
        Divider()
        if let chip {
            Menu {
                TodayCoachDayTypeMenu(chip: chip, day: day)
            } label: {
                Label("Day Type", systemImage: "calendar.day.timeline.left")
            }
        }
        if !entries.isEmpty {
            Button("Confirm All as Eaten", systemImage: "checkmark.circle") { app.confirm(entries) }
            Button("Remove Plan", systemImage: "trash", role: .destructive) { app.trash(entries) }
        }
    }

    /// What planned food is, how to open a day and, with plan day types, what the button on the
    /// right does (the list's old footnote).
    private var daysInfo: (title: String, text: String) {
        PlanInfo.days(hasDayTypes: app.settings.todayCoachHasDayTypes)
    }

    // MARK: Plan quickly

    private var quickSection: some View {
        Section {
            Button {
                planTomorrowLikeToday()
            } label: {
                Label("Plan Tomorrow Like Today", systemImage: "calendar.badge.plus")
                    .foregroundStyle(NinaColor.accent)
            }
            Button {
                app.planLikeLastWeek(Array(days.dropFirst()))
            } label: {
                Label("Plan the Week Like Last Week", systemImage: "calendar")
                    .foregroundStyle(NinaColor.accent)
            }
        } header: {
            Text("Plan quickly")
                .info(PlanInfo.quick.title, PlanInfo.quick.text)
        }
        .ninaRowSurface()
    }

    /// Today's foods (not the skipped ones) planned for tomorrow; a routine's meal that tomorrow
    /// already has stays out.
    private func planTomorrowLikeToday() {
        copyToday(to: today.adding(days: 1))
    }

    /// Today's foods (not the skipped ones) planned on `day`.
    private func copyToday(to day: DayKey) {
        let todays = app.store.entries(on: today).filter { $0.entryStatus != .skipped }
        guard !todays.isEmpty else {
            app.toasts.show("Nothing logged today yet", symbol: "info.circle")
            return
        }
        app.copy(todays, to: day, status: .planned)
    }

    // MARK: Routines

    private var routinesSection: some View {
        Section {
            ForEach(rules) { rule in
                routineRow(rule)
            }
            Button {
                app.sheet = .planRule(nil, recipe: nil)
            } label: {
                Label("New Routine", systemImage: "plus.circle")
                    .foregroundStyle(NinaColor.accent)
            }
        } header: {
            Text("Routines")
                .info(PlanInfo.routines.title, PlanInfo.routines.text)
        } footer: {
            Text("A routine plans a saved meal on chosen weekdays, e.g. your usual breakfast Mon–Fri at 7:30.")
        }
        .ninaRowSurface()
    }

    private func routineRow(_ rule: PlanRule) -> some View {
        RoutineRow(rule: rule, today: today)
            .contentShape(.rect)
            .onTapGesture { app.sheet = .planRule(rule, recipe: nil) }
            .contextMenu {
                Button("Edit…", systemImage: "pencil") { app.sheet = .planRule(rule, recipe: nil) }
                Button("Delete", systemImage: "trash", role: .destructive) { app.trash(rule) }
            }
            .swipeActions {
                Button("Delete", systemImage: "trash", role: .destructive) { app.trash(rule) }
            }
    }
}

/// The ⓘ texts of the Plan tab: planned food and day types, routines, planning quickly.
private enum PlanInfo {
    /// "Next 7 days".
    static func days(hasDayTypes: Bool) -> (title: String, text: String) {
        #if os(macOS)
        let open = "Click a day to open it, or right-click it to plan food there."
        let types = " The button on the right is the day's type, with its own calories – click it to change it; filled means you picked it by hand."
        #else
        let open = "Tap a day to open it, or swipe it to the right to plan food there."
        let types = " The button on the right is the day's type, with its own calories – tap it to change it; filled means you picked it by hand."
        #endif
        let planned = "Each day shows what's planned against its goal, or the goal when nothing is planned yet. Planned food "
            + "counts once you mark it eaten – or answer the reminder."
        guard hasDayTypes else {
            return ("Planned food", "\(planned) \(open) Food logged on a day ahead is planned; on today, switch on Plan for Later.")
        }
        return ("Planned food and day types", "\(planned) \(open)" + types)
    }

    static let routines: (title: String, text: String) = (
        "Routines",
        "A routine puts a saved meal into your diary as planned on the weekdays you choose, a few days ahead – you "
            + "only confirm it. Switch one off to pause it."
    )

    static let quick: (title: String, text: String) = (
        "Plan quickly",
        "Plan Tomorrow Like Today copies today's food to tomorrow as planned. Plan the Week Like Last Week fills each of "
            + "the next 6 days that has nothing planned yet with what you ate on that weekday last week."
    )
}

/// "My Plan" with the running phase, at the top of the Plan tab.
private struct PlanMyPlanRow: View {
    let detail: String

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            NinaIconTile("calendar.badge.checkmark", hue: .body, size: 36)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text("My Plan")
                    .font(NinaFont.cardTitle)
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: NinaSpace.s)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, NinaSpace.xs)
        .contentShape(.rect)
    }
}

/// A Plan day's type (§5.4 `DayTypeChip` without the name): its emoji (or first letter) in a
/// round button – filled when picked by hand, outlined when it comes from the schedule. A tap
/// opens the week strip's day-type menu (every type with the day's kcal, "Back to Schedule");
/// picking one shows a toast with Undo.
private struct PlanDayTypeButton: View {
    let chip: CoachBoard.Chip
    let day: DayKey
    let today: DayKey

    var body: some View {
        Menu {
            Section(Fmt.dayTitle(day, today: today)) {
                TodayCoachDayTypeMenu(chip: chip, day: day)
            }
        } label: {
            face
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Choose the day type")
        #if os(macOS)
        .help("Day type: \(chip.name) – click to change")
        #endif
    }

    /// The type's emoji, else the first letter of its name.
    private var mark: String {
        if !chip.emoji.isEmpty { return chip.emoji }
        return String(chip.name.prefix(1)).uppercased()
    }

    private var accessibilityText: String {
        let source = chip.isManual ? "picked by hand" : "from your schedule"
        return "Day type: \(chip.quotaText ?? chip.name), \(source)"
    }

    private var face: some View {
        Text(mark)
            .font(chip.emoji.isEmpty ? Font.subheadline.weight(.semibold) : Font.title3)
            .foregroundStyle(chip.isManual ? Color.white : NinaColor.accentInk)
            .frame(width: 36, height: 36)
            .background { background }
            .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
            .contentShape(.circle)
    }

    /// Filled (the action fill) when picked by hand, the accent tint with a ring from the schedule
    /// – the same two looks as the day-type chip on Today.
    @ViewBuilder
    private var background: some View {
        if chip.isManual {
            Circle().fill(NinaColor.actionFill)
        } else {
            Circle()
                .fill(NinaColor.accent.opacity(0.12))
                .overlay { Circle().strokeBorder(NinaColor.accent.opacity(0.6), lineWidth: 1) }
        }
    }
}

/// One day of the week board: the date (weekday letter over the number, today in the accent),
/// "Today" / "Tomorrow" / "Thu, 3 Dec", then what's planned – the foods' emoji, "577 planned of
/// 2,400 kcal" and a thin bar – or, with nothing planned, the day's target ("Gym day · 2,450 kcal").
private struct PlanBoardDayRow: View {
    let day: DayKey
    let today: DayKey
    let entries: [LogEntry]
    let chip: CoachBoard.Chip?
    /// The day's kcal target.
    let target: Double

    @Environment(\.dynamicTypeSize) private var typeSize

    private var plannedEnergy: Double { entries.map(\.energy).reduce(0, +) }

    var body: some View {
        HStack(alignment: .center, spacing: NinaSpace.m) {
            dateColumn
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text(Fmt.dayTitle(day, today: today))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                if entries.isEmpty {
                    targetLine
                } else {
                    plannedSummary
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, NinaSpace.xs)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .accessibilityHint("Opens the day")
    }

    private var dateColumn: some View {
        VStack(spacing: 0) {
            Text(Fmt.weekdayLetter(day))
                .font(NinaFont.micro)
                .foregroundStyle(day == today ? NinaColor.accent : Color.secondary)
            Text("\(day.day)")
                .font(NinaFont.metricM)
                .foregroundStyle(day == today ? NinaColor.accent : Color.primary)
        }
        .frame(minWidth: 36)
    }

    /// "Gym day · 2,450 kcal", or "2,400 kcal goal" without plan day types.
    private var targetLine: some View {
        Text(targetText)
            .font(NinaFont.rowDetail)
            .foregroundStyle(.secondary)
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
    }

    private var targetText: String {
        guard target > 0 else { return "Nothing planned" }
        if let chip { return "\(chip.title) · \(Fmt.energy(target))" }
        return "\(Fmt.energy(target)) goal"
    }

    /// The foods' emoji, "577 planned of 2,400 kcal" and a thin bar of the planned share.
    private var plannedSummary: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs + 2) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NinaSpace.s) {
                    PlanEmojiStack(emojis: emojis)
                    plannedText
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    PlanEmojiStack(emojis: emojis)
                    plannedText
                }
            }
            if target > 0 {
                MeterBar(fraction: plannedEnergy / target, fill: NinaColor.accent, height: 4)
                    .frame(maxWidth: 220)
            }
        }
    }

    /// "577 planned of 2,400 kcal" (not "577 of 2,400", which reads as the day's total).
    private var plannedText: some View {
        let amount = Fmt.energy(plannedEnergy, showUnit: false)
        let text = target > 0 ? "\(amount) planned of \(Fmt.energy(target))" : "\(Fmt.energy(plannedEnergy)) planned"
        // Two lines rather than "577 planned of 2,4…" at the large text sizes.
        return Text(text)
            .font(NinaFont.metricXS)
            .foregroundStyle(.secondary)
            .lineLimit(2)
    }

    /// The planned foods' emoji in the order the day runs, each once, at most four.
    private var emojis: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for entry in entries {
            let emoji = entry.foodEmoji
            if seen.insert(emoji).inserted { result.append(emoji) }
            if result.count == 4 { break }
        }
        return result
    }

    /// "Tomorrow, gym day. Planned: Oat porridge, Blueberries, 577 planned of 2,400 kcal."
    private var spokenText: String {
        var parts: [String] = [Fmt.dayTitle(day, today: today)]
        if let chip { parts.append(chip.title) }
        if entries.isEmpty {
            parts.append(target > 0 ? "Nothing planned, goal \(Fmt.energy(target))" : "Nothing planned")
        } else {
            let names = entries.map(\.displayName).joined(separator: ", ")
            let energy = Fmt.energy(plannedEnergy, showUnit: false)
            let amount = target > 0 ? "\(energy) planned of \(Fmt.energy(target))" : "\(Fmt.energy(plannedEnergy)) planned"
            parts.append("Planned: \(names), \(amount)")
        }
        return parts.joined(separator: ". ")
    }
}

/// Up to four emoji in small overlapping circles.
private struct PlanEmojiStack: View {
    let emojis: [String]

    var body: some View {
        HStack(spacing: -6) {
            ForEach(Array(emojis.enumerated()), id: \.offset) { (item: (offset: Int, element: String)) in
                Text(item.element)
                    .font(.system(size: 13))
                    .frame(width: 24, height: 24)
                    .background(NinaColor.inner, in: .circle)
                    .overlay { Circle().strokeBorder(NinaColor.card, lineWidth: 1.5) }
                    .zIndex(Double(emojis.count - item.offset))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A routine: its meal's emoji, the saved meal, "Breakfast · 7:30 · Mon–Fri", when it plans next
/// ("next: tomorrow") and the switch that pauses it.
private struct RoutineRow: View {
    let rule: PlanRule
    let today: DayKey
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            Text(app.settings.meal(rule.meal).emoji)
                .font(.title3)
                .frame(width: 36, height: 36)
                .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.badge(36), style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(rule.title)
                    .foregroundStyle(rule.isActive ? Color.primary : Color.secondary)
                Text(detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: NinaSpace.s)
            Toggle("Active", isOn: Binding(get: { rule.isActive }, set: { app.setActive(rule, $0) }))
                .labelsHidden()
                .tint(NinaColor.actionFill)
                .accessibilityLabel("\(rule.title) active")
        }
    }

    /// "Breakfast · 7:30 · Mon–Fri · next: tomorrow" ("paused" while off).
    private var detail: String {
        let base = "\(app.settings.meal(rule.meal).name) · \(Fmt.clock(rule.minutes)) · \(rule.days.summary)"
        guard rule.isActive else { return base + " · paused" }
        guard let next = nextDay else { return base }
        return base + " · next: " + nextText(next)
    }

    /// The next day (from today, within a week) on the routine's weekdays.
    private var nextDay: DayKey? {
        let days = rule.days
        return (0..<7).map { today.adding(days: $0) }.first { days.contains($0) }
    }

    /// "today", "tomorrow" or "Thu, 3 Dec".
    private func nextText(_ day: DayKey) -> String {
        let distance = today.days(to: day)
        return distance <= 1 ? Fmt.dayTitle(day, today: today).lowercased() : Fmt.dayTitle(day, today: today)
    }
}

/// A routine: which saved meal, at which meal and time, on which weekdays.
struct PlanRuleEditor: View {
    let rule: PlanRule?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Recipe> { $0.deletedAt == nil }, sort: \Recipe.name) private var recipes: [Recipe]
    @State private var recipeID: UUID?
    @State private var meal: String
    @State private var time: Date
    @State private var weekdays: Weekdays
    @State private var notify: Bool

    init(rule: PlanRule?, recipe: Recipe?) {
        self.rule = rule
        _recipeID = State(initialValue: rule?.recipeUUID ?? recipe?.uuid)
        let meal = rule?.meal ?? (recipe?.defaultMeal.isEmpty == false ? recipe?.defaultMeal ?? "breakfast" : "breakfast")
        _meal = State(initialValue: meal)
        let minutes = rule?.minutes ?? MealSlot.defaults.first { $0.id == meal }?.minutes ?? 450
        _time = State(initialValue: DayKey.today().date(minutes: minutes))
        _weekdays = State(initialValue: rule?.days ?? .workdays)
        _notify = State(initialValue: rule?.notify ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if recipes.isEmpty {
                        Text("Save a meal first (New Meal below, or \u{201C}Save as Meal\u{201D} on diary entries). Routines plan saved meals.")
                            .foregroundStyle(.secondary)
                        Button("New Meal…") { app.present(.recipe(nil, kind: .meal)) }
                    } else {
                        Picker("Meal to plan", selection: $recipeID) {
                            Text("Choose…").tag(UUID?.none)
                            ForEach(recipes) { recipe in
                                Text("\(recipe.symbol) \(recipe.displayName)").tag(Optional(recipe.uuid))
                            }
                        }
                    }
                }
                .ninaRowSurface()
                Section {
                    Picker("At", selection: $meal) {
                        ForEach(app.settings.meals) { slot in Text("\(slot.emoji) \(slot.name)").tag(slot.id) }
                    }
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    HStack(spacing: 6) {
                        ForEach(1...7, id: \.self) { weekday in
                            Button {
                                weekdays.toggle(weekday)
                            } label: {
                                Text(String(Weekdays.shortNames[weekday - 1].prefix(2)))
                                    .font(.footnote.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 36)
                                    .foregroundStyle(weekdays.days.contains(weekday) ? Color.white : .primary)
                                    .background(weekdays.days.contains(weekday) ? AnyShapeStyle(NinaColor.actionFill) : AnyShapeStyle(Color.secondary.opacity(0.12)),
                                                in: .rect(cornerRadius: NinaRadius.tile, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Weekdays.shortNames[weekday - 1])
                            .accessibilityAddTraits(weekdays.days.contains(weekday) ? .isSelected : [])
                        }
                    }
                    Toggle("Remind me to confirm", isOn: $notify)
                } footer: {
                    Text(footer)
                }
                .ninaRowSurface()
                if let rule {
                    Section {
                        Button("Delete Routine", systemImage: "trash", role: .destructive) {
                            app.trash(rule)
                            dismiss()
                        }
                    }
                    .ninaRowSurface()
                }
            }
            .formStyle(.grouped)
            .ninaListSurface()
            .navigationTitle(rule == nil ? "New Routine" : "Routine")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(recipeID == nil || weekdays.isEmpty)
                        .ninaConfirmTint()
                }
            }
        }
        .sheetFrame(minWidth: 480, minHeight: 520)
    }

    private var footer: String {
        let ahead = "\(weekdays.summary). The plan appears in your diary a few days ahead."
        guard rule != nil else { return ahead }
        return ahead + " Saving a change to the meal, time or days replaces the planned meals you haven't confirmed yet."
    }

    private func save() {
        guard let recipeID, let recipe = recipes.first(where: { $0.uuid == recipeID }) else { return }
        app.saveRoutine(rule, recipe: recipe, meal: meal, minutes: ClockTime.minutes(of: time), weekdays: weekdays, notify: notify)
        dismiss()
    }
}
