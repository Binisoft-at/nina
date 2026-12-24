import SwiftUI
import BinisoftKit
import NinaCore

/// The weekly check-in of the week starting on `week` (a Monday) (`AppSheet.checkIn`), in four
/// steps of about two minutes (F11): 1. Your week – the verdict with what Nina suggests and the
/// fast lane ("Skip to Next Week"), the pace gauge (the rate against the phase's corridor) and the
/// 7-day average and its changes; 2. Waist – typed right here (the full set when one is due),
/// done when measured this morning; 3. How it went, with the optional ratings and a note;
/// 4. Next week – the verdict with its one reason and the proposal as a table of every day type
/// before → after: Apply from Tomorrow (Undo restores the plan), Keep as Is, or Edit the step, and
/// Copy for My AI. Back and Next (and the decision) sit in the sheet's action bar (the Mac: its
/// footer). Saving shows a quiet celebration (once a day) until Done; its toast's Undo brings the
/// decision back. A week already saved opens read-only from its snapshot, with Redo. Leaving for
/// a full measurement set keeps the answers (`CheckInSheetDraft`). Owns its NavigationStack and
/// `.sheetFrame`.
struct CheckInSheet: View {
    let week: DayKey
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var facts: CheckInSheetFacts?
    @State private var redo = false
    @State private var prefilled = false
    @State private var ratings = CheckInRatings()
    @State private var note = ""
    @State private var step: Double = 0
    @State private var editingStep = false
    /// The live check-in's step: 0 Your week, 1 Waist, 2 How it went, 3 Next week.
    @State private var page = 0
    /// The waist typed on the Waist step (a second reading when the first moved more than 1 cm).
    @State private var waistFirst = ""
    @State private var waistSecond = ""
    /// Saved, applied or left for a full set: closing keeps no draft of its own.
    @State private var finished = false
    /// Shown after saving (§5.11, at most once a day) until Done.
    @State private var celebration: CheckInCelebration?
    /// The saved check-in the celebration belongs to (read on the first load after saving): when
    /// it changes again – the toast's Undo – the decision comes back.
    @State private var celebratedSnapshot: CheckInSnapshot?
    @State private var readCelebratedSnapshot = false
    @AppStorage("nina.coach.copyIncludesHealth") private var copyIncludesHealth = false

