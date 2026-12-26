import Foundation
import BinisoftKit
import NinaCore

/// Ask Nina's tools: what the assistant may read and propose. The texts, schemas and answers are
/// NinaCore's (`AIAssistant`); this side gathers the facts from the store and the food library on
/// the main actor. The order is fixed (it is part of the cached prompt).
///
/// More tools: add them to `lookups(app:ask:)` – an `AIFunctionTool` whose name, description and
/// schema come from NinaCore – and name them in `AIAssistant.system`, so the prompt stays one
/// byte-stable text. Nina's analyses (markers, patterns, day summaries) are in
/// `NinaToolbox+Insights.swift`.
///
/// Apple Health values (weigh-ins from Health, active energy) are only in the answers while
/// Settings → AI → "Share Apple Health values" is on (`AskNina.sharesHealth`, read per call).
struct NinaToolbox: AIToolbox {
    let tools: [any AITool]

    init(app: AppModel, ask: AskNina, chatID: UUID) {
        tools = Self.lookups(app: app, ask: ask) + Self.insights(app: app, ask: ask)
            + [Self.proposeTool(app: app, ask: ask, chatID: chatID)] + Self.memoryTools(app: app, ask: ask)
    }

    /// Build 85, after propose_changes (the order of `AIAssistant.Tool`): the foods logged most, and
    /// Nina's memory – `remember` and `forget` save at once and run one after the other.
    static func memoryTools(app: AppModel, ask: AskNina) -> [any AITool] {
        [
            AIFunctionTool(name: AIAssistant.Tool.getFrequentFoods.rawValue, description: AIAssistant.description(of: .getFrequentFoods),
                           inputSchema: AIAssistant.schema(of: .getFrequentFoods)) { call in
                await frequentFoods(call.input, app: app)
            },
            AIFunctionTool(name: AIAssistant.Tool.remember.rawValue, description: AIAssistant.description(of: .remember),
                           inputSchema: AIAssistant.schema(of: .remember), runsConcurrently: false) { call in
                await ask.runRemember(call.input)
            },
            AIFunctionTool(name: AIAssistant.Tool.forget.rawValue, description: AIAssistant.description(of: .forget),
                           inputSchema: AIAssistant.schema(of: .forget), runsConcurrently: false) { call in
                await ask.runForget(call.input)
            },
        ]
    }

    /// The tools that only read.
    static func lookups(app: AppModel, ask: AskNina) -> [any AITool] {
        [
            tool(.getProfileAndPlan) { _ in
                .json(AIAssistant.profile(profileFacts(app: app, includeHealth: ask.sharesHealth)))
            },
            tool(.getDays) { input in
                switch AIAssistant.dayRange(input, today: app.today) {
                case .failure(let problem): return .error(problem.message)
                case .success(let days):
                    return .json(AIAssistant.days(dayFacts(days, app: app, includeHealth: ask.sharesHealth),
                                                  meals: app.settings.meals, today: app.today))
                }
            },
            tool(.getHistorySummary) { input in
                .json(AIAssistant.history(historyFacts(weeks: AIAssistant.weeks(input), app: app, includeHealth: ask.sharesHealth)))
            },
            AIFunctionTool(name: AIAssistant.Tool.searchFoods.rawValue, description: AIAssistant.description(of: .searchFoods),
                           inputSchema: AIAssistant.schema(of: .searchFoods)) { call in
                await searchFoods(call.input, app: app)
            },
        ]
    }

    /// propose_changes: checks the proposal, shows it as a preview card in the chat and answers at
    /// once. Nothing is saved until the person taps Confirm (`AskNina.confirm`). In order, never
    /// at the same time as another proposal.
    static func proposeTool(app: AppModel, ask: AskNina, chatID: UUID) -> any AITool {
        AIFunctionTool(name: AIAssistant.Tool.proposeChanges.rawValue, description: AIAssistant.description(of: .proposeChanges),
                       inputSchema: AIAssistant.schema(of: .proposeChanges), runsConcurrently: false) { call in
            await propose(call, app: app, ask: ask, chatID: chatID)
        }
    }

