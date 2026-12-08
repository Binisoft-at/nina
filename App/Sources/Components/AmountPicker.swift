import SwiftUI
import BinisoftKit
import NinaCore

/// The units a food can be measured in, and moving an amount between them – shared by the compact
/// `AmountPicker` (forms) and the big `AmountEntry` (the Portion page).
struct AmountUnits {
    let record: FoodRecord
    let language: FoodLanguage

    struct Option: Hashable, Identifiable {
        let label: String
        let amount: Double
        var id: String { label + "|" + NumberText.plain(amount) }
    }

    /// The food's portions, then g or ml (also grams of a drink), or servings.
    var options: [Option] {
        var result = record.servings.map { Option(label: $0.label(language), amount: $0.amount) }
        switch record.unit {
        case .gram: result.append(Option(label: "g", amount: 1))
        case .milliliter:
            result.append(Option(label: "ml", amount: 1))
            result.append(Option(label: "g", amount: 1 / max(record.density, 0.1)))
        case .serving: result.append(Option(label: BaseUnit.serving.symbol, amount: 1))
        }
        var seen = Set<String>()
        return result.filter { seen.insert($0.label).inserted }
    }

    func selected(_ amount: AmountText) -> Option {
        let all = options
        return all.first { $0.label == amount.unitLabel && abs($0.amount - amount.unitAmount) < 0.0001 }
            ?? all.first { $0.label == amount.unitLabel }
            ?? Option(label: amount.unitLabel, amount: amount.unitAmount)
    }

    /// g or ml (also grams of a drink): gram steps and chips, not portions.
    func isBase(_ amount: AmountText) -> Bool { AmountText.isBaseLabel(selected(amount).label) }

    /// The quick amounts: grams or millilitres, or ½ · 1 · 1½ · 2 · 3 of a portion.
    func quickValues(_ amount: AmountText) -> [Double] {
        if isBase(amount) {
            return record.unit == .milliliter ? [100, 200, 250, 330, 500] : [25, 50, 100, 150, 200, 250]
        }
        return [0.5, 1, 1.5, 2, 3]
    }

    /// − and + move by 5 g below 100 g, then 10 g; portions by ½.
    func step(_ amount: AmountText) -> Double {
        isBase(amount) ? (amount.quantity >= 100 ? 10 : 5) : 0.5
    }

    /// The smallest amount − goes to: 1 g, ¼ of a portion.
    func minimum(_ amount: AmountText) -> Double {
        isBase(amount) ? 1 : 0.25
    }

    /// "g", "ml", "serving", "slice (30 g)", "glass (250 ml)" – a label's own bracket isn't repeated.
    func title(_ option: Option) -> String {
        if AmountText.isBaseLabel(option.label) { return option.label }
        if option.amount == 1, option.label == BaseUnit.serving.symbol { return option.label }
        let label = PortionLabel.display(option.label, baseUnit: record.unit)
        guard record.unit != .serving else { return label }
        return "\(label) (\(Fmt.number(option.amount, decimals: option.amount < 10 ? 1 : 0)) \(record.unit.symbol))"
    }

    /// The unit next to the big number: "g", "ml", "medium", "slice", "servings".
    func unitWord(_ amount: AmountText) -> String {
        if AmountText.isBaseLabel(amount.unitLabel) { return amount.unitLabel }
        if amount.unitLabel == BaseUnit.serving.symbol || amount.unitLabel.isEmpty, record.unit == .serving {
            return amount.quantity <= 1 ? "serving" : "servings"
        }
        if amount.unitLabel.isEmpty { return record.unit.symbol }
        return PortionLabel.display(amount.unitLabel, baseUnit: record.unit)
    }

    /// The same amount in another unit (150 g → 5 × slice of 30 g).
    func converted(_ amount: AmountText, to option: Option) -> AmountText {
        var quantity = option.amount > 0 ? amount.total / option.amount : 1
        if AmountText.isBaseLabel(option.label) {
            quantity = max(1, quantity.rounded())
        } else {
            quantity = max(0.25, (quantity * 4).rounded() / 4)
        }
        return AmountText(quantity: quantity, unitLabel: option.label, unitAmount: option.amount, baseUnit: record.unit)
    }
}

