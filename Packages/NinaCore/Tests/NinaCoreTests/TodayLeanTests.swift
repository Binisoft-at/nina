import Foundation
import Testing
@testable import NinaCore

/// Round 10 ("Today: lean layout"): the compact coach card, the order of Today's parts, the log
/// field's suggestions and "Start with the log field".
@Suite("Compact coach card")
struct CoachCardSummaryTests {
    let day = DayKey(year: 2026, month: 12, day: 23)

    var phase: CoachCardSummary.Phase {
        CoachCardSummary.Phase(title: "Lean gain \u{00B7} week 3 of 16", status: "In range", isOnTrack: true)
    }

    func item(_ id: String, _ title: String, state: CoachBoard.StripItem.State = .open,
              kind: CoachBoard.StripItem.Kind = .check) -> CoachBoard.StripItem {
        CoachBoard.StripItem(id: id, kind: kind, title: title, state: state,
                             action: kind == .weighIn ? .weighIn : .check(id))
    }

    func card(_ kind: CoachBoard.Card.Kind) -> CoachBoard.Card {
        switch kind {
        case .checkIn:
            return CoachBoard.Card(key: "checkIn.week-2026-12-21", kind: .checkIn, title: "Weekly check-in", message: "…",
                                   primary: .init(title: "Start", action: .checkIn(day)))
        case .review:
            return CoachBoard.Card(key: "review.p1", kind: .review, title: "Time for a phase review", message: "…",
                                   primary: .init(title: "Review", action: .review("p1")), phaseID: "p1")
        case .phaseStart:
            return CoachBoard.Card(key: "phaseStart.p2", kind: .phaseStart, title: "Cut starts today", message: "…",
                                   primary: .init(title: "Start", action: .startPhase("p2")),
                                   secondary: .init(title: "In a week", action: .postponePhase("p2")), phaseID: "p2")
        case .phaseEnd:
            return CoachBoard.Card(key: "phaseEnd.p1", kind: .phaseEnd, title: "Lean gain ends today", message: "…",
                                   primary: .init(title: "Plan what's next", action: .editPlan))
        case .baseline:
            let due = BodyDueItem(kind: .weekly, dueDay: day, sites: [.waist])
            return CoachBoard.Card(key: "baseline.2026-12-23", kind: .baseline, title: "Baseline measurement", message: "…",
                                   primary: .init(title: "Measure", action: .measure(due)))
        case .welcomeBack:
            return CoachBoard.Card(key: "welcomeBack.2026-12-20", kind: .welcomeBack, title: "Welcome back", message: "…",
                                   primary: .init(title: "Got it", action: .dismiss))
        case .pauseCheck:
            return CoachBoard.Card(key: "pauseCheck.2026-12-01", kind: .pauseCheck, title: "Still on a break?", message: "…",
                                   primary: .init(title: "Resume coaching", action: .editPlan))
        }
    }

    @Test func nothingWithoutACoach() {
        let summary = CoachCardSummary(.init())
        #expect(!summary.isShown)
        #expect(!summary.hasDetails)
        #expect(summary.next == .onTrack)
        // Another day without a day type: nothing either.
        #expect(!CoachCardSummary(.init(isToday: false)).isShown)
    }

    @Test func aQuietDayIsOnTrack() {
        let summary = CoachCardSummary(.init(dayType: "Gym day", phase: phase))
        #expect(summary.isShown)
        #expect(summary.hasDetails)
        #expect(summary.next == .onTrack)
        #expect(summary.next.text == "On track")
        #expect(summary.phaseLine == "Lean gain \u{00B7} week 3 of 16 \u{00B7} In range")
        #expect(summary.spoken == "Coach. Gym day. Lean gain, week 3 of 16, In range. On track")
    }

