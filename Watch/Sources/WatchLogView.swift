import SwiftUI
import SwiftData
import NinaCore

/// Page 2, Log on the wrist (round 7): the foods come first. The meal it logs to sits in the top
/// corner (its emoji: a tap picks another); planned meals, the foods mostly logged at this meal, saved
/// meals, favorites and recent foods follow – each with ⊕ for the usual amount in one tap (a tap
/// on the name sets the amount with the Digital Crown) – then today's entries (swipe to delete).
/// Dictation, Quick Calories and a glass of water float at the bottom (the rows fade under them).
/// The ⊕ stays on Log for the next food; the Crown screens, dictation and planned meals end on
/// Today, with the new "left" number and the Undo.
struct WatchLogPage: View {
    let day: DayKey
    let entries: [LogEntry]
    let numbers: WatchDayNumbers

    @Environment(WatchModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var isDimmed
    @Query(filter: #Predicate<Recipe> { $0.deletedAt == nil && $0.kind == "meal" }, sort: \Recipe.name) private var meals: [Recipe]
    /// The meal of the hour, read when the page comes up or the app comes back – not after every
    /// log, so adding three foods to breakfast doesn't move the page on to the next meal.
    @State private var suggestedMeal = ""
    @State private var isChoosingMeal = false
    /// The Recent order on screen when the first ⊕ was tapped: kept while more foods are added,
    /// so the next tap never hits a row that just moved (`RecentFoods.keptOrder`).
    @State private var keptRecents: WatchKeptRecents?
    /// `log:ax`: the demo has scrolled to the first food row once.
    @State private var demoScrolled = false

    /// The meal it logs to: a pick of the last 45 minutes, else the meal of the hour (at the
    /// demo's fixed time in CI shots, `WatchModel.clock`).
    private var meal: String {
        let now = model.clock()
        let suggested = suggestedMeal.isEmpty ? model.store.suggestedMeal(now: now).id : suggestedMeal
        return model.currentLogMeal(suggested: suggested, now: now)
    }

    var body: some View {
        let meal = self.meal
        let lists = model.library.map { (library: FoodLibrary) -> WatchLogLists in
            WatchLogLists(library: library, meal: meal, savedMeals: Set(meals.map(\.uuid)), kept: keptRecents)
        }
        // The first food row: the `log:ax` demo scrolls to it (the Planned card fills the screen
        // at that text size).
        let firstFood = lists.flatMap { (found: WatchLogLists) -> FoodRef? in
            (found.forMeal.first ?? found.favorites.first ?? found.recent.first)?.id
        }
        // No meal row over the list: the meal button in the top corner says where foods go, and
        // a row here pushed the planned meal under the floating buttons.
        ScrollViewReader { proxy in
            List {
                plannedSection
                if let lists {
                    foodSection(lists.forMeal, meal: meal, header: RecentFoods.hint(forMeal: meal, in: model.settings.meals))
                }
                savedMealsSection(meal: meal)
                if let lists {
                    foodSection(Array(lists.favorites.prefix(15)), meal: meal, header: "Favorites")
                    foodSection(lists.recent, meal: meal, header: "Recent")
                    if lists.isEmpty, meals.isEmpty {
                        WatchLogEmptyHint()
                    }
                } else {
                    // The foods are read the first time this page opens (or a moment after launch).
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                        .accessibilityLabel("Reading your foods")
                }
                todaySection
            }
            .navigationTitle("Log")
            // The rows fade under the floating buttons, as they do under the title: drawn sharp
            // there, the row under them looked cut, its ⊕ a second circle beside the water button.
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .containerBackground(WatchStyle.page(isDimmed), for: .tabView)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !isDimmed {
                        mealButton(meal)
                    }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    if !isDimmed {
                        quickCaloriesButton(meal)
                        dictationButton(meal)
                        waterButton
                    }
                }
            }
            .sheet(isPresented: $isChoosingMeal) {
                WatchMealPicker(current: meal) { (id: String) in
                    model.pickLogMeal(id)
                }
            }
            .task {
                model.logIsVisible = true
                await model.prepareLibrary()
            }
            .onDisappear { model.logIsVisible = false }
            .onChange(of: model.page, initial: true) { _, page in
                if page == .log {
                    readSuggestedMeal()
                } else {
                    keptRecents = nil
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    readSuggestedMeal()
                } else {
                    keptRecents = nil
                }
            }
            .task(id: firstFood) {
                // Only the demo store's `log:ax` screenshot, once the foods are in the list.
                guard model.demoScrollsLogToFoods, !demoScrolled, let firstFood else { return }
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                demoScrolled = true
                proxy.scrollTo(firstFood, anchor: .top)
            }
        }
    }

