import SwiftUI
import NinaCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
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
            TextField("Name", text: $name)
                .font(NinaFont.row)
                .textFieldStyle(.plain)
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit(commitName)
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

    private func commitName() {
        guard item.canRename else { return }
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else {
            name = item.name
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
        Menu("Move To") {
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

/// kcal, protein, carbs and fat for this amount, each typed (tap the value).
private struct LogReviewValueFields: View {
    let item: LogReview.Item
    let set: (Nutrient, Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            field("Energy", .energy, unit: "kcal", step: 10, range: 0...9_999, decimals: 0)
            field("Protein", .protein, unit: "g", step: 1, range: 0...999, decimals: 1)
            field("Carbs", .carbs, unit: "g", step: 1, range: 0...999, decimals: 1)
            field("Fat", .fat, unit: "g", step: 1, range: 0...999, decimals: 1)
            Text(item.source == .new
                 ? "For this amount. Nina's food keeps them – it isn't an estimate any more."
                 : "For this amount, in this entry only – the food stays as it is.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, NinaSpace.xs)
    }

    private func field(_ label: String, _ nutrient: Nutrient, unit: String, step: Double, range: ClosedRange<Double>,
                       decimals: Int) -> some View {
        let shown = (item.nutrients.value(nutrient) * 10).rounded() / 10
        return InlineNumberField(label: label, value: Binding(get: { shown }, set: { set(nutrient, $0) }), unit: unit,
                                 step: step, range: range, decimals: decimals)
            .font(NinaFont.rowDetail)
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
                .foregroundStyle(.secondary)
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
        #if canImport(UIKit)
        return UIImage(data: data).map { Image(uiImage: $0) }
        #elseif canImport(AppKit)
        return NSImage(data: data).map { Image(nsImage: $0) }
        #else
        return nil
        #endif
    }
}