    private var lastPage: Int { CheckInSheetFacts.pageTitles.count - 1 }
    private var titles: [String] { CheckInSheetFacts.pageTitles }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Weekly Check-in")
                .inlineNavigationTitle()
                .toolbar {
                    if showsToolbarClose {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(closeTitle, action: close)
                        }
                    }
                }
        }
        .task(id: app.dataVersion) { load() }
        // Closed before it was saved (Cancel, a swipe down): the answers wait for the next open.
        .onDisappear(perform: keepDraft)
        // Saving the waist, Copy for My AI and the save itself keep the sheet open: their messages
        // show in the sheet's toast host (SheetContent).
        .sheetFrame(minWidth: 520, minHeight: 560)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if let celebration {
            CheckInDoneView(celebration: celebration, onDone: close)
        } else if let facts {
            if let saved = facts.saved, !redo {
                savedForm(facts, saved: saved)
            } else {
                switch facts.state {
                case .ready:
                    liveForm(facts)
                case .noPlan:
                    CheckInCalmView(title: "No Plan Yet", symbol: "checklist",
                                    message: "The weekly check-in compares your week with a plan: a phase with a weekly rate and your daily targets. Set one up, and your first check-in comes a week later.",
                                    button: "Set Up Your Plan", action: openPlan)
                case .noPhase:
                    CheckInCalmView(title: "No Phase Running", symbol: "flag",
                                    message: "Check-ins start once a phase is running. Start one in your plan, and Nina looks at each week with you from then on.",
                                    button: "Open My Plan", action: openPlan)
                case .paused:
                    CheckInCalmView(title: "Coaching Is Paused", symbol: "pause.circle",
                                    message: "This week is paused, so there's nothing to check. Enjoy the break – Nina picks up again when the pause ends.",
                                    button: "Open My Plan", action: openPlan)
                }
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ninaListSurface()
        }
    }

    private func liveForm(_ facts: CheckInSheetFacts) -> some View {
        Form {
            Section {
                if showsBackInHeader(facts) {
                    Button(action: back) {
                        // "Back: How it went", the mirror of "Next: How it went".
                        Label("Back: \(titles[previousPage(facts)])", systemImage: "chevron.left")
                    }
                    .font(.subheadline.weight(.semibold))
                    .ninaLink()
                }
                StepHeader(index: page, count: titles.count, title: titles[min(max(0, page), lastPage)],
                           note: headerNote(facts), info: stepInfo)
                if page == 0 {
                    CheckInVerdictHero(pill: CheckInSheetStyle.pill(facts.result.verdict), sentence: verdictSentence(facts),
                                       onSkip: { skipToDecision() })
                }
            }
            .ninaRowSurface()
            pageContent(facts)
        }
        .formStyle(.grouped)
        .ninaListSurface()
        // A new step starts at its top.
        .id(page)
        // Back and Next (on the last step the decision) stay at the bottom edge, outside the
        // scrolling steps.
        .sheetActionBar(primary: primaryAction(facts), secondary: secondaryAction(facts), cancel: macCancel)
    }

    @ViewBuilder
    private func pageContent(_ facts: CheckInSheetFacts) -> some View {
        switch page {
        case 0:
            CheckInWeightSection(facts: facts)
        case 1:
            CheckInWaistStep(facts: facts, first: $waistFirst, second: $waistSecond,
                             onSave: { saveWaist(facts) }, onFullSet: measureFullSet)
        case 2:
            CheckInHowItWent(facts: facts)
            CheckInFeelings(ratings: $ratings, note: $note)
        default:
            CheckInNextWeek(facts: facts, step: $step, editing: $editingStep, onCopy: copyForAI)
        }
    }

    /// What a check-in without a proposal leads to: the phase review once the review weight is
    /// reached, the phase sheet when the phase has no weekly rate.
    private func followUpTitle(_ facts: CheckInSheetFacts) -> String? {
        guard facts.phase != nil else { return nil }
        switch facts.result.rule {
        case .checkpoint: return "Save and Review Phase"
        case .noRate: return "Save and Set a Rate"
        default: return nil
        }
    }

    private func followUp(_ facts: CheckInSheetFacts) {
        guard let phase = facts.phase else { return }
        app.checkInCommit(facts.evaluation, ratings: ratings, note: note, waist: facts.waist?.value, decision: nil, delta: 0)
        finished = true
        CheckInSheetDraft.byWeek[week] = nil
        app.present(facts.result.rule == .checkpoint ? .phaseReview(phase.id) : .phase(phase.id))
    }

    private func savedForm(_ facts: CheckInSheetFacts, saved: CheckInSnapshot) -> some View {
        Form {
            CheckInSavedSections(facts: facts, saved: saved, note: facts.savedNote,
                                 canRedo: facts.state == .ready, onRedo: startRedo, onCopy: copyForAI)
        }
        .formStyle(.grouped)
        .ninaListSurface()
    }

    // MARK: Action bar

    /// Next (named after the step it leads to); on the last step the decision: Apply from
    /// Tomorrow with a proposal, else Save (or Save and Review / Set a Rate). Nothing on a Mac
    /// that misses the Apple Health weigh-ins (the check-in belongs on the iPhone).
    private func primaryAction(_ facts: CheckInSheetFacts) -> SheetAction? {
        if page < lastPage {
            return SheetAction("Next: \(titles[nextPage(facts)])", isDefault: true) { next(facts) }
        }
        if facts.result.hasProposal {
            return SheetAction("Apply from Tomorrow", symbol: "checkmark", isDefault: true) { apply(facts) }
        }
        if facts.needsPhoneForWeighIns { return nil }
        if let title = followUpTitle(facts) {
            return SheetAction(title, symbol: "arrow.right", isDefault: true) { followUp(facts) }
        }
        return SheetAction("Save Check-in", symbol: "checkmark", isDefault: true) { commit(facts, decision: nil) }
    }

    /// Back on the steps in between; on the last step Keep as Is with a proposal, Save next to a
    /// follow-up, else Back.
    private func secondaryAction(_ facts: CheckInSheetFacts) -> SheetAction? {
        if page < lastPage {
            return page > 0 ? SheetAction("Back", symbol: "chevron.left", action: back) : nil
        }
        if facts.result.hasProposal {
            return SheetAction("Keep as Is") { commit(facts, decision: .kept) }
        }
        if !facts.needsPhoneForWeighIns, followUpTitle(facts) != nil {
            return SheetAction("Save Check-in") { commit(facts, decision: nil) }
        }
        return SheetAction("Back", symbol: "chevron.left", action: back)
    }

    /// On the last step the bar holds the decision: Back moves to the top of the step.
    private func showsBackInHeader(_ facts: CheckInSheetFacts) -> Bool {
        guard page == lastPage else { return false }
        return facts.result.hasProposal || (!facts.needsPhoneForWeighIns && followUpTitle(facts) != nil)
    }

    /// The Mac's Cancel goes into the live check-in's footer (the toolbar leaves it out there).
    private var macCancel: SheetAction? {
        #if os(macOS)
        return SheetAction("Cancel", action: close)
        #else
        return nil
        #endif
    }

    /// The toolbar's Cancel / Close: on the Mac not while a footer has it (or Done) already.
    private var showsToolbarClose: Bool {
        #if os(macOS)
        return celebration == nil && !isEditing
        #else
        return true
        #endif
    }

    private var closeTitle: String {
        celebration == nil && isEditing ? "Cancel" : "Close"
    }

    // MARK: Verdict

    private var stepInfo: NinaInfo {
        let item = CheckInSheetInfo.step(page)
        return NinaInfo(item.title, item.text)
    }

    /// What Nina suggests ("Nina suggests +100 kcal a day from tomorrow …"), or why nothing
    /// changes yet (the engine's one sentence).
    private func verdictSentence(_ facts: CheckInSheetFacts) -> String {
        let result = facts.result
        if result.hasProposal {
            return "Nina suggests \(CheckInSheetText.signedKcal(result.delta)) a day from tomorrow, on every day type."
        }
        if result.rule == .gathering {
            guard let first = result.firstAdjustmentCheck else { return "No change yet – keep weighing in each morning." }
            return "No change yet – your first adjustment check is on \(CheckInSheetText.day(first))."
        }
        return result.reason
    }

    // MARK: State

    /// The live form is open (not the saved view or a calm message).
    private var isEditing: Bool {
        guard let facts, facts.state == .ready else { return false }
        return facts.saved == nil || redo
    }

    private func load() {
        let context = CoachContext.load(app: app, day: app.today)
        let loaded = CheckInSheetFacts.load(context: context, week: week, store: app.store)
        facts = loaded
        if celebration != nil {
            if !readCelebratedSnapshot {
                readCelebratedSnapshot = true
                celebratedSnapshot = loaded.saved
            } else if loaded.saved != celebratedSnapshot {
                // The save was undone (from its toast): back to the decision.
                undoneWhileCelebrating()
            }
        }
        guard !prefilled else { return }
        prefilled = true
        step = abs(loaded.result.delta)
        if let draft = CheckInSheetDraft.byWeek[week] {
            // Back from a full measurement set, Cancel or a swipe down: the answers so far. Used
            // once; closing again keeps what the sheet holds then (`keepDraft`).
            CheckInSheetDraft.byWeek[week] = nil
            ratings = draft.ratings
            note = draft.note
            redo = draft.redo
            page = min(max(0, draft.page), lastPage)
        } else {
            ratings = loaded.saved?.ratings ?? CheckInRatings()
            note = loaded.savedNote
        }
    }

    /// The toast's Undo took the save back: the live check-in returns on its last step, with the
    /// answers as they were.
    private func undoneWhileCelebrating() {
        celebration = nil
        celebratedSnapshot = nil
        readCelebratedSnapshot = false
        finished = false
        page = lastPage
    }

    // MARK: Steps

    private func previousPage(_ facts: CheckInSheetFacts) -> Int {
        var target = max(0, page - 1)
        if target == 1, facts.skipsWaistStep { target = 0 }
        return target
    }

    private func nextPage(_ facts: CheckInSheetFacts) -> Int {
        // Measured this morning: the Waist step is skipped and shown as done.
        var target = min(lastPage, page + 1)
        if target == 1, facts.skipsWaistStep { target = 2 }
        return target
    }

    private func back() {
        guard let facts else {
            page = max(0, page - 1)
            return
        }
        page = previousPage(facts)
    }

    /// The next step; a waist typed but not saved yet is saved on the way.
    private func next(_ facts: CheckInSheetFacts) {
        if page == 1, !facts.waistMeasuredToday,
           CheckInSheetFacts.waistEntry(waistFirst, waistSecond, site: facts.waistSite, previous: facts.lastWaist?.value).value != nil {
            saveWaist(facts)
        }
        page = nextPage(facts)
    }

    /// The fast lane (Q4 A): straight to Next Week, where Apply from Tomorrow, Keep as Is or Save
    /// commit exactly as after the four steps (`checkInCommit`, one toast, one Undo). Waist,
    /// ratings and the note are optional; every step stays one tap away with Back.
    private func skipToDecision() {
        page = lastPage
    }

    private func startRedo() {
        redo = true
        page = 0
    }

    /// Once the Waist step was skipped (measured today): says so under the step title.
    private func headerNote(_ facts: CheckInSheetFacts) -> String? {
        guard page > 1, facts.skipsWaistStep else { return nil }
        return "Waist measured today – step 2 is done"
    }

    // MARK: Actions

    private func apply(_ facts: CheckInSheetFacts) {
        let size = step > 0 ? step : abs(facts.result.delta)
        let delta = facts.deltaSign * size
        let decision: CheckInDecision = abs(delta - facts.result.delta) < 0.5 ? .applied : .edited
        app.checkInCommit(facts.evaluation, ratings: ratings, note: note, waist: facts.waist?.value, decision: decision,
                          delta: delta)
        finished = true
        CheckInSheetDraft.byWeek[week] = nil
        celebrateOrClose(facts, delta: delta)
    }

    private func commit(_ facts: CheckInSheetFacts, decision: CheckInDecision?) {
        app.checkInCommit(facts.evaluation, ratings: ratings, note: note, waist: facts.waist?.value, decision: decision,
                          delta: 0)
        finished = true
        CheckInSheetDraft.byWeek[week] = nil
        celebrateOrClose(facts, delta: 0)
    }

    /// The quiet celebration (§5.11, Q9 A): "Week 4 done" and what changes tomorrow – once a day
    /// on this device; otherwise the sheet closes as before.
    private func celebrateOrClose(_ facts: CheckInSheetFacts, delta: Double) {
        let today = app.today
        guard CelebrationMemory.shouldShow(.checkInApplied, on: today) else {
            dismiss()
            return
        }
        CelebrationMemory.markShown(.checkInApplied, on: today)
        celebratedSnapshot = nil
        readCelebratedSnapshot = false
        celebration = facts.celebration(delta: delta)
    }

    /// Cancel keeps what was entered for the next open (`keepDraft`); Close leaves a saved week
    /// as it is.
    private func close() {
        dismiss()
    }

    /// A live check-in closed before it was saved keeps its answers in memory (ratings, note,
    /// step) when any were given or a step was left, so the next open resumes there.
    private func keepDraft() {
        guard !finished else { return }
        guard isEditing, let facts else {
            CheckInSheetDraft.byWeek[week] = nil
            return
        }
        let changed = page > 0 || ratings != (facts.saved?.ratings ?? CheckInRatings()) || note != facts.savedNote
        CheckInSheetDraft.byWeek[week] = changed ? CheckInSheetDraft(ratings: ratings, note: note, page: page, redo: redo) : nil
    }

    private func openPlan() {
        app.present(.plan)
    }

    /// Saves the typed waist (a tape record of this morning, with Undo); the step then shows it as done.
    private func saveWaist(_ facts: CheckInSheetFacts) {
        let entry = CheckInSheetFacts.waistEntry(waistFirst, waistSecond, site: facts.waistSite, previous: facts.lastWaist?.value)
        guard let value = entry.value else { return }
        app.checkInSaveWaist(value, site: facts.waistSite)
        waistFirst = ""
        waistSecond = ""
    }

    /// The full set closes this sheet: the answers so far wait in memory until it opens again.
    private func measureFullSet() {
        finished = true
        CheckInSheetDraft.byWeek[week] = CheckInSheetDraft(ratings: ratings, note: note, page: page, redo: redo)
        app.present(.measure(.full, nil))
    }

    /// "Copy for My AI": the plan, the last 4 weeks and the body numbers as text (Apple Health
    /// weigh-ins only when switched on in the plan editor).
    private func copyForAI() {
        #if os(iOS)
        let includeHealth = copyIncludesHealth
        #else
        let includeHealth = false
        #endif
        ImportClipboard.copy(PlanEditorData.aiText(app: app, includeHealth: includeHealth))
        app.toasts.show("Copied – paste it into your AI", symbol: "doc.on.clipboard.fill")
    }
}

