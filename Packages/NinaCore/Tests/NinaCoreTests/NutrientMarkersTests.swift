import Foundation
import Testing
@testable import NinaCore

// Made-up diary days: whole-food days of 2,000 kcal with every nutrient listed, unless a test says
// otherwise.

private let markerCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    return calendar
}()

/// 2030-03-17 is a Sunday; the windows end on it.
private let markerEnd = DayKey(year: 2030, month: 3, day: 17)

/// A logged day `offset` days before the end with these nutrients (energy 2,000 unless given) and
/// all of the energy from foods listing each of them.
private func markerDay(_ offset: Int, _ values: [Nutrient: Double], water: Double = 0, incomplete: Bool = false,
                       coverage: Double = 1) -> NutritionDay {
    var all = values
    if all[.energy] == nil { all[.energy] = 2000 }
    let energy = all[.energy] ?? 0
    var known: [Nutrient: Double] = [:]
    for nutrient in all.keys where nutrient != .energy { known[nutrient] = energy * coverage }
    return NutritionDay(day: markerEnd.adding(days: -offset, calendar: markerCalendar), eaten: NutrientValues(all),
                        knownEnergy: known, eatenCount: 4, water: water, isIncomplete: incomplete)
}

private func marker(_ id: NutrientMarkers.MarkerID, in markers: [NutrientMarkers.Marker]) -> NutrientMarkers.Marker? {
    markers.first { $0.id == id }
}

@Suite("Nutrient markers")
struct NutrientMarkersTests {
    @Test func referenceValuesForWomenMenAndUnspecified() throws {
        let woman = NutrientMarkers.Person(sex: .female, age: 30, weightKg: 70)
        let man = NutrientMarkers.Person(sex: .male, age: 40, weightKg: 80)
        let neutral = NutrientMarkers.Person()
        func minimum(_ id: NutrientMarkers.MarkerID, _ person: NutrientMarkers.Person) -> Double? {
            NutrientMarkers.reference(for: id, person: person)?.min
        }
        func maximum(_ id: NutrientMarkers.MarkerID, _ person: NutrientMarkers.Person) -> Double? {
            NutrientMarkers.reference(for: id, person: person)?.max
        }
        // EFSA values that differ by sex.
        #expect(minimum(.iron, woman) == 16)
        #expect(minimum(.iron, man) == 11)
        #expect(minimum(.iron, NutrientMarkers.Person(sex: .female, age: 55)) == 11)
        #expect(minimum(.magnesium, woman) == 300)
        #expect(minimum(.magnesium, man) == 350)
        #expect(minimum(.zinc, woman) == 9.3)
        #expect(minimum(.zinc, man) == 11.7)
        #expect(minimum(.vitaminC, woman) == 95)
        #expect(minimum(.vitaminC, man) == 110)
        #expect(minimum(.vitaminE, woman) == 11)
        #expect(minimum(.vitaminE, man) == 13)
        #expect(minimum(.water, woman) == 2.0)
        #expect(minimum(.water, man) == 2.5)
        // Without a sex: the lower value.
        #expect(minimum(.iron, neutral) == 11)
        #expect(minimum(.magnesium, neutral) == 300)
        #expect(minimum(.vitaminC, neutral) == 95)
        #expect(minimum(.zinc, neutral) == 9.3)
        // Calcium by age.
        #expect(minimum(.calcium, NutrientMarkers.Person(age: 20)) == 1000)
        #expect(minimum(.calcium, woman) == 950)
        #expect(minimum(.calcium, neutral) == 950)
        // The same for everyone.
        #expect(minimum(.fiber, neutral) == 25)
        #expect(minimum(.potassium, neutral) == 3500)
        #expect(minimum(.vitaminD, neutral) == 15)
        #expect(minimum(.vitaminB12, neutral) == 4)
        #expect(minimum(.folate, neutral) == 330)
        #expect(maximum(.salt, neutral) == 5)
        #expect(maximum(.saturatedFat, neutral) == 10)
        #expect(maximum(.transFat, neutral) == 1)
        #expect(maximum(.caffeine, neutral) == 400)
        // Information only: no range.
        let sugar = try #require(NutrientMarkers.reference(for: .sugar, person: neutral))
        #expect(sugar.min == nil && sugar.max == nil)
        let alcohol = try #require(NutrientMarkers.reference(for: .alcohol, person: neutral))
        #expect(alcohol.min == nil && alcohol.max == nil)
        // Protein: 0.83 g per kg, only with a weight.
        #expect(minimum(.protein, woman) == 58)
        #expect(NutrientMarkers.reference(for: .protein, person: neutral) == nil)
        // Every reference names its source.
        for id in NutrientMarkers.MarkerID.allCases {
            let reference = NutrientMarkers.reference(for: id, person: woman)
            #expect(reference?.source.isEmpty == false, "\(id)")
            #expect(reference?.detail.isEmpty == false, "\(id)")
        }
    }

