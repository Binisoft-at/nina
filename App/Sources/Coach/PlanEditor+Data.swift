import Foundation
import SwiftData
import NinaCore

/// The plan editor's reads, writes and display text (no SwiftUI). Every change reads the plan as
/// stored right now (`app.store.settings.plan`; `app.settings` follows a moment after each save),
/// changes one part (`PlanEdits`) and saves it with `app.updatePlan`, whose toast's Undo puts the
/// plan back as it was.
@MainActor
enum PlanEditorData {
    /// The plan as stored now.
    static func storedPlan(_ app: AppModel) -> CoachPlan { app.store.settings.plan }

    /// Saves `plan` when it differs from the stored one, with a toast whose Undo restores the plan before.
    @discardableResult
    static func save(_ plan: CoachPlan, app: AppModel, message: String, symbol: String = "checkmark.circle.fill") -> Bool {
        guard plan != storedPlan(app) else { return false }
        app.updatePlan(plan, message: message, symbol: symbol)
        return true
    }

    // MARK: Setting up and phases

    /// "Set Up My Plan": day types from the training days and one phase from today, following the
    /// goal. Returns the plan before and after (for "Turn on coach reminders?").
    @discardableResult
    static func setUp(app: AppModel) -> (before: CoachPlan, after: CoachPlan) {
        let before = storedPlan(app)
        let plan = PlanEdits.settingUp(before, from: app.settingsState, on: app.today)
        save(plan, app: app, message: "Plan set up – your first phase starts today", symbol: "sparkles")
        return (before: before, after: storedPlan(app))
    }

    static func deletePhase(_ id: String, app: AppModel) {
        var plan = storedPlan(app)
        guard let phase = plan.phase(id: id) else { return }
        plan.phases.removeAll { $0.id == id }
        save(plan, app: app, message: "Deleted \u{201C}\(phaseName(phase))\u{201D}", symbol: "trash.fill")
    }

    // MARK: Day types and targets

    /// Adds a day type and returns its id (nil with four day types already).
    static func addDayType(named name: String, app: AppModel) -> String? {
        guard let added = PlanEdits.addingDayType(named: name, to: storedPlan(app)) else { return nil }
        let label = added.plan.dayType(id: added.id).map(typeLabel) ?? "Day type"
        save(added.plan, app: app, message: "\(label) added", symbol: "plus.circle.fill")
        return added.id
    }

    /// Saves a day type; with `targetsChanged` also its targets in the active phase (nil = same as
    /// the baseline) as a revision from today.
    static func saveDayType(_ type: CoachPlan.DayType, targets: DailyTargets?, targetsChanged: Bool, app: AppModel) {
        var cleaned = type
        cleaned.name = type.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.name.isEmpty { cleaned.name = storedPlan(app).dayType(id: type.id)?.name ?? "Day" }
        cleaned.emoji = type.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.perWeek = max(0, min(7, type.perWeek))
        var plan = PlanEdits.updatingDayType(cleaned, in: storedPlan(app))
        if targetsChanged { plan = PlanEdits.settingTargets(targets, forType: type.id, in: plan, on: app.today) }
        save(plan, app: app, message: "\(typeLabel(cleaned)) saved")
    }

    /// Deletes a day type; checks that were only on its days are due every day again. Undo puts
    /// the whole plan back.
    static func deleteDayType(_ id: String, app: AppModel) {
        let stored = storedPlan(app)
        guard let type = stored.dayType(id: id) else { return }
        let plan = PlanEdits.deletingDayType(id, in: stored)
        let freed = stored.checks.filter { check in
            guard case .dayTypes(let ids) = check.days else { return false }
            return ids == [id]
        }
        var message = "Deleted \u{201C}\(type.name)\u{201D}"
        if freed.count == 1, let check = freed.first {
            message += " – \(check.name) is now every day"
        } else if freed.count > 1 {
            message += " – \(freed.count) checks are now every day"
        }
        save(plan, app: app, message: message, symbol: "trash.fill")
    }

    /// The baseline of the active phase (targets of days without their own) from today.
    static func saveBaseline(_ targets: DailyTargets, app: AppModel) {
        let plan = PlanEdits.settingBaseline(targets, in: storedPlan(app), on: app.today)
        save(plan, app: app, message: "Targets saved from today")
    }

    /// The calculator's targets for the active phase from today; every day type moves by the same calories.
    static func applyCalculated(_ targets: DailyTargets, app: AppModel) {
        let settings = app.settings
        let plan = PlanEdits.applyingCalculated(targets, to: storedPlan(app), on: app.today,
                                                weightKg: settings.bodyWeightKg ?? 0, fallback: settings.targets)
        save(plan, app: app, message: "Phase targets: \(Fmt.energy(targets.energy)) from today", symbol: "target")
    }

