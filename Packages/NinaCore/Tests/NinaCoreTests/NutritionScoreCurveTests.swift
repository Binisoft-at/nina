import Foundation
import Testing
@testable import NinaCore

// The nutrition score's curves at their anchor points – the same table as Hera's NutritionEngine
// (nutrition.v1), so both apps read a nutrient the same way – and the plan curves, which agree
// with Adherence (kcal band, protein reached at 90 %).

@Suite("Nutrition score curves")
struct NutritionScoreCurveTests {
    /// (curve, x, expected quality): Hera's anchors and the points halfway between them.
    static let table: [(name: String, curve: ScoreCurve, x: Double, quality: Double)] = [
        ("fibre", .fibre, 3, 0), ("fibre", .fibre, 7.75, 50), ("fibre", .fibre, 12.5, 100), ("fibre", .fibre, 30, 100),
        ("fibre", .fibre, 0, 0),
        ("totalSugar", .totalSugar, 18, 100), ("totalSugar", .totalSugar, 27, 50), ("totalSugar", .totalSugar, 36, 0),
        ("totalSugar", .totalSugar, 5, 100), ("totalSugar", .totalSugar, 50, 0),
        ("freeSugar", .freeSugar, 5, 100), ("freeSugar", .freeSugar, 7.5, 87.5), ("freeSugar", .freeSugar, 10, 75),
        ("freeSugar", .freeSugar, 18, 37.5), ("freeSugar", .freeSugar, 26, 0),
        ("saturatedFat", .saturatedFat, 8, 100), ("saturatedFat", .saturatedFat, 12, 50), ("saturatedFat", .saturatedFat, 16, 0),
        ("sodium", .sodium, 1_100, 100), ("sodium", .sodium, 1_550, 50), ("sodium", .sodium, 2_000, 0),
        ("fatQuality", .fatQuality, 1.2, 0), ("fatQuality", .fatQuality, 1.85, 50), ("fatQuality", .fatQuality, 2.5, 100),
        ("vegetables", .vegetables, 0, 0), ("vegetables", .vegetables, 120, 50), ("vegetables", .vegetables, 240, 100),
        ("vegetables", .vegetables, 500, 100),
        ("fruit", .fruit, 80, 50), ("fruit", .fruit, 160, 100),
        ("wholeGrains", .wholeGrains(goal: 90), 45, 50), ("wholeGrains", .wholeGrains(goal: 90), 90, 100),
        ("wholeGrains women", .wholeGrains(goal: 75), 75, 100), ("wholeGrains women", .wholeGrains(goal: 75), 37.5, 50),
        ("nutsLegumes", .nutsLegumes, 0.5, 50), ("nutsLegumes", .nutsLegumes, 1, 100), ("nutsLegumes", .nutsLegumes, 3, 100),
        ("redMeat", .redMeat, 0, 100), ("redMeat", .redMeat, 0.75, 50), ("redMeat", .redMeat, 1.5, 0), ("redMeat", .redMeat, 4, 0),
        ("diversity", .diversity, 5, 0), ("diversity", .diversity, 17.5, 50), ("diversity", .diversity, 30, 100),
        ("protein", .protein, 0.25, 0), ("protein", .protein, 0.5, 50), ("protein", .protein, 0.9, 90), ("protein", .protein, 1, 100),
        ("protein", .protein, 1.6, 100), ("protein", .protein, 0.1, 0),
        ("trainingFuel", .trainingFuel, 0.5, 0), ("trainingFuel", .trainingFuel, 0.7, 50), ("trainingFuel", .trainingFuel, 0.9, 100),
        ("trainingFuel", .trainingFuel, 1.4, 100),
    ]

    @Test func everyCurveAtItsAnchors() {
        for row in Self.table {
            #expect(abs(row.curve(row.x) - row.quality) < 1e-9, "\(row.name) at \(row.x): \(row.curve(row.x)), expected \(row.quality)")
        }
    }

    @Test func aValueThatIsntANumberGivesNothing() {
        #expect(ScoreCurve.fibre(.nan) == 0)
        #expect(ScoreCurve.redMeat(.infinity) == 0)
        #expect(ScoreCurve(Array<ScoreCurve.Anchor>())(5) == 0)
    }

    @Test func anchorsAreSortedWhateverTheOrder() {
        let curve = ScoreCurve((10, 0), (0, 100))
        #expect(curve(5) == 50)
        #expect(curve.anchors.map(\.x) == [0, 10])
    }

    @Test func energyHasAdherencesBandAndIsSymmetric() {
        let curve = ScoreCurve.energy(target: 2_000)
        // Band max(200, 150) = 200; nothing from 40 % (800 kcal) off.
        #expect(ScoreCurve.energyBand(target: 2_000) == 200)
        #expect(curve(200) == 100)
        #expect(curve(500) == 50)
        #expect(curve(800) == 0)
        #expect(curve(1_200) == 0)
        // A small target: at least ±150 kcal.
        #expect(ScoreCurve.energyBand(target: 1_200) == 150)
        #expect(Adherence.kcalBand(target: 1_200) == ScoreCurve.energyBand(target: 1_200))
        #expect(Adherence.kcalBand(target: 3_100) == ScoreCurve.energyBand(target: 3_100))
    }

    @Test func aTinyTargetStillHasASlope() {
        // 40 % of 300 kcal is inside the 150 kcal band: the zero point moves out to twice the band.
        let curve = ScoreCurve.energy(target: 300)
        #expect(curve(150) == 100)
        #expect(curve(225) == 50)
        #expect(curve(300) == 0)
    }

    @Test func proteinReachedAt90PercentAsAdherenceSays() {
        let target = 150.0
        for eaten in stride(from: 100.0, through: 160, by: 0.5) {
            let reached = Adherence.isProteinReached(eaten: eaten, target: target)
            #expect((ScoreCurve.protein(eaten / target) >= 90 - 1e-9) == reached, "\(eaten) g")
        }
    }
}
