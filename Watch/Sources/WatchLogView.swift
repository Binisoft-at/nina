import SwiftUI
import SwiftData
import NinaCore

/// Page 3, Log on the wrist: dictate or scribble a whole meal, Quick Calories, a planned meal in
/// one tap, the foods mostly logged at this meal, saved meals, favorites and recent foods (the
/// amount with the Digital Crown), then today's entries (swipe to delete) and water. Every way of
/// logging ends on the Today page, with the new "left" number and the Undo of what was just added.
struct WatchLogPage: View {
    let day: DayKey
    let entries: [LogEntry]
    let numbers: WatchDayNumbers

    @Environment(WatchModel.self) private var model
    @Query(filter: #Predicate<Recipe> { $0.deletedAt == nil && $0.kind == "meal" }, sort: \Recipe.name) private var meals: [Recipe]
    @State private var meal = ""
    @State private var spoken: String?

    var body: some View {
        List {
            quickSection
            plannedSection
            if let library = model.library {
                WatchRecentSections(library: library, meal: meal, part: .forMeal)
            }
            savedMeals
            if let library = model.library {
                WatchRecentSections(library: library, meal: meal, part: .rest)
            } else {
                // The foods are read the first time this page opens (not at launch).
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
            todaySection
        }
        .navigationTitle("Log")
        .containerBackground(WatchStyle.background, for: .tabView)
        .onAppear { if meal.isEmpty { meal = model.store.suggestedMeal().id } }
        .task {
            model.logIsVisible = true
            await model.prepareLibrary()
        }
        .onDisappear { model.logIsVisible = false }
        .sheet(item: Binding(get: { spoken.map(SpokenText.init) }, set: { spoken = $0?.text })) { (item: SpokenText) in
            WatchQuickConfirmView(text: item.text, meal: meal) {
                spoken = nil
                model.showToday()
            }
        }
    }

    // MARK: Sections

    /// Say or write a meal, the meal it goes to, Quick Calories.
    private var quickSection: some View {
        Section {
            TextFieldLink(prompt: Text("\u{201C}2 eggs and a toast\u{201D}")) {
                Label("Say or Write It", systemImage: "mic.fill")
                    .foregroundStyle(ForestStyle.brand)
            } onSubmit: { text in
                spoken = text
            }
            Picker("Meal", selection: $meal) {
                ForEach(model.settings.meals) { (slot: MealSlot) in
                    Text("\(slot.emoji) \(slot.name)").tag(slot.id)
                }
            }
            NavigationLink {
                WatchQuickCaloriesView { model.showToday() }
            } label: {
                // White words like the other rows; only the bolt in orange (orange words read as a warning).
                Label {
                    Text("Quick Calories")
                } icon: {
                    Image(systemName: "bolt.fill")
                        .foregroundStyle(NinaColor.outside)
                }
            }
        }
    }

    /// Planned meals still to eat: one tap marks them eaten (Undo on Today).
    @ViewBuilder
    private var plannedSection: some View {
        let planned = WatchPlannedMeal.meals(entries.filter(\.isPlanned), settings: model.settings)
        if !planned.isEmpty {
            Section("Planned") {
                ForEach(planned) { (plannedMeal: WatchPlannedMeal) in
                    WatchPlannedRow(meal: plannedMeal) {
                        model.confirm(plannedMeal.entries)
                        model.showToday()
                    }
                }
            }
        }
    }

    /// The saved meals ("Your meals"): one tap logs the whole meal.
    @ViewBuilder
    private var savedMeals: some View {
        if !meals.isEmpty {
            Section("Your meals") {
                ForEach(meals) { (recipe: Recipe) in
                    Button {
                        model.logRecipe(recipe, meal: meal)
                        model.showToday()
                    } label: {
                        HStack(spacing: NinaSpace.s) {
                            Text(recipe.symbol)
                            Text(recipe.displayName)
                                .lineLimit(1)
                            Spacer(minLength: NinaSpace.xs)
                            Text(Fmt.energy(recipe.totals.energy, showUnit: false))
                                .font(.system(.caption, design: .rounded, weight: .medium).monospacedDigit())
                                .foregroundStyle(ForestStyle.secondary)
                        }
                    }
                    .accessibilityLabel("\(recipe.displayName), \(Fmt.energy(recipe.totals.energy))")
                }
            }
        }
    }

    /// What's eaten today (swipe to delete, with Undo) and the water with a glass more.
    private var todaySection: some View {
        let eatenEntries = entries.filter(\.isEaten)
        return Section {
            waterRow
            ForEach(eatenEntries.reversed()) { (entry: LogEntry) in
                WatchEntryRow(entry: entry, emoji: model.settings.meal(entry.meal).emoji)
                    .swipeActions {
                        Button(role: .destructive) {
                            model.delete(entry)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
            }
        } header: {
            Text("Today · \(Fmt.energy(numbers.eaten.energy))")
        }
    }

    private var waterRow: some View {
        let glass = model.settings.waterGlass
        return Button {
            model.addWater(glass)
        } label: {
            HStack(spacing: NinaSpace.s) {
                Label("+\(Fmt.milliliters(glass))", systemImage: "drop.fill")
                    .foregroundStyle(NinaColor.water)
                Spacer(minLength: NinaSpace.xs)
                Text(Fmt.volume(numbers.water))
                    .font(.system(.caption, design: .rounded, weight: .medium).monospacedDigit())
                    .foregroundStyle(ForestStyle.secondary)
            }
        }
        .accessibilityLabel("Add \(Fmt.milliliters(glass)) of Water")
        .accessibilityValue("\(Fmt.volume(numbers.water)) today")
    }
}

private struct SpokenText: Identifiable {
    let text: String
    var id: String { text }
}

/// "🍳 Scrambled eggs / 2 eggs" … "320".
private struct WatchEntryRow: View {
    let entry: LogEntry
    let emoji: String

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            Text(emoji)
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.displayName)
                    .lineLimit(1)
                if let amount = entry.amountDescription {
                    Text(amount)
                        .font(.caption2)
                        .foregroundStyle(ForestStyle.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: NinaSpace.xs)
            Text(Fmt.energy(entry.energy, showUnit: false))
                .font(.system(.caption, design: .rounded, weight: .medium).monospacedDigit())
                .foregroundStyle(ForestStyle.secondary)
        }
    }
}

/// "○ Chicken, Rice, Salad / Lunch · 650 kcal · 12:30"; a tap marks them eaten.
private struct WatchPlannedRow: View {
    let meal: WatchPlannedMeal
    let confirm: () -> Void

    var body: some View {
        Button(action: confirm) {
            HStack(spacing: NinaSpace.s) {
                Image(systemName: "circle.dashed")
                    .font(.title3)
                    .foregroundStyle(ForestStyle.brand)
                VStack(alignment: .leading, spacing: 0) {
                    Text(meal.names)
                        .lineLimit(1)
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(ForestStyle.secondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityLabel("\(meal.slotName) planned: \(meal.names), \(Fmt.energy(meal.energy))")
        .accessibilityHint("Marks it as eaten")
    }

    private var detail: String {
        "\(meal.slotName) · \(Fmt.energy(meal.energy)) · \(Fmt.time(meal.time))"
    }
}

/// Favorites and recent foods. The recent foods follow the meal being logged, as on the iPhone:
/// the ones mostly logged at that meal first ("Mostly at breakfast", near the top of the page),
/// then favorites and the rest, the most recent first (saved meals have their own list).
private struct WatchRecentSections: View {
    enum Part { case forMeal, rest }

    let library: FoodLibrary
    let meal: String
    let part: Part

    @Environment(WatchModel.self) private var model

    /// At most this many recent foods, both parts together.
    private static let recentLimit = 20

    /// Favorites and saved meals have their own lists.
    private static func listsAsRecent(_ record: FoodRecord) -> Bool {
        !record.isFavorite && record.ref.kind != .recipe
    }

    var body: some View {
        let recents = library.recents(for: meal, limit: 30)
        let forMeal: [FoodRecord] = Array(recents.forMeal.filter(Self.listsAsRecent).prefix(Self.recentLimit))
        switch part {
        case .forMeal:
            if !forMeal.isEmpty {
                Section {
                    ForEach(forMeal) { (record: FoodRecord) in WatchFoodLink(record: record, meal: meal) }
                } header: {
                    Text(RecentFoods.hint(forMeal: meal, in: model.settings.meals))
                }
            }
        case .rest:
            let favorites = library.favorites.filter { $0.ref.kind != .recipe }
            let others: [FoodRecord] = Array(recents.others.filter(Self.listsAsRecent).prefix(Self.recentLimit - forMeal.count))
            if !favorites.isEmpty {
                Section("Favorites") {
                    ForEach(favorites.prefix(15)) { (record: FoodRecord) in WatchFoodLink(record: record, meal: meal) }
                }
            }
            if !others.isEmpty {
                Section("Recent") {
                    ForEach(others) { (record: FoodRecord) in WatchFoodLink(record: record, meal: meal) }
                }
            }
        }
    }
}

/// A food: its name over "180 kcal · 🥛"; a tap sets the amount with the Crown.
private struct WatchFoodLink: View {
    let record: FoodRecord
    let meal: String

    @Environment(WatchModel.self) private var model

    var body: some View {
        NavigationLink {
            // Add goes back to the Today page: the ring shows what's left and the Undo.
            WatchAmountView(record: record, meal: meal) { model.showToday() }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(record.displayName(model.settings.language))
                    .lineLimit(2)
                Text("\(Fmt.energy(record.nutrients(forAmount: record.defaultAmount).energy)) · \(record.category.emoji)")
                    .font(.caption2)
                    .foregroundStyle(ForestStyle.secondary)
            }
        }
    }
}

/// What the dictated text was understood as; one tap logs it all.
struct WatchQuickConfirmView: View {
    let text: String
    let meal: String
    let onDone: () -> Void

    @Environment(WatchModel.self) private var model

    var body: some View {
        Group {
            if let library = model.library {
                understood(library.quickMatches(text))
            } else {
                // Dictated before the foods were read: wait for them.
                ProgressView()
            }
        }
        .navigationTitle("Understood")
        .task { await model.prepareLibrary() }
    }

    /// The lines found are added; the ones not found stay listed as such and the Undo bar names
    /// them ("Add 2 of 3").
    private func understood(_ matches: [QuickMatch]) -> some View {
        let resolved = matches.filter(\.isResolved)
        let energy = resolved.map(\.nutrients.energy).reduce(0, +)
        let title = QuickAddOutcome.buttonTitle(resolved: resolved.count, total: matches.count, energy: Fmt.energy(energy))
        return List {
            ForEach(matches) { (match: QuickMatch) in
                WatchQuickMatchRow(match: match)
            }
            Button {
                model.logMatches(matches, meal: meal)
                onDone()
            } label: {
                Label(title, systemImage: "checkmark")
            }
            .disabled(resolved.isEmpty)
            .buttonStyle(.borderedProminent)
            .tint(NinaColor.actionFill)
        }
    }
}

/// One understood line: the food and amount, or "“…” not found".
private struct WatchQuickMatchRow: View {
    let match: QuickMatch

    @Environment(WatchModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .foregroundStyle(match.isResolved ? Color.primary : Color.secondary)
            if let amount = match.amountText {
                Text("\(Fmt.amount(amount)) · \(Fmt.energy(match.nutrients.energy))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            // Nina guessed the amount (one portion): check it before adding.
            if match.amountIsGuess {
                Text("Amount guessed – check it")
                    .font(.caption2)
                    .foregroundStyle(NinaColor.outside)
            }
        }
    }

    private var title: String {
        if let food = match.food { return food.displayName(model.settings.language) }
        return match.item.isEnergyOnly ? "Quick entry" : "\u{201C}\(match.item.query)\u{201D} not found"
    }
}

/// The Digital Crown sets the amount: portions in halves, grams in steps of 5. After Add it closes,
/// and `onAdded` moves to the Today page.
struct WatchAmountView: View {
    let record: FoodRecord
    let meal: String
    var onAdded: (() -> Void)? = nil

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var value = 1.0
    @State private var usePortion = true

    private var portion: Serving? { record.servings.first }
    private var amount: AmountText {
        if usePortion, let portion {
            return AmountText(quantity: value, unitLabel: portion.label(model.settings.language), unitAmount: portion.amount, baseUnit: record.unit)
        }
        return AmountText(quantity: value, unitLabel: record.unit.symbol, unitAmount: 1, baseUnit: record.unit)
    }

    var body: some View {
        VStack(spacing: NinaSpace.xs + 2) {
            Text(record.displayName(model.settings.language))
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(Fmt.amount(amount))
                .font(.system(.title3, design: .rounded, weight: .semibold).monospacedDigit())
                .padding(.horizontal, NinaSpace.s)
                .padding(.vertical, NinaSpace.xs)
                .frame(maxWidth: .infinity)
                .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
                .focusable()
                .digitalCrownRotation($value, from: usePortion ? 0.5 : 5, through: usePortion ? 12 : 2000,
                                      by: usePortion ? 0.5 : 5, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
            Text(Fmt.energy(record.nutrients(forAmount: amount.total).energy))
                .font(.system(.body, design: .rounded, weight: .semibold).monospacedDigit())
                .foregroundStyle(ForestStyle.brand)
                .contentTransition(.numericText(value: record.nutrients(forAmount: amount.total).energy))
            if portion != nil {
                Button(usePortion ? "Use \(record.unit.symbol)" : "Use portions") {
                    let total = amount.total
                    usePortion.toggle()
                    if usePortion, let portion {
                        value = max(0.5, (total / portion.amount * 2).rounded() / 2)
                    } else {
                        value = max(5, (total / 5).rounded() * 5)
                    }
                }
                .font(.caption2)
                .buttonStyle(.borderless)
            }
            Button {
                model.log(record, amount: amount, meal: meal)
                dismiss()
                onAdded?()
            } label: {
                Label("Add", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(NinaColor.actionFill)
        }
        .padding(.horizontal, NinaSpace.xs)
        .containerBackground(WatchStyle.background, for: .navigation)
        .onAppear {
            if record.usualAmount > 0, let portion, abs(record.usualAmount / portion.amount - (record.usualAmount / portion.amount).rounded()) < 0.05 {
                value = max(0.5, (record.usualAmount / portion.amount).rounded())
            } else if record.usualAmount > 0 || portion == nil {
                usePortion = false
                value = record.usualAmount > 0 ? record.usualAmount.rounded() : record.unit.basis
            }
        }
    }
}

/// Dial a number of calories with the crown. After Add it closes, and `onAdded` moves to Today.
struct WatchQuickCaloriesView: View {
    var onAdded: (() -> Void)? = nil

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kilocalories = 300.0
    /// The meal now (a late breakfast is breakfast), read once – not on every turn of the crown.
    @State private var meal = MealSlot.snack

    var body: some View {
        VStack(spacing: NinaSpace.s) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs + 1) {
                Text("\(Int(kilocalories))")
                    .font(NinaFont.entry(42))
                    .foregroundStyle(ForestStyle.primary)
                    .contentTransition(.numericText(value: kilocalories))
                Text("kcal")
                    .font(.headline)
                    .foregroundStyle(ForestStyle.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, NinaSpace.xs)
            .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
            .focusable()
            .digitalCrownRotation($kilocalories, from: 10, through: 3000, by: 10, sensitivity: .medium,
                                  isContinuous: false, isHapticFeedbackEnabled: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Calories")
            .accessibilityValue("\(Int(kilocalories)) kilocalories")
            Spacer(minLength: 0)
            Button {
                model.quick(kilocalories, meal: meal.id)
                dismiss()
                onAdded?()
            } label: {
                Label("Add to \(meal.name)", systemImage: "bolt.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(NinaColor.actionFill)
        }
        .padding(.horizontal, NinaSpace.xs)
        .navigationTitle("Quick")
        .containerBackground(WatchStyle.background, for: .navigation)
        .onAppear { meal = model.store.suggestedMeal() }
    }
}
