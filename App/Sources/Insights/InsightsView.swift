import SwiftUI
import SwiftData
import Charts
import BinisoftKit
import NinaCore

enum InsightRange: Int, CaseIterable, Identifiable {
    case week = 7, month = 30, quarter = 90, year = 365
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .week: "Week"
        case .month: "Month"
        case .quarter: "3 Months"
        case .year: "Year"
        }
    }

    /// "week", "month", "3 months", "year" ("Shows the last 3 months").
    var spokenPeriod: String {
        switch self {
        case .week: "week"
        case .month: "month"
        case .quarter: "3 months"
        case .year: "year"
        }
    }
}

/// Everything Insights shows for a period, computed once per data change. Averages, the
/// balance, day types, protein meals, rhythm and the measured maintenance count finished days
/// only: today counts once it's over, and days marked "Log Is Incomplete" never do. The chart
/// and the consistency grid show every day.
struct InsightData {
    struct DayPoint: Identifiable {
        let day: DayKey
        let date: Date
        let energy: Double
        let target: Double
        /// "On track", "Over", "Under", "Today" (logged, not over yet) or "Not logged".
        let verdict: String
        let logged: Bool
        var id: String { day.rawValue }
        var isToday: Bool { verdict == InsightVerdict.today }
    }

    /// The weight card's header: the 7-day average of the morning weights, as Body, Today and the
    /// check-in show it, else the trend.
    struct WeightHeader {
        let hasWeighIns: Bool
        let average: Double?
        let trend: Double?
    }

    let range: InsightRange
    let points: [DayPoint]
    /// Over the finished days.
    let stats: Insights.PeriodStats
    /// Every logged day of the period, today included (the consistency grid).
    let loggedDays: Int
    let streak: (current: Int, best: Int)
    let entries: [EntryFacts]
    let weight: WeightHeader
    let maintenance: Insights.Maintenance?
    /// The targets averaged over the finished days (each day with its own day type's grams).
    let targets: DailyTargets
    /// "Protein meals 21 of 28" over the finished days (nil without a per-meal minimum).
    let proteinMeals: ProgressProteinMeals?
    /// Eaten vs. target per day type (plans with 2 or more day types).
    let typeAverages: [ProgressTypeAverage]
    /// The long-term body goal, compact (nil without one).
    let goal: BodyPageGoal?
    /// The finished logged days' macros per week (per day on the Week page), for the stacked bars.
    let macroBuckets: [Insights.MacroBucket]

    /// Today is logged (its bar shows in the "Today" style).
    var showsToday: Bool { points.contains { $0.isToday } }

    /// The period's numbers. The entries (thousands on the Year page, each with its nutrients
    /// decoded), the water and the streak's days are read off the main thread (`readPeriod`); the
    /// rest is worked out here.
    @MainActor
    static func load(app: AppModel, range: InsightRange) async -> InsightData {
        let today = app.today
        let start = today.adding(days: -(range.rawValue - 1))
        let period: PeriodReading
        if app.isSandbox || app.launch.isDemo {
            // In-memory stores (the demo, the tour's practice page): read on the main context.
            period = readPeriod(context: app.container.mainContext, from: start, through: today)
        } else {
            period = await readPeriod(container: app.container, from: start, through: today)
        }
        let store = app.store
        let settings = app.settings
        let waterByDay = period.waterByDay
        let facts = period.facts
        let factsByDay = Dictionary(grouping: facts, by: \.day)
        let days = DayKey.range(start, through: today)
        let totals = days.map { DayTotals(day: $0, entries: factsByDay[$0] ?? [], water: waterByDay[$0.rawValue] ?? 0) }
        var mealTimes: [DayKey: (first: Int, last: Int)] = [:]
        for (day, list) in factsByDay {
            let minutes = list.filter { $0.status == .eaten }.map { ClockTime.minutes(of: $0.time) }
            if let first = minutes.min(), let last = minutes.max() { mealTimes[day] = (first, last) }
        }
        let incomplete = store.incompleteDays(from: start, through: today)
        let unfinished = Insights.unfinishedDays(totals, today: today, incomplete: incomplete)
        let finished = totals.filter { !unfinished.contains($0.day) }
        let stats = Insights.stats(totals: totals, targets: { settings.targets(for: $0) }, mealTimes: mealTimes,
                                   excluding: unfinished)
        let points = totals.map { point(for: $0, today: today, settings: settings) }
        let signal = store.weightSignal(adding: app.healthWeightReadings, settings: settings)
        return InsightData(range: range, points: points, stats: stats, loggedDays: totals.filter(\.isLogged).count,
                           streak: Insights.streaks(logged: period.streakDays, today: today),
                           entries: facts.filter { $0.status == .eaten },
                           weight: WeightHeader(hasWeighIns: !signal.days.isEmpty || !signal.others.isEmpty,
                                                average: signal.average(on: today).value, trend: signal.trend(on: today)),
                           maintenance: measuredMaintenance(app: app, signal: signal, start: start, totals: totals),
                           targets: stats.averageTargets,
                           proteinMeals: ProgressInsights.proteinMeals(totals: finished, settings: settings, incomplete: incomplete),
                           typeAverages: ProgressInsights.typeAverages(totals: finished, settings: settings, incomplete: incomplete),
                           goal: ProgressInsights.goal(app: app),
                           macroBuckets: Insights.macroBuckets(totals, excluding: unfinished, weekly: range != .week))
    }

