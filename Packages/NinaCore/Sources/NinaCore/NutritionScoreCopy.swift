import Foundation

/// The words of the nutrition score: part and group titles, bands, the state lines ("68 so far",
/// "Not scored – …"), the "left" line, each part's points, value, tip and ⓘ (formula and source),
/// and the German names and tips Hera's file needs. UI text is English; numbers follow the
/// person's format (`DisplayNumber`). Never rates a food, never "too much", no advice to make up
/// for a day: missing points are room ("Fiber: 16 g – beans, oats … lift it").
public enum NutritionScoreCopy {
    /// The score's name.
    public static let scoreName = "Nutrition score"

    // MARK: Names

    /// A part's name, at most 24 characters in both languages (Hera shows them).
    public static func title(_ id: NutritionScore.PartID, _ language: FoodLanguage = .english) -> String {
        let names: (en: String, de: String)
        switch id {
        case .energy: names = ("Calories", "Kalorien")
        case .protein: names = ("Protein", "Eiweiß")
        case .proteinMeals: names = ("Protein per meal", "Eiweiß je Mahlzeit")
        case .trainingFuel: names = ("Training fuel", "Trainingskohlenhydrate")
        case .fibre: names = ("Fiber", "Ballaststoffe")
        case .sugar: names = ("Sugar", "Zucker")
        case .saturatedFat: names = ("Saturated fat", "Gesättigte Fette")
        case .sodium: names = ("Salt", "Salz")
        case .fatQuality: names = ("Healthy fats", "Gesunde Fette")
        case .micronutrients: names = ("Vitamins & minerals", "Vitamine & Mineralstoffe")
        case .vegetables: names = ("Vegetables", "Gemüse")
        case .fruit: names = ("Fruit", "Obst")
        case .wholeGrains: names = ("Whole grains", "Vollkorn")
        case .nutsLegumes: names = ("Nuts and beans", "Nüsse und Hülsenfrüchte")
        case .redMeat: names = ("Red and processed meat", "Rotes Fleisch und Wurst")
        case .diversity: names = ("Variety of plants", "Pflanzenvielfalt")
        case .variety: names = ("Variety", "Abwechslung")
        }
        return language == .german ? names.de : names.en
    }

    /// A vitamin's or mineral's name: "Vitamin D", "Folate" (Nina's nutrient names).
    public static func name(_ micronutrient: NutritionScoreInput.Micronutrient) -> String {
        Nutrient(rawValue: micronutrient.rawValue)?.title ?? micronutrient.rawValue
    }

    /// A food group of the variety part, as part of a sentence: "beans & lentils".
    public static func name(_ group: FoodPattern.FoodGroup) -> String {
        switch group {
        case .grains: "grains"
        case .pulses: "beans & lentils"
        case .nutsSeeds: "nuts & seeds"
        case .dairy: "dairy"
        case .meatFish: "meat & fish"
        case .eggs: "eggs"
        case .vegetables: "vegetables"
        case .fruit: "fruit"
        }
    }

    public static func title(_ group: NutritionScore.Group) -> String {
        switch group {
        case .plan: "Your plan"
        case .nutrients: "Food quality"
        case .foods: "This week's foods"
        }
    }

    public static func title(_ band: NutritionScore.Band, _ language: FoodLanguage = .english) -> String {
        switch band {
        case .excellent: language == .german ? "Ausgezeichnet" : "Excellent"
        case .good: language == .german ? "Gut" : "Good"
        case .fair: language == .german ? "Mittel" : "Fair"
        case .roomToGrow: language == .german ? "Luft nach oben" : "Room to grow"
        }
    }

    // MARK: State

    /// The one line of Your day's row: "Nutrition score 74 · Good", "68 so far", "Log a bit more
    /// to see today's score", "Not scored – nothing logged".
    public static func headline(_ score: NutritionScore) -> String {
        switch score.state {
        case .final:
            guard let value = score.rounded, let band = score.band else { return scoreName }
            return "\(scoreName) \(value) · \(title(band))"
        case .soFar:
            guard let value = score.rounded else { return scoreName }
            return "\(value) so far"
        case .notYet:
            return "Log a bit more to see today's score"
        case .notScored(let reason):
            return "Not scored – " + self.reason(reason)
        }
    }

