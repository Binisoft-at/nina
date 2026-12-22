import Foundation
import Testing
@testable import NinaCore

// The guided goal setup: which page it starts on, what each page needs before Next, and the
// targets and changes it saves (the same `GoalsForm` path as Goals & Plan). All numbers are made up.

@Suite("Guided goal setup")
struct GoalSetupFlowModelTests {
    let year = 2030

    /// A new person: nothing stored.
    var fresh: GoalsForm { GoalsForm() }

    /// Body data stored (born 1990, 180 cm).
    var withBody: GoalsForm {
        var form = GoalsForm()
        form.sex = .male
        form.birthYear = 1990
        form.heightCm = 180
        return form
    }

    // MARK: Where it starts

    @Test func aNewPersonStartsWithAboutYou() {
        let model = GoalSetupFlowModel(stored: fresh, weightKg: nil, weightSource: .none, currentYear: year)
        #expect(model.page == .about)
        #expect(model.startPage == .about)
        #expect(model.isFirstPage)
        #expect(model.stepIndex == 0)
        #expect(model.stepCount == 4)
    }

    @Test func storedBodyDataAndAKnownWeightSkipAboutYou() {
        let model = GoalSetupFlowModel(stored: withBody, weightKg: 82, weightSource: .weighIn, currentYear: year)
        #expect(model.page == .activity)
        #expect(model.weightSource == .weighIn)
        // Without a weight the page is still needed.
        let noWeight = GoalSetupFlowModel(stored: withBody, weightKg: nil, weightSource: .none, currentYear: year)
        #expect(noWeight.page == .about)
        // A height without a birth year too.
        var heightOnly = fresh
        heightOnly.heightCm = 170
        #expect(GoalSetupFlowModel.startPage(stored: heightOnly, weightKg: 70, currentYear: year) == .about)
    }

    @Test func aWeightOutsideTheRangeIsNotKnown() {
        let model = GoalSetupFlowModel(stored: withBody, weightKg: 400, weightSource: .health, currentYear: year)
        #expect(model.weightKg == nil)
        #expect(model.weightSource == GoalSetupFlowModel.WeightSource.none)
        #expect(model.page == .about)
    }

    @Test func aRunningPhaseOpensMyPlanInstead() {
        #expect(GoalSetupFlowModel.entry(phaseIsRunning: true, stored: fresh, weightKg: nil, currentYear: year) == .plan)
        #expect(GoalSetupFlowModel.entry(phaseIsRunning: false, stored: fresh, weightKg: nil, currentYear: year) == .flow(.about))
        #expect(GoalSetupFlowModel.entry(phaseIsRunning: false, stored: withBody, weightKg: 80, currentYear: year) == .flow(.activity))
    }

    // MARK: Validation

    @Test func aboutYouNeedsHeightAndWeight() {
        var model = GoalSetupFlowModel(stored: fresh, weightKg: nil, weightSource: .none, currentYear: year)
        #expect(model.problems(on: .about) == [.heightMissing, .weightMissing])
        let moved1 = model.goNext()
        #expect(!moved1)
        #expect(model.page == .about)

        model.form.heightCm = 90
        model.setWeight(20)
        #expect(model.problems(on: .about) == [.heightOutOfRange, .weightOutOfRange])
        #expect(model.weightSource == .typed)

        model.form.heightCm = 168
        model.setWeight(64)
        #expect(model.problems(on: .about).isEmpty)
        // The year the picker showed counts as chosen once the page goes on.
        #expect(model.form.birthYear == nil)
        let moved2 = model.goNext()
        #expect(moved2)
        #expect(model.page == .activity)
        #expect(model.form.birthYear == year - 35)
    }

    @Test func birthYearsCoverAges13To100AndKeepAStoredOne() {
        let range = GoalSetupFlowModel.birthYearRange(currentYear: year)
        #expect(range == 1930...2017)
        var model = GoalSetupFlowModel(stored: fresh, weightKg: 70, weightSource: .typed, currentYear: year)
        #expect(model.birthYears.first == 2017)
        #expect(model.birthYears.last == 1930)
        // A stored year outside stays choosable, but the formula needs another.
        model.form.birthYear = 2025
        model.form.heightCm = 160
        #expect(model.birthYears.contains(2025))
        #expect(model.problems(on: .about) == [.birthYearOutOfRange])
        model.form.birthYear = 2000
        #expect(model.problems(on: .about).isEmpty)
    }

    @Test func theGoalPageChecksPaceAndTargetWeight() {
        var model = GoalSetupFlowModel(stored: withBody, weightKg: 80, weightSource: .weighIn, currentYear: year)
        // Keeping the weight needs nothing.
        #expect(model.problems(on: .goal).isEmpty)
        model.setGoal(.lose)
        #expect(model.form.ratePerWeek == 0.5)
        model.form.targetWeight = 85
        #expect(model.problems(on: .goal) == [.targetWeightWrongSide(.lose)])
        model.form.targetWeight = 300
        #expect(model.problems(on: .goal) == [.targetWeightOutOfRange])
        model.form.targetWeight = 74
        #expect(model.problems(on: .goal).isEmpty)
        #expect(model.weeksToTarget == 12)
        model.form.ratePerWeek = 2
        #expect(model.problems(on: .goal) == [.paceOutOfRange])
        #expect(!GoalSetupFlowModel.Problem.paceOutOfRange.message.isEmpty)
    }

