import SwiftUI
#if canImport(Accessibility)
import Accessibility
#endif
import NinaCore

// The Log page's rows (round 7): a food with ⊕ – the usual amount in one tap, a tap on the name for
// another amount with the Digital Crown – a saved meal with ⊕, a planned meal, an entry of today.
// The watch draws its own ⊕ (the iPhone's `RowAddSymbol` lives in the app): white on the action
// green, a ✓ for a second after a tap.

/// "Skyr / 1 pot · 95 kcal" with ⊕. The name opens the amount; ⊕ logs the usual amount
/// (`FoodRecord.initialAmount`, as the iPhone's ⊕) and stays on Log for the next food; a full
/// swipe from the leading edge adds too.
struct WatchFoodRow: View {
    let record: FoodRecord
    let meal: String
    /// Right before ⊕ logs (the page keeps its order while more foods are added).
    var willAdd: () -> Void = {}

    @Environment(WatchModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var added = false

    private var language: FoodLanguage { model.settings.language }
    private var name: String { record.displayName(language) }
    private var amount: AmountText { record.initialAmount(language: language) }

    var body: some View {
        let amount = self.amount
        let energy = record.nutrients(forAmount: amount.total).energy
        let amountText = WatchAmountText.compact(amount)
        HStack(spacing: NinaSpace.xxs) {
            Button {
                model.route = .amount(record, meal: meal)
            } label: {
                label(amountText: amountText, energy: energy)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(name), \(WatchAmountText.spoken(amount)), \(Int(energy.rounded())) kilocalories")
            .accessibilityHint("Opens the amount")
            Button {
                add(amount)
            } label: {
                WatchAddSymbol(confirmed: added)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add \(name), \(amountText)")
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                add(amount)
            } label: {
                Label("Add", systemImage: "plus")
            }
            .tint(NinaColor.actionFill)
        }
        .task(id: added) {
            guard added else { return }
            try? await Task.sleep(for: .seconds(1))
            added = false
        }
    }

    private func label(amountText: String, energy: Double) -> some View {
        HStack(spacing: NinaSpace.s) {
            if !typeSize.isAccessibilitySize {
                WatchFoodBadge(text: WatchFoodBadge.symbol(for: record))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                WatchDetailLine(lead: amountText, energy: energy)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// The usual amount, now; a second tap while the ✓ shows does nothing (no double log).
    private func add(_ amount: AmountText) {
        guard !added else { return }
        willAdd()
        model.log(record, amount: amount, meal: meal)
        added = true
        WatchAnnouncement.post("Added \(name)")
    }
}

/// A saved meal ("Usual breakfast / 3 foods · 540 kcal") with ⊕: a tap logs the whole meal (eaten
/// as planned when it is planned there) and stays on Log.
struct WatchSavedMealRow: View {
    let recipe: Recipe
    let meal: String

    @Environment(WatchModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var added = false

    var body: some View {
        let energy = recipe.totals.energy
        Button {
            add()
        } label: {
            HStack(spacing: NinaSpace.s) {
                if !typeSize.isAccessibilitySize {
                    WatchFoodBadge(text: recipe.symbol)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(recipe.displayName)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                    WatchDetailLine(lead: foods, energy: energy)
                }
                Spacer(minLength: 0)
                WatchAddSymbol(confirmed: added)
                    .frame(width: 44, height: 44)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(recipe.displayName), \(Int(energy.rounded())) kilocalories")
        .task(id: added) {
            guard added else { return }
            try? await Task.sleep(for: .seconds(1))
            added = false
        }
    }

    /// "3 foods".
    private var foods: String {
        let count = (recipe.items ?? []).count
        return count == 1 ? "1 food" : "\(count) foods"
    }

    private func add() {
        guard !added else { return }
        model.logRecipe(recipe, meal: meal)
        added = true
        WatchAnnouncement.post("Added \(recipe.displayName)")
    }
}

/// "3 × tsp · 119 kcal" under a row's name. Where that doesn't fit on one line, the amount sits
/// over the kcal ("3 × tsp" / "119 kcal", as `WatchQuickMatchRow` does): the kcal are never cut,
/// and only an amount too long for the line itself shortens. At the accessibility sizes always the
/// amount (up to two lines) over the kcal. The rows' accessibility labels say it all.
struct WatchDetailLine: View {
    let lead: String
    let energy: Double

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // The amount over the kcal, as the stacked line below (no dot left dangling).
                VStack(alignment: .leading, spacing: 0) {
                    Text(lead)
                        .lineLimit(2)
                    Text(Fmt.energy(energy))
                        .lineLimit(1)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(lead)
                        Text(" · \(Fmt.energy(energy))")
                    }
                    .lineLimit(1)
                    .fixedSize()
                    VStack(alignment: .leading, spacing: 0) {
                        Text(lead)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(Fmt.energy(energy))
                            .lineLimit(1)
                    }
                }
            }
        }
        .font(.caption2)
        .foregroundStyle(ForestStyle.secondary)
    }
}

/// ⊕ – white on the action green; ✓ for a moment after a tap.
struct WatchAddSymbol: View {
    var confirmed = false
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: confirmed ? "checkmark.circle.fill" : "plus.circle.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(Color.white, NinaColor.actionFill)
            .font(.system(size: size))
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}

/// A food's emoji on a small tile.
struct WatchFoodBadge: View {
    let text: String
    var size: CGFloat = 26

    var body: some View {
        Text(text)
            .font(.system(size: size * 0.6))
            .frame(width: size, height: size)
            .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.badge(size), style: .continuous))
            .accessibilityHidden(true)
    }

    /// The food's own emoji; a recipe's bowl (a box for one counted in servings).
    static func symbol(for record: FoodRecord) -> String {
        guard record.ref.kind == .recipe else { return record.emoji }
        return record.unit == .serving && record.servings.isEmpty ? "🍱" : "🍲"
    }
}

/// Amounts as the watch writes and says them.
enum WatchAmountText {
    /// "1 pot", "2 × slice", "150 g" – without the weight in brackets.
    static func compact(_ amount: AmountText) -> String {
        amount.compactText(count: AmountText.quantity, measure: { Fmt.number($0, decimals: $0 < 10 ? 1 : 0) })
    }

    /// "150 grams", "2 slice, 60 grams".
    static func spoken(_ amount: AmountText) -> String {
        amount.spokenText { Fmt.number($0, decimals: 2) }
    }
}

/// A short VoiceOver announcement ("Added Skyr") after a tap that stays on the page.
@MainActor
enum WatchAnnouncement {
    static func post(_ text: String) {
        #if canImport(Accessibility)
        AccessibilityNotification.Announcement(text).post()
        #endif
    }
}

/// "🍳 Scrambled eggs / 2 eggs" … "320".
struct WatchEntryRow: View {
    let entry: LogEntry
    let emoji: String

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            Text(emoji)
                .accessibilityHidden(true)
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
                .accessibilityLabel("\(Int(entry.energy.rounded())) kilocalories")
        }
        .accessibilityElement(children: .combine)
    }
}

