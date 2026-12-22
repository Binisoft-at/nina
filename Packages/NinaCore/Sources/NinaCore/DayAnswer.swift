import Foundation

/// What Siri and Shortcuts say about a day: "Calories Left Today" ("890 kcal left today (Rest
/// day). Protein 96 of 125 g, water 1.3 of 2.4 l.") and "Get My Day" ("Today: 1,260 of 2,150 kcal
/// – breakfast 420, lunch 640, snacks 200. Protein 96 g."). Plain values in, sentences out; the
/// numbers are written with `DisplayNumber` (the app's grouping), kcal always.
public enum DayAnswer {
    /// One meal of the day with what was eaten there.
    public struct Meal: Equatable, Sendable {
        public var name: String
        public var energy: Double

        public init(name: String, energy: Double) {
            self.name = name
            self.energy = energy
        }
    }

    /// "890 kcal left today" / "120 kcal over today", with the day type in brackets ("(Rest day)"),
    /// then protein and – with a water goal – water.
    public static func caloriesLeft(remaining: Double, dayType: String?, protein: Double, proteinGoal: Double,
                                    water: Double, waterGoal: Double) -> String {
        var text = remaining >= 0 ? "\(kcal(remaining)) left today" : "\(kcal(-remaining)) over today"
        if let type = dayTitle(dayType) { text += " (\(type))" }
        text += ". Protein \(DisplayNumber.grouped(protein)) of \(DisplayNumber.grouped(proteinGoal)) g"
        if waterGoal > 0 {
            text += ", water \(liters(water)) of \(liters(waterGoal)) l"
        }
        return text + "."
    }

    /// "Today: 1,260 of 2,150 kcal – breakfast 420, lunch 640, snacks 200. Protein 96 g."
    /// `dayName`: "Today", "Yesterday", "Mon, 17 Nov". Meals with nothing eaten are left out.
    public static func day(dayName: String, eaten: Double, goal: Double, meals: [Meal], protein: Double) -> String {
        var text = "\(dayName): \(DisplayNumber.grouped(eaten)) of \(kcal(goal))"
        let eatenMeals = meals.filter { $0.energy >= 0.5 }
        if eatenMeals.isEmpty {
            text += " – nothing logged yet"
        } else {
            text += " – " + eatenMeals.map { "\($0.name.lowercased()) \(DisplayNumber.grouped($0.energy))" }
                .joined(separator: ", ")
        }
        return text + ". Protein \(DisplayNumber.grouped(protein)) g."
    }

    /// "Breakfast 420 · Lunch 640" – the meals with something eaten, for a Shortcuts value.
    public static func mealsText(_ meals: [Meal]) -> String {
        meals.filter { $0.energy >= 0.5 }.map { "\($0.name) \(DisplayNumber.grouped($0.energy))" }
            .joined(separator: " · ")
    }

    /// "2,150 kcal".
    public static func kcal(_ value: Double) -> String {
        DisplayNumber.grouped(value) + " kcal"
    }

    /// 1250 → "1.3", 2400 → "2.4" (one decimal; a whole litre "2.0").
    public static func liters(_ milliliters: Double) -> String {
        DisplayNumber.fixed(max(0, milliliters) / 1000, decimals: 1)
    }

    /// "Rest day", "Tennis day"; nil without a day type.
    static func dayTitle(_ name: String?) -> String? {
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        let lower = name.lowercased()
        return lower.hasSuffix("day") || lower.hasSuffix("tag") ? name : name + " day"
    }
}
