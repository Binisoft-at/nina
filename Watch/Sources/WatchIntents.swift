import AppIntents
import Foundation
import SwiftData
import NinaCore

// Siri on the watch (round 7): "Log food in Nina", "Add a glass of water in Nina", "Calories left
// in Nina", "Log weight in Nina", "Today is a Tennis day in Nina" and "Mark Creatine done in Nina"
// work on the wrist without the iPhone – the same phrases as on the iPhone, in English and German
// (Watch/Resources/<language>.lproj/AppShortcuts.strings). Every intent writes through the store
// with the watch's rules: today is the diary day, water is 1–5,000 ml, a weigh-in passes the
// weigh-in's sanity check, day types and checks come from the plan. When the app is running its
// model does the write (the Undo bar, the haptic); otherwise the store does, and its save writes
// the face's numbers. The watch never writes to Apple Health or Thalia: the iPhone does that once
// the entries reach it through iCloud. Energy is always kcal.

/// "Log food in Nina" on the watch: the same text as the watch's dictation ("2 eggs and a toast").
struct WatchLogFoodIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Food"
    static let description: IntentDescription? = IntentDescription("Logs foods to today in Nina, e.g. \u{201C}2 eggs and a toast\u{201D} or \u{201C}200 g Skyr\u{201D}.")

    @Parameter(title: "What did you eat?")
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = WatchIntentContext.store
        let settings = store.settings
        let all = await WatchIntentContext.quickMatches(text, store: store, language: settings.language)
        // A line whose amount is only Nina's guess isn't logged unseen (the watch's dictation
        // shows it, marked, to check first).
        let matches = all.filter { $0.isResolved && !$0.amountIsGuess }
        let unsure = all.filter { $0.isResolved && $0.amountIsGuess }.map(\.item.query).filter { !$0.isEmpty }
        // What wasn't found is said, not dropped.
        let missing = all.filter { !$0.isResolved }.map(\.item.query).filter { !$0.isEmpty }
        guard !matches.isEmpty else {
            if !unsure.isEmpty {
                return .result(dialog: "I couldn't tell how much \(WatchIntentContext.quoted(unsure)) was. Open Nina to add it with the amount.")
            }
            return .result(dialog: "I couldn't find \u{201C}\(text)\u{201D} in Nina. Open Nina on your iPhone to create it.")
        }
        // The meal now, knowing what today has – or the one picked on the Log page a moment ago.
        let suggested = store.suggestedMeal().id
        let logged: QuickLogResult
        let meal: String
        if let app = WatchIntentContext.app {
            meal = app.currentLogMeal(suggested: suggested)
            logged = app.logMatches(matches, meal: meal)
        } else {
            meal = suggested
            logged = store.logQuickMatches(matches, day: settings.today(), meal: meal, source: "watch", language: settings.language)
        }
        guard !logged.isEmpty else {
            return .result(dialog: "Nothing was logged. Open Nina to add it.")
        }
        var answer = "Logged \(logged.names.joined(separator: ", ")) to \(settings.meal(meal).name.lowercased()) – \(WatchIntentContext.kcal(logged.energy))."
        if !missing.isEmpty {
            answer += " Couldn't find \(WatchIntentContext.quoted(missing)) – open Nina to add it."
        }
        if !unsure.isEmpty {
            answer += " Couldn't tell how much \(WatchIntentContext.quoted(unsure)) was – open Nina to add it with the amount."
        }
        return .result(dialog: "\(answer)")
    }
}

