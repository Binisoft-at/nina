import Foundation
import Testing
@testable import NinaCore

struct FoodTintTests {
    /// Every emoji Nina picks by itself – the name rules and the groups' own – has a tint of its
    /// own in the table, not just the group's fallback.
    @Test func everyEmojiNinaPicksHasATint() {
        let fromRules = FoodEmoji.all.map(\.emoji).filter { !$0.isEmpty }
        let fromGroups = FoodCategory.allCases.map(\.emoji)
        for emoji in Set(fromRules + fromGroups) {
            #expect(FoodTint.known(emoji) != nil, "no tint for \(emoji)")
        }
    }

    /// The examples of the round-7 design: the tile echoes the food.
    @Test func tilesEchoTheFood() {
        let expected: [(String, FoodTint)] = [
            ("🍌", .yellow), ("🍋", .yellow), ("🌽", .yellow), ("🧈", .yellow),
            ("🍊", .orange), ("🥕", .orange), ("🍑", .orange), ("🍠", .orange),
            ("🍎", .red), ("🍓", .red), ("🍅", .red), ("🌶️", .red), ("🍒", .red),
            ("🥑", .green), ("🥦", .green), ("🥒", .green), ("🥬", .green), ("🥝", .green),
            ("🫐", .blue), ("🐟", .blue), ("🍇", .purple), ("🍆", .purple),
            ("🥩", .brown), ("🍫", .brown), ("☕", .brown), ("🥜", .brown), ("🍞", .brown),
            ("🥛", .cream), ("🧀", .cream), ("🍚", .cream), ("🥚", .cream),
        ]
        for (emoji, tint) in expected {
            #expect(FoodTint.for(emoji: emoji, category: .other) == tint, "\(emoji)")
        }
    }

    /// A banana is no longer pink: the fruit group's old hue painted every fruit the same.
    @Test func fruitsDiffer() {
        let banana = FoodTint.for(emoji: "🍌", category: .fruit)
        let blueberry = FoodTint.for(emoji: "🫐", category: .fruit)
        let apple = FoodTint.for(emoji: "🍎", category: .fruit)
        #expect(Set([banana, blueberry, apple]).count == 3)
    }

    @Test func unknownEmojiFallsBackToTheGroup() {
        #expect(FoodTint.for(emoji: "🦄", category: .fish) == .blue)
        #expect(FoodTint.for(emoji: "🦄", category: .other) == .grey)
        #expect(FoodTint.for(emoji: nil, category: .vegetables) == FoodCategory.vegetables.tint)
        #expect(FoodTint.for(emoji: "", category: .sweets) == .pink)
        for category in FoodCategory.allCases {
            #expect(FoodTint.for(emoji: "🦄", category: category) == category.tint)
        }
    }

    @Test func variationSelectorsDontMatter() {
        #expect(FoodTint.known("🌶️") == FoodTint.known("🌶"))
        #expect(FoodTint.known("🍽️") == .grey)
        #expect(FoodTint.known(" 🍌 ") == .yellow)
    }

    @Test func deterministic() {
        let first = FoodCategory.allCases.map { FoodTint.for(emoji: $0.emoji, category: $0) }
        let second = FoodCategory.allCases.map { FoodTint.for(emoji: $0.emoji, category: $0) }
        #expect(first == second)
        let record = FoodRecord(ref: FoodRef("test:banana"), name: "Banana", category: .fruit, unit: .gram,
                                nutrients: .zero)
        #expect(FoodTint.for(emoji: record.emoji, category: record.category) == .yellow)
        #expect(FoodTint.for(emoji: record.emoji, category: record.category) == .yellow)
    }

    /// Each emoji sits in one row only, so no row silently overrides another.
    @Test func noEmojiInTwoRows() {
        let all = FoodTint.rows.flatMap(\.emojis).map(FoodTint.key)
        #expect(all.count == Set(all).count)
        #expect(FoodTint.table.count == all.count)
        #expect(FoodTint.table.count >= 140)
    }

    @Test func everyTintHasASampleOfItsOwn() {
        for tint in FoodTint.allCases {
            #expect(FoodTint.known(tint.sample) == tint)
        }
    }
}
