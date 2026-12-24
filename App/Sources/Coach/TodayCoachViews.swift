import SwiftUI
import BinisoftKit
import NinaCore

// MARK: - Day type

/// The day-type choices of a day, for the chip's menu and the week strip's touch-and-hold menu:
/// every type with the day's kcal if picked (and the flexible count), and "Back to Schedule" when
/// the day was set by hand. Picking writes a day-type mark with an Undo toast.
struct TodayCoachDayTypeMenu: View {
    let chip: CoachBoard.Chip
    let day: DayKey

    @Environment(AppModel.self) private var app

    var body: some View {
        ForEach(chip.options) { option in
            Button {
                pick(option)
            } label: {
                optionLabel(option)
            }
        }
        if chip.isManual {
            Divider()
            Button("Back to Schedule", systemImage: "calendar.badge.clock") {
                _ = app.setDayType(nil, on: day)
            }
        }
    }

    @ViewBuilder
    private func optionLabel(_ option: CoachBoard.ChipOption) -> some View {
        let title = [option.emoji, option.name].filter { !$0.isEmpty }.joined(separator: " ")
        let detail = optionDetail(option)
        #if os(iOS)
        if option.isSelected {
            Label {
                Text(title)
                Text(detail)
            } icon: {
                Image(systemName: "checkmark")
            }
        } else {
            Text(title)
            Text(detail)
        }
        #else
        if option.isSelected {
            Label("\(title) · \(detail)", systemImage: "checkmark")
        } else {
            Text("\(title) · \(detail)")
        }
        #endif
    }

    /// "2,600 kcal · 1 of 2 this week"
    private func optionDetail(_ option: CoachBoard.ChipOption) -> String {
        let parts: [String?] = [Fmt.energy(option.energy), option.quotaText]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    private func pick(_ option: CoachBoard.ChipOption) {
        guard !option.isSelected else { return }
        _ = app.setDayType(option.id, on: day)
    }
}

/// The day type at the top of the hero: "🏋️ Gym day" or "🎾 Tennis · 1 of 2 this week" (§5.4
/// `DayTypeChip`). Filled when picked by hand, outlined when it comes from the schedule; a tap
/// opens the day-type menu.
struct TodayCoachChip: View {
    let chip: CoachBoard.Chip
    let day: DayKey

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At the accessibility text sizes the chip may wrap instead of pushing the card wider than
    /// the screen.
    private var wraps: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        Menu {
            TodayCoachDayTypeMenu(chip: chip, day: day)
        } label: {
            face
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: !wraps, vertical: true)
        .sensoryFeedback(NinaHaptic.selection, trigger: chip.id)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Choose the day type")
    }

    /// A flexible type shows its name and count ("Tennis · 1 of 2 this week"), others the title.
    private var face: DayTypeChip {
        let state: DayTypeChipState = chip.isManual ? .manual : .schedule
        if chip.quotaText != nil, let quota = chip.options.first(where: { $0.isSelected })?.quotaText {
            return DayTypeChip(emoji: chip.emoji, title: chip.name, quota: quota, state: state)
        }
        return DayTypeChip(emoji: chip.emoji, title: chip.title, state: state)
    }

    private var accessibilityText: String {
        let source = chip.isManual ? "picked by hand" : "from your schedule"
        return "Day type: \(chip.quotaText ?? chip.title), \(source)"
    }
}

// MARK: - Checks

/// Today's checks at the foot of the hero, under a hairline: the weigh-in, due measurements and
/// the plan's daily checks as pills that wrap onto the next line. A tap acts (a sheet, or a tick
/// with Undo); touch and hold a check for Done / Not Today / Open Again / Edit in My Plan. A done
/// check keeps its name ("✓ 💊 Creatine"). Right after a weigh-in its pill reads "✓ 74.2 · avg
/// 74.6" for 2 seconds, then the row moves on. Once every check is ticked off the row collapses
/// into "All done today ✓" (it bounces once, right after the last tick). An ⓘ follows the last pill.
/// The band and the full card both wrap them (round 9 dropped the band's sideways row, whose last
/// pill was cut at the card's edge).
struct TodayCoachChecks: View {
    let day: DayKey
    let input: TodayCoachStripInput

