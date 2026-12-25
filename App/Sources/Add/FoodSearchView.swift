import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// Logging: search ~1,000 foods plus your own, or type a whole meal ("2 eggs, 1 toast and 200 ml
/// milk") and log it in one go. Also used to pick ingredients for meals and recipes. A food that
/// isn't there is created and logged without leaving the sheet.
///
/// Round 6: a context bar under the search field always says where it goes ("To 🍝 Dinner ⌄ ·
/// Yesterday", the protein hint) – also while typing – with the scopes as chips under it; your
/// saved meals as cards; rows that never cut the portion; quick add as a card whose "Add All"
/// sits in the action bar above the keyboard; "Can't find it?" as three tiles. The Mac's search
/// field is a large Spotlight-style field at the top (↑/↓, Return opens, ⌘Return adds).
///
/// Round 7: Scan and Quick Calories as icons next to "To 🍝 Dinner · Today ⌄", whose menu also
/// picks the day (Yesterday, Today, Tomorrow, Other Day…) and whether the sheet closes after
/// adding (device-only); "No food called …" offers Create, Scan and Quick Calories right there;
/// an iPad keyboard moves through the results like the Mac's (↑/↓, ⌘Return).
///
/// Round 9: on iPhone and iPad, logging has its field at the bottom (`LogComposer`): the
/// suggestions, where the food goes ("To 🥐 Breakfast · Yesterday ⌄", from how the sheet was
/// opened and the day and meal words in the text – `LogTarget`, `OmniText`) and the field in one
/// panel above the keyboard. Return does what `OmniRoute` says: log the food Nina is sure of, log
/// a quick add, hand what isn't found to Nina (`QuickLog`), ask Nina, or create the food. Only
/// exact and close matches count as found (`MatchStrength`); the rest is listed under "Other
/// foods". Picking an ingredient and the Mac keep their field at the top (`LogFieldPlacement`).
struct FoodSearchView: View {
    let mode: FoodPickMode

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var text = ""
    @State private var scope: Scope = .all
    @State private var meal: String
    @State private var day: DayKey
    @State private var path: [FoodSearchRoute] = []
    @State private var matches: [QuickMatch] = []
    /// The text `matches` were made from: a picked alternative survives library updates.
    @State private var matchedText = ""
    /// The list below the search field, worked out once per search (not on every redraw).
    @State private var results: [FoodRecord] = []
    /// How many of `results` lead as "Mostly at breakfast" (the Recent list for the meal being
    /// logged); 0 = one plain list.
    @State private var mealFirst = 0
    @State private var isQuick = false
    /// The search the shown results belong to (`searchKey`).
    @State private var shownKey = ""
    /// Mac: the result Return opens and ⌘Return adds; ↑ and ↓ move it.
    @State private var highlighted: FoodRef?
    /// Mac: bumped by ↑/↓ only, so the list follows the keys but not a new search (which would
    /// scroll "Understood" out of sight).
    @State private var highlightMoves = 0
    /// The search (`shownKey`) ↑/↓ last moved the highlight in: only there does a pick count for
    /// Return – a new text forgets an earlier arrow press.
    @State private var movedKey: String?
    /// The search text the shown results belong to: a new one highlights the first result.
    @State private var shownText = ""
    /// The Recent list as last shown (its order and how many lead) and the scope, meal and language
    /// it is for. Once something was added from this sheet it keeps that order
    /// (`RecentFoods.keptOrder`), so the next tap never hits a row that just moved.
    @State private var recentShown: [FoodRef] = []
    @State private var recentLead = 0
    @State private var recentKey = ""
    @State private var added = 0
    /// "+18 g protein to reach 35" for the meal being logged to (with a protein minimum).
    @State private var proteinHint: String? = nil
    /// The saved meals' own emoji (`Recipe.symbol`) for their cards, read once per library build.
    @State private var mealSymbols: [UUID: String] = [:]
    /// "Other Day…" in the meal menu: the calendar.
    @State private var showDayPicker = false
    /// The meal menu's "Close After Adding" (this device only): the sheet closes once something
    /// was added, for logging one thing at a time.
    @AppStorage(LogSheetStorage.closesAfterAdd) private var closesAfterAdd = false
    /// An add with "Close After Adding" closes the sheet a moment later: a second tap in that
    /// moment adds nothing more.
    @State private var isClosing = false
    @FocusState private var searchFocused: Bool
    /// The meal cards grow with the text size (at most 260 pt wide); their height follows their
    /// content, at least this.
    @ScaledMetric(relativeTo: .subheadline) private var mealCardWidth: CGFloat = 164
    @ScaledMetric(relativeTo: .subheadline) private var mealCardMinHeight: CGFloat = 112
    /// The foods' badges of the saved meals without an emoji of their own, by id.
    @State private var mealBadges: [UUID: [SavedMealBadges.Badge]] = [:]

    // Round 9 – logging: where the food goes, what was found and what Return does.
    /// How the sheet was opened (`AppModel.takePendingLogEntry`).
    @State private var entry: LogEntryPoint = .elsewhere
    /// Where it goes before the words in the text: the way in, then what the menus picked.
    @State private var base: LogTarget?
    /// Where it goes with the words in the text (`LogTarget.applying`); nil when picking an ingredient.
    @State private var target: LogTarget?
    /// The day, meal and time words in the text, and the food words left (`OmniText`).
    @State private var reading: OmniText.Reading?
    /// The day or the meal was picked in the menu (or on the Portion page): words no longer move it.
    @State private var pickedDay = false
    @State private var pickedMeal = false
    /// The text's hits cut into strong ones (exact or close) and the other foods (`SuggestionCut`).
    @State private var cut: SuggestionCut.Cut = SuggestionCut.cut([])
    /// The library build `matches` were made with, and whether it was the first one yet.
    @State private var matchedVersion = -1
    @State private var matchedReady = false
    /// How well each quick-add line's food matches its words (`MatchStrength`), by line id.
    @State private var lineStrengths: [UUID: MatchStrength] = [:]
    /// Quick-add lines whose food was picked by hand ("Use instead"): found, whatever their strength.
    @State private var pickedLines: Set<UUID> = []
    @State private var started = false
    /// Grows when the words moved the day or meal: the destination line flashes once.
    @State private var flash = 0
    /// Waiting for the food library's first build after Return (`OmniRoute.wait`).
    @State private var isSending = false
    /// The sheet's height without the keyboard: below 560 pt the strip gives way to the list.
    @State private var sheetHeight: CGFloat = 0
    /// "Up next": the food planned for the meal, and its usual food.
    @State private var upNext: [LogEntry] = []
    @State private var upNextSuggestions: [TodayMealSuggestion] = []
    /// × on "Set up Ask Nina in Settings → AI, …" (this device only).
    @AppStorage(LogSheetStorage.aiSetupHidden) private var aiSetupHidden = false
    @FocusState private var composerFocused: Bool
    /// The sheet's toast host: the toasts sit above the composer.
    @Environment(SheetBottomBar.self) private var sheetBar: SheetBottomBar?
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif

