import Foundation

/// Round 9: the detail line of a "Your meals" tile, longest first, so the tile shows the longest
/// that fits on one line (`ViewThatFits`) and never cuts a word: "315 kcal · 1 serving (350 g)" →
/// "315 kcal · 350 g" → "315 kcal"; "456 kcal · 3 foods" → "456 kcal".
public enum SavedMealCardText {
    /// `energy`: "456 kcal" (formatted by the app). `foodCount`: the foods of a saved meal.
    /// `servingText`: a recipe's portion ("1 serving"), `grams`: its weight ("350 g"). A portion
    /// that already ends in its weight ("1 serving (350 g)", "200 g (194 ml)") gets it once.
    public static func details(energy: String, foodCount: Int?, servingText: String?, grams: String?) -> [String] {
        var result: [String] = []
        let serving = servingText?.trimmingCharacters(in: .whitespaces) ?? ""
        let weight = grams?.trimmingCharacters(in: .whitespaces) ?? ""
        if !serving.isEmpty {
            if !weight.isEmpty {
                let weighed = serving.hasSuffix("(\(weight))")
                result.append(weighed ? "\(energy) · \(serving)" : "\(energy) · \(serving) (\(weight))")
                result.append("\(energy) · \(weight)")
            } else {
                result.append("\(energy) · \(serving)")
            }
        } else if !weight.isEmpty {
            result.append("\(energy) · \(weight)")
        } else if let foodCount, foodCount > 0 {
            result.append("\(energy) · \(foodCount) \(foodCount == 1 ? "food" : "foods")")
        }
        result.append(energy)
        var seen = Set<String>()
        return result.filter { seen.insert($0).inserted }
    }
}
