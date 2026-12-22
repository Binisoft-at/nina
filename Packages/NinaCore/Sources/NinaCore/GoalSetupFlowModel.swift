import Foundation

/// The guided goal setup (Today's "Set your goal", Goals & Plan → Guided Setup…): four short pages
/// instead of the long Goals form – 1. About you (sex, born, height, weight), 2. How active,
/// 3. Your goal (lose, keep or gain, the pace, an optional target weight), 4. Your targets (the
/// calculator's answer: `GoalCalculator.plan`). Pages already answered are skipped at the start
/// (they stay one Back away), every page says what is missing before Next, and the result is a
/// `GoalsForm` whose `changes(since:followsPlan:)` against the stored values is exactly what the
/// save writes – the same path as Goals & Plan, so Undo puts back what was there before.
///
/// The weight is the calculator's only (as in Goals & Plan): it comes from the latest weigh-in or
/// Apple Health (shown, never stored) or is typed, and is never saved here. With a running phase
/// the plan owns goal, pace and targets: the flow isn't offered and My Plan opens instead.
public struct GoalSetupFlowModel: Equatable, Sendable {
    /// The four pages, in order.
    public enum Page: Int, CaseIterable, Comparable, Identifiable, Sendable {
        case about, activity, goal, targets

        public var id: Int { rawValue }

        public var title: String {
            switch self {
            case .about: "About you"
            case .activity: "How active are you?"
            case .goal: "Your goal"
            case .targets: "Your targets"
            }
        }

        /// One line under the title: why the page asks.
        public var note: String {
            switch self {
            case .about: "Your body sets how much energy you use at rest."
            case .activity: "Count a normal week – not your best one."
            case .goal: "Pick a pace you can keep for months."
            case .targets: "Your own calories and macros, worked out from your answers."
            }
        }

        public static func < (lhs: Page, rhs: Page) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Where the calculator's weight comes from.
    public enum WeightSource: String, Equatable, Sendable {
        /// The latest weigh-in in Nina.
        case weighIn
        /// Apple Health's latest weight (read live, never stored).
        case health
        /// Typed on the page.
        case typed
        /// Not known yet.
        case none
    }

    /// What keeps a page from going on.
    public enum Problem: Equatable, Sendable {
        case birthYearOutOfRange
        case heightMissing
        case heightOutOfRange
        case weightMissing
        case weightOutOfRange
        case paceOutOfRange
        case targetWeightOutOfRange
        /// A target weight above the weight while losing (or below it while gaining).
        case targetWeightWrongSide(WeightGoal)

        /// A short, friendly sentence for under the page.
        public var message: String {
            switch self {
            case .birthYearOutOfRange: return "Choose the year you were born."
            case .heightMissing: return "Type your height in centimetres."
            case .heightOutOfRange: return "A height between 120 and 230 cm, please."
            case .weightMissing: return "Type your weight in kilograms."
            case .weightOutOfRange: return "A weight between 30 and 250 kg, please."
            case .paceOutOfRange: return "A pace between 0.05 and 1 kg a week, please."
            case .targetWeightOutOfRange: return "A target weight between 30 and 250 kg – or leave it empty."
            case .targetWeightWrongSide(let goal):
                return goal == .lose
                    ? "To lose weight, the target goes below your weight now – or leave it empty."
                    : "To gain weight, the target goes above your weight now – or leave it empty."
            }
        }
    }

    /// What "Set your goal" opens.
    public enum Entry: Equatable, Sendable {
        /// The flow, on this page.
        case flow(Page)
        /// A running phase owns goal, pace and targets: My Plan.
        case plan
    }

    /// One of the paces offered as a card on the goal page.
    public struct PaceChoice: Equatable, Sendable, Identifiable {
        /// kg a week.
        public let rate: Double
        public let title: String
        public let detail: String

        public var id: Double { rate }

        public init(rate: Double, title: String, detail: String) {
            self.rate = rate
            self.title = title
            self.detail = detail
        }
    }

    public static let heightRange: ClosedRange<Double> = 120...230
    public static let weightRange: ClosedRange<Double> = 30...250

    /// Birth years offered: aged 13 to 100 this year.
    public static func birthYearRange(currentYear: Int) -> ClosedRange<Int> {
        (currentYear - 100)...(currentYear - 13)
    }

    /// The stored values when the flow opened: what counts as a change.
    public let base: GoalsForm
    /// The answers so far.
    public var form: GoalsForm
    /// The calculator's weight; nil while unknown.
    public var weightKg: Double?
    public var weightSource: WeightSource
    public let currentYear: Int
    /// The page on screen.
    public var page: Page
    /// The page the flow opened on (pages before it were answered already).
    public let startPage: Page

    /// The flow for the stored values (`stored`, read without a phase), with the known weight.
    public init(stored: GoalsForm, weightKg: Double?, weightSource: WeightSource, currentYear: Int) {
        base = stored
        form = stored
        let known = weightKg.flatMap { GoalSetupFlowModel.weightRange.contains($0) ? $0 : nil }
        self.weightKg = known
        self.weightSource = known == nil ? .none : weightSource
        self.currentYear = currentYear
        let start = GoalSetupFlowModel.startPage(stored: stored, weightKg: known, currentYear: currentYear)
        page = start
        startPage = start
    }