    @State private var shown: [CoachBoard.StripItem]
    /// The weigh-in pill's text while it shows the saved weight.
    @State private var flash: String? = nil
    /// The pills to show once the flash is over.
    @State private var pending: [CoachBoard.StripItem]? = nil
    /// The last tick just finished the day's checks: "All done today" celebrates once.
    @State private var justFinished = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(day: DayKey, input: TodayCoachStripInput) {
        self.day = day
        self.input = input
        _shown = State(initialValue: input.items)
    }

    /// Nothing to show: no height at all (the hero adds no gap for it).
    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            if !shown.isEmpty || input.allDone {
                Divider()
                    .padding(.top, NinaSpace.l)
            }
            if !shown.isEmpty {
                pills
                    .transition(AnyTransition.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            } else if input.allDone {
                HStack(spacing: NinaSpace.xs) {
                    AllDonePill(celebrates: justFinished)
                    InfoButton(TodayInfo.checks.title, TodayInfo.checks.text)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: input) { old, new in
            update(from: old, to: new)
        }
    }

    private var pills: some View {
        NinaFlow(spacing: NinaSpace.s, lineSpacing: 0) {
            ForEach(shown) { (item: CoachBoard.StripItem) in
                TodayCoachPill(item: item, day: day, flash: item.kind == .weighIn ? flash : nil)
                    .transition(AnyTransition.scale(scale: 0.85).combined(with: .opacity))
            }
            InfoButton(TodayInfo.checks.title, TodayInfo.checks.text)
                .frame(height: NinaSpace.hitTarget)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary)
    }

    /// "Checks, 2 of 3 done".
    private var summary: String {
        let done = shown.filter { $0.state == .done }.count
        return "Checks, \(done) of \(shown.count) done"
    }

    private func update(from old: TodayCoachStripInput, to new: TodayCoachStripInput) {
        let hadOpen = shown.contains { $0.state == .open }
        if new.allDone, hadOpen, old.isLoaded, CelebrationMemory.shouldShow(.allChecksDone, on: day) {
            CelebrationMemory.markShown(.allChecksDone, on: day)
            justFinished = true
        }
        if flash != nil {
            pending = new.items
            return
        }
        guard old.isLoaded else {
            shown = new.items
            return
        }
        let hadOpenWeighIn = shown.contains { $0.kind == .weighIn && $0.state == .open }
        let weighInGone = !new.items.contains { $0.kind == .weighIn }
        if hadOpenWeighIn, weighInGone, old.weighIn == nil, let weighIn = new.weighIn {
            showSaved(weighIn.text, then: new.items)
        } else {
            NinaMotion.animate(NinaMotion.settle, reduceMotion: reduceMotion) {
                shown = new.items
            }
        }
    }

    /// The weigh-in pill reads "✓ 74.2 · avg 74.6" for 2 seconds, then the row catches up.
    private func showSaved(_ text: String, then next: [CoachBoard.StripItem]) {
        pending = next
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
            flash = text
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            NinaMotion.animate(NinaMotion.settle, reduceMotion: reduceMotion) {
                shown = pending ?? shown
                pending = nil
                flash = nil
            }
        }
    }
}

/// One check of the hero's checks row (`CheckPill`): body items (weigh-in, tape) in the body tint,
/// daily checks in the accent; done = filled with ✓ and the name; skipped = "–" and the name.
/// Round 10: also the collapsed coach card's next check (`TodayCoachCompactCard`).
struct TodayCoachPill: View {
    let item: CoachBoard.StripItem
    let day: DayKey
    let flash: String?

    @Environment(AppModel.self) private var app

