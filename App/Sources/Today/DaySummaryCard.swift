import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

// Today's evening "Your day" card (NinaCore `DaySummary`): the day's verdict, two or three short
// lines – calories and protein, what the week so far means for the plan (or a health note), one tip
// for the next day ("today" on yesterday's card) – and "More" for the detail
// (`DaySummaryDetailView`). It shows from 19:00 or 30 minutes after the last meal slot, once
// something is eaten, and on past days with food logged;
// never on days ahead, on the tour's practice page, or (for today) in the demo, whose screenshots
// must look the same at any hour. DayView lists it under the coach cards (one line per layout).
// Today's and yesterday's card end with "Nina noticed a new pattern" when one showed up and the
// buddy isn't quiet (YourDayPatternNews.swift).

/// Reads what the summary needs (the day and the 4 weeks before it, off the main thread) and
/// works it out.
@MainActor
enum DaySummaryData {
    /// What the card's and the detail's `.task(id:)` reload on.
    static func key(_ app: AppModel, day: DayKey) -> String {
        "\(app.dataVersion)-\(day.rawValue)-\(app.today.rawValue)-\(app.health.weightsVersion)"
    }

    /// The summary as the card shows it (with Apple Health's weigh-ins: they stay on the device).
    static func load(app: AppModel, day: DayKey) async -> DaySummary.Summary {
        let diary = await read(app: app, day: day)
        return DaySummary.summary(input(app: app, day: day, diary: diary, health: app.healthWeightReadings),
                                  calendar: app.store.calendar)
    }

    /// For Ask Nina's get_day_summary: Apple Health's weigh-ins only when `includeHealth`.
    static func summary(app: AppModel, day: DayKey, includeHealth: Bool) async -> DaySummary.Summary {
        let diary = await read(app: app, day: day)
        return DaySummary.summary(input(app: app, day: day, diary: diary, health: includeHealth ? app.healthWeightReadings : []),
                                  calendar: app.store.calendar)
    }

    /// The day read once: the summary as the card shows it, and the facts Ask Nina's evening
    /// summary is written from (NinaCore `AIDayNote`) – with Apple Health's values only when
    /// `includeHealth` ("Share Apple Health values") is on.
    static func loadWithFacts(app: AppModel, day: DayKey, includeHealth: Bool) async -> (summary: DaySummary.Summary, facts: AIDayNote.Facts) {
        let diary = await read(app: app, day: day)
        let calendar = app.store.calendar
        let shown = input(app: app, day: day, diary: diary, health: app.healthWeightReadings)
        let summary = DaySummary.summary(shown, calendar: calendar)
        if includeHealth || app.healthWeightReadings.isEmpty {
            return (summary, facts(app: app, input: shown, summary: summary))
        }
        let sent = input(app: app, day: day, diary: diary, health: [])
        return (summary, facts(app: app, input: sent, summary: DaySummary.summary(sent, calendar: calendar)))
    }

    /// The day and the 4 weeks before it: the markers' 7 days (or 28) and the measured maintenance.
    private static func read(app: AppModel, day: DayKey) async -> (raw: NutritionRead.Raw, days: [NutritionDay]) {
        let start = day.adding(days: -NutrientMarkers.Window.month.days)
        let raw: NutritionRead.Raw
        if app.isSandbox || app.launch.isDemo {
            raw = NutritionRead.raw(context: app.container.mainContext, from: start, through: day)
        } else {
            raw = await NutritionRead.raw(container: app.container, from: start, through: day)
        }
        return (raw, app.store.nutritionDays(raw, from: start, through: day, settings: app.settings))
    }

    private static func input(app: AppModel, day: DayKey, diary: (raw: NutritionRead.Raw, days: [NutritionDay]),
                              health: [WeightSignal.Reading]) -> DaySummary.Input {
        let store = app.store
        let settings = app.settings
        let person = store.markerPerson(health: health, proteinTarget: store.markerProteinTarget(through: day, settings: settings))
        let plan = settings.plan
        var maintenance: Double?
        if !(plan.isSetUp && plan.activePhase(on: day) != nil) {
            // Without a plan phase, the measured maintenance turns the week's average into kg.
            maintenance = store.measuredMaintenance(diary.raw, through: min(day, app.today.adding(days: -1)), today: app.today,
                                                    health: health, settings: settings)
        }
        var summaryInput = store.daySummaryInput(for: day, days: diary.days, person: person, maintenance: maintenance,
                                                 settings: settings)
        // Yesterday's card: its next day is today, so the tip says "today", not "tomorrow".
        summaryInput.nextDayIsToday = day.adding(days: 1, calendar: store.calendar) == app.today
        return summaryInput
    }

