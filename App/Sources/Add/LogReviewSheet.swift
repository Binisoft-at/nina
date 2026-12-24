import SwiftUI
import BinisoftKit
import NinaCore

/// Round 10 (owner answer q6, docs/AI.md → "Review before adding"): Nina's suggestion before
/// anything is added – a typed quick log, a meal photo or a check-in (`QuickLog`'s `.review` job,
/// NinaCore `LogReview`).
///
/// - Header: Nina's one line, what it came from ("From “…”", your photo – with its picture –, your
///   check-in) and what Nina left out.
/// - Rows (LogReviewRows.swift): name, ✦ Estimate / Edited / where the food is from, the amount
///   (− amount +, the unit where the food has portions), kcal and P / C / F (tap to type them), the
///   meal (several meals), remove (×, swipe, with Undo), back to Nina's suggestion.
/// - Totals and "left after this" for the day – the plan's targets, never Apple Health's activity
///   bonus.
/// - Bottom: one tap adds everything to a meal ("Add to Lunch", the suggested meal first and
///   prominent; the others in one row over it, or one "Add to Another Meal…" menu where the row
///   doesn't fit) – or, when the items keep meals of their own (a check-in), "Add" keeps them and
///   one "Add All to…" menu puts everything into one meal. Cancel adds nothing (Undo in the
///   toast); swiping the sheet away keeps the suggestion waiting with its edits.
struct LogReviewSheet: View {
    let jobID: UUID

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Add or Cancel went through: the sheet keeps showing what it had while it closes.
    @State private var closing = false
    @State private var last: LogReview?

    init(jobID: UUID) {
        self.jobID = jobID
    }

