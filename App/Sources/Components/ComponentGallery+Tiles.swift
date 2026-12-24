import SwiftUI
import NinaCore

// The gallery's "Your meals" tiles (round 9): `-DemoScreen gallery:tiles` – `SavedMealTile` at the
// log sheet's width with a one-line, a two-line and an over-long German name and the three detail
// variants (`SavedMealCardText.details`, the longest that fits); `gallery:tileRows` – `SavedMealRow`
// (one saved meal) and the strip with a meal without an emoji of its own (its foods' badges), so
// each fits one iPhone screen. Every tile must hold its text, all as tall as each other. The names
// and details are side by side, not in a strip, so the screenshot shows every one of them; at the
// accessibility sizes both pages show rows, as the log sheet does. Taps do nothing here.

struct GalleryTiles: View {
    /// Which half: the tiles (`gallery:tiles`) or the row and the strip (`gallery:tileRows`).
    enum Page {
        case tiles, rows
    }

    let page: Page

    init(page: Page = .tiles) {
        self.page = page
    }

    @ScaledMetric(relativeTo: .subheadline) private var scaledWidth: CGFloat = 164
    @ScaledMetric(relativeTo: .subheadline) private var minHeight: CGFloat = 112
    @Environment(\.dynamicTypeSize) private var typeSize

    /// As in the log sheet: grows with the text, at most 260 pt.
    private var width: CGFloat { min(scaledWidth, 260) }

    private static let longName = "Vollkornweckerl mit Kürbiskernaufstrich und Paradeisern"

    private var mealDetail: [String] {
        SavedMealCardText.details(energy: Fmt.energy(456), foodCount: 3, servingText: nil, grams: nil)
    }

    /// The portion without its weight, as documented: the weight is added once.
    private var recipeDetail: [String] {
        SavedMealCardText.details(energy: Fmt.energy(315), foodCount: nil, servingText: "1 serving",
                                  grams: Fmt.grams(350))
    }

    private var oatBadges: [SavedMealBadges.Badge] {
        [
            SavedMealBadges.Badge(id: "oats", category: .cereals, emoji: "🥣"),
            SavedMealBadges.Badge(id: "topfen", category: .dairy, emoji: "🥛"),
            SavedMealBadges.Badge(id: "berries", category: .fruit, emoji: "🫐"),
        ]
    }

    /// Two tiles a row, each as wide as half the card (about the log sheet's 164 pt).
    private var twoColumns: [GridItem] {
        [GridItem(.flexible(), spacing: NinaSpace.s + 2, alignment: .top), GridItem(.flexible(), alignment: .top)]
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            // As the log sheet does at these sizes: rows, not tiles that would cut their text.
            GalleryCard("SavedMealRow · the accessibility sizes (rows, not tiles)", spacing: NinaSpace.s) {
                rows {
                    SavedMealRow(name: Self.longName, symbol: "🥪", detail: mealDetail, log: {}, adjust: {})
                    Divider()
                    SavedMealRow(name: "Chili sin carne", symbol: "🌶️", detail: recipeDetail, log: {}, adjust: {})
                    Divider()
                    SavedMealRow(name: "Haferflocken mit Topfen und Beeren", symbol: "🍱", badges: oatBadges,
                                 detail: mealDetail, log: {}, adjust: {})
                }
            }
        } else if page == .tiles {
            GalleryCard("SavedMealTile · over-long, 1-line and 2-line names", spacing: NinaSpace.s) {
                panel {
                    LazyVGrid(columns: twoColumns, alignment: .leading, spacing: NinaSpace.s + 2) {
                        tile(Self.longName, symbol: "🥪", detail: mealDetail, width: nil)
                        tile("Skyr bowl", symbol: "🥣", detail: mealDetail, width: nil)
                        tile("Avocado toast with egg", symbol: "🥑", detail: mealDetail, width: nil)
                        tile("Linsensalat mit Feta", symbol: "🥗", detail: mealDetail, width: nil)
                    }
                }
                GalleryCaption("The name reserves two lines, so every tile is as tall as the others.")
            }
            GalleryCard("Detail · the longest that fits, never cut", spacing: NinaSpace.s) {
                panel {
                    VStack(alignment: .leading, spacing: NinaSpace.s + 2) {
                        tile("Chili sin carne", symbol: "🌶️", detail: recipeDetail, width: 210)
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: NinaSpace.s + 2) { narrowRecipeTiles }
                            VStack(alignment: .leading, spacing: NinaSpace.s + 2) { narrowRecipeTiles }
                        }
                    }
                }
                // One variant a line: they use "·" inside.
                GalleryCaption(recipeDetail.joined(separator: "\n"))
            }
        } else {
            // The log sheet shows a row only for its one saved meal: each variant on a card of its own.
            GalleryCard("SavedMealRow · one saved meal, large text", spacing: NinaSpace.s) {
                rows {
                    SavedMealRow(name: "Usual breakfast", symbol: "🥣", detail: mealDetail, log: {}, adjust: {})
                }
                rows {
                    SavedMealRow(name: "Haferflocken mit Topfen und Beeren", symbol: "🍱", badges: oatBadges,
                                 detail: mealDetail, log: {}, adjust: {})
                }
                GalleryCaption("A meal's own symbol, or its foods' badges")
            }
            GalleryCard("The strip · no emoji of its own (the foods' badges), the next tile peeking", spacing: NinaSpace.s) {
                strip {
                    SavedMealTile(name: "Haferflocken mit Topfen und Beeren", symbol: "🍱", badges: oatBadges,
                                  detail: mealDetail, width: width, minHeight: minHeight, log: {}, adjust: {})
                    tile("Linsensalat mit Feta", symbol: "🥗", detail: mealDetail, width: width)
                    tile("Skyr bowl", symbol: "🥣", detail: mealDetail, width: width)
                }
            }
        }
    }

    /// The recipe at the log sheet's width and at 118 pt (only "315 kcal" fits there).
    @ViewBuilder
    private var narrowRecipeTiles: some View {
        tile("Chili sin carne", symbol: "🌶️", detail: recipeDetail, width: width)
        tile("Chili sin carne", symbol: "🌶️", detail: recipeDetail, width: 118)
    }

    /// The log sheet's background behind the tiles (they are cards of their own on it).
    private var surface: Color {
        #if os(macOS)
        return NinaColor.card
        #else
        return NinaColor.screen
        #endif
    }

    /// Tiles on the sheet's background, without scrolling.
    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(NinaSpace.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(surface, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    /// Rows on a card, on the sheet's background (as the log sheet's "Your meals" section).
    private func rows<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        // A List's row insets: air above and below each row and around the dividers.
        VStack(spacing: NinaSpace.s) {
            content()
        }
        .padding(.horizontal, NinaSpace.m)
        .padding(.vertical, NinaSpace.s)
        .background(SavedMealTile.tileFill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .padding(NinaSpace.s)
        .background(surface, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    /// The log sheet's strip: one row of tiles that scrolls sideways.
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

    /// `width` nil: as wide as its grid column.
    private func tile(_ name: String, symbol: String, detail: [String], width: CGFloat?) -> some View {
        SavedMealTile(name: name, symbol: symbol, detail: detail, width: width, minHeight: minHeight,
                      log: {}, adjust: {})
    }
}