    /// Why a day has no score, as part of a sentence.
    public static func reason(_ reason: NutritionScore.Reason) -> String {
        switch reason {
        case .nothingLogged: "nothing logged"
        case .tooLittleLogged: "less than half of the day's target is logged"
        case .markedIncomplete: "the day is marked as incomplete"
        case .fewFacts: "too few parts can be judged yet"
        case .dayAhead: "this day is still ahead"
        }
    }

    /// The second line, when there is one: from how many kcal there is a score, the offer to add
    /// what's missing, or what would let more parts be judged.
    public static func detail(_ score: NutritionScore) -> String? {
        switch score.state {
        case .notYet:
            guard let needed = score.needed else { return nil }
            return "Today's score starts at \(kcal(needed)) – \(kcal(score.energy)) so far."
        case .notScored(.tooLittleLogged), .notScored(.nothingLogged):
            return "Add what's missing?"
        case .notScored(.fewFacts):
            let reasons = Set(score.notJudged.map(\.reason))
            if reasons.contains(.noGoals) { return "With your goals set, the plan parts count too." }
            if reasons.contains(.fewDays) { return "This week's foods count from 3 logged days." }
            return "Foods with full nutrition facts help – a quick kcal entry lists nothing else."
        case .soFar:
            // Only when the plan parts are waiting for the evening (not without goals or in a pause).
            guard score.notJudged.contains(where: { $0.reason == .dayRunning }) else { return nil }
            return "The plan parts count once the day is over."
        default:
            return nil
        }
    }

    /// "820 kcal and 45 g protein left", "820 kcal left · protein reached", "Calories and protein
    /// reached" – the plan's targets, never the activity bonus. nil without goals.
    public static func leftLine(_ left: NutritionScore.Left?) -> String? {
        guard let left else { return nil }
        let energy = left.energy.map { $0.rounded() }
        let protein = left.protein.map { $0.rounded() }
        if let energy, let protein {
            if energy > 0, protein > 0 { return "\(kcal(energy)) and \(grams(protein)) protein left" }
            if energy > 0 { return "\(kcal(energy)) left · protein reached" }
            if protein > 0 { return "\(grams(protein)) protein left · calories reached" }
            return "Calories and protein reached"
        }
        if let energy { return energy > 0 ? "\(kcal(energy)) left" : "Calories reached" }
        if let protein { return protein > 0 ? "\(grams(protein)) protein left" : "Protein reached" }
        return nil
    }

    /// "Alcohol took off 6 points." nil when it took none.
    public static func alcoholLine(_ score: NutritionScore) -> String? {
        let points = score.alcoholPoints.rounded()
        guard points >= 1 else { return nil }
        return points == 1 ? "Alcohol took off 1 point." : "Alcohol took off \(Int(points)) points."
    }

    // MARK: Parts

    /// "7 of 12": points earned of the part's points today (whole).
    public static func points(_ part: NutritionScore.Part) -> String {
        "\(Int(part.points.rounded())) of \(Int(part.maxPoints.rounded()))"
    }

    /// The part with the most room as one line: "Fiber: 16 g – beans, oats, wholegrain bread or
    /// berries lift it". What was measured, not its points: a bare "1 of 4" read as "1 of 4 plants",
    /// and today's re-weighted maximum ("1 of 7") differed from the same part's on a past day.
    /// nil when nothing has room worth a tip.
    public static func roomLine(_ score: NutritionScore) -> String? {
        guard let part = score.mostRoom, let key = part.roomKey else { return nil }
        return "\(title(part.id)): \(roomValue(part, key: key, of: score)) – " + lowercasedFirst(room(key))
    }