    /// The check's id (daily checks only).
    private var checkID: String? {
        if case .check(let id) = item.action { return id }
        return nil
    }

    var body: some View {
        if checkID != nil {
            button
                .contextMenu { checkMenu }
        } else {
            button
        }
    }

    private var button: some View {
        Button {
            // While it shows the saved weight the pill only reports (no dimmed "disabled" look).
            guard flash == nil else { return }
            app.perform(item.action, on: day)
        } label: {
            CheckPill(title: item.title, emoji: item.emoji, symbol: item.symbol, detail: item.detail, state: pillState,
                      tone: item.kind == .check ? .onTrack : .body)
                // A 44 pt tall target; the row's lines sit closer instead.
                .padding(.vertical, NinaSpace.xs)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // The toast that follows a tick plays the success haptic.
        .sensoryFeedback(NinaHaptic.selection, trigger: item.state)
        .accessibilityLabel(labelText)
        .accessibilityHint(hintText)
    }

    private var pillState: CheckPillState {
        if let flash { return .flash(flash) }
        switch item.state {
        case .open: return .open
        case .done: return .done
        case .skipped: return .skipped
        }
    }

    @ViewBuilder
    private var checkMenu: some View {
        if let id = checkID {
            if item.state != .done {
                Button("Done", systemImage: "checkmark.circle") { _ = app.setCheck(id, on: day, state: .done) }
            }
            if item.state != .skipped {
                Button("Not Today", systemImage: "minus.circle") { _ = app.setCheck(id, on: day, state: .skipped) }
            }
            if item.state != .open {
                Button("Open Again", systemImage: "circle") { _ = app.setCheck(id, on: day, state: nil) }
            }
            Divider()
            Button("Edit in My Plan…", systemImage: "pencil") { app.perform(.editPlan, on: day) }
        }
    }

    private var labelText: String {
        if let flash { return "Weight saved: \(flash)" }
        switch item.state {
        case .done: return "\(item.title), done"
        case .skipped: return "\(item.title), not today"
        case .open:
            guard let detail = item.detail else { return item.title }
            return "\(item.title), \(detail)"
        }
    }

    private var hintText: String {
        switch item.kind {
        case .weighIn: return "Opens the weigh-in"
        case .body: return "Opens the measurements"
        case .check: return item.state == .done ? "Marks it open again" : "Marks it done"
        }
    }
}

// MARK: - Coach card

/// The one coach card above the meals (phase start or end, review, weekly check-in, baseline,
/// welcome back): title with one ⓘ, one sentence, the calories before and after a phase start, its
/// buttons, more choices, "Pause Coaching" and "Later" (hides it on this device until tomorrow; the
/// review, the baseline measurement and "Still on a break?" for a week: `CoachBoard.isDismissed`).
struct TodayCoachCard: View {
    let card: CoachBoard.Card
    let day: DayKey
    /// A phase card's calories a day now and after Start (empty for other cards).
    let targets: [CoachBoard.TargetChange]
    /// Round 10: inside the opened coach card (`TodayCoachCompactCard`) – the same parts without a
    /// card of its own (never a card on a card).
    let inline: Bool

    @Environment(AppModel.self) private var app
    /// The reason picked in "Pause Coaching"; the dialog then asks for how long.
    @State private var pauseReason: CoachPlan.PauseReason? = nil

    init(card: CoachBoard.Card, day: DayKey, targets: [CoachBoard.TargetChange] = [], inline: Bool = false) {
        self.card = card
        self.day = day
        self.targets = targets
        self.inline = inline
    }

    var body: some View {
        framed
            .accessibilityElement(children: .contain)
            .confirmationDialog("Pause coaching?", isPresented: pauseBinding, titleVisibility: .visible,
                                presenting: pauseReason) { (reason: CoachPlan.PauseReason) in
                pauseActions(reason)
            } message: { (reason: CoachPlan.PauseReason) in
                Text(TodayCoachCard.pauseMessage(reason))
            }
    }

