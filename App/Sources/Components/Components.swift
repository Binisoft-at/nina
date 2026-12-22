import SwiftUI
import BinisoftKit
import NinaCore

/// "Protein  82 / 140 g" with a capsule bar. Limits (sugar, salt) turn the warm `outside` colour
/// when exceeded. (Round 6: the hero uses `MacroMeters`; this full-width bar stays for the
/// Nutrients sheet, Insights and the accessory.)
struct NutrientBar: View {
    let nutrient: Nutrient
    let value: Double
    let target: Double
    var compact = false

    private var fraction: Double { target > 0 ? value / target : 0 }
    private var over: Bool { fraction > 1.0001 }
    private var barColor: Color {
        if nutrient.isLimit && over { return NinaColor.outside }
        return NutrientStyle.color(nutrient)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(nutrient == .sodium ? "Salt" : nutrient.shortTitle)
                    .font(compact ? NinaFont.note.weight(.medium) : .subheadline.weight(.medium))
                Spacer(minLength: 4)
                Text(valueText)
                    .font(compact ? NinaFont.note.monospacedDigit() : NinaFont.metricXS)
                    .foregroundStyle(valueStyle)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(NutrientStyle.color(nutrient).opacity(0.16))
                    Capsule()
                        .fill(barColor)
                        .frame(width: max(compact ? 3 : 5, proxy.size.width * min(max(fraction, 0), 1)))
                }
            }
            .frame(height: compact ? 5 : 7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .ninaAnimation(NinaMotion.fill, value: value)
    }

    /// The numbers in secondary; past a limit in the warm ink.
    private var valueStyle: AnyShapeStyle {
        nutrient.isLimit && over ? AnyShapeStyle(NinaColor.outsideInk) : AnyShapeStyle(HierarchicalShapeStyle.secondary)
    }

    /// "Protein, 96 of 125 g" (not "96 slash 125").
    private var spokenText: String {
        if nutrient == .sodium {
            return "Salt, \(Fmt.salt(fromSodium: value).replacingOccurrences(of: " g", with: "")) of \(Fmt.salt(fromSodium: target))"
        }
        let current = Fmt.nutrient(value, nutrient, showUnit: false)
        let goal = Fmt.nutrient(target, nutrient)
        return "\(nutrient.title), \(current) of \(goal)"
    }

    private var valueText: String {
        if nutrient == .sodium {
            return "\(Fmt.salt(fromSodium: value).replacingOccurrences(of: " g", with: "")) / \(Fmt.salt(fromSodium: target))"
        }
        let current = Fmt.nutrient(value, nutrient, showUnit: false)
        let goal = Fmt.nutrient(target, nutrient)
        return "\(current) / \(goal)"
    }
}

/// The food's emoji (its category's when it has none of its own) on a tile in the food's own
/// colour – a banana on yellow, an avocado on green (round 7: `NinaColor.foodTile`, NinaCore
/// `FoodTint`) – so foods are recognisable at a glance. It grows with the text size up to
/// 1.6 × `size` (`NinaBadge`), the emoji and the corner with it.
struct CategoryBadge: View {
    let category: FoodCategory
    let emoji: String?
    let size: CGFloat
    @ScaledMetric private var scaled: CGFloat

    init(category: FoodCategory, emoji: String? = nil, size: CGFloat = 36) {
        self.category = category
        self.emoji = emoji
        self.size = size
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    private var side: CGFloat { NinaBadge.side(size, scaled: scaled) }
    private var shown: String { emoji ?? category.emoji }

    var body: some View {
        Text(shown)
            .font(.system(size: side * NinaBadge.emojiRatio))
            .frame(width: side, height: side)
            .background(NinaColor.foodTile(emoji: shown, category: category),
                        in: .rect(cornerRadius: NinaRadius.badge(side), style: .continuous))
            .accessibilityLabel(category.title)
    }
}

/// An emoji that isn't a food's – a saved meal's or recipe's symbol, a row's emoji – on the inner
/// surface, the same size and growth as a food badge (`CategoryBadge`). Decorative.
struct SymbolBadge: View {
    let symbol: String
    let size: CGFloat
    @ScaledMetric private var scaled: CGFloat

