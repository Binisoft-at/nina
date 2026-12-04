import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// The ring with what's left, eaten / budget and the focus nutrients (the person's priorities).
/// With a coach plan: the day-type chip at the top and the week average at the bottom.
struct DaySummaryCard: View {
    let day: DayKey
    let progress: DayProgress
    let focus: [Nutrient]
    var isTrainingDay = false
    /// The day type ("🏋️ Gym day"); nil without a plan with day types.
    var chip: CoachBoard.Chip? = nil
    /// "Week avg 2,380 of 2,400 kcal"; nil without one.
    var weekAverage: String? = nil
    /// "Protein meals 3 of 4"; nil without a protein rule.
    var proteinMeals: String? = nil

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var remaining: Double { progress.energyRemaining }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                if let chip {
                    chipRow(chip)
                        .todayCoachWorkoutHint(day: day)
                }
                ringRow
            }
            bars
        }
        .padding(18)
        .background(Color.cardBackground, in: .rect(cornerRadius: 24, style: .continuous))
        .contentShape(.rect)
        .onTapGesture(count: 2) { app.sheet = .dayNutrition(day) }
    }

    /// Ring and numbers side by side; one under the other at the accessibility text sizes, where
    /// the numbers no longer fit next to the ring.
    @ViewBuilder
    private var ringRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 16) {
                ring
                stats
            }
        } else {
            HStack(alignment: .center, spacing: 20) {
                ring
                stats
                Spacer(minLength: 0)
            }
        }
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: 10) {
            StatTile(title: "Eaten", value: Fmt.energy(progress.energyEaten))
            StatTile(title: goalTitle, value: Fmt.energy(progress.energyBudget), detail: goalDetail)
                .animation(.snappy, value: progress.energyBudget)
                .info(goalInfo.title, goalInfo.text)
            if progress.totals.plannedCount > 0 {
                Label("\(Fmt.energy(progress.totals.planned.energy)) planned", systemImage: "circle.dashed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var ring: some View {
        ZStack {
            ProgressRing(progress: progress.energyFraction, lineWidth: 16,
                         planned: progress.energyBudget > 0 ? progress.totals.projected.energy / progress.energyBudget : 0)
            VStack(spacing: 0) {
                Text(Fmt.energy(abs(remaining), showUnit: false))
                    .font(.system(.title, design: .rounded, weight: .bold).monospacedDigit())
                    .contentTransition(.numericText(value: remaining))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(remaining >= 0 ? "kcal left" : "kcal over")
                    .font(.caption)
                    .foregroundStyle(remaining >= 0 ? Color.secondary : Color.orange)
            }
            .padding(.horizontal, 18)
        }
        // A fixed-size ring: larger text would no longer fit inside it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: 138, height: 138)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Fmt.energy(abs(remaining))) \(remaining >= 0 ? "left" : "over")")
    }

    private var bars: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(focus.prefix(4), id: \.self) { nutrient in
                NutrientBar(nutrient: nutrient, value: progress.totals.eaten.value(nutrient),
                            target: progress.targets.target(for: nutrient) ?? 0)
            }
            if weekAverage != nil || proteinMeals != nil {
                DaySummaryFootnotes(weekAverage: weekAverage, proteinMeals: proteinMeals)
                    .padding(.top, 2)
            }
        }
    }

    /// The day-type chip with its ⓘ (what a day type is and how to change it).
    private func chipRow(_ chip: CoachBoard.Chip) -> some View {
        let note: TodayInfo.Note = TodayInfo.dayType(hasQuota: chip.quotaText != nil)
        return HStack(spacing: 6) {
            TodayCoachChip(chip: chip, day: day)
            InfoButton(note.title, note.text)
        }
    }

    /// The goal tile's ⓘ: what "kcal left" counts (activity bonus, planned food).
    private var goalInfo: TodayInfo.Note {
        let settings = app.settings
        return TodayInfo.caloriesLeft(activityBonus: progress.activityBonus, bonusShare: settings.activityBonusShare,
                                      fromPlan: settings.plan.isSetUp)
    }

    /// "Gym day goal" with a plan's day type, else "Training day goal" / "Goal"; with activity
    /// from Apple Health the budget.
    private var goalTitle: String {
        if progress.activityBonus > 0 { return "Budget incl. activity" }
        if let chip { return "\(chip.title) goal" }
        return isTrainingDay ? "Training day goal" : "Goal"
    }

    private var goalDetail: String? {
        guard progress.activityBonus > 0 else { return nil }
        return "+\(Fmt.energy(progress.activityBonus)) from Apple Health"
    }
}

