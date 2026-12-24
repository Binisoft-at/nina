import SwiftUI
import NinaCore

// Round 10: Today's log field – a real text field at the bottom of Today (iPhone, iPad, Mac), in
// place of the bar that opened Log Food. It reads like Log Food's field (round 9): day, meal and time
// words move where the food goes (`OmniText`, `LogTarget` from `.shown(day:)`), strong library hits
// only (`SuggestionCut`), and Return does what `OmniRoute` says – the top food, every line of a meal,
// Nina for what isn't known (her review comes first), Ask Nina for a question, or Log Food with the
// text. The suggestions above the field follow `LogFieldPanel`.
//
// The model outlives the day on screen (Today rebuilds its list per day), so what is typed stays
// when the week strip moves; one per app like `QuickLog` (`live`, `demo`).

@MainActor
@Observable
final class TodayLogField {
    /// This device's field.
    static let live = TodayLogField()
    /// The screenshots'.
    static let demo = TodayLogField()
    /// The tour's practice page's: what is typed there never shows on the real Today.
    static let practice = TodayLogField()

    static func current(_ app: AppModel) -> TodayLogField {
        if app.isSandbox { return practice }
        return app.launch.isDemo ? demo : live
    }

    /// What is typed.
    var text = ""
    /// The field asks for the focus when this changes (Start with the log field, the demo).
    var focusRequest = 0
    /// The field gives the focus up when this changes (Esc, a scroll, after logging).
    var blurRequest = 0
    /// The field has the focus (the view reports it).
    var isFocused = false
    /// The focus was asked for and the field hasn't had it yet (it may not be on screen yet).
    var wantsFocus = false
    /// `-DemoScreen today-typing`: the suggestions show even while the keyboard doesn't (CI).
    var showsPanelUnfocused = false
    /// A meal picked in the destination menu: it holds whatever the words say (until logged).
    var pickedMeal: String?
    /// The suggestion picked with ↑ / ↓ (an index into `panel.rows`); nil = Return's own row.
    var highlight: Int?
    /// Waiting for the food library (a cold start) or handing the text to Nina.
    private(set) var isSending = false
    /// How many food rows fit above the keyboard (`LogFieldPanel.limit`; the bar sets it).
    var rowLimit = LogFieldPanel.defaultLimit
    /// The bar's height from the window's bottom edge (the Mac's toasts float above it).
    var barHeight: CGFloat = 0

    // What the text says, worked out by `update(app:)`.
    private(set) var reading: OmniText.Reading?
    private(set) var target: LogTarget?
    private(set) var matches: [QuickMatch] = []
    private(set) var cut = SuggestionCut.cut([])
    private(set) var isQuick = false
    private(set) var route: OmniRoute = .none
    private(set) var panel = LogFieldPanel.Panel.empty
    private var strengths: [UUID: MatchStrength] = [:]
    private var matchedText = ""
    private var matchedVersion = -1
    private var shownKey = ""

    // MARK: Reading the text

    /// Everything the suggestions depend on.
    func key(_ app: AppModel) -> String {
        [text, "\(app.library.version)", app.language.rawValue, app.selectedDay.rawValue, pickedMeal ?? "",
         "\(app.dataVersion)", "\(app.clockTick)", app.today.rawValue, QuickLog.isReady(app) ? "1" : "0", "\(rowLimit)"]
            .joined(separator: "\u{1}")
    }

