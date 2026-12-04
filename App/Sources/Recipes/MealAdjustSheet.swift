import SwiftUI
import BinisoftKit
import NinaCore

/// "Adjust & Log…" of a saved meal and "Edit Meal…" of a logged one: the foods with their usual
/// amounts filled in, − and + in steps that fit the unit (or type the number), a tick to leave a
/// food out, "Add Food…", live totals and one primary button. Logging can also remember the new
/// amounts in the saved meal; the toast's Undo takes back both.
struct MealAdjustSheet: View {
    let session: MealAdjustSession

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var parts: [MealAdjust.Part]
    @State private var meal: String
    @State private var remember = false
    @State private var showPicker = false
    @State private var confirmDiscard = false

    init(session: MealAdjustSession) {
        self.session = session
        _parts = State(initialValue: session.parts)
        _meal = State(initialValue: session.meal)
    }

    private var totals: NutrientValues { MealAdjust.totals(parts) }
    private var changes: MealAdjust.Changes { MealAdjust.changes(parts) }

    var body: some View {
        NavigationStack {
            form
                .navigationTitle(session.title)
                .inlineNavigationTitle()
                .toolbar { toolbar }
                .safeAreaInset(edge: .bottom) { primaryButton }
                .sheet(isPresented: $showPicker) { picker }
                .interactiveDismissDisabled(!changes.isEmpty)
                .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                    Button("Discard Changes", role: .destructive) { dismiss() }
                    Button("Keep Editing", role: .cancel) {}
                }
        }
        .sheetFrame(minWidth: 520, minHeight: 560)
    }

    private var form: some View {
        Form {
            partsSection
            Section {
                NutritionPreview(values: totals, targets: app.settings.targets(for: session.day))
            } header: {
                Text(session.isLogging ? "Total" : "Meal total")
            }
            if session.isLogging {
                rememberSection
            }
        }
        .formStyle(.grouped)
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }

    // MARK: Sections

    private var partsSection: some View {
        Section {
            ForEach($parts) { $part in
                MealAdjustRow(part: $part, isLogging: session.isLogging)
            }
            Button("Add Food…", systemImage: "plus.circle.fill") { showPicker = true }
        } header: {
            Text(partsHeader)
                .info(MealAdjustInfo.amounts.title, MealAdjustInfo.amounts.text)
        } footer: {
            Text(session.isLogging ? "Untick a food to leave it out today." : "Untick a food to remove it from your diary.")
        }
    }

    /// "Foods", or "Foods · Yesterday" for another day than today.
    private var partsHeader: String {
        let day = session.day
        guard day != app.today else { return "Foods" }
        return "Foods · \(Fmt.dayTitle(day, today: app.today))"
    }

    private var rememberSection: some View {
        Section {
            Toggle(isOn: $remember) {
                Text("Remember these amounts")
                    .info(MealAdjustInfo.remember.title, MealAdjustInfo.remember.text)
            }
            .disabled(!changes.changesMeal)
        } footer: {
            Text(rememberFooter)
        }
    }

    private var rememberFooter: String {
        let name = "\u{201C}\(session.title)\u{201D}"
        guard changes.changesMeal else { return "Change an amount or add a food to save it in \(name)." }
        return remember
            ? "\(name) keeps the new amounts and added foods – one tap logs them from now on."
            : "Only this log changes; \(name) stays as it is."
    }

    // MARK: Toolbar and button

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                if changes.isEmpty { dismiss() } else { confirmDiscard = true }
            }
        }
        if session.isLogging {
            ToolbarItem(placement: .primaryAction) {
                mealMenu
            }
        }
    }

    /// The meal it is logged to (the usual one first).
    private var mealMenu: some View {
        Menu {
            Picker("Meal", selection: $meal) {
                ForEach(app.settings.meals) { slot in
                    Text("\(slot.emoji) \(slot.name)").tag(slot.id)
                }
            }
        } label: {
            Text("\(app.settings.meal(meal).emoji) \(app.settings.meal(meal).name)")
        }
        .accessibilityLabel("Log to \(app.settings.meal(meal).name)")
    }

    private var primaryButton: some View {
        Button(action: finish) {
            Label(primaryTitle, systemImage: session.isLogging ? "plus" : "checkmark")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .primaryActionStyle()
        .controlSize(.large)
        .padding(.horizontal)
        .padding(.bottom, 8)
        .keyboardShortcut(.defaultAction)
        .disabled(session.isLogging && !parts.contains(where: \.isIncluded))
    }

    /// "Log · 512 kcal"; editing: "Save · 512 kcal", or "Done" while nothing changed.
    private var primaryTitle: String {
        let energy = Fmt.energy(totals.energy)
        if session.isLogging { return "Log · \(energy)" }
        return changes.isEmpty ? "Done" : "Save · \(energy)"
    }

    private var picker: some View {
        FoodSearchView(mode: .pick { line in add(line) })
            .environment(app)
    }

    // MARK: Actions

    private func add(_ line: RecipeLine) {
        parts.append(MealAdjust.Part(added: line))
    }

    private func finish() {
        switch session.target {
        case .log(let recipeID, let day, _):
            app.logAdjustedMeal(parts, recipeID: recipeID, name: session.title, day: day, meal: meal,
                                remember: remember && changes.changesMeal)
        case .edit(let group):
            app.applyMealEdit(parts, group: group)
        }
        dismiss()
    }
}

