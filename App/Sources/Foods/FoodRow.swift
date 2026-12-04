import SwiftUI
import BinisoftKit
import NinaCore

/// A food in lists (round 6, §5.7): the badge, then "name … kcal" on the first line and
/// "alias · portion" under it – no two right-aligned columns fighting the name, so neither is cut.
/// At the accessibility sizes the kcal moves under the name (`NinaFoodRow`). How often it was
/// logged ("70×") is in the row's context menu and its VoiceOver text, not on the row.
struct FoodRow: View {
    let record: FoodRecord
    let language: FoodLanguage
    /// How often it was logged: read by VoiceOver ("logged 70 times"); the context menu shows it.
    var usage: FoodUsage?
    var showsHighlights = false
    var onQuickAdd: (() -> Void)?
    /// iPhone: the badge is where the zoom into Food detail starts (Foods library).
    var transition: Namespace.ID? = nil

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                NinaFoodRow(record.displayName(language), detail: detail, value: Fmt.energy(portionEnergy, showUnit: false)) {
                    badge
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(usageText)
                if showsHighlights, !record.highlights.isEmpty {
                    HighlightBadges(highlights: record.highlights)
                        .padding(.leading, 40 + NinaSpace.m)
                }
            }
            if let onQuickAdd {
                RowAddButton("Add \(record.displayName(language))", action: onQuickAdd)
            }
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private var badge: some View {
        #if os(iOS)
        if let transition {
            FoodBadge(record: record, size: 40)
                .matchedTransitionSource(id: record.ref, in: transition)
        } else {
            FoodBadge(record: record, size: 40)
        }
        #else
        FoodBadge(record: record, size: 40)
        #endif
    }

    /// "Brand · Olivenöl · 3 × tsp (14 g)"; a meal or recipe counted in servings: "per serving".
    private var detail: String {
        var parts: [String] = []
        if !record.brand.isEmpty { parts.append(record.brand) }
        if let other = record.secondaryName(language) { parts.append(other) }
        parts.append(portionLabel)
        return parts.joined(separator: " · ")
    }

    private var usageText: String {
        guard let count = usage?.count, count > 0 else { return "" }
        return count == 1 ? "logged once" : "logged \(count) times"
    }

    private var defaultAmount: AmountText { record.initialAmount(language: language) }

    private var portionEnergy: Double {
        record.nutrients(forAmount: defaultAmount.total).energy
    }

    private var portionLabel: String {
        if record.ref.kind == .recipe, record.unit == .serving { return "per serving" }
        return Fmt.amount(defaultAmount)
    }
}

/// A food's badge: the category tile with the food's emoji, or a saved meal's / recipe's symbol on
/// the inner surface; a small star when it is a favorite.
struct FoodBadge: View {
    let record: FoodRecord
    var size: CGFloat = 40
    /// A saved meal's own emoji (`Recipe.symbol`) when the caller knows it.
    var symbol: String? = nil

    var body: some View {
        content
            .overlay(alignment: .topTrailing) {
                if record.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.yellow)
                        .padding(2)
                        .background(NinaColor.card, in: .circle)
                        .offset(x: 5, y: -5)
                        .accessibilityLabel("Favorite")
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if record.ref.kind == .recipe {
            Text(symbol ?? (record.unit == .serving && record.servings.isEmpty ? "🍱" : "🍲"))
                .font(.system(size: size * 0.5))
                .frame(width: size, height: size)
                .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.badge(size), style: .continuous))
                .accessibilityHidden(true)
        } else {
            CategoryBadge(category: record.category, emoji: record.emoji, size: size)
                .accessibilityHidden(true)
        }
    }
}

extension FoodRecord {
    /// What the portion screen starts with: the usual amount, the first portion, or 100 g/ml.
    func initialAmount(language: FoodLanguage) -> AmountText {
        if usualAmount > 0 {
            for serving in servings where serving.amount > 0 {
                let count = usualAmount / serving.amount
                if abs(count - count.rounded()) < 0.02, count.rounded() >= 1, count.rounded() <= 6 {
                    return AmountText(quantity: count.rounded(), unitLabel: serving.label(language), unitAmount: serving.amount, baseUnit: unit)
                }
            }
            if unit == .serving {
                return AmountText(quantity: usualAmount, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving)
            }
            return AmountText(quantity: usualAmount.rounded(), unitLabel: unit.symbol, unitAmount: 1, baseUnit: unit)
        }
        if let serving = servings.first {
            return AmountText(quantity: 1, unitLabel: serving.label(language), unitAmount: serving.amount, baseUnit: unit)
        }
        if unit == .serving {
            return AmountText(quantity: 1, unitLabel: BaseUnit.serving.symbol, unitAmount: 1, baseUnit: .serving)
        }
        return AmountText(quantity: 100, unitLabel: unit.symbol, unitAmount: 1, baseUnit: unit)
    }
}