    /// A phase off its pace says so in the first line; the second line doesn't claim "On track".
    @Test func offPaceIsNotOnTrack() {
        var slow = phase
        slow.status = "Slower"
        slow.isOnTrack = false
        let summary = CoachCardSummary(.init(dayType: "Rest day", phase: slow))
        #expect(summary.next == .none)
        #expect(summary.next.text == nil)
        var paused = phase
        paused.isPaused = true
        let pausedSummary = CoachCardSummary(.init(phase: paused))
        #expect(pausedSummary.next == .none)
        #expect(pausedSummary.phaseLine == "Lean gain \u{00B7} Paused")
    }

    @Test func theFirstOpenCheckComesNext() {
        let strip = [item("weighIn", "Weigh in", state: .done, kind: .weighIn), item("creatine", "Creatine"),
                     item("steps", "10k steps"), item("vitd", "Vitamin D", state: .skipped)]
        let summary = CoachCardSummary(.init(dayType: "Gym day", strip: strip))
        #expect(summary.next == .check(strip[1], more: 1))
        #expect(summary.next.text == "Creatine \u{00B7} +1 more")
        #expect(summary.spoken.hasSuffix("Next: Creatine, and 1 more"))
        let one = CoachCardSummary(.init(strip: [item("creatine", "Creatine")]))
        #expect(one.next.text == "Creatine")
    }

    @Test func allDoneToday() {
        let summary = CoachCardSummary(.init(dayType: "Gym day", allChecksDone: true))
        #expect(summary.next == .allDone)
        #expect(summary.next.text == "All done today")
        // Only today: another day has its checks in the day tools.
        #expect(CoachCardSummary(.init(allChecksDone: true, isToday: false)).isShown == false)
    }

    /// A waiting card wins over the checks, as one hint line.
    @Test func aWaitingCardIsOneLine() {
        let strip = [item("creatine", "Creatine")]
        let summary = CoachCardSummary(.init(dayType: "Gym day", strip: strip, card: card(.checkIn)))
        guard case .due(let due) = summary.next else {
            Issue.record("expected a due line")
            return
        }
        #expect(due.line == "Check-in due \u{00B7} Open")
        #expect(due.action == .checkIn(day))
        #expect(summary.askPrompt == "Help me with this week's check-in")
        #expect(summary.spoken == "Coach. Gym day. Check-in due")
    }

    /// Sheets open from the line; what changes the plan opens the card in place first.
    @Test func whatTheHintDoes() {
        #expect(CoachCardSummary.due(for: card(.review)).action == .review("p1"))
        #expect(CoachCardSummary.due(for: card(.review)).text == "Phase review due")
        let baseline = CoachCardSummary.due(for: card(.baseline))
        #expect(baseline.button == "Measure")
        if case .measure? = baseline.action {} else { Issue.record("the baseline line measures") }
        for kind in [CoachBoard.Card.Kind.phaseStart, .phaseEnd, .welcomeBack, .pauseCheck] {
            let due = CoachCardSummary.due(for: card(kind))
            #expect(due.action == nil, "\(kind) opens in place")
            #expect(due.button == "Show")
        }
        #expect(CoachCardSummary.due(for: card(.phaseStart)).line == "Cut starts today \u{00B7} Show")
        #expect(CoachCardSummary.due(for: card(.pauseCheck)).text == "Still on a break?")
    }

    @Test func askNinaStartsFromTheCoach() {
        #expect(CoachCardSummary(.init(dayType: "Gym day", phase: phase)).askPrompt == "How is my Lean gain going?")
        #expect(CoachCardSummary(.init(dayType: "Gym day")).askPrompt == "What should I eat on a Gym day?")
        #expect(CoachCardSummary(.init(strip: [item("creatine", "Creatine")])).askPrompt == "How is my plan going?")
        #expect(CoachCardSummary(.init(card: card(.review))).askPrompt == "Help me with my phase review")
        #expect(CoachCardSummary(.init(card: card(.welcomeBack))).askPrompt == "How do I get back into my plan?")
        for kind in CoachBoard.Card.Kind.allCases {
            let prompt = CoachCardSummary(.init(card: card(kind))).askPrompt
            #expect(!prompt.isEmpty && !prompt.contains("…"))
        }
    }