// MARK: - Sections

/// "How it went": logged days, calories in range, protein, checks, the weekly grade – numbers as
/// stat rows ("6 of 7", "2,410 of 2,450 kcal").
private struct CheckInHowItWent: View {
    let facts: CheckInSheetFacts

    private var week: AdherenceSummary { facts.week }

    var body: some View {
        Section {
            energyRows
            proteinRows
        } header: {
            // What the rows hold (logging, calories, protein, checks): the step's title "How
            // it went" sits right above.
            Text("The week in numbers")
        } footer: {
            Text(footer)
        }
        .ninaRowSurface()
    }

    @ViewBuilder
    private var energyRows: some View {
        if let window = facts.gateWindow {
            LabeledContent("Last \(window.days) days", value: gateText(window))
        }
        if let grade = week.grade {
            LabeledContent("This week") {
                CheckInSheetStyle.pill(grade)
            }
        }
        countRow("Days logged", week.loggedDays, of: week.days)
        countRow("Days on plan", week.onPlanDays, of: week.days)
        countRow("Calories in range", week.kcalDays, of: week.days)
        if week.loggedDays > 0 {
            ValueRow(label: "Average eaten", value: Fmt.energy(week.averageIntake, showUnit: false),
                     unit: "of \(Fmt.energy(week.averageTarget))")
        }
        if week.byType.count > 1 {
            ForEach(week.byType) { (average: AdherenceSummary.TypeAverage) in
                typeRow(average)
            }
        }
    }

