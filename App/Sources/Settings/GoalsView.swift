import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// Goals & Plan: a prominent link to the plan editor, the calculator with every step explained,
/// your targets, training days and priorities. With a running phase the goal, pace and targets
/// come from the plan: the calculator's result goes to the phase ("Use for This Phase"), and
/// saving leaves the plan's mirrored profile fields alone.
///
/// Saving (`GoalsForm`): only the fields that were changed are written – on Save or Done, when the
/// page closes (a sheet swiped down too), and before My Plan opens – each time with "Goals saved"
/// and Undo. An unchanged visit writes nothing, and fields left alone follow what another device,
/// an Undo or the plan editor changes while the page is open. Every number can be typed.
struct GoalsView: View {
    let showsDone: Bool
    /// The "My Plan" link at the top (off when the plan editor opens this page).
    let showsPlanLink: Bool
    /// The page title (default: "Goals & Plan", or "Body & Calculator" without the plan link).
    let title: String?
    /// In the Mac Settings window the Save button sits under the page: a toolbar button there would
    /// show up among the tabs.
    let inSettingsWindow: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    /// What the page shows and edits.
    @State private var form = GoalsForm()
    /// The stored values the page last read: what counts as a change, and what untouched fields follow.
    @State private var base = GoalsForm()
    /// The calculator's weight (not saved – weigh-ins are the weight).
    @State private var weight = NinaSettings.fallbackWeightKg
    /// The running phase when the page was read: goal, pace and targets then come from the plan.
    @State private var phase: CoachPlan.Phase?
    @State private var showPlan = false
    @State private var loaded = false

    init(showsDone: Bool, showsPlanLink: Bool = true, title: String? = nil, inSettingsWindow: Bool = false) {
        self.showsDone = showsDone
        self.showsPlanLink = showsPlanLink
        self.title = title
        self.inSettingsWindow = inSettingsWindow
    }

    private var split: MacroSplit {
        MacroSplit.presets.first { $0.id == form.splitID } ?? .balanced
    }

    private var profile: BodyProfile {
        BodyProfile(sex: form.sex, age: GoalCalculator.age(birthYear: form.birthYear ?? 1990), heightCm: form.heightCm ?? 172,
                    weightKg: weight, activity: form.activity, goal: form.goal, ratePerWeek: form.ratePerWeek)
    }

    private var plan: GoalPlan { GoalCalculator.plan(profile, split: split) }

    /// What a save would write now.
    private var changes: [GoalsForm.Field] {
        form.changes(since: base, followsPlan: phase != nil)
    }