    /// A past day with a day type: the chip only, nothing to open.
    @Test func aPastDayShowsItsDayType() {
        let summary = CoachCardSummary(.init(dayType: "Gym day", isToday: false))
        #expect(summary.isShown)
        #expect(!summary.hasDetails)
        #expect(summary.next == .none)
        let withWeek = CoachCardSummary(.init(dayType: "Gym day", weekAverage: "Week avg 2,380 of 2,400", isToday: false))
        #expect(withWeek.hasDetails)
    }

    /// "Gathering data" or "No rate set": the phase pill says it; no "On track" under it.
    @Test func aPhaseWithoutAVerdictAddsNoLine() {
        let gathering = CoachCardSummary.Phase(title: "Cut \u{00B7} week 1 of 12", status: "Gathering data", isOnTrack: false)
        let summary = CoachCardSummary(.init(dayType: "Gym day", phase: gathering))
        #expect(summary.next == .none)
        #expect(summary.isShown)
        #expect(summary.spoken == "Coach. Gym day. Cut, week 1 of 12, Gathering data")
    }

    /// A day ahead: its checks (they can be ticked early) and its day type – never "On track" or
    /// "All done today", which speak about today only.
    @Test func aDayAheadShowsItsChecks() {
        let creatine = item("creatine", "Creatine")
        let ahead = CoachCardSummary(.init(dayType: "Gym day", strip: [creatine], allChecksDone: true, isToday: false))
        #expect(ahead.next == .check(creatine, more: 0))
        #expect(ahead.hasDetails)
        let quiet = CoachCardSummary(.init(dayType: "Rest day", isToday: false))
        #expect(quiet.next == .none)
        #expect(quiet.askPrompt == "What should I eat on a Rest day?")
    }

    /// Coaching paused: Ask Nina's question is about the day, not the paused phase.
    @Test func aPausedPhaseAsksAboutTheDay() {
        var paused = phase
        paused.isPaused = true
        #expect(CoachCardSummary(.init(dayType: "Gym day", phase: paused)).askPrompt == "What should I eat on a Gym day?")
        #expect(CoachCardSummary(.init(phase: paused)).askPrompt == "How is my plan going?")
        #expect(CoachCardSummary(.init(phase: paused)).spoken == "Coach. Lean gain, paused")
    }

    @Test func theNameIsThePhaseTitlesFirstPart() {
        #expect(CoachCardSummary.Phase(title: "Cut", status: "In range", isOnTrack: true).name == "Cut")
        #expect(phase.name == "Lean gain")
    }
}

@Suite("Today layout")
struct TodayLayoutTests {
    @Test func oneColumnPutsTheMealsRightAfterTheCoach() {
        let parts = TodayLayout.list(.init(showsCoach: true, showsGoalCard: false, showsWorkout: true))
        #expect(parts == [.summary, .coach, .meals, .workout, .sync, .yourDay, .footer])
        #expect(TodayLayout.dayColumn(.init(showsCoach: true)).isEmpty)
    }

    @Test func withoutACoachTheMealsFollowTheSummary() {
        let parts = TodayLayout.list(.init(showsGoalCard: true))
        #expect(parts == [.summary, .meals, .sync, .goal, .yourDay, .footer])
    }

    @Test func theFirstMealInvitationSitsBeforeTheMeals() {
        let parts = TodayLayout.list(.init(showsCoach: true, invitesFirstMeal: true))
        #expect(parts.prefix(4) == [.summary, .coach, .firstMeal, .meals])
    }

    @Test func twoColumnsSplitTheDay() {
        let input = TodayLayout.Input(isTwoColumn: true, showsCoach: true, showsGoalCard: true, showsWorkout: true,
                                      invitesFirstMeal: true)
        #expect(TodayLayout.list(input) == [.firstMeal, .meals])
        #expect(TodayLayout.dayColumn(input) == [.summary, .coach, .workout, .sync, .goal, .yourDay, .footer])
    }

