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
        // Fetched once per data change and week (`AppModel.weekEnergies`), not per day shown.
        let energyByDay = app.weekEnergies(weekStart: days.first ?? selected)
        HStack(spacing: 0) {
            Button {
                move(weeks: -1)
            } label: {
                WeekStripChevron(symbol: "chevron.left")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Previous week")
            ForEach(days) { day in
                WeekStripDay(day: day, selected: selected, eaten: energyByDay[day] ?? 0,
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

/// A week day's touch-and-hold menu: the day-type chip, made when the menu opens.
private struct WeekStripDayTypeMenu: View {
    let day: DayKey

    @Environment(AppModel.self) private var app

    var body: some View {
        if let chip = app.settings.todayCoachChip(for: day, today: app.today) {
            TodayCoachDayTypeMenu(chip: chip, day: day)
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
            // A 44 pt target: seven days don't leave room for 44 pt wide arrows at 320 pt.
            .contentShape(Rectangle().inset(by: -6))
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

    /// The day-type menu is worked out only when it opens (`WeekStripDayTypeMenu`), not for each
    /// of the seven days on every draw.
    var body: some View {
        if showsTypes {
            dayButton
                .contextMenu {
                    WeekStripDayTypeMenu(day: day)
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
                // The disc and ring don't grow: past xLarge a bold "22" filled the 26 pt disc and
                // ran into the ring (the strip itself stops at xxxLarge).
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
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

/// One meal as a card (§5.3, round 7; round 9 calmer): the header row (`MealCardHeader`: emoji,
/// the name with the meal's menu, items and the protein pill, kcal, "✓ Eaten" for planned food and
/// a quiet ⊕), then its entries, then Nina's rows while she logs into it (`QuickLogRows`). Empty,
/// it is the header alone ("Nothing logged" on a past day, "Nothing planned" ahead) – only the
/// next meal on today offers the usual saved meal and foods as one-tap chips (`MealEmptyRow`).
/// Entries dropped here move to this meal and day.
///
/// Build 85: a saved meal logged in one go is one row (`MealGroupRow`; its foods open under it),
/// and the card folds to its header (the chevron, or a tap on the header – per meal on this
/// device, `TodayFolds`); Nina's rows stay under a folded header, and her "Show" opens it. The rows
/// are worked out once per draw of the card (`MealRows.rows`), not per row.
struct MealSection: View {
    let slot: MealSlot
    let day: DayKey
    let entries: [LogEntry]
    /// The meal's protein against the plan's minimum; nil = no pill (no minimum, the meal doesn't
    /// count, or nothing logged there yet).
    var protein: ProteinMeals.Meal? = nil
    /// The saved meals for the + menu and the names of logged ones (queried once by the day,
    /// `DayView`).
    var savedMeals: [Recipe] = []
    /// The one-tap suggestions while the meal is empty (today's next meal only, `MealSuggestions`).
    var suggestions: [TodayMealSuggestion] = []
    /// This is the next meal on today (`MealSlot.suggested(atMinutes:in:logged:)`).
    var isNextMeal = false
    /// "Not Today" on the suggestions.
    var hideSuggestions: () -> Void = {}

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let folds = TodayFolds.current(app)
        let items = TodayMealRows.items(entries)
        let rows = MealRows.rows(items)
        let chips = showsChips
        let canFold = MealCollapse.canCollapse(hasEntries: !entries.isEmpty, showsChips: chips)
        let isCollapsed = canFold && folds.isCollapsed(slot.id)
        Section {
            MealCardHeader(slot: slot, day: day, entries: entries, protein: protein, savedMeals: savedMeals,
                           hasSuggestions: entries.isEmpty && !suggestions.isEmpty, hideSuggestions: hideSuggestions,
                           counts: MealRows.counts(rows, items: items),
                           fold: canFold ? MealCardFold(isCollapsed: isCollapsed, toggle: { toggleMeal(folds) }) : nil)
                .selectionDisabled()
                .listRowSeparator(.hidden)
                .dropDestination(for: NinaEntryDrag.self) { drags, _ in
                    app.todayDrop(drags, on: day, meal: slot.id)
                }
                // On a fold or an unfold (the device's choice, not a meal emptied meanwhile).
                .sensoryFeedback(NinaHaptic.selection, trigger: folds.isCollapsed(slot.id))
                // Nina's "Show" for this meal (`AppModel.todayScrollTarget`): a folded card opens.
                .onChange(of: app.todayScrollTarget, initial: true) { _, target in
                    guard target == slot.id, folds.isCollapsed(slot.id) else { return }
                    folds.setCollapsed(slot.id, false)
                }
                .ninaRowSurface()
                // The meal's scroll target (`DayView.mealID`: today-morning, Nina's "Show").
                .id(DayView.mealID(slot.id))
            if !isCollapsed {
                // Each row takes its card itself, not the Section: an entry row may bring its own
                // background (`.diaryHighlight(_:)`, which then replaces its `.ninaRowSurface()`).
                ForEach(rows) { (row: MealRows.Row) in
                    mealRow(row, folds: folds)
                }
                .dropDestination(for: NinaEntryDrag.self) { drags, _ in
                    moveDropped(drags)
                }
            }
            // Nina logging into this meal, her report, or what went wrong (QuickLogRow.swift) –
            // under a folded header too: what she is doing never hides.
            QuickLogRows(day: day, meal: slot.id)
            if chips, !isCollapsed {
                // Edge to edge of the card: the chips' row has its own margins.
                MealEmptyRow(slot: slot, day: day, suggestions: suggestions, hideSuggestions: hideSuggestions)
                    .selectionDisabled()
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .ninaRowSurface()
            }
        }
    }

    /// One row of the card: an entry, or a logged saved meal with its foods under it while open.
    @ViewBuilder
    private func mealRow(_ row: MealRows.Row, folds: TodayFolds) -> some View {
        switch row {
        case .entry(let index, _):
            if entries.indices.contains(index) {
                entryRow(entries[index], inGroup: false)
            }
        case .group(let group):
            let model = TodayMealGroup(group: group, entries: entries, savedMeals: savedMeals)
            let isOpen = folds.isOpen(group.key)
            groupRow(model, isOpen: isOpen, folds: folds)
            if isOpen {
                ForEach(model.parts) { (part: LogEntry) in
                    entryRow(part, inGroup: true)
                }
            }
        }
    }

    /// An entry: tap to edit (the list's primary action), the dashed circle to eat a planned one,
    /// swipe for Eaten / Again, Edit and Delete, drag to another meal or day. A food of an opened
    /// saved meal moves in under its row.
    private func entryRow(_ entry: LogEntry, inGroup: Bool) -> some View {
        EntryRow(entry: entry) { app.confirm([entry]) }
            .padding(.leading, inGroup ? MealGroupRow.indent : 0)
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
            .ninaRowSurface()
    }

    /// A logged saved meal: tap for Edit Meal (the list's primary action, `DayView`), the chevron
    /// for its foods, swipe for Eaten (what is still planned) / Again, Edit and Delete – each for all
    /// its foods at once, with one toast and one Undo; drag it as a whole.
    private func groupRow(_ model: TodayMealGroup, isOpen: Bool, folds: TodayFolds) -> some View {
        MealGroupRow(group: model, isOpen: isOpen,
                     toggle: { toggleGroup(model.group.key, folds: folds) },
                     confirm: { app.confirm(model.planned, name: model.title) })
            .tag(model.group.rowID)
            .draggable(model.drag)
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if !model.planned.isEmpty {
                    Button("Eaten", systemImage: "checkmark") { app.confirm(model.planned, name: model.title) }
                        .tint(NinaColor.actionFill)
                } else {
                    Button("Again", systemImage: "arrow.clockwise") { app.logSavedMealAgain(model.parts, name: model.title) }
                        .tint(NinaColor.actionFill)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button("Delete", systemImage: "trash", role: .destructive) { app.trashSavedMeal(model.parts, name: model.title) }
                Button("Edit", systemImage: "slider.horizontal.3") { app.editMeal(model.parts) }
                    .tint(.gray)
            }
            .ninaRowSurface()
    }

    private func toggleMeal(_ folds: TodayFolds) {
        let id = slot.id
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
            folds.setCollapsed(id, !folds.isCollapsed(id))
        }
    }

    private func toggleGroup(_ key: String, folds: TodayFolds) {
        let today = app.today
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
            folds.setOpen(key, !folds.isOpen(key), today: today)
        }
    }

    /// Only today's next meal, while it is empty and has suggestions (not at the accessibility
    /// sizes, where the header's menu and ⊕ are the way in).
    private var showsChips: Bool {
        guard entries.isEmpty else { return false }
        return MealCardContent.emptyStyle(day: day, today: app.today, isNextMeal: isNextMeal,
                                          hasSuggestions: !suggestions.isEmpty,
                                          isAccessibilitySize: typeSize.isAccessibilitySize) == .chips
    }

    /// Entries dropped here (from this day or another window's day) move to this meal and day, at
    /// their time of day, with Undo – the same move as "Move to Day…". ⌥ on the Mac copies them.
    private func moveDropped(_ drags: [NinaEntryDrag]) {
        app.todayDrop(drags, on: day, meal: slot.id)
    }
}

/// A past day with nothing logged (round 9, after the run-66 screenshots): ONE card instead of a
/// card per meal, so the four meals fit on one screen with the hero – first the row to copy the
/// day before (`DayCopyRow`; "Nothing logged on Tuesday" without food the day before), then each
/// meal's header, the same as on a meal card (the meal's menu, ⊕, the drop target, the scroll id),
/// without "Nothing logged" under each name: the card says it once. Nina's rows still show under a
/// meal she is logging into (`QuickLogRows`).
struct EmptyDaySection: View {
    let day: DayKey
    let slots: [MealSlot]
    /// The day before's eaten kcal for the copy row; nil: nothing to copy.
    let copyEnergy: Double?
    /// The saved meals for the + menus (queried once by the day, `DayView`).
    var savedMeals: [Recipe] = []

    @Environment(AppModel.self) private var app

    /// Less air than a meal card's own header row on iPhone and iPad: each meal is about 52 pt.
    /// The Mac keeps the List's own insets, as `MealSection` does (the icons don't move sideways
    /// from one day to the next).
    private static let rowInsets = EdgeInsets(top: NinaSpace.xxs, leading: NinaSpace.l,
                                               bottom: NinaSpace.xxs, trailing: NinaSpace.l)

    var body: some View {
        Section {
            DayCopyRow(day: day, energy: copyEnergy)
                .selectionDisabled()
                #if os(iOS)
                .listRowInsets(Self.rowInsets)
                #endif
                // No line under it (as on iPhone): on the Mac it started under "Copy", mid-row.
                .listRowSeparator(.hidden, edges: .bottom)
                .ninaRowSurface()
            ForEach(slots) { (slot: MealSlot) in
                MealCardHeader(slot: slot, day: day, entries: [], savedMeals: savedMeals, showsEmptyText: false)
                    .selectionDisabled()
                    .dropDestination(for: NinaEntryDrag.self) { drags, _ in
                        app.todayDrop(drags, on: day, meal: slot.id)
                    }
                    #if os(iOS)
                    .listRowInsets(Self.rowInsets)
                    #endif
                    .ninaRowSurface()
                    // The meal's scroll target (`DayView.mealID`: Nina's "Show").
                    .id(DayView.mealID(slot.id))
                // Nina logging into this meal, or what went wrong (QuickLogRow.swift).
                QuickLogRows(day: day, meal: slot.id)
            }
        }
    }
}

/// One diary entry (§5.3): badge, name over amount · time · tag, and the kcal over "P · C · F"
/// in one quiet colour (round 9). A food Nina made from words carries "✦ Estimate" until it is
/// edited (`FoodSource.ai`). A planned entry leads with a dashed circle that marks it eaten (the
/// text stays readable, no dimming); its kcal sit next to the name and the amount · "planned
/// 18:30" and the macros get the row's full width under it. A skipped one shows a dash and
/// secondary text. At the accessibility sizes the numbers move under the name.
struct EntryRow: View {
    let entry: LogEntry
    var onConfirm: (() -> Void)?

    @Environment(AppModel.self) private var app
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
                // The row's line starts with the name, not a few points into the badge (where its
                // emoji glyph begins).
                .alignmentGuide(.listRowSeparatorLeading) { (dimensions: ViewDimensions) -> CGFloat in
                    dimensions[HorizontalAlignment.trailing] + NinaSpace.m
                }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    titles
                    numbers(alignment: .leading)
                }
                Spacer(minLength: 0)
            } else if entry.isPlanned {
                plannedColumn
            } else {
                // The name and amount get the room first (the numbers keep their own width), not
                // half of it next to the spacer: "Salmon, baked", not "Salmon, ba…".
                titles
                    .layoutPriority(1)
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
            nameLine
            detailLine
        }
    }

    private var nameLine: some View {
        HStack(spacing: NinaSpace.xs) {
            Text(entry.displayName)
                .font(NinaFont.row)
                .foregroundStyle(isSkipped ? Color.secondary : Color.primary)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
            if !entry.note.isEmpty {
                Image(systemName: "text.bubble")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Two lines for a planned entry: "1 fillet (154 g) ·" / "planned 18:30" rather than cut. A
    /// food Nina estimated leads with "✦ Estimate": beside the whole amount where both fit, else
    /// over it (run 67: "✦ Estimate 1 piece (…" next to the numbers) – the amount is never cut.
    @ViewBuilder
    private var detailLine: some View {
        let estimate = isEstimate
        if estimate, let detail = detailText {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                    estimateTag
                    detailLabel(detail)
                        .lineLimit(1)
                        .fixedSize()
                }
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    estimateTag
                    detailLabel(detail)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                }
            }
        } else if estimate {
            estimateTag
        } else if let detail = detailText {
            detailLabel(detail)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : (entry.isPlanned ? 2 : 1))
        }
    }

    /// The same tag as in Ask Nina's preview; the row's spoken text says it.
    private var estimateTag: some View {
        AIEstimateTag()
            .accessibilityHidden(true)
    }

    private func detailLabel(_ detail: String) -> some View {
        Text(detail)
            .font(NinaFont.rowDetail)
            .foregroundStyle(.secondary)
    }

    /// The food was made by Nina from the person's words and not edited since (`FoodSource.ai`).
    private var isEstimate: Bool {
        app.library.record(entry.ref)?.source == .ai
    }

    /// A planned entry below the accessibility sizes: the name with its kcal, then the amount and
    /// "planned 18:30" across the row and the macros under them. Next to the fixed kcal and macro
    /// column (and after the dashed circle) the detail was cut to "1 fillet (154 g…", losing the time.
    private var plannedColumn: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                nameLine
                    .layoutPriority(1)
                Spacer(minLength: NinaSpace.s)
                energyText
                    .lineLimit(1)
                    .fixedSize()
            }
            detailLine
            macroLine(entry.values)
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "150 g · planned 18:30 · #tag" (the time joined to "planned", so a wrap keeps them together)
    private var detailText: String? {
        var parts: [String] = []
        if let amount = entry.amountDescription { parts.append(amount) }
        if entry.isPlanned {
            parts.append("planned\u{00A0}\(Fmt.time(entry.time))")
        } else if isSkipped {
            parts.append("skipped")
        }
        if let tag = entry.tagList.first { parts.append("#\(tag)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func numbers(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: NinaSpace.xxs) {
            energyText
            macroLine(entry.values)
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }

    /// The kcal, secondary while planned or skipped.
    private var energyText: some View {
        Text(Fmt.energy(entry.values.energy, showUnit: false))
            .font(NinaFont.metricS)
            .foregroundStyle(entry.isPlanned || isSkipped ? Color.secondary : Color.primary)
    }

    /// "P 34 · C 0 · F 19" in one quiet colour (the caller's secondary; round 9 dropped the inks).
    private func macroLine(_ values: NutrientValues) -> Text {
        let p = Fmt.number(values.protein), c = Fmt.number(values.carbs), f = Fmt.number(values.fat)
        return Text("P \(p) · C \(c) · F \(f)")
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
        if isEstimate { parts.append("estimated values") }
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
                .ninaRowSurface()
            }
            .formStyle(.grouped)
            .ninaListSurface()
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
                    .ninaConfirmTint()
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