    /// The targets a day type or the baseline starts from when it gets its own.
    static func startingTargets(plan: CoachPlan, app: AppModel) -> DailyTargets {
        plan.revision(on: app.today)?.baseline ?? app.settings.legacyTargets(for: app.today)
    }

    // MARK: Checks

    static func addCheck(named name: String, app: AppModel) -> String {
        let added = PlanEdits.addingCheck(named: name, to: storedPlan(app))
        save(added.plan, app: app, message: "\(added.plan.check(id: added.id)?.name ?? "Check") added", symbol: "plus.circle.fill")
        return added.id
    }

    static func saveCheck(_ check: CoachPlan.Check, app: AppModel) {
        var cleaned = check
        cleaned.name = check.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.name.isEmpty { cleaned.name = storedPlan(app).check(id: check.id)?.name ?? "Check" }
        cleaned.emoji = check.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.dose = check.dose.trimmingCharacters(in: .whitespacesAndNewlines)
        save(PlanEdits.updatingCheck(cleaned, in: storedPlan(app)), app: app, message: "\(cleaned.name) saved")
    }

    static func deleteCheck(_ id: String, app: AppModel) {
        var plan = storedPlan(app)
        guard let check = plan.check(id: id) else { return }
        plan.checks.removeAll { $0.id == id }
        save(plan, app: app, message: "Deleted \u{201C}\(check.name)\u{201D}", symbol: "trash.fill")
    }

    // MARK: Measuring, adjustments, protein, long-term goal, notes

    static func saveRoutine(_ routine: CoachPlan.Routine, app: AppModel) {
        var plan = storedPlan(app)
        var cleaned = routine
        cleaned.thighMark = routine.thighMark.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.fullEveryWeeks = max(1, routine.fullEveryWeeks)
        cleaned.bodyFatEveryWeeks = max(1, routine.bodyFatEveryWeeks)
        plan.routine = cleaned
        save(plan, app: app, message: "Measuring saved", symbol: "ruler.fill")
    }

    static func saveAdjust(_ adjust: CoachPlan.Adjust, app: AppModel) {
        var plan = storedPlan(app)
        var cleaned = adjust.normalizingWindow
        cleaned.stepMax = max(adjust.stepMin, adjust.stepMax)
        plan.adjust = cleaned
        save(plan, app: app, message: "Adjustments saved")
    }

    static func saveProtein(_ protein: CoachPlan.Protein, app: AppModel) {
        var plan = storedPlan(app)
        var cleaned = protein
        if cleaned.mealMax > 0, cleaned.mealMax < cleaned.mealMin { cleaned.mealMax = cleaned.mealMin }
        plan.protein = cleaned
        save(plan, app: app, message: "Protein per meal saved")
    }

    /// Saves the long-term goal; a new weight or body-fat goal counts from today (`since`).
    static func saveLongTerm(_ goal: CoachPlan.LongTerm, app: AppModel) {
        var plan = storedPlan(app)
        var cleaned = goal
        cleaned.note = goal.note.trimmingCharacters(in: .whitespacesAndNewlines)
        plan.longTerm = cleaned.stamped(after: plan.longTerm, on: app.today)
        save(plan, app: app, message: "Long-term goal saved", symbol: "flag.checkered")
    }

    /// Deletes the note at `index` when it still reads `text` (it may have changed on another device).
    static func deleteNote(at index: Int, text: String, app: AppModel) {
        var plan = storedPlan(app)
        if plan.notes.indices.contains(index), plan.notes[index] == text {
            plan.notes.remove(at: index)
        } else if let found = plan.notes.firstIndex(of: text) {
            plan.notes.remove(at: found)
        } else {
            return
        }
        save(plan, app: app, message: "Note deleted", symbol: "trash.fill")
    }

    // MARK: Pausing

    static func pause(until end: DayKey?, reason: CoachPlan.PauseReason, app: AppModel) {
        let plan = PlanEdits.pausing(storedPlan(app), from: app.today, until: end, reason: reason)
        let until = end.map { " until \(Fmt.shortDay($0))" } ?? ""
        save(plan, app: app, message: "Coaching paused\(until)", symbol: "pause.circle.fill")
    }

    static func resume(app: AppModel) {
        let store = app.store
        let plan = PlanEdits.resuming(store.settings.plan, on: app.today, calendar: store.calendar)
        save(plan, app: app, message: "Coaching resumed", symbol: "play.circle.fill")
    }