    /// A lookup that answers on the main actor.
    private static func tool(_ tool: AIAssistant.Tool, run: @escaping @MainActor (AIJSON) -> AIToolResult) -> AIFunctionTool {
        AIFunctionTool(name: tool.rawValue, description: AIAssistant.description(of: tool), inputSchema: AIAssistant.schema(of: tool)) { call in
            await run(call.input)
        }
    }

    // MARK: The context block

    /// The facts of each question's context block: now, today's goals and what is logged – and
    /// the day Today shows when it isn't today ("On screen: …"), so "this day" means that one.
    @MainActor
    static func turnContext(app: AppModel, includeHealth: Bool) -> AIAssistant.TurnContext {
        let settings = app.settings
        let today = app.today
        let entries = app.store.entries(on: today).filter { $0.entryStatus != .skipped }
        let eaten = NutrientValues.sum(entries.filter(\.isEaten).map(\.values))
        let planned = NutrientValues.sum(entries.filter(\.isPlanned).map(\.values))
        let meals = settings.meals.map { slot in
            let inMeal = entries.filter { $0.meal == slot.id }
            return AIAssistant.TurnContext.Meal(name: slot.name, eaten: inMeal.filter(\.isEaten).reduce(0) { $0 + $1.energy },
                                                planned: inMeal.filter(\.isPlanned).reduce(0) { $0 + $1.energy })
        }
        let bonus = includeHealth && settings.activityBonusShare > 0 ? app.health.activeEnergyToday * settings.activityBonusShare : nil
        return AIAssistant.TurnContext(now: AIPromptContext.now(), today: today, dayStartHour: settings.dayStartHour,
                                       dayType: settings.dayType(for: today).map(dayTypeName), goals: settings.targets(for: today),
                                       meals: meals, eaten: eaten, planned: planned,
                                       waterMilliliters: app.store.water(on: today).reduce(0) { $0 + $1.amount },
                                       language: settings.language, activityBonus: bonus.flatMap { $0 > 0 ? $0 : nil },
                                       viewedDay: app.selectedDay != today ? app.selectedDay : nil)
    }

    static func dayTypeName(_ type: CoachPlan.DayType) -> String {
        type.emoji.isEmpty ? type.name : type.name + " " + type.emoji
    }

    // MARK: Profile and plan

    @MainActor
    static func profileFacts(app: AppModel, includeHealth: Bool) -> AIAssistant.ProfileFacts {
        let settings = app.settings
        let today = app.today
        let plan = settings.plan
        var dayTypeGoals: [String: DailyTargets] = [:]
        if let revision = plan.revision(on: today) {
            for type in plan.dayTypes {
                if let goals = revision.targets(for: type.id) { dayTypeGoals[type.id] = goals }
            }
        }
        let upcoming = (1...7).map { offset -> AIAssistant.ProfileFacts.Upcoming in
            let day = today.adding(days: offset)
            return .init(day: day, dayType: settings.dayType(for: day).map(dayTypeName), goals: settings.targets(for: day))
        }
        var weightGoal: String?
        if !plan.isSetUp, settings.hasBody {
            let goal = settings.body.goal
            weightGoal = goal == .maintain ? goal.title : goal.title + ", \(plain(settings.body.ratePerWeek)) kg per week"
            if settings.targetWeight > 0 { weightGoal = (weightGoal ?? "") + ", target \(plain(settings.targetWeight)) kg" }
        }
        var body: AIAssistant.ProfileFacts.Body?
        let signal = app.store.weightSignal(adding: includeHealth ? app.healthWeightReadings : [])
        let weight = signal.bodyWeight(on: today)
        if settings.hasBody || weight != nil {
            let basis: String
            switch weight?.basis {
            case .average?: basis = "7-day average"
            case .trend?: basis = "trend"
            case .latest?: basis = "latest weigh-in"
            case nil: basis = ""
            }
            body = .init(sex: settings.body.sex.rawValue, age: settings.hasBody ? settings.body.age : nil,
                         heightCm: settings.hasBody ? settings.body.heightCm : nil, weightKg: weight?.kilograms, weightBasis: basis)
        }
        return AIAssistant.ProfileFacts(today: today, goals: settings.targets, weightGoal: weightGoal, plan: plan,
                                        dayTypeGoals: dayTypeGoals, upcoming: upcoming, meals: settings.meals, focus: settings.focus,
                                        language: settings.language, dayStartHour: settings.dayStartHour, body: body,
                                        activityBonusShare: includeHealth && settings.activityBonusShare > 0 ? settings.activityBonusShare : nil)
    }

