import SwiftUI
import BinisoftKit
import NinaCore

/// The guided goal setup (round 7, `AppSheet.goalSetup`): four short steps instead of the long
/// Goals form – 1. About you (sex for the formula, born, height, weight), 2. How active, 3. Your
/// goal (lose, keep or gain, a pace as cards, an optional target weight), 4. Your targets (the
/// calories and macros worked out, every step under "How it's calculated"). Steps already answered
/// are skipped at the start. "Use These Targets" saves like Goals & Plan – only what changed, with
/// "Goal set" and Undo; with own targets "Keep My Targets" saves the rest and leaves them, else
/// "Fine-tune in Goals" saves and opens Goals & Plan. The weight is only the calculator's (the
/// latest weigh-in or Apple Health, shown, never stored). The logic is NinaCore's
/// `GoalSetupFlowModel`. Owns its NavigationStack and `.sheetFrame`.
///
/// Opened from Today's "Set your goal" card, Goals & Plan's "Guided Setup…", Go → Guided Goal
/// Setup… on the Mac, and once after the first tour while Nina still uses its starting targets.
struct GoalSetupFlow: View {
    /// The step to open on (demo screens); nil: the first one not answered yet.
    let start: GoalSetupFlowModel.Page?

    @Environment(AppModel.self) private var app
    /// Read once when the sheet opens; the form owns it from then on.
    @State private var model: GoalSetupFlowModel? = nil

    init(start: GoalSetupFlowModel.Page?) {
        self.start = start
    }

    var body: some View {
        if let model {
            GoalSetupFlowForm(model: model)
        } else {
            Color.clear
                .sheetFrame(minWidth: 520, minHeight: 600)
                .onAppear { model = makeModel() }
        }
    }

    /// The stored goals (without a phase), the weight Nina knows and this year.
    private func makeModel() -> GoalSetupFlowModel {
        let store = app.store
        let stored = GoalsForm(stored: GoalsForm.Stored(store.profile()))
        let weighIn = store.weights().last?.kilograms
        let health = app.health.latestWeight
        let weight = weighIn ?? health
        let source: GoalSetupFlowModel.WeightSource = weighIn != nil ? .weighIn : (health != nil ? .health : .none)
        let year = Calendar.current.component(.year, from: Date())
        var model = GoalSetupFlowModel(stored: stored, weightKg: weight, weightSource: source, currentYear: year)
        if let start, start > model.page {
            // Only past steps that have their answers (a demo screen on the last step).
            while model.page < start, model.goNext() {}
        } else if let start {
            model.page = start
        }
        return model
    }
}