/// The summary card's small lines: the week average and the protein meals, side by side when
/// they fit, else one under the other, with one ⓘ for both.
private struct DaySummaryFootnotes: View {
    let weekAverage: String?
    let proteinMeals: String?

    var body: some View {
        HStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    lines(separated: true)
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    lines(separated: false)
                }
            }
            InfoButton(note.title, note.text)
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }

    private var note: TodayInfo.Note {
        TodayInfo.footnotes(weekAverage: weekAverage != nil, proteinMeals: proteinMeals != nil)
    }

    @ViewBuilder
    private func lines(separated: Bool) -> some View {
        if let weekAverage {
            Text(weekAverage)
        }
        if separated, weekAverage != nil, proteinMeals != nil {
            Text("·")
                .accessibilityHidden(true)
        }
        if let proteinMeals {
            Text(proteinMeals)
                .accessibilityHint("Meals that reached your protein minimum")
        }
    }
}

/// Seven days with a tiny ring each; tap a day, swipe or use the arrows for other weeks.
struct WeekStrip: View {
    let selected: DayKey

    @Environment(AppModel.self) private var app
    @Query private var entries: [LogEntry]
    private let days: [DayKey]

    init(selected: DayKey) {
        self.selected = selected
        let start = selected.startOfWeek()
        let end = start.adding(days: 6)
        days = DayKey.range(start, through: end)
        let first = start.rawValue, last = end.rawValue
        _entries = Query(filter: #Predicate<LogEntry> { $0.day >= first && $0.day <= last && $0.deletedAt == nil })
    }

    /// With plan day types each day gets a line for its type's emoji and a touch-and-hold menu.
    private var showsTypes: Bool { app.settings.todayCoachHasDayTypes }

    var body: some View {
        let energyByDay = Dictionary(grouping: entries.filter(\.isEaten), by: \.day).mapValues { $0.map(\.energy).reduce(0, +) }
        HStack(spacing: 4) {
            Button {
                withAnimation(.snappy) { app.selectedDay = selected.adding(days: -7) }
            } label: {
                WeekStripChevron(symbol: "chevron.left")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Previous week")
            ForEach(days) { day in
                WeekStripDay(day: day, selected: selected, eaten: energyByDay[day.rawValue] ?? 0,
                             target: app.settings.targets(for: day).energy, showsTypes: showsTypes)
            }
            Button {
                withAnimation(.snappy) { app.selectedDay = selected.adding(days: 7) }
            } label: {
                WeekStripChevron(symbol: "chevron.right")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Next week")
        }
        // Fixed-size rings: larger text would no longer fit them.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .simultaneousGesture(weekSwipe)
    }

    /// A clearly sideways swipe changes the week; a scroll that drifts sideways doesn't.
    private var weekSwipe: some Gesture {
        DragGesture(minimumDistance: 25)
            .onEnded { value in
                let horizontal = value.translation.width
                guard abs(horizontal) > 60, abs(horizontal) > abs(value.translation.height) * 1.5 else { return }
                withAnimation(.snappy) { app.selectedDay = selected.adding(days: horizontal < 0 ? 7 : -7) }
            }
    }
}

/// A week strip arrow: a small glyph on a 44 pt high target that also takes the strip's spacing on
/// both sides (44 pt wide to the touch), so it is easy to hit next to the days.
private struct WeekStripChevron: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.caption.weight(.semibold))
            .frame(width: 36, height: 44)
            .contentShape(Rectangle().inset(by: -4))
    }
}

/// One day of the week strip: weekday letter, ring with the date and, with plan day types, the
/// type's emoji (none for the default type). Touch and hold to set the day's type ahead. Diary
/// entries dropped on it move to that day (⌥ on the Mac copies them), with Undo.
private struct WeekStripDay: View {
    let day: DayKey
    let selected: DayKey
    /// Eaten energy (kcal) and the day's target.
    let eaten: Double
    let target: Double
    let showsTypes: Bool

    @Environment(AppModel.self) private var app
    /// Dragged entries are over this day.
    @State private var isDropTarget = false

    private var fraction: Double { target > 0 ? eaten / target : 0 }

    var body: some View {
        if showsTypes, let chip = app.settings.todayCoachChip(for: day, today: app.today) {
            dayButton
                .contextMenu {
                    TodayCoachDayTypeMenu(chip: chip, day: day)
                }
        } else {
            dayButton
        }
    }