    /// The food words (without day, meal and time words), trimmed.
    var query: String {
        (reading?.food ?? text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Where the food goes now; before the first update the bar's own target.
    func destination(_ app: AppModel) -> LogTarget {
        target ?? app.logTarget(for: .shown(day: app.selectedDay))
    }

    /// Reads the text again if anything it depends on changed: the target, the quick-add lines,
    /// the strong hits, the route and the panel.
    func update(_ app: AppModel) {
        let key = key(app)
        guard key != shownKey else { return }
        shownKey = key
        let library = app.library
        let meals = app.settings.meals
        let calendar = app.store.calendar
        let words = OmniText.read(text, today: app.today, meals: meals, calendar: calendar)
        reading = words
        target = retarget(app, words: words)
        let food = words.food
        let quick = FoodLibrary.looksLikeQuickAdd(food)
        if food != matchedText || library.version != matchedVersion {
            matches = quick ? library.quickMatches(food) : []
            strengths = TodayLogField.strengths(of: matches, library: library)
            matchedText = food
            matchedVersion = library.version
        }
        isQuick = quick
        let trimmed = query
        if trimmed.isEmpty || quick {
            cut = SuggestionCut.cut([])
        } else {
            cut = SuggestionCut.cut(library.ranked(trimmed, limit: 40))
        }
        route = OmniRoute.route(routeInput(app))
        let recents: [String] = trimmed.isEmpty
            ? library.recents(for: destination(app).meal, limit: 8, now: app.now).all.map(\.ref.rawValue)
            : []
        let shown = panel.rows
        panel = LogFieldPanel.panel(LogFieldPanel.Input(route: route, isQuickAdd: quick && !matches.isEmpty,
                                                        strongIDs: cut.strong.map(\.record.ref.rawValue),
                                                        recentIDs: recents,
                                                        mealName: app.settings.meal(destination(app).meal).name,
                                                        limit: rowLimit))
        // A row picked with ↑ / ↓ stays only while the rows do (new words: Return's own row again).
        highlight = LogFieldPanel.keptHighlight(highlight, old: shown, new: panel.rows)
    }

    /// The bar's target (the day on screen, the meal of the hour) with a picked meal, then the words.
    private func retarget(_ app: AppModel, words: OmniText.Reading) -> LogTarget {
        var base = app.logTarget(for: .shown(day: app.selectedDay))
        if let pickedMeal {
            base.meal = pickedMeal
            base.mealSource = .picked
        }
        let store = app.store
        return base.applying(words, pickedDay: false, pickedMeal: pickedMeal != nil, today: app.today,
                             nowMinutes: ClockTime.minutes(of: app.now, calendar: store.calendar), meals: app.settings.meals,
                             dayMeals: { (day: DayKey) -> (logged: Set<String>, planned: Set<String>) in
                                 AppModel.mealsWithFood(store.entries(on: day))
                             },
                             calendar: store.calendar)
    }

    private static func strengths(of matches: [QuickMatch], library: FoodLibrary) -> [UUID: MatchStrength] {
        var result: [UUID: MatchStrength] = [:]
        for match in matches {
            if let food = match.food, let strength = library.strength(of: food.ref, for: match.item.query) {
                result[match.id] = strength
            }
        }
        return result
    }

    private func routeInput(_ app: AppModel) -> OmniRoute.Input {
        let quick = isQuick && !matches.isEmpty
        return OmniRoute.Input(food: query, isQuestion: reading?.isQuestion ?? OmniText.isQuestion(text), isQuickAdd: quick,
                               lines: quick ? matches.map(routeLine) : [],
                               top: cut.returnDefault?.strength ?? cut.other.first?.strength,
                               ninaReady: QuickLog.isReady(app), libraryReady: app.library.isReady)
    }

    private func routeLine(_ match: QuickMatch) -> OmniRoute.Line {
        OmniRoute.Line(isResolved: match.isResolved, strength: strengths[match.id], isEnergyOnly: match.item.isEnergyOnly)
    }

    // MARK: What the rows show

    /// A food row's record.
    func record(_ row: LogFieldPanel.Row, app: AppModel) -> FoodRecord? {
        guard case .food(let key) = row else { return nil }
        return app.library.record(FoodRef(key))
    }

    /// The row Return stands for: the one picked with ↑ / ↓, else the panel's.
    var returnRow: LogFieldPanel.Row? {
        if let highlight, panel.rows.indices.contains(highlight) { return panel.rows[highlight] }
        return panel.returnRow
    }

    /// The lines that are known ("2 × Egg, raw + White toast bread" on the "Add 2" row), in the
    /// order typed.
    var resolvedLines: [QuickMatch] {
        matches.filter(\.isResolved)
    }

    /// The kcal of the lines that are known (the "Add 3" row).
    var foundEnergy: Double {
        resolvedLines.map(\.nutrients.energy).reduce(0, +)
    }

    /// Eaten or planned where it goes.
    func status(_ app: AppModel) -> EntryStatus {
        let target = destination(app)
        return target.status(today: app.today, nowMinutes: ClockTime.minutes(of: app.now, calendar: app.store.calendar),
                             meals: app.settings.meals)
    }

    /// nil when it is the day's usual status, so the log calls' own checks still apply.
    private func statusToPass(_ app: AppModel) -> EntryStatus? {
        let status = status(app)
        return status == app.defaultStatus(on: destination(app).day) ? nil : status
    }

    /// A clock time in the words ("um 7"): the entry's time on its day.
    private func typedTime(_ app: AppModel) -> Date? {
        let target = destination(app)
        guard let minutes = target.minutes else { return nil }
        return target.day.date(minutes: minutes, dayStartHour: app.settings.dayStartHour, calendar: app.store.calendar)
    }

    // MARK: Doing it

    /// Return (or the send button): the highlighted row, else what `OmniRoute` says.
    func submit(_ app: AppModel) {
        guard !isSending else { return }
        update(app)
        if route == .wait {
            waitForLibrary(app)
            return
        }
        guard let row = returnRow else { return }
        perform(row, app: app, fromReturn: true)
    }

    /// A row's ⊕ or a tap on it.
    func perform(_ row: LogFieldPanel.Row, app: AppModel, fromReturn: Bool = false) {
        let target = destination(app)
        switch row {
        case .food:
            guard let record = record(row, app: app) else { return }
            app.log(record, amount: record.initialAmount(language: app.language), day: target.day, meal: target.meal,
                    time: typedTime(app), status: statusToPass(app))
            finished(app, blurs: fromReturn)
        case .addAll:
            let resolved = matches.filter(\.isResolved)
            guard !resolved.isEmpty else { return }
            app.logMatches(resolved, day: target.day, meal: target.meal, time: typedTime(app), status: statusToPass(app))
            finished(app, blurs: fromReturn)
        case .addFound:
            let resolved = matches.filter(\.isResolved)
            guard !resolved.isEmpty else { return }
            let missing = matches.filter { !$0.isResolved }.map(\.item)
            app.logMatches(resolved, day: target.day, meal: target.meal, time: typedTime(app), status: statusToPass(app),
                           missing: missing.map(QuickAddOutcome.missingName))
            // What wasn't found stays in the field, for Log Food or Create.
            text = QuickAddOutcome.leftoverText(missing)
            highlight = nil
        case .nina:
            sendToNina(app)
        case .ask:
            let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !question.isEmpty else { return }
            clear()
            blurRequest += 1
            app.askNina(question, newChat: true, send: true)
        case .open:
            openLogFood(app)
        }
    }

    /// Log Food with what is typed (all results, Create, the portion page): the text moves there.
    func openLogFood(_ app: AppModel) {
        let typed = text
        clear()
        blurRequest += 1
        app.openComposer(.shown(day: app.selectedDay), text: typed)
    }

    /// Nina logs the text: the lines found go along as they are, Nina finds or makes the rest. The
    /// field empties at once; the bar shows how it goes (and her review, before anything is added).
    private func sendToNina(_ app: AppModel) {
        let target = destination(app)
        let words = reading ?? OmniText.read(text, today: app.today, meals: app.settings.meals, calendar: app.store.calendar)
        let quick = isQuick && !matches.isEmpty
        let found: [QuickMatch]
        let missing: [String]
        if quick {
            let isFound: (QuickMatch) -> Bool = { [self] match in OmniRoute.lineIsFound(routeLine(match), ninaReady: true) }
            found = matches.filter(isFound)
            missing = matches.filter { !isFound($0) }.map(\.item.original)
        } else {
            found = []
            missing = [query]
        }
        let request = QuickLogRequest(text: text.trimmingCharacters(in: .whitespacesAndNewlines), reading: words,
                                      entry: .shown(day: app.selectedDay), target: target, status: status(app),
                                      found: found, missing: missing)
        switch QuickLog.current(app).send(request, app: app) {
        case .started, .queued:
            finished(app, blurs: true)
        case .duplicate:
            app.toasts.show("Already sent to Nina", symbol: "sparkles")
        case .busy:
            app.toasts.show("Nina is still busy \u{2013} try again in a moment", symbol: "hourglass")
        case .notReady:
            // Nina went away meanwhile: what the text means without her.
            var input = routeInput(app)
            input.ninaReady = false
            let next = OmniRoute.route(input)
            let rows = LogFieldPanel.panel(LogFieldPanel.Input(route: next, isQuickAdd: quick,
                                                               strongIDs: cut.strong.map(\.record.ref.rawValue),
                                                               limit: rowLimit))
            if let row = rows.returnRow, row != .nina { perform(row, app: app, fromReturn: true) }
        default:
            break
        }
    }

    /// The food library's first build is still on its way (a cold start): up to 2 s, then decide.
    private func waitForLibrary(_ app: AppModel) {
        isSending = true
        Task { @MainActor [weak self] in
            for _ in 0..<20 where !app.library.isReady {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard let self else { return }
            self.isSending = false
            self.shownKey = ""
            self.update(app)
            guard self.route != .wait, let row = self.returnRow else { return }
            self.perform(row, app: app, fromReturn: true)
        }
    }

    /// Logged: the field empties for the next food; after Return the keyboard goes down, so the
    /// meal and the toast with Undo show.
    private func finished(_ app: AppModel, blurs: Bool) {
        clear()
        if blurs { blurRequest += 1 }
        update(app)
    }

    /// Empties the field and forgets the picked meal and highlight.
    func clear() {
        text = ""
        pickedMeal = nil
        highlight = nil
    }

    /// ↑ / ↓ on a keyboard: moves the highlight through the rows (wrapping), starting at Return's row.
    func moveHighlight(by step: Int) {
        let count = panel.rows.count
        guard count > 0 else { return }
        let start = highlight ?? panel.returnRow.flatMap { panel.rows.firstIndex(of: $0) } ?? (step > 0 ? -1 : count)
        highlight = ((start + step) % count + count) % count
    }

    /// Starts typing in the field (Start with the log field, the demo).
    func focus() {
        wantsFocus = true
        focusRequest += 1
    }
}

// MARK: - Start with the log field

extension AppModel {
    /// Settings → "Start with the log field" (this device): Today's field takes the focus when Nina
    /// comes to the front on Today (`LogFieldStart`). A moment later, so a link, a sheet or the tour
    /// that comes with it opens first and keeps it down; never in the demo or on the practice page.
    func startLogFieldIfAsked(_ moment: LogFieldStart.Moment) {
        guard !launch.isDemo, !isSandbox else { return }
        let isOn = UserDefaults.standard.bool(forKey: LogFieldStart.storageKey)
        guard LogFieldStart.focuses(isOn: isOn, moment: moment, onToday: TodayLogBar.isShown(self) && logBarEntry != .elsewhere,
                                    isCovered: sheet != nil || tour != nil, now: Date()) else { return }
        // At launch after the tour's offer (0.9 s, RootView); back from the background sooner.
        let wait: Duration = moment == .launch ? .milliseconds(1300) : .milliseconds(450)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: wait)
            guard let self, TodayLogBar.isUp(self) else { return }
            TodayLogField.current(self).focus()
        }
    }
}