    @ViewBuilder
    private var proteinRows: some View {
        countRow("Protein days", week.proteinDays, of: week.days)
        if let ratio = facts.proteinRatio {
            LabeledContent("Protein target", value: ratio)
        }
        if week.proteinMealsTarget > 0 {
            countRow("Protein meals", week.proteinMeals, of: week.proteinMealsTarget)
        }
        if week.loggedDays > 0, week.averageFiberTarget > 0 {
            ValueRow(label: "Fiber", value: Fmt.number(week.averageFiber.rounded()), unit: "of \(Fmt.grams(week.averageFiberTarget))")
        }
        if week.averageWaterTarget > 0 {
            ValueRow(label: "Water", value: Fmt.volume(week.averageWater), unit: "of \(Fmt.volume(week.averageWaterTarget))")
        }
        ForEach(week.checks) { (tally: AdherenceSummary.CheckTally) in
            countRow(checkTitle(tally), tally.done, of: tally.due)
        }
        ForEach(week.flexible) { (tally: AdherenceSummary.FlexibleTally) in
            countRow(CheckInSheetText.dayType(tally.typeID, plan: facts.plan, empty: "Days"), tally.count, of: tally.planned)
        }
    }

    /// "Days logged · 6 of 7".
    private func countRow(_ label: String, _ value: Int, of total: Int) -> some View {
        ValueRow(label: label, value: "\(value)", unit: "of \(total)")
    }

    @ViewBuilder
    private func typeRow(_ type: AdherenceSummary.TypeAverage) -> some View {
        if type.loggedDays > 0 {
            ValueRow(label: typeTitle(type), value: Fmt.energy(type.averageIntake, showUnit: false),
                     unit: "of \(Fmt.energy(type.averageTarget))")
        } else {
            LabeledContent(typeTitle(type), value: "not logged")
        }
    }

    /// "15 of 20 logged · 2,410 of 2,450 kcal": what the logging and intake gate judged.
    private func gateText(_ window: AdherenceSummary) -> String {
        var text = CheckInSheetText.count(window.loggedDays, of: window.days) + " logged"
        if window.loggedDays > 0 { text += " · " + ofText(window.averageIntake, window.averageTarget) }
        return text
    }

    private var footer: String {
        var text = "The 7 days before your check-in. On plan = logged, calories in range (±10 %, at least ±150 kcal) and protein reached."
        if let window = facts.gateWindow {
            text += " Last \(window.days) days: the days your pace looks back on, which the check-in needs logged and on target."
        }
        if week.pausedDays > 0 { text += " \(week.pausedDays) paused \(week.pausedDays == 1 ? "day is" : "days are") left out." }
        return text
    }

    private func ofText(_ value: Double, _ target: Double) -> String {
        "\(Fmt.energy(value, showUnit: false)) of \(Fmt.energy(target))"
    }

    /// "Average on 🏋️ Gym days".
    private func typeTitle(_ type: AdherenceSummary.TypeAverage) -> String {
        "Average on " + CheckInSheetText.dayType(type.typeID, plan: facts.plan, empty: "Other") + " days"
    }

    private func checkTitle(_ tally: AdherenceSummary.CheckTally) -> String {
        var name = tally.checkID
        if let check = facts.plan.check(id: tally.checkID) {
            let title = check.name.isEmpty ? check.id : check.name
            name = check.emoji.isEmpty ? title : "\(check.emoji) \(title)"
        }
        return tally.isOptional ? "\(name) (optional)" : name
    }
}