    private func readSuggestedMeal() {
        let suggested = model.store.suggestedMeal(now: model.clock()).id
        if suggested != suggestedMeal { suggestedMeal = suggested }
    }

    /// Before the first ⊕ on this meal: the Recent order on screen now stays while adding more.
    private func keepRecentOrder(meal: String) {
        guard keptRecents?.meal != meal, let library = model.library else { return }
        let recents = library.recents(for: meal, limit: WatchLogLists.recentsRead)
        keptRecents = WatchKeptRecents(meal: meal, refs: recents.all.map(\.ref), lead: recents.forMeal.count)
    }

    // MARK: Toolbar

    /// The meal's emoji in the top corner; a tap picks another meal.
    private func mealButton(_ meal: String) -> some View {
        let slot = model.settings.meal(meal)
        return Button {
            isChoosingMeal = true
        } label: {
            if slot.emoji.isEmpty {
                Image(systemName: "fork.knife")
                    .foregroundStyle(ForestStyle.brand)
            } else {
                Text(slot.emoji)
            }
        }
        .accessibilityLabel("Meal: \(slot.name)")
        .accessibilityHint("Double tap to change")
    }

    private func quickCaloriesButton(_ meal: String) -> some View {
        Button {
            model.route = .quickCalories(meal: meal)
        } label: {
            Image(systemName: "bolt.fill")
                .foregroundStyle(NinaColor.outside)
        }
        .accessibilityLabel("Quick calories")
    }

    /// Say or scribble a whole meal ("2 eggs and a toast"); what was understood opens next.
    private func dictationButton(_ meal: String) -> some View {
        TextFieldLink(prompt: Text("\u{201C}2 eggs and a toast\u{201D}")) {
            Image(systemName: "mic.fill")
                .foregroundStyle(ForestStyle.brand)
        } onSubmit: { (text: String) in
            let spoken = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !spoken.isEmpty else { return }
            model.route = .confirm(spoken, meal: meal)
        }
        .accessibilityLabel("Say or write what you ate")
    }

    private var waterButton: some View {
        let glass = model.settings.waterGlass
        return Button {
            model.addWater(glass)
        } label: {
            Image(systemName: "drop.fill")
                .foregroundStyle(NinaColor.water)
        }
        .accessibilityLabel("Add \(Fmt.milliliters(glass)) of water")
        .accessibilityValue("\(Fmt.volume(numbers.water)) today")
    }

    // MARK: Sections

    /// Planned meals still to eat: one tap marks them eaten (Undo on Today).
    @ViewBuilder
    private var plannedSection: some View {
        let planned = WatchPlannedMeal.meals(entries.filter(\.isPlanned), settings: model.settings)
        if !planned.isEmpty {
            Section("Planned") {
                ForEach(planned) { (plannedMeal: WatchPlannedMeal) in
                    WatchPlannedRow(meal: plannedMeal) {
                        model.confirm(plannedMeal.entries)
                        model.showToday()
                    }
                }
            }
        }
    }

    /// Foods with ⊕ under a header; nothing when there are none.
    @ViewBuilder
    private func foodSection(_ records: [FoodRecord], meal: String, header: String) -> some View {
        if !records.isEmpty {
            Section {
                ForEach(records) { (record: FoodRecord) in
                    WatchFoodRow(record: record, meal: meal) {
                        keepRecentOrder(meal: meal)
                    }
                }
            } header: {
                Text(header)
            }
        }
    }

    /// The saved meals ("Your meals"): ⊕ logs the whole meal and stays here.
    @ViewBuilder
    private func savedMealsSection(meal: String) -> some View {
        if !meals.isEmpty {
            Section("Your meals") {
                ForEach(meals) { (recipe: Recipe) in
                    WatchSavedMealRow(recipe: recipe, meal: meal)
                }
            }
        }
    }