    // MARK: Export and "Copy for my AI"

    /// "Include Apple Health weights" (iPhone and iPad, this device only, off by default; the
    /// plan editor's and the check-in's `@AppStorage("nina.coach.copyIncludesHealth")`): whether
    /// Export, Copy Export, Copy for My AI and the import's prompts carry weights from Apple Health.
    /// Always off on the Mac, which has no Apple Health.
    static var includesHealth: Bool {
        #if os(iOS)
        UserDefaults.standard.bool(forKey: "nina.coach.copyIncludesHealth")
        #else
        false
        #endif
    }

    /// The goals & settings file with the whole plan (Import & Export writes the same). Its
    /// weight is the latest weigh-in typed in Nina; Apple Health's only with `includeHealth`.
    static func exportText(app: AppModel, includeHealth: Bool) -> String {
        SettingsCSV.export(app.exportSettingsState(includeHealth: includeHealth), today: app.today)
    }

    /// "Copy for my AI": the plan, the last four weeks and the body numbers. Weigh-ins from Apple
    /// Health (and a Health weight in the settings) only with `includeHealth`.
    static func aiText(app: AppModel, includeHealth: Bool) -> String {
        let store = app.store
        let calendar = store.calendar
        let today = app.today
        let start = CoachCopy.firstDay(today: today, calendar: calendar)
        let weights = store.weights()
        var readings = weights.map(\.reading)
        if includeHealth { readings += app.healthWeightReadings }
        let state = app.exportSettingsState(includeHealth: includeHealth)
        let measurements = store.measurements()
        let bodyFat = (measurements.compactMap(\.bodyFatReading) + weights.compactMap(\.bodyFatReading)).sorted { $0.day < $1.day }
        // "Log is incomplete" as the coach reads it: the newest mark of each day wins, so a day
        // marked complete again on another device stays complete.
        let incomplete = store.incompleteDays(from: start, through: today)
        let input = CoachCopy.Input(
            today: today, state: state, readings: readings, includeHealth: includeHealth,
            totals: CoachContext.totals(store: store, from: start, through: today), dayTypeMarks: store.dayTypeMarks(),
            doneChecks: store.doneChecks(from: start, through: today), incompleteDays: incomplete,
            tape: measurements.compactMap(\.tapeRecord), bodyFat: bodyFat, checkIns: store.checkIns(),
            currentSettings: SettingsCSV.export(state, today: today), appName: AppInfo.name,
            navyFormula: PhaseBodyFat.formula(sex: state.sex))
        return CoachCopy.text(input, calendar: calendar)
    }

    // MARK: Display text

    static func phaseName(_ phase: CoachPlan.Phase) -> String {
        phase.name.isEmpty ? CoachPlan.Phase.defaultName(for: phase.goal) : phase.name
    }

    /// "Current · week 2 of 21", "Ready to start", "Planned", "Done". The phase you're in is
    /// "Current", not "Running": next to Gym and Tennis days that read as the sport.
    static func phaseStatus(_ phase: CoachPlan.Phase, plan: CoachPlan, today: DayKey) -> String {
        if plan.activePhase(on: today)?.id == phase.id {
            guard let week = phase.weekText(on: today) else { return "Current" }
            return "Current · " + week
        }
        if phase.status == .done { return "Done" }
        if phase.isStarted { return "Ended" }
        if let start = phase.start, start <= today { return "Ready to start" }
        return "Planned"
    }

    /// The phase you're in as one line, the same in Goals & Plan and on the Plan tab: "Lean gain ·
    /// week 4 of 15", without weeks "Lean gain · current".
    static func activeLine(_ phase: CoachPlan.Phase, plan: CoachPlan, today: DayKey) -> String {
        let status = phaseStatus(phase, plan: plan, today: today)
        let prefix = "Current · "
        let detail = status.hasPrefix(prefix) ? String(status.dropFirst(prefix.count)) : status.lowercased()
        return "\(phaseName(phase)) · \(detail)"
    }

