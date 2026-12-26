import SwiftUI
import BinisoftKit
import NinaCore

// A meal as a card of its own (round 7, calmer in round 9): the header is the first row inside the
// meal's section – an emoji tile, the meal's name (a menu with everything for the meal), "3 items"
// with the protein pill "P 12/35 g" (only on a meal with food, `MealCardContent.showsProtein`),
// the kcal, "✓ Eaten" while planned food is there and a quiet ⊕. An empty meal is that one row:
// "Nothing logged" on a past day, "Nothing planned" on a day ahead; only the next meal on today
// offers the usual foods as one-tap chips under it. An empty past day is one card: a copy row
// (`DayCopyRow`), then every meal's header without "Nothing logged" (`EmptyDaySection`, DayParts).
// VoiceOver reads the header as a heading: "Dinner, 640 kcal, 3 items".
// Build 85: a card with something under its header folds – the chevron at its end, or a tap on the
// header itself (`MealCardFold`, MealGroupRow.swift); "3 items" counts rows, so a logged saved meal
// is one item (`MealRows.counts`).

/// Folding a meal card on this device (`MealSection`, `TodayFolds`).
struct MealCardFold {
    let isCollapsed: Bool
    let toggle: () -> Void
}

/// The first row of a meal's section.
struct MealCardHeader: View {
    let slot: MealSlot
    let day: DayKey
    let entries: [LogEntry]
    /// The meal's protein against the plan's minimum; nil = no pill (no minimum, the meal doesn't
    /// count, or nothing is logged there – `MealCardContent.showsProtein`).
    var protein: ProteinMeals.Meal? = nil
    var savedMeals: [Recipe] = []
    /// The meal shows one-tap suggestions: its menus offer "Hide Suggestions for Today".
    var hasSuggestions = false
    var hideSuggestions: () -> Void = {}
    /// "Nothing logged" / "Nothing planned" under the name of an empty meal; off in an empty past
    /// day's one card (`EmptyDaySection`), which says it once.
    var showsEmptyText = true
    /// The card's rows counted (a logged saved meal is one item, `MealRows.counts`); nil counts
    /// the entries.
    var counts: MealRows.Counts? = nil
    /// The card folds (something is under the header); nil: it doesn't.
    var fold: MealCardFold? = nil

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    private var eaten: [LogEntry] { entries.filter(\.isEaten) }
    private var planned: [LogEntry] { entries.filter(\.isPlanned) }
    private var eatenEnergy: Double { eaten.map(\.energy).reduce(0, +) }
    /// "2 items": rows with eaten food (`counts`), else eaten entries.
    private var eatenCount: Int { counts?.eaten ?? eaten.count }
    /// "1 planned".
    private var plannedCount: Int { counts?.planned ?? planned.count }

    /// The chevron's room in the row (its tap area is the row's height).
    private static let foldWidth: CGFloat = 24

    /// One row (round 9: the protein meter under it is gone – the pill says it).
    var body: some View {
        HStack(alignment: .center, spacing: NinaSpace.m) {
            emojiTile
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                titleMenu
                subtitle
                if typeSize.isAccessibilitySize, eatenEnergy > 0 {
                    energyText
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize, eatenEnergy > 0 {
                energyText
            }
            if !planned.isEmpty {
                eatenButton
            }
            // The fold chevron right after ⊕ (no gap of the row's own: the header stays one line
            // on an iPhone with the kcal and "✓ Eaten" there too).
            // At the accessibility sizes the glyphs grow: a small gap keeps ⊕ and the chevron apart.
            HStack(spacing: typeSize.isAccessibilitySize ? NinaSpace.xs : 0) {
                addMenu
                if let fold {
                    foldButton(fold)
                }
            }
        }
        .padding(.vertical, NinaSpace.xxs)
        .textCase(nil)
        // Build 85: a tap on the header itself (not on its name, pill, ✓ or ⊕) folds the card too.
        .contentShape(.rect)
        .onTapGesture {
            fold?.toggle()
        }
        .accessibilityElement(children: .contain)
    }

    /// Folds the card to its header, or opens it: down while folded, up while open (as the coach
    /// card's chevron). VoiceOver: "Breakfast, Expanded, button".
    private func foldButton(_ fold: MealCardFold) -> some View {
        Button(action: fold.toggle) {
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(fold.isCollapsed ? 0 : 180))
                .frame(minWidth: MealCardHeader.foldWidth, minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .fixedSize()
        .padding(.trailing, -NinaSpace.xs)
        .accessibilityLabel(slot.name)
        .accessibilityValue(fold.isCollapsed ? "Collapsed" : "Expanded")
        .accessibilityHint(fold.isCollapsed ? "Expands the meal" : "Collapses the meal")
        .help(fold.isCollapsed ? "Expand \(slot.name)" : "Collapse \(slot.name)")
    }

    // MARK: Parts

    private var emojiTile: some View {
        Text(slot.emoji)
            .font(.title3)
            .frame(width: 36, height: 36)
            .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.badge(36), style: .continuous))
            // The row's line starts with the name (it followed the emoji glyph, a few points into
            // the tile).
            .alignmentGuide(.listRowSeparatorLeading) { (dimensions: ViewDimensions) -> CGFloat in
                dimensions[HorizontalAlignment.trailing] + NinaSpace.m
            }
            .accessibilityHidden(true)
    }