    @ViewBuilder
    private var framed: some View {
        if inline {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    Image(systemName: symbol)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(tint)
                        .accessibilityHidden(true)
                    Text(card.title)
                        .font(NinaFont.cardTitle)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    InfoButton(note.title, note.text)
                }
                details
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            NinaCard(card.title, symbol: symbol, tint: tint, info: NinaInfo(note.title, note.text)) {
                details
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            Text(card.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !targets.isEmpty {
                TodayCoachTargetList(rows: targets)
            }
            buttons
                .padding(.top, NinaSpace.xxs)
        }
    }

    /// The card kind's ⓘ.
    private var note: TodayInfo.Note {
        TodayInfo.card(card.kind)
    }

    /// The dialog's text for the picked reason (from the presented value, so it stays put while
    /// the dialog closes).
    private static func pauseMessage(_ reason: CoachPlan.PauseReason) -> String {
        let details = "no check pills, check-ins or coach reminders, and paused days stay out of your pace, check-ins and adherence. Meal reminders keep going."
        switch reason {
        case .holiday: return "For your holiday: " + details
        case .sick: return "While you're ill: " + details
        case .other: return "While paused: " + details
        }
    }

    /// The buttons in one row, or stacked when they don't fit (large text).
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.s + 2) {
                choiceButtons
                Spacer(minLength: 0)
                trailingButtons
            }
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                choiceButtons
                HStack(spacing: NinaSpace.s + 2) {
                    Spacer(minLength: 0)
                    trailingButtons
                }
            }
        }
    }

    /// The card's own action is filled (content, so not glass); the second one bordered.
    @ViewBuilder
    private var choiceButtons: some View {
        Button(card.primary.title) { act(card.primary) }
            .buttonStyle(.borderedProminent)
            .tint(NinaColor.actionFill)
            .lineLimit(1)
        if let secondary = card.secondary {
            Button(secondary.title) { act(secondary) }
                .ninaCardAction()
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var trailingButtons: some View {
        if showsLaterButton {
            Button("Later") { app.dismissCard(card.key) }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .accessibilityHint("Hides this card for now")
        }
        // "Still on a break?" comes while paused: nothing more to offer than Resume and Later.
        if card.kind != .pauseCheck {
            moreMenu
        }
    }

    /// A plain "Later" next to the ⋯ menu while the card has room for it (one button, no more
    /// choices); otherwise "Later" sits in the menu.
    private var showsLaterButton: Bool {
        !closesItself && card.secondary == nil && card.more.isEmpty
    }

    /// The ⋯ menu: the card's other choices, "Pause Coaching" and "Later".
    private var moreMenu: some View {
        Menu {
            moreItems
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .foregroundStyle(NinaColor.accent)
                .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More")
    }

    @ViewBuilder
    private var moreItems: some View {
        ForEach(Array(card.more.enumerated()), id: \.offset) { _, choice in
            Button(choice.title) { act(choice) }
        }
        if !card.more.isEmpty {
            Divider()
        }
        Menu {
            ForEach(CoachPlan.PauseReason.allCases) { (reason: CoachPlan.PauseReason) in
                Button(PlanEditorData.reasonTitle(reason)) { pauseReason = reason }
            }
        } label: {
            Label("Pause Coaching", systemImage: "pause.circle")
        }
        if !closesItself && !showsLaterButton {
            Divider()
            Button("Later", systemImage: "clock") { app.dismissCard(card.key) }
        }
    }

    // MARK: Pause

    private var pauseBinding: Binding<Bool> {
        Binding<Bool>(
            get: { pauseReason != nil },
            set: { (isShown: Bool) in
                if !isShown { pauseReason = nil }
            }
        )
    }

    @ViewBuilder
    private func pauseActions(_ reason: CoachPlan.PauseReason) -> some View {
        Button("For a Week") { pause(reason, forAWeek: true) }
        Button("Until I Resume") { pause(reason, forAWeek: false) }
        Button("Cancel", role: .cancel) { pauseReason = nil }
    }

    /// From today for 7 days (until 6 days from now), or until resumed in My Plan; the toast's
    /// Undo puts the plan back.
    private func pause(_ reason: CoachPlan.PauseReason, forAWeek: Bool) {
        let until: DayKey? = forAWeek ? app.today.adding(days: 6) : nil
        pauseReason = nil
        PlanEditorData.pause(until: until, reason: reason, app: app)
    }

    /// The card has its own "Got it" (closing it is one of its buttons).
    private var closesItself: Bool {
        card.primary.action == .dismiss || card.secondary?.action == .dismiss
    }

    private var symbol: String {
        switch card.kind {
        case .phaseStart: "flag.fill"
        case .phaseEnd: "flag.checkered"
        case .review: "magnifyingglass"
        case .checkIn: "checklist"
        case .baseline: "ruler"
        case .welcomeBack: "hand.wave.fill"
        case .pauseCheck: "pause.circle"
        }
    }

    /// Phases and measuring are the body domain (indigo); the check-in and the rest the accent.
    private var tint: Color {
        switch card.kind {
        case .phaseStart, .phaseEnd, .review, .baseline: NinaColor.body
        case .checkIn, .welcomeBack, .pauseCheck: NinaColor.accent
        }
    }

    private func act(_ choice: CoachBoard.Card.Choice) {
        // "Resume coaching" on "Still on a break?" resumes right here (its action opens My Plan
        // wherever else it is offered).
        if card.kind == .pauseCheck, choice == card.primary {
            PlanEditorData.resume(app: app)
            return
        }
        app.perform(choice.action, on: day, card: card)
    }
}

/// The phase card's calories a day before and after Start: "🏋️ Gym   2,450 → 2,150 kcal".
private struct TodayCoachTargetList: View {
    let rows: [CoachBoard.TargetChange]

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text("Calories a day")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            ForEach(rows) { (row: CoachBoard.TargetChange) in
                rowView(row)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaInner(padding: NinaSpace.m)
    }

    private func rowView(_ row: CoachBoard.TargetChange) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                Text(row.title)
                    .lineLimit(1)
                Spacer(minLength: NinaSpace.s)
                Text(row.todayCoachText)
                    .font(NinaFont.metricXS)
                    .lineLimit(1)
            }
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(row.title)
                Text(row.todayCoachText)
                    .font(NinaFont.metricXS)
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.todayCoachAccessibility)
    }
}

