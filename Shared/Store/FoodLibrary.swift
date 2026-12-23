import Foundation
import SwiftData
import Observation
import BinisoftKit
import NinaCore

/// One line of a quick-add preview: what was typed, the food it matched and how much.
struct QuickMatch: Identifiable {
    let id = UUID()
    var item: QuickItem
    var food: FoodRecord?
    var alternatives: [FoodRecord]
    var amount: QuickAmount?
    /// The food language when the line was matched: the portion word follows it, like the
    /// portion picker ("2 × Scheibe" next to "Vollkornbrot").
    var language: FoodLanguage = .english

    /// Totals for the line (a calorie-only item has just energy).
    var nutrients: NutrientValues {
        if item.isEnergyOnly, let kcal = item.kilocalories {
            return NutrientValues([.energy: kcal, .protein: 0, .carbs: 0, .fat: 0])
        }
        guard let food, let amount else { return NutrientValues() }
        return food.nutrients(forAmount: amount.amount)
    }

    var amountText: AmountText? {
        guard let food, let amount else { return nil }
        if let serving = amount.serving {
            return AmountText(quantity: amount.count, unitLabel: serving.label(language), unitAmount: serving.amount, baseUnit: food.unit)
        }
        return AmountText(quantity: amount.amount, unitLabel: food.unit.symbol, unitAmount: 1, baseUnit: food.unit)
    }

    var isResolved: Bool { item.isEnergyOnly || food != nil }

    /// The amount is Nina's guess, not what was typed ("300 g" of a recipe counted in servings, or
    /// a reading that would have logged more than `QuickParser.guessLimit`): the line logs one
    /// portion, and should say so and ask for the amount.
    var amountIsGuess: Bool { amount?.isGuess ?? false }
}

/// Every food Nina can log, in one place: the bundled catalog, the person's own foods (and
/// personal versions of catalog foods), their recipes and saved meals – with search and the
/// usage that ranks it. Searching is in memory and takes about a millisecond.
///
/// A rebuild runs after every save and sync, but most saves (water, weigh-ins, ticks, check-ins)
/// can't change the library: a cheap change token (counts and the latest change of foods,
/// recipes and diary entries) skips those, and an unchanged food keeps its prepared search entry,
/// so only what changed is read again.
///
/// A few counts are read on the main actor; the rest – reading what changed in a context of its
/// own, decoding the bundled catalog the first time, merging, sorting and the search index
/// (`LibraryBuild`) – runs off the main thread with `rebuildInBackground` (the app and the
/// watch). The library keeps showing what it has until the new build lands, then publishes it all
/// at once (`version` grows). `rebuild` does everything right away (Siri, the demo, the tour's
/// practice page).
@MainActor
@Observable
final class FoodLibrary {
    /// The catalog given at init, else the bundled one (decoded on first use, off the main thread
    /// by the first background build).
    var catalog: FoodCatalog { givenCatalog ?? .bundled }
    private(set) var language: FoodLanguage = .english
    private(set) var records: [FoodRecord] = []
    private(set) var byRef: [FoodRef: FoodRecord] = [:]
    private(set) var usage: [FoodRef: FoodUsage] = [:]
    /// Each food's highlights ("High protein", "Low sugar"), worked out with the build – not from
    /// the nutrients on every render (`FoodListModel` filters with them).
    private(set) var highlights: [FoodRef: Set<FoodHighlight>] = [:]
    /// Grows with every rebuild that changed something, so views can refresh.
    private(set) var version = 0
    /// True once the first build is in (round 9): until then search finds nothing, so the log
    /// sheet waits a moment before it decides what Return does (`OmniRoute.wait`).
    private(set) var isReady = false
    private let givenCatalog: FoodCatalog?
    @ObservationIgnored private var index = FoodSearchIndex([], language: .english)
    /// What the last rebuild read (nil before the first one).
    @ObservationIgnored private var token: LibraryToken?
    /// The own foods and recipes the last rebuild read (reused when only usage changed).
    @ObservationIgnored private var own = LibraryBuild.Own()
    /// The usage and language the last rebuild read (they may still be on their way in).
    @ObservationIgnored private var latestUsage: [FoodRef: FoodUsage] = [:]
    @ObservationIgnored private var latestLanguage: FoodLanguage = .english
    /// The last time everything was read, whatever the token said: a safety net for changes that
    /// don't move a count or a change date (an Undo that puts a value back without a new date).
    @ObservationIgnored private var lastFullRead = Date.distantPast
    @ObservationIgnored private var nameOrderCache: (version: Int, order: [FoodRef: Int])?
    /// The background build on its way (nil when none is running) and its number: a build that
    /// was overtaken by a newer one is dropped when it lands.
    @ObservationIgnored private var buildTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    /// Reads the change token asked for and no build has done yet: kept until a build lands, so a
    /// build overtaken by a newer one hands its reads on.
    @ObservationIgnored private var owesFoods = false
    @ObservationIgnored private var owesUsage = false

