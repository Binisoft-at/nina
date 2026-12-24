import Foundation
import Testing
@testable import NinaCore

// The nutrition score's words: the state lines, the left line, points and values, the ⓘ texts with
// their sources, and a stricter look than VoiceLint at the tips (they're Hera's too, in German):
// no rating of food, no "too much", nothing about making up for a day.

@Suite("Nutrition score words")
struct NutritionScoreCopyTests {
    @Test func headlinesForEveryState() {
        #expect(NutritionScoreCopy.headline(NutritionScore(state: .final, value: 74.4, coverage: 90)) == "Nutrition score 74 · Good")
        #expect(NutritionScoreCopy.headline(NutritionScore(state: .soFar, value: 68, coverage: 50)) == "68 so far")
        #expect(NutritionScoreCopy.headline(NutritionScore(state: .notYet)) == "Log a bit more to see today's score")
        #expect(NutritionScoreCopy.headline(NutritionScore(state: .notScored(.nothingLogged))) == "Not scored – nothing logged")
        for reason in [NutritionScore.Reason.nothingLogged, .tooLittleLogged, .markedIncomplete, .fewFacts, .dayAhead] {
            #expect(!NutritionScoreCopy.reason(reason).isEmpty)
        }
        let notYet = NutritionScoreEngine.score(scoreDay(.running, energy: 400))
        #expect(NutritionScoreCopy.detail(notYet) == "Today's score starts at 667 kcal – 400 kcal so far.")
        #expect(NutritionScoreCopy.detail(NutritionScore(state: .notScored(.tooLittleLogged))) == "Add what's missing?")
        #expect(NutritionScoreCopy.detail(NutritionScore(state: .final, value: 80)) == nil)
    }

    @Test func theDetailSaysWhatWouldLetMorePartsCount() {
        // No goals and only 2 logged days: the nutrients alone (34 points) aren't enough – the
        // foods list everything, so the line must not blame them.
        let noGoals = NutritionScoreEngine.score(scoreDay(hasGoals: false, pattern: FoodPattern(loggedDays: 2, tellingShare: 1)))
        #expect(noGoals.state == .notScored(.fewFacts))
        #expect(NutritionScoreCopy.headline(noGoals) == "Not scored – too few parts can be judged yet")
        #expect(NutritionScoreCopy.detail(noGoals) == "With your goals set, the plan parts count too.")
        // Paused, first days: the food groups are what's missing.
        let firstDays = NutritionScoreEngine.score(scoreDay(isPaused: true, pattern: nil))
        #expect(firstDays.state == .notScored(.fewFacts))
        #expect(NutritionScoreCopy.detail(firstDays) == "This week's foods count from 3 logged days.")
        // Paused, mostly quick kcal entries: the nutrition facts are what's missing.
        let quick = NutritionScoreEngine.score(scoreDay(share: 0.5, isPaused: true, pattern: .balanced))
        #expect(quick.state == .notScored(.fewFacts))
        #expect(NutritionScoreCopy.detail(quick) == "Foods with full nutrition facts help – a quick kcal entry lists nothing else.")
        // "So far": the plan line only when the plan parts are waiting for the evening.
        let running = NutritionScoreEngine.score(scoreDay(.running, energy: 900))
        #expect(NutritionScoreCopy.detail(running) == "The plan parts count once the day is over.")
        let runningNoGoals = NutritionScoreEngine.score(scoreDay(.running, energy: 900, hasGoals: false))
        #expect(runningNoGoals.state == .soFar)
        #expect(NutritionScoreCopy.detail(runningNoGoals) == nil)
        let runningPaused = NutritionScoreEngine.score(scoreDay(.running, energy: 900, isPaused: true))
        #expect(NutritionScoreCopy.detail(runningPaused) == nil)
    }

    @Test func theLeftLineUsesThePlanOnly() {
        #expect(NutritionScoreCopy.leftLine(NutritionScore.Left(energy: 820, protein: 45)) == "820 kcal and 45 g protein left")
        #expect(NutritionScoreCopy.leftLine(NutritionScore.Left(energy: 820, protein: 0)) == "820 kcal left · protein reached")
        #expect(NutritionScoreCopy.leftLine(NutritionScore.Left(energy: 0, protein: 12)) == "12 g protein left · calories reached")
        #expect(NutritionScoreCopy.leftLine(NutritionScore.Left(energy: 0, protein: 0)) == "Calories and protein reached")
        #expect(NutritionScoreCopy.leftLine(NutritionScore.Left(energy: 1_250, protein: nil)) == "1,250 kcal left")
        #expect(NutritionScoreCopy.leftLine(NutritionScore.Left(energy: nil, protein: 30)) == "30 g protein left")
        #expect(NutritionScoreCopy.leftLine(NutritionScore.Left(energy: nil, protein: nil)) == nil)
        #expect(NutritionScoreCopy.leftLine(nil) == nil)
    }

