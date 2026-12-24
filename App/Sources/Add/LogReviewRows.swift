import SwiftUI
import NinaCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// One item of Nina's suggestion (`LogReviewSheet`): the badge and the name (a food Nina made can
/// be renamed), its tags (✦ Estimate, Edited, New / Yours / Built-in / Saved meal / Quick), the
/// amount (− amount +, the unit where the food has portions) beside its kcal, P / C / F under it
/// (tap them to type kcal and macros), the meal when the items keep meals of their own, × to
/// remove (also a swipe, both with Undo) and, in the context menu, the meal and Nina's suggestion
/// back. At the accessibility sizes everything stacks; nothing is cut.
struct LogReviewRow: View {
    let item: LogReview.Item
    let review: LogReview
    let showsMeal: Bool
    let update: ((inout LogReview) -> Void) -> Void
    let remove: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editsValues = false
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    /// The badge's column grows with the text (at most 1.6 ×, as far as a food badge grows).
    @ScaledMetric(relativeTo: .body) private var badgeColumn: CGFloat = 32

    private var badgeSide: CGFloat { min(badgeColumn, 32 * 1.6) }

    init(item: LogReview.Item, review: LogReview, showsMeal: Bool, update: @escaping ((inout LogReview) -> Void) -> Void,
         remove: @escaping () -> Void) {
        self.item = item
        self.review = review
        self.showsMeal = showsMeal
        self.update = update
        self.remove = remove
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .top, spacing: NinaSpace.s) {
                CategoryBadge(category: item.category, emoji: FoodEmoji.emoji(for: [item.name], category: item.category), size: 32)
                    .frame(width: badgeSide, height: badgeSide)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    nameView
                    tags
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                removeButton
            }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.s) {
                    amount
                    energy
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: NinaSpace.s) {
                        amount
                        Spacer(minLength: NinaSpace.s)
                        energy
                    }
                    VStack(alignment: .leading, spacing: NinaSpace.s) {
                        amount
                        energy
                    }
                }
            }
            macros
            if editsValues, item.canEditValues {
                LogReviewValueFields(item: item) { nutrient, value in
                    update { $0.setValue(nutrient, value, of: item.id) }
                }
            }
            if showsMeal {
                mealMenu
            }
        }
        .padding(.vertical, NinaSpace.xs)
        .onAppear { name = item.name }
        .onChange(of: item.name) { _, newValue in
            if !nameFocused { name = newValue }
        }
        // The name counts as it is typed (Add right after typing keeps it); an empty field keeps
        // the old name and shows it again when the field is left.
        .onChange(of: name) { _, newValue in
            // The field takes Return as a new line (it wraps): it ends editing instead.
            if newValue.contains("\n") {
                name = newValue.replacingOccurrences(of: "\n", with: "")
                nameFocused = false
                return
            }
            if nameFocused { commitName(resetsEmpty: false) }
        }
        .onChange(of: nameFocused) { _, focused in
            if !focused { commitName() }
        }
        .swipeActions(edge: .trailing) {
            Button("Remove", systemImage: "trash", role: .destructive, action: remove)
        }
        .contextMenu { menu }
    }

    // MARK: Name and tags

    @ViewBuilder
    private var nameView: some View {
        if item.canRename {
            // Wraps like the names beside it (a long name is never cut at large text); Return ends
            // editing (`onChange(of: name)`).
            TextField("Name", text: $name, axis: .vertical)
                .lineLimit(1...4)
                .font(NinaFont.row)
                .textFieldStyle(.plain)
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit { commitName() }
                .accessibilityLabel("Name of the new food")
                .accessibilityValue(name)
        } else {
            Text(item.name)
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var tags: some View {
        HStack(spacing: NinaSpace.xs) {
            if item.showsEstimate {
                AIEstimateTag()
            } else if item.valuesEdited {
                tag("Edited", isAccent: true)
            }
            tag(item.source.tag, isAccent: item.source == .new)
            if !item.brand.isEmpty {
                Text(item.brand)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private func tag(_ text: String, isAccent: Bool) -> some View {
        Text(text)
            .font(NinaFont.micro)
            .foregroundStyle(isAccent ? NinaColor.accentInk : NinaColor.neutralInk)
            .padding(.horizontal, NinaSpace.s)
            .padding(.vertical, NinaSpace.xxs)
            .ninaTinted(isAccent ? NinaColor.accent : NinaColor.neutral, in: Capsule())
            .fixedSize()
    }

    private func commitName(resetsEmpty: Bool = true) {
        guard item.canRename else { return }
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else {
            if resetsEmpty { name = item.name }
            return
        }
        if typed != item.name { update { $0.rename(item.id, to: typed) } }
    }

    // MARK: Amount and values

    @ViewBuilder
    private var amount: some View {
        if item.canChangeAmount {
            HStack(spacing: NinaSpace.s) {
                LogReviewAmountControl(item: item, canDecrease: review.canDecrease(item.id)) { change in update(change) }
                if item.units.count > 1 {
                    unitMenu
                }
            }
        } else {
            Text(item.source == .quick ? "Calories only" : Fmt.amount(item.amount.text))
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
        }
    }

    private var unitMenu: some View {
        Menu {
            Picker("Unit", selection: Binding(get: { item.amount.unitLabel },
                                              set: { label in update { $0.setUnit(label, of: item.id) } })) {
                ForEach(item.units) { unit in
                    Text(PortionLabel.display(unit.label, baseUnit: item.amount.baseUnit)).tag(unit.label)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Image(systemName: "chevron.up.chevron.down")
                .font(NinaFont.label)
                .foregroundStyle(NinaColor.accent)
                .frame(minWidth: 32, minHeight: 32)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("Unit of \(item.name)")
        .accessibilityValue(item.amount.unitLabel)
    }

    private var energy: some View {
        Text(Fmt.energy(item.nutrients.energy))
            .font(NinaFont.metricS)
            .contentTransition(.numericText(value: item.nutrients.energy))
            .fixedSize()
    }

    /// "P 11 g · C 42 g · F 8 g" – a tap opens the fields for kcal and macros.
    @ViewBuilder
    private var macros: some View {
        if item.canEditValues {
            Button {
                editsValues.toggle()
            } label: {
                HStack(spacing: NinaSpace.xs) {
                    LogReviewMacros(values: item.nutrients)
                    Image(systemName: editsValues ? "chevron.up" : "pencil")
                        .font(NinaFont.micro)
                        .foregroundStyle(NinaColor.accent)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityHint(editsValues ? "Hides the fields" : "Type kcal, protein, carbs and fat")
        } else {
            LogReviewMacros(values: item.nutrients)
        }
    }

    // MARK: Meal and menu

    private var mealMenu: some View {
        let dayTitle = Fmt.dayTitle(item.day, today: app.today)
        let slot = app.settings.meal(item.meal)
        return MealTargetMenu(meal: Binding(get: { item.meal }, set: { meal in update { $0.setMeal(meal, of: item.id) } }),
                              meals: app.settings.meals, word: item.day > app.today ? "For" : "To", dayText: dayTitle,
                              spoken: "\(item.name) goes to \(slot.name), \(dayTitle)", hint: "Choose the meal for this food")
    }

    @ViewBuilder
    private var menu: some View {
        Menu("Move to") {
            ForEach(app.settings.meals) { slot in
                Button("\(slot.emoji) \(slot.name)") { update { $0.setMeal(slot.id, of: item.id) } }
            }
        }
        if item.isChanged {
            Button("Back to Nina's Suggestion", systemImage: "arrow.uturn.backward") {
                update { $0.reset(item.id) }
            }
        }
        Button("Remove", systemImage: "trash", role: .destructive, action: remove)
    }

    private var removeButton: some View {
        Button(action: remove) {
            Image(systemName: "xmark")
                .font(NinaFont.label)
                .foregroundStyle(Color.secondary)
                .frame(minWidth: Self.hit, minHeight: Self.hit)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Remove \(item.name)")
        .accessibilityHint("Takes it out of the suggestion, with Undo")
    }

    /// The smallest tap target (28 on the Mac).
    private static var hit: CGFloat {
        #if os(macOS)
        return 28
        #else
        return NinaSpace.hitTarget
        #endif
    }
}

/// − 1 piece +: steps that fit the unit (`MealAdjust.stepped`); a tap on the number types one.
private struct LogReviewAmountControl: View {
    let item: LogReview.Item
    let canDecrease: Bool
    let update: ((inout LogReview) -> Void) -> Void

    @State private var text = ""

    var body: some View {
        AmountControl(text: typedText, unit: unitText, label: item.name, step: 1, canDecrease: canDecrease) { delta in
            update { $0.step(item.id, up: delta > 0) }
        }
        .onAppear { text = Fmt.amountField(item.amount.quantity) }
        .onChange(of: item.amount.quantity) { _, newValue in
            if NumberText.parse(text) != newValue { text = Fmt.amountField(newValue) }
        }
    }

    private var typedText: Binding<String> {
        Binding(get: { text }, set: { newValue in
            text = newValue
            guard newValue != Fmt.amountField(item.amount.quantity), let value = NumberText.parse(newValue),
                  value != item.amount.quantity else { return }
            update { $0.setQuantity(value, of: item.id) }
        })
    }

    /// "g", "ml", "piece", "servings".
    private var unitText: String {
        let amount = item.amount
        if amount.unitLabel.isEmpty { return amount.baseUnit.symbol }
        if amount.baseUnit == .serving, amount.unitLabel == BaseUnit.serving.symbol {
            return amount.quantity <= 1 ? "serving" : "servings"
        }
        return PortionLabel.display(amount.unitLabel, baseUnit: amount.baseUnit)
    }
}

/// kcal, protein, carbs and fat for this amount, each typed. A value counts as it is typed (no
/// Return needed, so Add right after typing takes it); a field only tapped and left – or typed
/// back to what it showed – changes nothing, so the food stays ✦ Estimate
/// (`LogReview.typedValue`).
private struct LogReviewValueFields: View {
    let item: LogReview.Item
    let set: (Nutrient, Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            LogReviewValueField(label: "Energy", nutrient: .energy, unit: "kcal", value: item.nutrients.energy, set: set)
            LogReviewValueField(label: "Protein", nutrient: .protein, unit: "g", value: item.nutrients.protein, set: set)
            LogReviewValueField(label: "Carbs", nutrient: .carbs, unit: "g", value: item.nutrients.carbs, set: set)
            LogReviewValueField(label: "Fat", nutrient: .fat, unit: "g", value: item.nutrients.fat, set: set)
            Text(item.source == .new
                 ? "For this amount. Nina's food keeps them – it isn't an estimate any more."
                 : "For this amount, in this entry only – the food stays as it is.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, NinaSpace.xs)
    }
}

/// "Protein  [16.5] g": the label, the typed value (the decimal pad on iPhone and iPad), the unit.
private struct LogReviewValueField: View {
    let label: String
    let nutrient: Nutrient
    let unit: String
    /// The item's value for its amount now.
    let value: Double
    let set: (Nutrient, Double) -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    private var shownText: String {
        NumberEntryText.text(value, decimals: LogReview.fieldDecimals(nutrient))
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            Text(label)
                .font(NinaFont.rowDetail)
            Spacer(minLength: NinaSpace.s)
            TextField(label, text: Binding(get: { text }, set: typed), prompt: Text("0"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(NinaFont.metricS)
                .multilineTextAlignment(.trailing)
                .frame(minWidth: 72)
                .fixedSize()
                .focused($focused)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityLabel("\(label) in \(unit)")
            Text(unit)
                .font(NinaFont.unit)
                .foregroundStyle(.secondary)
                .frame(minWidth: NinaSpace.xxl, alignment: .leading)
                .accessibilityHidden(true)
        }
        .onAppear { text = shownText }
        // The amount changed (or another item of Nina's food was typed): show the new value –
        // never while the person is typing in this field.
        .onChange(of: value) { _, _ in
            if !focused { text = shownText }
        }
        .onChange(of: focused) { _, isFocused in
            if !isFocused { text = shownText }
        }
    }

    private func typed(_ newValue: String) {
        text = newValue
        guard let changed = LogReview.typedValue(NumberEntryText.parse(newValue), current: value, nutrient: nutrient) else { return }
        set(nutrient, changed)
    }
}

/// "P 11 g · C 42 g · F 8 g" in the macros' inks.
struct LogReviewMacros: View {
    let values: NutrientValues

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            part("P", .protein, NinaColor.proteinInk)
            part("C", .carbs, NinaColor.carbsInk)
            part("F", .fat, NinaColor.fatInk)
        }
        .font(NinaFont.rowDetail.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }

    private var spoken: String {
        let protein = Fmt.nutrient(values.protein, .protein)
        let carbs = Fmt.nutrient(values.carbs, .carbs)
        let fat = Fmt.nutrient(values.fat, .fat)
        return "Protein \(protein), carbs \(carbs), fat \(fat)"
    }

    private func part(_ letter: String, _ nutrient: Nutrient, _ ink: Color) -> some View {
        HStack(spacing: NinaSpace.xxs) {
            Text(letter)
                .foregroundStyle(ink)
                .fontWeight(.semibold)
            Text(Fmt.nutrient(values.value(nutrient), nutrient))
                // A plain grey: the hierarchical `.secondary` took the borderless button's tint
                // (a pale mint, 2.3 : 1 – the numbers looked switched off).
                .foregroundStyle(Color.secondary)
        }
        .fixedSize()
    }
}

/// A meal photo's small picture in the review's header (memory only).
struct LogReviewThumbnail: View {
    let data: Data

    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 64

    init(data: Data) {
        self.data = data
    }

    var body: some View {
        if let image {
            image
                .resizable()
                .scaledToFill()
                .frame(width: min(side, 96), height: min(side, 96))
                .clipShape(.rect(cornerRadius: NinaRadius.tile, style: .continuous))
                .accessibilityLabel("Your photo")
        }
    }

    private var image: Image? {
        #if os(iOS)
        return UIImage(data: data).map { Image(uiImage: $0) }
        #elseif os(macOS)
        return NSImage(data: data).map { Image(nsImage: $0) }
        #else
        return nil
        #endif
    }
}
