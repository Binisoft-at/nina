import SwiftUI
import SwiftData
import NinaCore

/// The watch's three pages, scrolled with the Digital Crown (round 6, reordered in round 7):
/// Today (the rings with what's left, Up next, the priorities; water and Log in the corners), Log
/// (the foods with ⊕, saved meals and today's entries; dictation, Quick Calories and water float
/// at the bottom) and Coach (the checks as
/// tiles, the weigh-in, the pace – with a set-up coach plan). Each page sits on the forest brand
/// background (black while the screen is dimmed); the Undo of the last write floats at the bottom
/// of whichever page is on screen.
struct WatchHomeView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        WatchPagesView(day: model.homeDay)
            .id(model.homeDay)
    }
}

/// The colours of the watch pages (always dark): the forest gradient fading to black, a body tint
/// for the weigh-in and tape screens.
enum WatchStyle {
    static let background = LinearGradient(colors: [NinaColor.forest, NinaColor.forestDeep, Color.black],
                                           startPoint: .top, endPoint: .bottom)
    static let bodyBackground = LinearGradient(colors: [NinaColor.body.opacity(0.55), Color.black],
                                               startPoint: .top, endPoint: .bottom)
    /// A tile, a card or a capsule on the background.
    static let fill = Color.white.opacity(0.14)

    /// A page's background: the forest gradient, plain black while the screen is dimmed (Always
    /// On: little light, nothing that draws the eye). For every page:
    /// `.containerBackground(WatchStyle.page(isDimmed), for: .tabView)`.
    static func page(_ isDimmed: Bool) -> AnyShapeStyle {
        isDimmed ? AnyShapeStyle(Color.black) : AnyShapeStyle(background)
    }
}

/// The day's totals the pages share.
struct WatchDayNumbers {
    let targets: DailyTargets
    /// What the budget gains from activity (the iPhone's Apple Health, "Add to my budget").
    let bonus: Double
    let eaten: NutrientValues
    /// Planned and not eaten yet (the ring's beads).
    let plannedEnergy: Double
    let water: Double

    var budget: Double { targets.energy + bonus }
    var remaining: Double { budget - eaten.energy }
}

private struct WatchPagesView: View {
    let day: DayKey
    @Environment(WatchModel.self) private var model
    @Query private var entries: [LogEntry]
    @Query private var water: [WaterLog]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isDimmed
    @Environment(\.scenePhase) private var scenePhase