private struct GoalSetupFlowForm: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var model: GoalSetupFlowModel
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var showsSteps = false
    /// Saved (or handed on to Goals & Plan): closing writes nothing more.
    @State private var finished = false
    @Environment(\.dynamicTypeSize) private var typeSize

    init(model: GoalSetupFlowModel) {
        _model = State(initialValue: model)
        _heightText = State(initialValue: model.form.heightCm.map(Fmt.amountField) ?? "")
        _weightText = State(initialValue: model.weightKg.map(Fmt.amountField) ?? "")
    }

    var body: some View {
        NavigationStack {
            form
                .navigationTitle("Set Your Goal")
                .inlineNavigationTitle()
                #if os(iOS)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
                #endif
        }
        // Mac: the big Height number isn't focused and selected on step 1 (`focusOnAppear: false`
        // alone didn't stop AppKit from focusing the sheet's first field).
        .ninaNoInitialFocus()
        .sheetFrame(minWidth: 520, minHeight: 600)
    }

    private var form: some View {
        Form {
            Section {
                backLink
                StepHeader(index: model.stepIndex, count: model.stepCount, title: model.page.title, note: nil,
                           info: model.page == .about ? GoalSetupInfo.formula : nil)
                Text(model.page.note)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .listRowBackground(Color.clear)
            switch model.page {
            case .about: aboutPage
            case .activity: activityPage
            case .goal: goalPage
            case .targets: targetsPage
            }
        }
        .formStyle(.grouped)
        .ninaListSurface()
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
        // A new step starts at its top.
        .id(model.page)
        .sheetActionBar(primary: primaryAction, secondary: secondaryAction, cancel: macCancel)
        .sensoryFeedback(NinaHaptic.selection, trigger: model.page)
    }

    /// "‹ Back: Your goal" on the last step, the mirror of "Next: Your targets" (its secondary
    /// button is Keep My Targets or Fine-tune).
    @ViewBuilder
    private var backLink: some View {
        if model.page == .targets, let previous = model.previous(before: model.page) {
            // An inline link, chevron and words together in Nina's accent – not a list row's
            // icon column with its own separator.
            Button {
                withAnimation(.snappy) { _ = model.goBack() }
            } label: {
                HStack(spacing: NinaSpace.xs) {
                    Image(systemName: "chevron.left")
                        .accessibilityHidden(true)
                    Text("Back: \(previous.title)")
                }
                .foregroundStyle(NinaColor.accent)
            }
            .font(.subheadline.weight(.semibold))
            .ninaLink()
            .listRowSeparator(.hidden)
        }
    }

    // MARK: 1. About you

    /// Female / Male / Skip: segmented, and at the accessibility sizes a row each with a ✓ – the
    /// segments keep their small text while everything around them grows.
    @ViewBuilder
    private var sexPicker: some View {
        let picker = Picker("Sex (for the formula)", selection: $model.form.sex) {
            ForEach(Sex.allCases) { (sex: Sex) in
                Text(GoalSetupInfo.sexTitle(sex)).tag(sex)
            }
        }
        if typeSize.isAccessibilitySize {
            picker
                .pickerStyle(.inline)
                .labelsHidden()
        } else {
            picker
                .pickerStyle(.segmented)
                .labelsHidden()
        }
    }

    @ViewBuilder
    private var aboutPage: some View {
        Section {
            sexPicker
        } header: {
            Text("Sex (for the formula)")
        } footer: {
            Text("Skip uses a value in between.")
        }
        .ninaRowSurface()
        Section("Born") {
            Picker("Born", selection: birthYear) {
                ForEach(model.birthYears, id: \.self) { (year: Int) in
                    Text(String(year)).tag(year)
                }
            }
            #if os(iOS)
            .pickerStyle(.wheel)
            .frame(maxHeight: 140)
            .labelsHidden()
            #else
            .pickerStyle(.menu)
            .labelsHidden()
            #endif
        }
        .ninaRowSurface()
        Section {
            BigNumberEntry(text: $heightText, unit: "cm", label: "Height in centimetres", step: 1, placeholder: "170",
                           isInvalid: model.problems(on: .about).contains(.heightOutOfRange), focusOnAppear: false) { delta in
                stepHeight(delta)
            }
            HealthHeightHint(heightCm: model.form.heightCm ?? 0)
        } header: {
            Text("Height")
        } footer: {
            problemText(for: [.heightOutOfRange])
        }
        .ninaRowSurface()
        Section {
            BigNumberEntry(text: $weightText, unit: "kg", label: "Weight in kilograms", step: 0.5, stepText: "0.5", placeholder: "70",
                           isInvalid: model.problems(on: .about).contains(.weightOutOfRange), focusOnAppear: false) { delta in
                stepWeight(delta)
            }
        } header: {
            Text("Weight")
        } footer: {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text(weightFooter)
                problemText(for: [.weightOutOfRange])
            }
        }
        .ninaRowSurface()
        .onChange(of: heightText) { _, text in
            model.form.heightCm = NumberText.parse(text).flatMap { $0 > 0 ? $0 : nil }
        }
        .onChange(of: weightText) { _, text in
            let typed = NumberText.parse(text).flatMap { $0 > 0 ? $0 : nil }
            if typed != model.weightKg { model.setWeight(typed) }
        }
    }

    private var birthYear: Binding<Int> {
        Binding(get: { model.shownBirthYear }, set: { model.form.birthYear = $0 })
    }

    /// Where the weight comes from – it is never saved here.
    private var weightFooter: String {
        switch model.weightSource {
        case .weighIn: return "Your latest weigh-in. Only for the calculation – weigh-ins stay your weight."
        case .health: return "From Apple Health. Only for the calculation – nothing is saved."
        case .typed, .none: return "Only for the calculation – log weigh-ins on Progress."
        }
    }

    private func stepHeight(_ delta: Double) {
        let next = min(GoalSetupFlowModel.heightRange.upperBound,
                       max(GoalSetupFlowModel.heightRange.lowerBound, (model.form.heightCm ?? 170) + delta))
        heightText = Fmt.amountField(next)
    }

    private func stepWeight(_ delta: Double) {
        let current = model.weightKg ?? 70
        let next = min(GoalSetupFlowModel.weightRange.upperBound,
                       max(GoalSetupFlowModel.weightRange.lowerBound, ((current + delta) * 2).rounded() / 2))
        weightText = Fmt.amountField(next)
    }

    // MARK: 2. How active

    private var activityPage: some View {
        Section {
            ForEach(ActivityLevel.allCases) { (level: ActivityLevel) in
                GoalSetupChoiceRow(title: level.title, detail: level.detail, isSelected: model.form.activity == level) {
                    model.form.activity = level
                }
            }
        } footer: {
            Text("Apple Health can add what you burn on top – Goals & Plan → Activity from Apple Health.")
        }
    }

    // MARK: 3. Your goal

    @ViewBuilder
    private var goalPage: some View {
        Section {
            ForEach(WeightGoal.allCases) { (goal: WeightGoal) in
                GoalSetupChoiceRow(title: goal.title, detail: GoalSetupInfo.goalDetail(goal), isSelected: model.form.goal == goal) {
                    withAnimation(.snappy) { model.setGoal(goal) }
                }
            }
        }
        if model.form.goal != .maintain {
            Section {
                ForEach(GoalSetupFlowModel.paceChoices(for: model.form.goal)) { (choice: GoalSetupFlowModel.PaceChoice) in
                    GoalSetupChoiceRow(title: choice.title, detail: choice.detail,
                                       isSelected: abs(model.form.ratePerWeek - choice.rate) < 1e-9) {
                        model.form.ratePerWeek = choice.rate
                    }
                }
                if !model.paceIsAChoice {
                    GoalSetupChoiceRow(title: "Your own pace",
                                       detail: "\(Fmt.number(model.form.ratePerWeek, decimals: 2)) kg a week – change it in Goals & Plan",
                                       isSelected: true) {}
                }
            } header: {
                Text("Pace")
            } footer: {
                if let caution = paceCaution { Text(caution) }
            }
            Section {
                GoalsNumberRow(title: "Target weight", value: targetWeight, unit: "kg", step: 0.5, range: GoalSetupFlowModel.weightRange,
                               decimals: 1, start: targetStart, placeholder: "Optional", canBeEmpty: true)
            } footer: {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    if let weeks = model.weeksToTarget {
                        Text("About \(weeks) \(weeks == 1 ? "week" : "weeks") at this pace.")
                    } else {
                        Text("Optional – Progress shows how far you are.")
                    }
                    problemText(for: [.targetWeightOutOfRange, .targetWeightWrongSide(model.form.goal), .paceOutOfRange])
                }
            }
            .ninaRowSurface()
        }
    }

    /// A calm word when the pace is fast for the weight (`CoachPlan.Phase.rateCaution`).
    private var paceCaution: String? {
        let rate = model.form.ratePerWeek
        return CoachPlan.Phase.rateCaution(goal: model.form.goal, rate: rate...rate,
                                           weightKg: model.weightKg ?? NinaSettings.fallbackWeightKg)
    }

    /// Empty = no target weight (stored as 0).
    private var targetWeight: Binding<Double?> {
        Binding<Double?>(get: { model.form.targetWeight > 0 ? model.form.targetWeight : nil },
                         set: { (value: Double?) in model.form.targetWeight = value ?? 0 })
    }

    /// − and + start 5 kg toward the goal.
    private var targetStart: Double {
        let weight = model.weightKg ?? NinaSettings.fallbackWeightKg
        return ((weight + (model.form.goal == .lose ? -5 : 5)) * 2).rounded() / 2
    }

    // MARK: 4. Your targets

    @ViewBuilder
    private var targetsPage: some View {
        if let plan = model.plan {
            Section {
                GoalsResultCard(title: "Your daily goal", detail: model.goalSummary, targets: plan.targets)
            } footer: {
                if model.hasOwnTargets {
                    Text("Your targets now: \(Fmt.energy(model.base.targets.energy)). Use these instead, or keep yours.")
                }
            }
            .ninaRowSurface()
            Section {
                Picker("Macro split", selection: split) {
                    ForEach(MacroSplit.presets) { (preset: MacroSplit) in
                        Text(GoalSetupInfo.splitTitle(preset)).tag(preset)
                    }
                }
                .pickerStyle(.menu)
            } footer: {
                Text("Protein / carbs / fat as % of the calories. Balanced suits most people.")
            }
            .ninaRowSurface()
            Section {
                DisclosureGroup("How it\u{2019}s calculated", isExpanded: $showsSteps) {
                    ForEach(Array(plan.steps.enumerated()), id: \.offset) { (item: (offset: Int, element: GoalStep)) in
                        GoalsStepRow(number: item.offset + 1, step: item.element)
                    }
                }
                if plan.hitFloor {
                    Label("Raised to a safe minimum – going lower needs medical guidance.", systemImage: "exclamationmark.triangle")
                        .font(NinaFont.note)
                        .foregroundStyle(NinaColor.outsideInk)
                }
            } footer: {
                Text("The standard method dietitians use (Mifflin–St Jeor). A starting point – after a few weeks, your weigh-ins tell.")
            }
            .ninaRowSurface()
        } else {
            Section {
                Label("Something from About you is missing.", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.secondary)
            }
            .ninaRowSurface()
        }
    }

    private var split: Binding<MacroSplit> {
        Binding<MacroSplit>(get: { model.split }, set: { (preset: MacroSplit) in model.form.splitID = preset.id })
    }

    // MARK: Problems

    /// The page's problems among `kinds`, in a quiet warning colour.
    @ViewBuilder
    private func problemText(for kinds: [GoalSetupFlowModel.Problem]) -> some View {
        let shown = model.problems(on: model.page).filter { kinds.contains($0) }
        if let first = shown.first {
            Label(first.message, systemImage: "exclamationmark.circle")
                .foregroundStyle(NinaColor.outsideInk)
        }
    }

    // MARK: Buttons

    private var primaryAction: SheetAction {
        if model.page == .targets {
            return SheetAction("Use These Targets", symbol: "checkmark", isDisabled: model.plan == nil, isDefault: true) {
                _ = save(useTargets: true)
            }
        }
        let next = model.next(after: model.page)?.title ?? ""
        return SheetAction("Next: \(next)", isDisabled: !model.problems(on: model.page).isEmpty, isDefault: true) {
            withAnimation(.snappy) { _ = model.goNext() }
        }
    }

    private var secondaryAction: SheetAction? {
        if model.page == .targets {
            if model.hasOwnTargets {
                return SheetAction("Keep My Targets") { _ = save(useTargets: false) }
            }
            return SheetAction("Fine-tune in Goals") { fineTune() }
        }
        guard model.page > .about else { return nil }
        return SheetAction("Back", symbol: "chevron.left") {
            withAnimation(.snappy) { _ = model.goBack() }
        }
    }

    private var macCancel: SheetAction? {
        #if os(macOS)
        return SheetAction("Cancel") { dismiss() }
        #else
        return nil
        #endif
    }

    // MARK: Saving

    /// Writes what changed (as Goals & Plan does: `GoalsForm.changes`), with "Goal set" and Undo,
    /// which writes back what those fields held before.
    @discardableResult
    private func save(useTargets: Bool, closes: Bool = true) -> Bool {
        guard !finished else { return false }
        let fields = model.changes(useTargets: useTargets)
        let saved = model.finalForm(useTargets: useTargets)
        let after = saved.stored
        let message = useTargets ? "Goal set: \(Fmt.energy(saved.targets.energy))" : "Goals saved"
        finished = true
        let app = self.app
        if fields.isEmpty {
            app.toasts.show(message, symbol: "target")
        } else {
            let before = GoalsForm.Stored(app.store.profile())
            app.updateSettings { profile in after.write(fields, to: profile) }
            app.toasts.show(message, symbol: "target") {
                app.updateSettings { profile in before.write(fields, to: profile) }
            }
        }
        if closes { dismiss() }
        return !fields.isEmpty
    }

    /// Saves these targets, then Goals & Plan opens to change any number.
    private func fineTune() {
        save(useTargets: true, closes: false)
        app.present(.goals)
    }
}

