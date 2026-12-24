import SwiftUI
import NinaCore

// Number entry (round 6, §5.9): one big number for weigh-in, tape, body fat, quick calories and
// amounts; an inline field for forms; a compact − amount + for rows. All take the text as typed
// ("74,2" or "74.2"); NumberEntryText reads and steps it.
//
//     BigNumberEntry(text: $text, unit: "kg", label: "Weight in kilograms", step: 0.1,
//                    placeholder: "74.6", onSameAsLast: { text = last }) { delta in
//         text = NumberEntryText.stepped(text, by: delta, fallback: last, range: 25...300, decimals: 1)
//     }
//     .onSubmit(save)                                       // Return saves
//     InlineNumberField(label: "Height", value: $height, unit: "cm", step: 1, range: 100...230)
//     AmountControl(text: $amount, unit: "g", label: "oats", step: 10) { delta in … }  // "Amount of oats"

/// Reads and steps typed numbers.
enum NumberEntryText {
    /// A value the way people type it here ("74.2", "74,2"): the locale's separator, no grouping.
    static func text(_ value: Double, decimals: Int) -> String {
        guard value.isFinite else { return "" }
        return value.formatted(.number.precision(.fractionLength(max(0, decimals))).grouping(.never))
    }

    /// "74,2", "74.2", "½" → a number; nil when empty or not a number.
    static func parse(_ text: String) -> Double? {
        NumberText.parse(text)
    }

    /// The text moved by `step`, from `fallback` while the field is empty, rounded to `decimals`
    /// and kept in `range`.
    static func stepped(_ text: String, by step: Double, fallback: Double?, range: ClosedRange<Double>, decimals: Int) -> String {
        guard let base = parse(text) ?? fallback else { return text }
        let factor = pow(10, Double(max(0, decimals)))
        let value = ((base + step) * factor).rounded() / factor
        return self.text(min(max(value, range.lowerBound), range.upperBound), decimals: decimals)
    }
}

/// One big number: − · digits in `NinaFont.entry` with the unit · +, the decimal pad focused on
/// appear, the last value as the placeholder, an optional "Same as Last Time" link. The caller
/// owns the text and the stepping (`onStep` gets +step or −step). Return: add `.onSubmit`.
struct BigNumberEntry: View {
    @Binding var text: String
    let unit: String
    let label: String
    let step: Double
    let stepText: String
    let placeholder: String
    let isInvalid: Bool
    let focusOnAppear: Bool
    let sameAsLastTitle: String
    let onSameAsLast: (() -> Void)?
    let onStep: (Double) -> Void

    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = NinaFont.entrySize

    /// - Parameters:
    ///   - label: what VoiceOver reads for the field ("Weight in kilograms").
    ///   - stepText: the step as said on the buttons ("0.1"): "Minus 0.1 kg".
    ///   - isInvalid: draws the field's underline in `alert` (with a `.warning` haptic by the caller).
    init(text: Binding<String>, unit: String, label: String, step: Double, stepText: String? = nil,
         placeholder: String = "0", isInvalid: Bool = false, focusOnAppear: Bool = true,
         sameAsLastTitle: String = "Same as Last Time", onSameAsLast: (() -> Void)? = nil,
         onStep: @escaping (Double) -> Void) {
        _text = text
        self.unit = unit
        self.label = label
        self.step = step
        self.stepText = stepText ?? step.formatted()
        self.placeholder = placeholder
        self.isInvalid = isInvalid
        self.focusOnAppear = focusOnAppear
        self.sameAsLastTitle = sameAsLastTitle
        self.onSameAsLast = onSameAsLast
        self.onStep = onStep
    }

    var body: some View {
        VStack(spacing: NinaSpace.s) {
            HStack(spacing: NinaSpace.m) {
                NinaStepButton(.decrease, label: "Minus \(stepText) \(unit)") { onStep(-step) }
                field
                    .frame(maxWidth: .infinity)
                NinaStepButton(.increase, label: "Plus \(stepText) \(unit)") { onStep(step) }
            }
            if let onSameAsLast {
                Button(sameAsLastTitle, action: onSameAsLast)
                    .font(.subheadline.weight(.semibold))
                    .ninaLink()
            }
        }
        .onAppear {
            if focusOnAppear { focused = true }
        }
    }

    private var field: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
            // iPhone/iPad: the prompt only sizes the field; the last value is drawn over it in
            // secondary (`placeholderOverlay`): a prompt's own style is reduced again on top of
            // the placeholder grey, so even `.secondary` there stays faint.
            TextField(label, text: $text, prompt: prompt)
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(NinaFont.entry(size))
                .multilineTextAlignment(.center)
                .fixedSize()
                .focused($focused)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityLabel(label)
                .accessibilityAdjustableAction { (direction: AccessibilityAdjustmentDirection) in
                    switch direction {
                    case .increment: onStep(step)
                    case .decrement: onStep(-step)
                    default: break
                    }
                }
                .overlay { placeholderOverlay }
            Text(unit)
                .font(.title2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, NinaSpace.xs)
        .overlay(alignment: .bottom) {
            Capsule()
                .fill(isInvalid ? NinaColor.alert : Color.clear)
                .frame(height: 2)
        }
    }

    /// The field's prompt: clear on iPhone/iPad (`placeholderOverlay` draws it); the Mac draws a
    /// prompt in its own placeholder grey whatever its style, so there it is the prompt alone –
    /// with the overlay on top too it was drawn twice, nearly black, and read like a typed value.
    private var prompt: Text {
        #if os(macOS)
        Text(placeholder)
        #else
        Text(placeholder).foregroundStyle(Color.clear)
        #endif
    }

    /// The last value in grey you can read while the field is empty, where the prompt sits (same
    /// font, centred in the field the prompt sized); taps go through to the field. Not on the Mac
    /// (`prompt`).
    @ViewBuilder
    private var placeholderOverlay: some View {
        #if !os(macOS)
        if text.isEmpty {
            Text(placeholder)
                .font(NinaFont.entry(size))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        #endif
    }
}

