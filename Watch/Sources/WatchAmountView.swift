import SwiftUI
import NinaCore

// A food's amount with the Digital Crown (round 7). The Crown steps fit the food (NinaCore
// `CrownSteps`): grams and millilitres by 1 g up to 20, then 5, 10, 25 and 50; portions and
// servings by quarters, then halves – a food counted in servings without portions (a recipe
// without a known weight) always counts servings. Under the amount: its kcal, what it leaves of
// the day ("→ 710 left") and its protein, carbs and fat. The screen scrolls at large text sizes;
// Add (or Done) floats at the bottom, and a double tap of thumb and finger does it too.

/// The amount, then Add: it logs and moves to the Today page (`onAdded`), where the ring shows the
/// new number and the Undo.
struct WatchAmountView: View {
    let record: FoodRecord
    let meal: String
    /// Today's calories left before this food (nil: not shown).
    let remaining: Double?
    var onAdded: (() -> Void)?

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var steps: CrownSteps
    @State private var index: Double

    init(record: FoodRecord, meal: String, remaining: Double? = nil, onAdded: (() -> Void)? = nil) {
        self.record = record
        self.meal = meal
        self.remaining = remaining
        self.onAdded = onAdded
        let start = CrownSteps.start(for: record)
        _steps = State(initialValue: start.steps)
        _index = State(initialValue: Double(start.index))
    }

    private var amount: AmountText {
        steps.amount(at: steps.clamped(index), language: model.settings.language)
    }

    var body: some View {
        ScrollView {
            WatchAmountEditor(record: record, steps: $steps, index: $index, remaining: remaining)
                .padding(.horizontal, NinaSpace.xs)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(model.settings.meal(meal).name)
        .containerBackground(WatchStyle.background, for: .navigation)
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button(action: add) {
                    Label("Add", systemImage: "plus")
                }
                .tint(NinaColor.actionFill)
                .handGestureShortcut(.primaryAction)
                .accessibilityLabel("Add \(WatchAmountText.spoken(amount)) to \(model.settings.meal(meal).name)")
            }
        }
    }

    private func add() {
        model.log(record, amount: amount, meal: meal)
        dismiss()
        onAdded?()
    }
}

/// Another amount for a line dictation understood: Done hands it back (`pick`) and closes.
struct WatchAmountPick: View {
    let record: FoodRecord
    let remaining: Double?
    let pick: (AmountText) -> Void

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var steps: CrownSteps
    @State private var index: Double

    init(record: FoodRecord, start: AmountText, remaining: Double?, pick: @escaping (AmountText) -> Void) {
        self.record = record
        self.remaining = remaining
        self.pick = pick
        let first = CrownSteps.start(start, record: record)
        _steps = State(initialValue: first.steps)
        _index = State(initialValue: Double(first.index))
    }

    var body: some View {
        ScrollView {
            WatchAmountEditor(record: record, steps: $steps, index: $index, remaining: remaining)
                .padding(.horizontal, NinaSpace.xs)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle("Amount")
        .containerBackground(WatchStyle.background, for: .navigation)
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button(action: done) {
                    Label("Done", systemImage: "checkmark")
                }
                .tint(NinaColor.actionFill)
                .handGestureShortcut(.primaryAction)
                .accessibilityLabel("Done")
            }
        }
    }

    private func done() {
        pick(steps.amount(at: steps.clamped(index), language: model.settings.language))
        dismiss()
    }
}

/// The food's name, the amount on the Crown, its kcal, "→ 710 left", "P 24 · C 3 · F 5" and, for
/// a food with portions and grams, a switch between them.
struct WatchAmountEditor: View {
    let record: FoodRecord
    @Binding var steps: CrownSteps
    @Binding var index: Double
    let remaining: Double?