    private static func point(for total: DayTotals, today: DayKey, settings: NinaSettings) -> DayPoint {
        let targets = settings.targets(for: total.day)
        let verdict: String
        if !total.isLogged {
            verdict = InsightVerdict.notLogged
        } else if total.day >= today {
            verdict = InsightVerdict.today
        } else {
            switch DayProgress(totals: total, targets: targets).verdict {
            case .onTrack: verdict = InsightVerdict.onTrack
            case .over: verdict = InsightVerdict.over
            case .under: verdict = InsightVerdict.under
            }
        }
        return DayPoint(day: total.day, date: total.day.date(), energy: total.eaten.energy, target: targets.energy,
                        verdict: verdict, logged: total.isLogged)
    }

    /// What the page reads from the store, as plain values.
    struct PeriodReading: Sendable {
        /// The period's entries, oldest first (`NinaStore.entries(from:through:)`).
        var facts: [EntryFacts]
        /// Water per day (`NinaStore.water(from:through:)`), by the day's raw value.
        var waterByDay: [String: Double]
        /// The days with something eaten in the 400 days through the period's end (the streak),
        /// read without the entries' nutrients.
        var streakDays: Set<DayKey>
    }

    /// Reads the period in a context of its own, off the main thread (PERF-5): the same fetches
    /// as the store's, handing back only plain values. Saves reach Insights after they are
    /// written (`dataVersion`), so a context of its own sees them.
    static func readPeriod(container: ModelContainer, from start: DayKey, through end: DayKey) async -> PeriodReading {
        let read = Task.detached(priority: .userInitiated) { () -> PeriodReading in
            InsightData.readPeriod(context: ModelContext(container), from: start, through: end)
        }
        return await read.value
    }

    /// The period's entries, water and streak days from `context`, used only where it is called.
    static func readPeriod(context: ModelContext, from start: DayKey, through end: DayKey) -> PeriodReading {
        let first = start.rawValue, last = end.rawValue
        let streakFirst = end.adding(days: -400).rawValue
        let eaten = EntryStatus.eaten.rawValue
        let entries = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.day >= first && $0.day <= last && $0.deletedAt == nil },
            sortBy: [SortDescriptor(\.day), SortDescriptor(\.time)]
        )
        let facts: [EntryFacts] = ((try? context.fetch(entries)) ?? []).map(\.facts)
        let water = FetchDescriptor<WaterLog>(
            predicate: #Predicate<WaterLog> { $0.day >= first && $0.day <= last && $0.deletedAt == nil }
        )
        var waterByDay: [String: Double] = [:]
        for log in (try? context.fetch(water)) ?? [] {
            waterByDay[log.day, default: 0] += log.amount
        }
        var streak = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.day >= streakFirst && $0.day <= last && $0.deletedAt == nil && $0.status == eaten }
        )
        streak.propertiesToFetch = [\.day, \.time]
        let days = Set(((try? context.fetch(streak)) ?? []).map(\.dayKey))
        return PeriodReading(facts: facts, waterByDay: waterByDay, streakDays: days)
    }

    /// Measured maintenance as the coach reads it: the morning weights (typed and live Apple
    /// Health), the 28 days through yesterday, without days marked "Log Is Incomplete" or paused.
    @MainActor
    private static func measuredMaintenance(app: AppModel, signal: WeightSignal, start: DayKey,
                                            totals: [DayTotals]) -> Insights.Maintenance? {
        let store = app.store
        let plan = app.settings.plan
        let yesterday = app.today.adding(days: -1)
        let longStart = yesterday.adding(days: -27)
        let longTotals: [DayTotals]
        if start <= longStart {
            longTotals = totals.filter { $0.day >= longStart && $0.day <= yesterday }
        } else {
            let more = store.entries(from: longStart, through: yesterday).map(\.facts)
            let byDay = Dictionary(grouping: more, by: \.day)
            longTotals = DayKey.range(longStart, through: yesterday).map { DayTotals(day: $0, entries: byDay[$0] ?? []) }
        }
        // The coach's rule: paused and incomplete days left out, and the window never spans a pause.
        return CoachMaintenance.measured(totals: longTotals, weights: signal.morningWeights, through: yesterday,
                                         today: app.today, incomplete: store.incompleteDays(from: longStart, through: yesterday),
                                         plan: plan)
    }
}

