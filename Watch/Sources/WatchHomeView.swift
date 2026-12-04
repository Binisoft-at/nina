import SwiftUI
import SwiftData
import NinaCore

/// The watch's three pages, scrolled with the Digital Crown (round 6): Today (what's left, the day
/// type, the priorities; water and Log in the corners), Coach (the checks as tiles, the weigh-in,
/// the pace – with a set-up coach plan) and Log (dictation, planned meals, recent foods, saved
/// meals, today's entries). Each page sits on the forest brand background; the Undo of the last
/// write floats at the bottom of whichever page is on screen.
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
    /// The coach for the day; nil without a set-up plan.
    @State private var coach: WatchCoachData?
    @State private var route: WatchCoachRoute?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

    var body: some View {
        let numbers = self.numbers
        TabView(selection: page) {
            WatchTodayPage(numbers: numbers, coach: coach, route: $route)
                .tag(WatchPage.today)
            if hasCoach {
                WatchCoachPage(coach: coach, route: $route)
                    .tag(WatchPage.coach)
            }
            WatchLogPage(day: day, entries: entries, numbers: numbers)
                .tag(WatchPage.log)
        }
        .tabViewStyle(.verticalPage)
        .overlay(alignment: .bottom) {
            undoBar
        }
        .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: model.undo?.id)
        .navigationDestination(item: $route) { (route: WatchCoachRoute) in
            destination(route)
        }
        .task(id: "\(model.dataVersion)-\(day.rawValue)") {
            await reloadCoach()
        }
    }

    /// The Undo of the last write – food, water or coach – over the bottom of the page.
    @ViewBuilder
    private var undoBar: some View {
        if let undo = model.undo {
            WatchUndoBar(undo: undo)
                .padding(.horizontal, NinaSpace.s)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private func destination(_ route: WatchCoachRoute) -> some View {
        switch route {
        case .dayType:
            if let chip = coach?.chip {
                WatchDayTypeList(day: day, chip: chip)
            }
        case .weighIn:
            WatchWeighInView(start: coach?.startWeight ?? WatchCoach.defaultWeight, latest: coach?.latestWeight,
                             reference: coach?.weightReference)
        case .measure(let sites):
            WatchMeasureView(sites: sites, records: coach?.tapeRecords ?? [], day: day)
        }
    }

    /// The coach for the day, and again every 5 minutes while the screen is up (the weigh-in tile
    /// goes at the morning cutoff).
    private func reloadCoach() async {
        while !Task.isCancelled {
            coach = WatchCoachData.load(store: model.store, day: day, phone: WatchPhoneLink.phoneCoach)
            try? await Task.sleep(for: .seconds(300))
        }
    }
}

// MARK: - Today

/// Page 1: the ring fills the page with what's left in the middle, the day type under it (a tap
/// picks another), the first three priorities at the bottom. Top corners: a glass of water and Log.
private struct WatchTodayPage: View {
    let numbers: WatchDayNumbers
    let coach: WatchCoachData?
    @Binding var route: WatchCoachRoute?

    @Environment(WatchModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: NinaSpace.s - 2) {
            WatchRing(numbers: numbers)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let chip = coach?.chip {
                WatchDayTypeChip(chip: chip) { route = .dayType }
            }
            WatchMacroStrip(meters: meters)
        }
        .padding(.horizontal, NinaSpace.xs)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                waterButton
            }
            ToolbarItem(placement: .topBarTrailing) {
                logButton
            }
        }
        .containerBackground(WatchStyle.background, for: .tabView)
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

    private var logButton: some View {
        Button {
            NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
                model.page = .log
            }
        } label: {
            Image(systemName: "plus")
                .foregroundStyle(ForestStyle.brand)
        }
        .accessibilityLabel("Log Food")
    }
}

/// The calorie ring as big as the page allows: the icon's gradient, planned food as beads, the
/// hero number and "kcal left" (or "kcal over") in the middle.
private struct WatchRing: View {
    let numbers: WatchDayNumbers

    private var progress: Double {
        numbers.budget > 0 ? numbers.eaten.energy / numbers.budget : 0
    }

