import SwiftUI
import BinisoftKit
import NinaCore

/// A number to type, with − and + (`NumberStep`): Goals & Plan's body data, targets and target
/// weight. The value follows every keystroke, so a Save, Done or swipe before Return never loses
/// what was typed; a number outside the range isn't taken (the value stays what it was until the
/// field holds a valid one again). Where a value may be unset (`canBeEmpty`), an empty field
/// means "not set". At large text sizes the field goes under the title.
struct GoalsNumberRow: View {
    let title: String
    @Binding var value: Double?
    var unit: String = ""
    let step: Double
    let range: ClosedRange<Double>
    var decimals: Int = 0
    /// Where − and + start from an empty field.
    var start: Double
    /// Shown in an empty field.
    var placeholder: String = ""
    var canBeEmpty = false

    @Environment(\.dynamicTypeSize) private var typeSize
    /// Room for "10000" or "172,5", growing with the text.
    @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 64
    @State private var text = ""
    /// The value when typing began: what an invalid entry leaves in place.
    @State private var valueBeforeTyping: Double? = nil
    @FocusState private var isFocused: Bool

    var body: some View {
        row
            .onAppear(perform: showValue)
            .onChange(of: value) { _, _ in
                // While typing, the field owns its text (the value follows it); otherwise show the value.
                if !isFocused { showValue() }
            }
            .onChange(of: text) { _, _ in takeTyped() }
            .onChange(of: isFocused) { _, focused in
                if focused {
                    valueBeforeTyping = value
                } else {
                    showValue()
                }
            }
    }

    /// The title beside the field (it wraps; the field, unit and stepper keep their size), or
    /// above it once the text is large.
    @ViewBuilder
    private var row: some View {
        if typeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: 6) {
                titleText
                HStack {
                    Spacer(minLength: 0)
                    controls
                }
            }
        } else {
            HStack(spacing: 10) {
                titleText
                Spacer(minLength: 0)
                controls
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            field
            if !unit.isEmpty {
                Text(unit)
                    .foregroundStyle(.secondary)
            }
            Stepper(title, onIncrement: { stepBy(up: true) }, onDecrement: { stepBy(up: false) })
                .labelsHidden()
        }
        .fixedSize()
    }

    private var field: some View {
        TextField(title, text: $text, prompt: placeholder.isEmpty ? nil : Text(placeholder))
            .labelsHidden()
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .focused($isFocused)
            .frame(width: fieldWidth)
            .accessibilityLabel(title)
            #if os(iOS)
            .keyboardType(decimals > 0 ? .decimalPad : .numberPad)
            #endif
    }

    /// The value as the keyboard types it ("72,5" with a decimal comma, "1990" without grouping).
    private func showValue() {
        text = value.map { Fmt.editableNumber($0, decimals: decimals) } ?? ""
    }

    /// What is typed becomes the value right away when it is a number in the range; an empty field
    /// unsets it where allowed; anything else leaves the value from before typing.
    private func takeTyped() {
        guard isFocused else { return }
        let typed = text.trimmingCharacters(in: .whitespaces)
        if typed.isEmpty {
            setValue(canBeEmpty ? nil : valueBeforeTyping)
        } else if let number = NumberText.parse(typed), range.contains(number) {
            // Unchanged at the shown precision: keep the stored value exactly.
            if let current = value, abs(current - number) < halfLastDigit { return }
            setValue(number)
        } else {
            setValue(valueBeforeTyping)
        }
    }

    private func setValue(_ new: Double?) {
        if new != value { value = new }
    }

    private var halfLastDigit: Double { 0.5 / pow(10, Double(decimals)) }

    private func stepBy(up: Bool) {
        let next = NumberStep.step(value, up: up, by: step, in: range, start: start)
        value = next
        valueBeforeTyping = next
        text = Fmt.editableNumber(next, decimals: decimals)
    }
}

/// Birth year, height (with Apple Health's height as a hint) and the calculator's weight.
struct GoalsBodyRows: View {
    @Binding var form: GoalsForm
    @Binding var weight: Double