    @Test func partsReadAsPointsValuesAndRoom() {
        let score = NutritionScoreEngine.score(scoreDay(fibre: 15.5, sodium: 2_920, alcohol: 20))
        guard let fibre = score.part(.fibre) else {
            Issue.record("fiber is judged")
            return
        }
        #expect(NutritionScoreCopy.points(fibre) == "\(Int(fibre.points.rounded())) of \(Int(fibre.maxPoints.rounded()))")
        #expect(NutritionScoreCopy.value(fibre) == "16 g")
        // What was measured, not a bare "7 of 12" (which read as grams, or plants).
        #expect(NutritionScoreCopy.roomLine(score) == "Fiber: 16 g – beans, oats, wholegrain bread or berries lift it.")
        #expect(NutritionScoreCopy.alcoholLine(score) == "Alcohol took off 6 points.")
        #expect(NutritionScoreCopy.alcoholLine(NutritionScoreEngine.score(scoreDay())) == nil)
        if let energy = score.part(.energy) { #expect(NutritionScoreCopy.value(energy) == "2,000 of 2,000 kcal") }
        if let salt = score.part(.sodium) { #expect(NutritionScoreCopy.value(salt) == "7.3 g salt") }
        if let meals = score.part(.proteinMeals) { #expect(NutritionScoreCopy.value(meals) == "4 of 4 meals") }
        let one = NutritionScoreEngine.score(scoreDay(meals: .init(reached: 0, count: 1))).part(.proteinMeals)
        #expect(one.map(NutritionScoreCopy.value) == "0 of 1 meal")
        for part in NutritionScoreEngine.score(scoreDay(isTraining: true)).parts {
            #expect(!NutritionScoreCopy.value(part).isEmpty, "\(part.id)")
        }
        #expect(NutritionScoreCopy.notJudged(NutritionScore.NotJudged(id: .trainingFuel, reason: .restDay)) == "Training fuel: rest day")
    }

    @Test func everyRoomKeyHasATipInBothLanguages() {
        var keys = Set(NutritionScore.PartID.allCases.map(\.rawValue))
        keys.remove(NutritionScore.PartID.energy.rawValue)
        keys.formUnion(["energy.over", "energy.under", "sugar.free"])
        for key in keys {
            #expect(!NutritionScoreCopy.room(key).isEmpty, "\(key)")
            #expect(!NutritionScoreCopy.room(key, .german).isEmpty, "\(key)")
        }
        #expect(NutritionScoreCopy.room("sugar.free") == NutritionScoreCopy.room("sugar"))
        #expect(NutritionScoreCopy.room("nothing").isEmpty)
    }

    @Test func theInfoTextsNameTheirSources() {
        let about = NutritionScoreCopy.about
        for source in ["HEI-2020", "AHEI-2010", "ISSN 2017", "ACSM/AND/DC 2016", "Schoenfeld & Aragon 2018", "WHO 2023", "EFSA"] {
            #expect(about.contains(source), "\(source)")
        }
        #expect(about.contains("not a medical instrument"))
        #expect(about.contains("never Apple Health"))
        // The sheet's "How it works" is the ⓘ's first part: the footer under it names the sources.
        let howItWorks = NutritionScoreCopy.howItWorksText
        #expect(about.hasPrefix(howItWorks + " Only what you log in Nina counts"))
        for repeated in ["HEI-2020", "EFSA", "Apple Health", "medical instrument"] {
            #expect(!howItWorks.contains(repeated), "\(repeated)")
        }
        #expect(howItWorks.contains("missing data never counts as 0"))
        #expect(NutritionScoreCopy.about(.trainingFuel).contains("Nina's own choice"))
        #expect(NutritionScoreCopy.about(.energy).contains("without the activity bonus"))
        for id in NutritionScore.PartID.allCases {
            #expect(NutritionScoreCopy.about(id).contains("Source"), "\(id)")
        }
        #expect(NutritionScoreCopy.aboutAlcohol.contains("WHO 2023"))
    }

    @Test func noRatingWordsInTheScoresText() {
        // English and German: words that judge the person or a food, and making up for a day.
        let words = ["too much", "too many", "too high", "too low", "bad", "fail", "cheat", "guilt", "junk", "unhealthy",
                     "should have", "make up for", "burn off", "compensate", "punish", "shame", "forbidden", "sin",
                     "zu viel", "zu hoch", "schlecht", "ungesund", "versagt", "sünde", "verboten", "ausgleichen", "wiedergutmachen"]
        var texts = NutritionScoreCopy.roomTips.values.flatMap { [$0.en, $0.de] }
        texts += NutritionScore.PartID.allCases.flatMap { [NutritionScoreCopy.about($0), NutritionScoreCopy.title($0),
                                                           NutritionScoreCopy.title($0, .german)] }
        texts += [NutritionScoreCopy.about, NutritionScoreCopy.howItWorksText, NutritionScoreCopy.aboutAlcohol]
        texts += [NutritionScore.Reason.nothingLogged, .tooLittleLogged, .markedIncomplete, .fewFacts, .dayAhead].map(NutritionScoreCopy.reason)
        texts += [NutritionScore.Skip.dayRunning, .noGoals, .paused, .restDay, .noCarbTarget, .noProteinMealGoal, .fewFacts, .fewDays,
                  .fewFoodGroups].map(NutritionScoreCopy.skip)
        texts += NutritionScore.Band.allCases.flatMap { [NutritionScoreCopy.title($0), NutritionScoreCopy.title($0, .german)] }
        for text in texts {
            let lower = " " + text.lowercased() + " "
            for word in words {
                let padded = word.contains(" ") ? word : " " + word
                #expect(!lower.contains(padded + " ") && !lower.contains(padded + ".") && !lower.contains(padded + ","),
                        "\"\(word)\" in: \(text)")
            }
        }
    }

    @Test func bandsInBothLanguages() {
        #expect(NutritionScore.Band.allCases.map { NutritionScoreCopy.title($0) } == ["Excellent", "Good", "Fair", "Room to grow"])
        #expect(NutritionScore.Band.allCases.map { NutritionScoreCopy.title($0, .german) } == ["Ausgezeichnet", "Gut", "Mittel", "Luft nach oben"])
        #expect(NutritionScore.Group.allCases.map(NutritionScoreCopy.title) == ["Your plan", "Food quality", "This week's foods"])
    }
}
