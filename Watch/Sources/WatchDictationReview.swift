import SwiftUI
import NinaCore

// What the watch heard (round 7): dictation or scribble ("2 eggs and a toast") becomes lines,
// each a food with an amount. A tap on a line fixes it – another food from the search's close
// matches (`QuickMatch.alternatives`), another amount with the Digital Crown, a line not found
// logged as calories, or the line removed. Add (bottom, or a double tap) logs them all to the meal
// and moves to Today, with one Undo for everything.

/// "To Snacks · 640 kcal" over the lines, "→ 250 left" under them; Add logs the lines found.
struct WatchQuickConfirmView: View {
    let text: String
    let meal: String
    /// Today's calories left before these lines (nil: not shown).
    let remaining: Double?
    let onDone: () -> Void

    @Environment(WatchModel.self) private var model
    /// The lines, matched once the foods are read; fixed by tapping them.
    @State private var matches: [QuickMatch]?
    /// No line's fix screen is open on top (the double tap is theirs then).
    @State private var isOnTop = true

    init(text: String, meal: String, remaining: Double? = nil, onDone: @escaping () -> Void) {
        self.text = text
        self.meal = meal
        self.remaining = remaining
        self.onDone = onDone
    }

    var body: some View {
        Group {
            if let matches {
                lines(matches)
            } else {
                reading
            }
        }
        .navigationTitle("Understood")
        .containerBackground(WatchStyle.background, for: .navigation)
        .toolbar {
            // In the trailing corner: centred, it covered the middle of the second line's
            // detail. A line's detail is its amount over its kcal (`WatchQuickMatchRow`), two
            // short lines at the leading edge, so neither reaches the corner.
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                if let matches {
                    addButton(matches)
                }
            }
        }
        .task { await match() }
        .onAppear { isOnTop = true }
        .onDisappear { isOnTop = false }
    }

    /// The foods are read the first time (dictated right after launch): what was heard, and a
    /// note that Nina is reading the foods.
    private var reading: some View {
        VStack(spacing: NinaSpace.s) {
            Text("\u{201C}\(text)\u{201D}")
                .font(.footnote)
                .foregroundStyle(ForestStyle.primary)
                .multilineTextAlignment(.center)
                .lineLimit(4)
            ProgressView()
            Text("Reading your foods\u{2026}")
                .font(.caption2)
                .foregroundStyle(ForestStyle.secondary)
        }
        .padding(.horizontal, NinaSpace.xs)
        .accessibilityElement(children: .combine)
    }

    private func match() async {
        guard matches == nil else { return }
        await model.prepareLibrary()
        guard matches == nil, let library = model.library else { return }
        matches = library.quickMatches(text)
    }

    private func lines(_ matches: [QuickMatch]) -> some View {
        List {
            Section {
                ForEach(matches) { (match: QuickMatch) in
                    NavigationLink {
                        WatchQuickFixView(match: match, meal: meal, remaining: remainingBefore(match.id, in: matches),
                                          update: { (line: QuickMatch) in replace(line) }, remove: { remove(match.id) })
                    } label: {
                        WatchQuickMatchRow(match: match)
                    }
                }
            } header: {
                header(matches)
            } footer: {
                footer(matches)
            }
        }
    }

    /// "“2 eggs and a toast”" over "To Snacks · 640 kcal" – two short lines, so the lines heard
    /// start high enough for a second one to show beside the ✓ button that floats at the bottom
    /// (each line's amount and its kcal sit on short lines of their own, clear of the ✓).
    private func header(_ matches: [QuickMatch]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("\u{201C}\(text)\u{201D}")
                .lineLimit(2)
            Text("To \(model.settings.meal(meal).name) · \(Fmt.energy(Self.energy(of: matches)))")
                .foregroundStyle(ForestStyle.secondary)
                .lineLimit(2)
        }
    }

    /// Under the lines: the day after them ("→ 250 left", on a line of its own so the arrow never
    /// stays behind at the end of a line), and a hint while a line needs a look. `DayEffect` takes
    /// the header's total and Today's left as shown (rounded), so the three numbers add up.
    @ViewBuilder
    private func footer(_ matches: [QuickMatch]) -> some View {
        if matches.isEmpty {
            Text("Nothing left to add.")
        } else {
            VStack(alignment: .leading, spacing: 2) {
                if let remaining {
                    Text(DayEffect(remaining: remaining, adding: Self.energy(of: matches)).arrowText { Fmt.number($0) })
                        .foregroundStyle(ForestStyle.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if matches.contains(where: { !$0.isResolved || $0.amountIsGuess }) {
                    Text("Tap a line to fix it.")
                }
            }
        }
    }

    /// "Add All 3 · 640 kcal" or "Add 2 of 3 · 480 kcal"; the lines not found are named in the Undo.
    private func addButton(_ matches: [QuickMatch]) -> some View {
        let resolved = matches.filter(\.isResolved)
        let title = QuickAddOutcome.buttonTitle(resolved: resolved.count, total: matches.count,
                                                energy: Fmt.energy(Self.energy(of: matches)))
        return Button {
            model.logMatches(matches, meal: meal)
            onDone()
        } label: {
            Label(title, systemImage: "checkmark")
        }
        .tint(NinaColor.actionFill)
        .disabled(resolved.isEmpty)
        .handGestureShortcut(.primaryAction, isEnabled: !resolved.isEmpty && isOnTop)
        .accessibilityLabel(title)
    }

    /// The kcal of the lines found.
    private static func energy(of matches: [QuickMatch]) -> Double {
        matches.filter(\.isResolved).map(\.nutrients.energy).reduce(0, +)
    }

    /// What's left before one line: the day's remaining minus the other lines.
    private func remainingBefore(_ id: UUID, in matches: [QuickMatch]) -> Double? {
        guard let remaining else { return nil }
        return remaining - Self.energy(of: matches.filter { $0.id != id })
    }

    private func replace(_ line: QuickMatch) {
        guard var current = matches, let index = current.firstIndex(where: { $0.id == line.id }) else { return }
        current[index] = line
        matches = current
    }

    private func remove(_ id: UUID) {
        matches?.removeAll { $0.id == id }
    }
}

/// One line: "Eggs / 2 × piece (100 g) / 156 kcal", "“kebab” not found", with "Amount guessed –
/// check it". The amount and the kcal on lines of their own: one "amount · kcal" line ran to the
/// trailing corner, under the floating ✓, and wrapped with a "·" left at the end.
private struct WatchQuickMatchRow: View {
    let match: QuickMatch

    @Environment(WatchModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .foregroundStyle(match.isResolved ? ForestStyle.primary : ForestStyle.secondary)
                .lineLimit(2)
            Group {
                if match.item.isEnergyOnly {
                    Text(Fmt.energy(match.nutrients.energy))
                } else if let amount = match.amountText {
                    Text(Fmt.amount(amount))
                        .lineLimit(2)
                    Text(Fmt.energy(match.nutrients.energy))
                        .lineLimit(1)
                }
            }
            .font(.caption2)
            .foregroundStyle(ForestStyle.secondary)
            // Nina guessed the amount (one portion): check it before adding.
            if match.amountIsGuess {
                Text("Amount guessed \u{2013} check it")
                    .font(.caption2)
                    .foregroundStyle(NinaColor.outside)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint("Double tap to change")
    }

    private var title: String {
        WatchQuickLine.title(match, language: model.settings.language)
    }

    /// "Eggs, 2 piece, 100 grams, 156 kilocalories, amount guessed".
    private var spoken: String {
        var parts = [title]
        if let amount = match.amountText { parts.append(WatchAmountText.spoken(amount)) }
        if match.isResolved { parts.append("\(Int(match.nutrients.energy.rounded())) kilocalories") }
        if match.amountIsGuess { parts.append("amount guessed") }
        return parts.joined(separator: ", ")
    }
}

/// How a dictated line is named.
enum WatchQuickLine {
    /// The food; a calorie line by its words ("Kebab") or "Quick entry"; "“kebab” not found".
    static func title(_ match: QuickMatch, language: FoodLanguage) -> String {
        if let food = match.food { return food.displayName(language) }
        if match.item.isEnergyOnly {
            let name = match.item.query.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? "Quick entry" : name
        }
        return "\u{201C}\(QuickAddOutcome.missingName(match.item))\u{201D} not found"
    }

    /// A line not found, logged as `kilocalories` instead: named by its words ("Kebab").
    static func asCalories(_ match: QuickMatch, kilocalories: Double) -> QuickMatch {
        var line = match
        let words = QuickAddOutcome.missingName(match.item)
        let name = words.prefix(1).uppercased() + String(words.dropFirst())
        line.item = QuickItem(original: match.item.original, quantity: kilocalories, unit: .kilocalories, query: name)
        line.food = nil
        line.amount = nil
        return line
    }
}

/// Fix one line: its amount with the Crown, another food (the close matches the search found), a
/// line not found as calories, or remove it. Each change goes straight back to the list (`update`).
struct WatchQuickFixView: View {
    let meal: String
    /// Today's calories left before this line (the other lines counted).
    let remaining: Double?
    let update: (QuickMatch) -> Void
    let remove: () -> Void

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var line: QuickMatch

    /// At most this many other foods.
    private static let alternativesShown = 6

    init(match: QuickMatch, meal: String, remaining: Double?, update: @escaping (QuickMatch) -> Void,
         remove: @escaping () -> Void) {
        self.meal = meal
        self.remaining = remaining
        self.update = update
        self.remove = remove
        _line = State(initialValue: match)
    }

    private var language: FoodLanguage { model.settings.language }

    var body: some View {
        List {
            if line.item.isEnergyOnly {
                caloriesSection
            } else if let food = line.food {
                amountSection(food)
                foodsSection(current: food)
            } else {
                notFoundSection
            }
            Section {
                Button(role: .destructive) {
                    dismiss()
                    remove()
                } label: {
                    Label("Remove Line", systemImage: "trash")
                }
            }
        }
        .navigationTitle("Fix")
        .containerBackground(WatchStyle.background, for: .navigation)
    }

    // MARK: A food

    /// The amount; a tap sets another with the Crown. A guessed one says so first.
    private func amountSection(_ food: FoodRecord) -> some View {
        let amount = line.amountText ?? food.initialAmount(language: language)
        let energy = food.nutrients(forAmount: amount.total).energy
        return Section {
            NavigationLink {
                WatchAmountPick(record: food, start: amount, remaining: remaining) { (picked: AmountText) in
                    var changed = line
                    changed.amount = CrownSteps.quickAmount(picked, record: food)
                    apply(changed)
                }
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Fmt.amount(amount))
                        .lineLimit(2)
                    Text(Fmt.energy(energy))
                        .font(.caption2)
                        .foregroundStyle(ForestStyle.secondary)
                }
            }
            .accessibilityLabel("Amount: \(WatchAmountText.spoken(amount)), \(Int(energy.rounded())) kilocalories")
        } header: {
            if line.amountIsGuess {
                Text("Amount guessed \u{2013} check it")
                    .foregroundStyle(NinaColor.outside)
            } else {
                Text("Amount")
            }
        }
    }

    /// The food heard, ticked, then the close matches: a tap picks one and goes back.
    private func foodsSection(current: FoodRecord) -> some View {
        let others = line.alternatives.filter { $0.ref != current.ref }.prefix(Self.alternativesShown)
        let choices = [current] + Array(others)
        return Section("Food") {
            ForEach(choices) { (record: FoodRecord) in
                Button {
                    pick(record)
                } label: {
                    WatchQuickFoodChoice(record: record, isCurrent: record.ref == current.ref, language: language)
                }
                .accessibilityAddTraits(record.ref == current.ref ? .isSelected : [])
            }
        }
    }

    private func pick(_ record: FoodRecord) {
        guard record.ref != line.food?.ref else {
            dismiss()
            return
        }
        var changed = line
        changed.amount = CrownSteps.carry(line.amount, from: line.food, to: record)
        changed.food = record
        apply(changed)
        dismiss()
    }

    // MARK: Not found, or calories

    /// A line not found: the close matches when there are any, else log it as calories.
    @ViewBuilder
    private var notFoundSection: some View {
        let others = Array(line.alternatives.prefix(Self.alternativesShown))
        if !others.isEmpty {
            Section("Did you mean") {
                ForEach(others) { (record: FoodRecord) in
                    Button {
                        pick(record)
                    } label: {
                        WatchQuickFoodChoice(record: record, isCurrent: false, language: language)
                    }
                }
            }
        }
        Section {
            NavigationLink {
                WatchQuickCaloriesView(meal: meal, remaining: remaining, choose: { (kilocalories: Double) in
                    apply(WatchQuickLine.asCalories(line, kilocalories: kilocalories))
                })
            } label: {
                Label("Log as Calories\u{2026}", systemImage: "bolt.fill")
            }
        } footer: {
            Text("\u{201C}\(QuickAddOutcome.missingName(line.item))\u{201D} isn't in your foods. Log its calories, or create it on your iPhone.")
        }
    }

    /// A calorie line ("Kebab · 450 kcal"): another number with the Crown.
    private var caloriesSection: some View {
        let energy = line.nutrients.energy
        return Section("Calories") {
            NavigationLink {
                WatchQuickCaloriesView(meal: meal, remaining: remaining, start: energy, choose: { (kilocalories: Double) in
                    var changed = line
                    changed.item.quantity = kilocalories
                    changed.item.unit = .kilocalories
                    apply(changed)
                })
            } label: {
                Text(Fmt.energy(energy))
            }
            .accessibilityLabel("\(Int(energy.rounded())) kilocalories")
            .accessibilityHint("Double tap to change")
        }
    }

    private func apply(_ changed: QuickMatch) {
        line = changed
        update(changed)
    }
}

/// A food to pick for a line: "Duck egg / 1 × piece · 130 kcal", ticked when it is the one heard.
private struct WatchQuickFoodChoice: View {
    let record: FoodRecord
    let isCurrent: Bool
    let language: FoodLanguage

    var body: some View {
        let amount = record.initialAmount(language: language)
        HStack(spacing: NinaSpace.s) {
            WatchFoodBadge(text: WatchFoodBadge.symbol(for: record))
            VStack(alignment: .leading, spacing: 1) {
                Text(record.displayName(language))
                    .lineLimit(2)
                WatchDetailLine(lead: WatchAmountText.compact(amount),
                                energy: record.nutrients(forAmount: amount.total).energy)
            }
            Spacer(minLength: 0)
            if isCurrent {
                Image(systemName: "checkmark")
                    .foregroundStyle(ForestStyle.brand)
                    .accessibilityHidden(true)
            }
        }
    }
}
