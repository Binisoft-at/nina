import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

// The parts of Today's diary: the week strip, a meal (header, entries, one-tap suggestions while
// it is empty), one entry, and "Other amount" of water. The hero is in TodayHero.swift, the water
// meter in WaterMeter.swift, the day tools in TodayDayTools.swift.

/// Seven days with a small ring each (§5.15): weekday letter, the ring in the brand gradient with
/// the date (the selected day a filled disc, today's date in the accent) and, with plan day types,
/// the type's emoji under it. Tap a day, swipe or use the arrows for other weeks; touch and hold a
/// day for its type; drop entries on a day to move them there.
struct WeekStrip: View {
    let selected: DayKey

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var entries: [LogEntry]
    private let days: [DayKey]
    /// The day the selection disc is drawn on: the day before when it is in this week, then it
    /// slides to `selected` as the strip appears (the strip is rebuilt with each day).
    @State private var discDay: DayKey
    @Namespace private var disc

    /// `slide`: the last day change (`AppModel.weekStripSlide`).
    init(selected: DayKey, slide: WeekStripSlide? = nil) {
        self.selected = selected
        let start = selected.startOfWeek()
        let end = start.adding(days: 6)
        let days = DayKey.range(start, through: end)
        self.days = days
        let first = start.rawValue, last = end.rawValue
        _entries = Query(filter: #Predicate<LogEntry> { $0.day >= first && $0.day <= last && $0.deletedAt == nil })
        if let slide, slide.to == selected, slide.from != selected, days.contains(slide.from) {
            _discDay = State(initialValue: slide.from)
        } else {
            _discDay = State(initialValue: selected)
        }
    }

    /// Slides the disc to the selected day – only for the day change that just happened; a strip
    /// built again later (scrolled away and back) puts it there without moving.
    private func moveDisc() {
        guard discDay != selected else { return }
        let fresh = app.weekStripSlide?.to == selected
        app.weekStripSlide = nil
        if fresh {
            NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
                discDay = selected
            }
        } else {
            discDay = selected
        }
    }

    /// With plan day types each day gets a line for its type's emoji and a touch-and-hold menu.
    private var showsTypes: Bool { app.settings.todayCoachHasDayTypes }

    var body: some View {
        let energyByDay = Dictionary(grouping: entries.filter(\.isEaten), by: \.day).mapValues { $0.map(\.energy).reduce(0, +) }
        HStack(spacing: 0) {
            Button {
                move(weeks: -1)
            } label: {
                WeekStripChevron(symbol: "chevron.left")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Previous week")
            ForEach(days) { day in
                WeekStripDay(day: day, selected: selected, eaten: energyByDay[day.rawValue] ?? 0,
                             target: app.settings.targets(for: day).energy, showsTypes: showsTypes,
                             hasDisc: day == discDay, disc: disc)
            }
            Button {
                move(weeks: 1)
            } label: {
                WeekStripChevron(symbol: "chevron.right")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Next week")
        }
        // Fixed-size rings: larger text would no longer fit them.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .simultaneousGesture(weekSwipe)
        .onAppear { moveDisc() }
        .onChange(of: selected) { moveDisc() }
    }

    private func move(weeks: Int) {
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
            app.selectedDay = selected.adding(days: 7 * weeks)
        }
    }

    /// A clearly sideways swipe changes the week; a scroll that drifts sideways doesn't.
    private var weekSwipe: some Gesture {
        DragGesture(minimumDistance: 25)
            .onEnded { value in
                let horizontal = value.translation.width
                guard abs(horizontal) > 60, abs(horizontal) > abs(value.translation.height) * 1.5 else { return }
                move(weeks: horizontal < 0 ? 1 : -1)
            }
    }
}

/// A week strip arrow: a small glyph on a 44 pt high target that also takes the strip's spacing on
/// both sides, so it is easy to hit next to the days.
private struct WeekStripChevron: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(NinaColor.accent)
            .frame(width: 32, height: NinaSpace.hitTarget)
            .contentShape(Rectangle().inset(by: -4))
    }
}

/// One day of the week strip: weekday letter, ring with the date and, with plan day types, the
/// type's emoji (none for the default type). A 44 × 64 target. Touch and hold to set the day's
/// type ahead. Diary entries dropped on it move to that day (⌥ on the Mac copies them), with Undo.
private struct WeekStripDay: View {
    let day: DayKey
    let selected: DayKey
    /// Eaten energy (kcal) and the day's target.
    let eaten: Double
    let target: Double
    let showsTypes: Bool
    /// The selection disc is on this day (it slides between days, `WeekStrip.discDay`).
    let hasDisc: Bool
    let disc: Namespace.ID

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Dragged entries are over this day.
    @State private var isDropTarget = false

