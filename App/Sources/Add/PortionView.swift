import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// How much of a food (round 6): the food on top, the amount as the page's task (big digits, − and
/// +, unit and quick chips), what it does to your day ("leaves 540 kcal", the macros after it), the
/// nutrition facts, the meal and "plan for later" in one line, and "Add · 248 kcal" in the action
/// bar (a footer with Return on the Mac).
///
/// Round 7: where it goes sits right under the amount (the two things decided here), with
/// "Plan for Later" as its own switch; the amount needs no header under the "Amount" title.
struct PortionView: View {
    let record: FoodRecord
    let mode: FoodPickMode
    let day: DayKey
    @Binding var meal: String
    var onAdded: (Int) -> Void

    @Environment(AppModel.self) private var app
    @State private var amount: AmountText
    @State private var planLater = false
    /// "Plan for Later" took its starting value (on for a day still ahead) – once, so switching it
    /// back to eaten sticks.
    @State private var didSetPlanDefault = false
    @State private var time = Date()
    /// Set once the person picks a time: then a meal change no longer moves it to the meal's time.
    @State private var timeEdited = false
    @State private var showsLabel = false
    /// The day as it stands before this food (eaten so far, targets, the activity bonus) – read
    /// once and again when the diary changes, not on every keystroke.
    @State private var dayProgress: DayProgress?

    init(record: FoodRecord, mode: FoodPickMode, day: DayKey, meal: Binding<String>, onAdded: @escaping (Int) -> Void) {
        self.record = record
        self.mode = mode
        self.day = day
        _meal = meal
        self.onAdded = onAdded
        _amount = State(initialValue: record.initialAmount(language: .english))
    }

    private var values: NutrientValues { record.nutrients(forAmount: amount.total) }
    private var recipe: Recipe? {
        guard record.ref.kind == .recipe, let id = record.recordID else { return nil }
        return app.store.recipe(id)
    }
    private var isSavedMeal: Bool { recipe?.recipeKind == .meal }
    private var isFavorite: Bool { record.isFavorite || app.library.record(record.ref)?.isFavorite == true }
    /// What this adds: the amount, or a saved meal as a whole.
    private var added: NutrientValues { isSavedMeal ? record.nutrients : values }

