import SwiftUI
import BinisoftKit
import NinaCore
#if os(macOS)
import AppKit
#endif

extension View {
    /// Mac: a sheet opens with no text field focused. AppKit makes a new sheet's first field the
    /// first responder and selects its digits (Height in Goals & Plan and in Set Your Goal, before
    /// Sex or Born were touched), so one stray key replaced the value. A click or Tab focuses a
    /// field as usual. Only a sheet's own window is touched; on iPhone and iPad a no-op.
    func ninaNoInitialFocus() -> some View {
        #if os(macOS)
        onAppear {
            // Next turn of the main queue: after the sheet became the key window and picked its
            // first field.
            Task { @MainActor in
                guard let window = NSApp.keyWindow, window.sheetParent != nil else { return }
                _ = window.makeFirstResponder(nil)
            }
        }
        #else
        self
        #endif
    }
}

/// A number to type in a form row (round 6 `InlineNumberField` look, built on round 5's typed
/// rows, `NumberStep`): the value trailing in rounded digits (accent) with its unit; while the
/// field is being typed in, a − / + pair joins it (no system stepper – no ▲▼ on the Mac). The
/// value follows every keystroke, so a Save, Done or swipe before Return never loses what was
/// typed; a number outside the range isn't taken (the value stays what it was until the field
/// holds a valid one again). Where a value may be unset (`canBeEmpty`), an empty field means "not
/// set". VoiceOver steps it with swipes up and down. At large text sizes the field goes under the
/// title.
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

    /// The title beside the field (it wraps; the field and unit keep their size), or above it
    /// once the text is large.
    @ViewBuilder
    private var row: some View {
        if typeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                titleText
                HStack {
                    Spacer(minLength: 0)
                    controls
                }
            }
        } else {
            HStack(spacing: NinaSpace.s) {
                titleText
                Spacer(minLength: 0)
                controls
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .font(NinaFont.row)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var controls: some View {
        HStack(spacing: NinaSpace.xxs) {
            if isFocused {
                NinaStepButton(.decrease, label: "Minus \(stepText) \(unit)") { stepBy(up: false) }
            }
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                field
                if !unit.isEmpty {
                    Text(unit)
                        .font(NinaFont.unit)
                        .foregroundStyle(.secondary)
                }
            }
            if isFocused {
                NinaStepButton(.increase, label: "Plus \(stepText) \(unit)") { stepBy(up: true) }
            }
        }
        .fixedSize()
    }

    private var field: some View {
        TextField(title, text: $text, prompt: placeholder.isEmpty ? nil : Text(placeholder))
            .labelsHidden()
            .multilineTextAlignment(.trailing)
            .font(NinaFont.metricS)
            .foregroundStyle(isFocused ? Color.primary : NinaColor.accent)
            .focused($isFocused)
            .frame(width: fieldWidth)
            .accessibilityLabel(title)
            .accessibilityAdjustableAction { (direction: AccessibilityAdjustmentDirection) in
                switch direction {
                case .increment: stepBy(up: true)
                case .decrement: stepBy(up: false)
                default: break
                }
            }
            #if os(iOS)
            .keyboardType(decimals > 0 ? .decimalPad : .numberPad)
            #endif
    }

    /// "0.5", "50" – the step as said on − and +.
    private var stepText: String { Fmt.number(step, decimals: 2) }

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

/// "Born": the birth year as a menu of years (§5.9), "Not set" first.
struct GoalsYearPicker: View {
    @Binding var year: Int?
    var range: ClosedRange<Int> = 1920...2015

    var body: some View {
        Picker("Born", selection: $year) {
            Text("Not set").tag(Int?.none)
            ForEach(years, id: \.self) { (option: Int) in
                Text(String(option)).tag(Int?.some(option))
            }
        }
        .pickerStyle(.menu)
    }

    /// The newest first; a stored year outside the range stays choosable.
    private var years: [Int] {
        var list = Array(range.reversed())
        if let year, !range.contains(year) {
            list.append(year)
            list.sort(by: >)
        }
        return list
    }
}

/// Birth year (a menu), height (with Apple Health's height as a hint) and the calculator's weight.
struct GoalsBodyRows: View {
    @Binding var form: GoalsForm
    @Binding var weight: Double

    var body: some View {
        GoalsYearPicker(year: $form.birthYear)
        GoalsNumberRow(title: "Height", value: $form.heightCm, unit: "cm", step: 1, range: 120...230, decimals: 1,
                       start: 172, placeholder: "Not set", canBeEmpty: true)
        HealthHeightHint(heightCm: form.heightCm ?? 0)
        GoalsNumberRow(title: "Weight", value: weightValue, unit: "kg", step: 0.5, range: 30...250, decimals: 1,
                       start: NinaSettings.fallbackWeightKg)
    }

    private var weightValue: Binding<Double?> {
        Binding<Double?>(get: { weight }, set: { (kilograms: Double?) in
            if let kilograms { weight = kilograms }
        })
    }
}

/// The page's answer first (§6 Goals): "Your goal · 2,400 kcal" with protein, carbs, fat and
/// fiber as chips in their nutrient colours; the numbers roll when they change.
struct GoalsResultCard: View {
    let title: String
    let detail: String?
    let targets: DailyTargets

    /// The chips' dot grows with the label (`NinaFont.label`, footnote) and keeps its middle about
    /// half a capital's height over the baseline: a fixed 6 pt dot on the baseline read as a full
    /// stop at large text (".Protein").
    @ScaledMetric(relativeTo: .footnote) private var dot: CGFloat = 6
    @ScaledMetric(relativeTo: .footnote) private var dotLift: CGFloat = 4.5

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Text(title)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            MetricText(value: Fmt.energy(targets.energy, showUnit: false), unit: "kcal", font: NinaFont.metricL,
                       numericValue: targets.energy)
            NinaFlow(spacing: NinaSpace.s) {
                chip(.protein, targets.protein)
                chip(.carbs, targets.carbs)
                chip(.fat, targets.fat)
                if targets.fiber > 0 {
                    chip(.fiber, targets.fiber)
                }
            }
            if let detail {
                Text(detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, NinaSpace.xs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// "● P 125 g"
    private func chip(_ nutrient: Nutrient, _ grams: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
            Circle()
                .fill(NutrientStyle.color(nutrient))
                .frame(width: dot, height: dot)
                .alignmentGuide(.firstTextBaseline) { (dimensions: ViewDimensions) -> CGFloat in
                    dimensions.height / 2 + dotLift
                }
            Text(nutrient.shortTitle)
                .font(NinaFont.label)
            Text(Fmt.grams(grams))
                .font(NinaFont.metricXS)
                .contentTransition(.numericText(value: grams))
        }
        .foregroundStyle(NutrientStyle.ink(nutrient))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .ninaTinted(NutrientStyle.color(nutrient), in: Capsule())
    }

    private var spoken: String {
        var text = "\(title): \(Fmt.energy(targets.energy)), protein \(Fmt.grams(targets.protein)), carbs \(Fmt.grams(targets.carbs)), fat \(Fmt.grams(targets.fat))"
        if targets.fiber > 0 { text += ", fiber \(Fmt.grams(targets.fiber))" }
        if let detail { text += ". " + detail }
        return text
    }
}

/// One step of "How it's calculated": its number in a small circle, the title and the result,
/// and the formula with your numbers in monospaced digits.
struct GoalsStepRow: View {
    let number: Int
    let step: GoalStep

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
            Text("\(number)")
                .font(NinaFont.metricXS)
                .foregroundStyle(NinaColor.accentInk)
                .frame(width: 24, height: 24)
                .ninaTinted(NinaColor.accent, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    Text(step.title)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: NinaSpace.s)
                    MetricText(value: Fmt.number(step.value), unit: step.unit, font: NinaFont.metricS,
                               numericValue: step.value)
                }
                Text(step.formula)
                    .font(NinaFont.note)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number): \(step.title), \(Fmt.number(step.value)) \(step.unit). \(step.formula)")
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
                    .background(NinaColor.actionFill, in: .circle)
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
