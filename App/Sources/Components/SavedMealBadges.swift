import SwiftUI
import NinaCore

/// Up to three of a saved meal's foods' badges, overlapping by a third, each on a ring in the
/// surface colour behind it; the overlap grows with the badges (text size). Meals & Recipes' rows
/// and – round 9 – the log sheet's "Your meals" tiles and rows of a meal without an emoji of its
/// own. Decorative: the name next to it says what it is.
struct SavedMealBadges: View {
    /// One food's badge: its category and emoji.
    struct Badge: Identifiable, Hashable {
        let id: String
        let category: FoodCategory
        let emoji: String

        init(id: String, category: FoodCategory, emoji: String) {
            self.id = id
            self.category = category
            self.emoji = emoji
        }

        /// A saved meal's food: its own emoji, else its category's.
        init(item: RecipeItem) {
            self.init(id: item.uuid.uuidString, category: item.foodCategory,
                      emoji: FoodEmoji.emoji(for: [item.name], category: item.foodCategory))
        }
    }

    let badges: [Badge]
    let size: CGFloat
    /// The ring around each badge: the colour of the surface the badges sit on.
    let ring: Color
    @ScaledMetric private var scaled: CGFloat

    static let size: CGFloat = 36

    init(badges: [Badge], size: CGFloat = SavedMealBadges.size, ring: Color = NinaColor.card) {
        self.badges = badges
        self.size = size
        self.ring = ring
        _scaled = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    /// A saved meal's foods (the caller passes at most three).
    init(items: [RecipeItem], size: CGFloat = SavedMealBadges.size, ring: Color = NinaColor.card) {
        self.init(badges: items.map(Badge.init(item:)), size: size, ring: ring)
    }

    private var side: CGFloat { NinaBadge.side(size, scaled: scaled) }

    var body: some View {
        HStack(spacing: -side / 3) {
            ForEach(badges) { (badge: Badge) in
                CategoryBadge(category: badge.category, emoji: badge.emoji, size: size)
                    .padding(2)
                    .background(ring, in: .rect(cornerRadius: NinaRadius.badge(side + 4), style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }
}