/// The verdict names of the calories chart and the consistency grid.
enum InsightVerdict {
    static let onTrack = "On track"
    static let over = "Over"
    static let under = "Under"
    static let today = "Today"
    static let notLogged = "Not logged"
}

/// Progress → Nutrition (iPhone, iPad) and the Mac's Nutrition: the period as chips (Week · Month ·
/// 3 Months · Year; round 7), then the calories with the goal band, by day type, the consistency calendar, the
/// macros per week, fiber/sugar/fat/salt, top foods, the rhythm, the body goal and the weight with
/// the measured maintenance.
struct InsightsView: View {
    /// "Progress" under the Progress tab (with the Body | Nutrition picker), "Nutrition" on the Mac.
    let title: String

    @Environment(AppModel.self) private var app
    @AppStorage("nina.insights.range") private var range: InsightRange = .month
    /// The tape formula picked on this device (the compact body goal can depend on it).
    @AppStorage(BodyPageKeys.navyFormula) private var navyFormula = ""
    @State private var data: InsightData?
    @State private var topNutrient: Nutrient? = nil
    /// iPad and Mac: the cards under the calories in two columns.
    @State private var isWide = false

    init(title: String = "Nutrition") {
        self.title = title
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: NinaSpace.m) {
                    rangeChips
                    if let data {
                        cards(data)
                    } else {
                        ProgressView().padding(NinaSpace.huge)
                    }
                }
                .onGeometryChange(for: Bool.self) { proxy in
                    proxy.size.width >= 700
                } action: { newValue in
                    isWide = newValue
                }
                .padding(.horizontal, NinaSpace.l)
                .padding(.vertical, NinaSpace.m)
                .readableWidth(920)
            }
            .task {
                // `-DemoScreen score-week`: the nutrition score card at the top (round 10).
                guard app.launch.screen == "score-week" else { return }
                try? await Task.sleep(for: .milliseconds(1200))
                scroll.scrollTo(NutritionScoreCard.cardID, anchor: .top)
            }
        }
        .background(NinaColor.screen)
        .navigationTitle(title)
        .toolbar { toolbar }
        .task(id: loadKey) {
            let loaded = await InsightData.load(app: app, range: range)
            // A newer key (another change, another range) loads again.
            guard !Task.isCancelled else { return }
            data = loaded
        }
    }

    /// Reload on range and data changes, when Apple Health weights arrive (read live, never
    /// stored) and when a tape formula is picked.
    private var loadKey: String {
        "\(range.rawValue)-\(app.dataVersion)-\(app.health.weightsVersion)-\(navyFormula)"
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Log Weight…", systemImage: "scalemass") { app.sheet = .weight(nil) }
                Button("Goals & Plan…", systemImage: "target") { app.sheet = .goals }
            } label: {
                Label("More", systemImage: "ellipsis")
            }
        }
    }

    /// The period as chips over the cards: all four in view, one tap each (round 7; it was a menu
    /// in the toolbar). They wrap at the large text sizes.
    private var rangeChips: some View {
        NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.s) {
            ForEach(InsightRange.allCases) { (option: InsightRange) in
                FilterChip(option.title, isOn: range == option) {
                    range = option
                }
                .accessibilityHint("Shows the last \(option.spokenPeriod)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(NinaHaptic.selection, trigger: range)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Period")
    }

    // MARK: Cards

    /// The calories first (full width), then the rest – in two columns on a wide screen. The cards
    /// made of averages wait for a finished day (today counts once it's over).
    @ViewBuilder
    private func cards(_ data: InsightData) -> some View {
        if data.loggedDays == 0 {
            NinaEmptyState("Nothing logged in this period",
                           message: "Insights fill up as you log. Importing your history from another app works too.",
                           art: .symbol("chart.bar.xaxis"),
                           primary: NinaEmptyAction("Log Food", symbol: "plus") { app.addFood(day: app.today) },
                           secondary: widerRangeAction)
        } else {
            InsightsCaloriesCard(data: data)
        }
        if isWide {
            LazyVGrid(columns: columns, alignment: .leading, spacing: NinaSpace.m) {
                restCards(data)
            }
        } else {
            restCards(data)
        }
    }

    /// "Show the Last Month": one period longer, where older days may be logged (none after Year).
    private var widerRangeAction: NinaEmptyAction? {
        guard let days = CaloriesFocus.widerPeriod(than: range.rawValue), let wider = InsightRange(rawValue: days) else {
            return nil
        }
        return NinaEmptyAction("Show the Last \(wider.spokenPeriod.capitalized)", symbol: "calendar") {
            range = wider
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: NinaSpace.m, alignment: .top), count: 2)
    }

    @ViewBuilder
    private func restCards(_ data: InsightData) -> some View {
        if data.loggedDays > 0 {
            if NutritionScoreData.isOn(app) {
                // Round 10: this week's nutrition score and the last 8 weeks (NutritionScoreCard.swift).
                NutritionScoreCard()
                    .id(NutritionScoreCard.cardID)
            }
            if !data.typeAverages.isEmpty {
                ProgressTypeAveragesCard(rows: data.typeAverages)
            }
            InsightsConsistencyCard(data: data)
            if data.stats.loggedDays > 0 {
                InsightsMacrosCard(data: data)
                nutrientsCard(data)
            }
            MarkersCard() // the last 7 days against reference values (MarkersCard.swift)
            topFoodsCard(data)
            if data.stats.loggedDays > 0 {
                rhythmCard(data)
            }
            PatternsCard() // what repeats in the last 8 weeks (PatternsCard.swift)
        }
        if let goal = data.goal {
            ProgressGoalCard(goal: goal)
        }
        weightCard(data)
    }

    private func nutrientsCard(_ data: InsightData) -> some View {
        let average = data.stats.average
        return NinaCard("Fiber, sugar, fat & salt", symbol: "leaf.fill",
                        footer: "Sugar, saturated fat and salt are limits (WHO): less is better. Fiber and water are goals.") {
            VStack(spacing: NinaSpace.m) {
                NutrientBar(nutrient: .fiber, value: average.value(.fiber), target: data.targets.fiber)
                NutrientBar(nutrient: .sugar, value: average.value(.sugar), target: data.targets.sugarMax)
                NutrientBar(nutrient: .saturatedFat, value: average.value(.saturatedFat), target: data.targets.saturatedFatMax)
                NutrientBar(nutrient: .sodium, value: average.value(.sodium), target: data.targets.sodiumMax)
                NutrientBar(nutrient: .water, value: data.stats.averageWater, target: data.targets.water)
            }
        }
    }

    private func topFoodsCard(_ data: InsightData) -> some View {
        let top = Insights.topFoods(data.entries, by: topNutrient, limit: 8)
        return NinaCard("Top foods", symbol: "trophy.fill") {
            NinaFlow(spacing: NinaSpace.s) {
                FilterChip("Most Often", isOn: topNutrient == nil) { topNutrient = nil }
                FilterChip("Calories", isOn: topNutrient == .energy) { topNutrient = .energy }
                FilterChip("Protein", isOn: topNutrient == .protein) { topNutrient = .protein }
                FilterChip("Sugar", isOn: topNutrient == .sugar) { topNutrient = .sugar }
            }
            VStack(spacing: NinaSpace.s) {
                ForEach(Array(top.enumerated()), id: \.element.id) { index, rank in
                    InsightsTopFoodRow(index: index, rank: rank, nutrient: topNutrient)
                }
            }
        }
    }

    private func rhythmCard(_ data: InsightData) -> some View {
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let weekdays = (1...7).map { WeekdayValue(name: names[$0 - 1], value: data.stats.byWeekday[$0] ?? 0) }
        return NinaCard("Rhythm", symbol: "clock.fill", footer: "Average calories per weekday – weekends often look different.") {
            NinaFlow(spacing: NinaSpace.xxl, lineSpacing: NinaSpace.m, alignment: .top) {
                if let first = data.stats.firstMealMinutes {
                    StatTile(title: "First meal, avg", value: Fmt.clock(first))
                }
                if let last = data.stats.lastMealMinutes {
                    StatTile(title: "Last meal, avg", value: Fmt.clock(last))
                }
                if let first = data.stats.firstMealMinutes, let last = data.stats.lastMealMinutes, last > first {
                    StatTile(title: "Eating window", value: "\((last - first) / 60) h \((last - first) % 60) min")
                }
            }
            Chart {
                ForEach(weekdays) { (day: WeekdayValue) in
                    BarMark(x: .value("Weekday", day.name), y: .value("Energy", day.value))
                        .foregroundStyle(NinaColor.accent)
                        .cornerRadius(NinaChart.barCornerRadius)
                }
            }
            .ninaChartAxes(yValues: 3, xValues: 7)
            .frame(height: 140)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Average calories per weekday")
            .accessibilityValue(weekdays.map { "\($0.name) \(Fmt.energy($0.value))" }.joined(separator: ", "))
        }
    }

    /// The weight chart lives on the Body page; here the 7-day average (as Body shows it), a way
    /// there and the measured maintenance (it comes from your intake).
    private func weightCard(_ data: InsightData) -> some View {
        NinaCard("Weight", symbol: "scalemass.fill", tint: NinaColor.body, value: weightHeader(data.weight)) {
            if !data.weight.hasWeighIns {
                Text("Log your weight (or allow Apple Health) to see your measured maintenance calories.")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Log Weight", systemImage: "plus") { app.sheet = .weight(nil) }
                    .ninaCardAction()
            } else {
                Text("Your weight chart, measurements and body fat are on the Body page.")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Open Body", systemImage: "figure") { app.showProgress(.body) }
                .ninaLink()
            if let maintenance = data.maintenance {
                Divider()
                MaintenanceView(maintenance: maintenance)
            }
        }
    }

    /// "7-day avg 67.1 kg", else "Trend 67.0 kg" while there aren't four morning weigh-ins in the week.
    private func weightHeader(_ weight: InsightData.WeightHeader) -> String? {
        if let average = weight.average { return "7-day avg \(Fmt.kilograms(average))" }
        if let trend = weight.trend { return "Trend \(Fmt.kilograms(trend))" }
        return nil
    }
}