    private var dayButton: some View {
        Button {
            withAnimation(.snappy) { app.selectedDay = day }
        } label: {
            VStack(spacing: 4) {
                Text(Fmt.weekdayLetter(day))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(day == app.today ? Brand.accent : .secondary)
                ring
                if showsTypes {
                    Text(emoji ?? " ")
                        .font(.system(size: 11))
                        .frame(height: 13)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .pointerStyle(.link)
        #endif
        .accessibilityLabel(labelText)
        .accessibilityValue(valueText)
        .accessibilityAddTraits(day == selected ? .isSelected : [])
        .background { dropHighlight }
        .dropDestination(for: NinaEntryDrag.self, action: { drags, _ in
            app.todayDrop(drags, on: day)
        }, isTargeted: { targeted in
            isDropTarget = targeted
        })
    }

    /// A soft tile behind the day while dragged entries are over it.
    private var dropHighlight: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Brand.accent.opacity(isDropTarget ? 0.18 : 0))
    }

    private var ring: some View {
        ZStack {
            ProgressRing(progress: fraction, lineWidth: 3.5)
            Text("\(day.day)")
                .font(.caption.weight(day == selected ? .bold : .regular).monospacedDigit())
                .foregroundStyle(day == selected ? Color.white : .primary)
                .frame(width: 24, height: 24)
                .background(day == selected ? AnyShapeStyle(Brand.accent) : AnyShapeStyle(Color.clear), in: .circle)
        }
        .frame(width: 34, height: 34)
    }

    private var emoji: String? { app.settings.todayCoachStripEmoji(for: day) }

    private var labelText: String {
        let title = Fmt.dayTitle(day, today: app.today)
        guard showsTypes, let type = app.settings.dayType(for: day) else { return title }
        return "\(title), \(type.name) day"
    }

    /// "1,240 of 2,400 kcal eaten", or "Nothing eaten".
    private var valueText: String {
        guard eaten > 0 else { return "Nothing eaten" }
        return "\(Fmt.energy(eaten, showUnit: false)) of \(Fmt.energy(target)) eaten"
    }
}

/// One meal: header with its total and a + menu, the entries, drop target for moving entries here.
/// With a protein minimum per meal the header shows the meal's protein ("32 / 35 g").
struct MealSection: View {
    let slot: MealSlot
    let day: DayKey
    let entries: [LogEntry]
    /// The meal's protein against the plan's minimum; nil = no pill (no minimum, or the meal
    /// doesn't count).
    var protein: ProteinMeals.Meal? = nil
    /// The saved meals for the + menu (queried once by the day, `DayView`).
    var savedMeals: [Recipe] = []

    @Environment(AppModel.self) private var app

    private var eatenEnergy: Double { entries.filter(\.isEaten).map(\.energy).reduce(0, +) }
    private var planned: [LogEntry] { entries.filter(\.isPlanned) }