    /// What the evening summary is written from: the summary, the meals with their foods, the
    /// markers, the plan's phase and tomorrow.
    private static func facts(app: AppModel, input: DaySummary.Input, summary: DaySummary.Summary) -> AIDayNote.Facts {
        let settings = app.settings
        let plan = settings.plan
        let day = input.day.day
        let entries = app.store.entries(on: day).filter { $0.entryStatus != .skipped }
        let meals = settings.meals.compactMap { slot -> AIDayNote.Meal? in
            let inMeal = entries.filter { $0.meal == slot.id }
            guard !inMeal.isEmpty else { return nil }
            let eaten = inMeal.filter(\.isEaten)
            return AIDayNote.Meal(name: slot.name, eaten: NutrientValues.sum(eaten.map(\.values)),
                                  foods: eaten.map { "\($0.displayName), \($0.amount.text)" },
                                  plannedEnergy: inMeal.filter(\.isPlanned).reduce(0) { $0 + $1.energy })
        }
        let phase = plan.isSetUp && !plan.isPaused(on: day) ? plan.activePhase(on: day) : nil
        return AIDayNote.Facts(summary: summary, eaten: input.day.eaten, goals: input.day.targets, water: input.day.water,
                               meals: meals, markers: input.markers, phase: phase,
                               proteinPerMealMin: plan.isSetUp && plan.protein.mealMin > 0 ? plan.protein.mealMin : nil,
                               tomorrow: input.tomorrow, tomorrowDayType: input.tomorrowDayType, language: settings.language)
    }
}

/// The card in Today's list (a section) or in the day column (just the card), when it's time.
struct YourDaySection: View {
    let day: DayKey
    /// Today's 5-minute clock (`DayView`): the card appears at 19:00 without waiting for a change.
    let tick: Int
    /// In Today's list (a section) or in the day column (just the card).
    let inList: Bool

    @Environment(AppModel.self) private var app
    @Query private var eaten: [LogEntry]

    init(day: DayKey, tick: Int = 0, inList: Bool = true) {
        self.day = day
        self.tick = tick
        self.inList = inList
        let key = day.rawValue
        let status = EntryStatus.eaten.rawValue
        _eaten = Query(filter: #Predicate<LogEntry> { $0.day == key && $0.deletedAt == nil && $0.status == status })
    }

    var body: some View {
        if isShown {
            if inList {
                Section {
                    YourDayCard(day: day, tick: tick)
                        .ninaListCard()
                        .id(Self.cardID) // `-DemoScreen daysummary:ai` scrolls here (TodayView)
                }
                .listSectionSeparator(.hidden)
            } else {
                YourDayCard(day: day, tick: tick)
            }
        }
    }

    /// The card's row id in Today's list.
    static let cardID = "your-day-card"

    private var isShown: Bool {
        guard !app.isSandbox else { return false }
        if app.launch.isDemo, day >= app.today { return false }
        let settings = app.settings
        let start = settings.dayStartHour
        let now = ClockTime.diaryMinutes(ClockTime.minutes(of: Date()), dayStartHour: start)
        let last = settings.meals.map { ClockTime.diaryMinutes($0.minutes, dayStartHour: start) }.max()
        return DaySummary.isShown(day: day, today: app.today, nowMinutes: now, lastMealMinutes: last, eatenCount: eaten.count)
    }
}

/// "Your day": the verdict pill, the lines – or, with Settings → AI → "Evening summary with AI",
/// the note Ask Nina wrote (`AIDayNotes`), labelled "Nina's take" – then "More" and "Ask Nina about
/// this day"; on today's and yesterday's card "Nina noticed a new pattern" under them when one
/// showed up and the buddy isn't quiet (YourDayPatternNews.swift). At most one Nina in the card, and
/// none while she is Today's toolbar button (`BuddyPresence.showsInTodayCards`).
struct YourDayCard: View {
    let day: DayKey
    /// Today's 5-minute clock: a new value redraws the card, so it loads once more at 19:00 (when
    /// today's evening summary is due) without waiting for a change of the diary.
    var tick: Int = 0

    @Environment(AppModel.self) private var app
    @State private var loaded: YourDayLoaded?
    /// The 8 weeks' patterns, for "Nina noticed a new pattern" (YourDayPatternNews.swift).
    @State private var patterns: NutritionPatterns.Result?