    /// The meal's name with a small chevron: the same menu as ⊕ (touch and hold on ⊕ is hard to
    /// find).
    private var titleMenu: some View {
        Menu {
            MealMenuItems(slot: slot, day: day, entries: entries, savedMeals: savedMeals,
                          hasSuggestions: hasSuggestions, hideSuggestions: hideSuggestions)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                Text(slot.name)
                    .font(NinaFont.cardTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                Image(systemName: "chevron.down")
                    .font(NinaFont.micro)
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 28, alignment: .leading)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        // Plain: the name stays primary and the chevron secondary (a borderless button painted
        // both in the tint).
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
        .accessibilityLabel(spokenTitle)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Shows what you can do with this meal")
        .accessibilityActions {
            if let fold {
                Button(fold.isCollapsed ? "Expand" : "Collapse", action: fold.toggle)
            }
        }
    }

    /// "3 items · P 34 g", "2 planned", "Nothing logged"; with a protein minimum the pill instead of
    /// "P 34 g" – a little tighter where that keeps it on the line (a met "P 53/25 g ✓" beside "3
    /// items", so the cards keep one header height), under the text when even that doesn't fit
    /// (never "3 plan…").
    @ViewBuilder
    private var subtitle: some View {
        let text = subtitleParts.joined(separator: " · ")
        if !text.isEmpty || showsPill {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NinaSpace.s) {
                    subtitleItems(text)
                }
                HStack(spacing: NinaSpace.xs) {
                    subtitleItems(text)
                }
                .environment(\.proteinPillCompact, true)
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    subtitleItems(text)
                }
            }
        }
    }

    @ViewBuilder
    private func subtitleItems(_ text: String) -> some View {
        if !text.isEmpty {
            Text(text)
                .font(NinaFont.note)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
        }
        // Outside the title's menu, so a tap on it never opens the menu: a button of its own that
        // explains the number.
        if showsPill, let protein {
            TodayCoachProteinPill(meal: protein, slotName: slot.name, isSnack: slot.id == MealSlot.snack.id)
        }
    }

    /// The pill shows for a meal that counts and has a minimum (the day passes it only with food).
    private var showsPill: Bool {
        guard let protein else { return false }
        return protein.minimum > 0
    }

    private var subtitleParts: [String] {
        var parts: [String] = []
        if eatenCount > 0 { parts.append(eatenCount == 1 ? "1 item" : "\(eatenCount) items") }
        if plannedCount > 0 { parts.append("\(plannedCount) planned") }
        let grams = eaten.map { $0.values.protein }.reduce(0, +)
        if !showsPill, grams >= 0.5 { parts.append("P \(Fmt.number(grams.rounded())) g") }
        if let emptyText { parts.append(emptyText) }
        return parts
    }

    /// "Nothing logged" (a past day) or "Nothing planned" (a day ahead) while the meal is empty and
    /// Nina isn't logging into it; none on today (the next meal's chips invite instead).
    private var emptyText: String? {
        guard showsEmptyText, entries.isEmpty, !isNinaWorking else { return nil }
        return MealCardContent.emptySubtitle(day: day, today: app.today)
    }

    /// Nina is logging into this meal (or about to): her row says so, the empty words would contradict it.
    private var isNinaWorking: Bool {
        QuickLog.current(app).jobs(day: day, meal: slot.id).contains { (job: QuickLogJob) -> Bool in
            switch job.state {
            case .waiting, .working: return true
            default: return false
            }
        }
    }

    private var energyText: some View {
        Text(Fmt.energy(eatenEnergy))
            .font(NinaFont.metricS)
            .contentTransition(.numericText(value: eatenEnergy))
            .lineLimit(1)
            .accessibilityHidden(true)
    }

    /// "Dinner, 640 kcal, 3 items" (the heading VoiceOver lands on).
    private var spokenTitle: String {
        var parts = [slot.name]
        if eatenEnergy > 0 { parts.append(Fmt.energy(eatenEnergy)) }
        if eatenCount > 0 { parts.append(eatenCount == 1 ? "1 item" : "\(eatenCount) items") }
        if plannedCount > 0 { parts.append("\(plannedCount) planned") }
        if entries.isEmpty {
            let empty = MealCardContent.emptySubtitle(day: day, today: app.today) ?? "Nothing logged yet"
            parts.append(empty.lowercased())
        }
        if fold?.isCollapsed == true { parts.append("collapsed") }
        return parts.joined(separator: ", ")
    }

    /// "✓ Eaten": the planned foods of this meal, eaten. Accent text on its tint (`accentInk`).
    private var eatenButton: some View {
        Button {
            app.confirm(planned)
        } label: {
            // Symbol and word side by side, never squeezed to the symbol alone.
            HStack(spacing: NinaSpace.xs) {
                Image(systemName: "checkmark")
                Text("Eaten")
            }
            .font(NinaFont.label)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(NinaColor.accentInk)
            .padding(.horizontal, NinaSpace.m)
            .padding(.vertical, NinaSpace.xs + 2)
            .background(NinaColor.accent.opacity(0.14), in: .capsule)
            .frame(minHeight: NinaSpace.hitTarget)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help("Mark the planned foods of this meal as eaten")
        .accessibilityLabel("Mark \(slot.name) as eaten")
    }

    /// ⊕: a tap opens the log sheet on this meal; touch and hold (the arrow on the Mac) for the
    /// meal's menu. Quiet: a plain glyph in the card, not a prominent button.
    private var addMenu: some View {
        Menu {
            MealMenuItems(slot: slot, day: day, entries: entries, savedMeals: savedMeals,
                          hasSuggestions: hasSuggestions, hideSuggestions: hideSuggestions)
        } label: {
            Image(systemName: "plus.circle")
                .font(.title3.weight(.regular))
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
        .padding(.trailing, -NinaSpace.s)
        .accessibilityLabel("Add to \(slot.name)")
        .accessibilityHint("Opens Log Food. More actions are in the actions rotor.")
        .accessibilityAction(named: "Quick Calories") { app.sheet = .quickCalories(day: day, meal: slot.id) }
        .accessibilityAction(named: "Photo of a Meal") { app.openPhotoLog(day: day, meal: slot.id) }
        #if os(iOS)
        .accessibilityAction(named: "Scan Barcode") { app.sheet = .scanBarcode(day: day, meal: slot.id) }
        #endif
        .accessibilityAction(named: MealMenuItems.copyTitle(for: day, today: app.today)) {
            app.copyMeal(slot, fromDayBefore: day)
        }
    }
}

/// Everything for one meal: the ⊕ menu and the meal title's menu.
struct MealMenuItems: View {
    let slot: MealSlot
    let day: DayKey
    let entries: [LogEntry]
    var savedMeals: [Recipe] = []
    var hasSuggestions = false
    var hideSuggestions: () -> Void = {}

    @Environment(AppModel.self) private var app

    var body: some View {
        Button(day > app.today ? "Plan Food…" : "Log Food…", systemImage: "magnifyingglass") {
            app.sheet = .addFood(day: day, meal: slot.id)
        }
        Button("Quick Calories…", systemImage: "bolt") { app.sheet = .quickCalories(day: day, meal: slot.id) }
        // Round 10: the food camera (a meal, a barcode or a label; the Mac: choose or drop a photo).
        Button("Photo of a Meal…", systemImage: "camera") { app.openPhotoLog(day: day, meal: slot.id) }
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
        Button(MealMenuItems.copyTitle(for: day, today: app.today), systemImage: "arrow.uturn.down") {
            app.copyMeal(slot, fromDayBefore: day)
        }
        if hasSuggestions {
            Button("Hide Suggestions for Today", systemImage: "eye.slash") { hideSuggestions() }
        }
        if !entries.isEmpty {
            Divider()
            MealAdjustGroupMenu(entries: entries) // "Edit Meal…" on foods logged together (MealAdjust+Menus.swift)
            Button("Save as Meal…", systemImage: "square.and.arrow.down.on.square") { app.sheet = .saveAsMeal(entries) }
            Button("Copy to Today", systemImage: "doc.on.doc") { app.copy(entries.filter(\.isEaten), to: app.today) }
                .disabled(day == app.today || !entries.contains(where: \.isEaten))
            Button("Delete All", systemImage: "trash", role: .destructive) { app.trash(entries) }
        }
    }

    /// "Copy from Yesterday" on today, "Copy from Today" on tomorrow, else "Copy from Monday" (the
    /// day before by name – never "the Day Before" while Yesterday is on screen).
    static func copyTitle(for day: DayKey, today: DayKey) -> String {
        let before = day.adding(days: -1)
        if before == today.adding(days: -1) { return "Copy from Yesterday" }
        if before == today { return "Copy from Today" }
        return "Copy from \(weekdayName(before))"
    }

    /// "Monday".
    static func weekdayName(_ day: DayKey) -> String {
        day.date().formatted(.dateTime.weekday(.wide))
    }
}

// MARK: - An empty meal

/// The row under the next meal on today while it is empty (round 9: the only empty-meal row –
/// `MealCardContent.emptyStyle` is `.chips`): the usual foods and saved meals as one-tap chips in
/// one row that scrolls sideways, with the ⓘ at its end. Every other empty meal is its header alone.
struct MealEmptyRow: View {
    let slot: MealSlot
    let day: DayKey
    var suggestions: [TodayMealSuggestion] = []
    var hideSuggestions: () -> Void = {}

    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: NinaSpace.s) {
                ForEach(suggestions) { (suggestion: TodayMealSuggestion) in
                    MealSuggestionChip(suggestion: suggestion, day: day, meal: slot.id, hide: hideSuggestions)
                }
                InfoButton(TodayInfo.suggestions.title, TodayInfo.suggestions.text)
            }
            // Close to its header, with air below: the chips belong to the meal and clear the
            // card's rounded corner (the press scale still has room at the top).
            .padding(.top, NinaSpace.xxs)
            .padding(.bottom, NinaSpace.l)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, NinaSpace.l, for: .scrollContent)
        .dropDestination(for: NinaEntryDrag.self) { drags, _ in
            // False when nothing changes (already in this meal on this day): the drag springs back.
            app.todayDrop(drags, on: day, meal: slot.id)
        }
    }
}

