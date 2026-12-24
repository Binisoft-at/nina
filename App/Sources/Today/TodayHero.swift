import SwiftUI
import BinisoftKit
import NinaCore

/// Today's hero: one card that answers "what's left and what's next", in two looks
/// (`TodayHeroStyle`, round 7).
///
/// - The band (iPhone, iPad in compact width and narrow windows): the day type, a short phase pill
///   and ⓘ in one row; a 104 pt ring next to what's left ("890 kcal left") and one line with eaten,
///   the goal and what's planned; four small macro meters across, with the protein meals as dots
///   in a small row under them (round 9); today's checks as pills that wrap. The week average is in
///   the ⓘ and in Nutrients of the Day.
/// - The full card (round 6, the iPad and Mac day column, the tour's practice page): the ring with
///   what's left inside it next to eaten and the goal, the macro meters, protein meals as dots with
///   the week average, and today's checks at the foot.
///
/// A tap on the ring or the number switches between them (remembered on this device; round 9
/// dropped the chevron); a double tap opens the day's nutrients; swiping changes the day
/// (TodayView adds the swipe). VoiceOver reads the day-type chip, one summary of the numbers (with
/// actions for Log Food, Add Water, Nutrients of the Day, Show More or Less and the previous and
/// next day), the macros, the protein meals and the checks.
struct TodayHero: View {
    let day: DayKey
    let progress: DayProgress
    let focus: [Nutrient]
    var isTrainingDay = false
    /// The day type ("🏋️ Gym day"); nil without a plan with day types.
    var chip: CoachBoard.Chip? = nil
    /// Today's running phase; nil on other days and without one.
    var phase: TodayCoachPhaseLine? = nil
    /// "Week avg 2,380 of 2,400" (the full card adds "kcal"); nil without one.
    var weekAverage: String? = nil
    /// Protein meals of the day (the dots); nil without a protein rule or for a day still ahead.
    var protein: ProteinMeals.Day? = nil
    /// Today's checks (and later days'); nil for a past day (its checks are in the day tools).
    var checks: TodayCoachStripInput? = nil
    /// The iPad and Mac day column: the full card with a larger ring.
    var isWide = false
    /// Round 10: false while Today's compact coach card under it shows the day type, the phase and
    /// the checks (`TodayCoachCompactCard`); `chip` still names the goal ("Gym day goal").
    var showsCoach = true

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var ringBase: CGFloat = 160
    @ScaledMetric(relativeTo: .title) private var bandRingBase: CGFloat = 104
    @ScaledMetric(relativeTo: .largeTitle) private var bandNumberSize: CGFloat = NinaFont.heroSize
    /// The band or the full card (this device; `TodayHeroStyle.storageKey`).
    @AppStorage(TodayHeroStyle.storageKey) private var storedStyle = TodayHeroStyle.band.rawValue

    private var remaining: Double { progress.energyRemaining }

    /// The day column and the tour's practice page (whose steps point at the full card) always
    /// show the full card.
    private var canSwitch: Bool { !isWide && !app.isSandbox }

