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

    var body: some View {
        Button(action: action) {
            HStack(spacing: NinaSpace.xs + 2) {
                icon
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ForestStyle.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let subtitle = item.subtitle {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(ForestStyle.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, NinaSpace.m - 2)
            .padding(.vertical, NinaSpace.xs)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(WatchStyle.fill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .handGestureShortcut(.primaryAction, isEnabled: doubleTapEnabled)
        .id(item.id)
        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.push(from: .bottom))
        .accessibilityLabel("Up next: \(item.spoken)")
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
