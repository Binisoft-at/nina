import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

// The nutrition score's "Vitamins & minerals" (score version 2): each of ten against the markers'
// EFSA reference, capped at it with a gentle curve, averaged over the ones that are known; a
// vitamin is known from 60 % of the day's kcal on and scaled up for the rest; with fewer than 5
// known the part is left out (unknown, never low) and the others count more; today reads them at
// the day's pace; the tip names the lowest, vitamin D last; the sheet, the room line and Ask Nina
// name the low and the unknown ones apart. All numbers are made up.

/// A day like `scoreDay` with each vitamin and mineral at `shares` of its reference (default 1),
/// listed by foods with `known` of the day's kcal (default 1); `missing` ones aren't listed at all.
private func microDay(_ timing: NutritionScoreInput.Timing = .over, energy: Double = 2_000,
                      shares: [NutritionScoreInput.Micronutrient: Double] = [:],
                      known: [NutritionScoreInput.Micronutrient: Double] = [:],
                      missing: Set<NutritionScoreInput.Micronutrient> = []) -> NutritionScoreInput {
    var input = scoreDay(timing, energy: energy, micros: nil)
    for (id, reference) in scoreReferences where !missing.contains(id) {
        let share = known[id] ?? 1
        // Eaten: the share of the reference from the foods that list it.
        input.micronutrients[id] = NutritionScoreInput.Amount((shares[id] ?? 1) * reference * share, share: share)
    }
    return input
}

@Suite("Nutrition score: vitamins and minerals")
struct NutritionScoreMicronutrientTests {
    @Test func theCurveIsGentleNearTheTopAndCapped() {
        let curve = ScoreCurve.micronutrient
        #expect(curve(0) == 0)
        #expect(abs(curve(0.35) - 42.5) < 1e-9)
        #expect(curve(0.7) == 85)
        #expect(abs(curve(0.85) - 92.5) < 1e-9)
        #expect(curve(1) == 100)
        // Capped: more than the reference adds nothing.
        #expect(curve(2.5) == 100)
        #expect(curve(.nan) == 0)
    }

    @Test func theReferencesAreTheMarkersForSexAndAge() {
        #expect(scoreReferences.count == NutritionScoreInput.Micronutrient.allCases.count)
        for id in NutritionScoreInput.Micronutrient.allCases {
            let marker = NutrientMarkers.MarkerID(rawValue: id.rawValue)
            #expect(marker != nil, "\(id)")
            if let marker {
                #expect(scoreReferences[id] == NutrientMarkers.reference(for: marker, person: NutrientMarkers.Person())?.min, "\(id)")
            }
        }
        let woman = NutritionScoreGlue.references(sex: .female, age: 30)
        #expect(woman[.iron] == 16 && woman[.calcium] == 950 && woman[.vitaminC] == 95 && woman[.magnesium] == 300)
        let young = NutritionScoreGlue.references(sex: .male, age: 20)
        #expect(young[.calcium] == 1_000 && young[.iron] == 11 && young[.zinc] == 11.7 && young[.vitaminC] == 110)
        #expect(NutritionScoreGlue.references(sex: .female, age: 55)[.iron] == 11)
    }

    @Test func everyKnownOneCountsUpToItsReference() {
        // Eight at the reference, vitamin D at 20 %, iron at 250 % (counts as 100 %).
        let score = NutritionScoreEngine.score(microDay(shares: [.vitaminD: 0.2, .iron: 2.5]))
        let part = score.part(.micronutrients)
        let vitaminD = 0.2 / 0.7 * 85
        #expect(abs((part?.quality ?? 0) - (900 + vitaminD) / 10) < 1e-9)
        #expect(abs((part?.measured ?? 0) - 9.2 / 10) < 1e-9)
        #expect(part?.amount == 10 && part?.goal == 10)
        #expect(part?.weight == 10)
        // Quality 92: nothing worth a tip.
        #expect(part?.roomKey == nil)
        #expect(score.lowMicronutrients.map(\.id) == [.vitaminD])
        #expect(score.unknownMicronutrients.isEmpty)
        let iron = score.micronutrients.first { $0.id == .iron }
        #expect(abs((iron?.share ?? 0) - 2.5) < 1e-9)
        #expect(iron?.quality == 100)
        #expect(iron?.isLow == false)
        // In the markers' order of the input: vitamins first, then minerals.
        #expect(score.micronutrients.map(\.id) == NutritionScoreInput.Micronutrient.allCases)
    }

