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
struct FoodSearchView: View {
    let mode: FoodPickMode

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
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
    @FocusState private var searchFocused: Bool
    /// The meal cards grow with the text size.
    @ScaledMetric(relativeTo: .subheadline) private var mealCardWidth: CGFloat = 156
    @ScaledMetric(relativeTo: .subheadline) private var mealCardHeight: CGFloat = 100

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
        let recentsMeal = text.trimmingCharacters(in: .whitespaces).isEmpty ? meal : ""
        return "\(text)\u{1}\(scope.rawValue)\u{1}\(library.version)\u{1}\(app.language.rawValue)\u{1}\(recentsMeal)"
    }

    var body: some View {
        NavigationStack(path: $path) {
            list
                #if os(iOS)
                .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Self.searchPrompt)
                .searchFocused($searchFocused)
                .onSubmit(of: .search) { submit() }
                #endif
                .task(id: searchKey) { await refreshResults() }
                .modifier(LogContextBarPlacement(bar: topBar))
                #if os(iOS)
                .safeAreaBar(edge: .bottom) { quickAddBar }
                #endif
                .navigationTitle(title)
                .inlineNavigationTitle()
                .navigationDestination(for: FoodSearchRoute.self) { route in
                    destination(route)
                }
                .toolbar { toolbar }
                .onAppear(perform: start)
                .task(id: proteinHintKey) {
                    proteinHint = loadProteinHint()
                }
                .task(id: library.version) {
                    mealSymbols = loadMealSymbols()
                }
                #if os(macOS)
                .background { macKeys }
                #endif
        }
        .sheetFrame(minWidth: 560, minHeight: 560)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            List {
                if mode.isLogging, text.isEmpty, scope == .all {
                    savedMealsRow
                }
                if isQuick, !matches.isEmpty {
                    quickSection
                }
                resultsSection
                if results.isEmpty, !text.isEmpty, !isQuick, shownKey == searchKey {
                    notFound
                }
                actionsSection
            }
            #if os(macOS)
            .onChange(of: highlighted) { _, ref in
                if let ref { proxy.scrollTo(ref) }
            }
            #endif
        }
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

    /// "To 🍝 Dinner ⌄ · Yesterday" on the left, "+18 g protein to reach 35" on the right; one under
    /// the other when they don't fit side by side.
    private var contextLine: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                destinationMenu
                Spacer(minLength: NinaSpace.s)
                proteinHintText
            }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                destinationMenu
                proteinHintText
            }
        }
    }

    /// The meal it logs to (a menu) and, on another day than today, the day.
    private var destinationMenu: some View {
        let slot = app.settings.meal(meal)
        return HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs + 2) {
            Menu {
                Picker("Meal", selection: $meal) {
                    ForEach(app.settings.meals) { (option: MealSlot) in
                        Text("\(option.emoji) \(option.name)").tag(option.id)
                    }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                    Text("To \(slot.emoji) \(slot.name)")
                        .font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(NinaColor.accent)
                .padding(.vertical, NinaSpace.xs)
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel(destinationSpoken)
            .accessibilityHint("Choose the meal to log to")
            if day != app.today {
                Text("· \(Fmt.dayTitle(day, today: app.today))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
    }

    /// "Log to Dinner, yesterday".
    private var destinationSpoken: String {
        let name = app.settings.meal(meal).name
        guard day != app.today else { return "Log to \(name)" }
        return "Log to \(name), \(Fmt.dayTitle(day, today: app.today))"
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
        }
        .padding(.horizontal, NinaSpace.m)
        .padding(.vertical, NinaSpace.s + 2)
        .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .padding(.horizontal, NinaSpace.l)
        .padding(.top, NinaSpace.s)
    }
    #endif

    /// "Log Food", "2 added"; picking an ingredient: "Add Ingredient". Where it goes is in the
    /// context bar.
    private var title: String {
        switch mode {
        case .log:
            return added > 0 ? "\(added) added" : "Log Food"
        case .pick:
            return "Add Ingredient"
        }
    }

    private var resultsTitle: String {
        if !text.isEmpty { return isQuick ? "Or pick one" : "Results" }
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
        if !text.trimmingCharacters(in: .whitespaces).isEmpty, !shownKey.isEmpty {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
        }
        updateResults()
    }

    /// Searches now if the shown results are older than the text (Return can come before the pause).
    private func updateResults() {
        let key = searchKey
        guard key != shownKey else { return }
        let quick = FoodLibrary.looksLikeQuickAdd(text)
        if text != matchedText {
            matches = quick ? library.quickMatches(text) : []
            matchedText = text
        }
        isQuick = quick
        let current = currentResults()
        results = current.records
        mealFirst = current.forMeal
        shownKey = key
        // A new search highlights its first result; the same one (a food just added) keeps the row.
        let sameText = text == shownText
        shownText = text
        if !sameText || !results.contains(where: { $0.ref == highlighted }) {
            highlighted = results.first?.ref
        }
    }

    /// The list for the current search and scope, and how many of it lead as "Mostly at …".
    private func currentResults() -> (records: [FoodRecord], forMeal: Int) {
        let query = text.trimmingCharacters(in: .whitespaces)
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
            }
        } else {
            Section {
                ForEach(results) { record in
                    resultRow(record)
                }
            } header: {
                if !results.isEmpty { resultsHeader(resultsTitle, info: recentInfo) }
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
        guard mode.isLogging, text.isEmpty, scope == .all || scope == .recent else { return nil }
        return LogInfo.recent
    }

    private func resultRow(_ record: FoodRecord) -> some View {
        Button {
            path.append(.portion(record, created: false))
        } label: {
            FoodRow(record: record, language: app.language, usage: library.usage(of: record.ref)) {
                quickAdd(record)
            }
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .pointerStyle(.link)
        #endif
        .listRowBackground(rowBackground(record))
        .id(record.ref)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button("Add", systemImage: "plus") { quickAdd(record) }
                .tint(NinaColor.actionFill)
        }
        .swipeActions(edge: .trailing) {
            Button(record.isFavorite ? "Unfavorite" : "Favorite", systemImage: record.isFavorite ? "star.slash" : "star") {
                app.toggleFavorite(record)
            }
            .tint(.yellow)
        }
        .contextMenu {
            // "Logged 70 times": the count the rows no longer show.
            if let count = library.usage(of: record.ref)?.count, count > 0 {
                Button(count == 1 ? "Logged Once" : "Logged \(count) Times", systemImage: "clock.arrow.circlepath") {}
                    .disabled(true)
            }
            Button("Add \(Fmt.amount(record.initialAmount(language: app.language)))", systemImage: "plus") { quickAdd(record) }
            Button(record.isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: "star") { app.toggleFavorite(record) }
        }
    }

    /// Mac: the highlighted result (↑/↓, Return) is tinted.
    private func rowBackground(_ record: FoodRecord) -> Color? {
        #if os(macOS)
        record.ref == highlighted && results.count > 1 ? NinaColor.accent.opacity(0.14) : nil
        #else
        nil
        #endif
    }

    private var notFound: some View {
        ContentUnavailableView {
            Label("No food called \u{201C}\(text)\u{201D}", systemImage: "magnifyingglass")
        } description: {
            Text("Create it from the label, scan its barcode, or log just the calories.")
        }
    }

    // MARK: Your meals

    /// Saved meals and recipes that are favourites or were logged lately (a saved meal counts its own
    /// use, `SavedMealUse`); the ones mostly logged at this meal first, then the most recent.
    private var savedMeals: [FoodRecord] {
        let saved = library.records.filter { $0.ref.kind == .recipe && ($0.isFavorite || library.usage(of: $0.ref) != nil) }
        guard saved.count > 1 else { return saved }
        let order = SavedMealUse.rowOrder(saved.map(\.ref), usage: library.usage, meal: meal)
        return order.compactMap { library.record($0) }
    }

    /// The saved meals' and recipes' own emoji, by id.
    private func loadMealSymbols() -> [UUID: String] {
        var symbols: [UUID: String] = [:]
        for recipe in app.store.recipes() {
            symbols[recipe.uuid] = recipe.symbol
        }
        return symbols
    }

    @ViewBuilder
    private var savedMealsRow: some View {
        let meals = savedMeals
        if !meals.isEmpty {
            Section("Your meals") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: NinaSpace.s + 2) {
                        ForEach(meals.prefix(12)) { record in
                            savedMealCard(record)
                        }
                    }
                    .padding(.horizontal, NinaSpace.m)
                    .padding(.vertical, NinaSpace.m)
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
        }
    }

    /// A saved meal as a card: its emoji, the name (two lines), "456 kcal · 3 foods" and ⊕. A tap
    /// on the card or ⊕ logs it; touch and hold (right-click) for "Adjust & Log…".
    private func savedMealCard(_ record: FoodRecord) -> some View {
        let name = record.displayName(app.language)
        return Button {
            quickAdd(record)
        } label: {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text(mealSymbol(record))
                    .font(.title3)
                    .frame(width: 32, height: 32)
                    .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.badge(32), style: .continuous))
                    .accessibilityHidden(true)
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(mealCardDetail(record))
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(NinaSpace.s + 2)
            .frame(width: mealCardWidth, height: mealCardHeight, alignment: .topLeading)
            .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
            .contentShape(.rect(cornerRadius: NinaRadius.inner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(mealCardDetail(record))")
        .accessibilityHint("Logs it. Touch and hold to adjust the amounts first.")
        .overlay(alignment: .topTrailing) {
            RowAddButton("Log \(name)") { quickAdd(record) }
        }
        .contextMenu {
            Button("Adjust & Log…", systemImage: "slider.horizontal.3") { adjust(record) }
            Button("Log", systemImage: "plus") { quickAdd(record) }
        }
    }

    private func mealSymbol(_ record: FoodRecord) -> String {
        if let id = record.recordID, let symbol = mealSymbols[id] { return symbol }
        return record.unit == .serving && record.servings.isEmpty ? "🍱" : "🍲"
    }

    /// "456 kcal · 3 foods"; a recipe: "315 kcal · 1 serving (350 g)".
    private func mealCardDetail(_ record: FoodRecord) -> String {
        let amount = record.initialAmount(language: app.language)
        let energy = Fmt.energy(record.nutrients(forAmount: amount.total).energy)
        if record.unit == .serving, record.servings.isEmpty, !record.parts.isEmpty {
            let count = record.parts.count
            return "\(energy) · \(count == 1 ? "1 food" : "\(count) foods")"
        }
        return "\(energy) · \(Fmt.amount(amount))"
    }

    // MARK: Quick add

    /// "Understood": one line per food Nina read, with its amount and kcal (a guessed amount
    /// marked). Its "Add All" is in the action bar above the keyboard on iPhone (Return adds too);
    /// on the Mac it is the card's button (Return or ⌘Return adds).
    private var quickSection: some View {
        Section {
            ForEach($matches) { $match in
                QuickMatchRow(match: $match, language: app.language) { query in
                    text = query
                }
            }
            #if os(macOS)
            Button {
                logMatches()
            } label: {
                NinaButtonLabel(quickAddTitle, symbol: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .ninaPrimaryAction()
            .disabled(!matches.contains(where: \.isResolved))
            .listRowBackground(Color.clear)
            #endif
        } header: {
            Text("Understood")
                .info(LogInfo.quickAdd.title, LogInfo.quickAdd.text)
        } footer: {
            Text(quickFooter)
        }
    }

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

    /// How to change a line, and what Return does – also with lines not found.
    private var quickFooter: String {
        let resolved = matches.filter(\.isResolved).count
        #if os(macOS)
        return QuickAddOutcome.footer(resolved: resolved, total: matches.count, isMac: true)
        #else
        return QuickAddOutcome.footer(resolved: resolved, total: matches.count, isMac: false)
        #endif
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
    }

    @ViewBuilder
    private var actionTiles: some View {
        if mode.isLogging {
            actionTile("Quick Calories", symbol: "bolt.fill", hue: .food) {
                app.present(.quickCalories(day: day, meal: meal))
            }
            #if os(iOS)
            actionTile("Scan a Barcode", symbol: "barcode.viewfinder", hue: .app) {
                app.present(.scanBarcode(day: day, meal: meal))
            }
            #else
            actionTile("Look Up a Barcode", symbol: "barcode", hue: .app) {
                app.present(.scanBarcode(day: day, meal: meal))
            }
            #endif
        }
        actionTile("Create a Food", symbol: "square.and.pencil", hue: .food) {
            var draft = FoodDraft(name: text.trimmingCharacters(in: .whitespaces), nutrients: .zero)
            draft.category = .other
            path.append(.newFood(LogNewFoodRequest(draft: draft)))
        }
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
                // A food created here was the one thing missing: logged, the sheet's job is done.
                if created, mode.isLogging {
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
            }
        } else {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        #endif
    }

    #if os(macOS)
    /// ↑ and ↓ move the highlighted result, ⌘Return adds it (Return in the search field opens it).
    private var macKeys: some View {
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
    }

    private func addHighlighted() {
        updateResults()
        if isQuick {
            logMatches()
        } else if let record = highlightedRecord ?? results.first {
            quickAdd(record)
        }
    }
    #endif

    // MARK: Actions

    private func start() {
        if meal.isEmpty { meal = suggestedMeal() }
        // `-DemoScreen portion` (screenshots): straight to a food's Portion page.
        if let demo = app.demoPortion {
            app.demoPortion = nil
            path = [.portion(demo, created: false)]
            return
        }
        searchFocused = true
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

    private func quickAdd(_ record: FoodRecord) {
        let amount = record.initialAmount(language: app.language)
        switch mode {
        case .log:
            app.log(record, amount: amount, day: day, meal: meal)
            added += 1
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
        guard !resolved.isEmpty else { return }
        let missing = matches.filter { !$0.isResolved }.map(\.item)
        switch mode {
        case .log:
            app.logMatches(resolved, day: day, meal: meal, missing: missing.map(QuickAddOutcome.missingName))
            added += resolved.count
        case .pick(let onPick):
            for match in resolved {
                if let food = match.food, let amount = match.amountText {
                    onPick(RecipeLine(record: food, amount: amount, language: app.language))
                }
            }
        }
        guard missing.isEmpty else {
            text = QuickAddOutcome.leftoverText(missing)
            return
        }
        dismiss()
    }

    private func submit() {
        updateResults()
        if isQuick {
            logMatches()
        } else if let record = highlightedRecord ?? results.first {
            path.append(.portion(record, created: false))
        }
    }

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

/// Puts the log sheet's context bar on top of the list: iPhone and iPad a `safeAreaBar` (the list
/// scrolls under it with the soft scroll edge, under the search field's drawer); the Mac an inset
/// on the bar material with a hairline.
private struct LogContextBarPlacement<Bar: View>: ViewModifier {
    let bar: Bar

    func body(content: Content) -> some View {
        #if os(macOS)
        content.safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                bar
                Divider()
            }
            .background(.bar)
        }
        #else
        content.safeAreaBar(edge: .top) { bar }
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

/// One understood line of a quick add: the food it matched (tap for alternatives), its amount as a
/// chip – "≈ 1 serving · guessed" when Nina guessed it – and its kcal.
private struct QuickMatchRow: View {
    @Binding var match: QuickMatch
    let language: FoodLanguage
    /// A line that found nothing: search for its words instead.
    let onSearch: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Menu {
            menuContent
        } label: {
            label
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel(spoken)
        .accessibilityHint(match.food == nil ? "" : "Shows other foods it could be")
    }

    @ViewBuilder
    private var menuContent: some View {
        if let food = match.food {
            Section("Matched") {
                Text(food.displayName(language))
            }
        }
        if !match.alternatives.isEmpty {
            Section("Use instead") {
                ForEach(match.alternatives) { alternative in
                    Button(alternative.displayName(language)) { choose(alternative) }
                }
            }
        }
        if match.food == nil, !match.item.isEnergyOnly, !match.item.query.isEmpty {
            Button("Search for \u{201C}\(match.item.query)\u{201D}", systemImage: "magnifyingglass") {
                onSearch(match.item.query)
            }
        }
    }

    private var label: some View {
        HStack(alignment: .center, spacing: NinaSpace.m) {
            badge
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                if typeSize.isAccessibilitySize {
                    title
                    energy
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                        title
                        Spacer(minLength: NinaSpace.s)
                        energy
                    }
                }
                amountLine
            }
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private var badge: some View {
        if let food = match.food {
            CategoryBadge(category: food.category, emoji: food.emoji, size: 36)
                .accessibilityHidden(true)
        } else {
            Image(systemName: match.item.isEnergyOnly ? "bolt.circle.fill" : "questionmark.circle")
                .font(.title2)
                .foregroundStyle(match.item.isEnergyOnly ? NinaColor.outside : Color.secondary)
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
        }
    }

    private var title: some View {
        Text(lineTitle)
            .font(NinaFont.row)
            .foregroundStyle(match.isResolved ? Color.primary : Color.secondary)
            .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var energy: some View {
        if match.isResolved {
            MetricText(value: Fmt.energy(match.nutrients.energy, showUnit: false), unit: "kcal", font: NinaFont.metricS)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// The amount as a chip ("150 g", "≈ 1 serving" + "guessed"), or the typed words of a line
    /// Nina didn't find.
    @ViewBuilder
    private var amountLine: some View {
        if let amount = match.amountText {
            NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.xs) {
                HStack(spacing: NinaSpace.xs) {
                    Text(match.amountIsGuess ? "\u{2248} \(Fmt.amount(amount))" : Fmt.amount(amount))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, NinaSpace.s + 2)
                .padding(.vertical, NinaSpace.xs)
                .background(Color.secondary.opacity(0.12), in: .capsule)
                if match.amountIsGuess {
                    Label("guessed – tap to check, or type it", systemImage: "exclamationmark.circle")
                        .font(NinaFont.note.weight(.semibold))
                        .foregroundStyle(NinaColor.outsideInk)
                }
            }
        } else {
            Text(match.item.original)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private var lineTitle: String {
        if match.item.isEnergyOnly { return match.item.query.isEmpty ? "Quick entry" : match.item.query.capitalized }
        return match.food?.displayName(language) ?? "\u{201C}\(match.item.query)\u{201D} – not found"
    }

    /// "Chicken breast, 150 g, 248 kilocalories, from “150 g chicken”" (and "amount guessed").
    private var spoken: String {
        var parts = [lineTitle]
        if let amount = match.amountText { parts.append(Fmt.amount(amount)) }
        if match.isResolved { parts.append("\(Fmt.energy(match.nutrients.energy, showUnit: false)) kilocalories") }
        if match.amountIsGuess { parts.append("amount guessed") }
        parts.append("from \u{201C}\(match.item.original)\u{201D}")
        return parts.joined(separator: ", ")
    }

    private func choose(_ food: FoodRecord) {
        var alternatives = match.alternatives.filter { $0.ref != food.ref }
        if let current = match.food { alternatives.insert(current, at: 0) }
        match = QuickMatch(item: match.item, food: food, alternatives: alternatives,
                           amount: QuickParser.amount(for: match.item, food: food), language: match.language)
    }
}
