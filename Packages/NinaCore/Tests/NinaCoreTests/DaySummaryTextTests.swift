import Foundation
import Testing
@testable import NinaCore

// A made-up day: breakfast eaten, lunch eaten with a skipped food, dinner still planned.

private let summaryTargets = DailyTargets(energy: 2150, protein: 125, carbs: 250, fat: 70)

private func summaryDay(dayType: String? = "Rest day", water: Double = 1250, waterGoal: Double = 2400) -> DaySummaryText.Input {
    let meals = [
        DaySummaryText.Meal(name: "Breakfast", emoji: "🥐",
                            foods: [DaySummaryText.Food(name: "Overnight Oats", amount: "1 bowl (250 g)", energy: 420)]),
        DaySummaryText.Meal(name: "Lunch", emoji: "🥗",
                            foods: [DaySummaryText.Food(name: "Chicken Salad", amount: "300 g", energy: 640),
                                    DaySummaryText.Food(name: "Bread roll", amount: "1 piece", energy: 140, isSkipped: true)]),
        DaySummaryText.Meal(name: "Dinner", emoji: "🍝",
                            foods: [DaySummaryText.Food(name: "Pasta", amount: "1 plate (350 g)", energy: 650, isPlanned: true)]),
        DaySummaryText.Meal(name: "Snacks", emoji: "🍎", foods: []),
    ]
    return DaySummaryText.Input(title: "Tue, 16 Dec", dayType: dayType, meals: meals,
                                eaten: NutrientValues([.energy: 1060, .protein: 96, .carbs: 155, .fat: 29]),
                                targets: summaryTargets, water: water, waterGoal: waterGoal)
}

@Suite("Day summary text")
struct DaySummaryTextTests {
    @Test("The whole day: header, meals with their foods, water")
    func whole() {
        let text = DaySummaryText.make(summaryDay())
        let expected = """
        Tue, 16 Dec · Rest day
        1,060 of 2,150 kcal · Protein 96/125 g · Carbs 155 g · Fat 29 g

        🥐 Breakfast · 420 kcal
        – Overnight Oats, 1 bowl (250 g) · 420 kcal

        🥗 Lunch · 640 kcal
        – Chicken Salad, 300 g · 640 kcal

        🍝 Dinner · planned
        – Pasta, 1 plate (350 g) · 650 kcal (planned)

        Water 1.25 of 2.4 l
        """
        #expect(text == expected)
    }

    @Test("Skipped food and empty meals are left out; planned food isn't counted")
    func leftOut() {
        let text = DaySummaryText.make(summaryDay())
        #expect(!text.contains("Bread roll"))
        #expect(!text.contains("Snacks"))
        #expect(summaryDay().meals[2].eatenEnergy == 0)
        #expect(summaryDay().meals[1].eatenEnergy == 640)
    }

    @Test("Without a day type, a goal or water")
    func plain() {
        var input = summaryDay(dayType: nil, water: 0, waterGoal: 0)
        input.targets = DailyTargets(energy: 0, protein: 0, carbs: 0, fat: 0)
        let text = DaySummaryText.make(input)
        #expect(text.hasPrefix("Tue, 16 Dec\n1,060 kcal · Protein 96 g · Carbs 155 g · Fat 29 g"))
        #expect(!text.contains("Water"))
    }

    @Test("Water under a litre and without a goal")
    func water() {
        #expect(DaySummaryText.waterLine(summaryDay(water: 500, waterGoal: 750)) == "Water 500 of 750 ml")
        #expect(DaySummaryText.waterLine(summaryDay(water: 750, waterGoal: 0)) == "Water 750 ml")
        #expect(DaySummaryText.waterLine(summaryDay(water: 1500, waterGoal: 0)) == "Water 1.5 l")
        #expect(DaySummaryText.waterLine(summaryDay(water: 0, waterGoal: 2000)) == "Water 0 of 2 l")
    }

    @Test("An empty day says so")
    func empty() {
        let input = DaySummaryText.Input(title: "Today", meals: [], eaten: NutrientValues(), targets: summaryTargets)
        #expect(DaySummaryText.make(input) == "Today\n0 of 2,150 kcal · Protein 0/125 g · Carbs 0 g · Fat 0 g\n\nNothing logged yet.")
        #expect(DaySummaryText.sentence(input) == "Nothing eaten yet.")
    }

    @Test("One sentence for Siri: kcal of the goal, each meal eaten, protein")
    func sentence() {
        #expect(DaySummaryText.sentence(summaryDay()) == "1,060 of 2,150 kcal – breakfast 420, lunch 640. Protein 96 g.")
    }
}