/// Step 1, "Your week": the pace gauge first (the rate as a dot on the phase's corridor, the
/// planned range darker), then the 7-day average, the changes and the rate with its status pill
/// under it, the mornings weighed and the gathering line; the window is a footnote.
private struct CheckInWeightSection: View {
    let facts: CheckInSheetFacts

    private var summary: WeightSignal.Summary { facts.summary }
    private var rate: WeightSignal.Rate { summary.rate }

    var body: some View {
        Section {
            if let range = facts.rateRange {
                PaceGauge(rate: rate.value, corridor: corridor(range), planned: range, tone: gaugeTone)
                    .padding(.vertical, NinaSpace.xs)
            }
            averageRow
            if let change = summary.weeklyChange {
                ValueRow(label: "Change vs last week", value: CheckInSheetText.signedNumber(change.kilograms, decimals: 2),
                         unit: CheckInSheetText.kgUnit(percent: change.percent))
            }
            if let since = summary.sinceStart {
                ValueRow(label: "Since the phase start", value: CheckInSheetText.signedNumber(since.kilograms, decimals: 1),
                         unit: CheckInSheetText.kgUnit(percent: since.percent))
            }
            rateRow
            if let range = facts.rateRange {
                ValueRow(label: "Planned", value: BodyPageText.range(range), unit: "kg a week")
            }
            ValueRow(label: "Mornings weighed", value: "\(facts.mornings)", unit: "of 7")
            if let line = facts.gatheringLine {
                Text(line)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .info(gatheringInfo.title, gatheringInfo.text)
            }
        } header: {
            Text("Weight")
        } footer: {
            Text(footer)
        }
        .ninaRowSurface()
    }

    /// The range with the plan's tolerance on each side: what counts as in range.
    private func corridor(_ range: ClosedRange<Double>) -> ClosedRange<Double> {
        let tolerance = max(0, facts.plan.adjust.tolerance)
        return (range.lowerBound - tolerance)...(range.upperBound + tolerance)
    }

    private var gaugeTone: NinaTone {
        guard let status = summary.status else { return .neutral }
        return CheckInSheetStyle.tone(CheckInVerdict(status))
    }

    @ViewBuilder
    private var averageRow: some View {
        if let value = summary.average.value {
            ValueRow(label: "7-day average", value: Fmt.number(value, decimals: 1), unit: "kg")
        } else {
            LabeledContent("7-day average", value: summary.average.prompt ?? "Not enough weigh-ins yet")
        }
    }

    @ViewBuilder
    private var rateRow: some View {
        if let value = rate.value {
            CoachValueRow(label: "Rate", value: CheckInSheetText.signedNumber(value), unit: "kg a week",
                          pill: CheckInSheetStyle.pill(summary.status))
        } else {
            LabeledContent("Rate", value: "Not enough data yet")
        }
    }

    private var gatheringInfo: CheckInSheetInfo.Item {
        CheckInSheetInfo.gathering(minimumDays: rate.minimumDays, minimumWeighIns: rate.minimumWeighIns)
    }

    /// "Window: 21 days · 19 weigh-ins." and what a rate needs.
    private var footer: String {
        let window = "Window: \(rate.window.days()) days · \(rate.weighIns) weigh-ins."
        let rule = "A rate needs \(rate.minimumDays) days and \(rate.minimumWeighIns) morning weigh-ins. Weigh-ins with a reason tag stay out of it."
        #if os(macOS)
        return window + " " + rule + " Weigh-ins from Apple Health count on iPhone and iPad only."
        #else
        return window + " " + rule
        #endif
    }
}

/// Step 2, "Waist": typed right here in one big number (the last reading as its placeholder,
/// "Same as Last Time"). Done (and skipped) when the waist was measured today; the full set
/// instead when one is due; a second reading when the first moved more than 1 cm since last time.
/// The tape and body-fat hints follow.
private struct CheckInWaistStep: View {
    let facts: CheckInSheetFacts
    @Binding var first: String
    @Binding var second: String
    let onSave: () -> Void
    let onFullSet: () -> Void

    private var entry: (fields: Int, value: Double?) {
        CheckInSheetFacts.waistEntry(first, second, site: facts.waistSite, previous: facts.lastWaist?.value)
    }

    var body: some View {
        Section {
            rows
        } header: {
            Text(facts.waistSite.title)
        } footer: {
            Text(footer)
        }
        .ninaRowSurface()
        if !facts.bodyHints.isEmpty {
            CheckInHintsSection(hints: facts.bodyHints)
        }
    }

    @ViewBuilder
    private var rows: some View {
        if facts.waistMeasuredToday, let waist = facts.waist {
            CheckInWaistDone(facts: facts, waist: waist)
            if facts.fullSetDue {
                Button("Full Measurement", systemImage: "ruler", action: onFullSet)
            }
        } else if facts.fullSetDue {
            Text("A full measurement set is due – it takes your waist along with the other sites.")
            Button("Full Measurement", systemImage: "ruler", action: onFullSet)
        } else {
            entryRows
        }
    }

