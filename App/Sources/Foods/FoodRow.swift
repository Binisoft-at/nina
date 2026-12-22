import SwiftUI
import BinisoftKit
import NinaCore

/// A food in lists (round 6, §5.7): the badge, then "name … kcal" on the first line and
/// "brand · portion" under it – no two right-aligned columns fighting the name, so neither is cut.
/// Round 7: the other language's name (or an Austrian one) joins that line only when the search
/// found the food by it (`query`, NinaCore `FoodRowText`); VoiceOver always hears it. At the
/// accessibility sizes the kcal moves under the name (`NinaFoodRow`) and the badge grows. How
/// often it was logged ("70×") is in the row's context menu and its VoiceOver text, not on the row.
struct FoodRow: View {
    let record: FoodRecord
    let language: FoodLanguage
    /// How often it was logged: read by VoiceOver ("logged 70 times"); the context menu shows it.
    var usage: FoodUsage?
    var showsHighlights = false
    /// The search text: the other name shows when it is what matched ("" = not searching).
    var query: String = ""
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
                .accessibilityValue(spokenValue)
                if showsHighlights, !record.highlights.isEmpty {
                    HighlightBadges(highlights: record.highlights)
                        .modifier(BadgeIndent(size: NinaBadge.row))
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
            FoodBadge(record: record, size: NinaBadge.row)
                .matchedTransitionSource(id: record.ref, in: transition)
        } else {
            FoodBadge(record: record, size: NinaBadge.row)
        }
        #else
        FoodBadge(record: record, size: NinaBadge.row)
        #endif
    }

    /// "Brand · 3 × tsp (14 g)", with "Olivenöl" when the search matched it; a meal or recipe
    /// counted in servings: "per serving".
    private var detail: String {
        record.rowDetail(language: language, portion: portionLabel, query: query)
    }

    /// The other name (when the row doesn't show it) and how often it was logged.
    private var spokenValue: String {
        var parts: [String] = []
        if let other = record.secondaryName(language), !detail.contains(other) { parts.append(other) }
        if let count = usage?.count, count > 0 { parts.append(count == 1 ? "logged once" : "logged \(count) times") }
        return parts.joined(separator: ", ")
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

/// Lines something up under a row's text, past its badge – which grows with the text size.
private struct BadgeIndent: ViewModifier {
    private let size: CGFloat
    @ScaledMetric private var scaled: CGFloat

    init(size: CGFloat) {
        self.size = size
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    func body(content: Content) -> some View {
        content.padding(.leading, NinaBadge.side(size, scaled: scaled) + NinaSpace.m)
    }
}

/// A food's badge: its tile with the food's emoji, or a saved meal's / recipe's symbol on the
/// inner surface; a small star in the favourite colour when it is a favorite. Grows with the text
/// size like every badge (`NinaBadge`), the star with it.
struct FoodBadge: View {
    let record: FoodRecord
    let size: CGFloat
    /// A saved meal's own emoji (`Recipe.symbol`) when the caller knows it.
    let symbol: String?
    @ScaledMetric private var scaled: CGFloat

    init(record: FoodRecord, size: CGFloat = NinaBadge.row, symbol: String? = nil) {
        self.record = record
        self.size = size
        self.symbol = symbol
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    private var side: CGFloat { NinaBadge.side(size, scaled: scaled) }

    var body: some View {
        content
            .overlay(alignment: .topTrailing) {
                if record.isFavorite {
                    star
                }
            }
    }

    /// ★ on a card-coloured disc over the tile's corner.
    private var star: some View {
        Image(systemName: "star.fill")
            .font(.system(size: max(side * 0.28, 9), weight: .bold))
            .foregroundStyle(NinaColor.favorite)
            .padding(2)
            .background(NinaColor.card, in: .circle)
            .offset(x: side * 0.125, y: -side * 0.125)
            .accessibilityLabel("Favorite")
    }

    @ViewBuilder
    private var content: some View {
        if record.ref.kind == .recipe {
            SymbolBadge(symbol ?? (record.unit == .serving && record.servings.isEmpty ? "🍱" : "🍲"), size: size)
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