    enum Scope: String, CaseIterable, Identifiable {
        case all, favorites, recent, mine, meals
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: "All"
            case .favorites: "Favorites"
            case .recent: "Recent"
            case .mine: "Mine"
            case .meals: "Meals"
            }
        }
    }

    init(mode: FoodPickMode) {
        self.mode = mode
        switch mode {
        case .log(let day, let meal):
            _day = State(initialValue: day)
            _meal = State(initialValue: meal ?? "")
        case .pick:
            _day = State(initialValue: DayKey.today())
            _meal = State(initialValue: "")
        }
    }

    private var library: FoodLibrary { app.library }

    /// Everything the results depend on (the meal only while the Recent list shows: it sorts it).
    private var searchKey: String {
        let food = foodText
        let recentsMeal = food.trimmingCharacters(in: .whitespaces).isEmpty ? meal : ""
        return "\(food)\u{1}\(scope.rawValue)\u{1}\(library.version)\u{1}\(app.language.rawValue)\u{1}\(recentsMeal)"
    }

    /// What search and quick add get: while logging, the text without its day, meal and time words
    /// ("gestern abend 2 eier" → "2 eier"); picking an ingredient, the text as typed.
    private var foodText: String {
        guard mode.isLogging, let reading else { return text }
        return reading.food
    }

    /// The food words, trimmed: empty shows Up next, Your meals and Recent.
    private var query: String { foodText.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// iPhone and iPad logging: the field at the bottom (`LogComposer`). Fixed for the sheet's life.
    private var usesComposer: Bool {
        #if os(iOS)
        return mode.isLogging
        #else
        return false
        #endif
    }

    var body: some View {
        NavigationStack(path: $path) {
            list
                .task(id: searchKey) { await refreshResults() }
                .modifier(LogFieldPlacement(usesComposer: usesComposer, text: $text, focus: $searchFocused,
                                            prompt: Self.searchPrompt, submit: submit,
                                            topBar: topBar, bottomBar: quickAddBar, composer: composerBar))
                .navigationTitle(title)
                .inlineNavigationTitle()
                .navigationDestination(for: FoodSearchRoute.self) { route in
                    destination(route)
                }
                .toolbar { toolbar }
                // Each food added from here (a row's +, a meal card, the Portion page, quick add).
                .sensoryFeedback(NinaHaptic.success, trigger: added)
                .onAppear(perform: start)
                .handoffLog(text: mode.isLogging ? text : "", meal: meal, day: day) // Handoff (Handoff.swift)
                .task(id: proteinHintKey) {
                    proteinHint = loadProteinHint()
                }
                .task(id: library.version) {
                    loadMealArt()
                }
                .task(id: upNextKey) {
                    loadUpNext()
                }
                .sheet(isPresented: $showDayPicker) {
                    LogDayPickerSheet(day: $day, today: app.today)
                }
                .background { resultKeys }
                // Round 9: the words in the text move where it goes; a pick in the menu holds it.
                .onChange(of: text) { _, _ in readText() }
                .onChange(of: day) { _, value in dayPicked(value) }
                .onChange(of: meal) { _, value in mealPicked(value) }
                #if os(iOS)
                .background {
                    // The sheet's height as if there were no keyboard: measured inside the view
                    // that ignores it (measured outside, it was the height above the keyboard, and
                    // the strip never showed while the keyboard was up).
                    Color.clear
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { height in
                            sheetHeight = height
                        }
                        .ignoresSafeArea(.keyboard)
                }
                #endif
        }
        .sheetFrame(minWidth: 560, minHeight: 560)
        #if os(macOS)
        // Round 10: an image dropped on Log Food goes to the food camera for this meal and day.
        .dropDestination(for: BodyPhotoDropped.self, action: { items, _ in
            guard mode.isLogging, let first = items.first else { return false }
            app.openPhotoLog(day: day, meal: meal, image: first.data)
            return true
        }, isTargeted: { _ in })
        #endif
    }

    private var list: some View {
        ScrollViewReader { proxy in
            List {
                if mode.isLogging {
                    logSections
                } else {
                    if isQuick, !matches.isEmpty {
                        quickSection
                    }
                    resultsSection
                    if !showsNotFound {
                        actionsSection
                    }
                }
            }
            .ninaListSurface()
            .scrollDismissesKeyboard(usesComposer ? .interactively : .automatic)
            // Over the list, not in a row: a row squeezed it (its sentence cut, its buttons gone).
            .overlay {
                if showsNotFound {
                    // Scrolls when the keyboard leaves too little room for all of it.
                    ViewThatFits(in: .vertical) {
                        notFound
                        ScrollView { notFound }
                    }
                }
            }
            // ↑/↓ (Mac, an iPad keyboard): the list follows the highlighted result.
            .onChange(of: highlightMoves) {
                if let highlighted { proxy.scrollTo(highlighted) }
            }
            #if os(macOS)
            // A new quick add starts at the list's top: "Understood", then its first line whole.
            // The first line's top at the top put it under the pinned "Understood"; its bottom at
            // the list's bottom can't be reached from there, so the list stops at its very top.
            // Again a moment later, once the new rows are laid out.
            .onChange(of: matches.first?.id) { _, first in
                guard isQuick, let first else { return }
                proxy.scrollTo(first, anchor: .bottom)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(100))
                    proxy.scrollTo(first, anchor: .bottom)
                }
            }
            #endif
        }
    }

    /// Picking an ingredient, nothing found for the text: "No food called …" with its own Create
    /// (the "Can't find it?" tiles would repeat it). Logging shows it as a row (`logSections`).
    private var showsNotFound: Bool {
        !mode.isLogging && results.isEmpty && !text.trimmingCharacters(in: .whitespaces).isEmpty && !isQuick && shownKey == searchKey
    }

    private static let searchPrompt = "Food, or \u{201C}2 eggs and a toast\u{201D}"

    // MARK: Context bar

    /// Under the search field (Mac: under its own large field): where it goes and the protein the
    /// meal still needs, then the scopes as chips. Stays while typing – the title and toolbar hide
    /// behind an active search field on iPhone.
    private var topBar: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            #if os(macOS)
            macSearchField
            #endif
            if mode.isLogging {
                contextLine
                    .padding(.horizontal, NinaSpace.l)
            }
            scopeChips
        }
        .padding(.top, NinaSpace.xs)
        .padding(.bottom, NinaSpace.s)
    }

    /// "To 🍝 Dinner · Today ⌄" with Scan and Quick Calories on the right (iPhone and iPad; the Mac
    /// has them in its search field), then "+18 g protein to reach 35". Without room for the day,
    /// it shows only when it isn't today; without room for the icons, they go under the menu.
    private var contextLine: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            ViewThatFits(in: .horizontal) {
                destinationRow(showsDay: true)
                destinationRow(showsDay: day != app.today)
                VStack(alignment: .leading, spacing: 0) {
                    destinationMenu(showsDay: true)
                    #if os(iOS)
                    logTools
                        .padding(.leading, -NinaSpace.m)
                    #endif
                }
            }
            #if os(macOS)
            if let hint = macReturnHint {
                Text(hint)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            #endif
            proteinHintText
        }
    }

    /// The Mac: what Return does with the words ("Return adds all 3"), as under the iPhone's field.
    /// Not while they go to Nina – her row ("Nina logs “Kürbiskernstangerl”") or the ✦ lines'
    /// footer says it already. nil on iPhone and iPad (the composer's field has its own).
    private var macReturnHint: String? {
        #if os(macOS)
        let route = self.route
        guard mode.isLogging, !query.isEmpty, !Self.goesToNina(route) else { return nil }
        return route.hint(topName: hintName(route))
        #else
        return nil
        #endif
    }

    private func destinationRow(showsDay: Bool) -> some View {
        HStack(alignment: .center, spacing: NinaSpace.s) {
            destinationMenu(showsDay: showsDay)
            Spacer(minLength: NinaSpace.s)
            #if os(iOS)
            logTools
                .padding(.trailing, -NinaSpace.m)
            #endif
        }
    }

    /// The meal it logs to, the day (when `showsDay`), as a menu that also changes the day and
    /// whether the sheet closes after adding.
    private func destinationMenu(showsDay: Bool) -> some View {
        MealTargetMenu(meal: $meal, meals: app.settings.meals, word: menuWord,
                       dayText: showsDay ? Fmt.dayTitle(day, today: app.today) : nil,
                       spoken: destinationSpoken, hint: "Choose the meal and day to log to") {
            LogDayMenuSection(day: day, today: app.today, choose: { day = $0 }, other: { showDayPicker = true })
            #if os(iOS)
            // The composer at the accessibility sizes has no icons beside the menu: they are here.
            if usesComposer, typeSize.isAccessibilitySize {
                Section {
                    Button("Photo of a Meal\u{2026}", systemImage: "camera", action: photo)
                    Button(scanTitle, systemImage: scanSymbol, action: scan)
                    Button("Quick Calories", systemImage: "bolt.fill", action: quickCalories)
                }
            }
            #endif
            Section {
                Toggle("Close After Adding", systemImage: "rectangle.portrait.and.arrow.right", isOn: $closesAfterAdd)
            }
        }
    }

    /// Photo, Scan a Barcode and Quick Calories as icons: the other ways to log, one tap away.
    private var logTools: some View {
        HStack(spacing: 0) {
            LogToolButton("Photo of a Meal", symbol: "camera", action: photo)
            LogToolButton(scanTitle, symbol: scanSymbol, action: scan)
            LogToolButton("Quick Calories", symbol: "bolt.fill", action: quickCalories)
        }
    }

    #if os(iOS)
    private var scanTitle: String { "Scan a Barcode" }
    private var scanSymbol: String { "barcode.viewfinder" }
    #else
    private var scanTitle: String { "Look Up a Barcode" }
    private var scanSymbol: String { "barcode" }
    #endif

    /// "Log to Dinner, today"; a day ahead: "Plan for Dinner, tomorrow".
    private var destinationSpoken: String {
        let name = app.settings.meal(meal).name
        let verb = plansAhead ? "Plan for" : "Log to"
        return "\(verb) \(name), \(Fmt.dayTitle(day, today: app.today))"
    }

    /// What is added here is planned: on a day still ahead (`AppModel.defaultStatus`), or on today
    /// for a meal the words named that is still more than an hour away (`LogTarget.status`).
    private var plansAhead: Bool {
        mode.isLogging && logStatus == .planned
    }

    /// The meal menu's first word: "To 🍝 Dinner"; planned: "For 🍝 Dinner · Tomorrow" – the sheet's
    /// title already says "Plan Food", and "Plan for" pushed the composer's icons onto a line of
    /// their own. VoiceOver still hears "Plan for Dinner, tomorrow" (`destinationSpoken`).
    private var menuWord: String {
        plansAhead ? "For" : "To"
    }

    @ViewBuilder
    private var proteinHintText: some View {
        if let proteinHint {
            Text(proteinHint)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(NinaColor.proteinInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("\(app.settings.meal(meal).name): \(proteinHint)")
        }
    }

    /// All · Favorites · Recent · Mine · Meals – chips grow with the text (a segmented control can't).
    private var scopeChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: NinaSpace.s) {
                ForEach(Scope.allCases) { (item: Scope) in
                    FilterChip(item.title, isOn: scope == item) { scope = item }
                }
            }
            .padding(.horizontal, NinaSpace.l)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Show")
    }

    // MARK: Protein hint

    private var proteinHintKey: String { "\(app.dataVersion)-\(day.rawValue)-\(meal)" }

    /// "+18 g protein to reach 35": what the meal still needs (planned food included) when the
    /// plan sets a protein minimum per meal and the meal counts; nil otherwise.
    private func loadProteinHint() -> String? {
        guard mode.isLogging, !meal.isEmpty, let rule = app.settings.todayCoachProteinRule, rule.counts(meal) else { return nil }
        let facts = app.store.entries(on: day).map(\.facts)
        guard let current = ProteinMeals.day(day, entries: facts, rule: rule).meal(meal) else { return nil }
        return ProteinMeals.hint(current.total, minimum: current.minimum)
    }

    #if os(macOS)
    /// Mac: a large Spotlight-style field across the top of the sheet, with room for the whole hint
    /// (a toolbar field cut it off). Return searches or adds the quick add, like the iPhone's field.
    private var macSearchField: some View {
        HStack(spacing: NinaSpace.s + 2) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Search", text: $text, prompt: Text(Self.searchPrompt))
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($searchFocused)
                .onSubmit { submit() }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
            if mode.isLogging {
                Divider()
                    .frame(height: 20)
                logTools
            }
        }
        .padding(.horizontal, NinaSpace.m)
        .padding(.vertical, NinaSpace.s + 2)
        .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.top, NinaSpace.s)
    }
    #endif

    /// "Log Food", "2 added"; on a day ahead "Plan Food", "2 planned"; picking an ingredient:
    /// "Add Ingredient". Where it goes is in the context bar.
    private var title: String {
        switch mode {
        case .log:
            if plansAhead { return added > 0 ? "\(added) planned" : "Plan Food" }
            return added > 0 ? "\(added) added" : "Log Food"
        case .pick:
            return "Add Ingredient"
        }
    }

    private var resultsTitle: String {
        if !query.isEmpty { return isQuick ? "Or pick one" : "Results" }
        switch scope {
        case .all, .recent: return "Recent"
        case .favorites: return "Favorites"
        case .mine: return "Your foods"
        case .meals: return "Meals & recipes"
        }
    }

    // MARK: Results

    /// Waits ~80 ms after a keystroke (a newer one cancels this), then searches once.
    private func refreshResults() async {
        if !query.isEmpty, !shownKey.isEmpty {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
        }
        updateResults()
    }

    /// Searches now if the shown results are older than the text (Return can come before the pause).
    private func updateResults() {
        let key = searchKey
        guard key != shownKey else { return }
        let food = foodText
        let quick = FoodLibrary.looksLikeQuickAdd(food)
        // New words, or a library build since (round 9): a text typed before the first build (a
        // link, Handoff) resolves once it is in. A line picked by hand stays picked.
        let rebuilt = library.version != matchedVersion && (!matchedReady || pickedLines.isEmpty)
        if food != matchedText || rebuilt {
            matches = quick ? library.quickMatches(food) : []
            matchedText = food
            pickedLines = []
            lineStrengths = strengths(of: matches)
        }
        matchedVersion = library.version
        matchedReady = library.isReady
        isQuick = quick
        if mode.isLogging, !query.isEmpty {
            // Strong hits first, then at most a few other foods (`SuggestionCut`).
            var next = SuggestionCut.cut(library.ranked(query, limit: 80).filter { inScope($0.record) })
            // Nothing at all for a compound ("Kürbiskernstangerl"): the foods its last part names
            // under "Other foods", always loose – Return still goes to Nina or Create.
            if !quick, next.strong.isEmpty, next.other.isEmpty, let tail = library.compoundTail(query) {
                let tailHits = library.ranked(tail, limit: 20).filter { inScope($0.record) }
                next = SuggestionCut.withCompoundTail(next, tail: tailHits)
            }
            cut = next
            results = next.strong.map(\.record) + next.other.map(\.record)
            mealFirst = 0
        } else {
            cut = SuggestionCut.cut([])
            let current = currentResults()
            results = current.records
            mealFirst = current.forMeal
        }
        shownKey = key
        // A new search highlights its first result; the same one (a food just added) keeps the row.
        let sameText = food == shownText
        shownText = food
        if !sameText || !results.contains(where: { $0.ref == highlighted }) {
            highlighted = results.first?.ref
        }
    }

    /// The list for the current search and scope, and how many of it lead as "Mostly at …".
    private func currentResults() -> (records: [FoodRecord], forMeal: Int) {
        let query = foodText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else {
            switch scope {
            case .all, .recent: return recentResults()
            case .favorites: return (library.favorites, 0)
            case .mine: return (library.records.filter { library.isOwn($0) }, 0)
            case .meals: return (library.records.filter { $0.ref.kind == .recipe }, 0)
            }
        }
        let list = library.search(query, limit: 80)
        switch scope {
        case .all: return (list, 0)
        case .favorites: return (list.filter(\.isFavorite), 0)
        case .recent: return (list.filter { library.usage(of: $0.ref) != nil }, 0)
        case .mine: return (list.filter { library.isOwn($0) }, 0)
        case .meals: return (list.filter { $0.ref.kind == .recipe }, 0)
        }
    }

    /// The scope's filter over a search's hits.
    private func inScope(_ record: FoodRecord) -> Bool {
        switch scope {
        case .all: return true
        case .favorites: return record.isFavorite
        case .recent: return library.usage(of: record.ref) != nil
        case .mine: return library.isOwn(record)
        case .meals: return record.ref.kind == .recipe
        }
    }

    /// How well each quick-add line's food matches the line's words.
    private func strengths(of matches: [QuickMatch]) -> [UUID: MatchStrength] {
        var result: [UUID: MatchStrength] = [:]
        for match in matches {
            if let food = match.food, let strength = library.strength(of: food.ref, for: match.item.query) {
                result[match.id] = strength
            }
        }
        return result
    }

    /// The Recent list. Once something was added from this sheet, the order it showed stays (the
    /// counts still update): a food just logged doesn't jump to the top and push the rest down
    /// under the next tap; a food new to the list joins at the end.
    private func recentResults() -> (records: [FoodRecord], forMeal: Int) {
        let fresh = freshRecents()
        let key = "\(scope.rawValue)\u{1}\(meal)\u{1}\(app.language.rawValue)"
        if added > 0, key == recentKey, !recentShown.isEmpty {
            let kept = RecentFoods.keptOrder(shown: recentShown, lead: recentLead, current: fresh.records.map(\.ref))
            let byRef = Dictionary(fresh.records.map { ($0.ref, $0) }, uniquingKeysWith: { first, _ in first })
            recentShown = kept.refs
            recentLead = kept.lead
            return (kept.refs.compactMap { byRef[$0] }, kept.lead)
        }
        recentShown = fresh.records.map(\.ref)
        recentLead = fresh.forMeal
        recentKey = key
        return fresh
    }

    /// Logging: the foods mostly logged at this meal first, then the rest by recency. Picking an
    /// ingredient: the most recent first.
    private func freshRecents() -> (records: [FoodRecord], forMeal: Int) {
        guard mode.isLogging, !meal.isEmpty else { return (library.recents(limit: 40), 0) }
        let recents = library.recents(for: meal, limit: 40)
        return (recents.all, recents.forMeal.count)
    }

    /// The leading "Mostly at …" part of `results` (never more than there are).
    private var leadCount: Int { min(mealFirst, results.count) }

    /// "Mostly at breakfast" over the leading part ("Mostly at this meal" for a removed own meal).
    private var mealHint: String {
        RecentFoods.hint(forMeal: meal, in: app.settings.meals)
    }

    private var highlightedRecord: FoodRecord? {
        results.first { $0.ref == highlighted }
    }

    // MARK: Sections

    @ViewBuilder
    private var resultsSection: some View {
        let lead = leadCount
        if lead > 0 {
            Section {
                ForEach(results.prefix(lead)) { record in
                    resultRow(record)
                }
            } header: {
                resultsHeader(mealHint, info: LogInfo.mostlyAt(mealHint))
            }
            Section {
                ForEach(results.dropFirst(lead)) { record in
                    resultRow(record)
                }
            } header: {
                if results.count > lead { Text(resultsTitle) }
            } footer: {
                recentFooter
            }
        } else {
            Section {
                ForEach(results) { record in
                    resultRow(record)
                }
            } header: {
                if !results.isEmpty { resultsHeader(resultsTitle, info: recentInfo) }
            } footer: {
                recentFooter
            }
        }
    }

    /// iPhone and iPad logging: "+18 g protein to reach 35" under the Recent list (the composer
    /// has no room for it; the Mac keeps it in its context bar).
    @ViewBuilder
    private var recentFooter: some View {
        if usesComposer, query.isEmpty {
            proteinHintText
        }
    }

    // MARK: Logging's list (round 9)

    /// Empty field: Up next, Your meals, Recent. Words: the quick add's lines, or the strong hits
    /// and the other foods – with the Nina row, or "No food called …", when nothing strong was found.
    @ViewBuilder
    private var logSections: some View {
        if query.isEmpty {
            if scope == .all {
                if !upNext.isEmpty || !upNextSuggestions.isEmpty {
                    LogUpNextSection(planned: upNext, suggestions: upNextSuggestions,
                                     eaten: { app.confirm($0) }, log: logSuggestion)
                }
                savedMealsRow
            }
            resultsSection
            actionsSection
        } else {
            let route = self.route
            if isQuick, !matches.isEmpty {
                quickSection
            } else if cut.strong.isEmpty, shownKey == searchKey, library.isReady {
                noStrongSection(route)
            }
            logResults(ring: route == .logTop ? topRecord?.ref : nil)
            if showsActionsAfterWords {
                actionsSection
            }
        }
    }

    /// "Can't find it?" under the words' results. Under a quick add in the composer and on the Mac
    /// only while a line isn't found: Scan and Quick Calories are beside "To … ⌄" in the composer,
    /// and in the Mac's search field.
    private var showsActionsAfterWords: Bool {
        #if os(macOS)
        let toolsBesideField = true
        #else
        let toolsBesideField = usesComposer
        #endif
        if isQuick, toolsBesideField {
            return matches.contains { (match: QuickMatch) -> Bool in
                let state = lineState(match)
                return state == .notFound || state == .nina
            }
        }
        return !cut.strong.isEmpty || isQuick
    }

    /// Nothing strong for the words: Nina logs it (a tap sends it), else "No food called …" with
    /// Create, Scan and Quick Calories – and, while Ask Nina is on but not set up, how to set it up.
    @ViewBuilder
    private func noStrongSection(_ route: OmniRoute) -> some View {
        if Self.goesToNina(route) {
            Section {
                LogNinaRow(text: query, reviewsFirst: QuickLog.reviewsFirst(app)) { send() }
                    .ninaRowSurface()
            }
        } else if route == .chat {
            EmptyView()
        } else {
            Section {
                LogNotFoundRow(name: query, isLogging: true, showsActions: notFoundShowsActions,
                               scanTitle: scanTitle, scanSymbol: scanSymbol,
                               create: { createFood(named: query) }, scan: scan, quickCalories: quickCalories)
                    .ninaRowSurface()
                if !aiSetupHidden, QuickLog.setupNeeded(app) != nil {
                    LogAISetupRow(open: openAISettings, hide: { aiSetupHidden = true })
                        .ninaRowSurface()
                }
            }
        }
    }

    /// "No food called …" with its own Create, Scan and Quick Calories – but not above the composer
    /// while its strip shows Create ↵ and the barcode and ⚡ sit beside the meal (the same three
    /// right below looked like a doubled layout). With the strip given way (the accessibility
    /// sizes, where the icons are in the meal menu; a short sheet) the row keeps them.
    private var notFoundShowsActions: Bool {
        #if os(iOS)
        return !usesComposer || !showsStrip
        #else
        return true
        #endif
    }

    private static func goesToNina(_ route: OmniRoute) -> Bool {
        if case .nina = route { return true }
        return false
    }

    /// The strong hits (the one Return logs with a thin accent ring), then "Other foods".
    @ViewBuilder
    private func logResults(ring: FoodRef?) -> some View {
        if !cut.strong.isEmpty {
            Section {
                ForEach(cut.strong.map(\.record)) { record in
                    resultRow(record, ringed: record.ref == ring)
                }
            } header: {
                Text(resultsTitle)
            }
        }
        if !cut.other.isEmpty {
            Section {
                ForEach(cut.other.map(\.record)) { record in
                    resultRow(record)
                }
            } header: {
                Text("Other foods")
            }
        }
    }

    /// A results header, with an ⓘ when it has one.
    @ViewBuilder
    private func resultsHeader(_ title: String, info: LogInfo.Note?) -> some View {
        if let info {
            Text(title).info(info.title, info.text)
        } else {
            Text(title)
        }
    }

    /// The ⓘ of the plain Recent list while logging (no food leads for the meal yet): how it
    /// sorts itself for the meal over time. nil while searching, in other scopes and when picking
    /// an ingredient.
    private var recentInfo: LogInfo.Note? {
        guard mode.isLogging, query.isEmpty, scope == .all || scope == .recent else { return nil }
        return LogInfo.recent
    }

    private func resultRow(_ record: FoodRecord, ringed: Bool = false) -> some View {
        Button {
            path.append(.portion(record, created: false))
        } label: {
            FoodRow(record: record, language: app.language, usage: library.usage(of: record.ref), query: foodText) {
                quickAdd(record)
            }
            // What Return logs (round 9): a thin accent ring.
            .overlay {
                if ringed {
                    RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
                        .strokeBorder(NinaColor.accent, lineWidth: 1.5)
                        .padding(.horizontal, -NinaSpace.s)
                        .padding(.vertical, -NinaSpace.xs)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(ringed ? "Return adds it" : "")
        #if os(macOS)
        .pointerStyle(.link)
        #endif
        .ninaRowSurface(rowBackground(record))
        .id(record.ref)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button("Add", systemImage: "plus") { quickAdd(record) }
                .tint(NinaColor.actionFill)
        }
        .swipeActions(edge: .trailing) {
            Button(record.isFavorite ? "Unfavorite" : "Favorite", systemImage: record.isFavorite ? "star.slash" : "star") {
                app.toggleFavorite(record)
            }
            .tint(NinaColor.favorite)
        }
        .contextMenu {
            // "Logged 70 times": the count the rows no longer show.
            if let count = library.usage(of: record.ref)?.count, count > 0 {
                Button(count == 1 ? "Logged Once" : "Logged \(count) Times", systemImage: "clock.arrow.circlepath") {}
                    .disabled(true)
            }
            Button("Add \(Fmt.amount(record.initialAmount(language: app.language)))", systemImage: "plus") { quickAdd(record) }
            if closesAfterAdd, mode.isLogging {
                Button("Add and Keep Open", systemImage: "plus.square.on.square") { quickAdd(record, keepsOpen: true) }
            }
            Button(record.isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: "star") { app.toggleFavorite(record) }
        }
    }

    /// The highlighted result (↑/↓, Return) is tinted: on the Mac always – while logging with
    /// nothing strong only once ↑/↓ picked it in this search (Return goes to Nina or Create then) –,
    /// on iPhone and iPad once an arrow key was used (a keyboard is attached).
    private func rowBackground(_ record: FoodRecord) -> Color? {
        #if os(macOS)
        let usesKeys = !mode.isLogging || !cut.strong.isEmpty || movedKey == shownKey
        #else
        let usesKeys = highlightMoves > 0
        #endif
        return usesKeys && record.ref == highlighted && results.count > 1 ? NinaColor.accent.opacity(0.14) : nil
    }

    /// Nothing found: create it right here (the name typed in), scan it, or log just the calories.
    /// Shown over the empty list (`list`'s overlay).
    private var notFound: some View {
        ContentUnavailableView {
            Label("No food called \u{201C}\(trimmedText)\u{201D}", systemImage: "magnifyingglass")
        } description: {
            Text(mode.isLogging ? "Create it from the label, scan its barcode, or log just the calories."
                                : "Create it from the label.")
        } actions: {
            Button(action: createFood) {
                Label("Create \u{201C}\(trimmedText)\u{201D}", systemImage: "square.and.pencil")
                    .lineLimit(1)
            }
            .buttonStyle(.borderedProminent)
            .tint(NinaColor.actionFill)
            if mode.isLogging {
                Button(scanTitle, systemImage: scanSymbol, action: scan)
                    .buttonStyle(.borderless)
                Button("Quick Calories", systemImage: "bolt.fill", action: quickCalories)
                    .buttonStyle(.borderless)
            }
        }
    }

    /// The food words (while logging, without the day and meal words).
    private var trimmedText: String { foodText.trimmingCharacters(in: .whitespaces) }

    // MARK: Your meals

    /// Saved meals and recipes that are favourites or were logged lately (a saved meal counts its own
    /// use, `SavedMealUse`); the ones mostly logged at this meal first, then the most recent.
    private var savedMeals: [FoodRecord] {
        let saved = library.records.filter { $0.ref.kind == .recipe && ($0.isFavorite || library.usage(of: $0.ref) != nil) }
        guard saved.count > 1 else { return saved }
        let order = SavedMealUse.rowOrder(saved.map(\.ref), usage: library.usage, meal: meal)
        return order.compactMap { library.record($0) }
    }

    /// The saved meals' and recipes' own emoji, by id, and the foods' badges (up to three) of the
    /// saved meals without an emoji of their own.
    private func loadMealArt() {
        var symbols: [UUID: String] = [:]
        var badges: [UUID: [SavedMealBadges.Badge]] = [:]
        for recipe in app.store.recipes() {
            symbols[recipe.uuid] = recipe.symbol
            if recipe.recipeKind == .meal, recipe.emoji.trimmingCharacters(in: .whitespaces).isEmpty {
                let items = Array(recipe.sortedItems.prefix(3))
                if !items.isEmpty { badges[recipe.uuid] = items.map(SavedMealBadges.Badge.init(item:)) }
            }
        }
        mealSymbols = symbols
        mealBadges = badges
    }

    @ViewBuilder
    private var savedMealsRow: some View {
        let meals = savedMeals
        if meals.count == 1 || (typeSize.isAccessibilitySize && !meals.isEmpty) {
            // One saved meal, or the largest text: rows, not a lone card or cards that cut their text.
            Section("Your meals") {
                ForEach(meals.prefix(12)) { record in
                    SavedMealRow(name: record.displayName(app.language), symbol: mealSymbol(record),
                                 badges: mealBadgeList(record), detail: mealCardDetail(record),
                                 log: { quickAdd(record) }, adjust: { adjust(record) })
                }
                .ninaRowSurface()
            }
        } else if !meals.isEmpty {
            // With Reduce Motion a card half out of view only fades.
            let still = reduceMotion
            // The cards sit on the sheet's background, the first one lined up with the cards (the
            // Mac: the rows) below; the strip snaps card by card, and a card half out of view steps
            // back a little. iPhone and iPad: the next card peeks out to the screen's edge. The Mac
            // shows its scroller (a mouse has no sideways swipe).
            Section("Your meals") {
                ScrollView(.horizontal, showsIndicators: Self.stripShowsIndicators) {
                    HStack(alignment: .top, spacing: NinaSpace.s + 2) {
                        ForEach(meals.prefix(12)) { record in
                            savedMealCard(record)
                                .scrollTransition(.interactive, axis: .horizontal) { card, phase in
                                    card
                                        .opacity(phase.isIdentity ? 1 : 0.7)
                                        .scaleEffect(phase.isIdentity || still ? 1 : 0.97)
                                }
                        }
                    }
                    .scrollTargetLayout()
                    // Room for the press (0.96) and the shadow-free card edges: nothing is clipped.
                    .padding(.vertical, NinaSpace.s)
                }
                // No leading margin of its own: the row is already where the cards are (a margin
                // doubled the inset and left the third card a 3 pt sliver).
                #if os(iOS)
                .scrollClipDisabled()
                // The section reaches the screen's trailing edge (below), so the last card still
                // ends in line with the cards below once the strip is scrolled to its end.
                .contentMargins(.trailing, NinaSpace.l, for: .scrollContent)
                #endif
                .scrollTargetBehavior(.viewAligned)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            #if os(iOS)
            // The list's cell clips its row at the section's margin (`scrollClipDisabled` doesn't
            // reach past it), which cut the third card with a hard edge short of the screen's.
            // Without the trailing margin the next card peeks out to the screen's edge; the
            // leading one stays, so "Your meals" and the first card keep their place.
            .listSectionMargins(.trailing, 0)
            #endif
        }
    }

    /// The Mac's strip shows its scroller; on iPhone and iPad a swipe moves it.
    private static var stripShowsIndicators: Bool {
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    /// A saved meal as a card (`SavedMealTile`): a tap logs it, touch and hold for "Adjust & Log…".
    private func savedMealCard(_ record: FoodRecord) -> some View {
        SavedMealTile(name: record.displayName(app.language), symbol: mealSymbol(record), badges: mealBadgeList(record),
                      detail: mealCardDetail(record), width: min(mealCardWidth, 260), minHeight: mealCardMinHeight,
                      log: { quickAdd(record) }, adjust: { adjust(record) })
    }

    private func mealSymbol(_ record: FoodRecord) -> String {
        if let id = record.recordID, let symbol = mealSymbols[id] { return symbol }
        return record.unit == .serving && record.servings.isEmpty ? "🍱" : "🍲"
    }

    /// The foods' badges of a saved meal without an emoji of its own; else empty (its emoji).
    private func mealBadgeList(_ record: FoodRecord) -> [SavedMealBadges.Badge] {
        guard let id = record.recordID else { return [] }
        return mealBadges[id] ?? []
    }

    /// Longest first (`SavedMealCardText.details`): "456 kcal · 3 foods"; a recipe: "315 kcal ·
    /// 1 serving (350 g)", "315 kcal · 350 g", "315 kcal".
    private func mealCardDetail(_ record: FoodRecord) -> [String] {
        let amount = record.initialAmount(language: app.language)
        let energy = Fmt.energy(record.nutrients(forAmount: amount.total).energy)
        if record.unit == .serving, record.servings.isEmpty, !record.parts.isEmpty {
            return SavedMealCardText.details(energy: energy, foodCount: record.parts.count, servingText: nil, grams: nil)
        }
        let grams: String?
        if amount.isBaseUnit {
            grams = nil
        } else {
            switch amount.baseUnit {
            case .gram: grams = Fmt.grams(amount.total)
            case .milliliter: grams = Fmt.milliliters(amount.total)
            case .serving: grams = nil
            }
        }
        // The portion without its weight ("1 serving"): `details` adds the weight once.
        let serving = amount.compactText(count: AmountText.quantity, measure: { Fmt.number($0, decimals: $0 < 10 ? 1 : 0) })
        return SavedMealCardText.details(energy: energy, foodCount: nil, servingText: serving, grams: grams)
    }

    // MARK: Quick add

    /// "Understood": one line per food Nina read, with its amount and kcal (a guessed amount
    /// marked). Its "Add All" is in the action bar above the keyboard on iPhone (Return adds too);
    /// on the Mac it is the card's button (Return or ⌘Return adds).
    private var quickSection: some View {
        Section {
            ForEach($matches) { $match in
                QuickMatchRow(match: $match, language: app.language, state: lineState(match),
                              onPick: { id in pickedLines.insert(id) }) { query in
                    text = query
                }
            }
            .ninaRowSurface()
            #if os(macOS)
            macQuickActions
            // The Mac's list draws a section footer on one line and cuts it (even with
            // fixedSize): there it is the section's last row, under the buttons.
            Text(quickFooter)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .selectionDisabled()
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            #endif
        } header: {
            Text("Understood")
                .info(LogInfo.quickAdd.title, LogInfo.quickAdd.text)
        } footer: {
            #if !os(macOS)
            Text(quickFooter)
                .fixedSize(horizontal: false, vertical: true)
            #endif
        }
    }

    #if os(macOS)
    /// The Mac's buttons under the lines. Lines going to Nina: "✦ Let Nina log it" first (what
    /// Return does), and "Add Only What Was Found · 2 kcal" when something was found; else the add
    /// button. The button was "Add 1 of 2" and skipped Nina while Return sent the text to her.
    @ViewBuilder
    private var macQuickActions: some View {
        let route = self.route
        if mode.isLogging, Self.goesToNina(route) {
            Button {
                send()
            } label: {
                NinaButtonLabel(route.title, symbol: route.symbol)
                    .frame(maxWidth: .infinity)
            }
            .ninaPrimaryAction()
            .listRowBackground(Color.clear)
            // No lines between or under the buttons: a list row's line starts at its first text,
            // here the centred label – a stray half-line.
            .listRowSeparator(.hidden)
            let found = matches.filter(\.isResolved)
            if !found.isEmpty {
                Button {
                    logMatches()
                } label: {
                    Text("Add Only What Was Found \u{00B7} \(Fmt.energy(found.map(\.nutrients.energy).reduce(0, +)))")
                        .frame(maxWidth: .infinity)
                }
                .ninaCardAction()
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        } else {
            Button {
                logMatches()
            } label: {
                NinaButtonLabel(quickAddTitle, symbol: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .ninaPrimaryAction()
            .disabled(!matches.contains(where: \.isResolved))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }
    #endif

    /// "Add All 3 · 540 kcal"; with lines not found "Add 2 of 3 · 360 kcal" (`QuickAddOutcome`).
    private var quickAddTitle: String {
        let resolved = matches.filter(\.isResolved)
        let energy = resolved.map(\.nutrients.energy).reduce(0, +)
        return QuickAddOutcome.buttonTitle(resolved: resolved.count, total: matches.count, energy: Fmt.energy(energy))
    }

    /// iPhone: the quick add's primary button, above the keyboard while there is one.
    @ViewBuilder
    private var quickAddBar: some View {
        if isQuick, !matches.isEmpty {
            SheetActionBar(primary: SheetAction(quickAddTitle, symbol: "checkmark.circle.fill",
                                                isDisabled: !matches.contains(where: \.isResolved)) { logMatches() })
        }
    }

    /// How to change a line, and what Return does – also with lines not found. In the composer
    /// only how to change a line: its strip's ↵ chip (or, where the strip gives way, its hint under
    /// the meal) says what Return does. The Mac likewise while its hint says "Return adds all 3"
    /// (with lines not found the footer still says they stay in the search field).
    private var quickFooter: String {
        #if os(macOS)
        let isMac = true
        #else
        let isMac = false
        #endif
        if mode.isLogging, matches.contains(where: { lineState($0) == .nina }) {
            return QuickAddOutcome.ninaFooter(isMac: isMac, reviewsFirst: QuickLog.reviewsFirst(app), inComposer: usesComposer)
        }
        let resolved = matches.filter(\.isResolved).count
        var hintSaysReturn = false
        if macReturnHint != nil, case .logAll = route { hintSaysReturn = resolved >= matches.count }
        return QuickAddOutcome.footer(resolved: resolved, total: matches.count, isMac: isMac,
                                      inComposer: usesComposer || hintSaysReturn)
    }

    // MARK: Can't find it?

    /// Quick Calories, a barcode and a new food as three tiles (stacked when they don't fit).
    private var actionsSection: some View {
        Section {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: NinaSpace.s) { actionTiles }
                VStack(spacing: NinaSpace.s) { actionTiles }
            }
            .padding(.vertical, NinaSpace.xs)
        } header: {
            Text("Can\u{2019}t find it?")
        }
        .ninaRowSurface()
    }

    @ViewBuilder
    private var actionTiles: some View {
        if mode.isLogging {
            actionTile("Quick Calories", symbol: "bolt.fill", hue: .food, action: quickCalories)
            actionTile(scanTitle, symbol: scanSymbol, hue: .app, action: scan)
        }
        actionTile("Create a Food", symbol: "square.and.pencil", hue: .food, action: createFood)
    }

    /// Quick Calories for this meal and day (the sheet swaps).
    private func quickCalories() {
        app.present(.quickCalories(day: day, meal: meal))
    }

    /// The barcode sheet for this meal and day (iPhone and iPad: the camera; Mac: type the code).
    private func scan() {
        app.present(.scanBarcode(day: day, meal: meal))
    }

    /// Round 10: the food camera for this meal and day (`PhotoLogSheet`; the sheet swaps).
    private func photo() {
        app.openPhotoLog(day: day, meal: meal)
    }

    /// A new food named as typed, logged once saved.
    private func createFood() {
        createFood(named: trimmedText)
    }

    private func createFood(named name: String) {
        var draft = FoodDraft(name: name, nutrients: .zero)
        draft.category = .other
        path.append(.newFood(LogNewFoodRequest(draft: draft)))
    }

    private func actionTile(_ title: String, symbol: String, hue: NinaTileHue, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: NinaSpace.xs + 2) {
                NinaIconTile(symbol, hue: hue)
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, NinaSpace.m)
            .padding(.horizontal, NinaSpace.xs)
            .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
            .contentShape(.rect(cornerRadius: NinaRadius.inner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private func destination(_ route: FoodSearchRoute) -> some View {
        switch route {
        case .portion(let record, let created):
            PortionView(record: record, mode: mode, day: day, meal: $meal) { count in
                added += count
                // A food created here was the one thing missing: logged, the sheet's job is done –
                // as it is after every add with "Close After Adding".
                if mode.isLogging, created || closesAfterAdd {
                    dismiss()
                } else {
                    finishAfterPortion()
                }
            }
        case .newFood(let request):
            FoodEditor(food: nil, draft: request.draft) { record in
                path = [.portion(record, created: true)]
            }
        }
    }

    /// iPhone: Cancel on the leading side; once something was added, Done on the trailing side.
    /// Mac: Cancel or Done (Esc) – never the default button, Return belongs to the search field.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        #if os(macOS)
        ToolbarItem(placement: .cancellationAction) {
            Button(added > 0 ? "Done" : "Cancel") { dismiss() }
        }
        #else
        if added > 0 {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .ninaConfirmTint()
            }
        } else {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        if usesComposer {
            ToolbarItem(placement: .topBarTrailing) {
                scopeMenu
            }
        }
        #endif
    }

    #if os(iOS)
    /// Logging on iPhone and iPad (round 9): All · Favorites · Recent · Mine · Meals as a menu – the
    /// chips' row went with the search field at the top.
    private var scopeMenu: some View {
        Menu {
            Picker("Show", selection: $scope) {
                ForEach(Scope.allCases) { (item: Scope) in
                    Text(item.title).tag(item)
                }
            }
        } label: {
            Label("Show", systemImage: scope == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Show")
        .accessibilityValue(scope.title)
    }
    #endif

    /// ↑ and ↓ move the highlighted result, ⌘Return adds it (Return in the search field opens it):
    /// on the Mac and with an iPad's (or iPhone's) keyboard, where holding ⌘ lists them.
    private var resultKeys: some View {
        Group {
            Button("Previous Result") { moveHighlight(by: -1) }
                .keyboardShortcut(.upArrow, modifiers: [])
            Button("Next Result") { moveHighlight(by: 1) }
                .keyboardShortcut(.downArrow, modifiers: [])
            Button("Add Highlighted Result") { addHighlighted() }
                .keyboardShortcut(.return, modifiers: .command)
        }
        .disabled(!path.isEmpty)
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private func moveHighlight(by step: Int) {
        guard !results.isEmpty else { return }
        let index = results.firstIndex { $0.ref == highlighted } ?? -1
        let next = min(max(index + step, 0), results.count - 1)
        highlighted = results[next].ref
        highlightMoves += 1
        movedKey = shownKey
    }

    private func addHighlighted() {
        updateResults()
        if isQuick {
            logMatches()
        } else if let record = highlightedRecord ?? results.first {
            quickAdd(record)
        }
    }

    // MARK: Actions

    private func start() {
        // Round 9, once: how the sheet was opened decides the day and meal (`LogTarget`).
        if mode.isLogging, !started {
            started = true
            let opened: LogEntryPoint = meal.isEmpty ? LogEntryPoint.shown(day: day) : LogEntryPoint.meal(day: day, meal: meal)
            entry = app.takePendingLogEntry() ?? opened
            let first = app.logTarget(for: entry)
            base = first
            target = first
            if day != first.day { day = first.day }
            if meal != first.meal { meal = first.meal }
        }
        if meal.isEmpty { meal = suggestedMeal() }
        // `-DemoScreen portion` (screenshots): straight to a food's Portion page.
        if let demo = app.demoPortion {
            app.demoPortion = nil
            path = [.portion(demo, created: false)]
            return
        }
        // nina://add?text=… (a Shortcut, a widget): typed into the search once, so quick add shows its lines.
        if let typed = app.pendingSearchText {
            app.pendingSearchText = nil
            if mode.isLogging, text.isEmpty { text = typed }
        }
        // `-DemoScreen add-quick` (screenshots): a typed meal, so the quick-add card and its bar show.
        if app.launch.isDemo, app.launch.screen == "add-quick", text.isEmpty, added == 0 {
            text = "2 eggs, 1 toast and 200 ml milk"
        }
        // `-DemoScreen add-notfound`: a food Nina doesn't know, so "No food called …" and its actions show.
        if app.launch.isDemo, app.launch.screen == "add-notfound", text.isEmpty, added == 0 {
            text = "Zwetschkenfleck"
        }
        // `-DemoScreen add-words`: day and meal words – the destination turns to yesterday's Dinner.
        if app.launch.isDemo, app.launch.screen == "add-words", text.isEmpty, added == 0 {
            text = "gestern abend 2 eier und toast"
        }
        // `-DemoScreen add-ask`: a food Nina doesn't know next to one it does – Nina adds it.
        if app.launch.isDemo, app.launch.screen == "add-ask", text.isEmpty, added == 0 {
            text = "K\u{00FC}rbiskernstangerl und ein Verl\u{00E4}ngerter"
        }
        // `-DemoScreen add-nina`: one food Nina doesn't know – the Nina row, the loose hits under
        // "Other foods".
        if app.launch.isDemo, app.launch.screen == "add-nina", text.isEmpty, added == 0 {
            text = "K\u{00FC}rbiskernstangerl"
        }
        readText()
        if usesComposer {
            // After one turn of the run loop, so the keyboard rises with the sheet.
            Task { @MainActor in
                await Task.yield()
                composerFocused = true
            }
        } else {
            searchFocused = true
        }
    }

    /// Today: the meal of the hour, or a main meal that is due with nothing logged yet (a late
    /// breakfast, `AppModel.suggestedMeal`). Another day: the first meal with nothing logged yet
    /// there (else the meal now).
    private func suggestedMeal() -> String {
        let now = app.suggestedMeal().id
        guard day != app.today else { return now }
        let logged = Set(app.store.entries(on: day).map(\.meal))
        return app.settings.meals.first { !logged.contains($0.id) }?.id ?? now
    }

    /// Adds the food's usual amount; with "Close After Adding" the sheet then closes (after the ✓
    /// had a moment), unless `keepsOpen` ("Add and Keep Open").
    private func quickAdd(_ record: FoodRecord, keepsOpen: Bool = false) {
        let amount = record.initialAmount(language: app.language)
        switch mode {
        case .log:
            guard !isClosing else { return }
            app.logOntoPlan(record, amount: amount, day: day, meal: meal, time: typedTime, status: statusToPass)
            added += 1
            if closesAfterAdd, !keepsOpen { closeAfterAdding() }
        case .pick(let onPick):
            onPick(RecipeLine(record: record, amount: amount, language: app.language))
            dismiss()
        }
    }

    /// "Adjust & Log…" on a "Your meals" card: a saved meal opens with its usual amounts to change
    /// (MealAdjustSheet); a recipe opens its amount page.
    private func adjust(_ record: FoodRecord) {
        guard !app.adjustAndLog(record, day: day, meal: meal) else { return }
        path.append(.portion(record, created: false))
    }

    /// Adds the lines found. Lines not found are never dropped silently: the toast names them and
    /// they stay in the search field (`QuickAddOutcome.leftoverText`) to search for or create; the
    /// sheet closes only when everything was added.
    private func logMatches() {
        let resolved = matches.filter(\.isResolved)
        guard !resolved.isEmpty, !isClosing else { return }
        let missing = matches.filter { !$0.isResolved }.map(\.item)
        switch mode {
        case .log:
            app.logMatches(resolved, day: day, meal: meal, time: typedTime, status: statusToPass,
                           missing: missing.map(QuickAddOutcome.missingName))
            added += resolved.count
        case .pick(let onPick):
            for match in resolved {
                if let food = match.food, let amount = match.amountText {
                    onPick(RecipeLine(record: food, amount: amount, language: app.language))
                }
            }
        }
        guard missing.isEmpty else {
            // The text left has no day or meal words: where it goes stays where the words put it
            // ("gestern abend 2 eier und zwetschkenfleck" – the Zwetschkenfleck still goes to
            // yesterday's Dinner), with the same status and time.
            if mode.isLogging, let target { base = target }
            text = QuickAddOutcome.leftoverText(missing)
            return
        }
        isClosing = true
        dismiss()
    }

    /// Closes the sheet a moment after an add, so the row's ✓ and the haptic still show.
    private func closeAfterAdding() {
        isClosing = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            dismiss()
        }
    }

    /// Return in the search field. Picking an ingredient: as before (the quick add, or the result's
    /// amount page). Logging: the Mac opens the highlighted result's amount page when it is strong
    /// (or was picked with ↑/↓); everything else goes the way `OmniRoute` says (`send`).
    private func submit() {
        guard mode.isLogging else {
            updateResults()
            if isQuick {
                logMatches()
            } else if let record = highlightedRecord ?? results.first {
                path.append(.portion(record, created: false))
            }
            return
        }
        #if os(macOS)
        readText()
        updateResults()
        if !isQuick, let record = highlightedRecord,
           movedKey == shownKey || cut.strong.contains(where: { $0.record.ref == record.ref }) {
            path.append(.portion(record, created: false))
            return
        }
        #endif
        send()
    }

    // MARK: Where it goes (round 9)

    /// Eaten or planned, for where it goes (`LogTarget.status`).
    private var logStatus: EntryStatus {
        guard let target else { return app.defaultStatus(on: day) }
        return target.status(today: app.today, nowMinutes: nowMinutes, meals: app.settings.meals)
    }

    /// The status for the log calls: nil when it is the day's usual one, so their own checks (a
    /// saved meal already planned there) still apply.
    private var statusToPass: EntryStatus? {
        let status = logStatus
        return status == app.defaultStatus(on: day) ? nil : status
    }

    /// The app's clock (`AppModel.now`: the screenshots' fixed time of day in the demo).
    private var nowMinutes: Int { ClockTime.minutes(of: app.now, calendar: app.store.calendar) }

    /// A clock time typed in the text ("Banane um 7", "Pizza um 19:30"): the entry's time on its
    /// day (before the day start: the night after). Nil without one – the meal's usual time, or now.
    private var typedTime: Date? {
        guard mode.isLogging, let minutes = target?.minutes else { return nil }
        return day.date(minutes: minutes, dayStartHour: app.settings.dayStartHour, calendar: app.store.calendar)
    }

    /// The meals with eaten-or-skipped food and with planned food on a day.
    private func mealsUsed(on key: DayKey) -> (logged: Set<String>, planned: Set<String>) {
        var logged: Set<String> = []
        var planned: Set<String> = []
        for item in app.store.entries(on: key) {
            if item.isPlanned { planned.insert(item.meal) } else { logged.insert(item.meal) }
        }
        return (logged, planned)
    }

    /// Reads the day, meal and time words in the text; where it goes follows them.
    private func readText() {
        guard mode.isLogging, base != nil else { return }
        let next = OmniText.read(text, today: app.today, meals: app.settings.meals, calendar: app.store.calendar)
        guard next != reading else { return }
        reading = next
        retarget(fromWords: true)
    }

    /// Where it goes now: the way in and the menus' picks, then the words.
    private func retarget(fromWords: Bool) {
        guard let base else { return }
        let words = reading ?? OmniText.read("", today: app.today, meals: app.settings.meals, calendar: app.store.calendar)
        let next = base.applying(words, pickedDay: pickedDay, pickedMeal: pickedMeal, today: app.today,
                                 nowMinutes: nowMinutes, meals: app.settings.meals,
                                 dayMeals: { key in mealsUsed(on: key) }, calendar: app.store.calendar)
        let moved = target.map { $0.day != next.day || $0.meal != next.meal } ?? false
        target = next
        if day != next.day { day = next.day }
        if meal != next.meal { meal = next.meal }
        if moved, fromWords { flash += 1 }
    }

    /// A day picked in the menu (or the calendar): it holds, whatever the words say.
    private func dayPicked(_ value: DayKey) {
        guard mode.isLogging, var picked = base, let target, value != target.day else { return }
        picked.day = value
        picked.daySource = .picked
        base = picked
        pickedDay = true
        retarget(fromWords: false)
    }

    /// A meal picked in the menu (or on the Portion page): it holds, whatever the words say.
    private func mealPicked(_ value: String) {
        guard mode.isLogging, !value.isEmpty, var picked = base, let target, value != target.meal else { return }
        picked.meal = value
        picked.mealSource = .picked
        base = picked
        pickedMeal = true
        retarget(fromWords: false)
    }

    // MARK: Up next

    private var upNextKey: String { "\(app.dataVersion)-\(library.version)-\(day.rawValue)-\(meal)" }

    /// The food planned for the meal, and – while nothing is eaten there yet – its usual food
    /// (`AppModel.mealSuggestions`, today only).
    private func loadUpNext() {
        guard mode.isLogging, !meal.isEmpty else {
            upNext = []
            upNextSuggestions = []
            return
        }
        let here = app.store.entries(on: day).filter { $0.meal == meal }
        upNext = here.filter(\.isPlanned)
        if here.contains(where: { !$0.isPlanned }) {
            upNextSuggestions = []
        } else {
            upNextSuggestions = Array((app.mealSuggestions(for: [meal], on: day)[meal] ?? []).prefix(1))
        }
    }

    private func logSuggestion(_ suggestion: TodayMealSuggestion) {
        guard !isClosing else { return }
        app.logSuggestion(suggestion, day: day, meal: meal)
        added += 1
        if closesAfterAdd { closeAfterAdding() }
    }

    // MARK: What Return does (round 9)

    /// Nina can log what isn't found (`QuickLog.isReady`).
    private var ninaReady: Bool { QuickLog.isReady(app) }

    private var route: OmniRoute { OmniRoute.route(routeInput(forceNina: false)) }

    private func routeInput(forceNina: Bool) -> OmniRoute.Input {
        let quick = isQuick && !matches.isEmpty
        return OmniRoute.Input(food: query, isQuestion: reading?.isQuestion ?? OmniText.isQuestion(text), isQuickAdd: quick,
                               lines: quick ? matches.map(routeLine) : [],
                               top: cut.returnDefault?.strength ?? cut.other.first?.strength,
                               ninaReady: ninaReady, libraryReady: library.isReady, forceNina: forceNina)
    }

    /// A quick-add line for `OmniRoute`: a food picked by hand counts as exact.
    private func routeLine(_ match: QuickMatch) -> OmniRoute.Line {
        let strength: MatchStrength? = pickedLines.contains(match.id) ? .exact : lineStrengths[match.id]
        return OmniRoute.Line(isResolved: match.isResolved, strength: strength, isEnergyOnly: match.item.isEnergyOnly)
    }

    /// What a quick-add line shows while logging: found ("about" when its amount was guessed), "✦
    /// Nina" (Nina finds or makes it), or not found.
    private func lineState(_ match: QuickMatch) -> QuickLineState? {
        guard mode.isLogging else { return nil }
        let ready = ninaReady
        if OmniRoute.lineIsFound(routeLine(match), ninaReady: ready) {
            return match.amountIsGuess ? .guessed : .found
        }
        return ready ? .nina : .notFound
    }

    /// What Return logs: the strong result picked with ↑/↓ in this search, else the first strong one.
    private var topRecord: FoodRecord? {
        if movedKey == shownKey, let highlighted, let picked = cut.strong.first(where: { $0.record.ref == highlighted }) {
            return picked.record
        }
        return cut.returnDefault?.record
    }

    /// The name in the hint under the destination: the top food for "Return adds Banana"; for Nina
    /// what Nina gets – the first line not found ("Nina logs “Kürbiskernstangerl”"), else the text.
    private func hintName(_ route: OmniRoute) -> String? {
        guard case .nina = route else { return topRecord?.displayName(app.language) }
        guard isQuick, !matches.isEmpty else { return query }
        let ready = ninaReady
        return matches.first { !OmniRoute.lineIsFound(routeLine($0), ninaReady: ready) }.map { QuickAddOutcome.missingName($0.item) }
            ?? query
    }

    /// Return, the send button, the strip's default and the Nina row. `forceNina`: the strip's
    /// "✦ Nina" – everything goes to Nina, whatever was found.
    private func send(forceNina: Bool = false) {
        guard !isClosing, !isSending else { return }
        readText()
        updateResults()
        perform(OmniRoute.route(routeInput(forceNina: forceNina)), forced: forceNina)
    }

    private func perform(_ route: OmniRoute, forced: Bool) {
        switch route {
        case .none:
            return
        case .wait:
            // The library's first build is still on its way (a cold start): up to 2 s, then decide.
            isSending = true
            Task { @MainActor in
                for _ in 0..<20 where !library.isReady {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                isSending = false
                updateResults()
                var input = routeInput(forceNina: forced)
                input.libraryReady = true
                let next = OmniRoute.route(input)
                if next != .wait { perform(next, forced: forced) }
            }
        case .logTop:
            guard let record = topRecord else { return }
            logAndClose(record)
        case .logAll:
            logAllMatches()
        case .logFound:
            logMatches()
        case .nina:
            sendToNina(forced: forced)
        case .chat:
            app.askNina(text.trimmingCharacters(in: .whitespacesAndNewlines), newChat: true, send: true)
        case .create(let name):
            createFood(named: name)
        }
    }

    /// Return on a food Nina is sure of: logged at its usual amount, then the sheet closes (after
    /// the haptic had a moment).
    private func logAndClose(_ record: FoodRecord) {
        guard !isClosing else { return }
        app.logOntoPlan(record, amount: record.initialAmount(language: app.language), day: day, meal: meal, time: typedTime,
                        status: statusToPass)
        added += 1
        closeAfterAdding()
    }

    /// Every line found: all of it, one toast and one Undo, then the sheet closes (a second Send
    /// while it closes adds nothing more).
    private func logAllMatches() {
        let resolved = matches.filter(\.isResolved)
        guard !resolved.isEmpty, !isClosing else { return }
        isClosing = true
        app.logMatches(resolved, day: day, meal: meal, time: typedTime, status: statusToPass)
        added += resolved.count
        dismiss()
    }

    /// Hands the text to Nina (`QuickLog`): the lines found go along as they are, Nina finds or
    /// makes the rest. The sheet closes at once; Today shows how it goes.
    private func sendToNina(forced: Bool) {
        guard let target else { return }
        let words = reading ?? OmniText.read(text, today: app.today, meals: app.settings.meals, calendar: app.store.calendar)
        let ready = ninaReady
        let quick = isQuick && !matches.isEmpty
        let found: [QuickMatch]
        let missing: [String]
        if forced {
            found = []
            missing = quick ? matches.map(\.item.original) : [query]
        } else if quick {
            let isFound: (QuickMatch) -> Bool = { match in OmniRoute.lineIsFound(routeLine(match), ninaReady: ready) }
            found = matches.filter(isFound)
            missing = matches.filter { !isFound($0) }.map(\.item.original)
        } else {
            found = []
            missing = [query]
        }
        let request = QuickLogRequest(text: text.trimmingCharacters(in: .whitespacesAndNewlines), reading: words, entry: entry,
                                      target: target, status: logStatus, found: found, missing: missing)
        switch QuickLog.current(app).send(request, app: app) {
        case .started, .queued:
            dismiss()
        case .duplicate:
            app.toasts.show("Already sent to Nina", symbol: "sparkles")
        case .busy:
            app.toasts.show("Nina is still busy \u{2013} try again in a moment", symbol: "hourglass")
        case .notReady:
            var input = routeInput(forceNina: false)
            input.ninaReady = false
            input.forceNina = false
            perform(OmniRoute.route(input), forced: false)
        }
    }

    /// Settings → AI (iPhone and iPad: its sheet; the Mac: the Settings window's AI tab).
    private func openAISettings() {
        #if os(macOS)
        MacSettingsTab.select(.ai)
        openSettings()
        #else
        app.present(.aiSettings)
        #endif
    }

    // MARK: The composer (iPhone and iPad)

    /// The field at the bottom while no page is pushed; nothing on the Mac.
    @ViewBuilder
    private var composerBar: some View {
        #if os(iOS)
        if path.isEmpty {
            let route = self.route
            LogComposer(text: $text, focus: $composerFocused, placeholder: composerPlaceholder, route: route,
                        chips: stripChips(route), ninaChip: ninaChip(route), showsStrip: showsStrip,
                        hint: composerHint(route),
                        isWaiting: route == .wait || isSending, flash: flash, fieldHint: fieldHint,
                        send: { send() }, move: { moveHighlight(by: $0) }) {
                composerDestination
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                sheetBar?.height = height
            }
            .onDisappear { sheetBar?.height = 0 }
        }
        #endif
    }

    #if os(iOS)
    /// "Food, a meal, or tell Nina"; without Nina the quick-add example. At the accessibility
    /// sizes a shorter one: the field's prompt is one line, and "tell…" lost the word Nina.
    private var composerPlaceholder: String {
        if typeSize.isAccessibilitySize {
            return ninaReady ? "Food, or tell Nina" : "Food, or \u{201C}2 eggs\u{201D}"
        }
        return ninaReady ? "Food, a meal, or tell Nina" : Self.searchPrompt
    }

    /// The line under the destination. While the strip gives way (the accessibility sizes, a short
    /// sheet), a quick add's total joins it: "Return adds all 3 · 336 kcal". While the strip shows,
    /// none where its ↵ chip says it already (`stripSaysReturn`).
    private func composerHint(_ route: OmniRoute) -> String? {
        if showsStrip, stripSaysReturn(route) { return nil }
        guard let hint = route.hint(topName: hintName(route)) else { return nil }
        switch route {
        case .logAll, .logFound:
            guard !showsStrip else { return hint }
            let energy = matches.filter(\.isResolved).map(\.nutrients.energy).reduce(0, +)
            return "\(hint) \u{00B7} \(Fmt.energy(energy))"
        default:
            return hint
        }
    }

    /// The strip's ↵ chip says all the hint would: "Add 3 · 336 kcal ↵" (not "Return adds all 3"),
    /// "🍌 Banana · 1 medium · 105 ↵" (while there is a top food), "Create “…” ↵" (with "No food
    /// called …" above), "Ask Nina ↵", and for Nina's words her "Nina logs this" chip and her row
    /// (or the lines) above. Some found and some not keeps its hint: "Return adds 2 – 1 not in Nina
    /// yet" says what the chip doesn't.
    private func stripSaysReturn(_ route: OmniRoute) -> Bool {
        switch route {
        case .nina, .logAll, .create, .chat: return true
        case .logTop: return topRecord != nil
        case .logFound, .wait, .none: return false
        }
    }

    /// VoiceOver's hint on the field: "To yesterday's Breakfast".
    private var fieldHint: String {
        let phrase = app.destination(day, meal, logStatus)
        return phrase.prefix(1).uppercased() + phrase.dropFirst()
    }

    /// The strip at the accessibility sizes and in a short sheet gives way to the list.
    private var showsStrip: Bool {
        !typeSize.isAccessibilitySize && (sheetHeight == 0 || sheetHeight >= 560)
    }

    /// "To 🥐 Breakfast · Yesterday ⌄" (always with the day) and Scan and Quick Calories; without
    /// room for the icons, they go under the menu. At the accessibility sizes only the menu (Scan
    /// and Quick Calories are in it): the icons' own line left the list too little room.
    @ViewBuilder
    private var composerDestination: some View {
        if typeSize.isAccessibilitySize {
            destinationMenu(showsDay: true)
        } else {
            ViewThatFits(in: .horizontal) {
                destinationRow(showsDay: true)
                VStack(alignment: .leading, spacing: 0) {
                    destinationMenu(showsDay: true)
                    logTools
                        .padding(.leading, -NinaSpace.m)
                }
            }
        }
    }

    /// The strip: what Return does first (↵), then other strong foods.
    private func stripChips(_ route: OmniRoute) -> [LogStripChip] {
        switch route {
        case .logTop:
            let top = topRecord
            var chips: [LogStripChip] = []
            if let top { chips.append(foodChip(top, isDefault: true)) }
            for item in cut.strong where item.record.ref != top?.ref && chips.count < 3 {
                chips.append(foodChip(item.record, isDefault: false))
            }
            return chips
        case .logAll, .logFound:
            let energy = matches.filter(\.isResolved).map(\.nutrients.energy).reduce(0, +)
            let kcal = Fmt.energy(energy, showUnit: false)
            return [LogStripChip(id: "add", look: .action("checkmark.circle.fill"), title: route.title, detail: Fmt.energy(energy),
                                 isDefault: true, spoken: "\(route.title), \(kcal) kilocalories", action: { send() })]
        case .nina:
            return [LogStripChip(id: "nina", look: .nina, title: "Nina logs this", detail: "new foods get estimated values",
                                 short: "Nina logs this", isDefault: true,
                                 spoken: "Nina logs this. New foods get estimated values.", action: { send() })]
        case .chat:
            return [LogStripChip(id: "chat", look: .nina, title: route.title, isDefault: true, spoken: route.title,
                                 action: { send() })]
        case .create:
            // Only the Return default: Scan and ⚡ are beside "To … ⌄", and "No food called …"
            // right above shows its own buttons only while this strip gives way.
            return [LogStripChip(id: "create", look: .action("square.and.pencil"), title: route.title, isDefault: true,
                                 spoken: route.title, action: { send() })]
        case .none, .wait:
            return []
        }
    }

    /// "✦ Nina" at the strip's end: Nina logs it all, whatever was found.
    private func ninaChip(_ route: OmniRoute) -> LogStripChip? {
        guard ninaReady, !query.isEmpty else { return nil }
        switch route {
        case .logTop, .logAll, .logFound, .create:
            return LogStripChip(id: "force-nina", look: .nina, title: "Nina", spoken: "Let Nina log it",
                                action: { send(forceNina: true) })
        case .none, .wait, .chat, .nina:
            return nil
        }
    }

    /// A food in the strip: "🍌 Banana · 1 medium · 105". A tap logs it like the row's ⊕ and
    /// clears the field; the sheet stays open (unless Close After Adding).
    private func foodChip(_ record: FoodRecord, isDefault: Bool) -> LogStripChip {
        let amount = record.initialAmount(language: app.language)
        let kcal = Fmt.energy(record.nutrients(forAmount: amount.total).energy, showUnit: false)
        let name = record.displayName(app.language)
        let portion = Fmt.amount(amount)
        return LogStripChip(id: record.ref.rawValue, look: .food(record.emoji), title: name,
                            detail: "\(portion) \u{00B7} \(kcal)", isDefault: isDefault,
                            spoken: "\(name), \(portion), \(kcal) kilocalories") {
            quickAdd(record)
            text = ""
        }
    }
    #endif

    private func finishAfterPortion() {
        switch mode {
        case .log:
            path.removeAll()
            text = ""
        case .pick:
            dismiss()
        }
    }
}

/// Where the log sheet's field sits (round 9). iPhone and iPad logging: the composer at the
/// bottom (`LogComposer`), which holds the context bar's contents. Picking an ingredient: the
/// search field in the navigation bar with the context bar under it and the quick add's bar at the
/// bottom, as before. The Mac: its own large field at the top of the context bar (`macSearchField`).
/// `usesComposer` never changes while the sheet is open, so the list keeps its identity.
private struct LogFieldPlacement<TopBar: View, BottomBar: View, Composer: View>: ViewModifier {
    let usesComposer: Bool
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    let prompt: String
    let submit: () -> Void
    let topBar: TopBar
    let bottomBar: BottomBar
    let composer: Composer

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if usesComposer {
            content
                .safeAreaBar(edge: .bottom) { composer }
        } else {
            content
                .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
                .searchFocused(focus)
                .onSubmit(of: .search) { submit() }
                .modifier(LogContextBarPlacement(bar: topBar))
                .safeAreaBar(edge: .bottom) { bottomBar }
        }
        #else
        content
            .modifier(LogContextBarPlacement(bar: topBar))
        #endif
    }
}

/// Where the log sheet goes: a food's amount page (`created`: a food made right here), or a new food.
private enum FoodSearchRoute: Hashable {
    case portion(FoodRecord, created: Bool)
    case newFood(LogNewFoodRequest)
}

/// A food to create inside the log or barcode sheet ("not found → create it → log it").
struct LogNewFoodRequest: Hashable {
    let id = UUID()
    let draft: FoodDraft

    static func == (lhs: LogNewFoodRequest, rhs: LogNewFoodRequest) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
