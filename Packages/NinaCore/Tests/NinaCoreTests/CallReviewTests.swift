import Foundation
import Testing
@testable import NinaCore

/// Round 10, the check-in in the app (C2): the day's facts from the diary (planned food isn't
/// logged), the readback of a four-meal review in the person's meal order with "left after this"
/// from the plan's target, the last check-in's transcript file, which voice speaks, how a link
/// starts and which of the screen's buttons can do something. Foods and numbers are made up.
@Suite("Check-in in the app")
struct CallReviewTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    func item(_ id: String, _ name: String, day: DayKey? = nil, meal: String, quantity: Double = 1, unit: String = "g",
              unitAmount: Double = 1, kcalPer100: Double) -> LogReview.Item {
        let amount = AIProposal.Amount(AmountText(quantity: quantity, unitLabel: unit, unitAmount: unitAmount, baseUnit: .gram))
        return LogReview.Item(id: id, name: name, food: "new:\(id)", source: .new, day: day ?? today, meal: meal, amount: amount,
                              perBase: NutrientValues([.energy: kcalPer100, .protein: 10]), units: [])
    }

    /// Breakfast, lunch, dinner and a snack – handed in out of order, with yesterday's dinner.
    func review() -> LogReview {
        let items = [
            item("4", "Pizza margherita", meal: "dinner", quantity: 1, unit: "pizza", unitAmount: 300, kcalPer100: 275),
            item("1", "Egg, boiled", meal: "breakfast", quantity: 2, unit: "piece", unitAmount: 50, kcalPer100: 160),
            item("2", "Toast", meal: "breakfast", quantity: 1, unit: "slice", unitAmount: 25, kcalPer100: 240),
            item("3", "Wiener schnitzel with potato salad", meal: "lunch", quantity: 1, unit: "plate", unitAmount: 400, kcalPer100: 210),
            item("5", "Apple", meal: "snack", quantity: 200, kcalPer100: 45),
            item("6", "Soup", day: today.adding(days: -1, calendar: calendar), meal: "dinner", quantity: 300, kcalPer100: 40),
        ]
        let day = LogReview.Day(day: today, before: NutrientValues([.energy: 100]),
                                targets: DailyTargets(energy: 2_600, protein: 150, carbs: 300, fat: 80, fiber: 30, water: 2_000))
        return LogReview(id: "call", origin: .call, items: items, days: [day], targetDay: today, targetMeal: "dinner")
    }

    // MARK: The diary

    @Test func plannedFoodIsNotLogged() {
        let entries = [CallDiary.Entry(meal: "breakfast", energy: 400, protein: 20),
                       CallDiary.Entry(meal: "lunch", status: .planned, energy: 700, protein: 40),
                       CallDiary.Entry(meal: "dinner", status: .skipped)]
        let day = CallDiary.day(today, entries: entries, energyGoal: 2_400)
        #expect(day.logged == ["breakfast", "dinner"])
        #expect(day.eaten == 400)
        #expect(day.goal == 2_400)
        let facts = CallDiary.facts(entries, energyGoal: 2_400, proteinGoal: 150)
        #expect(facts.logged == ["breakfast", "dinner"])
        #expect(facts.energy == 400)
        #expect(facts.protein == 20)
        #expect(facts.proteinGoal == 150)
    }

    @Test func aMissingGoalIsNoGoal() {
        #expect(CallDiary.day(today, entries: [], energyGoal: -5).goal == 0)
        #expect(CallDiary.facts([], energyGoal: -5, proteinGoal: -1).energyGoal == 0)
    }

    // MARK: The readback

    @Test func namesAreShortWithACountForPortions() {
        let review = review()
        let names = review.items.map(CallReview.spokenName)
        #expect(names == ["Pizza margherita", "2 \u{00D7} Egg", "Toast", "Wiener schnitzel with potato salad", "Apple", "Soup"])
    }

    @Test func theReadbackFollowsDaysAndMealOrder() {
        let readback = CallReview.readback(review(), today: today, meals: MealSlot.defaults, calendar: calendar)
        #expect(readback.meals.map(\.meal) == ["dinner", "breakfast", "lunch", "dinner", "snack"])
        #expect(readback.meals.map(\.dayOffset) == [-1, 0, 0, 0, 0])
        #expect(readback.meals[1].items == ["2 \u{00D7} Egg", "Toast"])
        #expect(readback.meals[1].energy == 220)
        // 120 (yesterday's soup) + 220 + 840 + 825 + 90 = 2,095 kcal.
        #expect(readback.energy == 2_095)
        // Today's target 2,600 − (100 before + 1,975 today).
        #expect(readback.leftAfter == 525)
    }

    @Test func theLineAsksBeforeAdding() {
        let line = CallReview.line(review(), today: today, meals: MealSlot.defaults, language: .english, calendar: calendar)
        #expect(line.kind == .readback)
        #expect(line.caption.contains("Breakfast: 2 \u{00D7} Egg and Toast."))
        #expect(line.caption.contains("Yesterday's dinner: Soup."))
        #expect(line.caption.hasSuffix("Shall I add it?"))
        #expect(!line.spoken.contains("\u{00D7}"))
        // The voice keeps the count as servings: "2 servings of Egg", not "2 Egg" or "Egg".
        #expect(line.spoken.contains("Breakfast: 2 servings of Egg and Toast."))
        #expect(line.shortCaption?.hasSuffix("Shall I add it?") == true)
        #expect(line.shortCaption?.contains("Egg") == false)
        let german = CallReview.line(review(), today: today, meals: MealSlot.defaults, language: .german, calendar: calendar)
        #expect(german.caption.hasSuffix("Soll ich das eintragen?"))
    }

    @Test func leftAfterThisIsTheShownLeftMinusTheShownTotal() {
        // 1,190 kcal left (2,450 − 1,259.6 = 1,190.4) and "Total 844 kcal" (750 + 93.6): 346, as the
        // review's line shows it (the exact values gave 346.8, "347"). The voice rounds to ten.
        let items = [item("1", "Pizza margherita", meal: "dinner", quantity: 300, kcalPer100: 250),
                     item("2", "Apple", meal: "snack", quantity: 180, kcalPer100: 52)]
        let day = LogReview.Day(day: today, before: NutrientValues([.energy: 1_259.6]),
                                targets: DailyTargets(energy: 2_450, protein: 160, carbs: 300, fat: 80, fiber: 30, water: 2_000))
        let review = LogReview(id: "call", origin: .call, items: items, days: [day], targetDay: today, targetMeal: "dinner")
        #expect(review.left(on: today)?.energy == 346)
        let readback = CallReview.readback(review, today: today, meals: MealSlot.defaults, calendar: calendar)
        #expect(readback.leftAfter == 346)
        let line = CallReview.line(review, today: today, meals: MealSlot.defaults, language: .english, calendar: calendar)
        #expect(line.caption.contains("That's 840\u{00A0}kcal – 350\u{00A0}kcal left after this."), "\(line.caption)")
    }

    @Test func noTargetMeansNothingLeft() {
        var review = review()
        review.days = []
        #expect(CallReview.readback(review, today: today, meals: MealSlot.defaults, calendar: calendar).leftAfter == nil)
    }

    // MARK: The transcript

    @Test func theTranscriptKeepsTidyLines() {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        var transcript = CallTranscript(started: start, language: .german)
        transcript.add(.nina, "  Hallo!  ", at: start)
        transcript.add(.nina, "Hallo!", at: start)
        transcript.add(.person, "", at: start)
        transcript.add(.person, String(repeating: "a", count: CallTranscript.maxCharacters + 50), at: start)
        #expect(transcript.lines.map(\.text.count) == [6, CallTranscript.maxCharacters])
        #expect(transcript.counts.nina == 1)
        #expect(transcript.counts.person == 1)
        for index in 0..<(CallTranscript.maxLines + 10) {
            transcript.add(index.isMultiple(of: 2) ? .nina : .person, "Line \(index)", at: start)
        }
        #expect(transcript.lines.count == CallTranscript.maxLines)
    }

    @Test func theTranscriptFileReadsBack() throws {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        var transcript = CallTranscript(started: start, language: .english)
        transcript.add(.nina, "What did you have today?", at: start)
        transcript.add(.person, "Two eggs and a toast.", at: start.addingTimeInterval(4))
        let data = try #require(transcript.encoded)
        #expect(CallTranscript(data: data) == transcript)
        #expect(CallTranscript(data: Data("nope".utf8)) == nil)
    }

    // MARK: The voice

    @Test func elevenLabsNeedsItsOwnConsent() {
        var settings = CallSettings(usesElevenLabs: true, voiceID: "voice1", modelID: "model1")
        #expect(CallVoiceChoice.choice(settings, consented: true, hasKey: true) == .elevenLabs(voice: "voice1", model: "model1"))
        // A key saved by another app is no consent.
        #expect(CallVoiceChoice.choice(settings, consented: false, hasKey: true) == .device)
        #expect(CallVoiceChoice.choice(settings, consented: true, hasKey: false) == .device)
        #expect(!CallVoiceChoice.note(settings, consented: false, hasKey: true).isEmpty)
        #expect(CallVoiceChoice.note(settings, consented: true, hasKey: true).isEmpty)
        settings.modelID = ""
        #expect(CallVoiceChoice.choice(settings, consented: true, hasKey: true) == .device)
        settings.usesElevenLabs = false
        settings.modelID = "model1"
        #expect(CallVoiceChoice.choice(settings, consented: true, hasKey: true) == .device)
        #expect(CallVoiceChoice.note(settings, consented: false, hasKey: false).isEmpty)
    }

    @Test func theConsentKeyIsACheckInKey() {
        #expect(CallVoiceChoice.consentKey.hasPrefix("nina.call."))
        #expect(!CallSettings.Key.all.contains(CallVoiceChoice.consentKey))
    }

    // MARK: How a link starts

    @Test func aLinkStartsAtOnceOnlyRightAfterTalkToNina() {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        #expect(CallFlow.Origin.ofLink(talkTappedAt: nil, now: now) == .link)
        #expect(CallFlow.Origin.ofLink(talkTappedAt: now.addingTimeInterval(-3), now: now) == .notification)
        #expect(CallFlow.Origin.ofLink(talkTappedAt: now.addingTimeInterval(-CallFlow.Origin.talkWindow), now: now) == .link)
        // A clock that went back is no Talk to Nina.
        #expect(CallFlow.Origin.ofLink(talkTappedAt: now.addingTimeInterval(2), now: now) == .link)
    }

    // MARK: The screen's buttons

    /// Talk, the keyboard and Done are greyed out whenever they would do nothing – and Done never
    /// stands next to Add while the readback waits for a yes.
    @Test func theButtonsDoWhatTheyShow() {
        let opening = CallLine(.opening, "Hi, it's Nina. What did you have today?", language: .english)
        let readback = CallLine(.readback, "Dinner: pizza. That's 825 kcal. Shall I add it?", language: .english)
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        var flow = CallFlow(origin: .link, language: .english)
        #expect(!flow.canTalk && !flow.canType && !flow.canFinishTurn)
        _ = flow.handle(.appeared(opening: opening, stillNeeded: true, problem: nil), now: start)
        #expect(flow.waitsForStart && !flow.canTalk && !flow.canType)
        _ = flow.handle(.startTapped, now: start)
        // Nina speaks: Talk interrupts her and listens.
        #expect(flow.phase == .greeting && flow.canTalk && flow.canType && !flow.canFinishTurn)
        var interrupted = flow
        #expect(interrupted.handle(.talkTapped, now: start.addingTimeInterval(1)).contains(.listen(.meals)))
        _ = flow.handle(.finishedSpeaking, now: start.addingTimeInterval(2))
        // Listening for meals: Done ends the turn; Talk is on already.
        #expect(flow.isListening && flow.canFinishTurn && !flow.canTalk)
        _ = flow.handle(.heard("a pizza", isFinal: true), now: start.addingTimeInterval(3))
        _ = flow.handle(.doneTapped, now: start.addingTimeInterval(4))
        #expect(flow.phase == .working(slow: false) && !flow.canTalk && !flow.canType && !flow.canFinishTurn)
        _ = flow.handle(.ninaAnswered(readback: readback), now: start.addingTimeInterval(6))
        _ = flow.handle(.finishedSpeaking, now: start.addingTimeInterval(9))
        // The readback's yes: the microphone listens, but Done is no answer – Add or "yes" is.
        #expect(flow.phase == .review(confirming: true) && flow.isListening)
        #expect(!flow.canFinishTurn && !flow.canTalk && flow.canType)
        var tappedDone = flow
        #expect(tappedDone.handle(.doneTapped, now: start.addingTimeInterval(10)).isEmpty)
        _ = flow.handle(.addTapped, now: start.addingTimeInterval(10))
        #expect(flow.phase == .adding && !flow.canTalk && !flow.canType)
        _ = flow.handle(.added, now: start.addingTimeInterval(11))
        _ = flow.handle(.finishedSpeaking, now: start.addingTimeInterval(13))
        // "Anything else?": Done says goodbye.
        #expect(flow.phase == .listening(.more) && flow.canFinishTurn)
        _ = flow.handle(.endTapped, now: start.addingTimeInterval(14))
        #expect(!flow.canTalk && !flow.canType && !flow.canFinishTurn)
    }

    @Test func withoutAMicrophoneTalkStaysGrey() {
        let opening = CallLine(.opening, "Hi, it's Nina. What did you have today?", language: .english)
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        var flow = CallFlow(origin: .button, language: .english)
        _ = flow.handle(.appeared(opening: opening, stillNeeded: true, problem: .noMicrophone), now: start)
        _ = flow.handle(.finishedSpeaking, now: start.addingTimeInterval(2))
        #expect(flow.phase == .problem(.noMicrophone) && !flow.canTalk && flow.canType)
        _ = flow.handle(.keyboardTapped, now: start.addingTimeInterval(3))
        // The keyboard shown doesn't bring the microphone back.
        #expect(flow.phase == .typing && !flow.canTalk)
        var tapped = flow
        #expect(tapped.handle(.talkTapped, now: start.addingTimeInterval(4)).isEmpty)
        // Without AI talking and typing reach no AI – they answer questions from the diary (Build 85).
        var noAI = CallFlow(origin: .button, language: .english)
        _ = noAI.handle(.appeared(opening: opening, stillNeeded: true, problem: .aiNotReady), now: start)
        #expect(noAI.canTalk && noAI.canType && noAI.answersQuestionsOnly)
    }
}