    init(day: DayKey) {
        self.day = day
        let key = day.rawValue
        _entries = Query(filter: #Predicate<LogEntry> { $0.day == key && $0.deletedAt == nil }, sort: \LogEntry.time)
        _water = Query(filter: #Predicate<WaterLog> { $0.day == key && $0.deletedAt == nil })
    }

    private var numbers: WatchDayNumbers {
        let settings = model.settings
        let eaten = NutrientValues.sum(entries.filter(\.isEaten).map(\.values))
        // With the activity bonus from the iPhone's Apple Health, like the iPhone's ring.
        let bonus = day == model.homeDay ? model.activityBonus : 0
        let planned = entries.filter(\.isPlanned).map(\.energy).reduce(0, +)
        return WatchDayNumbers(targets: settings.targets(for: day), bonus: bonus, eaten: eaten, plannedEnergy: planned,
                               water: water.map(\.amount).reduce(0, +))
    }

    /// The Coach page is there with a set-up plan (its content loads a moment later).
    private var hasCoach: Bool { model.settings.plan.isSetUp }

    private var page: Binding<WatchPage> {
        Binding(get: { model.page }, set: { model.page = $0 })
    }

    private var route: Binding<WatchRoute?> {
        Binding(get: { model.route }, set: { model.route = $0 })
    }

    /// The pages' clock runs only while the screen is up and bright.
    private var clockKey: String {
        "\(day.rawValue)-\(scenePhase == .active)-\(isDimmed)"
    }

    var body: some View {
        let numbers = self.numbers
        // The demo's look (`:aod`, `:ax`) on each page and screen too: the pages are hosted on
        // their own, where the look set around the NavigationStack (NinaWatchApp) doesn't reach.
        // Without a demo it changes nothing.
        let look = WatchDemoLook(demo: model.demo)
        TabView(selection: page) {
            WatchTodayPage(numbers: numbers)
                .modifier(look)
                .tag(WatchPage.today)
            WatchLogPage(day: day, entries: entries, numbers: numbers)
                .modifier(look)
                .tag(WatchPage.log)
            if hasCoach {
                WatchCoachPage()
                    .modifier(look)
                    .tag(WatchPage.coach)
            }
        }
        .tabViewStyle(.verticalPage)
        .overlay(alignment: .bottom) {
            undoBar
        }
        .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: model.undo?.id)
        .navigationDestination(item: route) { (route: WatchRoute) in
            // A new route while one is on screen (a link, Up next) starts that screen afresh, so the
            // amount's Crown steps and dictation's lines never stay from the route before.
            destination(route)
                .modifier(look)
                .id(route)
        }
        .task(id: clockKey) {
            await runClock()
        }
    }

    /// The Undo of the last write – food, water or coach – over the bottom of the page; not while
    /// the screen is dimmed.
    @ViewBuilder
    private var undoBar: some View {
        if let undo = model.undo, !isDimmed {
            WatchUndoBar(undo: undo)
                .padding(.horizontal, NinaSpace.s)
                // On Log, above its floating buttons (dictation, Quick Calories, water).
                .padding(.bottom, model.page == .log && model.route == nil ? 48 : 0)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private func destination(_ route: WatchRoute) -> some View {
        let coach = model.coach
        switch route {
        case .dayType:
            if let chip = coach?.chip {
                WatchDayTypeList(day: day, chip: chip)
            }
        case .weighIn:
            WatchWeighInView(start: coach?.startWeight ?? WatchCoach.defaultWeight, latest: coach?.latestWeight,
                             reference: coach?.weightReference)
        case .measure(let sites):
            WatchMeasureView(sites: sites, records: model.tapeRecords, day: day)
        case .amount(let record, let meal):
            WatchAmountView(record: record, meal: meal, remaining: remainingToday) { model.showToday() }
        case .confirm(let text, let meal):
            WatchQuickConfirmView(text: text, meal: meal, remaining: remainingToday) { model.showToday() }
        case .quickCalories(let meal):
            WatchQuickCaloriesView(meal: meal, remaining: remainingToday, onAdded: { model.showToday() })
        }
    }

    /// Today's calories left before a new log, for the amount screens' "→ 710 left" (nil when the
    /// pages show another day than the one logs go to).
    private var remainingToday: Double? {
        day == model.today ? numbers.remaining : nil
    }

    /// The coach and Up next now, then every minute while the screen is up and bright (Up next
    /// follows the clock; the coach is read again only when something it rests on changed – the
    /// weigh-in tile goes at the morning cutoff).
    private func runClock() async {
        model.scheduleDerived()
        guard scenePhase == .active, !isDimmed else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled else { return }
            model.refreshDerived()
        }
    }
}

// MARK: - Today

/// Page 1: the rings fill the page with what's left in the middle (a tap picks the day type), Up
/// next under them, the first three priorities at the bottom. Top corners: a glass of water and
/// Log. Dimmed: the rings and the numbers only.
private struct WatchTodayPage: View {
    let numbers: WatchDayNumbers

    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isDimmed
    @Environment(\.dynamicTypeSize) private var typeSize

    /// iCloud hasn't delivered anything yet on a first launch.
    private var isWaitingForICloud: Bool {
        model.isAwaitingFirstImport && model.sync?.state.lastSync == nil
    }

    /// The capsule shows: something to do, and the screen is bright.
    private var upNext: NextUp.Item? {
        guard !isDimmed, let item = model.nextUp, item.kind != .none else { return nil }
        return item
    }

    var body: some View {
        VStack(spacing: NinaSpace.xs) {
            if isWaitingForICloud {
                WatchFirstSyncView()
            } else {
                hero
                if let item = upNext {
                    WatchUpNext(item: item, doubleTapEnabled: model.page == .today && model.route == nil) {
                        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
                            model.perform(item)
                        }
                    }
                }
                WatchMacroStrip(meters: meters, isDimmed: isDimmed, asRow: typeSize.isAccessibilitySize)
            }
        }
        .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: model.nextUp?.id)
        .padding(.horizontal, NinaSpace.xs)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if !isDimmed {
                    waterButton
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if !isDimmed {
                    logButton
                }
            }
        }
        .containerBackground(WatchStyle.page(isDimmed), for: .tabView)
    }

    private var hero: some View {
        WatchRingHero(numbers: numbers, focus: model.settings.focus, chip: model.coach?.chip) {
            model.route = .dayType
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            WatchSyncNotice(sync: model.sync)
        }
    }

    /// The first three priorities (Goals → Shown first), without energy and water (the ring and
    /// the water button cover those).
    private var meters: [MacroMeter] {
        let chosen = model.settings.focus.filter { $0 != .energy && $0 != .water }
        let nutrients = chosen.isEmpty ? [Nutrient.protein, .carbs, .fat] : Array(chosen.prefix(3))
        return nutrients.map { (nutrient: Nutrient) -> MacroMeter in
            MacroMeter(nutrient, value: numbers.eaten.value(nutrient), target: numbers.targets.target(for: nutrient) ?? 0)
        }
    }

    private var waterButton: some View {
        let glass = model.settings.waterGlass
        return Button {
            model.addWater(glass)
        } label: {
            Image(systemName: "drop.fill")
                .foregroundStyle(NinaColor.water)
        }
        .accessibilityLabel("Add \(Fmt.milliliters(glass)) of Water")
        .accessibilityValue("\(Fmt.volume(numbers.water)) today")
    }

    /// Log; the double tap opens it when there is no Up next.
    private var logButton: some View {
        Button {
            NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
                model.openLog(meal: nil)
            }
        } label: {
            Image(systemName: "plus")
                .foregroundStyle(ForestStyle.brand)
        }
        .handGestureShortcut(.primaryAction, isEnabled: upNext == nil && model.page == .today && model.route == nil)
        .accessibilityLabel("Log Food")
    }
}