    private var fraction: Double { target > 0 ? eaten / target : 0 }
    private var isSelected: Bool { day == selected }
    private var isToday: Bool { day == app.today }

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
            NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
                app.selectedDay = day
            }
        } label: {
            VStack(spacing: NinaSpace.xs) {
                Text(Fmt.weekdayLetter(day))
                    .font(NinaFont.micro)
                    .foregroundStyle(isToday ? NinaColor.accent : Color.secondary)
                ring
                if showsTypes {
                    Text(emoji ?? " ")
                        .font(.system(size: 11))
                        .frame(height: 13)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(.rect)
        }
        .ninaPressable(.compact, plainOnMac: true)
        #if os(macOS)
        .pointerStyle(.link)
        #endif
        .accessibilityLabel(labelText)
        .accessibilityValue(valueText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .background { dropHighlight }
        .dropDestination(for: NinaEntryDrag.self, action: { drags, _ in
            app.todayDrop(drags, on: day)
        }, isTargeted: { targeted in
            isDropTarget = targeted
        })
    }

    /// A soft tile behind the day while dragged entries are over it.
    private var dropHighlight: some View {
        RoundedRectangle(cornerRadius: NinaRadius.callout, style: .continuous)
            .fill(NinaColor.accent.opacity(isDropTarget ? 0.18 : 0))
    }

    /// 36 pt: the ring (3.5 pt, the brand gradient) round the date; selected = a filled disc with a
    /// white number, today = the number in the accent. The disc slides from day to day; the numbers
    /// change colour along with it.
    private var ring: some View {
        ZStack {
            ProgressRing(progress: fraction, lineWidth: 3.5, gapColor: NinaColor.screen)
            if hasDisc {
                Circle()
                    .fill(NinaColor.actionFill)
                    .frame(width: 26, height: 26)
                    .matchedGeometryEffect(id: "selection", in: disc)
            }
            Text("\(day.day)")
                .font(.footnote.weight(hasDisc || isToday ? .bold : .medium).monospacedDigit())
                .foregroundStyle(numberColor)
                .contentTransition(.interpolate)
        }
        .frame(width: 36, height: 36)
    }

    private var numberColor: Color {
        if hasDisc { return Color.white }
        return isToday ? NinaColor.accent : Color.primary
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

/// One meal (§5.3): a header with the meal's emoji, name, kcal and protein, "✓ Eaten" for planned
/// food and the ⊕ (a tap logs food, touch and hold for more), then its entries. Empty on today, it
/// offers the usual saved meal and foods as one-tap rows (`MealSuggestionRow`) above "Add …".
/// Entries dropped here move to this meal and day.
struct MealSection: View {
    let slot: MealSlot
    let day: DayKey
    let entries: [LogEntry]
    /// The meal's protein against the plan's minimum; nil = no pill (no minimum, or the meal
    /// doesn't count).
    var protein: ProteinMeals.Meal? = nil
    /// The saved meals for the + menu (queried once by the day, `DayView`).
    var savedMeals: [Recipe] = []
    /// The one-tap suggestions while the meal is empty (today only, `MealSuggestions`).
    var suggestions: [TodayMealSuggestion] = []
    /// "Not Today" on the suggestions.
    var hideSuggestions: () -> Void = {}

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
                                .tint(NinaColor.actionFill)
                        } else {
                            Button("Again", systemImage: "arrow.clockwise") { app.logAgain([entry]) }
                                .tint(NinaColor.actionFill)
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
                ForEach(suggestions) { (suggestion: TodayMealSuggestion) in
                    MealSuggestionRow(suggestion: suggestion, day: day, meal: slot.id, hide: hideSuggestions)
                }
                addRow
            }
        } header: {
            header
        }
    }

    /// "Add breakfast…": opens the log sheet on this meal; a drop target while the meal is empty.
    private var addRow: some View {
        HStack(spacing: NinaSpace.xs) {
            Button {
                app.sheet = .addFood(day: day, meal: slot.id)
            } label: {
                Label("Add \(slot.name.lowercased())…", systemImage: "plus.circle")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: NinaSpace.hitTarget, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            if !suggestions.isEmpty {
                InfoButton(TodayInfo.suggestions.title, TodayInfo.suggestions.text)
            }
        }
        .dropDestination(for: NinaEntryDrag.self) { drags, _ in
            // False when nothing changes (already in this meal on this day): the drag springs back.
            let handled = app.todayDrop(drags, on: day, meal: slot.id)
            return handled
        }
    }

    /// Emoji · name · kcal · protein pill · ✓ Eaten · ⊕ – the kcal and the pill go under the
    /// name when the line gets tight (large text).
    private var header: some View {
        HStack(alignment: .center, spacing: NinaSpace.s) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: NinaSpace.s) {
                    titleGroup
                    details
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    titleGroup
                    HStack(spacing: NinaSpace.s) {
                        details
                    }
                }
            }
            Spacer(minLength: NinaSpace.xs)
            if !planned.isEmpty {
                eatenButton
            }
            addMenu
        }
        .textCase(nil)
    }

    private var titleGroup: some View {
        HStack(alignment: .center, spacing: NinaSpace.s) {
            Text(slot.emoji)
                .font(.title3)
                .accessibilityHidden(true)
            Text(slot.name)
                .font(NinaFont.cardTitle)
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder
    private var details: some View {
        if eatenEnergy > 0 {
            Text(Fmt.energy(eatenEnergy))
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
                .contentTransition(.numericText(value: eatenEnergy))
                .lineLimit(1)
        }
        if let protein {
            TodayCoachProteinPill(meal: protein)
        }
    }

    /// "✓ Eaten": the planned foods of this meal, eaten.
    private var eatenButton: some View {
        Button {
            app.confirm(planned)
        } label: {
            Label("Eaten", systemImage: "checkmark.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(NinaColor.accent)
                .frame(minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help("Mark the planned foods of this meal as eaten")
        .accessibilityLabel("Mark \(slot.name) as eaten")
    }

    /// ⊕: a tap opens the log sheet on this meal; touch and hold (the arrow on the Mac) for quick
    /// calories, a barcode, a saved meal, Adjust & Log, yesterday's meal and the meal's own actions.
    private var addMenu: some View {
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
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(NinaColor.accent)
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(.rect)
        } primaryAction: {
            app.sheet = .addFood(day: day, meal: slot.id)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Add to \(slot.name)")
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

/// One diary entry (§5.3): badge, name over amount · time · tag, and the kcal over "P · C · F"
/// with the letters in the nutrients' colours. A planned entry leads with a dashed circle that
/// marks it eaten (the text stays readable, no dimming); a skipped one shows a dash and secondary
/// text. At the accessibility sizes the numbers move under the name.
struct EntryRow: View {
    let entry: LogEntry
    var onConfirm: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var typeSize
    /// The dashed circle was tapped: it shows ✓ for a moment, then the entry is marked eaten.
    @State private var ticked = false

    private var isSkipped: Bool { entry.entryStatus == .skipped }

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            if entry.isPlanned, let onConfirm {
                confirmButton(onConfirm)
            } else if isSkipped {
                Image(systemName: "minus.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            CategoryBadge(category: entry.foodCategory, emoji: entry.foodEmoji, size: 40)
                .opacity(isSkipped ? 0.5 : 1)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    titles
                    numbers(alignment: .leading)
                }
                Spacer(minLength: 0)
            } else {
                titles
                Spacer(minLength: NinaSpace.s)
                numbers(alignment: .trailing)
            }
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
        // Marked eaten (or undone): the circle starts dashed again next time.
        .onChange(of: entry.isPlanned) { ticked = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .accessibilityActions {
            if entry.isPlanned, let onConfirm {
                Button("Mark as Eaten", action: onConfirm)
            }
        }
    }

    /// The dashed circle of a planned entry: 28 pt in a 44 pt target. A tap turns it into ✓ first
    /// (the confirmation where the finger is), then marks the entry eaten a moment later.
    private func confirmButton(_ confirm: @escaping () -> Void) -> some View {
        Button {
            guard !ticked else { return }
            ticked = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                confirm()
            }
        } label: {
            Image(systemName: ticked ? "checkmark.circle.fill" : "circle.dashed")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(NinaColor.accent)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, -NinaSpace.s)
        .accessibilityLabel("Mark as eaten")
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            HStack(spacing: NinaSpace.xs) {
                Text(entry.displayName)
                    .font(NinaFont.row)
                    .foregroundStyle(isSkipped ? Color.secondary : Color.primary)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                if !entry.note.isEmpty {
                    Image(systemName: "text.bubble")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let detail = detailText {
                Text(detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            }
        }
    }

    /// "150 g · planned 18:30 · #tag"
    private var detailText: String? {
        var parts: [String] = []
        if let amount = entry.amountDescription { parts.append(amount) }
        if entry.isPlanned {
            parts.append("planned \(Fmt.time(entry.time))")
        } else if isSkipped {
            parts.append("skipped")
        }
        if let tag = entry.tagList.first { parts.append("#\(tag)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func numbers(alignment: HorizontalAlignment) -> some View {
        let values = entry.values
        let muted = entry.isPlanned || isSkipped
        return VStack(alignment: alignment, spacing: NinaSpace.xxs) {
            Text(Fmt.energy(values.energy, showUnit: false))
                .font(NinaFont.metricS)
                .foregroundStyle(muted ? Color.secondary : Color.primary)
            macroLine(values)
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }

    /// "P 34 · C 0 · F 19" with P, C and F in the nutrients' inks.
    private func macroLine(_ values: NutrientValues) -> Text {
        let protein = Text("P").foregroundStyle(NutrientStyle.ink(.protein))
        let carbs = Text("C").foregroundStyle(NutrientStyle.ink(.carbs))
        let fat = Text("F").foregroundStyle(NutrientStyle.ink(.fat))
        let p = Fmt.number(values.protein), c = Fmt.number(values.carbs), f = Fmt.number(values.fat)
        return Text("\(protein) \(p) · \(carbs) \(c) · \(fat) \(f)")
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
        } else if isSkipped {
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

/// A day change in Today, from one day to another: the week strip slides its selection disc
/// along it (`AppModel.weekStripSlide`).
struct WeekStripSlide: Equatable {
    let from: DayKey
    let to: DayKey
}
