import Foundation
import Testing
@testable import NinaCore

// The nutrition score on screen (round 10, wave 2): the ring never shows 0 for a day without a
// score, the row and the sheet's header say the same as the copy, the groups add up to the score,
// parts left out say why (once per group when the whole group waits), and alcohol shows only with
// a score it came off.

@Suite("Nutrition score on screen")
struct NutritionScoreDisplayTests {
    @Test func theRingNeverShowsZeroForADayWithoutAScore() {
        let final = NutritionScoreDisplay.Ring(NutritionScore(state: .final, value: 74.4, coverage: 90))
        #expect(final.value == 74 && !final.isRunning)
        #expect(final.text == "74" && final.spoken == "74 of 100")
        #expect(abs(final.fraction - 0.74) < 1e-9)
        let soFar = NutritionScoreDisplay.Ring(NutritionScore(state: .soFar, value: 68, coverage: 50))
        #expect(soFar.isRunning && soFar.spoken == "68 of 100 so far")
        for state in [NutritionScore.State.notYet, .notScored(.nothingLogged), .notScored(.tooLittleLogged),
                      .notScored(.markedIncomplete), .notScored(.fewFacts), .notScored(.dayAhead)] {
            // A not-scored day may carry a value from the engine's arithmetic: it still shows none.
            let ring = NutritionScoreDisplay.Ring(NutritionScore(state: state, value: 50))
            #expect(ring.value == nil, "\(state)")
            #expect(ring.text == "\u{2013}" && ring.spoken == "no score" && ring.fraction == 0 && !ring.isRunning)
        }
        // Clamped to 0–100.
        #expect(NutritionScoreDisplay.Ring(value: 130).value == 100)
        #expect(NutritionScoreDisplay.Ring(value: nil, isRunning: true).isRunning == false)
    }

    @Test func theRowNamesTheScoreAndTheMostRoom() {
        let final = NutritionScoreEngine.score(scoreDay(fibre: 12))
        let row = NutritionScoreDisplay.row(final)
        #expect(row.title == "Nutrition score \(final.rounded ?? 0) · \(NutritionScoreCopy.title(final.band ?? .good))")
        #expect(row.detail == NutritionScoreCopy.roomLine(final))
        #expect(row.detail?.hasPrefix("Fiber: ") == true)
        #expect(!row.isQuiet)
        #expect(row.spoken.hasPrefix(row.title + "."))
        // Under a title that already says "Nutrition score" (Insights' card): the number alone,
        // VoiceOver still hears the name.
        let unnamed = NutritionScoreDisplay.row(final, named: false)
        #expect(unnamed.title == "\(final.rounded ?? 0) · \(NutritionScoreCopy.title(final.band ?? .good))")
        #expect(unnamed.detail == row.detail && unnamed.spoken == row.spoken)

        let soFar = NutritionScoreEngine.score(scoreDay(.running, energy: 900))
        #expect(soFar.state == .soFar)
        #expect(NutritionScoreDisplay.row(soFar).title == "Nutrition score \(soFar.rounded ?? 0) so far")
        #expect(NutritionScoreDisplay.row(soFar, named: false).title == "\(soFar.rounded ?? 0) so far")
        #expect(NutritionScoreDisplay.row(soFar).ring.isRunning)

        let notYet = NutritionScoreEngine.score(scoreDay(.running, energy: 400))
        let notYetRow = NutritionScoreDisplay.row(notYet)
        #expect(notYetRow.title == "Log a bit more to see today's score")
        #expect(NutritionScoreDisplay.row(notYet, named: false).title == notYetRow.title)
        #expect(notYetRow.detail == "Today's score starts at 667 kcal – 400 kcal so far.")
        #expect(notYetRow.isQuiet && notYetRow.ring.value == nil)

        // No score: the reason, quietly, without "Add what's missing?" (the row has no button).
        let little = NutritionScoreEngine.score(scoreDay(energy: 700))
        #expect(little.state == .notScored(.tooLittleLogged))
        let littleRow = NutritionScoreDisplay.row(little)
        #expect(littleRow.title == "Not scored – less than half of the day's target is logged")
        #expect(littleRow.detail == nil && littleRow.isQuiet)
        // Too few parts: what would let more count.
        let few = NutritionScoreEngine.score(scoreDay(hasGoals: false, pattern: FoodPattern(loggedDays: 2, tellingShare: 1)))
        #expect(NutritionScoreDisplay.row(few).detail == "With your goals set, the plan parts count too.")
    }