    @Environment(WatchModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The Crown turns the amount right away (it would scroll the screen otherwise).
    @FocusState private var amountFocused: Bool

    init(record: FoodRecord, steps: Binding<CrownSteps>, index: Binding<Double>, remaining: Double?) {
        self.record = record
        _steps = steps
        _index = index
        self.remaining = remaining
    }

    private var amount: AmountText {
        steps.amount(at: steps.clamped(index), language: model.settings.language)
    }

    var body: some View {
        let amount = self.amount
        let nutrients = record.nutrients(forAmount: amount.total)
        VStack(spacing: NinaSpace.xs) {
            Text(record.displayName(model.settings.language))
                .font(.headline)
                .foregroundStyle(ForestStyle.primary)
                .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                .multilineTextAlignment(.center)
            dial(amount, energy: nutrients.energy)
            WatchAmountEffect(nutrients: nutrients, remaining: remaining)
            switchButton
        }
        .onAppear { amountFocused = true }
    }

    private func dial(_ amount: AmountText, energy: Double) -> some View {
        Text(Fmt.amount(amount))
            .font(.system(.title3, design: .rounded, weight: .semibold).monospacedDigit())
            .foregroundStyle(ForestStyle.primary)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .contentTransition(.numericText(value: amount.total))
            .padding(.horizontal, NinaSpace.s)
            .padding(.vertical, NinaSpace.xs)
            .frame(maxWidth: .infinity)
            .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
            .focusable()
            .focused($amountFocused)
            .digitalCrownRotation($index, from: 0, through: Double(max(steps.ladder.count - 1, 1)), by: 1,
                                  sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Amount")
            .accessibilityValue(spokenValue(amount, energy: energy))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: index = steps.stepped(index, by: 1)
                case .decrement: index = steps.stepped(index, by: -1)
                default: break
                }
            }
    }

    /// "150 grams, 180 kilocalories, 710 left".
    private func spokenValue(_ amount: AmountText, energy: Double) -> String {
        var parts = [WatchAmountText.spoken(amount), "\(Int(energy.rounded())) kilocalories"]
        if let remaining {
            parts.append(DayEffect(remaining: remaining, adding: energy).text { Fmt.number($0) })
        }
        return parts.joined(separator: ", ")
    }

    /// "Use g" while the Crown counts portions, "Use portions" while it counts grams.
    private var switchTitle: String {
        steps.countsPortions ? "Use \(record.unit.symbol)" : "Use portions"
    }

    /// "Use g" / "Use portions" for a food with both (never for one counted in servings only).
    @ViewBuilder
    private var switchButton: some View {
        if CrownSteps.canSwitch(record) {
            Button(switchTitle) {
                guard let switched = steps.switched(at: steps.clamped(index), record: record) else { return }
                steps = switched.steps
                index = Double(switched.index)
            }
            .font(.caption2)
            .buttonStyle(.borderless)
        }
    }
}

/// "180 kcal", "→ 710 left" (or "→ 120 over" in orange) and "P 24 · C 3 · F 5".
struct WatchAmountEffect: View {
    let nutrients: NutrientValues
    let remaining: Double?

    var body: some View {
        VStack(spacing: NinaSpace.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                Text(Fmt.energy(nutrients.energy))
                    .font(.system(.body, design: .rounded, weight: .semibold).monospacedDigit())
                    .foregroundStyle(ForestStyle.brand)
                    .contentTransition(.numericText(value: nutrients.energy))
                if let remaining {
                    let effect = DayEffect(remaining: remaining, adding: nutrients.energy)
                    Text(effect.arrowText { Fmt.number($0) })
                        .font(.system(.footnote, design: .rounded, weight: .medium).monospacedDigit())
                        .foregroundStyle(effect.isOver ? NinaColor.outside : ForestStyle.secondary)
                        .contentTransition(.numericText(value: effect.left))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            // The amount's VoiceOver value says both.
            .accessibilityHidden(true)
            WatchMacroLine(nutrients: nutrients)
        }
    }
}

/// "P 24 · C 3 · F 5": the letters in their rings' colours, the grams in white.
struct WatchMacroLine: View {
    let nutrients: NutrientValues

    var body: some View {
        let macros = DayEffect.macros(nutrients)
        HStack(spacing: NinaSpace.s) {
            ForEach(macros) { (macro: DayEffect.Macro) in
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs) {
                    Text(TodaySnapshot.label(macro.nutrient))
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(NutrientStyle.color(macro.nutrient))
                    Text(Fmt.number(macro.grams, decimals: macro.grams < 10 ? 1 : 0))
                        .font(.system(.caption2, design: .rounded, weight: .medium).monospacedDigit())
                        .foregroundStyle(ForestStyle.primary)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DayEffect.spokenMacros(macros) { Fmt.number($0, decimals: 1) })
    }
}