    /// Every part shows at most once, and the meals always.
    @Test func everyPartOnce() {
        for twoColumns in [false, true] {
            for coach in [false, true] {
                for goal in [false, true] {
                    let input = TodayLayout.Input(isTwoColumn: twoColumns, showsCoach: coach, showsGoalCard: goal,
                                                  showsWorkout: true, invitesFirstMeal: true)
                    let all = TodayLayout.list(input) + TodayLayout.dayColumn(input)
                    #expect(Set(all).count == all.count)
                    #expect(all.contains(.meals))
                    #expect(all.contains(.coach) == coach)
                    #expect(all.contains(.goal) == goal)
                }
            }
        }
    }
}

@Suite("Log field suggestions")
struct LogFieldPanelTests {
    @Test func nothingTypedShowsTheMealsRecentFoods() {
        let panel = LogFieldPanel.panel(.init(route: .none, recentIDs: ["a", "b", "c", "d", "e"], mealName: "Breakfast"))
        #expect(panel.rows == [.food("a"), .food("b"), .food("c"), .food("d")])
        #expect(panel.title == "Recent at Breakfast")
        #expect(panel.returnRow == nil)
        #expect(LogFieldPanel.panel(.init(route: .none)) == .empty)
    }

    @Test func aKnownFoodListsTheStrongHitsAndReturnAddsTheFirst() {
        let panel = LogFieldPanel.panel(.init(route: .logTop, strongIDs: ["banana", "banana-chips"]))
        #expect(panel.rows == [.food("banana"), .food("banana-chips"), .open])
        #expect(panel.returnRow == .food("banana"))
        #expect(panel.title == nil)
    }

    @Test func aWholeMealIsOneRow() {
        let panel = LogFieldPanel.panel(.init(route: .logAll(count: 3), isQuickAdd: true, strongIDs: ["egg"]))
        #expect(panel.rows == [.addAll(count: 3), .open])
        #expect(panel.returnRow == .addAll(count: 3))
        let found = LogFieldPanel.panel(.init(route: .logFound(found: 2, missing: 1), isQuickAdd: true))
        #expect(found.returnRow == .addFound(found: 2, missing: 1))
    }

    /// Nothing Nina knows well: Nina's row is first and Return; loose hits never show.
    @Test func ninaWhenNothingIsKnown() {
        let panel = LogFieldPanel.panel(.init(route: .nina(found: 0, missing: 1)))
        #expect(panel.rows == [.nina, .open])
        #expect(panel.returnRow == .nina)
        let meal = LogFieldPanel.panel(.init(route: .nina(found: 1, missing: 1), isQuickAdd: true, strongIDs: ["egg"]))
        #expect(meal.rows == [.nina, .open])
    }

    @Test func questionsAskNinaAndCreateOpensLogFood() {
        #expect(LogFieldPanel.panel(.init(route: .chat)) == LogFieldPanel.Panel(rows: [.ask], returnRow: .ask))
        #expect(LogFieldPanel.panel(.init(route: .create(name: "Zwetschkenfleck"))).returnRow == .open)
        #expect(LogFieldPanel.panel(.init(route: .wait)) == .empty)
    }

    @Test func theLimitHolds() {
        let ids = (1...9).map { "f\($0)" }
        let panel = LogFieldPanel.panel(.init(route: .logTop, strongIDs: ids, limit: 3))
        #expect(panel.rows.count == 4)
        #expect(panel.rows.last == .open)
        #expect(Set(panel.rows.map(\.id)).count == panel.rows.count)
        // A limit below one still shows the top food (and Return's row stays on screen).
        let one = LogFieldPanel.panel(.init(route: .logTop, strongIDs: ids, limit: 0))
        #expect(one.rows == [.food("f1"), .open])
        #expect(one.returnRow == .food("f1"))
    }