    @ViewBuilder
    private var entryRows: some View {
        if let waist = facts.waist {
            ValueRow(label: "Measured \(Fmt.shortDay(waist.day))", value: Fmt.number(waist.value, decimals: 1), unit: "cm")
        }
        CheckInWaistEntry(title: entry.fields > 1 ? "First reading" : nil, site: facts.waistSite, text: $first,
                          last: facts.lastWaist?.value, isInvalid: isInvalid(first))
        if entry.fields > 1 {
            CheckInWaistEntry(title: "Second reading", site: facts.waistSite, text: $second, last: nil,
                              isInvalid: isInvalid(second))
            Text("That's more than 1 cm from last time – measure once more to be sure.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
        }
        if entry.value == nil, !(first.isEmpty && second.isEmpty) {
            Label(rangeHint, systemImage: "exclamationmark.triangle")
                .font(NinaFont.note)
                .foregroundStyle(NinaColor.outsideInk)
        }
        Button("Save Waist", systemImage: "checkmark.circle.fill", action: onSave)
            .disabled(entry.value == nil)
    }

    /// A typed number outside the site's range (or not a number).
    private func isInvalid(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        guard let value = NumberEntryText.parse(text) else { return true }
        return !facts.waistSite.isPlausible(value)
    }

    /// "Enter a number from 40 to 200 cm."
    private var rangeHint: String {
        let range = facts.waistSite.plausibleRange
        return "Enter a number from \(Fmt.number(range.lowerBound)) to \(Fmt.number(range.upperBound)) cm."
    }

    private var footer: String {
        if facts.waistMeasuredToday { return "Done for this week." }
        if facts.fullSetDue {
            return "Your answers so far are kept – open the check-in again after measuring."
        }
        var text = "In the morning before eating, relaxed, at the same spot each time."
        if let last = facts.lastWaist {
            text += " Last time: \(CheckInWaistText.cm(last.value)) on \(Fmt.shortDay(last.day))."
        }
        return text + " No tape at hand? Skip with Next."
    }
}

/// One typed waist reading: − · the number in big rounded digits · cm · +, the last reading as
/// the placeholder and "Same as Last Time" (`BigNumberEntry`). Not focused on appear: the step is
/// optional.
private struct CheckInWaistEntry: View {
    /// "First reading" / "Second reading"; nil for a single one.
    let title: String?
    let site: BodySite
    @Binding var text: String
    /// The last reading: placeholder, "Same as Last Time" and where − / + start.
    let last: Double?
    let isInvalid: Bool

