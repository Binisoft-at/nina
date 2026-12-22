import Foundation

// The reference values behind the markers, for healthy adults (not pregnant or breastfeeding).
// Sources, checked value by value:
// - EFSA, Dietary Reference Values for nutrients – Summary report (2017, updated 2019), and the
//   opinions it sums up: carbohydrates and dietary fibre (2010), water (2010), protein (2012),
//   vitamin C (2013), folate (2014), zinc (2014), calcium (2015), iron (2015), magnesium (2015),
//   vitamin A (2015), vitamin E (2015), cobalamin/B12 (2015), potassium (2016), vitamin D (2016),
//   sodium (2019); the safety of caffeine (2015).
// - WHO guidelines: sodium intake for adults and children (2012), sugars intake (2015), saturated
//   and trans fatty acid intake (2023); WHO/Europe on alcohol (2023): no safe level.
// - DGE (German Nutrition Society): fiber at least 30 g, mentioned next to EFSA's 25 g.
// Where men's and women's values differ, the profile's sex picks; without it the lower value is
// used (the info sheet says so). Cholesterol, mono- and polyunsaturated fat have no reference
// value of this kind, so they are no markers.

extension NutrientMarkers {
    static let proteinDetail = "EFSA's population reference intake for adults (2012): 0.83 g of protein per kg of body weight a day."

    /// The reference for a marker and a person; nil for protein without a known weight.
    public static func reference(for id: MarkerID, person: Person) -> Reference? {
        let sex = person.sex
        switch id {
        case .protein:
            guard let weight = person.weightKg else { return nil }
            return Reference(min: (weight * 0.83).rounded(), source: "EFSA 2012", detail: proteinDetail,
                             note: "0.83 g per kg of your weight")
        case .fiber:
            return Reference(min: 25, source: "EFSA 2010",
                             detail: "EFSA's adequate intake for adults (2010): 25 g of fiber a day. The German DGE suggests at least 30 g.")
        case .water:
            let liters = sex == .male ? 2.5 : 2.0
            return Reference(min: liters, source: "EFSA 2010",
                             detail: "EFSA's adequate intake (2010): 2.0 l of water a day for women and 2.5 l for men, from drinks and food together.",
                             note: sexNote(sex, male: "men", female: "women", unspecified: "the lower value (men: 2.5 l)"))
        case .salt:
            return Reference(max: 5, source: "WHO 2012",
                             detail: "WHO's guideline (2012): under 5 g of salt (2 g of sodium) a day. EFSA (2019) calls 2 g of sodium safe and enough for adults.")
        case .saturatedFat:
            return Reference(max: 10, source: "WHO 2023",
                             detail: "WHO's guideline (2023): saturated fat under 10 % of your calories.")
        case .transFat:
            return Reference(max: 1, source: "WHO 2023",
                             detail: "WHO's guideline (2023): trans fat under 1 % of your calories.")
        case .sugar:
            return Reference(source: "WHO 2015",
                             detail: "WHO's guideline (2015) limits free sugars – added sugar, honey, syrups and juice – to under 10 % of your calories. Nina sees total sugar, including the sugar in fruit and milk, so it only shows it.")
        case .caffeine:
            return Reference(max: 400, source: "EFSA 2015",
                             detail: "EFSA's safety opinion (2015): up to 400 mg of caffeine a day is fine for healthy adults (200 mg when pregnant).")
        case .alcohol:
            return Reference(source: "WHO 2023",
                             detail: "WHO (2023): there is no amount of alcohol that is safe for health – less is better. Nina only shows how much.")
        case .potassium:
            return Reference(min: 3500, source: "EFSA 2016",
                             detail: "EFSA's adequate intake for adults (2016): 3,500 mg of potassium a day.")
        case .calcium:
            let young = (person.age ?? 25) < 25
            return Reference(min: young ? 1000 : 950, source: "EFSA 2015",
                             detail: "EFSA's population reference intake (2015): 1,000 mg of calcium a day from 18 to 24, 950 mg from 25.",
                             note: young ? "ages 18 to 24" : "from age 25")
        case .iron:
            let female = sex == .female && (person.age ?? 0) < 50
            return Reference(min: female ? 16 : 11, source: "EFSA 2015",
                             detail: "EFSA's population reference intake (2015): 11 mg of iron a day for men and for women after menopause, 16 mg for women before.",
                             note: female ? "women before menopause" : sexNote(sex, male: "men", female: "women after menopause",
                                                                              unspecified: "the lower value (women before menopause: 16 mg)"))
        case .magnesium:
            return Reference(min: sex == .male ? 350 : 300, source: "EFSA 2015",
                             detail: "EFSA's adequate intake (2015): 350 mg of magnesium a day for men, 300 mg for women.",
                             note: sexNote(sex, male: "men", female: "women", unspecified: "the lower value (men: 350 mg)"))
        case .zinc:
            return Reference(min: sex == .male ? 11.7 : 9.3, source: "EFSA 2014",
                             detail: "EFSA's population reference intake (2014) depends on phytate (whole grains, legumes): 7.5–12.7 mg of zinc a day for women and 9.4–16.3 mg for men. Nina uses the values for a moderate intake: 9.3 mg and 11.7 mg.",
                             note: sexNote(sex, male: "men, moderate phytate", female: "women, moderate phytate",
                                           unspecified: "the lower value (men: 11.7 mg)"))
        case .vitaminA:
            return Reference(min: sex == .male ? 750 : 650, source: "EFSA 2015",
                             detail: "EFSA's population reference intake (2015): 750 µg of vitamin A a day for men, 650 µg for women.",
                             note: sexNote(sex, male: "men", female: "women", unspecified: "the lower value (men: 750 µg)"))
        case .vitaminC:
            return Reference(min: sex == .male ? 110 : 95, source: "EFSA 2013",
                             detail: "EFSA's population reference intake (2013): 110 mg of vitamin C a day for men, 95 mg for women.",
                             note: sexNote(sex, male: "men", female: "women", unspecified: "the lower value (men: 110 mg)"))
        case .vitaminD:
            return Reference(min: 15, source: "EFSA 2016",
                             detail: "EFSA's adequate intake (2016): 15 µg of vitamin D a day, assuming little sun on the skin. Most vitamin D is made in the skin in sunlight.")
        case .vitaminE:
            return Reference(min: sex == .male ? 13 : 11, source: "EFSA 2015",
                             detail: "EFSA's adequate intake (2015): 13 mg of vitamin E a day for men, 11 mg for women.",
                             note: sexNote(sex, male: "men", female: "women", unspecified: "the lower value (men: 13 mg)"))
        case .vitaminB12:
            return Reference(min: 4, source: "EFSA 2015",
                             detail: "EFSA's adequate intake (2015): 4 µg of vitamin B12 a day.")
        case .folate:
            return Reference(min: 330, source: "EFSA 2014",
                             detail: "EFSA's population reference intake (2014): 330 µg of folate a day.")
        }
    }