    /// "3 Mar – ~30 Jun · Gain weight 0.15–0.25 kg a week".
    static func phaseDetail(_ phase: CoachPlan.Phase) -> String {
        var parts: [String] = []
        let start = phase.start.map { (phase.startApprox ? "~" : "") + Fmt.shortDay($0) }
        let end = phase.end.map { (phase.endApprox ? "~" : "") + Fmt.shortDay($0) }
        if let start, let end {
            parts.append("\(start) – \(end)")
        } else if let start {
            parts.append("From \(start)")
        } else if let end {
            parts.append("Until \(end)")
        } else {
            parts.append("No dates yet")
        }
        let range = phase.rateRange
        if phase.goal != .maintain, range.upperBound > 0 {
            let low = Fmt.number(range.lowerBound, decimals: 2), high = Fmt.number(range.upperBound, decimals: 2)
            parts.append("\(phase.goal.title) \(low == high ? low : "\(low)–\(high)") kg a week")
        } else {
            parts.append(phase.goal.title)
        }
        return parts.joined(separator: " · ")
    }

    /// "🏋️ Gym", or the name alone.
    static func typeLabel(_ type: CoachPlan.DayType) -> String {
        let emoji = type.emoji.isEmpty ? CoachPlan.DayType.suggestedEmoji(for: type.name) : type.emoji
        return [emoji, type.name].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "Mon, Wed, Fri", "2 per week", "All other days".
    static func scheduleText(_ type: CoachPlan.DayType) -> String {
        switch type.schedule {
        case .fixed: type.weekdays.isEmpty ? "No weekdays yet" : type.weekdays.summary
        case .flexible: type.perWeek > 0 ? "Flexible · \(type.perWeek) per week" : "Flexible"
        case .default: "All other days"
        }
    }

    /// "2,400 kcal · 150 g P · 280 g C · 75 g F".
    static func targetsLine(_ targets: DailyTargets) -> String {
        "\(Fmt.energy(targets.energy)) · \(Fmt.number(targets.protein)) g P · \(Fmt.number(targets.carbs)) g C · "
            + "\(Fmt.number(targets.fat)) g F"
    }

    /// The day type's targets in the active phase on `day`, or how it gets them.
    static func typeTargetsText(_ type: CoachPlan.DayType, plan: CoachPlan, day: DayKey) -> String {
        guard let revision = plan.revision(on: day) else { return "No phase running" }
        if let own = revision.byType[type.id] { return Fmt.energy(own.energy) }
        if let baseline = revision.baseline { return "\(Fmt.energy(baseline.energy)) (baseline)" }
        return "Your daily targets"
    }

    /// The live line under the day types ("Week avg 2,486 kcal") and the plan's warnings: the
    /// planned week against the phase's baseline, and macros that don't add up to the calories.
    static func weekLines(plan: CoachPlan, day: DayKey) -> (line: String?, warnings: [String]) {
        guard let revision = plan.revision(on: day) else { return (nil, []) }
        var warnings: [String] = []
        if let warning = plan.weekAverageWarning(revision) { warnings.append(warning) }
        if let baseline = revision.baseline, let warning = CoachPlan.macroWarning(baseline) {
            warnings.append("Baseline: \(warning)")
        }
        for type in plan.dayTypes {
            if let own = revision.byType[type.id], let warning = CoachPlan.macroWarning(own) {
                warnings.append("\(type.name): \(warning)")
            }
        }
        let line = plan.plannedWeekAverage(revision).map { "Week avg \(Fmt.energy($0))" }
        return (line, warnings)
    }

    /// "3–5 g · with Breakfast · every day · optional".
    static func checkDetail(_ check: CoachPlan.Check, plan: CoachPlan, settings: NinaSettings) -> String {
        var parts: [String] = []
        if !check.dose.isEmpty { parts.append(check.dose) }
        switch check.timing {
        case .anytime: parts.append("Anytime")
        case .meal(let id): parts.append("With \(settings.meal(id).name)")
        case .time(let minutes): parts.append("At \(Fmt.clock(minutes))")
        }
        switch check.days {
        case .daily: parts.append("every day")
        case .weekdays(let days): parts.append(days.summary)
        case .dayTypes(let ids): parts.append(ids.map { plan.dayType(id: $0)?.name ?? $0 }.joined(separator: ", ") + " days")
        }
        if check.isOptional { parts.append("optional") }
        if check.remind { parts.append("reminder") }
        return parts.joined(separator: " · ")
    }

    static func routineSummary(_ routine: CoachPlan.Routine) -> String {
        let weekly = routine.weeklySites.isEmpty ? "No weekly sites" : routine.weeklySites.map(\.title).joined(separator: ", ") + " weekly"
        return "\(weekly) · full set \(everyWeeks(routine.fullEveryWeeks))"
    }

    /// "every week", "every 4 weeks".
    static func everyWeeks(_ weeks: Int) -> String {
        weeks == 1 ? "every week" : "every \(weeks) weeks"
    }

    /// "1 meal", "4 meals".
    static func meals(_ count: Int) -> String {
        count == 1 ? "1 meal" : "\(count) meals"
    }

    /// Why deleting a started phase asks first: "Its targets since 3 Sep go too – past days will
    /// be judged by your general targets."
    static func deleteMessage(for phase: CoachPlan.Phase?) -> String {
        let since = phase?.start.map { " since \(Fmt.shortDay($0))" } ?? ""
        return "Its targets\(since) go too – past days will be judged by your general targets. Undo or My Plan → Earlier Versions brings it back."
    }

    static func adjustSummary(_ adjust: CoachPlan.Adjust) -> String {
        "\(Fmt.number(adjust.stepMin))–\(Fmt.number(adjust.stepMax)) kcal after \(adjust.windowMinDays)–\(adjust.windowMaxDays) days"
    }

    static func proteinSummary(_ protein: CoachPlan.Protein, settings: NinaSettings) -> String {
        let count = protein.effectiveCount(mealSlots: settings.meals.count)
        guard protein.mealMin > 0 else { return "Automatic · \(meals(count))" }
        let range = protein.mealMax > protein.mealMin ? "\(Fmt.number(protein.mealMin))–\(Fmt.number(protein.mealMax)) g" : "\(Fmt.number(protein.mealMin)) g"
        return "\(range) · \(meals(count))"
    }

    static func longTermSummary(_ goal: CoachPlan.LongTerm) -> String {
        var parts: [String] = []
        if goal.weightKg > 0 { parts.append(Fmt.kilograms(goal.weightKg)) }
        if goal.bodyFat > 0 { parts.append("\(Fmt.number(goal.bodyFat, decimals: 1)) %") }
        if goal.waistCm > 0 { parts.append("waist \(Fmt.number(goal.waistCm, decimals: 1)) cm") }
        return parts.isEmpty ? "Not set" : parts.joined(separator: " · ")
    }

    /// "Holiday · until 12 Feb", "Sick · until you resume".
    static func pauseText(_ pause: CoachPlan.Pause) -> String {
        "\(reasonTitle(pause.reason)) · " + (pause.end.map { "until \(Fmt.shortDay($0))" } ?? "until you resume")
    }

    static func reasonTitle(_ reason: CoachPlan.PauseReason) -> String {
        switch reason {
        case .holiday: "Holiday"
        case .sick: "Ill"
        case .other: "Other"
        }
    }

    /// Protein of today's targets per kg body weight (and lean mass once a body-fat value exists):
    /// "160 g a day = 2.0 g/kg · 2.5 g/kg lean mass".
    static func proteinRatio(app: AppModel) -> String? {
        let settings = app.settings
        guard let weight = settings.bodyWeightKg else { return nil }
        let grams = settings.targets(for: app.today).protein
        let latest = app.store.bodyFatReadings().last
        guard let ratio = ProteinMeals.ratio(grams: grams, weightKg: weight, leanKg: latest?.leanKg, bodyFat: latest?.bodyFat) else { return nil }
        return "\(Fmt.number(grams)) g a day = \(ratio.text)"
    }
}

/// The plan editor's footers that name a gesture: tap and swipe on iPhone and iPad, click and
/// right-click on the Mac.
enum PlanEditorWording {
    static var phasesFooter: String {
        #if os(macOS)
        "Nothing switches by itself: a phase starts when you click Start on its card. Right-click a phase to delete it."
        #else
        "Nothing switches by itself: a phase starts when you tap Start on its card. Swipe a phase to delete it."
        #endif
    }

    static var notesFooter: String {
        #if os(macOS)
        "Advice from your plan that isn't a setting. Right-click a note to delete it."
        #else
        "Advice from your plan that isn't a setting. Swipe a note to delete it."
        #endif
    }

    static var flexibleFooter: String {
        #if os(macOS)
        "You pick it on the day: click the day-type chip on Today, or right-click a day in the week strip. The number per week is a hint, never a nag."
        #else
        "You pick it on the day: tap the day-type chip on Today, or touch and hold a day in the week strip. The number per week is a hint, never a nag."
        #endif
    }
}

extension AppModel {
    /// The settings as an export or a prompt writes them: like `settingsState`, but the weight is
    /// the latest weigh-in typed in Nina, and Apple Health's latest weight only with
    /// `includeHealth`. (The import still compares with `settingsState`.)
    func exportSettingsState(includeHealth: Bool) -> SettingsState {
        var state = settingsState
        state.weightKg = store.weights().last?.kilograms ?? (includeHealth ? health.latestWeight ?? 0 : 0)
        return state
    }
}
