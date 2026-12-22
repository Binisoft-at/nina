import Foundation

/// The soft colour of a food's badge tile, echoing the food itself: a banana sits on yellow, an
/// avocado on green, blueberries on blue (round 7). The app turns a tint into a colour with
/// `NinaColor.foodTile(_:)` (Shared/UI/NinaTheme+Food.swift: light, dark and Increase Contrast
/// values); this file only decides which tint a food gets, so lists stay calm and scannable.
///
/// The emoji decides (`FoodEmoji` picks it from the name, or the person chose one); an emoji the
/// table doesn't know falls back to the food group's tint.
public enum FoodTint: String, CaseIterable, Codable, Sendable, Identifiable {
    case cream, yellow, orange, red, pink, green, leaf, blue, purple, brown, grey

    public var id: String { rawValue }

    /// The tint for a food: its emoji's, else its group's.
    public static func `for`(emoji: String?, category: FoodCategory) -> FoodTint {
        if let emoji, let known = known(emoji) { return known }
        return category.tint
    }

    /// A food that shows the tint (the gallery, the empty states' art): 🥛 cream, 🍌 yellow ….
    public var sample: String {
        FoodTint.rows.first { $0.tint == self }?.emojis.first ?? "🍽"
    }

    /// The table's tint for an emoji, nil when it isn't in the table. Variation selectors (the
    /// U+FE0F of "🌶️") don't matter.
    public static func known(_ emoji: String) -> FoodTint? {
        table[key(emoji)]
    }

    /// The emoji without variation selectors and surrounding spaces.
    static func key(_ emoji: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in emoji.unicodeScalars where scalar != "\u{FE0F}" && scalar != "\u{FE0E}" && scalar != " " {
            scalars.append(scalar)
        }
        return String(scalars)
    }

    /// Every food emoji Nina picks (`FoodEmoji`, the groups' emojis) and the common ones people
    /// choose for their own foods and meals.
    static let rows: [(tint: FoodTint, emojis: [String])] = [
        (.cream, ["🥛", "🍼", "🧀", "🥚", "🍚", "🍙", "🥣", "🫓", "🧄", "🧅", "🫚", "🥟", "🥡", "🍦", "🍶",
                  "🫙", "🥥"]),
        (.yellow, ["🍌", "🍋", "🌽", "🧈", "🍍", "🍳", "🥞", "🧇", "🍟", "🍝", "🌮", "🌯", "🫔", "🍮", "🍿",
                   "🫕", "🍺", "🍻", "🥂", "🥠"]),
        (.orange, ["🍊", "🥕", "🍑", "🍠", "🥭", "🎃", "🍗", "🌭", "🍔", "🍕", "🥐", "🍜", "🍛", "🍲", "🥘",
                   "🍱", "🍣", "🍤", "🥧", "🍯", "🧃", "🍹", "🥃"]),
        (.red, ["🍎", "🍓", "🍅", "🌶", "🍒", "🍉", "🥓", "🦞", "🦀", "🥫", "🥤"]),
        (.pink, ["🍬", "🍭", "🍰", "🎂", "🧁", "🍨", "🍡", "🍥", "🦐", "🦑", "🐙"]),
        (.green, ["🥑", "🥦", "🥒", "🥬", "🥝", "🍏", "🫑", "🥗", "🍵", "🧉", "🍾"]),
        (.leaf, ["🍐", "🍈", "🫒", "🫛", "🌱", "🌿", "🍃", "☘", "🍀", "🍋‍🟩"]),
        (.blue, ["🫐", "🐟", "🐠", "🐡", "💧", "🧊", "🫗", "🍧", "🍸"]),
        (.purple, ["🍇", "🍆", "🍷"]),
        (.brown, ["🥩", "🍖", "🍫", "☕", "🥜", "🍞", "🥖", "🥨", "🥯", "🫘", "🌰", "🥔", "🍄", "🍄‍🟫", "🍪",
                  "🍩", "🥮", "🍘", "🍢", "🥪", "🥙", "🧆", "🧋", "🫖"]),
        (.grey, ["🍽", "🧂", "🦪", "💊", "🥄", "🍴"]),
    ]

    /// `rows` by emoji (each emoji is in one row only – a test checks it).
    static let table: [String: FoodTint] = {
        var map: [String: FoodTint] = [:]
        for row in rows {
            for emoji in row.emojis { map[key(emoji)] = row.tint }
        }
        return map
    }()
}

extension FoodCategory {
    /// The group's tint, for an emoji the table doesn't know.
    public var tint: FoodTint {
        switch self {
        case .fruit: .red
        case .vegetables: .green
        case .legumes: .brown
        case .grains: .yellow
        case .bread: .brown
        case .cereals: .cream
        case .dairy, .cheese, .eggs: .cream
        case .meat: .brown
        case .poultry, .sausages: .orange
        case .fish: .blue
        case .plantProtein, .fats, .spices: .leaf
        case .nuts: .brown
        case .sweets: .pink
        case .snacks: .orange
        case .beverages: .orange
        case .alcohol: .purple
        case .condiments: .cream
        case .dishes, .fastFood: .orange
        case .other: .grey
        }
    }
}