/// The priorities as three small meters: "P 96 /125" over a bar (the letter in its ring's
/// colour). At the accessibility text sizes one row with the first: "Protein 96/125 g". Dimmed:
/// the numbers only. The three columns share one width and one size: the first look in which
/// every column fits whole (smaller numbers, then without the goals) – never one column shrunk on
/// its own ("/305" smaller than "/125").
private struct WatchMacroStrip: View {
    let meters: [MacroMeter]
    let isDimmed: Bool
    let asRow: Bool

    var body: some View {
        if asRow, let first = meters.first {
            WatchMacroRow(meter: first)
        } else {
            ViewThatFits(in: .horizontal) {
                columns(.full)
                columns(.compact)
                columns(.numbers)
            }
            .accessibilityElement(children: .contain)
        }
    }

    private func columns(_ fit: WatchMacroColumn.Fit) -> some View {
        WatchMacroColumns(spacing: NinaSpace.s, count: meters.count) {
            ForEach(meters) { (meter: MacroMeter) in
                WatchMacroColumn(meter: meter, isDimmed: isDimmed, fit: fit)
            }
        }
    }
}

/// Columns of one width side by side (as `MacroMeterColumns` on the iPhone): the ideal width is
/// `count` times the widest column, so the ViewThatFits around it moves on to a smaller look as
/// soon as one column would be cut.
private struct WatchMacroColumns: Layout {
    var spacing: CGFloat
    var count: Int

    private func columns(_ subviews: Subviews) -> Int { max(count, subviews.count, 1) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let n = CGFloat(columns(subviews))
        let gaps = spacing * (n - 1)
        let width: CGFloat
        if let proposed = proposal.width, proposed.isFinite {
            width = proposed
        } else {
            let widest = subviews.map { (subview: LayoutSubview) -> CGFloat in subview.sizeThatFits(.unspecified).width }.max() ?? 0
            width = widest * n + gaps
        }
        let column = max(0, (width - gaps) / n)
        let height = subviews.map { (subview: LayoutSubview) -> CGFloat in
            subview.sizeThatFits(ProposedViewSize(width: column, height: nil)).height
        }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let n = CGFloat(columns(subviews))
        let column = max(0, (bounds.width - spacing * (n - 1)) / n)
        var x = bounds.minX
        for subview in subviews {
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: column, height: nil))
            x += column + spacing
        }
    }
}