    @Test func unknownIsNeverLowAndItsPointsGoToTheOthers() {
        // Every vitamin listed by foods with only half of the kcal: unknown, the part is left out.
        let score = NutritionScoreEngine.score(scoreDay(microShare: 0.5))
        #expect(score.part(.micronutrients) == nil)
        #expect(score.skip(.micronutrients) == .fewMicronutrients)
        #expect(score.micronutrients.count == 10)
        #expect(score.micronutrients.allSatisfy { !$0.isKnown && $0.amount == nil && $0.quality == nil && !$0.isLow })
        #expect(score.unknownMicronutrients.count == 10 && score.lowMicronutrients.isEmpty)
        #expect(score.micronutrients.allSatisfy { abs($0.known - 0.5) < 1e-9 })
        // A rest day without them: 95 − 10 = 85 points judged, each scaled up, the day still 100.
        #expect(score.coverage == 85)
        #expect(abs(score.parts.map(\.maxPoints).reduce(0, +) - 100) < 1e-9)
        if let fibre = score.part(.fibre) { #expect(abs(fibre.maxPoints - 9.0 / 85 * 100) < 1e-9) }
        #expect(score.rounded == 100)
        // None listed at all, or no references: the same – never 0.
        let none = NutritionScoreEngine.score(scoreDay(micros: nil))
        #expect(none.skip(.micronutrients) == .fewMicronutrients && none.rounded == 100)
        var noReferences = scoreDay()
        noReferences.references = [:]
        let unscored = NutritionScoreEngine.score(noReferences)
        #expect(unscored.micronutrients.isEmpty && unscored.skip(.micronutrients) == .fewMicronutrients)
    }

    @Test func eachNutrientNeedsItsOwnData() {
        // Six listed by 60 % of the kcal (just enough), four by 59 %: six known, four unknown.
        let thin: [NutritionScoreInput.Micronutrient: Double] = [.vitaminD: 0.59, .vitaminE: 0.59, .zinc: 0.59, .folate: 0.59]
        var known = thin
        for id in [NutritionScoreInput.Micronutrient.vitaminC, .vitaminB12, .calcium, .iron, .magnesium, .potassium] { known[id] = 0.6 }
        let six = NutritionScoreEngine.score(microDay(known: known))
        #expect(six.part(.micronutrients)?.amount == 6)
        #expect(six.part(.micronutrients)?.goal == 10)
        #expect(Set(six.unknownMicronutrients.map(\.id)) == Set(thin.keys))
        // Five known is enough, four is not.
        let five = NutritionScoreEngine.score(microDay(missing: [.vitaminD, .vitaminE, .zinc, .folate, .iron]))
        #expect(five.part(.micronutrients)?.amount == 5)
        let four = NutritionScoreEngine.score(microDay(missing: [.vitaminD, .vitaminE, .zinc, .folate, .iron, .calcium]))
        #expect(four.part(.micronutrients) == nil)
        #expect(four.skip(.micronutrients) == .fewMicronutrients)
        // The four known ones still say how they did.
        #expect(four.micronutrients.filter(\.isKnown).count == 4)
    }

    @Test func aNutrientIsScaledUpForTheFoodsThatDontListIt() {
        // Half the reference eaten from foods with 62.5 % of the kcal: the day reads 80 %.
        var input = microDay()
        if let reference = scoreReferences[.calcium] {
            input.micronutrients[.calcium] = NutritionScoreInput.Amount(0.5 * reference, share: 0.625)
        }
        let calcium = NutritionScoreEngine.score(input).micronutrients.first { $0.id == .calcium }
        #expect(abs((calcium?.share ?? 0) - 0.8) < 1e-9)
        #expect(abs((calcium?.known ?? 0) - 0.625) < 1e-9)
    }

    @Test func todayReadsThemAtTheDaysPace() {
        // 1,000 of 2,000 kcal so far with half of every reference: at the day's pace that is all of it.
        let half = Dictionary(uniqueKeysWithValues: NutritionScoreInput.Micronutrient.allCases.map { ($0, 0.5) })
        let morning = NutritionScoreEngine.score(microDay(.running, energy: 1_000, shares: half))
        #expect(morning.state == .soFar)
        #expect(morning.part(.micronutrients)?.quality == 100)
        #expect(morning.lowMicronutrients.isEmpty)
        // A past day reads what was eaten: half is half.
        let past = NutritionScoreEngine.score(microDay(energy: 1_000, shares: half))
        #expect(abs((past.micronutrients.first?.share ?? 0) - 0.5) < 1e-9)
        #expect(past.lowMicronutrients.count == 10)
        // Above the target today: never scaled down.
        let full = NutritionScoreEngine.score(microDay(.running, energy: 2_500, shares: half))
        #expect(abs((full.micronutrients.first?.share ?? 0) - 0.5) < 1e-9)
    }

    @Test func theTipNamesTheLowestButVitaminDOnlyWhenNothingElseIsLow() {
        // Folate 30 %, iron 40 %, vitamin D 10 %: the tip is folate's.
        let score = NutritionScoreEngine.score(microDay(shares: [.folate: 0.3, .iron: 0.4, .vitaminD: 0.1]))
        #expect((score.part(.micronutrients)?.quality ?? 100) < NutritionScoreEngine.tipBelow)
        #expect(score.part(.micronutrients)?.roomKey == "micronutrients.folate")
        #expect(score.lowMicronutrients.map(\.id) == [.vitaminD, .folate, .iron])
        // Only vitamin D low: its tip; nothing low: the general one.
        func micro(_ id: NutritionScoreInput.Micronutrient, _ share: Double) -> NutritionScore.Micronutrient {
            NutritionScore.Micronutrient(id: id, amount: share * 10, reference: 10, known: 1, quality: ScoreCurve.micronutrient(share))
        }
        #expect(NutritionScoreEngine.micronutrientRoom([micro(.vitaminD, 0.1), micro(.iron, 0.9)]) == "micronutrients.vitaminD")
        #expect(NutritionScoreEngine.micronutrientRoom([micro(.vitaminD, 0.8), micro(.iron, 0.9)]) == "micronutrients")
        #expect(NutritionScoreEngine.micronutrientRoom([micro(.zinc, 0.5), micro(.iron, 0.2)]) == "micronutrients.iron")
    }

    @Test func aDayLowInVitaminsCostsAtMostTheirTenPoints() {
        let full = NutritionScoreEngine.score(scoreDay(isTraining: true))
        let none = NutritionScoreEngine.score(scoreDay(isTraining: true, micros: 0))
        #expect(none.part(.micronutrients)?.quality == 0)
        #expect(abs((full.value ?? 0) - (none.value ?? 0) - 10) < 1e-9)
        // Brokenly large or negative amounts never trap.
        var broken = scoreDay()
        broken.micronutrients[.iron] = NutritionScoreInput.Amount(.infinity, share: 1)
        broken.micronutrients[.zinc] = NutritionScoreInput.Amount(-3, share: .nan)
        let score = NutritionScoreEngine.score(broken)
        #expect(score.micronutrients.first { $0.id == .iron }?.isKnown == false)
        #expect(score.micronutrients.first { $0.id == .zinc }?.isKnown == false)
        #expect(score.part(.micronutrients)?.amount == 8)
    }

    // MARK: On screen and for Ask Nina

    /// Vitamin D 25 %, folate 40 %, iron 50 %, zinc listed by foods with only 40 % of the kcal.
    private var mixed: NutritionScore {
        NutritionScoreEngine.score(microDay(shares: [.vitaminD: 0.25, .folate: 0.4, .iron: 0.5], known: [.zinc: 0.4]))
    }

    @Test func theSheetNamesTheLowAndTheUnknownOnesApart() {
        let score = mixed
        guard let part = score.part(.micronutrients) else {
            Issue.record("vitamins and minerals are judged")
            return
        }
        #expect(part.quality < NutritionScoreEngine.tipBelow)
        #expect(NutritionScoreCopy.value(part, of: score) == "79 % of the reference on average · 9 of 10 known")
        #expect(NutritionScoreCopy.detail(part, of: score) == "Low: vitamin D 25 %, folate 40 %, iron 50 % · Unknown: zinc")
        // The tip and the room line name the lowest that food can fix: folate, not vitamin D.
        #expect(NutritionScoreCopy.roomLine(score)
            == "Vitamins & minerals: folate at 40 % – leafy greens, beans, lentils or oranges bring folate.")
        let row = NutritionScoreDisplay.sections(score).flatMap(\.rows).first { $0.id == .micronutrients }
        #expect(row?.value == "79 % of the reference on average · 9 of 10 known")
        #expect(row?.detail == "Low: vitamin D 25 %, folate 40 %, iron 50 % · Unknown: zinc")
        #expect(row?.spoken.contains("Unknown: zinc") == true)
        // Nothing low or unknown: no second line.
        let full = NutritionScoreEngine.score(scoreDay())
        #expect(full.part(.micronutrients).flatMap { NutritionScoreCopy.detail($0, of: full) } == nil)
        // Other parts have none.
        #expect(full.part(.fibre).flatMap { NutritionScoreCopy.detail($0, of: full) } == nil)
    }