    // MARK: Which pages

    /// About you is answered when the birth year and height are stored (in range) and a weight is
    /// known: the flow then starts at How active.
    public static func isAboutAnswered(_ stored: GoalsForm, weightKg: Double?, currentYear: Int) -> Bool {
        guard let year = stored.birthYear, birthYearRange(currentYear: currentYear).contains(year),
              let height = stored.heightCm, heightRange.contains(height),
              let weightKg, weightRange.contains(weightKg) else { return false }
        return true
    }

    /// The first page that still needs an answer.
    public static func startPage(stored: GoalsForm, weightKg: Double?, currentYear: Int) -> Page {
        isAboutAnswered(stored, weightKg: weightKg, currentYear: currentYear) ? .activity : .about
    }

    /// What "Set your goal" opens: My Plan while a phase runs, else the flow on its first open page.
    public static func entry(phaseIsRunning: Bool, stored: GoalsForm, weightKg: Double?, currentYear: Int) -> Entry {
        guard !phaseIsRunning else { return .plan }
        return .flow(startPage(stored: stored, weightKg: weightKg, currentYear: currentYear))
    }

    /// "Step 2 of 4": the page's place among all four.
    public var stepIndex: Int { page.rawValue }
    public var stepCount: Int { Page.allCases.count }

    public var isFirstPage: Bool { page == Page.allCases.first }
    public var isLastPage: Bool { page == Page.allCases.last }

    public func next(after page: Page) -> Page? {
        Page(rawValue: page.rawValue + 1)
    }

    public func previous(before page: Page) -> Page? {
        Page(rawValue: page.rawValue - 1)
    }

    /// Next, when the page has nothing missing; returns whether it moved. The birth year the year
    /// picker shows counts as chosen once About you goes on.
    @discardableResult
    public mutating func goNext() -> Bool {
        guard problems(on: page).isEmpty, let next = next(after: page) else { return false }
        if page == .about, form.birthYear == nil { form.birthYear = shownBirthYear }
        page = next
        return true
    }

    /// Back one page; returns whether it moved.
    @discardableResult
    public mutating func goBack() -> Bool {
        guard let previous = previous(before: page) else { return false }
        page = previous
        return true
    }

    // MARK: Answers

    /// The year the year picker shows before one is chosen: 35 years ago.
    public var suggestedBirthYear: Int { currentYear - 35 }

    /// The birth year as the picker shows it (the stored one, else the suggestion).
    public var shownBirthYear: Int { form.birthYear ?? suggestedBirthYear }

    /// The years the picker offers, newest first; a stored year outside them stays choosable.
    public var birthYears: [Int] {
        var years = Array(GoalSetupFlowModel.birthYearRange(currentYear: currentYear).reversed())
        if let year = form.birthYear, !years.contains(year) {
            years.append(year)
            years.sort(by: >)
        }
        return years
    }

    /// A weight typed on the page (nil clears it).
    public mutating func setWeight(_ kilograms: Double?) {
        weightKg = kilograms
        weightSource = kilograms == nil ? .none : .typed
    }

    /// The goal. Losing and gaining start on that goal's steady pace – the stored pace when it is
    /// the stored goal; keeping the weight changes neither pace nor target weight, so switching
    /// back finds them. A target weight on the wrong side of the new goal goes.
    public mutating func setGoal(_ goal: WeightGoal) {
        guard goal != form.goal else { return }
        form.goal = goal
        guard goal != .maintain else { return }
        if goal == base.goal {
            form.ratePerWeek = base.ratePerWeek
        } else if let steady = GoalSetupFlowModel.steadyPace(for: goal) {
            form.ratePerWeek = steady
        }
        if form.targetWeight > 0, let weightKg {
            let wrongSide = goal == .lose ? form.targetWeight >= weightKg : form.targetWeight <= weightKg
            if wrongSide { form.targetWeight = 0 }
        }
    }

    /// The paces offered for a goal (kg a week); none to keep the weight.
    public static func paceChoices(for goal: WeightGoal) -> [PaceChoice] {
        switch goal {
        case .lose:
            return [
                PaceChoice(rate: 0.25, title: "Gently", detail: "0.25 kg a week – barely noticeable hunger"),
                PaceChoice(rate: 0.5, title: "Steady", detail: "0.5 kg a week – the usual choice"),
                PaceChoice(rate: 0.75, title: "Faster", detail: "0.75 kg a week – more hunger, harder to keep up"),
            ]
        case .gain:
            return [
                PaceChoice(rate: 0.1, title: "Lean", detail: "0.1 kg a week – mostly muscle"),
                PaceChoice(rate: 0.25, title: "Steady", detail: "0.25 kg a week – the usual choice"),
                PaceChoice(rate: 0.5, title: "Faster", detail: "0.5 kg a week – adds some fat too"),
            ]
        case .maintain:
            return []
        }
    }