/// One food: a tick, its name and energy, and the amount with − and +.
private struct MealAdjustRow: View {
    @Binding var part: MealAdjust.Part
    let isLogging: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            // Large text: the amount on its own line under the name.
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    tick
                    label
                }
                amount
            }
        } else {
            HStack(spacing: 10) {
                tick
                label
                Spacer(minLength: 6)
                amount
            }
        }
    }

    @ViewBuilder
    private var amount: some View {
        if part.isIncluded, part.isScalable {
            MealAdjustAmountControl(part: $part)
        } else {
            Text(Fmt.amount(part.amount))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var tick: some View {
        Button {
            part.isIncluded.toggle()
        } label: {
            Image(systemName: part.isIncluded ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(part.isIncluded ? Brand.accent : Color.secondary)
                .frame(minWidth: 28, minHeight: 36)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(part.name)
        .accessibilityValue(tickValue)
        .accessibilityHint(tickHint)
    }

    private var tickValue: String { part.isIncluded ? "Included" : "Left out" }
    private var tickHint: String { part.isIncluded ? "Leaves it out" : "Puts it back" }

    private var label: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(part.name)
                .lineLimit(2)
                .foregroundStyle(part.isIncluded ? Color.primary : Color.secondary)
            Text(detail)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    /// "233 kcal · P 8 g", "Added · 49 kcal", "Left out today".
    private var detail: String {
        guard part.isIncluded else { return isLogging ? "Left out today" : "Removed" }
        let values = part.nutrients
        let energy = "\(Fmt.energy(values.energy)) · P \(Fmt.nutrient(values.protein, .protein))"
        return part.origin == .added ? "Added · \(energy)" : energy
    }
}

/// − 60 g +: steps that fit the unit (`MealAdjust.stepped`); a tap on the number types one.
private struct MealAdjustAmountControl: View {
    @Binding var part: MealAdjust.Part

    @State private var text = ""
    /// Bumped by − and +: their taps tick, typed digits don't.
    @State private var ticks = 0
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            stepButton(up: false)
            field
            Text(unitText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
            stepButton(up: true)
        }
        .onAppear { text = Fmt.amountField(part.amount.quantity) }
        .onChange(of: part.amount.quantity) { _, newValue in
            if NumberText.parse(text) != newValue { text = Fmt.amountField(newValue) }
        }
        .onChange(of: focused) { _, isFocused in
            // Left empty, 0 or not a number: the field shows the amount that is logged again.
            if !isFocused, NumberText.parse(text) != part.amount.quantity { text = Fmt.amountField(part.amount.quantity) }
        }
        .sensoryFeedback(.selection, trigger: ticks)
    }

    private var field: some View {
        TextField("Amount", text: $text)
            .labelsHidden()
            .focused($focused)
            .multilineTextAlignment(.trailing)
            .font(.body.monospacedDigit())
            .frame(width: 56)
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .onChange(of: text) { _, newValue in typed(newValue) }
            .accessibilityLabel("Amount of \(part.name)")
    }

    /// "g", "ml", "medium", "slice", "servings".
    private var unitText: String {
        let amount = part.amount
        if amount.unitLabel.isEmpty { return amount.baseUnit.symbol }
        if amount.baseUnit == .serving, amount.unitLabel == BaseUnit.serving.symbol {
            return amount.quantity <= 1 ? "serving" : "servings"
        }
        return PortionLabel.display(amount.unitLabel, baseUnit: amount.baseUnit)
    }

    private func stepButton(up: Bool) -> some View {
        let enabled = up || part.canDecrease
        let label: String = up ? "More \(part.name)" : "Less \(part.name)"
        return Button {
            part.step(up: up)
            text = Fmt.amountField(part.amount.quantity)
            ticks += 1
        } label: {
            Image(systemName: up ? "plus.circle.fill" : "minus.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(enabled ? Brand.accent : Color.secondary)
                .frame(minWidth: 32, minHeight: 36)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// A typed amount. The text the field shows for the current amount never writes back, so an
    /// amount like 0.333 stays as it is until the person types something else.
    private func typed(_ newValue: String) {
        guard newValue != Fmt.amountField(part.amount.quantity) else { return }
        guard let value = NumberText.parse(newValue), value != part.amount.quantity else { return }
        part.setQuantity(value)
    }
}

/// The ⓘ texts of the sheet.
enum MealAdjustInfo {
    static let amounts: (title: String, text: String) = (
        "Changing amounts",
        "Tap − or + to change an amount in steps that fit it, or tap the number to type one. Untick a food to leave it out; "
            + "Add Food adds one. The totals follow as you go."
    )

    static let remember: (title: String, text: String) = (
        "Remember these amounts",
        "Saves these amounts and added foods in the saved meal, so one tap logs them from now on. A food you leave out "
            + "stays in the meal. Undo in the message afterwards takes back both."
    )
}