    var body: some View {
        GoalsNumberRow(title: "Birth year", value: birthYear, step: 1, range: 1920...2015, start: 1990,
                       placeholder: "Not set", canBeEmpty: true)
        GoalsNumberRow(title: "Height", value: $form.heightCm, unit: "cm", step: 1, range: 120...230, decimals: 1,
                       start: 172, placeholder: "Not set", canBeEmpty: true)
        HealthHeightHint(heightCm: form.heightCm ?? 0)
        GoalsNumberRow(title: "Weight", value: weightValue, unit: "kg", step: 0.5, range: 30...250, decimals: 1,
                       start: NinaSettings.fallbackWeightKg)
    }

    private var birthYear: Binding<Double?> {
        Binding<Double?>(get: { form.birthYear.map(Double.init) }, set: { (year: Double?) in
            form.birthYear = year.map { Int($0.rounded()) }
        })
    }

    private var weightValue: Binding<Double?> {
        Binding<Double?>(get: { weight }, set: { (kilograms: Double?) in
            if let kilograms { weight = kilograms }
        })
    }
}

/// The daily targets: calories, macros, fiber, the limits and water – each typed or stepped.
struct GoalsTargetRows: View {
    @Binding var targets: DailyTargets

    var body: some View {
        GoalsNumberRow(title: "Calories", value: amount(\.energy), unit: "kcal", step: 50, range: 0...10_000, start: 2000)
        GoalsNumberRow(title: "Protein", value: amount(\.protein), unit: "g", step: 5, range: 0...1000, start: 100)
        GoalsNumberRow(title: "Carbohydrates", value: amount(\.carbs), unit: "g", step: 5, range: 0...2000, start: 250)
        GoalsNumberRow(title: "Fat", value: amount(\.fat), unit: "g", step: 2, range: 0...1000, start: 70)
        GoalsNumberRow(title: "Fiber", value: amount(\.fiber), unit: "g", step: 1, range: 0...200, start: 30)
        GoalsNumberRow(title: "Sugar (max)", value: amount(\.sugarMax), unit: "g", step: 5, range: 0...1000, start: 50)
        GoalsNumberRow(title: "Saturated fat (max)", value: amount(\.saturatedFatMax), unit: "g", step: 1, range: 0...1000, start: 22)
        GoalsNumberRow(title: "Salt (max)", value: salt, unit: "g", step: 0.5, range: 0...100, decimals: 1, start: 5)
        GoalsNumberRow(title: "Water", value: amount(\.water), unit: "ml", step: 250, range: 0...10_000, start: 2000)
    }

    private func amount(_ path: WritableKeyPath<DailyTargets, Double>) -> Binding<Double?> {
        Binding<Double?>(get: { targets[keyPath: path] }, set: { (value: Double?) in
            if let value { targets[keyPath: path] = value }
        })
    }

    /// Salt in grams (one decimal) for the sodium limit in mg: 5 g salt = 2,000 mg sodium.
    private var salt: Binding<Double?> {
        Binding<Double?>(get: { (targets.sodiumMax * 2.5 / 100).rounded() / 10 }, set: { (grams: Double?) in
            if let grams { targets.sodiumMax = grams / 2.5 * 1000 }
        })
    }
}

/// The priorities: tap to add (up to four, numbered in order) or remove.
struct GoalsFocusRows: View {
    @Binding var focus: [Nutrient]

    private static let choices: [Nutrient] = Nutrient.allCases.filter { $0 != .energy && $0 != .water }

    var body: some View {
        ForEach(Self.choices, id: \.self) { (nutrient: Nutrient) in
            Button {
                toggle(nutrient)
            } label: {
                row(nutrient)
            }
            .buttonStyle(.plain)
        }
    }

    private func row(_ nutrient: Nutrient) -> some View {
        HStack {
            Text(nutrient.title).foregroundStyle(.primary)
            Spacer()
            if let index = focus.firstIndex(of: nutrient) {
                Text("\(index + 1)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Brand.accent, in: .circle)
            }
        }
        .contentShape(.rect)
    }

    private func toggle(_ nutrient: Nutrient) {
        if let index = focus.firstIndex(of: nutrient) {
            focus.remove(at: index)
        } else if focus.count < 4 {
            focus.append(nutrient)
        }
    }
}
