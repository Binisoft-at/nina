import SwiftUI
import SwiftData
import NinaCore

/// Log on the wrist: dictate or scribble a whole meal, or pick a favourite, a recent food or a
/// saved meal and set the amount with the Digital Crown. Every way of logging ends on the home
/// screen, with the new "left" number and the Undo of what was just added.
struct WatchLogView: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Recipe> { $0.deletedAt == nil && $0.kind == "meal" }, sort: \Recipe.name) private var meals: [Recipe]
    @State private var meal = ""
    @State private var spoken: String?

    var body: some View {
        List {
            Section {
                TextFieldLink(prompt: Text("\u{201C}2 eggs and a toast\u{201D}")) {
                    Label("Say or Write It", systemImage: "mic.fill")
                        .foregroundStyle(Color.accentColor)
                } onSubmit: { text in
                    spoken = text
                }
                Picker("Meal", selection: $meal) {
                    ForEach(model.settings.meals) { slot in Text("\(slot.emoji) \(slot.name)").tag(slot.id) }
                }
            }
            if !meals.isEmpty {
                Section("Your meals") {
                    ForEach(meals) { recipe in
                        Button {
                            model.logRecipe(recipe, meal: meal)
                            dismiss()
                        } label: {
                            HStack {
                                Text(recipe.symbol)
                                Text(recipe.displayName).lineLimit(1)
                                Spacer()
                                Text(Fmt.energy(recipe.totals.energy, showUnit: false))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if let library = model.library {
                foods(library)
            } else {
                // The foods are read the first time this screen opens (not at launch).
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Log")
        .onAppear { if meal.isEmpty { meal = model.store.suggestedMeal().id } }
        .task {
            model.logIsVisible = true
            await model.prepareLibrary()
        }
        .onDisappear { model.logIsVisible = false }
        .sheet(item: Binding(get: { spoken.map(SpokenText.init) }, set: { spoken = $0?.text })) { item in
            WatchQuickConfirmView(text: item.text, meal: meal) {
                spoken = nil
                dismiss()
            }
        }
    }

    /// Favorites and recent foods (saved meals are listed above). The recent foods follow the meal
    /// being logged, as on the iPhone: the ones mostly logged at that meal first ("Mostly at
    /// breakfast"), then the rest, the most recent first.
    @ViewBuilder
    private func foods(_ library: FoodLibrary) -> some View {
        let favorites = library.favorites.filter { $0.ref.kind != .recipe }
        if !favorites.isEmpty {
            Section("Favorites") {
                ForEach(favorites.prefix(15)) { record in foodLink(record) }
            }
        }
        let recents = library.recents(for: meal, limit: 30)
        let forMeal: [FoodRecord] = Array(recents.forMeal.filter(Self.listsAsRecent).prefix(Self.recentLimit))
        let others: [FoodRecord] = Array(recents.others.filter(Self.listsAsRecent).prefix(Self.recentLimit - forMeal.count))
        if !forMeal.isEmpty {
            Section {
                ForEach(forMeal) { record in foodLink(record) }
            } header: {
                Text(RecentFoods.hint(forMeal: meal, in: model.settings.meals))
            }
        }
        if !others.isEmpty {
            Section("Recent") {
                ForEach(others) { record in foodLink(record) }
            }
        }
    }

    /// At most this many recent foods, both parts together.
    private static let recentLimit = 20

    /// Favorites and saved meals have their own lists above.
    private static func listsAsRecent(_ record: FoodRecord) -> Bool {
        !record.isFavorite && record.ref.kind != .recipe
    }

    private func foodLink(_ record: FoodRecord) -> some View {
        NavigationLink {
            // Add closes this list too: home shows what's left and the Undo.
            WatchAmountView(record: record, meal: meal) { dismiss() }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(record.displayName(model.settings.language)).lineLimit(2)
                Text("\(Fmt.energy(record.nutrients(forAmount: record.defaultAmount).energy)) · \(record.category.emoji)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct SpokenText: Identifiable {
    let text: String
    var id: String { text }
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
            ForEach(matches) { match in
                WatchQuickMatchRow(match: match)
            }
            Button {
                model.logMatches(matches, meal: meal)
                onDone()
            } label: {
                Label(title, systemImage: "checkmark")
            }
            .disabled(resolved.isEmpty)
            .tint(Color.accentColor)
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
                    .foregroundStyle(Color.orange)
            }
        }
    }

    private var title: String {
        if let food = match.food { return food.displayName(model.settings.language) }
        return match.item.isEnergyOnly ? "Quick entry" : "\u{201C}\(match.item.query)\u{201D} not found"
    }
}

/// The Digital Crown sets the amount: portions in halves, grams in steps of 5. After Add it closes,
/// and `onAdded` closes the screen it came from (the Log list), so you land on the home screen.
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
        VStack(spacing: 6) {
            Text(record.displayName(model.settings.language))
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(Fmt.amount(amount))
                .font(.system(.title3, design: .rounded, weight: .semibold).monospacedDigit())
                .focusable()
                .digitalCrownRotation($value, from: usePortion ? 0.5 : 5, through: usePortion ? 12 : 2000,
                                      by: usePortion ? 0.5 : 5, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
            Text(Fmt.energy(record.nutrients(forAmount: amount.total).energy))
                .foregroundStyle(Color.accentColor)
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
            }
            .tint(Color.accentColor)
        }
        .padding(.horizontal, 4)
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

/// Dial a number of calories with the crown.
struct WatchQuickCaloriesView: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kilocalories = 300.0
    /// The meal now (a late breakfast is breakfast), read once – not on every turn of the crown.
    @State private var meal = MealSlot.snack

    var body: some View {
        VStack(spacing: 8) {
            Text("\(Int(kilocalories))")
                .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                .focusable()
                .digitalCrownRotation($kilocalories, from: 10, through: 3000, by: 10, sensitivity: .medium,
                                      isContinuous: false, isHapticFeedbackEnabled: true)
            Text("kcal").foregroundStyle(.secondary)
            Button {
                model.quick(kilocalories, meal: meal.id)
                dismiss()
            } label: {
                Label("Add to \(meal.name)", systemImage: "bolt.fill")
            }
            .tint(.orange)
        }
        .navigationTitle("Quick")
        .onAppear { meal = model.store.suggestedMeal() }
    }
}