    @Test func theHeaderSaysWhatTheNumberIs() {
        let final = NutritionScoreEngine.score(scoreDay())
        let header = NutritionScoreDisplay.header(final)
        #expect(header.ring.value == final.rounded)
        #expect(header.title == NutritionScoreCopy.title(final.band ?? .excellent))
        #expect(header.lines == ["The whole day counts – this is its final score."])
        #expect(!header.offersLog)
        #expect(header.spoken.hasPrefix("Nutrition score \(final.rounded ?? 0) of 100. "))

        let soFar = NutritionScoreEngine.score(scoreDay(.running, energy: 900))
        let soFarHeader = NutritionScoreDisplay.header(soFar)
        #expect(soFarHeader.title == NutritionScoreCopy.title(soFar.band ?? .good) + " so far")
        #expect(soFarHeader.lines == ["So far – it changes as you log.", "The plan parts count once the day is over."])

        let notYet = NutritionScoreDisplay.header(NutritionScoreEngine.score(scoreDay(.running, energy: 400, protein: 40)))
        #expect(notYet.title == "Not yet" && notYet.offersLog && notYet.room == nil)
        #expect(notYet.lines == ["Today's score starts at 667 kcal – 400 kcal so far.", "1,600 kcal and 110 g protein left"])
        #expect(notYet.spoken.hasPrefix("Nutrition score. Not yet."))

        let little = NutritionScoreDisplay.header(NutritionScoreEngine.score(scoreDay(energy: 700)))
        #expect(little.title == "Not scored" && little.offersLog)
        #expect(little.lines == ["Less than half of the day's target is logged."])
        let nothing = NutritionScoreDisplay.header(NutritionScoreEngine.score(scoreDay(energy: 0)))
        #expect(nothing.lines == ["Nothing logged."] && nothing.offersLog)
        let marked = NutritionScoreDisplay.header(NutritionScoreEngine.score(scoreDay(incomplete: true)))
        #expect(marked.lines == ["The day is marked as incomplete."] && !marked.offersLog)
        let few = NutritionScoreDisplay.header(NutritionScoreEngine.score(scoreDay(hasGoals: false, pattern: FoodPattern(loggedDays: 2, tellingShare: 1))))
        #expect(few.lines == ["Too few parts can be judged yet.", "With your goals set, the plan parts count too."])
        #expect(!few.offersLog)
        let ahead = NutritionScoreDisplay.header(NutritionScoreEngine.score(scoreDay(.ahead)))
        #expect(ahead.lines == ["This day is still ahead."] && !ahead.offersLog)
    }

    @Test func aFinalDaysGroupsAddUpToItsScore() {
        let score = NutritionScoreEngine.score(scoreDay(fibre: 15, sodium: 2_600, isTraining: true))
        let sections = NutritionScoreDisplay.sections(score)
        #expect(sections.map(\.id) == [.plan, .nutrients, .foods])
        #expect(sections.map(\.title) == ["Your plan", "Food quality", "This week's foods"])
        // Every judged part once, in order; no note, no footer on a finished day.
        let ids = sections.flatMap(\.rows).filter(\.isJudged).map(\.id)
        #expect(ids == score.parts.map(\.id))
        #expect(sections.allSatisfy { $0.note == nil && $0.footer == nil })
        let earned = score.parts.map(\.points).reduce(0, +)
        #expect(abs(earned - (score.value ?? 0)) < 1e-6) // no alcohol
        for section in sections {
            let parts = score.parts.filter { $0.id.group == section.id }
            let points = NutritionScoreCopy.groupPoints(parts.map(\.points).reduce(0, +), of: parts.map(\.maxPoints).reduce(0, +))
            #expect(section.points == points)
        }
        guard let fibre = sections.flatMap(\.rows).first(where: { $0.id == .fibre }) else {
            Issue.record("fiber is judged")
            return
        }
        #expect(fibre.points == NutritionScoreCopy.points(score.part(.fibre)!))
        #expect(fibre.value == "15 g")
        #expect(fibre.about == NutritionScoreCopy.about(.fibre))
        #expect(fibre.fraction.map { $0 > 0 && $0 <= 1 } == true)
        #expect(fibre.spoken.hasPrefix("Fiber, "))
    }

