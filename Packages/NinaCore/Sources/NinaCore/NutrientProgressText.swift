import Foundation

/// One nutrient against its goal, in the Nutrient widget's words (round 7): something to reach
/// (protein, fiber) reads "34 g to go" and then "✓ 125 g"; a limit (sugar, saturated fat, salt,
/// caffeine, alcohol) reads "12 g left" and then "+5 g over"; the rest (carbs, fat) simply "155 of
/// 255 g". Salt is shown from sodium, as the app's meters do. The amounts come formatted from the
/// caller (`amount` writes a value with its unit, "34 g"; for salt the caller converts sodium).
public struct NutrientProgressText: Equatable, Sendable {
    /// What passing the goal means.
    public enum Kind: String, Sendable {
        /// Something to reach: a ✓ once reached, never a warning.
        case goal
        /// A limit: past it the amount over shows.
        case limit
        /// Neither: the value against the goal.
        case plain
    }

    public var nutrient: Nutrient
    public var value: Double
    /// The day's goal (for a limit, the maximum); 0 = none set.
    public var goal: Double

    public init(nutrient: Nutrient, value: Double, goal: Double) {
        self.nutrient = nutrient
        self.value = value.isFinite ? max(0, value) : 0
        self.goal = goal.isFinite ? max(0, goal) : 0
    }

    public init(_ item: TodaySnapshot.FocusValue) {
        self.init(nutrient: item.nutrient, value: item.value, goal: item.goal)
    }

    /// The same rule as the app's meters (`MacroMeter`): limits and energy, the ones to reach
    /// (protein, fiber, water), the plain rest.
    public static func kind(of nutrient: Nutrient) -> Kind {
        if nutrient.isLimit || nutrient == .energy { return .limit }
        if nutrient == .protein || nutrient == .fiber || nutrient == .water { return .goal }
        return .plain
    }

    public var kind: Kind { NutrientProgressText.kind(of: nutrient) }
    public var hasGoal: Bool { goal > 0 }

    /// value / goal, 0 without a goal (can pass 1).
    public var fraction: Double { goal > 0 ? value / goal : 0 }

    /// A goal to reach, reached.
    public var isReached: Bool { kind == .goal && hasGoal && value + 1e-9 >= goal }

    /// A limit passed.
    public var isOver: Bool { kind == .limit && hasGoal && value > goal * 1.0001 }

    /// "Salt" for sodium, else the short name ("Protein", "Sat. fat", "Carbs").
    public var title: String { NutrientProgressText.title(of: nutrient) }

    public static func title(of nutrient: Nutrient) -> String {
        nutrient == .sodium ? "Salt" : nutrient.shortTitle
    }

    /// One or two letters for the round face: "P", "C", "F", "Fi", "Su", "Sa" (salt), "SF".
    public static func letters(of nutrient: Nutrient) -> String {
        switch nutrient {
        case .protein, .carbs, .fat, .fiber: nutrient.letter
        case .sugar: "Su"
        case .sodium: "Sa"
        case .saturatedFat: "SF"
        case .caffeine: "Ca"
        case .alcohol: "Al"
        default: String(nutrient.shortTitle.prefix(2))
        }
    }

    public var letters: String { NutrientProgressText.letters(of: nutrient) }

    /// The line under the number: "34 g to go" → "✓ 125 g", "12 g left" → "+5 g over",
    /// "155 of 255 g"; "No goal set" without a goal.
    public func status(amount: (Double) -> String) -> String {
        guard hasGoal else { return "No goal set" }
        switch kind {
        case .goal:
            return isReached ? "✓ " + amount(goal) : amount(goal - value) + " to go"
        case .limit:
            return isOver ? "+" + amount(value - goal) + " over" : amount(goal - value) + " left"
        case .plain:
            return "\(amount(value)) of \(amount(goal))"
        }
    }

    /// The inline face: "Protein 96/125 g" (`number` writes a value without its unit, `unit` the
    /// unit after the goal); "Protein 96 g" without a goal.
    public func inline(number: (Double) -> String, unit: String) -> String {
        let tail = unit.isEmpty ? "" : " " + unit
        guard hasGoal else { return "\(title) \(number(value))\(tail)" }
        return "\(title) \(number(value))/\(number(goal))\(tail)"
    }

    /// VoiceOver: "Protein, 96 of 125 grams, 29 to go"; "Sugar, 52 of 50 grams, 2 over".
    /// `number` writes a value without its unit (salt already converted by the caller's `value`).
    public func spoken(number: (Double) -> String, unitName: String) -> String {
        guard hasGoal else { return "\(title), \(number(value)) \(unitName), no goal set" }
        var text = "\(title), \(number(value)) of \(number(goal)) \(unitName)"
        switch kind {
        case .goal:
            text += isReached ? ", reached" : ", \(number(goal - value)) to go"
        case .limit:
            text += isOver ? ", \(number(value - goal)) over" : ", \(number(goal - value)) left"
        case .plain:
            break
        }
        return text
    }

    /// The spoken unit: "grams", "milligrams", "micrograms", "kilocalories" (salt: grams).
    public static func unitName(of nutrient: Nutrient) -> String {
        if nutrient == .sodium { return "grams" }
        switch nutrient.measure {
        case .kilocalories: return "kilocalories"
        case .grams: return "grams"
        case .milligrams: return "milligrams"
        case .micrograms: return "micrograms"
        }
    }
}

// MARK: - The nutrients in the widget's file

/// The nutrients the Nutrient widget offers, in its picker's order.
public enum WidgetNutrients {
    public static let offered: [Nutrient] = [.protein, .carbs, .fat, .fiber, .sugar, .saturatedFat, .sodium, .caffeine, .alcohol]
}

extension TodaySnapshot {
    /// The day's value and goal of `nutrient`: the widget's own list (`nutrients`), else the
    /// priorities, else the macros every file has; nil for one the file doesn't carry (a file of
    /// an older build: the widget asks to open Nina).
    public func value(of nutrient: Nutrient) -> FocusValue? {
        if let item = nutrients?.first(where: { $0.nutrient == nutrient.rawValue }) {
            return FocusValue(nutrient: nutrient, value: item.value, goal: item.goal)
        }
        if let item = focus?.first(where: { $0.nutrient == nutrient.rawValue }) {
            return FocusValue(nutrient: nutrient, value: item.value, goal: item.goal)
        }
        switch nutrient {
        case .protein: return FocusValue(nutrient: .protein, value: protein, goal: proteinGoal)
        case .carbs: return FocusValue(nutrient: .carbs, value: carbs, goal: carbsGoal)
        case .fat: return FocusValue(nutrient: .fat, value: fat, goal: fatGoal)
        case .water: return FocusValue(nutrient: .water, value: water, goal: waterGoal)
        case .energy: return FocusValue(nutrient: .energy, value: energy, goal: energyGoal)
        default: return nil
        }
    }

    /// The widget's nutrients of a day (`WidgetNutrients.offered`): each with the day's value and
    /// goal (0 = no goal set). `value` and `goal` read the day's progress.
    public static func widgetNutrients(value: (Nutrient) -> Double, goal: (Nutrient) -> Double?) -> [FocusItem] {
        WidgetNutrients.offered.map { (nutrient: Nutrient) -> FocusItem in
            let amount = value(nutrient)
            let target = goal(nutrient) ?? 0
            return FocusItem(nutrient: nutrient, value: amount.isFinite ? max(0, amount) : 0,
                             goal: target.isFinite ? max(0, target) : 0)
        }
    }
}