    init(_ symbol: String, size: CGFloat = NinaBadge.row) {
        self.symbol = symbol
        self.size = size
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    private var side: CGFloat { NinaBadge.side(size, scaled: scaled) }

    var body: some View {
        Text(symbol)
            .font(.system(size: side * NinaBadge.symbolRatio))
            .frame(width: side, height: side)
            .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.badge(side), style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A small rounded label ("High protein", a tag, an active filter): the tint at 14 % (light) or
/// 22 % (dark), the text in `ink` (a token's ink colour) or else a darker shade of the tint in
/// light mode; selected = filled with white text (a deeper fill in dark mode, so white stays
/// readable). Round 6: statuses use `StatusPill`, filters `FilterChip`.
struct Chip: View {
    let text: String
    var symbol: String?
    var tint: Color = .secondary
    var isSelected = false
    /// The text colour on the pale background (default: the tint, darkened in light mode).
    var ink: Color? = nil
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(NinaFont.note.weight(.medium))
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .foregroundStyle(textColor)
        .background(background, in: .capsule)
    }

    private var background: Color {
        if isSelected { return colorScheme == .dark ? tint.mix(with: .black, by: 0.35) : tint }
        return tint.opacity(NinaColor.tintOpacity(colorScheme))
    }

    private var textColor: Color {
        if isSelected { return .white }
        if let ink { return ink }
        return colorScheme == .light ? tint.mix(with: .black, by: 0.4) : tint
    }
}

/// A big number with a label ("1,240 kcal eaten").
struct StatTile: View {
    let title: String
    let value: String
    var detail: String?
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(title)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            Text(value)
                .font(NinaFont.metricM)
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            if let detail {
                Text(detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// A content card with a title, the house style for Insights and Today (round 6: on `ninaCard()`,
/// radius 26; new code uses `NinaCard`).
struct CardSection<Content: View>: View {
    let title: String
    var symbol: String?
    var trailing: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            HStack {
                if let symbol {
                    Image(systemName: symbol)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(NinaColor.accent)
                }
                Text(title).font(NinaFont.cardTitle)
                Spacer()
                if let trailing {
                    Text(trailing).font(NinaFont.metricXS).foregroundStyle(.secondary)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaCard()
    }
}

/// Small pill-shaped highlight badges for foods.
struct HighlightBadges: View {
    let highlights: [FoodHighlight]

    var body: some View {
        if !highlights.isEmpty {
            HStack(spacing: 4) {
                ForEach(highlights.prefix(3), id: \.self) { highlight in
                    Chip(text: highlight.title, tint: tint(highlight), ink: ink(highlight))
                }
            }
        }
    }

    private func tint(_ highlight: FoodHighlight) -> Color {
        switch highlight {
        case .highProtein: NutrientStyle.color(.protein)
        case .highFiber: NutrientStyle.color(.fiber)
        case .light: NinaColor.accent
        case .lowSugar: NutrientStyle.color(.sugar)
        case .salty: NinaColor.outside
        }
    }

    private func ink(_ highlight: FoodHighlight) -> Color {
        switch highlight {
        case .highProtein: NutrientStyle.ink(.protein)
        case .highFiber: NutrientStyle.ink(.fiber)
        case .light: NinaColor.accentInk
        case .lowSugar: NutrientStyle.ink(.sugar)
        case .salty: NinaColor.outsideInk
        }
    }
}

extension View {
    /// Keeps forms and cards at a readable width on the Mac and iPad (`NinaSpace.formWidth`; the
    /// diary uses `NinaSpace.diaryWidth`).
    func readableWidth(_ width: CGFloat = NinaSpace.formWidth) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }
}