    @Test func partsLeftOutSayWhy() {
        // A finished rest day: training fuel is left out, in its group, with its reason.
        let rest = NutritionScoreEngine.score(scoreDay())
        let plan = NutritionScoreDisplay.sections(rest).first { $0.id == .plan }
        let fuel = plan?.rows.first { $0.id == .trainingFuel }
        #expect(fuel?.isJudged == false)
        #expect(fuel?.notJudged == "rest day")
        #expect(fuel?.points == nil && fuel?.fraction == nil && fuel?.tip == nil)
        #expect(fuel?.spoken == "Training fuel, not judged: rest day.")
        // On screen the reason says that the part is left out, not just "Rest day.".
        #expect(NutritionScoreCopy.notJudgedLine(fuel?.notJudged ?? "") == "Not judged – rest day.")
        #expect(NutritionScoreCopy.notJudgedLine("counts once the day is over") == "Not judged – counts once the day is over.")
        #expect(NutritionScoreCopy.notJudgedLine("Done.") == "Not judged – Done.")
        #expect(NutritionScoreCopy.notJudgedLine(" ") == "Not judged.")
        #expect(plan?.rows.last?.id == .trainingFuel) // judged parts first

        // Today on a rest day: the plan waits – said once, plus training fuel's own reason – and
        // what's left of the targets sits under it.
        let running = NutritionScoreEngine.score(scoreDay(.running, energy: 900, protein: 60))
        let today = NutritionScoreDisplay.sections(running).first { $0.id == .plan }
        #expect(today?.points == nil)
        #expect(today?.note == "These count once the day is over.")
        #expect(today?.rows.map(\.id) == [.trainingFuel])
        #expect(today?.footer == "1,100 kcal and 90 g protein left")

        // No goals: the plan group says so once, with nothing else.
        let noGoals = NutritionScoreEngine.score(scoreDay(hasGoals: false))
        let goals = NutritionScoreDisplay.sections(noGoals).first { $0.id == .plan }
        #expect(goals?.note == "Set your goals to include these.")
        #expect(goals?.rows.isEmpty == true)

        // The week's foods before 3 logged days.
        let early = NutritionScoreEngine.score(scoreDay(pattern: FoodPattern(loggedDays: 2, tellingShare: 1)))
        let foods = NutritionScoreDisplay.sections(early).first { $0.id == .foods }
        #expect(foods?.note == "No data yet – these need 3 logged days in the week.")

        // Too few parts for a score: the sheet still shows what was judged and what wasn't.
        let few = NutritionScoreEngine.score(scoreDay(hasGoals: false, pattern: FoodPattern(loggedDays: 2, tellingShare: 1)))
        #expect(few.state == .notScored(.fewFacts))
        #expect(NutritionScoreDisplay.sections(few).count == 3)
    }