    @Test func lowFiberWithAPlainExplanation() throws {
        let days = (0..<7).map { markerDay($0, [.fiber: 18]) }
        let markers = NutrientMarkers.markers(days, through: markerEnd, person: NutrientMarkers.Person(sex: .female, age: 30),
                                              calendar: markerCalendar)
        let fiber = try #require(marker(.fiber, in: markers))
        #expect(fiber.status == .low)
        #expect(fiber.basis == .week)
        #expect(fiber.week.days == 7)
        #expect(fiber.week.coverage == 1)
        #expect(fiber.value == 18)
        #expect(fiber.valueText == "18 g")
        #expect(fiber.rangeText == "at least 25 g")
        #expect(fiber.explanation == "Fiber 18 g a day – aim for at least 25 g. Whole grains, beans, vegetables and fruit help.")
        #expect(fiber.source == "EFSA 2010")
        #expect(fiber.isClearlyOut(17))
        #expect(!fiber.isClearlyOut(18))
        // Enough: in range, said plainly.
        let good = NutrientMarkers.markers((0..<7).map { markerDay($0, [.fiber: 31]) }, through: markerEnd,
                                           person: NutrientMarkers.Person(), calendar: markerCalendar)
        #expect(marker(.fiber, in: good)?.status == .inRange)
        #expect(marker(.fiber, in: good)?.explanation == "Fiber 31 g a day – at or above the 25 g to aim for.")
    }

    @Test func notEnoughDataWithLowCoverageOrFewDays() throws {
        // Only half of the calories from foods that list fiber.
        let thin = (0..<7).map { markerDay($0, [.fiber: 10], coverage: 0.5) }
        let markers = NutrientMarkers.markers(thin, through: markerEnd, person: NutrientMarkers.Person(), calendar: markerCalendar)
        let fiber = try #require(marker(.fiber, in: markers))
        #expect(fiber.status == .notEnoughData)
        #expect(fiber.coverage == 0.5)
        #expect(fiber.explanation == "Only 50 % of your calories came from foods with a fiber value – not enough to say.")

        // Three days in 4 weeks.
        let few = (0..<3).map { markerDay($0 * 5, [.fiber: 30]) }
        let sparse = NutrientMarkers.markers(few, through: markerEnd, person: NutrientMarkers.Person(), calendar: markerCalendar)
        #expect(marker(.fiber, in: sparse)?.status == .notEnoughData)
        #expect(marker(.fiber, in: sparse)?.explanation == "Log at least 4 days to see this.")
        #expect(NutrientMarkers.top(sparse).isEmpty)

        // A thin week falls back to the 4 weeks.
        let month = [markerDay(1, [.fiber: 30])] + (8..<14).map { markerDay($0, [.fiber: 30]) }
        let fallback = NutrientMarkers.markers(month, through: markerEnd, person: NutrientMarkers.Person(), calendar: markerCalendar)
        let monthly = try #require(marker(.fiber, in: fallback))
        #expect(monthly.week.status == .notEnoughData)
        #expect(monthly.basis == .month)
        #expect(monthly.month.days == 7)
        #expect(monthly.status == .inRange)

        // Days marked incomplete, days after the end and other days of the window don't count.
        let marked = (0..<7).map { markerDay($0, [.fiber: 10], incomplete: $0 > 2) } + [markerDay(-1, [.fiber: 99])]
        let partial = NutrientMarkers.markers(marked, through: markerEnd, person: NutrientMarkers.Person(), calendar: markerCalendar)
        #expect(marker(.fiber, in: partial)?.week.days == 3)
        #expect(marker(.fiber, in: partial)?.status == .notEnoughData)
    }