    var body: some View {
        Section {
            ForEach(entries) { entry in
                EntryRow(entry: entry) { app.confirm([entry]) }
                    .tag(entry.uuid)
                    .draggable(NinaEntryDrag(entry: entry))
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        if entry.isPlanned {
                            Button("Eaten", systemImage: "checkmark") { app.confirm([entry]) }
                                .tint(Brand.accent)
                        } else {
                            Button("Again", systemImage: "arrow.clockwise") { app.logAgain([entry]) }
                                .tint(Brand.accent)
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button("Delete", systemImage: "trash", role: .destructive) { app.trash([entry]) }
                        Button("Edit", systemImage: "slider.horizontal.3") { app.sheet = .editEntry(entry) }
                            .tint(.gray)
                    }
            }
            .dropDestination(for: NinaEntryDrag.self) { drags, _ in
                moveDropped(drags)
            }
            if entries.isEmpty {
                Button {
                    app.sheet = .addFood(day: day, meal: slot.id)
                } label: {
                    Label("Add \(slot.name.lowercased())", systemImage: "plus.circle")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .dropDestination(for: NinaEntryDrag.self) { drags, _ in
                    // False when nothing changes (already in this meal on this day): the drag springs back.
                    let handled = app.todayDrop(drags, on: day, meal: slot.id)
                    return handled
                }
            }
        } header: {
            header
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(slot.emoji)
            Text(slot.name)
                .font(.headline)
                .foregroundStyle(.primary)
                .textCase(nil)
            if let protein {
                TodayCoachProteinPill(meal: protein)
            }
            if !planned.isEmpty {
                Button {
                    app.confirm(planned)
                } label: {
                    Label("Eaten", systemImage: "checkmark.circle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .textCase(nil)
                .help("Mark the planned foods of this meal as eaten")
            }
            Spacer()
            if eatenEnergy > 0 {
                Text(Fmt.energy(eatenEnergy))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .textCase(nil)
            }
            Menu {
                Button("Log Food…", systemImage: "magnifyingglass") { app.sheet = .addFood(day: day, meal: slot.id) }
                Button("Quick Calories…", systemImage: "bolt") { app.sheet = .quickCalories(day: day, meal: slot.id) }
                #if os(iOS)
                Button("Scan Barcode…", systemImage: "barcode.viewfinder") { app.sheet = .scanBarcode(day: day, meal: slot.id) }
                #endif
                if !savedMeals.isEmpty {
                    Menu("Log a Saved Meal", systemImage: "takeoutbag.and.cup.and.straw") {
                        ForEach(savedMeals) { recipe in
                            Button("\(recipe.symbol) \(recipe.displayName)") { app.logRecipe(recipe, day: day, meal: slot.id) }
                        }
                    }
                    MealAdjustLogMenu(meals: savedMeals, day: day, meal: slot.id) // "Adjust & Log" (MealAdjust+Menus.swift)
                }
                Button("Copy from Yesterday", systemImage: "arrow.uturn.down") { copyFromYesterday() }
                if !entries.isEmpty {
                    Divider()
                    MealAdjustGroupMenu(entries: entries) // "Edit Meal…" on foods logged together (MealAdjust+Menus.swift)
                    Button("Save as Meal…", systemImage: "square.and.arrow.down.on.square") { app.sheet = .saveAsMeal(entries) }
                    Button("Copy to Today", systemImage: "doc.on.doc") { app.copy(entries.filter(\.isEaten), to: app.today) }
                        .disabled(day == app.today || !entries.contains(where: \.isEaten))
                    Button("Delete All", systemImage: "trash", role: .destructive) { app.trash(entries) }
                }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Brand.accent)
            } primaryAction: {
                app.sheet = .addFood(day: day, meal: slot.id)
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Add to \(slot.name)")
        }
    }

    /// Entries dropped here (from this day or another window's day) move to this meal and day, at
    /// their time of day, with Undo – the same move as "Move to Day…". ⌥ on the Mac copies them.
    private func moveDropped(_ drags: [NinaEntryDrag]) {
        app.todayDrop(drags, on: day, meal: slot.id)
    }

    /// Yesterday's eaten foods of this meal again (planned ones were never confirmed); planned
    /// when this day is still ahead.
    private func copyFromYesterday() {
        let yesterday = app.store.entries(on: day.adding(days: -1)).filter { $0.meal == slot.id && $0.isEaten }
        guard !yesterday.isEmpty else {
            app.toasts.show("Nothing eaten for \(slot.name.lowercased()) yesterday", symbol: "info.circle")
            return
        }
        app.copy(yesterday, to: day, status: day > app.today ? .planned : .eaten)
    }
}

/// One diary entry: category, name, amount, energy and macros at a glance. Planned ones are
/// dimmed with a circle to confirm.
struct EntryRow: View {
    let entry: LogEntry
    var onConfirm: (() -> Void)?

    var body: some View {
        let values = entry.values
        HStack(spacing: 12) {
            if entry.isPlanned, let onConfirm {
                Button(action: onConfirm) {
                    Image(systemName: "circle")
                        .font(.title3)
                        .foregroundStyle(Brand.accent)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Mark as eaten")
            }
            CategoryBadge(category: entry.foodCategory, emoji: entry.foodEmoji, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(entry.displayName)
                        .lineLimit(1)
                    if !entry.note.isEmpty {
                        Image(systemName: "text.bubble")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 4) {
                    if let amount = entry.amountDescription {
                        Text(amount)
                    }
                    if entry.isPlanned {
                        Text("· planned \(Fmt.time(entry.time))")
                    } else if entry.entryStatus == .skipped {
                        Text("· skipped")
                    }
                    if let tag = entry.tagList.first {
                        Text("· #\(tag)")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.energy(values.energy, showUnit: false))
                    .font(.body.monospacedDigit())
                Text("P \(Fmt.number(values.protein)) · C \(Fmt.number(values.carbs)) · F \(Fmt.number(values.fat))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(entry.isEaten ? 1 : 0.55)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .accessibilityActions {
            if entry.isPlanned, let onConfirm {
                Button("Mark as Eaten", action: onConfirm)
            }
        }
    }

    /// "Banana, 1 medium (118 g), 105 kilocalories, protein 1 gram, carbs 27 grams, fat 0 grams,
    /// planned 12:30" – units spelled out instead of "P 1 · C 27".
    private var spokenText: String {
        let values = entry.values
        var parts: [String] = [entry.displayName]
        if let amount = entry.amountDescription { parts.append(amount) }
        parts.append("\(Fmt.energy(values.energy, showUnit: false)) kilocalories")
        parts.append("protein \(EntryRow.grams(values.protein)), carbs \(EntryRow.grams(values.carbs)), fat \(EntryRow.grams(values.fat))")
        if entry.isPlanned {
            parts.append("planned \(Fmt.time(entry.time))")
        } else if entry.entryStatus == .skipped {
            parts.append("skipped")
        }
        if let tag = entry.tagList.first { parts.append("tag \(tag)") }
        if !entry.note.isEmpty { parts.append("note: \(entry.note)") }
        return parts.joined(separator: ", ")
    }

    private static func grams(_ value: Double) -> String {
        let text = Fmt.number(value)
        return value.rounded() == 1 ? "\(text) gram" : "\(text) grams"
    }
}

/// Glasses filling up to the goal; tap to add one, hold for other amounts.
struct WaterCard: View {
    let day: DayKey
    let logs: [WaterLog]
    let goal: Double
    let glass: Double

    @Environment(AppModel.self) private var app

    private var total: Double { logs.map(\.amount).reduce(0, +) }
    private var glassCount: Int { max(4, min(14, Int((goal / max(glass, 50)).rounded(.up)))) }
    private var filled: Int { Int((total / max(glass, 50)).rounded(.down)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Water", systemImage: "drop.fill")
                    .font(.headline)
                    .foregroundStyle(NutrientStyle.water)
                InfoButton(TodayInfo.water.title, TodayInfo.water.text)
                Spacer()
                Text("\(Fmt.volume(total)) of \(Fmt.volume(goal))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText(value: total))
            }
            HStack(spacing: 6) {
                ForEach(0..<glassCount, id: \.self) { index in
                    Image(systemName: index < filled ? "waterbottle.fill" : "waterbottle")
                        .font(.title3)
                        .foregroundStyle(index < filled ? NutrientStyle.water : Color.secondary.opacity(0.4))
                        .frame(maxWidth: .infinity)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: 10) {
                Button {
                    app.removeLastWater(on: day)
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 36, height: 30)
                }
                .buttonStyle(.bordered)
                .disabled(logs.isEmpty)
                .accessibilityLabel("Remove the last water")
                Menu {
                    ForEach([100.0, 150, 200, 300, 330, 500, 750, 1000], id: \.self) { amount in
                        Button(Fmt.milliliters(amount)) { app.addWater(amount, day: day) }
                    }
                    Button("Other Amount…") { app.sheet = .water(day) }
                } label: {
                    Label("+\(Fmt.milliliters(glass))", systemImage: "drop.fill")
                        .frame(maxWidth: .infinity)
                } primaryAction: {
                    app.addWater(glass, day: day)
                }
                .menuStyle(.button)
                .buttonStyle(.borderedProminent)
                .tint(NutrientStyle.water)
            }
        }
        .padding(16)
        .background(Color.cardBackground, in: .rect(cornerRadius: 22, style: .continuous))
    }
}

/// "Other amount" of water.
struct WaterAmountView: View {
    let day: DayKey
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isPrefilled = false
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Amount", text: $text)
                            .focused($isFocused)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                        Text("ml").foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Counts towards today's water goal. Coffee, tea and other drinks with calories are better logged as food.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add Water")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if let amount = NumberText.parse(text), amount > 0 { app.addWater(amount, day: day) }
                        dismiss()
                    }
                    .disabled((NumberText.parse(text) ?? 0) <= 0)
                }
            }
            .onAppear {
                guard !isPrefilled else { return }
                isPrefilled = true
                text = NumberText.plain(app.settings.waterGlass, decimals: 0)
                isFocused = true
            }
        }
        .presentationDetents([.medium])
        .sheetFrame(minWidth: 380, minHeight: 240)
    }
}
