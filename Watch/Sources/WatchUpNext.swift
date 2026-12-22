import SwiftUI
import NinaCore

/// Today's "Up next" (round 7): one capsule under the rings with the day's next thing – "Dinner ·
/// Eaten as planned?", "Breakfast – your usual", "Tennis day?", "Add a glass of water". A tap (or
/// a double tap of thumb and finger, on the Today page) does it; the next one slides in.
struct WatchUpNext: View {
    let item: NextUp.Item
    /// The double tap does it too (only while Today is on screen).
    let doubleTapEnabled: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Half the 44 pt minimum: a capsule on one line; a planned dinner's two lines ("Dinner ·
    /// Salmon, baked" / "+ 2 more · 577 kcal") keep clear of the corners.
    private static let corner: CGFloat = 22

    var body: some View {
        Button(action: action) {
            HStack(spacing: NinaSpace.xs + 2) {
                icon
                VStack(alignment: .leading, spacing: 0) {
                    // Narrowed only for a long title ("Afternoon snack – your usual"): the box
                    // takes its whole height (below), so a short one is never squeezed smaller
                    // than its subtitle.
                    Text(item.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ForestStyle.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let subtitle {
                        // Whole on two lines, never cut after the first food: "+ 2 more" and the
                        // kcal are what say it's the whole meal.
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(ForestStyle.secondary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, NinaSpace.m - 2)
            .padding(.vertical, NinaSpace.xs)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            // Its whole height, whatever the page offers: offered less (the rings took half the
            // page), the text spilt out over the box's edges and the title shrank.
            .fixedSize(horizontal: false, vertical: true)
            .background(WatchStyle.fill, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .handGestureShortcut(.primaryAction, isEnabled: doubleTapEnabled)
        .id(item.id)
        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.push(from: .bottom))
        .accessibilityLabel("Up next: \(item.spoken)")
    }

    /// At the accessibility sizes a planned meal leaves its meal's name to the emoji ("Salmon,
    /// baked + 2 more · 577 kcal"): two lines, not three, and the rings keep their room.
    private var subtitle: String? {
        let forms = item.subtitleForms
        guard typeSize.isAccessibilitySize, forms.count > 1 else { return forms.first }
        return forms[1]
    }

    /// The food's or meal's emoji when it has one, else the action's symbol in lime.
    @ViewBuilder
    private var icon: some View {
        if let emoji = item.emoji, !emoji.isEmpty {
            Text(emoji)
                .font(.body)
                .frame(width: 24)
                .accessibilityHidden(true)
        } else {
            Image(systemName: item.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(item.kind == .water ? NinaColor.water : ForestStyle.brand)
                .frame(width: 24)
                .accessibilityHidden(true)
        }
    }
}