    /// The last index built per language, shared by every library in the process (the app, the
    /// Siri intent, the watch): its catalog entries are reused instead of being prepared again.
    private static var sharedIndexes: [FoodLanguage: FoodSearchIndex] = [:]

    init(catalog: FoodCatalog? = nil) {
        givenCatalog = catalog
    }

    /// Reads what changed and builds the library now, on the main actor: everything is current
    /// when it returns (also over a background build still on its way, which is then dropped).
    func rebuild(context: ModelContext, language: FoodLanguage, usageDays: Int = 180) {
        let started = Date()
        let since = Self.usageStart(days: usageDays)
        let changed = noteChanges(context: context, language: language, since: since, started: started)
        guard changed || buildTask != nil else { return }
        generation += 1
        buildTask = nil
        readOwed(context: context, since: since)
        publish(PerfTrace.measure("libraryBuild") { LibraryBuild.run(nextInput()) }, started: started)
    }

    /// Reads the change token on the main actor (a few counts); what changed – the own foods and
    /// recipes, the diary's usage – is read off the main thread in a context of its own, and the
    /// library is built there too. The library keeps what it has until then. `ready()` waits for it.
    /// The demo's and the tour's in-memory stores, and a context with unsaved changes, are read
    /// here: a context of its own sees only what is saved.
    func rebuildInBackground(context: ModelContext, language: FoodLanguage, usageDays: Int = 180) {
        let started = Date()
        let since = Self.usageStart(days: usageDays)
        guard noteChanges(context: context, language: language, since: since, started: started) else { return }
        generation += 1
        let build = generation
        guard Self.readsOffMain(context) else {
            readOwed(context: context, since: since)
            let input = nextInput()
            buildTask = Task { @MainActor [weak self] in
                let result = await Task.detached(priority: .userInitiated) { () -> LibraryBuild.Result in
                    PerfTrace.measure("libraryBuild") { LibraryBuild.run(input) }
                }.value
                self?.finish(result, read: nil, build: build, started: started)
            }
            return
        }
        let container = context.container
        let readsFoods = owesFoods, readsUsage = owesUsage
        let known = LibraryBuild.Input(catalog: givenCatalog, own: own, usage: latestUsage, language: latestLanguage,
                                       previousRecords: records, previousIndex: index, sharedIndex: Self.sharedIndexes[latestLanguage])
        buildTask = Task { @MainActor [weak self] in
            let done = await Task.detached(priority: .userInitiated) { () -> LibraryBackgroundBuild in
                let background = ModelContext(container)
                var input = known
                if readsFoods { input.own = FoodLibrary.readOwn(context: background) }
                if readsUsage { input.usage = FoodLibrary.readUsage(context: background, since: since, countedOnly: true) }
                let read = LibraryOwnRead(own: input.own, usage: input.usage)
                return LibraryBackgroundBuild(result: PerfTrace.measure("libraryBuild") { LibraryBuild.run(input) }, read: read)
            }.value
            self?.finish(done.result, read: done.read, build: build, started: started)
        }
    }

    /// Waits until the latest background build is in (right away when none is running).
    func ready() async {
        while let task = buildTask {
            await task.value
        }
    }

    private func finish(_ result: LibraryBuild.Result, read: LibraryOwnRead?, build: Int, started: Date) {
        // A newer build (background or right away) is on its way or already in: it reads again
        // what this one owed (`owesFoods`, `owesUsage` stay set until a build lands).
        guard build == generation else { return }
        buildTask = nil
        if let read {
            own = read.own
            latestUsage = read.usage
        }
        owesFoods = false
        owesUsage = false
        publish(result, started: started)
    }