    private var style: TodayHeroStyle {
        guard canSwitch else { return .full }
        return TodayHeroStyle(rawValue: storedStyle) ?? .band
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if style == .band {
                band
            } else {
                full
            }
        }
        .padding(style == .band ? NinaSpace.l : NinaSpace.xl)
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
        .sensoryFeedback(NinaHaptic.selection, trigger: storedStyle)
        .task(id: day) {
            await watchWorkouts()
        }
    }

    /// The band or the full card, with the settle spring (none with Reduce Motion).
    private func switchStyle() {
        guard canSwitch else { return }
        NinaMotion.animate(NinaMotion.settle, reduceMotion: reduceMotion) {
            storedStyle = (style == .band ? TodayHeroStyle.full : .band).rawValue
        }
    }

    // MARK: The full card

    private var full: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: NinaSpace.l) {
                if hasHeader {
                    header
                    numbers
                } else {
                    // Round 10: without the chip and the phase (the coach card has them) no row
                    // for ⓘ alone – it sits at the numbers' top right, as on the band, outside
                    // their one VoiceOver element (also in the iPad and Mac day column).
                    numbers
                        .overlay(alignment: .topTrailing) {
                            headerTools
                        }
                }
                macros
                footer
            }
            // Under a hairline, with its own gap: nothing at all while there is nothing to show.
            if showsCoach, let checks {
                TodayCoachChecks(day: day, input: checks)
            }
        }
        .transition(.opacity)
    }

    // MARK: The band

    private var band: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                if hasHeader {
                    bandHeader
                }
                bandNumbers
                bandMacros
            }
            // The pills wrap (round 9): no row that scrolls sideways with a half-cut pill at its end.
            if showsCoach, let checks {
                TodayCoachChecks(day: day, input: checks)
            }
        }
        .transition(.opacity)
    }

    /// The chip, a short phase pill and ⓘ; the phase pill goes first when it gets tight (it is on
    /// the full card and in Progress).
    @ViewBuilder
    private var bandHeader: some View {
        HStack(alignment: .center, spacing: NinaSpace.xs) {
            if typeSize.isAccessibilitySize {
                leadingHeader
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: NinaSpace.s) {
                        if let chip = headerChip { TodayCoachChip(chip: chip, day: day) }
                        if let phase = headerPhase { TodayCoachPhaseStatus(line: phase, showsStatus: false) }
                        InfoButton(heroInfo.title, heroInfo.text)
                    }
                    leadingHeader
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// The ring next to what's left and the line under it; at the accessibility sizes the ring
    /// stacks above. Tap: the full card; double tap: Nutrients of the Day (VoiceOver: the actions
    /// Show More / Show Less).
    /// Without a header row, ⓘ sits next to the numbers – outside their one VoiceOver element, so
    /// it stays reachable on its own.
    /// At the accessibility sizes (the ring centred over the figures) ⓘ sits in the ring's row,
    /// at its right, so the ring is centred on the card as on the full card.
    @ViewBuilder
    private var bandNumbers: some View {
        if hasHeader {
            bandSummary
        } else if typeSize.isAccessibilitySize {
            bandSummary
                .overlay(alignment: .topTrailing) {
                    headerTools
                }
        } else {
            HStack(alignment: .center, spacing: NinaSpace.xs) {
                bandSummary
                headerTools
            }
        }
    }

    /// The ring and the figures: one VoiceOver element with the day's actions.
    private var bandSummary: some View {
        withDayActions(Group {
            if typeSize.isAccessibilitySize {
                // The ring centred (round 10), as on the full card; the figures stay at the left.
                VStack(alignment: .leading, spacing: NinaSpace.m) {
                    bandRing
                        .frame(maxWidth: .infinity)
                    bandFigures
                }
            } else {
                HStack(alignment: .center, spacing: NinaSpace.l) {
                    bandRing
                    bandFigures
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .onTapGesture(count: 2) { app.sheet = .dayNutrition(day) }
        .onTapGesture { switchStyle() })
    }

    /// Without a header row: ⓘ next to the numbers.
    private var headerTools: some View {
        InfoButton(heroInfo.title, heroInfo.text)
    }

    /// 104 pt (scaling with the text from 96 to 132); the line an eighth of it.
    private var bandRingSide: CGFloat {
        min(max(bandRingBase, 96), 132)
    }

    private var bandRing: some View {
        ZStack {
            ProgressRing(progress: progress.energyFraction, lineWidth: bandRingSide * 0.12, planned: plannedFraction,
                         gapColor: NinaColor.card)
            if isPastOnTrack {
                Image(systemName: "checkmark")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(NinaColor.accent)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        .frame(width: bandRingSide, height: bandRingSide)
    }

    /// "890 kcal left" over "1,260 eaten · goal 2,150 · 577 planned".
    private var bandFigures: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                    bandNumber
                    bandNumberUnit
                }
                VStack(alignment: .leading, spacing: 0) {
                    bandNumber
                    bandNumberUnit
                }
            }
            bandLine
        }
    }

    private var bandNumber: some View {
        Text(Fmt.energy(abs(remaining), showUnit: false))
            .font(NinaFont.hero(min(bandNumberSize, 64)))
            .contentTransition(.numericText(value: remaining))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private var bandNumberUnit: some View {
        Text(remaining >= 0 ? "kcal left" : "kcal over")
            .font(NinaFont.label)
            .foregroundStyle(remaining >= 0 ? Color.secondary : NinaColor.outsideInk)
            .lineLimit(1)
    }

    /// One line where it fits, else eaten and the goal over what's planned, else wrapped.
    private var bandLine: some View {
        ViewThatFits(in: .horizontal) {
            Text(bandLineParts.joined(separator: " · "))
                .lineLimit(1)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(bandLineParts.prefix(2).joined(separator: " · "))
                    .lineLimit(1)
                if bandLineParts.count > 2 {
                    Text(bandLineParts.dropFirst(2).joined(separator: " · "))
                        .lineLimit(1)
                }
            }
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                ForEach(bandLineParts, id: \.self) { (part: String) in
                    Text(part)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(NinaFont.note)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    /// "1,260 eaten", "goal 2,150" ("budget 2,450" with activity from Apple Health), "577 planned".
    private var bandLineParts: [String] {
        var parts = ["\(Fmt.energy(progress.energyEaten, showUnit: false)) eaten"]
        let word = progress.activityBonus > 0 ? "budget" : "goal"
        parts.append("\(word) \(Fmt.energy(progress.energyBudget, showUnit: false))")
        if progress.totals.plannedCount > 0 {
            parts.append("\(Fmt.energy(progress.totals.planned.energy, showUnit: false)) planned")
        }
        return parts
    }

    /// Small meters, four across (round 9: no dots in a label, so the four fit); the protein
    /// meals' dots in a small row of their own under them, when the plan asks for protein meals.
    private var bandMacros: some View {
        let meters: [MacroMeter] = focus.prefix(4).map { (nutrient: Nutrient) -> MacroMeter in
            MacroMeter(nutrient, value: progress.totals.eaten.value(nutrient),
                       target: progress.targets.target(for: nutrient) ?? 0)
        }
        return VStack(alignment: .leading, spacing: NinaSpace.s) {
            MacroMeters(meters, style: .compact)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Nutrients")
            if let dots = proteinDay {
                bandProteinMeals(dots)
            }
        }
    }

    /// A past day with nothing eaten or planned: no "Protein meals ○ ○ ○" on the band or the full
    /// card (the day's meals say it is empty, and the room goes to them).
    private var isEmptyPastDay: Bool {
        day < app.today && progress.totals.eatenCount == 0 && progress.totals.plannedCount == 0
    }

    /// "Protein meals ● ○ ○" under the band's meters.
    private func bandProteinMeals(_ day: ProteinMeals.Day) -> some View {
        HStack(alignment: .center, spacing: NinaSpace.s) {
            Text("Protein meals")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            let dots = MacroMeter.Dots(filled: day.counted, total: day.target, spoken: "protein meals \(day.text)")
            MacroMeterDots(dots: dots, color: NinaColor.protein)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Protein meals, \(day.text)")
        .accessibilityHint("Meals that reached your protein minimum")
    }

    // MARK: Workout from Apple Health

    /// While today is shown: today's workouts are read again every few minutes (a workout that just
    /// ended shows up without leaving the app – `TodayWorkoutCard` asks about it). Read live from
    /// Apple Health, never stored.
    private func watchWorkouts() async {
        guard day == app.today else { return }
        let reader = app.health.bodyData
        while !Task.isCancelled {
            await reader.refreshWorkoutsIfStale()
            try? await Task.sleep(for: .seconds(HealthBodyReader.workoutsMaxAge))
        }
    }

    // MARK: Header

    private var hasHeader: Bool { headerChip != nil || headerPhase != nil }

    /// The chip in the header; nil while the coach card has it.
    private var headerChip: CoachBoard.Chip? { showsCoach ? chip : nil }

    /// The phase in the header; nil while the coach card has it.
    private var headerPhase: TodayCoachPhaseLine? { showsCoach ? phase : nil }

    /// The full card's header: the chip, the phase and ⓘ (a tap on the ring goes back to the band).
    private var header: some View {
        HStack(alignment: .top, spacing: NinaSpace.xs) {
            headerContent
        }
    }

    /// The chip and the phase side by side; the phase's status words go first when it gets tight,
    /// then the phase moves to a line of its own (always at the accessibility sizes).
    @ViewBuilder
    private var headerContent: some View {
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
            if let chip = headerChip {
                TodayCoachChip(chip: chip, day: day)
            } else if let phase = headerPhase {
                TodayCoachPhaseStatus(line: phase, showsStatus: true)
            }
            InfoButton(heroInfo.title, heroInfo.text)
        }
    }

    @ViewBuilder
    private func phaseStatus(full: Bool) -> some View {
        if headerChip != nil, let phase = headerPhase {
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
        let pace: TodayInfo.Note? = headerPhase.map { (line: TodayCoachPhaseLine) -> TodayInfo.Note in
            TodayInfo.phase(status: line.status, tone: line.tone, isPaused: line.isPaused, hasPace: line.hasPace)
        }
        let note = TodayInfo.hero(calories: calories, dayType: type, phase: pace, mealProtein: proteinDay != nil)
        // The band leaves the week average out: it is here (and in Nutrients of the Day).
        guard style == .band, let weekAverage else { return note }
        return TodayInfo.Note(title: note.title, text: note.text + "\n\n" + TodayInfo.weekAverage(weekAverage))
    }

    // MARK: Ring and numbers

    /// The ring next to eaten and the goal; in the iPad and Mac day column (about 270 pt wide) the
    /// ring is centred with the numbers in a row under it, at the accessibility sizes with the
    /// numbers stacked under it. One VoiceOver element with the day's actions.
    private var numbers: some View {
        withDayActions(Group {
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
        .contentShape(.rect)
        .onTapGesture(count: 2) { app.sheet = .dayNutrition(day) }
        .onTapGesture { switchStyle() })
    }

    /// One VoiceOver element with the day's summary and actions (the band and the full card).
    private func withDayActions<Content: View>(_ content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summaryText)
            .accessibilityAction(named: "Log Food") { app.sheet = .addFood(day: day, meal: nil) }
            .accessibilityAction(named: "Add Water") { app.addWater(app.settings.waterGlass, day: day) }
            .accessibilityAction(named: "Nutrients of the Day") { app.sheet = .dayNutrition(day) }
            .accessibilityActions {
                if canSwitch {
                    Button(style == .band ? "Show More" : "Show Less") { switchStyle() }
                }
            }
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

    /// "Planned" over its number, for the row under the ring (round 9: no dashed circle – the
    /// ring draws planned food as dots).
    private var plannedStat: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text("Planned")
                .foregroundStyle(.secondary)
                .font(NinaFont.label)
                .lineLimit(1)
            MetricText(value: Fmt.energy(progress.totals.planned.energy, showUnit: false), unit: "kcal",
                       font: NinaFont.metricM, numericValue: progress.totals.planned.energy, tint: Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    /// "577 kcal planned" on one line (round 9: no dashed circle, as on the band); where that
    /// doesn't fit, "577 planned", then wrapped.
    @ViewBuilder
    private var plannedLine: some View {
        if progress.totals.plannedCount > 0 {
            ViewThatFits(in: .horizontal) {
                plannedText(Fmt.energy(progress.totals.planned.energy))
                    .lineLimit(1)
                plannedText(Fmt.energy(progress.totals.planned.energy, showUnit: false))
                    .lineLimit(1)
                plannedText(Fmt.energy(progress.totals.planned.energy))
                    .fixedSize(horizontal: false, vertical: true)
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

    /// Only with meals that count and a target; none on an empty past day (band and full card alike).
    private var proteinDay: ProteinMeals.Day? {
        guard let protein, protein.target > 0, !isEmptyPastDay else { return nil }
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
            // With its unit: after "Protein ● ○ ○" a bare "2,361 of 2,425" read as grams.
            Text("\(weekAverage) kcal")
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

/// The summary card's old name: TodayView builds the hero through it.
typealias DaySummaryCard = TodayHero

/// The summary card's two looks (round 7): the band – the ring, what's left, the macros and the
/// checks in about 230 pt, the default – and the full card. A tap on the ring or the number
/// switches; this device remembers it.
enum TodayHeroStyle: String, Sendable {
    case band, full

    static let storageKey = "nina.today.heroStyle"

    /// Screenshots start from the band, `-DemoScreen today-full` from the full card.
    static func prepareDemo(screen: String?) {
        UserDefaults.standard.set(screen == "today-full" ? full.rawValue : band.rawValue, forKey: storageKey)
    }
}