    @Test func saltAndFatShares() throws {
        // 3,000 mg sodium = 7.5 g salt; 30 g saturated fat of 2,000 kcal = 13.5 %.
        let days = (0..<7).map { markerDay($0, [.sodium: 3000, .saturatedFat: 30, .transFat: 1, .sugar: 100]) }
        let markers = NutrientMarkers.markers(days, through: markerEnd, person: NutrientMarkers.Person(), calendar: markerCalendar)
        let salt = try #require(marker(.salt, in: markers))
        #expect(salt.value == 7.5)
        #expect(salt.status == .high)
        #expect(salt.unit == .grams)
        #expect(salt.explanation == "Salt 7.5 g a day – WHO advises under 5 g. Bread, cheese, sausages and ready meals add up.")
        let saturated = try #require(marker(.saturatedFat, in: markers))
        #expect(abs((saturated.value ?? 0) - 13.5) < 1e-9)
        #expect(saturated.status == .high)
        #expect(saturated.valueText == "14 %")
        let trans = try #require(marker(.transFat, in: markers))
        #expect(abs((trans.value ?? 0) - 0.45) < 1e-9)
        #expect(trans.status == .inRange)
        // Sugar: 20 % of energy, shown but not judged.
        let sugar = try #require(marker(.sugar, in: markers))
        #expect(sugar.status == .info)
        #expect(sugar.explanation.contains("free sugars"))

        // The share is of the calories from foods that list saturated fat: 20 g of the 1,500 kcal known.
        let partial = (0..<7).map { offset -> NutritionDay in
            var day = markerDay(offset, [.saturatedFat: 20])
            day.knownEnergy[.saturatedFat] = 1500
            return day
        }
        let share = NutrientMarkers.markers(partial, through: markerEnd, person: NutrientMarkers.Person(), calendar: markerCalendar)
        #expect(abs((marker(.saturatedFat, in: share)?.value ?? 0) - 12) < 1e-9)
        #expect(marker(.saturatedFat, in: share)?.coverage == 0.75)
    }

    @Test func proteinNeedsAWeightAndShowsThePlanTarget() throws {
        let days = (0..<7).map { markerDay($0, [.protein: 50]) }
        let unknown = NutrientMarkers.markers(days, through: markerEnd, person: NutrientMarkers.Person(), calendar: markerCalendar)
        let missing = try #require(marker(.protein, in: unknown))
        #expect(missing.status == .notEnoughData)
        #expect(missing.explanation.contains("Log your weight"))

        let person = NutrientMarkers.Person(sex: .female, age: 34, weightKg: 70, proteinTarget: 120)
        let known = NutrientMarkers.markers(days, through: markerEnd, person: person, calendar: markerCalendar)
        let protein = try #require(marker(.protein, in: known))
        #expect(protein.reference.min == 58)
        #expect(protein.status == .low)
        #expect(protein.personalTarget == 120)
        #expect(abs((protein.perKilogram ?? 0) - 50.0 / 70) < 1e-9)
        #expect(protein.explanation.hasPrefix("Protein 50 g a day (0.7 g per kg) – EFSA's minimum for your weight is 58 g."))
        #expect(protein.explanation.hasSuffix("Your goal is 120 g."))
    }

    @Test func waterCountsTheLogAndFood() throws {
        // 1,500 ml logged + 600 g of water in food = 2.1 l.
        let days = (0..<6).map { markerDay($0, [.water: 600], water: 1500) } + [markerDay(6, [.water: 600])]
        let markers = NutrientMarkers.markers(days, through: markerEnd, person: NutrientMarkers.Person(sex: .male),
                                              calendar: markerCalendar)
        let water = try #require(marker(.water, in: markers))
        #expect(water.week.days == 6)
        #expect(abs((water.value ?? 0) - 2.1) < 1e-9)
        #expect(water.status == .low)
        #expect(water.valueText == "2.1 l")
        #expect(water.rangeText == "at least 2.5 l")
        // Without water logged there is nothing to say.
        let dry = NutrientMarkers.markers((0..<7).map { markerDay($0, [.water: 600]) }, through: markerEnd,
                                          person: NutrientMarkers.Person(), calendar: markerCalendar)
        #expect(marker(.water, in: dry)?.status == .notEnoughData)
    }

