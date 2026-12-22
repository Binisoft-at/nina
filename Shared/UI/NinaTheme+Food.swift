import SwiftUI
import NinaCore

// Food tiles (round 7): the soft square behind a food's emoji echoes the food – a banana on
// yellow, an avocado on green, blueberries on blue – instead of one hue per food group (which
// painted every fruit pink). NinaCore `FoodTint` picks the tint from the emoji; this file holds
// its colours. Compiled into every target (Shared/UI), so the watch and widgets can use it too.
//
//     CategoryBadge(category: .fruit, emoji: "🍌")                         // uses it
//     .background(NinaColor.foodTile(FoodTint.for(emoji: "🍌", category: .fruit)), in: shape)
//
// Rules: a tile is a surface for an emoji, never a background for text. The values are the tint
// at about a quarter strength over the card, made opaque, so overlapping tiles (a saved meal's
// foods) don't show through each other; Increase Contrast makes them a step stronger.

extension NinaPalette {
    // Food tiles: light, dark, Increase Contrast light / dark. The dark values are blended over the
    // card they sit on: Unison's navy (#1B2438) on iPhone and iPad, #1C1C1E on the Mac and the watch.
    #if os(iOS)
    static let tileCream = NinaHex(light: 0xF4E9D2, dark: 0x5F5C58, lightHC: 0xF0E1C3, darkHC: 0x7B7468)
    static let tileYellow = NinaHex(light: 0xFBEBBD, dark: 0x5B5436, lightHC: 0xF9E3A0, darkHC: 0x796B3A)
    static let tileOrange = NinaHex(light: 0xFCE2CD, dark: 0x5B453A, lightHC: 0xFAD3B1, darkHC: 0x795540)
    static let tileRed = NinaHex(light: 0xF9D9D7, dark: 0x573240, lightHC: 0xF6C1BE, darkHC: 0x733A46)
    static let tilePink = NinaHex(light: 0xFADEEA, dark: 0x583858, lightHC: 0xF7C8DC, darkHC: 0x75436A)
    static let tileGreen = NinaHex(light: 0xD2EAD7, dark: 0x274C44, lightHC: 0xB8DEC0, darkHC: 0x2D604C)
    static let tileLeaf = NinaHex(light: 0xE1EFC9, dark: 0x41563E, lightHC: 0xD3E7AF, darkHC: 0x536E44)
    static let tileBlue = NinaHex(light: 0xD7E6FA, dark: 0x2A4772, lightHC: 0xBED7F6, darkHC: 0x30578E)
    static let tilePurple = NinaHex(light: 0xE7DEF7, dark: 0x413A6E, lightHC: 0xD8C9F1, darkHC: 0x524588)
    static let tileBrown = NinaHex(light: 0xEADED4, dark: 0x483E40, lightHC: 0xDECBBA, darkHC: 0x5B4B46)
    static let tileGrey = NinaHex(light: 0xE5E5E6, dark: 0x414858, lightHC: 0xD7D7D9, darkHC: 0x52596A)
    #else
    static let tileCream = NinaHex(light: 0xF4E9D2, dark: 0x605644, lightHC: 0xF0E1C3, darkHC: 0x7C6E54)
    static let tileYellow = NinaHex(light: 0xFBEBBD, dark: 0x5C4E23, lightHC: 0xF9E3A0, darkHC: 0x7A6526)
    static let tileOrange = NinaHex(light: 0xFCE2CD, dark: 0x5C3F27, lightHC: 0xFAD3B1, darkHC: 0x7A4F2C)
    static let tileRed = NinaHex(light: 0xF9D9D7, dark: 0x582C2C, lightHC: 0xF6C1BE, darkHC: 0x743432)
    static let tilePink = NinaHex(light: 0xFADEEA, dark: 0x593244, lightHC: 0xF7C8DC, darkHC: 0x763D56)
    static let tileGreen = NinaHex(light: 0xD2EAD7, dark: 0x284630, lightHC: 0xB8DEC0, darkHC: 0x2E5A38)
    static let tileLeaf = NinaHex(light: 0xE1EFC9, dark: 0x42502B, lightHC: 0xD3E7AF, darkHC: 0x546831)
    static let tileBlue = NinaHex(light: 0xD7E6FA, dark: 0x2B415E, lightHC: 0xBED7F6, darkHC: 0x31517A)
    static let tilePurple = NinaHex(light: 0xE7DEF7, dark: 0x42345A, lightHC: 0xD8C9F1, darkHC: 0x533F74)
    static let tileBrown = NinaHex(light: 0xEADED4, dark: 0x49382C, lightHC: 0xDECBBA, darkHC: 0x5C4532)
    static let tileGrey = NinaHex(light: 0xE5E5E6, dark: 0x424245, lightHC: 0xD7D7D9, darkHC: 0x535357)
    #endif

    /// A food tint's values.
    static func foodTile(_ tint: FoodTint) -> NinaHex {
        switch tint {
        case .cream: tileCream
        case .yellow: tileYellow
        case .orange: tileOrange
        case .red: tileRed
        case .pink: tilePink
        case .green: tileGreen
        case .leaf: tileLeaf
        case .blue: tileBlue
        case .purple: tilePurple
        case .brown: tileBrown
        case .grey: tileGrey
        }
    }
}

extension NinaColor {
    /// The tile behind a food's emoji (badges, the empty states' art). Decorative only.
    static func foodTile(_ tint: FoodTint) -> Color {
        foodTiles[tint] ?? NinaColor.inner
    }

    /// A food's tile: its emoji's tint, else its group's.
    static func foodTile(emoji: String?, category: FoodCategory) -> Color {
        foodTile(FoodTint.for(emoji: emoji, category: category))
    }

    /// Made once: lists draw hundreds of badges.
    private static let foodTiles: [FoodTint: Color] = {
        var colors: [FoodTint: Color] = [:]
        for tint in FoodTint.allCases {
            colors[tint] = Color.dynamic(NinaPalette.foodTile(tint))
        }
        return colors
    }()
}
