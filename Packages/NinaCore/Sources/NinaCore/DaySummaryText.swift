import Foundation

/// A day as plain text, for "Share Day…" on Today (a coach, a partner, a chat) and one sentence
/// for Siri and Shortcuts. English, energy in kcal, eaten food counted (planned food is listed
/// and marked, never counted), no Apple Health values. The caller formats the day's title
/// ("Tue, 16 Dec") and hands in the totals and targets the hero shows (`DayTotals`, the day's
/// targets).
///
///     Tue, 16 Dec · Rest day
///     1,260 of 2,150 kcal · Protein 96/125 g · Carbs 155 g · Fat 29 g
///
///     🥐 Breakfast · 420 kcal
///     – Overnight Oats, 1 bowl (250 g) · 420 kcal
///
///     🍝 Dinner · planned
///     – Pasta, 1 plate (350 g) · 650 kcal (planned)
///
///     Water 1.25 of 2.4 l
public enum DaySummaryText {
    /// One food of a meal.
    public struct Food: Equatable, Sendable {
        public var name: String
        /// "1 bowl (250 g)"; nil or empty leaves it out.
        public var amount: String?
        public var energy: Double
        /// Planned, not eaten yet: listed with "(planned)", left out of the meal's kcal.
        public var isPlanned: Bool
        /// Skipped: left out altogether.
        public var isSkipped: Bool

        public init(name: String, amount: String? = nil, energy: Double, isPlanned: Bool = false, isSkipped: Bool = false) {
            self.name = name
            self.amount = amount
            self.energy = energy
            self.isPlanned = isPlanned
            self.isSkipped = isSkipped
        }
    }

    /// A meal with its foods in the order they were logged.
    public struct Meal: Equatable, Sendable {
        public var name: String
        public var emoji: String
        public var foods: [Food]

        public init(name: String, emoji: String = "", foods: [Food]) {
            self.name = name
            self.emoji = emoji
            self.foods = foods
        }

        /// The kcal eaten at this meal.
        public var eatenEnergy: Double {
            foods.filter { !$0.isPlanned && !$0.isSkipped }.map(\.energy).reduce(0, +)
        }

        /// What the text lists: everything but skipped food.
        var listed: [Food] { foods.filter { !$0.isSkipped } }
    }

    /// The day.
    public struct Input: Equatable, Sendable {
        /// "Tue, 16 Dec" or "Today".
        public var title: String
        /// "Rest day"; nil without a plan's day type.
        public var dayType: String?
        public var meals: [Meal]
        /// What was eaten (planned food left out).
        public var eaten: NutrientValues
        /// The day's targets (energy: the goal the hero shows).
        public var targets: DailyTargets
        /// Water logged and the day's goal (ml).
        public var water: Double
        public var waterGoal: Double

        public init(title: String, dayType: String? = nil, meals: [Meal], eaten: NutrientValues, targets: DailyTargets,
                    water: Double = 0, waterGoal: Double = 0) {
            self.title = title
            self.dayType = dayType
            self.meals = meals
            self.eaten = eaten
            self.targets = targets
            self.water = water
            self.waterGoal = waterGoal
        }
    }

    // MARK: The text

    /// The whole day: title, totals, each meal with its foods, water.
    public static func make(_ input: Input) -> String {
        var blocks: [String] = [header(input)]
        let meals = input.meals.filter { !$0.listed.isEmpty }
        if meals.isEmpty {
            blocks.append("Nothing logged yet.")
        }
        for meal in meals {
            var lines: [String] = [mealTitle(meal)]
            lines += meal.listed.map(foodLine)
            blocks.append(lines.joined(separator: "\n"))
        }
        if let water = waterLine(input) {
            blocks.append(water)
        }
        return blocks.joined(separator: "\n\n")
    }