    @Test func todayAndTheCardOrder() throws {
        let person = NutrientMarkers.Person(sex: .female, age: 30, weightKg: 65)
        var days = (1...7).map {
            markerDay($0, [.fiber: 30, .sodium: 2800, .potassium: 2000, .calcium: 1000, .protein: 90, .vitaminD: 3, .caffeine: 150])
        }
        let current = markerDay(0, [.sodium: 3600, .caffeine: 450, .fiber: 12])
        days.append(current)
        let end = markerEnd.adding(days: -1, calendar: markerCalendar)
        let markers = NutrientMarkers.markers(days, through: end, current: markerEnd, person: person, calendar: markerCalendar)
        let salt = try #require(marker(.salt, in: markers))
        #expect(salt.today == 9)
        #expect(salt.todayStatus == .high)
        #expect(marker(.fiber, in: markers)?.todayStatus == nil)
        #expect(marker(.caffeine, in: markers)?.todayStatus == .high)
        // Today doesn't count in the averages.
        #expect(salt.value == 7)
        #expect(salt.week.days == 7)

        let top = NutrientMarkers.top(markers)
        #expect(top.count == 6)
        // Vitamin D (80 % under) first, then potassium (43 % under), then salt (40 % over); then
        // the ones in range by priority.
        #expect(top.map(\.id) == [.vitaminD, .potassium, .salt, .fiber, .protein, .calcium])
        #expect(!top.contains { $0.status == .notEnoughData })
        #expect(NutrientMarkers.hiddenOutOfRange(markers) == 0)
        // At most 2 out of range: the third goes to "All Markers"; with 1 in range, the card
        // fills up with the ones out of range again.
        #expect(NutrientMarkers.top(markers, count: 4, maximumOut: 2).map(\.id) == [.vitaminD, .potassium, .fiber, .protein])
        #expect(NutrientMarkers.hiddenOutOfRange(markers, count: 4, maximumOut: 2) == 1)
        let fewInRange = markers.filter { $0.status.isOut || $0.id == .fiber }
        #expect(NutrientMarkers.top(fewInRange, count: 4, maximumOut: 2).map(\.id) == [.vitaminD, .potassium, .salt, .fiber])
        let summary = top[0].summary
        #expect(summary == "Vitamin D: 3 µg a day (7-day average) – low; reference at least 15 µg (EFSA 2016).")
    }

    @Test func scaleAndNumbers() {
        let reference = NutrientMarkers.Reference(min: 25, source: "EFSA 2010", detail: "")
        let scale = NutrientMarkers.scale(value: 20, reference: reference)
        #expect(scale.upper == 40)
        #expect(scale.line == 25.0 / 40)
        #expect(scale.position == 0.5)
        #expect(scale.bandEnd == 1)
        let limit = NutrientMarkers.scale(value: 9, reference: NutrientMarkers.Reference(max: 5, source: "", detail: ""))
        #expect(limit.upper == 9.9)
        #expect(limit.position == 9 / 9.9)
        #expect(limit.bandStart == 0)
        #expect(NutrientMarkers.amountText(2650, .milligrams) == "2,650 mg")
        #expect(NutrientMarkers.amountText(0.456, .micrograms) == "0.46 µg")
        #expect(NutrientMarkers.amountText(9.34, .milligrams) == "9.3 mg")
        #expect(NutrientMarkers.rounded(24.6) == 25)
        #expect(NutrientMarkers.rangeText(.caffeine, reference: NutrientMarkers.Reference(max: 400, source: "", detail: "")) == "up to 400 mg")
    }