// MARK: - Phase status

/// Today's running phase in the hero's header: a status pill "Lean gain · wk 3/16 · In range"
/// (the status words go when it gets tight; the symbol keeps the state). A tap opens Progress →
/// Body. While coaching is paused it says so ("Paused · until 12 Feb") and Resume sits next to it.
struct TodayCoachPhaseStatus: View {
    let line: TodayCoachPhaseLine
    /// "· In range" after the phase; false = just the phase and its week.
    var showsStatus = true

    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            Button {
                app.showProgress(.body)
            } label: {
                pill
                    .contentShape(Rectangle().inset(by: -8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(line.accessibilityText)
            .accessibilityHint("Opens your body progress")
            if line.isPaused {
                Button("Resume") { PlanEditorData.resume(app: app) }
                    .ninaCardAction()
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .accessibilityHint("Starts coaching again from today")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// With the status only while the whole pill fits on one line: at large text "Lean gain · wk 4/15 ·
    /// Slower than planned" wrapped to three lines in a capsule whose round ends cut into them. The
    /// symbol keeps the state, VoiceOver the words.
    @ViewBuilder
    private var pill: some View {
        if showsStatus {
            ViewThatFits(in: .horizontal) {
                StatusPill(tone: line.ninaTone, text: "\(line.shortTitle) · \(line.status)", symbol: line.symbol)
                    .fixedSize(horizontal: true, vertical: false)
                StatusPill(tone: line.ninaTone, text: line.shortTitle, symbol: line.symbol)
            }
        } else {
            StatusPill(tone: line.ninaTone, text: line.shortTitle, symbol: line.symbol)
        }
    }
}

// MARK: - Protein pill

/// Protein eaten at one meal against the plan's minimum, in the meal header (round 9):
/// "P 12/35 g". ✓ once the eaten protein reaches the minimum (`ProteinMeals.Meal.pill` `.met`); a
/// dashed outline while the planned food would reach it (`.plannedReach`); plain while short. It is
/// a button of its own – borderless, with a tap area 44 pt high that takes only the pill's room, so
/// a tap on the row never opens it: a popover says what the numbers mean and why this meal counts,
/// with "Choose Meals…" (My Plan) while the plan ticks no meals.
struct TodayCoachProteinPill: View {
    let meal: ProteinMeals.Meal
    /// The meal's name ("Snacks") for the explanation.
    var slotName: String = ""
    /// The meal is the Snacks slot: the explanation says why it counts.
    var isSnack: Bool = false

    @Environment(AppModel.self) private var app
    @State private var isExplained = false

    init(meal: ProteinMeals.Meal, slotName: String = "", isSnack: Bool = false) {
        self.meal = meal
        self.slotName = slotName
        self.isSnack = isSnack
    }

    private var state: ProteinMeals.Meal.Pill { meal.pill }

    var body: some View {
        Button {
            isExplained = true
        } label: {
            ProteinPill(grams: meal.eaten.rounded(), goal: meal.minimum.rounded(), prefix: "P", reached: state == .met)
                .overlay {
                    if state == .plannedReach {
                        Capsule()
                            .strokeBorder(NinaColor.protein.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    }
                }
                // At least 44 pt to tap, without making the header taller (as `InfoButton` does).
                .padding(.vertical, NinaSpace.m)
                .contentShape(.rect)
                .padding(.vertical, -NinaSpace.m)
        }
        .buttonStyle(.borderless)
        .textCase(nil)
        .fixedSize()
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Explains the number")
        #if os(macOS)
        .help("What this number means")
        #endif
        .popover(isPresented: $isExplained) {
            explanation
        }
    }

    /// What the pill means for this meal, and – while the plan ticks no meals – "Choose Meals…".
    private var explanation: some View {
        let protein = app.settings.plan.protein
        let listsMeals = !protein.meals.isEmpty
        return VStack(alignment: .leading, spacing: NinaSpace.s) {
            Text("Protein per meal")
                .font(NinaFont.cardTitle)
            Text(ProteinMeals.explanation(meal, slotName: slotName, isSnack: isSnack, fromWeight: !protein.isSet,
                                          listsMeals: listsMeals))
                .font(NinaFont.rowDetail)
                .fixedSize(horizontal: false, vertical: true)
            if !listsMeals {
                Button("Choose Meals…", systemImage: "checklist") {
                    chooseMeals()
                }
                .ninaLink()
                .frame(minHeight: NinaSpace.hitTarget)
                .accessibilityHint("Opens My Plan, where you pick the meals that count")
            }
        }
        .frame(width: 280, alignment: .leading)
        .padding()
        .presentationCompactAdaptation(.popover)
    }

    /// My Plan (Protein per Meal → Meals That Count), once the popover is gone.
    private func chooseMeals() {
        isExplained = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            app.present(.plan)
        }
    }

    /// "Protein 12 of 35 g, reached".
    private var accessibilityText: String {
        let base = "Protein \(Fmt.number(meal.eaten.rounded())) of \(Fmt.grams(meal.minimum))"
        switch state {
        case .met: return base + ", reached"
        case .plannedReach: return base + ", reached with the planned food"
        case .short: return base
        }
    }
}
