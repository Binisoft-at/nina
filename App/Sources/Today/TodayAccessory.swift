import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
#endif

#if os(iOS)
/// The Liquid Glass bar above the tab bar (round 6, §6 Today, Q1 A). It says one thing at a time:
/// - a toast with Undo, right after something changed (it *is* the toast on iPhone – one floating
///   layer instead of a toast over the bar, `AppChrome.accessoryShowsToasts`);
/// - on Today while the hero is on screen: the meal of the hour, "🍝 Dinner · Log usual?" with ⊕
///   logging the usual meal in one tap, else "🍝 Log dinner" (the numbers are in the hero above);
/// - everywhere else: what's left today and the first focus nutrient.
/// 💧 adds a glass in every state but the toast.
struct TodayAccessory: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            TodayAccessoryContent(day: app.today)
                .id(app.today)
        }
        .onAppear { setOnScreen(true) }
        .onDisappear { setOnScreen(false) }
    }

    /// Lets the window know whether this bar can show the toasts (`AppChrome.accessoryShowsToasts`).
    private func setOnScreen(_ value: Bool) {
        if app.accessoryOnScreen != value { app.accessoryOnScreen = value }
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
    /// The meal of the hour and its usual meal, loaded per data change and every few minutes.
    @State private var meal: MealSlot?
    @State private var usual: TodayMealSuggestion?
    @State private var clock = 0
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
        case meal
        case numbers
    }

    /// The toast, while the bar is the toast host (iPhone, no sheet, not the search tab).
    private var toast: Toast? {
        AppChrome.accessoryShowsToasts(app) ? app.toasts.current : nil
    }

    private var mode: Mode {
        if let toast { return .toast(toast.id) }
        if meal != nil, app.tab == .today, app.todayHeroVisible, app.selectedDay == day { return .meal }
        return .numbers
    }

    private var loadKey: String {
        "\(app.dataVersion)-\(app.library.version)-\(hiddenSuggestions)-\(clock)"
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
            .task {
                await tick()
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
        case .meal:
            if let meal {
                mealView(meal)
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

    // MARK: Meal of the hour

    private func mealView(_ meal: MealSlot) -> some View {
        HStack(spacing: NinaSpace.m) {
            Button {
                app.sheet = .addFood(day: day, meal: meal.id)
            } label: {
                HStack(spacing: NinaSpace.s + 2) {
                    Text(meal.emoji)
                        .font(.title3)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(mealTitle(meal))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if placement != .inline, let usual {
                            Text("\(usual.title) · \(Fmt.energy(usual.energy))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(mealLabel(meal))
            .accessibilityHint("Opens Log Food for \(meal.name)")
            Spacer(minLength: NinaSpace.xs)
            HStack(spacing: 0) {
                waterButton
                if let usual {
                    plusButton(label: "Log \(usual.title)") {
                        app.logSuggestion(usual, day: day, meal: meal.id)
                    }
                } else {
                    plusButton(label: "Log \(meal.name)") {
                        app.sheet = .addFood(day: day, meal: meal.id)
                    }
                }
            }
        }
    }

    /// "Dinner · Log usual?" with a usual meal, else "Log dinner".
    private func mealTitle(_ meal: MealSlot) -> String {
        usual != nil ? "\(meal.name) · Log usual?" : "Log \(meal.name.lowercased())"
    }

    private func mealLabel(_ meal: MealSlot) -> String {
        guard let usual else { return "Log \(meal.name)" }
        return "\(meal.name): your usual is \(usual.title), \(Fmt.energy(usual.energy))"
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
                    VStack(alignment: .leading, spacing: 0) {
                        Text(TodayLeftText.text(remaining, emoji: app.settings.todayCoachEmoji(for: day)))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(remaining >= 0 ? Color.primary : NinaColor.outsideInk)
                            .contentTransition(.numericText(value: remaining))
                            .lineLimit(1)
                        if placement != .inline, let first = app.settings.focus.first {
                            Text("\(first.shortTitle) \(Fmt.number(eaten.value(first))) of \(Fmt.nutrient(targets.target(for: first), first))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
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
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(Fmt.milliliters(app.settings.waterGlass)) water")
    }

    /// ⊕: white on the action fill (no glass in the glass bar).
    private func plusButton(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "plus.circle.fill")
                .font(.title3)
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.white, NinaColor.actionFill)
                .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Loading

    /// The meal of the hour (`MealSlot.suggested`) and, while it is empty and not put away for
    /// today, its usual meal (`MealSuggestions`).
    private func load() {
        let slot = app.suggestedMeal()
        meal = slot
        let hidden = MealSuggestions.Hidden(stored: hiddenSuggestions)
        let isEmpty = !entries.contains { $0.meal == slot.id }
        guard isEmpty, !hidden.isHidden(slot.id, on: day) else {
            usual = nil
            return
        }
        usual = app.mealSuggestions(for: [slot.id], on: day)[slot.id]?.first
    }

    /// The meal of the hour moves on with the clock.
    private func tick() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled else { return }
            clock += 1
        }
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