    private var quickLog: QuickLog { QuickLog.current(app) }
    private var review: LogReview? { quickLog.review(for: jobID) }
    private var shown: LogReview? { review ?? (closing ? last : nil) }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Nina's Suggestion")
                .inlineNavigationTitle()
                #if os(macOS)
                .safeAreaInset(edge: .bottom, spacing: 0) { macFooter }
                #else
                .toolbar { toolbar }
                .safeAreaBar(edge: .bottom) { phoneBar }
                #endif
        }
        .sheetFrame(minWidth: 560, minHeight: 620)
        .onAppear {
            last = review
            quickLog.refreshDays(jobID, app: app)
        }
        .onChange(of: review) { _, newValue in
            if let newValue { last = newValue }
        }
        // Logged elsewhere meanwhile (another device, the watch): "left after this" follows.
        .onChange(of: app.dataVersion) { _, _ in
            quickLog.refreshDays(jobID, app: app)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let review = shown {
            list(review)
        } else {
            NinaEmptyState("Nothing waiting", message: "This suggestion was added, cancelled or is more than a day old.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func list(_ review: LogReview) -> some View {
        List {
            headerSection(review)
            ForEach(LogReviewGroup.groups(review, meals: app.settings.meals), id: \.id) { group in
                Section {
                    ForEach(group.items) { item in
                        LogReviewRow(item: item, review: review, showsMeal: review.keepsOwnMeals,
                                     update: { change in quickLog.update(jobID, change) },
                                     remove: { remove(item) })
                    }
                } header: {
                    Text(groupTitle(group))
                }
                .ninaRowSurface()
            }
            if !review.water.isEmpty {
                waterSection(review)
            }
            totalsSection(review)
        }
        .ninaListSurface()
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }

    // MARK: Header

    private func headerSection(_ review: LogReview) -> some View {
        Section {
            HStack(alignment: .top, spacing: NinaSpace.m) {
                if let thumbnail = quickLog.thumbnail(for: jobID) {
                    LogReviewThumbnail(data: thumbnail)
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    // At large text the words get more room: the person sees all they typed.
                    Text(originText(review))
                        .font(NinaFont.rowDetail.weight(.semibold))
                        .lineLimit(typeSize.isAccessibilitySize ? 8 : 3)
                        .fixedSize(horizontal: false, vertical: true)
                    // The symbols sit inline, so every line starts at the heading's edge (a Label's
                    // icon column pushed the first line in, the next ones started back at the edge).
                    if !review.note.isEmpty {
                        Text("\(sparkle) \(review.note)")
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel(review.note)
                    }
                    ForEach(Array(review.leftOut.enumerated()), id: \.offset) { _, line in
                        Text("\(Image(systemName: "minus.circle")) \(line)")
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel(line)
                    }
                    Text("Nothing is added until you tap Add \u{2013} change anything you like first.")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }
        // On the screen, not a card (as Adjust & Log's header).
        .listRowBackground(Color.clear)
    }

    /// Nina's ✦ in the accent ink, before her line.
    private var sparkle: Text {
        Text(Image(systemName: "sparkles")).foregroundStyle(NinaColor.accentInk)
    }

    /// "From “2 Semmeln und ein Verlängerter”", "From your photo", "From your check-in".
    private func originText(_ review: LogReview) -> String {
        switch review.origin {
        case .photo: return "From your photo"
        case .call: return "From your check-in"
        case .typed:
            let text = quickLog.job(jobID)?.request.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? "From what you typed" : "From \u{201C}\(text)\u{201D}"
        }
    }

    /// "🍝 Lunch · Today", "🍝 Lunch" (the day once, when every item is on the target day).
    private func groupTitle(_ group: LogReviewGroup) -> String {
        let slot = app.settings.meal(group.meal)
        let day = Fmt.dayTitle(group.day, today: app.today)
        return "\(slot.emoji) \(slot.name) \u{00B7} \(day)"
    }

    // MARK: Water

    private func waterSection(_ review: LogReview) -> some View {
        Section {
            ForEach(review.water) { water in
                HStack(spacing: NinaSpace.s) {
                    Image(systemName: "drop.fill")
                        .foregroundStyle(NinaColor.waterInk)
                        .frame(width: NinaSpace.xxl)
                        .accessibilityHidden(true)
                    Text(Fmt.milliliters(water.milliliters) + " water")
                        .font(NinaFont.row)
                    Spacer(minLength: NinaSpace.s)
                    Button {
                        remove(water: water)
                    } label: {
                        Image(systemName: "xmark")
                            .font(NinaFont.label)
                            .foregroundStyle(Color.secondary)
                            .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove water")
                }
                .swipeActions(edge: .trailing) {
                    Button("Remove", systemImage: "trash", role: .destructive) { remove(water: water) }
                }
            }
        } header: {
            Text("Water")
        }
        .ninaRowSurface()
    }

    // MARK: Totals

    private func totalsSection(_ review: LogReview) -> some View {
        let totals = review.totals
        return Section {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    MetricText(value: Fmt.energy(totals.energy, showUnit: false), unit: "kcal", font: NinaFont.metricM,
                               numericValue: totals.energy)
                    Spacer(minLength: NinaSpace.s)
                    Text(review.countText)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                }
                LogReviewMacros(values: totals)
                ForEach(review.reviewDays, id: \.self) { day in
                    if let left = review.left(on: day) {
                        Text(leftLine(left, day: day, review: review))
                            .font(NinaFont.rowDetail)
                            .foregroundStyle(left.energy < 0 ? NinaColor.outsideInk : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.vertical, NinaSpace.xs)
            .accessibilityElement(children: .combine)
        } header: {
            Text("Total")
        } footer: {
            Text("Left after this counts your plan's targets – not the activity bonus from Apple Health.")
        }
        .ninaRowSurface()
    }

    /// "812 kcal left after this · 40 g protein to go" (another day than today names it first).
    private func leftLine(_ left: LogReview.Left, day: DayKey, review: LogReview) -> String {
        let text = LogReview.leftText(left, energy: { Fmt.energy($0) }, number: { Fmt.number($0) })
        guard review.reviewDays.count > 1 || day != app.today else { return text }
        return "\(Fmt.dayTitle(day, today: app.today)): \(text)"
    }

    // MARK: Actions

    /// The meals the buttons offer: the suggested one first.
    private func mealButtons(_ review: LogReview) -> [MealSlot] {
        let ids = LogReview.mealButtons(app.settings.meals.map(\.id), suggested: review.suggestedMeal)
        return ids.map { app.settings.meal($0) }
    }

    /// The primary's "Add to Lunch · 412 kcal" (`AddToMealLabel`), or "Add · 1,240 kcal" when the
    /// items keep their own meals.
    private func primaryLabel(_ review: LogReview) -> AddToMealLabel {
        let lead = review.keepsOwnMeals ? "Add" : "Add to \(app.settings.meal(review.suggestedMeal).name)"
        return AddToMealLabel(lead: lead, energy: review.totals.energy)
    }

    private func addPrimary() {
        guard let review else { return }
        closing = true
        let added = review.keepsOwnMeals ? quickLog.add(jobID, app: app) : quickLog.add(jobID, toMeal: review.suggestedMeal, app: app)
        if added { dismiss() } else { closing = false }
    }

    private func add(to meal: String) {
        closing = true
        if quickLog.add(jobID, toMeal: meal, app: app) { dismiss() } else { closing = false }
    }

    private func cancel() {
        closing = true
        if review != nil { quickLog.discard(jobID, app: app) }
        dismiss()
    }

    private func remove(_ item: LogReview.Item) {
        var removed: LogReview.Removed?
        quickLog.update(jobID) { removed = $0.remove(item.id) }
        guard let removed else { return }
        let id = jobID
        let log = quickLog
        app.toasts.show("Removed \u{201C}\(item.name)\u{201D}", symbol: "trash") {
            log.update(id) { $0.restore(removed) }
        }
    }

    private func remove(water: LogReview.Water) {
        var removed: LogReview.Removed?
        quickLog.update(jobID) { removed = $0.remove(water.id) }
        guard let removed else { return }
        let id = jobID
        let log = quickLog
        app.toasts.show("Removed the water", symbol: "trash") {
            log.update(id) { $0.restore(removed) }
        }
    }

    #if !os(macOS)
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", action: cancel)
                .accessibilityHint("Adds nothing. Undo brings the suggestion back.")
        }
    }

    /// Over the primary button, one row at most: the other meals as chips (smaller where the large
    /// ones don't fit), else one "Add to Another Meal…" menu – stacked buttons covered most of the
    /// list. Items that keep their own meals (a check-in) get one "Add All to…" menu in the day's
    /// meal order: a bare chip there would move every item into that meal without saying so.
    @ViewBuilder
    private var phoneBar: some View {
        if let review = shown, !review.isEmpty {
            let others = Array(mealButtons(review).dropFirst())
            GlassEffectContainer(spacing: NinaSpace.s) {
                VStack(spacing: NinaSpace.s) {
                    if review.keepsOwnMeals {
                        otherMealsMenu(app.settings.meals, review: review)
                    } else if !others.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: NinaSpace.s) { mealChips(others, size: .large) }
                            HStack(spacing: NinaSpace.s) { mealChips(others, size: .regular) }
                            otherMealsMenu(others, review: review)
                        }
                    }
                    Button(action: addPrimary) {
                        primaryLabel(review)
                            .frame(maxWidth: .infinity)
                    }
                    .ninaPrimaryAction()
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, NinaSpace.l)
            .padding(.top, NinaSpace.s)
            .padding(.bottom, NinaSpace.xs)
        }
    }

    /// "Add to Another Meal…" with the other meals, or "Add All to…" with every meal when the
    /// items keep their own.
    private func otherMealsMenu(_ slots: [MealSlot], review: LogReview) -> some View {
        Menu {
            ForEach(slots) { slot in
                Button("\(slot.emoji) \(slot.name)") { add(to: slot.id) }
            }
        } label: {
            Text(review.keepsOwnMeals ? "Add All to\u{2026}" : "Add to Another Meal\u{2026}")
                .font(NinaFont.pill)
                .frame(maxWidth: .infinity)
        }
        .menuStyle(.button)
        .ninaSecondaryAction()
        .accessibilityLabel(review.keepsOwnMeals ? "Add everything to one meal" : "Add everything to another meal")
    }

    /// "🥐 Breakfast", "🍝 Dinner": every item into that meal, added at once. Glass like
    /// `ninaSecondaryAction`, at the size given (its `.large` can't be made smaller from outside).
    private func mealChips(_ slots: [MealSlot], size: ControlSize) -> some View {
        ForEach(slots) { slot in
            Button {
                add(to: slot.id)
            } label: {
                Text("\(slot.emoji) \(slot.name)")
                    .font(NinaFont.pill)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(size)
            .accessibilityLabel("Add everything to \(slot.name)")
        }
    }
    #endif

    #if os(macOS)
    /// Cancel (Esc) · "Add to" the other meals · the primary (Return).
    @ViewBuilder
    private var macFooter: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: NinaSpace.m) {
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Spacer(minLength: 0)
                if let review = shown, !review.isEmpty {
                    let others = Array(mealButtons(review).dropFirst())
                    if review.keepsOwnMeals {
                        // The items keep their own meals: one menu puts them all into one, in the
                        // day's meal order.
                        macMealsMenu(app.settings.meals, title: "Add All to", spoken: "Add everything to one meal")
                    } else if !others.isEmpty {
                        // One click per meal where the buttons fit, else one menu.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: NinaSpace.s) {
                                ForEach(others) { slot in
                                    Button("\(slot.emoji) \(slot.name)") { add(to: slot.id) }
                                        .buttonStyle(.bordered)
                                        .accessibilityLabel("Add everything to \(slot.name)")
                                }
                            }
                            .fixedSize()
                            macMealsMenu(others, title: "Add to", spoken: "Add everything to another meal")
                        }
                    }
                    Button(action: addPrimary) {
                        primaryLabel(review)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(NinaColor.actionFill)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, NinaSpace.xl)
            .padding(.vertical, NinaSpace.m)
        }
        .background(.bar)
    }

    private func macMealsMenu(_ slots: [MealSlot], title: String, spoken: String) -> some View {
        Menu {
            ForEach(slots) { slot in
                Button("\(slot.emoji) \(slot.name)") { add(to: slot.id) }
            }
        } label: {
            Text(title)
        }
        .fixedSize()
        .accessibilityLabel(spoken)
    }
    #endif
}