    var body: some View {
        // Not when Nina is already the toolbar's Ask Nina button (one Nina per screen).
        let showsBuddy = BuddyPresence.showsInTodayCards(app)
        NinaCard(YourDayText.title, symbol: "moon.stars.fill", status: loaded?.summary.pill) {
            if let loaded {
                let noteShown = hasNote(loaded)
                YourDayCardContent(day: day, loaded: loaded, showsBuddy: showsBuddy)
                if let news = patternNews {
                    // One Nina per card: beside Ask Nina's note when there is one, else here.
                    YourDayPatternNewsRow(pattern: news, showsBuddy: showsBuddy && !noteShown)
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
        }
        .task(id: taskKey) {
            let next = await DaySummaryData.loadForView(app: app, day: day)
            guard !Task.isCancelled else { return }
            loaded = next
            if let facts = next.facts, let fingerprint = next.fingerprint {
                AIDayNotes.current(app).dayLoaded(app: app, facts: facts, fingerprint: fingerprint)
            }
        }
        .task(id: Self.patternsKey(app: app, day: day)) {
            guard Self.tellsPatterns(app: app, day: day) else { return }
            let insights = await NutritionInsights.load(app: app)
            guard !Task.isCancelled else { return }
            PatternNewsMemory.current(app).remember(insights.patterns)
            patterns = insights.patterns
        }
    }

    /// Ask Nina's evening note shows instead of the lines.
    private func hasNote(_ loaded: YourDayLoaded) -> Bool {
        AIDayNotes.current(app).display(app: app, day: day, fingerprint: loaded.fingerprint).note != nil
    }

    /// The strongest pattern not told yet, on today's and yesterday's card.
    private var patternNews: NutritionPatterns.Pattern? {
        guard Self.tellsPatterns(app: app, day: day), let patterns else { return nil }
        return PatternNewsMemory.current(app).news(patterns, today: app.today)
    }

    /// The day's data, the evening summary's switch, and whether it is evening yet.
    private var taskKey: String {
        let start = app.settings.dayStartHour
        let evening = ClockTime.diaryMinutes(ClockTime.minutes(of: Date()), dayStartHour: start) >= DaySummary.eveningMinutes
        return DaySummaryData.viewKey(app, day: day) + "-\(evening)"
    }
}

/// The card's lines (Nina's own summary), the AI note when there is one ("Nina's take", with Nina
/// beside it when the buddy is shown), its status and links.
struct YourDayCardContent: View {
    let day: DayKey
    let loaded: YourDayLoaded
    /// Buddy presence compact or full: Nina beside Ask Nina's note (the lines stay as they are).
    var showsBuddy = false

    @Environment(AppModel.self) private var app

    var body: some View {
        let display = AIDayNotes.current(app).display(app: app, day: day, fingerprint: loaded.fingerprint)
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                if let note = display.note {
                    YourDayNoteText(note: note, showsBuddy: showsBuddy)
                } else {
                    YourDayLines(summary: loaded.summary)
                }
                YourDayNoteStatus(day: day, loaded: loaded, display: display)
            }
            // Round 10: the day's nutrition score (YourDayScore.swift; off in Settings hides it).
            YourDayScoreRow(day: day)
            YourDayActions(day: day)
        }
    }
}

/// Nina's own lines: the headline, then calories and protein, the week or a health note, the tip.
struct YourDayLines: View {
    let summary: DaySummary.Summary

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            ForEach(Array(summary.cardLines.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .font(index == 0 ? NinaFont.row : NinaFont.rowDetail)
                    .foregroundStyle(index == 0 ? Color.primary : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "More" and "Ask Nina about this day" (side by side, or stacked when they don't fit). The ✦
/// sits right before its words (`YourDayLabelStyle`), not in a list row's wide icon column, where
/// it floated halfway between the two links.
struct YourDayActions: View {
    let day: DayKey

    @Environment(AppModel.self) private var app

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.xxl) {
                more
                ask
            }
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                more
                ask
            }
        }
        .labelStyle(YourDayLabelStyle())
    }

    private var more: some View {
        Button {
            app.sheet = .daySummary(day)
        } label: {
            Text("More")
        }
        .ninaLink()
        .accessibilityLabel("More about \(YourDayText.spokenDay(day, today: app.today))")
    }

    @ViewBuilder
    private var ask: some View {
        if app.asksNina {
            YourDayAskButton(day: day)
        }
    }
}

extension DaySummary.Summary {
    /// The verdict pill: on plan green; off plan warm, its arrow saying over or under; close and
    /// not enough logged neutral.
    var pill: StatusPill {
        switch verdict {
        case .onPlan: StatusPill(tone: .onTrack, text: verdict.title)
        case .close: StatusPill(tone: .neutral, text: verdict.title, symbol: "circle.lefthalf.filled")
        case .offPlan: StatusPill(tone: .outside, text: verdict.title,
                                  symbol: energy.difference > 0 ? "arrow.up.right" : "arrow.down.right")
        case .notEnoughLogged: StatusPill(tone: .neutral, text: verdict.title, symbol: "hourglass")
        }
    }
}

enum YourDayText {
    /// The card's title (the day itself is in Today's header).
    static let title = "Your day"
    /// The detail's title; the day is named under it (`Fmt.dayTitle`).
    static let pageTitle = "Your Day"
    static let askNina = "Ask Nina about this day"
    /// The label of Ask Nina's evening note (the buddy's take; it was "Written by Ask Nina").
    static let ninasTake = "Nina's take"

    /// "today", "Tuesday, 10 March".
    static func spokenDay(_ day: DayKey, today: DayKey) -> String {
        day == today ? "today" : day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