private struct WatchMacroColumn: View {
    /// How much a column shows: the number and the goal; a smaller number and the goal; the
    /// number alone.
    enum Fit {
        case full, compact, numbers
    }

    let meter: MacroMeter
    let isDimmed: Bool
    let fit: Fit

    private var nutrient: Nutrient? { Nutrient(rawValue: meter.id) }

    /// "P", "C", "F" for the macros, the short name for the rest.
    private var letter: String {
        guard let nutrient else { return meter.title }
        return TodaySnapshot.label(nutrient)
    }

    /// "/125" – the goal without its unit (the column has no room for it).
    private var goal: String {
        String(meter.targetText.split(separator: " ").first ?? "")
    }

    private var valueFont: Font {
        let style: Font.TextStyle = fit == .compact ? .caption2 : .footnote
        return Font.system(style, design: .rounded, weight: .semibold).monospacedDigit()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs) {
                Text(letter)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isDimmed ? ForestStyle.secondary : (nutrient.map(NutrientStyle.color) ?? meter.fill))
                Text(meter.valueText)
                    .font(valueFont)
                    .foregroundStyle(isDimmed ? Color.white.opacity(0.85) : ForestStyle.primary)
                    .contentTransition(.numericText(value: meter.value))
                if meter.target > 0, fit != .numbers {
                    Text(goal)
                        .font(.system(.caption2, design: .rounded).monospacedDigit())
                        .foregroundStyle(ForestStyle.secondary)
                }
                if meter.isReached, !isDimmed {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(meter.fill)
                }
            }
            .lineLimit(1)
            // Only the last look may still shrink (a very small watch): the others fit whole.
            .minimumScaleFactor(fit == .numbers ? 0.6 : 1)
            if !isDimmed {
                MeterBar(fraction: meter.fraction, fill: meter.barColor, height: 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meter.spoken)
    }
}

/// One priority as a full-width row for the large text sizes: "Protein 96/125 g".
private struct WatchMacroRow: View {
    let meter: MacroMeter

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
            Text(meter.title)
                .foregroundStyle(Nutrient(rawValue: meter.id).map(NutrientStyle.color) ?? meter.fill)
            Text(meter.target > 0 ? "\(meter.valueText)\(meter.targetText)" : meter.valueText)
                .foregroundStyle(ForestStyle.primary)
                .monospacedDigit()
        }
        .font(.footnote.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meter.spoken)
    }
}

// MARK: - Planned meals (Log page)

/// A meal's planned foods as one row, confirmed in one tap (like the phone's "Eaten" on a meal).
struct WatchPlannedMeal: Identifiable {
    let id: String
    let slotName: String
    let entries: [LogEntry]
    let time: Date

    /// "Salmon, baked + 2 more": led by the food with the most energy, as Up next names it
    /// (`NextUp.Planned.groupName`) – the same food every time, whatever order they were planned in.
    var names: String {
        NextUp.Planned.groupName(entries.map { (entry: LogEntry) -> (name: String, energy: Double) in
            (entry.displayName, entry.energy)
        })
    }
    /// Every food, for VoiceOver: "Salmon, baked, Potatoes, boiled, Tomato".
    var allNames: String { entries.map(\.displayName).joined(separator: ", ") }
    var energy: Double { entries.map(\.energy).reduce(0, +) }

    /// One per meal, earliest first; foods at one time by name, so the order never changes from
    /// one look to the next.
    static func meals(_ planned: [LogEntry], settings: NinaSettings) -> [WatchPlannedMeal] {
        let byMeal = Dictionary(grouping: planned) { (entry: LogEntry) -> String in entry.meal }
        let meals: [WatchPlannedMeal] = byMeal.map { (pair: (key: String, value: [LogEntry])) -> WatchPlannedMeal in
            let sorted = pair.value.sorted { (a: LogEntry, b: LogEntry) -> Bool in
                a.time != b.time ? a.time < b.time : a.displayName < b.displayName
            }
            return WatchPlannedMeal(id: pair.key, slotName: settings.meal(pair.key).name, entries: sorted,
                                    time: sorted.first?.time ?? Date())
        }
        return meals.sorted { (a: WatchPlannedMeal, b: WatchPlannedMeal) -> Bool in
            a.time != b.time ? a.time < b.time : a.id < b.id
        }
    }
}