/// How much, in a form row: a number and a unit (the food's portions, g or ml, servings), with
/// quick chips. Switching the unit keeps the amount the same where it can (150 g → 5 × slice of
/// 30 g). The field shows the amount precisely and writes back only what the person types, so
/// opening and saving never rounds an amount.
struct AmountPicker: View {
    let record: FoodRecord
    let language: FoodLanguage
    @Binding var amount: AmountText

    @State private var text = ""
    /// Bumped by the chips and the stepper: their taps tick, typed digits don't.
    @State private var tick = 0
    @FocusState private var focused: Bool

    private var units: AmountUnits { AmountUnits(record: record, language: language) }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s + 2) {
            HStack(spacing: NinaSpace.s + 2) {
                TextField("Amount", text: $text)
                    .font(NinaFont.metricM)
                    .focused($focused)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .frame(minWidth: 70, maxWidth: 120)
                    .onChange(of: text) { _, newValue in typed(newValue) }
                Picker("Unit", selection: Binding(get: { units.selected(amount) }, set: { change(to: $0) })) {
                    ForEach(units.options) { option in
                        Text(units.title(option)).tag(option)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                Spacer(minLength: 0)
                Stepper("Adjust", onIncrement: { step(+1) }, onDecrement: { step(-1) })
                    .labelsHidden()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: NinaSpace.s) {
                    ForEach(units.quickValues(amount), id: \.self) { (value: Double) in
                        FilterChip(quickTitle(value), isOn: abs(amount.quantity - value) < 0.0001) { pick(value) }
                    }
                }
            }
        }
        .onAppear { text = Fmt.amountField(amount.quantity) }
        .onChange(of: amount.quantity) { _, newValue in
            if NumberText.parse(text) != newValue { text = Fmt.amountField(newValue) }
        }
        .sensoryFeedback(NinaHaptic.selection, trigger: tick)
    }

    /// "100 g" for a measure, "½" for a portion.
    private func quickTitle(_ value: Double) -> String {
        units.isBase(amount) ? "\(AmountText.quantity(value)) \(amount.unitLabel)" : AmountText.quantity(value)
    }

    private func pick(_ value: Double) {
        amount.quantity = value
        text = Fmt.amountField(value)
        tick += 1
    }

    /// A typed amount. The text the field shows for the current amount (two decimals at most) never
    /// writes back, so 0.333 stays 0.333 until the person types something else.
    private func typed(_ newValue: String) {
        guard newValue != Fmt.amountField(amount.quantity) else { return }
        if let value = NumberText.parse(newValue), value > 0, value <= AmountText.largestTyped, value != amount.quantity {
            amount.quantity = value
        }
    }

    private func change(to option: AmountUnits.Option) {
        amount = units.converted(amount, to: option)
        text = Fmt.amountField(amount.quantity)
    }

    private func step(_ direction: Double) {
        let next = max(units.minimum(amount), amount.quantity + direction * units.step(amount))
        amount.quantity = next
        text = Fmt.amountField(next)
        tick += 1
    }
}

/// How much, as the task of a page (round 6, the Portion page): the amount in big rounded digits
/// with − and + (`BigNumberEntry`, tap the number to type), its weight under a portion
/// ("= 118 g"), the units as chips and the quick amounts as chips. Same rules as `AmountPicker`:
/// a unit change keeps the amount where it can, and only typed digits write back.
struct AmountEntry: View {
    let record: FoodRecord
    let language: FoodLanguage
    @Binding var amount: AmountText
    /// The number field takes the focus when the page opens (off on the Portion page: Add is the
    /// usual next tap, and the keyboard would cover it).
    var focusOnAppear = false

    @State private var text = ""
    /// Bumped by the chips: their taps tick (− and + play their own).
    @State private var tick = 0

    private var units: AmountUnits { AmountUnits(record: record, language: language) }

