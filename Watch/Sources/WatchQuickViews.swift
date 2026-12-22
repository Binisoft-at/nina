import SwiftUI
import NinaCore

/// Quick Calories: a number of kcal with the Digital Crown (10 per detent), on the meal the Log
/// page logs to ("To 🍎 Snacks"), with what it leaves of the day. Add logs it and moves to Today
/// (`onAdded`). With `choose` it picks the calories for a line dictation didn't find instead
/// ("Use 450 kcal") and goes back. Scrolls at large text sizes; Add floats at the bottom (a double
/// tap adds too).
struct WatchQuickCaloriesView: View {
    let meal: String
    let remaining: Double?
    /// Instead of logging: hand the calories back (a dictated line logged as calories).
    let choose: ((Double) -> Void)?
    let onAdded: (() -> Void)?

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kilocalories: Double
    /// The Crown turns the number right away (it would scroll the screen otherwise).
    @FocusState private var numberFocused: Bool

    private static let range: ClosedRange<Double> = 10...3000

    init(meal: String, remaining: Double? = nil, start: Double = 300, choose: ((Double) -> Void)? = nil,
         onAdded: (() -> Void)? = nil) {
        self.meal = meal
        self.remaining = remaining
        self.choose = choose
        self.onAdded = onAdded
        let first = (start / 10).rounded() * 10
        _kilocalories = State(initialValue: min(max(first, Self.range.lowerBound), Self.range.upperBound))
    }

    private var slot: MealSlot { model.settings.meal(meal) }
    /// The Crown's value to the nearest 10 kcal.
    private var value: Double { (kilocalories / 10).rounded() * 10 }

    var body: some View {
        ScrollView {
            VStack(spacing: NinaSpace.xs) {
                number
                effect
                Text("To \([slot.emoji, slot.name].filter { !$0.isEmpty }.joined(separator: " "))")
                    .font(.footnote)
                    .foregroundStyle(ForestStyle.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, NinaSpace.xs)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(choose == nil ? "Quick" : "Calories")
        .containerBackground(WatchStyle.background, for: .navigation)
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button(action: add) {
                    Label(addTitle, systemImage: choose == nil ? "bolt.fill" : "checkmark")
                }
                .tint(NinaColor.actionFill)
                .handGestureShortcut(.primaryAction)
                .accessibilityLabel(addSpoken)
            }
        }
        .onAppear { numberFocused = true }
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs + 1) {
            Text("\(Int(value))")
                .font(NinaFont.entry(42))
                .foregroundStyle(ForestStyle.primary)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText(value: value))
            Text("kcal")
                .font(.headline)
                .foregroundStyle(ForestStyle.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, NinaSpace.xs)
        .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .focusable()
        .focused($numberFocused)
        .digitalCrownRotation($kilocalories, from: Self.range.lowerBound, through: Self.range.upperBound, by: 10,
                              sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories")
        .accessibilityValue(spokenValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: kilocalories = min(value + 10, Self.range.upperBound)
            case .decrement: kilocalories = max(value - 10, Self.range.lowerBound)
            default: break
            }
        }
    }

    /// "→ 710 left" (or "→ 120 over" in orange).
    @ViewBuilder
    private var effect: some View {
        if let remaining {
            let effect = DayEffect(remaining: remaining, adding: value)
            Text(effect.arrowText { Fmt.number($0) })
                .font(.system(.footnote, design: .rounded, weight: .medium).monospacedDigit())
                .foregroundStyle(effect.isOver ? NinaColor.outside : ForestStyle.secondary)
                .contentTransition(.numericText(value: effect.left))
                .accessibilityHidden(true)
        }
    }

    private var addTitle: String {
        choose == nil ? "Add" : "Use"
    }

    /// "Add 300 kilocalories to Snacks", "Use 450 kilocalories".
    private var addSpoken: String {
        let amount = "\(Int(value)) kilocalories"
        return choose == nil ? "Add \(amount) to \(slot.name)" : "Use \(amount)"
    }

    /// "300 kilocalories, 590 left".
    private var spokenValue: String {
        var text = "\(Int(value)) kilocalories"
        if let remaining {
            text += ", " + DayEffect(remaining: remaining, adding: value).text { Fmt.number($0) }
        }
        return text
    }

    private func add() {
        if let choose {
            choose(value)
            dismiss()
            return
        }
        model.quick(value, meal: meal)
        dismiss()
        onAdded?()
    }
}