    /// What the room line names: the tip's vitamin or mineral ("folate at 55 %"), the variety's
    /// weaker half ("3 food groups", "14 different foods in 7 days"), else the part's value.
    static func roomValue(_ part: NutritionScore.Part, key: String, of score: NutritionScore) -> String {
        switch part.id {
        case .micronutrients:
            let raw = key.split(separator: ".").dropFirst().first.map(String.init) ?? ""
            guard let id = NutritionScoreInput.Micronutrient(rawValue: raw),
                  let micro = score.micronutrients.first(where: { $0.id == id }), let share = micro.share else { return value(part) }
            return "\(lowercasedFirst(name(id))) at \(percent(share))"
        case .variety:
            if key == "variety.groups", let groups = score.variety?.groups { return groupCount(groups) }
            return value(part)
        default:
            return value(part, of: score)
        }
    }

    /// What was measured, in plain units: "1,850 of 2,000 kcal", "22 g", "11 % of calories".
    public static func value(_ part: NutritionScore.Part) -> String {
        switch part.id {
        case .energy, .protein, .trainingFuel:
            let unit = part.id == .energy ? " kcal" : part.id == .protein ? " g" : " g carbs"
            guard let goal = part.goal else { return DisplayNumber.grouped(part.amount) + unit }
            return "\(DisplayNumber.grouped(part.amount)) of \(DisplayNumber.grouped(goal))\(unit)"
        case .proteinMeals:
            let goal = Int((part.goal ?? 0).rounded())
            return "\(Int(part.amount.rounded())) of \(goal) " + (goal == 1 ? "meal" : "meals")
        case .fibre:
            return grams(part.amount)
        case .sugar, .saturatedFat:
            return "\(grams(part.amount)) · \(DisplayNumber.plain(part.measured, decimals: 0)) % of calories"
        case .sodium:
            return DisplayNumber.fixed(part.amount * 2.5 / 1_000, decimals: 1) + " g salt"
        case .fatQuality:
            return DisplayNumber.fixed(part.measured, decimals: 1) + " × the saturated fat"
        case .vegetables, .fruit, .wholeGrains:
            return grams(part.amount) + " a day"
        case .nutsLegumes, .redMeat:
            let portions = DisplayNumber.fixed(part.amount, decimals: 1)
            return portions + (portions == DisplayNumber.fixed(1, decimals: 1) ? " portion a day" : " portions a day")
        case .diversity:
            let count = Int(part.amount.rounded())
            return count == 1 ? "1 plant" : "\(count) plants"
        case .micronutrients:
            let known = Int(part.amount.rounded())
            let total = Int((part.goal ?? part.amount).rounded())
            return "\(percent(part.measured)) of the reference on average · \(known) of \(total) known"
        case .variety:
            let count = Int(part.amount.rounded())
            return (count == 1 ? "1 different food" : "\(count) different foods") + " in 7 days"
        }
    }

    /// `value(_:)` with what the part alone can't say: the variety's food groups ("4 food groups
    /// · 23 different foods in 7 days"; today "so far", or "on a usual day" while today has fewer).
    public static func value(_ part: NutritionScore.Part, of score: NutritionScore) -> String {
        guard part.id == .variety, let variety = score.variety, let groups = variety.groups else { return value(part) }
        let when = variety.isUsualDay ? " on a usual day" : score.state == .soFar ? " so far" : ""
        return groupCount(groups) + when + " · " + value(part)
    }

    /// A second line under a part, when it has one: the vitamins and minerals that are low and
    /// the ones too few foods list ("Low: vitamin D 25 %, folate 55 % · Unknown: zinc"), or the
    /// food groups that would add one to the day ("Fruit, beans & lentils or eggs would add a group.").
    public static func detail(_ part: NutritionScore.Part, of score: NutritionScore) -> String? {
        switch part.id {
        case .micronutrients:
            return micronutrientLine(score)
        case .variety:
            guard let variety = score.variety, let own = variety.dayGroups, Double(own.count) < FoodPattern.fullGroups
            else { return nil }
            let missing = groupPriority.filter { variety.missingGroups.contains($0) }.prefix(3).map(name)
            guard !missing.isEmpty else { return nil }
            return sentence(listed(missing, joiner: "or") + " would add a group")
        default:
            return nil
        }
    }