    var body: some View {
        sections
            .formStyle(.grouped)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title ?? (showsPlanLink ? "Goals & Plan" : "Body & Calculator"))
            .toolbar { saveToolbar }
            .safeAreaInset(edge: .bottom) {
                if inSettingsWindow {
                    SettingsSaveBar(isEnabled: !changes.isEmpty) { save() }
                }
            }
            .background { escapeSaves }
            .navigationDestination(isPresented: $showPlan) {
                PlanEditorView(showsDone: false)
            }
            // Read on every appearance (the plan editor pushed from here can change the plan and the
            // body data) and whenever the settings change elsewhere; edited fields stay as typed.
            .onAppear(perform: load)
            .onChange(of: app.settings) { _, _ in load() }
            // Leaving saves – also a sheet swiped down or the Settings window closed.
            .onDisappear { save() }
            // In the Mac Settings window its toasts show here (in a sheet, the sheet shows them).
            .ownToasts(app.toasts)
    }

    private var sections: some View {
        Form {
            if showsPlanLink {
                planSection
            }
            calculateSection
            stepsSection
            if phase == nil {
                targetsSection
                trainingSection
            }
            focusSection
            #if os(iOS)
            activitySection
            #endif
        }
    }

    @ToolbarContentBuilder
    private var saveToolbar: some ToolbarContent {
        if !inSettingsWindow {
            ToolbarItem(placement: .confirmationAction) {
                if showsDone {
                    Button("Done") {
                        save()
                        dismiss()
                    }
                } else {
                    // Greyed out while there is nothing to save, so a tap that did something shows.
                    Button("Save") { save() }
                        .disabled(changes.isEmpty)
                }
            }
        }
    }

    /// Mac sheet: Esc saves and closes, like Done (a sheet closes on Esc only through a button).
    @ViewBuilder
    private var escapeSaves: some View {
        #if os(macOS)
        if showsDone {
            Button("Save and Close") {
                save()
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
        #endif
    }

    // MARK: Sections

    private var planSection: some View {
        Section {
            Button {
                save()
                showPlan = true
            } label: {
                GoalsPlanLink(detail: planDetail)
            }
            .buttonStyle(.plain)
        } footer: {
            Text("Phases with dates, day types with their own calories, daily checks, measuring and a weekly check-in. Set it up here or import it from your AI.")
        }
    }

    private var planDetail: String {
        let coach = app.settings.plan
        guard coach.isSetUp else { return "Not set up yet" }
        if let running = coach.activePhase(on: app.today) {
            return "\(PlanEditorData.phaseName(running)) · \(PlanEditorData.phaseStatus(running, plan: coach, today: app.today).lowercased())"
        }
        let phases = coach.phases.count, types = coach.dayTypes.count
        return "\(phases) \(phases == 1 ? "phase" : "phases") · \(types) day \(types == 1 ? "type" : "types")"
    }

    private var calculateSection: some View {
        Section {
            Picker("Sex (for the formula)", selection: $form.sex) {
                ForEach(Sex.allCases) { Text($0.title).tag($0) }
            }
            GoalsBodyRows(form: $form, weight: $weight)
            Picker("Activity", selection: $form.activity) {
                ForEach(ActivityLevel.allCases) { level in
                    VStack(alignment: .leading) {
                        Text(level.title)
                        Text(level.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(level)
                }
            }
            goalRows
            SettingsInfoRow("Macro split", info: SettingsInfo.macroSplit) {
                Picker("Macro split", selection: splitValue) {
                    ForEach(MacroSplit.presets) { preset in
                        Text(Self.splitTitle(preset)).tag(preset)
                    }
                }
            }
        } header: {
            Text("Calculate for me")
        } footer: {
            Text(calculateFooter)
        }
    }

    @ViewBuilder
    private var goalRows: some View {
        if let phase {
            LabeledContent("Goal and pace", value: phaseGoalText(phase))
        } else {
            Picker("Goal", selection: $form.goal) {
                ForEach(WeightGoal.allCases) { Text($0.title).tag($0) }
            }
            if form.goal != .maintain {
                Stepper(paceTitle, value: paceValue, in: GoalsForm.paceRange, step: 0.05)
                Text(paceNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                GoalsNumberRow(title: "Target weight", value: targetWeightValue, unit: "kg", step: 0.5, range: 30...250,
                               decimals: 1, start: (weight * 2).rounded() / 2, placeholder: "Optional", canBeEmpty: true)
            }
        }
    }

    private var stepsSection: some View {
        Section {
            ForEach(plan.steps) { step in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(step.title).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(Fmt.number(step.value)) \(step.unit)").monospacedDigit()
                    }
                    Text(step.formula).font(.caption).foregroundStyle(.secondary)
                }
            }
            if plan.hitFloor {
                Label("Raised to a safe minimum – going lower needs medical guidance.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Button(action: useCalculatedTargets) {
                // An explicit white icon: in a form row the label's icon takes the accent colour,
                // which disappears on the green button.
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                    Text(phase == nil ? "Use These Targets" : "Use for This Phase")
                }
                .foregroundStyle(.white)
            }
            .primaryActionStyle()
        } header: {
            Text("How it's calculated")
        } footer: {
            if phase != nil {
                Text("From today, as your phase's baseline. Every day type moves by the same calories, so the differences between them stay.")
            }
        }
    }

    private var targetsSection: some View {
        Section {
            GoalsTargetRows(targets: $form.targets)
            Text("Your split: \(form.targets.split.percentText) % of calories from protein / carbs / fat.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("Your daily targets")
        } footer: {
            Text("Type any number or use − and + – the calculator is just a starting point.")
        }
    }

    private var trainingSection: some View {
        Section {
            Toggle("Different targets on training days", isOn: $form.trainingOn)
            if form.trainingOn {
                PlanEditorWeekdayChips(days: $form.trainingDays)
                GoalsNumberRow(title: "Extra on these days", value: trainingExtraValue, unit: "kcal", step: 50,
                               range: GoalsForm.trainingExtraRange, start: 300)
            }
        } header: {
            Text("Training days")
        } footer: {
            Text("On these weekdays your calories go up and the extra comes 70 % from carbs, 30 % from protein. A plan's day types (My Plan) replace this.")
        }
    }

    private var focusSection: some View {
        Section {
            GoalsFocusRows(focus: $form.focus)
        } header: {
            Text("Shown first (your priorities)")
        } footer: {
            Text("Up to four nutrients, in this order, on Today, the watch and the widgets.")
        }
    }

    #if os(iOS)
    /// The same choice as Settings → Apple Health → Add to my budget, shown here only while Nina
    /// reads active energy (else it would do nothing); otherwise a way there.
    @ViewBuilder
    private var activitySection: some View {
        if app.health.isOn(.activity) {
            Section {
                SettingsInfoRow("Add to my budget", info: SettingsInfo.activeEnergy) {
                    Picker("Add to my budget", selection: $form.activityShare) {
                        Text("Nothing").tag(0.0)
                        Text("Half").tag(0.5)
                        Text("All").tag(1.0)
                    }
                }
            } header: {
                Text("Activity from Apple Health")
            } footer: {
                Text("Watches tend to overestimate burned calories, so adding half is the usual choice.")
            }
        } else if app.health.isAvailable || app.health.isDemo {
            Section {
                NavigationLink {
                    HealthSettingsView()
                } label: {
                    Label("Add Burned Calories from Apple Health", systemImage: "flame")
                }
            } footer: {
                Text("Turn on Active energy there to add what you burn to your budget.")
            }
        }
    }
    #endif

    /// "Balanced · 25/45/30" (% of calories from protein / carbs / fat).
    private static func splitTitle(_ preset: MacroSplit) -> String {
        "\(preset.name) · \(Int(preset.protein * 100))/\(Int(preset.carbs * 100))/\(Int(preset.fat * 100))"
    }

    // MARK: Bindings and texts

    private var splitValue: Binding<MacroSplit> {
        Binding<MacroSplit>(get: { split }, set: { (preset: MacroSplit) in form.splitID = preset.id })
    }

    /// 0.05–1.0 kg a week in 0.05 steps.
    private var paceValue: Binding<Double> {
        Binding<Double>(get: { form.ratePerWeek }, set: { (value: Double) in
            form.ratePerWeek = min(GoalsForm.paceRange.upperBound, max(GoalsForm.paceRange.lowerBound, (value * 20).rounded() / 20))
        })
    }

    /// Empty = no target weight (stored as 0).
    private var targetWeightValue: Binding<Double?> {
        Binding<Double?>(get: { form.targetWeight > 0 ? form.targetWeight : nil }, set: { (value: Double?) in
            form.targetWeight = value ?? 0
        })
    }

    private var trainingExtraValue: Binding<Double?> {
        Binding<Double?>(get: { form.trainingExtra }, set: { (value: Double?) in
            if let value { form.trainingExtra = value }
        })
    }

    private var calculateFooter: String {
        var text = "The standard method dietitians use (Mifflin–St Jeor). Every step with your numbers below."
        if phase != nil {
            text += " Goal and pace come from your running phase – change them in My Plan."
        }
        if form.birthYear == nil || form.heightCm == nil {
            text += "\n\nHeight and birth year are needed for the tape estimate, FFMI and the calorie formula."
        }
        return text
    }

    private var paceTitle: String { "Pace \(Fmt.number(form.ratePerWeek, decimals: 2)) kg a week" }

    /// "0.31 % of your weight a week · Slow (lean) gain", plus a calm caution when it's fast. The
    /// percentage uses the 7-day average (spec F2), else the weight above.
    private var paceNote: String {
        let bodyWeight: Double = app.settings.bodyWeightKg ?? weight
        let rate = form.ratePerWeek
        var parts: [String] = []
        if let percent = WeightSignal.percent(rate, of: bodyWeight) {
            parts.append("\(Fmt.number(percent, decimals: 2)) % of your weight a week")
        }
        if let label = CoachPlan.Phase.rateLabel(goal: form.goal, rate: rate...rate) { parts.append(label) }
        var text = parts.joined(separator: " · ")
        if let caution = CoachPlan.Phase.rateCaution(goal: form.goal, rate: rate...rate, weightKg: bodyWeight) {
            text += text.isEmpty ? caution : "\n" + caution
        }
        return text
    }

    private func phaseGoalText(_ phase: CoachPlan.Phase) -> String {
        let range = phase.rateRange
        var text = "\(phase.goal.title)"
        if phase.goal != .maintain, range.upperBound > 0 {
            let low = Fmt.number(range.lowerBound, decimals: 2), high = Fmt.number(range.upperBound, decimals: 2)
            text += " · \(low == high ? low : "\(low)–\(high)") kg a week"
        }
        return text
    }

    // MARK: Loading and saving

    /// Reads the stored values. The first time they fill the page; later, fields the person hasn't
    /// touched take them and edited ones stay.
    private func load() {
        let store = app.store
        let settings = store.settings
        let current = settings.plan.activePhase(on: app.today)
        let stored = GoalsForm(stored: GoalsForm.Stored(store.profile()), phase: current)
        if loaded {
            form = form.following(stored, base: base)
        } else {
            form = stored
            weight = store.weights().last?.kilograms ?? app.health.latestWeight ?? app.settings.body.weightKg
        }
        base = stored
        phase = current
        loaded = true
    }

    private func useCalculatedTargets() {
        let calculated = plan.targets
        guard phase == nil else {
            // The body data first; the phase's change has its own toast with Undo.
            save(showsToast: false)
            PlanEditorData.applyCalculated(calculated, app: app)
            return
        }
        form.targets = calculated
        let message = "Goal set: \(Fmt.energy(calculated.energy))"
        if !save(message: message, symbol: "target") {
            app.toasts.show(message, symbol: "target")
        }
    }

    /// Writes the changed fields (nothing when nothing changed) and offers Undo, which writes back
    /// what those fields held before. With a running phase the goal, pace, target weight and
    /// targets belong to the plan and are never written here. Returns whether anything was saved.
    @discardableResult
    private func save(message: String = "Goals saved", symbol: String = "checkmark.circle.fill", showsToast: Bool = true) -> Bool {
        guard loaded else { return false }
        let fields = changes
        guard !fields.isEmpty else { return false }
        let store = app.store
        let before = GoalsForm.Stored(store.profile())
        let after = form.stored
        app.updateSettings { profile in after.write(fields, to: profile) }
        base = form
        guard showsToast else { return true }
        let app = self.app
        app.toasts.show(message, symbol: symbol) {
            app.updateSettings { profile in before.write(fields, to: profile) }
        }
        return true
    }
}

extension GoalsForm.Stored {
    /// The profile's values (the defaults without a profile yet).
    init(_ profile: NinaProfile?) {
        self.init()
        guard let profile else { return }
        sex = profile.sex
        birthYear = profile.birthYear
        heightCm = profile.heightCm
        activity = profile.activity
        macroSplit = profile.macroSplit
        focusNutrients = profile.focusNutrients
        activityBonusShare = profile.activityBonusShare
        goal = profile.goal
        ratePerWeek = profile.ratePerWeek
        targets = profile.targets
        trainingTargets = profile.trainingTargets
        trainingDays = profile.trainingDays
        targetWeight = profile.targetWeight
    }

    /// Writes these values of `fields` – and nothing else – into the profile.
    func write(_ fields: [GoalsForm.Field], to profile: NinaProfile) {
        for field in fields {
            switch field {
            case .sex: profile.sex = sex
            case .birthYear: profile.birthYear = birthYear
            case .height: profile.heightCm = heightCm
            case .activity: profile.activity = activity
            case .split: profile.macroSplit = macroSplit
            case .focus: profile.focusNutrients = focusNutrients
            case .activityShare: profile.activityBonusShare = activityBonusShare
            case .goal: profile.goal = goal
            case .pace: profile.ratePerWeek = ratePerWeek
            case .targets: profile.targets = targets
            case .training:
                profile.trainingTargets = trainingTargets
                profile.trainingDays = trainingDays
            case .targetWeight: profile.targetWeight = targetWeight
            }
        }
    }
}

/// The prominent "My Plan" link at the top of Goals & Plan.
private struct GoalsPlanLink: View {
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.title2)
                .foregroundStyle(Brand.accent)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("My Plan")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}
