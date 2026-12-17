import SwiftUI
import BinisoftKit
import NinaCore

/// Today's hero (round 6, §5.1): one card that answers "what's left and what's next". The header
/// has the day type and the running phase; then the ring with what's left next to eaten and the
/// goal, the macro meters, protein meals as dots with the week average, and today's checks at the
/// foot. One ⓘ in the header explains the card (calories left, the day type, the phase); the
/// footer's ⓘ the week average and protein meals.
///
/// A double tap opens the day's nutrients; swiping changes the day (TodayView adds the swipe).
/// VoiceOver reads four parts: the day-type chip, one summary of the numbers (with actions for
/// Log Food, Add Water, Nutrients of the Day and the previous and next day), the macros and the
/// checks.
struct TodayHero: View {
    let day: DayKey
    let progress: DayProgress
    let focus: [Nutrient]
    var isTrainingDay = false
    /// The day type ("🏋️ Gym day"); nil without a plan with day types.
    var chip: CoachBoard.Chip? = nil
    /// Today's running phase; nil on other days and without one.
    var phase: TodayCoachPhaseLine? = nil
    /// "Week avg 2,380 of 2,400 kcal"; nil without one.
    var weekAverage: String? = nil
    /// Protein meals of the day (the dots); nil without a protein rule or for a day still ahead.
    var protein: ProteinMeals.Day? = nil
    /// Today's checks (and later days'); nil for a past day (its checks are in the day tools).
    var checks: TodayCoachStripInput? = nil
    /// The iPad and Mac day column: a larger ring.
    var isWide = false

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var ringBase: CGFloat = 160