/// "○ Salmon, baked + 2 more / Dinner · 6:30 PM · 577 kcal" – on a narrow watch "6:30 PM · 577
/// kcal", and only where even that doesn't fit "Dinner · 6:30 PM" over "577 kcal" (never cut); a
/// tap marks them eaten.
struct WatchPlannedRow: View {
    let meal: WatchPlannedMeal
    let confirm: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: confirm) {
            HStack(spacing: NinaSpace.s) {
                Image(systemName: "circle.dashed")
                    .font(.title3)
                    .foregroundStyle(ForestStyle.brand)
                VStack(alignment: .leading, spacing: 0) {
                    Text(meal.names)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    // One line where it can – a fourth line pushed "Mostly at dinner" under the
                    // floating buttons –, the meal's name left out before that (VoiceOver says it).
                    ViewThatFits(in: .horizontal) {
                        Text("\(when) · \(Fmt.energy(meal.energy))")
                            .lineLimit(1)
                        Text("\(Fmt.time(meal.time)) · \(Fmt.energy(meal.energy))")
                            .lineLimit(1)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(when)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(Fmt.energy(meal.energy))
                                .lineLimit(1)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(ForestStyle.secondary)
                }
            }
        }
        .accessibilityLabel("\(meal.slotName) planned at \(Fmt.time(meal.time)): \(meal.allNames), \(Fmt.energy(meal.energy))")
        .accessibilityHint("Marks it as eaten")
    }

    /// "Dinner · 6:30 PM".
    private var when: String {
        "\(meal.slotName) · \(Fmt.time(meal.time))"
    }
}