    @Test func addWhatsMissingOnlyWhereLogFoodCanLog() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let today = DayKey(year: 2030, month: 3, day: 14)
        #expect(NutritionScoreDisplay.canLog(on: today, today: today, calendar: calendar))
        #expect(NutritionScoreDisplay.canLog(on: today.adding(days: -2, calendar: calendar), today: today, calendar: calendar))
        // Log Food goes back 30 days: an older day would open on another one.
        #expect(NutritionScoreDisplay.canLog(on: today.adding(days: -LogTarget.pastLimit, calendar: calendar), today: today,
                                             calendar: calendar))
        #expect(!NutritionScoreDisplay.canLog(on: today.adding(days: -LogTarget.pastLimit - 1, calendar: calendar), today: today,
                                              calendar: calendar))
        #expect(!NutritionScoreDisplay.canLog(on: today.adding(days: -60, calendar: calendar), today: today, calendar: calendar))
        #expect(!NutritionScoreDisplay.canLog(on: today.adding(days: 1, calendar: calendar), today: today, calendar: calendar))
    }

    @Test func theWeekLineCountsDaysInPlainWords() {
        // A Tuesday: one finished day this week.
        #expect(NutritionScoreCopy.weekLine(NutritionWeek(value: nil, scoredDays: 0, days: 1))
            == "0 of 1 day scored – a week's score needs 4")
        #expect(NutritionScoreCopy.weekLine(NutritionWeek(value: nil, scoredDays: 2, days: 3))
            == "2 of 3 days scored – a week's score needs 4")
        // The week's score, not a week number ("Week 72" read like one).
        #expect(NutritionScoreCopy.weekLine(NutritionWeek(value: 71.6, scoredDays: 5, days: 7))
            == "Week score 72 · Good · 5 of 7 days scored")
    }

    @Test func theWeekLineWrapsBetweenItsPartsWithoutADanglingDot() {
        // Too long for the header's column: the sheet shows each part on its own line, never
        // "Week score 94 · Excellent ·" / "4 of 4 days scored".
        let scored = NutritionWeek(value: 93.8, scoredDays: 4, days: 4)
        #expect(NutritionScoreCopy.weekLineParts(scored) == ["Week score 94 · Excellent", "4 of 4 days scored"])
        let waiting = NutritionWeek(value: nil, scoredDays: 3, days: 4)
        #expect(NutritionScoreCopy.weekLineParts(waiting) == ["3 of 4 days scored – a week's score needs 4"])
        for week in [scored, waiting, NutritionWeek(value: 71.6, scoredDays: 5, days: 7), NutritionWeek(value: nil, scoredDays: 0, days: 1)] {
            let parts = NutritionScoreCopy.weekLineParts(week)
            // The one line is the parts joined; the sheet's view, handed that line, gets them back.
            #expect(NutritionScoreCopy.weekLine(week) == parts.joined(separator: " · "))
            #expect(NutritionScoreCopy.weekLineParts(of: NutritionScoreCopy.weekLine(week)) == parts)
            // Plain spaces: a part too long for a line at the largest text still wraps between words.
            #expect(!parts.joined().contains("\u{00A0}"))
            #expect(parts.allSatisfy { !$0.hasSuffix("·") && !$0.hasPrefix("·") })
        }
    }

    @Test func aDayTheEngineDidntJudgeHasNoGroups() {
        for input in [scoreDay(energy: 700), scoreDay(energy: 0), scoreDay(incomplete: true), scoreDay(.ahead),
                      scoreDay(.running, energy: 300)] {
            let score = NutritionScoreEngine.score(input)
            #expect(NutritionScoreDisplay.sections(score).isEmpty, "\(score.state)")
            #expect(NutritionScoreDisplay.alcohol(score) == nil)
        }
    }

    @Test func alcoholShowsOnlyWithAScoreItCameOff() {
        let drinks = NutritionScoreEngine.score(scoreDay(alcohol: 20))
        let row = NutritionScoreDisplay.alcohol(drinks)
        #expect(row?.title == "Alcohol")
        #expect(row?.amount == "20 g")
        #expect(row?.points == "\u{2212}6 points")
        #expect(row?.about == NutritionScoreCopy.aboutAlcohol)
        #expect(row?.spoken == "Alcohol, 20 g, minus 6 points")
        #expect(NutritionScoreDisplay.alcohol(NutritionScoreEngine.score(scoreDay())) == nil)
        #expect(NutritionScoreCopy.alcoholPoints(0.3) == "No points off")
        #expect(NutritionScoreCopy.alcoholPoints(1.2) == "\u{2212}1 point")
        #expect(NutritionScoreCopy.alcoholPoints(15) == "\u{2212}15 points")
        #expect(NutritionScoreCopy.alcoholAmount(1.5) == "1.5 g")
        #expect(NutritionScoreCopy.alcoholAmount(12.4) == "12 g")
    }

    @Test func everyWordIsThereAndCalm() {
        for reason in NutritionScore.Skip.allCases {
            let text = NutritionScoreCopy.groupSkip(reason)
            #expect(text.hasSuffix("."), "\(reason)")
            #expect(text.first?.isUppercase == true)
        }
        let texts = NutritionScore.Skip.allCases.map(NutritionScoreCopy.groupSkip)
            + [NutritionScoreCopy.footer, NutritionScoreCopy.settingFooter, NutritionScoreCopy.trendEmpty,
               NutritionScoreCopy.finalLine, NutritionScoreCopy.soFarLine]
        for text in texts {
            let lower = text.lowercased()
            for word in ["too much", "bad", "fail", "should", "must", "guilt", "cheat"] {
                #expect(!lower.contains(word), "\(word) in \(text)")
            }
        }
        #expect(NutritionScoreCopy.footer.contains("Not a medical instrument"))
        #expect(NutritionScoreCopy.footer.contains("Only what you log in Nina counts"))
        #expect(NutritionScoreCopy.settingFooter.contains("Hera"))
        #expect(NutritionScoreCopy.sentence("nothing logged") == "Nothing logged.")
        #expect(NutritionScoreCopy.sentence("Done.") == "Done.")
    }
}
