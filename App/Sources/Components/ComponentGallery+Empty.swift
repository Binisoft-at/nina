import SwiftUI
import NinaCore

// The gallery's empty states (round 7, `-DemoScreen gallery:empty`): `NinaEmptyState` as Meals &
// Recipes, a Foods search and Nutrition show it – food-tile art or a symbol, a title, one
// sentence, the primary action and a link. Buttons do nothing here.

struct GalleryEmpty: View {
    var body: some View {
        GalleryCard("NinaEmptyState · food tiles, primary + link") {
            NinaEmptyState("Save a meal from Today",
                           message: "Select the entries of a meal on Today, then tap Save as Meal – next time it's one tap.",
                           art: .foods(["🥣", "🍌", "🥛"]),
                           primary: NinaEmptyAction("Open Today", symbol: "fork.knife") {},
                           secondary: NinaEmptyAction("New Meal", symbol: "plus") {})
        }
        GalleryCard("Search · nothing found") {
            NinaEmptyState("No “Kaiserschmarrn” yet", message: "Add it with the values from its label, or scan its barcode.",
                           art: .foods(["🔍", "🥫", "🧾"]),
                           primary: NinaEmptyAction("Add “Kaiserschmarrn” as Your Food", symbol: "plus") {},
                           secondary: NinaEmptyAction("Scan Barcode", symbol: "barcode.viewfinder") {})
        }
        GalleryCard("Symbol art · one action") {
            NinaEmptyState("Nothing logged in this period",
                           message: "Insights fill up as you log. Importing your history from another app works too.",
                           art: .symbol("chart.bar.xaxis"),
                           primary: NinaEmptyAction("Log Food", symbol: "plus") {})
        }
        GalleryCard("NinaEmptyArtView · every food tint", spacing: NinaSpace.s) {
            // Side by side where they fit, else stacked: the row was wider than an iPhone and
            // widened the whole page.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NinaSpace.l) { tintClusters }
                VStack(spacing: NinaSpace.l) { tintClusters }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var tintClusters: some View {
        NinaEmptyArtView(art: .foods(FoodTint.allCases.prefix(3).map(\.sample)))
        NinaEmptyArtView(art: .foods(FoodTint.allCases.dropFirst(3).prefix(3).map(\.sample)))
        NinaEmptyArtView(art: .foods(FoodTint.allCases.dropFirst(6).prefix(3).map(\.sample)))
    }
}
