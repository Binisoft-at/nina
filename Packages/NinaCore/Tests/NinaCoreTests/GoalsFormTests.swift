import Foundation
import Testing
@testable import NinaCore

/// Settings → Goals & Plan: only what the person changed is written, untouched fields follow
/// changes from elsewhere, and the Undo of a save restores exactly what was stored.
@Suite("Goals page")
struct GoalsFormTests {
    /// A made-up stored profile: body data set, training days on with an imported split that the
    /// page's 70/30 rule would not produce.
    static var stored: GoalsForm.Stored {
        var values = GoalsForm.Stored()
        values.sex = "female"
        values.birthYear = 1991
        values.heightCm = 168
        values.activity = "moderate"
        values.macroSplit = "highProtein"
        values.focusNutrients = "protein,fiber"
        values.activityBonusShare = 0.5
        values.goal = "lose"
        values.ratePerWeek = 0.3
        values.targets = DailyTargets(energy: 2100, protein: 140, carbs: 210, fat: 70).encoded
        values.trainingTargets = DailyTargets(energy: 2400, protein: 150, carbs: 280, fat: 70).encoded
        values.trainingDays = "2,4"
        values.targetWeight = 74
        return values
    }

    @Test func readsTheStoredProfile() {
        let form = GoalsForm(stored: Self.stored)
        #expect(form.sex == .female && form.birthYear == 1991 && form.heightCm == 168)
        #expect(form.activity == .moderate && form.splitID == "highProtein")
        #expect(form.focus == [.protein, .fiber] && form.activityShare == 0.5)
        #expect(form.goal == .lose && form.ratePerWeek == 0.3 && form.targetWeight == 74)
        #expect(form.trainingOn && form.trainingDays == Weekdays([2, 4]) && form.trainingExtra == 300)
    }

    @Test func unsetValuesAndDefaults() {
        let form = GoalsForm(stored: GoalsForm.Stored())
        #expect(form.birthYear == nil && form.heightCm == nil)
        #expect(form.focus == GoalsForm.defaultFocus && form.targets == .standard)
        #expect(!form.trainingOn && form.trainingDays == GoalsForm.defaultTrainingDays && form.trainingExtra == 300)
        var odd = GoalsForm.Stored()
        odd.macroSplit = "unknown"
        odd.focusNutrients = ""
        odd.ratePerWeek = 0
        odd.sex = "?"
        let read = GoalsForm(stored: odd)
        #expect(read.splitID == MacroSplit.balanced.id && read.focus == GoalsForm.defaultFocus)
        #expect(read.ratePerWeek == 0.5 && read.sex == .unspecified)
        #expect(GoalsForm.pace(3) == 1 && GoalsForm.pace(0.01) == 0.05)
    }

    @Test func aRunningPhaseGivesGoalPaceAndTargetWeight() {
        let phase = CoachPlan.Phase(id: "p", goal: .gain, rateMin: 0.1, rateMax: 0.2, targetWeight: 78)
        let form = GoalsForm(stored: Self.stored, phase: phase)
        #expect(form.goal == .gain && abs(form.ratePerWeek - 0.15) < 1e-9 && form.targetWeight == 78)
    }

    @Test func anUntouchedPageWritesNothing() {
        let base = GoalsForm(stored: Self.stored)
        #expect(base.changes(since: base, followsPlan: false).isEmpty)
        // Reading the same values again changes nothing either (no save on every visit).
        #expect(GoalsForm(stored: Self.stored).changes(since: base, followsPlan: true).isEmpty)
    }

    @Test func onlyTheChangedFieldsAreWritten() {
        let base = GoalsForm(stored: Self.stored)
        var form = base
        form.heightCm = 170
        form.focus = [.fiber]
        #expect(form.changes(since: base, followsPlan: false) == [.height, .focus])
        // Writing them keeps every other stored value exactly, the imported training split too.
        let written = Self.stored.replacing([.height, .focus], from: form.stored)
        #expect(written.heightCm == 170 && written.focusNutrients == "fiber")
        #expect(written.trainingTargets == Self.stored.trainingTargets && written.targets == Self.stored.targets)
        #expect(written.birthYear == 1991 && written.goal == "lose")
    }

    @Test func newTargetsRewriteTheTrainingDays() {
        let base = GoalsForm(stored: Self.stored)
        var form = base
        form.targets.energy = 2200
        #expect(form.changes(since: base, followsPlan: false) == [.targets, .training])
        let training = DailyTargets(encoded: form.stored.trainingTargets)
        #expect(training.energy == 2500)
        #expect(training.carbs == 210 + 53 && training.protein == 140 + 23)
        // Without training days only the targets change.
        var off = GoalsForm(stored: GoalsForm.Stored())
        let offBase = off
        off.targets.energy = 1900
        #expect(off.changes(since: offBase, followsPlan: false) == [.targets])
        #expect(off.stored.trainingTargets.isEmpty && off.stored.trainingDays.isEmpty)
    }