/// "Add a glass of water in Nina": your glass size unless you say how much.
struct WatchLogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Water"
    static let description: IntentDescription? = IntentDescription("Adds a glass of water (your glass size in Nina) or the amount you say to today.")

    @Parameter(title: "Milliliters")
    var milliliters: Int?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = WatchIntentContext.store
        let settings = store.settings
        let today = settings.today()
        let amount: Double = milliliters.map { Double($0) } ?? settings.waterGlass
        // 1–5,000 ml (`WaterAmount`): "-250" never subtracts water.
        guard WaterAmount.isValid(amount) else {
            let said = milliliters.map { "\($0) ml" } ?? "Your glass size"
            return .result(dialog: "\(said) isn't an amount of water Nina can add – anything from \(WaterAmount.rangeText) works. Nothing was added.")
        }
        if let app = WatchIntentContext.app {
            app.addWater(amount)
        } else {
            store.addWater(amount, day: today)
        }
        let total = store.water(on: today).map(\.amount).reduce(0, +)
        return .result(dialog: "Added \(Fmt.milliliters(amount)) – \(Fmt.volume(total)) today.")
    }
}

/// "Calories left in Nina": today's calories and protein, as the watch face shows them.
struct WatchCaloriesLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Calories Left Today"
    static let description: IntentDescription? = IntentDescription("Tells you what's left of today's calories and protein in Nina.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // The activity bonus is the iPhone's reading of Apple Health (`WatchPhoneLink.activeEnergy`).
        let snapshot = WatchIntentContext.store.todaySnapshot()
        let remaining = snapshot.remaining
        let energy = remaining >= 0
            ? "\(WatchIntentContext.kcal(remaining)) left today"
            : "\(WatchIntentContext.kcal(-remaining)) over today"
        return .result(dialog: "\(energy). Protein \(Fmt.number(snapshot.protein)) of \(Fmt.number(snapshot.proteinGoal)) g.")
    }
}

// MARK: - Coach

/// "Log weight in Nina": today's weigh-in in kilograms, with the watch weigh-in's sanity check –
/// outside 25–300 kg nothing is saved (a misplaced decimal point is named: "742" → 74.2 kg), more
/// than 3 kg from the 7-day average isn't saved either: the watch's weigh-in asks first.
struct WatchLogWeightIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Weight"
    static let description: IntentDescription? = IntentDescription("Saves today's weigh-in in Nina, in kilograms – e.g. 74.2.")
    /// Its answers say the 7-day average: only on an unlocked watch.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Weight (kg)", description: "Your weight in kilograms, e.g. 74.2.", controlStyle: .field,
               requestValueDialog: "How much do you weigh, in kilograms?")
    var kilograms: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$kilograms) kg")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = WatchIntentContext.store
        let settings = store.settings
        let now = Date()
        let today = settings.today(now: now, calendar: store.calendar)
        let signal = store.weightSignal(settings: settings)
        // To 0.1 kg, as the weigh-in.
        let value = (kilograms * 10).rounded() / 10
        switch signal.sanity(value, on: today) {
        case .ok:
            break
        case .outOfRange:
            let reference = signal.average(on: today).value ?? signal.trend(on: today)
            guard let suggestion = WeightSignal.typoSuggestion(for: value, reference: reference) else {
                return .result(dialog: "\(Fmt.kilograms(value)) isn't a weight Nina can save – anything from 25 to 300 kg works. Nothing was saved.")
            }
            return .result(dialog: "\(Fmt.kilograms(value)) can't be right – did you mean \(Fmt.kilograms(suggestion))? Nothing was saved; say it again with that weight.")
        case .typo(let reference):
            return .result(dialog: "\(Fmt.kilograms(value)) is more than 3 kg from your 7-day average of \(Fmt.kilograms(reference)). Nothing was saved – to save it anyway, use the weigh-in on Nina's Coach page.")
        }
        if let app = WatchIntentContext.app {
            app.logWeight(value, time: now)
        } else {
            store.addWeight(value, day: today, time: now)
        }
        if let average = store.weightSignal(settings: settings).average(on: today).value {
            return .result(dialog: "Saved \(Fmt.kilograms(value)). Your 7-day average is \(Fmt.kilograms(average)).")
        }
        return .result(dialog: "Saved \(Fmt.kilograms(value)) for today.")
    }
}

