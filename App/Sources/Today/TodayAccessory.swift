import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
#endif

#if os(iOS)
/// The Liquid Glass bar above the tab bar (round 6, §6 Today, Q1 A; round 7). It says one thing
/// at a time:
/// - a toast with Undo, right after something changed (it *is* the toast on iPhone – one floating
///   layer instead of a toast over the bar, `AppChrome.accessoryShowsToasts`);
/// - on Today while the hero is on screen: the day's next thing (NinaCore `NextUp`, the same answer
///   as the widget's and the watch's) – planned food to confirm, the usual meal of the hour, a
///   weigh-in, a workout's day type, the checks, a glass of water – with ⊕ doing it in one tap;
///   nothing to do → the numbers;
/// - everywhere else: one line, "890 kcal left · P 96/125 g" (the ring and the number when the bar
///   is inline).
/// 💧 adds a glass in every state but the toast.
struct TodayAccessory: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        TodayAccessoryContent(day: app.today)
            .id(app.today)
    }
}

private struct TodayAccessoryContent: View {
    let day: DayKey
    @Environment(AppModel.self) private var app
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var entries: [LogEntry]
    /// "Not Today" on a meal's suggestions (the same device-only setting as Today's).
    @AppStorage(TodayMealSuggestion.hiddenKey) private var hiddenSuggestions = ""
    /// The day's next thing and the meal suggestion behind a "usual" one, loaded per data change
    /// and whenever the clock passes a moment that changes the answer (`AppModel.clockTick`).
    @State private var next: NextUp.Item?
    @State private var usual: TodayMealSuggestion?
    /// Bumps the drop's bounce.
    @State private var waterTaps = 0
    /// Plays the soft Undo haptic.
    @State private var undoTaps = 0

    init(day: DayKey) {
        self.day = day
        let key = day.rawValue
        _entries = Query(filter: #Predicate<LogEntry> { $0.day == key && $0.deletedAt == nil })
    }

    /// What the bar shows now.
    private enum Mode: Equatable {
        case toast(UUID)
        case next(String)
        case numbers
    }

    /// The toast, while the bar is the toast host (iPhone, no sheet, not the search tab).
    private var toast: Toast? {
        AppChrome.accessoryShowsToasts(app) ? app.toasts.current : nil
    }

    private var mode: Mode {
        if let toast { return .toast(toast.id) }
        if let next, next.kind != .none, app.tab == .today, app.todayHeroVisible, app.selectedDay == day {
            return .next(next.id)
        }
        return .numbers
    }

    /// The next thing shows only on Today, so it is worked out there (not on every change made in
    /// another tab).
    private var loadKey: String {
        "\(app.tab == .today)-\(app.dataVersion)-\(app.library.version)-\(hiddenSuggestions)-\(app.clockTick)-\(app.coachDismissals.count)-\(app.health.bodyData.version)"
    }

    var body: some View {
        content
            .padding(.leading, NinaSpace.l)
            .padding(.trailing, NinaSpace.xs + 2)
            .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: mode)
            // The bar has a fixed height: larger text would be cut off (the hero has it all).
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .sensoryFeedback(NinaHaptic.success, trigger: toast?.id) { _, new in new != nil }
            .sensoryFeedback(NinaHaptic.undo, trigger: undoTaps)
            .onChange(of: toast?.id) { _, new in
                if new != nil { announce() }
            }
            .task(id: loadKey) {
                load()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .toast:
            if let toast {
                toastView(toast)
                    .transition(.blurReplace)
            }
        case .next:
            if let next {
                nextView(next)
                    .transition(.blurReplace)
            }
        case .numbers:
            numbersView
                .transition(.blurReplace)
        }
    }

    // MARK: Toast

