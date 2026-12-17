import SwiftUI
import BinisoftKit
import NinaCore

// Parts of the log sheet (FoodSearchView): where its context bar sits, and one understood line of
// a quick add.

/// Puts the log sheet's context bar on top of the list: iPhone and iPad a `safeAreaBar` (the list
/// scrolls under it with the soft scroll edge, under the search field's drawer); the Mac an inset
/// on the bar material with a hairline.
struct LogContextBarPlacement<Bar: View>: ViewModifier {
    let bar: Bar

    func body(content: Content) -> some View {
        #if os(macOS)
        content.safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                bar
                Divider()
            }
            .background(.bar)
        }
        #else
        content.safeAreaBar(edge: .top) { bar }
        #endif
    }
}

/// One understood line of a quick add: the food it matched (tap for alternatives), its amount as a
/// chip – "≈ 1 serving · guessed" when Nina guessed it – and its kcal.
struct QuickMatchRow: View {
    @Binding var match: QuickMatch
    let language: FoodLanguage
    /// A line that found nothing: search for its words instead.
    let onSearch: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Menu {
            menuContent
        } label: {
            label
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel(spoken)
        .accessibilityHint(match.food == nil ? "" : "Shows other foods it could be")
    }

    @ViewBuilder
    private var menuContent: some View {
        if let food = match.food {
            Section("Matched") {
                Text(food.displayName(language))
            }
        }
        if !match.alternatives.isEmpty {
            Section("Use instead") {
                ForEach(match.alternatives) { alternative in
                    Button(alternative.displayName(language)) { choose(alternative) }
                }
            }
        }
        if match.food == nil, !match.item.isEnergyOnly, !match.item.query.isEmpty {
            Button("Search for \u{201C}\(match.item.query)\u{201D}", systemImage: "magnifyingglass") {
                onSearch(match.item.query)
            }
        }
    }

    private var label: some View {
        HStack(alignment: .center, spacing: NinaSpace.m) {
            badge
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                if typeSize.isAccessibilitySize {
                    title
                    energy
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                        title
                        Spacer(minLength: NinaSpace.s)
                        energy
                    }
                }
                amountLine
            }
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private var badge: some View {
        if let food = match.food {
            CategoryBadge(category: food.category, emoji: food.emoji, size: 36)
                .accessibilityHidden(true)
        } else {
            Image(systemName: match.item.isEnergyOnly ? "bolt.circle.fill" : "questionmark.circle")
                .font(.title2)
                .foregroundStyle(match.item.isEnergyOnly ? NinaColor.outside : Color.secondary)
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
        }
    }

    private var title: some View {
        Text(lineTitle)
            .font(NinaFont.row)
            .foregroundStyle(match.isResolved ? Color.primary : Color.secondary)
            .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var energy: some View {
        if match.isResolved {
            MetricText(value: Fmt.energy(match.nutrients.energy, showUnit: false), unit: "kcal", font: NinaFont.metricS)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// The amount as a chip ("150 g", "≈ 1 serving" + "guessed") and the typed words it came from
    /// ("from “150 g chicken”", one line), or the typed words of a line Nina didn't find.
    @ViewBuilder
    private var amountLine: some View {
        if let amount = match.amountText {
            NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.xs) {
                HStack(spacing: NinaSpace.xs) {
                    Text(match.amountIsGuess ? "\u{2248} \(Fmt.amount(amount))" : Fmt.amount(amount))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, NinaSpace.s + 2)
                .padding(.vertical, NinaSpace.xs)
                .background(Color.secondary.opacity(0.12), in: .capsule)
                if match.amountIsGuess {
                    Label("guessed – tap to check, or type it", systemImage: "exclamationmark.circle")
                        .font(NinaFont.note.weight(.semibold))
                        .foregroundStyle(NinaColor.outsideInk)
                }
                Text("from \u{201C}\(match.item.original)\u{201D}")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // The chip's own vertical padding, so the words sit level with it.
                    .padding(.vertical, NinaSpace.xs)
            }
        } else {
            Text(match.item.original)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private var lineTitle: String {
        if match.item.isEnergyOnly { return match.item.query.isEmpty ? "Quick entry" : match.item.query.capitalized }
        return match.food?.displayName(language) ?? "\u{201C}\(match.item.query)\u{201D} – not found"
    }

    /// "Chicken breast, 150 g, 248 kilocalories, from “150 g chicken”" (and "amount guessed").
    private var spoken: String {
        var parts = [lineTitle]
        if let amount = match.amountText { parts.append(Fmt.amount(amount)) }
        if match.isResolved { parts.append("\(Fmt.energy(match.nutrients.energy, showUnit: false)) kilocalories") }
        if match.amountIsGuess { parts.append("amount guessed") }
        parts.append("from \u{201C}\(match.item.original)\u{201D}")
        return parts.joined(separator: ", ")
    }

    private func choose(_ food: FoodRecord) {
        var alternatives = match.alternatives.filter { $0.ref != food.ref }
        if let current = match.food { alternatives.insert(current, at: 0) }
        match = QuickMatch(item: match.item, food: food, alternatives: alternatives,
                           amount: QuickParser.amount(for: match.item, food: food), language: match.language)
    }
}

/// A saved meal in the log sheet's "Your meals" strip: a card of its own on the sheet's background
/// (its emoji, the name on up to two lines, "456 kcal · 3 foods" and ⊕). The whole card is one
/// button that logs it, with press physics; the ⊕ turns into ✓ for a second after the tap. Touch
/// and hold (right-click) for "Adjust & Log…".
struct SavedMealTile: View {
    let name: String
    let symbol: String
    let detail: String
    let width: CGFloat
    let height: CGFloat
    let log: () -> Void
    let adjust: () -> Void

    /// Taps so far: each one restarts the ✓'s second.
    @State private var taps = 0
    @State private var confirmed = false
    /// The emoji's badge grows with the emoji, so large text doesn't cut it off.
    @ScaledMetric(relativeTo: .title3) private var badge: CGFloat = 32

    var body: some View {
        Button {
            log()
            confirmed = true
            taps += 1
        } label: {
            face
        }
        .ninaPressable(.tile, plainOnMac: true)
        .accessibilityLabel("\(name), \(detail)")
        .accessibilityHint("Logs it. Touch and hold to adjust the amounts first.")
        .contextMenu {
            Button("Adjust & Log…", systemImage: "slider.horizontal.3", action: adjust)
            Button("Log", systemImage: "plus", action: log)
        }
        .task(id: taps) {
            guard taps > 0 else { return }
            try? await Task.sleep(for: RowAddSymbol.confirmation)
            guard !Task.isCancelled else { return }
            confirmed = false
        }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .top, spacing: 0) {
                Text(symbol)
                    .font(.title3)
                    .frame(width: badge, height: badge)
                    .background(Self.badgeFill, in: .rect(cornerRadius: NinaRadius.badge(badge), style: .continuous))
                Spacer(minLength: NinaSpace.xs)
                RowAddSymbol(confirmed: confirmed)
            }
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(detail)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(NinaSpace.s + 2)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(Self.tileFill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .contentShape(.rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    // iPhone and iPad: a card on the sheet's grey. The Mac's sheet is white, so there the tile is
    // the inner grey with a white badge.
    #if os(macOS)
    private static var tileFill: Color { NinaColor.inner }
    private static var badgeFill: Color { NinaColor.card }
    #else
    private static var tileFill: Color { NinaColor.card }
    private static var badgeFill: Color { NinaColor.inner }
    #endif
}