/// "Today is a Tennis day in Nina": today's day type from the plan (or back to the schedule).
struct WatchSetDayTypeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Day Type"
    static let description: IntentDescription? = IntentDescription("Picks today's day type from your plan in Nina – Gym, Tennis, Rest … – and today's targets follow it.")

    @Parameter(title: "Day Type", requestValueDialog: "Which day type is today?")
    var dayType: WatchDayTypeEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Today is \(\.$dayType)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = WatchIntentContext.store
        let settings = store.settings
        let calendar = store.calendar
        let today = settings.today(now: Date(), calendar: calendar)
        guard settings.plan.isSetUp, !settings.plan.dayTypes.isEmpty else {
            return .result(dialog: "Your plan in Nina has no day types yet. Open Nina on your iPhone → My Plan to add some.")
        }
        var typeID: String?
        if dayType.id != WatchDayTypeEntity.scheduleID {
            guard settings.plan.dayType(id: dayType.id) != nil else {
                return .result(dialog: "\u{201C}\(dayType.name)\u{201D} isn't a day type in your plan any more.")
            }
            typeID = dayType.id
        }
        if let app = WatchIntentContext.app {
            app.setDayType(typeID, on: today)
        } else {
            store.setDayType(day: today, typeID: typeID)
        }
        let updated = store.settings
        let target = WatchIntentContext.kcal(updated.targets(for: today, calendar: calendar).energy)
        guard let type = updated.dayType(for: today, calendar: calendar) else {
            return .result(dialog: "Back to your schedule – \(target) today.")
        }
        if typeID == nil {
            return .result(dialog: "Back to your schedule: today is a \(CoachSiriNames.dayTitle(type.name)), \(target).")
        }
        return .result(dialog: "Today is a \(CoachSiriNames.dayTitle(type.name)) – \(target).")
    }
}

/// "Mark Creatine done in Nina": ticks one of the plan's daily checks off for today.
struct WatchMarkCheckDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark Check Done"
    static let description: IntentDescription? = IntentDescription("Ticks one of your plan's daily checks off for today in Nina, e.g. Creatine.")

    @Parameter(title: "Check", requestValueDialog: "Which check?")
    var check: WatchCheckEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Mark \(\.$check) done")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = WatchIntentContext.store
        let settings = store.settings
        let today = settings.today(now: Date(), calendar: store.calendar)
        guard let item = settings.plan.check(id: check.id) else {
            return .result(dialog: "\u{201C}\(check.name)\u{201D} isn't a daily check in your plan any more.")
        }
        guard store.checkStates(on: today)[item.id] != .done else {
            return .result(dialog: "\(item.name) is already done today.")
        }
        if let app = WatchIntentContext.app {
            app.setCheck(item.id, state: .done, on: today)
        } else {
            store.setCheck(day: today, checkID: item.id, state: .done)
        }
        let due = WatchCoachEntities.dueChecks(store: store)
        let states = store.checkStates(on: today)
        let done = due.filter { states[$0.id] == .done }.count
        guard !due.isEmpty, due.contains(where: { $0.id == item.id }) else {
            return .result(dialog: "\(item.name) ticked off.")
        }
        return .result(dialog: "\(item.name) ticked off – \(done) of \(due.count) checks done today.")
    }
}

// MARK: - Entities

/// A day type of the plan for Siri ("Tennis", 2,600 kcal today), plus "Back to Schedule". Siri also
/// hears "Tennis day" and "Tennistag" (`CoachSiriNames`).
struct WatchDayTypeEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Day Type"
    static let defaultQuery = WatchDayTypeQuery()
    /// "Back to Schedule": not a day type of the plan (ids there are letters and digits only).
    static let scheduleID = "@schedule"

    let id: String
    let name: String
    /// "🎾 · 2,600 kcal today".
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        let synonyms: [LocalizedStringResource] = id == WatchDayTypeEntity.scheduleID
            ? []
            : CoachSiriNames.dayTypeSynonyms(name).map { text -> LocalizedStringResource in "\(text)" }
        return DisplayRepresentation(title: "\(name)", subtitle: "\(detail)", image: nil, synonyms: synonyms)
    }
}