    /// "✓ Added Banana to Breakfast · 105 kcal   Undo" on one line (the middle gives way).
    private func toastView(_ toast: Toast) -> some View {
        HStack(spacing: NinaSpace.s) {
            Image(systemName: toast.symbol)
                .foregroundStyle(NinaColor.accent)
                .accessibilityHidden(true)
            // Shrinks a little before the middle gives way, so "Breakfast" stays whole.
            Text(toast.message)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            if toast.undo != nil {
                Button {
                    undoTaps += 1
                    app.toasts.performUndo()
                } label: {
                    Text("Undo")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(NinaColor.accent)
                        .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget, alignment: .trailing)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilitySortPriority(1)
            } else {
                Color.clear
                    .frame(width: 1, height: NinaSpace.hitTarget)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// VoiceOver hears the toast: "Added Banana to Breakfast · 105 kcal. Undo in the bar below."
    private func announce() {
        guard let toast else { return }
        let undo = toast.undo != nil ? " Undo in the bar below." : ""
        UIAccessibility.post(notification: .announcement, argument: toast.message + "." + undo)
    }

    // MARK: Next up

    /// "🍝 Dinner – your usual" over "Pasta · 650 kcal", 💧 and ⊕ (which does it).
    private func nextView(_ item: NextUp.Item) -> some View {
        HStack(spacing: NinaSpace.m) {
            Button {
                open(item)
            } label: {
                HStack(spacing: NinaSpace.s + 2) {
                    nextBadge(item)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if placement != .inline, let subtitle = item.subtitle {
                            Text(subtitle)
                                .font(NinaFont.note)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.spoken)
            .accessibilityHint(openHint(item))
            Spacer(minLength: NinaSpace.xs)
            HStack(spacing: 0) {
                if item.kind != .water {
                    waterButton
                }
                plusButton(label: doLabel(item), symbol: doSymbol(item)) {
                    perform(item)
                }
            }
        }
    }

    /// The meal's or food's emoji, else the action's symbol.
    @ViewBuilder
    private func nextBadge(_ item: NextUp.Item) -> some View {
        if let emoji = item.emoji, !emoji.isEmpty {
            Text(emoji)
                .font(.title3)
                .frame(width: 26)
                .accessibilityHidden(true)
        } else {
            Image(systemName: item.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(item.kind == .water ? NinaColor.water : NinaColor.accent)
                .frame(width: 26)
                .accessibilityHidden(true)
        }
    }

    /// ⊕ does the next thing in one tap.
    private func perform(_ item: NextUp.Item) {
        switch item.kind {
        case .confirmPlanned(let id, _):
            let planned = app.store.plannedEntries(nextUpID: id, on: day)
            if planned.isEmpty { app.show(day: day) } else { app.confirm(planned) }
        case .logUsual(let meal, _):
            if let usual {
                app.logSuggestion(usual, day: day, meal: meal)
            } else {
                app.sheet = .addFood(day: day, meal: meal)
            }
        case .logMeal(let meal):
            app.sheet = .addFood(day: day, meal: meal)
        case .answerDayType:
            if let workout = TodayWorkoutCard.suggestion(app: app, day: day) {
                _ = app.setDayType(workout.typeID, on: workout.day)
            } else {
                app.show(day: day)
            }
        case .weighIn:
            app.sheet = .weight(nil)
        case .tickChecks:
            app.show(day: day)
        case .water:
            waterTaps += 1
            app.addWater(app.settings.waterGlass, day: day)
        case .none:
            app.sheet = .addFood(day: day, meal: nil)
        }
    }

    /// A tap on the text: the sheet behind the next thing (a meal's log sheet, the weigh-in), else
    /// the same as ⊕.
    private func open(_ item: NextUp.Item) {
        switch item.kind {
        case .confirmPlanned(_, let meal), .logUsual(let meal, _), .logMeal(let meal):
            app.sheet = .addFood(day: day, meal: meal)
        case .answerDayType, .tickChecks:
            app.show(day: day)
        default:
            perform(item)
        }
    }

    private func doLabel(_ item: NextUp.Item) -> String {
        switch item.kind {
        case .confirmPlanned: "Mark as eaten"
        case .logUsual: "Log \(usual?.title ?? item.subtitle ?? "the usual")"
        case .logMeal(let meal): "Log \(app.settings.meal(meal).name)"
        case .answerDayType: "Change the day type"
        case .weighIn: "Weigh in"
        case .tickChecks: "Show the checks"
        case .water: "Add \(Fmt.milliliters(app.settings.waterGlass)) water"
        case .none: "Log Food"
        }
    }

    private func doSymbol(_ item: NextUp.Item) -> String {
        switch item.kind {
        case .confirmPlanned, .answerDayType: "checkmark.circle.fill"
        case .weighIn: "scalemass.fill"
        case .tickChecks: "list.bullet.circle.fill" // a filled circle like ⊕: the palette is white on green
        default: "plus.circle.fill"
        }
    }

    private func openHint(_ item: NextUp.Item) -> String {
        switch item.kind {
        case .confirmPlanned(_, let meal), .logUsual(let meal, _), .logMeal(let meal):
            "Opens Log Food for \(app.settings.meal(meal).name)"
        case .answerDayType, .tickChecks:
            "Shows today"
        default:
            ""
        }
    }

    // MARK: Numbers

    private var numbersView: some View {
        let eaten = NutrientValues.sum(entries.filter(\.isEaten).map(\.values))
        let targets = app.settings.targets(for: day)
        let budget = targets.energy + app.health.activeEnergyToday * app.settings.activityBonusShare
        let remaining = budget - eaten.energy
        let fraction = budget > 0 ? eaten.energy / budget : 0
        return HStack(spacing: NinaSpace.m) {
            Button {
                app.show(day: day)
            } label: {
                HStack(spacing: NinaSpace.s + 2) {
                    ProgressRing(progress: fraction, lineWidth: 4, gapColor: .clear)
                        .frame(width: 26, height: 26)
                    // One line: "890 kcal left · P 96/125 g"; the nutrient goes first when it
                    // doesn't fit, and inline (the bar folded into the tab bar) only the number shows.
                    let left = TodayLeftText.text(remaining, emoji: app.settings.todayCoachEmoji(for: day))
                    if placement != .inline, let first = app.settings.focus.first {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 0) {
                                leftText(left, remaining: remaining)
                                Text(" · " + focusText(first, eaten: eaten, targets: targets))
                                    .font(NinaFont.note.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            leftText(left, remaining: remaining)
                        }
                    } else {
                        leftText(left, remaining: remaining)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows today")
            Spacer(minLength: NinaSpace.xs)
            // 44 pt to tap each, with the glyphs as small as before: a slightly missed tap on the
            // + no longer adds water.
            HStack(spacing: 0) {
                waterButton
                plusButton(label: "Log Food") {
                    app.sheet = .addFood(day: day, meal: nil)
                }
            }
        }
    }

    private func leftText(_ text: String, remaining: Double) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(remaining >= 0 ? Color.primary : NinaColor.outsideInk)
            .contentTransition(.numericText(value: remaining))
            .lineLimit(1)
    }

    /// "P 96/125 g"
    private func focusText(_ nutrient: Nutrient, eaten: NutrientValues, targets: DailyTargets) -> String {
        let value = Fmt.number(eaten.value(nutrient))
        guard let target = targets.target(for: nutrient), target > 0 else { return "\(nutrient.shortTitle) \(value)" }
        return "\(nutrient.shortTitle) \(value)/\(Fmt.nutrient(target, nutrient))"
    }

    // MARK: Buttons

    private var waterButton: some View {
        Button {
            waterTaps += 1
            app.addWater(app.settings.waterGlass, day: day)
        } label: {
            Image(systemName: "drop.fill")
                .foregroundStyle(NinaColor.water)
                .symbolEffect(.bounce, value: waterTaps)
                .symbolEffectsRemoved(reduceMotion)
                .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .ninaPressable(plainOnMac: true)
        .accessibilityLabel("Add \(Fmt.milliliters(app.settings.waterGlass)) water")
    }

    /// ⊕: white on the action fill (no glass in the glass bar).
    private func plusButton(label: String, symbol: String = "plus.circle.fill", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.white, NinaColor.actionFill)
                .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .ninaPressable(plainOnMac: true)
        .accessibilityLabel(label)
    }

    // MARK: Loading

    /// The day's next thing (`NextUp`) with the coach's part from Today's cached coach state and
    /// the usual meal from the shared suggestions (`AppModel.mealSuggestions`), so nothing is
    /// worked out twice.
    private func load() {
        guard app.tab == .today else {
            next = nil
            usual = nil
            return
        }
        let store = app.store
        let water = store.water(on: day).map(\.amount).reduce(0, +)
        let hour = app.suggestedMeal().id
        let hidden = MealSuggestions.Hidden(stored: hiddenSuggestions)
        var usualByMeal: [String: NextUp.Usual] = [:]
        var found: TodayMealSuggestion?
        if !entries.contains(where: { $0.meal == hour }), !hidden.isHidden(hour, on: day),
           let suggestion = app.mealSuggestions(for: [hour], on: day)[hour]?.first {
            found = suggestion
            usualByMeal[hour] = NextUp.Usual(item: suggestion.id, name: suggestion.title, emoji: suggestion.emoji,
                                             energy: suggestion.energy, isSavedMeal: suggestion.isSavedMeal)
        }
        let input = store.nextUpInput(day: day, settings: app.settings, entries: entries, water: water,
                                      usual: usualByMeal, coach: coachPart())
        let item = NextUp.first(input, energy: { Fmt.energy($0) })
        usual = found
        next = item
    }

    /// The coach's part of the answer: the weigh-in and the open checks from Today's coach state
    /// (cached), the workout waiting for an answer.
    private func coachPart() -> NextUpCoach {
        var coach = NextUpCoach()
        let strip = (app.cachedCoachState(for: day) ?? app.coachState(for: day)).board.strip
        coach.weighInDue = strip.contains { $0.kind == .weighIn && $0.state == .open }
        coach.openChecks = strip.filter { $0.kind == .check && $0.state == .open }.count
        coach.dayTypeSuggestion = TodayWorkoutCard.suggestion(app: app, day: day)?.typeName
        return coach
    }
}
#endif

/// Today in a compact line under the Mac sidebar (while another section shows): the ring, what's
/// left and the first focus nutrient. A click shows Today.
struct TodaySummaryLine: View {
    let day: DayKey
    @Environment(AppModel.self) private var app
    @Query private var entries: [LogEntry]

    init(day: DayKey) {
        self.day = day
        let key = day.rawValue
        _entries = Query(filter: #Predicate<LogEntry> { $0.day == key && $0.deletedAt == nil })
    }

    var body: some View {
        let eaten = NutrientValues.sum(entries.filter(\.isEaten).map(\.values))
        let targets = app.settings.targets(for: day)
        let remaining = targets.energy - eaten.energy
        let fraction = targets.energy > 0 ? eaten.energy / targets.energy : 0
        return Button {
            app.show(day: day)
        } label: {
            HStack(spacing: NinaSpace.m) {
                ProgressRing(progress: fraction, lineWidth: 4.5, gapColor: .clear)
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(TodayLeftText.text(remaining, emoji: app.settings.todayCoachEmoji(for: day)))
                        .font(NinaFont.metricXS)
                        .foregroundStyle(remaining >= 0 ? Color.primary : NinaColor.outsideInk)
                        .contentTransition(.numericText(value: remaining))
                        .lineLimit(1)
                    if let first = app.settings.focus.first {
                        Text("\(first.shortTitle) \(Fmt.number(eaten.value(first))) of \(Fmt.nutrient(targets.target(for: first), first))")
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Show Today")
        .accessibilityHint("Shows today")
    }
}

/// "🏋️ 1,240 kcal left" / "150 kcal over": what's left of the day's target (the plan's day-type
/// target with a plan), with the day type's emoji in front.
private enum TodayLeftText {
    static func text(_ remaining: Double, emoji: String?) -> String {
        let amount = remaining >= 0 ? "\(Fmt.energy(remaining)) left" : "\(Fmt.energy(-remaining)) over"
        guard let emoji else { return amount }
        return "\(emoji) \(amount)"
    }
}
