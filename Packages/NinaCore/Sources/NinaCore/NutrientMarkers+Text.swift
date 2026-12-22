import Foundation

// The markers' plain-English texts: the value, the reference and what helps, in one or two short
// sentences. Numbers follow the person's format (`DisplayNumber`); no medical verdicts.

extension NutrientMarkers {
    /// "18 g", "2,600 mg", "12 %", "1.6 l".
    public static func amountText(_ value: Double, _ unit: Unit) -> String {
        let number = numberText(value)
        return unit == .percentOfEnergy ? "\(number) %" : "\(number) \(unit.symbol)"
    }

    /// Whole numbers from 10 (grouped from 1,000), one decimal from 1, two below.
    public static func numberText(_ value: Double) -> String {
        let shown = rounded(value)
        if abs(shown) >= 1000 { return DisplayNumber.grouped(shown) }
        return DisplayNumber.plain(shown, decimals: decimals(value))
    }

    /// "at least 25 g", "under 5 g", "up to 400 mg"; "" for information.
    public static func rangeText(_ id: MarkerID, reference: Reference) -> String {
        if let min = reference.min { return "at least " + amountText(min, id.unit) }
        if let max = reference.max {
            // EFSA's caffeine value is a safe amount, not a limit to stay under.
            let word = id == .caffeine ? "up to" : "under"
            return word + " " + amountText(max, id.unit)
        }
        return ""
    }

    /// What helps when a marker is low (or, for limits, high).
    public static func advice(_ id: MarkerID) -> String {
        switch id {
        case .protein: "Meat, fish, eggs, dairy, legumes and tofu help."
        case .fiber: "Whole grains, beans, vegetables and fruit help."
        case .water: "A glass with every meal and one in between gets you there."
        case .salt: "Bread, cheese, sausages and ready meals add up."
        case .saturatedFat: "Swapping butter, fatty meat and cheese for plant oils, nuts and fish helps."
        case .transFat: "It hides in fried snacks and baked goods made with hardened fat."
        case .sugar: "Sweets, soft drinks and juice are the easiest place to cut back."
        case .caffeine: "Coffee, energy drinks, cola and strong tea add up."
        case .alcohol: "Alcohol-free days and smaller glasses help."
        case .potassium: "Vegetables, potatoes, beans, fruit and nuts help."
        case .calcium: "Milk, yogurt, cheese, tofu and calcium-rich mineral water help."
        case .iron: "Meat, legumes, whole grains and seeds help – with vitamin C in the same meal you absorb more."
        case .magnesium: "Whole grains, nuts, seeds, legumes and leafy greens help."
        case .zinc: "Meat, cheese, oats, legumes and seeds help."
        case .vitaminA: "Carrots, sweet potatoes, leafy greens and dairy help."
        case .vitaminC: "Peppers, citrus fruit, berries, kiwi and broccoli help."
        case .vitaminD: "Most vitamin D is made in the skin in sunlight, so food alone rarely gets there; oily fish and eggs help."
        case .vitaminE: "Plant oils, nuts and seeds help."
        case .vitaminB12: "It comes from animal foods – meat, fish, eggs and dairy; eating plant-based, you need fortified foods or a supplement."
        case .folate: "Leafy greens, legumes, broccoli and whole grains help."
        }
    }

    /// The marker's one or two sentences.
    static func explanation(_ marker: Marker, hasReference: Bool) -> String {
        let id = marker.id
        if id == .protein, !hasReference {
            return "Log your weight to compare your protein with EFSA's 0.83 g per kg."
        }
        let average = marker.average
        guard marker.status != .notEnoughData, let value = average.value else { return notEnoughText(marker) }
        let reference = marker.reference
        let amount = amountText(value, id.unit)
        let organisation = reference.source.split(separator: " ").first.map(String.init) ?? reference.source
        switch id {
        case .protein:
            return proteinText(marker, value: value)
        case .sugar:
            return "Sugar is \(amount) of your calories. WHO's limit of 10 % is for free sugars – added sugar, honey and juice – "
                + "which Nina can't tell apart from the sugar in fruit and milk."
        case .alcohol:
            guard rounded(value) > 0 else { return "No alcohol in these days." }
            return "Alcohol \(amount) a day on average. WHO says no amount is safe for health – less is better."
        default:
            break
        }
        let lead = valuePhrase(id, amount: amount)
        if let min = reference.min {
            let target = amountText(min, id.unit)
            if marker.status == .low {
                return "\(lead) – aim for at least \(target). \(advice(id))"
            }
            return "\(lead) – at or above the \(target) to aim for."
        }
        if let max = reference.max {
            let limit = amountText(max, id.unit)
            if id == .caffeine {
                return marker.status == .high
                    ? "\(lead) – EFSA calls up to \(limit) a day fine for healthy adults. \(advice(id))"
                    : "\(lead) – within the \(limit) EFSA calls fine for healthy adults."
            }
            if marker.status == .high {
                return "\(lead) – \(organisation) advises under \(limit). \(advice(id))"
            }
            return "\(lead) – under the \(limit) \(organisation) advises."
        }
        return lead + "."
    }

    /// "Fiber 18 g a day", "Saturated fat is 13 % of your calories", "Water 1.6 l a day from drinks and food".
    static func valuePhrase(_ id: MarkerID, amount: String) -> String {
        switch id.unit {
        case .percentOfEnergy: "\(id.title) is \(amount) of your calories"
        case .liters: "\(id.title) \(amount) a day from drinks and food"
        default: "\(id.title) \(amount) a day"
        }
    }

    /// Protein against EFSA's minimum for the weight and the plan's own target.
    static func proteinText(_ marker: Marker, value: Double) -> String {
        var lead = "Protein \(amountText(value, .grams)) a day"
        if let perKilogram = marker.perKilogram {
            lead += " (\(DisplayNumber.plain(perKilogram, decimals: 1)) g per kg)"
        }
        let minimum = marker.reference.min.map { amountText($0, .grams) } ?? ""
        var text = marker.status == .low
            ? "\(lead) – EFSA's minimum for your weight is \(minimum). \(advice(.protein))"
            : "\(lead) – above EFSA's \(minimum) for your weight."
        if let target = marker.personalTarget {
            text += " Your goal is \(amountText(target, .grams))."
        }
        return text
    }

    /// Why there is no value: too few days, or too little of the food lists the nutrient.
    static func notEnoughText(_ marker: Marker) -> String {
        let average = marker.average
        if marker.id == .water {
            return "Log your water on at least \(minimumDays) days to see this."
        }
        if average.days < minimumDays {
            return "Log at least \(minimumDays) days to see this."
        }
        let percent = DisplayNumber.plain((average.coverage * 100).rounded(), decimals: 0)
        let title = marker.id.nutrient.title
        let name = title.prefix(1).lowercased() + title.dropFirst()
        return "Only \(percent) % of your calories came from foods with a \(name) value – "
            + "not enough to say."
    }
}