    /// The middle card: where a new goal starts.
    public static func steadyPace(for goal: WeightGoal) -> Double? {
        let choices = paceChoices(for: goal)
        return choices.isEmpty ? nil : choices[choices.count / 2].rate
    }

    /// The chosen pace is one of the cards (else it was typed or stored: "Your own pace").
    public var paceIsAChoice: Bool {
        GoalSetupFlowModel.paceChoices(for: form.goal).contains { abs($0.rate - form.ratePerWeek) < 1e-9 }
    }

    // MARK: Validation

    /// What keeps `page` from going on (empty: Next works).
    public func problems(on page: Page) -> [Problem] {
        switch page {
        case .about:
            var problems: [Problem] = []
            // A stored year outside the range stays in the picker, but the formula needs another.
            if !GoalSetupFlowModel.birthYearRange(currentYear: currentYear).contains(shownBirthYear) {
                problems.append(.birthYearOutOfRange)
            }
            if let height = form.heightCm {
                if !GoalSetupFlowModel.heightRange.contains(height) { problems.append(.heightOutOfRange) }
            } else {
                problems.append(.heightMissing)
            }
            if let weightKg {
                if !GoalSetupFlowModel.weightRange.contains(weightKg) { problems.append(.weightOutOfRange) }
            } else {
                problems.append(.weightMissing)
            }
            return problems
        case .activity, .targets:
            return []
        case .goal:
            guard form.goal != .maintain else { return [] }
            var problems: [Problem] = []
            if !GoalsForm.paceRange.contains(form.ratePerWeek) { problems.append(.paceOutOfRange) }
            if form.targetWeight > 0 {
                if !GoalSetupFlowModel.weightRange.contains(form.targetWeight) {
                    problems.append(.targetWeightOutOfRange)
                } else if let weightKg {
                    let wrongSide = form.goal == .lose ? form.targetWeight >= weightKg : form.targetWeight <= weightKg
                    if wrongSide { problems.append(.targetWeightWrongSide(form.goal)) }
                }
            }
            return problems
        }
    }

    /// Every page has its answers: the targets can be saved.
    public var isComplete: Bool {
        Page.allCases.allSatisfy { problems(on: $0).isEmpty }
    }

    // MARK: The result

    public var split: MacroSplit {
        MacroSplit.presets.first { $0.id == form.splitID } ?? .balanced
    }

    /// What the calculator works with; nil while About you is incomplete.
    public var profile: BodyProfile? {
        guard problems(on: .about).isEmpty, let height = form.heightCm, let weightKg else { return nil }
        let rate = form.goal == .maintain ? 0 : form.ratePerWeek
        return BodyProfile(sex: form.sex, age: GoalCalculator.age(birthYear: shownBirthYear, currentYear: currentYear),
                           heightCm: height, weightKg: weightKg, activity: form.activity, goal: form.goal,
                           ratePerWeek: rate)
    }

    /// The calculator's answer with every step; nil while About you is incomplete.
    public var plan: GoalPlan? {
        profile.map { GoalCalculator.plan($0, split: split) }
    }

    /// The stored targets are someone's own (not Nina's starting ones): the last page offers to
    /// keep them.
    public var hasOwnTargets: Bool {
        !GoalSetupPrompt.isStandard(base.targets) || base.trainingOn
    }

    /// The answers as Goals & Plan's form: with `useTargets` the calculated targets replace the
    /// stored ones; without, only the body data, activity and goal change.
    public func finalForm(useTargets: Bool) -> GoalsForm {
        var result = form
        if result.birthYear == nil { result.birthYear = shownBirthYear }
        if useTargets, let plan {
            result.targets = plan.targets
        } else {
            result.targets = base.targets
        }
        return result
    }

    /// What a save writes (only what changed, `GoalsForm.changes`).
    public func changes(useTargets: Bool) -> [GoalsForm.Field] {
        finalForm(useTargets: useTargets).changes(since: base, followsPlan: false)
    }

    /// "Lose 0.5 kg a week", "Keep my weight", "Gain 0.25 kg a week" – the goal in a few words.
    public var goalSummary: String {
        switch form.goal {
        case .maintain: return "Keep my weight"
        case .lose: return "Lose \(DisplayNumber.plain(form.ratePerWeek, decimals: 2)) kg a week"
        case .gain: return "Gain \(DisplayNumber.plain(form.ratePerWeek, decimals: 2)) kg a week"
        }
    }

    /// Weeks to the target weight at the chosen pace (rounded up); nil without a target weight,
    /// a weight or a pace, or while keeping the weight.
    public var weeksToTarget: Int? {
        guard form.goal != .maintain, form.targetWeight > 0, let weightKg, form.ratePerWeek > 0 else { return nil }
        let distance = abs(weightKg - form.targetWeight)
        guard distance > 0 else { return nil }
        return Int((distance / form.ratePerWeek).rounded(.up))
    }
}

extension GoalCalculator {
    /// Age from a birth year in a given year (the flow's tests fix the year).
    public static func age(birthYear: Int, currentYear: Int) -> Int {
        max(0, currentYear - birthYear)
    }
}
