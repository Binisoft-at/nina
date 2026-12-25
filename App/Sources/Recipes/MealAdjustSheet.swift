import SwiftUI
import BinisoftKit
import NinaCore

/// "Adjust & Log…" of a saved meal and "Edit Meal…" of a logged one: the foods with their usual
/// amounts filled in, − and + in steps that fit the unit (or type the number), a tick to leave a
/// food out, "Add Food…", live totals and one primary button. Logging can also remember the new
/// amounts in the saved meal; the toast's Undo takes back both.
///
/// Round 6: the meal's name in full on top, each food's name on its own line with the amount
/// control (`AmountControl`) under or beside its numbers, the total with macro meters, and the
/// primary button in the action bar the content scrolls under (iPhone) or a footer – Cancel ·
/// the meal · Log – on the Mac.
///
/// Round 7 (iPhone and iPad): where it goes is the first row under the name – "To 🥐 Breakfast ·
/// Today ⌄", the log sheet's own menu (`MealTargetMenu`) – instead of a menu in the toolbar, and
/// each food has its badge.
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
                .navigationTitle(session.isLogging ? "Adjust & Log" : session.title)
                .inlineNavigationTitle()
                #if os(macOS)
                .safeAreaInset(edge: .bottom, spacing: 0) { macFooter }
                #else
                .toolbar { toolbar }
                .sheetActionBar(primary: primaryAction)
                #endif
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
            if session.isLogging {
                headerSection
            }
            partsSection
            Section {
                NutritionPreview(values: totals, targets: app.settings.targets(for: session.day))
                    .padding(.vertical, NinaSpace.xs)
            } header: {
                Text(session.isLogging ? "Total" : "Meal total")
            }
            .ninaRowSurface()
            if session.isLogging {
                rememberSection
            }
        }
        .formStyle(.grouped)
        .ninaListSurface()
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }

    // MARK: Sections

    /// The saved meal's name in full (the inline title would cut it at large text) and what is in
    /// it; iPhone and iPad: where it goes under it (the Mac has the meal in its footer).
    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                SheetHero(session.title, subtitle: headerSubtitle, alignment: .leading)
                #if os(iOS)
                targetMenu
                #endif
            }
        }
        // On the screen, not a card; the rows' own insets keep it in line with the foods.
        .listRowBackground(Color.clear)
    }

    /// "3 foods · today", "4 foods · yesterday"; iPhone and iPad "3 foods" (the day is in the
    /// meal menu under it).
    private var headerSubtitle: String {
        let count = parts.filter(\.isIncluded).count
        let foods = count == 1 ? "1 food" : "\(count) foods"
        #if os(iOS)
        return foods
        #else
        return "\(foods) · \(Fmt.dayTitle(session.day, today: app.today))"
        #endif
    }

    /// "To 🥐 Breakfast · Today ⌄" (a day ahead: "For …", it is planned there).
    private var targetMenu: some View {
        let ahead = session.day > app.today
        let name = app.settings.meal(meal).name
        let dayTitle = Fmt.dayTitle(session.day, today: app.today)
        return MealTargetMenu(meal: $meal, meals: app.settings.meals, word: ahead ? "For" : "To", dayText: dayTitle,
                              spoken: "\(ahead ? "Plan for" : "Log to") \(name), \(dayTitle)",
                              hint: "Choose the meal to log to")
    }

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
        .ninaRowSurface()
    }

    /// "Foods", or "Foods · Yesterday" for another day than today (not while logging on iPhone and
    /// iPad: the meal menu above says the day).
    private var partsHeader: String {
        let day = session.day
        #if os(iOS)
        let saysDay = !session.isLogging
        #else
        let saysDay = true
        #endif
        guard day != app.today, saysDay else { return "Foods" }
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
        .ninaRowSurface()
    }

    private var rememberFooter: String {
        let name = "\u{201C}\(session.title)\u{201D}"
        guard changes.changesMeal else { return "Change an amount or add a food to save it in \(name)." }
        return remember
            ? "\(name) keeps the new amounts and added foods – one tap logs them from now on."
            : "Only this log changes; \(name) stays as it is."
    }

    // MARK: Toolbar, action bar and the Mac footer

    #if !os(macOS)
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", action: cancel)
        }
    }
    #endif

    #if os(macOS)
    /// Cancel (Esc) · the meal · Log (Return): the Mac's own sheet footer, no button floating over
    /// the content.
    private var macFooter: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: NinaSpace.m) {
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Spacer(minLength: 0)
                if session.isLogging {
                    mealMenu
                        .fixedSize()
                }
                Button(action: finish) {
                    NinaButtonLabel(primaryTitle, symbol: primarySymbol)
                }
                .buttonStyle(.borderedProminent)
                .tint(NinaColor.actionFill)
                .keyboardShortcut(.defaultAction)
                .disabled(isFinishDisabled)
            }
            .padding(.horizontal, NinaSpace.xl)
            .padding(.vertical, NinaSpace.m)
        }
        .background(.bar)
    }
    #endif

    #if os(macOS)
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
    #endif

    private var primaryAction: SheetAction {
        SheetAction(primaryTitle, symbol: primarySymbol, isDisabled: isFinishDisabled, isDefault: true, action: finish)
    }

    private var primarySymbol: String { session.isLogging ? "plus" : "checkmark" }

    private var isFinishDisabled: Bool { session.isLogging && !parts.contains(where: \.isIncluded) }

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

    private func cancel() {
        if changes.isEmpty { dismiss() } else { confirmDiscard = true }
    }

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

