import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

// Today's evening "Your day" card (NinaCore `DaySummary`): the day's verdict, two or three short
// lines – calories and protein, what the week so far means for the plan (or a health note), one tip
// for tomorrow – and "More" for the detail (`DaySummaryDetailView`). It shows from 19:00 or 30
// minutes after the last meal slot, once something is eaten, and on past days with food logged;
// never on days ahead, on the tour's practice page, or (for today) in the demo, whose screenshots
// must look the same at any hour. DayView lists it under the coach cards (one line per layout).

/// Reads what the summary needs (the day and the 4 weeks before it, off the main thread) and
/// works it out.
@MainActor
enum DaySummaryData {
    /// What the card's and the detail's `.task(id:)` reload on.
    static func key(_ app: AppModel, day: DayKey) -> String {
        "\(app.dataVersion)-\(day.rawValue)-\(app.today.rawValue)-\(app.health.weightsVersion)"
    }

    static func load(app: AppModel, day: DayKey) async -> DaySummary.Summary {
        // 4 weeks before the day: the markers' 7 days (or 28) and the measured maintenance.
        let start = day.adding(days: -NutrientMarkers.Window.month.days)
        let raw: NutritionRead.Raw
        if app.isSandbox || app.launch.isDemo {
            raw = NutritionRead.raw(context: app.container.mainContext, from: start, through: day)
        } else {
            raw = await NutritionRead.raw(container: app.container, from: start, through: day)
        }
        let store = app.store
        let settings = app.settings
        let days = store.nutritionDays(raw, from: start, through: day, settings: settings)
        let person = store.markerPerson(health: app.healthWeightReadings,
                                        proteinTarget: store.markerProteinTarget(through: day, settings: settings))
        let plan = settings.plan
        var maintenance: Double?
        if !(plan.isSetUp && plan.activePhase(on: day) != nil) {
            // Without a plan phase, the measured maintenance turns the week's average into kg.
            maintenance = store.measuredMaintenance(raw, through: min(day, app.today.adding(days: -1)), today: app.today,
                                                    health: app.healthWeightReadings, settings: settings)
        }
        let input = store.daySummaryInput(for: day, days: days, person: person, maintenance: maintenance, settings: settings)
        return DaySummary.summary(input, calendar: store.calendar)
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
                    YourDayCard(day: day)
                        .ninaListCard()
                }
                .listSectionSeparator(.hidden)
            } else {
                YourDayCard(day: day)
            }
        }
    }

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

/// "Your day": the verdict pill, the lines, "More".
struct YourDayCard: View {
    let day: DayKey

    @Environment(AppModel.self) private var app
    @State private var summary: DaySummary.Summary?

    var body: some View {
        NinaCard(YourDayText.title(day, today: app.today), symbol: "moon.stars.fill", status: summary?.pill) {
            if let summary {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    ForEach(Array(summary.cardLines.enumerated()), id: \.offset) { index, line in
                        Text(line)
                            .font(index == 0 ? NinaFont.row : NinaFont.rowDetail)
                            .foregroundStyle(index == 0 ? Color.primary : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                Button {
                    app.sheet = .daySummary(day)
                } label: {
                    Text("More")
                }
                .ninaLink()
                .accessibilityLabel("More about \(YourDayText.spokenDay(day, today: app.today))")
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
        }
        .task(id: DaySummaryData.key(app, day: day)) {
            let loaded = await DaySummaryData.load(app: app, day: day)
            guard !Task.isCancelled else { return }
            summary = loaded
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
    /// "Your day" today, "Your Tuesday" on other days.
    static func title(_ day: DayKey, today: DayKey) -> String {
        guard day != today else { return "Your day" }
        return "Your " + day.date().formatted(.dateTime.weekday(.wide))
    }

    /// The detail's title: "Your Day", "Your Tuesday".
    static func pageTitle(_ day: DayKey, today: DayKey) -> String {
        day == today ? "Your Day" : title(day, today: today)
    }

    /// "today", "Tuesday, 10 March".
    static func spokenDay(_ day: DayKey, today: DayKey) -> String {
        day == today ? "today" : day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
