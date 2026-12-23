import SwiftUI
import NinaCore

// The gallery's "Your meals" tiles (round 9, `-DemoScreen gallery:tiles`): `SavedMealTile` at the
// log sheet's width with a one-line, a two-line and an over-long German name, the three detail
// variants (`SavedMealCardText.details`, the longest that fits), a meal without an emoji of its
// own (its foods' badges), and `SavedMealRow` (one saved meal, the accessibility sizes). Every
// tile must hold its text, all as tall as each other. Taps do nothing here.

struct GalleryTiles: View {
    @ScaledMetric(relativeTo: .subheadline) private var scaledWidth: CGFloat = 164
    @ScaledMetric(relativeTo: .subheadline) private var minHeight: CGFloat = 112

    /// As in the log sheet: grows with the text, at most 260 pt.
    private var width: CGFloat { min(scaledWidth, 260) }

    private var mealDetail: [String] {
        SavedMealCardText.details(energy: Fmt.energy(456), foodCount: 3, servingText: nil, grams: nil)
    }

    private var recipeDetail: [String] {
        SavedMealCardText.details(energy: Fmt.energy(315), foodCount: nil, servingText: "1 serving (350 g)",
                                  grams: Fmt.grams(350))
    }

    private var oatBadges: [SavedMealBadges.Badge] {
        [
            SavedMealBadges.Badge(id: "oats", category: .cereals, emoji: "🥣"),
            SavedMealBadges.Badge(id: "topfen", category: .dairy, emoji: "🥛"),
            SavedMealBadges.Badge(id: "berries", category: .fruit, emoji: "🫐"),
        ]
    }

    var body: some View {
        GalleryCard("SavedMealTile · 1-line, 2-line and over-long names", spacing: NinaSpace.s) {
            strip {
                tile("Skyr bowl", symbol: "🥣", detail: mealDetail)
                tile("Avocado toast with egg", symbol: "🥑", detail: mealDetail)
                tile("Vollkornweckerl mit Kürbiskernaufstrich und Paradeisern", symbol: "🥪", detail: mealDetail)
            }
            GalleryCaption("The name reserves two lines, so every tile is as tall as the others.")
        }
        GalleryCard("Detail · the longest that fits, never cut", spacing: NinaSpace.s) {
            strip {
                tile("Chili sin carne", symbol: "🌶️", detail: recipeDetail, width: 210)
                tile("Chili sin carne", symbol: "🌶️", detail: recipeDetail, width: width)
                tile("Chili sin carne", symbol: "🌶️", detail: recipeDetail, width: 118)
            }
            GalleryCaption(recipeDetail.joined(separator: "  ·  "))
        }
        GalleryCard("No emoji of its own · the foods' badges", spacing: NinaSpace.s) {
            strip {
                SavedMealTile(name: "Haferflocken mit Topfen und Beeren", symbol: "🍱", badges: oatBadges,
                              detail: mealDetail, width: width, minHeight: minHeight, log: {}, adjust: {})
                tile("Linsensalat mit Feta", symbol: "🥗", detail: mealDetail)
            }
        }
        GalleryCard("SavedMealRow · one saved meal, large text", spacing: NinaSpace.s) {
            VStack(spacing: 0) {
                SavedMealRow(name: "Usual breakfast", symbol: "🥣", detail: mealDetail.first ?? "", log: {}, adjust: {})
                Divider()
                SavedMealRow(name: "Haferflocken mit Topfen und Beeren", symbol: "🍱", badges: oatBadges,
                             detail: mealDetail.first ?? "", log: {}, adjust: {})
            }
            .padding(.horizontal, NinaSpace.m)
            .background(SavedMealTile.tileFill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
            .padding(NinaSpace.s)
            .background(surface, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        }
    }

    /// The log sheet's background behind the tiles (they are cards of their own on it).
    private var surface: Color {
        #if os(macOS)
        return NinaColor.card
        #else
        return NinaColor.screen
        #endif
    }

    private func strip<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: NinaSpace.s + 2) {
                content()
            }
            .padding(.vertical, NinaSpace.s)
        }
        .contentMargins(.horizontal, NinaSpace.s, for: .scrollContent)
        .background(surface, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    private func tile(_ name: String, symbol: String, detail: [String], width: CGFloat? = nil) -> some View {
        SavedMealTile(name: name, symbol: symbol, detail: detail, width: width ?? self.width, minHeight: minHeight,
                      log: {}, adjust: {})
    }
}