    /// What's eaten today (swipe to delete, with Undo).
    @ViewBuilder
    private var todaySection: some View {
        let eatenEntries = entries.filter(\.isEaten)
        if !eatenEntries.isEmpty {
            Section {
                ForEach(eatenEntries.reversed()) { (entry: LogEntry) in
                    WatchEntryRow(entry: entry, emoji: model.settings.meal(entry.meal).emoji)
                        .swipeActions {
                            Button(role: .destructive) {
                                model.delete(entry)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            } header: {
                Text("Today · \(Fmt.energy(numbers.eaten.energy))")
            }
        }
    }
}

/// The Recent order kept while adding foods from the Log page.
struct WatchKeptRecents: Equatable {
    let meal: String
    let refs: [FoodRef]
    /// How many of `refs` lead as "Mostly at …".
    let lead: Int
}

/// The Log page's food lists for a meal: the foods mostly logged at it, favorites and the rest of
/// the recent foods, the most recent first. Recipes are foods here; saved meals have their own
/// list ("Your meals"), and a favorite shows once, under Favorites.
struct WatchLogLists {
    /// How many recent foods are read.
    static let recentsRead = 30
    /// At most this many recent foods, both parts together.
    static let recentLimit = 20

    let forMeal: [FoodRecord]
    let favorites: [FoodRecord]
    let recent: [FoodRecord]

    var isEmpty: Bool { forMeal.isEmpty && favorites.isEmpty && recent.isEmpty }

    @MainActor
    init(library: FoodLibrary, meal: String, savedMeals: Set<UUID>, kept: WatchKeptRecents?) {
        func isSavedMeal(_ record: FoodRecord) -> Bool {
            guard record.ref.kind == .recipe, let id = record.ref.uuid ?? record.recordID else { return false }
            return savedMeals.contains(id)
        }
        let fresh = library.recents(for: meal, limit: Self.recentsRead)
        var leading = fresh.forMeal
        var rest = fresh.others
        if let kept, kept.meal == meal, !kept.refs.isEmpty {
            // The order on screen when the first food was added; new foods join at the end.
            let all = fresh.all
            let byRef = Dictionary(all.map { ($0.ref, $0) }, uniquingKeysWith: { first, _ in first })
            let order = RecentFoods.keptOrder(shown: kept.refs, lead: kept.lead, current: all.map(\.ref))
            let records = order.refs.compactMap { byRef[$0] }
            leading = Array(records.prefix(order.lead))
            rest = Array(records.dropFirst(order.lead))
        }
        let listed = { (record: FoodRecord) -> Bool in !record.isFavorite && !isSavedMeal(record) }
        let forMeal = Array(leading.filter(listed).prefix(Self.recentLimit))
        self.forMeal = forMeal
        recent = Array(rest.filter(listed).prefix(max(0, Self.recentLimit - forMeal.count)))
        favorites = library.favorites.filter { !isSavedMeal($0) }
    }
}

/// A new watch with nothing logged yet: how to start.
private struct WatchLogEmptyHint: View {
    var body: some View {
        Text("Tap the microphone below and say what you ate \u{2013} or log on your iPhone, and your foods show up here.")
            .font(.footnote)
            .foregroundStyle(ForestStyle.secondary)
            .listRowBackground(Color.clear)
    }
}

/// The meals to log to, the current one ticked.
struct WatchMealPicker: View {
    let current: String
    let pick: (String) -> Void

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.settings.meals) { (slot: MealSlot) in
                    Button {
                        pick(slot.id)
                        dismiss()
                    } label: {
                        HStack(spacing: NinaSpace.s) {
                            Text(slot.emoji)
                            Text(slot.name)
                                .lineLimit(2)
                            Spacer(minLength: NinaSpace.xs)
                            if slot.id == current {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(ForestStyle.brand)
                            }
                        }
                    }
                    .accessibilityAddTraits(slot.id == current ? .isSelected : [])
                }
            }
            .navigationTitle("Meal")
            .containerBackground(WatchStyle.background, for: .navigation)
        }
    }
}