    var body: some View {
        VStack(spacing: NinaSpace.m) {
            BigNumberEntry(text: $text, unit: units.unitWord(amount), label: "Amount of \(record.displayName(language))",
                           step: units.step(amount), stepText: AmountText.quantity(units.step(amount)),
                           placeholder: "0", focusOnAppear: focusOnAppear) { delta in
                step(delta)
            }
            if !units.isBase(amount), record.unit != .serving {
                Text("= \(Fmt.number(amount.total, decimals: amount.total < 10 ? 1 : 0)) \(record.unit.symbol)")
                    .font(NinaFont.metricXS)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText(value: amount.total))
            }
            chipRow(title: "Unit") {
                ForEach(units.options) { (option: AmountUnits.Option) in
                    FilterChip(units.title(option), isOn: option == units.selected(amount)) { change(to: option) }
                }
            }
            chipRow(title: "Quick amounts") {
                ForEach(units.quickValues(amount), id: \.self) { (value: Double) in
                    FilterChip(quickTitle(value), isOn: abs(amount.quantity - value) < 0.0001) { pick(value) }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { text = Fmt.amountField(amount.quantity) }
        .onChange(of: text) { _, newValue in typed(newValue) }
        .onChange(of: amount.quantity) { _, newValue in
            if NumberText.parse(text) != newValue { text = Fmt.amountField(newValue) }
        }
        .sensoryFeedback(NinaHaptic.selection, trigger: tick)
    }

    /// A row of chips that wraps onto the next line (large text) – a group for VoiceOver.
    private func chipRow<Chips: View>(title: String, @ViewBuilder chips: () -> Chips) -> some View {
        NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.s) {
            chips()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    /// "100 g" for a measure, "½" for a portion.
    private func quickTitle(_ value: Double) -> String {
        units.isBase(amount) ? "\(AmountText.quantity(value)) \(amount.unitLabel)" : AmountText.quantity(value)
    }

    private func pick(_ value: Double) {
        amount.quantity = value
        text = Fmt.amountField(value)
        tick += 1
    }

    private func typed(_ newValue: String) {
        guard newValue != Fmt.amountField(amount.quantity) else { return }
        if let value = NumberText.parse(newValue), value > 0, value <= AmountText.largestTyped, value != amount.quantity {
            amount.quantity = value
        }
    }

    private func change(to option: AmountUnits.Option) {
        amount = units.converted(amount, to: option)
        text = Fmt.amountField(amount.quantity)
        tick += 1
    }

    private func step(_ delta: Double) {
        let next = max(units.minimum(amount), amount.quantity + delta)
        amount.quantity = next
        text = Fmt.amountField(next)
    }
}

/// Energy and macros of an amount (round 6): the kcal in big rounded digits with its share of the
/// day's target, and protein, carbs and fat as meters against the day's targets (`MacroMeters`).
struct NutritionPreview: View {
    let values: NutrientValues
    let targets: DailyTargets

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    energy
                    Spacer(minLength: NinaSpace.s)
                    share
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    energy
                    share
                }
            }
            MacroMeters(Nutrient.macros.map { NutritionPreview.meter($0, value: values.value($0), target: targets.target(for: $0) ?? 0) })
        }
        .animation(NinaMotion.pick(NinaMotion.fill, reduceMotion: reduceMotion), value: values.energy)
    }

    private var energy: some View {
        MetricText(value: Fmt.energy(values.energy, showUnit: false), unit: "kcal", font: NinaFont.metricL, numericValue: values.energy)
    }

    @ViewBuilder
    private var share: some View {
        if targets.energy > 0 {
            Text("\(Fmt.percent(values.energy / targets.energy)) of your day")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
        }
    }

    /// A nutrient's meter; without a target just the amount (no bar to fill).
    static func meter(_ nutrient: Nutrient, value: Double, target: Double, added: Double = 0) -> MacroMeter {
        if target > 0 {
            return MacroMeter(nutrient, value: value, target: target, added: added)
        }
        let amount = Fmt.nutrient(value, nutrient)
        return MacroMeter(id: nutrient.rawValue, title: nutrient.shortTitle, value: value, target: 0,
                          fill: NutrientStyle.color(nutrient), ink: NutrientStyle.ink(nutrient),
                          valueText: Fmt.nutrient(value, nutrient, showUnit: false), targetText: nutrient.measure.symbol,
                          added: added, spoken: "\(nutrient.title), \(amount)")
    }
}
