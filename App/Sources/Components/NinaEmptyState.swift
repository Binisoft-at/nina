import SwiftUI
import NinaCore

// Empty states (round 7): one component everywhere a list or a page has nothing to show yet –
// a little art, a title that says what's missing, one sentence that teaches, one action (and a
// quiet second one). Built on ContentUnavailableView: it centres itself, grows with the text and
// reads well with VoiceOver (the title is a header, the art is hidden).
//
//     NinaEmptyState("Save a meal from Today", message: "…", art: .foods(["🥣", "🍌", "🥛"]),
//                    primary: NinaEmptyAction("Open Today", symbol: "fork.knife") { … },
//                    secondary: NinaEmptyAction("New Meal") { … })
//     NinaEmptyState("Nothing matches", message: "Try fewer filters.", art: .symbol("line.3.horizontal.decrease.circle"))
//
// In a List, put it in `.overlay` (it sits on the list's own background); inside a List row use
// `.listRowBackground(Color.clear)`. The Mac draws the same view natively.

/// What an empty state shows above its title.
enum NinaEmptyArt {
    /// Up to three overlapping food tiles: the emojis, each on its own tint (`NinaColor.foodTile`).
    case foods([String])
    /// An SF Symbol in the accent.
    case symbol(String)

    /// 🥑 🍌 🫐 – the default cluster.
    static let food = NinaEmptyArt.foods(["🥑", "🍌", "🫐"])
}

/// One button of an empty state.
struct NinaEmptyAction {
    let title: String
    let symbol: String?
    let action: () -> Void

    init(_ title: String, symbol: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }
}

/// The empty state: art, title, one teaching sentence, the primary action (`ninaPrimaryAction`)
/// and an optional second one as a link (`ninaLink`).
struct NinaEmptyState: View {
    let title: String
    let message: String
    let art: NinaEmptyArt
    let primary: NinaEmptyAction?
    let secondary: NinaEmptyAction?

    init(_ title: String, message: String, art: NinaEmptyArt = .food, primary: NinaEmptyAction? = nil,
         secondary: NinaEmptyAction? = nil) {
        self.title = title
        self.message = message
        self.art = art
        self.primary = primary
        self.secondary = secondary
    }

    var body: some View {
        ContentUnavailableView {
            VStack(spacing: NinaSpace.l) {
                NinaEmptyArtView(art: art)
                Text(title)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
            }
        } description: {
            Text(message)
        } actions: {
            actions
        }
    }

    @ViewBuilder
    private var actions: some View {
        if let primary {
            Button(action: primary.action) {
                NinaButtonLabel(primary.title, symbol: primary.symbol)
            }
            .ninaPrimaryAction()
        }
        if let secondary {
            secondaryButton(secondary)
                .ninaLink()
        }
    }

    @ViewBuilder
    private func secondaryButton(_ secondary: NinaEmptyAction) -> some View {
        if let symbol = secondary.symbol {
            Button(secondary.title, systemImage: symbol, action: secondary.action)
        } else {
            Button(secondary.title, action: secondary.action)
        }
    }
}

/// The art: three food tiles leaning against each other (the middle one raised and in front), or
/// a symbol. Grows with the text size; decorative.
struct NinaEmptyArtView: View {
    let art: NinaEmptyArt
    @ScaledMetric(relativeTo: .title) private var side: CGFloat = 52

    init(art: NinaEmptyArt) {
        self.art = art
    }

    var body: some View {
        content
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch art {
        case .foods(let emojis):
            cluster(Array(emojis.prefix(3)))
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: side * 0.8))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(NinaColor.accent)
        }
    }

    private func cluster(_ emojis: [String]) -> some View {
        HStack(spacing: -side * 0.22) {
            ForEach(emojis.indices, id: \.self) { (index: Int) in
                tile(emojis[index], index: index, count: emojis.count)
            }
        }
        .padding(.top, side * 0.12)
    }

    /// One tile on a ring in the screen's colour, so the overlaps stay clean.
    private func tile(_ emoji: String, index: Int, count: Int) -> some View {
        let middle = Double(count - 1) / 2
        let isMiddle = count == 3 && index == 1
        return Text(emoji)
            .font(.system(size: side * NinaBadge.emojiRatio))
            .frame(width: side, height: side)
            .background(NinaColor.foodTile(FoodTint.for(emoji: emoji, category: .other)),
                        in: .rect(cornerRadius: NinaRadius.badge(side), style: .continuous))
            .padding(3)
            .background(NinaColor.screen, in: .rect(cornerRadius: NinaRadius.badge(side + 6), style: .continuous))
            .rotationEffect(.degrees((Double(index) - middle) * 9))
            .offset(y: isMiddle ? -side * 0.12 : 0)
            .zIndex(isMiddle ? 1 : 0)
    }
}