    /// One sentence: "1,260 of 2,150 kcal – breakfast 420, lunch 640, snacks 200. Protein 96 g."
    /// (Siri's answer, the share sheet's preview). "Nothing eaten yet." on an empty day.
    public static func sentence(_ input: Input) -> String {
        let parts = input.meals.compactMap { (meal: Meal) -> String? in
            let energy = meal.eatenEnergy
            guard energy > 0 else { return nil }
            return "\(meal.name.lowercased()) \(DisplayNumber.grouped(energy))"
        }
        guard !parts.isEmpty || input.eaten.energy > 0 else { return "Nothing eaten yet." }
        var text = energyLine(input)
        if !parts.isEmpty { text += " – " + parts.joined(separator: ", ") }
        text += "."
        if input.eaten.protein > 0 {
            text += " Protein \(DisplayNumber.grouped(input.eaten.protein)) g."
        }
        return text
    }

    // MARK: Parts

    /// "Tue, 16 Dec · Rest day" over "1,260 of 2,150 kcal · Protein 96/125 g · Carbs 155 g · Fat 29 g".
    static func header(_ input: Input) -> String {
        let title = [input.title, input.dayType].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        var numbers: [String] = [energyLine(input)]
        let protein = DisplayNumber.grouped(input.eaten.protein)
        numbers.append(input.targets.protein > 0 ? "Protein \(protein)/\(DisplayNumber.grouped(input.targets.protein)) g"
                                                 : "Protein \(protein) g")
        numbers.append("Carbs \(DisplayNumber.grouped(input.eaten.carbs)) g")
        numbers.append("Fat \(DisplayNumber.grouped(input.eaten.fat)) g")
        return title + "\n" + numbers.joined(separator: " · ")
    }

    /// "1,260 of 2,150 kcal", or "1,260 kcal" without a goal.
    static func energyLine(_ input: Input) -> String {
        let eaten = DisplayNumber.grouped(input.eaten.energy)
        guard input.targets.energy > 0 else { return "\(eaten) kcal" }
        return "\(eaten) of \(DisplayNumber.grouped(input.targets.energy)) kcal"
    }

    /// "🥐 Breakfast · 420 kcal"; "🥗 Lunch · planned" while only planned food is there.
    static func mealTitle(_ meal: Meal) -> String {
        let name = meal.emoji.isEmpty ? meal.name : "\(meal.emoji) \(meal.name)"
        let energy = meal.eatenEnergy
        if energy <= 0, meal.listed.allSatisfy(\.isPlanned) { return "\(name) · planned" }
        return "\(name) · \(DisplayNumber.grouped(energy)) kcal"
    }

    /// "– Overnight Oats, 1 bowl (250 g) · 420 kcal", "– Pasta · 650 kcal (planned)".
    static func foodLine(_ food: Food) -> String {
        var text = "– " + food.name
        if let amount = food.amount?.trimmingCharacters(in: .whitespaces), !amount.isEmpty {
            text += ", " + amount
        }
        text += " · \(DisplayNumber.grouped(food.energy)) kcal"
        if food.isPlanned { text += " (planned)" }
        return text
    }

    /// "Water 1.25 of 2.4 l", "Water 500 of 750 ml", "Water 750 ml" (no goal); nil with neither
    /// water nor a goal.
    static func waterLine(_ input: Input) -> String? {
        guard input.water > 0 || input.waterGoal > 0 else { return nil }
        guard input.waterGoal > 0 else { return "Water \(volume(input.water))" }
        if input.waterGoal >= 1000 {
            return "Water \(litres(input.water)) of \(litres(input.waterGoal)) l"
        }
        return "Water \(DisplayNumber.grouped(input.water)) of \(DisplayNumber.grouped(input.waterGoal)) ml"
    }

    /// "1.25 l" from a litre on, "750 ml" below.
    static func volume(_ milliliters: Double) -> String {
        milliliters >= 1000 ? litres(milliliters) + " l" : DisplayNumber.grouped(milliliters) + " ml"
    }

    /// "1.25", "2.4", "0.75" (litres, up to two decimals).
    static func litres(_ milliliters: Double) -> String {
        DisplayNumber.plain(milliliters / 1000, decimals: 2)
    }
}