    /// 0.5, 72.4 – a number for the assistant (a decimal point, whatever the device's region).
    static func plain(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }

    // MARK: Days

    /// Day marks the assistant hears about (a period mark stays private).
    static let markKeys: [(key: String, text: String)] = [("ill", "ill"), ("travel", "travelling"), ("incompleteLog", "log is incomplete")]

    @MainActor
    static func dayFacts(_ days: [DayKey], app: AppModel, includeHealth: Bool) -> [AIAssistant.DayFact] {
        guard let first = days.first, let last = days.last else { return [] }
        let settings = app.settings
        let store = app.store
        let entries = Dictionary(grouping: store.entries(from: first, through: last), by: \.dayKey)
        let water = Dictionary(grouping: store.water(from: first, through: last), by: \.dayKey)
        let done = store.doneChecks(from: first, through: last)
        let events = store.dayMarksIncludingCleared(.event, from: first, through: last)
        let marks = markKeys.map { (text: $0.text, days: events.eventDays($0.key)) }
        let calendar = Calendar.current
        return days.map { day in
            let type = settings.dayType(for: day)
            let facts = (entries[day] ?? []).map { entry -> AIAssistant.EntryFact in
                let parts = calendar.dateComponents([.hour, .minute], from: entry.time)
                return AIAssistant.EntryFact(id: entry.uuid.uuidString, meal: entry.meal, food: entry.foodRef, name: entry.displayName,
                                             brand: entry.brand, amount: entry.amount.text, nutrients: entry.values,
                                             status: entry.entryStatus, minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0),
                                             note: WeighInZone.visible(entry.note))
            }
            let checks = settings.plan.checks.filter { $0.isDue(on: day, dayTypeID: type?.id) }
            let doneIDs = done[day] ?? []
            var dayMarks = marks.filter { $0.days.contains(day) }.map { $0.text }
            if let pause = settings.plan.pause(on: day) { dayMarks.append("plan paused (\(pause.reason.rawValue))") }
            let bonus = includeHealth && day == app.today && settings.activityBonusShare > 0
                ? app.health.activeEnergyToday * settings.activityBonusShare : nil
            return AIAssistant.DayFact(day: day, dayType: type.map(dayTypeName), goals: settings.targets(for: day), entries: facts,
                                       water: (water[day] ?? []).reduce(0) { $0 + $1.amount },
                                       checksDone: checks.filter { doneIDs.contains($0.id) }.map(\.name),
                                       checksOpen: day <= app.today ? checks.filter { !doneIDs.contains($0.id) && !$0.isOptional }.map(\.name) : [],
                                       marks: dayMarks, activityBonus: bonus.flatMap { $0 > 0 ? $0 : nil })
        }
    }

    // MARK: History

    @MainActor
    static func historyFacts(weeks: Int, app: AppModel, includeHealth: Bool) -> AIAssistant.HistoryFacts {
        let settings = app.settings
        let store = app.store
        let today = app.today
        let start = AIAssistant.historyStart(today: today, weeks: weeks)
        let entries = Dictionary(grouping: store.entries(from: start, through: today).filter { $0.entryStatus != .skipped }, by: \.dayKey)
        let water = Dictionary(grouping: store.water(from: start, through: today), by: \.dayKey)
        let events = store.dayMarksIncludingCleared(.event, from: start, through: today)
        let ill = events.eventDays("ill").union(events.eventDays("travel"))
        var days: [AIAssistant.HistoryDay] = []
        var day = start
        while day <= today {
            let eaten = (entries[day] ?? []).filter(\.isEaten)
            days.append(AIAssistant.HistoryDay(day: day, isLogged: !eaten.isEmpty,
                                               isPaused: settings.plan.isPaused(on: day) || ill.contains(day),
                                               eaten: NutrientValues.sum(eaten.map(\.values)), goals: settings.targets(for: day),
                                               water: (water[day] ?? []).reduce(0) { $0 + $1.amount }))
            day = day.adding(days: 1)
        }
        // One weigh-in a day: the typed one, else (when shared) the first from Apple Health.
        let readings = store.weightReadings(adding: includeHealth ? app.healthWeightReadings : [])
            .filter { $0.day >= start && $0.day <= today }
            .sorted { lhs, rhs in
                let left = lhs.source == .nina ? 0 : 1
                let right = rhs.source == .nina ? 0 : 1
                return left != right ? left < right : lhs.time < rhs.time
            }
        var seen = Set<DayKey>()
        let weighIns = readings.compactMap { reading -> AIAssistant.WeighIn? in
            guard seen.insert(reading.day).inserted else { return nil }
            return AIAssistant.WeighIn(day: reading.day, kilograms: reading.kilograms, fromHealth: reading.source == .health)
        }.sorted { $0.day < $1.day }
        let measurements = store.measurements(from: start, through: today).map { record in
            AIAssistant.Measurement(day: record.dayKey, kind: record.recordKind.rawValue, values: record.bodyValues.storage)
        }
        let checkIns = store.checkIns().filter { $0.day >= start }
        let names = Dictionary(settings.plan.phases.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let decisions = store.phaseMarks().filter { $0.dayKey >= start }.compactMap { mark -> AIAssistant.PhaseDecision? in
            guard let event = mark.phaseEvent else { return nil }
            return AIAssistant.PhaseDecision(day: mark.dayKey, phase: names[mark.key] ?? mark.key, event: event.rawValue)
        }
        return AIAssistant.HistoryFacts(today: today, weeks: weeks, days: days, weighIns: weighIns, measurements: measurements,
                                        checkIns: checkIns, decisions: decisions, includesHealth: includeHealth)
    }

    // MARK: Foods

    @MainActor
    static func searchFoods(_ input: AIJSON, app: AppModel) async -> AIToolResult {
        switch AIAssistant.search(input) {
        case .failure(let problem):
            return .error(problem.message)
        case .success(let search):
            await app.library.ready()
            let matches = app.library.search(search.query, limit: search.limit).map { record in
                AIAssistant.FoodMatch(record: record, kind: kind(of: record, app: app))
            }
            return .json(AIAssistant.foods(matches, query: search.query, language: app.settings.language))
        }
    }

    /// get_frequent_foods: the foods and saved meals logged most in the library's usage window (the
    /// last 180 days), with the tracked values each food lacks.
    @MainActor
    static func frequentFoods(_ input: AIJSON, app: AppModel) async -> AIToolResult {
        await app.library.ready()
        let request = AIAssistant.frequentRequest(input)
        let library = app.library
        let foods = library.usage.compactMap { ref, use -> AIAssistant.FrequentFood? in
            guard use.count > 0, let record = library.record(ref) else { return nil }
            return AIAssistant.FrequentFood(match: AIAssistant.FoodMatch(record: record, kind: kind(of: record, app: app)), count: use.count)
        }
        return .json(AIAssistant.frequentFoods(foods, limit: request.limit, missingOnly: request.missingOnly,
                                               language: app.settings.language))
    }

    /// Log Food's quick log (`QuickLog`, NinaCore `AIQuickLog`): for each line Nina has to find or
    /// make, the closest foods of the library – found for the whole line (5), for each word of 4
    /// letters or more (3 each) and for the end of a German compound that is a food on its own
    /// ("Kürbiskernweckerl" → "Weckerl", 3). Each food once per line, at most
    /// `AIQuickLog.candidatesPerLine` per line and `candidateTotal` in all; a line may get none.
    /// Call after `library.ready()`.
    @MainActor
    static func quickLogCandidates(for missing: [String], app: AppModel) -> [AIQuickLog.CandidateSet] {
        let language = app.settings.language
        let library = app.library
        var total = 0
        var sets: [AIQuickLog.CandidateSet] = []
        for line in missing {
            var picked: [FoodRecord] = []
            var seen = Set<FoodRef>()
            var searches: [(text: String, limit: Int)] = [(line, 5)]
            let words = line.split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 4 }
            for word in words {
                searches.append((word, 3))
                if let tail = library.compoundTail(word.lowercased()) { searches.append((tail, 3)) }
            }
            for search in searches {
                for record in library.search(search.text, limit: search.limit) {
                    guard picked.count < AIQuickLog.candidatesPerLine, total < AIQuickLog.candidateTotal else { break }
                    guard seen.insert(record.ref).inserted else { continue }
                    picked.append(record)
                    total += 1
                }
            }
            let matches = picked.map { AIAssistant.FoodMatch(record: $0, kind: kind(of: $0, app: app)) }
            var names: [String: String] = [:]
            for record in picked where names[record.ref.rawValue] == nil {
                names[record.ref.rawValue] = record.displayName(language)
            }
            sets.append(AIQuickLog.CandidateSet(line: line, json: AIAssistant.candidateJSON(matches, language: language), names: names))
        }
        return sets
    }

    @MainActor
    static func kind(of record: FoodRecord, app: AppModel) -> AIAssistant.FoodKind {
        switch record.ref.kind {
        case .recipe:
            guard let id = record.ref.uuid, let recipe = app.store.recipe(id) else { return .recipe }
            return recipe.recipeKind == .meal ? .meal : .recipe
        case .food:
            return .own
        case .catalog:
            return record.recordID == nil ? .builtIn : .own
        case .none:
            return .own
        }
    }

    // MARK: Proposals

    @MainActor
    static func propose(_ call: AIToolCall, app: AppModel, ask: AskNina, chatID: UUID) async -> AIToolResult {
        await app.library.ready()
        let input = AIAssistant.ProposalInput(call.input)
        let world = proposalWorld(input, app: app)
        let outcome = AIAssistant.preview(input, id: call.id, world: world)
        if let proposal = outcome.proposal { ask.receive(proposal, chatID: chatID) }
        return AIAssistant.proposalResult(outcome)
    }

    /// The foods and days a proposal names, as the store has them now.
    @MainActor
    static func proposalWorld(_ input: AIAssistant.ProposalInput, app: AppModel) -> AIAssistant.ProposalWorld {
        var foods: [String: FoodRecord] = [:]
        for id in input.referencedFoods {
            if let record = app.library.record(FoodRef(id)) { foods[id] = record }
        }
        var days: [DayKey: AIAssistant.ProposalWorld.Day] = [:]
        for day in input.referencedDays(today: app.today) {
            days[day] = proposalDay(day, app: app)
        }
        return AIAssistant.ProposalWorld(today: app.today, meals: app.settings.meals, language: app.settings.language,
                                         foods: foods, days: days)
    }

    @MainActor
    static func proposalDay(_ day: DayKey, app: AppModel) -> AIAssistant.ProposalWorld.Day {
        let existing = app.store.entries(on: day).map(existingEntry)
        return AIAssistant.ProposalWorld.Day(goals: app.settings.targets(for: day), dayType: app.settings.dayType(for: day).map(dayTypeName),
                                             entries: existing, water: app.store.water(on: day).reduce(0) { $0 + $1.amount })
    }

    static func existingEntry(_ entry: LogEntry) -> AIAssistant.ProposalWorld.Existing {
        AIAssistant.ProposalWorld.Existing(meal: entry.meal, food: entry.foodRef, name: entry.displayName,
                                           savedMeal: SavedMealUse.mealRef(groupID: entry.groupID)?.rawValue ?? "",
                                           amount: entry.amount.text, nutrients: entry.values, status: entry.entryStatus)
    }
}