/// A primary "Add to Lunch · 412 kcal" (`NinaButtonLabel` with ＋; the review and the food camera's
/// cards). On one line where it fits; at the accessibility sizes, where it doesn't, it breaks after
/// the meal and drops the dot ("Add to Lunch" / "412 kcal" – no line starts with "·"), and a meal
/// name too long even for that wraps as one title. The kcal never splits. The Mac: always one title.
struct AddToMealLabel: View {
    /// "Add to Lunch", or "Add".
    let lead: String
    let energy: Double
    var isWorking = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let kcal = Fmt.energy(energy).replacingOccurrences(of: " ", with: "\u{00A0}")
        let title = "\(lead) \u{00B7}\u{00A0}\(kcal)"
        if breaksAfterMeal {
            ViewThatFits(in: .horizontal) {
                NinaButtonLabel(title, symbol: "plus", isWorking: isWorking)
                NinaButtonLabel("\(lead)\n\(kcal)", symbol: "plus", isWorking: isWorking)
                NinaButtonLabel(title, symbol: "plus", isWorking: isWorking)
            }
        } else {
            NinaButtonLabel(title, symbol: "plus", isWorking: isWorking)
        }
    }

    private var breaksAfterMeal: Bool {
        #if os(macOS)
        return false
        #else
        return typeSize.isAccessibilitySize
        #endif
    }
}

/// The review's items by day and meal, in day order and the person's meal order.
struct LogReviewGroup: Identifiable {
    let day: DayKey
    let meal: String
    let items: [LogReview.Item]

    var id: String { "\(day.rawValue)|\(meal)" }

    static func groups(_ review: LogReview, meals: [MealSlot]) -> [LogReviewGroup] {
        let order = Dictionary(meals.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var keys: [String] = []
        var grouped: [String: [LogReview.Item]] = [:]
        for item in review.items {
            let key = "\(item.day.rawValue)|\(item.meal)"
            if grouped[key] == nil { keys.append(key) }
            grouped[key, default: []].append(item)
        }
        let groups = keys.compactMap { key -> LogReviewGroup? in
            guard let items = grouped[key], let first = items.first else { return nil }
            return LogReviewGroup(day: first.day, meal: first.meal, items: items)
        }
        return groups.sorted { lhs, rhs in
            if lhs.day != rhs.day { return lhs.day < rhs.day }
            return (order[lhs.meal] ?? Int.max) < (order[rhs.meal] ?? Int.max)
        }
    }
}