    private var planned: Double {
        numbers.budget > 0 ? (numbers.eaten.energy + numbers.plannedEnergy) / numbers.budget : 0
    }

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            ring(diameter: min(proxy.size.width, proxy.size.height))
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
    }

    private func ring(diameter: CGFloat) -> some View {
        let line = max(8, diameter * 0.09)
        return ZStack {
            Circle()
                .stroke(ForestStyle.track, lineWidth: line)
            ProgressRing(progress: progress, lineWidth: line, planned: planned, gapColor: NinaColor.forestDeep)
            centre(diameter: diameter, line: line)
        }
        .frame(width: diameter, height: diameter)
    }

    private func centre(diameter: CGFloat, line: CGFloat) -> some View {
        let isOver = numbers.remaining < 0
        return VStack(spacing: 0) {
            Text(Fmt.energy(abs(numbers.remaining), showUnit: false))
                .font(NinaFont.hero(max(24, diameter * 0.26)))
                .foregroundStyle(ForestStyle.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: abs(numbers.remaining)))
            Text(isOver ? "kcal over" : "kcal left")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isOver ? NinaColor.outside : ForestStyle.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, line + NinaSpace.xs)
    }

    /// "1,240 kcal left, including 310 kcal from activity".
    private var spokenText: String {
        let remaining = numbers.remaining
        var text = "\(Fmt.energy(abs(remaining))) \(remaining >= 0 ? "left" : "over")"
        if numbers.bonus >= 1 { text += ", including \(Fmt.energy(numbers.bonus)) from activity" }
        return text
    }
}

/// "🎾 Tennis · 2,400 kcal ›" (the day type and its target; the ring shows what is left): lime and
/// filled when picked by hand, outlined when it comes from the schedule. A tap opens the day types.
private struct WatchDayTypeChip: View {
    let chip: CoachBoard.Chip
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            face
        }
        .buttonStyle(.plain)
        .accessibilityLabel(WatchCoach.chipAccessibility(chip) { Fmt.number($0) + " kilocalories" })
        .accessibilityHint("Choose the day type")
    }

    private var label: some View {
        HStack(spacing: NinaSpace.xs) {
            Text(WatchCoach.chipText(chip) { Fmt.energy($0) })
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
                .opacity(0.7)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, NinaSpace.m - 2)
        .padding(.vertical, NinaSpace.xs + 1)
        .frame(minHeight: 32)
    }

    @ViewBuilder
    private var face: some View {
        if chip.isManual {
            label
                .foregroundStyle(NinaColor.forestDeep)
                .background(ForestStyle.brand, in: Capsule())
        } else {
            label
                .foregroundStyle(ForestStyle.brand)
                .background(WatchStyle.fill, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(ForestStyle.brand.opacity(0.6), lineWidth: 1)
                }
        }
    }
}

/// The priorities as three small meters: "P 96 /125" over a bar.
private struct WatchMacroStrip: View {
    let meters: [MacroMeter]

    var body: some View {
        HStack(alignment: .top, spacing: NinaSpace.s) {
            ForEach(meters) { (meter: MacroMeter) in
                WatchMacroColumn(meter: meter)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct WatchMacroColumn: View {
    let meter: MacroMeter

    /// "P", "C", "F" for the macros, the short name for the rest.
    private var letter: String {
        guard let nutrient = Nutrient(rawValue: meter.id) else { return meter.title }
        return TodaySnapshot.label(nutrient)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs) {
                Text(letter)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(meter.fill)
                Text(meter.valueText)
                    .font(.system(.footnote, design: .rounded, weight: .semibold).monospacedDigit())
                    .foregroundStyle(ForestStyle.primary)
                    .contentTransition(.numericText(value: meter.value))
                if meter.isReached {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(meter.fill)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            MeterBar(fraction: meter.fraction, fill: meter.barColor, height: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    var names: String { entries.map(\.displayName).joined(separator: ", ") }
    var energy: Double { entries.map(\.energy).reduce(0, +) }

    /// One per meal, earliest first.
    static func meals(_ planned: [LogEntry], settings: NinaSettings) -> [WatchPlannedMeal] {
        let byMeal = Dictionary(grouping: planned) { (entry: LogEntry) -> String in entry.meal }
        let meals: [WatchPlannedMeal] = byMeal.map { (pair: (key: String, value: [LogEntry])) -> WatchPlannedMeal in
            let sorted = pair.value.sorted { $0.time < $1.time }
            return WatchPlannedMeal(id: pair.key, slotName: settings.meal(pair.key).name, entries: sorted,
                                    time: sorted.first?.time ?? Date())
        }
        return meals.sorted { $0.time < $1.time }
    }
}