    /// The first diary day counted for usage.
    private static func usageStart(days: Int) -> String {
        DayKey.today().adding(days: -days).rawValue
    }

    /// Whether a context of its own sees what `context` sees: not for an in-memory store (the
    /// demo, the tour's practice page) or while `context` has unsaved changes.
    private static func readsOffMain(_ context: ModelContext) -> Bool {
        guard !context.hasChanges else { return false }
        return !context.container.configurations.contains { $0.isStoredInMemoryOnly }
    }

    /// Reads the change token and notes what must be read again (`owesFoods`, `owesUsage`). False
    /// when nothing the library shows changed. A new diary entry reads only the usage again: a
    /// usual amount it remembers stamps the food's change date (`NinaStore.rememberAmount`), so the
    /// foods' token catches it.
    private func noteChanges(context: ModelContext, language: FoodLanguage, since: String, started: Date) -> Bool {
        let next = LibraryToken.read(context: context, language: language, since: since)
        let previous = token
        let isStale = started.timeIntervalSince(lastFullRead) > 300
        if let previous, previous == next, !isStale { return false }
        if isStale || previous?.usage != next.usage { owesUsage = true }
        if isStale || previous?.foods != next.foods || previous?.language != language { owesFoods = true }
        latestLanguage = language
        token = next
        if owesFoods, owesUsage { lastFullRead = started }
        return true
    }

    /// Reads what is owed in `context`, on the main actor.
    private func readOwed(context: ModelContext, since: String) {
        if owesFoods { own = Self.readOwn(context: context) }
        if owesUsage { latestUsage = Self.readUsage(context: context, since: since) }
        owesFoods = false
        owesUsage = false
    }

    /// The next build from what was read last, against what the library shows now.
    private func nextInput() -> LibraryBuild.Input {
        LibraryBuild.Input(catalog: givenCatalog, own: own, usage: latestUsage, language: latestLanguage,
                           previousRecords: records, previousIndex: index, sharedIndex: Self.sharedIndexes[latestLanguage])
    }

    /// Assigns only what changed: every assignment re-renders the views that read the library.
    private func publish(_ result: LibraryBuild.Result, started: Date) {
        if !isReady { isReady = true }
        let changed = result.index != nil || result.usage != usage || result.language != language
        guard changed else { return }
        if result.language != language { language = result.language }
        if let built = result.index {
            index = built
            Self.sharedIndexes[built.language] = built
            records = result.records
            byRef = result.byRef
            if let found = result.highlights { highlights = found }
        }
        if result.usage != usage { usage = result.usage }
        version += 1
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        AppLog.debug("Food library: \(records.count) foods, \(usage.count) used, \(elapsed) ms", category: "foods")
    }