    /// Large text and an iPhone on its side: two food rows, so the panel fits above the keyboard.
    @Test func shortRoomShowsFewerRows() {
        #expect(LogFieldPanel.limit(isAccessibilitySize: false, isShort: false) == LogFieldPanel.defaultLimit)
        #expect(LogFieldPanel.limit(isAccessibilitySize: true, isShort: false) == LogFieldPanel.compactLimit)
        #expect(LogFieldPanel.limit(isAccessibilitySize: false, isShort: true) == LogFieldPanel.compactLimit)
        let ids = (1...9).map { "f\($0)" }
        let compact = LogFieldPanel.panel(.init(route: .logTop, strongIDs: ids, limit: LogFieldPanel.compactLimit))
        #expect(compact.rows == [.food("f1"), .food("f2"), .open])
        let recents = LogFieldPanel.panel(.init(route: .none, recentIDs: ids, mealName: "Lunch", limit: LogFieldPanel.compactLimit))
        #expect(recents.rows.count == 2)
        // Nina's row keeps its place first; the food rows give way.
        let nina = LogFieldPanel.panel(.init(route: .nina(found: 0, missing: 1), strongIDs: ["x"], limit: LogFieldPanel.compactLimit))
        #expect(nina.rows.first == .nina)
        #expect(nina.rows.last == .open)
    }

    /// ↓ picked a row; new words bring new rows and Return goes back to its own row.
    @Test func aPickedRowLastsOnlyWhileTheRowsStay() {
        let rows: [LogFieldPanel.Row] = [.food("banana"), .food("banana-chips"), .open]
        #expect(LogFieldPanel.keptHighlight(1, old: rows, new: rows) == 1)
        let typedOn: [LogFieldPanel.Row] = [.food("banana-bread"), .food("banana"), .open]
        #expect(LogFieldPanel.keptHighlight(1, old: rows, new: typedOn) == nil)
        #expect(LogFieldPanel.keptHighlight(nil, old: rows, new: rows) == nil)
        #expect(LogFieldPanel.keptHighlight(5, old: rows, new: rows) == nil)
    }
}

@Suite("Start with the log field")
struct LogFieldStartTests {
    let left = Date(timeIntervalSince1970: 1_798_000_000)

    func returned(after seconds: TimeInterval, chosenAt: Date? = nil, newDay: Bool = false, isOn: Bool = true,
                  onToday: Bool = true, isCovered: Bool = false) -> Bool {
        LogFieldStart.focuses(isOn: isOn, moment: .returned(backgroundedAt: left, chosenAt: chosenAt, newDay: newDay),
                              onToday: onToday, isCovered: isCovered, now: left.addingTimeInterval(seconds))
    }

    @Test func offByDefaultAndOnlyOnToday() {
        #expect(LogFieldStart.storageKey == "nina.log.startInField")
        #expect(!LogFieldStart.focuses(isOn: false, moment: .launch, onToday: true, isCovered: false, now: left))
        #expect(!LogFieldStart.focuses(isOn: true, moment: .launch, onToday: false, isCovered: false, now: left))
        #expect(!LogFieldStart.focuses(isOn: true, moment: .launch, onToday: true, isCovered: true, now: left))
        #expect(LogFieldStart.focuses(isOn: true, moment: .launch, onToday: true, isCovered: false, now: left))
    }

    @Test func backAfterTenMinutes() {
        #expect(!returned(after: 30))
        #expect(!returned(after: 599))
        #expect(returned(after: 600))
        #expect(returned(after: 30, newDay: true))
        #expect(!returned(after: 3600, isOn: false))
        #expect(!returned(after: 3600, onToday: false))
        #expect(!returned(after: 3600, isCovered: true))
    }

    @Test func aLinkOrNeverLeavingKeepsTheKeyboardDown() {
        #expect(!returned(after: 3600, chosenAt: left.addingTimeInterval(5)))
        #expect(returned(after: 3600, chosenAt: left.addingTimeInterval(-5)))
        let never = LogFieldStart.focuses(isOn: true, moment: .returned(backgroundedAt: nil, chosenAt: nil, newDay: false),
                                          onToday: true, isCovered: false, now: left)
        #expect(!never)
    }
}