    @Test func switchingTheGoalPicksASteadyPaceAndDropsATargetOnTheWrongSide() {
        var stored = withBody
        stored.goal = .lose
        stored.ratePerWeek = 0.75
        var model = GoalSetupFlowModel(stored: stored, weightKg: 80, weightSource: .weighIn, currentYear: year)
        model.form.targetWeight = 72
        model.setGoal(.gain)
        #expect(model.form.ratePerWeek == 0.25)
        #expect(model.form.targetWeight == 0)
        #expect(model.paceIsAChoice)
        // Back to the stored goal: the stored pace.
        model.setGoal(.lose)
        #expect(model.form.ratePerWeek == 0.75)
        // Keeping the weight leaves the pace alone.
        model.setGoal(.maintain)
        #expect(model.form.ratePerWeek == 0.75)
        #expect(GoalSetupFlowModel.paceChoices(for: .maintain).isEmpty)
        #expect(GoalSetupFlowModel.steadyPace(for: .lose) == 0.5)
        #expect(GoalSetupFlowModel.steadyPace(for: .maintain) == nil)
    }

    // MARK: Navigation

    @Test func backAndNextWalkThePages() {
        var model = GoalSetupFlowModel(stored: withBody, weightKg: 80, weightSource: .weighIn, currentYear: year)
        let moved3 = model.goNext()
        #expect(moved3)
        #expect(model.page == .goal)
        let moved4 = model.goNext()
        #expect(moved4)
        #expect(model.page == .targets)
        #expect(model.isLastPage)
        let moved5 = model.goNext()
        #expect(!moved5)
        let moved6 = model.goBack()
        #expect(moved6)
        let moved7 = model.goBack()
        #expect(moved7)
        let moved8 = model.goBack()
        #expect(moved8)
        #expect(model.page == .about)
        let moved9 = model.goBack()
        #expect(!moved9)
        #expect(model.next(after: .targets) == nil)
        #expect(model.previous(before: .about) == nil)
        #expect(GoalSetupFlowModel.Page.allCases.map(\.title).allSatisfy { !$0.isEmpty })
    }

    // MARK: The result

    @Test func theTargetsAreTheCalculatorsForTheAnswers() throws {
        var model = GoalSetupFlowModel(stored: withBody, weightKg: 80, weightSource: .weighIn, currentYear: year)
        model.form.activity = .moderate
        model.setGoal(.lose)
        let plan = try #require(model.plan)
        let expected = GoalCalculator.plan(BodyProfile(sex: .male, age: 40, heightCm: 180, weightKg: 80, activity: .moderate,
                                                       goal: .lose, ratePerWeek: 0.5))
        #expect(plan.targets == expected.targets)
        #expect(model.isComplete)
        #expect(model.goalSummary == "Lose 0.5 kg a week")
        let saved = model.finalForm(useTargets: true)
        #expect(saved.targets == expected.targets)
    }

    @Test func noPlanWhileAboutYouIsIncomplete() {
        let model = GoalSetupFlowModel(stored: fresh, weightKg: nil, weightSource: .none, currentYear: year)
        #expect(model.profile == nil)
        #expect(model.plan == nil)
        #expect(!model.isComplete)
        // Without a plan the targets stay as stored.
        #expect(model.finalForm(useTargets: true).targets == fresh.targets)
    }

    @Test func savingWritesOnlyWhatChanged() {
        var model = GoalSetupFlowModel(stored: withBody, weightKg: 80, weightSource: .weighIn, currentYear: year)
        // Nothing answered differently: only the new targets.
        #expect(model.changes(useTargets: true) == [.targets])
        // Keeping the own targets with nothing else changed writes nothing.
        #expect(model.changes(useTargets: false).isEmpty)
        model.form.activity = .active
        model.setGoal(.gain)
        #expect(model.changes(useTargets: true) == [.activity, .goal, .pace, .targets])
        #expect(model.changes(useTargets: false) == [.activity, .goal, .pace])
    }

    @Test func aNewPersonsSaveIncludesTheBodyData() {
        var model = GoalSetupFlowModel(stored: fresh, weightKg: nil, weightSource: .none, currentYear: year)
        model.form.sex = .female
        model.form.heightCm = 165
        model.setWeight(60)
        #expect(model.changes(useTargets: true) == [.sex, .birthYear, .height, .targets])
        #expect(model.finalForm(useTargets: true).birthYear == year - 35)
        #expect(!model.hasOwnTargets)
    }

    @Test func ownTargetsAreOfferedToKeep() {
        var stored = withBody
        stored.targets = DailyTargets(energy: 2_650, protein: 170, carbs: 300, fat: 80)
        let model = GoalSetupFlowModel(stored: stored, weightKg: 85, weightSource: .health, currentYear: year)
        #expect(model.hasOwnTargets)
        #expect(model.finalForm(useTargets: false).targets == stored.targets)
        var training = withBody
        training.trainingOn = true
        #expect(GoalSetupFlowModel(stored: training, weightKg: 85, weightSource: .health, currentYear: year).hasOwnTargets)
    }

    @Test func trainingDayTargetsFollowNewTargets() {
        var stored = withBody
        stored.trainingOn = true
        let model = GoalSetupFlowModel(stored: stored, weightKg: 80, weightSource: .weighIn, currentYear: year)
        #expect(model.changes(useTargets: true) == [.targets, .training])
    }

    @Test func weeksToTargetNeedsAllThree() {
        var model = GoalSetupFlowModel(stored: withBody, weightKg: 80, weightSource: .weighIn, currentYear: year)
        #expect(model.weeksToTarget == nil)
        model.setGoal(.gain)
        model.form.targetWeight = 83
        // 3 kg at 0.25 kg a week.
        #expect(model.weeksToTarget == 12)
        model.setGoal(.maintain)
        #expect(model.weeksToTarget == nil)
    }
}