/// A number in a form row: the label left, the value trailing in `metricS` (accent) as a button;
/// a tap turns it into a focused field with a small − / + pair. Replaces steppers whose value
/// lives in the label ("Height 171 cm − +") and the phase editor's From / To steppers.
struct InlineNumberField: View {
    let label: String
    @Binding var value: Double
    let unit: String
    let step: Double
    let range: ClosedRange<Double>
    let decimals: Int
    let info: NinaInfo?

    @State private var isEditing = false
    @State private var text = ""
    @FocusState private var focused: Bool

    init(label: String, value: Binding<Double>, unit: String, step: Double = 1, range: ClosedRange<Double>,
         decimals: Int = 0, info: NinaInfo? = nil) {
        self.label = label
        _value = value
        self.unit = unit
        self.step = step
        self.range = range
        self.decimals = decimals
        self.info = info
    }

    private var valueText: String { NumberEntryText.text(value, decimals: decimals) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            labelView
            Spacer(minLength: NinaSpace.s)
            if isEditing {
                editor
            } else {
                display
            }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused, isEditing { commit() }
        }
    }

    @ViewBuilder
    private var labelView: some View {
        if let info {
            Text(label).info(info.title, info.text)
        } else {
            Text(label)
        }
    }

    private var display: some View {
        Button {
            text = valueText
            isEditing = true
        } label: {
            // The unit in the accent too: one tappable value ("0.15 kg"), readable (≥ 4.5 : 1).
            MetricText(value: valueText, unit: unit, font: NinaFont.metricS, numericValue: value,
                       tint: NinaColor.accent, unitTint: NinaColor.accent)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
        .accessibilityValue("\(valueText) \(unit)")
        .accessibilityHint("Double-tap to type a number")
        .accessibilityAdjustableAction { (direction: AccessibilityAdjustmentDirection) in
            switch direction {
            case .increment: value = clamped(value + step)
            case .decrement: value = clamped(value - step)
            default: break
            }
        }
    }

    private var editor: some View {
        HStack(spacing: NinaSpace.xxs) {
            NinaStepButton(.decrease, label: "Minus \(step.formatted()) \(unit)") { stepText(-step) }
            TextField(label, text: $text)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(NinaFont.metricS)
                .multilineTextAlignment(.center)
                .frame(minWidth: 64)
                .fixedSize()
                .focused($focused)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .onSubmit(commit)
                .onAppear { focused = true }
            Text(unit)
                .font(NinaFont.unit)
                .foregroundStyle(.secondary)
            NinaStepButton(.increase, label: "Plus \(step.formatted()) \(unit)") { stepText(step) }
        }
    }

    private func stepText(_ delta: Double) {
        text = NumberEntryText.stepped(text, by: delta, fallback: value, range: range, decimals: decimals)
    }

    private func clamped(_ number: Double) -> Double {
        min(max(number, range.lowerBound), range.upperBound)
    }

    private func commit() {
        if let parsed = NumberEntryText.parse(text) {
            value = clamped(parsed)
        }
        isEditing = false
    }
}

/// − amount unit + for rows (Adjust & Log, the Portion page's quick fields): tap the amount to
/// type. At the accessibility sizes put it under the name (the row decides). `label` is the
/// food's name: the field reads "Amount of oats", the steps "Less oats" / "More oats";
/// `canDecrease: false` disables − (the smallest amount). The amount's box has one width for the
/// usual amounts ("60 g", "250 ml", "1 medium"), so − and + sit in the same columns from row to
/// row; a longer amount widens it.
struct AmountControl: View {
    @Binding var text: String
    let unit: String
    let label: String
    let step: Double
    let canDecrease: Bool
    let onStep: (Double) -> Void

    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The box's smallest width, padding included ("1 medium" fits), growing with the text.
    #if os(macOS)
    @ScaledMetric(relativeTo: .headline) private var boxWidth: CGFloat = 88
    #else
    @ScaledMetric(relativeTo: .headline) private var boxWidth: CGFloat = 100
    #endif

    /// None at the accessibility sizes: there the control sits under the name, and a wide box could
    /// run past a narrow phone's edge.
    private var minBoxWidth: CGFloat? { typeSize.isAccessibilitySize ? nil : boxWidth }

    init(text: Binding<String>, unit: String, label: String, step: Double, canDecrease: Bool = true,
         onStep: @escaping (Double) -> Void) {
        _text = text
        self.unit = unit
        self.label = label
        self.step = step
        self.canDecrease = canDecrease
        self.onStep = onStep
    }

    var body: some View {
        HStack(spacing: NinaSpace.xxs) {
            NinaStepButton(.decrease, label: "Less \(label)") { onStep(-step) }
                .disabled(!canDecrease)
            amount
            NinaStepButton(.increase, label: "More \(label)") { onStep(step) }
        }
    }

    private var fieldLabel: String { "Amount of \(label)" }

    private var amount: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            TextField(fieldLabel, text: $text, prompt: Text("0"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(NinaFont.metricS)
                .multilineTextAlignment(.trailing)
                .frame(minWidth: 28)
                .fixedSize()
                .focused($focused)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityLabel(fieldLabel)
            Text(unit)
                .font(NinaFont.unit)
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .padding(.horizontal, NinaSpace.s)
        .frame(minWidth: minBoxWidth, minHeight: 32, alignment: .trailing)
        .background(Color.secondary.opacity(0.08), in: .rect(cornerRadius: NinaRadius.tile, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}