    /// Who a value that depends on sex applies to; without a sex, that it's the lower value.
    static func sexNote(_ sex: Sex, male: String, female: String, unspecified: String) -> String {
        switch sex {
        case .male: male
        case .female: female
        case .unspecified: unspecified
        }
    }

    /// A line of the sources list: a marker and who says what about it.
    public struct Source: Equatable, Sendable, Identifiable {
        public var id: MarkerID
        public var text: String

        public init(id: MarkerID, text: String) {
            self.id = id
            self.text = text
        }
    }

    /// The sources list of the info sheet: every marker's reference, one line each.
    public static func sources(person: Person) -> [Source] {
        MarkerID.allCases.map { id in
            Source(id: id, text: reference(for: id, person: person)?.detail ?? proteinDetail)
        }
    }

    /// "These are reference values for healthy adults …": shown with every marker list.
    public static let notADiagnosis = "These are reference values for healthy adults, compared with what you logged – "
        + "not a medical test or a diagnosis. Blood values can differ; if something worries you, ask your doctor."

    /// How the markers are worked out, for the info sheet.
    public static let method = "Each marker averages your last 7 finished days (or 28, when the week is thin). Foods that "
        + "don't list a nutrient count as unknown, so a marker needs at least 4 logged days and 60 % of your calories "
        + "from foods with a value for it – otherwise it says Not enough data. Days marked Not Everything Is Logged are "
        + "left out. Where men's and women's values differ, Nina uses the sex in Goals; without it, the lower value."
}