    @Test func dayFromEntries() throws {
        let day = DayKey(year: 2030, month: 3, day: 12)
        let time = { (hour: Int, minute: Int) -> Date in
            day.date(minutes: hour * 60 + minute, calendar: markerCalendar)
        }
        let entries: [NutritionDay.Entry] = [
            NutritionDay.Entry(EntryFacts(day: day, meal: "breakfast", nutrients: NutrientValues([.energy: 400, .protein: 30, .fiber: 8]),
                                          name: "Oats", category: .cereals, time: time(7, 30)), planKey: "rule:a:2030-03-12"),
            NutritionDay.Entry(EntryFacts(day: day, meal: "breakfast", status: .skipped, nutrients: NutrientValues([.energy: 100]),
                                          name: "Banana", category: .fruit, time: time(7, 30)), planKey: "rule:a:2030-03-12"),
            NutritionDay.Entry(EntryFacts(day: day, meal: "lunch", nutrients: NutrientValues([.energy: 600, .protein: 40]),
                                          name: "Lentils", category: .legumes, time: time(12, 30))),
            NutritionDay.Entry(EntryFacts(day: day, meal: "snack", status: .skipped, nutrients: NutrientValues([.energy: 200]),
                                          name: "Skyr", category: .dairy, time: time(16, 0)), planKey: "rule:b:2030-03-12"),
            NutritionDay.Entry(EntryFacts(day: day, meal: "dinner", status: .planned, nutrients: NutrientValues([.energy: 700]),
                                          name: "Pasta", category: .dishes, time: time(19, 0))),
            // 00:30 the night after, with the day starting at 3:00.
            NutritionDay.Entry(EntryFacts(day: day, meal: "snack", nutrients: NutrientValues([.energy: 300, .alcohol: 20]),
                                          name: "Wine", category: .alcohol, time: time(24, 30))),
            NutritionDay.Entry(EntryFacts(day: day.adding(days: 1, calendar: markerCalendar), meal: "lunch",
                                          nutrients: NutrientValues([.energy: 999]), name: "Other day", time: time(36, 0))),
        ]
        let built = NutritionDay(day: day, entries: entries, water: 1250, dayStartHour: 3, calendar: markerCalendar)
        #expect(built.eatenCount == 3)
        #expect(built.energy == 1300)
        #expect(built.water == 1250)
        #expect(built.eaten.value(.protein) == 70)
        #expect(built.byMeal["breakfast"]?.value(.protein) == 30)
        #expect(built.proteinMeals(minimum: 25) == 2)
        #expect(built.vegetableEntries == 1)
        #expect(built.groupedEntries == 3)
        // Fiber listed by 400 of 1,300 kcal; protein by 1,000.
        #expect(abs(built.coverage(.fiber) - 400.0 / 1300) < 1e-9)
        #expect(abs(built.coverage(.protein) - 1000.0 / 1300) < 1e-9)
        #expect(built.bites.map(\.minutes) == [450, 750, 1470])
        #expect(built.energy(from: NutritionPatterns.lateMinutes) == 300)
        #expect(built.energy(before: NutritionPatterns.breakfastEndMinutes) == 400)
        // Planned meals: routine a (one food eaten) eaten, routine b skipped, dinner still planned.
        #expect(built.plannedMeals.map(\.id) == ["rule:a:2030-03-12", "rule:b:2030-03-12", "meal:dinner"])
        #expect(built.plannedMeals.map(\.state) == [.eaten, .skipped, .open])
        #expect(built.plannedMeals.map(\.isRoutine) == [true, true, false])

        let range = NutritionDay.days(from: day, through: day.adding(days: 2, calendar: markerCalendar), entries: entries,
                                      water: [day: 500], incomplete: [day], calendar: markerCalendar)
        #expect(range.count == 3)
        #expect(range[0].isIncomplete && !range[0].counts)
        #expect(range[1].energy == 999)
        #expect(!range[2].isLogged)
    }

    @Test func everyMarkerHasTextsAndASource() {
        let full: [Nutrient: Double] = [.protein: 90, .fiber: 30, .water: 800, .sodium: 1800, .saturatedFat: 18, .transFat: 1,
                                        .sugar: 50, .caffeine: 200, .alcohol: 5, .potassium: 3600, .calcium: 1000, .iron: 15,
                                        .magnesium: 320, .zinc: 10, .vitaminA: 700, .vitaminC: 120, .vitaminD: 5, .vitaminE: 12,
                                        .vitaminB12: 5, .folate: 350]
        let days = (0..<10).map { markerDay($0, full, water: 1500) }
        let markers = NutrientMarkers.markers(days, through: markerEnd, person: NutrientMarkers.Person(sex: .female, age: 30, weightKg: 70),
                                              calendar: markerCalendar)
        #expect(markers.count == NutrientMarkers.MarkerID.allCases.count)
        // Vitamin A isn't a marker: the catalog's RAE and EFSA's RE count carotenes differently.
        #expect(!NutrientMarkers.MarkerID.allCases.map(\.nutrient).contains(.vitaminA))
        for marker in markers {
            #expect(marker.status != .notEnoughData, "\(marker.id)")
            #expect(!marker.explanation.isEmpty, "\(marker.id)")
            #expect(!marker.source.isEmpty, "\(marker.id)")
            #expect(!marker.summary.isEmpty, "\(marker.id)")
        }
        #expect(marker(.iron, in: markers)?.status == .low)
        #expect(marker(.vitaminD, in: markers)?.status == .low)
        #expect(marker(.alcohol, in: markers)?.status == .info)
        #expect(marker(.caffeine, in: markers)?.explanation == "Caffeine 200 mg a day – within the 400 mg EFSA calls fine for healthy adults.")
        #expect(NutrientMarkers.sources(person: NutrientMarkers.Person()).count == NutrientMarkers.MarkerID.allCases.count)
    }
}