/// An empty past day (round 9): the first row of its one card (`EmptyDaySection`) instead of a
/// copy button in each meal – "Copy Monday · 1,840 kcal", the day before's eaten food copied into
/// the same meals (`AppModel.copy`, with Undo), with "Nothing logged on Tuesday" beside it where
/// both fit on one line whole (never "Copy Monday ·" over "2,392 kcal"); else "Copy Monday" beside
/// it (VoiceOver still reads the kcal); at the largest text sizes the words over the button,
/// wrapped. Without eaten food the day before (`MealCardContent.copyDayOffer` nil) the row only
/// says the day is empty.
struct DayCopyRow: View {
    let day: DayKey
    /// The day before's eaten kcal; nil: nothing to copy.
    let energy: Double?

    @Environment(AppModel.self) private var app

    init(day: DayKey, energy: Double?) {
        self.day = day
        self.energy = energy
    }

    private var dayBefore: DayKey { day.adding(days: -1) }

    var body: some View {
        Group {
            if let energy {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: NinaSpace.s) {
                        nothingLogged(oneLine: true)
                        Spacer(minLength: NinaSpace.s)
                        copyButton(energy, short: false, oneLine: true)
                    }
                    // The kcal left out on screen, never the words (the day stays "Nothing logged").
                    HStack(spacing: NinaSpace.s) {
                        nothingLogged(oneLine: true)
                        Spacer(minLength: NinaSpace.s)
                        copyButton(energy, short: true, oneLine: true)
                    }
                    // Stacked (round 10): air above the words – the one-line rows get it from the
                    // button's 44 pt, these sat almost on the card's top edge.
                    VStack(alignment: .leading, spacing: 0) {
                        nothingLogged(oneLine: false)
                        copyButton(energy, short: false, oneLine: false)
                    }
                    .padding(.top, NinaSpace.m)
                }
            } else {
                nothingLogged(oneLine: false)
                    .padding(.vertical, NinaSpace.m)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// `oneLine`: whole on one line or not at all (a `ViewThatFits` candidate), else wrapped.
    private func nothingLogged(oneLine: Bool) -> some View {
        Text("Nothing logged on \(MealMenuItems.weekdayName(day))")
            .font(NinaFont.rowDetail)
            .foregroundStyle(.secondary)
            .lineLimit(oneLine ? 1 : nil)
            .fixedSize(horizontal: oneLine, vertical: !oneLine)
    }

    /// "Copy Monday · 1,840 kcal"; `short`: "Copy Monday". The same symbol as the meal menu's
    /// "Copy from Monday".
    private func copyButton(_ energy: Double, short: Bool, oneLine: Bool) -> some View {
        let name = MealMenuItems.weekdayName(dayBefore)
        // The dot stays with the day (a no-break space): wrapped, no line starts with "·".
        let title = short ? "Copy \(name)" : "Copy \(name)\u{00A0}· \(Fmt.energy(energy))"
        return Button {
            app.copy(app.store.entries(on: dayBefore).filter(\.isEaten), to: day)
        } label: {
            // Symbol and words of its own, not a `Label`: fixed at its ideal width, a Label in
            // this row drew only its symbol (iOS 26), and the row read "Nothing logged on Tuesday ↶".
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                Image(systemName: "arrow.uturn.down")
                Text(title)
                    .multilineTextAlignment(.leading)
            }
            .lineLimit(oneLine ? 1 : nil)
            .fixedSize(horizontal: oneLine, vertical: !oneLine)
            .frame(minHeight: NinaSpace.hitTarget)
            .contentShape(.rect)
        }
        .font(NinaFont.rowDetail.weight(.medium))
        .buttonStyle(.borderless)
        .tint(NinaColor.accentInk)
        .accessibilityLabel("Copy \(name), \(Fmt.energy(energy))")
        .accessibilityHint("Copies what you ate on \(name) to this day")
    }
}