    /// "Low: vitamin D 25 %, folate 55 % · Unknown: zinc, vitamin B12"; nil when none is low or unknown.
    public static func micronutrientLine(_ score: NutritionScore) -> String? {
        let low = score.lowMicronutrients.map { "\(lowercasedFirst(name($0.id))) \(percent($0.share ?? 0))" }
        let unknown = score.unknownMicronutrients.map { lowercasedFirst(name($0.id)) }
        var parts: [String] = []
        if !low.isEmpty { parts.append("Low: " + low.joined(separator: ", ")) }
        if !unknown.isEmpty { parts.append("Unknown: " + unknown.joined(separator: ", ")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The order missing food groups are named in (plants first: they bring the most of what a
    /// day lacks most often).
    static let groupPriority: [FoodPattern.FoodGroup] = [.vegetables, .fruit, .pulses, .nutsSeeds, .grains, .dairy, .eggs, .meatFish]

    /// "4 food groups", "1 food group" (a usual day's mean rounded).
    static func groupCount(_ groups: Double) -> String {
        let count = Int(groups.rounded())
        return count == 1 ? "1 food group" : "\(count) food groups"
    }

    /// "84 %" of a share (0.84).
    static func percent(_ share: Double) -> String {
        DisplayNumber.plain((share.isFinite ? share : 0) * 100, decimals: 0) + " %"
    }

    /// "a", "a or b", "a, b or c".
    static func listed(_ items: [String], joiner: String) -> String {
        guard let last = items.last else { return "" }
        guard items.count > 1 else { return last }
        return items.dropLast().joined(separator: ", ") + " \(joiner) " + last
    }

    /// Why a part isn't in today's score: "Training fuel: rest day".
    public static func notJudged(_ item: NutritionScore.NotJudged) -> String {
        "\(title(item.id)): " + skip(item.reason)
    }

    public static func skip(_ reason: NutritionScore.Skip) -> String {
        switch reason {
        case .dayRunning: "counts once the day is over"
        case .noGoals: "set your goals to include it"
        case .paused: "coaching is paused"
        case .restDay: "rest day"
        case .noCarbTarget: "no carbs target for the day"
        case .noProteinMealGoal: "set a minimum per meal in My Plan to include it"
        case .fewFacts: "your foods don't list it"
        case .fewDays: "no data yet – it needs 3 logged days in the week"
        case .fewFoodGroups: "most of the week's foods don't say their food group or weight"
        case .fewMicronutrients: "too few foods list vitamins and minerals (unknown, not low)"
        }
    }

    /// The tip of a room key (`NutritionScore.Part.roomKey`).
    public static func room(_ key: String, _ language: FoodLanguage = .english) -> String {
        let tips = roomTips[key] ?? roomTips[String(key.prefix { $0 != "." })] ?? ("", "")
        return language == .german ? tips.de : tips.en
    }

    /// English and German, each at most 90 characters (Hera's tip).
    static let roomTips: [String: (en: String, de: String)] = [
        "energy.under": ("One day under your range changes little – your plan simply carries on.",
                         "Ein Tag unter deinem Bereich ändert wenig – dein Plan geht einfach weiter."),
        "energy.over": ("One day above your range changes little – your plan simply carries on.",
                        "Ein Tag über deinem Bereich ändert wenig – dein Plan geht einfach weiter."),
        "protein": ("Eggs, Greek yogurt, fish, beans or tofu bring a lot of protein.",
                    "Eier, Topfen, Fisch, Bohnen oder Tofu bringen viel Eiweiß."),
        "proteinMeals": ("A protein food at each meal gets you there – eggs, yogurt, fish or tofu.",
                         "Etwas Eiweißreiches zu jeder Mahlzeit hilft – Eier, Joghurt, Fisch oder Tofu."),
        "trainingFuel": ("On training days rice, oats, potatoes or bread fuel the session.",
                         "An Trainingstagen geben Reis, Haferflocken, Erdäpfel oder Brot Energie."),
        "fibre": ("Beans, oats, wholegrain bread or berries lift it.",
                  "Bohnen, Haferflocken, Vollkornbrot oder Beeren bringen mehr davon."),
        "sugar": ("Drinks are the easiest place to save some sugar.", "Bei Getränken lässt sich Zucker am leichtesten sparen."),
        "saturatedFat": ("Olive or rapeseed oil instead of butter helps.", "Oliven- oder Rapsöl statt Butter hilft."),
        "sodium": ("Most salt comes from bread, cheese, cold cuts and ready meals.",
                   "Das meiste Salz steckt in Brot, Käse, Wurst und Fertiggerichten."),
        "fatQuality": ("A handful of nuts or a spoon of olive oil helps.", "Eine Handvoll Nüsse oder ein Löffel Olivenöl hilft."),
        "vegetables": ("One more handful of vegetables with a meal is a good start.",
                       "Eine Handvoll Gemüse mehr zu einer Mahlzeit ist ein guter Anfang."),
        "fruit": ("One more piece of fruit a day is a good start.", "Ein Stück Obst mehr am Tag ist ein guter Anfang."),
        "wholeGrains": ("Oats or wholegrain bread in the morning is an easy start.",
                        "Haferflocken oder Vollkornbrot am Morgen sind ein leichter Anfang."),
        "nutsLegumes": ("A small handful of nuts is already one portion.", "Eine kleine Handvoll Nüsse ist schon eine Portion."),
        "redMeat": ("Fish, poultry or beans are an easy swap now and then.",
                    "Fisch, Geflügel oder Hülsenfrüchte sind ab und zu ein leichter Tausch."),
        "diversity": ("Try one plant this week that you rarely eat.", "Probier diese Woche eine Pflanze, die du selten isst."),
        "micronutrients": ("Vegetables, fruit, beans, nuts and whole grains bring most vitamins and minerals.",
                           "Gemüse, Obst, Hülsenfrüchte, Nüsse und Vollkorn bringen viele Vitamine und Mineralstoffe."),
        "micronutrients.vitaminC": ("Peppers, citrus fruit, berries or broccoli bring vitamin C.",
                                    "Paprika, Zitrusfrüchte, Beeren oder Brokkoli bringen Vitamin C."),
        "micronutrients.vitaminD": ("Oily fish and eggs bring some vitamin D – most of it is made in sunlight.",
                                    "Fetter Fisch und Eier bringen etwas Vitamin D – das meiste entsteht im Sonnenlicht."),
        "micronutrients.vitaminE": ("Nuts, seeds and plant oils such as rapeseed oil bring vitamin E.",
                                    "Nüsse, Samen und Pflanzenöle wie Rapsöl bringen Vitamin E."),
        "micronutrients.vitaminB12": ("Fish, eggs, dairy or fortified foods bring vitamin B12.",
                                      "Fisch, Eier, Milchprodukte oder angereicherte Lebensmittel bringen Vitamin B12."),
        "micronutrients.folate": ("Leafy greens, beans, lentils or oranges bring folate.",
                                  "Blattgemüse, Bohnen, Linsen oder Orangen bringen Folat."),
        "micronutrients.calcium": ("Yogurt, cheese, tofu or a calcium-rich mineral water bring calcium.",
                                   "Joghurt, Käse, Tofu oder calciumreiches Mineralwasser bringen Calcium."),
        "micronutrients.iron": ("Lentils, beans, oats or meat bring iron – vitamin C with them helps.",
                                "Linsen, Bohnen, Haferflocken oder Fleisch bringen Eisen – Vitamin C dazu hilft."),
        "micronutrients.magnesium": ("Nuts, seeds, whole grains and beans bring magnesium.",
                                     "Nüsse, Samen, Vollkorn und Hülsenfrüchte bringen Magnesium."),
        "micronutrients.zinc": ("Meat, cheese, oats, nuts or lentils bring zinc.", "Fleisch, Käse, Haferflocken, Nüsse oder Linsen bringen Zink."),
        "micronutrients.potassium": ("Vegetables, potatoes, beans and fruit such as bananas bring potassium.",
                                     "Gemüse, Erdäpfel, Hülsenfrüchte und Obst wie Bananen bringen Kalium."),
        "variety": ("Swap one usual food this week for one you haven't had in a while.",
                    "Tausch diese Woche ein gewohntes Lebensmittel gegen eines, das du lange nicht hattest."),
        "variety.foods": ("Swap one usual food this week for one you haven't had in a while.",
                          "Tausch diese Woche ein gewohntes Lebensmittel gegen eines, das du lange nicht hattest."),
        "variety.groups": ("Grains, vegetables, fruit, dairy and a protein food make a varied day.",
                           "Getreide, Gemüse, Obst, Milchprodukte und etwas Eiweißreiches ergeben einen bunten Tag."),
    ]

    // MARK: ⓘ

    /// What the score is, for its ⓘ: how it works (`howItWorksText`), then what counts and the sources.
    public static let about = howItWorksText + """
         Only what you log in Nina counts, never Apple Health. It is built on HEI-2020, AHEI-2010, ISSN 2017, \
        ACSM/AND/DC 2016, Schoenfeld & Aragon 2018, WHO 2023, EFSA and FAO 2021; how they are put together is Nina's \
        own choice, and it is not a medical instrument.
        """

    /// A part's ⓘ: what it looks at, the line for all points and where it comes from.
    public static func about(_ id: NutritionScore.PartID) -> String {
        switch id {
        case .energy:
            "What you ate against the day's target from your plan (the day type in the active phase), without the activity bonus. Within your day band – 10 % or 150 kcal, whichever is more – gives all points, 40 % off gives none, above or below alike. Food logs are rarely more exact than that. Source: your plan."
        case .protein:
            "Protein against your target. 90 % counts as reached, the target gives all points, more costs nothing. Source: ISSN position stand 2017 (1.4–2.0 g per kg for active people)."
        case .proteinMeals:
            "Meals that reached your plan's minimum per meal, counted like the meal pills on Today. Source: Schoenfeld & Aragon 2018 (about 0.4 g per kg at four meals). The evidence is modest, so it weighs little."
        case .trainingFuel:
            "On training days: carbs against the day's carbs target. 90 % gives all points, half gives none – that line is Nina's own choice. Source: ACSM/AND/DC 2016 (\u{201C}fuel for the work required\u{201D})."
        case .fibre:
            "Fiber per 1,000 kcal: 12.5 g gives all points, 3 g none. Source: WHO 2023 and EFSA (at least 25 g a day, at 2,000 kcal)."
        case .sugar:
            "The share of your calories from sugar. Nina only knows total sugar, fruit and milk included, so up to 18 % (the EU label reference) gives all points and 36 % none. WHO's 10 % is for added sugar. Sources: WHO 2023, EU regulation 1169/2011."
        case .saturatedFat:
            "The share of your calories from saturated fat: up to 8 % gives all points, 16 % none. Sources: HEI-2020; WHO 2023 advises under 10 %."
        case .sodium:
            "Sodium per 1,000 kcal: up to 1.1 g gives all points, 2.0 g none. On training days 460 mg more are fine – about an hour of sweat. Source: HEI-2020."
        case .fatQuality:
            "Unsaturated against saturated fat: two and a half times as much gives all points, 1.2 times none. Source: HEI-2020."
        case .vegetables:
            "The daily average of 7 days: 240 g gives all points. Potatoes and juice don't count here. Source: WHO (400 g of vegetables and fruit a day)."
        case .fruit:
            "The daily average of 7 days: 160 g gives all points; dried fruit counts double. Source: WHO (400 g of vegetables and fruit a day)."
        case .wholeGrains:
            "Whole grain as dry grain, the daily average of 7 days: 90 g gives all points (75 g for women). Cooked grains count 0.4, wholemeal bread 0.5. Source: AHEI-2010."
        case .nutsLegumes:
            "One portion a day gives all points: 28 g of nuts or 100 g of cooked beans, lentils or tofu (dry ones count 2.5 times). Source: AHEI-2010."
        case .redMeat:
            "Red meat (113 g a portion) and sausages and cold cuts (43 g): none gives all points, 1.5 portions a day none. Source: AHEI-2010."
        case .diversity:
            "Different plants in 7 days – vegetables, fruit, beans, nuts and whole grains: 30 give all points, 5 none. Source: the American Gut Project's 30 plants a week."
        case .micronutrients:
            "Ten vitamins and minerals – vitamins C, D, E and B12, folate, calcium, iron, magnesium, zinc and potassium – against EFSA's reference for your sex and age. Each counts up to its reference: 70 % gives 85 of 100, the reference all, more adds nothing. One counts when foods with 60 % of the day's calories list it; with fewer than 5 of them the part is left out – unknown, not low. Today reads them at the day's pace. Source: EFSA Dietary Reference Values (2017)."
        case .variety:
            "Two halves. The day's food groups – grains and potatoes, beans and lentils, nuts and seeds, dairy, meat and fish, eggs, vegetables, fruit, 15 g each: 5 give all points, 1 none; today counts its groups so far, never fewer than a usual day's. Different foods in 7 days: 20 give all points, 5 none. Source: FAO's Minimum Dietary Diversity for Women (2021); the 20 foods are Nina's own line."
        }
    }

    /// The alcohol deduction's ⓘ.
    public static let aboutAlcohol = "Alcohol takes 0.3 points off per gram, at most 15 – the same rule as Hera's. Source: WHO 2023 (no amount is safe for health)."

    // MARK: Week

    /// "Week score 72 · Good · 5 of 7 days scored", or "3 of 7 days scored – a week's score needs 4"
    /// ("0 of 1 day scored" on a Tuesday). "Week score", not "Week 72": that read like the week's
    /// number (Body counts plan weeks, "week 4 of 15"). The parts of `weekLineParts` joined with
    /// " · " – the spoken line, and the shown one where it fits on one line.
    public static func weekLine(_ week: NutritionWeek) -> String {
        weekLineParts(week).joined(separator: " · ")
    }

    /// The week line in the parts it wraps at: ["Week score 72 · Good", "5 of 7 days scored"], or
    /// one part ("3 of 7 days scored – a week's score needs 4"). Where the line doesn't fit, the
    /// sheet shows each part on its own line, so a wrap never leaves a "·" at a line's end
    /// ("Week score 94 · Excellent ·" / "4 of 4 days scored"). Plain spaces: a part that is too
    /// long for the line at the largest text sizes still wraps between words.
    public static func weekLineParts(_ week: NutritionWeek) -> [String] {
        let scored = scoredDays(week)
        guard let value = week.rounded, let band = week.band else {
            return [scored + " – a week's score needs \(NutritionWeek.minimumDays)"]
        }
        return ["Week score \(value) · \(title(band))", scored]
    }

    /// `weekLine`'s text back in its parts (split at its last " · "), for a view that is handed
    /// the joined line.
    public static func weekLineParts(of line: String) -> [String] {
        guard let separator = line.range(of: " · ", options: .backwards) else { return [line] }
        return [String(line[..<separator.lowerBound]), String(line[separator.upperBound...])]
    }

    // MARK: Hera

    /// The one next step for Hera's file (newest day only): today the protein still to go when it
    /// is 10 g or more, else the tip of the part with the most room – calories left out, since a
    /// day above or below the range has no next step (and none to make up for it); nil when
    /// nothing else has room. Plain numbers (no locale), at most 90 characters, with the score's link.
    public static func heraTip(_ score: NutritionScore, day: DayKey) -> HeraScoreFile.Tip? {
        let url = NinaLink.score(day: day).string
        if score.state == .soFar, let protein = score.left?.protein, protein >= 10 {
            let grams = NumberText.plain(protein.rounded(), decimals: 0)
            return HeraScoreFile.Tip(en: "\(grams) g protein to go today – eggs, yogurt, fish or tofu fit well.",
                                     de: "Heute noch \(grams) g Eiweiß – Eier, Topfen, Fisch oder Tofu passen gut.", url: url)
        }
        guard let key = score.mostRoom(where: { $0.id != .energy })?.roomKey else { return nil }
        return HeraScoreFile.Tip(en: room(key), de: room(key, .german), url: url)
    }

    // MARK: Numbers

    static func kcal(_ value: Double) -> String { DisplayNumber.grouped(value) + " kcal" }
    static func grams(_ value: Double) -> String { DisplayNumber.grouped(value) + " g" }

    static func lowercasedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.lowercased() + text.dropFirst()
    }
}