    private var remaining: Double { progress.energyRemaining }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: NinaSpace.l) {
                if hasHeader {
                    header
                }
                if let workout {
                    TodayHeroWorkoutRow(suggestion: workout)
                        .transition(.opacity)
                }
                numbers
                macros
                footer
            }
            .ninaAnimation(NinaMotion.snappy, value: workout?.key)
            // Under a hairline, with its own gap: nothing at all while there is nothing to show.
            if let checks {
                TodayCoachChecks(day: day, input: checks)
            }
        }
        .padding(NinaSpace.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
        #if os(macOS)
        // On the Mac the card can sit on the list's own white: a hairline keeps its edge.
        .overlay {
            RoundedRectangle(cornerRadius: NinaRadius.card, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        #endif
        .contentShape(.rect)
        .onTapGesture(count: 2) { app.sheet = .dayNutrition(day) }
        .task(id: day) {
            await watchWorkouts()
        }
    }

    // MARK: Workout from Apple Health

    /// A finished Apple Health workout that fits another day type than today's default one (today
    /// only, until "Not now").
    private var workout: WorkoutSuggestion? {
        guard day == app.today else { return nil }
        return app.health.bodyData.workoutSuggestion(settings: app.settings, day: day, dismissed: Set(app.coachDismissals.keys))
    }

    /// While today is shown: today's workouts are read again every few minutes (a workout that just
    /// ended shows up without leaving the app). Read live from Apple Health, never stored.
    private func watchWorkouts() async {
        guard day == app.today else { return }
        let reader = app.health.bodyData
        while !Task.isCancelled {
            await reader.refreshWorkoutsIfStale()
            try? await Task.sleep(for: .seconds(HealthBodyReader.workoutsMaxAge))
        }
    }

    // MARK: Header

    private var hasHeader: Bool { chip != nil || phase != nil }

    /// The chip and the phase side by side; the phase's status words go first when it gets tight,
    /// then the phase moves to a line of its own (always at the accessibility sizes).
    @ViewBuilder
    private var header: some View {
        if typeSize.isAccessibilitySize {
            stackedHeader
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: NinaSpace.s) {
                    leadingHeader
                    Spacer(minLength: NinaSpace.s)
                    phaseStatus(full: true)
                }
                HStack(alignment: .center, spacing: NinaSpace.s) {
                    leadingHeader
                    Spacer(minLength: NinaSpace.s)
                    phaseStatus(full: false)
                }
                stackedHeader
            }
        }
    }

    private var stackedHeader: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            leadingHeader
            phaseStatus(full: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The chip and the card's ⓘ; without a chip the phase leads and the ⓘ follows it.
    @ViewBuilder
    private var leadingHeader: some View {
        HStack(alignment: .center, spacing: NinaSpace.xs) {
            if let chip {
                TodayCoachChip(chip: chip, day: day)
            } else if let phase {
                TodayCoachPhaseStatus(line: phase, showsStatus: true)
            }
            InfoButton(heroInfo.title, heroInfo.text)
        }
    }

    @ViewBuilder
    private func phaseStatus(full: Bool) -> some View {
        if chip != nil, let phase {
            TodayCoachPhaseStatus(line: phase, showsStatus: full)
        }
    }

    /// One ⓘ for the card: calories left, the day type and the phase status.
    private var heroInfo: TodayInfo.Note {
        let settings = app.settings
        let calories = TodayInfo.caloriesLeft(activityBonus: progress.activityBonus, bonusShare: settings.activityBonusShare,
                                              fromPlan: settings.plan.isSetUp)
        let type: TodayInfo.Note? = chip.map { (chip: CoachBoard.Chip) -> TodayInfo.Note in
            TodayInfo.dayType(hasQuota: chip.quotaText != nil)
        }
        let pace: TodayInfo.Note? = phase.map { (line: TodayCoachPhaseLine) -> TodayInfo.Note in
            TodayInfo.phase(status: line.status, tone: line.tone, isPaused: line.isPaused, hasPace: line.hasPace)
        }
        return TodayInfo.hero(calories: calories, dayType: type, phase: pace)
    }

    // MARK: Ring and numbers

    /// The ring next to eaten and the goal; in the iPad and Mac day column (about 270 pt wide) the
    /// ring is centred with the numbers in a row under it, at the accessibility sizes with the
    /// numbers stacked under it. One VoiceOver element with the day's actions.
    @ViewBuilder
    private var numbers: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.l) {
                    ring
                        .frame(maxWidth: .infinity)
                    stats
                }
            } else if isWide {
                VStack(spacing: NinaSpace.l) {
                    ring
                    statsRow
                }
                .frame(maxWidth: .infinity)
            } else {
                // The numbers take all the width next to the ring (no spacer sharing it with them).
                HStack(alignment: .center, spacing: NinaSpace.xl) {
                    ring
                    stats
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summaryText)
        .accessibilityAction(named: "Log Food") { app.sheet = .addFood(day: day, meal: nil) }
        .accessibilityAction(named: "Add Water") { app.addWater(app.settings.waterGlass, day: day) }
        .accessibilityAction(named: "Nutrients of the Day") { app.sheet = .dayNutrition(day) }
        .accessibilityAction(named: "Previous Day") { app.selectedDay = day.adding(days: -1) }
        .accessibilityAction(named: "Next Day") { app.selectedDay = day.adding(days: 1) }
    }

    /// 160 pt (scaling with the text up to 200), 180 in the iPad and Mac day column, 200 at the
    /// accessibility sizes; the line is a tenth of it.
    private var ringSide: CGFloat {
        if typeSize.isAccessibilitySize { return 200 }
        if isWide { return 180 }
        return min(max(ringBase, 150), 200)
    }

    private var plannedFraction: Double {
        progress.energyBudget > 0 ? progress.totals.projected.energy / progress.energyBudget : 0
    }

    private var ring: some View {
        ZStack {
            ProgressRing(progress: progress.energyFraction, lineWidth: ringSide * 0.1, planned: plannedFraction,
                         gapColor: NinaColor.card)
            ringCentre
                .padding(.horizontal, ringSide * 0.15)
        }
        .frame(width: ringSide, height: ringSide)
    }

    /// The hero number and "kcal left" / "kcal over"; a past day on track gets a small ✓ under it.
    private var ringCentre: some View {
        VStack(spacing: 0) {
            Text(Fmt.energy(abs(remaining), showUnit: false))
                .font(NinaFont.hero(ringSide * 0.275))
                .contentTransition(.numericText(value: remaining))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(remaining >= 0 ? "kcal left" : "kcal over")
                .font(NinaFont.label)
                .foregroundStyle(remaining >= 0 ? Color.secondary : NinaColor.outsideInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if isPastOnTrack {
                Image(systemName: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(NinaColor.accent)
                    .padding(.top, NinaSpace.xxs)
            }
        }
        // The ring has a fixed size: larger text would no longer fit inside it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// A finished day within ±10 % of its budget.
    private var isPastOnTrack: Bool {
        day < app.today && progress.energyEaten > 0 && progress.verdict == .onTrack
    }

    /// Eaten, the goal (with the activity bonus) and what's planned.
    @ViewBuilder
    private var stats: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                eatenStat
                goalStat
                plannedLine
            }
        } else {
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                eatenStat
                goalStat
                plannedLine
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var eatenStat: some View {
        stat("Eaten", value: progress.energyEaten)
    }

    private var goalStat: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            stat(goalTitle, value: progress.energyBudget)
                .ninaAnimation(NinaMotion.snappy, value: progress.energyBudget)
            if let goalDetail {
                Text(goalDetail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Eaten, the goal and what's planned in one row under the ring (the day column); when that
    /// doesn't fit, eaten and the goal with the planned line under them, then all stacked.
    private var statsRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 0) {
                eatenStat
                Spacer(minLength: NinaSpace.m)
                goalStat
                if progress.totals.plannedCount > 0 {
                    Spacer(minLength: NinaSpace.m)
                    plannedStat
                }
            }
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                HStack(alignment: .top, spacing: 0) {
                    eatenStat
                    Spacer(minLength: NinaSpace.m)
                    goalStat
                }
                plannedLine
            }
            stats
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "◌ Planned" over its number, for the row under the ring.
    private var plannedStat: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(spacing: NinaSpace.xs) {
                Image(systemName: "circle.dashed")
                    .foregroundStyle(NinaColor.accent)
                Text("Planned")
                    .foregroundStyle(.secondary)
            }
            .font(NinaFont.label)
            .lineLimit(1)
            MetricText(value: Fmt.energy(progress.totals.planned.energy, showUnit: false), unit: "kcal",
                       font: NinaFont.metricM, numericValue: progress.totals.planned.energy, tint: Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    /// "◌ 577 kcal planned" on one line next to its symbol; where that doesn't fit, "577 planned",
    /// then wrapped.
    @ViewBuilder
    private var plannedLine: some View {
        if progress.totals.plannedCount > 0 {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs + NinaSpace.xxs) {
                Image(systemName: "circle.dashed")
                    .foregroundStyle(NinaColor.accent)
                ViewThatFits(in: .horizontal) {
                    plannedText(Fmt.energy(progress.totals.planned.energy))
                        .lineLimit(1)
                    plannedText(Fmt.energy(progress.totals.planned.energy, showUnit: false))
                        .lineLimit(1)
                    plannedText(Fmt.energy(progress.totals.planned.energy))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(NinaFont.note)
        }
    }

    private func plannedText(_ amount: String) -> some View {
        Text("\(amount) planned")
            .foregroundStyle(.secondary)
            .monospacedDigit()
    }

    /// A label over its number in kcal.
    private func stat(_ title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text(title)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            MetricText(value: Fmt.energy(value, showUnit: false), unit: "kcal", font: NinaFont.metricM, numericValue: value)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    /// "Gym day goal" with a plan's day type, else "Training day goal" / "Goal"; with activity from
    /// Apple Health the budget.
    private var goalTitle: String {
        if progress.activityBonus > 0 { return "Budget incl. activity" }
        if let chip { return "\(chip.title) goal" }
        return isTrainingDay ? "Training day goal" : "Goal"
    }

    private var goalDetail: String? {
        guard progress.activityBonus > 0 else { return nil }
        return "+\(Fmt.energy(progress.activityBonus)) from Apple Health"
    }

    /// "1,140 kilocalories left of 2,400, tennis day goal. Eaten 1,260. 577 planned."
    private var summaryText: String {
        let left = remaining >= 0 ? "\(Fmt.energy(remaining, showUnit: false)) kilocalories left"
            : "\(Fmt.energy(-remaining, showUnit: false)) kilocalories over"
        var parts: [String] = ["\(left) of \(Fmt.energy(progress.energyBudget, showUnit: false)), \(goalTitle.lowercased())"]
        parts.append("Eaten \(Fmt.energy(progress.energyEaten, showUnit: false))")
        if progress.totals.plannedCount > 0 {
            parts.append("\(Fmt.energy(progress.totals.planned.energy, showUnit: false)) planned")
        }
        if let goalDetail { parts.append(goalDetail) }
        if isPastOnTrack { parts.append("On track") }
        return parts.joined(separator: ". ")
    }

    // MARK: Macros and footer

    /// The person's focus nutrients (up to four) as meters.
    private var macros: some View {
        let meters: [MacroMeter] = focus.prefix(4).map { (nutrient: Nutrient) -> MacroMeter in
            MacroMeter(nutrient, value: progress.totals.eaten.value(nutrient),
                       target: progress.targets.target(for: nutrient) ?? 0)
        }
        return MacroMeters(meters)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Nutrients")
    }

    /// Protein meals as dots and the week average, side by side when they fit, with one ⓘ.
    @ViewBuilder
    private var footer: some View {
        if proteinDay != nil || weekAverage != nil {
            HStack(alignment: .center, spacing: NinaSpace.xs) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: NinaSpace.m) {
                        footerParts(separated: true, short: false)
                    }
                    HStack(alignment: .center, spacing: NinaSpace.s) {
                        footerParts(separated: true, short: true)
                    }
                    VStack(alignment: .leading, spacing: NinaSpace.xs) {
                        footerParts(separated: false, short: false)
                    }
                }
                InfoButton(footnote.title, footnote.text)
                Spacer(minLength: 0)
            }
        }
    }

    /// Only with meals that count and a target.
    private var proteinDay: ProteinMeals.Day? {
        guard let protein, protein.target > 0 else { return nil }
        return protein
    }

    private var footnote: TodayInfo.Note {
        TodayInfo.footnotes(weekAverage: weekAverage != nil, proteinMeals: proteinDay != nil)
    }

    /// `short`: "Protein ● ○ ○" instead of "Protein meals ● ○ ○", to keep it on one line.
    @ViewBuilder
    private func footerParts(separated: Bool, short: Bool) -> some View {
        if let proteinDay {
            TodayHeroProteinDots(day: proteinDay, title: short ? "Protein" : "Protein meals")
        }
        if separated, proteinDay != nil, weekAverage != nil {
            Text("·")
                .font(NinaFont.note)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        if let weekAverage {
            Text(weekAverage)
                .font(NinaFont.note)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(separated ? 1 : 2)
                .accessibilityLabel(weekAverage.replacingOccurrences(of: "Week avg", with: "Week average") + " kilocalories")
        }
    }
}

/// "Protein meals ● ○ ○": one dot per meal the plan asks for, filled once a meal's eaten protein
/// reached the minimum.
private struct TodayHeroProteinDots: View {
    let day: ProteinMeals.Day
    var title = "Protein meals"

    var body: some View {
        HStack(alignment: .center, spacing: NinaSpace.s) {
            Text(title)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(spacing: NinaSpace.xs) {
                ForEach(0..<max(day.target, 0), id: \.self) { (index: Int) in
                    dot(filled: index < day.counted)
                }
            }
            // A meal that just reached the minimum: its dot fills from the centre on a spring.
            .ninaAnimation(NinaMotion.settle, value: day.counted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Protein meals, \(day.text)")
        .accessibilityHint("Meals that reached your protein minimum")
    }

    /// The ring stays and the fill grows over it, so filling animates (no view swap).
    private func dot(filled: Bool) -> some View {
        ZStack {
            Circle()
                .strokeBorder(NinaColor.protein.opacity(filled ? 0 : 0.55), lineWidth: 1.5)
            Circle()
                .fill(NinaColor.protein)
                .scaleEffect(filled ? 1 : 0.3)
                .opacity(filled ? 1 : 0)
        }
        .frame(width: 9, height: 9)
    }
}

/// "🎾 Tennis workout found – make it a tennis day?" with [Make It Tennis] and ✕, in the hero
/// under its header. Only a tap changes the day (a day-type mark with Undo); ✕ ("Not now") hides it
/// for the day on this device. The text wraps rather than cutting off the question. A neutral
/// inner panel: the button carries the green, so the ring below stays the hero.
private struct TodayHeroWorkoutRow: View {
    let suggestion: WorkoutSuggestion

    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(alignment: .center, spacing: NinaSpace.s) {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                Text(text(suggestion))
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Make It \(suggestion.typeName)") {
                    _ = app.setDayType(suggestion.typeID, on: suggestion.day)
                }
                .ninaCardAction()
                .controlSize(.small)
                .accessibilityHint("Makes today a \(suggestion.typeName) day. From an Apple Health workout.")
            }
            Spacer(minLength: 0)
            Button {
                app.dismissCard(suggestion.key)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Color.secondary.opacity(0.12), in: .circle)
                    .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                    .contentShape(.rect)
            }
            .ninaPressable(plainOnMac: true)
            .accessibilityLabel("Not now")
        }
        .padding(.leading, NinaSpace.m)
        .padding(.vertical, NinaSpace.s)
        .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    /// "🎾 Tennis workout found – make it a tennis day?"
    private func text(_ suggestion: WorkoutSuggestion) -> String {
        let question = suggestion.question
        let lowered = question.prefix(1).lowercased() + question.dropFirst()
        let line = "\(suggestion.found) – \(lowered)"
        return suggestion.emoji.isEmpty ? line : "\(suggestion.emoji) \(line)"
    }
}

/// The summary card's old name: TodayView builds the hero through it.
typealias DaySummaryCard = TodayHero