/// A choice as a row: title, one line under it, ✓ when chosen (the row tinted).
private struct GoalSetupChoiceRow: View {
    let title: String
    let detail: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: NinaSpace.m) {
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text(title)
                        .font(NinaFont.row.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: NinaSpace.s)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .symbolRenderingMode(isSelected ? SymbolRenderingMode.palette : SymbolRenderingMode.monochrome)
                    .foregroundStyle(isSelected ? Color.white : Color.secondary, NinaColor.actionFill)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, NinaSpace.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // The tint laid over Nina's card colour (a plain card when not chosen).
        .ninaRowSurface(isSelected ? NinaColor.accent.opacity(0.10) : nil)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// The flow's words.
enum GoalSetupInfo {
    static let formula = NinaInfo(
        "Why Nina asks",
        "The calories you use at rest depend on sex, age, height and weight (the Mifflin–St Jeor formula). Sex, birth "
            + "year and height are kept with your goals; the weight here is only for the calculation."
    )

    /// "Female", "Male", "Skip" (the segments have no room for "Prefer not to say").
    static func sexTitle(_ sex: Sex) -> String {
        sex == .unspecified ? "Skip" : sex.title
    }

    static func goalDetail(_ goal: WeightGoal) -> String {
        switch goal {
        case .lose: return "Eat a little less than you use"
        case .maintain: return "Eat about what you use"
        case .gain: return "Eat a little more – for muscle"
        }
    }

    /// "Balanced · 25/45/30".
    static func splitTitle(_ preset: MacroSplit) -> String {
        "\(preset.name) · \(percent(preset.protein))/\(percent(preset.carbs))/\(percent(preset.fat))"
    }

    private static func percent(_ share: Double) -> Int {
        Int((share * 100).rounded())
    }
}

extension AppModel {
    /// "Set your goal": with a running phase the plan owns goal, pace and targets – My Plan opens;
    /// otherwise the guided setup on its first open step.
    func openGoalSetup() {
        let settings = self.settings
        let running = settings.plan.activePhase(on: today) != nil
        present(running ? .plan : .goalSetup(start: nil))
    }

    /// After the first tour: the guided setup once on this device, while Today would still show
    /// its "Set your goal" card (starting targets or no body data, not put away).
    func offerGoalSetupIfNeeded() {
        let key = GoalSetupOffer.key
        let defaults = UserDefaults.standard
        guard !isSandbox, !launch.isDemo, !defaults.bool(forKey: key) else { return }
        let choice = defaults.string(forKey: TodayGoalCard.storageKey) ?? ""
        guard TodayGoalCard.reason(settings: settings, choice: choice, day: today, today: today, isSandbox: isSandbox) != nil else { return }
        Task { @MainActor [weak self] in
            // Once the tour is gone; something else that opened meanwhile (a CSV on the
            // clipboard) goes first, and the offer waits for the next tour.
            try? await Task.sleep(for: .milliseconds(900))
            guard let self, self.sheet == nil, self.tour == nil, self.tourModel == nil else { return }
            defaults.set(true, forKey: key)
            self.sheet = .goalSetup(start: nil)
        }
    }
}

/// "The guided setup was offered after the tour" (this device only, once).
enum GoalSetupOffer {
    static let key = "nina.goalSetup.offered"
}