    var body: some View {
        VStack(spacing: NinaSpace.xs) {
            if let title {
                Text(title)
                    .font(NinaFont.label)
                    .foregroundStyle(.secondary)
            }
            BigNumberEntry(text: $text, unit: "cm", label: "\(title ?? site.title) in centimetres", step: 0.5,
                           placeholder: last.map { NumberEntryText.text($0, decimals: 1) } ?? "–",
                           isInvalid: isInvalid, focusOnAppear: false, onSameAsLast: sameAsLast) { (delta: Double) in
                text = NumberEntryText.stepped(text, by: delta, fallback: last, range: site.plausibleRange, decimals: 1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, NinaSpace.xs)
    }

    private var sameAsLast: (() -> Void)? {
        guard let last else { return nil }
        return { text = NumberEntryText.text(last, decimals: 1) }
    }
}

/// The waist measured today: its value, the change since the reading before and a note when it
/// wasn't a morning, fasted reading.
private struct CheckInWaistDone: View {
    let facts: CheckInSheetFacts
    let waist: GirthReading

    var body: some View {
        Label("Measured today", systemImage: "checkmark.circle.fill")
            .foregroundStyle(NinaColor.accentInk)
        ValueRow(label: facts.waistSite.title, value: Fmt.number(waist.value, decimals: 1), unit: "cm")
        if let change = facts.waistChange {
            LabeledContent("Since \(Fmt.shortDay(change.from.day))", value: CheckInWaistText.change(change))
        }
        if !waist.isStandard {
            Text("Not a morning, fasted reading – it stays out of your trends.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
        }
    }
}

/// Hints from the tape and body fat (waist guard, waist note, lean share): never a change.
private struct CheckInHintsSection: View {
    let hints: [String]

    var body: some View {
        Section {
            ForEach(hints, id: \.self) { (hint: String) in
                Label(hint, systemImage: "lightbulb")
            }
        } header: {
            Text("Worth knowing")
        } footer: {
            Text("Only hints: your targets change only when you choose.")
        }
        .ninaRowSurface()
    }
}

private enum CheckInWaistText {
    /// "84.5 cm"
    static func cm(_ value: Double) -> String {
        "\(Fmt.number(value, decimals: 1)) cm"
    }

    /// "+1.2 cm", with "no clear change" within the site's MDC.
    static func change(_ change: GirthChange) -> String {
        let value = CheckInSheetText.signedCm(change.change)
        return change.isClear ? value : "\(value) · \(GirthTrend.noClearChange)"
    }
}

/// The optional 1–5 ratings and a free note.
private struct CheckInFeelings: View {
    @Binding var ratings: CheckInRatings
    @Binding var note: String

    var body: some View {
        Section {
            ForEach(CheckInRatings.keys, id: \.self) { key in
                CheckInRatingRow(title: CheckInSheetText.rating(key), value: binding(key))
            }
            TextField("Note (optional)", text: $note, axis: .vertical)
                .lineLimit(2...5)
        } header: {
            Text("How you felt")
                .info(CheckInSheetInfo.ratings.title, CheckInSheetInfo.ratings.text)
        } footer: {
            Text(footer)
        }
        .ninaRowSurface()
    }

    private func binding(_ key: String) -> Binding<Int?> {
        Binding<Int?>(get: { ratings[key] }, set: { ratings[key] = $0 })
    }

    private var footer: String {
        #if os(macOS)
        return "1 = very low, 5 = very high. All optional – click a number again to clear it."
        #else
        return "1 = very low, 5 = very high. All optional – tap a number again to clear it."
        #endif
    }
}

private struct CheckInRatingRow: View {
    let title: String
    @Binding var value: Int?

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                ForEach(1...5, id: \.self) { score in
                    scoreButton(score)
                }
            }
        }
        // Five circles in one row: the text grows only so far.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// A 30 pt circle with a 40 × 44 pt tap area (the circles stay 10 pt apart; five 44 pt
    /// squares and the title don't fit an iPhone row).
    private func scoreButton(_ score: Int) -> some View {
        let isOn = value == score
        return Button {
            value = isOn ? nil : score
        } label: {
            Text("\(score)")
                .font(NinaFont.metricXS.weight(.semibold))
                .frame(width: 30, height: 30)
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .background(isOn ? AnyShapeStyle(NinaColor.actionFill) : AnyShapeStyle(Color.secondary.opacity(0.12)), in: .circle)
                .frame(width: 40, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(score) of 5")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// "Next week": the verdict and its reason, the proposal as a table of every day type before →
/// after (the step can be edited), or that the targets stay. The decision itself – Apply from
/// Tomorrow, Keep as Is, Save – sits in the sheet's action bar.
private struct CheckInNextWeek: View {
    let facts: CheckInSheetFacts
    @Binding var step: Double
    @Binding var editing: Bool
    /// "Copy for My AI".
    let onCopy: () -> Void

    private var result: CheckInResult { facts.result }
    private var delta: Double { facts.deltaSign * (step > 0 ? step : abs(result.delta)) }

    var body: some View {
        Section {
            verdictRow
                // The row's line starts at the row's edge, under the pill (it followed the pill's
                // text, past its icon, and looked indented).
                .alignmentGuide(.listRowSeparatorLeading) { (_: ViewDimensions) -> CGFloat in 0 }
            reasonRow
            ForEach(result.notes, id: \.self) { (line: String) in
                Text(line)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            dueRows
        } header: {
            // What the rows hold (as in the phase review): the step's title "Next week" sits
            // right above.
            Text("Where you stand")
        } footer: {
            if !result.hasProposal, !facts.needsPhoneForWeighIns {
                Text("Your targets stay as they are.")
            }
        }
        .ninaRowSurface()
        if result.hasProposal {
            proposalSection
        } else if facts.needsPhoneForWeighIns {
            CheckInPhoneOnlySection()
        }
        CheckInCopySection(onCopy: onCopy)
    }

    /// The verdict's pill and the week's status ("In range" · "On track"); the status only when it
    /// says something else ("Off track" once is enough), under the pill where both don't fit.
    @ViewBuilder
    private var verdictRow: some View {
        if result.status.title == result.verdict.title {
            CheckInSheetStyle.pill(result.verdict)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    CheckInSheetStyle.pill(result.verdict)
                    Spacer(minLength: NinaSpace.s)
                    statusText
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    CheckInSheetStyle.pill(result.verdict)
                    statusText
                }
            }
        }
    }

    private var statusText: some View {
        Text(result.status.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(CheckInSheetStyle.tone(result.status).ink)
    }

    /// The measurements due in the coming week.
    @ViewBuilder
    private var dueRows: some View {
        if let due = facts.nextFull {
            LabeledContent("Full measurement", value: dueText(due))
        }
        if let due = facts.nextAssessment {
            LabeledContent("Body-fat assessment", value: dueText(due))
        }
    }

    private func dueText(_ due: BodySchedule.Due) -> String {
        due.day <= facts.evaluation.today ? "Due now" : CheckInSheetText.day(due.day)
    }

    /// The engine's sentence; while gathering, the Weight section already says when.
    private var reasonText: String {
        result.rule == .gathering ? "No change yet – keep weighing in each morning." : result.reason
    }

    /// The reason, with an ⓘ when a rule holds a change back (gathering, the lock after a
    /// change, waiting for a second week outside the range, the logging and intake gate).
    @ViewBuilder
    private var reasonRow: some View {
        if let info = reasonInfo {
            Text(reasonText)
                .info(info.title, info.text)
        } else {
            Text(reasonText)
        }
    }

    private var reasonInfo: CheckInSheetInfo.Item? {
        let rate = facts.summary.rate
        return CheckInSheetInfo.reason(result.rule, adjust: facts.plan.adjust, minimumDays: rate.minimumDays,
                                       minimumWeighIns: rate.minimumWeighIns)
    }

    private var proposalInfo: CheckInSheetInfo.Item { CheckInSheetInfo.proposal(adjust: facts.plan.adjust) }

    /// The change a day, every day type before → after, and Edit Step.
    private var proposalSection: some View {
        Section {
            ValueRow(label: "Change", value: CheckInSheetText.signedWhole(delta), unit: "kcal a day")
            CoachChangeTable(rows: facts.changeRows(delta), beforeTitle: "Now", afterTitle: "Tomorrow")
                .padding(.vertical, NinaSpace.xxs)
            if editing {
                Picker("Step", selection: $step) {
                    ForEach(facts.stepOptions, id: \.self) { (size: Double) in
                        Text(CheckInSheetText.signedKcal(facts.deltaSign * size)).tag(size)
                    }
                }
                .pickerStyle(.segmented)
            }
            if facts.stepOptions.count > 1 {
                Button(editing ? "Keep This Step" : "Edit Step", systemImage: "slider.horizontal.3") {
                    editing.toggle()
                }
            }
        } header: {
            Text("Proposal")
                .info(proposalInfo.title, proposalInfo.text)
        } footer: {
            Text(proposalFooter)
        }
        .ninaRowSurface()
    }

    private var proposalFooter: String {
        let macros = facts.phase?.goal == .lose ? "carbs and fat" : "carbs"
        let start = "From tomorrow, \(CheckInSheetText.day(facts.evaluation.applyFrom)), for every day type. Protein stays; the change goes into \(macros)."
        #if os(macOS)
        return start + " Nothing changes until you click Apply; Undo puts your previous targets back."
        #else
        return start + " Nothing changes until you tap Apply; Undo puts your previous targets back."
        #endif
    }
}

/// On a Mac whose check-in misses morning weigh-ins: they most likely come from Apple Health,
/// which only the iPhone and iPad read. Saving here would record a "Gathering data" week.
private struct CheckInPhoneOnlySection: View {
    var body: some View {
        Section {
            Label("Do this check-in on your iPhone", systemImage: "iphone")
                .font(NinaFont.cardTitle)
            Text("Weigh-ins from Apple Health count on iPhone and iPad only, so this Mac sees too few of them to judge your week.")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
        }
        .ninaRowSurface()
    }
}

/// A saved week, read-only from its snapshot (Health weights recomputed live), with Redo.
private struct CheckInSavedSections: View {
    let facts: CheckInSheetFacts
    let saved: CheckInSnapshot
    let note: String
    let canRedo: Bool
    let onRedo: () -> Void
    let onCopy: () -> Void

    var body: some View {
        Section {
            if let verdict = saved.verdict {
                LabeledContent("Verdict") {
                    CheckInSheetStyle.pill(verdict)
                }
            }
            LabeledContent("Decision", value: decisionText)
        } header: {
            Text("Saved for \(CheckInSheetText.day(saved.day))")
        }
        .ninaRowSurface()
        Section {
            if let average {
                ValueRow(label: "7-day average", value: Fmt.number(average, decimals: 1), unit: "kg")
            } else {
                LabeledContent("7-day average", value: "–")
            }
            if let change = weeklyChange {
                ValueRow(label: "Change vs last week", value: CheckInSheetText.signedNumber(change, decimals: 2), unit: "kg")
            }
            if let rate {
                ValueRow(label: "Rate", value: CheckInSheetText.signedNumber(rate), unit: "kg a week")
            }
            if let weighIns = saved.weighIns {
                ValueRow(label: "Morning weigh-ins", value: "\(weighIns)")
            }
            if let waist = saved.waist {
                ValueRow(label: "Waist", value: Fmt.number(waist, decimals: 1), unit: "cm")
            }
        } header: {
            Text("Weight and body")
        }
        .ninaRowSurface()
        Section {
            if let days = saved.days {
                countRow("Days logged", saved.logged ?? 0, of: days)
                countRow("Days on plan", saved.onPlan ?? 0, of: days)
                if let protein = saved.proteinDays {
                    countRow("Protein days", protein, of: days)
                }
            }
            if let eaten = saved.kcalAvg, let target = saved.kcalTarget {
                ValueRow(label: "Average eaten", value: Fmt.energy(eaten, showUnit: false), unit: "of \(Fmt.energy(target))")
            }
            if let meals = saved.proteinMeals, let target = saved.proteinMealsTarget {
                countRow("Protein meals", meals, of: target)
            }
        } header: {
            Text("How it went")
        }
        .ninaRowSurface()
        if !saved.ratings.isEmpty || !note.isEmpty {
            Section {
                if !saved.ratings.isEmpty {
                    Text(CheckInSheetText.ratings(saved.ratings))
                }
                if !note.isEmpty {
                    Text(note)
                }
            } header: {
                Text("How you felt")
            }
            .ninaRowSurface()
        }
        if !facts.bodyHints.isEmpty {
            CheckInHintsSection(hints: facts.bodyHints)
        }
        CheckInCopySection(onCopy: onCopy)
        if canRedo {
            Section {
                Button("Redo Check-in", systemImage: "arrow.counterclockwise", action: onRedo)
            } footer: {
                Text("Goes through this week again and saves over it. Targets you already changed stay as they are.")
            }
            .ninaRowSurface()
        }
    }

    private func countRow(_ label: String, _ value: Int, of total: Int) -> some View {
        ValueRow(label: label, value: "\(value)", unit: "of \(total)")
    }

    private var decisionText: String {
        if let delta = saved.deltaKcal, delta != 0, saved.decision == .applied || saved.decision == .edited {
            return CheckInSheetText.signedKcal(delta)
        }
        let text = saved.decisionText
        return text.isEmpty ? "Saved" : text
    }

    /// The saved numbers; with Health weights they weren't stored, so they come from the live signal.
    private var average: Double? {
        saved.usesHealthWeights ? facts.summary.average.value : saved.avg7
    }

    private var weeklyChange: Double? {
        if saved.usesHealthWeights { return facts.summary.weeklyChange?.kilograms }
        guard let now = saved.avg7, let before = saved.prevAvg7 else { return nil }
        return now - before
    }

    private var rate: Double? {
        saved.usesHealthWeights ? facts.summary.rate.value : saved.rate
    }
}

/// "Copy for My AI" (F16): plain text on the clipboard, nothing sent anywhere.
private struct CheckInCopySection: View {
    let onCopy: () -> Void

    var body: some View {
        Section {
            Button("Copy for My AI", systemImage: "doc.on.clipboard", action: onCopy)
        } footer: {
            Text("Your plan, the last 4 weeks and your body numbers as text to paste into your AI. Its answer can be imported in My Plan.")
        }
        .ninaRowSurface()
    }
}

/// A calm explanation with one button (no plan, no phase running, a paused week).
private struct CheckInCalmView: View {
    let title: String
    let symbol: String
    let message: String
    let button: String
    let action: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        } actions: {
            Button(button, action: action)
                .ninaPrimaryAction()
        }
        // On the page colour of the check-in's Forms, edge to edge.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ninaListSurface()
    }
}