    @Test func notScoredSaysUnknownNotLow() {
        let score = NutritionScoreEngine.score(scoreDay(microShare: 0.5))
        let row = NutritionScoreDisplay.sections(score).flatMap(\.rows).first { $0.id == .micronutrients }
        #expect(row?.notJudged == "too few foods list vitamins and minerals (unknown, not low)")
        #expect(row?.points == nil && row?.detail == nil && row?.tip == nil)
        #expect(NutritionScoreCopy.notJudgedLine(row?.notJudged ?? "")
            == "Not judged – too few foods list vitamins and minerals (unknown, not low).")
        #expect(NutritionScoreCopy.groupSkip(.fewMicronutrients).contains("unknown, not low"))
        // The day is still scored, without them.
        #expect(score.state == .final && score.rounded == 100)
        #expect(NutritionScoreCopy.about(.micronutrients).contains("Source:"))
    }

    @Test func askNinaGetsEachVitaminAndMineralWithItsStatus() {
        let calendar = AITestData.calendar, today = AITestData.today
        let answer = AIAssistant.nutritionScore(mixed, day: today.adding(days: -1, calendar: calendar), today: today, week: nil,
                                                calendar: calendar)
        let micros = answer["vitamins_minerals"]
        #expect(micros?["scored"] == .bool(true))
        #expect(micros?["why_not_scored"] == nil)
        #expect(micros?["low"] == .array([.string("Vitamin D"), .string("Folate"), .string("Iron")]))
        #expect(micros?["unknown"] == .array([.string("Zinc")]))
        let nutrients = micros?["nutrients"]?.arrayValue ?? []
        #expect(nutrients.count == 10)
        let zinc = nutrients.first { $0["id"] == .string("zinc") }
        #expect(zinc?["status"] == .string("unknown"))
        #expect(zinc?["amount"] == nil && zinc?["percent_of_reference"] == nil)
        let vitaminD = nutrients.first { $0["id"] == .string("vitaminD") }
        #expect(vitaminD?["status"] == .string("low"))
        #expect(vitaminD?["percent_of_reference"] == .number(25))
        let calcium = nutrients.first { $0["id"] == .string("calcium") }
        #expect(calcium?["status"] == .string("fine"))
        #expect(calcium?["reference"] == .string("950 mg") && calcium?["amount"] == .string("950 mg"))
        #expect(micros?["note"]?.stringValue?.contains("not that it is low") == true)
        #expect(micros?["note"]?.stringValue?.contains("pace") == false)
        // The part itself carries the same second line.
        let part = answer["parts"]?.arrayValue?.first { $0["id"] == .string("micronutrients") }
        #expect(part?["name"] == .string("Vitamins & minerals"))
        #expect(part?["detail"] == .string("Low: vitamin D 25 %, folate 40 %, iron 50 % · Unknown: zinc"))
        // How to use it: suggest foods within the goals; unknown isn't low.
        let about = answer["about"]?.stringValue ?? ""
        #expect(about.contains("the goals come first") && about.contains("not that it is low"))

        // Not scored: why, and every one unknown – never a number.
        let unknown = AIAssistant.nutritionScore(NutritionScoreEngine.score(scoreDay(microShare: 0.5)),
                                                 day: today.adding(days: -1, calendar: calendar), today: today, week: nil,
                                                 calendar: calendar)["vitamins_minerals"]
        #expect(unknown?["scored"] == .bool(false))
        #expect(unknown?["why_not_scored"] == .string("too few foods list vitamins and minerals (unknown, not low)"))
        #expect(unknown?["low"] == nil)
        #expect(unknown?["unknown"]?.arrayValue?.count == 10)
        #expect(unknown?["nutrients"]?.arrayValue?.allSatisfy { $0["status"] == .string("unknown") && $0["amount"] == nil } == true)

        // Today: read at the day's pace, and it says so.
        let running = NutritionScoreEngine.score(microDay(.running, energy: 1_000))
        let now = AIAssistant.nutritionScore(running, day: today, today: today, week: nil, calendar: calendar)
        #expect(now["vitamins_minerals"]?["note"]?.stringValue?.contains("day's pace") == true)
    }
}