/// One food: a tick and its name on their own line; under it the food's numbers and the amount
/// (− amount +) side by side – starting under the name where there is room, under the tick on a
/// narrow phone, and one under the other at large text. Nothing is cut.
private struct MealAdjustRow: View {
    @Binding var part: MealAdjust.Part
    let isLogging: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    /// The badge's column grows with the text (at most 1.6 ×, as far as a food badge grows).
    @ScaledMetric(relativeTo: .body) private var badgeColumn: CGFloat = 32

    private var badgeSide: CGFloat { min(badgeColumn, 32 * 1.6) }

    /// The tick's and the badge's columns: the second line starts under the name.
    private var indent: CGFloat { NinaSpace.hitTarget + NinaSpace.s + badgeSide + NinaSpace.s }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            HStack(alignment: .center, spacing: NinaSpace.s) {
                tick
                // The badge draws itself at 32 pt (or grows on its own); its column is fixed, so
                // the second line keeps starting under the name.
                CategoryBadge(category: part.category, emoji: FoodEmoji.emoji(for: [part.name], category: part.category), size: 32)
                    .frame(width: badgeSide, height: badgeSide)
                    .opacity(part.isIncluded ? 1 : 0.45)
                    .accessibilityHidden(true)
                Text(part.name)
                    .font(NinaFont.row)
                    .foregroundStyle(part.isIncluded ? Color.primary : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if typeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    sideBySide
                        .padding(.leading, indent)
                    sideBySide
                    stacked
                }
            }
        }
        .padding(.bottom, NinaSpace.xs)
        // The row's line starts at the row's edge at every text size. It followed the row's
        // leftmost text: the numbers line at the row's edge at the usual sizes, but at the large
        // sizes (numbers indented under the name) the badge's emoji, a few points into the badge.
        .alignmentGuide(.listRowSeparatorLeading) { (_: ViewDimensions) -> CGFloat in 0 }
    }

    private var sideBySide: some View {
        HStack(alignment: .center, spacing: NinaSpace.s) {
            detailText
            Spacer(minLength: NinaSpace.s)
            amount
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs + 2) {
            detailText
            amount
        }
        .padding(.leading, indent)
    }

    @ViewBuilder
    private var amount: some View {
        if part.isIncluded, part.isScalable {
            MealAdjustAmountControl(part: $part)
        } else {
            Text(Fmt.amount(part.amount))
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// ✓ in a filled circle (white on actionFill) or an empty circle; 44 pt to tap.
    private var tick: some View {
        Button {
            part.isIncluded.toggle()
        } label: {
            Image(systemName: part.isIncluded ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .symbolRenderingMode(part.isIncluded ? SymbolRenderingMode.palette : SymbolRenderingMode.monochrome)
                .foregroundStyle(part.isIncluded ? Color.white : Color.secondary, NinaColor.actionFill)
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(.rect)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(NinaHaptic.selection, trigger: part.isIncluded)
        .accessibilityLabel(part.name)
        .accessibilityValue(tickValue)
        .accessibilityHint(tickHint)
    }

    private var tickValue: String { part.isIncluded ? "Included" : "Left out" }
    private var tickHint: String { part.isIncluded ? "Leaves it out" : "Puts it back" }

    private var detailText: some View {
        Text(detail)
            .font(NinaFont.rowDetail.monospacedDigit())
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText(value: part.nutrients.energy))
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

    var body: some View {
        AmountControl(text: typedText, unit: unitText, label: part.name, step: 1, canDecrease: part.canDecrease) { delta in
            part.step(up: delta > 0)
            text = Fmt.amountField(part.amount.quantity)
        }
        .onAppear { text = Fmt.amountField(part.amount.quantity) }
        .onChange(of: part.amount.quantity) { _, newValue in
            if NumberText.parse(text) != newValue { text = Fmt.amountField(newValue) }
        }
    }

    /// The field's text; what the person types sets the amount (`typed`).
    private var typedText: Binding<String> {
        Binding(get: { text }, set: { newValue in
            text = newValue
            typed(newValue)
        })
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