    var body: some View {
        Form {
            heroSection
            if let recipe, isSavedMeal {
                savedMealSection(recipe)
            } else {
                Section {
                    AmountEntry(record: record, language: app.language, amount: $amount)
                        .padding(.vertical, NinaSpace.xs)
                } footer: {
                    // The page's title says "Amount"; the ⓘ stays with the amount.
                    Text("Everything below follows the amount.")
                        .info(LogInfo.amount.title, LogInfo.amount.text)
                }
                .ninaRowSurface()
            }
            if mode.isLogging {
                mealSection
            }
            impactSection
            Section {
                DisclosureGroup("Nutrition facts", isExpanded: $showsLabel) {
                    NutritionLabel(record: record, amount: isSavedMeal ? nil : amount)
                }
            }
            .ninaRowSurface()
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle(isSavedMeal ? "Saved Meal" : "Amount")
        .inlineNavigationTitle()
        #if !os(macOS)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                favoriteButton
            }
        }
        #endif
        .sheetActionBar(primary: SheetAction(addTitle, symbol: "plus", isDefault: true, action: add))
        .onAppear {
            if !didSetPlanDefault {
                didSetPlanDefault = true
                // Food on a day still ahead is planned (`AppModel.defaultStatus`); the toggle can
                // switch it back to eaten.
                if mode.isLogging, app.defaultStatus(on: day) == .planned { planLater = true }
            }
            amount = record.initialAmount(language: app.language)
            if !timeEdited { moveTimeToMeal() }
            loadDayProgress()
        }
        .onChange(of: meal) { _, _ in
            if !timeEdited { moveTimeToMeal() }
        }
        .onChange(of: app.dataVersion) { _, _ in loadDayProgress() }
    }

    // MARK: Food

    /// Badge, name, the other language's name and brand, highlights – in the content, not a card.
    /// The Mac has the star here (iPhone: in the toolbar).
    private var heroSection: some View {
        Section {
            VStack(spacing: NinaSpace.s) {
                SheetHero(record.displayName(app.language), subtitle: heroSubtitle) {
                    FoodBadge(record: record, size: 54, symbol: recipe?.symbol)
                }
                if !record.highlights.isEmpty {
                    HighlightBadges(highlights: record.highlights)
                }
                #if os(macOS)
                Button {
                    app.toggleFavorite(record)
                } label: {
                    Label(isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: isFavorite ? "star.slash" : "star")
                }
                .ninaLink()
                #endif
            }
            .frame(maxWidth: .infinity)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }

    private var heroSubtitle: String? {
        var parts: [String] = []
        if let other = record.secondaryName(app.language) { parts.append(other) }
        if !record.brand.isEmpty { parts.append(record.brand) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The star: VoiceOver hears whether the food is a favorite ("Favorite, selected").
    private var favoriteButton: some View {
        let isOn = isFavorite
        return Button {
            app.toggleFavorite(record)
        } label: {
            Image(systemName: isOn ? "star.fill" : "star")
                .foregroundStyle(NinaColor.favorite)
        }
        .accessibilityLabel("Favorite")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(isOn ? "Removes it from your favorites" : "Adds it to your favorites")
    }

    /// A saved meal's foods at their usual amounts; "Adjust & Log…" changes them before logging.
    private func savedMealSection(_ recipe: Recipe) -> some View {
        Section {
            ForEach(recipe.sortedItems) { item in
                NinaFoodRow(item.name, detail: Fmt.amount(item.amount), value: Fmt.energy(item.values.energy, showUnit: false)) {
                    CategoryBadge(category: item.foodCategory, emoji: FoodEmoji.emoji(for: [item.name], category: item.foodCategory), size: 32)
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
            if mode.isLogging {
                Button("Adjust & Log…", systemImage: "slider.horizontal.3") {
                    app.adjustAndLog(recipe, day: day, meal: meal.isEmpty ? nil : meal)
                }
            }
        } header: {
            Text("In this meal")
        }
        .ninaRowSurface()
    }

    // MARK: What it does to your day

    @ViewBuilder
    private var impactSection: some View {
        if mode.isLogging, let progress = dayProgress {
            Section {
                PortionImpact(added: added, progress: progress)
            } header: {
                Text("What it does to your day")
            }
            .ninaRowSurface()
        } else {
            Section {
                NutritionPreview(values: added, targets: app.settings.targets(for: day))
            }
            .ninaRowSurface()
        }
    }

    /// Eaten so far on the entry's day (Today's own sum: eaten entries, the day's targets and, on
    /// today, the Apple Health activity bonus – read live, never stored).
    private func loadDayProgress() {
        guard mode.isLogging else { return }
        let settings = app.settings
        let totals = DayTotals(day: day, entries: app.store.entries(on: day).map(\.facts))
        let bonus: Double = day == app.today ? app.health.activeEnergyToday * settings.activityBonusShare : 0
        dayProgress = DayProgress(totals: totals, targets: settings.targets(for: day), activityBonus: bonus)
    }

    // MARK: Meal and time

    /// "To 🍝 Dinner · now ⌄": a menu with the meals; "Plan for Later" as its own switch (today and
    /// days ahead – on a day ahead it starts on); a planned food gets its time under it.
    private var mealSection: some View {
        Section {
            Menu {
                Picker("Meal", selection: $meal) {
                    ForEach(app.settings.meals) { slot in
                        Text("\(slot.emoji) \(slot.name)").tag(slot.id)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: NinaSpace.s) {
                    Text(mealLine)
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: NinaSpace.s)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel(mealLine)
            .accessibilityHint("Choose the meal")
            if showsPlanToggle {
                Toggle(isOn: $planLater) {
                    Label("Plan for Later", systemImage: "clock")
                }
                .tint(NinaColor.accent)
            }
            if planLater {
                DatePicker("At", selection: timeBinding, displayedComponents: .hourAndMinute)
            }
        } footer: {
            Text(planLater ? plannedFooter : "Logged to \(Fmt.dayTitle(day, today: app.today).lowercased()).")
        }
        .ninaRowSurface()
    }

    /// "To 🍝 Dinner · now", "To 🍝 Dinner · Yesterday"; planned: "For 🍝 Dinner · Tomorrow".
    private var mealLine: String {
        let slot = app.settings.meal(meal)
        let dayTitle = Fmt.dayTitle(day, today: app.today)
        if planLater { return "For \(slot.emoji) \(slot.name) · \(dayTitle)" }
        let target = "To \(slot.emoji) \(slot.name)"
        return day == app.today ? "\(target) · now" : "\(target) · \(dayTitle)"
    }

    /// "Plan for Later" on today and days ahead (a past day is logged as eaten); also whenever it
    /// is on, so it can always be switched off.
    private var showsPlanToggle: Bool {
        day >= app.today || planLater
    }

    private var timeBinding: Binding<Date> {
        Binding(get: { time }, set: { newValue in
            time = newValue
            timeEdited = true
        })
    }

    private var plannedFooter: String {
        #if os(macOS)
        "Planned foods show dimmed and count once you click ✓."
        #else
        "Planned foods show dimmed and count once you tap ✓."
        #endif
    }

    /// The meal's usual time on the entry's day.
    private func moveTimeToMeal() {
        guard let slot = app.settings.meals.first(where: { $0.id == meal }) else { return }
        time = day.date(minutes: minutesInDay(slot.minutes))
    }

    /// A clock time before the day starts ("day starts at 3:00", a snack at 0:30) belongs to the
    /// end of the day: the calendar day after.
    private func minutesInDay(_ minutes: Int) -> Int {
        minutes < app.settings.dayStartHour * 60 ? minutes + 1440 : minutes
    }

    // MARK: Add

    private var addTitle: String {
        let energy = Fmt.energy(added.energy)
        switch mode {
        case .log: return planLater ? "Plan · \(energy)" : "Add · \(energy)"
        case .pick: return "Add to Meal · \(energy)"
        }
    }

    private func add() {
        switch mode {
        case .log:
            if planLater {
                // A saved meal goes the same way (`log` logs its foods), so its planned time sticks too.
                app.log(record, amount: amount, day: day, meal: meal, time: combined(time), status: .planned)
            } else {
                // The same food still planned there is eaten with this amount, not logged twice.
                app.logOntoPlan(record, amount: amount, said: .amount, day: day, meal: meal, status: .eaten)
            }
            onAdded(1)
        case .pick(let onPick):
            onPick(RecipeLine(record: record, amount: isSavedMeal ? AmountText(quantity: 1, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving) : amount,
                              language: app.language))
            onAdded(1)
        }
    }

    /// The chosen clock time on the entry's day (after midnight but before the day start: the
    /// calendar day after).
    private func combined(_ clock: Date) -> Date {
        day.date(minutes: minutesInDay(ClockTime.minutes(of: clock)))
    }
}

/// "What it does to your day" (MacroFactor's impact idea): the food's kcal and its share of the
/// day, the macros after it with the part it adds drawn brighter, and what is left after it.
private struct PortionImpact: View {
    let added: NutrientValues
    let progress: DayProgress

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var budget: Double { progress.energyBudget }
    /// The remaining as shown minus the food's kcal as shown (`DayEffect`), so the numbers on the
    /// sheet add up.
    private var leftAfter: Double { DayEffect(remaining: progress.energyRemaining, adding: added.energy).left }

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
            MacroMeters(meters)
            afterLine
        }
        .padding(.vertical, NinaSpace.xs)
        .animation(NinaMotion.pick(NinaMotion.fill, reduceMotion: reduceMotion), value: added.energy)
    }

    private var energy: some View {
        MetricText(value: Fmt.energy(added.energy, showUnit: false), unit: "kcal", font: NinaFont.metricL, numericValue: added.energy)
    }

    @ViewBuilder
    private var share: some View {
        if budget > 0 {
            Text("\(Fmt.percent(added.energy / budget)) of your day")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
        }
    }

    /// Protein, carbs, fat and fiber after this food; the food's part brighter on each bar.
    private var meters: [MacroMeter] {
        let nutrients: [Nutrient] = [.protein, .carbs, .fat, .fiber]
        return nutrients.map { (nutrient: Nutrient) -> MacroMeter in
            let before = progress.totals.eaten.value(nutrient)
            let part = added.value(nutrient)
            return NutritionPreview.meter(nutrient, value: before + part, target: progress.targets.target(for: nutrient) ?? 0, added: part)
        }
    }

    /// "After this: 892 kcal left" / "After this: 120 kcal over" (warm, never red).
    @ViewBuilder
    private var afterLine: some View {
        if budget > 0 {
            let over = leftAfter < 0
            let amount = Fmt.energy(abs(leftAfter))
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs + 2) {
                Image(systemName: over ? NinaTone.outside.symbol : "arrow.turn.down.right")
                    .foregroundStyle(over ? NinaColor.outsideInk : Color.secondary)
                    .accessibilityHidden(true)
                Text("After this: \(amount) \(over ? "over" : "left")")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(over ? NinaColor.outsideInk : Color.primary)
                    .contentTransition(.numericText(value: leftAfter))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// EU-style nutrition table per 100 g/ml and per portion. When the three columns don't fit (large
/// text), each nutrient becomes one row with both amounts under its name – nothing is cut.
struct NutritionLabel: View {
    let record: FoodRecord
    var amount: AmountText?

    @Environment(\.dynamicTypeSize) private var typeSize

    /// One line of the label.
    private struct Line: Identifiable {
        let title: String
        let per100: String
        let portion: String?
        let indent: Bool
        var id: String { title }
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    table
                    stacked
                }
            }
        }
        .padding(.vertical, NinaSpace.xs)
    }

    private var per100Title: String {
        record.unit == .serving ? "per serving" : "per 100 \(record.unit.symbol)"
    }

    private var portionTitle: String? { amount.map { Fmt.amount($0) } }

    /// Energy, fat, carbohydrate, fiber, protein and salt (the EU order).
    private var mainLines: [Line] {
        let per100 = record.nutrients
        let portion = amount.map { record.nutrients(forAmount: $0.total) }
        var lines: [Line] = [
            line("Energy", .energy, per100, portion, indent: false),
            line("Fat", .fat, per100, portion, indent: false),
            line("of which saturates", .saturatedFat, per100, portion, indent: true),
            line("Carbohydrate", .carbs, per100, portion, indent: false),
            line("of which sugars", .sugar, per100, portion, indent: true),
            line("Fiber", .fiber, per100, portion, indent: false),
            line("Protein", .protein, per100, portion, indent: false),
        ]
        lines.append(Line(title: "Salt", per100: Fmt.salt(fromSodium: per100[.sodium]),
                          portion: portion.map { Fmt.salt(fromSodium: $0[.sodium]) }, indent: false))
        return lines
    }

    /// Minerals, vitamins, cholesterol, caffeine and alcohol the food has values for.
    private var extraLines: [Line] {
        let per100 = record.nutrients
        let portion = amount.map { record.nutrients(forAmount: $0.total) }
        let extras = (Nutrient.minerals + Nutrient.vitamins + [.cholesterol, .caffeine, .alcohol]).filter { $0 != .sodium && per100[$0] != nil }
        return extras.map { line($0.title, $0, per100, portion, indent: false) }
    }

    private func line(_ title: String, _ nutrient: Nutrient, _ per100: NutrientValues, _ portion: NutrientValues?, indent: Bool) -> Line {
        Line(title: title, per100: text(per100[nutrient], nutrient), portion: portion.map { text($0[nutrient], nutrient) }, indent: indent)
    }

    private func text(_ value: Double?, _ nutrient: Nutrient) -> String {
        guard nutrient == .energy else { return Fmt.nutrient(value, nutrient) }
        guard let value else { return "–" }
        return "\(Fmt.number(value.rounded())) kcal"
    }

    // MARK: Three columns

    private var table: some View {
        Grid(alignment: .leading, horizontalSpacing: NinaSpace.m, verticalSpacing: NinaSpace.xs + 2) {
            GridRow {
                // The name column takes the free width, so the values sit at the card's trailing
                // edge on a wide sheet (Mac, iPad) instead of mid-card.
                Text("")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(per100Title)
                    .font(NinaFont.label)
                    .gridColumnAlignment(.trailing)
                if let portionTitle {
                    Text(portionTitle)
                        .font(NinaFont.label)
                        .gridColumnAlignment(.trailing)
                }
            }
            Divider().gridCellUnsizedAxes(.horizontal)
            ForEach(mainLines) { (item: Line) in
                tableRow(item)
            }
            let extras = extraLines
            if !extras.isEmpty {
                Divider().gridCellUnsizedAxes(.horizontal)
                ForEach(extras) { (item: Line) in
                    tableRow(item)
                }
            }
        }
        .font(.subheadline)
        .lineLimit(1)
    }

    private func tableRow(_ item: Line) -> some View {
        GridRow {
            Text(item.title)
                .foregroundStyle(item.indent ? .secondary : .primary)
                .padding(.leading, item.indent ? NinaSpace.m : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(item.per100).monospacedDigit()
            if let portion = item.portion {
                Text(portion).monospacedDigit()
            }
        }
    }

    // MARK: One row per nutrient

    private var stacked: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            ForEach(mainLines) { (item: Line) in
                stackedRow(item)
            }
            let extras = extraLines
            if !extras.isEmpty {
                Divider()
                ForEach(extras) { (item: Line) in
                    stackedRow(item)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stackedRow(_ item: Line) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(item.title)
                .font(.subheadline.weight(item.indent ? .regular : .semibold))
                .foregroundStyle(item.indent ? .secondary : .primary)
            Text("\(item.per100) \(per100Title)")
                .font(.subheadline.monospacedDigit())
            if let portion = item.portion, let portionTitle {
                Text("\(portion) in \(portionTitle)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.leading, item.indent ? NinaSpace.m : 0)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// Just a number (and optionally macros) when there's no time to find the food: the kcal as the
/// one big number, then a name, the macros and the meal; "Add · 350 kcal" in the action bar.
struct QuickCaloriesView: View {
    let day: DayKey
    let meal: String?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var energy = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var chosenMeal = ""

    /// Only a positive energy can be added (a minus would lower the day's total).
    private var kilocalories: Double? {
        guard let value = NumberText.parse(energy), value > 0 else { return nil }
        return value
    }

    var body: some View {
        SheetScaffold(title: "Quick Calories", primary: addAction, minWidth: 420, minHeight: 460) {
            form
        }
    }

    private var form: some View {
        Form {
            Section {
                BigNumberEntry(text: $energy, unit: "kcal", label: "Energy in kilocalories", step: 50, stepText: "50") { delta in
                    energy = NumberEntryText.stepped(energy, by: delta, fallback: 0, range: 0...20_000, decimals: 0)
                }
                .padding(.vertical, NinaSpace.xs)
                TextField("What was it? (optional)", text: $name)
            }
            .ninaRowSurface()
            Section("Macros (optional)") {
                field("Protein", $protein)
                field("Carbs", $carbs)
                field("Fat", $fat)
            }
            .ninaRowSurface()
            Section {
                Picker("Meal", selection: $chosenMeal) {
                    ForEach(app.settings.meals) { slot in Text("\(slot.emoji) \(slot.name)").tag(slot.id) }
                }
            }
            .ninaRowSurface()
        }
        .formStyle(.grouped)
        .ninaListSurface()
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .onAppear {
            chosenMeal = meal ?? app.suggestedMeal().id
        }
    }

    /// "Add · 350 kcal" once there is a number; on a day still ahead "Plan · 350 kcal" (it is
    /// planned there: `AppModel.defaultStatus`).
    private var addAction: SheetAction {
        let verb = app.defaultStatus(on: day) == .planned ? "Plan" : "Add"
        let title = kilocalories.map { "\(verb) · \(Fmt.energy($0))" } ?? verb
        return SheetAction(title, symbol: "plus", isDisabled: kilocalories == nil, isDefault: true, action: add)
    }

    private func add() {
        guard let kcal = kilocalories else { return }
        var values = NutrientValues([.energy: kcal])
        values[.protein] = max(0, NumberText.parse(protein) ?? 0)
        values[.carbs] = max(0, NumberText.parse(carbs) ?? 0)
        values[.fat] = max(0, NumberText.parse(fat) ?? 0)
        app.logQuick(name: name, nutrients: values, day: day, meal: chosenMeal)
        dismiss()
    }

    private func field(_ title: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, text: text, prompt: Text("0"))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .frame(maxWidth: 90)
            Text("g").foregroundStyle(.secondary)
        }
    }
}