/// "1  🍌 Banana  12×  1,260 kcal".
private struct InsightsTopFoodRow: View {
    let index: Int
    let rank: Insights.FoodRank
    let nutrient: Nutrient?

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            Text("\(index + 1)")
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
                .frame(minWidth: 18)
            CategoryBadge(category: rank.category, emoji: FoodEmoji.emoji(for: [rank.name], category: rank.category), size: 28)
            Text(rank.name)
                .font(NinaFont.row)
                .lineLimit(1)
            Spacer(minLength: NinaSpace.s)
            Text("\(rank.count)×")
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
            if let nutrient {
                Text(Fmt.nutrient(rank.total.value(nutrient), nutrient))
                    .font(NinaFont.metricXS)
                    .frame(minWidth: 80, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct WeekdayValue: Identifiable {
    let name: String
    let value: Double
    var id: String { name }
}

/// "Your measured maintenance": one big number with its ⓘ, then what your intake and weight trend
/// say, with your numbers.
struct MaintenanceView: View {
    let maintenance: Insights.Maintenance
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Text("Measured maintenance")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
                .info(BodyPageInfo.maintenance)
            MetricText(value: Fmt.energy(maintenance.kilocalories, showUnit: false), unit: "kcal a day", font: NinaFont.metricL,
                       numericValue: maintenance.kilocalories.rounded(), tint: NinaColor.accent)
            Text(explanation)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Use for My Goal…") { app.sheet = .goals }
                .font(.subheadline.weight(.semibold))
                .ninaLink()
        }
    }

    /// Up to yesterday, with the weight trend of the morning weigh-ins (the coach's numbers).
    private var explanation: String {
        let sign = maintenance.weightChange >= 0 ? "+" : "−"
        let change = sign + Fmt.kilograms(abs(maintenance.weightChange), decimals: 2)
        return "Over \(maintenance.days) days up to yesterday you ate \(Fmt.energy(maintenance.averageIntake)) on average "
            + "and the trend of your morning weigh-ins changed by \(change). One kg of body weight is about 7,700 kcal, "
            + "so your body burns about \(Fmt.energy(maintenance.kilocalories)) a day. "
            + "Confidence: \(maintenance.confidence.rawValue) (\(maintenance.loggedDays) logged days; days marked incomplete and paused days left out)."
    }
}