    @Test func trainingDaysThatAreOffCompareEqual() {
        let base = GoalsForm(stored: GoalsForm.Stored())
        var form = base
        form.trainingDays = Weekdays([6])
        form.trainingExtra = 500
        #expect(form.changes(since: base, followsPlan: false).isEmpty)
        form.trainingOn = true
        #expect(form.changes(since: base, followsPlan: false) == [.training])
        #expect(form.stored.trainingDays == "6")
        #expect(DailyTargets(encoded: form.stored.trainingTargets).energy == DailyTargets.standard.energy + 500)
    }

    @Test func aRunningPhaseKeepsItsFields() {
        let phase = CoachPlan.Phase(id: "p", goal: .gain, rateMin: 0.1, rateMax: 0.2, targetWeight: 78)
        let base = GoalsForm(stored: Self.stored, phase: phase)
        var form = base
        form.sex = .male
        form.targets.energy = 2600
        form.targetWeight = 80
        #expect(form.changes(since: base, followsPlan: true) == [.sex])
        #expect(form.changes(since: base, followsPlan: false) == [.sex, .targets, .training, .targetWeight])
    }

    @Test func untouchedFieldsFollowChangesFromElsewhere() {
        let base = GoalsForm(stored: Self.stored)
        var form = base
        form.targets.energy = 2300
        // Meanwhile another device changed the activity and the calories.
        var changed = Self.stored
        changed.activity = "active"
        changed.targets = DailyTargets(energy: 1800, protein: 140, carbs: 210, fat: 70).encoded
        let stored = GoalsForm(stored: changed)
        let shown = form.following(stored, base: base)
        #expect(shown.activity == .active)
        #expect(shown.targets.energy == 2300)
        // Saving now writes only the calories (and the training days that follow them); the
        // activity from the other device stays.
        #expect(shown.changes(since: stored, followsPlan: false) == [.targets, .training])
    }

    @Test func undoRestoresExactlyWhatWasStored() {
        let before = Self.stored
        let base = GoalsForm(stored: before)
        var form = base
        form.birthYear = 1990
        form.targets.protein = 160
        let fields = form.changes(since: base, followsPlan: false)
        let after = before.replacing(fields, from: form.stored)
        #expect(after != before)
        // The Undo writes the old values of the same fields.
        #expect(after.replacing(fields, from: before) == before)
        // An unset birth year comes back unset.
        var unset = before
        unset.birthYear = 0
        var typed = GoalsForm(stored: unset)
        let unsetBase = typed
        typed.birthYear = 1985
        let typedFields = typed.changes(since: unsetBase, followsPlan: false)
        #expect(typedFields == [.birthYear])
        let saved = unset.replacing(typedFields, from: typed.stored)
        #expect(saved.birthYear == 1985)
        #expect(saved.replacing(typedFields, from: unset).birthYear == 0)
    }

    @Test func storedValuesReadBackTheSame() {
        var form = GoalsForm(stored: Self.stored)
        form.trainingExtra = 450
        form.heightCm = nil
        let read = GoalsForm(stored: form.stored)
        for field in GoalsForm.Field.allCases {
            #expect(read.same(field, as: form), "\(field)")
        }
    }
}

/// The − and + next to a typed number.
@Suite("Number steps")
struct NumberStepTests {
    @Test func stepsGoToTheNextMultiple() {
        #expect(NumberStep.step(2037, up: true, by: 50, in: 0...10_000, start: 2000) == 2050)
        #expect(NumberStep.step(2037, up: false, by: 50, in: 0...10_000, start: 2000) == 2000)
        #expect(NumberStep.step(2050, up: true, by: 50, in: 0...10_000, start: 2000) == 2100)
        #expect(NumberStep.step(2050, up: false, by: 50, in: 0...10_000, start: 2000) == 2000)
        #expect(NumberStep.step(72.3, up: true, by: 0.5, in: 30...250, start: 72) == 72.5)
        #expect(NumberStep.step(72.5, up: false, by: 0.5, in: 30...250, start: 72) == 72)
        #expect(NumberStep.step(1.2, up: true, by: 0.1, in: 0...20, start: 5) == 1.3)
    }

    @Test func anEmptyFieldStartsAtItsStart() {
        #expect(NumberStep.step(nil, up: true, by: 0.5, in: 30...250, start: 71.5) == 71.5)
        #expect(NumberStep.step(nil, up: false, by: 1, in: 1920...2015, start: 1990) == 1990)
    }

    @Test func stepsStayInTheRange() {
        #expect(NumberStep.step(250, up: true, by: 0.5, in: 30...250, start: 72) == 250)
        #expect(NumberStep.step(30, up: false, by: 0.5, in: 30...250, start: 72) == 30)
        #expect(NumberStep.step(nil, up: true, by: 1, in: 120...230, start: 400) == 230)
        #expect(NumberStep.clamped(85, to: 1920...2015) == 1920)
        #expect(NumberStep.clamped(-3, to: 0...20_000) == 0)
        #expect(NumberStep.clamped(.nan, to: 0...10) == 0)
    }
}