struct WatchDayTypeQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [WatchDayTypeEntity.ID]) async throws -> [WatchDayTypeEntity] {
        WatchCoachEntities.dayTypes().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [WatchDayTypeEntity] {
        WatchCoachEntities.dayTypes().filter { CoachSiriNames.matches(string, name: $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [WatchDayTypeEntity] {
        WatchCoachEntities.dayTypes()
    }
}

/// A daily check of the plan for Siri ("Creatine", 3–5 g · open today).
struct WatchCheckEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Daily Check"
    static let defaultQuery = WatchCheckQuery()

    let id: String
    let name: String
    /// "💊 · 3–5 g · open today".
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(detail)")
    }
}

struct WatchCheckQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [WatchCheckEntity.ID]) async throws -> [WatchCheckEntity] {
        WatchCoachEntities.checks().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [WatchCheckEntity] {
        WatchCoachEntities.checks().filter { CoachSiriNames.matches(string, name: $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [WatchCheckEntity] {
        WatchCoachEntities.checks()
    }
}

/// The plan's day types and checks as entities, read fresh from the watch's store.
@MainActor
enum WatchCoachEntities {
    /// Every day type in plan order with today's kcal if picked, then "Back to Schedule"; empty
    /// without day types.
    static func dayTypes() -> [WatchDayTypeEntity] {
        let store = WatchIntentContext.store
        let settings = store.settings
        let plan = settings.plan
        let calendar = store.calendar
        guard plan.isSetUp, !plan.dayTypes.isEmpty else { return [] }
        let today = settings.today(now: Date(), calendar: calendar)
        let fallback = settings.legacyTargets(for: today, calendar: calendar)
        let current = plan.dayType(on: today, marks: settings.dayTypeMarks, calendar: calendar)?.id
        var entities = plan.dayTypes.map { (type: CoachPlan.DayType) -> WatchDayTypeEntity in
            var marks = settings.dayTypeMarks
            marks[today.rawValue] = type.id
            let energy = plan.targets(on: today, marks: marks, fallback: fallback, calendar: calendar).energy
            var parts = [TodaySnapshot.emoji(of: type), "\(WatchIntentContext.kcal(energy)) today"]
            if type.id == current { parts.append("today's type") }
            return WatchDayTypeEntity(id: type.id, name: type.name, detail: parts.filter { !$0.isEmpty }.joined(separator: " · "))
        }
        entities.append(WatchDayTypeEntity(id: WatchDayTypeEntity.scheduleID, name: "Back to Schedule",
                                           detail: "The day type your plan's schedule gives today"))
        return entities
    }

    /// Every daily check: the ones due today first, then the rest.
    static func checks() -> [WatchCheckEntity] {
        let store = WatchIntentContext.store
        let plan = store.settings.plan
        guard plan.isSetUp, !plan.checks.isEmpty else { return [] }
        let today = store.settings.today(now: Date(), calendar: store.calendar)
        let states = store.checkStates(on: today)
        let due = dueChecks(store: store)
        let dueIDs = Set(due.map(\.id))
        var entities = due.map { (check: CoachPlan.Check) -> WatchCheckEntity in
            WatchCheckEntity(id: check.id, name: check.name, detail: detail(check, state: states[check.id], isDue: true))
        }
        for check in plan.checks where !dueIDs.contains(check.id) {
            entities.append(WatchCheckEntity(id: check.id, name: check.name, detail: detail(check, state: states[check.id], isDue: false)))
        }
        return entities
    }

    /// The plan's checks due today (today's day type decides the ones tied to day types).
    static func dueChecks(store: NinaStore) -> [CoachPlan.Check] {
        let settings = store.settings
        let calendar = store.calendar
        let today = settings.today(now: Date(), calendar: calendar)
        let typeID = settings.dayType(for: today, calendar: calendar)?.id
        return settings.plan.checks.filter { $0.isDue(on: today, dayTypeID: typeID, calendar: calendar) }
    }

    private static func detail(_ check: CoachPlan.Check, state: CheckState?, isDue: Bool) -> String {
        let stateText: String
        switch state {
        case .done?: stateText = "done today"
        case .skipped?: stateText = "not today"
        case nil: stateText = isDue ? "open today" : "not due today"
        }
        return [check.emoji, check.dose.trimmingCharacters(in: .whitespaces), stateText].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Where the watch's intents act and what they say.
@MainActor
enum WatchIntentContext {
    /// The running watch app's model, when there is one.
    static var app: WatchModel? { WatchModel.current }

    /// The app's store, else one on the shared container (a launch that only answers Siri).
    static var store: NinaStore {
        app?.store ?? NinaStore(context: Persistence.shared.container.mainContext)
    }

    /// "2 eggs and a toast" → matches, from the running app's food library (built off the main
    /// thread, waited for), else from one built now for this request.
    static func quickMatches(_ text: String, store: NinaStore, language: FoodLanguage) async -> [QuickMatch] {
        if let app {
            await app.prepareLibrary()
            if let library = app.library { return library.quickMatches(text) }
        }
        let library = FoodLibrary()
        library.rebuild(context: store.context, language: language)
        return library.quickMatches(text)
    }

    /// "2,500 kcal" – Nina always speaks kcal.
    static func kcal(_ value: Double) -> String {
        Fmt.number(value.rounded(), decimals: 0) + " kcal"
    }

    /// "“kebab”, “ayran”".
    static func quoted(_ words: [String]) -> String {
        words.map { "\u{201C}\($0)\u{201D}" }.joined(separator: ", ")
    }
}

// MARK: - Phrases

/// The phrases Siri knows on the watch without any setup – the iPhone's own (`NinaShortcuts`).
/// German phrases come from `Watch/Resources/de.lproj/AppShortcuts.strings`.
struct NinaWatchShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WatchLogFoodIntent(), phrases: [
            "Log food in \(.applicationName)",
            "Add food to \(.applicationName)",
        ], shortTitle: "Log Food", systemImageName: "fork.knife")
        AppShortcut(intent: WatchLogWaterIntent(), phrases: [
            "Log water in \(.applicationName)",
            "Add a glass of water in \(.applicationName)",
        ], shortTitle: "Log Water", systemImageName: "drop.fill")
        AppShortcut(intent: WatchCaloriesLeftIntent(), phrases: [
            "Calories left in \(.applicationName)",
            "How many calories are left in \(.applicationName)",
        ], shortTitle: "Calories Left", systemImageName: "flame")
        AppShortcut(intent: WatchLogWeightIntent(), phrases: [
            "Log weight in \(.applicationName)",
            "Log my weight in \(.applicationName)",
            "Weigh in with \(.applicationName)",
        ], shortTitle: "Log Weight", systemImageName: "scalemass")
        AppShortcut(intent: WatchSetDayTypeIntent(), phrases: [
            "Today is a \(\.$dayType) in \(.applicationName)",
            "Today is \(\.$dayType) in \(.applicationName)",
            "Set the day type in \(.applicationName)",
        ], shortTitle: "Set Day Type", systemImageName: "calendar")
        AppShortcut(intent: WatchMarkCheckDoneIntent(), phrases: [
            "Mark \(\.$check) done in \(.applicationName)",
            "\(\.$check) done in \(.applicationName)",
            "Tick off a check in \(.applicationName)",
        ], shortTitle: "Mark Check Done", systemImageName: "checkmark.circle")
    }
}

/// Siri learns the plan's day types and checks for the phrases that name one; told again only
/// when their names change (`WatchModel.reloadCoachIfChanged`).
@MainActor
enum WatchShortcutNames {
    private static var key: String?

    static func update(plan: CoachPlan) {
        let names = (plan.dayTypes.map { "\($0.id)=\($0.name)" } + plan.checks.map { "\($0.id)=\($0.name)" }).joined(separator: "|")
        guard names != key else { return }
        key = names
        NinaWatchShortcuts.updateAppShortcutParameters()
    }
}