    /// The person's foods (visible ones, and the refs of hidden ones) and recipes, in fetch order.
    /// Plain values only: called on the main actor or in a context of its own off it.
    nonisolated private static func readOwn(context: ModelContext) -> LibraryBuild.Own {
        var own = LibraryBuild.Own()
        let foods = (try? context.fetch(FetchDescriptor<Food>(predicate: #Predicate<Food> { $0.deletedAt == nil }))) ?? []
        for food in foods {
            let record = food.record
            if food.isHidden {
                own.hidden.append(record.ref)
            } else {
                own.foods.append(record)
            }
        }
        let recipes = (try? context.fetch(FetchDescriptor<Recipe>(predicate: #Predicate<Recipe> { $0.deletedAt == nil }))) ?? []
        own.recipes = recipes.map(\.record)
        return own
    }

    /// Usage from the diary: how often, how recently and how much – overall and per meal (the
    /// log sheet's Recent list leads with the foods mostly logged at the meal being logged).
    /// `countedOnly`: reads only the fields it counts (not the nutrients, names or notes of months
    /// of entries) – only in a context of its own, whose entries go with it; the app's own context
    /// keeps whole entries, since its views show them.
    nonisolated private static func readUsage(context: ModelContext, since: String, countedOnly: Bool = false) -> [FoodRef: FoodUsage] {
        var descriptor = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { $0.day >= since && $0.deletedAt == nil && $0.foodRef != "" },
            sortBy: [SortDescriptor(\.time)]
        )
        if countedOnly {
            descriptor.propertiesToFetch = [\.foodRef, \.status, \.meal, \.time, \.quantity, \.unitAmount, \.groupID]
        }
        var counts: [FoodRef: FoodUsage] = [:]
        var meals: [SavedMealUse.Logged] = []
        for entry in (try? context.fetch(descriptor)) ?? [] where entry.isEaten {
            var use = counts[entry.ref] ?? FoodUsage()
            use.record(meal: entry.meal, at: entry.time, amount: entry.totalAmount)
            counts[entry.ref] = use
            // A saved meal's own use (`SavedMealUse`): once per eaten meal, from the group id its
            // foods share. Planned meals (a routine's) don't count until they are eaten.
            if entry.groupID.hasPrefix("recipe:") {
                meals.append(SavedMealUse.Logged(groupID: entry.groupID, meal: entry.meal, time: entry.time))
            }
        }
        return SavedMealUse.adding(meals, to: counts)
    }

    func record(_ ref: FoodRef) -> FoodRecord? { byRef[ref] }

    func search(_ text: String, limit: Int = 60) -> [FoodRecord] {
        index.search(text, usage: usage, limit: limit)
    }

    /// Round 9: `search`'s hits in `search`'s order (the same usage ranks them), each with how
    /// well it matches the words alone – never by usage, favourites or own foods
    /// (`MatchStrength`): the log sheet's strong suggestions and what Return logs.
    func ranked(_ text: String, limit: Int = 60) -> [FoodSearchIndex.Ranked] {
        index.ranked(text, usage: usage, limit: limit)
    }

    /// How well one food matches a query (a quick-add line and the food it found); nil when it
    /// doesn't match at all.
    func strength(of ref: FoodRef, for query: String) -> MatchStrength? {
        index.strength(of: ref, for: query)
    }

    /// The last part of a German compound that is a food on its own ("kürbiskernweckerl" →
    /// "weckerl"), nil if none.
    func compoundTail(_ word: String) -> String? {
        index.compoundTail(word)
    }

    /// The food a name means (import rows, recipe ingredients): never a meal that only contains it.
    func bestMatch(_ text: String) -> FoodRecord? {
        index.search(text, usage: usage, limit: 1, matchingParts: false).first
    }

    var favorites: [FoodRecord] {
        records.filter(\.isFavorite)
    }

    /// Logged most recently first.
    func recents(limit: Int = 25) -> [FoodRecord] {
        usage.sorted { ($0.value.lastUsed ?? .distantPast) > ($1.value.lastUsed ?? .distantPast) }
            .prefix(limit)
            .compactMap { byRef[$0.key] }
    }

    /// The log sheet's Recent list for `meal`: the foods mostly logged at that meal first (the
    /// most often logged there first, at most 12), then the rest, the most recent first
    /// (`RecentFoods`). An empty meal id gives just the most recent first.
    func recents(for meal: String, limit: Int = 40, now: Date = Date()) -> MealRecents {
        let known: [FoodRef: FoodRecord] = byRef
        let split = RecentFoods.split(usage, meal: meal, now: now, limit: limit) { (ref: FoodRef) -> Bool in
            known[ref] != nil
        }
        return MealRecents(forMeal: split.forMeal.compactMap { known[$0] }, others: split.others.compactMap { known[$0] })
    }

    /// The Recent list for a meal in two parts (`recents(for:limit:now:)`).
    struct MealRecents: Equatable {
        /// Mostly logged at the meal ("Mostly at breakfast").
        var forMeal: [FoodRecord] = []
        /// Everything else logged lately, the most recent first.
        var others: [FoodRecord] = []

        var all: [FoodRecord] { forMeal + others }
    }

    /// Logged most often first.
    func frequent(limit: Int = 25) -> [FoodRecord] {
        usage.sorted { $0.value.count > $1.value.count }
            .prefix(limit)
            .compactMap { byRef[$0.key] }
    }

    func usage(of ref: FoodRef) -> FoodUsage? { usage[ref] }

    /// Each food's place in an A–Z list the way people read it (accents and numbers sorted
    /// naturally), worked out once per rebuild – lists sort by this number instead of comparing
    /// names on every render.
    func nameOrder() -> [FoodRef: Int] {
        if let cache = nameOrderCache, cache.version == version { return cache.order }
        let language = self.language
        let names = records.map { ($0.ref, $0.displayName(language)) }
        let sorted = names.sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
        var order: [FoodRef: Int] = [:]
        order.reserveCapacity(sorted.count)
        for (position, item) in sorted.enumerated() { order[item.0] = position }
        nameOrderCache = (version, order)
        return order
    }

    /// "200 g chicken, 2 eggs" → matches with amounts (the preview before logging, Siri, the
    /// watch). The words pick the food, the unit settles close calls ("a glass of milk" is milk,
    /// not milk chocolate), a meal is never taken for one of its foods, and a line with a joiner
    /// that finds nothing is tried again split on it (`FoodSearchIndex.quickChoices`).
    func quickMatches(_ text: String) -> [QuickMatch] {
        let language = self.language
        let lines: [(item: QuickItem, choice: QuickChoice)] = index.quickChoices(for: text, usage: usage)
        return lines.map { (line: (item: QuickItem, choice: QuickChoice)) -> QuickMatch in
            QuickMatch(item: line.item, food: line.choice.food, alternatives: line.choice.alternatives,
                       amount: line.choice.amount, language: language)
        }
    }

    /// True when the text reads like an amount + food list rather than a plain search ("2 eggs, toast").
    static func looksLikeQuickAdd(_ text: String) -> Bool {
        let items = QuickParser.parse(text)
        if items.count > 1 { return true }
        guard let item = items.first else { return false }
        return item.quantity != nil || item.unit != nil
    }
}

/// What a background build read in a context of its own (plain values; outside the main-actor
/// library, so the detached task makes it freely).
private struct LibraryOwnRead: Sendable {
    var own: LibraryBuild.Own
    var usage: [FoodRef: FoodUsage]
}

/// A background build with what it read.
private struct LibraryBackgroundBuild: Sendable {
    var result: LibraryBuild.Result
    var read: LibraryOwnRead
}

/// What the library was built from, read with a few counting queries: when it matches the last
/// rebuild's, nothing the library shows has changed.
private struct LibraryToken: Equatable {
    struct Foods: Equatable {
        var count: Int
        var latest: Date?
        var recipes: Int
        var latestRecipe: Date?
    }

    struct Usage: Equatable {
        var since: String
        var count: Int
        var eaten: Int
        var latest: Date?
    }

    var language: FoodLanguage
    var foods: Foods
    var usage: Usage

    @MainActor
    static func read(context: ModelContext, language: FoodLanguage, since: String) -> LibraryToken {
        let liveFoods = #Predicate<Food> { $0.deletedAt == nil }
        var latestFood = FetchDescriptor<Food>(predicate: liveFoods, sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)])
        latestFood.fetchLimit = 1
        let liveRecipes = #Predicate<Recipe> { $0.deletedAt == nil }
        var latestRecipe = FetchDescriptor<Recipe>(predicate: liveRecipes, sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)])
        latestRecipe.fetchLimit = 1
        let foods = Foods(
            count: (try? context.fetchCount(FetchDescriptor<Food>(predicate: liveFoods))) ?? -1,
            latest: (try? context.fetch(latestFood))?.first?.modifiedAt,
            recipes: (try? context.fetchCount(FetchDescriptor<Recipe>(predicate: liveRecipes))) ?? -1,
            latestRecipe: (try? context.fetch(latestRecipe))?.first?.modifiedAt
        )

        let eatenStatus = EntryStatus.eaten.rawValue
        let window = #Predicate<LogEntry> { $0.day >= since && $0.deletedAt == nil && $0.foodRef != "" }
        let eatenWindow = #Predicate<LogEntry> { $0.day >= since && $0.deletedAt == nil && $0.foodRef != "" && $0.status == eatenStatus }
        var latestEntry = FetchDescriptor<LogEntry>(predicate: window, sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)])
        latestEntry.fetchLimit = 1
        let usage = Usage(
            since: since,
            count: (try? context.fetchCount(FetchDescriptor<LogEntry>(predicate: window))) ?? -1,
            eaten: (try? context.fetchCount(FetchDescriptor<LogEntry>(predicate: eatenWindow))) ?? -1,
            latest: (try? context.fetch(latestEntry))?.first?.modifiedAt
        )
        return LibraryToken(language: language, foods: foods, usage: usage)
    }
}