/// One usual food or saved meal as a chip: "🥣 Overnight Oats · 420" with ⊕. A tap logs it at the
/// usual amount (⊕ turns ✓, Undo in the message); touch and hold for Adjust & Log, another amount
/// and Not Today.
struct MealSuggestionChip: View {
    let suggestion: TodayMealSuggestion
    let day: DayKey
    let meal: String
    let hide: () -> Void

    @Environment(AppModel.self) private var app
    @State private var confirmed = false
    @State private var taps = 0

    var body: some View {
        Button {
            app.logSuggestion(suggestion, day: day, meal: meal)
            confirmed = true
            taps += 1
        } label: {
            HStack(spacing: NinaSpace.s) {
                Text(suggestion.emoji)
                    .accessibilityHidden(true)
                Text(suggestion.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(Fmt.energy(suggestion.energy, showUnit: false))
                    .font(NinaFont.metricXS)
                    .foregroundStyle(.secondary)
                RowAddSymbol(confirmed: confirmed, size: 22)
            }
            .padding(.leading, 14)
            .padding(.trailing, NinaSpace.xs + 2)
            .frame(minHeight: NinaSpace.hitTarget)
            .background(Color.secondary.opacity(0.12), in: .capsule)
            .contentShape(.capsule)
        }
        .ninaPressable(.compact, plainOnMac: true)
        .sensoryFeedback(NinaHaptic.success, trigger: taps)
        .contextMenu {
            Button("Log \(suggestion.title)", systemImage: "plus.circle") {
                app.logSuggestion(suggestion, day: day, meal: meal)
            }
            Button(suggestion.isSavedMeal ? "Adjust & Log…" : "Choose Amount…", systemImage: "slider.horizontal.3") {
                app.adjustSuggestion(suggestion, day: day, meal: meal)
            }
            Divider()
            Button("Not Today", systemImage: "eye.slash") { hide() }
        }
        .accessibilityLabel("Log \(suggestion.title), \(suggestion.detail)")
        .accessibilityHint(suggestion.isSavedMeal ? "Touch and hold for Adjust & Log" : "Touch and hold for another amount")
        .accessibilityAction(named: suggestion.isSavedMeal ? "Adjust & Log" : "Choose Amount") {
            app.adjustSuggestion(suggestion, day: day, meal: meal)
        }
        .task(id: taps) {
            guard taps > 0 else { return }
            try? await Task.sleep(for: RowAddSymbol.confirmation)
            guard !Task.isCancelled else { return }
            confirmed = false
        }
    }
}

extension AppModel {
    /// The day before's eaten foods of this meal again (planned ones were never confirmed);
    /// planned when the day is still ahead. With Undo.
    func copyMeal(_ slot: MealSlot, fromDayBefore day: DayKey) {
        let before = store.entries(on: day.adding(days: -1)).filter { $0.meal == slot.id && $0.isEaten }
        guard !before.isEmpty else {
            let previous = day.adding(days: -1)
            let when = previous == today.adding(days: -1) ? "yesterday"
                : previous == today ? "today" : "on \(MealMenuItems.weekdayName(previous))"
            toasts.show("Nothing eaten for \(slot.name.lowercased()) \(when)", symbol: "info.circle")
            return
        }
        copy(before, to: day, status: day > today ? .planned : .eaten)
    }
}
